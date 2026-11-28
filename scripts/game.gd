extends Node3D
## Iron & Gold: Tactics (Joe, 27 Nov): an isometric party RPG in the Iron & Gold world, on the D&D 5e SRD 5.1 rules.
##
## The first slice: the Anvil & Ale in Kald Hollow's Lower Street; a notice on the board (the quest); out along the
## street to the Greystone Mine at the edge of town; goblins in it, three rooms of them; and at the bottom, in the
## goblins' cage, the trapped miners and their overseer. Break the cage open and the quest's done.

var ui: GameUI
var rig: CamRig
var areas: Areas
var combat: Combat
var party: Array = []
var foes: Array = []
var npcs: Array = []
var where := "town"
var quest := ""                # "", "accepted", "done"
var walking := false           # out of combat, the party's on its way somewhere
var go_use: Area3D = null      # what to use when the leader gets there
var go_talk: Unit = null
var move_ring: MeshInstance3D
var move_ring_mat: StandardMaterial3D
var hover_unit: Unit = null
var foe_home := {}             # foe -> [position, group]
var dlg_open := ""
var pack := {}                 # (build 2: one shared pack; now each companion carries their own: Unit.inv)
var selected: Unit = null      # whose pack gathered things and loot go into (click a portrait to change)
var go_loot: Object = null     # a fallen foe or a chest to search when the leader gets there
var loot_src: Object = null
var attack_ring_mi: MeshInstance3D
var tips_seen := {}

var AGGRO := 11.0


var creator: Creator
var player_sheet: Dictionary = {}
var autotest: Node
var levelup: LevelUp


func pname() -> String:
	return str(player_sheet.get("name", "Thrain"))


func _ready() -> void:
	randomize()
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.018, 0.02)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.48, 0.42)
	e.ambient_light_energy = 0.32
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.6
	e.fog_enabled = true
	e.fog_light_color = Color(0.06, 0.05, 0.05)
	e.fog_density = 0.006
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.7, 0.75, 0.9)
	sun.light_energy = 0.35
	sun.rotation_degrees = Vector3(-62, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	ui = GameUI.new()
	add_child(ui)
	ui.action.connect(on_action)
	ui.choice.connect(on_choice)
	ui.select.connect(select)
	rig = CamRig.new()
	add_child(rig)
	combat = Combat.new(self)
	add_child(combat)
	areas = Areas.new(self)
	areas.build_town()
	areas.build_mine()
	areas.build_undercliff()
	areas.build_cellar()
	make_move_ring()
	await get_tree().physics_frame
	await get_tree().physics_frame
	# (build 3) who you are: the creator, over the tavern. The autotest makes its character itself.
	var args := OS.get_cmdline_user_args()
	if "--autotest" in args:
		autotest = load("res://tests/autotest.gd").new()
		add_child(autotest)
	creator = Creator.new()
	add_child(creator)
	player_sheet = await creator.done
	spawn_people()
	areas.lay_path()
	ui.set_party(party)
	rig.snap_to(party[0].global_position)
	set_quest()
	ui.write("[color=#e8c46a][b]IRON & GOLD: TACTICS[/b][/color]  ·  the first slice")
	ui.write("[color=#9a958a]Rules: D&D 5th edition, System Reference Document 5.1 (CC-BY-4.0, Wizards of the Coast). Every roll is written here.[/color]")
	ui.write("The Anvil & Ale, Lower Street, Kald Hollow. %s, a %s of Kald Hollow, and companions: Hrolf, Sigrun and Stitchbeard. There's a notice on the board by the door." % [pname(), str(player_sheet["class"]).to_lower()])
	out_of_combat_bar()


# ================================================================ people
func spawn_unit(sheet_id: String, team: String, at: Vector3) -> Unit:
	var u := Unit.new()
	add_child(u)
	u.global_position = at
	u.setup(sheet_id, team)
	pick_area(u)
	return u


func spawn_npc(nm: String, model_name: String, at: Vector3, pose := "idle", yaw := 0.0, line := "") -> Unit:
	var u := Unit.new()
	add_child(u)
	u.global_position = at
	u.setup_npc(nm, model_name, pose)
	u.rotation.y = yaw
	u.talk = line
	pick_area(u)
	npcs.append(u)
	return u


func pick_area(u: Unit) -> void:
	var a := Area3D.new()
	a.collision_layer = 8
	a.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = u.height + 0.2
	cs.shape = cap
	cs.position.y = (u.height + 0.2) * 0.5
	a.add_child(cs)
	a.set_meta("unit", u)
	u.add_child(a)


func spawn_people() -> void:
	var t: Dictionary = areas.spots["town"]
	var start: Vector3 = t["start"]
	var offs := [Vector3(0, 0, 0), Vector3(-1.4, 0, 1.0), Vector3(1.4, 0, 1.0), Vector3(0, 0, 2.0)]
	for i in Rules.PARTY.size():
		var u: Unit
		if i == 0:
			u = Unit.new()
			add_child(u)
			u.global_position = start + offs[i]
			u.setup_sheet("thrain", player_sheet, "party")
			pick_area(u)
		else:
			u = spawn_unit(Rules.PARTY[i], "party", start + offs[i])
		u.rotation.y = PI
		u.inv = (Rules.START_INV.get(Rules.PARTY[i], {}) as Dictionary).duplicate()
		party.append(u)
	selected = party[0]
	spawn_npc("Orsk, the barkeep", "rivet_bare", t["barkeep"], "idle", 0.0, "barkeep")
	spawn_npc("A miner, drinking", "sigrun_bare", t["patron1"], "idle", PI * 0.5, "Greystone? My cousin's down there. Nobody's come up in three days.")
	spawn_npc("Old Grumli", "laird", t["patron3"], "sit", PI, "Goblins. In a dwarf mine. In my day we'd have smoked them out by supper.")
	spawn_npc("A carter", "stitchbeard_bare", t["patron2"], "idle", -PI * 0.5, "Road's quiet. Too quiet, with the mine shut.")
	spawn_npc("Marta, the cook", "sigrun_bare", t["cook"], "idle", PI, "Out of my kitchen unless you're carrying mushrooms. Cave mushrooms, mind, not the glowing ones.")
	spawn_npc("Hild Copperhand", "rivet_bare", t["house_n1"], "idle", 0.0, "That's my Bruni down there. Fifty crowns, and my thanks, and I'll cook for the lot of you for a year.")
	spawn_npc("An old smith", "laird", t["house_s2"], "sit", PI, "Forty years I swung a hammer at Greystone. Goblins. Hah.")
	for rp in areas.spots["cellar"]["rats"]:
		var cr := spawn_unit("giant_rat", "foe", rp)
		cr.set_meta("group", 5)
		foes.append(cr)
		foe_home[cr] = [rp, 5]
	var m: Dictionary = areas.spots["mine"]
	for f in m["foes"]:
		var at := areas.cell("mine", float(f[1]), float(f[2]))
		var u := spawn_unit(str(f[0]), "foe", at)
		u.set_meta("group", int(f[3]))
		u.rotation.y = randf() * TAU
		foes.append(u)
		foe_home[u] = [at, int(f[3])]
	for rp in areas.spots["undercliff"]["rats"]:
		var r := spawn_unit("giant_rat", "foe", rp)
		r.set_meta("group", 4)
		r.rotation.y = randf() * TAU
		foes.append(r)
		foe_home[r] = [rp, 4]
	spawn_npc("A trapped miner", "rivet_bare", m["miner1"], "fall", 0.0, "miner")
	spawn_npc("A trapped miner", "sigrun_bare", m["miner2"], "idle", 0.0, "miner")
	spawn_npc("A trapped miner", "rivet_bare", m["miner3"], "idle", 0.0, "miner")
	spawn_npc("Overseer Bruni Copperhand", "laird", m["overseer"], "sit", 0.0, "overseer")


func leader() -> Unit:
	for p in party:
		if p.alive and not p.down:
			return p
	return party[0]


# ================================================================ moving on the map
func path_between(a: Vector3, b: Vector3) -> PackedVector3Array:
	var map := get_world_3d().navigation_map
	return NavigationServer3D.map_get_path(map, a, b, true)


func los(a: Unit, b: Unit) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a.global_position + Vector3(0, 1.1, 0), b.global_position + Vector3(0, 1.0, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty()


func move_party(to: Vector3) -> void:
	var L := leader()
	var dir := to - L.global_position
	dir.y = 0
	if dir.length() < 0.1:
		return
	dir = dir.normalized()
	var side := Vector3(-dir.z, 0, dir.x)
	var offs := [Vector3.ZERO, -dir * 1.5 + side * 1.1, -dir * 1.5 - side * 1.1, -dir * 3.0]
	var k := 0
	var map := get_world_3d().navigation_map
	for p in party:
		if not p.alive or p.down:
			continue
		var tgt: Vector3 = to + offs[mini(k, 3)]
		tgt = NavigationServer3D.map_get_closest_point(map, tgt)
		p.walk(path_between(p.global_position, tgt))
		k += 1
	walking = true


func travel(to_area: String, spot: Vector3, title: String) -> void:
	await ui.fade(1.0)
	where = to_area
	var offs := [Vector3.ZERO, Vector3(-1.4, 0, 1.2), Vector3(1.4, 0, 1.2), Vector3(0, 0, 2.4)]
	var i := 0
	for p in party:
		p.stop()
		p.global_position = spot + offs[i]
		i += 1
	rig.snap_to(leader().global_position)
	await get_tree().create_timer(0.3).timeout
	ui.flash_banner(title)
	await ui.fade(0.0)


# ================================================================ clicking
func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		update_hover((ev as InputEventMouseMotion).position)
	elif ev is InputEventMouseButton and ev.pressed:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			rig.zoom(-1.5)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			rig.zoom(1.5)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			combat.cancel()
		elif mb.button_index == MOUSE_BUTTON_LEFT and not ui.dlg.visible:
			click(mb.position)
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		match (ev as InputEventKey).keycode:
			KEY_Q:
				rig.turn(-1)
			KEY_E:
				rig.turn(1)
			KEY_SPACE:
				if combat.on:
					combat.end_turn()
			KEY_I:
				toggle_packs()


func pick(at: Vector2) -> Dictionary:
	var cam := rig.cam
	var from := cam.project_ray_origin(at)
	var to := from + cam.project_ray_normal(at) * 300.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 4 | 8)
	q.collide_with_areas = true
	return get_world_3d().direct_space_state.intersect_ray(q)


## What's under the mouse: things you can click (people, doors, nodes) first, even under an overhang of rock; then
## the ground, taken where the ray meets the floor's level, so rock the camera cuts away never gets in the way.
func pick_thing(at: Vector2) -> Dictionary:
	var cam := rig.cam
	var from := cam.project_ray_origin(at)
	var to := from + cam.project_ray_normal(at) * 300.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 4 | 8)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	return get_world_3d().direct_space_state.intersect_ray(q)


func pick_ground(at: Vector2) -> Variant:
	var cam := rig.cam
	var from := cam.project_ray_origin(at)
	var dir := cam.project_ray_normal(at)
	var y := leader().global_position.y
	if absf(dir.y) < 0.001:
		return null
	var t := (y - from.y) / dir.y
	if t < 0.0:
		return null
	return from + dir * t


func click(at: Vector2) -> void:
	var hit := pick_thing(at)
	if hit.is_empty():
		var gp = pick_ground(at)
		if gp == null:
			return
		hit = {"collider": null, "position": gp}
	var col: Object = hit["collider"]
	if col is Area3D and (col as Area3D).has_meta("unit"):
		var u: Unit = (col as Area3D).get_meta("unit")
		if combat.on:
			combat.click_unit(u)
		elif u.team == "foe" and not u.alive:
			go_loot = u
			go_use = null
			go_talk = null
			move_party(ground_near(u.global_position + (leader().global_position - u.global_position).normalized() * 1.2))
		else:
			click_person(u)
		return
	if col is Area3D and (col as Area3D).has_meta("use"):
		if combat.on:
			return
		go_loot = null
		go_use = col
		go_talk = null
		move_party(ground_near((col as Area3D).global_position))
		return
	var p: Vector3 = hit["position"]
	p = NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, Vector3(p.x, 0.0, p.z))
	if combat.on:
		combat.click_ground(p)
	else:
		go_use = null
		go_talk = null
		go_loot = null
		move_party(p)
		ping(p)


func ground_near(p: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, Vector3(p.x, 0.0, p.z))


func click_person(u: Unit) -> void:
	if u.team == "foe":
		move_party(ground_near(u.global_position))
		return
	if u.team == "party":
		var lines := {
			"thrain": "\"Moradin's forge burns in every honest dwarf. Let's find the ones who need it.\"",
			"sigrun": "\"Point me at something with teeth.\"",
			"hrolf": "\"Goblin tracks, if we go looking. They're never subtle.\"",
			"stitchbeard": "\"I've two spells in me before I need a sit down. Spend them well.\"",
		}
		ui.write("%s: %s" % [combat.nm(u), lines.get(u.id, "...")])
		return
	go_talk = u
	go_use = null
	move_party(ground_near(u.global_position + (leader().global_position - u.global_position).normalized() * 1.6))


func ping(p: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.25
	tm.outer_radius = 0.32
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.95, 0.85, 0.5, 0.9)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	mi.scale = Vector3(1, 0.1, 1)
	add_child(mi)
	mi.global_position = p + Vector3(0, 0.05, 0)
	var t := create_tween()
	t.tween_property(mi, "scale", Vector3(2.2, 0.1, 2.2), 0.4)
	t.parallel().tween_property(m, "albedo_color:a", 0.0, 0.4)
	t.tween_callback(mi.queue_free)


func update_hover(at: Vector2) -> void:
	var hit := pick_thing(at)
	var txt := ""
	if not hit.is_empty():
		var col: Object = hit["collider"]
		if col is Area3D and (col as Area3D).has_meta("unit"):
			var u: Unit = (col as Area3D).get_meta("unit")
			if u.team == "npc":
				txt = str(u.sheet["name"])
			elif u.team == "foe" and not u.alive:
				txt = "%s (fallen)%s" % [u.sheet["name"], ("  ·  click to search" if not u.inv.is_empty() else "  ·  nothing on it")]
			elif u.alive:
				txt = "%s  ·  %s\nHP %d / %d  ·  AC %d" % [u.sheet["name"], u.sheet["class"], u.hp, u.max_hp, u.ac()]
				if combat.on and combat.cur and combat.cur.team == "party" and u.team == "foe":
					var d := combat.cur.global_position.distance_to(u.global_position)
					txt += "  ·  %.1f m away" % d
					var i := int(combat.pending.get("i", 0)) if str(combat.pending.get("type", "attack")) == "attack" else 0
					var atk: Array = (combat.cur.sheet["attacks"] as Array)[i]
					if str(combat.pending.get("type", "")) == "mm":
						txt += "\nMagic Missile: always hits"
					else:
						txt += "\n%s: [%d%% to hit]%s" % [atk[0], roundi(combat.chance(combat.cur, u, atk) * 100.0), "" if combat.in_reach(combat.cur, u, atk) else "  (out of reach)"]
		elif col is Area3D and (col as Area3D).has_meta("use"):
			txt = str((col as Area3D).get_meta("label"))
	ui.show_hover(txt, at)


# ================================================================ every frame
func _process(_delta: float) -> void:
	if party.is_empty():
		return
	var L := leader()
	if combat.on and combat.cur:
		rig.focus = rig.focus.lerp(combat.cur.global_position, 0.08)
	else:
		rig.focus = rig.focus.lerp(L.global_position, 0.1)
		if walking and not L.moving():
			walking = false
			arrived_somewhere()
		if not combat.on and not combat.busy:
			check_aggro()
	var fp: Vector3 = L.global_position if not combat.on or combat.cur == null else combat.cur.global_position
	fade_walls(rig.focus + rig.pan)          # (around wherever the camera's looking, when you look about)
	if areas.cave_mat:
		areas.cave_mat.set_shader_parameter("focus", fp)
		areas.cave_mat.set_shader_parameter("cam", rig.cam.global_position)
	if combat.on and combat.cur and combat.cur.team == "party" and move_ring.visible:
		move_ring.global_position = combat.cur.global_position + Vector3(0, 0.05, 0)
	if attack_ring_mi and attack_ring_mi.visible and combat.cur:
		attack_ring_mi.global_position = combat.cur.global_position + Vector3(0, 0.07, 0)
	if not combat.on and attack_ring_mi and attack_ring_mi.visible:
		attack_ring_mi.visible = false


func arrived_somewhere() -> void:
	if go_use and is_instance_valid(go_use):
		var ar := go_use
		var u: String = ar.get_meta("use")
		go_use = null
		if u == "harvest":
			gather(ar)
		else:
			use(u)
	elif go_loot and is_instance_valid(go_loot):
		var src := go_loot
		go_loot = null
		open_loot(src)
	elif go_talk:
		var t := go_talk
		go_talk = null
		leader().face(t.global_position)
		talk(t)


func check_aggro() -> void:
	for f in foes:
		if not f.alive:
			continue
		for p in party:
			if not p.alive or p.down:
				continue
			if f.global_position.distance_to(p.global_position) < AGGRO and los(f, p):
				var grp: int = f.get_meta("group")
				var group: Array = []
				for g2 in foes:
					if g2.alive and int(g2.get_meta("group")) == grp:
						group.append(g2)
				for p2 in party:
					p2.stop()
				walking = false
				go_use = null
				go_talk = null
				ui.write("[color=#e07a6a]%s! They've seen you.[/color]" % ("Giant rats" if grp == 4 else "Goblins"))
				if not tips_seen.has("combat"):
					tips_seen["combat"] = true
					tip("Combat. Everyone rolls initiative: the order's along the top. On a companion's turn: click the ground to move (inside the blue ring), pick an attack on the bar and click a target, or just click an enemy to swing at it. Hover a target to see your chance to hit. End Turn (or Space) when you're done. Every roll's in the log.")
				combat.start(group)
				return


func fade_walls(at: Vector3) -> void:
	var back := -rig.flat_forward()
	for w in areas.walls:
		var mi: MeshInstance3D = w[0]
		if not is_instance_valid(mi):
			continue
		var bb: AABB = mi.global_transform * mi.mesh.get_aabb()
		var cp := Vector3(clampf(at.x, bb.position.x, bb.end.x), at.y, clampf(at.z, bb.position.z, bb.end.z))
		var v := cp - at
		v.y = 0
		var along := v.dot(back)
		var lat := (v - back * along).length()
		var show := not (along > 0.2 and along < 16.0 and lat < 8.0)
		var m := mi.material_override as StandardMaterial3D
		var goal := 1.0 if show else 0.18
		m.albedo_color.a = lerpf(m.albedo_color.a, goal, 0.2)
	# (build 3.1) the kit's walls and frames
	for kf in areas.kit_fades:
		var bb: AABB = kf[2]
		if absf(bb.get_center().z - at.z) > 60.0 or absf(bb.get_center().x - at.x) > 60.0:
			continue
		var cp := Vector3(clampf(at.x, bb.position.x, bb.end.x), at.y, clampf(at.z, bb.position.z, bb.end.z))
		var v := cp - at
		v.y = 0
		var along := v.dot(back)
		var lat := (v - back * along).length()
		var show := not (along > 0.2 and along < 14.0 and lat < 7.0)
		var goal := 1.0 if show else 0.15
		for m in kf[1]:
			var sm := m as StandardMaterial3D
			if absf(sm.albedo_color.a - goal) > 0.01:
				sm.albedo_color.a = lerpf(sm.albedo_color.a, goal, 0.2)


# ================================================================ combat's hooks
func focus(u: Unit) -> void:
	pass


func select_ring(u: Unit) -> void:
	for p in party + foes:
		if not p.alive:
			continue
		var c: Color = p.sheet["colour"] if p.team == "party" else Color(0.85, 0.3, 0.25)
		p.set_ring(Color(1.0, 0.95, 0.6) if p == u else c, true)


func range_ring(u, r: float) -> void:
	if u == null or r <= 0.05:
		move_ring.visible = false
		return
	move_ring.visible = true
	var tm := move_ring.mesh as TorusMesh
	tm.outer_radius = r
	tm.inner_radius = maxf(0.0, r - 0.08)
	move_ring.global_position = (u as Unit).global_position + Vector3(0, 0.05, 0)


func attack_ring(u, r: float) -> void:
	if attack_ring_mi == null:
		attack_ring_mi = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.rings = 96
		tm.ring_segments = 6
		attack_ring_mi.mesh = tm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.55, 0.25, 0.75)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		attack_ring_mi.material_override = m
		attack_ring_mi.scale = Vector3(1, 0.05, 1)
		add_child(attack_ring_mi)
	if u == null or r <= 0.05:
		attack_ring_mi.visible = false
		return
	attack_ring_mi.visible = true
	var tm2 := attack_ring_mi.mesh as TorusMesh
	tm2.outer_radius = r
	tm2.inner_radius = maxf(0.0, r - 0.12)
	attack_ring_mi.global_position = (u as Unit).global_position + Vector3(0, 0.07, 0)


func los_from(p: Vector3, b: Unit) -> bool:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.1, 0), b.global_position + Vector3(0, 1.0, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func make_move_ring() -> void:
	move_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.rings = 64
	tm.ring_segments = 6
	move_ring.mesh = tm
	move_ring_mat = StandardMaterial3D.new()
	move_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	move_ring_mat.albedo_color = Color(0.5, 0.85, 1.0, 0.7)
	move_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	move_ring.material_override = move_ring_mat
	move_ring.scale = Vector3(1, 0.05, 1)
	move_ring.visible = false
	add_child(move_ring)


func projectile(a: Unit, t: Unit, c: Color, delay: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	mi.material_override = m
	add_child(mi)
	mi.global_position = a.global_position + Vector3(0, 1.0, 0)
	mi.visible = false
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(func(): mi.visible = true)
	tw.tween_property(mi, "global_position", t.global_position + Vector3(0, 0.8, 0), 0.32)
	tw.tween_callback(mi.queue_free)


## (build 3) a flash of spell on the floor: a cone (dir set) or a ring around the caster (dir zero)
func cone_fx(u: Unit, dir: Vector3, r: float, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(c.r, c.g, c.b, 0.55)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a0 := -PI if dir == Vector3.ZERO else -deg_to_rad(30.0)
	var a1 := PI if dir == Vector3.ZERO else deg_to_rad(30.0)
	var n := 24
	for i in n:
		var t0 := lerpf(a0, a1, float(i) / n)
		var t1 := lerpf(a0, a1, float(i + 1) / n)
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(sin(t0), 0, cos(t0)) * r)
		st.add_vertex(Vector3(sin(t1), 0, cos(t1)) * r)
	mi.mesh = st.commit()
	mi.material_override = m
	add_child(mi)
	mi.global_position = u.global_position + Vector3(0, 0.15, 0)
	if dir != Vector3.ZERO:
		mi.rotation.y = atan2(dir.x, dir.z)
	var light := OmniLight3D.new()
	light.light_color = c
	light.light_energy = 3.0
	light.omni_range = r + 2.0
	light.position = Vector3(0, 1.0, 0)
	mi.add_child(light)
	var tw := create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, 0.7)
	tw.parallel().tween_property(light, "light_energy", 0.0, 0.7)
	tw.tween_callback(mi.queue_free)


## The nearest point on the walkable floor.
func nav_point(p: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, p)


func combat_over(won: bool) -> void:
	select_ring(null)
	for p in party:
		p.set_ring(p.sheet["colour"], p.alive)
	ui.set_turns([], null, 0)
	ui.refresh_party(null)
	if won:
		ui.flash_banner("VICTORY")
		out_of_combat_bar()
		set_quest()
	else:
		ui.flash_banner("DEFEAT")
		await get_tree().create_timer(2.5).timeout
		# back to the mine's mouth, mended; the goblins who beat you back where they were
		for f in foes:
			if f.alive:
				f.hp = f.max_hp
				f.stop()
				f.global_position = foe_home[f][0]
		for p in party:
			p.alive = true
			p.down = false
			p.remove_meta("saves")
			p.hp = p.max_hp
			p.model.rotation.x = 0.0
			p.play("idle")
		ui.write("[color=#9a958a]You come to at the mine's mouth, patched up by someone who didn't stay to be thanked. Try again.[/color]")
		await travel("mine", areas.spots["mine"]["entry"], "THE GREYSTONE MINE")
		ui.refresh_party(null)
		out_of_combat_bar()


# ================================================================ out of combat: the bar, resting
func out_of_combat_bar() -> void:
	var can_rest := false
	for p in party:
		if p.alive and int(p.used["hit_dice"]) > 0 and (p.hp < p.max_hp or p.down):
			can_rest = true
	ui.set_actions("Exploring  ·  click to move, talk or use  ·  gathering into %s's pack" % selected.sheet["name"], [
		["packs", "Packs (I)", true, "Everyone's pack: what they carry, and potions to drink."],
		["rest", "Short Rest", can_rest, "An hour's rest: each companion who's hurt spends a Hit Die (1d10 or 1d6, plus Constitution) to heal. Second Wind and Arcane Recovery come back. One Hit Die each, at level 1."],
	])


func on_action(id: String) -> void:
	if combat.on:
		combat.act(id)
		return
	if id == "rest":
		short_rest()
	elif id == "packs":
		toggle_packs()
	elif id.begins_with("drink:"):
		var u: Unit = party[int(id.substr(6))]
		if int(u.inv.get("potion_healing", 0)) > 0 and u.hp < u.max_hp:
			u.inv["potion_healing"] = int(u.inv["potion_healing"]) - 1
			if int(u.inv["potion_healing"]) <= 0:
				u.inv.erase("potion_healing")
			var r: Array = Rules.dice(2, 4)
			var n: int = int(r[0]) + 2
			ui.write("%s drinks a Potion of Healing: 2d4+2 = [b]%d[/b] hit points." % [combat.nm(u), n])
			u.heal(n)
			ui.refresh_party(null)
			ui.show_packs(party, selected)


func short_rest() -> void:
	ui.write("[color=#c9a46a]— A short rest —[/color]")
	for p in party:
		if not p.alive:
			continue
		if p.down:
			p.down = false
			p.hp = 0
			p.model.rotation.x = 0.0
			p.play("idle")
		if int(p.used["hit_dice"]) > 0 and p.hp < p.max_hp:
			p.used["hit_dice"] = 0
			var hd := int(p.sheet["hit_die"])
			var r: Array = Rules.dice(1, hd)
			var m: int = p.mod("con")
			var n: int = maxi(1, int(r[0]) + m)
			ui.write("%s spends a Hit Die: 1d%d %s %s = [b]%d[/b] hit points." % [combat.nm(p), hd, combat.die_txt(r[1], r[0]), Rules.sgn(m), n])
			p.heal(n)
		p.used["second_wind"] = 1
		if "arcane_recovery" in p.sheet["features"] and int(p.used["arcane_recovery"]) > 0 and int(p.used["slots"]) < int(p.sheet.get("slots", 0)):
			p.used["arcane_recovery"] = 0
			p.used["slots"] = int(p.used["slots"]) + 1
			ui.write("%s uses Arcane Recovery: one spell slot back (%d)." % [combat.nm(p), p.used["slots"]])
	ui.refresh_party(null)
	out_of_combat_bar()


# ================================================================ using things, and talking
func use(u: String) -> void:
	match u:
		"notice_board":
			dlg_open = "board"
			var body := "[i]Pinned over three older notices, the ink still fresh:[/i]\n\n[color=#e8d8b0]WANTED: STOUT HANDS & SHARP STEEL\n\nThe GREYSTONE MINE, out past the east gate across the Undercliff, has been overrun by GOBLINS. Our overseer, Bruni Copperhand, and three of the night shift did not come up. They may yet live.\n\nWhoever brings them up alive will have FIFTY GOLD CROWNS from the Miners' Guild, and the thanks of every family on this street.\n\n[i]— Hild Copperhand, for the Guild[/i][/color]"
			if quest == "":
				ui.say("THE NOTICE BOARD", body, [["accept", "Take the notice down.  (Accept the quest: The Greystone Mine)"], ["leave", "Leave it."]])
			else:
				ui.say("THE NOTICE BOARD", "The notice is in " + pname() + "'s belt pouch. Three older ones under it: a lost goat, a forge for sale, a sermon.", [["leave", "Leave it."]])
		"to_undercliff":
			await travel("undercliff", areas.spots["undercliff"]["entry"] + Vector3(3.0, 0, 0), "THE UNDERCLIFF")
			if not tips_seen.has("undercliff"):
				tips_seen["undercliff"] = true
				ui.write("Out through the east gate, and the street gives way to the Undercliff: open cavern, the old road worn into its floor, mushrooms in the damp, iron showing in the rock. Greystone's mouth is at the far end.")
				tip("Things to gather glint where you can reach them: click an iron node or a patch of mushrooms and the party walks over and takes it. What you gather goes in the pack (top left).")
		"to_town":
			await travel("town", areas.spots["town"]["from_out"], "LOWER STREET")
		"to_mine":
			if quest == "":
				ui.write("[color=#9a958a]The Greystone Mine: shut, a dark mouth in the rock. The miners in the Anvil & Ale were talking about it.[/color]")
			await travel("mine", areas.spots["mine"]["entry"], "THE GREYSTONE MINE")
			ui.write("The air in the mine's mouth is wrong: smoke, and the reek of goblin. Somewhere below, metal on stone.")
		"to_undercliff_back":
			await travel("undercliff", areas.spots["undercliff"]["mine_mouth"] + Vector3(-7.0, 0, 0), "THE UNDERCLIFF")
		"cage":
			open_cage()
		"to_cellar":
			await travel("cellar", areas.spots["cellar"]["entry"], "THE CELLAR")
			ui.write("Down the ladder into the cellar: casks in rows, the smell of old ale, and something scratching in the dark.")
		"from_cellar":
			await travel("town", areas.spots["town"]["from_cellar"], "THE ANVIL & ALE")
		"campfire":
			ui.write("The party sits round the old fire a while.")
			short_rest()
		"loot_chest", "goblin_hoard":
			for ar in get_tree().root.find_children("*", "Area3D", true, false):
				if ar.has_meta("use") and str(ar.get_meta("use")) == u:
					open_loot(ar)


func talk(u: Unit) -> void:
	match u.talk:
		"barkeep":
			dlg_open = "barkeep"
			ui.say("ORSK, THE BARKEEP", "Orsk wipes the same tankard he's been wiping since you came in.\n\n\"" + pname() + ". Ale's on the house for anyone with a hammer and the sense to use it. You'll have seen the board.\"", [
				["bk_mine", "\"What happened at the Greystone?\""], ["bk_goblins", "\"Goblins, in a dwarf mine?\""], ["leave", "\"Another time, Orsk.\""]])
		"miner", "overseer":
			if quest == "done":
				ui.write("%s: \"Moradin bless you. Get us up into the air.\"" % combat.nm(u))
			else:
				ui.write("%s: \"Get us out! The shaman's got the key, the one with the bones and the green fire!\"" % combat.nm(u))
		_:
			ui.write("%s: %s" % [combat.nm(u), u.talk])


func on_choice(id: String) -> void:
	match id:
		"accept":
			quest = "accepted"
			ui.close_dialog()
			ui.flash_banner("QUEST: THE GREYSTONE MINE")
			ui.write("[color=#e8c46a]Quest accepted: The Greystone Mine.[/color] Bring the overseer and the night shift up alive.")
			set_quest()
		"bk_mine":
			ui.say("ORSK, THE BARKEEP", "\"Night shift broke into an old working three days back. Next morning the day shift found the lift cut and goblin sign all down the first tunnel. Bruni went down after his lads with two lanterns and a pick handle. Didn't come up.\"\n\nHe sets the tankard down.\n\n\"Out the east gate and across the Undercliff. Mind the rats in the big hall: they've got bold since the mine shut.\"", [["bk_goblins", "\"Goblins, in a dwarf mine?\""], ["leave", "\"We'll bring them up.\""]])
		"bk_goblins":
			ui.say("ORSK, THE BARKEEP", "\"Cave goblins. Small, quick, mean, and they come in mobs. They follow a shaman: bones, a staff, and green fire that burns like the real thing. They keep prisoners, sometimes, when they've a mind to sell them.\"\n\nHe looks at Stitchbeard. \"Fire works. They hate fire.\"", [["bk_mine", "\"What happened at the Greystone?\""], ["leave", "\"Good to know.\""]])
		"free_done":
			ui.close_dialog()
			ui.flash_banner("QUEST COMPLETE")
			ui.write("[color=#e8c46a][b]Quest complete: The Greystone Mine.[/b][/color] 50 gold crowns from the Miners' Guild; 300 XP, shared.")
			set_quest()
			# (build 3) milestone levelling: the party reaches level 2, and makes its choices
			await get_tree().create_timer(1.2).timeout
			levelup = LevelUp.new(self, party)
			add_child(levelup)
			await levelup.done
			levelup = null
			ui.set_party(party)
			ui.write("[color=#9a958a]That's the end of the slice. The party's level 2 (level 5 is the cap for now). Next: the main quest.[/color]")
			out_of_combat_bar()
		"leave":
			ui.close_dialog()
		_:
			if id.begins_with("take:"):
				take_loot(int(id.substr(5)))
			else:
				ui.close_dialog()


func open_cage() -> void:
	if quest == "done":
		return
	for f in foes:
		if f.alive and int(f.get_meta("group")) == 3:
			ui.write("[color=#9a958a]Not with the shaman's mob still standing.[/color]")
			return
	# the shaman's key, if anyone took it off him; otherwise a Strength (Athletics) check to break the lock
	for p in party:
		if int(p.inv.get("cage_key", 0)) > 0:
			ui.write("%s turns the shaman's key in the lock. It sticks, and turns." % combat.nm(p))
			await free_miners()
			return
	var who: Unit = null
	for p in party:
		if p.alive and not p.down and (who == null or p.mod("str") > who.mod("str")):
			who = p
	var dc := 13
	var r: Array = Rules.d20()
	var bonus: int = who.mod("str") + (Rules.prof(who.sheet) if (who.sheet.get("skills", {}) as Dictionary).has("athletics") else 0)
	var tot: int = int(r[0]) + bonus
	who.lunge(areas.spots["mine"]["cage_door"], "melee")
	ui.write("%s heaves at the cage door: Strength (Athletics) d20 %s %s = [b]%d[/b] vs DC %d — %s" % [combat.nm(who), combat.die_txt(r[1], r[0]), Rules.sgn(bonus), tot, dc,
		("[color=%s]the lock gives![/color]" % Combat.C_HIT) if tot >= dc else ("[color=%s]it holds. Try again.[/color]" % Combat.C_MISS)])
	if tot < dc:
		return
	await free_miners()


func free_miners() -> void:
	quest = "done"
	for d in areas.doors:
		if is_instance_valid(d):
			var t := create_tween()
			t.tween_property(d, "rotation:y", -1.6, 0.6)
			for sb in d.find_children("*", "StaticBody3D", true, false):
				sb.queue_free()
	for n in npcs:
		if n.talk == "miner" and n.anim:
			n.play("idle")
	await get_tree().create_timer(0.8).timeout
	ui.say("OVERSEER BRUNI COPPERHAND", "The overseer gets up off the floor of the cage the way old dwarves do, in stages, swearing. His beard's singed and one eye's swollen shut.\n\n\"Three days. Three days of that one counting us like goats.\" He grips " + pname() + "'s arm. \"Moradin sent you, did He? Then He heard me. All four of us alive, lad. All four.\"\n\nBehind him the night shift are already on their feet, one of them weeping, one of them laughing, one of them kicking the shaman's body.", [["free_done", "\"Let's get you home.\"  (Complete the quest)"]])


func set_quest() -> void:
	match quest:
		"":
			ui.set_quest("", "")
		"accepted":
			var left := 0
			for f in foes:
				if f.alive and int(f.get_meta("group")) != 4:
					left += 1
			ui.set_quest("THE GREYSTONE MINE", "• Out through the east gate, across the Undercliff, to the mine\n• Find the overseer and the night shift\n• Bring them up alive\n[color=#9a958a]Goblins left: %d[/color]" % left)
		"done":
			ui.set_quest("THE GREYSTONE MINE  ✓", "[color=#8fe07a]Complete.[/color] The overseer and the night shift are free.")


# ================================================================ gathering (Joe, 27 Nov: click the node to harvest it)
func gather(ar: Area3D) -> void:
	var kind: String = ar.get_meta("kind")
	var n: Node3D = ar.get_meta("node")
	var L := leader()
	L.face(ar.global_position)
	L.lunge(ar.global_position, "melee")
	var who: Unit = selected if selected and selected.alive else L
	var got := 0
	var what := ""
	if kind == "iron":
		got = randi_range(1, 3)
		what = "iron_ore"
		ui.write("%s works the seam with a pick: [b]%d iron ore[/b]." % [combat.nm(L), got])
	else:
		got = randi_range(2, 4)
		what = "cave_mushrooms"
		ui.write("%s picks the patch clean: [b]%d cave mushrooms[/b]." % [combat.nm(L), got])
	who.inv[what] = int(who.inv.get(what, 0)) + got
	ui.write("   [color=#9a958a]into %s's pack.[/color]" % who.sheet["name"])
	ui.set_pack({})
	ar.queue_free()
	if n:
		var t := create_tween()
		t.tween_property(n, "scale", n.scale * 0.05, 0.4)
		t.tween_callback(n.queue_free)


func tip(txt: String) -> void:
	ui.write("[color=#7fc8e8][b]Tip:[/b] %s[/color]" % txt)
	ui.show_tip(txt)


# ================================================================ packs and loot (Joe, 27 Nov)
func toggle_packs() -> void:
	if ui.packs.visible:
		ui.packs.visible = false
	else:
		ui.show_packs(party, selected)


func select(u: Unit) -> void:
	if u == null or not u.alive:
		return
	selected = u
	ui.write("[color=#9a958a]%s will carry what's gathered and taken.[/color]" % u.sheet["name"])
	if not combat.on:
		out_of_combat_bar()
	if ui.packs.visible:
		ui.show_packs(party, selected)


func open_loot(src: Object) -> void:
	var inv: Dictionary = (src as Unit).inv if src is Unit else ((src as Area3D).get_meta("loot", {}) as Dictionary)
	var title := ("THE BODY OF A %s" % str((src as Unit).sheet["name"]).to_upper()) if src is Unit else str((src as Area3D).get_meta("title", "A CHEST"))
	if inv.is_empty():
		ui.write("[color=#9a958a]Nothing worth taking.[/color]")
		return
	loot_src = src
	dlg_open = "loot"
	var lines: Array = []
	for k in inv:
		var it: Array = Rules.ITEMS.get(k, [k, "", ""])
		lines.append("• [b]%s[/b]%s  [color=#9a958a]%s[/color]" % [it[0], (" ×%d" % inv[k]) if int(inv[k]) > 1 else "", it[1]])
	var choices: Array = []
	for i in party.size():
		var p: Unit = party[i]
		if p.alive:
			choices.append(["take:%d" % i, "%s takes it all%s" % [p.sheet["name"], "  (selected)" if p == selected else ""]])
	choices.append(["leave", "Leave it."])
	ui.say(title, "\n".join(lines), choices)


func take_loot(i: int) -> void:
	var p: Unit = party[i]
	var inv: Dictionary = (loot_src as Unit).inv if loot_src is Unit else ((loot_src as Area3D).get_meta("loot", {}) as Dictionary)
	ui.write("%s takes: %s." % [combat.nm(p), Rules.inv_text(inv)])
	for k in inv:
		p.inv[k] = int(p.inv.get(k, 0)) + int(inv[k])
	inv.clear()
	if loot_src is Area3D:
		(loot_src as Area3D).set_meta("loot", {})
	loot_src = null
	ui.close_dialog()
	if ui.packs.visible:
		ui.show_packs(party, selected)
