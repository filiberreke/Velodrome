# Issue #78: points race last-lap bell

Validated on 2026-11-29 against `v0.4` base
`c8157dce0fc70ac9b2ea2d5470e1d6fd6aabd4e4`, using Godot
`4.7.2.stable.official.ed1daf0bf` on Linux, headless.

## Reproduction before changing production code

The new `game/tests/test_points_last_lap.gd` was run against the original
`main.gd`. It exited **1**, reporting:

```text
POINTS_LAST_LAP scenarios=36 failures=90
```

These are deterministic race-state replays through the real points jury,
peloton sampler, main bell update and screen cues, rather than a manually
played race. Credits are earned through `_judge_laps()`, not inserted into
the credits array. The matrix covers Vélodrome (250 m), Gent (166 2/3 m) and
Roubaix (500 m), standalone and the configured omnium points controller,
with -2, -1, 0, +1 and +2 credited laps. The other six cases check the timed
flying lap, solo and with a lead-out, at all three venues.

For a 40-lap event, let `L` be the venue's lap length:

| Player's credited laps | Original bell behaviour | Correct race moment |
| --- | --- | --- |
| +1 | Rings when player reaches 39L, with peloton around 38L | Peloton reaches 39L |
| +2 | Rings when player reaches 39L, with peloton around 37L | Peloton reaches 39L |
| -1 or -2 | Does not ring at peloton 39L, despite HUD/final-sprint warning | Peloton reaches 39L |

The original code also allowed a belated cue after the jury opened the final
sprint if the player's raw distance entered the bell window later.

## Change

`main.gd::_last_lap_progress()` now includes points mode in the existing
peloton/HUD path. Its empty-bunch fallback removes jury lap credits from the
player odometer. Once `points_rules.finish_clock` is set, it returns the
race length so a trailing rider cannot trigger a late last-lap announcement.
No points, jury decisions, sprint awards or race distances are changed.

The flying lap keeps its separate audible bell at `_finish_flying_start()`;
it remains excluded from the generic last-lap update during run-up/racing.

The existing HUD branding test had an independent stale assertion comparing
`Label.text` with Dutch display text. That assertion failed on the original
code too. It now checks the two translation keys retained by the labels,
preserving the ESC/F10 ordering check independently of the locale.
The peloton feedback test also assumed Dutch while the project defaults to
English; both Dutch-text assertions failed on the original code. Its fixture
now explicitly selects Dutch before exercising the existing assertions.

## Results after the change

Run each script with:

```sh
godot --headless --path game --script res://tests/TEST_NAME.gd
```

| TEST_NAME | Result |
| --- | --- |
| test_points_last_lap | Exit 0; 36 scenarios, 0 failures |
| test_points_race | Exit 0; POINTS_RACE_OK; complete 40-lap/16-rider race and 60 Hz 10-lap race, score conservation |
| test_points_notifications | Exit 0; POINTS_NOTIFICATIONS_OK |
| test_omnium_points_rules | Exit 0; 51 field/format combinations, sprint awards, totals and tie breaks |
| test_omnium_points_native | Exit 0; all 8 complete simulations (8/12/24 riders; 40/80/100 laps), full sprint orders, archive and score conservation |
| test_intermediate_sprint | Exit 0; INTERMEDIATE_SPRINT_OK; 64 policy decisions |
| test_peloton_feedback | Exit 0; PELOTON_FEEDBACK_OK |
| test_flying_lap | Exit 0; Flying lap: 0 failures |
| test_scratch_finish | Exit 0; 0 failures |
| test_tempo_finish | Exit 0; 0 failures |
| test_hud_branding | Exit 0; HUD_BRANDING_OK |

The focused regression checks the absence of an early bell, agreement with
HUD and final-sprint warning, corrected fallback, no repeat, no late bell
after jury finish, neutral/finish/reset behaviour, final physical order and
doubled final points. Bell updates are checked for mutations to points,
credits, events and sprint records. Flying-lap cases check that the bell is
audible exactly at the timed start and does not ring during the run-up.

The existing `test_flying_lap` emits eight dummy-renderer
`Parameter "material" is null` diagnostics during cleanup. The original
`main.gd` produces the same eight diagnostics and exits 0 with no assertion
failures. The focused new regression has no script errors or resource-leak
diagnostics on the final run. No interactive visual/audio playback review
was performed.
