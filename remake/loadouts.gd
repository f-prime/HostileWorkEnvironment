class_name Loadouts
extends RefCounted
## Office Supply upgrades replace a kind's default throw for one round.

const Catalog = preload("res://remake/weapon_catalog.gd")

## Kinds with an alt ability. Anything else only has its default throw.
const ALTS := {
	"chair": {"name": "Hot Seat", "summary": "Deals 30% less throw damage. A hit pins the target in a chair for half a second."},
	"monitor": {"name": "Mini Computers", "summary": "Each part deploys a walking CRT bot that hunts enemies."},
	"keyboard": {"name": "Hotkeys", "summary": "Hold Attack to fire the keys one by one like bullets. Weaker hits, much faster."},
	"desk": {"name": "Riot Shield", "summary": "Carry the desk upright to block up to five frontal hits."},
	"table": {"name": "Riot Shield", "summary": "Carry the table upright to block up to two frontal hits."},
}
## Perks are bought like alts but are not tied to an item.
const PERKS := {
	"smoke_break": {"name": "Smoke Break", "summary": "Enemies you knock out have a 20% chance to drop a vape pen. Take a hit for 30 s of munchies: eat whatever you hold for +20 HP."},
}
const VAPE_DROP_CHANCE := 0.2
const VAPE_DROP_SECONDS := 20.0
const MUNCHIES_SECONDS := 30.0
## Munching a held item heals as much as eating an apple.
const MUNCH_HEAL := 20.0
const DEFAULT_NAME := "Throw"
const DESK_CREDITS := 2
const SEAT_SECONDS := 0.5
const HOT_SEAT_DAMAGE_SCALE := 0.70
## Hotkeys: holding Attack with a keyboard fires one loose keycap at a time.
## The empty carcass still throws normally once every key is gone.
const KEY_SHOT_INTERVAL := 0.1
const KEY_SHOT_DAMAGE := 3.0
const KEY_SHOT_KNOCKBACK := 0.6
const KEY_SHOT_SPEED := 60.0
const KEY_SHOT_SPREAD := 0.035
const KEY_SHOT_LIFE := 2.0
## Keycaps chip CRT bots: this many keycap hits count as one hit.
const KEYS_PER_MINION_HIT := 5
## Riot Shield: tables and desks carried upright. Front-facing hits within this cone
## are blocked, each block knocks off one piece, and walking is slowed.
const SHIELD_KINDS := ["desk", "table"]
const SHIELD_FACING := 0.25
const SHIELD_MOVE_SCALE := 0.7
## NPC employees roll these alts on spawn; the shield needs blocking AI they lack.
const NPC_ALTS := ["chair", "monitor"]


## Kinds shown in the locker, in catalog order: only those with an alt to pick.
static func locker_kinds() -> PackedStringArray:
	var result := PackedStringArray()
	for kind: String in Catalog.KINDS:
		if kind not in Catalog.OBJECTIVE_ITEMS and ALTS.has(kind):
			result.append(kind)
	for perk: String in PERKS:
		result.append(perk)
	return result


static func is_perk(kind: String) -> bool:
	return PERKS.has(kind)


## Shop row label: the item name, or PERK for perks.
static func item_label(kind: String) -> String:
	return "PERK" if PERKS.has(kind) else kind.to_upper()


## True for an individual keyboard keycap part such as `k00`.
static func is_key_row(part: String) -> bool:
	return part.length() == 3 and part.begins_with("k") and part.substr(1).is_valid_int()


static func has_alt(kind: String) -> bool:
	return ALTS.has(kind) or PERKS.has(kind)


static func alt_name(kind: String) -> String:
	var entry: Dictionary = ALTS.get(kind, PERKS.get(kind, {}))
	return str(entry.get("name", ""))


static func summary(kind: String) -> String:
	var entry: Dictionary = ALTS.get(kind, PERKS.get(kind, {}))
	return str(entry.get("summary", ""))


## Keeps only known alt kinds, once each, so client payloads cannot grow state.
static func sanitize(kinds: Variant) -> PackedStringArray:
	var result := PackedStringArray()
	if not (kinds is PackedStringArray or kinds is Array):
		return result
	for kind: Variant in kinds:
		if kind is String and has_alt(kind) and kind not in result:
			result.append(kind)
	return result


static func random_npc() -> PackedStringArray:
	var result := PackedStringArray()
	for kind: String in NPC_ALTS:
		if randf() < 0.5:
			result.append(kind)
	return result
