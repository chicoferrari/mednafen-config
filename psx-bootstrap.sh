#!/usr/bin/env bash
#
# psx-bootstrap.sh — aplica o perfil base do Mednafen (PSX) no mednafen.cfg.
#
# O cfg do Mednafen e flat ("chave valor", 1 por linha, sem secoes). Este
# script faz UPSERT: substitui a linha se a chave existe, adiciona no fim se
# nao existe. Idempotente, com backup. Funciona ate em cfg vazio.
#
# Os defaults do Mednafen ja sao accuracy-correct (por isso escolhemos ele);
# entao o perfil so muda o que de fato ajuda no uso. Ajustes visuais ficam
# documentados (opcionais) no config.example.cfg.
#
# Uso:
#   ./psx-bootstrap.sh
#   MEDNAFEN_CFG=/caminho/mednafen.cfg ./psx-bootstrap.sh
#
set -euo pipefail

MEDNAFEN_CFG="${MEDNAFEN_CFG:-$HOME/.mednafen/mednafen.cfg}"

# chave|valor
declare -a PROFILE=(
  "psx.input.port1|dualshock"     # pad com analogico (DualShock) no P1
  "psx.input.port2|dualshock"     # idem P2
  "psx.region_autodetect|1"       # detecta regiao pela BIOS/jogo
  "sound.driver|sdl"              # saida via SDL -> PipeWire (evita ALSA hw:0 exclusivo)
  "psx.bios_jp|scph7000.bin"      # BIOS JP (serie 7000 — ajuste se usar outra)
  "psx.bios_na|scph7001.bin"      # BIOS NA
  "psx.bios_eu|scph7002.bin"      # BIOS EU
)

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

# cfg_set FILE KEY VALUE — substitui a linha "KEY ..." ou adiciona no fim
cfg_set() {
  local file="$1" key="$2" value="$3"
  awk -v key="$key" -v value="$value" '
    BEGIN { done=0 }
    { if (!done && $1==key) { print key " " value; done=1; next } print }
    END { if (!done) print key " " value }
  ' "$file" > "$file.tmp"
}

[[ -f "$MEDNAFEN_CFG" ]] || die "mednafen.cfg nao encontrado: $MEDNAFEN_CFG
Rode 'mednafen' uma vez pra cria-lo, ou defina MEDNAFEN_CFG=/caminho"
command -v awk >/dev/null || die "awk nao encontrado"

backup="${MEDNAFEN_CFG}.bak.$(date +%Y%m%d-%H%M%S)"
cp -- "$MEDNAFEN_CFG" "$backup"
log "Backup: $backup"
log "Aplicando perfil base (upsert)..."

for entry in "${PROFILE[@]}"; do
  key="${entry%%|*}"; value="${entry#*|}"
  cfg_set "$MEDNAFEN_CFG" "$key" "$value"
  mv -- "$MEDNAFEN_CFG.tmp" "$MEDNAFEN_CFG"
  printf '    %-22s %s\n' "$key" "$value"
done

log "Pronto (idempotente). Reverter: cp \"$backup\" \"$MEDNAFEN_CFG\""
log "Ajustes visuais opcionais (shader/scaler/overscan): ver config.example.cfg"