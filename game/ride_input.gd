extends RefCounted
## The input mode is independent of whether trainer watts came from hardware or a simulator.

static func mode(entry: Dictionary) -> String:
	if entry.get("demo", false): return "keyboard"
	var saved := str(entry.get("control_mode", ""))
	if saved in ["trainer", "keyboard", "mixed"]: return saved
	match str(entry.get("power_source", "")):
		"physical": return "trainer"
		"manual": return "trainer" if entry.get("trainer_virtual", false) else "keyboard"
		"mixed": return "mixed"
	return "unknown"

static func trainer(entry: Dictionary) -> bool:
	return not entry.get("synced_test_activity", false) and mode(entry) == "trainer"
