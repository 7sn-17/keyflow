#!/usr/bin/env bash
#
# Token Harbor key manager — installer for Termux, Linux and macOS.
#
# Idempotent: safe to run twice. No sudo, no system-wide writes — everything
# lands under $HOME (or $PREFIX/bin on Termux). Requires Node.js 22+.
#
# Pure bash + coreutils only (curl, wc, date, stty, mv, tr, grep, cut, sleep).
#
set -euo pipefail

REPO="7sn-17/tokenharbor-key"
SCRIPT_URL="https://raw.githubusercontent.com/${REPO}/main/th-key"
DOCS_URL="https://raw.githubusercontent.com/${REPO}/main/TH-KEY.md"

# ── colours ──────────────────────────────────────────────────────────────────
# Follow NO_COLOR and a non-tty pipe; TH_FORCE_COLOR forces them for tests.
USE_COLOR=0
if [ -n "${TH_FORCE_COLOR:-}" ] || { [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; }; then USE_COLOR=1; fi
if [ "$USE_COLOR" = 1 ]; then
  C_RESET=$'\033[0m'; C_BOLD=$'\033[1m'; C_DIM=$'\033[2m'
  C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'; C_MAGENTA=$'\033[35m'; C_CYAN=$'\033[36m'
else
  C_RESET=''; C_BOLD=''; C_DIM=''
  C_GREEN=''; C_YELLOW=''; C_MAGENTA=''; C_CYAN=''
fi

# ── progress-bar helpers ─────────────────────────────────────────────────────
now_ms() {
  if [ -n "${EPOCHREALTIME:-}" ]; then
    local s="${EPOCHREALTIME}"
    printf '%s' "$(( ${s%.*} * 1000 + 10#${s#*.} / 1000 ))"
  else
    local t
    t="$(date +%s%N 2>/dev/null || true)"
    case "$t" in
      ''|*[!0-9]*) printf '%s' "$(( $(date +%s) * 1000 ))" ;;
      *) printf '%s' "$(( t / 1000000 ))" ;;
    esac
  fi
}

term_cols() {
  local c="${COLUMNS:-}"
  if [ -z "$c" ]; then
    c="$(stty size 2>/dev/null </dev/tty | cut -d' ' -f2 || true)"
  fi
  case "$c" in ''|*[!0-9]*) c=80;; esac
  printf '%s' "$c"
}

human_size() {
  local b="${1:-0}" kb t
  kb=$(( (b + 512) / 1024 ))
  if [ "$kb" -lt 1024 ]; then
    printf '%s KB' "$kb"
  else
    t=$(( (b * 10 + 524288) / 1048576 ))
    printf '%d.%d MB' $(( t / 10 )) $(( t % 10 ))
  fi
}

# One seamless line: the same glyph for the whole bar, split only by colour.
render_bar() {
  local pct="$1" bytes="$2" total="$3" speed="$4" spin="$5" bar="$6" sep="$7"
  local cols prefix suffix barw filled fpad epad sz tot sp line
  cols="$(term_cols)"
  sz="$(human_size "$bytes")"
  if [ "${total:-0}" -gt 0 ]; then tot="$(human_size "$total")"; else tot="?"; fi
  sp="$(human_size "$speed")/s"
  prefix="${spin}  ${pct}%  "
  suffix=" ${sz} / ${tot} ${sep} ${sp}"
  barw=$(( cols - ${#prefix} - ${#suffix} - 1 ))
  [ "$barw" -lt 4 ] && barw=4
  [ "$barw" -gt 60 ] && barw=60
  filled=$(( pct * barw / 100 ))
  [ "$filled" -lt 0 ] && filled=0
  [ "$filled" -gt "$barw" ] && filled=$barw
  printf -v fpad '%*s' "$filled" ''
  fpad="${fpad// /$bar}"
  printf -v epad '%*s' "$(( barw - filled ))" ''
  epad="${epad// /$bar}"
  line="${C_CYAN}${spin}${C_RESET}  ${C_BOLD}${pct}%${C_RESET}  ${C_GREEN}${fpad}${C_DIM}${epad}${C_RESET} ${C_YELLOW}${sz} / ${tot}${C_RESET} ${C_DIM}${sep}${C_RESET} ${C_MAGENTA}${sp}${C_RESET}"
  printf '\r\033[K%s' "$line"
}

# Download $1 to $2, streaming a single-line progress bar to stdout.
download_with_bar() {
  local url="$1" dest="$2"
  local tmp="${dest}.part.$$"
  local ascii=0; [ "${TH_ASCII:-}" = 1 ] && ascii=1
  local -a spin_chars=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
  local bar_char='━' sep='·'
  if [ "$ascii" = 1 ]; then spin_chars=('|'); bar_char='='; sep='-'; fi

  local total
  total="$(curl -fsSLI "$url" 2>/dev/null | tr -d '\r' | grep -i '^content-length:' | tail -n1 | cut -d' ' -f2 || true)"
  case "$total" in ''|*[!0-9]*) total=0;; esac

  curl -fsSL "$url" -o "$tmp" 2>/dev/null &
  local dlpid=$!
  local start_bytes spin_i=0 last_t last_b t bytes pct speed=0
  start_bytes=0
  last_b=0
  last_t="$(date +%s)"

  # A download that finishes inside the fast window gets only the 100% line.
  sleep 0.15
  if kill -0 "$dlpid" 2>/dev/null; then
    while kill -0 "$dlpid" 2>/dev/null; do
      bytes="$(wc -c < "$tmp" 2>/dev/null || echo 0)"
      t="$(date +%s)"
      if [ "$t" -gt "$last_t" ]; then speed=$(( bytes - last_b )); last_t="$t"; last_b="$bytes"; fi
      if [ "$total" -gt 0 ]; then pct=$(( bytes * 100 / total )); [ "$pct" -gt 100 ] && pct=100; else pct=0; fi
      render_bar "$pct" "$bytes" "$total" "$speed" "${spin_chars[$spin_i]}" "$bar_char" "$sep"
      spin_i=$(( (spin_i + 1) % ${#spin_chars[@]} ))
      sleep 0.1
    done
  fi

  if ! wait "$dlpid"; then
    rm -f "$tmp"; printf '\n  download failed — nothing changed\n'
    return 1
  fi

  bytes="$(wc -c < "$tmp" 2>/dev/null || echo 0)"
  [ "$total" -gt 0 ] || total="$bytes"
  render_bar 100 "$bytes" "$total" "${speed:-$bytes}" "${spin_chars[0]}" "$bar_char" "$sep"
  printf '\n'
  mv "$tmp" "$dest"
  printf '  %s Download complete\n' "${C_GREEN}✓${C_RESET}"
}

main() {
  # ── platform detection ────────────────────────────────────────────────
  local bin_dir
  if [ -n "${PREFIX:-}" ] && [[ "$PREFIX" == *com.termux* ]]; then
    bin_dir="$PREFIX/bin"                       # Termux
  else
    bin_dir="$HOME/.tokenharbor/bin"            # Linux / macOS
  fi

  # rc file the user actually sources
  local rc_file rc_name
  case "${SHELL:-}" in
    *zsh) rc_file="$HOME/.zshrc" ;;
    *)    rc_file="$HOME/.bashrc" ;;
  esac
  rc_name="$(basename "$rc_file")"

  # ── require Node.js 22+ ───────────────────────────────────────────────
  if ! command -v node >/dev/null 2>&1; then
    echo "Node.js 22+ is required, but node was not found."
    if [ -n "${PREFIX:-}" ] && [[ "$PREFIX" == *com.termux* ]]; then
      echo "  pkg install nodejs"
    elif [ "$(uname -s)" = "Darwin" ]; then
      echo "  brew install node"
    else
      echo "  sudo apt install nodejs"
    fi
    echo "  or download: https://nodejs.org"
    return 1
  fi

  local major
  major="$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)"
  if [ "${major:-0}" -lt 22 ]; then
    echo "Node.js 22+ required, found $(node --version)"
    return 1
  fi

  # ── fetch the tool and docs ───────────────────────────────────────────
  mkdir -p "$bin_dir" "$HOME/.tokenharbor"

  local tmp_key
  tmp_key="$(mktemp "${TMPDIR:-/tmp}/th-key.XXXXXX")"
  download_with_bar "$SCRIPT_URL" "$tmp_key"
  download_with_bar "$DOCS_URL" "$HOME/.tokenharbor/TH-KEY.md"
  # only replace the live tool once the download is complete and non-empty
  if [ -s "$tmp_key" ]; then
    mv "$tmp_key" "$bin_dir/th-key"
  else
    rm -f "$tmp_key"
    echo "download failed — nothing changed"
    return 1
  fi
  chmod 0700 "$bin_dir/th-key"

  # `t` is the name you actually type; keep it pointing at th-key
  ln -sf th-key "$bin_dir/t"

  # ── add bin_dir to PATH, once ─────────────────────────────────────────
  if [ -f "$rc_file" ] && grep -qF "$bin_dir" "$rc_file"; then
    : # already on PATH — leave it alone
  else
    printf '\n# tokenharbor key manager\nexport PATH="%s:$PATH"\n' "$bin_dir" >> "$rc_file"
  fi

  printf '\xe2\x9c\x93 installed · run: source ~/%s && t\n' "$rc_name"
}

main "$@"
