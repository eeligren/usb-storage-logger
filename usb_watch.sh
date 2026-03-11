#!/bin/bash

# USB Storage Device Logger - Simple Polling Version
# Most reliable method - checks every second for new devices

LOG_FILE="${USB_LOG_FILE:-usb_storage_log.txt}"
CSV_FILE="${USB_CSV_FILE:-usb_storage_log.csv}"
XLS_FILE="${USB_XLS_FILE:-usb_storage_log.xls}"
CSV_HEADER="SERIAL_NUMBER,MODEL_NAME"

# Detect available tools
HAS_UDEVADM=false
HAS_SOFFICE=false
command -v udevadm >/dev/null 2>&1 && HAS_UDEVADM=true
command -v soffice >/dev/null 2>&1 && HAS_SOFFICE=true

touch "$LOG_FILE"

# Initialize CSV with header if needed
if [ ! -s "$CSV_FILE" ]; then
    echo "$CSV_HEADER" > "$CSV_FILE"
fi

# Sync CSV from LOG_FILE if LOG_FILE has entries not yet in CSV
log_lines=$(wc -l < "$LOG_FILE")
csv_lines=$(( $(wc -l < "$CSV_FILE") - 1 ))  # subtract header
if [ "$log_lines" -gt "$csv_lines" ] 2>/dev/null; then
    echo "$CSV_HEADER" > "$CSV_FILE"
    cat "$LOG_FILE" >> "$CSV_FILE"
fi

# Generate XLS from CSV using LibreOffice (fire-and-forget, only if available)
# Wraps values in ="..." so leading zeros are preserved as text in Excel
regenerate_xls() {
    if [ "$HAS_SOFFICE" = true ]; then
        local csv="$1"
        (
            local outdir xls_basename tmp_csv
            outdir=$(dirname "$csv")
            xls_basename=$(basename "$XLS_FILE" .xls)
            tmp_csv="$outdir/.$xls_basename.tmp.csv"
            {
                head -1 "$csv"
                tail -n +2 "$csv" | while IFS=',' read -r serial model; do
                    echo "=\"$serial\",=\"$model\""
                done
            } > "$tmp_csv"
            soffice --headless --convert-to xls --outdir "$outdir" "$tmp_csv" >/dev/null 2>&1
            mv "$outdir/.$xls_basename.tmp.xls" "$outdir/$xls_basename.xls" 2>/dev/null
            rm -f "$tmp_csv"
        ) &
    fi
}

# Generate initial XLS if LOG_FILE has data and LibreOffice is available
if [ -s "$LOG_FILE" ]; then
    regenerate_xls "$CSV_FILE"
fi

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${GREEN}═══════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  USB Storage Logger - POLLING MODE${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════${NC}"
echo -e "${BLUE}Log file:${NC} $LOG_FILE"
echo -e "${BLUE}CSV file:${NC} $CSV_FILE"
if [ "$HAS_SOFFICE" = true ]; then
    echo -e "${BLUE}XLS file:${NC} $XLS_FILE"
else
    echo -e "${YELLOW}XLS file:${NC} skipped (install LibreOffice for XLS export)"
fi
if [ "$HAS_UDEVADM" = true ]; then
    echo -e "${BLUE}udevadm:${NC}  available"
else
    echo -e "${YELLOW}udevadm:${NC}  not found (using sysfs only, serial detection may be limited)"
fi
echo -e "${YELLOW}Monitoring every second for USB drives...${NC}"
echo -e "${BLUE}Press Ctrl+C to stop${NC}"
echo ""

SESSION_COUNT=0
SEEN_DEVICES=()

# Function to check if device was seen before (in this session)
was_seen() {
    local serial=$1
    for seen in "${SEEN_DEVICES[@]}"; do
        if [ "$seen" = "$serial" ]; then
            return 0
        fi
    done
    return 1
}

# Continuous polling loop
while true; do
    # Check all block devices
    for device in /sys/block/sd*; do
        if [ ! -d "$device" ]; then
            continue
        fi

        devname=$(basename "$device")

        # Check if it's USB
        device_path=$(readlink -f "$device")
        if [[ "$device_path" != *"/usb"* ]]; then
            continue
        fi

        # Get device info
        serial=""
        model=""

        # Try to get serial from multiple sources
        if [ -f "$device/device/serial" ]; then
            serial=$(cat "$device/device/serial" 2>/dev/null | tr -d '[:space:]')
        fi

        if [ -z "$serial" ] && [ "$HAS_UDEVADM" = true ]; then
            serial=$(udevadm info --query=property --name="/dev/$devname" 2>/dev/null | grep "ID_SERIAL_SHORT=" | cut -d'=' -f2)
        fi

        if [ -z "$serial" ] && [ "$HAS_UDEVADM" = true ]; then
            serial=$(udevadm info --query=property --name="/dev/$devname" 2>/dev/null | grep "^ID_SERIAL=" | head -1 | cut -d'=' -f2)
        fi

        # Get model
        if [ -f "$device/device/model" ]; then
            model=$(cat "$device/device/model" 2>/dev/null | xargs)
        fi

        if [ -z "$model" ] && [ "$HAS_UDEVADM" = true ]; then
            model=$(udevadm info --query=property --name="/dev/$devname" 2>/dev/null | grep "ID_MODEL=" | cut -d'=' -f2)
        fi

        # Defaults
        [ -z "$serial" ] && serial="UNKNOWN_SERIAL_$devname"
        [ -z "$model" ] && model="UNKNOWN_MODEL"

        # Clean up
        serial=$(echo "$serial" | tr -d '[:space:]')
        model=$(echo "$model" | sed 's/[[:space:]]\+/_/g')

        # Check if we've seen this device in this session
        if was_seen "$serial"; then
            continue
        fi

        # Mark as seen
        SEEN_DEVICES+=("$serial")

        # Check if already in log file
        if grep -q "^$serial," "$LOG_FILE" 2>/dev/null; then
            echo -e "${YELLOW}[$(date '+%H:%M:%S')]${NC} Already in log: ${BLUE}$serial${NC} - $model"
            continue
        fi

        # NEW DEVICE - Log it!
        echo "$serial,$model" >> "$LOG_FILE"
        echo "$serial,$model" >> "$CSV_FILE"
        regenerate_xls "$CSV_FILE"
        SESSION_COUNT=$((SESSION_COUNT + 1))

        echo -e "${GREEN}[$(date '+%H:%M:%S')] ✓ NEW DEVICE #$SESSION_COUNT:${NC} ${BLUE}$serial${NC} - $model"
    done

    # Poll every second
    sleep 1
done
