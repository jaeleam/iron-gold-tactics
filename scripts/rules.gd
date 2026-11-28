class_name Rules
extends RefCounted
## The rules: D&D 5th edition as the System Reference Document 5.1 (SRD 5.1) gives them, free under CC-BY-4.0.
## Everything the game rolls goes through here, and every roll is written out in full for the log.
##
## Numbers live in the tables below, not in the code that uses them, so the rules can be swapped for the Gold & Iron
## tabletop system later by changing data.

const M := 1.5          # metres to a 5-foot square: 30 ft = 9 m


static func mod(score: int) -> int:
	return int(floor((score - 10) / 2.0))


static func sgn(n: int) -> String:
	return ("+%d" % n) if n >= 0 else ("−%d" % -n)


## Roll "NdS": returns [total, [each die]].
static func dice(n: int, sides: int) -> Array:
	var rolls: Array = []
	var t := 0
	for i in n:
		var r := randi_range(1, sides)
		rolls.append(r)
		t += r
	return [t, rolls]


## A d20, with advantage or disadvantage (+1 / -1): returns [kept, [both]].
static func d20(adv := 0) -> Array:
	var a := randi_range(1, 20)
	if adv == 0:
		return [a, [a]]
	var b := randi_range(1, 20)
	return [maxi(a, b) if adv > 0 else mini(a, b), [a, b]]


## "2d6+3" as text, from a damage entry [n, sides, bonus].
static func dmg_text(d: Array) -> String:
	var s := "%dd%d" % [d[0], d[1]]
	if int(d[2]) != 0:
		s += sgn(int(d[2]))
	return s


# ================================================================ the party (level 1) and their foes
## Each sheet: name, class, model, abilities, AC, HP, speed (feet), attacks, features.
## Attacks: [name, kind ("melee" / "ranged" / "spell"), to-hit stat, damage [n, sides, stat bonus?], reach/range ft, damage type]
const SHEETS := {
	# the party, matched to the approved portraits (art-style.md): the paladin in black and amber, the warrior with
	# the grey braided beard and the round shield, the ranger a red-braided dwarf woman with a crossbow, the mage a
	# white-bearded runesmith. All Hill Dwarves (SRD 5.1): Con +2, Wis +1, 25 ft, darkvision, +1 hp a level.
	"thrain": {
		"name": "Thrain", "class": "Paladin", "cls": "paladin", "level": 1, "model": "paladin", "colour": Color(0.95, 0.72, 0.3),
		"portrait": "res://art/concepts/portraits/paladin.png",
		"str": 16, "dex": 10, "con": 16, "int": 8, "wis": 11, "cha": 14,
		"ac": 18, "ac_note": "chain mail, shield", "hp": 14, "speed": 25, "hit_die": 10,
		"attacks": [["Warhammer", "melee", "str", [1, 8, true], 5, "bludgeoning"]],
		"features": ["lay_on_hands", "divine_sense"],
		"skills": {"athletics": "str", "religion": "int", "insight": "wis", "persuasion": "cha"},
	},
	"hrolf": {
		"name": "Hrolf", "class": "Fighter", "cls": "fighter", "level": 1, "model": "warrior", "colour": Color(0.88, 0.32, 0.26),
		"portrait": "res://art/concepts/portraits/warrior.png",
		"str": 16, "dex": 12, "con": 16, "int": 10, "wis": 11, "cha": 9,
		"ac": 18, "ac_note": "chain mail, shield", "hp": 14, "speed": 25, "hit_die": 10,
		"attacks": [["Battleaxe", "melee", "str", [1, 8, true], 5, "slashing"]],
		"features": ["second_wind"],
		"skills": {"athletics": "str", "intimidation": "cha", "perception": "wis"},
	},
	"sigrun": {
		"name": "Sigrun", "class": "Ranger", "cls": "ranger", "level": 1, "model": "ranger", "colour": Color(0.45, 0.78, 0.4),
		"portrait": "res://art/concepts/portraits/ranger.png",
		"str": 12, "dex": 16, "con": 16, "int": 10, "wis": 15, "cha": 8,
		"ac": 14, "ac_note": "leather", "hp": 14, "speed": 25, "hit_die": 10,
		"attacks": [["Heavy Crossbow", "ranged", "dex", [1, 10, true], 100, "piercing"], ["Handaxe", "melee", "str", [1, 6, true], 5, "slashing"]],
		"features": ["favored_enemy"],
		"skills": {"perception": "wis", "stealth": "dex", "survival": "wis"},
	},
	"stitchbeard": {
		"name": "Stitchbeard", "class": "Wizard", "cls": "wizard", "level": 1, "model": "mage", "colour": Color(0.5, 0.65, 1.0),
		"portrait": "res://art/concepts/portraits/mage.png",
		"str": 10, "dex": 14, "con": 16, "int": 16, "wis": 13, "cha": 8,
		"ac": 12, "ac_note": "robes", "hp": 10, "speed": 25, "hit_die": 6,
		"attacks": [["Fire Bolt", "spell", "int", [1, 10, false], 120, "fire"], ["Quarterstaff", "melee", "str", [1, 6, true], 5, "bludgeoning"]],
		"features": ["magic_missile", "arcane_recovery"],
		"slots": 2,
		"skills": {"arcana": "int", "history": "int", "investigation": "int"},
	},
	# the goblins, as approved (art-style.md): spear raiders, archers, and a shaman leading the band
	"goblin": {
		"name": "Goblin Raider", "class": "Small humanoid (goblinoid)", "level": 0, "model": "goblin", "colour": Color(0.5, 0.6, 0.35),
		"token": "res://art/tokens/goblin_raider.png",
		"str": 8, "dex": 14, "con": 10, "int": 10, "wis": 8, "cha": 8,
		"ac": 15, "ac_note": "leather, broken shield", "hp": 7, "hp_dice": [2, 6, 0], "speed": 30, "xp": 50,
		"attacks": [["Spear", "melee", "dex", [1, 6, true], 5, "piercing"]],
		"prof": 2,
		"nimble_escape": true,
	},
	"goblin_archer": {
		"name": "Goblin Archer", "class": "Small humanoid (goblinoid)", "level": 0, "model": "goblin_archer", "colour": Color(0.55, 0.6, 0.35),
		"token": "res://art/tokens/goblin_archer.png",
		"str": 8, "dex": 14, "con": 10, "int": 10, "wis": 8, "cha": 8,
		"ac": 13, "ac_note": "leather", "hp": 7, "hp_dice": [2, 6, 0], "speed": 30, "xp": 50,
		"attacks": [["Shortbow", "ranged", "dex", [1, 6, true], 80, "piercing"], ["Scimitar", "melee", "dex", [1, 6, true], 5, "slashing"]],
		"prof": 2,
		"nimble_escape": true,
	},
	"goblin_boss": {
		"name": "Goblin Shaman", "class": "Small humanoid (goblinoid), the band's leader", "level": 0, "model": "goblin_shaman", "colour": Color(0.45, 0.85, 0.35),
		"token": "res://art/tokens/goblin_shaman.png",
		"str": 10, "dex": 14, "con": 10, "int": 10, "wis": 14, "cha": 12,
		"ac": 15, "ac_note": "bone and hide, a stolen shield", "hp": 21, "hp_dice": [6, 6, 0], "speed": 30, "xp": 200,
		"attacks": [["Green Flame", "spell", "wis", [2, 6, false], 60, "fire"], ["Bone Staff", "melee", "dex", [1, 6, true], 5, "bludgeoning"]],
		"multiattack": 2,
		"prof": 2,
		"nimble_escape": true,
	},
	"giant_rat": {
		"name": "Giant Rat", "class": "Small beast", "level": 0, "model": "rat", "colour": Color(0.55, 0.45, 0.4),
		"str": 7, "dex": 15, "con": 11, "int": 2, "wis": 10, "cha": 4,
		"ac": 12, "ac_note": "natural", "hp": 7, "hp_dice": [2, 6, 0], "speed": 30, "xp": 25,
		"attacks": [["Bite", "melee", "dex", [1, 4, true], 5, "piercing"]],
		"pack_tactics": true,
		"prof": 2,
	},
}

const PARTY := ["thrain", "hrolf", "sigrun", "stitchbeard"]

## Proficiency bonus at level 1-4 (SRD 5.1).
static func prof(sheet: Dictionary) -> int:
	return int(sheet.get("prof", 2))


## What the game says about each class feature, for tooltips and the log.
const FEATURES := {
	"lay_on_hands": ["Lay on Hands", "Touch a creature and restore hit points from a pool of 5 (paladin level × 5). An action."],
	"divine_sense": ["Divine Sense", "Out of combat: sense celestials, fiends and undead nearby."],
	"second_wind": ["Second Wind", "A bonus action: regain 1d10 + fighter level hit points. Once per rest."],
	"favored_enemy": ["Favored Enemy: goblinoids", "Advantage on checks to track and recall lore about goblinoids."],
	"magic_missile": ["Magic Missile", "1st-level spell: three darts of force, each 1d4+1, that never miss. Uses a spell slot."],
	"arcane_recovery": ["Arcane Recovery", "Once a day on a short rest, recover a 1st-level spell slot."],
	"action_surge": ["Action Surge", "Once a rest: take one more action on your turn."],
	"divine_smite": ["Divine Smite", "When you hit with a melee weapon, spend a spell slot: +2d8 radiant damage."],
	"evocation": ["School of Evocation", "Sculpt Spells: your area spells never harm the party. Evocation Savant."],
}


# ================================================================ items and loot
## [name, what it is or does, kind]
const ITEMS := {
	"potion_healing": ["Potion of Healing", "Drink it, or pour it into a fallen friend's mouth (an action in combat): regain 2d4+2 hit points.", "potion"],
	"gp": ["gold", "Gold crowns.", "coin"],
	"sp": ["silver", "Silver pennies.", "coin"],
	"iron_ore": ["Iron ore", "For a forge, one day.", "material"],
	"cave_mushrooms": ["Cave mushrooms", "Edible. Mostly.", "material"],
	"scimitar": ["Scimitar", "A goblin's blade, notched and greasy.", "weapon"],
	"spear": ["Spear", "A goblin raider's spear: a fire-hardened shaft and a scrap-iron head.", "weapon"],
	"bone_staff": ["Bone staff", "The shaman's. Still faintly warm at the head.", "weapon"],
	"shortbow": ["Shortbow", "Goblin-made, bound with sinew.", "weapon"],
	"arrows": ["Arrows", "Crude goblin arrows.", "ammo"],
	"bolts": ["Crossbow bolts", "Dwarven bolts, iron-headed.", "ammo"],
	"goblin_totem": ["Goblin totem", "Bones and wire. Worthless, mostly.", "junk"],
	"rat_tail": ["Giant rat's tail", "Somebody pays a bounty for these. Probably.", "junk"],
	"cage_key": ["The cage key", "Iron, heavy, on a greasy thong. The shaman's.", "key"],
	"spellbook": ["Stitchbeard's spellbook", "Runes in three hands. Two of them his.", "gear"],
}

## What a fallen foe has on it: [item, count or [dice n, sides], chance]
const LOOT := {
	"goblin": [["sp", [1, 6], 1.0], ["spear", 1, 0.3], ["goblin_totem", 1, 0.35]],
	"goblin_archer": [["sp", [1, 6], 1.0], ["shortbow", 1, 0.25], ["arrows", [2, 6], 0.8]],
	"goblin_boss": [["cage_key", 1, 1.0], ["gp", [2, 6], 1.0], ["potion_healing", 1, 1.0], ["bone_staff", 1, 1.0], ["goblin_totem", 1, 1.0]],
	"giant_rat": [["rat_tail", 1, 0.6]],
}

const START_INV := {
	"thrain": {"potion_healing": 1, "gp": 10},
	"hrolf": {"potion_healing": 1, "gp": 6},
	"sigrun": {"bolts": 20, "gp": 5},
	"stitchbeard": {"spellbook": 1, "gp": 8},
}


static func roll_loot(sheet_id: String) -> Dictionary:
	var out := {}
	for e in LOOT.get(sheet_id, []):
		if randf() > float(e[2]):
			continue
		var n := 1
		if e[1] is Array:
			n = int(dice(int(e[1][0]), int(e[1][1]))[0])
		else:
			n = int(e[1])
		out[e[0]] = int(out.get(e[0], 0)) + n
	return out


static func inv_text(inv: Dictionary) -> String:
	var bits: Array = []
	for k in inv:
		var nm: String = ITEMS[k][0] if ITEMS.has(k) else str(k)
		bits.append(("%d %s" % [inv[k], nm]) if ITEMS.get(k, ["", "", ""])[2] == "coin" or int(inv[k]) > 1 else nm)
	return ", ".join(bits)


# ================================================================ making a character (build 3)
const ABILITIES := ["str", "dex", "con", "int", "wis", "cha"]
const ABILITY_NAMES := {"str": "Strength", "dex": "Dexterity", "con": "Constitution", "int": "Intelligence", "wis": "Wisdom", "cha": "Charisma"}
## Point buy (SRD 5.1): 27 points, scores 8 to 15 before your race's increases.
const POINT_COST := {8: 0, 9: 1, 10: 2, 11: 3, 12: 4, 13: 5, 14: 7, 15: 9}
const POINTS := 27
## Hill Dwarf (SRD 5.1)
const RACE := {"name": "Hill Dwarf", "bonus": {"con": 2, "wis": 1}, "speed": 25,
	"traits": "Darkvision 60 ft · Dwarven Resilience (advantage against poison, resistance to poison damage) · Dwarven Combat Training · Stonecunning · Dwarven Toughness (+1 hit point a level)"}

## The four classes the party has, until level 5 (Joe, 27 Nov).
const CLASSES := {
	"paladin": {"name": "Paladin", "hit_die": 10, "order": ["str", "cha", "con", "wis", "dex", "int"], "model": "paladin",
		"blurb": "A holy warrior sworn to the forge-god. Heavy armour, a warhammer, healing hands. At level 2: a fighting style, spells, and Divine Smite.",
		"armour": "chain mail and shield", "ac_base": 18, "ac_dex": false,
		"attacks": [["Warhammer", "melee", "str", [1, 8, true], 5, "bludgeoning"]],
		"features": ["lay_on_hands", "divine_sense"], "skills": {"athletics": "str", "religion": "int", "insight": "wis", "persuasion": "cha"}},
	"fighter": {"name": "Fighter", "hit_die": 10, "order": ["str", "con", "dex", "wis", "cha", "int"], "model": "warrior",
		"blurb": "A trained warrior: axe, shield and chain. Second Wind to keep standing. At level 2: Action Surge, a second action once a rest.",
		"armour": "chain mail and shield", "ac_base": 18, "ac_dex": false,
		"attacks": [["Battleaxe", "melee", "str", [1, 8, true], 5, "slashing"]],
		"features": ["second_wind"], "skills": {"athletics": "str", "intimidation": "cha", "perception": "wis"}},
	"ranger": {"name": "Ranger", "hit_die": 10, "order": ["dex", "wis", "con", "str", "int", "cha"], "model": "ranger",
		"blurb": "A hunter of the deep roads. A heavy crossbow, leather, and a sworn hatred of goblinkind. At level 2: a fighting style and spells.",
		"armour": "leather", "ac_base": 11, "ac_dex": true,
		"attacks": [["Heavy Crossbow", "ranged", "dex", [1, 10, true], 100, "piercing"], ["Handaxe", "melee", "str", [1, 6, true], 5, "slashing"]],
		"features": ["favored_enemy"], "skills": {"perception": "wis", "stealth": "dex", "survival": "wis"}},
	"wizard": {"name": "Wizard", "hit_die": 6, "order": ["int", "con", "dex", "wis", "str", "cha"], "model": "mage",
		"blurb": "A runesmith-scholar. Fire Bolt and Magic Missile, and a spellbook to fill. Fragile. At level 2: the School of Evocation and two new spells.",
		"armour": "robes", "ac_base": 10, "ac_dex": true,
		"attacks": [["Fire Bolt", "spell", "int", [1, 10, false], 120, "fire"], ["Quarterstaff", "melee", "str", [1, 6, true], 5, "bludgeoning"]],
		"features": ["magic_missile", "arcane_recovery"], "slots": 2, "skills": {"arcana": "int", "history": "int", "investigation": "int"}},
}

const PORTRAITS := [
	["res://art/concepts/player_portraits/base.png", "Plain"],
	["res://art/concepts/player_portraits/beard.png", "Great beard"],
	["res://art/concepts/player_portraits/hair_face.png", "Scarred"],
	["res://art/concepts/player_portraits/armour_colour.png", "Bright steel"],
]


## A character sheet from the creator's choices: scores before race, class, name, portrait.
static func make_sheet(nm: String, cls: String, base: Dictionary, portrait: String) -> Dictionary:
	var c: Dictionary = CLASSES[cls]
	var sh := {"name": nm, "class": c["name"], "cls": cls, "level": 1, "model": c["model"], "colour": Color(0.95, 0.72, 0.3),
		"portrait": portrait, "speed": RACE["speed"], "hit_die": c["hit_die"], "attacks": (c["attacks"] as Array).duplicate(true),
		"features": (c["features"] as Array).duplicate(), "skills": (c["skills"] as Dictionary).duplicate(), "player": true}
	for k in ABILITIES:
		sh[k] = int(base[k]) + int((RACE["bonus"] as Dictionary).get(k, 0))
	sh["ac"] = int(c["ac_base"]) + (mini(mod(int(sh["dex"])), 99) if c["ac_dex"] else 0)
	sh["ac_note"] = c["armour"]
	sh["hp"] = int(c["hit_die"]) + mod(int(sh["con"])) + 1
	if c.has("slots"):
		sh["slots"] = c["slots"]
	return sh


# ================================================================ level 2 (the quest's end: milestone levelling)
## What each class gets, and the choices it makes.
const LEVEL2 := {
	"paladin": {"gains": "Fighting Style · Spellcasting (two 1st-level slots) · Divine Smite (spend a slot when you hit: +2d8 radiant)",
		"styles": ["defense", "dueling"], "spells": ["cure_wounds", "shield_of_faith", "divine_favor"], "pick": 2, "slots": 2},
	"fighter": {"gains": "Action Surge: once a rest, take a second action on your turn", "styles": [], "spells": [], "pick": 0, "slots": 0},
	"ranger": {"gains": "Fighting Style · Spellcasting (two 1st-level slots, two spells known)",
		"styles": ["archery", "defense", "dueling"], "spells": ["hunters_mark", "cure_wounds", "longstrider"], "pick": 2, "slots": 2},
	"wizard": {"gains": "Arcane Tradition: School of Evocation (your area spells spare your friends) · two new spells · a third 1st-level slot",
		"styles": [], "spells": ["burning_hands", "thunderwave"], "pick": 2, "slots": 3},
}

const STYLES := {
	"defense": ["Defense", "+1 to AC while you wear armour."],
	"dueling": ["Dueling", "+2 damage with a one-handed melee weapon."],
	"archery": ["Archery", "+2 to hit with ranged weapons."],
}

const SPELLS := {
	"cure_wounds": ["Cure Wounds", "1st level, an action, touch: heal 1d8 + your spellcasting modifier."],
	"shield_of_faith": ["Shield of Faith", "1st level, a bonus action: +2 AC to you or a friend within 18 m, for the fight."],
	"divine_favor": ["Divine Favor", "1st level, a bonus action: your weapon hits deal +1d4 radiant, for the fight."],
	"hunters_mark": ["Hunter's Mark", "1st level, a bonus action: mark a foe; your weapon hits on it deal +1d6."],
	"longstrider": ["Longstrider", "1st level, an action: a friend's speed +3 m, for the rest of the day."],
	"burning_hands": ["Burning Hands", "1st level, an action: a sheet of flame 4.5 m ahead; each foe in it saves (Dexterity) or takes 3d6 fire, half on a save."],
	"thunderwave": ["Thunderwave", "1st level, an action: a wave of force from you, 4.5 m; each foe in it saves (Constitution) or takes 2d8 thunder, half on a save."],
}


const MAX_LEVEL := 5          # (Joe, 27 Nov) the four classes go to level 5; more classes after that


## Level 2 on a sheet: the hit points the player chose (rolled or the average), and their picks.
static func level_up(sh: Dictionary, hp_gain: int, style: String, spells: Array) -> void:
	var cls := str(sh.get("cls", ""))
	var L2: Dictionary = LEVEL2.get(cls, {})
	sh["level"] = 2
	sh["hp"] = int(sh["hp"]) + hp_gain
	var f: Array = sh["features"]
	match cls:
		"paladin":
			f.append("divine_smite")
		"fighter":
			f.append("action_surge")
		"wizard":
			f.append("evocation")
	if style != "":
		sh["style"] = style
		if style == "defense":
			sh["ac"] = int(sh["ac"]) + 1
			sh["ac_note"] = str(sh["ac_note"]) + ", Defense"
	if not spells.is_empty():
		sh["spells"] = spells.duplicate()
	if int(L2.get("slots", 0)) > 0:
		sh["slots"] = int(L2["slots"])


## Average hit points a level (SRD): half the die plus one, then Constitution, then Dwarven Toughness.
static func hp_average(sh: Dictionary) -> int:
	return int(sh["hit_die"]) / 2 + 1 + mod(int(sh["con"])) + 1


# ================================================================ the art's models (build 3.1)
## Weapons in hand: [weapon glb, "R" right hand / "L" left hand]
const ARMS := {
	"paladin": [["warhammer", "R"]],
	"warrior": [["war_axe", "R"], ["round_shield", "L"]],
	"ranger": [["crossbow", "R"]],
	"mage": [["rune_staff", "R"]],
	"goblin_raider": [["goblin_spear", "R"]],
	"goblin_archer": [["goblin_bow", "L"]],
	"goblin_shaman": [["shaman_staff", "R"]],
}
## Grip: [haft direction, facing, slide along the haft in metres], in the character's frame (+Z ahead, +X its left).
const GRIPS := {
	"warhammer": [Vector3(0, 0.75, 0.65), Vector3(0, -0.65, 0.75), -0.12],
	"war_axe": [Vector3(0, 0.75, 0.65), Vector3(0, -0.65, 0.75), -0.12],
	"round_shield": [Vector3(0, 1, 0), Vector3(0.8, 0, 0.6), -0.37],
	"crossbow": [Vector3(1, 0, 0), Vector3(0, 1, 0), 0.0],
	"rune_staff": [Vector3(0, 1, 0.15), Vector3(0, 0, 1), -0.6],
	"goblin_spear": [Vector3(0, 1, 0.35), Vector3(0, 0, 1), -0.7],
	"goblin_bow": [Vector3(0, 1, 0.1), Vector3(1, 0, 0), -0.5],
	"shaman_staff": [Vector3(0, 1, 0.15), Vector3(0, 0, 1), -0.55],
}
## Glowing runes (art-style glow rules): the paladin's hammer amber, the mage's staff blue
const WEAPON_GLOW := {
	"warhammer": Color(1.0, 0.55, 0.2),
	"rune_staff": Color(0.35, 0.6, 1.0),
	"shaman_staff": Color(0.45, 1.0, 0.3),
}
## Models that don't face +Z out of the box
const MODEL_YAW := {}
