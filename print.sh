#!/bin/bash
#
# Ender-3 V3 SE Print Helper
# Slices STL files with PrusaSlicer CLI using tuned Ender-3 V3 SE settings.
# Produces G-code ready for microSD card printing.
#
# Usage:
#   ./print.sh <stl_file_or_url> [quality] [filament]
#
# Quality:  fine | normal | fast         (default: normal)
# Filament: pla | pla200 | pla220 | petg | tpu  (default: pla)
#
# Examples:
#   ./print.sh model.stl
#   ./print.sh model.stl fast pla
#   ./print.sh https://example.com/model.stl normal petg
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SLICER="/Applications/PrusaSlicer.app/Contents/MacOS/PrusaSlicer"
OUTPUT_DIR="$SCRIPT_DIR/gcode"
STL_DIR="$SCRIPT_DIR/models"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'

mkdir -p "$OUTPUT_DIR" "$STL_DIR"

# --- Argument parsing ---
INPUT="${1:-}"
QUALITY="${2:-normal}"
FILAMENT="${3:-pla}"

if [ -z "$INPUT" ]; then
    echo -e "${YELLOW}Ender-3 V3 SE Print Helper${NC}"
    echo ""
    echo "Usage: ./print.sh <stl_file_or_url> [quality] [filament]"
    echo ""
    echo "  Quality:  fine | normal | fast"
    echo "  Filament: pla | pla200 | pla220 | petg | tpu"
    echo ""
    echo "Examples:"
    echo "  ./print.sh models/benchy.stl"
    echo "  ./print.sh models/benchy.stl fast"
    echo "  ./print.sh https://example.com/model.stl normal petg"
    exit 1
fi

# --- Quality settings ---
case "$QUALITY" in
    fine|slow)
        LAYER_HEIGHT=0.16; PERIMETERS=3; INFILL_DENSITY="15%"
        PERIM_SPEED=60; INFILL_SPEED=120; EXT_PERIM_SPEED=40
        FIRST_LAYER_SPEED=15; SOLID_INFILL_SPEED=120
        QUALITY_LABEL="Fine (0.16mm layers)"
        ;;
    normal|medium)
        LAYER_HEIGHT=0.20; PERIMETERS=2; INFILL_DENSITY="10%"
        PERIM_SPEED=90; INFILL_SPEED=180; EXT_PERIM_SPEED=60
        FIRST_LAYER_SPEED=20; SOLID_INFILL_SPEED=180
        QUALITY_LABEL="Normal (0.20mm layers)"
        ;;
    fast|draft)
        LAYER_HEIGHT=0.24; PERIMETERS=2; INFILL_DENSITY="10%"
        PERIM_SPEED=120; INFILL_SPEED=200; EXT_PERIM_SPEED=80
        FIRST_LAYER_SPEED=20; SOLID_INFILL_SPEED=200
        QUALITY_LABEL="Fast (0.24mm layers)"
        ;;
    *)
        echo -e "${RED}Unknown quality: $QUALITY (use fine|normal|fast)${NC}"; exit 1 ;;
esac

# --- Filament settings ---
case "$FILAMENT" in
    pla|pla210)
        NOZZLE_TEMP=210; FIRST_LAYER_TEMP=215; BED_TEMP=60; FIRST_BED_TEMP=60
        FAN_SPEED=100; FILAMENT_LABEL="PLA (210/60°C)"
        ;;
    pla200)
        NOZZLE_TEMP=200; FIRST_LAYER_TEMP=205; BED_TEMP=60; FIRST_BED_TEMP=60
        FAN_SPEED=100; FILAMENT_LABEL="PLA (200/60°C)"
        ;;
    pla220)
        NOZZLE_TEMP=220; FIRST_LAYER_TEMP=225; BED_TEMP=60; FIRST_BED_TEMP=60
        FAN_SPEED=100; FILAMENT_LABEL="PLA (220/60°C)"
        ;;
    petg|petg240)
        NOZZLE_TEMP=240; FIRST_LAYER_TEMP=240; BED_TEMP=75; FIRST_BED_TEMP=75
        FAN_SPEED=50; FILAMENT_LABEL="PETG (240/75°C)"
        ;;
    tpu|tpu220)
        NOZZLE_TEMP=220; FIRST_LAYER_TEMP=220; BED_TEMP=50; FIRST_BED_TEMP=50
        FAN_SPEED=70; FILAMENT_LABEL="TPU (220/50°C)"
        ;;
    *)
        echo -e "${RED}Unknown filament: $FILAMENT (use pla|pla200|pla220|petg|tpu)${NC}"; exit 1 ;;
esac

# --- Download if URL ---
STL_FILE="$INPUT"
if [[ "$INPUT" == http* ]]; then
    FILENAME=$(basename "$INPUT" | sed 's/[?#].*//')
    [[ "$FILENAME" != *.stl && "$FILENAME" != *.STL ]] && FILENAME="${FILENAME}.stl"
    STL_FILE="$STL_DIR/$FILENAME"
    echo -e "${BLUE}Downloading: $INPUT${NC}"
    curl -L -o "$STL_FILE" "$INPUT" 2>&1 | tail -1
    echo -e "${GREEN}Saved to: $STL_FILE${NC}"
elif [ ! -f "$STL_FILE" ]; then
    [ -f "$STL_DIR/$STL_FILE" ] && STL_FILE="$STL_DIR/$STL_FILE"
    [ ! -f "$STL_FILE" ] && { echo -e "${RED}File not found: $STL_FILE${NC}"; exit 1; }
fi

# --- Output filename (SD-card safe: Latin, numbers, max 20 chars) ---
BASENAME=$(basename "$STL_FILE" .stl)
BASENAME=$(basename "$BASENAME" .STL)
SAFE_NAME=$(echo "$BASENAME" | sed 's/[^a-zA-Z0-9_-]/_/g' | cut -c1-20)
GCODE_FILE="$OUTPUT_DIR/${SAFE_NAME}.gcode"

# --- Write G-code files for Ender-3 V3 SE ---
# From community profile: heats bed first, homes, restores bed leveling,
# then heats nozzle at purge position to avoid oozing.
TMPDIR_GCODE=$(mktemp -d)

cat > "$TMPDIR_GCODE/start.gcode" <<STARTEOF
G90 ; use absolute coordinates
M83 ; extruder relative mode
M104 S150 ; set temporary nozzle temp to prevent oozing during homing
M140 S${FIRST_BED_TEMP} ; set final bed temp
M190 S${FIRST_BED_TEMP} ; wait for bed temp to stabilize
M220 S100 ;Reset Feedrate
M221 S100 ;Reset Flowrate
G28 ; home all axis and restore leveling
M420 S1 ; restore bed leveling
G1 X2.0 Y10 F3000
G1 Z0.28 F240
M104 S${FIRST_LAYER_TEMP} ; set final nozzle temp
M109 S${FIRST_LAYER_TEMP} ; wait for nozzle temp to stabilize
G1 X2 Y30 E2 F1200 ; prime line
G92 E0
STARTEOF

cat > "$TMPDIR_GCODE/end.gcode" <<ENDEOF
G91 ; Set all axis to relative
G1 E-1 ; Retract a little
G1 E-1 Z0.2 F240 ; Retract more and raise Z
G1 X5 Y5 F1000 ; Move out of the melt zone
G1 Z10 F240 ; Move Z up
G90 ; Set all axis to absolute
G1 X0 Y220 F3000 ; Present print
M220 S100 ; Reset feedrate percentage
M140 S0 ; turn off heatbed
M104 S0 ; turn off temperature
M107 ; turn off fan
M84 X Y E ; disable motors
ENDEOF

START_GCODE=$(cat "$TMPDIR_GCODE/start.gcode")
END_GCODE=$(cat "$TMPDIR_GCODE/end.gcode")
LAYER_GCODE=";AFTER_LAYER_CHANGE\nG92 E0"

echo ""
echo -e "${YELLOW}=== Ender-3 V3 SE Slicer ===${NC}"
echo -e "  Model:    ${GREEN}$(basename "$STL_FILE")${NC}"
echo -e "  Quality:  ${GREEN}$QUALITY_LABEL${NC}"
echo -e "  Filament: ${GREEN}$FILAMENT_LABEL${NC}"
echo -e "  Output:   ${GREEN}$GCODE_FILE${NC}"
echo ""
echo -e "${BLUE}Slicing...${NC}"

# Write a full config .ini that PrusaSlicer can load reliably
CONFIG_FILE="$TMPDIR_GCODE/ender3v3se.ini"
cat > "$CONFIG_FILE" <<CFGEOF
# Ender-3 V3 SE config for PrusaSlicer CLI
gcode_flavor = marlin2
bed_shape = 0x0,220x0,220x220,0x220
nozzle_diameter = 0.4
layer_height = ${LAYER_HEIGHT}
first_layer_height = 0.2
perimeters = ${PERIMETERS}
top_solid_layers = 4
bottom_solid_layers = 4
fill_density = ${INFILL_DENSITY}
fill_pattern = cubic
perimeter_speed = ${PERIM_SPEED}
external_perimeter_speed = ${EXT_PERIM_SPEED}
infill_speed = ${INFILL_SPEED}
solid_infill_speed = ${SOLID_INFILL_SPEED}
first_layer_speed = ${FIRST_LAYER_SPEED}
travel_speed = 150
temperature = ${NOZZLE_TEMP}
first_layer_temperature = ${FIRST_LAYER_TEMP}
bed_temperature = ${BED_TEMP}
first_layer_bed_temperature = ${FIRST_BED_TEMP}
retract_length = 1.4
retract_speed = 40
deretract_speed = 40
retract_lift = 0.2
extrusion_width = 0.44
first_layer_extrusion_width = 0.42
external_perimeter_extrusion_width = 0.42
max_print_height = 250
skirts = 2
skirt_distance = 3
skirt_height = 2
min_fan_speed = ${FAN_SPEED}
max_fan_speed = ${FAN_SPEED}
disable_fan_first_layers = 3
fan_always_on = 1
cooling = 1
use_relative_e_distances = 1
wipe = 1
before_layer_gcode = ;AFTER_LAYER_CHANGE\nG92 E0\n
start_gcode = G90 ; use absolute coordinates\nM83 ; extruder relative mode\nM104 S150 ; preheat nozzle to prevent oozing\nM140 S${FIRST_BED_TEMP} ; set bed temp\nM190 S${FIRST_BED_TEMP} ; wait for bed\nM220 S100 ;Reset Feedrate\nM221 S100 ;Reset Flowrate\nG28 ; home all axis\nM420 S1 ; restore bed leveling\nG1 X2.0 Y10 F3000\nG1 Z0.28 F240\nM104 S${FIRST_LAYER_TEMP} ; set nozzle temp\nM109 S${FIRST_LAYER_TEMP} ; wait for nozzle\nG1 X2 Y30 E2 F1200 ; prime line\nG92 E0
end_gcode = G91 ; relative\nG1 E-1 ; retract\nG1 E-1 Z0.2 F240\nG1 X5 Y5 F1000\nG1 Z10 F240\nG90 ; absolute\nG1 X0 Y220 F3000 ; present print\nM220 S100\nM140 S0 ; bed off\nM104 S0 ; nozzle off\nM107 ; fan off\nM84 X Y E ; disable motors
CFGEOF

"$SLICER" \
    --load "$CONFIG_FILE" \
    --export-gcode \
    --output "$GCODE_FILE" \
    "$STL_FILE" 2>&1

rm -rf "$TMPDIR_GCODE"

if [ -f "$GCODE_FILE" ]; then
    SIZE=$(du -h "$GCODE_FILE" | cut -f1)
    LINES=$(wc -l < "$GCODE_FILE")
    echo ""
    echo -e "${GREEN}=== Slicing Complete ===${NC}"
    echo -e "  G-code file: $GCODE_FILE"
    echo -e "  File size:   $SIZE"
    echo -e "  Lines:       $LINES"
    echo ""

    # Check for mounted volumes that might be SD cards
    SD_CARDS=$(ls -d /Volumes/*/ 2>/dev/null | grep -iv "Macintosh\|Recovery\|Preboot\|Data " || true)
    if [ -n "$SD_CARDS" ]; then
        echo -e "${YELLOW}Detected volumes (possible SD card):${NC}"
        while IFS= read -r CARD; do
            CARD_NAME=$(basename "$CARD")
            echo -e "  - $CARD_NAME"
        done <<< "$SD_CARDS"
        echo ""
        echo -e "Copy to SD card:"
        while IFS= read -r CARD; do
            echo -e "  ${BLUE}cp \"$GCODE_FILE\" \"${CARD}\"${NC}"
        done <<< "$SD_CARDS"
    else
        echo -e "${YELLOW}No SD card detected.${NC}"
        echo -e "Insert your microSD card, then run:"
        echo -e "  ${BLUE}cp \"$GCODE_FILE\" /Volumes/<SDCARD>/${NC}"
    fi
    echo ""
    echo -e "Then insert the card into your Ender-3 V3 SE and select the file to print!"
else
    echo -e "${RED}Slicing failed.${NC}"
    exit 1
fi
