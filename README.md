# CRT Screen

Display cmatrix full-screen on a Panasonic CT-10R10R (11" NTSC CRT) via Raspberry Pi composite video output. No letterboxing, no desktop, just falling green characters.

## Hardware

- **Pi:** Raspberry Pi Model B (original, 2011) with dedicated yellow RCA composite jack
- **TV:** Panasonic CT-10R10R -- 11" NTSC CRT with composite video + mono audio RCA inputs
- **Cable:** Standard RCA video cable (yellow to yellow)
- **OS:** Raspberry Pi OS Lite (Bullseye, 32-bit)

## Quick Start

1. Flash Raspberry Pi OS Lite (32-bit) to SD card
2. Enable SSH: `touch /boot/ssh`
3. Configure WiFi or connect Ethernet, boot the Pi, SSH in
4. Clone and run setup:

```
git clone https://github.com/nicho/crt-screen.git
cd crt-screen
sudo ./setup.sh
```

5. Connect to Tailscale for remote access:

```
sudo tailscale up --ssh
```

6. Reboot:

```
sudo reboot
```

7. After reboot, tune overscan if the image doesn't fill the screen:

```
ssh nicho@crt
sudo ~/crt-screen/overscan-tuner.sh
```

## What setup.sh Does

- Configures `/boot/config.txt` for NTSC composite output at 720x480
- Forces composite even if HDMI is plugged in
- Disables overscan compensation (fills the screen)
- Sets console font to Terminus 8x16 (90 columns x 30 rows)
- Installs cmatrix and runs it on tty1 via systemd (replaces login prompt)
- Disables screen blanking and cursor
- Sets hostname to `crt`
- Enables SSH
- Installs Tailscale for remote access

## Remote Access

After setup, the Pi is reachable via Tailscale:

```
ssh nicho@crt
```

## Customization

### cmatrix Options

Edit the service file to change cmatrix flags:

```
sudo systemctl edit cmatrix-tty1.service
```

Or edit `/etc/systemd/system/cmatrix-tty1.service` directly, then `sudo systemctl daemon-reload && sudo systemctl restart cmatrix-tty1.service`.

Flags:
- `-C green|red|blue|yellow|white|magenta|cyan` -- color
- `-b` / `-B` -- bold on/off
- `-a` -- async scroll (variable speed falling)
- `-s` -- screensaver mode (exits on keypress, auto-restarts)
- `-u N` -- update delay (2=fast, 9=slow, default 4)

### Console Font

Edit `/etc/default/console-setup`:
- `8x16` -- default, 90x30 grid
- `6x12` -- denser matrix (120x40)
- `8x14` -- slightly more rows

Then run `sudo setupcon --force` and reboot.

## Troubleshooting

- **No picture:** Check RCA cable is plugged into the yellow composite input on the TV. Ensure Pi is powered and booted.
- **Black borders (letterboxing):** Run `sudo ./overscan-tuner.sh` to adjust. Use negative overscan values to push the image outward.
- **Image edges cut off:** Run overscan tuner, increase values for the affected edges.
- **Rolling/scrambled picture:** Verify `sdtv_mode=0` in config.txt (NTSC). If PAL TV, change to `sdtv_mode=2`.
- **cmatrix not running:** `sudo systemctl status cmatrix-tty1.service`
- **Screen goes blank after inactivity:** Check `consoleblank=0` is in `/boot/cmdline.txt`

## Uninstall

```
sudo ./uninstall.sh
sudo reboot
```

Restores original config.txt and cmdline.txt from backups. Tailscale and SSH are left in place.
