#!/bin/bash
# Oppsett av kiosk-PC for Hotell Nyheim-velkomstskjermen.
# Kjør som root på en fersk Debian 13 (trixie) uten skrivebordsmiljø.
# Skriptet er idempotent og kan kjøres flere ganger.
set -euo pipefail

# =============================================================================
# Innstillinger (endre her og kjør skriptet på nytt, eller rediger
# /etc/hotell-nyheim.conf etter første kjøring)
# =============================================================================
URL="https://krest10an.github.io/nyheim-f240909f/"
KIOSK_USER="kiosk"
TIMEZONE="Europe/Oslo"

# Sett begge hvis maskinen skal bruke trådløst nett. La stå tomme ved ethernet.
WIFI_SSID=""
WIFI_PSK=""

# Skjermrotasjon: none, left, right eller inverted
ROTATE="none"

# Lydnivå på HDMI (prosent)
VOLUME_PERCENT=70

# Nattlig omstart (klokkeslett, 24-timers). Ingen HDMI-CEC — TV-en styres ikke.
REBOOT_HOUR="04"

CONF="/etc/hotell-nyheim.conf"
# =============================================================================

log() { printf '\n==> %s\n' "$*"; }
ok()  { printf '    %s\n' "$*"; }

if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  echo "Kjør skriptet som root, for eksempel: sudo bash oppsett.sh" >&2
  exit 1
fi

if [[ ! -f /etc/debian_version ]]; then
  echo "Dette skriptet er laget for Debian." >&2
  exit 1
fi

# -----------------------------------------------------------------------------
# Apt: sørg for at non-free-firmware er slått på (trengs til Wi-Fi/grafikk)
# -----------------------------------------------------------------------------
aktiver_komponent() {
  local comp="$1"
  local f tmp
  shopt -s nullglob
  for f in /etc/apt/sources.list.d/*.sources; do
    tmp=$(mktemp)
    awk -v c="$comp" '
      BEGIN { OFS="" }
      /^Components:/ {
        if (index(" " $0 " ", " " c " ") == 0 && $0 !~ ("(^| )" c "($| )")) {
          line = $0
          sub(/^Components:[[:space:]]*/, "", line)
          if (line == "") print "Components: " c
          else print "Components: " line " " c
          next
        }
      }
      { print }
    ' "$f" > "$tmp"
    cat "$tmp" > "$f"
    rm -f "$tmp"
  done
  if [[ -f /etc/apt/sources.list ]] && grep -qE '^[[:space:]]*deb ' /etc/apt/sources.list; then
    tmp=$(mktemp)
    awk -v c="$comp" '
      $1 == "deb" || $1 == "deb-src" {
        found = 0
        for (i = 1; i <= NF; i++) if ($i == c) found = 1
        if (!found) { print $0 " " c; next }
      }
      { print }
    ' /etc/apt/sources.list > "$tmp"
    cat "$tmp" > /etc/apt/sources.list
    rm -f "$tmp"
  fi
  shopt -u nullglob
}

log "Aktiverer non-free-firmware i apt-kildene"
aktiver_komponent "non-free-firmware"

export DEBIAN_FRONTEND=noninteractive
log "Oppdaterer pakkelister"
apt-get update

# -----------------------------------------------------------------------------
# Pakker
# -----------------------------------------------------------------------------
PAKKER=(
  xserver-xorg
  xinit
  x11-xserver-utils
  xcvt
  unclutter-xfixes
  openbox
  chromium
  fonts-dejavu
  fonts-noto-color-emoji
  firmware-misc-nonfree
  firmware-intel-graphics
  firmware-realtek
  firmware-iwlwifi
  intel-microcode
  i965-va-driver
  pipewire
  pipewire-pulse
  wireplumber
  alsa-utils
  pulseaudio-utils
  dbus-user-session
  curl
  ca-certificates
  unattended-upgrades
  zram-tools
)

if [[ -n "${WIFI_SSID}" ]]; then
  PAKKER+=(network-manager wpasupplicant rfkill iw)
fi

log "Installerer kiosk-pakker (dette kan ta noen minutter)"
apt-get install -y --no-install-recommends "${PAKKER[@]}"

# -----------------------------------------------------------------------------
# Tid, minne og strøm
# -----------------------------------------------------------------------------
log "Setter tidssone til ${TIMEZONE}"
timedatectl set-timezone "${TIMEZONE}" || true
systemctl enable --now systemd-timesyncd.service >/dev/null 2>&1 || true

log "Slår av dvale/hvilemodus (PC-en skal bare vise bildet når TV-en er på)"
systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target >/dev/null
install -d /etc/systemd/logind.conf.d
cat > /etc/systemd/logind.conf.d/kiosk.conf << 'EOF'
[Login]
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
HandleSuspendKey=ignore
HandleHibernateKey=ignore
IdleAction=ignore
HandlePowerKey=poweroff
EOF

# zram gir komprimert swap i RAM — nyttig på 2–4 GB uten å slite på harddisken.
if [[ -f /etc/default/zramswap ]]; then
  sed -i 's/^#\?PERCENT=.*/PERCENT=50/' /etc/default/zramswap
  systemctl enable --now zramswap.service >/dev/null 2>&1 || true
fi

# -----------------------------------------------------------------------------
# Sikkerhetsoppdateringer, men aldri automatisk omstart midt på dagen
# -----------------------------------------------------------------------------
log "Setter unattended-upgrades til bare sikkerhetsoppdateringer, uten auto-reboot"
cat > /etc/apt/apt.conf.d/20auto-upgrades << 'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::Download-Upgradeable-Packages "1";
APT::Periodic::AutocleanInterval "7";
EOF

cat > /etc/apt/apt.conf.d/51kiosk-unattended << 'EOF'
// Kiosk: bare Debian-sikkerhetsoppdateringer. Ingen automatisk omstart
// (nattlig omstart kl. 04:00 tar inn eventuelle kjerneoppdateringer).
Unattended-Upgrade::Origins-Pattern {
        "origin=Debian,codename=${distro_codename}-security,label=Debian-Security";
};
Unattended-Upgrade::Automatic-Reboot "false";
Unattended-Upgrade::Remove-Unused-Kernel-Packages "false";
EOF
systemctl enable unattended-upgrades.service >/dev/null 2>&1 || true

# -----------------------------------------------------------------------------
# Konfigurasjonsfil som .xinitrc leser ved hver Chromium-start
# -----------------------------------------------------------------------------
log "Skriver ${CONF}"
cat > "${CONF}" << EOF
# Innstillinger for Hotell Nyheim-kiosken.
# Endre og start Chromium på nytt (se LESMEG.md), eller kjør oppsett.sh på nytt.
URL="${URL}"
VOLUME_PERCENT="${VOLUME_PERCENT}"
ROTATE="${ROTATE}"
EOF
chmod 644 "${CONF}"

# -----------------------------------------------------------------------------
# Kiosk-bruker uten sudo
# -----------------------------------------------------------------------------
if ! id -u "${KIOSK_USER}" >/dev/null 2>&1; then
  log "Oppretter brukeren ${KIOSK_USER} (uten sudo, uten passord)"
  adduser --disabled-password --gecos "Hotell Nyheim kiosk" "${KIOSK_USER}"
else
  ok "Brukeren ${KIOSK_USER} finnes allerede"
fi

# Sørg for at kiosk ikke har sudo-tilgang, også ved ny kjøring.
if getent group sudo >/dev/null && id -nG "${KIOSK_USER}" | grep -qw sudo; then
  deluser "${KIOSK_USER}" sudo >/dev/null || true
fi
if [[ -f /etc/sudoers.d/"${KIOSK_USER}" ]]; then
  rm -f /etc/sudoers.d/"${KIOSK_USER}"
fi

for g in audio video render; do
  if getent group "$g" >/dev/null; then
    usermod -aG "$g" "${KIOSK_USER}"
  fi
done

loginctl enable-linger "${KIOSK_USER}" >/dev/null 2>&1 || true

KIOSK_HOME=$(getent passwd "${KIOSK_USER}" | cut -d: -f6)
install -d -o "${KIOSK_USER}" -g "${KIOSK_USER}" -m 755 "${KIOSK_HOME}"
install -d -o "${KIOSK_USER}" -g "${KIOSK_USER}" -m 755 "${KIOSK_HOME}/.config/openbox"

# -----------------------------------------------------------------------------
# Autologin på tty1 og start X bare der
# -----------------------------------------------------------------------------
log "Setter opp automatisk innlogging på tty1"
install -d /etc/systemd/system/getty@tty1.service.d
cat > /etc/systemd/system/getty@tty1.service.d/autologin.conf << EOF
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin ${KIOSK_USER} --noclear %I \$TERM
EOF

# startx fra konsollinnlogging er tillatt for brukere på en fysisk tty.
if [[ -f /etc/X11/Xwrapper.config ]]; then
  if grep -q '^allowed_users=' /etc/X11/Xwrapper.config; then
    sed -i 's/^allowed_users=.*/allowed_users=console/' /etc/X11/Xwrapper.config
  else
    echo "allowed_users=console" >> /etc/X11/Xwrapper.config
  fi
else
  printf 'allowed_users=console\n' > /etc/X11/Xwrapper.config
fi

# Bruk modesetting-driveren for Intel HD (Ivy Bridge/Haswell). Den er mer
# stabil enn den eldre xf86-video-intel-driveren i langvarig kioskbruk.
install -d /etc/X11/xorg.conf.d
cat > /etc/X11/xorg.conf.d/20-modesetting.conf << 'XEOF'
Section "Device"
    Identifier "Intel"
    Driver "modesetting"
    Option "AccelMethod" "glamor"
    Option "TearFree" "true"
EndSection
XEOF

cat > "${KIOSK_HOME}/.bash_profile" << 'EOF'
# Les vanlig skel/.bashrc hvis den finnes (PATH med mer).
if [ -f "$HOME/.bashrc" ]; then
  . "$HOME/.bashrc"
fi
# Start grafisk kiosk bare på den fysiske skjermen (tty1), aldri over SSH.
if [ -z "${DISPLAY:-}" ] && [ -z "${SSH_CONNECTION:-}" ] && [ "$(tty 2>/dev/null)" = "/dev/tty1" ]; then
  while true; do
    startx
    sleep 3
  done
fi
EOF

# -----------------------------------------------------------------------------
# .xinitrc: svart skjerm, 1080p, vent på nett, Chromium i evig løkke
# -----------------------------------------------------------------------------
cat > "${KIOSK_HOME}/.xinitrc" << 'EOF'
#!/bin/bash
# Kiosk-økt for Hotell Nyheim. Startes av startx fra .bash_profile.

CONF="/etc/hotell-nyheim.conf"
# shellcheck source=/etc/hotell-nyheim.conf
if [[ -f "$CONF" ]]; then
  # shellcheck disable=SC1091
  . "$CONF"
fi
URL="${URL:-https://krest10an.github.io/nyheim-f240909f/}"
VOLUME_PERCENT="${VOLUME_PERCENT:-70}"
ROTATE="${ROTATE:-none}"

xset s off
xset s noblank
xset -dpms
xsetroot -solid black || true

if command -v unclutter >/dev/null; then
  unclutter --timeout 0.1 --start-hidden --fork || true
fi

# Lett vindubehandler (ingen panel). Chromium kjører i kiosk over hele skjermen.
openbox &
sleep 0.3

sett_opplosning() {
  local output modeline name
  output=$(xrandr --query 2>/dev/null | awk '/ connected/{print $1; exit}')
  [[ -n "${output:-}" ]] || return 0

  if ! xrandr --query 2>/dev/null | grep -qE '[[:space:]]1920x1080([[:space:]]|$)'; then
    if command -v cvt >/dev/null; then
      modeline=$(cvt 1920 1080 60 | awk '/Modeline/{ $1=""; sub(/^ +/, ""); print }')
      name=$(awk '{print $1}' <<<"$modeline" | tr -d '"')
      if [[ -n "${modeline:-}" && -n "${name:-}" ]]; then
        # Ord-splitting er bevisst: cvt-linjen er argumenter til xrandr.
        # shellcheck disable=SC2086
        xrandr --newmode $modeline 2>/dev/null || true
        xrandr --addmode "$output" "$name" 2>/dev/null || true
      fi
    fi
  fi
  xrandr --output "$output" --mode 1920x1080 2>/dev/null || true

  if [[ "${ROTATE}" != "none" ]]; then
    xrandr --output "$output" --rotate "${ROTATE}" 2>/dev/null || true
  fi
}

sett_hdmi_lyd() {
  local i sink
  export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
  if command -v systemctl >/dev/null; then
    systemctl --user import-environment DISPLAY XAUTHORITY XDG_RUNTIME_DIR >/dev/null 2>&1 || true
    systemctl --user start pipewire.socket pipewire-pulse.socket wireplumber.service >/dev/null 2>&1 || true
  fi
  if ! pactl info >/dev/null 2>&1; then
    command -v pipewire >/dev/null && pipewire &
    command -v wireplumber >/dev/null && wireplumber &
    command -v pipewire-pulse >/dev/null && pipewire-pulse &
  fi
  i=1
  while [[ "$i" -le 12 ]]; do
    if pactl info >/dev/null 2>&1; then
      break
    fi
    sleep 0.5
    i=$((i + 1))
  done
  sink=$(pactl list short sinks 2>/dev/null | awk 'BEGIN{IGNORECASE=1} /hdmi|displayport/ {print $2; exit}')
  if [[ -z "${sink:-}" ]]; then
    sink=$(pactl get-default-sink 2>/dev/null || true)
  fi
  if [[ -n "${sink:-}" ]]; then
    pactl set-default-sink "$sink" 2>/dev/null || true
    pactl set-sink-mute "$sink" 0 2>/dev/null || true
    pactl set-sink-volume "$sink" "${VOLUME_PERCENT}%" 2>/dev/null || true
  fi
  amixer -q sset Master "${VOLUME_PERCENT}%" unmute 2>/dev/null || true
  amixer -q sset PCM "${VOLUME_PERCENT}%" unmute 2>/dev/null || true
}

rydd_chromium() {
  local pref local_state base
  base="${HOME}/.config/chromium"
  pref="${base}/Default/Preferences"
  local_state="${base}/Local State"
  if [[ -f "$pref" ]]; then
    sed -i 's/"exited_cleanly": *false/"exited_cleanly": true/g' "$pref" || true
    sed -i 's/"exit_type": *"Crashed"/"exit_type": "Normal"/g' "$pref" || true
  fi
  if [[ -f "$local_state" ]]; then
    sed -i 's/"exited_cleanly": *false/"exited_cleanly": true/g' "$local_state" || true
  fi
  rm -f "${base}/SingletonLock" "${base}/SingletonSocket" "${base}/SingletonCookie"
}

vent_paa_nett() {
  local i
  i=1
  while [[ "$i" -le 30 ]]; do
    if curl -fsS --max-time 2 -o /dev/null "$URL"; then
      return 0
    fi
    sleep 2
    i=$((i + 1))
  done
  return 0
}

sett_opplosning
sett_hdmi_lyd
vent_paa_nett

while true; do
  if [[ -f "$CONF" ]]; then
    # shellcheck source=/etc/hotell-nyheim.conf disable=SC1091
    . "$CONF"
  fi
  URL="${URL:-https://krest10an.github.io/nyheim-f240909f/}"
  rydd_chromium
  chromium \
    --kiosk \
    --noerrdialogs \
    --disable-infobars \
    --disable-session-crashed-bubble \
    --check-for-update-interval=31536000 \
    --autoplay-policy=no-user-gesture-required \
    --disable-features=Translate \
    --overscroll-history-navigation=0 \
    --password-store=basic \
    --no-first-run \
    --no-default-browser-check \
    --start-maximized \
    "${URL}" || true
  sleep 2
done
EOF

chown -R "${KIOSK_USER}:${KIOSK_USER}" \
  "${KIOSK_HOME}/.xinitrc" \
  "${KIOSK_HOME}/.bash_profile" \
  "${KIOSK_HOME}/.config"
chmod 755 "${KIOSK_HOME}/.xinitrc"

# -----------------------------------------------------------------------------
# Nattlig omstart kl. 04:00. Ingen HDMI-styring av TV-en (ikke cec-utils).
# -----------------------------------------------------------------------------
log "Setter opp nattlig omstart kl. ${REBOOT_HOUR}:00"
cat > /etc/systemd/system/kiosk-nattrestart.service << 'EOF'
[Unit]
Description=Nattlig omstart av Hotell Nyheim-kiosk

[Service]
Type=oneshot
ExecStart=/sbin/reboot
EOF

cat > /etc/systemd/system/kiosk-nattrestart.timer << EOF
[Unit]
Description=Nattlig omstart av Hotell Nyheim-kiosk kl. ${REBOOT_HOUR}:00

[Timer]
OnCalendar=*-*-* ${REBOOT_HOUR}:00:00
Persistent=true
AccuracySec=1min

[Install]
WantedBy=timers.target
EOF

# Fjern eventuell cron-jobb fra en eldre kjøring, så vi ikke restarter to ganger.
if [[ -f /etc/cron.d/kiosk-nattrestart ]]; then
  rm -f /etc/cron.d/kiosk-nattrestart
fi

systemctl daemon-reload
systemctl enable --now kiosk-nattrestart.timer >/dev/null

# -----------------------------------------------------------------------------
# Trådløst nett (valgfritt)
# -----------------------------------------------------------------------------
if [[ -n "${WIFI_SSID}" ]]; then
  log "Kobler til trådløst nett «${WIFI_SSID}»"
  systemctl enable --now NetworkManager.service
  sleep 2
  rfkill unblock wifi 2>/dev/null || true
  nmcli radio wifi on 2>/dev/null || true
  if nmcli -t -f NAME connection show | grep -Fxq "${WIFI_SSID}"; then
    nmcli connection modify "${WIFI_SSID}" wifi-sec.psk "${WIFI_PSK}" || true
    nmcli connection up "${WIFI_SSID}" || true
  else
    nmcli device wifi connect "${WIFI_SSID}" password "${WIFI_PSK}"
  fi
else
  ok "WIFI_SSID er tom — bruker eksisterende ethernet (eller nett satt opp under installasjonen)"
fi

# -----------------------------------------------------------------------------
# Ferdig
# -----------------------------------------------------------------------------
cat << EOF

------------------------------------------------------------------------------
Kioskoppsettet er klart. Start maskinen på nytt for å ta det i bruk:

    reboot

Dette ble gjort:
  - Pakker for X, Openbox, Chromium, skrifter, Intel/Realtek-firmware og
    PipeWire-lyd er installert. zram (komprimert swap i RAM) er slått på.
  - Brukeren «${KIOSK_USER}» logger inn automatisk på tty1 og starter
    nettsiden i fullskjerm:
        ${URL}
  - Skjermsparer og DPMS er av. Oppløsning settes til 1920x1080 når TV-en
    støtter det, ellers brukes det TV-en tilbyr.
  - Standard lydutgang forsøkes satt til HDMI, volum ${VOLUME_PERCENT} %.
  - Maskinen starter på nytt hver natt kl. ${REBOOT_HOUR}:00. Den slår ikke
    TV-en av eller på (ingen HDMI-CEC).
  - Dvale er slått av. Av/på-knappen slår fortsatt av maskinen.
  - Bare sikkerhetsoppdateringer installeres automatisk, uten auto-reboot.

Endre nettside-adresse:
  1. Rediger ${CONF} (feltet URL=...)
  2. Enten start på nytt, eller på tty2 kjør: pkill -u ${KIOSK_USER} chromium
     (Chromium starter igjen av seg selv og leser den nye adressen).
  Du kan også endre URL øverst i dette skriptet og kjøre det på nytt.

Gå ut av kioskbildet:
  Trykk Ctrl+Alt+F2, og logg inn som root eller den vanlige brukeren du
  laget under Debian-installasjonen (ikke «${KIOSK_USER}»).
  Tilbake til kioskbildet: Ctrl+Alt+F1.
  Over SSH fra en annen maskin går også fint.

Angre oppsettet (som root):
  rm -rf /etc/systemd/system/getty@tty1.service.d
  systemctl disable --now kiosk-nattrestart.timer
  rm -f /etc/systemd/system/kiosk-nattrestart.service \\
        /etc/systemd/system/kiosk-nattrestart.timer
  systemctl unmask sleep.target suspend.target hibernate.target hybrid-sleep.target
  rm -f /etc/systemd/logind.conf.d/kiosk.conf ${CONF} \\
        /etc/apt/apt.conf.d/51kiosk-unattended
  systemctl daemon-reload
  reboot
  Brukeren ${KIOSK_USER} og de installerte pakkene blir stående;
  fjern dem etterpå med «deluser --remove-home ${KIOSK_USER}» om du vil.

Ikke installer cec-utils, og ikke styr TV-en fra PC-en. Gjestene slår
TV-en av og på selv (den står på soverommet).
------------------------------------------------------------------------------
EOF
