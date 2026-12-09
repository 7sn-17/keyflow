# KeyFlow Key Manager

![platform](https://img.shields.io/badge/platform-Termux%20%7C%20Linux%20%7C%20macOS%20%7C%20Windows-blue)
![runtime](https://img.shields.io/badge/runtime-Node.js%2022%2B-green)
![license](https://img.shields.io/badge/license-MIT-lightgrey)

Manage multiple KeyFlow keys from a beautiful terminal menu. Run a local
auto-rotating proxy, switch keys, track live quotas, and erase stale keys from
every file, log, and the opencode database — all from one screen.

The command is **`kf`** (full name **`keyflow`**). Data lives in **`~/.keyflow/`**.
Upgrading from the old `th-key` / Token Harbor? The first run copies
`~/.tokenharbor/` into `~/.keyflow/` (renaming `TH-KEY.md` → `KEYFLOW.md`) and
leaves the old directory in place as a backup.

---

![menu screenshot](screenshots/menu.png)


## Install

### Android (Termux)

```bash
pkg install nodejs
curl -fsSL https://raw.githubusercontent.com/7sn-17/keyflow/main/install.sh | bash
source ~/.bashrc && kf
```

### Linux / macOS

```bash
curl -fsSL https://raw.githubusercontent.com/7sn-17/keyflow/main/install.sh | bash
source ~/.bashrc && kf
```

Requires Node.js 22+. The installer checks and tells you how to install it if
missing.

### Windows (PowerShell)

```powershell
irm https://raw.githubusercontent.com/7sn-17/keyflow/main/install.ps1 | iex
```

Then open a new PowerShell window and run `kf`.
Requires Node.js 22+ from <https://nodejs.org>.

### Manual

```bash
git clone https://github.com/7sn-17/keyflow.git
cd keyflow
./install.sh
```

## What it does

- **Multi-key wallet** — store many keys, switch in one step. The old key is
  erased from every file, log, and the opencode database on switch — nothing
  left behind.
- **Backup & restore** — menu item 4 exports the whole wallet to one plaintext
  JSON file — with a loud warning to keep it private — and imports keys back,
  merging additively and never overwriting the active key. On Android it uses
  the system file picker; elsewhere it searches common folders for a backup, or
  takes a path.
- **Live quota per key** — a colored bar, a reset countdown, per key.
  No caching, no stale numbers.
- **Doctor** — one card for the whole auto-rotator: proxy engine, opencode
  config, active key, wallet depth and leftovers, with suggestions for whatever
  is wrong.
- **11 agents supported out of the box** — opencode, Claude Code, Codex CLI,
  Continue, Aider, OpenClaw, pi, omp, Hermes, Qwen Code, CodeBuddy.
- **Auto-rotator first** — the help leads with `kf proxy start` and
  `kf proxy status`. Manual switching (`kf switch`, `kf set`) lives under an
  “advanced / fallback” heading for when the engine is off.
- **Automatic shutdown** — on the rare manual switch while opencode is running,
  it offers to stop it, scrub the database, and restart it.
- **Local rotating proxy** — `kf proxy start` runs an OpenAI-compatible proxy on
  `127.0.0.1:8080` that spreads traffic across the wallet. The request body is
  buffered, a 429 marks that key spent and retries the identical request with the
  next healthy key in milliseconds, and the stream is piped straight through. A
  stuck upstream gets a clean `504`, tool-calling payloads (`tools`/`functions`)
  forward byte-for-byte and replay unchanged on rotation, many agents can call at
  once, and when every key is spent the client gets a tidy `quota_exceeded` JSON
  error. `kf proxy start` points **every detected agent** — not just opencode — at
  the engine (baseURL `127.0.0.1:8080/v1`, key `proxy`) and prints a
  `[1] engine → [2] configuration → [3] ready` step flow; menu 5 does the same.
  Zero-config: a missing `opencode.json` is created for you. Proxy Control and
  `kf proxy status` open with a centred title and render as cards (STATUS ·
  TRAFFIC · WALLET HEALTH · ROUTING PIPELINE) joined by flow arrows, sized to the
  real terminal so the borders always close; WALLET HEALTH is the **average**
  remaining quota across the wallet, not a key count. `kf proxy watch` follows the
  live request log (`✓ 200 / ↻ 429 · key · latency`). Adding a key just joins the
  pool — no switch prompt. The green `●` in My Keys always marks the key the
  engine is serving with right now: My Keys asks the running engine, so it never
  parks the `●` on a spent key while a healthy one is in the pool, and pressing
  `s` switches the engine to a key instantly, with no restart. `kf proxy stop`
  restores (or removes) `opencode.json`.
- **Proxy-centric dashboard** — the main menu shows proxy state (green running /
  red stopped), lifetime request and rotation counts, and `N healthy · M exhausted`
  wallet health at a glance, with the active key in bright cyan. When the proxy
  is stopped it prints a one-line `→ Tip: run kf proxy start` nudge. Doctor checks
  the proxy and each agent's connection.
- **Web control panel** — `kf web` (menu item 6) opens the whole tool in your
  browser: proxy control and live traffic, the full wallet (add, set active,
  rename, refresh quotas, rotate, delete), doctor, agent linking, models, backup,
  audit and update. The **Console** look — near-black, one accent, a desktop rail
  and phone tabs. Served from Node's built-in `http` module (no build step, no
  packages), bound to `127.0.0.1` only. `kf web stop` closes it.

## Screenshots

| Wallet | Doctor |
|---|---|
| ![wallet](screenshots/my-keys.png) | ![doctor](screenshots/doctor.png) |
| Wallet — switch, add, remove, quotas | Doctor — one pass, one verdict |

## Usage

```bash
kf          # open the menu — that's all you need
```

The menu is a dashboard: proxy status and request counters on top, wallet health
below. Type a number `1-6`, or any command name (with or without the leading
`kf`). The menu uses the same dispatcher as the shell, so every subcommand —
current or future — works inside the menu automatically.

Direct subcommands are listed under `kf help --all` (for example
`kf proxy start` — the local rotating proxy, or `kf web` — the browser
dashboard).

## What it touches

It may write to:

- `~/.bashrc` (PATH line only)
- `~/.keyflow/*` (config, env, wallet, docs)
- `~/.claude/settings.json`
- `~/.continue/config.json`
- `~/.codebuddy/settings.json`
- the config files of any other linked agent

On switch and purge, it also scrubs stale keys from shell history, opencode
logs, and `opencode.db` (via `node:sqlite`).

## Requirements

- Node.js 22+ (stdlib only, no npm dependencies)
- Termux, Linux, macOS, or Windows with Node.js

## License

MIT — see [LICENSE](LICENSE).
