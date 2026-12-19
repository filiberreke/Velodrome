extends RefCounted
## RSS parsing and stable episode identity, independent of the UI or storage.
const WIELERPRAAT := "https://www.wielerpraat.be/feed?type=podcast"
## Earlier default without "www"; migrated to WIELERPRAAT when a profile loads.
const LEGACY_WIELERPRAAT := "https://wielerpraat.be/feed?type=podcast"
## WielerPraat show feed. With "&since=YYYY-MM-DDTHH:MM:SSZ" it carries the start
## date of a favourite show: older episodes count as listened (see radio_manager).
const SHOW_FEED := "https://www.wielerpraat.be/feed?show="
## Public WielerPraat feed with exactly these episode ids, to resolve playlist entries.
const IDS_FEED := "https://www.wielerpraat.be/feed?ids="
## Every WielerPraat podcast show as OPML. The RSS feed above only carries the latest
## 50 episodes; this list names every show with its image, language and own feed.
const DIRECTORY := "https://www.wielerpraat.be/feed?format=opml"
const MAX_SHOWS := 500
## GUID prefix of every WielerPraat episode; the rest is the episode id.
const WP_GUID := "https://www.wielerpraat.be/artikel/"
const MAX_ITEMS := 200
const MONTHS := ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
# Latin letters whose Unicode NFD form is an ASCII letter plus combining marks,
# so slug() matches WielerPraat's slugs (NFD, drop marks, non-alphanumerics → "-").
const ACCENTS_FROM := "àáâãäåçèéêëìíîïñòóôõöùúûüýÿāăąćĉċčďēĕėęěĝğġģĥĩīĭįĵķĺļľńņňōŏőŕŗřśŝşšţťũūŭůűųŵŷźżžơưǎǐǒǔǖǘǚǜǟǡǧǩǫǭǰǵǹǻȁȃȅȇȉȋȍȏȑȓȕȗșțȟȧȩȫȭȯȱȳḁḃḅḇḉḋḍḏḑḓḕḗḙḛḝḟḡḣḥḧḩḫḭḯḱḳḵḷḹḻḽḿṁṃṅṇṉṋṍṏṑṓṕṗṙṛṝṟṡṣṥṧṩṫṭṯṱṳṵṷṹṻṽṿẁẃẅẇẉẋẍẏẑẓẕẖẗẘẙạảấầẩẫậắằẳẵặẹẻẽếềểễệỉịọỏốồổỗộớờởỡợụủứừửữựỳỵỷỹ"
const ACCENTS_TO := "aaaaaaceeeeiiiinooooouuuuyyaaaccccdeeeeegggghiiiijklllnnnooorrrssssttuuuuuuwyzzzouaiouuuuuaagkoojgnaaaeeiioorruusthaeooooyabbbcdddddeeeeefghhhhhiikkkllllmmmnnnnoooopprrrrsssssttttuuuuuvvwwwwwxxyzzzhtwyaaaaaaaaaaaaeeeeeeeeiioooooooooooouuuuuuuyyyy"

static func web_url(value: String) -> bool:
	var url := value.strip_edges()
	return (url.begins_with("https://") or url.begins_with("http://")) and not url.contains(" ") and url.length() <= 4096

## {"slug", "since"} for a WielerPraat show feed URL (since = Unix time or 0), else {}.
static func show_feed(url: String) -> Dictionary:
	if not url.begins_with(SHOW_FEED): return {}
	var rest := url.trim_prefix(SHOW_FEED)
	var slug := rest.get_slice("&", 0)
	if slug.is_empty(): return {}
	var since := 0
	if rest.contains("&since="):
		var iso := rest.get_slice("&since=", 1).get_slice("&", 0)
		if iso.length() == 20 and iso.ends_with("Z"):
			since = maxi(0, int(Time.get_unix_time_from_datetime_string(iso.trim_suffix("Z"))))
	return {"slug": slug, "since": since}

## Shows from WielerPraat's OPML list, in its order (newest episode first):
## {name, title, feed, link, art, language, latest (Unix time), latest_title, episodes, show_id}.
## "name" matches the episodes' <source>. Only WielerPraat show feeds are kept,
## so opening a show never fetches from another site.
static func parse_directory(bytes: PackedByteArray) -> Array[Dictionary]:
	var parser := XMLParser.new()
	var result: Array[Dictionary] = []
	if parser.open_buffer(bytes) != OK: return result
	var seen := {}
	while parser.read() == OK:
		if parser.get_node_type() != XMLParser.NODE_ELEMENT or parser.get_node_name() != "outline": continue
		var feed := parser.get_named_attribute_value_safe("xmlUrl").strip_edges()
		var name := parser.get_named_attribute_value_safe("text").strip_edges().left(200)
		if name.is_empty() or show_feed(feed).is_empty() or seen.has(name.to_lower()): continue
		seen[name.to_lower()] = true
		var art := parser.get_named_attribute_value_safe("imageUrl").strip_edges()
		var link := parser.get_named_attribute_value_safe("htmlUrl").strip_edges()
		var count := parser.get_named_attribute_value_safe("episodes").strip_edges()
		result.append({"name": name, "title": parser.get_named_attribute_value_safe("title").strip_edges().left(200),
			"feed": feed, "link": link if web_url(link) else "", "art": art if web_url(art) else "",
			"language": parser.get_named_attribute_value_safe("language").strip_edges().to_lower().left(8),
			"latest": published_unix(parser.get_named_attribute_value_safe("latestEpisode")),
			"latest_title": parser.get_named_attribute_value_safe("latestEpisodeTitle").strip_edges().left(500),
			"episodes": maxi(0, int(count)) if count.is_valid_int() else 0,
			"show_id": parser.get_named_attribute_value_safe("showId").strip_edges().left(64)})
		if result.size() >= MAX_SHOWS: break
	return result

## WielerPraat's show slug: lower case, accents removed, other characters → "-".
static func slug(name: String) -> String:
	var out := ""
	var dash := false
	for ch in name.to_lower():
		var code := ch.unicode_at(0)
		if code >= 0x300 and code <= 0x36F: continue
		var i := ACCENTS_FROM.find(ch)
		var c: String = ACCENTS_TO[i] if i >= 0 else ch
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
			dash = false
		elif not dash and not out.is_empty():
			out += "-"
			dash = true
	return out.trim_suffix("-")

## RSS pubDate ("Wed, 16 Dec 2026 05:00:00 +0000") as Unix time, 0 if unreadable.
static func published_unix(text: String) -> int:
	var parts := text.strip_edges().replace(",", " ").split(" ", false)
	var start := 0 if parts.size() > 0 and parts[0].is_valid_int() else 1
	if parts.size() < start + 4: return 0
	var month := MONTHS.find(parts[start + 1].left(3).to_lower()) + 1
	var hms := parts[start + 3].split(":")
	if month <= 0 or not parts[start].is_valid_int() or not parts[start + 2].is_valid_int() or hms.size() < 2: return 0
	var stamp := int(Time.get_unix_time_from_datetime_dict({"year": int(parts[start + 2]), "month": month, "day": int(parts[start]),
		"hour": int(hms[0]), "minute": int(hms[1]), "second": int(hms[2]) if hms.size() > 2 else 0}))
	var zone := parts[start + 4] if parts.size() > start + 4 else "+0000"
	if zone.length() == 5 and (zone[0] == "+" or zone[0] == "-") and zone.substr(1).is_valid_int():
		var minutes := int(zone.substr(1, 2)) * 60 + int(zone.substr(3, 2))
		stamp -= minutes * 60 * (1 if zone[0] == "+" else -1)
	return stamp

static func duration(value: String) -> int:
	var parts := value.strip_edges().split(":")
	if parts.size() > 3: return 0
	var seconds := 0
	for part in parts:
		if not part.is_valid_int() or int(part) < 0: return 0
		seconds = seconds * 60 + int(part)
	return seconds

static func parse(bytes: PackedByteArray, feed_url: String) -> Array[Dictionary]:
	var parser := XMLParser.new()
	var result: Array[Dictionary] = []
	if parser.open_buffer(bytes) != OK: return result
	var stack: Array[String] = []
	var item: Dictionary = {}
	var seen := {}
	var channel_title := ""
	while parser.read() == OK:
		match parser.get_node_type():
			XMLParser.NODE_ELEMENT:
				var name := parser.get_node_name()
				if name == "item": item = {"feed": feed_url}
				if not item.is_empty() and stack.size() > 0 and stack.back() == "item":
					if name == "enclosure":
						var url := parser.get_named_attribute_value_safe("url")
						var mime := parser.get_named_attribute_value_safe("type").to_lower()
						if web_url(url) and (mime in ["audio/mpeg", "audio/mp3"] or (mime.is_empty() and url.get_slice("?", 0).to_lower().ends_with(".mp3"))):
							item["url"] = url
							item["bytes"] = maxi(0, int(parser.get_named_attribute_value_safe("length")))
					elif name == "itunes:image":
						item["art"] = parser.get_named_attribute_value_safe("href")
					elif name == "source":
						item["source_url"] = parser.get_named_attribute_value_safe("url")
				if not parser.is_empty(): stack.append(name)
			XMLParser.NODE_TEXT, XMLParser.NODE_CDATA:
				if stack.size() < 2: continue
				var name: String = stack.back()
				var parent: String = stack[stack.size() - 2]
				var value := parser.get_node_name() if parser.get_node_type() == XMLParser.NODE_CDATA else parser.get_node_data()
				if parent == "channel" and name == "title": channel_title += value
				if parent != "item" or item.is_empty(): continue
				if name in ["title", "guid", "source", "pubDate", "itunes:duration", "dc:language", "language"]:
					item[name] = str(item.get(name, "")) + value
			XMLParser.NODE_ELEMENT_END:
				if stack.is_empty(): continue
				var name := parser.get_node_name()
				if name == "item":
					if item.has("url"):
						var guid := str(item.get("guid", "")).strip_edges()
						# WielerPraat GUIDs are shared by its show feeds. Other publishers
						# may use non-global GUIDs, so scope these by the original RSS URL.
						var source := str(item.get("source_url", feed_url))
						if source.is_empty(): source = feed_url
						var scoped := guid if web_url(guid) else source + "\n" + (guid if not guid.is_empty() else str(item.url))
						var id := scoped.sha256_text()
						if not seen.has(id):
							seen[id] = true
							item["id"] = id
							item["title"] = str(item.get("title", "")).strip_edges().left(500)
							item["show"] = str(item.get("source", channel_title)).strip_edges().left(200)
							item["duration"] = duration(str(item.get("itunes:duration", "")))
							item["language"] = str(item.get("dc:language", item.get("language", ""))).strip_edges().to_lower()
							result.append(item)
							if result.size() >= MAX_ITEMS: break
					item = {}
				stack.pop_back()
	return result
