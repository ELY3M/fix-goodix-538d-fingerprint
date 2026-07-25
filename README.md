# Goodix 27c6:538d Fingerprint Fix for Ubuntu 22/24/26

Enable the **Goodix 27c6:538d** fingerprint sensor on Ubuntu 26.04 LTS (and derivatives).

## Elys Changes  
I tried several different goodix driver repos till I found this repo here https://github.com/lbssousa/libfprint   
that 100% worked for me.    

## The Problem

Your laptop has a fingerprint sensor (`27c6:538d` — Shenzhen Goodix) but the option doesn't show up in **Settings → Users** and `fprintd-list` says "No devices available."

This happens because the Goodix 27c6:538d sensor uses a **TLS protocol** that isn't supported by Ubuntu's stock `libfprint` package. Stock libfprint only has a `goodixmoc` (Match-on-Chip) driver, which doesn't speak the right protocol for this sensor.

## The Fix

This script builds and installs a custom `libfprint` from the [lbssousa/libfprint](https://github.com/lbssousa/libfprint) fork, which includes a **dedicated goodixtls53xd driver** for the 27c6:538d sensor.

### What the script does:

1. Installs build dependencies (meson, ninja, dev libraries)
2. Clones the lbssousa libfprint fork with the goodixtls53xd driver
3. Builds it with GCC 14 compatibility flags
4. Installs the custom `libfprint-2.so` to `/usr/lib`
5. Updates systemd hwdb and triggers udev
6. Restarts `fprintd` service
7. Verifies the sensor is detected

## Quick Start

```bash
# 1. Download the script
wget https://raw.githubusercontent.com/ELY3M/Goodix-27c6-538d-Fingerprint-Fix-for-Ubuntu22-24/master/fix-goodix-538d-fingerprint.sh

# 2. Make it executable
chmod +x fix-goodix-538d-fingerprint.sh

# 3. Run it (takes ~2-3 minutes, needs internet)
sudo ./fix-goodix-538d-fingerprint.sh

# 4. Enroll your fingerprint
fprintd-enroll

# 5. Test it
fprintd-verify

# 6. Enable in Settings → Users → Fingerprint Login
```

<!-- ## ⚠️ The Matching Threshold Fix (Important)

The stock driver sets `bz3_threshold = 24` in the Bozorth3 matcher. This value is **too permissive** — it causes the sensor to accept **any fingerprint**, making authentication useless.

We found this the hard way: after the initial fix, the sensor unlocked for every finger, not just the enrolled one.

The solution was raising the threshold:

| Threshold | Behavior |
|-----------|----------|
| **24** (stock) | Opens for ANY finger — security hole |
| **30** (our fix) | Rejects wrong fingers, accepts your enrolled finger |
| **40+** (too strict) | Rejects even the enrolled finger — unusable |

**30 is the sweet spot.** It reliably recognizes your enrolled finger while rejecting non-enrolled ones. -->

## Enrollment Tips

The 27c6:538d sensor is a **PRESS** sensor (not swipe):

- Place your finger flat on the sensor
- Hold still until prompted to lift
- Lift and repeat from slightly different angles
- Try different fingers if one doesn't work
- Clean the sensor surface if enrollment keeps failing
- If you get "retry scan" repeatedly, adjust pressure or finger position

## If It Stops Working After an Update

Ubuntu's package manager (apt) may overwrite the custom libfprint during system updates. If the sensor stops working:

```bash
# Just re-run the fix
sudo ./fix-goodix-538d-fingerprint.sh
```

The script is **idempotent** — safe to run multiple times.

## How It Works (Technical Details)

### Driver Architecture

The lbssousa fork's contains the following driver files under `libfprint/drivers/goodixtls/`:

| File | Purpose |
|------|---------|
| `goodix53xd.c` / `goodix53xd.h` | Main driver for 53XD devices (including 27c6:538d) |
| `goodix52xd.c` / `goodix52xd.h` | Driver for 52XD devices (27c6:521d etc.) |
| `goodix511.c` / `goodix511.h` | Driver for 5110 devices |
| `goodixtls.c` / `goodixtls.h` | TLS transport layer |
| `goodix_proto.c` / `goodix_proto.h` | Goodix protocol encoding/decoding |
| `goodix.c` / `goodix.h` | Shared driver utilities |

### Device ID Table

From `goodix53xd.h`:

```c
static const FpIdEntry id_table[] = {
    {.vid = 0x27c6, .pid = 0x538d},
    {.vid = 0, .pid = 0, .driver_data = 0},
};
```

### Firmware

The driver expects firmware version `GF5298_GM168SEC_APP_13016` on the sensor. This is the stock firmware — **no custom firmware flashing required**.

### Activation Flow

1. Enable chip
2. NOP handshake
3. Check firmware version
4. Verify Preset PSK
5. Reset device
6. Read OTP
7. Upload MCU configuration
8. Establish TLS connection
9. Ready for image capture

## Platform Support

- **Ubuntu 26.04 LTS** (tested and confirmed working on Dell Inspiron 7506 2-in-1)
- Should work on Ubuntu 22.04+ and derivatives (Pop!_OS, Linux Mint, etc.)
- Other distros: build manually using meson (the script is Ubuntu-specific)

## Credits

This fix is based on the work of many people in the Linux fingerprint community:

- **[MohamedAladdin/Goodix-27c6-538d-Fingerprint-Fix-for-Ubuntu22-24](https://github.com/MohamedAladdin/Goodix-27c6-538d-Fingerprint-Fix-for-Ubuntu22-24)** — Thanks to this guy for the sh file to help build and install the driver
- **[lbssousa/libfprint](https://github.com/lbssousa/libfprint)** — the fork with the 53xd driver
- **[barsikus007/libfprint](https://github.com/barsikus007/libfprint)** (merge/upstream-1.94.9) — updated merge with upstream 1.94.9
- **[goodix-fp-linux-dev](https://github.com/goodix-fp-linux-dev)** — reverse engineering the Goodix TLS protocol
- **[mpi3d/goodix-fp-dump](https://github.com/goodix-fp-linux-dev/goodix-fp-dump)** — firmware dumping tools
- **[KonScanner/fix-goodix-fingerprint.sh](https://gist.github.com/KonScanner/4935b01ae8723a556b27cac52d06592e)** — inspiration for the automated approach

## License

MIT

## Related Devices

This driver may also work with other Goodix 53XD sensors. Check your USB ID:

```bash
lsusb | grep 27c6
```

If you have a different PID (e.g., `27c6:521d`, `27c6:5395`, `27c6:5110`), you may need to modify the `id_table` in `goodix53xd.h` to add your device.
