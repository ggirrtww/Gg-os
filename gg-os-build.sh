#!/usr/bin/env bash
# GG OS v0.1 — monta o ISO (Debian 12 + XFCE, tema dark, pt-BR)
# Uso: sudo ./gg-os-build.sh
# Requisitos: Debian 12 (ou VM Debian 12), internet, ~15 GB livres, 4 GB de RAM.
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Rode com sudo: sudo ./gg-os-build.sh"; exit 1; }
if ! grep -qi '^ID=debian' /etc/os-release; then
  echo "AVISO: o build é testado no Debian 12. Em Ubuntu o live-build é antigo e costuma falhar."
  echo "Use uma VM Debian 12. Continuar mesmo assim? (s/N)"; read -r r; [ "$r" = "s" ] || exit 1
fi

WORK="${WORK:-$PWD/gg-os-live}"
echo "[GG OS] Instalando ferramentas de build..."
apt-get update
apt-get install -y live-build debootstrap debian-archive-keyring squashfs-tools xorriso \
  isolinux syslinux-efi grub-pc-bin grub-efi-amd64-bin mtools dosfstools

mkdir -p "$WORK"; cd "$WORK"
lb clean --purge >/dev/null 2>&1 || true

echo "[GG OS] Configurando..."
lb config \
  --distribution bookworm \
  --architectures amd64 \
  --mirror-bootstrap http://deb.debian.org/debian/ \
  --mirror-chroot http://deb.debian.org/debian/ \
  --mirror-binary http://deb.debian.org/debian/ \
  --archive-areas "main contrib non-free non-free-firmware" \
  --debian-installer live \
  --binary-images iso-hybrid \
  --bootappend-live "boot=live components quiet locales=pt_BR.UTF-8 keyboard-layouts=br timezone=America/Sao_Paulo username=gg hostname=ggos" \
  --iso-application "GG OS" --iso-volume "GG_OS" --image-name "gg-os"

C=config
mkdir -p $C/package-lists $C/hooks/live
mkdir -p $C/includes.chroot/etc/lightdm
mkdir -p $C/includes.chroot/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml
mkdir -p $C/includes.chroot/etc/xdg/autostart
mkdir -p $C/includes.chroot/usr/local/bin
mkdir -p $C/includes.chroot/usr/share/backgrounds

# ---------- Pacotes ----------
cat > $C/package-lists/gg.list.chroot <<'EOF'
xserver-xorg
xfce4
xfce4-goodies
lightdm
lightdm-gtk-greeter
network-manager
network-manager-gnome
pipewire-audio
pavucontrol
xfce4-pulseaudio-plugin
arc-theme
papirus-icon-theme
firefox-esr
firefox-esr-l10n-pt-br
mousepad
ristretto
file-roller
thunar-archive-plugin
librsvg2-bin
librsvg2-common
fonts-noto
fonts-noto-color-emoji
locales
console-setup
keyboard-configuration
sudo
firmware-linux
firmware-iwlwifi
firmware-realtek
firmware-misc-nonfree
intel-microcode
amd64-microcode
EOF

# ---------- Tela de login ----------
cat > $C/includes.chroot/etc/lightdm/lightdm-gtk-greeter.conf <<'EOF'
[greeter]
theme-name=Arc-Dark
icon-theme-name=Papirus-Dark
background=/usr/share/backgrounds/gg-os.png
font-name=Noto Sans 11
clock-format=%H:%M
indicators=~host;~spacer;~clock;~spacer;~session;~a11y;~power
EOF

# ---------- Tema dark padrão do usuário ----------
cat > $C/includes.chroot/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xsettings" version="1.0">
  <property name="Net" type="empty">
    <property name="ThemeName" type="string" value="Arc-Dark"/>
    <property name="IconThemeName" type="string" value="Papirus-Dark"/>
  </property>
  <property name="Gtk" type="empty">
    <property name="FontName" type="string" value="Noto Sans 10"/>
  </property>
</channel>
EOF
cat > $C/includes.chroot/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="theme" type="string" value="Arc-Dark"/>
  </property>
</channel>
EOF

# ---------- Wallpaper (SVG, convertido para PNG no build) ----------
cat > $C/includes.chroot/usr/share/backgrounds/gg-os.svg <<'EOF'
<svg xmlns="http://www.w3.org/2000/svg" width="1920" height="1080" viewBox="0 0 1920 1080">
  <defs>
    <radialGradient id="a" cx="20%" cy="15%" r="60%"><stop offset="0" stop-color="#1d2240"/><stop offset="1" stop-color="#10131a"/></radialGradient>
    <radialGradient id="b" cx="85%" cy="90%" r="50%"><stop offset="0" stop-color="#2a1d3d"/><stop offset="1" stop-color="#2a1d3d" stop-opacity="0"/></radialGradient>
  </defs>
  <rect width="1920" height="1080" fill="url(#a)"/>
  <rect width="1920" height="1080" fill="url(#b)"/>
  <text x="960" y="560" text-anchor="middle" font-family="Noto Sans, sans-serif" font-size="150" font-weight="800" fill="#e7eaf3" fill-opacity="0.08">GG <tspan fill="#8b7cff">OS</tspan></text>
</svg>
EOF

# ---------- Aplica o wallpaper no 1º login ----------
cat > $C/includes.chroot/usr/local/bin/gg-wallpaper <<'EOF'
#!/bin/sh
M="$HOME/.config/gg-os/wallpaper-set"
[ -f "$M" ] && exit 0
sleep 3
for p in $(xfconf-query -c xfce4-desktop -l | grep last-image); do
  xfconf-query -c xfce4-desktop -p "$p" -s /usr/share/backgrounds/gg-os.png
done
mkdir -p "$HOME/.config/gg-os" && touch "$M"
EOF
chmod +x $C/includes.chroot/usr/local/bin/gg-wallpaper
cat > $C/includes.chroot/etc/xdg/autostart/gg-wallpaper.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=GG OS wallpaper
Exec=/usr/local/bin/gg-wallpaper
OnlyShowIn=XFCE;
EOF

# ---------- Identidade do sistema ----------
cat > $C/hooks/live/0100-gg-branding.hook.chroot <<'EOF'
#!/bin/sh
set -e
cat > /etc/os-release <<'OSR'
PRETTY_NAME="GG OS 0.1"
NAME="GG OS"
VERSION_ID="0.1"
VERSION="0.1 (base Debian 12)"
ID=gg-os
ID_LIKE=debian
OSR
printf 'GG OS 0.1 \\n \\l\n\n' > /etc/issue
printf 'GG OS 0.1\n' > /etc/issue.net
rsvg-convert -w 1920 -h 1080 /usr/share/backgrounds/gg-os.svg -o /usr/share/backgrounds/gg-os.png
EOF
chmod +x $C/hooks/live/0100-gg-branding.hook.chroot

echo "[GG OS] Construindo o ISO (pode levar de 20 a 60 minutos)..."
lb build 2>&1 | tee build.log

ISO="$(ls -1 ./*.iso | head -n1)"
OUT="$(dirname "$WORK")/gg-os-0.1-amd64.iso"
mv "$ISO" "$OUT"
echo
echo "[GG OS] Pronto: $OUT"
echo "Teste numa VM (VirtualBox/QEMU) antes de gravar no pendrive com Rufus ou balenaEtcher."
