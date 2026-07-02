#!/usr/bin/env bash
#
# apply-input.sh — injeta o mapeamento do 8BitDo (input_configs/8bitdo.cfg)
# no mednafen.cfg, via upsert (substitui a linha se a chave existe, adiciona
# se nao). Idempotente, com backup.
#
# O Mednafen guarda o input dentro do proprio mednafen.cfg (nao ha arquivo
# de profile separado), entao versionamos as linhas aqui e re-aplicamos com
# este script — reproduzivel numa maquina nova sem refazer o mapeamento.
#
# Uso:
#   ./apply-input.sh
#   MEDNAFEN_CFG=/caminho/mednafen.cfg ./apply-input.sh
#
set -euo pipefail

MEDNAFEN_CFG="${MEDNAFEN_CFG:-$HOME/.mednafen/mednafen.cfg}"
PROFILE="${PROFILE:-$(dirname "$0")/input_configs/8bitdo.cfg}"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

[[ -f "$MEDNAFEN_CFG" ]] || die "mednafen.cfg nao encontrado: $MEDNAFEN_CFG"
[[ -f "$PROFILE" ]]      || die "profile nao encontrado: $PROFILE"

backup="${MEDNAFEN_CFG}.bak.$(date +%Y%m%d-%H%M%S)"
cp -- "$MEDNAFEN_CFG" "$backup"
log "Backup: $backup"
log "Injetando $(basename "$PROFILE") no mednafen.cfg..."

count=0
while IFS= read -r line; do
  # pula comentarios (;) e linhas vazias
  case "$line" in ''|';'*) continue;; esac
  key="${line%% *}"
  awk -v key="$key" -v repl="$line" '
    BEGIN { done=0 }
    { if (!done && $1==key) { print repl; done=1; next } print }
    END { if (!done) print repl }
  ' "$MEDNAFEN_CFG" > "$MEDNAFEN_CFG.tmp"
  mv -- "$MEDNAFEN_CFG.tmp" "$MEDNAFEN_CFG"
  count=$((count+1))
done < "$PROFILE"

log "Pronto: $count chaves de input aplicadas."
log "Reverter: cp \"$backup\" \"$MEDNAFEN_CFG\""
