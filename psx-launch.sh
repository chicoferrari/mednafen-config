#!/usr/bin/env bash
#
# psx-launch.sh — wrapper de launch do Mednafen (PSX)
#
# - Sem argumento: picker fzf nas imagens de jogo da pasta.
# - Com path: roda direto.
# - Pre-load: aquece o page cache com os arquivos de dados reais da imagem
#   antes do exec (resolve .cue/.m3u/.ccd/.toc, nao so o container). Suaviza
#   o load inicial do cdrom.image_memcache em mount lento. PRELOAD=0 desliga.
# Mednafen e leve pro 6800H, entao nao mexemos no governor (diferente do RPCS3).
#
# Uso:
#   ./psx-launch.sh
#   ./psx-launch.sh "/path/jogo.cue"
#   PRELOAD=0 ./psx-launch.sh          # pula o aquecimento de cache
#
set -euo pipefail

MEDNAFEN_BIN="${MEDNAFEN_BIN:-mednafen}"
MEDNAFEN_DIR="${MEDNAFEN_DIR:-$HOME/.mednafen}"
GAMES_DIR="${GAMES_DIR:-/media/GameStorage/roms/PlayStation}"
PRELOAD="${PRELOAD:-1}"
# extensoes que o Mednafen PSX aceita (multi-disco via .m3u)
EXTS="cue chd m3u pbp ccd toc"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

command -v "$MEDNAFEN_BIN" >/dev/null || die "$MEDNAFEN_BIN nao encontrado (pacman -S mednafen)"

# --- BIOS sanity (3 regionais) ----------------------------------------------
# Set scph700x, fixado via psx.bios_jp/na/eu no perfil (override do 550x default).
fw="$MEDNAFEN_DIR/firmware"
missing=()
for b in scph7000.bin scph7001.bin scph7002.bin; do
  [[ -f "$fw/$b" ]] || missing+=("$b")
done
if (( ${#missing[@]} )); then
  die "BIOS faltando em $fw: ${missing[*]}
PSX no Mednafen exige as 3 regionais (JP/NA/EU)."
fi

# valida fingerprint se o verify estiver presente (mismatch e fatal)
_verify="$(dirname "$0")/bios-verify.sh"
if [[ -x "$_verify" ]]; then
  MEDNAFEN_DIR="$MEDNAFEN_DIR" "$_verify"
fi

# --- Resolve imagem ---------------------------------------------------------
game="${1:-}"
if [[ -z "$game" ]]; then
  command -v fzf >/dev/null || die "sem argumento e sem fzf (pacman -S fzf) ou passe o arquivo direto"
  [[ -d "$GAMES_DIR" ]] || die "pasta de jogos nao existe: $GAMES_DIR"

  find_args=(); first=1
  for e in $EXTS; do
    [[ $first -eq 1 ]] && first=0 || find_args+=(-o)
    find_args+=(-iname "*.$e")
  done

  game="$(find "$GAMES_DIR" -type f \( "${find_args[@]}" \) -printf '%P\n' \
            | sort | fzf --prompt='PSX > ' --height=40% --reverse)"
  [[ -n "$game" ]] || { log "cancelado"; exit 0; }
  game="$GAMES_DIR/$game"
fi

[[ -f "$game" ]] || die "arquivo nao encontrado: $game"

# --- Pre-load (aquece page cache) -------------------------------------------
# Imprime, um por linha, os arquivos de dados reais de uma imagem.
# Recursivo para .m3u (multi-disco). Resolve caminhos relativos ao dir da imagem.
_collect_data_files() {
  local img="$1" dir ext lc
  dir="$(dirname -- "$img")"
  ext="${img##*.}"; lc="${ext,,}"
  case "$lc" in
    m3u)
      local line disc
      while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"                       # remove CR de arquivos DOS
        [[ -z "$line" || "$line" == \#* ]] && continue
        disc="$line"; [[ "$disc" != /* ]] && disc="$dir/$disc"
        _collect_data_files "$disc"                # recursao por disco
      done < "$img"
      ;;
    cue|toc)
      local fn
      { grep -aioE '(FILE|DATAFILE)[[:space:]]+"[^"]+"' "$img" 2>/dev/null || true; } \
        | sed -E 's/.*"([^"]+)".*/\1/' \
        | while IFS= read -r fn; do
            [[ -z "$fn" ]] && continue
            [[ "$fn" != /* ]] && fn="$dir/$fn"
            printf '%s\n' "$fn"
          done
      ;;
    ccd)
      printf '%s\n' "${img%.*}.img"                # dados no .img irmao
      ;;
    *)  # chd, pbp, bin, img e afins: o proprio arquivo e o dado
      printf '%s\n' "$img"
      ;;
  esac
}

preload_game() {
  local img="$1" f sz total=0 human
  local -a files
  mapfile -t files < <(_collect_data_files "$img")
  (( ${#files[@]} )) || files=("$img")

  for f in "${files[@]}"; do
    [[ -f "$f" ]] || { warn "pre-load: nao encontrado, pulando: $f"; continue; }
    sz=$(stat -c%s -- "$f" 2>/dev/null || echo 0)
    total=$(( total + sz ))
  done
  human="$(numfmt --to=iec -- "$total" 2>/dev/null || echo "${total}B")"
  log "Pre-load: ${#files[@]} arquivo(s), ${human} -> page cache"
  for f in "${files[@]}"; do
    [[ -f "$f" ]] && cat -- "$f" > /dev/null 2>&1 || true
  done
}

if [[ "$PRELOAD" == "1" ]]; then
  preload_game "$game"
fi

# --- Launch (fullscreen) ----------------------------------------------------
# Obs: Mednafen NAO suporta o separador "--"; passa-se o arquivo direto.
log "Rodando: $(basename "$game")"
exec "$MEDNAFEN_BIN" -video.fs 1 "$game"
