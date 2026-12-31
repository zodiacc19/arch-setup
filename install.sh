#!/bin/bash
set -e

GREEN="\033[1;32m"
RED="\033[1;31m"
YELLOW="\033[1;33m"
BLUE="\033[1;34m"
RESET="\033[0m"

BASE_DIR="$(cd "$(dirname "$0")" && pwd)"

if [[ $EUID -ne 0 ]]; then
    echo -e "${RED}✖ Rode com sudo!${RESET}"
    exit 1
fi

TARGET_USER="${SUDO_USER:-$(logname 2>/dev/null || true)}"
if [[ -z "$TARGET_USER" || "$TARGET_USER" == "root" ]]; then
    echo -e "${RED}✖ Não foi possível identificar o usuário normal.${RESET}"
    exit 1
fi

TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
if [[ -z "$TARGET_HOME" || "$TARGET_HOME" == "/" ]]; then
    echo -e "${RED}✖ Não foi possível identificar o diretório home de $TARGET_USER.${RESET}"
    exit 1
fi

# Permite executar sudo sem senha durante toda a execução do install.sh
SUDOERS_TMP="$(mktemp /etc/sudoers.d/arch-setup-XXXXXX)"
cleanup_sudoers() {
    if [[ -n "$SUDOERS_TMP" && -f "$SUDOERS_TMP" ]]; then
        rm -f "$SUDOERS_TMP"
    fi
}
trap cleanup_sudoers EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
echo "$TARGET_USER ALL=(ALL) NOPASSWD: ALL" > "$SUDOERS_TMP"
chmod 440 "$SUDOERS_TMP"
if ! visudo -cf "$SUDOERS_TMP" >/dev/null 2>&1; then
    echo -e "${RED}✖ Falha ao configurar sudo sem senha temporariamente.${RESET}"
    exit 1
fi

if command -v dos2unix >/dev/null 2>&1; then
    find "$BASE_DIR/scripts" -type f -name "*.sh" -exec dos2unix {} \; 2>/dev/null || true
fi

print_section() {
    echo -e "\n${BLUE}====================================================${RESET}"
    echo -e "${YELLOW}$1${RESET}"
    echo -e "${BLUE}====================================================${RESET}\n"
}

run_script() {
    local script=$1
    local mode=$2

    print_section "Executando: $script"

    if [[ "$mode" == "user" ]]; then
        if [[ -z "$SUDO_USER" ]]; then
            echo -e "${RED}✖ Rode com sudo!${RESET}"
            exit 1
        fi

        sudo -H -u "$SUDO_USER" bash "$script"
    else
        bash "$script"
    fi
}

clear
echo -e "${GREEN}🌟 Iniciando execução dos scripts...${RESET}"

echo -e "${YELLOW}🔤 Instalando fonte JetBrainsMono Nerd Font...${RESET}"
pacman -S --needed --noconfirm ttf-jetbrains-mono-nerd

if [[ -d "$BASE_DIR/outher/config/kitty" ]]; then
    echo -e "${YELLOW}📁 Copiando configurações do kitty para $TARGET_HOME/.config/kitty...${RESET}"
    mkdir -p "$TARGET_HOME/.config/kitty"
    cp -a "$BASE_DIR/outher/config/kitty/." "$TARGET_HOME/.config/kitty/"
    chown -R "$TARGET_USER": "$TARGET_HOME/.config/kitty"
fi

if [[ -d "$BASE_DIR/outher/fonts" ]]; then
    echo -e "${YELLOW}🔤 Copiando fontes para $TARGET_HOME/.local/share/fonts...${RESET}"
    mkdir -p "$TARGET_HOME/.local/share/fonts"
    cp -a "$BASE_DIR/outher/fonts/." "$TARGET_HOME/.local/share/fonts/"
    chown -R "$TARGET_USER": "$TARGET_HOME/.local/share/fonts"
fi

if command -v fc-cache >/dev/null 2>&1; then
    runuser -u "$TARGET_USER" -- fc-cache -f >/dev/null 2>&1 || true
fi

runuser -u "$TARGET_USER" -- pkill -USR1 -x kitty 2>/dev/null || true

run_script "$BASE_DIR/scripts/reflector.sh"
run_script "$BASE_DIR/scripts/pkg.sh"
run_script "$BASE_DIR/scripts/cedilla-fix.sh" "user"
# run_script "$BASE_DIR/scripts/hdmi-audio-fix-radeon.sh"
run_script "$BASE_DIR/scripts/pos-install.sh"

print_section "✅ Todos os scripts foram executados com sucesso!"
