#!/usr/bin/env bash
# Instalador da correção de áudio HDMI do driver radeon
# (workaround para a regressão do kernel >= 7.2, commit 8bdabc34f3f2).
#
# Uso:
#   chmod +x instalar-correcao-hdmi-radeon.sh
#   ./instalar-correcao-hdmi-radeon.sh
#
# Pode rodar como usuário comum: o script pede a senha de administrador
# via sudo (no terminal) ou via pkexec (janela gráfica do KDE).

set -euo pipefail

if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
    SCRIPT_PATH=$(readlink -f "$0")
    if [[ -t 0 ]] && command -v sudo >/dev/null 2>&1; then
        exec sudo -- "$SCRIPT_PATH" "$@"
    elif command -v pkexec >/dev/null 2>&1; then
        exec pkexec "$SCRIPT_PATH" "$@"
    else
        echo "Execute este script como root (sudo)." >&2
        exit 1
    fi
fi

TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT

cat > "$TMPDIR/radeon-hdmi-eld-fix" <<'EOF_FIX'
#!/bin/bash
# Workaround for radeon HDMI audio regression in kernel >= 7.2
# (commit 8bdabc34f3f2): radeon_audio_detect() runs before
# connector->display_info.has_audio is refreshed from the current EDID.
# As a result the HDA HDMI codec reports monitor_present=0 / eld_valid=0
# and PipeWire hides the hdmi-stereo profile. Re-probing an already
# connected HDMI connector after get_modes() has parsed the EDID makes
# radeon_audio_detect() assign the audio pin and notify the codec again.

set -u

log() { logger -t radeon-hdmi-eld-fix "$*"; }

shopt -s nullglob

# Find the ALSA card for the AMD/ATI HDMI audio device (index may vary
# when USB/webcam audio devices are present).
find_alsa_card() {
    alsa_hdmi_card=$(awk '/HDA ATI HDMI/ {print $1; exit}' /proc/asound/cards 2>/dev/null)
    [[ -n "${alsa_hdmi_card:-}" ]]
}

# Wait for DRM connectors and the ALSA HDMI card at boot.
connectors=()
for _ in $(seq 1 20); do
    connectors=(/sys/class/drm/card*-HDMI-*)
    if (( ${#connectors[@]} > 0 )) && find_alsa_card; then
        break
    fi
    sleep 0.25
done

if (( ${#connectors[@]} == 0 )) || ! find_alsa_card; then
    exit 0
fi

# Only act if an HDMI connector is actually connected.
connected=()
for conn in "${connectors[@]}"; do
    [[ -f "$conn/status" ]] || continue
    if [[ "$(cat "$conn/status" 2>/dev/null)" == "connected" ]]; then
        connected+=("$conn")
    fi
done

if (( ${#connected[@]} == 0 )); then
    exit 0
fi

eld_ok() {
    local f valid present
    for f in /proc/asound/card"${alsa_hdmi_card}"/eld#*; do
        [[ -f "$f" ]] || continue
        valid=$(awk '/^eld_valid/ {print $2}' "$f")
        present=$(awk '/^monitor_present/ {print $2}' "$f")
        if [[ "$valid" == "1" && "$present" == "1" ]]; then
            return 0
        fi
    done
    return 1
}

# Already working: nothing to do.
if eld_ok; then
    exit 0
fi

reprobe() {
    local conn
    for conn in "${connected[@]}"; do
        if ! printf 'detect' > "$conn/status" 2>/dev/null; then
            log "falha ao re-sondar $conn"
        else
            log "re-sondagem HDMI aplicada em $conn"
        fi
    done
}

for _ in 1 2 3 4; do
    reprobe
    sleep 0.3
    eld_ok && break
done

if eld_ok; then
    log "ELD HDMI restaurado (monitor_present=1, eld_valid=1)"
else
    log "ELD HDMI ainda inválido"
fi
EOF_FIX

cat > "$TMPDIR/radeon-hdmi-eld-fix.service" <<'EOF_SERVICE'
[Unit]
Description=Restaurar ELD de áudio HDMI do driver radeon (regressão do kernel)
Documentation=file:///usr/local/bin/radeon-hdmi-eld-fix
After=sound.target display-manager.service

[Service]
Type=oneshot
ExecStart=/usr/local/bin/radeon-hdmi-eld-fix

[Install]
WantedBy=multi-user.target
EOF_SERVICE

cat > "$TMPDIR/99-radeon-hdmi-eld-fix.rules" <<'EOF_RULES'
# Workaround for radeon HDMI audio regression (kernel >= 7.2):
# DRM hotplug events are emitted from card0 with HOTPLUG=1.
ACTION=="change", SUBSYSTEM=="drm", ENV{HOTPLUG}=="1", RUN+="/usr/local/bin/radeon-hdmi-eld-fix"
EOF_RULES

install -D -m 755 "$TMPDIR/radeon-hdmi-eld-fix" /usr/local/bin/radeon-hdmi-eld-fix
install -D -m 644 "$TMPDIR/radeon-hdmi-eld-fix.service" /etc/systemd/system/radeon-hdmi-eld-fix.service
install -D -m 644 "$TMPDIR/99-radeon-hdmi-eld-fix.rules" /etc/udev/rules.d/99-radeon-hdmi-eld-fix.rules

udevadm control --reload-rules
systemctl daemon-reload
systemctl enable radeon-hdmi-eld-fix.service
systemctl restart radeon-hdmi-eld-fix.service

echo
echo "Correção HDMI do radeon instalada e ativada."
echo
echo "Para conferir o ELD (deve mostrar eld_valid 1 e monitor_present 1):"
for card_dir in /proc/asound/card*; do
    [[ -d "$card_dir" ]] || continue
    for eld in "$card_dir"/eld#*; do
        [[ -f "$eld" ]] || continue
        if grep -q '^eld_valid[[:space:]]*1' "$eld" 2>/dev/null; then
            echo "  OK: $eld"
            grep -E '^(monitor_present|eld_valid|monitor_name)[[:space:]]' "$eld" | sed 's/^/      /'
        fi
    done
done
