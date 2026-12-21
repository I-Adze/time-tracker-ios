# Parked work

Things deliberately deferred, with enough context to pick them up cold.

## Core requirements not yet built

- **Sign in with Apple** — optional. Not needed while CloudKit's private database provides per-Apple-ID
  isolation with no login screen. Only required if we later want an app-level identity.
- **Trees + tree/tag favourites** — a `Tree` model plus a `Favourite` pairing tree+tag, surfaced as
  quick-start buttons on the Timer screen.

## CloudKit sync: multi-device gaps

Sync uses the default `ModelConfiguration()`, whose `cloudKitDatabase` is `.automatic`, so it is on
whenever the app has the iCloud container entitlement. Every other store (tests, previews, UI tests)
passes `cloudKitDatabase: .none` so its data never reaches iCloud; keep that true for new ones.

- **Stopping a timer stops every device's timer.** `SessionTimer.stop` finalises every `TimerState`, and
  `TimerView` shows only `allTimers.first`. With timers running on two devices, stopping on one ends the
  other's session at the first device's stop time.
- **Live Activities don't follow other devices.** A timer stopped on device B leaves device A's Live
  Activity running; a timer started on A shows no Live Activity on B.
- **Duplicate tags.** Creating or importing the same tag on two devices gives two tags with one name, and
  nothing merges them. Stats and Export key on `uuid`, so they show as two categories.
- **Production schema.** Before a TestFlight or App Store build, deploy the schema to Production in the
  CloudKit Dashboard. After that fields can only be added, never renamed or removed.

## Live Activity / architecture

- **`FocusKit` shared module extraction.** Pure relocation (no renames, no property changes, same store
  location, so no migration) of the models, `FocusActivityAttributes`, `Colour`, and the stop intent into
  a module both the app and widget link. Needed so the intent is compiled once against a neutral module
  rather than against the widget target.

## Flows that exist as stubs

- **"Manage categories"** row in the Stats breakdown card is inert text; should push `TagListView`.
- **Stats empty-state "Start timer"** button — now feasible via the `AppTab` selection binding.

## Design decisions we knowingly diverged on

- **Stats empty-state copy** is one generic wording across all periods, not the design's per-granularity
  wording (deliberate call). It does vary on current-vs-past period, since "Start timer" is meaningless
  for a past period.
- **Tab bar first icon** is `timer`, per the Timer handoff — this drops the original `tree` (Forest-style)
  branding. Trivial to revert.
- **First-run empty state** (brand-new account, no sessions anywhere) is undesigned; the current empty
  state assumes an account that has data. Flagged in the empty-state handoff.

## Smaller cleanups

- The Xcode project still references `design_handoff_stats_screen` at the repo root, but the handoff
  folders now live in `design-handoffs/`. Consider removing them from the project navigator entirely —
  they are reference material, not build inputs.
