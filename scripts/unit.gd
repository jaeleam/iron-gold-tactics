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
var talk := ""                   # an npc's line, or the id of what to say
var height := 1.35
var inv := {}                    # what it carries: item id -> count
var reacted := false             # its reaction (an opportunity attack) is spent until its next turn


func setup(sheet_id: String, team_name: String, colour_override = null) -> void:
	id = sheet_id
	sheet = (Rules.SHEETS[sheet_id] as Dictionary).duplicate(true)
	team = team_name
	if sheet.has("hp_dice"):
		var hd: Array = sheet["hp_dice"]
		var r: Array = Rules.dice(int(hd[0]), int(hd[1]))
		max_hp = maxi(1, int(r[0]) + int(hd[2]))
	else:
		max_hp = int(sheet["hp"])
	hp = max_hp
	used = {"lay_on_hands": 5, "second_wind": 1, "slots": int(sheet.get("slots", 0)), "arcane_recovery": 1, "hit_dice": 1}
	var m := str(sheet["model"])
	if m.begins_with("goblin"):
		build_goblin(m == "goblin_boss")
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
	var ps: PackedScene = load("res://assets/models/people/%s.glb" % m)
	model = ps.instantiate()
	add_child(model)
	# stand it on the ground at a dwarf's height, whatever size Tripo made it
	var bb := aabb_of(model)
	if bb.size.y > 0.01:
		var k := height / bb.size.y
		model.scale = Vector3.ONE * k
		model.position.y = -bb.position.y * k
	model.rotation.y = yaw_offset
	anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim:
		for n in anim.get_animation_list():
			if n in ["idle", "walk", "look_around", "sit"]:
				anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR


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
func build_goblin(boss: bool) -> void:
	height = 1.05 if not boss else 1.2
	model = Node3D.new()
	add_child(model)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.42, 0.52, 0.26) if not boss else Color(0.36, 0.44, 0.22)
	skin.roughness = 0.8
	var rag := StandardMaterial3D.new()
	rag.albedo_color = Color(0.32, 0.24, 0.16)
	rag.roughness = 0.95
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.45, 0.43, 0.4)
	iron.metallic = 0.7
	iron.roughness = 0.45
	var eye := StandardMaterial3D.new()
	eye.albedo_color = Color(1.0, 0.75, 0.2)
	eye.emission_enabled = true
	eye.emission = Color(1.0, 0.6, 0.1)
	eye.emission_energy_multiplier = 1.5
	var k := height / 1.05
	var body := part(CapsuleMesh.new(), rag, Vector3(0, 0.5, 0) * k, Vector3(0.36, 0.62, 0.3) * k)
	part(SphereMesh.new(), skin, Vector3(0, 0.95, 0.03) * k, Vector3(0.36, 0.32, 0.34) * k)
	for sx in [-1.0, 1.0]:
		var ear := part(CylinderMesh.new(), skin, Vector3(sx * 0.2, 1.0, 0.0) * k, Vector3(0.05, 0.22, 0.08) * k)
		ear.rotation_degrees = Vector3(0, 0, -sx * 70)
		part(SphereMesh.new(), eye, Vector3(sx * 0.07, 0.97, 0.17) * k, Vector3(0.05, 0.04, 0.03) * k)
		part(CapsuleMesh.new(), skin, Vector3(sx * 0.1, 0.17, 0) * k, Vector3(0.1, 0.34, 0.1) * k)
	var arm := part(CapsuleMesh.new(), skin, Vector3(0.23, 0.58, 0.08) * k, Vector3(0.08, 0.4, 0.08) * k)
	arm.rotation_degrees = Vector3(-35, 0, 0)
	var blade := part(BoxMesh.new(), iron, Vector3(0.26, 0.72, 0.36) * k, Vector3(0.04, 0.08, 0.5) * k)
	blade.rotation_degrees = Vector3(-20, 0, 0)
	if boss:
		part(BoxMesh.new(), iron, Vector3(0, 0.62, 0.02) * k, Vector3(0.4, 0.34, 0.34) * k)
		part(CylinderMesh.new(), iron, Vector3(-0.26, 0.55, 0.12) * k, Vector3(0.3, 0.03, 0.3) * k).rotation_degrees = Vector3(90, 0, 70)
	else:
		part(CylinderMesh.new(), rag, Vector3(-0.24, 0.55, 0.12) * k, Vector3(0.26, 0.03, 0.26) * k).rotation_degrees = Vector3(90, 0, 70)
	proc_parts = [body]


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
	if team == "foe":
		inv = Rules.roll_loot(id)


func mod(stat: String) -> int:
	return Rules.mod(int(sheet[stat]))


func speed_m() -> float:
	return float(sheet["speed"]) / 5.0 * Rules.M
