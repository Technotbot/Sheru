extends Node
## Checks every radio station: songs and DJ clips load, the shared clock walks
## through all segments, and place music tracks exist.

func _ready() -> void:
	var errors := 0
	var segs_total := 0
	for i in Music.stations.size():
		var st: Dictionary = Music.stations[i]
		Music.station = i
		for s: String in st.get("songs", []):
			if Music.track(s) == null:
				push_error("missing song " + s); errors += 1
		for c: String in st.get("clips", []):
			var parts := c.split(":")
			if parts.size() != 2 or not parts[0].begins_with("after_"):
				push_error("bad clip entry " + c); errors += 1
				continue
			if not (parts[0].trim_prefix("after_") in st.get("songs", [])):
				push_error("clip after unknown song " + c); errors += 1
			if Music.track(parts[1]) == null:
				push_error("missing clip " + parts[1]); errors += 1
			segs_total += 1
		var np: Array = Music._now_playing(st)
		if str(np[0]) == "" or float(np[2]) <= 0.0:
			push_error("clock broken on " + str(st.get("id"))); errors += 1
	for nm: String in ["sheru_theme", "sheru_entrance", "sheru_slowmo", "boss_win", "shop_sitar", "shop_lofi", "mall_pop", "auction_hall", "chase", "fight"]:
		if Music.track(nm) == null:
			push_error("missing score " + nm); errors += 1
	print("RADIO stations=%d clips=%d errors=%d" % [Music.stations.size(), segs_total, errors])
	get_tree().quit(1 if errors > 0 else 0)
