extends RefCounted
## RSS parsing and stable episode identity, independent of the UI or storage.
const WIELERPRAAT := "https://wielerpraat.be/feed?type=podcast"
const MAX_ITEMS := 200

static func web_url(value: String) -> bool:
	var url := value.strip_edges()
	return (url.begins_with("https://") or url.begins_with("http://")) and not url.contains(" ") and url.length() <= 4096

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
