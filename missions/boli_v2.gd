class_name BoliEngine
extends RefCounted
## Boli auction mini-game v2 engine (M21 / M43 / P0):
## Escalates through Indian number words up to "Billion Trillion Ghop Ghop Dollar",
## tracks room hype + bidder nerve, and resolves player bluffs against rival
## AI bidder personalities (Fox Seth, Kala Don, Bhainsa Don).

const SCALES: Array[String] = [
	"Lakh",
	"Crore",
	"Arab",
	"Kharab",
	"Neel",
	"Padma",
	"Shankh",
	"Billion Trillion Ghop Ghop Dollar",
]

const PERSONALITIES: Dictionary = {
	"fox_seth": {
		"style": "posh_shark",
		"label": "Posh Shark",
		"bluff_detect": 0.65,
		"raise_step": 2,
		"rattled_line": "Wait — kahan se laaye itna balance, darling?!",
		"call_line": "Nice try, darling. Cheque dikhao ya seat chhodo.",
	},
	"kala_don": {
		"style": "ice_cold",
		"label": "Ice Cold",
		"bluff_detect": 0.80,
		"raise_step": 1,
		"rattled_line": "...Interesting. Dekhte hain kab tak tikta hai.",
		"call_line": "Bakwaas band. Asli daam bolo.",
	},
	"bhainsa": {
		"style": "bull_rusher",
		"label": "Bull Rusher",
		"bluff_detect": 0.42,
		"raise_step": 1,
		"rattled_line": "Areh! Itna bada number kahan se nikaala?!",
		"call_line": "Seengh mat dikha! Jeb khaali hai teri.",
	},
	"boli_master": {
		"style": "host",
		"label": "Auctioneer",
		"bluff_detect": 0.50,
		"raise_step": 1,
		"rattled_line": "Calculator laao bhai! Scale toot gaya!",
		"call_line": "Hammer ready hai — final call!",
	},
}

static func new_state(cfg: Dictionary) -> Dictionary:
	var bidders: Dictionary = {}
	var raw_bidders: Variant = cfg.get("bidders", ["fox_seth", "kala_don"])
	if typeof(raw_bidders) == TYPE_ARRAY:
		for bid_v: Variant in (raw_bidders as Array):
			var bid: String = str(bid_v)
			bidders[bid] = 100
	return {
		"lot_title": str(cfg.get("lot_title", "Sone Ki Boli — Special Lot")),
		"scale_idx": clampi(int(cfg.get("start_scale", 0)), 0, SCALES.size() - 1),
		"hype": 35,
		"bluffs_tried": 0,
		"bluffs_caught": 0,
		"bidders_nerve": bidders,
		"outcome": str(cfg.get("outcome", "win")),
		"status_note": str(cfg.get("starting_bid", "Boli shuru!")),
	}

static func scale_text(idx: int) -> String:
	return SCALES[clampi(idx, 0, SCALES.size() - 1)]

static func bidder_label(rival_id: String) -> String:
	var prof: Dictionary = PERSONALITIES.get(rival_id, {})
	var tag: String = str(prof.get("label", ""))
	return tag if tag != "" else "Bidder"

static func infer_scale_from_text(line: String, floor_idx: int = 0) -> int:
	var low: String = line.to_lower()
	var hit := -1
	if low.contains("ghop ghop") or low.contains("billion trillion"):
		hit = 7
	elif low.contains("shankh"):
		hit = 6
	elif low.contains("padma"):
		hit = 5
	elif low.contains("neel"):
		hit = 4
	elif low.contains("kharab"):
		hit = 3
	elif low.contains("arab"):
		hit = 2
	elif low.contains("crore"):
		hit = 1
	elif low.contains("lakh"):
		hit = 0
	return clampi(maxi(floor_idx, hit), 0, SCALES.size() - 1)

static func advance_on_rival_line(state: Dictionary, rival_id: String, rival_line: String) -> Dictionary:
	var cur_scale: int = int(state.get("scale_idx", 0))
	var next_scale: int = infer_scale_from_text(rival_line, cur_scale)
	state["scale_idx"] = next_scale
	state["active_rival"] = rival_id
	var nerve_map: Dictionary = state.get("bidders_nerve", {})
	if not nerve_map.has(rival_id):
		nerve_map[rival_id] = 100
		state["bidders_nerve"] = nerve_map
	return state

static func resolve_bid(state: Dictionary, round_d: Dictionary, choice_idx: int) -> Dictionary:
	var opts: Array = round_d.get("options", [])
	var opt_str: String = str(opts[choice_idx]) if choice_idx >= 0 and choice_idx < opts.size() else ""
	var rival_id: String = str(round_d.get("rival", "kala_don"))
	var prof: Dictionary = PERSONALITIES.get(rival_id, PERSONALITIES["kala_don"])

	var bluff_indices: Array = round_d.get("bluff_indices", [])
	var is_bluff: bool = opt_str.contains("[BLUFF]")
	if not is_bluff:
		for bi: Variant in bluff_indices:
			if int(bi) == choice_idx:
				is_bluff = true
				break

	var cur_scale: int = int(state.get("scale_idx", 0))
	var next_scale: int = infer_scale_from_text(opt_str, cur_scale)
	var hype: int = int(state.get("hype", 35))
	var nerve_map: Dictionary = state.get("bidders_nerve", {})
	var rival_nerve: int = int(nerve_map.get(rival_id, 100))

	var bluff_outcome := ""
	var rival_mood := "smug"
	var status_note := ""
	if is_bluff:
		state["bluffs_tried"] = int(state.get("bluffs_tried", 0)) + 1
		var detect: float = float(prof.get("bluff_detect", 0.65))
		var threshold: int = int(round(detect * 100.0)) - 18 + int(state.get("bluffs_caught", 0)) * 12
		if hype >= threshold:
			bluff_outcome = "landed"
			hype = mini(100, hype + 22)
			rival_nerve = maxi(0, rival_nerve - 25)
			rival_mood = "surprised"
			status_note = "🔥 BLUFF LANDED! %s hil gaya!" % Registry.char_name(rival_id)
		else:
			bluff_outcome = "called"
			state["bluffs_caught"] = int(state.get("bluffs_caught", 0)) + 1
			hype = maxi(10, hype - 14)
			rival_mood = "smug"
			status_note = "⚠️ BLUFF CALLED! %s ne pakad liya!" % Registry.char_name(rival_id)
	else:
		hype = mini(100, hype + 12)
		rival_nerve = maxi(0, rival_nerve - 12)
		rival_mood = "angry" if hype >= 70 else "calm"
		status_note = "✓ Solid Boli — %s" % scale_text(next_scale)

	state["scale_idx"] = next_scale
	state["hype"] = hype
	nerve_map[rival_id] = rival_nerve
	state["bidders_nerve"] = nerve_map
	state["status_note"] = status_note

	return {
		"is_bluff": is_bluff,
		"bluff_outcome": bluff_outcome,
		"scale_idx": next_scale,
		"scale_name": scale_text(next_scale),
		"hype": hype,
		"rival_nerve": rival_nerve,
		"rival_mood": rival_mood,
		"status_note": status_note,
	}
