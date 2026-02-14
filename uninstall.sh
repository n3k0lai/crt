#!/usr/bin/env bash
# uninstall.sh - Reverse all crt-screen setup changes

set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "Run as root: sudo $0"; exit 1; }

BACKUP_SUFFIX=".crt-screen-backup"

# Detect config path
if [[ -d /boot/firmware ]] && [[ -f /boot/firmware/config.txt ]]; then
    BOOT_DIR="/boot/firmware"
else
    BOOT_DIR="/boot"
fi

echo "=== CRT Screen Uninstall ==="
echo ""

# Stop and disable cmatrix service
if systemctl is-active cmatrix-tty1.service &>/dev/null; then
    systemctl stop cmatrix-tty1.service
    echo "[*] Stopped cmatrix-tty1.service"
fi

if systemctl is-enabled cmatrix-tty1.service &>/dev/null; then
    systemctl disable cmatrix-tty1.service
    echo "[*] Disabled cmatrix-tty1.service"
fi

rm -f /etc/systemd/system/cmatrix-tty1.service

# Re-enable getty on tty1
systemctl enable getty@tty1.service 2>/dev/null || true
echo "[*] Re-enabled getty@tty1.service"

# Restore config.txt backup
if [[ -f "${BOOT_DIR}/config.txt${BACKUP_SUFFIX}" ]]; then
    cp "${BOOT_DIR}/config.txt${BACKUP_SUFFIX}" "${BOOT_DIR}/config.txt"
    echo "[*] Restored ${BOOT_DIR}/config.txt from backup"
else
    echo "[!] No config.txt backup found"
fi

# Restore cmdline.txt backup
if [[ -f "${BOOT_DIR}/cmdline.txt${BACKUP_SUFFIX}" ]]; then
    cp "${BOOT_DIR}/cmdline.txt${BACKUP_SUFFIX}" "${BOOT_DIR}/cmdline.txt"
    echo "[*] Restored ${BOOT_DIR}/cmdline.txt from backup"
else
    echo "[!] No cmdline.txt backup found"
fi

systemctl daemon-reload

echo ""
echo "[*] Uninstall complete. Reboot to restore original video output."
echo "    sudo reboot"
echo ""
echo "Note: Tailscale and SSH were left in place for remote access."
