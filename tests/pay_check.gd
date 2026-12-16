extends Node
## Headless check for PaisaPay + Economy transaction log (v0.8).
## Run: godot --headless --path . res://tests/pay_check.tscn
## Prints "PAY ok" or "PAY FAIL <reason>".

var _errors: Array = []

func _check(cond: bool, msg: String) -> void:
	if not cond:
		_errors.append(msg)

func _ready() -> void:
	Economy.reset()
	Pay.reset()
	Economy.wallet = 500
	Economy.ledger.clear()

	# 1. Buy with cash
	var ok_cash: bool = Pay.pay_cash(120, "Pappu Kirana", "shop:vada_pav")
	_check(ok_cash, "cash purchase should succeed")
	_check(Economy.wallet == 380, "wallet after cash should be 380, got %d" % Economy.wallet)

	# 2. Buy with PaisaPay scan
	var ok_scan: bool = Pay.pay_scan(80, "Cafe Noor", "shop:chai_toast")
	_check(ok_scan, "scan purchase should succeed")
	_check(Economy.wallet == 300, "wallet after scan should be 300, got %d" % Economy.wallet)

	# 3. History entries check
	var hist: Array = Economy.recent_transactions(10)
	_check(hist.size() == 2, "expected 2 history entries, got %d" % hist.size())
	if hist.size() >= 2:
		var latest: Dictionary = hist[0] as Dictionary
		var older: Dictionary = hist[1] as Dictionary
		_check(int(latest.get("amount", 0)) == -80 and str(latest.get("reason", "")).find("PaisaPay") != -1,
			"latest ledger entry mismatch: %s" % str(latest))
		_check(int(older.get("amount", 0)) == -120 and str(older.get("reason", "")).find("Cash") != -1,
			"older ledger entry mismatch: %s" % str(older))
	_check(Pay.receipts.size() == 2, "expected 2 Pay receipts, got %d" % Pay.receipts.size())

	# 4. Insufficient funds
	var fail_cash: bool = Pay.pay_cash(999, "Sitara Mall", "shop:white_suit")
	var fail_scan: bool = Pay.pay_scan(999, "Sitara Mall", "shop:white_suit")
	_check(not fail_cash and not fail_scan, "overspend should fail for both cash and scan")
	_check(Economy.wallet == 300, "wallet must remain 300 after failed spends, got %d" % Economy.wallet)
	_check(Economy.recent_transactions(10).size() == 2, "failed spend must not add debit to ledger")

	Economy.reset()
	Pay.reset()
	if _errors.is_empty():
		print("PAY ok")
		get_tree().quit(0)
	else:
		for e in _errors:
			print("PAY FAIL ", e)
		get_tree().quit(1)
