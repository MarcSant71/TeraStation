# Buffalo TeraStation - Debian 12 RAID & Hardware Suite

[![Platform](https://img.shields.io/badge/Platform-Buffalo%20TeraStation%20TS5000%20%7C%20V--Series-blue.svg)](https://github.com/MarcSant71/TeraStation)
[![OS](https://img.shields.io/badge/OS-Debian%2012%20Bookworm%20(x86__64)-red.svg)](https://www.debian.org/)
[![Storage](https://img.shields.io/badge/Storage-MDADM%20RAID--5%20%2B%20LIO%20iSCSI-orange.svg)](https://raid.wiki.kernel.org/)
[![License](https://img.shields.io/badge/License-GPL%20v2%20%2F%20MIT-green.svg)](LICENSE)

A complete RAID management, SMART monitoring, hardware control, and iSCSI storage suite for the **Buffalo TeraStation Intel x86_64** appliance family running **vanilla Debian 12 Bookworm**, native Linux **MDADM RAID-5**, and **LIO iSCSI Target**.

---

## 1. Supported Hardware

* **Primary Reference Hardware:** **Buffalo TeraStation TS5800D (TS5800DN)**
  * **Chassis:** 8-Bay Hot-Swap SATA (3.0 Gbps backplane)
  * **Processor:** Intel Atom D2700 (2.13 GHz, 2 Cores / 4 Threads x86_64)
  * **Memory:** 2 GB DDR3 RAM
  * **Networking:** Dual Gigabit Ethernet (`enp3s0` / `enp4s0`, Intel 82574L / `e1000e`)
  * **Front Controller:** Renesas Microcontroller (MICON V2/V3) on `/dev/ttyS1` + 16x2 Character LCD with RGB Backlight
  * **Hardware Monitor:** ITE IT8721F SuperIO (thermal sensors and PWM fan control)

* **Compatible Hardware Family (Buffalo Intel x86_64):**
  * **TS5000 Series:** TS5200D (2 bays), TS5400D (4 bays), TS5400R (4 bays Rackmount), TS5600D (6 bays), TS5800D (8 bays).
  * **VHL Series (V-Series Intel):** TS-WVHL, TS-QVHL, TS-RVHL, TS-6VHL, TS-8VHL.

---

## 2. Upstream Attribution & Prerequisite

> [!IMPORTANT]
> **THIS SUITE IS A CUSTOMIZATION LAYER (ADD-ON).**  
> Install a clean base **Debian 12 Bookworm** system first using the kernel modules and installation guide from the upstream project maintained by **Colin (`1000001101000`)**.

* **Upstream Repository:** [`1000001101000/Debian_on_Intel_Terastations`](https://github.com/1000001101000/Debian_on_Intel_Terastations)
* **Microcontroller Library:** [`1000001101000/Python_buffalo_libmicon`](https://github.com/1000001101000/Python_buffalo_libmicon)
* **Community Documentation:** [Buffalo NAS Wiki on Miraheze](https://buffalonas.miraheze.org/wiki/Installing_Debian_on_Intel_Terastations)

---

## 3. Architecture & Core Features

### 1. Native Mainline MDADM Storage & Direct LIO iSCSI
* **OS Redundancy:** Root (`/dev/md0`) and Swap (`/dev/md1`) mirrored in RAID-1 across all bays, with GRUB installed on every drive so the appliance boots from any surviving bay.
* **Data Array (`/dev/md2`):** 8-bay native Linux MDADM RAID-5 (`512K` chunk, internal write-intent bitmap) tuned via persistent `udev` rule (`/etc/udev/rules.d/99-md-tuning.rules`, `stripe_cache_size=16384`).
* **Buffered LIO iSCSI:** Exposes `/dev/md2` as a kernel LIO `fileio` LUN with write-back (`write_back=true`, `emulate_write_cache=1`, `optimal_sectors=16384`, `queue_depth=128`, `is_nonrot=0`). Do not switch to `block`: without the page cache, small initiator writes (~24 KB) hit the 3.5 MiB RAID-5 stripe as read-modify-write and throughput drops from ~90 MB/s to ~25 MB/s (measured on 2026-12-16). Includes TCP buffer tuning (`/etc/sysctl.d/99-iscsi-tuning.conf`), strict LUN ACL masking (`generate_node_acls=0`), and custom SCSI identity (`BUFFALO Storage SCSI Disk Device` via `rtslib_fb/tcm.py`).
* **Zero-Taint Kernel:** Runs 100% on signed Debian mainline kernel drivers (`/proc/sys/kernel/tainted = 0`) with a minimal memory footprint suited for 2 GB RAM.

### 2. Disk Management CLI (`status`, `rebuild`, and Man Pages)
* **`status` (`-a` / `-d`):** Interactive diagnostics utility (`man status`) supporting 2, 4, 6, or 8-bay chassis automatically:
  * **`status` / `status -a`:** Physical bay map (`Bay 1..8`), device paths, sizes, full 19-char drive models, serials, OS (`md0`/`md1`) and `DATA` (`md2`) volume status (`ONLINE`, `REBUILDING`, `CHECK`, `DEGRADED`, `FAILED`), and live ETA.
  * **`status -d`:** Per-bay SMART diagnostics powered by the shared `/usr/local/lib/terastation/disk_health.py` library (reading both classic SMART attributes and ATA `devstat` logs for uniform coverage across drive vendors) with a 4-tier classification:
    * **`HEALTHY`** (green): SMART passed, no active unreadable sectors, and low/zero wear.
    * **`WARNING`** (yellow): Historical damage (`UNCORR > 0`, `REALLOC >= 10`) or unreadable SMART data.
    * **`CRITICAL`** (magenta): Active unreadable sectors (`PEND > 0` or `Offline_Uncorrectable > 0`).
    * **`FAILED`** (red): SMART self-assessment failed or bay empty.
* **`rebuild`:** Guided disk replacement and array provisioning utility (`man rebuild`) accepting bay numbers (`rebuild 1`..`8`), device paths, automatic single-failed-disk detection, or initial creation (`--init-storage`). Includes safeguards against wiping healthy/rebuilding drives, clones GPT partition tables, synchronizes `md0`/`md1`/`md2`, installs GRUB on the new drive, and automatically refreshes `smartmontools` and `disk-health` so hot-swapped drives are monitored immediately.
* **`monitor` / `monitor -d`:** Live `curses` progress and resource monitor showing active RAID operations (`RAID CHECK`, `REBUILD`, `RESYNC`, `IDLE`), ETA/elapsed time, mismatch count, CPU/I/O wait, RAM/swap, and cached drive temperatures (`-d` for side-by-side detailed view; press `q` to quit).

### 3. Unified SMART Health, Scrubbing & Telegram Alerts
* **Hourly Baseline Check (`disk-health.timer` / `disk-health-check`):** Uses the same `disk_health.py` logic as `status -d`, tracks per-serial baselines in `/var/lib/smartmontools/disk-health.json`, prunes removed drives, and triggers Telegram alerts + `/var/lib/smartmontools/alerts/<SERIAL>` (blinking front INFO LED and `ALERT` in `status -a`) only on status transitions or counter increases (`REALLOC`, `PEND`, `UNCORR`, `OFFUNC`).
* **`smartd` (`/etc/smartd.conf`):** Scoped cleanly to overall SMART failure (`-H`), self-test failures (`-l selftest`), drive temperature (`-W 4,45,50`), and weekly short self-tests (Sundays at 03:00), without skipping drives for standby.
* **Quarterly RAID Scrub (`/etc/cron.d/mdadm`):** Runs `raidcheck start` on the 1st Sunday of each quarter (Jan, Apr, Jul, Oct at 00:00) to sequentially verify and repair parity across `md0` → `md1` → `md2` with reboot/UPS persistence via `raidcheck-persist.service`.
* **Telegram Notifier (`nas-notify`):**
  * Formats `mdadm --monitor` events with volume role (`OS` / `DATA`) and distinguishes scheduled parity checks (`CheckStarted`, `Check NN`, `CheckFinished`) from actual disk rebuilds (`RebuildStarted`, `Rebuild NN`, `RebuildFinished`).
  * Retries transient DNS/network errors at boot (up to 60s) without blocking systemd or network startup.
  * Sends lifecycle alerts via `nas-boot-notify.service` (`Online`) and `nas-shutdown-notify.service` (`Rebooting` / `Shutting down`) before network teardown.
  * Configured via `/etc/terastation-notify.conf` (`TELEGRAM_BOT_TOKEN` and `TELEGRAM_CHAT_ID`).

### 4. Front Panel LCD, LEDs, Buttons & Clean Disk Park
* **Early Boot Splash:** `initramfs-tools` hook lights the LCD in Aqua/White (`TeraStation / Loading OS...`) at second 1 of Linux boot, paired with a 1-second GRUB timeout.
* **Monotonic Rebuild & Per-Bay Tray LEDs (`micon_lcd_monitor.py`):** Streams continuous `0.0%`–`99.9%` progress for `REBUILD1` (`md0`+`md1`) and `REBUILD2` (`md2`), driving bay LEDs individually (solid green = healthy, blinking green = rebuilding, blinking red = failed/missing).
* **Double-Press Power Button Protection:** `systemd-logind` ignores single taps (`HandlePowerKey=ignore`); `micon_lcd_monitor.py` requires a second press within 6 seconds to confirm poweroff.
* **Function Button Alert Clear:** Double-pressing the front `FUNCTION` button (`CLEAR ALERTS?`) clears `/var/lib/smartmontools/alerts/` and silences the blinking yellow INFO LED until a new degradation event occurs.
* **Clean SATA Disk Park on Poweroff (`micon_shutdown.py`):** Flushes write caches (`os.sync()` + ATA `FLUSH CACHE EXT`) and sends ATA `STANDBY IMMEDIATE` to all `/dev/sd[a-z]` drives before instructing the MICON to cut ATX power.

### 5. Networking & Hardware Sensors
* **Dual-NIC Hotplug Networking (`/etc/network/interfaces`):** Both Gigabit NICs (`enp3s0` and `enp4s0`) are configured with `allow-hotplug`, DHCP, and Jumbo Frames (`MTU 9000`), allowing single-cable operation on either port without boot delays.
* **SuperIO Sensor Calibration:** Calibrated ITE IT8721F thermal/fan readings in `/etc/sensors.d/it8721.conf`.

---

## 4. 16x2 Character LCD State Matrix

```text
================================================================================
1. BIOS / POST (Buffalo Hardware) - Backlight: OFF
================================================================================
+----------------+
| TeraStation    |
| Starting up... |
+----------------+

================================================================================
2. Kernel / Initramfs (Second 1 of Linux) - Backlight: AQUA / WHITE (0x07)
================================================================================
+----------------+
|  TeraStation   |
| Loading OS...  |
+----------------+

================================================================================
3. System Ready / Healthy - Backlight: SOLID GREEN (0x02)
================================================================================
+----------------+     +----------------+
|  TeraStation   | --> |2026-12-06 07:00| (Auto-cycles every 5s; yellow INFO LED
|  Debian 12.12  |     |IP 192.168.1.50 |  blinks if a SMART alert is active)
+----------------+     +----------------+

================================================================================
4. Monotonic Disk Rebuild - Backlight: SOLID AMBER (0x03) + CHIME
================================================================================
+----------------+     +----------------+
|REBUILD1: DISK 3|     |REBUILD2: DISK 3| (REBUILD1=OS md0/md1, REBUILD2=DATA md2;
|PROGRESS: 47.8% | --> |PROGRESS: 49.4% |  rebuilding bay blinks GREEN, others solid GREEN)
+----------------+     +----------------+

================================================================================
5. Critical RAID Alarm - Backlight: SOLID AMBER (0x03) + BLINKING ERROR LED
================================================================================
+----------------+
|** RAID ALERT **| (Degraded/failed md0, md1, or md2 array, or missing drive;
|  FAIL: DISK 3  |  failed/missing bay blinks RED; 3 beeps + 60s reminder beep)
+----------------+

================================================================================
6. Power Button Safety (1st Press) - Backlight: SOLID AMBER (0x03) + BEEP
================================================================================
+----------------+
|** SHUTDOWN? ** | (6-second countdown. Press again to power off, or wait to
|Press Again [6s]|  cancel safely without interrupting I/O)
+----------------+

================================================================================
7. Clear SMART Alerts (FUNCTION Button, 1st Press)
================================================================================
+----------------+
| CLEAR ALERTS?  | (6-second countdown. Press FUNCTION again to clear recorded
|Press Again [6s]|  SMART alerts and stop the blinking yellow INFO LED)
+----------------+

================================================================================
8. Confirmed Shutdown (2nd Power Press) - Backlight: SOLID AMBER (0x03)
================================================================================
+----------------+
|  TeraStation   | (Clean unmount, ATA cache flush + disk head park, and
|Shutting Down...|  synchronized ATX power cutoff via MICON)
+----------------+
```

---

## 5. Repository Structure

```text
├── install.sh                               # Master deployment & restoration script
├── README.md                                # Technical documentation
├── readme.txt                               # Concise disaster recovery quick-reference
└── files/
    ├── etc/
    │   ├── cron.d/mdadm                     # Quarterly raidcheck scrub (1st Sun Jan/Apr/Jul/Oct, 00:00)
    │   ├── default/grub                     # 1-second GRUB timeout
    │   ├── initramfs-tools/                 # Early LCD splash hook
    │   ├── modules                          # Kernel modules (it87ts, gpio-ich, gpio-it87, pinctrl-dnv)
    │   ├── network/interfaces               # enp3s0/enp4s0 allow-hotplug DHCP + MTU 9000
    │   ├── rtslib-fb-target/                # Persistent LIO iSCSI Target config (/dev/md2)
    │   ├── sensors.d/it8721.conf            # SuperIO sensor calibration
    │   ├── smartd.conf                      # SMART -H, selftest, temp & weekly short test
    │   ├── smartmontools/run.d/             # 20terastation-alert hook -> alerts dir + Telegram
    │   ├── sudoers.d/                       # Passwordless sudo rules for management utilities
    │   ├── sysctl.d/99-iscsi-tuning.conf    # Kernel TCP buffer tuning for iSCSI
    │   ├── systemd/
    │   │   ├── logind.conf.d/               # HandlePowerKey=ignore
    │   │   └── system/                      # lcd_monitor, micon_boot, hotswap, disk-health,
    │   │                                    # nas-boot-notify, nas-shutdown-notify units
    │   └── udev/rules.d/99-md-tuning.rules  # md2 stripe_cache_size=16384
    └── usr/local/
        ├── bin/
        │   ├── disk-health-check            # Hourly SMART baseline checker -> Telegram + alerts
        │   ├── nas-notify                   # Telegram notifier (mdadm, SMART, boot/shutdown)
        │   ├── micro-evtd                   # Microcontroller communication binary
        │   └── micon_scripts/               # LCD daemon, beeper, startup & disk-parking shutdown
        ├── lib/terastation/
        │   └── disk_health.py               # Shared SMART parser and 4-tier classifier
        ├── sbin/
        │   ├── status                       # Array (-a) and SMART (-d) diagnostics CLI
        │   ├── rebuild                      # Guided disk replacement & --init-storage CLI
        │   └── clearlogs                    # System log maintenance helper
        └── share/man/man8/
            ├── status.8                     # status(8) manual page
            └── rebuild.8                    # rebuild(8) manual page
```

---

## 6. Installation & Disaster Recovery

### Step 1: Install Base Debian
Follow the upstream guide at [`1000001101000/Debian_on_Intel_Terastations`](https://github.com/1000001101000/Debian_on_Intel_Terastations) to install **Debian 12 Bookworm Netinst** (`x86_64` minimal: OpenSSH Server and Standard System Utilities).

### Step 2: Install Dependencies
Log in to the TeraStation via SSH and run:
```bash
sudo apt-get update
sudo apt-get install -y git mdadm targetcli-fb python3 smartmontools lm-sensors
```

### Step 3: Clone and Deploy
```bash
git clone https://github.com/MarcSant71/TeraStation.git /tmp/TeraStation
cd /tmp/TeraStation
sudo ./install.sh
```

### Step 4: Configure Telegram Alerts (Optional)
Create `/etc/terastation-notify.conf` (`chmod 600`):
```ini
TELEGRAM_BOT_TOKEN="your-bot-token"
TELEGRAM_CHAT_ID="your-chat-id"
```

### Step 5: Start Services & Verify
```bash
sudo systemctl restart micon_boot.service lcd_monitor.service hotswap.service smartmontools.service rtslib-fb-targetctl.service
status
status -d
```

---

## 7. License & Credits

* **Author:** Marcelo Santos ([MarcSant71](https://github.com/MarcSant71))
* **Original Upstream Project:** Colin ([`1000001101000`](https://github.com/1000001101000))
* **License:** Distributed under the GNU General Public License v2 (GPL-2.0) and MIT License, matching the upstream project.
