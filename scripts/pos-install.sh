#!/bin/bash
# ============================================================ #
# ⚙️ Configurações de pós-instalação do Arch Linux (KDE)       #
# ------------------------------------------------------------ #
# - Copia configurações restantes para ~/.config             #
# - Copia wallpapers e icons para Imagens                    #
# - Define o fish como shell padrão                          #
# - Atualiza o cache de fontes e recarrega o kitty           #
# - Adiciona o usuário aos grupos docker e wireshark         #
# - Habilita e inicia os serviços docker e firewalld         #
# - Reinicia o sistema após uma contagem regressiva          #
# ============================================================ #

set -e

# Cores
GREEN="\e[32m"
YELLOW="\e[33m"
RED="\e[31m"
RESET="\e[0m"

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

TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
if [[ -z "$TARGET_HOME" || "$TARGET_HOME" == "/" ]]; then
  echo -e "${RED}❌ Não foi possível identificar o diretório home de $TARGET_USER.${RESET}"
  exit 1
fi

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG_DIR="$TARGET_HOME/.config"

echo -e "${YELLOW}⚙️ Executando configurações de pós-instalação...${RESET}"

# Copia configurações para ~/.config
for dir in fish zed ghostty nvim tmux fastfetch MangoHud; do
  if [[ -d "$BASE_DIR/outher/config/$dir" ]]; then
    echo -e "${YELLOW}📁 Copiando configuração $dir para $CONFIG_DIR...${RESET}"
    mkdir -p "$CONFIG_DIR/$dir"
    cp -a "$BASE_DIR/outher/config/$dir/." "$CONFIG_DIR/$dir/"
    chown -R "$TARGET_USER": "$CONFIG_DIR/$dir"
  else
    echo -e "${YELLOW}⚠️ Pasta outher/config/$dir não encontrada. Pulando...${RESET}"
  fi
done

# Copia topgrade.toml para ~/.config
if [[ -f "$BASE_DIR/outher/config/topgrade.toml" ]]; then
  echo -e "${YELLOW}📁 Copiando topgrade.toml para $CONFIG_DIR...${RESET}"
  mkdir -p "$CONFIG_DIR"
  cp -a "$BASE_DIR/outher/config/topgrade.toml" "$CONFIG_DIR/topgrade.toml"
  chown "$TARGET_USER": "$CONFIG_DIR/topgrade.toml"
else
  echo -e "${YELLOW}⚠️ Arquivo outher/config/topgrade.toml não encontrado. Pulando...${RESET}"
fi

# Copia .gitconfig para a home do usuário
if [[ -f "$BASE_DIR/outher/config/.gitconfig" ]]; then
  echo -e "${YELLOW}📁 Copiando .gitconfig para $TARGET_HOME...${RESET}"
  cp -a "$BASE_DIR/outher/config/.gitconfig" "$TARGET_HOME/.gitconfig"
  chown "$TARGET_USER": "$TARGET_HOME/.gitconfig"
else
  echo -e "${YELLOW}⚠️ Arquivo outher/config/.gitconfig não encontrado. Pulando...${RESET}"
fi

# Copia wallpapers e icons para o diretório de imagens do usuário
PICTURES_DIR="$(runuser -u "$TARGET_USER" -- xdg-user-dir PICTURES 2>/dev/null || true)"
if [[ -z "$PICTURES_DIR" || "$PICTURES_DIR" == "$TARGET_HOME" ]]; then
  if [[ -d "$TARGET_HOME/Imagens" ]]; then
    PICTURES_DIR="$TARGET_HOME/Imagens"
  else
    PICTURES_DIR="$TARGET_HOME/Pictures"
  fi
fi

for dir in wallpapers icons; do
  if [[ -d "$BASE_DIR/outher/$dir" ]]; then
    echo -e "${YELLOW}🖼️ Copiando $dir para $PICTURES_DIR...${RESET}"
    mkdir -p "$PICTURES_DIR/$dir"
    cp -a "$BASE_DIR/outher/$dir/." "$PICTURES_DIR/$dir/"
    chown -R "$TARGET_USER": "$PICTURES_DIR/$dir"
  else
    echo -e "${YELLOW}⚠️ Pasta outher/$dir não encontrada. Pulando...${RESET}"
  fi
done

# Define o fish como shell padrão
if [[ -x /usr/bin/fish ]]; then
  echo -e "${YELLOW}🐟 Definindo o fish como shell padrão de $TARGET_USER...${RESET}"
  chsh -s /usr/bin/fish "$TARGET_USER"
else
  echo -e "${RED}❌ Fish não encontrado em /usr/bin/fish. Pulando troca de shell.${RESET}"
fi

echo -e "${YELLOW}🔧 Configurando grupos e serviços...${RESET}"

usermod -aG docker "$TARGET_USER" && \
systemctl start docker.service && \
systemctl enable docker.service && \
systemctl start firewalld.service && \
systemctl enable firewalld.service && \
usermod -aG wireshark "$TARGET_USER"

# Atualiza o cache de fontes e recarrega o kitty sem fechar o terminal
if command -v fc-cache >/dev/null 2>&1; then
  runuser -u "$TARGET_USER" -- fc-cache -f >/dev/null 2>&1 || true
fi
runuser -u "$TARGET_USER" -- pkill -USR1 -x kitty 2>/dev/null || true

# Renomeia o rótulo da partição do sistema para Arch
echo -e "${YELLOW}🏷️ Renomeando o rótulo do sistema para Arch...${RESET}"
ROOT_DEV="$(findmnt -n -o SOURCE / | sed 's/\[.*$//')"
ROOT_FSTYPE="$(findmnt -n -o FSTYPE /)"

case "$ROOT_FSTYPE" in
  ext2|ext3|ext4)
    if command -v e2label >/dev/null 2>&1; then
      e2label "$ROOT_DEV" "Arch" || echo -e "${YELLOW}⚠️ Não foi possível alterar o rótulo de $ROOT_DEV.${RESET}"
    else
      echo -e "${YELLOW}⚠️ e2label não encontrado. Pulando alteração do rótulo.${RESET}"
    fi
    ;;
  btrfs)
    if command -v btrfs >/dev/null 2>&1; then
      btrfs filesystem label "$ROOT_DEV" "Arch" || echo -e "${YELLOW}⚠️ Não foi possível alterar o rótulo de $ROOT_DEV.${RESET}"
    else
      echo -e "${YELLOW}⚠️ btrfs-progs não encontrado. Pulando alteração do rótulo.${RESET}"
    fi
    ;;
  xfs)
    if command -v xfs_admin >/dev/null 2>&1; then
      xfs_admin -L "Arch" "$ROOT_DEV" || echo -e "${YELLOW}⚠️ Não foi possível alterar o rótulo de $ROOT_DEV.${RESET}"
    else
      echo -e "${YELLOW}⚠️ xfsprogs não encontrado. Pulando alteração do rótulo.${RESET}"
    fi
    ;;
  vfat)
    if command -v fatlabel >/dev/null 2>&1; then
      fatlabel "$ROOT_DEV" "Arch" || echo -e "${YELLOW}⚠️ Não foi possível alterar o rótulo de $ROOT_DEV.${RESET}"
    else
      echo -e "${YELLOW}⚠️ dosfstools não encontrado. Pulando alteração do rótulo.${RESET}"
    fi
    ;;
  exfat)
    if command -v exfatlabel >/dev/null 2>&1; then
      exfatlabel "$ROOT_DEV" "Arch" || echo -e "${YELLOW}⚠️ Não foi possível alterar o rótulo de $ROOT_DEV.${RESET}"
    else
      echo -e "${YELLOW}⚠️ exfatprogs não encontrado. Pulando alteração do rótulo.${RESET}"
    fi
    ;;
  *)
    echo -e "${YELLOW}⚠️ Sistema de arquivos $ROOT_FSTYPE não suportado para alteração de rótulo. Pulando...${RESET}"
    ;;
esac

echo -e "${GREEN}✅ Pós-instalação concluída com sucesso!${RESET}"

echo
echo -e "${YELLOW}🔄 Reiniciando o sistema em 10 segundos... (Ctrl+C para cancelar)${RESET}"
for i in {10..1}; do
  echo -ne "\r⏳ Reiniciando em ${i}s... "
  sleep 1
done
echo
systemctl reboot
