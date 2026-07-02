# psx-config

Scripted config for **Mednafen** (PSX) on CachyOS — a FOSS, CLI-driven,
accuracy-focused emulator. Closes out the Sony line (PSP / PS2 / PS3 / **PSX**),
on the same IaC skeleton as the sibling repos.

Mednafen is in the official repo (`pacman -S mednafen`) — no license/AUR saga
like DuckStation.

## Structure

```
psx-config/
├── psx-bootstrap.sh        # base profile via upsert into the flat cfg (idempotent)
├── apply-input.sh          # injects the 8BitDo map into mednafen.cfg (upsert)
├── psx-launch.sh           # fullscreen + BIOS check/verify + page-cache pre-load + fzf picker
├── bios-verify.sh          # TOFU fingerprint of the 3 regional BIOS files
├── bios.lock               # generated on your host, then committed
├── input_configs/
│   └── 8bitdo.cfg          # 8BitDo Ultimate 2 map (DualShock, P1)
├── config.example.cfg      # source of truth for the profile + optional knobs
├── README.md
└── .gitignore
```

## BIOS (contract)

Mednafen PSX **requires** the 3 regional BIOS files, dumped from your own
console, in `~/.mednafen/firmware/`:

| File           | Region |
|----------------|--------|
| `scph7000.bin` | JP     |
| `scph7001.bin` | NA     |
| `scph7002.bin` | EU     |

These are pinned via `psx.bios_jp/na/eu` in the profile, overriding Mednafen's
default `scph550x` set. The firmware never goes into the repo (`.gitignore`);
the contract is pinned via `bios.lock` (hashes only — same approach as the PS2
repo):

```bash
./bios-verify.sh     # first run: generates bios.lock; afterwards validates (mismatch is fatal)
git add bios.lock
```

## Profile

Mednafen's defaults are already accuracy-correct, so the profile is lean:

| Key                     | Value       | Reason                             |
|-------------------------|-------------|------------------------------------|
| `psx.input.port1`       | `dualshock` | pad with analog sticks (P1)        |
| `psx.input.port2`       | `dualshock` | same for P2                        |
| `psx.region_autodetect` | `1`         | detect region from BIOS/game       |

Visual tweaks (shader, scaler, overscan) are optional and documented in
`config.example.cfg`.

## Usage

```bash
chmod +x psx-bootstrap.sh psx-launch.sh bios-verify.sh
./psx-bootstrap.sh                    # apply the profile (upsert, with backup)
./psx-launch.sh                       # fzf picker over the images
./psx-launch.sh "/path/game.cue"      # run directly
PRELOAD=0 ./psx-launch.sh             # skip the page-cache warm-up
```

Accepted images: `.cue/.chd/.m3u/.pbp/.ccd/.toc` (multi-disc via `.m3u`).

### Launch pipeline

`psx-launch.sh` runs, in order: BIOS sanity check (the 3 regional files present)
→ `bios-verify.sh` if executable (fingerprint match, fatal on mismatch) → image
resolve (arg or fzf picker) → **page-cache pre-load** → launch fullscreen
(`-video.fs 1`).

The pre-load step warms the OS page cache with the image's *real data files*
before `mednafen` starts. It resolves the actual data rather than just the
container: it parses `.cue`/`.toc` `FILE` entries, walks `.m3u` disc lists
recursively, and maps `.ccd` to its sibling `.img` (`.chd`/`.pbp` are
self-contained). This complements the profile's `cdrom.image_memcache 1`
(whole disc → RAM): on a slow mount, Mednafen's memcache load then reads from
RAM-cached pages instead of cold-seeking the disk. Set `PRELOAD=0` to skip it
(e.g. when the images already live on fast local storage).

## Input (8BitDo Ultimate 2)

Mednafen keeps the mapping inside `mednafen.cfg` itself (there's no separate
profile file). The source of truth lives in `input_configs/8bitdo.cfg`
(DualShock on port 1, with D-pad/face/L1-L2/R1-R2/L3-R3/Select/Start, both
analog sticks, and the Rapid buttons). To re-apply on a new machine:

```bash
./apply-input.sh     # upsert of the psx.input.* lines into mednafen.cfg (with backup)
```

Note: `8bitdo.cfg` carries the controller GUID (`0x00052dc8...`). If you switch
controllers, remap in-game (Alt+Shift+1) and regenerate the file.

## Notes

- Mednafen is light for the 6800H — the launcher does **not** force the
  performance governor (unlike RPCS3).
- Games with continuous XA streaming (rhythm titles, heavy FMV) can stutter if
  the image sits on a slow mount, because Mednafen reads the CD in real time by
  default. The profile enables `cdrom.image_memcache 1` (whole disc in RAM),
  which removes that seek stutter; the launcher's pre-load smooths the initial
  load on top of it.
- The real `mednafen.cfg` isn't versioned; the source of truth is
  `config.example.cfg`.
- To check the active cfg path if needed: Mednafen logs
  `Loading settings from "..."` at boot.
