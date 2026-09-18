# Parked work

Things deliberately deferred, with enough context to pick them up cold.

## Core requirements not yet built

- **CloudKit sync** (covers "stays logged in", cloud backup, per-user isolation). Models are already
  CloudKit-safe (every property defaulted/optional, relationships optional with inverses, no `#Unique`).
  Enabling it is: add the iCloud/CloudKit capability + Background Modes → Remote notifications, then set
  `cloudKitDatabase: .automatic` on the `ModelContainer`. Existing local data uploads on first sync.
  - When enabled, gate `repairDuplicateTagUUIDs` behind a version flag so it can't fight with sync.
- **Sign in with Apple** — optional. Not needed while CloudKit's private database provides per-Apple-ID
  isolation with no login screen. Only required if we later want an app-level identity.
- **Trees + tree/tag favourites** — a `Tree` model plus a `Favourite` pairing tree+tag, surfaced as
  quick-start buttons on the Timer screen.

## Live Activity / architecture

- **`FocusKit` shared module extraction.** Pure relocation (no renames, no property changes, same store
  location, so no migration) of the models, `FocusActivityAttributes`, `Colour`, and the stop intent into
  a module both the app and widget link. Needed so the intent is compiled once against a neutral module
  rather than against the widget target.
- **Interactive Stop in the Live Activity.** `StopSessionIntent: LiveActivityIntent` whose `perform()`
  runs in the app process and finalises the session. The Stop controls in the lock screen and expanded
  island are currently **styled but inert**.
- **Hourly `activity.update`** so the banked track and hour pips flip on time. The circular arc is
  snapshot-derived; the digits and footer hour bar already auto-animate.
- **Per-minute island digit updates** (compact trailing `h:mm` is static between updates).

## Flows that exist as stubs

- **Session detail / edit** (review, correct, delete). Row chevrons in Stats *and* Timer currently lead
  nowhere. Also the only place notes could be entered.
- **"Add a past session"** manual-add flow — stubbed on the Timer screen and in the Stats empty state.
- **"See all"** full paginated history on the Stats screen.
- **"Manage categories"** row in the Stats breakdown card is inert text; should push `TagListView`.
- **Stats empty-state "Start timer"** button — now feasible via the `AppTab` selection binding.

## CSV export (this handoff, partially shipped)

- **Custom range** row and its date-range picker — designs coming.
- **Categories multi-select** ("All 3" row) — designs coming. Until then the export always includes all
  categories, so category filtering does not affect the counts.
- Notes column ships now, but stays empty until session detail allows entering notes.

## Design decisions we knowingly diverged on

- **Stats empty-state copy** is one generic wording across all periods, not the design's per-granularity
  wording (deliberate call). It does vary on current-vs-past period, since "Start timer" is meaningless
  for a past period.
- **Tab bar first icon** is `timer`, per the Timer handoff — this drops the original `tree` (Forest-style)
  branding. Trivial to revert.
- **First-run empty state** (brand-new account, no sessions anywhere) is undesigned; the current empty
  state assumes an account that has data. Flagged in the empty-state handoff.

## Smaller cleanups

- `avg / day` divides by the full calendar days in the period, so a partial current period reads low.
  Could switch to days-with-activity.
- The Stats colour scale keys categories by **name**, so two tags with the same name would collide in the
  chart legend. Key on `uuid` if duplicate names become possible.
- The Xcode project still references `design_handoff_stats_screen` at the repo root, but the handoff
  folders now live in `design-handoffs/`. Consider removing them from the project navigator entirely —
  they are reference material, not build inputs.
