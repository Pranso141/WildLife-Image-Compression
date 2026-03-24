# 🦁 Wildlife Duplicate Image Detector

> **A synthesizable Verilog hardware module that detects visually similar images in real-time — built for embedded wildlife camera trap systems.**

---

## 📋 Table of Contents

- [Overview](#overview)
- [The Problem](#the-problem)
- [Solution Architecture](#solution-architecture)
- [Algorithm — dHash](#algorithm--dhash)
- [Module Breakdown](#module-breakdown)
- [File Structure](#file-structure)
- [How to Simulate](#how-to-simulate)
- [Testbench Cases](#testbench-cases)
- [Design Decisions](#design-decisions)
- [Team](#team)

---

## Overview

Wildlife camera traps continuously capture grayscale images. Due to repeated triggers and environmental stillness, the **vast majority of captured frames are near-identical** — wasting storage and transmission bandwidth.

This project implements a **64-bit perceptual image hashing pipeline** entirely in synthesizable Verilog RTL. Two images are fingerprinted, compared, and flagged as duplicates in hardware — with no floating point, no division, and no software dependency.

```
Camera (128×128 px)  →  Downsample  →  dHash  →  XOR  →  Popcount  →  Duplicate Flag
```

---

## The Problem

| Challenge | Naive Approach | Our Approach |
|-----------|---------------|--------------|
| Image comparison | Compare all 16,384 pixels | Compare two 64-bit signatures |
| Compression | bzip2 / gzip (software, slow) | Perceptual hash (hardware, instant) |
| Division in hardware | Divider circuit (expensive) | Bit shifting only (`>> 1`, `<< 3`) |
| Lighting variation | Fails on brightness change | dHash is lighting-invariant |

---

## Solution Architecture

```
┌─────────────┐     ┌──────────────┐     ┌──────────────────────────────────────────────────┐     ┌──────────┐
│ CAMERA TRAP │────▶│ IMAGE BUFFER │────▶│                 FPGA / ASIC CHIP                 │────▶│  STORE   │
│  128×128 px │     │  FIFO / reg  │     │  ┌────────────────────────────────────────────┐  │     │ (dup=0)  │
│  Grayscale  │     │  valid_in    │     │  │           VERILOG RTL PIPELINE             │  │     └──────────┘
│  PIR trig.  │     └──────────────┘     │  │                                            │  │
└─────────────┘                          │  │  Downsample → dHash → XOR → Popcount → Δ  │  │     ┌──────────┐
                                         │  │                                            │  │────▶│  DISCARD │
⚡ PIR TRIGGER ──────────────────────────▶│  └────────────────────────────────────────────┘  │     │ (dup=1)  │
   start signal                          │   clk / rst / valid_in  — global control bus      │     └──────────┘
                                         └──────────────────────────────────────────────────┘
```

---

## Algorithm — dHash

**Difference Hash (dHash)** is a perceptual hashing algorithm that captures *brightness transitions*, not absolute pixel values.

### Why dHash?

```
MD5 / SHA hash:    1 pixel changes  →  completely different hash  ✗
dHash:             1 pixel changes  →  1 bit different hash       ✓
```

Because it stores **relative brightness changes**, dHash is naturally invariant to:
- Overall lighting shifts (day vs dusk)
- Minor motion blur
- Small compression artefacts

### Step-by-Step

```
Step 1 — DOWNSAMPLE
  128×128 image  →  9×8 = 72 pixels
  Method: Subsampling at col step = 14, row step = 16
  No averaging needed — column position = i × 14  (computed via bit shifts)

Step 2 — COMPARE HORIZONTALLY
  For each of 8 rows, compare 8 adjacent pixel pairs:
    pixel[col] > pixel[col+1]  →  bit = 1
    pixel[col] ≤ pixel[col+1]  →  bit = 0

Step 3 — BUILD HASH
  64 bits are shifted into a register one per clock:
    hash  <=  (hash << 1) | new_bit

Step 4 — XOR
  diff = sig_A ^ sig_B
  (1 wherever bits differ, 0 wherever they match)

Step 5 — POPCOUNT
  count the 1s in diff  →  Hamming Distance (0 to 64)

Step 6 — THRESHOLD CHECK
  if (distance <= threshold)  →  duplicate = 1
  else                        →  duplicate = 0
```

---

## Module Breakdown

### `image_downsample.v`
Receives a serial stream of 128×128 pixels and outputs a 9×8 subsampled grid.

| Signal | Direction | Width | Description |
|--------|-----------|-------|-------------|
| `clk` | in | 1 | Clock |
| `reset` | in | 1 | Active-high sync reset |
| `valid` | in | 1 | Pixel input valid |
| `pixel_in` | in | 8 | Incoming pixel value |
| `out_pixel` | out | 8 | Sampled output pixel |
| `out_valid` | out | 1 | Output pixel valid |
| `out_row` | out | 3 | Row index (0–7) |
| `out_col` | out | 4 | Column index (0–8) |

**Key design decisions:**
- Row sampling: `row_cnt[3:0] == 4'b0000` → every 16th row (free bit check, no comparator)
- Column position: `i × 14 = (i<<3) + (i<<2) + (i<<1)` → **zero hardware cost**, no multiplier
- 7-bit counters: exactly enough to count 0–127

---

### `dhash.v`
Receives the 9×8 pixel stream from the downsampler and builds the 64-bit hash using a shift register.

```verilog
// Core logic (conceptual)
new_bit = (pixel_left > pixel_right);
hash    <= (hash << 1) | new_bit;
```

Tracks `row` (3-bit, 0–7) and `col` (4-bit, 0–8) internally. After 8 pixels per row, advances to the next row. After all 8 rows → 64-bit hash is complete.

---

### `comparator.v`
Single-line XOR of two 64-bit signatures.

```verilog
assign diff = hashA ^ hashB;
```

Every `1` in `diff` represents a bit position where the two images differ.

---

### `popcount64.v`
Counts the number of `1`s in the 64-bit XOR result — this is the **Hamming Distance**.

```verilog
always @(*) begin
    count = 0;
    for (i = 0; i < 64; i = i + 1)
        count = count + in[i];
end
```

> **Note:** The synthesizer unrolls this loop into a chain of adders. A tree adder (6 levels, log₂64 gate delay) is the synthesized-optimal version — mention this as an upgrade path.

Output is 7-bit (`count` ranges 0–64).

---

### `threshold_check.v`
Purely combinational. Compares Hamming distance against a configurable threshold.

```verilog
assign duplicate = (distance <= threshold);
```

`threshold` is a runtime input (7-bit), defaulting to `10` in testbenches.

| Distance | Interpretation |
|----------|---------------|
| 0 | Identical images |
| 1–10 | Visually similar → **DUPLICATE** |
| >10 | Clearly different → **UNIQUE** |

---

### `dhash_top.v`
Top-level module wiring all sub-modules together.

```
pixel_in ──▶ image_downsample ──▶ dhash ──▶ comparator ──▶ popcount64 ──▶ threshold_check ──▶ duplicate
                                                ▲
                                          stored_hash (external input)
```

**Ports:**

| Signal | Direction | Width | Description |
|--------|-----------|-------|-------------|
| `clk` | in | 1 | Global clock |
| `reset` | in | 1 | Active-high reset |
| `valid` | in | 1 | Pixel stream valid |
| `pixel_in` | in | 8 | Image pixel stream |
| `stored_hash` | in | 64 | Reference signature to compare against |
| `threshold` | in | 7 | Hamming distance threshold |
| `duplicate` | out | 1 | 1 = duplicate detected |

---

## File Structure

```
.
├── image_downsample.v      # Stage 1: 128×128 → 9×8 subsampler
├── dhash.v                 # Stage 2: dHash shift-register generator
├── comparator.v            # Stage 3: 64-bit XOR
├── popcount64.v            # Stage 4: Hamming distance counter
├── threshold_check.v       # Stage 5: Duplicate decision
├── dhash_top.v             # Top module wiring all stages
│
├── tb_dhash_top.v          # Testbench 1 — 3 test cases with $display reporting
├── tb_dhash_top2.v         # Testbench 2 — simple linear pixel stream
├── tb_dhash_top3.v         # Testbench 3 — two-image comparison with hash swap
│
└── sim                     # Compiled IVL simulation binary (Icarus Verilog)
```

---

## How to Simulate

### Requirements
- [Icarus Verilog](http://iverilog.icarus.com/) (`iverilog` + `vvp`)
- [GTKWave](http://gtkwave.sourceforge.net/) for waveform viewing (optional)

### Compile and Run

```bash
# Compile all source files
iverilog -o sim \
    dhash_top.v \
    image_downsample.v \
    dhash.v \
    comparator.v \
    popcount64.v \
    threshold_check.v \
    tb_dhash_top.v

# Run simulation
vvp sim

# View waveform
gtkwave dump.vcd
```

### Expected Output

```
Image 1 hash = <64-bit hex value>
Image 2 vs Image 1: distance=X  duplicate=1    ← similar image, small offset
Image 3 vs Image 1: distance=Y  duplicate=0    ← very different image, large offset
```

---

## Testbench Cases

Three testbenches cover different verification scenarios:

### `tb_dhash_top.v` — Full 3-Case Verification ⭐ (Primary)

Uses a `pixel_fn(row, col, offset)` function to generate structured pixel patterns:

```verilog
pixel_fn = ((r ^ c) << 1) + offset;   // XOR gradient pattern
```

| Test | Offset | Expected | Reasoning |
|------|--------|----------|-----------|
| Image 1 | `0` | — | Reference image, hash captured |
| Image 2 | `5` | `duplicate=1` | Slight brightness shift, small Hamming distance |
| Image 3 | `128` | `duplicate=0` | Large offset flips many gradients |

Uses `negedge`-driven tasks for glitch-free pixel delivery and captures `hash_out` between images for self-referential comparison.

---

### `tb_dhash_top2.v` — Linear Pixel Sweep

Feeds `pixel_in = i` for `i = 0..16383` (a sequential ramp). Simple smoke test to verify the pipeline doesn't hang or output garbage.

---

### `tb_dhash_top3.v` — Two Image Sequence with Hash Swap

Sends two images sequentially. Between images, manually sets `stored_hash = 64'h0001020408102040` to test the comparator against a known reference value.

---

## Design Decisions

| Decision | Rationale |
|----------|-----------|
| **Subsampling over block averaging** | Simpler hardware — no accumulator, no division at all |
| **Step of 14 columns** | `128/9 ≈ 14.2` → integer truncation; position computed via `(i<<3)+(i<<2)+(i<<1)` |
| **7-bit counters** | `2^7 = 128` — exactly enough bits for 0–127, minimum hardware |
| **Bit-slice for block index** | `row_cnt[6:4]` = block row (0–7), `row_cnt[3:0]` = local position — free wires |
| **For-loop popcount** | Simple and synthesizable; tree adder is the upgrade path |
| **Runtime threshold** | 7-bit input port — no recompile needed to tune sensitivity |
| **No floating point** | Entire design uses integer arithmetic and bit operations only |
| **`valid_in` handshake** | Allows pipeline stalls and clean reset between images |

---

## Team

**Team Name: Friendly State Machines**

Built for the **UNPLUGGED Hardware Hackathon** — Method 2: Verilog/VHDL

> *"We use perceptual hash like dHash for creating signatures as similar images to humans have similar signatures. dHash doesn't store brightness — it stores brightness changes."*
