#!/usr/bin/env bash
#
# cedilla-fix.sh
#
# Reproduz a correção do cedilha no KDE Plasma 6 / Wayland:
#   layout us(intl):  ' + c  ->  ç  (U+00E7)
#
# A correção usa o fcitx5 como método de entrada do KWin. O fcitx5 usa a
# tabela Compose do locale pt_BR.UTF-8, onde dead_acute + c = ç.
#
# Uso:
#   ./cedilla-fix.sh                 aplica a correção
#   ./cedilla-fix.sh --undo          reverte a correção
#   ./cedilla-fix.sh --skip-packages aplica sem instalar/remover pacotes
#   ./cedilla-fix.sh --undo --remove-packages
#                                    reverte e remove os pacotes do fcitx5
#
# Não execute como root. O script faz backup dos arquivos alterados em
# ~/.local/share/cedilla-fix-backup/ e exige logout/login para o KWin reler
# a configuração de método de entrada.

set -Eeuo pipefail

SCRIPT_VERSION="1.0.0"

readonly DESKTOP_TARGET="/usr/share/applications/org.fcitx.Fcitx5.desktop"
readonly FCITX_BIN="/usr/bin/fcitx5"

readonly WAYLAND_KEY="Allow Overriding System XKB Settings"
readonly WAYLAND_VALUE="False"

readonly FLAG="--enable-wayland-ime"
readonly FLAG_HEADER="# Correção do compose de cedilha (dead_acute + c -> ç) via fcitx5"

readonly ENV_KEY="XMODIFIERS"
readonly ENV_VALUE="@im=fcitx"
readonly ENV_HEADER_1="# Usa o fcitx5 como método de entrada em aplicativos XWayland (XIM)."
readonly ENV_HEADER_2="# Aplicativos Wayland nativos usam o text-input do KWin automaticamente."

readonly -a PACKAGES=(fcitx5 fcitx5-qt fcitx5-gtk fcitx5-configtool)
readonly -a PACKAGES_TO_REMOVE=(fcitx5 fcitx5-qt fcitx5-gtk fcitx5-configtool xcb-imdkit yoga)

MODE="apply"
SKIP_PACKAGES=0
REMOVE_PACKAGES=0

usage() {
    cat <<'EOF'
cedilla-fix.sh - corrige dead_acute + c -> ç no KDE Plasma 6 / Wayland

Uso:
  ./cedilla-fix.sh [--undo] [--skip-packages] [--remove-packages]

Opções:
  --undo               Reverte a configuração aplicada.
  --skip-packages      Não instala nem remove pacotes.
  --remove-packages    Com --undo, remove os pacotes do fcitx5.
  -h, --help           Mostra esta ajuda.

O que o modo de aplicação faz:
  1. Instala fcitx5, fcitx5-qt, fcitx5-gtk e fcitx5-configtool (Arch/pacman).
  2. Define o fcitx5 como método de entrada do KWin em ~/.config/kwinrc.
  3. Impede o fcitx5 de sobrescrever o layout XKB do KDE.
  4. Oculta o autostart do fcitx5 para não iniciar duas vezes.
  5. Adiciona --enable-wayland-ime às flags do Brave e do Obsidian.
  6. Define XMODIFIERS=@im=fcitx para aplicativos XWayland.
  7. Mantém o layout us(intl) do KDE e verifica a configuração.

Requisitos:
  - Arch Linux ou derivado com pacman (ou usar --skip-packages).
  - KDE Plasma 6 com Wayland e os comandos kwriteconfig6/kreadconfig6.
  - Locale pt_BR.UTF-8 disponível. O fcitx5 usa a tabela Compose desse locale.
  - Executar como usuário comum, nunca como root.

Depois de aplicar ou reverter, saia da sessão e entre novamente: o KWin só
lê a configuração de método de entrada na inicialização da sessão.
EOF
}

info() { printf '==> %s\n' "$*"; }
ok()   { printf '  ok  %s\n' "$*"; }
warn() { printf 'aviso: %s\n' "$*" >&2; }
die()  { printf 'erro: %s\n' "$*" >&2; exit 1; }

while (($# > 0)); do
    case "$1" in
        --undo)
            MODE="undo"
            ;;
        --skip-packages)
            SKIP_PACKAGES=1
            ;;
        --remove-packages)
            REMOVE_PACKAGES=1
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            die "opção desconhecida: $1 (use --help)"
            ;;
    esac
    shift
done

if ((EUID == 0)); then
    die "não execute este script como root. Use seu usuário comum."
fi
if ((REMOVE_PACKAGES == 1)) && [[ "$MODE" != "undo" ]]; then
    die "--remove-packages só pode ser usado junto com --undo."
fi
if ((REMOVE_PACKAGES == 1 && SKIP_PACKAGES == 1)); then
    die "--remove-packages e --skip-packages não podem ser usados juntos."
fi

[[ -n "${HOME:-}" && "$HOME" != "/" ]] || die "HOME inválido."
[[ -d "$HOME" ]] || die "HOME não existe: $HOME"

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
[[ "$CONFIG_HOME" == /* ]] || die "XDG_CONFIG_HOME precisa ser um caminho absoluto."
[[ "$DATA_HOME" == /* ]] || die "XDG_DATA_HOME precisa ser um caminho absoluto."

readonly KWINRC="$CONFIG_HOME/kwinrc"
readonly KXKBRC="$CONFIG_HOME/kxkbrc"
readonly WAYLAND_CONF="$CONFIG_HOME/fcitx5/conf/wayland.conf"
readonly AUTOSTART_FILE="$CONFIG_HOME/autostart/org.fcitx.Fcitx5.desktop"
readonly BRAVE_FLAGS="$CONFIG_HOME/brave-flags.conf"
readonly OBSIDIAN_FLAGS="$CONFIG_HOME/obsidian/user-flags.conf"
readonly ENV_FILE="$CONFIG_HOME/environment.d/10-fcitx.conf"

readonly BACKUP_ROOT="$DATA_HOME/cedilla-fix-backup"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR=""

readonly -a MANAGED_FILES=(
    "$KWINRC"
    "$WAYLAND_CONF"
    "$AUTOSTART_FILE"
    "$BRAVE_FLAGS"
    "$OBSIDIAN_FLAGS"
    "$ENV_FILE"
)

# kxkbrc não é alterado; é copiado para o backup como referência do layout.
readonly -a REFERENCE_FILES=(
    "$KXKBRC"
)

# ------------------------------- utilitários -------------------------------

trim() {
    local s="$1"
    s="${s#"${s%%[![:space:]]*}"}"
    s="${s%"${s##*[![:space:]]}"}"
    printf '%s\n' "$s"
}

get_key_value() {
    local file="$1" key="$2" line k
    [[ -f "$file" ]] || return 1

    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ "$line" == *=* ]] || continue
        k="$(trim "${line%%=*}")"
        if [[ "$k" == "$key" ]]; then
            trim "${line#*=}"
            return 0
        fi
    done < "$file"

    return 1
}

key_value_or_empty() {
    get_key_value "$1" "$2" 2>/dev/null || true
}

has_key_value() {
    local value
    value="$(key_value_or_empty "$1" "$2")"
    [[ "$value" == "$3" ]]
}

set_key_value_file() {
    local file="$1" key="$2" value="$3"
    local dir tmp

    dir="$(dirname -- "$file")"
    mkdir -p -- "$dir"

    if [[ ! -e "$file" ]]; then
        printf '%s=%s\n' "$key" "$value" > "$file"
        chmod 644 "$file" 2>/dev/null || true
        return 0
    fi

    tmp="$(mktemp --tmpdir="$dir" ".cedilla-fix.XXXXXX")"
    awk -v key="$key" -v value="$value" '
        function trim(s) {
            sub(/^[ \t]+/, "", s)
            sub(/[ \t]+$/, "", s)
            return s
        }
        {
            eq = index($0, "=")
            if (eq > 0) {
                k = trim(substr($0, 1, eq - 1))
                if (k == key) {
                    if (!done) {
                        print key "=" value
                        done = 1
                    }
                    next
                }
            }
            print
        }
        END {
            if (!done) {
                print key "=" value
            }
        }
    ' "$file" > "$tmp"

    chmod --reference="$file" "$tmp" 2>/dev/null || chmod 644 "$tmp"
    mv -f -- "$tmp" "$file"
}

remove_key_file() {
    local file="$1" key="$2"
    local dir tmp

    [[ -f "$file" ]] || return 0

    dir="$(dirname -- "$file")"
    tmp="$(mktemp --tmpdir="$dir" ".cedilla-fix.XXXXXX")"

    awk -v key="$key" '
        function trim(s) {
            sub(/^[ \t]+/, "", s)
            sub(/[ \t]+$/, "", s)
            return s
        }
        {
            eq = index($0, "=")
            if (eq > 0 && trim(substr($0, 1, eq - 1)) == key) {
                next
            }
            print
        }
    ' "$file" > "$tmp"

    if ! grep -q '[^[:space:]]' "$tmp"; then
        rm -f -- "$file" "$tmp"
    else
        chmod --reference="$file" "$tmp" 2>/dev/null || chmod 644 "$tmp"
        mv -f -- "$tmp" "$file"
    fi
}

remove_exact_lines() {
    local file="$1"
    shift
    local dir tmp patterns

    [[ -f "$file" ]] || return 0

    dir="$(dirname -- "$file")"
    tmp="$(mktemp --tmpdir="$dir" ".cedilla-fix.XXXXXX")"
    patterns="${tmp}.patterns"

    printf '%s\n' "$@" > "$patterns"
    awk 'NR == FNR { skip[$0] = 1; next } !($0 in skip)' "$patterns" "$file" > "$tmp"
    rm -f -- "$patterns"

    if ! grep -q '[^[:space:]]' "$tmp"; then
        rm -f -- "$file" "$tmp"
    else
        chmod --reference="$file" "$tmp" 2>/dev/null || chmod 644 "$tmp"
        mv -f -- "$tmp" "$file"
    fi
}

append_line() {
    local file="$1" line="$2"
    mkdir -p -- "$(dirname -- "$file")"

    if [[ -s "$file" ]]; then
        if [[ "$(tail -c 1 -- "$file" | wc -l)" -eq 0 ]]; then
            printf '\n' >> "$file"
        fi
    fi

    printf '%s\n' "$line" >> "$file"
}

autostart_content() {
    cat <<'EOF'
[Desktop Entry]
Type=Application
Name=Fcitx 5
Exec=/usr/bin/fcitx5
Hidden=true
X-GNOME-Autostart-enabled=false
EOF
}

ensure_autostart() {
    local dir tmp

    if [[ -e "$AUTOSTART_FILE" ]] && cmp -s <(autostart_content) "$AUTOSTART_FILE"; then
        return 0
    fi

    dir="$(dirname -- "$AUTOSTART_FILE")"
    mkdir -p -- "$dir"
    tmp="$(mktemp --tmpdir="$dir" ".cedilla-fix.XXXXXX")"
    autostart_content > "$tmp"
    chmod 644 "$tmp"
    mv -f -- "$tmp" "$AUTOSTART_FILE"
}

ensure_flag_file() {
    local file="$1"

    if [[ ! -e "$file" ]]; then
        mkdir -p -- "$(dirname -- "$file")"
        printf '%s\n%s\n' "$FLAG_HEADER" "$FLAG" > "$file"
        chmod 644 "$file" 2>/dev/null || true
        return 0
    fi

    if ! grep -qxF -- "$FLAG" "$file"; then
        append_line "$file" "$FLAG"
    fi
}

ensure_env_file() {
    local current

    if [[ ! -e "$ENV_FILE" ]]; then
        mkdir -p -- "$(dirname -- "$ENV_FILE")"
        printf '%s\n%s\n%s=%s\n' \
            "$ENV_HEADER_1" "$ENV_HEADER_2" "$ENV_KEY" "$ENV_VALUE" > "$ENV_FILE"
        chmod 644 "$ENV_FILE" 2>/dev/null || true
        return 0
    fi

    if current="$(get_key_value "$ENV_FILE" "$ENV_KEY")"; then
        if [[ "$current" != "$ENV_VALUE" ]]; then
            set_key_value_file "$ENV_FILE" "$ENV_KEY" "$ENV_VALUE"
        fi
    else
        append_line "$ENV_FILE" "$ENV_KEY=$ENV_VALUE"
    fi
}

kwin_input_method() {
    kreadconfig6 --file "$KWINRC" --group Wayland --key InputMethod --default "" 2>/dev/null || true
}

# --------------------------------- backups ---------------------------------

relpath() {
    local path="$1"
    if [[ "$path" == "$HOME"/* ]]; then
        printf '%s\n' "${path#"$HOME"/}"
    else
        printf 'external%s\n' "$path"
    fi
}

write_backup_readme() {
    local kind="$1"

    cat > "$BACKUP_DIR/README.txt" <<EOF
Backup gerado por cedilla-fix.sh $SCRIPT_VERSION
Data: $(date '+%Y-%m-%d %H:%M:%S')
Tipo: $kind

Arquivos preservados em: files/
O arquivo kxkbrc é apenas referência; o layout do KDE não é alterado.

Configuração aplicada:
  KWin InputMethod = $DESKTOP_TARGET
  $WAYLAND_KEY=$WAYLAND_VALUE
  autostart do fcitx5 oculto em $AUTOSTART_FILE
  $FLAG em $BRAVE_FLAGS e $OBSIDIAN_FLAGS
  $ENV_KEY=$ENV_VALUE em $ENV_FILE

Para reverter:
  $0 --undo

Para remover também os pacotes do fcitx5:
  $0 --undo --remove-packages

O KWin só relê InputMethod ao iniciar uma nova sessão.
EOF
}

init_backup() {
    local kind="$1"
    local file rel

    [[ -n "$BACKUP_DIR" ]] && return 0

    if [[ "$kind" == "undo" ]]; then
        BACKUP_DIR="$BACKUP_ROOT/${STAMP}-undo"
    else
        BACKUP_DIR="$BACKUP_ROOT/${STAMP}"
    fi

    # Evita colisão se o script for executado duas vezes no mesmo segundo.
    if [[ -e "$BACKUP_DIR" ]]; then
        BACKUP_DIR="${BACKUP_DIR}-$$"
    fi

    mkdir -p -- "$BACKUP_DIR/files"
    : > "$BACKUP_DIR/manifest"

    for file in "${MANAGED_FILES[@]}" "${REFERENCE_FILES[@]}"; do
        rel="$(relpath "$file")"
        if [[ -e "$file" || -L "$file" ]]; then
            mkdir -p -- "$(dirname -- "$BACKUP_DIR/files/$rel")"
            cp -a -- "$file" "$BACKUP_DIR/files/$rel"
            printf 'present\t%s\n' "$rel" >> "$BACKUP_DIR/manifest"
        else
            printf 'absent\t%s\n' "$rel" >> "$BACKUP_DIR/manifest"
        fi
    done

    write_backup_readme "$kind"
    info "backup criado em $BACKUP_DIR"
}

latest_apply_backup() {
    [[ -d "$BACKUP_ROOT" ]] || return 0

    find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d \
        ! -name '*-undo*' -printf '%f\n' 2>/dev/null \
        | sort -r \
        | head -n 1
}

prior_file() {
    local path="$1" rel
    [[ -n "${PRIOR_BACKUP:-}" ]] || return 1

    rel="$(relpath "$path")"
    [[ -e "$PRIOR_BACKUP/files/$rel" || -L "$PRIOR_BACKUP/files/$rel" ]] || return 1
    printf '%s\n' "$PRIOR_BACKUP/files/$rel"
}

# --------------------------- ambiente e pacotes ----------------------------

check_environment() {
    if [[ "${XDG_SESSION_TYPE:-}" != "wayland" ]]; then
        warn "a sessão atual não parece ser Wayland (XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-vazio})."
        warn "a correção foi feita para KDE Plasma 6 em Wayland."
    fi

    case "${XDG_CURRENT_DESKTOP:-}" in
        *KDE*|*kde*) ;;
        *)
            warn "a sessão atual não parece ser KDE (XDG_CURRENT_DESKTOP=${XDG_CURRENT_DESKTOP:-vazio})."
            ;;
    esac

    local current_locale="${LC_ALL:-${LC_CTYPE:-${LANG:-}}}"
    if [[ ! "$current_locale" =~ ^pt_BR(\.|$) ]]; then
        warn "locale atual (${current_locale:-vazio}) não é pt_BR.*."
        warn "o fcitx5 usa a tabela Compose do locale; sem pt_BR.UTF-8, ' + c pode virar ć."
    fi

    if ! locale -a 2>/dev/null | grep -qiE '^pt_BR\.(utf-?8)$'; then
        warn "locale pt_BR.UTF-8 não parece estar gerado neste sistema."
    fi
}

require_kde_tools() {
    command -v kwriteconfig6 >/dev/null 2>&1 \
        || die "kwriteconfig6 não encontrado. Este script requer KDE Plasma 6."
    command -v kreadconfig6 >/dev/null 2>&1 \
        || die "kreadconfig6 não encontrado. Este script requer KDE Plasma 6."
}

require_package_tools() {
    command -v pacman >/dev/null 2>&1 \
        || die "pacman não encontrado. Use --skip-packages se os pacotes já estiverem instalados."
    command -v sudo >/dev/null 2>&1 \
        || die "sudo não encontrado."
}

install_packages() {
    local pkg
    local -a missing=()

    if ((SKIP_PACKAGES == 1)); then
        info "instalação de pacotes ignorada (--skip-packages)"
        return 0
    fi

    require_package_tools

    for pkg in "${PACKAGES[@]}"; do
        if ! pacman -Q "$pkg" >/dev/null 2>&1; then
            missing+=("$pkg")
        fi
    done

    if ((${#missing[@]} == 0)); then
        info "pacotes do fcitx5 já estão instalados"
        return 0
    fi

    info "instalando pacotes: ${missing[*]}"
    sudo pacman -S --needed --noconfirm "${missing[@]}"
}

remove_packages() {
    local pkg
    local -a installed=()

    ((REMOVE_PACKAGES == 1)) || return 0

    require_package_tools

    for pkg in "${PACKAGES_TO_REMOVE[@]}"; do
        if pacman -Q "$pkg" >/dev/null 2>&1; then
            installed+=("$pkg")
        fi
    done

    if ((${#installed[@]} == 0)); then
        info "nenhum pacote do fcitx5 para remover"
        return 0
    fi

    info "removendo pacotes: ${installed[*]}"
    sudo pacman -Rns --noconfirm "${installed[@]}"
}

# -------------------------- aplicação da correção --------------------------

apply_is_applied() {
    [[ "$(kwin_input_method)" == "$DESKTOP_TARGET" ]] || return 1
    has_key_value "$WAYLAND_CONF" "$WAYLAND_KEY" "$WAYLAND_VALUE" || return 1
    [[ -e "$AUTOSTART_FILE" ]] || return 1
    cmp -s <(autostart_content) "$AUTOSTART_FILE" || return 1
    [[ -f "$BRAVE_FLAGS" ]] || return 1
    grep -qxF -- "$FLAG" "$BRAVE_FLAGS" || return 1
    [[ -f "$OBSIDIAN_FLAGS" ]] || return 1
    grep -qxF -- "$FLAG" "$OBSIDIAN_FLAGS" || return 1
    has_key_value "$ENV_FILE" "$ENV_KEY" "$ENV_VALUE" || return 1
    return 0
}

apply_fix() {
    check_environment
    require_kde_tools
    install_packages

    [[ -x "$FCITX_BIN" ]] || die "$FCITX_BIN não existe. Instale o fcitx5 ou remova --skip-packages."
    [[ -f "$DESKTOP_TARGET" ]] || die "entrada desktop não encontrada: $DESKTOP_TARGET"

    if apply_is_applied; then
        info "a configuração já está aplicada; nada foi alterado"
    else
        init_backup "apply"

        info "definindo o fcitx5 como método de entrada do KWin"
        kwriteconfig6 --file "$KWINRC" --group Wayland --key InputMethod "$DESKTOP_TARGET"

        info "configurando o fcitx5 para não sobrescrever o XKB do KDE"
        set_key_value_file "$WAYLAND_CONF" "$WAYLAND_KEY" "$WAYLAND_VALUE"

        info "ocultando o autostart duplicado do fcitx5"
        ensure_autostart

        info "adicionando $FLAG ao Brave"
        ensure_flag_file "$BRAVE_FLAGS"

        info "adicionando $FLAG ao Obsidian"
        ensure_flag_file "$OBSIDIAN_FLAGS"

        info "configurando $ENV_KEY para aplicativos XWayland"
        ensure_env_file
    fi

    verify_apply
    print_apply_next_steps
}

verify_apply() {
    local failures=0
    local value layout variant

    value="$(kwin_input_method)"
    if [[ "$value" == "$DESKTOP_TARGET" ]]; then
        ok "KWin InputMethod = $DESKTOP_TARGET"
    else
        printf 'erro: KWin InputMethod está como "%s"\n' "$value" >&2
        failures=$((failures + 1))
    fi

    value="$(key_value_or_empty "$WAYLAND_CONF" "$WAYLAND_KEY")"
    if [[ "$value" == "$WAYLAND_VALUE" ]]; then
        ok "$WAYLAND_KEY=$WAYLAND_VALUE"
    else
        printf 'erro: %s está como "%s"\n' "$WAYLAND_KEY" "$value" >&2
        failures=$((failures + 1))
    fi

    if [[ -e "$AUTOSTART_FILE" ]] && cmp -s <(autostart_content) "$AUTOSTART_FILE"; then
        ok "autostart do fcitx5 oculto"
    else
        printf 'erro: autostart do fcitx5 não está no formato esperado\n' >&2
        failures=$((failures + 1))
    fi

    if [[ -f "$BRAVE_FLAGS" ]] && grep -qxF -- "$FLAG" "$BRAVE_FLAGS"; then
        ok "Brave: $FLAG"
    else
        printf 'erro: flag do Brave ausente\n' >&2
        failures=$((failures + 1))
    fi

    if [[ -f "$OBSIDIAN_FLAGS" ]] && grep -qxF -- "$FLAG" "$OBSIDIAN_FLAGS"; then
        ok "Obsidian: $FLAG"
    else
        printf 'erro: flag do Obsidian ausente\n' >&2
        failures=$((failures + 1))
    fi

    value="$(key_value_or_empty "$ENV_FILE" "$ENV_KEY")"
    if [[ "$value" == "$ENV_VALUE" ]]; then
        ok "$ENV_KEY=$ENV_VALUE"
    else
        printf 'erro: %s está como "%s"\n' "$ENV_KEY" "$value" >&2
        failures=$((failures + 1))
    fi

    if [[ -r /usr/share/X11/locale/pt_BR.UTF-8/Compose ]]; then
        if grep -qE '^<dead_acute>[[:space:]]+<c>.*ccedilla' /usr/share/X11/locale/pt_BR.UTF-8/Compose; then
            ok "Compose pt_BR: dead_acute + c = ccedilla (ç)"
        else
            printf 'erro: tabela Compose pt_BR não contém dead_acute + c -> ccedilla\n' >&2
            failures=$((failures + 1))
        fi
    else
        warn "arquivo Compose pt_BR não encontrado; não foi possível verificar a tabela."
    fi

    if [[ -f "$KXKBRC" ]]; then
        layout="$(kreadconfig6 --file "$KXKBRC" --group Layout --key LayoutList --default "" 2>/dev/null || true)"
        variant="$(kreadconfig6 --file "$KXKBRC" --group Layout --key VariantList --default "" 2>/dev/null || true)"
        if [[ "$layout" == *us* && "$variant" == *intl* ]]; then
            ok "layout do KDE mantido em us(intl)"
        else
            warn "layout atual não é us(intl) (LayoutList=$layout VariantList=$variant)."
            warn "a correção foi pensada para esse layout; ele não foi alterado."
        fi
    fi

    ((failures == 0)) || die "a verificação falhou em $failures item(ns)."
    info "verificação concluída com sucesso"
}

print_apply_next_steps() {
    cat <<'EOF'

Próximos passos:
  1. Saia da sessão e entre novamente.
     O KWin só lê InputMethod ao iniciar uma nova sessão.
  2. Abra Brave e Obsidian e teste: ' seguido de c deve produzir ç.
     AltGr + , continua funcionando como alternativa.

Verificação depois do novo login:
  pgrep -a fcitx5
  qdbus6 org.kde.KWin /VirtualKeyboard \
    org.freedesktop.DBus.Properties.Get \
    org.kde.kwin.VirtualKeyboard available

O segundo comando deve retornar "true".
EOF
}

# ------------------------------- reversão ----------------------------------

undo_flag_file() {
    local file="$1"
    local old_file old_had_flag=0

    if old_file="$(prior_file "$file")"; then
        if grep -qxF -- "$FLAG" "$old_file"; then
            old_had_flag=1
        fi
    fi

    if ((old_had_flag == 1)); then
        info "flag já existia antes do script em $file; mantida"
        return 0
    fi

    [[ -f "$file" ]] || return 0

    if ! grep -qxF -- "$FLAG" "$file"; then
        return 0
    fi

    info "removendo $FLAG de $file"
    remove_exact_lines "$file" "$FLAG_HEADER" "$FLAG"
}

undo_env_file() {
    local old_file old_value current_value

    if ! current_value="$(get_key_value "$ENV_FILE" "$ENV_KEY")"; then
        return 0
    fi

    if [[ "$current_value" != "$ENV_VALUE" ]]; then
        warn "$ENV_KEY em $ENV_FILE foi alterado depois do script; mantido como está."
        return 0
    fi

    if old_file="$(prior_file "$ENV_FILE")"; then
        if old_value="$(get_key_value "$old_file" "$ENV_KEY")"; then
            if [[ "$old_value" == "$current_value" ]]; then
                info "$ENV_KEY já era o valor atual antes do script; mantido"
                return 0
            fi
            info "restaurando $ENV_KEY=$old_value em $ENV_FILE"
            set_key_value_file "$ENV_FILE" "$ENV_KEY" "$old_value"
            return 0
        fi
    fi

    info "removendo $ENV_KEY de $ENV_FILE"
    remove_key_file "$ENV_FILE" "$ENV_KEY"
    remove_exact_lines "$ENV_FILE" "$ENV_HEADER_1" "$ENV_HEADER_2"
}

undo_wayland_conf() {
    local old_file old_value current_value

    if ! current_value="$(get_key_value "$WAYLAND_CONF" "$WAYLAND_KEY")"; then
        return 0
    fi

    if [[ "$current_value" != "$WAYLAND_VALUE" ]]; then
        warn "$WAYLAND_KEY foi alterado depois do script; mantido como está."
        return 0
    fi

    if old_file="$(prior_file "$WAYLAND_CONF")"; then
        if old_value="$(get_key_value "$old_file" "$WAYLAND_KEY")"; then
            if [[ "$old_value" == "$current_value" ]]; then
                info "$WAYLAND_KEY já era o valor atual antes do script; mantido"
                return 0
            fi
            info "restaurando $WAYLAND_KEY=$old_value"
            set_key_value_file "$WAYLAND_CONF" "$WAYLAND_KEY" "$old_value"
            return 0
        fi
    fi

    info "removendo $WAYLAND_KEY de $WAYLAND_CONF"
    remove_key_file "$WAYLAND_CONF" "$WAYLAND_KEY"
}

undo_autostart() {
    local old_file

    [[ -f "$AUTOSTART_FILE" ]] || return 0

    if ! cmp -s <(autostart_content) "$AUTOSTART_FILE"; then
        warn "autostart do fcitx5 foi alterado depois do script; mantido como está."
        return 0
    fi

    if old_file="$(prior_file "$AUTOSTART_FILE")"; then
        info "restaurando autostart original do fcitx5"
        cp -a -- "$old_file" "$AUTOSTART_FILE"
    else
        info "removendo autostart criado pelo script"
        rm -f -- "$AUTOSTART_FILE"
    fi
}

undo_kwin_input_method() {
    local current_value old_file old_value

    current_value="$(kwin_input_method)"

    if [[ -z "$current_value" ]]; then
        return 0
    fi

    if [[ "$current_value" != "$DESKTOP_TARGET" ]]; then
        warn "InputMethod atual ($current_value) não é o configurado pelo script; mantido."
        return 0
    fi

    old_value=""
    if old_file="$(prior_file "$KWINRC")"; then
        old_value="$(kreadconfig6 --file "$old_file" --group Wayland \
            --key InputMethod --default "" 2>/dev/null || true)"
    fi

    if [[ -n "$old_value" && "$old_value" == "$DESKTOP_TARGET" ]]; then
        info "InputMethod já era o valor atual antes do script; mantido"
    elif [[ -n "$old_value" ]]; then
        info "restaurando KWin InputMethod = $old_value"
        kwriteconfig6 --file "$KWINRC" --group Wayland --key InputMethod "$old_value"
    else
        info "removendo KWin InputMethod"
        kwriteconfig6 --file "$KWINRC" --group Wayland --key InputMethod --delete
    fi
}

undo_fix() {
    local prior

    require_kde_tools

    prior="$(latest_apply_backup)"
    PRIOR_BACKUP=""
    if [[ -n "$prior" && -d "$BACKUP_ROOT/$prior" ]]; then
        PRIOR_BACKUP="$BACKUP_ROOT/$prior"
    fi

    init_backup "undo"

    undo_kwin_input_method
    undo_wayland_conf
    undo_autostart
    undo_flag_file "$BRAVE_FLAGS"
    undo_flag_file "$OBSIDIAN_FLAGS"
    undo_env_file

    remove_packages

    cat <<'EOF'

Reversão concluída.
  1. Saia da sessão e entre novamente para o KWin deixar de usar o fcitx5.
  2. Confira se ' + c voltou ao comportamento anterior.
EOF

    if ((REMOVE_PACKAGES == 0)); then
        cat <<'EOF'

Os pacotes do fcitx5 foram mantidos. Para removê-los:
  ./cedilla-fix.sh --undo --remove-packages
EOF
    fi
}

# --------------------------------- main ------------------------------------

if [[ "$MODE" == "apply" ]]; then
    apply_fix
else
    undo_fix
fi
