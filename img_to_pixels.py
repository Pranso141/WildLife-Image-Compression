from PIL import Image
import glob
import os

INPUT_DIR = "frames"
OUTPUT_DIR = "frames_hex"

os.makedirs(OUTPUT_DIR, exist_ok=True)

files = sorted(glob.glob(f"{INPUT_DIR}/*.png"))

print(f"Found {len(files)} images")

for idx, file in enumerate(files):

    img = Image.open(file)
    img = img.convert("RGB")

    # Resize to match Verilog expectations
    img = img.resize((256,256))

    out_file = f"{OUTPUT_DIR}/frame_{idx}.hex"

    with open(out_file, "w") as f:

        for y in range(256):
            for x in range(256):
                r,g,b = img.getpixel((x,y))
                f.write(f"{r:02x}{g:02x}{b:02x}\n")

    print(f"Converted: {file} → {out_file}")

print("All frames converted.")
