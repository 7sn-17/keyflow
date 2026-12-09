#!/usr/bin/env bash
#
# KeyFlow key manager — installer for Termux, Linux and macOS.
#
# Idempotent: safe to run twice. No sudo, no system-wide writes — everything
# lands under $HOME (or $PREFIX/bin on Termux). Requires Node.js 22+.
#
# Pure bash + coreutils only. All temporary files live under
# $HOME/.keyflow/tmp (mode 700), never under $PREFIX/tmp.
set -euo pipefail

REPO="7sn-17/keyflow"
SCRIPT_URL="https://raw.githubusercontent.com/${REPO}/main/keyflow"
DOCS_URL="https://raw.githubusercontent.com/${REPO}/main/KEYFLOW.md"

# ── colours ──────────────────────────────────────────────────────────────────
USE_COLOR=0
if [ -n "${KF_FORCE_COLOR:-}" ] || { [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; }; then USE_COLOR=1; fi
if [ "$USE_COLOR" = 1 ]; then
  C_RESET=$'\033[0m'; C_BOLD=$'\033[1m'; C_DIM=$'\033[2m'
  C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'; C_MAGENTA=$'\033[35m'; C_CYAN=$'\033[36m'
else
  C_RESET=''; C_BOLD=''; C_DIM=''
  C_GREEN=''; C_YELLOW=''; C_MAGENTA=''; C_CYAN=''
fi

# ── helpers ──────────────────────────────────────────────────────────────────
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

# Size of a file in bytes; 0 while the background download has not created it.
# NOTE: `wc -c < "$file"` on a missing file makes *bash* print "No such file or
# directory" to stderr (the `<` redirect is the shell's, not wc's), which is what
# used to break the single progress line. Guard with [ -f ] first.
file_size() {
  if [ -f "$1" ]; then
    wc -c < "$1" 2>/dev/null || echo 0
  else
    echo 0
  fi
}

# Content-Length for one URL (0 when unknown).
remote_size() {
  local url="$1" n
  n="$(curl -fsSLI "$url" 2>/dev/null | tr -d '\r' | grep -i '^content-length:' | tail -n1 | cut -d' ' -f2 || true)"
  case "$n" in ''|*[!0-9]*) n=0;; esac
  printf '%s' "$n"
}

# ── one bar for the whole install (cumulative over every file) ───────────────
BAR_TOTAL=0
BAR_DONE=0
BAR_SPEED=0
BAR_LAST_T=0
BAR_LAST_B=0
BAR_SPIN=0

# One seamless line: the same glyph for the whole bar, split only by colour.
render_bar() {
  local pct="$1" done="$2" total="$3" speed="$4"
  local ascii=0; [ "${KF_ASCII:-}" = 1 ] && ascii=1
  local bar='━' sep='·'
  local -a spins=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
  if [ "$ascii" = 1 ]; then bar='='; sep='-'; spins=('|'); fi
  local spin="${spins[$(( BAR_SPIN % ${#spins[@]} ))]}"
  local cols sz tot sp prefix suffix barw filled fpad epad line
  cols="$(term_cols)"
  sz="$(human_size "$done")"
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
  printf -v fpad '%*s' "$filled" ''; fpad="${fpad// /$bar}"
  printf -v epad '%*s' "$(( barw - filled ))" ''; epad="${epad// /$bar}"
  line="${C_CYAN}${spin}${C_RESET}  ${C_BOLD}${pct}%${C_RESET}  ${C_GREEN}${fpad}${C_DIM}${epad}${C_RESET} ${C_YELLOW}${sz} / ${tot}${C_RESET} ${C_DIM}${sep}${C_RESET} ${C_MAGENTA}${sp}${C_RESET}"
  printf '\r\033[K%s' "$line"
  BAR_SPIN=$(( BAR_SPIN + 1 ))
}

# Download $1 to $2, advancing the shared cumulative bar.
download_one() {
  local url="$1" dest="$2"
  local dlpid bytes t extra pct
  curl -fsSL --connect-timeout 20 --retry 0 "$url" -o "$dest" 2>/dev/null &
  dlpid=$!
  # a download that finishes inside the fast window gets no animation
  sleep 0.15
  if kill -0 "$dlpid" 2>/dev/null; then
    while kill -0 "$dlpid" 2>/dev/null; do
      bytes="$(file_size "$dest")"
      extra="$bytes"
      t="$(date +%s)"
      if [ "$t" -gt "$BAR_LAST_T" ]; then
        BAR_SPEED=$(( BAR_DONE + extra - BAR_LAST_B ))
        BAR_LAST_T="$t"; BAR_LAST_B=$(( BAR_DONE + extra ))
      fi
      if [ "$BAR_TOTAL" -gt 0 ]; then pct=$(( (BAR_DONE + extra) * 100 / BAR_TOTAL )); [ "$pct" -gt 100 ] && pct=100; else pct=0; fi
      render_bar "$pct" "$(( BAR_DONE + extra ))" "$BAR_TOTAL" "$BAR_SPEED"
      sleep 0.1
    done
  fi
  if ! wait "$dlpid"; then
    rm -f "$dest"
    return 1
  fi
  bytes="$(file_size "$dest")"
  BAR_DONE=$(( BAR_DONE + bytes ))
  return 0
}

main() {
  # ── platform detection ────────────────────────────────────────────────
  local bin_dir is_termux=0
  if [ -n "${PREFIX:-}" ] && [[ "$PREFIX" == *com.termux* ]]; then
    bin_dir="$PREFIX/bin"                       # Termux
    is_termux=1
  else
    bin_dir="$HOME/.keyflow/bin"                # Linux / macOS
  fi

  # rc file the user actually sources + the restart hint
  local rc_file rc_name restart_msg
  if [[ "${SHELL:-}" == *zsh* ]] || [ -f "$HOME/.zshrc" ]; then
    rc_file="$HOME/.zshrc"
    restart_msg="(or restart your terminal)"
  elif [ "$is_termux" = 1 ]; then
    rc_file="$HOME/.bashrc"
    restart_msg="(or restart Termux)"
  else
    rc_file="$HOME/.bashrc"
    restart_msg="(or restart your terminal)"
  fi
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

  # ── safe temp dir under $HOME (never $PREFIX/tmp) ─────────────────────
  local tmp_dir="$HOME/.keyflow/tmp"
  if ! mkdir -p "$bin_dir" 2>/dev/null; then
    echo "error: cannot create $bin_dir"
    return 1
  fi
  if ! mkdir -p "$HOME/.keyflow" 2>/dev/null; then
    echo "error: cannot create $HOME/.keyflow"
    return 1
  fi
  if ! mkdir -p "$tmp_dir" 2>/dev/null || [ ! -d "$tmp_dir" ] || [ ! -w "$tmp_dir" ]; then
    echo "error: cannot create a writable temp dir at $tmp_dir"
    return 1
  fi
  chmod 700 "$tmp_dir" 2>/dev/null || true

  local key_tmp="$tmp_dir/keyflow.$$"
  local doc_tmp="$tmp_dir/KEYFLOW.md.$$"

  # ── one cumulative bar across every file ──────────────────────────────
  BAR_TOTAL=$(( $(remote_size "$SCRIPT_URL") + $(remote_size "$DOCS_URL") ))
  if download_one "$SCRIPT_URL" "$key_tmp" && download_one "$DOCS_URL" "$doc_tmp"; then
    [ "$BAR_TOTAL" -gt 0 ] || BAR_TOTAL="$BAR_DONE"
    render_bar 100 "$BAR_TOTAL" "$BAR_TOTAL" "$BAR_SPEED"
    printf '\n'
  else
    rm -f "$key_tmp" "$doc_tmp"
    printf '\n  download failed — nothing changed\n'
    return 1
  fi

  # only replace the live tool once both downloads are complete and non-empty
  if [ -s "$key_tmp" ]; then
    mv "$key_tmp" "$bin_dir/keyflow"
  else
    rm -f "$key_tmp" "$doc_tmp"
    echo "download failed — nothing changed"
    return 1
  fi
  chmod 0700 "$bin_dir/keyflow"
  mv "$doc_tmp" "$HOME/.keyflow/KEYFLOW.md"

  # `kf` is the command you type; `keyflow` is the tool's full name. Install
  # both, and clear out any leftovers from the old `t` / `th-key` install.
  rm -f "$bin_dir/t" "$bin_dir/th-key"
  ln -sf keyflow "$bin_dir/kf"

  # ── add bin_dir to PATH, once ─────────────────────────────────────────
  if [ -f "$rc_file" ] && grep -qF "$bin_dir" "$rc_file"; then
    : # already on PATH — leave it alone
  else
    printf '\n# keyflow key manager\nexport PATH="%s:$PATH"\n' "$bin_dir" >> "$rc_file"
  fi

  printf '\n'
  printf '  %s\n' "${C_BOLD}${C_GREEN}✓ Installed successfully!${C_RESET}"
  printf '\n'
  printf '  To use it now, run:\n'
  printf '    %s\n' "${C_BOLD}${C_CYAN}source ~/${rc_name} && kf${C_RESET}"
  printf '\n'
  printf '  %s\n' "${C_DIM}${restart_msg}${C_RESET}"
}

main "$@"
