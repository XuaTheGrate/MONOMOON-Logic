class_name Parser
extends Resource

const TEST_RULE = "( Pulleys & Porcupines ) | AbilityProgressiveRoll * 3"

const ALPHABET = "qwertyuiopasdfghjklzxcvbnmQWERTYUIOPASDFGHJKLZXCVBNM0123456789;"
const Item = preload("res://_items.gd").Item

enum Tokens {
	Or, And, LeftParen, RightParen, Word, Mult
}

var current_node: Node

@abstract
class AST extends RefCounted:
	pass

class Parenthesis extends AST:
	var contained: AST
	
	func _to_string() -> String:
		return "Paren(%s)" % contained

class Or extends AST:
	var left: AST
	var right: AST
	
	func _to_string() -> String:
		return "Or(left=%s, right=%s)" % [left, right]

class And extends AST:
	var left: AST
	var right: AST
	
	func _to_string() -> String:
		return "And(left=%s, right=%s)" % [left, right]

class Word extends AST:
	var word: String
	var count: int
	
	static func create(s: String, c: int = 1) -> Word:
		if s == "True": return ASTTrue.new()
		if s == "False": return ASTFalse.new()
		
		if Item.has(s): return ASTItem.new(s, c)
		return ASTEvent.new(s)
	
	func _init(w: String, c := 1) -> void:
		word = w
		count = c

class ASTTrue extends Word:
	func _init() -> void:
		word = "True"
	
	func _to_string() -> String:
		return "True"

class ASTFalse extends Word:
	func _init() -> void:
		word = "False"
	
	func _to_string() -> String:
		return "False"

class ASTItem extends Word:
	func _to_string() -> String:
		return "Item(\"%s\", %d)" % [word, count]

class ASTEvent extends Word:
	func _to_string() -> String:
		return "Event(\"%s\")" % word

var _rule: PackedStringArray = []
var _index: int = 0

var stack: Array = []
var result: Array = []

func parse(rule: String) -> Dictionary:
	var ast = parse_ast(rule)
	return compress(ast)

func parse_ast(rule: String) -> AST:
	_index = 0
	result.clear()
	stack.clear()
	_rule = rule.strip_edges().split("")
	while true:
		if _index >= _rule.size(): break
		
		var c := _rule[_index]
		match c:
			" ", "\n":
				_index += 1
			"|":
				stack.append(Tokens.Or)
				_index += 1
			"&":
				stack.append(Tokens.And)
				_index += 1
			"(":
				stack.append(Tokens.LeftParen)
				_index += 1
			")":
				stack.append(Tokens.RightParen)
				_index += 1
			"*":
				stack.append(Tokens.Mult)
				_index += 1
				while _rule[_index] == " ": _index += 1
				var s = []
				while _index < _rule.size() and _rule[_index].is_valid_int():
					s.append(_rule[_index])
					_index += 1
				stack.append(int("".join(s)))
			_:
				assert(_rule[_index] in ALPHABET, "Invalid syntax (names cannot contain '%s')" % _rule[_index])
				var s := []
				stack.append(Tokens.Word)
				while _index < _rule.size() and _rule[_index] in ALPHABET:
					s.append(_rule[_index])
					_index += 1
				stack.append("".join(s))
	
	return _parse_ast()

func _parse_ast() -> AST:
	var token = stack.pop_front()
	
	if token == null:
		assert(false, "stack empty or null token")
		return null
		
	if token == Tokens.Word:
		var w = Word.create(stack.pop_front())
		token = stack.pop_front()
		if token == Tokens.Mult:
			w.count = stack.pop_front()
			token = stack.pop_front()
		if token == Tokens.Or:
			var o := Or.new()
			o.left = w
			o.right = _parse_ast()
			return o
		elif token == Tokens.And:
			var a := And.new()
			a.left = w
			a.right = _parse_ast()
			return a
		elif token == Tokens.RightParen or token == null:
			return w
		else:
			assert(false, ("Invalid syntax (unexpected char in token %s) in rule '%s' of node %s" % [token, "".join(_rule), current_node.name])
				if token != null else ("Invalid syntax (unexpected EOF)"))
			return null
	
	if token == Tokens.RightParen:
		assert(false, "Invalid syntax (mismatched parenthesis)")
		return null
	
	if token == Tokens.LeftParen:
		var p := Parenthesis.new()
		p.contained = _parse_ast()
		token = stack.pop_front()
		if token == Tokens.RightParen or token == null: return p.contained
		
		if token == Tokens.Or:
			var o := Or.new()
			o.left = p
			o.right = _parse_ast()
			return o
		
		if token == Tokens.And:
			var a := And.new()
			a.left = p
			a.right = _parse_ast()
			return a
		
		assert(false, ("Invalid syntax (unexpected char %s)" % token)
			if token != null else ("Invalid syntax (unexpected EOF)"))
		return null
	
	assert(false, "Invalid syntax (unexpected char %s)" % token)
	return null

func _flattened_rule(rule: Dictionary, term: String) -> Array:
	if rule.is_empty():
		push_error("Empty rule (cascading error)")
		return []
	if rule.rule == term and rule.options.is_empty():
		return rule.children
	return [rule]

# compress an AST into JSON format for Archipelago's RuleBuilder
func compress(ast: AST) -> Dictionary:
	if ast is Or:
		var left = compress(ast.left)
		var right = compress(ast.right)
		var children = []
		children.append_array(_flattened_rule(left, "Or"))
		children.append_array(_flattened_rule(right, "Or"))
		return {
			"rule": "Or",
			"options": [],
			"filtered_resolution": false,
			"children": children
		}
	if ast is And:
		var left = compress(ast.left)
		var right = compress(ast.right)
		var children = []
		children.append_array(_flattened_rule(left, "And"))
		children.append_array(_flattened_rule(right, "And"))
		return {
			"rule": "And",
			"options": [],
			"filtered_resolution": false,
			"children": children
		}
	if ast is ASTItem:
		return compress_item(ast)
	if ast is ASTEvent:
		return {
			"rule": "Has",
			"options": [],
			"filtered_resolution": false,
			"args": {
				"item_name": ast.word,
				"count": 1
			}
		}
	if ast is Parenthesis:
		return compress(ast.contained)
	if ast is ASTTrue:
		return {
			"rule": "True_",
			"options": [],
			"filtered_resolution": false
		}
	if ast is ASTFalse:
		return {
			"rule": "False_",
			"options": [],
			"filtered_resolution": false
		}
	assert(false, "Invalid ast node %s" % ast)
	return {}

static var item_to_name = {
	Item.Junk: "Junk items",
	Item.Map: "Map",
	Item.Conch: "Conch",
	Item.Lyre: "Lyre",
	Item.MapMarkers: "Map Markers",
	Item.PageRuinsEmblem: "Page: Ruins Emblems",
	Item.PageMoonRepair: "Page: Moon Repair",
	Item.PageCanvasUsage: "Page: Canvas Usage",
	Item.PageTelescopes: "Page: Telescopes",
	Item.PageCastleInterior: "Page: Castle Interior",
	Item.PageCastlePowerMechanism: "Page: Castle Power Mechanism",
	Item.PageSkyDragonMagicGrid: "Page: Sky Dragon Magic Grid",
	Item.PageConstellationOwl: "Page: Constellation Owl",
	Item.PageDenCreatures: "Page: Den Creatures",
	Item.PageMagicGrid: "Page: Magic Grid",
	Item.PageEarthDragonMagicGrid: "Page: Earth Dragon Magic Grid",
	Item.PageChestRitualBed: "Page: Chest Ritual Bed",
	Item.PageSlide: "Page: Slide",
	Item.PageThrone: "Page: Throne",
	Item.PageCanvasRegions: "Page: Canvas Regions",
	Item.PageWaterworksWaterWheel: "Page: Waterworks Water Wheel",
	Item.PageWaterworksMap: "Page: Waterworks Map",
	Item.PageCheckpointMechanism: "Page: Checkpoint Mechanism",
	Item.PageEngineersTower: "Page: Engineers Tower",
	Item.PageSwampCreatures: "Page: Swamp Creatures",
	Item.PageWaterDragonMagicGrid: "Page: Water Dragon Magic Grid",
	Item.PageWaterDragonPuzzleHint: "Page: Water Dragon Puzzle Hint",
	Item.PageSkyDragonPuzzleHint: "Page: Sky Dragon Puzzle Hint",
	Item.PageChestTwoButtonDoor: "Page: Chest Two-Button Door",
	Item.PageChestRepelStone: "Page: Chest Repel Stone",
	Item.PageChestDiamondsWall: "Page: Chest Diamonds Wall",
	Item.PageEnding: "Page: Ending",
	Item.PageRelics: "Page: Relics",
	Item.PageEarthDragonPuzzleHint: "Page: Earth Dragon Puzzle Hint",
	Item.OrbBlue: "Blue Orb",
	Item.OrbGreen: "Green Orb",
	Item.OrbRed: "Red Orb",
	Item.OrbYellow: "Yellow Orb",
	Item.GoldenQuill: "Golden Quill",
	Item.RelicSkull: "Skull Relic",
	Item.RelicAmulet: "Amulet Relic",
	Item.RelicFruit: "Fruit Relic",
	Item.RelicMirror: "Mirror Relic",
	Item.RelicHourglass: "Hourglass Relic",
	Item.RelicWand: "Wand Relic",
	Item.RelicScales: "Scales Relic",
	Item.RelicCrown: "Crown Relic",
	Item.MoonFragment: "Moon Fragment",
	Item.EmblemEarth: "Earth Emblem",
	Item.EmblemSea: "Sea Emblem",
	Item.EmblemSky: "Sky Emblem",
	Item.EmblemCrown: "Crown Emblem",
	Item.DragonEggCrack: "Dragon Egg Crack",
	Item.AbilityDizzy: "Ability: Dizzy",
	Item.AbilitySleep: "Ability: Sleep",
	Item.AbilityRoll: "Ability: Roll",
	Item.AbilityProgressiveRoll: "Ability: Progressive Roll",
	Item.AbilitySelfInfusion: "Ability: Self Infusion",
	Item.AbilityFrameLocking: "Ability: Frame Locking",
	Item.AbilitySoulBond: "Ability: Extended Bounds",
	Item.Braziers: "Braziers",
	Item.ProgressiveAcornsSquirrels: "Progressive Acorns+Squirrels",
	Item.Pulleys: "Pulleys",
	Item.DirectionalBlocks: "Directional Blocks",
	Item.BouncyFlowers: "Bouncy Flowers",
	Item.MoonCrate: "Moon Crate",
	Item.SlidingTiles: "Sliding Tiles",
	Item.PullDownPlatforms: "Pull Down Platforms",
	Item.Acorns: "Acorns",
	Item.BlueCrystalTiles: "Blue Crystal Tiles",
	Item.GreenCrystalTiles: "Green Crystal Tiles",
	Item.YellowCrystalTiles: "Yellow Crystal Tiles",
	Item.CrystalTiles: "Crystal Tiles",
	Item.Submarine: "Submarine",
	Item.BubblePumps: "Bubble Pumps",
	Item.LowGravityWands: "Low Gravity Wands",
	Item.RepelStones: "Repel Stones",
	Item.SpringPlatforms: "Spring Platforms",
	Item.MoonlightPlatforms: "Moonlight Platforms",
	Item.RailPlatforms: "Rail Platforms",
	Item.PipeLevers: "Pipe Levers",
	Item.SwingingHammers: "Swinging Hammers",
	Item.Mech: "Mech",
	Item.WindBlowers: "Wind Blowers",
	Item.BoxCrabs: "Box Crabs",
	Item.Grabbers: "Grabbers",
	Item.Moles: "Moles",
	Item.Porcupines: "Porcupines",
	Item.Frogs: "Frogs",
	Item.Bumpers: "Bumpers",
	Item.Grapplers: "Grapplers",
	Item.Armadillos: "Armadillos",
	Item.Goats: "Goats",
	Item.LilyBads: "LilyBads",
	Item.Worms: "Worms",
	Item.Squirrels: "Squirrels"
}

#	"worlds.monomoon.options.ShuffleAbilities",
#	"worlds.monomoon.options.CheckpointSanity",
#	"worlds.monomoon.options.StartWithMap",
#	"worlds.monomoon.options.ProgressiveRoll"
func compress_item(ast: ASTItem) -> Dictionary:
	var item: Item = Item[ast.word]
	if item == Item.AbilityRoll or item == Item.CrystalTiles:
		push_error("%s: Unexpected %s in rule (use the split version instead)" % [current_node.get_path(), item])
		return {}
	if item == Item.MapMarkers:
		return {
			"rule": "And",
			"options": [],
			"filtered_resolution": false,
			"children": [
				{
					"rule": "Has",
					"options": [],
					"filtered_resolution": false,
					"args": {"item_name": "Map Markers", "count": 1}
				},
				{
					"rule": "Has",
					"options": [],
					"filtered_resolution": false,
					"args": {"item_name": "Map", "count": 1}
				}
			]
		}
	if item == Item.AbilityFrameLocking:
		return {
			"rule": "And",
			"options": [],
			"filtered_resolution": false,
			"children": [
				{
					"rule": "Has",
					"options": [{"option": "worlds.monomoon.options.ShuffleAbilities", "value": 1, "operator": "eq"}],
					"filtered_resolution": true,
					"args": {"item_name": "Ability: Frame Locking", "count": 1}
				},
				{
					"rule": "Has",
					"options": [],
					"filtered_resolution": false,
					"args": {"item_name": "Map", "count": 1}
				}
			]
		}
	if item == Item.AbilityProgressiveRoll:
		return {
			"rule": "Or",
			"options": [{"option": "worlds.monomoon.options.ShuffleAbilities", "value": 1, "operator": "eq"}],
			"filtered_resolution": true,
			"children": [
				{
					"rule": "Has",
					"options": [{"option": "worlds.monomoon.options.ProgressiveRoll", "value": 1, "operator": "eq"}],
					"filtered_resolution": false,
					"args": {"item_name": "Ability: Progressive Roll", "count": ast.count}
				},
				{
					"rule": "Has",
					"options": [{"option": "worlds.monomoon.options.ProgressiveRoll", "value": 0, "operator": "eq"}],
					"filtered_resolution": false,
					"args": {"item_name": "Ability: Roll", "count": 1}
				}
			]
		}
	if item in [Item.BlueCrystalTiles, Item.GreenCrystalTiles, Item.YellowCrystalTiles]:
		return {
			"rule": "Or",
			"options": [],
			"filtered_resolution": false,
			"children": [
				# unshuffled uses matching event name
				{
					"rule": "Has",
					"options": [
						{"option": "worlds.monomoon.options.ShuffleMechanisms", "value": 0, "operator": "eq"}
					],
					"filtered_resolution": false,
					"args": {"item_name": Item.find_key(item), "count": 1}
				},
				# shuffled and split
				{
					"rule": "Has",
					"options": [
						{"option": "worlds.monomoon.options.ShuffleMechanisms", "value": 1, "operator": "eq"},
						{"option": "worlds.monomoon.options.SplitCrystalTiles", "value": 1, "operator": "eq"}
					],
					"filtered_resolution": false,
					"args": {"item_name": item_to_name[item], "count": 1}
				},
				# shuffled and unsplit
				{
					"rule": "Has",
					"options": [
						{"option": "worlds.monomoon.options.ShuffleMechanisms", "value": 1, "operator": "eq"},
						{"option": "worlds.monomoon.options.SplitCrystalTiles", "value": 0, "operator": "eq"}
					],
					"filtered_resolution": false,
					"args": {"item_name": "Crystal Tiles", "count": 1}
				},
			]
		}
	if item == Item.ProgressiveAcornsSquirrels and ast.count == 1:
		return {
			"rule": "Or",
			"options": [],
			"filtered_resolution": false,
			"children": [
				# mechanisms unshuffled, only acorn needed
				{
					"rule": "True_",
					"options": [
						{"option": "worlds.monomoon.options.ShuffleMechanisms", "value": 0, "operator": "eq"},
					],
					"filtered_resolution": false
				},
				# mechanisms shuffled + creatures unshuffled
				{
					"rule": "Has",
					"options": [
						{"option": "worlds.monomoon.options.ShuffleMechanisms", "value": 1, "operator": "eq"},
						{"option": "worlds.monomoon.options.ShuffleCreatures", "value": 0, "operator": "eq"}
					],
					"filtered_resolution": false,
					"args": {"item_name": "Acorns", "count": 1}
				},
				# mechanisms shuffled + creatures shuffled
				{
					"rule": "Has",
					"options": [
						{"option": "worlds.monomoon.options.ShuffleMechanisms", "value": 1, "operator": "eq"},
						{"option": "worlds.monomoon.options.ShuffleCreatures", "value": 1, "operator": "eq"}
					],
					"filtered_resolution": false,
					"args": {"item_name": item_to_name[item], "count": ast.count}
				},
			]
		}
	if item == Item.ProgressiveAcornsSquirrels and ast.count == 2:
		return {
			"rule": "Or",
			"options": [],
			"filtered_resolution": false,
			"children": [
				# mechanisms unshuffled + creatures unshuffled
				{
					"rule": "True_",
					"options": [
						{"option": "worlds.monomoon.options.ShuffleMechanisms", "value": 0, "operator": "eq"},
						{"option": "worlds.monomoon.options.ShuffleCreatures", "value": 0, "operator": "eq"}
					],
					"filtered_resolution": false
				},
				# mechanisms unshuffled + creatures shuffled
				{
					"rule": "Has",
					"options": [
						{"option": "worlds.monomoon.options.ShuffleMechanisms", "value": 0, "operator": "eq"},
						{"option": "worlds.monomoon.options.ShuffleCreatures", "value": 1, "operator": "eq"}
					],
					"filtered_resolution": false,
					"args": {"item_name": "Squirrels", "count": 1}
				},
				# mechanisms shuffled + creatures unshuffled
				{
					"rule": "Has",
					"options": [
						{"option": "worlds.monomoon.options.ShuffleMechanisms", "value": 1, "operator": "eq"},
						{"option": "worlds.monomoon.options.ShuffleCreatures", "value": 0, "operator": "eq"}
					],
					"filtered_resolution": false,
					"args": {"item_name": "Acorns", "count": 1}
				},
				# mechanisms shuffled + creatures shuffled
				{
					"rule": "Has",
					"options": [
						{"option": "worlds.monomoon.options.ShuffleMechanisms", "value": 1, "operator": "eq"},
						{"option": "worlds.monomoon.options.ShuffleCreatures", "value": 1, "operator": "eq"}
					],
					"filtered_resolution": false,
					"args": {"item_name": item_to_name[item], "count": ast.count}
				},
			]
		}
	@warning_ignore("integer_division")
	if item / 1000 == 10:
		return {
			"rule": "Has",
			"options": [{"option": "worlds.monomoon.options.ShuffleMechanisms", "value": 1, "operator": "eq"}],
			"filtered_resolution": true,
			"args": {"item_name": item_to_name[item], "count": ast.count}
		}
	@warning_ignore("integer_division")
	if item / 1000 == 11:
		return {
			"rule": "Has",
			"options": [{"option": "worlds.monomoon.options.ShuffleCreatures", "value": 1, "operator": "eq"}],
			"filtered_resolution": true,
			"args": {"item_name": item_to_name[item], "count": ast.count}
		}
	@warning_ignore("integer_division")
	if item / 1000 == 12: # ability
		return {
			"rule": "Has",
			"options": [{"option": "worlds.monomoon.options.ShuffleAbilities", "value": 1, "operator": "eq"}],
			"filtered_resolution": true,
			"args": {"item_name": item_to_name[item], "count": ast.count}
		}
	# TODO: do mechanisms and creatures based on yaml option
	return {
		"rule": "Has",
		"options": [],
		"filtered_resoltuion": false,
		"args": {"item_name": item_to_name[item], "count": ast.count}
	}
