# Sprint

Sprint is a standalone race based on scratch: the player and one selected AI rider start side by side and race exactly three laps. There is no neutralised lap. The first front wheel across the finish after the third lap wins. The distance follows the selected venue: 750 m at Vélodrome, 500 m at Gent, and 1,500 m at Roubaix.

The existing scratch physics, drafting, peak-power limits and CP/W' fatigue model are reused. Sprint has its own tactical controller (`game/sprint_ai.gd`); other disciplines keep their existing AI. The opponent and AI strength can be selected before the start.

## Sprint tactics

- Actual peak power relative to sustainable power, and the effort duration supported by W', determine the preference for short versus long efforts. A custom rider's physiology takes precedence over its profile label.
- Explosive riders usually seek the player's wheel and a short finish. Riders with more endurance usually accept or take the lead, build pressure and launch a longer effort. Mixed capacities produce an intermediate plan.
- Each race samples its launch window, willingness to lead, patience and reaction delay (0.25–0.80 seconds). The existing ±2.5% day form affects physical capacity. Plans remain stable during a race; visible player attacks can trigger a chase or an earlier sprint.
- The launch uses estimated time remaining, rather than one fixed distance across all venues. The initial parameter targets are roughly 8–14 seconds for pure sprinters and 20–35 seconds for endurance riders; actual efforts can be longer after responding to an attack.
- Riders leave the standing start normally. Later tactical near-stops below 3 km/h, while within 6 m of each other, may last at most ten seconds. At the limit the AI takes initiative, including when it was waiting behind a stationary player. Brief pedalling or creeping cannot reset the timer: rearming requires both riders to sustain more than 2 m/s for three seconds and advance at least 5 m.
- The AI chooses a passing corridor and checks the crossing path against nearby traffic. All acceleration and passing use ordinary power and lane motion; tactics do not change positions, speed or reserves directly.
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
