extends Control

var list_of_items = [
	"Map",
	"Conch",
	"Lyre",
	"Map Markers",
	"Page: Ruins Emblems",
	"Page: Moon Repair",
	"Page: Canvas Usage",
	"Page: Telescopes",
	"Page: Castle Interior",
	"Page: Castle Power Mechanism",
	"Page: Sky Dragon Magic Grid",
	"Page: Constellation Owl",
	"Page: Den Creatures",
	"Page: Magic Grid",
	"Page: Earth Dragon Magic Grid",
	"Page: Chest Ritual Bed",
	"Page: Slide",
	"Page: Throne",
	"Page: Canvas Regions",
	"Page: Waterworks Water Wheel",
	"Page: Waterworks Map",
	"Page: Checkpoint Mechanism",
	"Page: Engineers Tower",
	"Page: Swamp Creatures",
	"Page: Water Dragon Magic Grid",
	"Page: Water Dragon Puzzle Hint",
	"Page: Sky Dragon Puzzle Hint",
	"Page: Chest Two-Button Door",
	"Page: Chest Repel Stone",
	"Page: Chest Diamonds Wall",
	"Page: Ending",
	"Page: Relics",
	"Page: Earth Dragon Puzzle Hint",
	"Blue Orb",
	"Green Orb",
	"Red Orb",
	"Yellow Orb",
	"Golden Quill",
	"Skull Relic",
	"Amulet Relic",
	"Fruit Relic",
	"Mirror Relic",
	"Hourglass Relic",
	"Wand Relic",
	"Scales Relic",
	"Crown Relic",
	"Moon Fragments",
	"Earth Emblem",
	"Sea Emblem",
	"Sky Emblem",
	"Crown Emblem",
	"Dragon Egg Crack",
	"Ability: Dizzy",
	"Ability: Sleep",
	"Ability: Roll",
	"Ability: Roll Bonk",
	"Ability: Roll Wall Smash",
	"Ability: Self Infusion",
	"Ability: Frame Locking",
	"Ability: Soul Bond",
	"Braziers",
	"Castle Power",
	"Pulleys",
	"Directional Blocks",
	"Bouncy Flowers",
	"Moon Crate",
	"Sliding Tiles",
	"Pull Down Platforms",
	"Progressive Acorns+Squirrels",
	"Blue Crystal Tiles",
	"Green Crystal Tiles",
	"Yellow Crystal Tiles",
	"Crystal Tiles",
	"Submarine",
	"Bubble Pumps",
	"Low Gravity Wands",
	"Repel Stones",
	"Spring Platforms",
	"Moonlight Platforms",
	"Rail Platforms",
	"Pipe Levers",
	"Swinging Hammers",
	"Mech",
	"Wind Blowers",
	"Box Crabs",
	"Grabbers",
	"Moles",
	"Porcupines",
	"Frogs",
	"Bumpers",
	"Grapplers",
	"Armadillos",
	"Goats",
	"LilyBads",
	"Worms",
]

var used_rule_ids: Array[int] = []

func compress_rule(rule: RuleBase) -> Array[String]:
	if rule.get_instance_id() in used_rule_ids and rule is not RuleTrue:
		push_error("Duplicate resource ID found for '%s'" % rule)
	else:
		used_rule_ids.append(rule.get_instance_id())
	
	if rule is RuleTrue or rule is RuleFalse: return []
	
	var r: Array[String] = []
	
	if rule is RuleHas:
		r.append(rule.item)
	elif rule is RuleHasAll or rule is RuleHasAny:
		r.append_array(rule.item_names)
	elif rule is RuleOr or rule is RuleAnd:
		for child in rule.children:
			r.append_array(compress_rule(child))
	else:
		push_error("Unknown rule '%s'" % rule.resource_name)
	return r

func verify() -> bool:
	var subregions = []
	for node: Region in get_tree().get_nodes_in_group(&"Regions"):
		if node.name in subregions:
			push_error("Duplicate subregion name '%s'" % node.name)
			return false
		subregions.append(node.name)
	
	var events = []
	for node: Event in get_tree().get_nodes_in_group(&"Events"):
		var n = node.event_name if node.event_name else node.name
		if n in events:
			push_error("Duplicate event name '%s'" % n)
			return false
		events.append(n)
	
	for region: Region in get_tree().get_nodes_in_group(&"Regions"):
		for child in region.get_children():
			if child is LogicalBase:
				var items = compress_rule(child.rule)
				if not items.is_empty():
					for i in items:
						if i in list_of_items: continue
						if i in events: continue
						push_error("Unknown item or event '%s' (%s)" % [i, child.get_path()])
						return false
			if child is Connection:
				if child.skip_verify:
					push_warning("Skipping verification for %s" % child.get_path())
					continue
				if child.connects_to == null:
					push_error("Connection is null at %s" % child.get_path())
					return false
				if child.connects_to.name not in subregions:
					push_error("Unknown region '%s' (%s)" % [child.connects_to.name, child.get_path()])
					return false
	
	return true

func _ready() -> void:
	if not verify():
		get_tree().quit(1)
		return
	
	var data: Dictionary = {}
	
	for subregion: Region in get_tree().get_nodes_in_group(&"Regions"):
		data[subregion.name] = subregion.to_json()
	
	if FileAccess.file_exists("res://output.json.bak"):
		DirAccess.remove_absolute("res://output.json.bak")
	
	if FileAccess.file_exists("res://output.json"):
		DirAccess.rename_absolute("res://output.json", "res://output.json.bak")
	
	var file := FileAccess.open("res://output.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "    ", false))
	file.close()
	prints("Done.")
