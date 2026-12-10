# keyflow — KeyFlow key manager

`~/.keyflow/bin/keyflow` (on PATH, so just `keyflow`).

Swaps the gateway API key everywhere it is written, then erases the old one from
every place it was ever copied. Node ≥ 22 only, no dependencies (nothing from
npm — the standard library, including `node:sqlite`).

Two names, one program: `keyflow` and `kf` (a symlink in `~/.keyflow/bin`, on
PATH). `kf status`, `kf rotate …`, everything.

**Just type `kf`.** The menu is the product; the subcommands exist so scripts (and
the menu itself) can call the same code.

> **Upgrading from `th-key` / Token Harbor?** The first run of `kf` copies
> `~/.tokenharbor/` into `~/.keyflow/` — every file, with `TH-KEY.md` renamed to
> `KEYFLOW.md` — and leaves the old directory untouched as a backup. From then on
> the tool reads and writes `~/.keyflow/` only. The old `t` and `th-key` commands
> are replaced by `kf` (short) and `keyflow` (the full name); the installer removes
> the old executables so they cannot linger.

## Menu

```
  ╭──────────────────────────────────────────────────────────────╮
  │  KeyFlow · Auto-Rotator                                      │
  ╰──────────────────────────────────────────────────────────────╯
  ● Proxy    Running · 127.0.0.1:8080   ⚡142  ↻3
  ● Wallet   5 up · 3 out               active thk_live_…K-n5
  ──────────────────────────────────────────────────────────────

   1  Proxy Control        start, stop, or view live requests
   2  My Keys              add, remove, view quotas
   3  Doctor               check proxy & agent connections
   4  Backup & Restore     export or import your wallet
   5  Setup & Link         configure agents (opencode, etc.)

  ──────────────────────────────────────────────────────────────
   h  Help     q  Quit

  ❯
```

The menu is a dashboard. The **Proxy** row leads with a green `●` while the
engine is up (red `○` when stopped) and shows the listener plus the lifetime
counters as compact glyphs — `⚡` requests, `↻` rotations (from
`~/.keyflow/proxy-stats.json`). The **Wallet** row leads with a green `●` while
any key is healthy, then counts `N up · M out` and names the **active** key in
bright cyan. Health is read from each key's `last_used_pct` in `keys.json` — the
same number My Keys shows — so a live 429 is written back and the two screens
never disagree. The longer command tail lives behind `h` and `kf help --all`.

Every screen is width-aware: the layout re-reads the terminal width on each
render **and on resize**, so a font-size change or a window resize reflows
instead of overflowing, and no line ever wraps past the right edge.

Inside the menu you can type a **number** or **any command name** — with or
without the leading `kf`. The menu uses the **same dispatcher as the shell**, so
every subcommand — current or future — works inside the menu automatically,
with nothing to keep in sync:

```
  2                 run that menu item
  status            run the status command
  kf status          the same thing
  verify            run it, then come straight back to the menu
  purge --yes       flags work too
  q                 quit
```

There is no list of command names in the menu code: whatever `kf <cmd>` accepts
on the command line is accepted at the prompt. If you add a subcommand
tomorrow, it is reachable from the menu the same day.

### Menu items

- **1 Proxy Control** — stopped: offers to start; running: shows four **cards**
  (STATUS, TRAFFIC, WALLET HEALTH, ROUTING PIPELINE — side by side on a wide
  terminal, stacked when narrow) and offers **watch** (last few requests), stop
  or restart. The continuous stream itself is `kf proxy watch` (below).
- **2 My Keys** — the pool: add/remove/rename and per-key quotas. The green
  **●** always marks the key the engine is using **right now** — My Keys asks the
  running engine for its active key and puts the `●` there, so it never sits on a
  spent key while a healthy one is serving. Adding a key while the engine runs
  just says `· added to the wallet · the proxy will rotate to it when needed.` —
  no switch prompt. Pressing `s` on a key switches the engine to it **instantly**
  (no restart; it prints `· proxy is now using thk_live_…XyZw`); with the engine
  stopped, `s` is the classic switch (write configs, restart).
- **3 Doctor** — the auto-rotator, in one card: **proxy engine** (running?),
  **opencode config** (pointed at it?), **active key** (valid?), **wallet depth**
  (enough healthy keys?), and **leftovers**. When stale keys are found, Doctor
  offers to purge them in place (the CLI equivalent is still `kf purge`).
- **4 Backup & Restore** — export or import the wallet.
- **5 Setup & Link** — (re)writes the agent configs and points `opencode.json` at
  the proxy. It does **not** start the proxy; that is Proxy Control's job.

Nothing exits the process while you are in the menu — a command runs, prints,
and the menu comes back. Single letters still work as shortcuts: `s` status,
`k` keys, `d` doctor, `m` models, `c` purge, `v` verify, `a` audit, `l` connect,
`r` restart. They are consulted *after* the dispatcher, so a real subcommand can
never be shadowed by one. After an action the menu waits for **Enter** before
redrawing, so you can read the output instead of watching it scroll past.
Pressing `q` (or `0`) to leave a sub-menu redraws the parent immediately — no
Enter. Completion screens inside the menu pause for Enter; the same commands run
from the shell exit immediately.

Short messages **inside** a flow — “that key is already in the wallet”, a
refusal, a key the gateway rejects — also hold the screen with
`press Enter to continue ❯`, then return to the previous screen. Progressive
steps and the final completion screen never pause. When the output is
piped there is no prompt at all.

### Flows

Multi-step screens (`switch`, `add`) print one step at a time as a small tree:
`[1] …`, a `│` spine, then `╰─▶ [2]` on the same line as the next marker, so
each step bends into the next. Only the step you are on is shown. With
`KF_ASCII=1` the same shape uses `+ | - >`. If a glyph renders as a box or a
blank, `kf test-glyphs` prints every glyph the tool draws, with its code point.

Press a number (or the command name: `status`, `setup`, `doctor`, …). After an
action the menu waits for **Enter** before redrawing, so you can read the output
instead of watching it scroll past. `h` shows the short help page; `kf help --all`
lists every subcommand with its flags.

## Setup (the whole first run)

On a fresh install, `kf` does not open the menu — it runs a short **welcome
wizard**: paste one key, it is checked, the auto-rotator starts, and it prints
exactly what to do next (open your tool, run `/models`, pick the free model).
Then it exits so you start chatting. The wizard runs only when the wallet is
empty; `kf menu` always opens the menu instead, and `kf setup` remains the
command-line equivalent.

```
  KeyFlow · setup                                   key → tools → restart
  ──────────────────────────────────────────────────────────────────────────

  Paste your KeyFlow key
  paste key ❯
  checking thk_live_… — nothing is written until it passes
  ✓  accepted by gateway    95 models
  ✓  free route available   deepseek-v4.1-flash:free +3 more
  ✓  completion works       reply in 412 ms
  ✓  plan                   free · 88% left · resets 2026-12-14
  ✓  not already installed
```

Then it installs the key, links every AI tool it can find and offers to stop
whatever is running so the next launch reads the new config:

```bash
kf setup                       # key already installed → refresh + link + restart
kf setup thk_live_NEW...       # install this one, then link
kf setup --fresh               # always ask for a key, even if one is installed
kf setup --dry-run             # preview only; links and restarts nothing
```

`setup` is safe to re-run: with a working key it never asks for one again.

## Status & models

```
  KeyFlow · status                                    #9c9d10acfe
  ──────────────────────────────────────────────────────────────────
  key         thk_live_lds…ktFE
  gateway     tokenharbor.ai
  models      95  · 4 free

  ALLOWANCE
  ██████████████████████████░░░░  88% left
  12% used on the free plan · resets 2026-12-14 17:36 UTC

  FREE ROUTES
  · deepseek-v4.1-flash:free
  · mimo-v2.6-flash:free
```

`kf status --json` prints the same facts as JSON (including `left_pct`), and
`kf models --all` lists every route, not just the free ones.

## My keys (the wallet)

`~/.keyflow/keys.json` (mode `0600`) holds one entry per key you own:

```json
{
  "id": "ktFE",
  "label": null,
  "key": "thk_live_...",
  "last_used_pct": 58,
  "last_reset": "2026-12-15T22:50Z",
  "last_checked": "2026-12-08T10:42Z"
}
```

The active key is still mirrored into the live configs. Inactive keys live in
this file and nowhere else. The active key registers itself the first time you
open the screen.

States:

- `●` **active** — the key in charge, mirrored into config.json and env.sh.
  When the proxy is running, this is the key the engine is using *right now*:
  the engine rewrites the active key the moment it rotates on a 429, so the `●`
  simply follows it — no extra markers, no labels.
- `○` **stored** — kept in the wallet, written to no other file
- `✗` **exhausted** — 0% left, or the gateway answered 429; still a valid key
- `✗` **invalid** / **revoked** — 401 / 403; the key itself is dead
- `!` **timeout** — no answer (timeout or refused connection)

Every row carries a reset column on the right (`6d · Dec 13`). A 429 uses the
`x-th-free-resets` header from that response; if it is missing it falls back to
that key's own `last_reset` in keys.json, and only then to `· unknown`. No
estimates and no borrowing from another key. A 200 uses its own header, falling
back to `last_reset`. Invalid/revoked keys show `· —`. A 429 never blocks
`kf add` or `kf check`: both print `✓ key is valid (currently exhausted)` and let
the key into the wallet.

Actions on an inactive key (pick its letter):

- `s` **switch** — this key becomes active. If the proxy is running, the change
  is instant: the engine adopts the key immediately and My Keys prints
  `· proxy is now using thk_live_…XyZw` (no config rewrite, no agent restart).
  With the proxy stopped, `s` is the classic switch: preflight, write the
  configs, restart the running agents.
- `n` **rename** — optional nickname, shown dim after the mask
- `d` **remove** — from the wallet only; the key file is untouched
- `f` **forget & purge** — erase it from every file, log, shell history and
  `opencode.db`, then remove it from the wallet

On the active key only `n` works. `d` and `f` are refused with a pointer to
switch first.

### What “replace” means in each command

| command | configs | old key on disk | old key in keys.json |
|---|---|---|---|
| `switch` | rewritten | erased everywhere | **kept** |
| `rotate` | rewritten | erased everywhere | **removed** |
| `purge` | untouched | erased, unless it is in the wallet | untouched |
| `verify` | untouched | exit 1 only for keys **outside** the wallet | untouched |

So a key you keep in the wallet is treated as intentional: `kf verify` stays
quiet about it and `kf purge` will not scrub it. `kf rotate` is the full
replacement — it does what `switch` does and also drops the old key.

After a `switch`, `rotate`, or an `add` that you activate, if `opencode` is
installed and running the tool runs `opencode service restart` (10 s timeout) so
its daemon reloads the key without closing the TUI. If the command is missing or
fails, it prints the fallback and offers the usual exit/reopen. Set
`KF_NO_OPENCODE_RESTART=1` to skip the automatic restart.

### Quotas

Entering My keys fetches every key's allowance in parallel, one call per key,
and shows it as a coloured bar. Nothing is cached: re-rendering after an action
reuses the numbers just fetched, but leaving and coming back fetches again. The
main menu only looks at the active key — one call per open.

A 429 is treated as a live key with a spent quota, not a failed check, so an
exhausted key keeps its place in the wallet and shows its reset date. When at
least one key is exhausted the list adds a dim hint:
`· tip: press f to forget a dead key, or r to refresh.`

### Renewal

When the active key's recorded usage was ≥95% before its reset time and is now
<5%, the menu prints one dim line:

```
  ✓ renewed: 100% left (was 98% · reset Dec 15)
```

This happens on demand, when you open the tool. There is no daemon, no polling
and no background check — if `kf` is not open, nothing happens.

## Linking tools

Detects AI tools two ways — the config directory *and* the binary on `PATH` —
then hands them to the official linker with the key **pinned** to the one `kf`
manages (the CLI otherwise prefers `$TOKENHARBOR_API_KEY`, which could link a
different key). The CLI's own output is captured; the screen you see is the
tool's own completion box.

When it finishes you get one box, not a wall of per-agent lines:

```
  ╭──────────────────────────────────────────────────────────────╮
  │  KeyFlow · setup complete                                    │
  ╰──────────────────────────────────────────────────────────────╯

    ✓ 10 agents configured

     Claude Code · Codex CLI · opencode · Continue · Aider · OpenClaw · pi
     omp · Hermes · Qwen Code

    ──────────────────────────────────────────────────────────────

     open a NEW terminal — every tool is ready to use

     kf agents     see how to launch each one
     kf help       every command, one page
```

```bash
kf agents                 # what is actually installed on this machine
kf agents --all           # everything the tool supports, missing ones dimmed
kf agents --json          # the same rows, machine-readable
kf connect                # everything detected
kf connect codex          # one tool
kf restart                # stop running tools so the next launch reloads
```

`kf agents` shows only agents actually present on your machine. An agent is
listed only when its config directory (or its binary on `PATH`) was really
found — nothing appears just because the connector knows its name. Use
`kf agents --all` to see everything the tool supports, with the ones you do not
have dimmed at the bottom.

```
   ✓ claude     ❯ claude    /model to switch
   ✓ codex      ❯ codex     uses $TOKENHARBOR_API_KEY
   ✓ codebuddy  ❯ codebuddy provider preconfigured
   ✓ opencode   ❯ opencode  pick "Token Harbor"
   ✓ continue   pick "Token Harbor" in the model dropdown
   ✓ aider      ❯ aider --model openai/deepseek-v4.1-flash:free
   ✓ cursor     GUI — configure manually
```

`--json` prints the same rows — `[{"id","installed","linked","config"}]` — so
a script sees exactly what the table shows.

Exit code is 0 when every linked tool's config looks right, 1 when one is broken.

**CodeBuddy** (`~/.codebuddy/settings.json`) is supported natively in this tool:
the official connector does not ship it, so `kf` merges its own `env` block into
that file — `OPENAI_BASE_URL`, `OPENAI_API_KEY`, `ANTHROPIC_BASE_URL`,
`ANTHROPIC_AUTH_TOKEN` — keeping every other setting exactly as it was. CodeBuddy
merges `settings.json.env` into its process environment at startup, so the key
works whether you launch it from a shell or from a GUI.

`restart` never touches the tool it is running inside — it walks `/proc` up the
ancestor chain and excludes itself.

When you switch keys from inside opencode, the tool offers to close that session
too (after the switch is complete, with a 2-second delay so you see the
confirmation). Answer `Y` to close it now, or exit and reopen opencode yourself.

## Clean up

Erases every non-current key from configs, shell rc, shell history, agent logs
and the opencode SQLite store. Two things make it safe:

**It stops the tools that are running.** A live session rewrites its own
transcript from memory, so a scrub done under it is undone on its next save.

```
  opencode is running (pid 3909)

  Stop it so the database can be scrubbed? [Y/n] y
  · stopped opencode (pid 3909)
  ...
  Start opencode again? [y/N]
```

`Enter` means yes here; the restart question defaults to no, and nothing is ever
started without an explicit `y`. If you answer `n` (or the process refuses to
die) the database is skipped with a clear warning and everything else still
happens. If you run the purge from *inside* opencode, it says so plainly.

**It cannot leave you without a working key.** Before deleting anything it
re-checks the key you are keeping; if that key is rejected it refuses.

```bash
kf purge                  # ask first
kf purge --yes            # no prompts (stops tools, does not restart them)
kf purge --dry-run        # show what would change, touch nothing
kf purge --force          # scrub even while opencode runs (you have been warned)
```

## Doctor

Answers “is the auto-rotator healthy?” in one pass. It checks the engine, the
client config, the key it is serving with, how deep the pool is, and any stale
copies the old manual era left behind — then lists suggestions for whatever is
wrong (offering to clean up leftovers in place).

```
  ╭──────────────────────────────────────────────────────────────╮
  │                       KeyFlow · doctor                       │
  ╰──────────────────────────────────────────────────────────────╯

  ✓  proxy engine        running on 127.0.0.1:8080 · 142 req, 3 rotated
  ✓  opencode config     pointed to proxy
  ✓  active key          valid (thk_live_…K-n5)
  ✓  wallet depth        sufficient (5 healthy keys)
  ✗  leftovers           3 stale locations in logs

  ✗ 1 problem(s) found

  ──────────────────────────────────────────────────────────────
  suggestions
  → run kf → 2 (My Keys) and press 'f' to forget dead keys.
  → if agents are not responding, run item 5 (Setup & Link).
```

Exit code is 0 when everything is fine, 1 when something needs attention, so it
works as a one-line health check.

## Backup and restore

Menu item **4** exports the whole wallet to one plaintext JSON file, or imports
keys from one. Direct subcommands for scripts are `kf export [path]` and
`kf import <path>`.

**Export** writes `keyflow-backup-YYYYMMDD.json` to the phone's Downloads
(`~/storage/downloads`) when Termux storage is set up, else `~/Downloads`, else
`$HOME`. It prints the path, then offers to share the file on Termux with
Termux:API. There is **no encryption and no passphrase** — the file holds the
full, unmasked keys in plaintext, so keep it private and never upload it to a
public place. The file is written atomically at mode `0600`.

**Import** merges keys into `~/.keyflow/keys.json` — it never overwrites the
active key and never removes an existing one. It accepts the export format
(`{version, exported_at, keys}`) and a bare array of entries. Before writing it
copies the wallet to `keys.json.bak.<unix_ts>` (mode `0600`); a repeat import
adds nothing and leaves the wallet byte-identical. Sources, in order: the
Android file picker (Termux:API); then a bounded search of the folders people
actually save to — Downloads, Documents, Telegram, WhatsApp documents and DCIM
on Termux; `~/Downloads`, `~/Documents`, `~/Desktop` elsewhere — for any `.json`
whose first bytes look like a backup, capped at 5 files and 3 seconds; then a
manual path you type (a leading `~` is expanded).

On Termux without the Termux:API add-on, both flows offer a setup wizard: it
opens the F-Droid APK page
(`https://f-droid.org/repo/com.termux.api_1002.apk`), waits for you to install
it, then runs `pkg install termux-api -y`. Decline and the flow continues with
the filesystem-only fallback. On Linux, macOS and Windows there is no wizard —
`kf export` writes to `~/Downloads` (or `$HOME`) and `kf import <path>` reads the
file you name.

## What gets written (before it is written)

Every write shows a masked, line-level preview and asks once:

```
  ~/.bashrc
  ──────────────────────────────────────────────
  -  export TOKENHARBOR_API_KEY="thk_live_…kSH4"
  +  export TOKENHARBOR_API_KEY="thk_live_…ktFE"

  ~/.keyflow/config.json
  ──────────────────────────────────────────────
  -    "key": "thk_live_…kSH4",
  +    "key": "thk_live_…ktFE",

  … (3 more file(s))

  Write these 5 files? [Y/n]
```

Only files that actually change are listed, keys are always masked, and
`--yes` skips the preview (printing `wrote N file(s)`), `--dry-run` prints it and
stops.

## Nothing changes until the key proves itself

Every command that writes or deletes runs the same pre-flight first:

1. **accepted by gateway** — `/v1/models` authenticates
2. **free route available** — the key exposes at least one `:free` model
3. **completion works** — a real 1-token request returns 200
4. **plan** — which plan it lands on, % left, reset date

If any of the first three fail, **nothing is written** — no config is edited, no
old key destroyed, exit code 1. That applies to `check`, `set`, `rotate`, `purge`
and `setup`.

When output is not a terminal, `kf` prints the help page instead of waiting for
input, so scripts never hang.

## Commands (for scripts)

| Command | What it does |
|---|---|
| `kf` | open the menu |
| `kf setup [KEY]` | verify → install → link tools → restart, in one pass |
| `kf doctor` | check the auto-rotator and every link (exit 1 if anything is broken) |
| `kf status [--json]` | proxy state first, then key health, plan, allowance, reset time |
| `kf models [--all] [--json]` | models the key can use, free routes first |
| `kf usage [--json]` | just the allowance numbers |
| `kf agents [--all]` | every AI tool: installed / linked |
| `kf connect [id…]` | wire the tools into the proxy (or named ones) |
| `kf restart` | stop running tools so they reload the config |
| `kf audit [--json]` | inventory: every file and db row holding a `thk_` key |
| `kf check <KEY>` | pre-flight; says if the key is ready for the proxy pool |
| `kf add` | add a key to the pool (no switch prompt when the proxy runs) |
| `kf set <KEY>` | advanced: pre-flight, preview, install (keeps the old key) |
| `kf rotate <KEY>` | advanced: check + install + purge + verify |
| `kf switch` | advanced/fallback: use one key directly when the proxy is off |
| `kf purge` | erase stale keys (stops opencode first; gated on the current key) |
| `kf verify` | exit 1 if any key other than the current one survives |
| `kf backup` | export or import the wallet (menu 4) |
| `kf export [path]` | write a plaintext backup of the wallet |
| `kf import <path>` | merge keys from a backup file into the wallet |
| `kf update` | download and install the latest version |
| `kf proxy start` | start the auto-rotator on `127.0.0.1:8080` |
| `kf proxy status` | engine state, listener, active key |
| `kf proxy watch` | follow requests live — status, key, latency |
| `kf proxy stop` | stop the proxy and restore `opencode.json` |
| `kf help [--all]` | the short page / every command |

Flags: `--dry-run` `--yes` `--force` `--connect` `--keep-old` `--no-history`
`--no-sqlite` `--no-refill` `--keep-backups` `--fresh` `--all` `--json`

Environment: `NO_COLOR=1` disables colour, `KF_ASCII=1` falls back to ASCII
glyphs, `COLUMNS` sets the width (wrapped at `min(78, COLUMNS)`),
`TOKENHARBOR_GATEWAY` points the tool at another gateway (used by tests),
`KF_DEBUG=1` prints the tty detection to stderr on startup
(`stdin.isTTY=… stdout.isTTY=… tty.isatty(0)=…`).

Input is read through one long-lived `readline` interface. That matters: merely
touching `process.stdin` puts a tty into non-blocking mode, so a hand-rolled
`fs.readSync(0, …)` comes back `0`/`EAGAIN` before you type — which looks exactly
like Ctrl-D. If the menu ever closes on its own, run `KF_DEBUG=1 kf` and check
that `IN_TTY`/`OUT_TTY` are true.

## Typical run

```bash
kf                              # menu → 2 → + → paste the new key → Enter
```

Or non-interactively:

```bash
kf rotate thk_live_NEW... --yes  # skip the preview, then purge + verify
kf verify                        # exit 0 when nothing stale is left
```

`kf rotate` stops a running opencode for you (asking first) — no need to close it
by hand. Preview anything with `--dry-run`, which touches nothing:

```bash
kf rotate thk_live_NEW... --dry-run
```

## Files it manages

Live config (rewritten on `set`/`rotate`, kept `0600` under `~/.keyflow`):

- `~/.keyflow/config.json` — `key`
- `~/.keyflow/env.sh` — `TOKENHARBOR_API_KEY`, `OPENAI_API_KEY`, `ANTHROPIC_AUTH_TOKEN`
- `~/.config/opencode/opencode.json` — `apiKey` (kept as `{env:TOKENHARBOR_API_KEY}`)
- `~/.continue/config.json`, `~/.claude/settings.json`, `~/.bashrc`
- `~/.codebuddy/settings.json` — `env.OPENAI_API_KEY`, `env.ANTHROPIC_AUTH_TOKEN`

The wallet (`0600`, never scanned for stale keys — it is where they are meant to
live):

- `~/.keyflow/keys.json` — every key you own, active and inactive

The local proxy adds its own non-secret state:

- `~/.keyflow/proxy.json`, `proxy.pid`, `proxy-stats.json`, `proxy.log`
- `~/.keyflow/proxy-crash.log`, `proxy-watchdog.pid` — crash history + watchdog pid
- `~/.config/opencode/opencode.json.proxy.bak` — the config from before the proxy

Erased on `purge`:

- `~/.bash_history`, `~/.local/state/opencode/prompt-history.jsonl`
- `~/.local/share/opencode/log/*`, `~/.local/share/opencode/shell/**/*.out`
- `~/.local/share/opencode/opencode.db` (+ WAL) — every text column, then `VACUUM`
- secret-bearing backups: `*.th-backup`, `*.bak.*` (zeroed, then unlinked)

After a purge, live configs are refilled with the **current** key, so the next
shell still has a working `TOKENHARBOR_API_KEY` (`--no-refill` opts out).

## How the allowance number is obtained

There is no usage endpoint (`/v1/usage`, `/v1/credits`, … all 404). The gateway
returns the allowance as headers on any completion:

```
x-th-plan: free
x-th-free-used-pct: 0
x-th-free-resets: 2026-12-15T08:23:38Z
```

`kf status` sends one 1-token request to a `:free` model and reads them. Left % =
`100 - used_pct`. The probe itself costs a few tokens of that allowance, and
`used_pct` is an integer, so `0` means “under 1%”. Nothing is cached — two
`kf status` runs are two live calls.

## Local proxy

`kf proxy start` runs a small OpenAI-compatible proxy on `127.0.0.1:8080` so one
client can spread its traffic across the whole wallet. It is the first menu
item: **1 Proxy Control** (start, stop, restart, watch), which — like
`kf proxy status` — opens with a **centred** `KeyFlow · proxy control`
heading under a divider that is exactly as long as the title (never a
full-width rule), then four rounded **cards** instead of a wall of labels:
STATUS and TRAFFIC sit side by side, then full-width WALLET HEALTH and ROUTING
PIPELINE cards (stacked when the window is narrow). A green `●` marks “running”,
red `○` “stopped”; each key is joined to an agent by a `──▶` arrow. Card widths
are derived from the real terminal width, so the borders always close.

- Requests are forwarded to the gateway with the **active** key; the response is
  piped straight back, so streamed (`text/event-stream`) replies arrive chunk by
  chunk exactly as the upstream sends them.
- The request body is **buffered** before forwarding, so a 429 can replay the
  exact same bytes with the next key — never a stream that has already been
  consumed.
- On a **429** the key is marked exhausted (its `last_used_pct` becomes 100 and
  the 429’s reset date is kept), the **active key is switched** to the next
  healthy one, and the same request is retried **immediately** — no timers, no
  artificial delay. The client never sees the 429 unless **every** key is spent.
- **State sync:** every rotation records the engine’s active key (in
  `config.json` **and** in the engine’s own state), and My Keys asks the running
  engine for its active key when it draws. The green `●` therefore sits on the
  key actually serving requests — never on a spent key while a healthy one is in
  the pool.
- A key counts as healthy unless it is already spent and has not reset yet.
- **Adding a key** while the engine runs just says
  `· added to the wallet · the proxy will rotate to it when needed.` — there is
  no switch prompt, because the engine will reach for it on its own. With the
  engine stopped, add suggests `kf proxy start`.
- **Tool calling:** the whole body is buffered before forwarding, so payloads
  with `tools`/`functions` are forwarded byte-for-byte — and replayed unchanged
  when a 429 rotates to the next key. Multiple agents can call at once (async
  I/O, one upstream request each), and each buffered body is released the moment
  its response finishes.
- **Timeouts:** if the gateway accepts the connection but never answers, the
  engine aborts at `KF_PROXY_TIMEOUT_MS` (default 60s) and returns
  `504 Gateway Timeout` — it never waits forever. A socket that dies mid-stream
  is closed quietly and the engine keeps serving the next request.
- **All keys spent:** the client gets a clean, explicit JSON error OpenCode can
  show:
  `{"error":{"message":"All KeyFlow keys are exhausted.","type":"quota_exceeded"}}`.
- The **WALLET HEALTH** card is a true fuel gauge: its bar and `N% total quota
  remaining` are the **average** remaining quota across every key (a key with no
  reading yet counts as full), toned green ≥ 50%, yellow ≥ 20%, red below. Six
  keys at 5% can no longer read as a full tank. The second line names the split:
  `(5 active, 3 exhausted)`.
- **Universal agent setup:** `kf proxy start` (and **menu 5 Setup & Link**)
  detect **every installed agent** and point it at the engine — baseURL
  `http://127.0.0.1:8080/v1`, key `proxy`. opencode gets its provider rewritten;
  every other agent’s config is rewritten field by field (JSON) or with the same
  rules for text configs (YAML/TOML/`.env`): any `tokenharbor.ai` URL becomes the
  proxy base, any `thk_…`/`{env:TOKENHARBOR_API_KEY}` key becomes `proxy`. The
  list covers opencode, Claude Code, Codex, CodeBuddy, Continue, Aider, Goose,
  Crush, Qwen Code, OpenClaw, omp, Hermes, pi, Zed and more; anything not
  installed shows `○ (not installed)`.
- **Progressive output:** `kf proxy start` / `kf proxy stop` render as a centred
  header over a `[1] engine → [2] configuration → [3] ready` flow — `✓` for
  success, `·` for neutral — with the actionable hints aligned at the foot.
- **Zero-config:** if `~/.config/opencode/opencode.json` does not exist,
  `kf proxy start` creates it already pointed at the proxy (and `kf proxy stop`
  removes the file it invented). The original is backed up to
  `opencode.json.proxy.bak` **once** — repeated starts never overwrite it.
- `kf proxy start` restarts the opencode service if it is running and holds a
  Termux wake-lock. `kf proxy stop` kills the engine, restores `opencode.json`
  (and every other agent config it changed, from its `.proxy.bak`), restarts
  opencode, and releases the wake-lock.

### Request tracking

The engine keeps two lifetime counters — **requests** and **rotations** — and
writes them to `~/.keyflow/proxy-stats.json` (on every request and on stop).
The dashboard and `kf proxy status` read them:

```
requests  142 total · 3 rotated
log       ~/.keyflow/proxy.log
```

Every attempt is one line in `~/.keyflow/proxy.log`, in the wallet's short
form:

```
[2026-12-08T22:14:03.512Z] POST /v1/chat/completions → 429 (key: …AAAA) rotating to …BBBB
[2026-12-08T22:14:03.614Z] POST /v1/chat/completions → 200 (key: …BBBB) 340ms
```

`kf proxy watch` follows that file live — it seeds with the last few requests and
then prints each new one as it happens. A green `✓` marks a 2xx, a yellow `↻` a
429, and the next key is shown after a `──▶`; press `q` (or Ctrl-C) to stop:

```
21:03:00  ✓ 200  key: …K-n5   340ms
21:04:12  ↻ 429  key: …K-n5   rotating ──▶ …ktFE
21:04:12  ✓ 200  key: …ktFE  410ms
```

`kf proxy watch --once` prints the tail and exits (handy in scripts). The
interactive **1 Proxy Control** screen offers the same snapshot as `w`.

State lives in `~/.keyflow/proxy.json` + `proxy.pid`; `KF_PROXY_PORT`
overrides the port and `KF_PROXY_TIMEOUT_MS` the gateway timeout (tests use
both).

### Staying up on Android

The engine is spawned detached (`setsid` when available) so closing the terminal
or switching apps never takes it down, and `kf proxy start` grabs a Termux
wake-lock and posts an ongoing "KeyFlow Proxy Running" notification (removed on
stop). A global `uncaughtException`/`unhandledRejection` handler writes the full
stack to `~/.keyflow/proxy-crash.log`, `SIGHUP` is ignored, and `proxy.pid` is
touched every 10s as a heartbeat.

`kf proxy start` also arms a **watchdog** — a second detached process that checks
every 10s whether the engine should still be up. If Android killed it, the
watchdog logs `proxy killed by OS · auto-restarting…` and brings it straight
back; an explicit `kf proxy stop` clears the "wanted" flag first and retires the
watchdog, so a stop always sticks. The engine re-arms the watchdog if *it* dies
(an exclusive spawn lock guarantees exactly one is ever running), so neither
process can orphan the other. `kf proxy status` prints the last crash reason
when the engine is down, and `KF_NO_WATCHDOG=1` disables the watchdog (tests use
it).

### Fast, and never double-billed

Two promises the engine keeps:

- **It adds no billable request.** It rotates keys **only on a 429** — a rejection
  the gateway makes *before* generating, so it costs no tokens. Any other failure
  (5xx, timeout, dropped socket) is surfaced to the agent, never re-sent: every key
  reaches the same gateway, so retrying wouldn't help and could double-charge.
- **It stays off the hot path.** The per-request counters and the per-key quota it
  learns from response headers are written *after* the client is already being
  served (coalesced onto the next tick), so no disk write ever delays the first
  byte. Responses stream straight through (`upRes.pipe`), so SSE chunks arrive the
  moment they reach the phone.

Handy for scripts: `kf proxy status --json` and `kf doctor --json` print machine
readable objects, and a running engine exposes `GET /__proxy/metrics` (counters,
wallet health, per-key used %, watchdog state).

## Safety model

- The key is never printed in full — only `thk_live_lds…ktFE #9c9d10acfe`
  (mask + sha256 prefix). Logs, diffs, error messages and JSON all obey this.
- Writes are atomic: temp file in the same directory, same mode, then rename.
- The current key is never redacted; strict prefixes of any key always are
  (a truncated key is still a leak and can never be a working credential).
- A backup is only shredded if it actually holds something other than the
  current key.
- A process is only signalled when you say so, and it is never one of `kf`’s own
  ancestors.

## Honest limits

1. **Local deletion does not revoke anything.** A key stays valid until it is
   revoked at <https://tokenharbor.ai/dashboard/api-keys>. Scrubbing only
   removes your copies.
2. **The database scrub needs opencode stopped.** `kf purge` offers to stop it;
   `--force` scrubs anyway while it runs, and a live session may write the keys
   straight back — including anything you typed into its prompt.
3. **`shred` on Android is best-effort.** F2FS/ext4 with flash wear levelling
   cannot guarantee physical erasure; assume a forensic recovery is possible.
4. Copies outside `$HOME` (another device, a backup, a chat transcript, a shell
   on a server) are not reachable from here.
