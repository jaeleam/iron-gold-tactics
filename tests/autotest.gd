extends Node
## Plays the slice through on its own: the tavern, the notice, the street, the mine, three fights (the party picks
## the nearest goblin and attacks it), the cage. Photographs as it goes to /tmp/igt_*.png and prints the log.
##   godot --path . -- --autotest [--shots]

var g


func shot(n: String) -> void:
	if not "--shots" in OS.get_cmdline_user_args():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/igt_%s.png" % n)
	print("shot ", n)


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.substr(k.length() + 3)
	return d


func _ready() -> void:
	g = get_parent()
	# (build 3) the creator: pick a class (--class=paladin|fighter|ranger|wizard), roll the scores, begin
	while g.creator == null:
		await get_tree().process_frame
	await wait(0.5)
	var cr: Creator = g.creator
	cr.cls = arg("class", "paladin")
	cr.name_edit.text = arg("name", "Thrain")
	cr.portrait = 1
	cr.suggest()
	await shot("creator_buy")
	cr.method = "roll"
	cr.do_roll()
	cr.refresh()
	await shot("creator_roll")
	print("IGT creator: %s %s, scores %s" % [cr.name_edit.text, cr.cls, cr.scores()])
	cr.finish()
	while g.party.is_empty():
		await get_tree().process_frame
	print("IGT player sheet: ", g.party[0].sheet)
	await wait(1.0)
	if "--ucview" in OS.get_cmdline_user_args():
		g.quest = "accepted"
		for f in g.foes:
			f.set_meta("group", 77)
		g.AGGRO = 0.0
		await g.use("to_undercliff")
		var sp: Dictionary = g.areas.spots["undercliff"]
		for k in ["landing", "rat_hall", "grove"]:
			var at: Vector3 = sp[k] + (Vector3(4.0, 0, 5.0) if k == "landing" else Vector3.ZERO)
			for p in g.party:
				p.global_position = g.nav_point(at + Vector3(randf() * 2.0 - 1.0, 0, randf() * 2.0 + 1.0))
			g.rig.snap_to(at)
			g.rig.dist_goal = float(arg("dist", "18"))
			await wait(1.5)
			await shot("uc_" + k)
		get_tree().quit()
		return
	if "--mineview" in OS.get_cmdline_user_args():
		g.quest = "accepted"
		for f in g.foes:
			f.set_meta("group", 77)          # nobody notices: just looking
		g.AGGRO = 0.0
		await g.use("to_mine")
		var spots := [["entry", 6.0, 25.0], ["sorting", 7.0, 14.0], ["cavern", 25.0, 13.0], ["bottom", 34.0, 4.0]]
		for sp in spots:
			var at: Vector3 = g.areas.cell("mine", float(sp[1]), float(sp[2]))
			for p in g.party:
				p.global_position = g.nav_point(at + Vector3(randf() * 2.0 - 1.0, 0, randf() * 2.0 - 1.0))
			g.rig.snap_to(at)
			g.rig.dist_goal = float(arg("dist", "16"))
			await wait(1.5)
			await shot("mine_" + str(sp[0]))
		get_tree().quit()
		return
	if "--lineup" in OS.get_cmdline_user_args():
		# (build 3.1) the art's models side by side, front-on, in idle, then attacking, then walking
		var base: Vector3 = g.areas.spots["town"]["street"]
		var row: Array = g.party.duplicate()
		for kind in ["goblin", "goblin_archer", "goblin_boss"]:
			var f: Unit = g.spawn_unit(kind, "foe", base)
			f.set_meta("group", 99)
			row.append(f)
		for i in row.size():
			var u: Unit = row[i]
			u.stop()
			u.global_position = g.nav_point(base + Vector3((i - 3) * 1.8, 0, -1.5))
			u.rotation.y = 0.0
		g.rig.yaw_goal = 0.0
		g.rig.yaw = 0.0
		g.rig.pan = Vector3.ZERO
		g.rig.snap_to(base)
		g.rig.dist_goal = float(arg("dist", "8"))
		await wait(2.0)
		if "--grip" in OS.get_cmdline_user_args():
			g.ui.visible = false
			for i in row.size():
				g.rig.pan = row[i].global_position - g.rig.focus
				g.rig.yaw_goal = deg_to_rad(float(arg("yaw", "30")))
				g.rig.yaw = g.rig.yaw_goal
				g.rig.dist_goal = 3.2
				g.rig.dist = 3.2
				await wait(0.5)
				g.rig.pan = row[i].global_position - g.rig.focus
				g.rig.place()
				await shot("grip_%d" % i)
			get_tree().quit()
			return
		await shot("lineup_idle")
		for u in row:
			u.play(arg("clip", "slash"))
		await wait(float(arg("t", "0.9")))
		await shot("lineup_" + arg("clip", "slash"))
		for u in row:
			u.play("walk")
		await wait(0.6)
		await shot("lineup_walk")
		g.rig.yaw_goal = PI
		g.rig.yaw = PI
		await wait(1.0)
		await shot("lineup_back")
		get_tree().quit()
		return
	if "--minetest" in OS.get_cmdline_user_args():
		# straight to the bottom of the mine: the shaman's band, the cage, level 2, the level-2 test fight
		g.quest = "accepted"
		await g.use("to_mine")
		for f in g.foes:
			if f.alive and int(f.get_meta("group")) in [1, 2]:
				f.alive = false
				f.visible = false
		for p in g.party:
			p.global_position = g.nav_point(g.areas.cell("mine", 25.0 + randf(), 13.0 + randf()))
		await wait(0.5)
		await fight_group(3)
		await loot_any()
		await finish_quest()
		return
	if "--walktest" in OS.get_cmdline_user_args():
		g.move_party(g.areas.spots["town"]["street"])
		for k in 8:
			await wait(1.0)
			print("IGT walk ", g.party.map(func(p): return "%s %s %d" % [p.sheet["name"], p.global_position.snapped(Vector3(0.1,0.1,0.1)), p.path.size()]))
		var tg: Area3D = null
		for ar in get_tree().root.find_children("*", "Area3D", true, false):
			if ar.has_meta("use") and str(ar.get_meta("use")) == "to_undercliff":
				tg = ar
		print("IGT gate at ", tg.global_position, " nav ", g.nav_point(tg.global_position))
		await click_at(tg.global_position - Vector3(0, tg.global_position.y - g.leader().global_position.y, 0))
		for k in 24:
			await wait(1.0)
			print("IGT walk2 ", g.where, g.party.map(func(p): return "%s %s %d" % [p.sheet["name"], p.global_position.snapped(Vector3(0.1,0.1,0.1)), p.path.size()]))
		print("IGT where ", g.where, g.party.map(func(p): return "%s %s" % [p.sheet["name"], p.global_position.snapped(Vector3(0.1,0.1,0.1))]))
		get_tree().quit()
		return
	if "--facing" in OS.get_cmdline_user_args():
		for p in g.party:
			p.rotation.y = 0.0          # should face +Z, towards a camera at yaw 0
		g.rig.yaw_goal = 0.0
		g.rig.yaw = 0.0
		g.rig.dist_goal = 6.0
		await wait(1.5)
		await shot("facing")
		get_tree().quit()
		return
	if "--closeup" in OS.get_cmdline_user_args():
		g.rig.dist_goal = 7.0
		g.move_party(g.areas.spots["town"]["door"])
		await wait(1.2)
		await shot("close_walk")
		g.rig.turn(2)
		await wait(1.5)
		await shot("close_walk2")
		get_tree().quit()
		return
	await shot("tavern")
	if "--quick" in OS.get_cmdline_user_args():
		g.rig.dist_goal = 22.0
		for k in [["kitchen", g.areas.cell("town", 6.0, 6.0)], ["house", g.areas.cell("town", 17.0, 6.0)], ["house_s", g.areas.cell("town", 31.0, 17.0)]]:
			g.rig.pan = k[1] - g.rig.focus
			await wait(1.5)
			await shot("t_" + str(k[0]))
		g.rig.pan = Vector3.ZERO
		g.rig.dist_goal = 13.0
	g.use("notice_board")
	await wait(0.3)
	await shot("board")
	g.on_choice("accept")
	g.talk(g.npcs[0])
	await wait(0.3)
	await shot("barkeep")
	g.on_choice("bk_mine")
	await wait(0.2)
	g.ui.close_dialog()
	# down to the cellar by clicking the trapdoor, as a player would
	await click_use("to_cellar")
	print("IGT into the cellar by clicking: ", g.where == "cellar")
	await shot("cellar")
	await fight_group(5)
	await click_use("loot_chest")
	await wait(0.5)
	g.on_choice("take:1")
	print("IGT chest: Sigrun has ", g.party[1].inv)
	await click_use("from_cellar")
	print("IGT back up: ", g.where == "town")
	g.move_party(g.areas.spots["town"]["street"])
	await wait(5.0)
	await shot("street")
	g.rig.turn(2)
	await wait(1.0)
	await shot("street2")
	g.rig.turn(-2)
	await click_use("to_undercliff")
	print("IGT out to the Undercliff by clicking: ", g.where == "undercliff")
	await shot("undercliff")
	var near: Area3D = null
	var nd := INF
	for ar in g.areas.harvest:
		if is_instance_valid(ar):
			var d: float = ar.global_position.distance_to(g.leader().global_position)
			if d < nd:
				nd = d
				near = ar
	if near:
		await click_at(near.global_position)
		await wait(6.0)
		print("IGT gathered into Thrain: ", g.party[0].inv)
	if "--quick" in OS.get_cmdline_user_args():
		get_tree().quit()
		return
	await fight_group(4)
	await loot_any()
	await click_use("to_mine")
	print("IGT walked into the mine by clicking: ", g.where == "mine")
	await shot("mine_entry")
	for grp in [1, 2, 3]:
		await fight_group(grp)
		await loot_any()
	await finish_quest()


func finish_quest() -> void:
	g.move_party(g.ground_near(g.areas.spots["mine"]["cage_door"]))
	await wait(6.0)
	var tries := 0
	while g.quest != "done" and tries < 12:
		g.open_cage()
		tries += 1
		await wait(0.3)
	await wait(1.2)
	await shot("cage")
	g.on_choice("free_done")
	await wait(0.5)
	await shot("done")
	print("IGT quest: ", g.quest)
	# (build 3) level 2: every choice on screen, then confirmed
	while g.levelup == null:
		await wait(0.2)
	await wait(0.3)
	var lv: LevelUp = g.levelup
	var nlv := lv.units.size()
	for k in nlv:
		await wait(0.3)
		await shot("levelup_%d" % k)
		lv.auto()
	await wait(0.5)
	for p in g.party:
		print("IGT level 2: %s %s, hp %d, ac %d, style %s, spells %s, slots %d, features %s" % [p.sheet["name"], p.sheet["class"], p.max_hp, p.ac(), p.sheet.get("style", "-"), p.sheet.get("spells", []), int(p.used["slots"]), p.sheet["features"]])
	# a test fight for the level-2 abilities: a fresh band, by the cage
	l2 = true
	var at: Vector3 = g.ground_near(g.areas.cell("mine", 25.0, 13.0))
	for k in 4:
		var kind: String = ["goblin", "goblin", "goblin_archer", "goblin_boss"][k]
		var f: Unit = g.spawn_unit(kind, "foe", g.nav_point(at + Vector3(k * 1.2 - 1.8, 0, 0)))
		f.set_meta("group", 9)
		g.foes.append(f)
		g.foe_home[f] = [f.global_position, 9]
	await fight_group(9)
	await shot("l2_fight")
	# a second band, right on top of the wizard and the fighter: Thunderwave, Burning Hands, Action Surge
	for p in g.party:
		p.used["slots"] = int(p.sheet.get("slots", 0))
		p.used["action_surge"] = 1
		p.hp = p.max_hp
	var wiz: Unit = g.party[3]
	for k in 3:
		var f2: Unit = g.spawn_unit("goblin", "foe", g.nav_point(wiz.global_position + Vector3(cos(k * 2.1), 0, sin(k * 2.1)) * 2.2))
		f2.set_meta("group", 10)
		g.foes.append(f2)
		g.foe_home[f2] = [f2.global_position, 10]
	await fight_group(10)
	await shot("l2_fight2")
	print("----- LOG -----")
	print(g.ui.log_text.get_parsed_text())
	get_tree().quit()


## Click on a world position the way a player would: bring the camera to it, then click its point on the screen.
func click_at(p: Vector3) -> void:
	g.rig.pan = p - g.rig.focus
	await wait(0.6)
	var sp: Vector2 = g.rig.cam.unproject_position(p + Vector3(0, 0.6, 0))
	g.click(sp)
	g.rig.pan = Vector3.ZERO


func click_use(use: String) -> void:
	var target: Area3D = null
	for ar in get_tree().root.find_children("*", "Area3D", true, false):
		if ar.has_meta("use") and str(ar.get_meta("use")) == use:
			target = ar
	if target == null:
		print("IGT !! no ", use)
		return
	var was: String = g.where
	await click_at(target.global_position - Vector3(0, target.global_position.y - g.leader().global_position.y, 0))
	var n := 0
	print("IGT click_use %s: go_use %s, dialog %s, walking %s" % [use, g.go_use, g.ui.dlg.visible, g.walking])
	while n < 150 and g.where == was and not g.ui.dlg.visible:
		n += 1
		await wait(0.3)
	await wait(1.0)
	if g.where == was:
		await shot("stuck_" + use)


func loot_any() -> void:
	for f in g.foes:
		if not f.alive and not f.inv.is_empty() and f.global_position.distance_to(g.leader().global_position) < 30.0:
			await click_at(f.global_position)
			var t0 := Time.get_ticks_msec()
			while not g.ui.dlg.visible and Time.get_ticks_msec() - t0 < 15000:
				await wait(0.3)
			if g.ui.dlg.visible:
				g.on_choice("take:0")
				print("IGT looted %s: Thrain has %s" % [f.sheet["name"], g.party[0].inv])
			return


func fight_group(grp: int) -> void:
	var t_start := Time.get_ticks_msec()
	var tgt := Vector3.ZERO
	for f in g.foes:
		if f.alive and int(f.get_meta("group")) == grp:
			tgt = f.global_position
			break
	if tgt == Vector3.ZERO:
		return
	g.move_party(g.ground_near(tgt))
	var n := 0
	while not g.combat.on and n < 200:
		n += 1
		await wait(0.2)
	print("IGT group %d: combat %s" % [grp, g.combat.on])
	var turns := 0
	var shot_taken := false
	while g.combat.on and turns < 200:
		await wait(0.2)
		if g.combat.busy or g.combat.cur == null or g.combat.cur.team != "party":
			continue
		var u: Unit = g.combat.cur
		if u.down:
			continue
		turns += 1
		await play_turn(u)
		if not shot_taken and turns >= 3:
			shot_taken = true
			await shot("fight_%d" % grp)
	print("IGT group %d: %.0f s" % [grp, (Time.get_ticks_msec() - t_start) / 1000.0])
	print("IGT group %d over after %d party turns; party hp %s" % [grp, turns, g.party.map(func(p): return "%s %d/%d%s" % [p.sheet["name"], p.hp, p.max_hp, "" if p.alive else " DEAD"])])
	await wait(1.5)
	if g.party.any(func(p): return p.hp < p.max_hp):
		g.short_rest()


var l2 := false
var bh_done := false


## (build 3) the level-2 kit, used the first chance each gets
func play_l2(u: Unit, best: Unit) -> bool:
	var c = g.combat
	var sp: Array = u.sheet.get("spells", [])
	var slots := int(u.used["slots"])
	match str(u.sheet.get("cls", "")):
		"paladin":
			if slots > 0 and not u.smite:
				c.act("smite")
			if "shield_of_faith" in sp and slots > 1 and not u.fx.has("shield_of_faith") and c.bonus_left > 0:
				c.act("sp:shield_of_faith")
				await c.click_unit(u)
		"ranger":
			var mv: bool = u.fx.has("mark") and not (u.fx["mark"] as Unit).alive
			if "hunters_mark" in sp and (slots > 0 or mv) and u.fx.get("mark") != best and c.bonus_left > 0:
				c.act("sp:hunters_mark")
				await c.click_unit(best)
		"wizard":
			if slots > 0:
				var near := 0
				for f in c.foes:
					if f.alive and f.global_position.distance_to(u.global_position) <= 4.5:
						near += 1
				if near > 0 and "burning_hands" in sp and not bh_done:
					bh_done = true
					c.act("sp:burning_hands")
					await c.click_unit(best)
					await wait(0.6)
					return true
				if near > 0 and "thunderwave" in sp:
					await c.act("sp:thunderwave")
					await wait(0.6)
					return true
				if "burning_hands" in sp and best.global_position.distance_to(u.global_position) <= 9.0:
					# step in, then the cone
					if best.global_position.distance_to(u.global_position) > 4.0:
						await c.click_ground(u.global_position.lerp(best.global_position, 0.55))
						while c.busy:
							await wait(0.1)
					if c.on and best.alive:
						c.act("sp:burning_hands")
						await c.click_unit(best)
						await wait(0.6)
						return true
	return false


func play_turn(u: Unit) -> void:
	var c = g.combat
	# nearest goblin
	var best: Unit = null
	var bd := INF
	for f in c.foes:
		if f.alive:
			var d := u.global_position.distance_to(f.global_position)
			if d < bd:
				bd = d
				best = f
	if best == null:
		return
	# hurt ally? the paladin lays on hands; the fighter takes a second wind
	if u.id == "hrolf" and u.hp < u.max_hp / 2 and int(u.used["second_wind"]) > 0:
		c.act("sw")
	var atks: Array = u.sheet["attacks"]
	var a: Array = atks[0]
	if l2 and await play_l2(u, best):
		if c.on and c.cur == u:
			c.end_turn()
		return
	if u.id == "stitchbeard" and int(u.used["slots"]) > 0 and best.hp > 5:
		print("IGT mm: dist %.1f los %s" % [u.global_position.distance_to(best.global_position), g.los(u, best)])
		c.act("mm")
		await c.click_unit(best)
		await wait(0.6)
		c.end_turn()
		return
	if c.action_left > 0:
		c.act("atk:0")
		await c.click_unit(best)          # (out of reach: it walks up first, if the movement's there)
		while c.busy:
			await wait(0.1)
	if c.on and c.cur == u and c.action_left > 0 and not c.in_reach(u, best, a):
		await c.click_ground(best.global_position)
		while c.busy:
			await wait(0.1)
	if l2 and c.on and c.cur == u and c.action_left == 0 and int(u.used["action_surge"]) > 0 and "action_surge" in u.sheet["features"] and best.alive and c.in_reach(u, best, a):
		c.act("surge")
		c.act("atk:0")
		await c.click_unit(best)
		while c.busy:
			await wait(0.1)
	await wait(0.3)
	if c.on and c.cur == u:
		c.end_turn()
