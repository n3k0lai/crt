#!/usr/bin/env bash
# setup.sh - Configure Raspberry Pi for CRT cmatrix display
# Target: Pi Model B (original) -> Panasonic CT-10R10R (NTSC)
# Idempotent: safe to run multiple times

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_SUFFIX=".crt-screen-backup"
BEGIN_MARKER="# --- BEGIN CRT-SCREEN CONFIG ---"
END_MARKER="# --- END CRT-SCREEN CONFIG ---"

# --- Helpers ---

info()  { echo "[*] $*"; }
warn()  { echo "[!] $*" >&2; }
error() { echo "[ERROR] $*" >&2; exit 1; }

check_root() {
    [[ $EUID -eq 0 ]] || error "Run as root: sudo $0"
}

detect_boot_dir() {
    if [[ -d /boot/firmware ]] && [[ -f /boot/firmware/config.txt ]]; then
        BOOT_DIR="/boot/firmware"
    else
        BOOT_DIR="/boot"
    fi
    CONFIG_TXT="${BOOT_DIR}/config.txt"
    CMDLINE_TXT="${BOOT_DIR}/cmdline.txt"
    info "Boot directory: ${BOOT_DIR}"
}

# --- Backup ---

backup_file() {
    local file="$1"
    if [[ -f "$file" ]] && [[ ! -f "${file}${BACKUP_SUFFIX}" ]]; then
        cp "$file" "${file}${BACKUP_SUFFIX}"
        info "Backed up ${file}"
    fi
}

# --- config.txt ---

write_config_block() {
    # Remove existing managed block if present
    if grep -q "$BEGIN_MARKER" "$CONFIG_TXT" 2>/dev/null; then
        sed -i "/${BEGIN_MARKER}/,/${END_MARKER}/d" "$CONFIG_TXT"
        info "Removed previous CRT config block"
    fi

    # Comment out hdmi_force_hotplug if set outside our block
    if grep -q "^hdmi_force_hotplug=1" "$CONFIG_TXT" 2>/dev/null; then
        sed -i 's/^hdmi_force_hotplug=1/#hdmi_force_hotplug=1  # disabled by crt-screen/' "$CONFIG_TXT"
        info "Disabled existing hdmi_force_hotplug=1"
    fi

    # Handle Bookworm KMS driver - add composite support
    if grep -q "^dtoverlay=vc4-kms-v3d" "$CONFIG_TXT" 2>/dev/null; then
        if ! grep -q "^dtoverlay=vc4-kms-v3d,composite" "$CONFIG_TXT" 2>/dev/null; then
            sed -i 's/^dtoverlay=vc4-kms-v3d$/dtoverlay=vc4-kms-v3d,composite/' "$CONFIG_TXT"
            info "Added composite support to KMS driver overlay"
        fi
    fi

    # Append config block
    cat >> "$CONFIG_TXT" << 'EOF'

# --- BEGIN CRT-SCREEN CONFIG ---
# CRT Screen: NTSC composite video for Panasonic CT-10R10R

# Force composite output (ignore HDMI even if plugged in)
hdmi_ignore_hotplug=1
enable_tvout=1

# NTSC standard, 4:3 aspect ratio
sdtv_mode=0
sdtv_aspect=1

# Disable firmware overscan compensation (no black borders)
disable_overscan=1

# Per-edge overscan tuning (adjust with overscan-tuner.sh)
overscan_left=0
overscan_right=0
overscan_top=0
overscan_bottom=0

# Framebuffer matches NTSC native resolution
framebuffer_width=720
framebuffer_height=480

# Minimal GPU memory (console-only, no desktop)
gpu_mem=16
# --- END CRT-SCREEN CONFIG ---
EOF

    info "Wrote composite video config to ${CONFIG_TXT}"
}

# --- cmdline.txt ---

write_cmdline_params() {
    local params=("consoleblank=0" "vt.global_cursor_default=0" "logo.nologo" "quiet")
    local changed=false

    for param in "${params[@]}"; do
        if ! grep -q "$param" "$CMDLINE_TXT" 2>/dev/null; then
            # cmdline.txt is a single line - append to end
            sed -i "s/$/ ${param}/" "$CMDLINE_TXT"
            changed=true
        fi
    done

    if $changed; then
        info "Added kernel parameters to ${CMDLINE_TXT}"
    else
        info "Kernel parameters already set"
    fi
}

# --- Packages ---

install_packages() {
    info "Updating package lists..."
    apt-get update -qq

    info "Installing cmatrix and console fonts..."
    apt-get install -y -qq cmatrix console-setup console-data openssh-server
}

# --- Console font ---

configure_console_font() {
    cp "${SCRIPT_DIR}/templates/console-setup" /etc/default/console-setup
    info "Configured console font: Terminus 8x16"

    # Apply immediately if possible
    if command -v setupcon &>/dev/null; then
        setupcon --force 2>/dev/null || true
    fi
}

# --- cmatrix systemd service ---

install_cmatrix_service() {
    cp "${SCRIPT_DIR}/templates/cmatrix-tty1.service" /etc/systemd/system/

    systemctl daemon-reload
    systemctl disable getty@tty1.service 2>/dev/null || true
    systemctl enable cmatrix-tty1.service

    info "Installed cmatrix-tty1.service (replaces getty on tty1)"
}

# --- Hostname ---

set_hostname() {
    local target="crt"
    local current
    current="$(hostname)"

    if [[ "$current" != "$target" ]]; then
        hostnamectl set-hostname "$target"
        # Update /etc/hosts
        sed -i "s/${current}/${target}/g" /etc/hosts
        info "Hostname set to '${target}'"
    else
        info "Hostname already '${target}'"
    fi
}

# --- SSH ---

enable_ssh() {
    systemctl enable ssh
    systemctl start ssh 2>/dev/null || true

    # Ensure boot marker exists for future boots
    touch "${BOOT_DIR}/ssh" 2>/dev/null || true

    info "SSH enabled"
}

# --- Tailscale ---

install_tailscale() {
    if command -v tailscale &>/dev/null; then
        info "Tailscale already installed"
    else
        info "Installing Tailscale..."
        curl -fsSL https://tailscale.com/install.sh | sh
    fi

    systemctl enable tailscaled
    systemctl start tailscaled 2>/dev/null || true

    info "Tailscale daemon enabled"
}

# --- Screen blanking prevention ---

disable_screen_blanking() {
    # Belt-and-suspenders: setterm in addition to kernel params
    if command -v setterm &>/dev/null; then
        setterm -blank 0 -powerdown 0 2>/dev/null || true
    fi
}

# --- Main ---

main() {
    check_root
    detect_boot_dir

    info "=== CRT Screen Setup ==="
    info "Target: Raspberry Pi -> Panasonic CT-10R10R (NTSC composite)"
    echo ""

    # Backups
    backup_file "$CONFIG_TXT"
    backup_file "$CMDLINE_TXT"

    # Video configuration
    write_config_block
    write_cmdline_params

    # Packages
    install_packages

    # Console
    configure_console_font
    disable_screen_blanking

    # cmatrix service
    install_cmatrix_service

    # Hostname
    set_hostname

    # Remote access
    enable_ssh
    install_tailscale

    echo ""
    info "============================================"
    info "  CRT Screen Setup Complete!"
    info "============================================"
    info "  Video:       NTSC 480i composite"
    info "  Framebuffer: 720x480"
    info "  Font:        Terminus 8x16 (90x30)"
    info "  Auto-start:  cmatrix on tty1"
    info "  Hostname:    crt"
    info "  SSH:         enabled"
    info "  Tailscale:   installed"
    info ""
    info "  Next steps:"
    info "    1. Connect to Tailscale:"
    info "       sudo tailscale up --ssh"
    info "    2. Reboot:"
    info "       sudo reboot"
    info "    3. Tune overscan if needed (via SSH):"
    info "       sudo ./overscan-tuner.sh"
    info "============================================"
}

main "$@"
