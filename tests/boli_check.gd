extends Node
## Headless check for Boli v2 engine (Indian scale ladder, rival personalities,
## bluff resolution, M21 & M43 preset coverage). Run:
##   godot --headless --path . res://tests/boli_check.tscn

func _fail(msg: String) -> void:
	printerr("BOLI FAIL ", msg)
	get_tree().quit(1)

func _ready() -> void:
	# 1. Verify full 8-rung Indian number word ladder up to Ghop Ghop
	if BoliEngine.SCALES.size() != 8:
		_fail("expected 8 Indian scale rungs")
		return
	if BoliEngine.scale_text(6) != "Shankh" or not BoliEngine.scale_text(7).contains("Ghop Ghop"):
		_fail("scale ladder end mismatch")
		return

	# 2. Check rival personalities
	for rid: String in ["fox_seth", "kala_don", "bhainsa"]:
		if not BoliEngine.PERSONALITIES.has(rid):
			_fail("missing bidder personality: " + rid)
			return

	# 3. Validate M21 (5 rounds, intentional loss outcome)
	var m21: Dictionary = Registry.mission("M21")
	var boli_step: Dictionary = {}
	for st: Dictionary in m21.get("steps", []):
		if str(st.get("type", "")) == "boli":
			boli_step = st
			break
	if boli_step.is_empty():
		_fail("M21 missing boli step")
		return
	var m21_rounds: Array = boli_step.get("rounds", [])
	if m21_rounds.size() < 5 or str(boli_step.get("outcome", "")) != "loss":
		_fail("M21 must have >= 5 rounds and outcome=loss")
		return

	# 4. Run M43 preset through all 6 rounds & verify scale reaches Shankh -> Ghop Ghop
	var doc: Dictionary = Registry._read_json("res://data/boli_presets.json")
	var m43: Dictionary = doc.get("presets", {}).get("m43_fox_transport", {})
	var rounds: Array = m43.get("rounds", [])
	if rounds.size() < 6:
		_fail("M43 preset needs >= 6 rounds")
		return
	var state: Dictionary = BoliEngine.new_state(m43)
	for ri in rounds.size():
		var rd: Dictionary = rounds[ri] as Dictionary
		state = BoliEngine.advance_on_rival_line(state, str(rd.get("rival", "fox_seth")), str(rd.get("rival_line", "")))
		var pick: int = 2 if (ri % 2 == 1) else 1
		var res: Dictionary = BoliEngine.resolve_bid(state, rd, pick)
		if ri == 1 and not bool(res.get("is_bluff", false)):
			_fail("M43 round 1 bluff did not register")
			return
	if int(state.get("scale_idx", 0)) != 7:
		_fail("M43 did not reach scale_idx 7 (Ghop Ghop); got " + str(state.get("scale_idx", -1)))
		return

	print("BOLI ok")
	get_tree().quit(0)
