# KeyFlow — compact dashboard, single-legend rows, resize-proof layout, guided first run

Date: 2026-12-10
Status: proposed — awaiting maintainer approval
Scope: `keyflow` (single file), `~/.keyflow/tests/`

## Why

Four frictions in the TUI, in the maintainer's words: the dashboard spells out
`Requests:` / `Rotations:` and `healthy` / `exhausted` in full; each key row draws
its status glyph twice; the layout is not reliable once the terminal is resized or
the font size changes; and a first-time user is dropped into a five-item menu with
no idea what to do.

## Goals

1. **Compact menu.** Counts as glyphs — `⚡1771  ↻15` — and the wallet as
   `6 up · 2 out`. The active key and `(host:port)` stay.
2. **One mark per key row.** The status column becomes a plain word; the row mark
   and the bottom legend carry the glyph.
3. **Resize-proof width.** The layout reflows on any terminal width, including
   after a resize, and never emits a line wider than the terminal.
4. **Guided first run.** On an empty wallet, ask for a key, validate it, add it,
   start the auto-rotator, tell the user exactly how to use it, then exit.

## Non-goals

- No change to the proxy engine, rotation, quota, or billing behaviour.
- No new dependencies; Node-only; still one file.
- No redesign of the proxy cards, Doctor, or My Keys beyond the duplicate-glyph fix.

## Anti-goals

- Onboarding must never trap a returning user — it fires only on an empty wallet
  on a TTY, and `kf menu` always bypasses it.
- Onboarding must never fire under the test suites.
- Short labels must not become cryptic: exactly one legend, no code-word soup.
- The width fix must not change output on a wide terminal where it already fits.

## Constraints

- Node only, no npm, single file, binds `127.0.0.1`; keep the `KF_` env prefix and
  the provider naming.
- Existing 21 suites stay green; `box-tests` (`wc -L`) is the alignment oracle.

## Decisions made with the maintainer

- Header style **V2**: `● Proxy  Running · 127.0.0.1:8080   ⚡1771  ↻15` and
  `● Wallet 6 up · 2 out   active thk_…a1b2`.
- Remove the duplicated glyph in the status column; keep the row mark + legend.
- Do the width / `SIGWINCH` work as part of this change.
- Onboarding auto-links detected agents (proxy start already does this), then
  prints the next steps and exits.
- Width guarantee spans every **read** screen (menu, My Keys, proxy cards,
  `status`, `doctor`, `models`, `help`) plus piped `kf keys`; the interactive
  prompt flows get a light pass only.
- A resize **repaints the current screen** at once (clear + redraw on the resize
  event), not just a width refresh on the next render.

## Approaches considered

### Layout width (item 3)
- **A. Live getters.** Turn `IN` / `W` / `NARROW` into functions threaded through
  every call site. Correct, but invasive.
- **B. Recompute-then-render (chosen).** Keep module-level `let`, add
  `refreshLayout()` reading live `process.stdout.columns`, call it at the top of
  each screen render and on `resize`. Matches the existing `proxyCols()` pattern;
  minimal churn. Risk: a path that forgets to refresh — mitigated by calling it in
  `panel()`, `rule()`, `centeredTitle()` and the top of each screen, plus a test.
  On a resize the active screen is repainted (clear + redraw), so the change is
  visible immediately rather than at the next render.
- **C. Fixed 76-col design, let it scroll.** Rejected — worse on phones.

### Ambiguous-width glyphs
- **A. Replace them with unambiguous ones.** Rejected — loses the polish (`● ↻ ⚡`).
- **B. Count them as 2 in a wide mode (chosen).** Extend `charWidth` with an
  ambiguity table and a `KF_WIDE_AMBIG` override / CJK-locale auto-detect; keep the
  default narrow so existing users see no change. This also fixes `fit()` (L448),
  which today counts one cell per character regardless of glyph width.
- **C. Do nothing.** Rejected — this is the "breaks everywhere" complaint.

### Onboarding trigger
- **A. Empty wallet + TTY + not `KF_TEST` (chosen).** No new state; the wallet is
  the truth.
- **B. A first-run marker file.** Rejected — extra state to keep in sync.
- **C. Always show a welcome step.** Rejected — traps returning users.

## The how

### A. Compact menu — `renderMenu` (~L4226)
- Proxy line keeps `● Proxy  Running · <host:port>` (no parentheses, matching V2)
  and appends `⚡<totalRequests>  ↻<totalRotations>` (the words `Requests:` /
  `Rotations:` go).
- Wallet line becomes `<healthy> up · <exhausted> out`, then `active <mask>`.
- The stopped-state tip row and `MENU_NOTICE` row are unchanged.

### B. One mark per key row — `renderKeys` (~L3159), `quotaStatusPaint` (~L3133)
- In `quotaStatusPaint`, stop prepending `${G.no}` / `!`; return the coloured word
  alone (`exhausted`, `invalid`, `revoked`, `timeout`, `45% left`).
- The mark column (`keyState().mark`) and the legend (L3174) keep the glyph.

### C. Resize-proof width
- `COLS` / `IN` / `NARROW` / `W` become `let`; add
  `refreshLayout()` = live `process.stdout.columns` → `$COLUMNS` → 80, exactly like
  `proxyCols()`.
- Call `refreshLayout()` at the top of `panel()`, `rule()`, `centeredTitle()`,
  `renderMenu()`, `renderKeys()`, and the proxy screens. Install
  `process.stdout.on('resize', ...)` when `OUT_TTY`: recompute the width **and
  repaint the current screen** (clear + redraw) so a font/size change is visible
  at once.
- Make `fit()` width-aware via `charWidth`, and route each dashboard line through a
  truncation helper so no line exceeds `W`.

### D. Guided first run
- In `dispatch`'s `case undefined` (L6054): if `IN_TTY && OUT_TTY` and the wallet is
  empty and `!KF_TEST` and `!KF_NO_ONBOARD` → `onboarding()`, else the current
  menu/usage. `kf menu` / `kf --menu` always open the menu.
- `onboarding()` is a stepped wizard, each step a panel with a ✓ on success:
  1. Welcome + key prompt (reuse the readline input and the same probe as `kf add`).
  2. Validate; show `N models · M free routes`; capture the first free model id.
  3. Persist to the wallet **and set it active** via the `kf setup` / `set` path, so
     the key lands in `config.json` and agent configs — otherwise `kf status` and
     `kf models` report "no key in config" right after onboarding. Never overwrite
     an existing active key.
  4. `cmdProxyStart()` — starts the engine, arms the watchdog, points detected
     agents at it — print `✓ auto-rotator started on 127.0.0.1:8080`.
  5. Print the next steps, then exit:
     `run: opencode` / `then: /models` / `choose: <free model>`.

All primitives already exist (`addFlow`, `cmdProxyStart`, `cmdConnect`); this is
composition, not new plumbing.

## What's left to the builder

- The exact glyph pairing in the header (⚡ / ↻ confirmed as the V2 look).
- Whether onboarding offers to link a specific agent or just reports what was
  linked (default: report).
- (Decided) Narrow widths: keep the counts and the status; drop a row's hint text
  first, then truncate the remainder with `…`, always width-aware so a wide glyph
  is never split.
- The new tests (below).

## Tests to add

- `menu-tests`: header shows `⚡` / `↻` and no `Requests:` / `Rotations:`; wallet
  line says `up` / `out`.
- `box-tests`: narrow renders (`COLUMNS=50`, `COLUMNS=39`) have no line wider than
  the terminal; `fit()` truncates a wide glyph correctly.
- `keys`: no row's status column carries a leading glyph (no duplicate mark).
- New `onboard-tests`: empty wallet + TTY triggers the wizard; a non-empty wallet
  or `KF_TEST` does not; `kf menu` bypasses; a stubbed probe adds the key and
  starts the proxy.
- Full suite stays green.
