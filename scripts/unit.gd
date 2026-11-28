class_name Unit
extends Node3D
## One creature on the map: a member of the party, a foe, or someone to talk to. It carries its character sheet
## (Rules.SHEETS), walks paths the navigation mesh gives it, and shows what happens to it: the ring under its
## feet, the swing, the flash when it's hit, the numbers that float up, the fall.

signal arrived

const WALK_SPEED := 3.2          # m/s on screen (rules movement is counted in metres, not seconds)

var id := ""
var sheet: Dictionary = {}
var team := "party"              # "party", "foe" or "npc"
var hp := 1
var max_hp := 1
var alive := true
var down := false                # a party member at 0 hp: unconscious, not dead (stands at 1 hp after the fight)
var used := {}                   # per-rest uses: second_wind, lay_on_hands pool, spell slots
var model: Node3D
var anim: AnimationPlayer
var ring: MeshInstance3D
var ring_mat: StandardMaterial3D
var label: Label3D
var path: PackedVector3Array = []
var path_i := 0
var flash_t := 0.0
var bob_t := 0.0
var proc_parts: Array = []       # the goblins' own bits (no rig): they bob and lean instead
var yaw_offset := 0.0
var skel: Skeleton3D
var weapons: Array = []
var talk := ""                   # an npc's line, or the id of what to say
var height := 1.35
var inv := {}                    # what it carries: item id -> count
var reacted := false             # its reaction (an opportunity attack) is spent until its next turn
var fx := {}                     # (build 3) what lasts the fight: shield_of_faith, divine_favor, mark (a Unit), longstrider
var smite := false               # (build 3) the paladin's Divine Smite, armed for the next melee hit


func setup(sheet_id: String, team_name: String, colour_override = null) -> void:
	setup_sheet(sheet_id, (Rules.SHEETS[sheet_id] as Dictionary).duplicate(true), team_name, colour_override)


## (build 3) a sheet that isn't in the table: the player's own character, from the creator
func setup_sheet(sheet_id: String, sh: Dictionary, team_name: String, colour_override = null) -> void:
	id = sheet_id
	sheet = sh
	team = team_name
	if sheet.has("hp_dice"):
		var hd: Array = sheet["hp_dice"]
		var r: Array = Rules.dice(int(hd[0]), int(hd[1]))
		max_hp = maxi(1, int(r[0]) + int(hd[2]))
	else:
		max_hp = int(sheet["hp"])
	hp = max_hp
	used = {"lay_on_hands": 5 * int(sheet.get("level", 1)), "second_wind": 1, "slots": int(sheet.get("slots", 0)), "arcane_recovery": 1,
		"hit_dice": int(sheet.get("level", 1)), "action_surge": 1}
	var m := str(sheet["model"])
	if m.begins_with("goblin"):
		var gm: String = {"goblin": "goblin_raider", "goblin_boss": "goblin_shaman"}.get(m, m)
		if ResourceLoader.exists("res://assets/characters/%s.glb" % gm):
			height = 1.2 if gm != "goblin_shaman" else 1.3
			load_model(gm)
			goblin_glow(gm)
		else:
			build_goblin(m)
	elif m == "rat":
		build_rat()
	else:
		load_model(m)
	make_ring(colour_override if colour_override != null else sheet.get("colour", Color.WHITE))
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.font_size = 22
	label.outline_size = 8
	label.position = Vector3(0, height + 0.45, 0)
	label.visible = false
	add_child(label)
	play("idle")


## Someone to talk to: a name, a model and what they're doing (idle, sit, fall...).
func setup_npc(nm: String, model_name: String, pose := "idle", c := Color(0.85, 0.8, 0.7)) -> void:
	team = "npc"
	sheet = {"name": nm, "class": "", "colour": c, "level": 0, "ac": 10, "speed": 25, "dex": 10, "attacks": []}
	max_hp = 4
	hp = 4
	load_model(model_name)
	make_ring(c)
	ring.visible = false
	label = Label3D.new()
	label.visible = false
	add_child(label)
	play(pose)
	if anim and anim.has_animation(pose):
		anim.get_animation(pose).loop_mode = Animation.LOOP_LINEAR
		anim.play(pose)


func load_model(m: String) -> void:
	# (build 3.1) the art's rigged models first (assets/characters), then the older Iron & Gold dwarves
	var art := "res://assets/characters/%s.glb" % m
	var is_art := ResourceLoader.exists(art)
	var ps: PackedScene = load(art if is_art else "res://assets/models/people/%s.glb" % m)
	model = ps.instantiate()
	add_child(model)
	for stray in ["HeightNormalise", "Icosphere"]:
		var st := model.find_child(stray, true, false)
		if st:
			st.queue_free()
			(st as Node3D).visible = false
	# stand it on the ground at its height, whatever size Tripo made it
	var bb := aabb_of(model)
	if bb.size.y > 0.01:
		var k := height / bb.size.y
		model.scale = Vector3.ONE * k
		model.position.y = -bb.position.y * k
	model.rotation.y = yaw_offset + float(Rules.MODEL_YAW.get(m, 0.0))
	anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	skel = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if is_art and skel:
		if anim == null:
			anim = AnimationPlayer.new()
			model.add_child(anim)
			anim.root_node = anim.get_path_to(model)
		Anims.equip(anim, skel, m, not m.begins_with("goblin"))
		arm(m)
	if anim:
		for n in anim.get_animation_list():
			if n in ["idle", "walk", "look_around", "sit"]:
				anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR


## (build 3.1) the weapons in the hands, from assets/weapons, true size, gripped by eye (Rules.GRIPS)
func arm(m: String) -> void:
	for w in Rules.ARMS.get(m, []):
		var bone: String = "mixamorig_RightHand" if str(w[1]) == "R" else "mixamorig_LeftHand"
		if skel.find_bone(bone) < 0:
			continue
		var ba := BoneAttachment3D.new()
		ba.bone_name = bone
		skel.add_child(ba)
		var wp: Node3D = (load("res://assets/weapons/%s.glb" % w[0]) as PackedScene).instantiate()
		ba.add_child(wp)
		# grip (Rules.GRIPS): the weapon's haft direction and facing in the character's own frame (it faces +Z, its
		# left is +X), set once the idle pose is on, then carried by the hand bone from there
		var g: Array = Rules.GRIPS.get(str(w[0]), [Vector3(0, 1, 0), Vector3(0, 0, 1), 0.0])
		for a2 in OS.get_cmdline_user_args():
			# testing grips: --grip_<weapon>=ux,uy,uz,fx,fy,fz,slide
			if a2.begins_with("--grip_%s=" % w[0]):
				var v := a2.get_slice("=", 1).split_floats(",")
				g = [Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5]), v[6]]
		wp.set_meta("grip", g)
		wp.visible = false
		weapons.append(wp)
		if str(w[0]) in Rules.WEAPON_GLOW:
			var c: Color = Rules.WEAPON_GLOW[w[0]]
			for mi in wp.find_children("*", "MeshInstance3D", true, false):
				var mat := (mi as MeshInstance3D).get_active_material(0)
				if mat is StandardMaterial3D:
					var m2: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
					m2.emission_enabled = true
					m2.emission = c
					m2.emission_energy_multiplier = 0.6
					if m2.albedo_texture:
						m2.emission_texture = m2.albedo_texture
						m2.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
					(mi as MeshInstance3D).material_override = m2
			var gl := OmniLight3D.new()
			gl.light_color = c
			gl.light_energy = 0.8
			gl.omni_range = 3.0
			gl.position = Vector3(0, 0.7, 0)
			wp.add_child(gl)
	if not weapons.is_empty():
		fit_weapons()


func fit_weapons() -> void:
	play("idle")
	for i in 3:
		await get_tree().process_frame
	if not is_inside_tree():
		return
	for wp in weapons:
		var g: Array = wp.get_meta("grip")
		var root := global_basis.orthonormalized()
		var up: Vector3 = root * (g[0] as Vector3).normalized()
		var fw: Vector3 = root * (g[1] as Vector3)
		fw = (fw - up * fw.dot(up)).normalized()
		var hand := wp.get_parent() as Node3D
		wp.global_transform = Transform3D(Basis(up.cross(fw), up, fw), hand.global_position + up * float(g[2]))
		wp.visible = true


## (build 3.1) the goblins' sickly green: eyes and the shaman's hand-fire are lights on the rig
func goblin_glow(gm: String) -> void:
	if skel == null:
		return
	var bone := "mixamorig_Head"
	if skel.find_bone(bone) < 0:
		return
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone
	skel.add_child(ba)
	var l := OmniLight3D.new()
	l.light_color = Color(0.5, 1.0, 0.3)
	l.light_energy = 0.35 if gm != "goblin_shaman" else 0.6
	l.omni_range = 1.6
	l.position = Vector3(0, 0.1, 0.15) / model.scale.x
	ba.add_child(l)
	if gm == "goblin_shaman" and skel.find_bone("mixamorig_LeftHand") >= 0:
		var hb := BoneAttachment3D.new()
		hb.bone_name = "mixamorig_LeftHand"
		skel.add_child(hb)
		var fire := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.06
		sm.height = 0.12
		fire.mesh = sm
		var fm := StandardMaterial3D.new()
		fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fm.albedo_color = Color(0.5, 1.0, 0.3)
		fm.emission_enabled = true
		fm.emission = Color(0.4, 1.0, 0.2)
		fm.emission_energy_multiplier = 3.0
		fire.material_override = fm
		fire.scale = Vector3.ONE / model.scale.x
		fire.position = Vector3(0, 0.1, 0) / model.scale.x
		hb.add_child(fire)
		var hl := OmniLight3D.new()
		hl.light_color = Color(0.45, 1.0, 0.3)
		hl.light_energy = 1.2
		hl.omni_range = 4.0
		fire.add_child(hl)


## The box round every mesh under n, in n's own space (n must be in the tree).
static func aabb_of(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var inv := n.global_transform.affine_inverse()
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		if m3.mesh == null:
			continue
		var b: AABB = inv * m3.global_transform * m3.mesh.get_aabb()
		if first:
			out = b
			first = false
		else:
			out = out.merge(b)
	return out


## The goblins have no rigged model yet: a small green body built from shapes, which bobs and lunges.
func build_goblin(kind: String) -> void:
	# (build 3) the three approved types (art/tokens): a spear raider, an archer, and the shaman who leads them.
	# Sickly green eyes and the shaman's green flame, per the art style.
	var boss := kind == "goblin_shaman" or kind == "goblin_boss"
	height = 1.05 if not boss else 1.15
	model = Node3D.new()
	add_child(model)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.42, 0.52, 0.26) if not boss else Color(0.34, 0.42, 0.24)
	skin.roughness = 0.8
	var rag := StandardMaterial3D.new()
	rag.albedo_color = Color(0.32, 0.24, 0.16)
	rag.roughness = 0.95
	var hide := StandardMaterial3D.new()
	hide.albedo_color = Color(0.45, 0.36, 0.26)
	hide.roughness = 0.9
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.36, 0.25, 0.14)
	wood.roughness = 0.85
	var bone := StandardMaterial3D.new()
	bone.albedo_color = Color(0.85, 0.8, 0.66)
	bone.roughness = 0.7
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.45, 0.43, 0.4)
	iron.metallic = 0.7
	iron.roughness = 0.45
	var eye := StandardMaterial3D.new()
	eye.albedo_color = Color(0.7, 1.0, 0.3)
	eye.emission_enabled = true
	eye.emission = Color(0.55, 1.0, 0.2)
	eye.emission_energy_multiplier = 1.8
	var k := height / 1.05
	var body := part(CapsuleMesh.new(), hide if boss else rag, Vector3(0, 0.5, 0) * k, Vector3(0.36, 0.62, 0.3) * k)
	part(SphereMesh.new(), skin, Vector3(0, 0.95, 0.03) * k, Vector3(0.36, 0.32, 0.34) * k)
	for sx in [-1.0, 1.0]:
		var ear := part(CylinderMesh.new(), skin, Vector3(sx * 0.2, 1.0, 0.0) * k, Vector3(0.05, 0.22, 0.08) * k)
		ear.rotation_degrees = Vector3(0, 0, -sx * 70)
		part(SphereMesh.new(), eye, Vector3(sx * 0.07, 0.97, 0.17) * k, Vector3(0.05, 0.04, 0.03) * k)
		part(CapsuleMesh.new(), skin, Vector3(sx * 0.1, 0.17, 0) * k, Vector3(0.1, 0.34, 0.1) * k)
	var arm := part(CapsuleMesh.new(), skin, Vector3(0.23, 0.58, 0.08) * k, Vector3(0.08, 0.4, 0.08) * k)
	arm.rotation_degrees = Vector3(-35, 0, 0)
	var arm2 := part(CapsuleMesh.new(), skin, Vector3(-0.23, 0.58, 0.08) * k, Vector3(0.08, 0.4, 0.08) * k)
	arm2.rotation_degrees = Vector3(-25, 0, 0)
	match kind:
		"goblin_archer":
			# a short bow in the off hand, a quiver on the back, a hood
			var bow := part(TorusMesh.new(), wood, Vector3(-0.3, 0.62, 0.18) * k, Vector3(0.42, 0.06, 0.42) * k)
			bow.rotation_degrees = Vector3(0, 0, 90)
			part(BoxMesh.new(), rag, Vector3(0.0, 0.62, -0.2) * k, Vector3(0.14, 0.42, 0.12) * k).rotation_degrees = Vector3(18, 0, 15)
			for i in 3:
				part(CylinderMesh.new(), bone, Vector3(-0.03 + i * 0.03, 0.88, -0.24) * k, Vector3(0.015, 0.16, 0.015) * k)
			part(SphereMesh.new(), rag, Vector3(0, 1.02, -0.03) * k, Vector3(0.4, 0.26, 0.38) * k)
		"goblin_shaman", "goblin_boss":
			# a bone staff with green fire at its head, a skull mask, a hide mantle, a stolen shield on the back
			part(CylinderMesh.new(), bone, Vector3(0.3, 0.7, 0.18) * k, Vector3(0.05, 1.3, 0.05) * k)
			part(SphereMesh.new(), bone, Vector3(0.3, 1.38, 0.18) * k, Vector3(0.16, 0.14, 0.16) * k)
			var fire := StandardMaterial3D.new()
			fire.albedo_color = Color(0.5, 1.0, 0.3, 0.85)
			fire.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fire.emission_enabled = true
			fire.emission = Color(0.4, 1.0, 0.2)
			fire.emission_energy_multiplier = 3.0
			var fl := part(PrismMesh.new(), fire, Vector3(0.3, 1.52, 0.18) * k, Vector3(0.12, 0.2, 0.12) * k)
			proc_parts.append(fl)
			var glow := OmniLight3D.new()
			glow.light_color = Color(0.45, 1.0, 0.3)
			glow.light_energy = 0.9
			glow.omni_range = 4.0
			glow.position = Vector3(0.3, 1.5, 0.18) * k
			model.add_child(glow)
			part(SphereMesh.new(), bone, Vector3(0, 0.98, 0.12) * k, Vector3(0.3, 0.24, 0.16) * k)
			part(CylinderMesh.new(), hide, Vector3(0, 0.78, 0) * k, Vector3(0.52, 0.1, 0.44) * k)
			part(CylinderMesh.new(), iron, Vector3(0, 0.55, -0.2) * k, Vector3(0.34, 0.03, 0.34) * k).rotation_degrees = Vector3(80, 0, 0)
			for i in 3:
				part(SphereMesh.new(), bone, Vector3(-0.12 + i * 0.12, 0.7, 0.17) * k, Vector3(0.06, 0.06, 0.05) * k)
		_:
			# a spear and a broken plank shield
			var shaft := part(CylinderMesh.new(), wood, Vector3(0.27, 0.72, 0.3) * k, Vector3(0.035, 1.25, 0.035) * k)
			shaft.rotation_degrees = Vector3(70, 0, 0)
			var tip := part(PrismMesh.new(), iron, Vector3(0.27, 0.92, 0.9) * k, Vector3(0.08, 0.18, 0.03) * k)
			tip.rotation_degrees = Vector3(70, 0, 0)
			part(CylinderMesh.new(), wood, Vector3(-0.26, 0.55, 0.12) * k, Vector3(0.28, 0.03, 0.28) * k).rotation_degrees = Vector3(90, 0, 70)
	proc_parts.push_front(body)


## A giant rat, built from shapes: a long low body, a pointed head, a tail.
func build_rat() -> void:
	height = 0.55
	model = Node3D.new()
	add_child(model)
	var fur := StandardMaterial3D.new()
	fur.albedo_color = Color(0.3, 0.24, 0.2)
	fur.roughness = 0.95
	var pink := StandardMaterial3D.new()
	pink.albedo_color = Color(0.7, 0.5, 0.48)
	var eye := StandardMaterial3D.new()
	eye.albedo_color = Color(0.9, 0.2, 0.15)
	eye.emission_enabled = true
	eye.emission = Color(0.9, 0.15, 0.1)
	var body := part(CapsuleMesh.new(), fur, Vector3(0, 0.3, -0.05), Vector3(0.42, 0.42, 0.9))
	body.rotation_degrees = Vector3(90, 0, 0)
	var head := part(CylinderMesh.new(), fur, Vector3(0, 0.33, 0.5), Vector3(0.26, 0.36, 0.26))
	head.rotation_degrees = Vector3(80, 0, 0)
	(head.mesh as CylinderMesh).top_radius = 0.15
	for sx in [-1.0, 1.0]:
		part(SphereMesh.new(), pink, Vector3(sx * 0.12, 0.5, 0.35), Vector3(0.12, 0.14, 0.04))
		part(SphereMesh.new(), eye, Vector3(sx * 0.08, 0.4, 0.58), Vector3(0.04, 0.04, 0.04))
	var tail := part(CylinderMesh.new(), pink, Vector3(0, 0.22, -0.85), Vector3(0.05, 0.8, 0.05))
	tail.rotation_degrees = Vector3(70, 0, 0)
	proc_parts = [body]


func part(mesh: Mesh, mat: Material, at: Vector3, size: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if mesh is CapsuleMesh:
		(mesh as CapsuleMesh).radius = 0.5
		(mesh as CapsuleMesh).height = 1.0
	elif mesh is SphereMesh:
		(mesh as SphereMesh).radius = 0.5
		(mesh as SphereMesh).height = 1.0
	elif mesh is CylinderMesh:
		(mesh as CylinderMesh).top_radius = 0.5
		(mesh as CylinderMesh).bottom_radius = 0.5
		(mesh as CylinderMesh).height = 1.0
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.scale = size
	model.add_child(mi)
	return mi


func make_ring(c: Color) -> void:
	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.5
	tm.rings = 24
	ring.mesh = tm
	ring_mat = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(c.r, c.g, c.b, 0.85)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = ring_mat
	ring.scale = Vector3(1, 0.15, 1)
	ring.position.y = 0.04
	add_child(ring)


func set_ring(c: Color, on := true) -> void:
	ring.visible = on
	ring_mat.albedo_color = c


func play(n: String) -> void:
	if anim == null:
		return
	var want := n
	if not anim.has_animation(want):
		want = {"slash": "agree", "cast": "look_around", "shoot": "agree"}.get(n, "idle")
		if not anim.has_animation(want):
			want = "idle"
	if anim.has_animation(want) and anim.current_animation != want:
		anim.play(want, 0.2)


# ================================================================ moving
func walk(p: PackedVector3Array) -> void:
	path = p
	path_i = 1 if p.size() > 1 else 0
	if p.size() < 2:
		arrived.emit()
		return
	play("walk")


func stop() -> void:
	path = PackedVector3Array()
	play("idle")


func moving() -> bool:
	return path.size() > 0


func face(p: Vector3) -> void:
	var d := p - global_position
	d.y = 0
	if d.length() > 0.01:
		rotation.y = atan2(d.x, d.z)


func _process(delta: float) -> void:
	if path.size() > 0 and alive and not down:
		var tgt: Vector3 = path[path_i]
		var d := tgt - global_position
		var step := WALK_SPEED * delta
		if d.length() <= step:
			global_position = tgt
			path_i += 1
			if path_i >= path.size():
				path = PackedVector3Array()
				play("idle")
				arrived.emit()
		else:
			global_position += d.normalized() * step
			var flat := Vector3(d.x, 0, d.z)
			if flat.length() > 0.01:
				rotation.y = lerp_angle(rotation.y, atan2(flat.x, flat.z), minf(1.0, delta * 12.0))
	if not proc_parts.is_empty() and alive:
		bob_t += delta * (9.0 if path.size() > 0 else 2.5)
		model.position.y = absf(sin(bob_t)) * (0.08 if path.size() > 0 else 0.02)
	if flash_t > 0.0:
		flash_t -= delta
		model.position.x = sin(flash_t * 60.0) * 0.05 * flash_t * 4.0


# ================================================================ what happens to it
func lunge(at: Vector3, kind: String) -> void:
	face(at)
	if anim:
		play("slash" if kind == "melee" else ("cast" if kind == "spell" else "shoot"))
		get_tree().create_timer(1.1).timeout.connect(func(): if alive and not down and path.is_empty(): play("idle"))
	else:
		var t := create_tween()
		var fwd := (at - global_position).normalized() * 0.35
		fwd.y = 0
		t.tween_property(model, "position", fwd.rotated(Vector3.UP, -rotation.y), 0.12)
		t.tween_property(model, "position", Vector3.ZERO, 0.2)


func float_text(txt: String, c: Color) -> void:
	var l := Label3D.new()
	l.text = txt
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0016
	l.font_size = 30
	l.outline_size = 10
	l.modulate = c
	l.position = Vector3(randf_range(-0.2, 0.2), height + 0.3, 0)
	add_child(l)
	var t := create_tween()
	t.tween_property(l, "position:y", height + 1.3, 1.3)
	t.parallel().tween_property(l, "modulate:a", 0.0, 1.3).set_delay(0.5)
	t.tween_callback(l.queue_free)


func hurt(n: int) -> void:
	hp = maxi(0, hp - n)
	flash_t = 0.25
	float_text("−%d" % n, Color(1.0, 0.45, 0.35))
	if hp == 0:
		if team == "party":
			down = true
			fall()
		else:
			die()


func heal(n: int) -> void:
	var was_down := down
	hp = mini(max_hp, hp + n)
	float_text("+%d" % n, Color(0.5, 1.0, 0.55))
	if was_down and hp > 0:
		down = false
		var t := create_tween()
		t.tween_property(model, "rotation:x", 0.0, 0.4)
		play("idle")


func fall() -> void:
	path = PackedVector3Array()
	if anim:
		anim.pause()
	var t := create_tween()
	t.tween_property(model, "rotation:x", -PI * 0.5, 0.45).set_trans(Tween.TRANS_QUAD)


func die() -> void:
	alive = false
	path = PackedVector3Array()
	ring.visible = false
	fall()
	if model:
		# a dead goblin's eyes go out
		for l in model.find_children("*", "OmniLight3D", true, false):
			(l as OmniLight3D).visible = false
	if team == "foe":
		inv = Rules.roll_loot(id)


func mod(stat: String) -> int:
	return Rules.mod(int(sheet[stat]))


func speed_m() -> float:
	return float(sheet["speed"]) / 5.0 * Rules.M + (3.0 if fx.has("longstrider") else 0.0)


## Armour Class, with what's on it this fight (Shield of Faith).
func ac() -> int:
	return int(sheet["ac"]) + (2 if fx.has("shield_of_faith") else 0)


## The spellcasting modifier: Charisma for a paladin, Wisdom for a ranger, Intelligence for a wizard.
func spell_mod() -> int:
	match str(sheet.get("cls", "")):
		"paladin":
			return mod("cha")
		"ranger":
			return mod("wis")
	return mod("int")


func spell_dc() -> int:
	return 8 + Rules.prof(sheet) + spell_mod()
