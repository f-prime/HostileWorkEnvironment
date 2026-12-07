extends SceneTree
## Canonical item names stay in sync with the catalog and the public name list.
## godot --headless --path . --script tests/display_names.gd

const Catalog = preload("res://remake/weapon_catalog.gd")
const Rules = preload("res://remake/loadouts.gd")
var failures := 0


func _initialize() -> void:
	var doc := _read_manifest()
	check(doc.size() == Catalog.KINDS.size(),
		"ITEM_NAMES.md covers every catalog kind (%d/%d)" % [doc.size(), Catalog.KINDS.size()])
	for kind: String in Catalog.KINDS:
		var name := Catalog.display_name(kind)
		check(str(doc.get(kind, "")) == name,
			"%s displays as %s in ITEM_NAMES.md" % [kind, name])
	check(Catalog.spec("helicopter_key").damage == 50.0, "the objective key keeps 50 damage")
	check(Catalog.spec("cuck_chair").damage == 99.0, "the objective chair keeps 99 damage")
	check(Rules.item_label("monitor") == "Computer", "monitors are labelled Computer")
	check(Rules.item_label("dispenser") == "Soap Dispenser", "the dispenser is labelled Soap Dispenser")
	check(Rules.item_label("table") == "Table", "tables are labelled Table")
	check(Rules.item_label("smoke_break") == "PERK", "perk rows still say PERK")
	print("DISPLAY NAMES: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)


func _read_manifest() -> Dictionary:
	var file := FileAccess.open("res://ITEM_NAMES.md", FileAccess.READ)
	if file == null:
		check(false, "ITEM_NAMES.md is readable")
		return {}
	var row := RegEx.new()
	row.compile("^\\| `([a-z0-9_]+)` \\| (.+?) \\|$")
	var rows := {}
	for line in file.get_as_text().split("\n"):
		var found := row.search(line.strip_edges())
		if found == null:
			continue
		var kind := found.get_string(1)
		if rows.has(kind):
			check(false, "ITEM_NAMES.md lists %s only once" % kind)
			continue
		rows[kind] = found.get_string(2)
	return rows


func check(value: bool, message: String) -> void:
	if value:
		return
	failures += 1
	push_error("Display names: " + message)
