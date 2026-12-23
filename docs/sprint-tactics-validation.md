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

## Wheel defence validation — 23 December 2026

The reported weak reaction was reproduced against `v0.6` commit `e397bd783ed565b94b256090003785737bebfab0`. Its short chase ceiling and the whole-race power budget during an already committed sprint could prevent a hard enough response; the sprint passing line could also abandon shelter. The new response temporarily prioritises following the attack, using measured acceleration and opening speed after the existing reaction delay. Its power burst has finite time and energy limits and always passes through the shared physical ceiling and reserve model.

Added `test_sprint_wheel_chase.gd`, which uses the production race fixture from `test_sprint_simulations.gd`. The player attacks with exactly **2.5 laps remaining**, starting at 12 m/s with the AI 2.7 m behind on the same lane. The kick lasts three seconds; the player then sustains the specified power until the finish. Tests run on all three venues, for all three default profiles, with three fixed seeds/day forms per combination:

- 1,000 W kick, then 600 W: 27 full races.
- 1,200 W kick, then 700 W: 27 full races.
- Underpowered AI (40% difficulty) and an impossible 3,000 W escape: six further full races. Capture must fail in these cases while power, movement and reserve limits still hold.

Reaction time is measured from the attack to recognition by the tactical controller, independent of the displayed state. Physical wheel capture requires a 1.2–4.0 m gap, at least 30% actual aerodynamic drag reduction, and no more than 0.35 m/s speed difference, maintained for one second after reacting. The reported capture time is the beginning of that confirmed interval. The report also records the first-ten-second maximum gap, gap at ten seconds, peak power, reserve consumption and a per-second trace. A rider that remains close to the wheel can therefore have a short confirmation time without ever losing all shelter.

Measured capture times across venues and seeds, in seconds from the player's attack:

| AI profile | 1,000 W → 600 W | 1,200 W → 700 W |
| --- | ---: | ---: |
| Time triallist | 0.9–2.8 | 7.5–11.3 |
| Pure sprinter | 0.9–1.2 | 0.9–1.2 |
| Attacker | 0.9–1.2 | 0.9–2.5 |

All default opponents recognised the attack after 0.6–0.9 seconds in this seeded sample. The time triallist's lower physical peak explains its slower capture against the harder escape: peak output was 808–850 W, compared with up to 1,580 W for the sprinter. The hardest time triallist case reached a 5.51 m gap; the sprinter's maximum was 3.15 m. These are scenario results, not guaranteed times against human players.

The identical physical scenarios against the prior controller produced 56 failed assertions; the revised controller produced **zero**. In the 1,000 → 600 W Vélodrome/time-triallist/first-seed example, the old gap reached 16.03 m within ten seconds, compared with 3.57 m after the fix.

Executed in the same disposable headless fixture with **Godot 4.8 stable**:

- `test_sprint_wheel_chase.gd`: **60 complete races, 229 checks, zero failures**.
- `test_sprint_tactics.gd`: **2,800 checks, zero failures**, including the previous regressions and new checks for overriding an already committed attack, shelter alignment, temporary high power, expiration of the burst, real reserve expenditure, recovery on the wheel, reset and exhausted reserves.
- `test_sprint_simulations.gd`: **114 complete races, 733 checks, zero failures**; prior distant attacks, opportunistic efforts, banking, difficulty extremes and surplace continue to pass.
- `test_sprint.gd` and `test_scratch_finish.gd`: passed.
- `git diff --check`: passed.

As before, the headless race fixtures print ObjectDB teardown warnings, including in the unchanged scratch finish test. No script/compilation errors or failed assertions occurred in the completed runs. Artwork and bell audio were inert test substitutes; no visual, trainer or Godot 4.7 validation was performed.

To emit the detailed physical wheel-capture report:

```sh
VELODROME_SPRINT_WHEEL_REPORT=/tmp/sprint-wheel-report.json godot --headless --path game --script res://tests/test_sprint_wheel_chase.gd
```

## Position, sight and rearward glances — 23 December 2026

A check against `87bc209` confirmed that a leader could react to an acceleration while the opponent was still behind, without looking. The controller now distinguishes direct forward sight from rearward sight. A wheel ahead and a sufficiently turned rearward glance use the same 40–120 ms response delay. Without rearward sight, unseen speed and acceleration cannot trigger a new reaction or alter ordinary leading power; the passing rider becomes visible at the physical front-wheel position. Responses to an already witnessed attack use the last observed speed while sight is lost.

The leader's glance scheduler runs before attack observation, uses a seeded RNG independent of subsequent tactical draws, and supplies the same pose weight to sight and presentation. A glance lasts 1.3 seconds, with a quarter-second turn at each end and 2.5–4.5 seconds until the next. New glances require the AI to be moving, leading and not committed to its sprint. The pose fades out when those conditions cease to apply. A sight threshold of 0.6 prevents the rider seeing directly behind while barely starting to turn.

`game/contact/look_back_layer.gd` applies an additive neck/head turn to the existing skeleton after cadence animation. It does not change hands, torso, bicycle or crank phase, and requires no new GLB files. The rider visual adds the modifier only while needed and cancels it for finishes, victory poses, shoulder contact and Madison overlays. Automatic presentation is restricted to the Sprint opponent.

Added `test_sprint_awareness.gd`:

- Direct-sight and hidden-attacker cases for 16 seeds at 0.025, 0.05, 0.1 and 0.25 s steps. Wheel sight and looking backwards have identical fast latency. A blind leader acquires neither a pending threat nor acceleration feed-forward before the pass.
- Identical-power comparisons for hidden slow versus accelerating opponents, guarding against an indirect response through ordinary leading power.
- Repeated and reproducible glances over 60 seconds at three timesteps, smooth turning, stopping when following or sprinting, and sight beginning only once the neck/head pose has turned enough.
- Pose tests in both directions and four representative animated/rest rotations. Only neck/head rotate; grips, torso and crank retain their inputs.
- A live `SkeletonModifier3D` test through Godot's normal processing callbacks: no accumulating rotation between frames, and the incoming riding pose is restored after the glance ends.
- Presentation tests confirm that the same tactical weight reaches the opponent visual, never controls the player, and clears at the finish.
- **24 complete physical races**: three venues × three profiles × looking/not-looking at 0.1 s, plus both conditions for each profile at 60 Hz in Velodrome 250. The player starts 4 m behind the leader, accelerates at 1,200 W for three seconds, then sustains 700 W. Physical power, reserve and successful completion are checked throughout.

Measured at 60 Hz (all three sampled profiles):

| Initial view | First reaction after attack | Position when reacting |
| --- | ---: | --- |
| Looking backwards | 0.133 s | Attacker still 3.99 m behind |
| Looking forwards | 2.88–2.92 s | Attacker has just passed; reaction 0.117 s after the pass |

These six races use one fixed tactical seed/day form per profile. They isolate whether the current glance reveals the attack; the schedule and other seeds are checked separately. Results are controlled simulation examples, not human-play guarantees.

Executed with the same Godot **4.8 stable** headless fixture:

- `test_sprint_awareness.gd`: **24 full races, 5,562 checks, zero failures**.
- `test_sprint_tactics.gd`: **2,800 checks, zero failures**.
- `test_sprint_wheel_chase.gd`: **60 full races, 229 checks, zero failures**.
- `test_sprint_simulations.gd`: **114 full races, 732 checks, zero failures** (no report-output assertion in this run).
- `test_sprint.gd`, `test_scratch_finish.gd` and `git diff --check`: passed.

Completed runs had no script or compilation errors. The pre-existing ObjectDB teardown warnings remain in the headless race fixtures. The actual male/female GLB artwork was unavailable through the source connector; pose and animation-pipeline checks used a skeleton fixture matching the production neck/head contract and varied rest/animated rotations. The complete avatars, hair/helmet deformation, camera views and visual appearance of the new glance still need an in-game check. No trainer or Godot 4.7 test was performed.

## Committed pursuit and carrying speed to the finish — 23 December 2026

A report on Velodrome 250 at 80% difficulty showed a time triallist losing most of its time in lap two and recovering time only in lap three after an attack halfway through the opening lap. A second report described an attacker returning to a 350 W rider, then slowing onto the wheel despite an available finishing effort when the player opened the inside at 100 m.

The earlier regression tests were insufficient: rolling fixtures started with an established wheel, 100% difficulty and matched speed, and checked the first short capture. They did not catch the controller reverting to a conservative power cap after eight seconds, reserving most of W', abandoning urgent pursuit above 30 m, or exiting shelter on a clock-based sprint cue. Those artificial limits are removed. A growing gap is pursued using the actual remaining physical capacity, with the shared CP/W'/fatigue model charging the energy. A physically impossible pursuit can exhaust W' and lose; no power, speed or reserve is invented.

A separate finishing decision handles an arriving rider in the final lap: at least 0.6 m/s closing speed, a safe passing corridor, and enough current W' to sustain the current unsheltered speed to the finish with a 15% demand margin and a 2 m height-change allowance. The finishing power target then maintains that speed while respecting the remaining reserve and physical ceiling. It need not first slow down to the preferred wheel gap. Normal collision anticipation still applies.

### New full-race pursuit regressions

`test_sprint_pursuit_commitment.gd` runs **23 full races**:

- Standing starts, no installed wheel or draft, with the default slot-4 time triallist at 60%, 80%, 100% and 120%, three fixed seeds/forms each.
- The player rides 200 W to half of the first lap, accelerates at 750 W for five seconds and then sustains 500 W. Three further 80% cases sustain 750 W until the end of lap two, then ease to 400 W.
- Four controlled pursuit entries start with 5, 15, 35 or 55 m gaps at 80%.
- Gent and Roubaix standing-start cases cover 80% and 100%.

The assertion monitors the whole chase: while the visible gap exceeds 9 m, is still opening or barely closing, and the AI retains more than 10% W', it cannot spend an extended period below 80% of its currently available physical power. The report includes all lap times, gap history, reserve and per-second power/state traces.

The sustained-750 W example is representative of the supplied 700–800 W estimate, not a reconstruction of the user's unavailable power recording. Same-script comparison against `8115574`, first seed/form, Velodrome 250, 80%:

| Measure | Before | After |
| --- | ---: | ---: |
| Largest gap | 56.60 m | 4.63 m |
| AI second lap | 20.95 s | 17.79 s |
| Finish deficit | 3.84 s | 0.09 s |
| Low-power time while urgently losing the wheel with usable reserve | 21.6 s | 0.0 s |

Across the three 80% sustained-750 W examples, the previous gap reached 41.73–56.60 m; it now reaches 2.87–4.63 m. The revised rider may finish with *more* reserve because retaining shelter avoids a prolonged unsheltered chase. Remaining reserve is not itself a failure when the wheel was retained.

### New momentum regressions

`test_sprint_momentum_finish.gd` runs **12 full races** on all three venues, including:

- A returning attacker 10 m behind a 350 W player, travelling at 13.8 versus 11.0 m/s, with the inside opened and 100 or 150 m left for the player.
- The same setup with exhausted W', which cannot promise a high-speed unsheltered finish.
- Standing races with a 350 W attack two laps out and real lane movement when the player reaches 100 m remaining.

A blocked crossing also rejects the finishing decision. With enough reserve, the new decision commits on the first 0.1 s tick, passes after 3.7–5.1 s, and never deliberately coasts before passing. Actual slope effects can still reduce speed: the minimum measured arrival speed was 13.23 m/s. Against `8115574`, the fresh-reserve cases slowed to 11.01–12.09 m/s; some never passed, and the other passes occurred after 6.6–8.8 s. Assertions check physical passing and demanded power, rather than only a controller state name.

### Executed checks

Godot **4.8 stable**, production controller/race geometry/physics, the previously described disposable headless artwork/audio fixture:

- `test_sprint_pursuit_commitment.gd`: **23 races, 47 checks, zero failures**. The identical scenarios produce 16 failed assertions against `8115574`.
- `test_sprint_momentum_finish.gd`: **12 races, 43 checks, zero failures**.
- `test_sprint_tactics.gd`: **3,531 checks, zero failures**, including continuing pursuit past eight seconds, fully exhausting a finite reserve without free power, and recovering only when demand falls below sustainable power.
- `test_sprint_awareness.gd`: **24 races, 5,562 checks, zero failures**.
- `test_sprint_simulations.gd`: **114 races, 732 checks, zero failures**.
- `test_sprint_wheel_chase.gd`: **60 races, 228 checks, zero failures** (no report-output assertion in this run).
- `test_sprint.gd`, `test_scratch_finish.gd` and `git diff --check`: passed.

The completed new and regression runs had no script/compilation errors or failed assertions. Existing ObjectDB teardown warnings persist in the headless fixtures. No trainer or Godot 4.7 validation was performed; these examples do not guarantee capture against an arbitrarily strong human attack. The artwork substitutes do not affect the production physics but do not validate rendered avatars or sounds.

```sh
VELODROME_PURSUIT_REPORT=/tmp/pursuit-report.json godot --headless --path game --script res://tests/test_sprint_pursuit_commitment.gd
godot --headless --path game --script res://tests/test_sprint_momentum_finish.gd
```
