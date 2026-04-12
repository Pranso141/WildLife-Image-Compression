# 🦁 Wildlife Motion Detector 2.0: The Silicon Sentinel 🦁

> **Project Update:** We have integrated an advanced **Image Enhancement Front-End**. Before the motion analysis begins, the raw 24-bit RGB stream undergoes a rigorous multi-stage cleanup to ensure detection works even in the harshest midnight conditions. 🌑

---

## 🏗️ Architecture: The Enhanced Pipeline

The system now flows through two major domains: the **Enhancement Domain** (cleaning the signal) and the **Analysis Domain** (generating the fingerprint).

```text
[ 24-bit RGB Stream ]
       |
       v
+-----------------------+      +-----------------------+      +-----------------------+
|  STAGE 1: DUAL-PASS   |      |  STAGE 2: CONTRAST    |      |  STAGE 3: NIGHT       |
|    MEDIAN FILTER      |----->|      STRETCH          |----->|     VISION LUT        |
| (Noise Despeckling)   |      |   (Signal Gain)       |      | (Gamma & Rebalance)   |
+-----------------------+      +-----------------------+      +-----------+-----------+
                                                                          |
    [ ENHANCED HEX SINK ] <--- (Simulation Output) <----------------------+
                                                                          |
+-----------------------+      +-----------------------+      +-----------v-----------+
|  STAGE 6: SIMILARITY  |      |  STAGE 5: SIGNATURE   |      |  STAGE 4: PERCEPTUAL  |
|      EVALUATOR        |<-----|   DHASH & POPCOUNT    |<-----|     DOWNSAMPLER       |
|  (Final Verdict)      |      |  (Hamming Distance)   |      |  (256x256 -> 9x8)     |
+-----------------------+      +-----------------------+      +-----------------------+
```

---

## 🧬 Stage-by-Stage Breakdown

### 1. Noise Suppression (Dual-Pass Median)
[cite_start]To handle sensor grain in low light, we utilize a **3x3 Median Filter**[cite: 80]. 
* [cite_start]**Architecture:** Instead of slow bubble sorts, we use an **ultra-fast Min-Max Sorting Network**[cite: 80, 90].
* [cite_start]**Dual-Pass:** The R, G, and B channels are processed twice to ensure "salt-and-pepper" noise is completely neutralized before gain is applied[cite: 33, 37].

### 2. Contrast Stretching (The Signal Booster)
We apply a combinational contrast stretch to pull details out of the shadows.
* [cite_start]**Logic:** $Pixel_{out} = (Pixel_{in} - BLACK\_LEVEL) \times GAIN$[cite: 41].
* [cite_start]**Hardware:** Purely combinational with signed arithmetic and saturation logic to prevent overflow (clamping values between 0-255)[cite: 44, 47].

### 3. Night Vision & Gamma Correction
The "Silicon Sentinel" look is achieved through a specialized **Night Vision** module.
* [cite_start]**Gamma LUT:** Uses a square-root-based Look-Up Table to non-linearly boost dark pixels[cite: 112].
* [cite_start]**Green Channel Focus:** Channel rebalancing provides that classic night-vision aesthetic while preserving edge detail for the dHash[cite: 129, 130].

### 4. Perceptual Downsampling
[cite_start]The 256x256 image is reduced to a **9x8 grid**[cite: 10].
* [cite_start]**Efficiency:** We use a "zero hardware multiplier" approach[cite: 12]. 
* [cite_start]**Math:** Column steps are calculated using bit-shifts: $(idx \ll 4) + (idx \ll 3) + (idx \ll 2)$ to approximate a step of 28.4 pixels[cite: 17, 18].

### 5. dHash & Hamming Distance
The downsampled grid is converted into a 64-bit signature. 
* **XOR Logic:** We compare the current frame's 64-bit hash against the previous frame stored in BRAM.
* [cite_start]**Popcount:** A 64-bit population count module determines the **Hamming Distance** (the number of bits that changed)[cite: 134, 141].

### 6. Similarity Evaluation (The Verdict)
[cite_start]The Hamming distance is mapped to three distinct states[cite: 141]:
* [cite_start]**Identical:** Distance = 0[cite: 142].
* [cite_start]**Similar:** Distance $\leq$ Threshold (ignoring minor noise/lighting shifts)[cite: 143].
* [cite_start]**Different:** Distance $>$ Threshold (Motion Detected!)[cite: 144].

---

## 🧪 Simulation & Validation

[cite_start]Our `tb_top.v` handles the heavy lifting of verifying this complex chain[cite: 145].

1.  [cite_start]**File Loading:** The testbench reads `frame_N.hex` into memory[cite: 157, 158].
2.  [cite_start]**Streaming:** Pixels flow through the Enhancer and the Analysis modules at 100MHz[cite: 150].
3.  [cite_start]**Hex Sink:** The `hex_writer` module captures the **enhanced** RGB pixels and writes them back to `output_N.hex` so you can visually verify the night-vision quality[cite: 1, 152].
4.  [cite_start]**Automatic Reset:** The testbench issues a critical reset pulse between frames to clear line buffers and ensure clean starts for back-to-back processing[cite: 168].

---

## 💡 Key Optimization Decisions

| Feature | Hardware Implementation | Benefit |
| :--- | :--- | :--- |
| **Median Filter** | [cite_start]3-Element Sort3 Functions [cite: 91] | Massive reduction in logic depth. |
| **Luminance** | [cite_start]Shift-Add $(R \gg 2) + (G \gg 1) + (B \gg 3)$ [cite: 138] | Zero-multiplier grayscale. |
| **Gamma LUT** | [cite_start]Distributed ROM Style [cite: 112] | High-speed intensity mapping. |
| **Downsampling** | [cite_start]Bit-slice row checks ($row\_cnt[4:0]$) [cite: 16] | No comparators needed for row strides. |

**Team: Friendly State Machines** 🤖
*Round 3: Optimized for the Artix-7 Fabric.*
