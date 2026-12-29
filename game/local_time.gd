extends RefCounted
## The sync service reports moments in UTC; the player reads them in local time.

## "2026-12-20T10:30:40Z" becomes "2026-12-20 11:30". Anything unreadable stays as it is.
static func moment(iso: String) -> String:
	var stamp := int(Time.get_unix_time_from_datetime_string(iso.get_slice(".", 0).trim_suffix("Z")))
	if stamp <= 0: return iso
	return Time.get_datetime_string_from_unix_time(stamp + int(Time.get_time_zone_from_system().bias) * 60, true).left(16)
