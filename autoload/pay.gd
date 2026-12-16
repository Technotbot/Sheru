extends Node
## PaisaPay (fictional) in-game cash & QR scan payment helper (v0.8).
## Uses virtual in-game rupees via Economy only — never connects to any real
## payment network or bank.

signal payment_done(mode: String, merchant: String, amount: int, ok: bool)

var receipts: Array = []
var tx_seq: int = 0

func reset() -> void:
	receipts.clear()
	tx_seq = 0

func balance() -> int:
	return Economy.wallet

func pay_cash(amount: int, merchant: String, reason: String) -> bool:
	var tag: String = "%s (Cash · %s)" % [reason, merchant] if merchant != "" else reason
	var ok: bool = Economy.spend(amount, tag)
	_record("cash", merchant, amount, reason, ok)
	if ok:
		Audio.play("cash", null, -4.0)
	payment_done.emit("cash", merchant, amount, ok)
	return ok

func pay_scan(amount: int, merchant: String, reason: String) -> bool:
	var tag: String = "%s (PaisaPay · %s)" % [reason, merchant] if merchant != "" else (reason + " (PaisaPay)")
	var ok: bool = Economy.spend(amount, tag)
	_record("scan", merchant, amount, reason, ok)
	if ok:
		Audio.play("bid_ding", null, -3.0, 1.05)
		Events.toast.emit("✓ PaisaPay Scan successful! -₹%d" % amount)
	payment_done.emit("scan", merchant, amount, ok)
	return ok

func _record(mode: String, merchant: String, amount: int, reason: String, ok: bool) -> void:
	tx_seq += 1
	receipts.push_front({
		"id": "PP-%04d" % tx_seq,
		"mode": mode,
		"merchant": merchant,
		"amount": amount,
		"reason": reason,
		"ok": ok,
		"day": Clock.day,
		"clock": Clock.clock_text(),
	})
	if receipts.size() > 40:
		receipts.pop_back()

func open_qr_modal(merchant: String, item_label: String, amount: int, on_confirm: Callable, on_cancel: Callable = Callable()) -> void:
	var w: Node = Missions.world
	if w == null or w.get("hud") == null:
		return
	var hud: Node = w.get("hud") as Node
	var cl := CanvasLayer.new()
	cl.name = "PaisaPayQR"
	cl.layer = 65
	cl.process_mode = Node.PROCESS_MODE_ALWAYS
	hud.add_child(cl)

	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.0, 0.72)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	cl.add_child(bg)

	var card := PanelContainer.new()
	card.theme = UIKit.theme()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.14, 0.13, 0.98)
	sb.border_color = Color(0.18, 0.78, 0.58)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	card.add_theme_stylebox_override("panel", sb)
	UIKit.place(card, Control.PRESET_CENTER, Vector2(-210, -240), Vector2(420, 480))
	cl.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var hdr := UIKit.label("PAISAPAY QR SCAN", 22, Color(0.38, 0.95, 0.72), 0)
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hdr)

	var merch := UIKit.label("%s\n%s · ₹%d" % [merchant, item_label, amount], 17, UIKit.CREAM, 0)
	merch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	merch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(merch)

	vb.add_child(build_qr_widget(merchant + ":" + str(amount), 154))

	var bal := UIKit.label("Wallet Balance: ₹%d" % Economy.wallet, 15, UIKit.GOLD, 0)
	bal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(bal)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)

	var pay_b := UIKit.button("✓ Scan & Pay ₹%d" % amount, func():
		cl.queue_free()
		on_confirm.call())
	pay_b.custom_minimum_size = Vector2(200, 52)
	pay_b.focus_mode = Control.FOCUS_NONE
	row.add_child(pay_b)

	var cancel_b := UIKit.button("✕ Cancel", func():
		cl.queue_free()
		if on_cancel.is_valid():
			on_cancel.call())
	cancel_b.custom_minimum_size = Vector2(130, 52)
	cancel_b.focus_mode = Control.FOCUS_NONE
	row.add_child(cancel_b)

static func build_qr_widget(seed_text: String, px_size: float = 140.0) -> CenterContainer:
	var wrap := CenterContainer.new()
	var frame := PanelContainer.new()
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color.WHITE
	fsb.set_corner_radius_all(8)
	fsb.content_margin_left = 10
	fsb.content_margin_right = 10
	fsb.content_margin_top = 10
	fsb.content_margin_bottom = 10
	frame.add_theme_stylebox_override("panel", fsb)
	wrap.add_child(frame)

	var grid := GridContainer.new()
	grid.columns = 9
	grid.add_theme_constant_override("h_separation", 0)
	grid.add_theme_constant_override("v_separation", 0)
	frame.add_child(grid)

	var cell: float = floorf((px_size - 20.0) / 9.0)
	var h: int = int(abs(seed_text.hash()))
	for r in 9:
		for c in 9:
			var corner_tl: bool = r < 3 and c < 3
			var corner_tr: bool = r < 3 and c >= 6
			var corner_bl: bool = r >= 6 and c < 3
			var on := false
			if corner_tl or corner_tr or corner_bl:
				var lr: int = r if r < 3 else r - 6
				var lc: int = c if c < 3 else c - 6
				on = lr == 0 or lr == 2 or lc == 0 or lc == 2 or (lr == 1 and lc == 1)
			else:
				on = ((h + r * 31 + c * 17) % 3) != 0
			var sq := ColorRect.new()
			sq.custom_minimum_size = Vector2(cell, cell)
			sq.color = Color(0.06, 0.08, 0.1) if on else Color.WHITE
			grid.add_child(sq)
	return wrap
