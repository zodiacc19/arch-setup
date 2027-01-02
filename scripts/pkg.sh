#!/bin/bash
# ============================================================ #
# 💻 Instalação automatizada de programas no Arch Linux (KDE)  #
# ------------------------------------------------------------ #
# - Instala pacotes via pacman e AUR                         - #
# - Permite escolher entre yay e paru                        - #
# - Instala o helper AUR escolhido caso necessário           - #
# - Mantém execução segura e limpa                           - #
# ============================================================ #

set -e

# Cores
GREEN="\e[32m"
YELLOW="\e[33m"
RED="\e[31m"
RESET="\e[0m"

# Lista de pacotes oficiais (pacman)
PACMAN_PKGS=(

    # Fontes
    noto-fonts-cjk
    noto-fonts-emoji
    ttf-dejavu
    ttf-jetbrains-mono-nerd
    inter-font

    # Sistema / Base
    power-profiles-daemon
    exfatprogs
    ntfs-3g
    net-tools
    pacman-contrib
    speech-dispatcher
    btop
    flatpak
    fastfetch
    imagemagick
    7zip
    unrar
    curl
    wget

    # Apps KDE
    bazaar
    obsidian
    libreoffice-fresh
    libreoffice-fresh-pt-br
    okular
    gwenview
    merkuro
    kcalc
    filelight
    partitionmanager
    elisa
    kid3
    flatseal

    # Shells / Terminal
    fish
    fisher
    fzf
    fd
    eza
    bat
    less
    zoxide
    ripgrep
    ghostty
    starship
    tmux
    github-cli
    # zsh
    # zsh-autosuggestions
    # zsh-syntax-highlighting
    # zsh-history-substring-search

    # Desenvolvimento / Programação
    jdk-openjdk
    rust
    rust-src
    rust-analyzer
    go
    gopls
    mise
    nodejs
    # nvm
    npm
    zed
    typescript
    neovim
    yazi

    # Containers / DevOps
    docker
    docker-compose
    podman-desktop
    lazydocker
    lazygit
    kontainer
    distrobox

    # Segurança / Hacking
    aircrack-ng
    nmap
    rustscan
    openbsd-netcat
    # exploitdb
    sqlmap
    whois
    wireshark-qt
    veracrypt
    keepassxc
    hydra
    # foremost
    gobuster
    firewalld
    firewall-config

    # Navegadores
    torbrowser-launcher

    # Comunicação
    discord
    telegram-desktop

    # Design
    gimp
    inkscape
    krita

    # Áudio / Vídeo
    vlc
    vlc-plugins-all
    vlc-plugin-ass
    vlc-plugin-freetype
    audacity
    handbrake
    obs-studio
    ffmpeg
    ffmpegthumbs
    gst-plugins-good
    gst-plugins-bad
    gst-plugins-ugly
    gst-libav
    x264
    x265
    libdvdcss
    libdvdread
    libdvdnav
    mangohud

    # Emulação / Wine
    wine
    wine-mono
    wine-gecko
    winetricks
    modrinth-app

    # Downloads / Torrent
    qbittorrent

    # IA
    opencode
    openai-codex
)

# Lista de pacotes do AUR
AUR_PKGS=(

    brave-origin-bin
    google-chrome
    tmux-plugin-manager
    # dropbox
    # mangojuice
    execstack
    heroic-games-launcher-bin
    spotify
    9router-bin
    claude-code
    claude-desktop
    grok-build-bin
    antigravity-cli
    shelly-bin
    shelly-flatpak-backend-bin
    topgrade-bin
    localsend-bin
    windscribe-v2-bin
    ngrok
    caffeine-ng
    herdr-app-bin
    herdr-bin
    herdr-core-bin
    delta-app-bin
    sonora-bin
    epson-inkjet-printer-escpr
    epson-printer-utility
    moonbit
    ventoy-bin
    epic-games-launcher-bin
)

# Verifica se é root
if [[ $EUID -ne 0 ]]; then
  echo -e "${RED}⚠️ Por favor, execute como root:${RESET}"
  echo "sudo $0"
  exit 1
fi

# Identifica o usuário que executou o sudo
TARGET_USER="${SUDO_USER:-$(logname 2>/dev/null || true)}"

if [[ -z "$TARGET_USER" || "$TARGET_USER" == "root" ]]; then
  echo -e "${RED}❌ Não foi possível identificar o usuário normal.${RESET}"
  exit 1
fi

# Permite instalar pacotes via sudo sem senha apenas durante a execução deste script
SUDOERS_TMP="$(mktemp /etc/sudoers.d/arch-setup-XXXXXX)"
cleanup_sudoers() {
  [[ -n "$SUDOERS_TMP" && -f "$SUDOERS_TMP" ]] && rm -f "$SUDOERS_TMP"
}
trap cleanup_sudoers EXIT
echo "$TARGET_USER ALL=(ALL) NOPASSWD: ALL" > "$SUDOERS_TMP"
chmod 440 "$SUDOERS_TMP"
if ! visudo -cf "$SUDOERS_TMP" >/dev/null 2>&1; then
  echo -e "${RED}❌ Falha ao configurar sudo sem senha temporariamente.${RESET}"
  exit 1
fi

echo -e "${YELLOW}🔄 Atualizando o sistema...${RESET}"
pacman -Syu --noconfirm || {
  echo -e "${RED}❌ Falha ao atualizar o sistema.${RESET}"
  exit 1
}

echo -e "${YELLOW}📦 Instalando pacotes oficiais...${RESET}"
pacman -S --noconfirm --needed "${PACMAN_PKGS[@]}"

# Escolha do gerenciador AUR
echo
echo -e "${YELLOW}🔍 Escolha seu gerenciador AUR:${RESET}"
echo
echo "1) Yay"
echo "2) Paru"
echo

AUTO_SELECTED=0
while true; do
  if ! read -t 10 -rp "Digite sua opção (1 ou 2): " AUR_CHOICE; then
    echo
    echo -e "${YELLOW}⏱️ Tempo esgotado. Selecionando Paru automaticamente...${RESET}"
    AUR_CHOICE=2
    AUTO_SELECTED=1
  fi

  case "$AUR_CHOICE" in
    1)
      AUR_HELPER="yay"
      AUR_REPO="https://aur.archlinux.org/yay.git"
      break
      ;;
    2)
      AUR_HELPER="paru"
      AUR_REPO="https://aur.archlinux.org/paru.git"

      if [[ "$AUTO_SELECTED" == "1" ]]; then
        break
      fi

      echo
      echo -e "${YELLOW}⚠️ A instalação do Paru pode demorar.${RESET}"
      echo "Isso acontece porque o pacote precisa ser compilado durante a instalação."
      echo

      read -rp "Deseja continuar? (s/N): " CONFIRM

      if [[ "$CONFIRM" =~ ^[sS]$ ]]; then
        break
      fi
      ;;
    *)
      echo -e "${RED}❌ Opção inválida. Escolha 1 ou 2.${RESET}"
      ;;
  esac
done

echo
echo -e "${GREEN}🎯 Helper selecionado: $AUR_HELPER${RESET}"

# Verifica se o helper escolhido já está instalado
if ! command -v "$AUR_HELPER" >/dev/null 2>&1; then

  echo -e "${YELLOW}📦 Instalando dependências necessárias...${RESET}"
  pacman -S --needed --noconfirm git base-devel

  echo -e "${YELLOW}🔧 Instalando $AUR_HELPER...${RESET}"

  runuser -u "$TARGET_USER" -- bash -c '
    TMP_DIR=$(mktemp -d)
    trap "rm -rf \"$TMP_DIR\"" EXIT

    git clone "'"$AUR_REPO"'" "$TMP_DIR/'"$AUR_HELPER"'"
    cd "$TMP_DIR/'"$AUR_HELPER"'"
    makepkg -si --noconfirm
  '

  if ! command -v "$AUR_HELPER" >/dev/null 2>&1; then
    echo -e "${RED}❌ Falha ao instalar $AUR_HELPER.${RESET}"
    exit 1
  fi

else
  echo -e "${GREEN}✅ $AUR_HELPER já está instalado.${RESET}"
fi

echo -e "${GREEN}🎯 Usando AUR helper: $AUR_HELPER${RESET}"

# Instalação dos pacotes AUR
if [[ ${#AUR_PKGS[@]} -gt 0 ]]; then
  echo -e "${YELLOW}🌐 Instalando pacotes do AUR...${RESET}"

  runuser -u "$TARGET_USER" -- "$AUR_HELPER" \
    -S --noconfirm --needed "${AUR_PKGS[@]}"
fi

echo
echo -e "${GREEN}✅ Tudo instalado com sucesso!${RESET}"
