# 3D Printing - Ender-3 V3 SE

Command-line 3D printing workflow for the **Creality Ender-3 V3 SE** on macOS. Slice STL/OBJ files and prepare G-code for microSD card printing — all from the terminal.

## Setup

### Prerequisites

- macOS with [Homebrew](https://brew.sh)
- PrusaSlicer: `brew install --cask prusaslicer`

### Install

```bash
git clone https://github.com/nsgarv/3D-printing.git
cd 3D-printing
# Grab the community PrusaSlicer profile (optional, settings are embedded in print.sh)
git clone https://github.com/suchmememanyskill/PrusaSlicer-Ender3-v3-SE-Config.git
```

## Usage

```bash
./print.sh <model.stl> [quality] [filament]
```

| Option   | Values                              | Default  |
|----------|-------------------------------------|----------|
| quality  | `fine` \| `normal` \| `fast`        | `normal` |
| filament | `pla` \| `pla200` \| `pla220` \| `petg` \| `tpu` | `pla` |

### Examples

```bash
# Slice a model with default settings (normal quality, PLA 210°C)
./print.sh models/rubber_duck.obj

# Fast draft print
./print.sh models/calibration_cube.stl fast

# PETG with fine quality
./print.sh models/part.stl fine petg
```

The script will:
1. Slice the model with tuned Ender-3 V3 SE settings
2. Output G-code to the `gcode/` directory
3. Auto-detect a mounted SD card and show the copy command

### SD Card Workflow

1. Insert microSD card into your Mac
2. Run `./print.sh` to slice your model
3. Copy the G-code: `cp gcode/model.gcode /Volumes/SDCARD/`
4. Eject: `diskutil eject /Volumes/SDCARD`
5. Insert card into printer and print

## Printer Settings

**Creality Ender-3 V3 SE** specs used in the slicer profile:

| Parameter        | Value       |
|------------------|-------------|
| Bed size         | 220 x 220 mm |
| Max height       | 250 mm      |
| Nozzle           | 0.4 mm      |
| Firmware         | Marlin 2    |
| Filament         | 1.75 mm     |
| Retraction       | 1.4mm @ 40mm/s |
| Bed leveling     | Auto (restored via M420 S1) |

### G-code Features

- Smart start sequence: preheats nozzle to 150°C during homing to prevent oozing
- Auto bed leveling restore (M420 S1)
- Prime line before print
- Clean shutdown with bed presentation

## First Print Tips

- **Run auto-leveling** on the printer before your first print
- **Z-offset** is critical — typical range is -1.0 to -2.5mm. Adjust during first layer until filament is squished flat onto the bed
- **Clean the bed** with isopropyl alcohol before printing
- A **glue stick** helps with adhesion if the bed surface alone isn't enough
- **SD card must be FAT32** — reformat with `diskutil eraseDisk FAT32 3DPRINT MBRFormat /dev/diskN`

## Models

The `models/` directory contains STL/OBJ files ready to slice:

- `calibration_cube.stl` — 20mm XYZ calibration cube
- `rubber_duck.obj` — Classic rubber duck (~47mm tall)

## License

Print script and configs: MIT. Individual 3D models have their own licenses (see model sources).
