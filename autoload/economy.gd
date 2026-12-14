extends Node
## Money. Wallet, savings, business account and debt are tracked separately.
## In-game rupees are never sold for real money.

var wallet: int = 47
var savings: int = 0
var business: int = 0
var debt: int = 0
var ledger: Array = []        # recent entries for the phone/ledger UI

func reset() -> void:
	wallet = int(Registry.config.get("start_cash", 47))
	savings = 0
	business = 0
	debt = 0
	ledger.clear()
	Events.cash_changed.emit(wallet, 0, "reset")

func add_cash(amount: int, reason: String) -> void:
	if amount == 0:
		return
	wallet += amount
	_log(amount, reason)
	Events.cash_changed.emit(wallet, amount, reason)

func can_afford(amount: int) -> bool:
	return wallet >= amount

func spend(amount: int, reason: String) -> bool:
	if amount <= 0:
		return true
	if wallet < amount:
		Events.toast.emit("Paise kam hain. Not enough cash.")
		return false
	wallet -= amount
	_log(-amount, reason)
	Events.cash_changed.emit(wallet, -amount, reason)
	return true

func penalty(fraction: float, cap: int, reason: String) -> int:
	## Capped arcade penalty for wasted/busted; never pushes wallet below zero.
	var amount: int = mini(int(wallet * fraction), cap)
	if amount > 0:
		wallet -= amount
		_log(-amount, reason)
		Events.cash_changed.emit(wallet, -amount, reason)
	return amount

func deposit(amount: int) -> bool:
	if amount <= 0 or wallet < amount:
		return false
	wallet -= amount
	savings += amount
	Events.cash_changed.emit(wallet, -amount, "deposit")
	return true

func total_worth() -> int:
	return wallet + savings + business - debt

func _log(amount: int, reason: String) -> void:
	ledger.push_front({"amount": amount, "reason": reason, "t": GameState.play_time_sec})
	if ledger.size() > 40:
		ledger.pop_back()

func to_dict() -> Dictionary:
	return {"wallet": wallet, "savings": savings, "business": business, "debt": debt}

func from_dict(d: Dictionary) -> void:
	wallet = maxi(0, int(d.get("wallet", 47)))
	savings = maxi(0, int(d.get("savings", 0)))
	business = int(d.get("business", 0))
	debt = maxi(0, int(d.get("debt", 0)))
	Events.cash_changed.emit(wallet, 0, "load")
