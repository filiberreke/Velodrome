# Sprint

Sprint is a standalone race based on scratch: the player and one selected AI rider start side by side and race exactly three laps. There is no neutralised lap. The first front wheel across the finish after the third lap wins. The distance follows the selected venue: 750 m at Vélodrome, 500 m at Gent, and 1,500 m at Roubaix.

The existing scratch physics, steering, drafting and AI are reused unchanged. The opponent and AI strength can be selected before the start. Sprint-specific AI tactics are deferred.

The Sprint tile is appended to the race gallery. The race has its own results, history, rank records and sync/export identity (`race_mode = 11`, AT Protocol discipline `h2hSprint`). Mode 10 remains reserved for the overall omnium archive; the omnium format is unchanged.

Validation with Godot 4.7.2, after importing the project:

```sh
godot --headless --path game --script res://tests/test_sprint.gd
godot --headless --path game --script res://tests/test_sprint_flow.gd
```
