#!/usr/bin/env bash
# overscan-tuner.sh - Interactive overscan tuning for CRT
# Run over SSH after initial setup + reboot

set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "Run as root: sudo $0"; exit 1; }

# Detect config path
if [[ -d /boot/firmware ]] && [[ -f /boot/firmware/config.txt ]]; then
    CONFIG_TXT="/boot/firmware/config.txt"
else
    CONFIG_TXT="/boot/config.txt"
fi

# Parse current overscan value from config.txt
get_overscan() {
    grep "^${1}=" "$CONFIG_TXT" 2>/dev/null | tail -1 | cut -d= -f2 | tr -d ' '
}

# Update overscan value in config.txt
set_overscan() {
    sed -i "s/^${1}=.*/${1}=${2}/" "$CONFIG_TXT"
}

# Show test pattern on tty1
show_test_pattern() {
    # Stop cmatrix temporarily
    systemctl stop cmatrix-tty1.service 2>/dev/null || true

    # Draw border pattern on tty1
    cat > /tmp/crt-test-pattern.sh << 'PATTERN'
#!/bin/bash
export TERM=linux
clear >/dev/tty1
COLS=$(stty -a </dev/tty1 2>/dev/null | grep -oP 'columns \K\d+' || echo 80)
ROWS=$(stty -a </dev/tty1 2>/dev/null | grep -oP 'rows \K\d+' || echo 24)

{
    # Top border
    printf '%*s' "$COLS" '' | tr ' ' '#'
    # Middle rows
    for ((i=2; i<ROWS; i++)); do
        printf '#'
        if [[ $i -eq $((ROWS/2)) ]]; then
            msg="OVERSCAN TEST"
            pad=$(( (COLS - 2 - ${#msg}) / 2 ))
            printf '%*s%s%*s' "$pad" '' "$msg" "$((COLS - 2 - pad - ${#msg}))" ''
        elif [[ $i -eq $((ROWS/2 + 1)) ]]; then
            msg="# border should touch screen edges"
            pad=$(( (COLS - 2 - ${#msg}) / 2 ))
            printf '%*s%s%*s' "$pad" '' "$msg" "$((COLS - 2 - pad - ${#msg}))" ''
        else
            printf '%*s' "$((COLS - 2))" ''
        fi
        printf '#'
    done
    # Bottom border
    printf '%*s' "$COLS" '' | tr ' ' '#'
} >/dev/tty1

# Hold pattern
sleep infinity
PATTERN
    chmod +x /tmp/crt-test-pattern.sh
    /tmp/crt-test-pattern.sh &
    TEST_PID=$!
}

# Clean up test pattern
stop_test_pattern() {
    kill "$TEST_PID" 2>/dev/null || true
    rm -f /tmp/crt-test-pattern.sh
}

# --- Main ---

OL=$(get_overscan overscan_left)
OR=$(get_overscan overscan_right)
OT=$(get_overscan overscan_top)
OB=$(get_overscan overscan_bottom)

OL="${OL:-0}"
OR="${OR:-0}"
OT="${OT:-0}"
OB="${OB:-0}"

echo "=== CRT Overscan Tuner ==="
echo ""
echo "Current overscan values:"
echo "  Left:   ${OL}"
echo "  Right:  ${OR}"
echo "  Top:    ${OT}"
echo "  Bottom: ${OB}"
echo ""
echo "A test pattern will appear on your CRT."
echo "The # border should touch all edges of the screen."
echo ""
echo "  - If an edge is CUT OFF: increase that value"
echo "  - If there is a BLACK BORDER: decrease that value (use negative)"
echo ""
echo "Note: Changes require a reboot to take effect."
echo ""

show_test_pattern

trap stop_test_pattern EXIT

while true; do
    echo ""
    echo "Current: left=${OL}  right=${OR}  top=${OT}  bottom=${OB}"
    echo "Adjust: (l)eft  (r)ight  (t)op  (b)ottom  (s)ave+quit  (q)uit"
    read -r -p "> " choice

    case "$choice" in
        l)
            read -r -p "  overscan_left [${OL}]: " val
            OL="${val:-$OL}"
            ;;
        r)
            read -r -p "  overscan_right [${OR}]: " val
            OR="${val:-$OR}"
            ;;
        t)
            read -r -p "  overscan_top [${OT}]: " val
            OT="${val:-$OT}"
            ;;
        b)
            read -r -p "  overscan_bottom [${OB}]: " val
            OB="${val:-$OB}"
            ;;
        s)
            set_overscan overscan_left "$OL"
            set_overscan overscan_right "$OR"
            set_overscan overscan_top "$OT"
            set_overscan overscan_bottom "$OB"
            echo ""
            echo "Saved: left=${OL}  right=${OR}  top=${OT}  bottom=${OB}"
            echo "Reboot to apply: sudo reboot"
            echo "Run this script again after reboot to continue tuning."
            break
            ;;
        q)
            echo "Quit without saving."
            break
            ;;
        *)
            echo "Invalid choice."
            ;;
    esac
done

# Restart cmatrix
stop_test_pattern
systemctl start cmatrix-tty1.service 2>/dev/null || true
