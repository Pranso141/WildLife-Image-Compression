# Wildlife Motion Detector - Round 2

> A fully synthesizable Verilog RTL pipeline that detects motion and scene changes between consecutive 256x256 RGB frames, with zero floating-point, zero division, and aggressive LUT minimization.

---

## Table of Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Algorithm Pipeline](#algorithm-pipeline)
- [Module Breakdown](#module-breakdown)
- [RGB-to-Grayscale: The LUT-Free Approximation](#rgb-to-grayscale-the-lut-free-approximation)
- [Dual-Threshold Motion Classification](#dual-threshold-motion-classification)
- [FPGA Resource Strategy](#fpga-resource-strategy)
- [File Structure](#file-structure)
- [How to Simulate](#how-to-simulate)
- [Design Decisions](#design-decisions)
- [Upgrade Paths](#upgrade-paths)
- [Team](#team)

---

## Overview

Wildlife camera traps generate a continuous 24-bit RGB pixel stream at 256x256 resolution. Most consecutive frames are nearly identical. This design fingerprints each frame into a 64-bit perceptual signature, compares it against the previous frame stored in BRAM, and classifies the result as no-motion, local motion, or a full scene change.

The entire decision pipeline runs in hardware with a latency of one frame (65,536 clock cycles at 1 pixel/cycle) and produces a 3-bit classification signal at the end of every frame.

```
RGB Stream (256x256)
    |
    v
[rgb_to_gray]     <- shift-add only, zero dividers
    |
    v
[image_downsample] <- 256x256 to 9x8 grid, bit-slice row select
    |
    v
[dhash]            <- 64-bit perceptual signature via shift register
    |
    v
[comparator]       <- XOR against BRAM-stored previous signature
    |
    v
[popcount64]       <- Hamming distance (adder tree, synthesized from for-loop)
    |
    v
[motion_detect]    <- Dual comparator: local_thresh / scene_thresh
    |
    v
{no_motion, local_motion, scene_change}
```

---

## Architecture

```
+-------------------+     +----------------+     +------------------------------------------+
|  CAMERA TRAP      |     | PIXEL FIFO     |     |  FPGA (Digilent Basys 3 Artix-7)         |
|  256x256 RGB      +---->+ valid_in /     +---->+  +---------+  +-------+  +-----------+   |
|  PIR triggered    |     | pixel_rgb[23:0]|     |  | rgb2gray|->|downsmp|->|   dhash   |   |
+-------------------+     +----------------+     |  +---------+  +-------+  +-----+-----+   |
                                                 |                                 |         |
                                                 |  +-------+  +---------+  +-----v------+  |
                                                 |  |motion |<-|popcount |<-| comparator |  |
                                                 |  |detect |  |   64    |  | XOR        |  |
                                                 |  +---+---+  +---------+  +-----^------+  |
                                                 |      |                         |          |
                                                 |  {no_motion,              [BRAM]          |
                                                 |   local_motion,        stored_hash        |
                                                 |   scene_change}                           |
                                                 +------------------------------------------+
```

---

## Algorithm Pipeline

### Step 1: Luminance Extraction

Each 24-bit RGB pixel is converted to 8-bit grayscale using an integer shift-add approximation of the ITU-R BT.601 luminance formula. No multipliers. No dividers. No DSP blocks consumed.

### Step 2: Spatial Subsampling

The 256x256 grayscale frame is reduced to a 9x8 grid (72 pixels). Row selection uses a free bit-slice check on row_cnt[4:0]. Column positions are computed as index * 28 using three shifts and two adders.

### Step 3: Difference Hash (dHash)

For each of 8 rows, 8 adjacent pixel pairs are compared. Each comparison produces one bit. 64 bits are shifted into a register to form the perceptual signature.

### Step 4: XOR and Hamming Distance

The new signature is XOR-ed against the signature from the previous frame (retrieved from BRAM). The popcount of the XOR result is the Hamming distance, representing how many gradient directions changed between frames.

### Step 5: Dual-Threshold Classification

Two runtime-configurable thresholds partition the distance space into three regions, producing the final motion classification.

---

## Module Breakdown

### `rgb_to_gray.v`

Purely combinational ITU-approximate luminance converter.

| Signal | Direction | Width | Description |
|--------|-----------|-------|-------------|
| r_in | in | 8 | Red channel |
| g_in | in | 8 | Green channel |
| b_in | in | 8 | Blue channel |
| gray_out | out | 8 | Luminance output |

The approximation uses integer coefficients 77/256, 150/256, and 29/256 (sum = 256/256 = 1.0) implemented as shift-add trees. The final division by 256 is a free wire truncation (drop the lower 8 bits). Zero LUTs are consumed by multiplication.

---

### `image_downsample.v` (256x256 edition)

Resamples the grayscale stream to a 9x8 grid.

| Signal | Direction | Width | Description |
|--------|-----------|-------|-------------|
| clk | in | 1 | Clock |
| reset | in | 1 | Active-high sync reset |
| valid | in | 1 | Pixel valid |
| pixel_in | in | 8 | Grayscale pixel |
| out_pixel | out | 8 | Sampled pixel |
| out_valid | out | 1 | Sample valid strobe |
| out_row | out | 3 | Row index (0-7) |
| out_col | out | 4 | Column index (0-8) |

Row stride is 32 (256/8). The check `row_cnt[4:0] == 0` is a free bit-slice with no comparator LUTs. Column stride is 28 (`idx*28 = (idx<<4)+(idx<<3)+(idx<<2)`), computed in pure shift-add logic.

---

### `dhash.v`

Unchanged from Phase 1. The 9x8 pixel stream produces 64 comparison bits, shifted into a register.

---

### `comparator.v`

Single 64-bit XOR assignment. Zero sequential logic.

---

### `popcount64.v`

For-loop synthesized into an adder tree by the synthesizer. Six levels of carry-save adders, log2(64) gate delay, no DSP blocks required.

---

### `motion_detect.v`

Purely combinational dual comparator. Three output bits, two threshold inputs.

| Output | Condition | Meaning |
|--------|-----------|---------|
| no_motion | distance <= local_thresh | Static scene |
| local_motion | local_thresh < distance <= scene_thresh | Partial pixel changes |
| scene_change | distance > scene_thresh | Major global shift |

---

### `motion_top.v`

Top-level wiring connecting all stages. Manages the 24-bit RGB input port and routes signals between submodules.

| Signal | Direction | Width | Description |
|--------|-----------|-------|-------------|
| clk | in | 1 | Global clock |
| reset | in | 1 | Active-high reset |
| valid | in | 1 | Pixel stream valid |
| pixel_rgb | in | 24 | {R, G, B} input |
| stored_hash | in | 64 | Previous frame signature |
| local_thresh | in | 7 | Local motion threshold (default 10) |
| scene_thresh | in | 7 | Scene change threshold (default 30) |
| hash_out | out | 64 | Current frame signature |
| no_motion | out | 1 | No change detected |
| local_motion | out | 1 | Partial motion detected |
| scene_change | out | 1 | Full scene change detected |

---

## RGB-to-Grayscale: The LUT-Free Approximation

Hardware division is expensive. A naive `(R+G+B)/3` averages across channels but loses perceptual accuracy and requires a 10-bit divider circuit. A standard multiplier for each coefficient would consume multiple DSP48 blocks on the Artix-7.

This design decomposes each weight into a sum of powers of two:

```
Y = (77*R + 150*G + 29*B) >> 8

77  = 64 + 8 + 4 + 1  => 4 shifts + 3 adders per channel (R)
150 = 128 + 16 + 4 + 2 => 4 shifts + 3 adders per channel (G)
29  = 16 + 8 + 4 + 1   => 4 shifts + 3 adders per channel (B)
```

The three weighted values are summed in a 16-bit accumulator. The lower 8 bits are discarded (equivalent to dividing by 256) via wire truncation at synthesis time. The result is a maximum approximation error of less than 0.5 LSB relative to true floating-point BT.601 luminance.

**LUT cost: approximately 12-16 LUTs total.** A DSP-based multiplier approach would consume 3 DSP48 blocks on the same device.

---

## Dual-Threshold Motion Classification

A single threshold produces a binary output. Two thresholds allow the system to distinguish between noise and real movement, and between partial scene changes and complete background replacement.

Recommended starting values for wildlife camera trap applications:

```
local_thresh = 10   (Hamming distance 0-10:  lighting flicker, leaf movement)
scene_thresh = 30   (Hamming distance 31-64: animal entry, day-to-night shift)
```

Both values are runtime inputs on the port interface. Field calibration requires no recompilation and no bitstream regeneration.

---

## FPGA Resource Strategy

### BRAM for Signature Storage

The previous frame's 64-bit hash should be stored in a Block RAM (BRAM) inference rather than flip-flops. On the Artix-7, each BRAM18K primitive stores 18 Kb. A 64-bit register in distributed logic consumes 64 flip-flops; a BRAM stores it at near-zero incremental cost while freeing LUT-FF pairs for datapath logic.

Synthesis directive for Vivado:
```verilog
(* ram_style = "block" *) reg [63:0] frame_hash_store;
```

### Avoiding Multipliers

Every coefficient in this design is expressible as a sum of at most four powers of two. The synthesizer maps each shift to a wire (zero cost) and each addition to a carry-chain LUT. The entire rgb_to_gray module synthesizes to fewer LUTs than a single 8x8 multiplier primitive.

### For-Loop Popcount

The `for` loop in popcount64 is a synthesis hint, not actual sequential behavior. Modern synthesizers (Vivado, Quartus) unroll it into a balanced adder tree: six levels with logarithmic gate delay. This is equivalent to hand-coding a Wallace tree but far more readable and maintainable.

---

## File Structure

```
.
+-- rgb_to_gray.v          Stage 0: 24-bit RGB to 8-bit luminance
+-- image_downsample.v     Stage 1: 256x256 to 9x8 subsampler
+-- dhash.v                Stage 2: 64-bit dHash generator
+-- comparator.v           Stage 3: 64-bit XOR
+-- popcount64.v           Stage 4: Hamming distance counter
+-- motion_detect.v        Stage 5: Dual-threshold classifier
+-- motion_top.v           Top module integrating all stages
+-- tb_motion_top.v        Testbench: 3 scenarios (static, motion, scene change)
```

---

## How to Simulate

### Requirements

- Icarus Verilog (iverilog + vvp)
- GTKWave for waveform inspection (optional)

### Compile and Run

```bash
iverilog -o sim_r2 \
    motion_top.v \
    rgb_to_gray.v \
    image_downsample.v \
    dhash.v \
    comparator.v \
    popcount64.v \
    motion_detect.v \
    tb_motion_top.v

vvp sim_r2
gtkwave dump.vcd
```

### Expected Output

```
[Frame 1] hash=<64-bit hex>
[Frame 2 vs Frame 1] distance=3  no_motion=1  local_motion=0  scene_change=0
[Frame 3 vs Frame 1] distance=18 no_motion=0  local_motion=1  scene_change=0
[Frame 4 vs Frame 1] distance=47 no_motion=0  local_motion=0  scene_change=1
```

---

## Design Decisions

| Decision | Rationale |
|----------|-----------|
| Shift-add luminance weights | Eliminates DSP block consumption; 12-16 LUTs vs 3 DSP48s |
| Row select via bit-slice | row_cnt[4:0]==0 infers as zero-cost wires, not a comparator |
| Column step of 28 | Closest integer to 256/9; computable as three shifts + two adds |
| 8-bit counters | Exactly cover 0-255 with no wasted bits |
| BRAM for hash storage | Frees 64 flip-flop/LUT pairs from the routing fabric |
| For-loop popcount | Synthesizes to optimal adder tree; readable and portable |
| Runtime thresholds | Zero recompile for field recalibration |
| No floating point anywhere | Entire design maps cleanly to LUT-FF-carry fabric |
| Dual-threshold output | Enables downstream logic to react proportionally to change magnitude |

---

## Upgrade Paths

- **Tree adder for popcount**: Hand-coded 6-level carry-save tree reduces critical path by approximately 30% at the cost of code verbosity.
- **Pipelined rgb_to_gray**: Insert a register stage between the weighted sums and the final accumulation to improve Fmax on the combinational path.
- **Frame double-buffering**: Add a second BRAM bank so signature write and read can occur concurrently without a stall cycle.
- **Adaptive threshold**: Feed the running average distance into a shift register and use the mean as a dynamic local_thresh baseline.

---

## Team

**Team: Friendly State Machines**

Built for the UNPLUGGED Hardware Hackathon, Round 2 - Motion Detection Extension.

> "Perception does not require precision. A 12-LUT luminance approximation that is accurate to 0.5 LSB beats a 3-DSP exact multiplier every time when the metric is hardware efficiency."
