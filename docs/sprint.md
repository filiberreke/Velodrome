# Sprint

Sprint is a standalone race based on scratch: the player and one selected AI rider start side by side and race exactly three laps. There is no neutralised lap. The first front wheel across the finish after the third lap wins. The distance follows the selected venue: 750 m at Vélodrome, 500 m at Gent, and 1,500 m at Roubaix.

The existing scratch physics, drafting, peak-power limits and CP/W' fatigue model are reused. Sprint has its own tactical controller (`game/sprint_ai.gd`); other disciplines keep their existing AI. The opponent and AI strength can be selected before the start.

## Sprint tactics

- Actual peak power relative to sustainable power, and the effort duration supported by W', determine the preference for short versus long efforts. A custom rider's physiology takes precedence over its profile label.
- Explosive riders usually seek the player's wheel and a short finish. Riders with more endurance usually accept or take the lead, build pressure and launch a longer effort. Mixed capacities produce an intermediate plan.
- Each race samples its launch window, willingness to lead, patience and response characteristic. With direct sight of an attack (a wheel ahead or a rearward glance), the reaction delay is 40–120 ms, plus simulation sampling. A leader looking forwards cannot detect an attack behind until the opponent draws level and passes. Unseen acceleration does not feed into the leader's target power. An already observed attack can still be followed from the last seen speed. The existing ±2.5% day form affects physical capacity.
- Before committing to its own sprint, a leading AI rider glances over its shoulder regularly. Glances last 1.3 seconds including smooth 0.25-second turns, with 2.5–4.5 seconds between glances. The same pose weight controls the visible neck/head turn and rearward sight. Only the opponent is animated automatically; player control remains unchanged. The schedule is reproducible with the tactical seed and stops when the AI follows, finishes or starts its sprint.
- A player acceleration gives defending the wheel priority over the opponent's own attack or passing line. An unresolved chase can use all physically available reserve; it no longer drops to conservative pace after eight seconds, protects a separate final-sprint reserve, or stops chasing at a 30 m gap. Feedback eases power as the gap closes, and actual peak power, fatigue and W' remain authoritative. During a sustained escape the AI keeps shelter instead of leaving it just because its planned sprint window has arrived.
- In the final lap, a rider arriving with a speed advantage can turn the chase directly into its finishing effort. It checks for a safe passing corridor and enough reserve for the unsheltered run-in, including a slope margin. If feasible it preserves the arrival speed rather than braking to settle on the wheel. An exhausted rider or an unsafe crossing cannot trigger this commitment.
- Endurance riders plan a sustained attack around the first of the three laps, instead of relying on their low peak power in the final lap. Mixed riders attack later. The progress target varies with real power characteristics and the race seed, so it scales with the venue length. The existing time-based finish window remains a fallback (roughly 8–14 seconds for pure sprinters).
- Any profile, including a pure sprinter, can commit earlier when a clear lead remains unclosed for two seconds after the opening 20% of the race (in the opening phase below 29 km/h only from 20 m), with at least 30% of W' remaining. A transient gap, a closing opponent or depleted reserve does not trigger this opportunity. Power is budgeted over the remaining distance, rather than holding peak watts for an entire long attack.
- Before a planned attack the opponent may move higher on a banked approach, then dive towards a safe lower corridor when launching. It can advance a nearby launch into a bend, but does not postpone an attack to find one. The existing venue geometry and gravity determine the speed benefit; tactics add no speed multiplier. The full crossing is checked again on every decision, including traffic approaching from behind. Flat approaches do not prompt an uphill setup.
- With a trainer the duel starts at the player's first real pedal stroke after GO (20 W). Until then the clock and the opponent stand still, so nobody has to gamble on a false start. Duels between virtual riders and the keyboard start immediately.
- The opening is quiet: the opponent rolls away with the player, up to 18 km/h and at most 90% of CP, and a leader keeps about 16 km/h instead of riding off. In the first of the last 750 m, calmly returning to the wheel or passing is not an attack. An acceleration worth more than 250 W above steady riding, a clearly higher speed, or anything above 32 km/h is.
- Later tactical near-stops below 3 km/h, while within 6 m of each other, may last at most ten seconds. At the limit the AI takes initiative, including when it was waiting behind a stationary player. Brief pedalling or creeping cannot reset the timer: rearming requires both riders to sustain more than 2 m/s for three seconds and advance at least 5 m.
- Two fixed line rules for virtual riders: a rider sprinting from the front takes the inside, and a rider in second place passes round the outside unless the leader leaves at least one and a half rider widths (1.28 m) free underneath. A rider already above the leader stays outside. When the leader rides against the top boarding, with no room above, the pass goes underneath. The crossing path is checked against nearby traffic. All acceleration and passing use ordinary power and lane motion; tactics do not change positions, speed or reserves directly.
- Race Again retains the opponent, day form and tactical seed. A newly configured race samples a new plan.

See [sprint-tactics-validation.md](sprint-tactics-validation.md) for the executed simulation matrix and measured behaviour.

The Sprint tile is appended to the race gallery. The race has its own results, history, rank records and sync/export identity (`race_mode = 11`, AT Protocol discipline `h2hSprint`). Mode 10 remains reserved for the overall omnium archive; the omnium format is unchanged.

Validation with Godot 4.7.2, after importing the project:

```sh
godot --headless --path game --script res://tests/test_sprint.gd
godot --headless --path game --script res://tests/test_sprint_flow.gd
godot --headless --path game --script res://tests/test_sprint_tactics.gd
godot --headless --path game --script res://tests/test_sprint_simulations.gd
```
