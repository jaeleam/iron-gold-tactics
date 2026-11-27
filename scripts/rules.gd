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
	"thrain": {
		"name": "Thrain", "class": "Paladin of Moradin", "level": 1, "model": "crew_dwarf", "colour": Color(0.95, 0.78, 0.4),
		"str": 16, "dex": 10, "con": 16, "int": 8, "wis": 10, "cha": 14,
		"ac": 18, "ac_note": "chain mail, shield", "hp": 13, "speed": 25, "hit_die": 10,
		"attacks": [["Warhammer", "melee", "str", [1, 8, true], 5, "bludgeoning"]],
		"features": ["lay_on_hands", "divine_sense"],
		"skills": {"athletics": "str", "religion": "int", "insight": "wis", "persuasion": "cha"},
	},
	"sigrun": {
		"name": "Sigrun", "class": "Fighter", "level": 1, "model": "sigrun", "colour": Color(0.85, 0.45, 0.35),
		"str": 16, "dex": 12, "con": 15, "int": 10, "wis": 12, "cha": 9,
		"ac": 16, "ac_note": "chain mail", "hp": 12, "speed": 25, "hit_die": 10,
		"attacks": [["Greataxe", "melee", "str", [1, 12, true], 5, "slashing"]],
		"features": ["second_wind"],
		"skills": {"athletics": "str", "intimidation": "cha", "perception": "wis"},
	},
	"rivet": {
		"name": "Rivet", "class": "Ranger", "level": 1, "model": "rivet", "colour": Color(0.5, 0.8, 0.45),
		"str": 12, "dex": 16, "con": 14, "int": 10, "wis": 14, "cha": 8,
		"ac": 14, "ac_note": "leather", "hp": 12, "speed": 25, "hit_die": 10,
		"attacks": [["Heavy Crossbow", "ranged", "dex", [1, 10, true], 100, "piercing"], ["Handaxe", "melee", "str", [1, 6, true], 5, "slashing"]],
		"features": ["favored_enemy"],
		"skills": {"perception": "wis", "stealth": "dex", "survival": "wis"},
	},
	"stitchbeard": {
		"name": "Stitchbeard", "class": "Wizard", "level": 1, "model": "stitchbeard", "colour": Color(0.55, 0.65, 1.0),
		"str": 10, "dex": 14, "con": 14, "int": 16, "wis": 12, "cha": 8,
		"ac": 12, "ac_note": "robes", "hp": 8, "speed": 25, "hit_die": 6,
		"attacks": [["Fire Bolt", "spell", "int", [1, 10, false], 120, "fire"], ["Quarterstaff", "melee", "str", [1, 6, true], 5, "bludgeoning"]],
		"features": ["magic_missile", "arcane_recovery"],
		"slots": 2,
		"skills": {"arcana": "int", "history": "int", "investigation": "int"},
	},
	"goblin": {
		"name": "Goblin", "class": "Small humanoid (goblinoid)", "level": 0, "model": "goblin", "colour": Color(0.5, 0.65, 0.3),
		"str": 8, "dex": 14, "con": 10, "int": 10, "wis": 8, "cha": 8,
		"ac": 15, "ac_note": "leather, shield", "hp": 7, "hp_dice": [2, 6, 0], "speed": 30, "xp": 50,
		"attacks": [["Scimitar", "melee", "dex", [1, 6, true], 5, "slashing"]],
		"prof": 2,
		"nimble_escape": true,
	},
	"goblin_archer": {
		"name": "Goblin Archer", "class": "Small humanoid (goblinoid)", "level": 0, "model": "goblin", "colour": Color(0.55, 0.6, 0.3),
		"str": 8, "dex": 14, "con": 10, "int": 10, "wis": 8, "cha": 8,
		"ac": 13, "ac_note": "leather", "hp": 7, "hp_dice": [2, 6, 0], "speed": 30, "xp": 50,
		"attacks": [["Shortbow", "ranged", "dex", [1, 6, true], 80, "piercing"], ["Scimitar", "melee", "dex", [1, 6, true], 5, "slashing"]],
		"prof": 2,
		"nimble_escape": true,
	},
	"goblin_boss": {
		"name": "Goblin Boss", "class": "Small humanoid (goblinoid)", "level": 0, "model": "goblin_boss", "colour": Color(0.45, 0.55, 0.25),
		"str": 10, "dex": 14, "con": 10, "int": 10, "wis": 8, "cha": 10,
		"ac": 17, "ac_note": "chain shirt, shield", "hp": 21, "hp_dice": [6, 6, 0], "speed": 30, "xp": 200,
		"attacks": [["Scimitar", "melee", "dex", [1, 6, true], 5, "slashing"]],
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

const PARTY := ["thrain", "sigrun", "rivet", "stitchbeard"]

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
	"shortbow": ["Shortbow", "Goblin-made, bound with sinew.", "weapon"],
	"arrows": ["Arrows", "Crude goblin arrows.", "ammo"],
	"bolts": ["Crossbow bolts", "Dwarven bolts, iron-headed.", "ammo"],
	"goblin_totem": ["Goblin totem", "Bones and wire. Worthless, mostly.", "junk"],
	"rat_tail": ["Giant rat's tail", "Somebody pays a bounty for these. Probably.", "junk"],
	"cage_key": ["The cage key", "Iron, heavy, on a greasy thong. The goblin boss's.", "key"],
	"spellbook": ["Stitchbeard's spellbook", "Runes in three hands. Two of them his.", "gear"],
}

## What a fallen foe has on it: [item, count or [dice n, sides], chance]
const LOOT := {
	"goblin": [["sp", [1, 6], 1.0], ["scimitar", 1, 0.3], ["goblin_totem", 1, 0.35]],
	"goblin_archer": [["sp", [1, 6], 1.0], ["shortbow", 1, 0.25], ["arrows", [2, 6], 0.8]],
	"goblin_boss": [["cage_key", 1, 1.0], ["gp", [2, 6], 1.0], ["potion_healing", 1, 1.0], ["scimitar", 1, 1.0]],
	"giant_rat": [["rat_tail", 1, 0.6]],
}

const START_INV := {
	"thrain": {"potion_healing": 1, "gp": 10},
	"sigrun": {"potion_healing": 1, "gp": 6},
	"rivet": {"bolts": 20, "gp": 5},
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
