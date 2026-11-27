class_name Combat
extends Node
## Turn-based combat by the SRD 5.1 rules: initiative, a move, an action and a bonus action a turn, attack rolls
## against Armour Class, damage dice, critical hits on a natural 20, death saving throws at 0 hit points. Every roll
## is written out in the log: the die, the bonus, the total, what it was against, and what came of it.

var g: Node3D
var on := false
var order: Array = []
var idx := 0
var round_n := 0
var cur: Unit = null
var move_left := 0.0
var action_left := 0
var bonus_left := 0
var pending := {}              # what the next click on a creature does: {"type": "attack", "i": 0} / lay / mm
var busy := false
var foes: Array = []

const REACH := 2.3             # 5 ft of reach, measured centre to centre on the map
const C_HIT := "#8fe07a"
const C_MISS := "#e07a6a"
const C_DIE := "#f0d080"
const C_DIM := "#9a958a"


func _init(game: Node3D) -> void:
	g = game


func L(txt: String) -> void:
	g.ui.write(txt)


func nm(u: Unit) -> String:
	var c: Color = u.sheet["colour"] if u.team == "party" else Color(0.95, 0.55, 0.45)
	return "[b][color=#%s]%s[/color][/b]" % [c.to_html(false), u.sheet["name"]]


func die_txt(rolls: Array, kept: int) -> String:
	if rolls.size() == 1:
		return "[color=%s]%d[/color]" % [C_DIE, kept]
	var parts: Array = []
	for r in rolls:
		parts.append(("[color=%s]%d[/color]" % [C_DIE, r]) if int(r) == kept else ("[color=%s][s]%d[/s][/color]" % [C_DIM, r]))
	return " / ".join(parts)


# ================================================================ starting, and turns
func start(group: Array) -> void:
	on = true
	foes = group
	busy = true
	g.ui.flash_banner("COMBAT")
	L("\n[color=#e8c46a][b]— Combat! Roll for initiative —[/b][/color]")
	order.clear()
	for u in g.party + foes:
		if not u.alive:
			continue
		var r: Array = Rules.d20()
		var m: int = u.mod("dex")
		var tot: int = int(r[0]) + m
		u.set_meta("init", tot)
		u.set_meta("init_dex", int(u.sheet["dex"]))
		order.append(u)
		L("%s rolls initiative: d20 %s %s = [b]%d[/b]" % [nm(u), die_txt(r[1], r[0]), Rules.sgn(m), tot])
		u.stop()
	order.sort_custom(func(a, b): return a.get_meta("init") > b.get_meta("init") or (a.get_meta("init") == b.get_meta("init") and a.get_meta("init_dex") > b.get_meta("init_dex")))
	round_n = 1
	idx = -1
	await g.get_tree().create_timer(0.8).timeout
	busy = false
	next_turn()


func next_turn() -> void:
	if not on:
		return
	if check_end():
		return
	idx += 1
	if idx >= order.size():
		idx = 0
		round_n += 1
		L("[color=#c9a46a]— Round %d —[/color]" % round_n)
	cur = order[idx]
	if not cur.alive:
		next_turn()
		return
	move_left = cur.speed_m()
	action_left = 1
	bonus_left = 1
	pending = {}
	cur.reacted = false
	g.ui.set_turns(order, cur, round_n)
	g.ui.refresh_party(cur if cur.team == "party" else null)
	g.focus(cur)
	if cur.team == "party":
		if cur.down:
			await death_save(cur)
			await g.get_tree().create_timer(0.6).timeout
			next_turn()
			return
		g.select_ring(cur)
		party_bar()
	else:
		g.select_ring(cur)
		g.ui.set_actions("%s's turn" % cur.sheet["name"], [])
		g.range_ring(null, 0)
		await ai_turn(cur)
		if on:
			next_turn()


func end_turn() -> void:
	if busy or cur == null or cur.team != "party":
		return
	g.range_ring(null, 0)
	next_turn()


func check_end() -> bool:
	var foes_up := false
	for f in foes:
		if f.alive:
			foes_up = true
	var party_up := false
	for p in g.party:
		if p.alive and not p.down:
			party_up = true
	if foes_up and party_up:
		return false
	on = false
	g.range_ring(null, 0)
	g.ui.set_turns([], null, 0)
	if not foes_up:
		var xp := 0
		for f in foes:
			xp += int(f.sheet.get("xp", 0))
		L("[color=#e8c46a][b]— Victory —[/b][/color]  %d XP, shared: %d each." % [xp, xp / max(1, g.party.size())])
		for p in g.party:
			if p.alive and p.down:
				p.remove_meta("saves")
				p.heal(1)
				L("%s comes round, at 1 hit point." % nm(p))
		g.combat_over(true)
	else:
		L("[color=%s][b]— The party falls —[/b][/color]" % C_MISS)
		g.combat_over(false)
	return true


# ================================================================ the party's turn
func party_bar() -> void:
	var u := cur
	var items: Array = []
	var atks: Array = u.sheet["attacks"]
	for i in atks.size():
		var a: Array = atks[i]
		var hit := to_hit(u, a)
		items.append(["atk:%d" % i, "%s  (%s, %s)" % [a[0], Rules.sgn(hit), dmg_text(u, a)], action_left > 0,
			"%s attack. Roll a d20 %s against the target's Armour Class; on a hit, %s %s damage. A 20 is a critical hit: roll the damage dice twice." % [a[1], Rules.sgn(hit), dmg_text(u, a), a[5]]])
	var f: Array = u.sheet.get("features", [])
	if "lay_on_hands" in f:
		items.append(["lay", "Lay on Hands (%d)" % int(u.used["lay_on_hands"]), action_left > 0 and int(u.used["lay_on_hands"]) > 0, Rules.FEATURES["lay_on_hands"][1]])
	if "second_wind" in f:
		items.append(["sw", "Second Wind", bonus_left > 0 and int(u.used["second_wind"]) > 0, Rules.FEATURES["second_wind"][1]])
	if "magic_missile" in f:
		items.append(["mm", "Magic Missile (%d)" % int(u.used["slots"]), action_left > 0 and int(u.used["slots"]) > 0, Rules.FEATURES["magic_missile"][1]])
	var pots := int(u.inv.get("potion_healing", 0))
	if pots > 0:
		items.append(["potion", "Potion (%d)" % pots, action_left > 0, Rules.ITEMS["potion_healing"][1]])
	items.append(["dash", "Dash", action_left > 0, "Your action: move as far again this turn."])
	items.append(["end", "End Turn", true, "Space"])
	var what := ""
	if pending.has("type"):
		what = "  ·  choose a target (right click to cancel)"
	g.ui.set_actions("%s's turn  ·  move %.1f m  ·  action %s  ·  bonus %s%s" % [u.sheet["name"], move_left, "✓" if action_left > 0 else "—", "✓" if bonus_left > 0 else "—", what], items)
	g.range_ring(u, move_left)
	var rr := 0.0
	if str(pending.get("type", "")) == "attack":
		var pa: Array = atks[int(pending["i"])]
		if str(pa[1]) != "melee":
			rr = float(pa[4]) / 5.0 * Rules.M
	elif str(pending.get("type", "")) == "mm":
		rr = 36.0
	g.attack_ring(u, rr)


func act(id: String) -> void:
	if busy or not on or cur == null or cur.team != "party":
		return
	match id:
		"end":
			end_turn()
			return
		"dash":
			if action_left > 0:
				action_left = 0
				move_left += cur.speed_m()
				L("%s dashes: %.1f m more to move." % [nm(cur), cur.speed_m()])
		"sw":
			if bonus_left > 0 and int(cur.used["second_wind"]) > 0:
				bonus_left = 0
				cur.used["second_wind"] = 0
				var r: Array = Rules.dice(1, 10)
				var n: int = int(r[0]) + 1
				L("%s takes a Second Wind: 1d10+1 = %s +1 = [b]%d[/b] hit points." % [nm(cur), die_txt(r[1], r[0]), n])
				cur.heal(n)
				g.ui.refresh_party(cur)
		"lay", "mm", "potion":
			pending = {"type": id}
		_:
			if id.begins_with("atk:"):
				pending = {"type": "attack", "i": int(id.substr(4))}
	party_bar()


func cancel() -> void:
	if pending.has("type"):
		pending = {}
		party_bar()


## A click on the ground on your turn: walk there, as far as your movement allows.
func click_ground(p: Vector3) -> void:
	if busy or not on or cur == null or cur.team != "party" or cur.down:
		return
	if pending.has("type"):
		cancel()
		return
	var path: PackedVector3Array = g.path_between(cur.global_position, p)
	path = trim(path, move_left)
	if path.size() < 2:
		return
	var used := plen(path)
	move_left -= used
	busy = true
	var ok := await provoke(cur, path[path.size() - 1])
	if ok:
		cur.walk(path)
		await cur.arrived
	busy = false
	if on and cur.team == "party":
		party_bar()
	check_end()


## A click on a creature on your turn: whatever's pending, on them.
func click_unit(t: Unit) -> void:
	if busy or not on or cur == null or cur.team != "party" or cur.down:
		return
	if not pending.has("type"):
		if t.team == "foe" and action_left > 0:
			pending = {"type": "attack", "i": 0}          # a plain click on a foe: your first weapon
		else:
			return
	var kind := str(pending["type"])
	if kind == "attack":
		var a: Array = (cur.sheet["attacks"] as Array)[int(pending["i"])]
		if t.team != "foe" or not t.alive:
			return
		if not in_reach(cur, t, a):
			# (Joe, 27 Nov) close the distance first, if the movement's there, then swing or shoot
			busy = true
			var moved := await approach(cur, t, a)
			busy = false
			if not moved or not in_reach(cur, t, a):
				L("[color=%s]%s is out of %s's reach (%.1f m away; %.1f m of movement left).[/color]" % [C_DIM, t.sheet["name"], a[0], cur.global_position.distance_to(t.global_position), move_left])
				party_bar()
				return
		action_left = 0
		pending = {}
		busy = true
		await attack(cur, t, a)
		busy = false
	elif kind == "lay":
		if t.team != "party" or not t.alive or cur.global_position.distance_to(t.global_position) > REACH:
			L("[color=%s]Lay on Hands: touch an ally (or yourself) within reach.[/color]" % C_DIM)
			return
		var need: int = t.max_hp - t.hp
		var n: int = mini(int(cur.used["lay_on_hands"]), maxi(need, 0))
		if n <= 0:
			L("[color=%s]%s isn't hurt.[/color]" % [C_DIM, t.sheet["name"]])
			return
		action_left = 0
		pending = {}
		cur.used["lay_on_hands"] = int(cur.used["lay_on_hands"]) - n
		cur.lunge(t.global_position, "spell")
		L("%s lays hands on %s, Moradin's light under the palm: [b]%d[/b] hit points (%d left in the pool)." % [nm(cur), nm(t), n, int(cur.used["lay_on_hands"])])
		if t.down:
			t.remove_meta("saves")
		t.heal(n)
	elif kind == "potion":
		if t.team != "party" or not t.alive or cur.global_position.distance_to(t.global_position) > REACH:
			L("[color=%s]A potion: yourself, or a friend within reach.[/color]" % C_DIM)
			return
		action_left = 0
		pending = {}
		cur.inv["potion_healing"] = int(cur.inv["potion_healing"]) - 1
		if int(cur.inv["potion_healing"]) <= 0:
			cur.inv.erase("potion_healing")
		var r: Array = Rules.dice(2, 4)
		var n: int = int(r[0]) + 2
		L("%s %s a Potion of Healing: 2d4+2 = %s +2 = [b]%d[/b] hit points." % [nm(cur), "drinks" if t == cur else "pours into %s's mouth" % nm(t), "+".join(r[1].map(func(x): return "[color=%s]%d[/color]" % [C_DIE, x])), n])
		if t.down:
			t.remove_meta("saves")
		t.heal(n)
	elif kind == "mm":
		if t.team != "foe" or not t.alive or cur.global_position.distance_to(t.global_position) > 36.0 or not g.los(cur, t):
			L("[color=%s]Magic Missile: a foe you can see, within 36 m.[/color]" % C_DIM)
			return
		action_left = 0
		pending = {}
		cur.used["slots"] = int(cur.used["slots"]) - 1
		busy = true
		cur.lunge(t.global_position, "spell")
		L("%s casts [b]Magic Missile[/b] at %s (a 1st-level slot, %d left): three darts that never miss." % [nm(cur), nm(t), int(cur.used["slots"])])
		var total := 0
		var bits: Array = []
		for k in 3:
			var r: Array = Rules.dice(1, 4)
			total += int(r[0]) + 1
			bits.append("%s+1" % die_txt(r[1], r[0]))
			g.projectile(cur, t, Color(0.6, 0.7, 1.0), 0.12 * k)
		await g.get_tree().create_timer(0.55).timeout
		L("   1d4+1 ×3: %s = [b]%d[/b] force damage." % [", ".join(bits), total])
		t.hurt(total)
		after_hit(t)
		busy = false
	g.ui.refresh_party(cur)
	if on and cur.team == "party":
		party_bar()
	check_end()


func in_reach(a: Unit, t: Unit, atk: Array) -> bool:
	var d := a.global_position.distance_to(t.global_position)
	if str(atk[1]) == "melee":
		return d <= REACH
	return d <= float(atk[4]) / 5.0 * Rules.M and g.los(a, t)


## Walk towards a target until it's in reach (melee) or in range with a clear line (ranged), as far as the movement
## left allows. Returns whether it moved at all.
func approach(u: Unit, t: Unit, atk: Array) -> bool:
	var path: PackedVector3Array = g.path_between(u.global_position, t.global_position)
	if path.size() < 2:
		return false
	var want := plen(path)
	if str(atk[1]) == "melee":
		want = maxf(0.0, want - (REACH - 0.4))
	else:
		# walk until in range and in sight: step along the path
		var rng_m := float(atk[4]) / 5.0 * Rules.M
		var dist := 0.0
		var found := -1.0
		for i in range(1, path.size()):
			var seg := path[i - 1].distance_to(path[i])
			var steps := maxi(1, int(seg / 0.5))
			for k in steps:
				var p := path[i - 1].lerp(path[i], float(k + 1) / steps)
				var d := dist + seg * float(k + 1) / steps
				if p.distance_to(t.global_position) <= rng_m - 0.5 and g.los_from(p, t):
					found = d
					break
			if found >= 0.0:
				break
			dist += seg
		want = found if found >= 0.0 else want
	if want > move_left + 0.01:
		return false
	var cut := trim(path, want)
	if cut.size() < 2:
		return false
	move_left -= plen(cut)
	var ok := await provoke(u, cut[cut.size() - 1])
	if not ok:
		return false
	u.walk(cut)
	await u.arrived
	return true


## Opportunity attacks (SRD 5.1): leaving a hostile creature's reach lets it make one melee attack, using its
## reaction (one a round). Goblins slip away with Nimble Escape (a free Disengage). Returns false if the mover drops.
func provoke(u: Unit, end: Vector3) -> bool:
	var hostiles: Array = foes if u.team == "party" else g.party
	for h in hostiles:
		if not h.alive or h.down or h.reacted:
			continue
		var close: bool = h.global_position.distance_to(u.global_position) <= REACH
		var leaves: bool = h.global_position.distance_to(end) > REACH
		if not (close and leaves):
			continue
		if u.sheet.get("nimble_escape", false):
			L("%s slips away from %s (Nimble Escape: no opportunity attack)." % [nm(u), nm(h)])
			continue
		var melee: Array = []
		for a in h.sheet["attacks"]:
			if str(a[1]) == "melee":
				melee = a
				break
		if melee.is_empty():
			continue
		h.reacted = true
		L("[color=#e8c46a]Opportunity attack![/color] %s leaves %s's reach." % [nm(u), nm(h)])
		await attack(h, u, melee)
		after_hit(u)
		if not u.alive or u.down:
			return false
	return true


# ================================================================ the attack roll
## The chance to hit, as the bar and the hover show it (Baldur's Gate shows it; the rolls are still rolled).
func chance(a: Unit, t: Unit, atk: Array) -> float:
	var need := int(t.sheet["ac"]) - to_hit(a, atk)
	var p := clampf((21.0 - need) / 20.0, 0.05, 0.95)
	var adv := 0
	if str(atk[1]) != "melee":
		for e in (foes if a.team == "party" else g.party):
			if e.alive and not e.down and e.global_position.distance_to(a.global_position) <= REACH:
				adv = -1
	if t.down and str(atk[1]) == "melee":
		adv = 1
	if adv > 0:
		p = 1.0 - (1.0 - p) * (1.0 - p)
	elif adv < 0:
		p = p * p
	return p


func to_hit(u: Unit, a: Array) -> int:
	return u.mod(str(a[2])) + Rules.prof(u.sheet)


func dmg_text(u: Unit, a: Array) -> String:
	var d: Array = a[3]
	return Rules.dmg_text([d[0], d[1], u.mod(str(a[2])) if bool(d[2]) else 0])


func attack(a: Unit, t: Unit, atk: Array) -> void:
	var adv := 0
	var why := ""
	if str(atk[1]) != "melee":
		for e in (foes if a.team == "party" else g.party):
			if e.alive and not e.down and e.global_position.distance_to(a.global_position) <= REACH:
				adv = -1
				why = " (disadvantage: an enemy within reach)"
				break
	if t.down and str(atk[1]) == "melee":
		adv = 1
		why = " (advantage: the target's down)"
	if a.sheet.get("pack_tactics", false):
		for f2 in (foes if a.team == "foe" else g.party):
			if f2 != a and f2.alive and not f2.down and f2.global_position.distance_to(t.global_position) <= REACH:
				adv = 1 if adv >= 0 else 0
				why = " (advantage: Pack Tactics)"
				break
	var r: Array = Rules.d20(adv)
	var roll: int = r[0]
	var bonus := to_hit(a, atk)
	var tot := roll + bonus
	var ac: int = int(t.sheet["ac"])
	var crit := roll == 20
	var hit := crit or (roll != 1 and tot >= ac)
	a.lunge(t.global_position, str(atk[1]))
	if str(atk[1]) != "melee":
		g.projectile(a, t, Color(1.0, 0.55, 0.2) if str(atk[1]) == "spell" else Color(0.85, 0.8, 0.7), 0.0)
	await g.get_tree().create_timer(0.45).timeout
	var verdict := ""
	if crit:
		verdict = "[color=%s][b]CRITICAL HIT[/b][/color]" % C_HIT
	elif roll == 1:
		verdict = "[color=%s]a natural 1: miss[/color]" % C_MISS
	elif hit:
		verdict = "[color=%s]hit[/color]" % C_HIT
	else:
		verdict = "[color=%s]miss[/color]" % C_MISS
	L("%s attacks %s with %s%s: d20 %s %s = [b]%d[/b] vs AC %d — %s" % [nm(a), nm(t), atk[0], why, die_txt(r[1], roll), Rules.sgn(bonus), tot, ac, verdict])
	if not hit:
		t.float_text("miss", Color(0.8, 0.8, 0.8))
		return
	var d: Array = atk[3]
	var n: int = int(d[0]) * (2 if crit else 1)
	var dr: Array = Rules.dice(n, int(d[1]))
	var m: int = a.mod(str(atk[2])) if bool(d[2]) else 0
	var dmg: int = maxi(1, int(dr[0]) + m)
	var dice_s := "%dd%d" % [n, int(d[1])]
	var parts: Array = []
	for x in dr[1]:
		parts.append("[color=%s]%d[/color]" % [C_DIE, x])
	L("   damage %s%s: %s%s = [b]%d[/b] %s" % [dice_s, Rules.sgn(m) if m != 0 else "", " + ".join(parts), (" " + Rules.sgn(m)) if m != 0 else "", dmg, atk[5]])
	var was_down := t.down
	t.hurt(dmg)
	if was_down and t.alive:
		save_fail(t, 2 if crit else 1, "the blow lands on a fallen body")
	after_hit(t)


func after_hit(t: Unit) -> void:
	if t.team == "foe" and not t.alive:
		L("   %s falls." % nm(t))
	elif t.team == "party" and t.down and (t.get_meta("saves") if t.has_meta("saves") else null) == null and t.alive:
		t.set_meta("saves", [0, 0])
		L("   %s drops, unconscious. [color=%s](Death saving throws each turn: three successes and they're stable, three failures and they die.)[/color]" % [nm(t), C_DIM])
	g.ui.refresh_party(cur if cur and cur.team == "party" else null)


# ================================================================ dying
func death_save(u: Unit) -> void:
	var s = (u.get_meta("saves") if u.has_meta("saves") else null)
	if s == null:
		s = [0, 0]
	if int(s[0]) >= 3:
		L("%s is stable, unconscious." % nm(u))
		return
	var r: Array = Rules.d20()
	var roll: int = r[0]
	if roll == 20:
		L("%s death saving throw: d20 %s — [color=%s][b]a natural 20![/b][/color] Back up with 1 hit point." % [nm(u), die_txt(r[1], roll), C_HIT])
		u.remove_meta("saves")
		u.heal(1)
	elif roll == 1:
		L("%s death saving throw: d20 %s — [color=%s]a natural 1: two failures[/color]" % [nm(u), die_txt(r[1], roll), C_MISS])
		save_fail(u, 2, "")
	elif roll >= 10:
		s[0] = int(s[0]) + 1
		u.set_meta("saves", s)
		L("%s death saving throw: d20 %s vs 10 — [color=%s]success[/color] (%d of 3%s)" % [nm(u), die_txt(r[1], roll), C_HIT, s[0], ", stable" if int(s[0]) >= 3 else ""])
	else:
		L("%s death saving throw: d20 %s vs 10 — [color=%s]failure[/color]" % [nm(u), die_txt(r[1], roll), C_MISS])
		save_fail(u, 1, "")
	g.ui.refresh_party(null)


func save_fail(u: Unit, n: int, why: String) -> void:
	var s = (u.get_meta("saves") if u.has_meta("saves") else null)
	if s == null:
		s = [0, 0]
	s[1] = int(s[1]) + n
	u.set_meta("saves", s)
	if why != "":
		L("   %s: %s, %d death save failure%s (%d of 3)." % [nm(u), why, n, "s" if n > 1 else "", mini(3, int(s[1]))])
	if int(s[1]) >= 3:
		u.alive = false
		u.ring.visible = false
		L("   [color=%s][b]%s dies.[/b][/color]" % [C_MISS, u.sheet["name"]])


# ================================================================ the goblins' turns
func ai_turn(u: Unit) -> void:
	busy = true
	await g.get_tree().create_timer(0.45).timeout
	var target: Unit = null
	var best := INF
	for p in g.party:
		if not p.alive or p.down:
			continue
		var d := u.global_position.distance_to(p.global_position)
		if d < best:
			best = d
			target = p
	if target == null:
		busy = false
		return
	var atks: Array = u.sheet["attacks"]
	var ranged: Array = []
	var melee: Array = []
	for a in atks:
		if str(a[1]) == "melee":
			melee = a
		elif ranged.is_empty():
			ranged = a
	var adjacent := best <= REACH
	# an archer with a clear shot and nobody in its face shoots from where it stands
	if not ranged.is_empty() and not adjacent and in_reach(u, target, ranged):
		await attack(u, target, ranged)
		busy = false
		return
	if not adjacent:
		var path: PackedVector3Array = g.path_between(u.global_position, target.global_position)
		path = trim(path, maxf(0.0, plen(path) - 1.4))
		path = trim(path, u.speed_m())
		if path.size() >= 2:
			if await provoke(u, path[path.size() - 1]):
				u.walk(path)
				await u.arrived
		if not u.alive:
			busy = false
			return
		adjacent = u.global_position.distance_to(target.global_position) <= REACH
	if adjacent and not melee.is_empty():
		var n := int(u.sheet.get("multiattack", 1))
		for k in n:
			if not target.alive:
				break
			await attack(u, target, melee)
			await g.get_tree().create_timer(0.35).timeout
	elif not ranged.is_empty() and in_reach(u, target, ranged):
		await attack(u, target, ranged)
	await g.get_tree().create_timer(0.3).timeout
	busy = false


# ================================================================ paths
static func plen(p: PackedVector3Array) -> float:
	var t := 0.0
	for i in range(1, p.size()):
		t += p[i - 1].distance_to(p[i])
	return t


## The path cut short at a length.
static func trim(p: PackedVector3Array, max_len: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	if p.is_empty():
		return out
	out.append(p[0])
	var left := max_len
	for i in range(1, p.size()):
		var seg := p[i - 1].distance_to(p[i])
		if seg <= left:
			out.append(p[i])
			left -= seg
		else:
			if left > 0.05:
				out.append(p[i - 1].lerp(p[i], left / seg))
			break
	return out
