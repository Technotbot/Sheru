extends Node
## Single gate for every weapon or item grant: pickups, shops, mission rewards,
## NPC loadouts, cheats, debug menus and save loading all call can_grant().
## Part I is melee-only: firearms, ammunition, explosives and projectiles are
## refused on every path. Test WPN-01 checks this.

const FORBIDDEN_CATEGORIES := ["firearm", "ammo", "explosive", "projectile", "mounted_weapon"]

var blocked_log: Array = []   # [{item, path}] for tests and debugging

func part() -> int:
	return int(Registry.config.get("part", 1))

func can_grant(item_id: String, path: String = "grant") -> bool:
	var item: Dictionary = Registry.items.get(item_id, {})
	if item.is_empty():
		_block(item_id, path, "unknown item")
		return false
	var cat := str(item.get("category", ""))
	if part() <= 1 and cat in FORBIDDEN_CATEGORIES:
		_block(item_id, path, "forbidden in Part I")
		return false
	return true

func npc_loadout_allowed(item_id: String) -> bool:
	return can_grant(item_id, "npc_loadout")

func _block(item_id: String, path: String, why: String) -> void:
	blocked_log.append({"item": item_id, "path": path, "why": why})
