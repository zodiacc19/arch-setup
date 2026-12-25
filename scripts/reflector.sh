#!/bin/bash
# ============================================================ #
# 🌐 Atualiza a lista de mirrors do Arch Linux com o Reflector #
# ------------------------------------------------------------ #
# - Pergunta ao usuário se deseja executar o Reflector       #
# - Seleciona mirrors do Brasil, EUA e Chile via HTTPS        #
# - Ordena pelos mais rápidos e salva a mirrorlist            #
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

echo
echo -e "${YELLOW}🌐 Reflector: escolhe automaticamente os mirrors mais rápidos (BR, US e CL).${RESET}"
echo -e "${YELLOW}Isso pode deixar o download dos pacotes mais rápido.${RESET}"
echo

if ! command -v reflector >/dev/null 2>&1; then
  echo -e "${YELLOW}📦 Reflector não encontrado. Instalando pacote pacman-contrib...${RESET}"
  pacman -S --needed --noconfirm pacman-contrib

  if ! command -v reflector >/dev/null 2>&1; then
    echo -e "${RED}❌ Falha ao instalar o Reflector. Pulando...${RESET}"
    exit 0
  fi
fi

read -rp "Deseja executar o Reflector antes de instalar os programas? (s/N): " CONFIRM

if [[ "$CONFIRM" =~ ^[sS]$ ]]; then
  echo -e "${YELLOW}🔄 Atualizando a lista de mirrors...${RESET}"
  reflector --verbose -c BR -c US -c CL --age 12 --protocol https --sort rate --latest 20 --save /etc/pacman.d/mirrorlist
  echo -e "${GREEN}✅ Mirrorlist atualizada com sucesso!${RESET}"
else
  echo -e "${YELLOW}⏭️ Reflector ignorado. Mantendo a mirrorlist atual.${RESET}"
fi
