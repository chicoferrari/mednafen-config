#!/usr/bin/env bash
#
# bios-verify.sh — valida as 3 BIOS regionais do PSX contra fingerprints
# pinados. Trust-on-first-use: gera bios.lock na 1a vez; depois valida.
#
# O .lock guarda so os hashes (impressao digital), nunca o firmware — pode
# ser versionado. Os .bin ficam de fora (vide .gitignore).
#
# Uso:
#   ./bios-verify.sh
#   MEDNAFEN_DIR=/caminho ./bios-verify.sh
#
set -euo pipefail

MEDNAFEN_DIR="${MEDNAFEN_DIR:-$HOME/.mednafen}"
FW="${FW:-$MEDNAFEN_DIR/firmware}"
LOCK="${BIOS_LOCK:-$(dirname "$0")/bios.lock}"
BIOS=(scph7000.bin scph7001.bin scph7002.bin)

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

# confere presenca
missing=()
for b in "${BIOS[@]}"; do [[ -f "$FW/$b" ]] || missing+=("$b"); done
(( ${#missing[@]} )) && die "BIOS faltando em $FW: ${missing[*]}"

# calcula hashes atuais
declare -A cur
for b in "${BIOS[@]}"; do
  cur[$b]="$(sha256sum "$FW/$b" | awk '{print $1}')"
done

# TOFU: gera lock na 1a vez
if [[ ! -f "$LOCK" ]]; then
  : > "$LOCK"
  for b in "${BIOS[@]}"; do printf '%s  %s\n' "${cur[$b]}" "$b" >> "$LOCK"; done
  log "bios.lock gerado (trust-on-first-use):"
  cat "$LOCK"
  warn "Faca commit do bios.lock pra pinar o contrato."
  exit 0
fi

# valida cada uma
fail=0
for b in "${BIOS[@]}"; do
  exp="$(awk -v f="$b" '$2==f {print $1}' "$LOCK")"
  [[ -n "$exp" ]] || { warn "sem hash pinado para $b em $LOCK"; fail=1; continue; }
  if [[ "${cur[$b]}" == "$exp" ]]; then
    log "OK: $b"
  else
    warn "DIVERGE: $b
  esperado: $exp
  atual:    ${cur[$b]}"
    fail=1
  fi
done

(( fail )) && die "BIOS diverge do pinado. Se a troca foi intencional: rm \"$LOCK\" && ./bios-verify.sh"
log "Todas as BIOS conferem."
