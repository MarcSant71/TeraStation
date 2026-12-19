#!/usr/bin/env bash
# ==============================================================================
# TeraStation TS5800D - Debian 12 Customizations Installer & Restorer
# Desenvolvedor: Marcelo Santos - ActionSys
# ==============================================================================
set -euo pipefail

if [ "$EUID" -ne 0 ]; then
  echo "[-] ERRO: Este script deve ser executado como root (use: sudo ./install.sh)" >&2
  exit 1
fi

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FILES_DIR="${BASE_DIR}/files"

if [ ! -d "${FILES_DIR}" ]; then
  echo "[-] ERRO: Pasta 'files' nao encontrada em ${BASE_DIR}." >&2
  exit 1
fi

echo "================================================================================"
echo "  RESTAURADOR DE CUSTOMIZACOES DO TERASTATION TS5800D (Debian 12 Bookworm)"
echo "  Desenvolvedor: Marcelo Santos - ActionSys"
echo "================================================================================"
echo ""

# 1. Dependencias recomendadas
echo "[1/7] Verificando pacotes recomendados..."
PKGS_MISSING=""
for pkg in python3 smartmontools hdparm lm-sensors ifenslave targetcli-fb mdadm; do
    if ! dpkg -s "$pkg" &>/dev/null; then
        PKGS_MISSING="$PKGS_MISSING $pkg"
    fi
done

if [ -n "$PKGS_MISSING" ]; then
    echo "      [AVISO] Os seguintes pacotes estao faltando:$PKGS_MISSING"
    echo "      Instalando dependencias automaticamente via apt-get..."
    export DEBIAN_FRONTEND=noninteractive
    apt-get update
    apt-get install -y $PKGS_MISSING
    echo "      [OK] Dependencias instaladas com sucesso."
else
    echo "      [OK] Todos os pacotes basicos estao instalados."
fi

# 2. Scripts /usr/local/sbin e /usr/local/bin
echo "[2/7] Restaurando scripts em /usr/local/sbin e /usr/local/bin..."
mkdir -p /usr/local/sbin /usr/local/bin/micon_scripts

cp -a "${FILES_DIR}/usr/local/sbin/status" /usr/local/sbin/status
cp -a "${FILES_DIR}/usr/local/sbin/rebuild" /usr/local/sbin/rebuild
cp -a "${FILES_DIR}/usr/local/sbin/clearlogs" /usr/local/sbin/clearlogs
cp -a "${FILES_DIR}/usr/local/sbin/raidcheck" /usr/local/sbin/raidcheck
cp -a "${FILES_DIR}/usr/local/sbin/menu" /usr/local/sbin/menu
cp -a "${FILES_DIR}/usr/local/sbin/monitor" /usr/local/sbin/monitor
chmod 755 /usr/local/sbin/status /usr/local/sbin/rebuild /usr/local/sbin/clearlogs /usr/local/sbin/raidcheck /usr/local/sbin/menu /usr/local/sbin/monitor

ln -sf /usr/local/sbin/status /usr/local/bin/status
ln -sf /usr/local/sbin/rebuild /usr/local/bin/rebuild
ln -sf /usr/local/sbin/clearlogs /usr/local/bin/clearlogs
ln -sf /usr/local/sbin/raidcheck /usr/local/bin/raidcheck
ln -sf /usr/local/sbin/menu /usr/local/bin/menu
ln -sf /usr/local/sbin/monitor /usr/local/bin/monitor

# Manpages (status, rebuild, monitor)
if [ -d "${FILES_DIR}/usr/local/share/man/man8" ]; then
    mkdir -p /usr/local/share/man/man8
    cp -a "${FILES_DIR}/usr/local/share/man/man8/"*.8 /usr/local/share/man/man8/
    chmod 644 /usr/local/share/man/man8/*.8
    mandb -q 2>/dev/null || true
fi

# Scripts micon (LCD, Beeper, Monitor, Power)
cp -a "${FILES_DIR}/usr/local/bin/micon_scripts/"* /usr/local/bin/micon_scripts/
chmod 755 /usr/local/bin/micon_scripts/*.py 2>/dev/null || true

# Hook de shutdown final do systemd
mkdir -p /lib/systemd/system-shutdown
ln -sf /usr/local/bin/micon_scripts/micon_shutdown.py /lib/systemd/system-shutdown/micon_shutdown

# Biblioteca Python compartilhada (saude SMART)
if [ -d "${FILES_DIR}/usr/local/lib/terastation" ]; then
    mkdir -p /usr/local/lib/terastation
    cp -a "${FILES_DIR}/usr/local/lib/terastation/"* /usr/local/lib/terastation/
    chmod 644 /usr/local/lib/terastation/*.py 2>/dev/null || true
    chmod 755 /usr/local/lib/terastation/footer 2>/dev/null || true
fi

# Outros binarios de apoio
for f in nas-notify disk-health-check micro-evtd hotswap_enable.sh button_example.sh drive_detect_example.sh early_cmds.sh gpio_input_examples.sh in_target.sh late_cmds.sh update_boot.sh; do
    if [ -f "${FILES_DIR}/usr/local/bin/$f" ]; then
        cp -a "${FILES_DIR}/usr/local/bin/$f" "/usr/local/bin/$f"
        chmod 755 "/usr/local/bin/$f"
    fi
done
echo "      [OK] Scripts instalados com sucesso."

# 3. Kernel, Modulos e Sensores
echo "[3/7] Restaurando configuracoes de hardware (/etc/modules, sensors, udev, initramfs)..."
mkdir -p /etc/sensors.d /etc/udev/rules.d

cp -a "${FILES_DIR}/etc/modules" /etc/modules
cp -a "${FILES_DIR}/etc/sensors.d/it8721.conf" /etc/sensors.d/it8721.conf

# Ajuste de cache de stripe e fila para md2 (RAID5)
if [ -f "${FILES_DIR}/etc/udev/rules.d/99-md-tuning.rules" ]; then
    cp -a "${FILES_DIR}/etc/udev/rules.d/99-md-tuning.rules" /etc/udev/rules.d/99-md-tuning.rules
    chmod 644 /etc/udev/rules.d/99-md-tuning.rules
    udevadm control --reload-rules 2>/dev/null || true
fi

# Ajuste de buffers TCP do kernel para iSCSI
if [ -f "${FILES_DIR}/etc/sysctl.d/99-iscsi-tuning.conf" ]; then
    mkdir -p /etc/sysctl.d
    cp -a "${FILES_DIR}/etc/sysctl.d/99-iscsi-tuning.conf" /etc/sysctl.d/99-iscsi-tuning.conf
    chmod 644 /etc/sysctl.d/99-iscsi-tuning.conf
    sysctl --system >/dev/null 2>&1 || true
fi

# Configuracao de rede (enp3s0/enp4s0 DHCP + MTU 9000)
if [ -f "${FILES_DIR}/etc/network/interfaces" ]; then
    mkdir -p /etc/network
    cp -a "${FILES_DIR}/etc/network/interfaces" /etc/network/interfaces
    chmod 644 /etc/network/interfaces
fi

# Agendamento trimestral do checkarray para 00:00 do 1o domingo do trimestre (Jan/Abr/Jul/Out)
if [ -f "${FILES_DIR}/etc/cron.d/mdadm" ]; then
    mkdir -p /etc/cron.d
    cp -a "${FILES_DIR}/etc/cron.d/mdadm" /etc/cron.d/mdadm
    chmod 644 /etc/cron.d/mdadm
fi

# Gancho de alertas RAID do mdadm --monitor -> nas-notify
if [ -f /etc/mdadm/mdadm.conf ] && ! grep -q "^PROGRAM " /etc/mdadm/mdadm.conf; then
    echo "PROGRAM /usr/local/bin/nas-notify" >> /etc/mdadm/mdadm.conf
fi

# Remove cron diario redundante do mdadm (coberto em tempo real pelo mdadm --monitor)
rm -f /etc/cron.daily/mdadm

# Remove legados ZFS caso presentes
rm -f /etc/modprobe.d/zfs.conf /etc/cron.d/zfsutils-linux

# Hook de LCD instantaneo no initramfs
if [ -f "${FILES_DIR}/etc/initramfs-tools/hooks/terastation_lcd" ]; then
    mkdir -p /etc/initramfs-tools/hooks /etc/initramfs-tools/scripts/init-top
    cp -a "${FILES_DIR}/etc/initramfs-tools/hooks/terastation_lcd" /etc/initramfs-tools/hooks/terastation_lcd
    cp -a "${FILES_DIR}/etc/initramfs-tools/scripts/init-top/terastation_lcd" /etc/initramfs-tools/scripts/init-top/terastation_lcd
    chmod 755 /etc/initramfs-tools/hooks/terastation_lcd /etc/initramfs-tools/scripts/init-top/terastation_lcd
    echo "      Atualizando initramfs para acendimento instantaneo no boot..."
    update-initramfs -u
fi

# Ajuste de timeout do GRUB
if [ -f "${FILES_DIR}/etc/default/grub" ]; then
    cp -a "${FILES_DIR}/etc/default/grub" /etc/default/grub
    update-grub || true
fi
echo "      [OK] Modulos, udev e initramfs aplicados."

# 4. Privilegios Sudoers
echo "[4/7] Restaurando permissoes sudoers..."
mkdir -p /etc/sudoers.d
cp -a "${FILES_DIR}/etc/sudoers.d/marcsant" /etc/sudoers.d/marcsant
cp -a "${FILES_DIR}/etc/sudoers.d/shutdown" /etc/sudoers.d/shutdown
chmod 440 /etc/sudoers.d/marcsant /etc/sudoers.d/shutdown
echo "      [OK] Sudoers configurado."

# 5. Servicos Systemd e Protecao do Botao Power
echo "[5/7] Configurando servicos systemd e protecao do botao Power..."
if [ -d "${FILES_DIR}/etc/systemd/logind.conf.d" ]; then
    mkdir -p /etc/systemd/logind.conf.d
    cp -a "${FILES_DIR}/etc/systemd/logind.conf.d/"* /etc/systemd/logind.conf.d/
    systemctl reload-or-restart systemd-logind 2>/dev/null || true
fi

mkdir -p /etc/systemd/system
cp -a "${FILES_DIR}/etc/systemd/system/micon_boot.service" /etc/systemd/system/
cp -a "${FILES_DIR}/etc/systemd/system/lcd_monitor.service" /etc/systemd/system/
cp -a "${FILES_DIR}/etc/systemd/system/hotswap.service" /etc/systemd/system/
cp -a "${FILES_DIR}/etc/systemd/system/disk-health.service" /etc/systemd/system/
cp -a "${FILES_DIR}/etc/systemd/system/disk-health.timer" /etc/systemd/system/
cp -a "${FILES_DIR}/etc/systemd/system/nas-boot-notify.service" /etc/systemd/system/
cp -a "${FILES_DIR}/etc/systemd/system/nas-shutdown-notify.service" /etc/systemd/system/
cp -a "${FILES_DIR}/etc/systemd/system/raidcheck-persist.service" /etc/systemd/system/

chmod 644 /etc/systemd/system/micon_boot.service /etc/systemd/system/lcd_monitor.service /etc/systemd/system/hotswap.service /etc/systemd/system/disk-health.service /etc/systemd/system/disk-health.timer /etc/systemd/system/nas-boot-notify.service /etc/systemd/system/nas-shutdown-notify.service /etc/systemd/system/raidcheck-persist.service

systemctl daemon-reload
systemctl enable micon_boot.service lcd_monitor.service hotswap.service nas-boot-notify.service
systemctl enable --now disk-health.timer nas-shutdown-notify.service raidcheck-persist.service 2>/dev/null || true

# Configura e habilita monitoramento SMART dos discos (smartmontools)
if [ -f "${FILES_DIR}/etc/smartd.conf" ]; then
    cp -a "${FILES_DIR}/etc/smartd.conf" /etc/smartd.conf
    chmod 644 /etc/smartd.conf
fi
if [ -f "${FILES_DIR}/etc/smartmontools/run.d/20terastation-alert" ]; then
    mkdir -p /etc/smartmontools/run.d
    cp -a "${FILES_DIR}/etc/smartmontools/run.d/20terastation-alert" /etc/smartmontools/run.d/20terastation-alert
    chmod 755 /etc/smartmontools/run.d/20terastation-alert
fi
systemctl enable --now smartmontools.service 2>/dev/null || true

# Desativa servicos e timers redundantes/inuteis no appliance
systemctl disable --now fancontrol.service e2scrub_all.timer e2scrub_reap.service fstrim.timer man-db.timer apt-daily.timer apt-daily-upgrade.timer 2>/dev/null || true
echo "      [OK] Servicos oficiais habilitados e servicos redundantes desativados."

# 6. iSCSI Target Config (targetcli) e Customizacao SCSI Vendor BUFFALO
echo "[6/7] Restaurando configuracao do iSCSI Target LIO e Vendor BUFFALO..."
if [ -f /usr/lib/python3/dist-packages/rtslib_fb/tcm.py ]; then
    python3 -c "
with open('/usr/lib/python3/dist-packages/rtslib_fb/tcm.py', 'r') as f:
    c = f.read()
target = '        self.wwn = wwn\n\n        self._config_pr_aptpl()'
replacement = '''        self.wwn = wwn
        try:
            fwrite(\"%s/wwn/vendor_id\" % self.path, \"BUFFALO\\n\")
            fwrite(\"%s/wwn/product_id\" % self.path, \"Storage\\n\")
        except Exception:
            pass

        self._config_pr_aptpl()'''
if target in c:
    with open('/usr/lib/python3/dist-packages/rtslib_fb/tcm.py', 'w') as f:
        f.write(c.replace(target, replacement, 1))
" 2>/dev/null || true
fi

if [ -f "${FILES_DIR}/etc/rtslib-fb-target/saveconfig.json" ]; then
    mkdir -p /etc/rtslib-fb-target /etc/target
    cp -a "${FILES_DIR}/etc/rtslib-fb-target/saveconfig.json" /etc/rtslib-fb-target/saveconfig.json
    chmod 600 /etc/rtslib-fb-target/saveconfig.json
    echo "      [OK] saveconfig.json restaurado em /etc/rtslib-fb-target/."
    if systemctl is-active --quiet rtslib-fb-targetctl.service; then
        targetctl restore || true
    fi
fi

# 7. Login Interativo (.bashrc e /etc/motd)
echo "[7/7] Configurando exibicao de status no login interativo..."
: > /etc/motd
if id marcsant &>/dev/null; then
    USER_HOME="/home/marcsant"
    if [ -f "${USER_HOME}/.bashrc" ]; then
        if grep -q "TeraStation storage menu on interactive login" "${USER_HOME}/.bashrc"; then
            sed -i 's|# Show TeraStation storage menu on interactive login|# Show disk and storage health status on interactive login|; s|/usr/local/bin/menu|/usr/local/bin/status|g; s|^    menu$|    status|' "${USER_HOME}/.bashrc"
            echo "      [OK] Hook de login atualizado para exibir 'status' no ~/.bashrc de marcsant."
        elif ! grep -q "/usr/local/bin/status" "${USER_HOME}/.bashrc"; then
            cat << 'SUBEOF' >> "${USER_HOME}/.bashrc"

# Show disk and storage health status on interactive login
if [[ $- == *i* ]] && [ -t 0 ] && [ -t 1 ] && [ -x /usr/local/bin/status ]; then
    status
fi
SUBEOF
            echo "      [OK] Hook de status adicionado ao ~/.bashrc de marcsant."
        fi
    fi
fi

echo ""
echo "================================================================================"
echo "  RESTAURACAO CONCLUIDA COM SUCESSO!"
echo "  Para iniciar os servicos imediatamente:"
echo "    sudo systemctl restart micon_boot.service lcd_monitor.service hotswap.service"
echo "================================================================================"
