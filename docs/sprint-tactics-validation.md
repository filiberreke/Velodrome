# Sprint tactics validation — 20 December 2026

Executed using Godot 4.7.2, headless, against the production `main.gd` race engine and `sprint_ai.gd` controller. Rendering, recordings and hardware access were isolated in the simulation fixtures. Player strategies supplied watts; they did not move either rider directly.

## Full race matrix

108 races: 3 venues × 3 rider profiles × 4 player strategies × 3 fixed seeds/day forms.

- Venues: Vélodrome (750 m), Gent (500 m), Roubaix (1,500 m).
- Profiles: time triallist, pure sprinter, attacker; their real default CP, peak power and W' were used.
- Player strategies: 300 W with a late sprint; an early 700 W attack; following the AI's wheel; waiting 15 seconds at the start.
- Day forms: 97.5%, 100%, 102.5%; difficulty 100% in the main matrix.
- Six additional races covered every profile at the 40% and 120% difficulty extremes: **114 complete races total**.
- A separate physical near-stop scenario verified that the AI leaves after ten seconds even while the player remains stationary.

Every race completed with exactly three laps for both riders. Assertions covered finite speed/position, lane bounds, physical power ceilings, bounded W', a committed final sprint and the ten-second waiting limit.

Measured means over 36 races per profile at 100% difficulty:

| Profile | Estimated time remaining when launching | Actual final effort | Time in slipstream | Time leading by >1 m |
| --- | ---: | ---: | ---: | ---: |
| Pure sprinter | 13.8 s | 10.0 s | 39.8% | 52.3% |
| Attacker | 25.7 s | 19.5 s | 30.6% | 59.1% |
| Time triallist | 33.4 s | 26.7 s | 18.8% | 62.7% |

Attack responses can advance the launch beyond the preferred window. These are behavioural checks against scripted opponents, not a balance claim about human players.

## Focused and integration checks

- `test_sprint_tactics.gd`: **2,447 checks, zero failures**. Includes 128 sampled plans per profile, custom physiology under a different profile label, day form, reproducible seeds, difficulty scaling, depleted reserves, normal starts, reaction delay, early chases, safe passing and an approaching rider blocking an inward merge.
- Surplace was checked at 0.05, 0.1 and 0.25 second timesteps, both alongside and behind the player. A brief rise above the stop threshold does not reset the timer; genuine sustained riding does.
- `test_sprint_simulations.gd`: **689 checks, zero failures**, including report output.
- `test_sprint.gd`: passed the three-venue format, finish order, photo, completion and sync checks.
- `test_sprint_flow.gd`: passed menu-to-race, selected rider, strength, results, replay and preservation of the tactical plan/day form.
- `test_scratch_finish.gd`: passed the existing scratch finish regression.

The headless race fixtures still print ObjectDB/resource teardown warnings also present in the unchanged scratch regression. They produced no failed assertions. No physical trainer or human playtest was performed for this change.


## Follow-up validation — 23 December 2026

Reproduced the reported passive endurance behaviour before changing production code: 48 regression cases (16 seeds on each venue length) failed to initiate a sustained attack at 42% race progress against a steady rider. The previous controller could lead gently but only committed based on its short final time window.

The follow-up adds physiology-based distant attacks, opportunistic long efforts for sprinters with a lasting unclosed lead, and a high approach followed by a safe descent at launch. No changes were made to power ceilings, fatigue, gravity, player control or other disciplines' AI.

Executed with Godot **4.8 stable** (the available runner). Source was restored from `v0.6` commit `54dc48a38cacdec619c403d71e88a88d150400b7`. For the integration runs, unavailable artwork and bell audio were replaced in a disposable headless fixture with inert visual/audio resources; race physics, track geometry and tactical code were the production implementations. These runs do not validate rendered avatars or sounds.

- `test_sprint_tactics.gd`: **2,508 checks, zero failures**. Includes all 48 original regression cases, custom physiology, seeded plans, sustained versus transient/closing leads, depleted reserves, banked versus flat approaches, physical power limits and unsafe crossing paths.
- `test_sprint_simulations.gd`: **114 complete races, 733 checks, zero failures**, plus three targeted sprinter-lead scenarios (one per venue) and the existing physical surplace scenario. The main matrix remains 3 venues × 3 profiles × 4 strategies × 3 seeds/forms, with six difficulty-extreme races.
- Every endurance opponent committed with more than 1.5 laps remaining. At 100% difficulty the lowest measured value in the matrix was **2.17 laps remaining**. Early player attacks and an unclosed lead can advance the launch.
- Each venue included full races with a high setup followed by more than 0.5 m of actual lateral descent during the attack. Geometry supplied the height difference; normal lane motion and gravity applied it.
- Targeted physical race scenarios confirmed that a sprinter with an unclosed early lead commits with more than 1.5 laps remaining on all three venues.
- `test_sprint.gd`: passed the three-venue race format, finish order, photo, completion and sync checks.
- `test_scratch_finish.gd`: passed the existing scratch finish regression.
- `git diff --check`: passed.

Measured means at 100% difficulty (12 endurance races per venue):

| Venue | Laps remaining at endurance attack | Lateral descent during the attack |
| --- | ---: | ---: |
| Velodrome 250 | 2.26 | 1.18 m |
| Gent | 2.42 | 1.15 m |
| Roubaix | 2.22 | 1.31 m |

The completed headless integration runs printed ObjectDB teardown warnings (also printed by the unchanged scratch finish test), with no script/compilation errors or failed assertions. No trainer or human playtest, visual verification, or Godot 4.7 run was performed for this follow-up. The menu flow test from the initial implementation was not rerun.
