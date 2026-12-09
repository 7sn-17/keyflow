# KeyFlow Web Control Panel — Design

Date: 2026-12-09
Status: draft for approval
Supersedes: the v2.1.0 `kf web` single-page dashboard

## Intent

Rebuild the `kf web` dashboard as a **full control panel** for the CLI: everything
`kf` can do, drivable from a browser on the same machine, in a look the owner
actually likes. The v2.1.0 page only started/stopped the proxy, listed keys, added
a key, and tailed a log — "just proxy management" — which is why it was rejected.

## Why

The owner runs KeyFlow from a phone over Termux. The terminal menu works but the
browser is the better surface for scanning a wallet, comparing quotas, and acting
on many keys at once. A dashboard that only mirrors two buttons doesn't earn its
place. Full control means the browser becomes a real alternative to the TUI for
daily work, not a status page.

## Goals

- Every capability the CLI exposes is reachable from the web UI (see the route
  list): proxy control, wallet management, quotas, doctor, agents/setup, models,
  backup/restore, verify/purge, audit, update, settings.
- A real app shell: left rail on desktop, bottom tabs on mobile; seven focused
  views, not one scroll.
- The "Console" visual language (decided): near-black, 1px hairlines, one cool
  accent, sharp corners, no glow, dense but legible, tabular numbers, mobile-first.
- Safe: destructive actions are confirmed; the server binds `127.0.0.1` only.
- Keep the shipping stack: Node built-ins only, no npm packages, no build step,
  one self-contained `keyflow` file.

## Non-goals

- Authentication, remote/multi-machine access, or multi-user. Localhost only.
- External frameworks, bundlers, or npm dependencies.
- Replacing the TUI's interactive flows; the web calls their non-interactive
  equivalents.
- Editing agent config files by hand from the UI (linking is done via setup).

## Anti-goals

- A page that is only proxy management.
- Glow/glass decoration, gradient text, or neon — the owner rejected that look.
- Any destructive action (purge, rotate, update) firing without an explicit,
  in-context confirmation.

## Constraints

- Node ≥ 22, built-in `http`/`fs`/`path`/`child_process` only; no packages.
- One file (`keyflow`) contains the server and the embedded page.
- Bind `127.0.0.1`; default port `8081`, walk up a short range if taken.
- `kf web` starts detached and opens the browser (`termux-open-url` on Termux);
  `kf web stop` stops it. Both keep working as they do today.
- Real user data must never be touched by tests; sandbox `$HOME` + `KF_TEST=1`.

## Approaches considered

- **A. One long page, expanded.** Least code; becomes an unfindable 10-screen
  scroll; still doesn't feel like an app. Rejected.
- **B. App shell with views.** Sidebar (desktop) / bottom tabs (mobile) over
  focused views. Scales to full control, fits a phone, reads as a product. **Chosen.**
- **C. Command palette + dashboard.** Trivially covers every command, but palettes
  are undiscoverable on a phone. Rejected.

Visual direction: three options were shown (Console / Aurora Glass / Bento). The
owner chose **A · Console** — dense, monochrome, one cool accent (emerald), 8–10px
radii, no glow.

## Information architecture

Shared shell: top bar (KeyFlow wordmark, proxy status pill, version).

- Desktop: left rail with seven items — **Overview · Keys · Proxy · Agents ·
  Doctor · Traffic · Settings**.
- Mobile: bottom tabs with five — **Overview · Keys · Proxy · Traffic · More**;
  "More" opens Agents, Doctor, Settings.

### Views

1. **Overview** — three stat tiles (Requests, Rotations, Uptime); proxy control
   strip (start/stop toggle, active key, listener); wallet-health bar (average
   quota); quick actions; the last few requests.
2. **Keys** — header actions **Import · Export · Verify · Clean · + Add key**; a
   list of key rows. Each key row: masked key, status chips (Active / Healthy /
   Exhausted / Spare), quota bar + percent, reset, last-checked; actions
   **Set active · Refresh · Rename · Rotate · Check · Delete**. Expanding a key
   shows models count, free routes, plan, reset time.
3. **Proxy** — engine state, Start / Stop / Restart, listener + gateway; a
   "pointed at" list of agents; an inline live-watch stream.
4. **Traffic** — the request log, colour-badged by status, filter (all / 2xx /
   429 / errors), auto-refreshing; "load older" from `proxy.log`.
5. **Agents** — every supported tool with installed / linked state and a one-tap
   **Connect**; a **Run setup** action.
6. **Doctor** — one health pass as a checklist (proxy engine, opencode config,
   active key, wallet depth, leftovers) with a verdict and per-item **Fix**.
7. **Settings** — version + **Update** (only when a newer release exists); gateway
   URL; data directory and key paths; models per key; **Audit**; a danger zone
   (**Full purge**, **Rotate**) behind typed confirmation.

## HTTP API

All routes bound to `127.0.0.1`. JSON in/out; bodies capped at 1 MB.

Read (GET):

- `/` → the app HTML.
- `/api/state` → `{ version, gateway, web:{port}, proxy:{running,pid,host,port,uptime,requests,rotations,active:{id,masked}|null}, wallet:{total,healthy,exhausted,avg_left}, agents:{detected,linked}, update:{available,latest}|null }` — one call the shell polls every 3s.
- `/api/keys` → wallet entries: `{ id, masked, label, used_pct, left_pct, plan, last_reset, reset_in_days, last_checked, exhausted, active }`.
- `/api/keys/detail?id=` → models list, free routes, plan, reset, last check.
- `/api/logs?limit=&status=` → parsed `proxy.log` lines.
- `/api/agents` → `[{ id, label, detected, linked, byBin, byPath }]`.
- `/api/doctor` → `[{ id, label, state:'ok'|'warn'|'fail', detail, fixable }]`.
- `/api/models?key=` → model ids (verifies the key against the gateway).
- `/api/backup/export` → wallet JSON as a download.
- `/api/settings` → gateway, data dir, key paths, web port, version.

Write (POST):

- `/api/proxy/start` · `/api/proxy/stop` · `/api/proxy/restart`.
- `/api/keys/add {key}` · `/api/keys/use {id}` · `/api/keys/remove {id}`.
- `/api/keys/rename {id,label}` · `/api/keys/refresh {id|all}`.
- `/api/keys/check {id}` → verify a key against the gateway.
- `/api/keys/rotate {id,key}` → replace one wallet key with the pasted `key` (verify → scrub the old one → the slot holds the new key).
- `/api/keys/import {wallet}` · `/api/keys/verify` · `/api/keys/clean` · `/api/keys/purge {confirm:"purge"}`.
- `/api/agents/link {ids}` · `/api/setup`.
- `/api/doctor/fix {id}` → `proxy` | `config` | `leftovers` (see Operation definitions).
- `/api/update/check` · `/api/update/apply {confirm:true}`.

Responses: `{ ok:true, ... }` or `{ ok:false, error, code }` with the matching
HTTP status (400/404/409/502). Every handler reuses the existing CLI helpers
(`readWallet`, `walletUpsert`, `setActiveKey`, `spawnProxyServer`, `verifyKey`,
`gatewayProbe`, `configureAgentsForProxy`, `cmdDoctor` internals, etc.) so the web
and TUI never diverge.

## Data model

Unchanged on disk. The web reads/writes the same files the CLI does:

- `~/.keyflow/keys.json` — wallet entries `{ id, label, key, last_used_pct, last_reset, last_checked }`.
- `~/.keyflow/config.json` — the **active key** (`key`) plus `connected` agent ids.
- `~/.keyflow/proxy.json` / `proxy-stats.json` — engine state and counters.
- `~/.keyflow/proxy.log` — one line per request; parsed for Traffic.
- `~/.keyflow/web.json` / `web.pid` — the dashboard's own state.

`label` already exists on wallet entries; **Rename** writes it. Models/plan come
from the gateway via `verifyKey`/`gatewayProbe`, fetched on demand and not stored.

## Operation definitions

- **Add key** — syntax + duplicate check, then a gateway preflight; a key that cannot
  complete a request is refused (the control shows a busy state while it verifies).
- **Set active** — write the key into `config.json`; if the engine is running, tell
  it to adopt the key at once (`POST /__proxy/use`).
- **Rename** — set `label` on the wallet entry.
- **Refresh** — fetch quota/plan for one key (or `all`) and record it.
- **Check** — verify one key against the gateway; report models/plan/allowance;
  change nothing on disk.
- **Rotate** — replace one wallet key with a new one: paste → verify → the old key is
  scrubbed from disk/history and the same wallet slot holds the new key. Identical in
  the per-row button and the Settings danger zone.
- **Delete** — drop a wallet key; if it was active, fall through to the next healthy key.
- **Verify** — read-only scan for stale key copies; lists exactly what Clean/Purge would remove.
- **Clean** — remove stale key copies from disk only; never stops agents, never touches
  the opencode DB. Safe, one click, in the Keys view.
- **Full purge** (Settings danger zone) — the real CLI purge: verify live keys, stop
  running agents, scrub shell history + the opencode DB, refill. Typed confirm (`purge`)
  and a progress state; it can take minutes.
- **Proxy restart** — restart the engine listener only. Agent configs are left as-is;
  it does **not** rewrite configs or bounce opencode (that is Start's job).
- **Doctor fix** — `proxy` → start the engine; `config` → re-point agents (setup);
  `leftovers` → clean stale copies. "Active key" and "wallet depth" are not
  server-fixable: their Fix button just opens the Keys view.

## Visual system (Console)

Tokens:

- Background `#08090a`; panels `#0e1013`; wells `#0b0c0e`; hairline `#1c1f24`.
- Ink `#e9ebee`; muted `#80868f`; dim `#5a6069`.
- Accent (brand + actions) `#10b981` emerald (hover `#34d399`); success `#34d399`;
  warning `#fbbf24`; danger `#f43f5e` ruby.
- Radii 8–10px; 1px borders; no shadow except a soft one on transient overlays.
- Type: system UI stack for prose; monospace (ui-monospace / JetBrains Mono) for
  keys and numbers; tabular numerals; UI text 10–13px, stat numbers ~18–20px.
- Icons: authored inline SVG, single stroke weight (~1.6).
- Motion: 120–180ms ease-out fades/position only; `prefers-reduced-motion` honored.
- Interaction states: hover (bg lift), focus-visible (accent ring), disabled
  (dimmed, no pointer), busy (inline spinner), selected (accent-tinted).

## States and interactions

- **Loading** — skeletons for tiles and rows on first paint; a subtle top progress
  line for slow actions.
- **Empty** — no keys: Keys view shows a first-run "Add your first key" card.
- **Error** — toast for failures; inline error under the offending control.
- **Busy** — the acting button disables and shows a spinner until the request resolves.
- **Confirm** — destructive actions (purge, rotate, update, delete) open a small
  in-app confirm dialog that names the consequence; purge/update require typing the
  action word.
- **Toasts** — success/failure recede after a few seconds.

## Safety

- Server is loopback-only; no auth (single local user).
- Destructive endpoints require an explicit `confirm` and a named consequence; full
  purge requires typing `purge`.
- `update/apply` is refused unless a newer version was just detected.
- Purge/rotate never run in tests except against a sandbox `$HOME`.

## Compatibility

- Keep `kf web`, `kf web stop`, the `__serve` child, the 8081 default and the
  next-free-port walk, `web.pid`/`web.json`. Menu item 6 and the `w` shortcut stay.
- The v2.1.0 API routes are replaced by the list above; the embedded page is
  rewritten, so nothing else depends on the old shapes.
- Version → **2.2.0**.

## Testing

- Rewrite `web-tests.mjs` to cover the new API in a sandbox `$HOME`:
  - `GET /` 200 with the Console tokens and the seven view names present in the HTML.
  - `GET /api/state`, `/api/keys`, `/api/logs`, `/api/agents`, `/api/doctor`,
    `/api/settings` each return valid JSON of the documented shape.
  - `POST /api/keys/add|use|rename|remove|refresh` mutate `keys.json`/`config.json` correctly.
  - `POST /api/keys/add` rejects a malformed key (400), a duplicate (409), and a
    key the gateway refuses (502) — verify-first.
  - `POST /api/keys/verify` lists stale copies; `POST /api/keys/clean` removes them
    without touching agents; `POST /api/keys/purge` without `confirm:"purge"` is refused.
  - `POST /api/proxy/start` then `/stop` toggles the engine; `/api/backup/export`
    returns the wallet.
  - `kf web stop` shuts the server down.
- All other suites stay green; run the full suite once before tagging.

> The suites are the local sandbox harness under `~/.keyflow/tests` (not shipped in
> the repo). They are updated as part of this change, including the `2.1.0 → 2.2.0`
> version assertions in `run-tests.mjs` / `update-tests.mjs` / `update-api.mjs`.

## Release

- `v2.2.0`; commit, push, tag. Update `README.md` and `KEYFLOW.md` for the new views.

## Left to the builder

- Exact markup/CSS for each view and the responsive rules (rail vs bottom tabs).
- The polling/incremental strategy for Traffic (poll `?since=` vs. full refresh).
- Control spacing, icon set, and copy for confirmations.
- Whether a client-side hash route (`#/keys`) or plain state switches views.
