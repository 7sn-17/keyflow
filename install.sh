#!/usr/bin/env bash
#
# Token Harbor key manager — installer for Termux, Linux and macOS.
#
# Idempotent: safe to run twice. No sudo, no system-wide writes — everything
# lands under $HOME (or $PREFIX/bin on Termux). Requires Node.js 22+.
#
set -euo pipefail

REPO="7sn-17/tokenharbor-key"
SCRIPT_URL="https://raw.githubusercontent.com/${REPO}/main/th-key"
DOCS_URL="https://raw.githubusercontent.com/${REPO}/main/TH-KEY.md"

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
  curl -fsSL "$SCRIPT_URL" -o "$tmp_key"
  curl -fsSL "$DOCS_URL" -o "$HOME/.tokenharbor/TH-KEY.md"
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
