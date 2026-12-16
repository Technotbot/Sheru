class_name PayApp
extends Control
## PaisaPay (fictional) bank, wallet & QR scan app (v0.8): shows cash balance,
## savings account, deposit/withdraw controls, simulated QR scan payment, and
## transaction ledger from Economy.

var _phone: Node
var _bal_lbl: Label
var _list_box: VBoxContainer
var _qr_box: PanelContainer
var _scan_status: Label

func open(phone: Node) -> void:
	_phone = phone
	_build()
	_refresh()
	Events.cash_changed.connect(_on_cash_changed)

func close() -> void:
	if Events.cash_changed.is_connected(_on_cash_changed):
		Events.cash_changed.disconnect(_on_cash_changed)

func _on_cash_changed(_w: int, _d: int, _r: String) -> void:
	_refresh()

func _build() -> void:
	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 8)
	add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	pad.add_child(v)

	# Balance card
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.24, 0.20, 0.96)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", sb)
	v.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 3)
	card.add_child(cv)
	cv.add_child(UIKit.label("💳 PAISAPAY · @sheru.pp", 16, Color(0.45, 0.96, 0.74), 0))
	_bal_lbl = UIKit.label("₹47", 24, UIKit.CREAM, 0)
	cv.add_child(_bal_lbl)

	# Actions: Deposit / Withdraw / QR Scanner toggle
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	v.add_child(act_row)

	var dep := UIKit.button("+Bank ₹100", func():
		if not Economy.deposit(100):
			Events.toast.emit("Cash kam hai (₹100 chahiye)")
		else:
			Audio.play("coin", null, -5.0)
		_refresh())
	dep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dep.custom_minimum_size = Vector2(96, 40)
	dep.focus_mode = Control.FOCUS_NONE
	dep.add_theme_font_size_override("font_size", 13)
	act_row.add_child(dep)

	var wdr := UIKit.button("-Cash ₹100", func():
		if not Economy.withdraw(100):
			Events.toast.emit("Savings mein ₹100 nahi hai")
		else:
			Audio.play("cash", null, -5.0)
		_refresh())
	wdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wdr.custom_minimum_size = Vector2(96, 40)
	wdr.focus_mode = Control.FOCUS_NONE
	wdr.add_theme_font_size_override("font_size", 13)
	act_row.add_child(wdr)

	var qr_btn := UIKit.button("📷 QR Scan", func():
		if _qr_box:
			_qr_box.visible = not _qr_box.visible)
	qr_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qr_btn.custom_minimum_size = Vector2(96, 40)
	qr_btn.focus_mode = Control.FOCUS_NONE
	qr_btn.add_theme_font_size_override("font_size", 13)
	act_row.add_child(qr_btn)

	# Collapsible QR scanner / quick pay card
	_qr_box = PanelContainer.new()
	var qsb := StyleBoxFlat.new()
	qsb.bg_color = Color(0.11, 0.14, 0.16, 0.96)
	qsb.set_corner_radius_all(10)
	qsb.content_margin_left = 10
	qsb.content_margin_right = 10
	qsb.content_margin_top = 8
	qsb.content_margin_bottom = 8
	_qr_box.add_theme_stylebox_override("panel", qsb)
	_qr_box.visible = false
	v.add_child(_qr_box)

	var qv := VBoxContainer.new()
	qv.add_theme_constant_override("separation", 6)
	_qr_box.add_child(qv)
	var qt := UIKit.label("QUICK QR SCAN (TAP TO PAY)", 13, UIKit.GOLD, 0)
	qt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	qv.add_child(qt)
	qv.add_child(Pay.build_qr_widget("paisapay_stall_demo", 112))
	_scan_status = UIKit.label("Dukaan counter pe E dabake bhi Scan kar sakte ho.", 12, Color(0.75, 0.82, 0.8), 0)
	_scan_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_scan_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	qv.add_child(_scan_status)

	var pay_chai := UIKit.button("☕ Scan Chai ₹15 (Asha Tai Stall)", func():
		var ok: bool = Pay.pay_scan(15, "Asha Tai Chai", "qr_chai")
		_scan_status.text = "✓ Paid ₹15 via PaisaPay!" if ok else "✕ Paise kam hain!"
		_refresh())
	pay_chai.custom_minimum_size = Vector2(300, 38)
	pay_chai.focus_mode = Control.FOCUS_NONE
	pay_chai.add_theme_font_size_override("font_size", 13)
	qv.add_child(pay_chai)

	v.add_child(UIKit.label("PASSBOOK / TRANSACTIONS", 13, UIKit.GOLD, 0))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 6)
	sc.add_child(_list_box)

func _refresh() -> void:
	if _bal_lbl:
		_bal_lbl.text = "Cash: ₹%d  ·  Bank: ₹%d\nNet Worth: ₹%d" % [Economy.wallet, Economy.savings, Economy.total_worth()]
	if _list_box == null:
		return
	for c in _list_box.get_children():
		c.queue_free()
	var txs: Array = Economy.recent_transactions(30)
	if txs.is_empty():
		var empty := UIKit.label("Abhi koi transaction nahi. Dukaan ya mission se hisaab yahan aayega.", 14, Color(0.7, 0.74, 0.78), 0)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list_box.add_child(empty)
		return
	for tx_v: Variant in txs:
		if typeof(tx_v) != TYPE_DICTIONARY:
			continue
		var tx: Dictionary = tx_v as Dictionary
		var amt: int = int(tx.get("amount", 0))
		var reason: String = str(tx.get("reason", "hisaab"))
		var clk_s: String = str(tx.get("clock", ""))
		var day_n: int = int(tx.get("day", 1))
		var when_s: String = ("Day %d %s" % [day_n, clk_s]) if clk_s != "" else ("%.0fs" % float(tx.get("t", 0.0)))

		var row_p := PanelContainer.new()
		var rsb := StyleBoxFlat.new()
		rsb.bg_color = Color(0.11, 0.13, 0.16, 0.94)
		rsb.set_corner_radius_all(8)
		rsb.content_margin_left = 10
		rsb.content_margin_right = 10
		rsb.content_margin_top = 6
		rsb.content_margin_bottom = 6
		row_p.add_theme_stylebox_override("panel", rsb)
		_list_box.add_child(row_p)

		var h := HBoxContainer.new()
		row_p.add_child(h)
		var left := UIKit.label("%s\n%s" % [reason, when_s], 13, UIKit.CREAM, 0)
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.add_child(left)
		var sign_s: String = ("+₹%d" % amt) if amt >= 0 else ("-₹%d" % (-amt))
		var col := Color(0.55, 0.96, 0.62) if amt >= 0 else Color(1.0, 0.55, 0.52)
		var right := UIKit.label(sign_s, 15, col, 0)
		h.add_child(right)
