================================================================================
BUFFALO TERASTATION TS5800D - QUICK DISASTER RECOVERY GUIDE
Repository: https://github.com/MarcSant71/TeraStation
================================================================================

Procedure to restore the Debian 12 TeraStation suite from scratch:

--------------------------------------------------------------------------------
1. BASE DEBIAN 12 INSTALLATION
--------------------------------------------------------------------------------
- Install Debian 12 Bookworm (Netinst 64-bit x86_64, minimal installation) using
  the upstream guide: https://github.com/1000001101000/Debian_on_Intel_Terastations
- Select only: [X] SSH Server and [X] Standard System Utilities.
- Create your admin user account.

--------------------------------------------------------------------------------
2. DEPENDENCY INSTALLATION (NAS TERMINAL)
--------------------------------------------------------------------------------
sudo apt-get update
sudo apt-get install -y git mdadm targetcli-fb python3 smartmontools lm-sensors

--------------------------------------------------------------------------------
3. CLONE AND DEPLOY CUSTOMIZATIONS
--------------------------------------------------------------------------------
git clone https://github.com/MarcSant71/TeraStation.git /tmp/TeraStation
cd /tmp/TeraStation
sudo ./install.sh

The install.sh script automatically deploys:
- status (-a / -d), rebuild, clearlogs in /usr/local/sbin and man pages (man8)
- Shared SMART classifier (/usr/local/lib/terastation/disk_health.py)
- Hourly SMART baseline monitor (disk-health.timer -> Telegram + front INFO LED)
- smartd config (-H, selftest, temp, weekly short test) & 20terastation-alert
- Quarterly RAID parity check (/etc/cron.d/mdadm) & mdadm --monitor -> nas-notify
- Boot/reboot/shutdown Telegram hooks (nas-boot-notify, nas-shutdown-notify)
- MICON daemons (LCD status/rebuild progress, per-bay LEDs, clean SATA disk park)
- Early initramfs LCD splash ('Loading OS...') and 1s GRUB timeout
- Power button double-press safety protection (HandlePowerKey=ignore)
- Dual-NIC allow-hotplug DHCP + Jumbo Frames MTU 9000 (/etc/network/interfaces)
- MDADM stripe_cache_size=16384 udev rule & iSCSI TCP sysctl tuning
- Thermal sensors (/etc/sensors.d/it8721.conf) & kernel modules (/etc/modules)
- Persistent LIO iSCSI Target LUN (/dev/md2) with BUFFALO Storage identity

--------------------------------------------------------------------------------
4. TELEGRAM NOTIFICATIONS (OPTIONAL)
--------------------------------------------------------------------------------
Create /etc/terastation-notify.conf (chmod 600):
TELEGRAM_BOT_TOKEN="your-bot-token"
TELEGRAM_CHAT_ID="your-chat-id"

--------------------------------------------------------------------------------
5. ASSEMBLE RAID AND RESTART SERVICES
--------------------------------------------------------------------------------
sudo mdadm --assemble --scan
sudo systemctl restart rtslib-fb-targetctl.service
sudo systemctl restart micon_boot.service lcd_monitor.service hotswap.service smartmontools.service

(If provisioning a brand-new /dev/md2 array from scratch, run: rebuild --init-storage)

--------------------------------------------------------------------------------
6. VALIDATION
--------------------------------------------------------------------------------
status
status -d
================================================================================
