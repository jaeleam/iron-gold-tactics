class_name Areas
extends RefCounted
## The places, drawn as grids of 2 m cells and built into the world: walls and floors with collision, a navigation
## mesh baked over them, lights, props, and the spots where people stand and things can be used.
##
## Legend:  R cavern rock (tall)   # wall   h house   . floor   X a way out   c cage bars
## Everything else (who stands where, what can be used) is placed by cell in the area's own list.

const CELL := 2.0
const WALL_H := 3.0

var game: Node3D
var walls: Array = []          # [MeshInstance3D, centre (world)] for fading between camera and party
var spots := {}                # area -> name -> world position
var nav: Dictionary = {}       # area -> NavigationRegion3D
var origin := {"town": Vector3.ZERO, "mine": Vector3(0, 0, 1000), "undercliff": Vector3(0, 0, -1000), "cellar": Vector3(0, 0, 2000)}
var cave_mat: ShaderMaterial
var harvest: Array = []        # the things you can gather: Area3D with meta kind
var path_points: Array = []    # the old road through the Undercliff, laid once the rock's in the physics world
var mats := {}
var doors: Array = []          # the cage door's bars, taken away when it's broken open


func _init(g: Node3D) -> void:
	game = g


static func grid(w: int, h: int, fill: String) -> Array:
	var g: Array = []
	for z in h:
		g.append(fill.repeat(w))
	return g


static func carve(g: Array, x0: int, z0: int, x1: int, z1: int, ch := ".") -> void:
	for z in range(z0, z1 + 1):
		var row: String = g[z]
		for x in range(x0, x1 + 1):
			row = row.substr(0, x) + ch + row.substr(x + 1)
		g[z] = row


static func setc(g: Array, x: int, z: int, ch: String) -> void:
	var row: String = g[z]
	g[z] = row.substr(0, x) + ch + row.substr(x + 1)


func cell(area: String, x: float, z: float, y := 0.0) -> Vector3:
	return origin[area] + Vector3(x * CELL + CELL * 0.5, y, z * CELL + CELL * 0.5)


# ================================================================ materials
func mat(key: String) -> StandardMaterial3D:
	if mats.has(key):
		return mats[key]
	var m := StandardMaterial3D.new()
	match key:
		"rock":
			m.albedo_texture = load("res://assets/materials/cave_rock/albedo.jpg")
			m.normal_enabled = true
			m.normal_texture = load("res://assets/materials/cave_rock/normal.jpg")
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.22, 0.22, 0.22)
			m.albedo_color = Color(0.62, 0.58, 0.54)
			m.roughness = 0.92
		"floor_stone":
			m.albedo_texture = load("res://assets/materials/cave_rock/albedo.jpg")
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.35, 0.35, 0.35)
			m.albedo_color = Color(0.5, 0.47, 0.44)
			m.roughness = 0.85
		"flags":
			m.albedo_color = Color(0.42, 0.4, 0.37)
			m.roughness = 0.8
		"plank":
			m.albedo_color = Color(0.36, 0.24, 0.14)
			m.roughness = 0.85
		"wall_tavern":
			m.albedo_texture = load("res://assets/materials/cave_rock/albedo.jpg")
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.5, 0.5, 0.5)
			m.albedo_color = Color(0.7, 0.62, 0.52)
			m.roughness = 0.9
		"house":
			m.albedo_texture = load("res://assets/materials/cave_rock/albedo.jpg")
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.4, 0.4, 0.4)
			m.albedo_color = Color(0.66, 0.6, 0.54)
		"roof":
			m.albedo_color = Color(0.3, 0.2, 0.16)
			m.roughness = 0.9
		"timber":
			m.albedo_color = Color(0.3, 0.2, 0.12)
			m.roughness = 0.9
		"iron":
			m.albedo_color = Color(0.3, 0.29, 0.28)
			m.metallic = 0.75
			m.roughness = 0.45
		"brass":
			m.albedo_color = Color(0.75, 0.58, 0.28)
			m.metallic = 0.8
			m.roughness = 0.35
		"dark":
			m.albedo_color = Color(0.02, 0.02, 0.02)
			m.roughness = 1.0
		"paper":
			m.albedo_color = Color(0.86, 0.8, 0.66)
			m.roughness = 0.95
		"flame":
			m.albedo_color = Color(1.0, 0.6, 0.25)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.5, 0.15)
			m.emission_energy_multiplier = 3.0
		"plank2":
			m.albedo_color = Color(0.31, 0.21, 0.12)
			m.roughness = 0.85
		"crate":
			m.albedo_color = Color(0.42, 0.3, 0.18)
			m.roughness = 0.9
		"canvas":
			m.albedo_color = Color(0.55, 0.48, 0.36)
			m.roughness = 0.95
		"rug":
			m.albedo_color = Color(0.45, 0.18, 0.14)
			m.roughness = 1.0
		"window":
			m.albedo_color = Color(1.0, 0.7, 0.35)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.55, 0.2)
			m.emission_energy_multiplier = 0.9
		"door":
			m.albedo_color = Color(0.26, 0.17, 0.1)
			m.roughness = 0.9
		"glowcap":
			m.albedo_color = Color(0.55, 0.85, 1.0)
			m.emission_enabled = true
			m.emission = Color(0.35, 0.7, 1.0)
			m.emission_energy_multiplier = 2.2
		"water":
			m.albedo_color = Color(0.1, 0.16, 0.2)
			m.metallic = 0.3
			m.roughness = 0.1
	mats[key] = m
	return m


## Dressed stone in blocks (Joe, 27 Nov: "a stone block texture to the walkways"): a running bond of blocks with
## mortar between, each block its own shade, the cave rock's grain over it. Works on floors and on walls.
func block_mat(base: Color, size := 1.0) -> ShaderMaterial:
	var key := "block_%s_%.2f" % [base.to_html(), size]
	if mats.has(key):
		return mats[key]
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform vec4 base_col : source_color;
uniform vec4 mortar_col : source_color = vec4(0.16, 0.15, 0.14, 1.0);
uniform float block = 1.0;
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 wp;
varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 uv = abs(wn.y) > 0.5 ? wp.xz : (abs(wn.x) > abs(wn.z) ? wp.zy : wp.xy);
	vec2 p = uv / vec2(block * 1.6, block * (abs(wn.y) > 0.5 ? 1.0 : 0.55));
	float row = floor(p.y);
	p.x += mod(row, 2.0) * 0.5;
	vec2 id = floor(p);
	vec2 f = fract(p);
	float edge = min(min(f.x, 1.0 - f.x) * 1.6, min(f.y, 1.0 - f.y));
	float m = smoothstep(0.015, 0.05, edge);
	float bevel = smoothstep(0.05, 0.16, edge);
	float t = h(id);
	vec3 g = texture(grain, uv * 0.11 + vec2(t * 3.1, t * 1.7)).rgb;
	vec3 c = base_col.rgb * (0.78 + 0.34 * t) * (0.55 + 0.7 * g.r);
	ALBEDO = mix(mortar_col.rgb, c * (0.82 + 0.18 * bevel), m);
	ROUGHNESS = mix(1.0, 0.78, m);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("base_col", base)
	m.set_shader_parameter("block", size)
	m.set_shader_parameter("grain", load("res://assets/materials/cave_rock/albedo.jpg"))
	mats[key] = m
	return m


# ================================================================ building blocks
func box(parent: Node3D, size: Vector3, at: Vector3, m: Material, solid := true, fade := false, rot_y := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = at
	mi.rotation.y = rot_y
	if fade:
		var own := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
		own.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		mi.material_override = own
		walls.append([mi, Vector3.ZERO])
	else:
		mi.material_override = m
	parent.add_child(mi)
	if fade:
		walls[walls.size() - 1][1] = mi.global_position
	if solid:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
		mi.add_child(sb)
	return mi


func prop(parent: Node3D, path: String, at: Vector3, height: float, yaw := 0.0) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var n: Node3D = (load(path) as PackedScene).instantiate()
	parent.add_child(n)
	n.position = at
	var bb := Unit.aabb_of(n)
	if bb.size.y > 0.01:
		var k := height / bb.size.y
		n.scale = Vector3.ONE * k
		n.position.y = at.y - bb.position.y * k
	n.rotation.y = yaw
	return n


func lamp(parent: Node3D, at: Vector3, c := Color(1.0, 0.62, 0.3), energy := 1.6, rng := 9.0, shadow := false, flame := true) -> void:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = c
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = shadow
	parent.add_child(l)
	if not flame:
		return          # (Joe, 27 Nov: no floating orbs) a light with nothing to hold it shows no flame
	var f := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	f.mesh = sm
	f.material_override = mat("flame")
	f.position = at
	parent.add_child(f)


func post_lamp(parent: Node3D, at: Vector3) -> void:
	box(parent, Vector3(0.16, 2.6, 0.16), at + Vector3(0, 1.3, 0), mat("timber"), true)
	box(parent, Vector3(0.6, 0.1, 0.1), at + Vector3(0.25, 2.55, 0), mat("timber"), false)
	lamp(parent, at + Vector3(0.5, 2.35, 0), Color(1.0, 0.62, 0.3), 1.8, 11.0)


func usable(parent: Node3D, use: String, label: String, at: Vector3, size := Vector3(1.6, 2.0, 1.6)) -> Area3D:
	var a := Area3D.new()
	a.collision_layer = 4
	a.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	a.add_child(cs)
	a.position = at + Vector3(0, size.y * 0.5, 0)
	a.set_meta("use", use)
	a.set_meta("label", label)
	parent.add_child(a)
	return a


## Floors and walls from the grid, walls merged along each row.
func build_grid(area: String, g: Array, root: Node3D, floor_m: String, wall_heights: Dictionary) -> void:
	var o: Vector3 = origin[area]
	var w := (g[0] as String).length()
	var h := g.size()
	# one floor slab under it all
	if floor_m != "":
		box(root, Vector3(w * CELL, 1.0, h * CELL), o + Vector3(w * CELL * 0.5, -0.5, h * CELL * 0.5), mat(floor_m), true)
	for z in h:
		var row: String = g[z]
		var x := 0
		while x < w:
			var ch := row[x]
			if not wall_heights.has(ch):
				x += 1
				continue
			var x1 := x
			while x1 + 1 < w and row[x1 + 1] == ch:
				x1 += 1
			var spec: Array = wall_heights[ch]
			var hh: float = spec[0]
			var n := x1 - x + 1
			var at := o + Vector3((x + n * 0.5) * CELL, hh * 0.5, z * CELL + CELL * 0.5)
			var bx := box(root, Vector3(n * CELL, hh, CELL), at, mat(spec[1]), true, bool(spec[2]))
			if ch == "d":
				doors.append(bx)
			x = x1 + 1


# ================================================================ the art's kit (build 3.1)
## Kit pieces come at true size on the 2 m grid (assets/kit). Origin at floor level, centre of the footprint; walls
## run along X with the dressed face toward +Z.
var kit_fades: Array = []        # [node, materials, aabb]: kit walls and frames that fade when they hide the party


func kit(parent: Node3D, piece: String, at: Vector3, yaw := 0.0, fade := false, solid := false) -> Node3D:
	var path := "res://assets/kit/%s.glb" % piece
	if not ResourceLoader.exists(path):
		push_warning("no kit piece " + path)
		return null
	var n: Node3D = (load(path) as PackedScene).instantiate()
	parent.add_child(n)
	n.global_position = at
	n.rotation.y = yaw
	if fade or solid:
		var bb := Unit.aabb_of(n)
		if fade:
			var ms: Array = []
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				var m3 := mi as MeshInstance3D
				for si in m3.mesh.get_surface_count():
					var src := m3.get_active_material(si)
					var own: StandardMaterial3D = (src as StandardMaterial3D).duplicate() if src is StandardMaterial3D else StandardMaterial3D.new()
					own.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
					m3.set_surface_override_material(si, own)
					ms.append(own)
			kit_fades.append([n, ms, n.global_transform * bb])
		if solid:
			var sb := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(maxf(bb.size.x, 0.2), maxf(bb.size.y, 0.2), maxf(bb.size.z, 0.2))
			cs.shape = bs
			cs.position = bb.get_center()
			sb.add_child(cs)
			n.add_child(sb)
	return n


## A glow on a kit prop: emission on its materials (the build lost the concepts' glow), and a light.
func kit_glow(n: Node3D, c: Color, energy := 1.0, light := 1.4, rng := 4.0, light_y := 1.0) -> void:
	if n == null:
		return
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		for si in m3.mesh.get_surface_count():
			var src := m3.get_active_material(si)
			if src is StandardMaterial3D:
				var own: StandardMaterial3D = (src as StandardMaterial3D).duplicate()
				own.emission_enabled = true
				own.emission = c
				own.emission_energy_multiplier = energy
				if own.albedo_texture:
					own.emission_texture = own.albedo_texture
					own.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				m3.set_surface_override_material(si, own)
	if light > 0.0:
		var l := OmniLight3D.new()
		l.light_color = c
		l.light_energy = light
		l.omni_range = rng
		n.add_child(l)
		l.global_position = n.global_position + Vector3(0, light_y, 0)


## Kit floors on every open cell, and a kit wall on every edge where open floor meets rock. The rock cells stay as
## invisible blocks, so the navigation mesh and the clicks work as before.
func kit_walls(area: String, g: Array, root: Node3D, floor_piece: String, walls_kit: Array, open_chars := ".X") -> void:
	var w := (g[0] as String).length()
	var h := g.size()
	var dirs := [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]
	var k := 0
	for z in h:
		for x in w:
			var ch := (g[z] as String)[x]
			if not open_chars.contains(ch) and ch != "c" and ch != "d":
				continue
			var c := cell(area, float(x), float(z))
			kit(root, floor_piece, c)
			for d in dirs:
				var nx: int = x + d.x
				var nz: int = z + d.y
				var rock := nx < 0 or nz < 0 or nx >= w or nz >= h or (g[nz] as String)[nx] == "R"
				if not rock:
					continue
				var edge := c + Vector3(d.x, 0, d.y) * CELL * 0.5
				var yaw := atan2(-float(d.x), -float(d.y))
				kit(root, walls_kit[k % walls_kit.size()], edge, yaw, true)
				k += 1


func bake(area: String, root: Node3D) -> void:
	var nr := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.5
	nm.agent_max_climb = 0.25
	nm.agent_max_slope = 40.0
	var o: Vector3 = origin[area]
	nm.filter_baking_aabb = AABB(o + Vector3(-2, -1.0, -2), Vector3(200, 2.5, 120)) if area != "undercliff" else AABB(o + Vector3(-10, -3.0, -62), Vector3(190, 5.0, 124))
	nr.navigation_mesh = nm
	root.add_child(nr)
	# the geometry to bake from: everything already built under root
	for c in root.get_children():
		if c != nr:
			c.reparent(nr, true)
	nr.bake_navigation_mesh(false)
	nav[area] = nr


# ================================================================ the town: Kald Hollow's Lower Street, and the Anvil & Ale
## (Joe, 27 Nov) the dwarves carve their homes out of the rock: Lower Street is a cut through the stone, and every
## house is a doorway and a dressed front cut into its walls, with rooms behind: a front room with a hearth, a back
## room to sleep in. The Anvil & Ale is a hall cut back into the rock, with a big hearth, a kitchen, a storehouse and
## a cellar under it. Walkways of dressed stone blocks.
const HOUSES := [[15, "n"], [29, "n"], [15, "s"], [29, "s"]]


func build_town() -> void:
	var a := "town"
	var root := Node3D.new()
	root.name = "Town"
	game.add_child(root)
	var g := grid(40, 22, "R")
	# the Anvil & Ale: the hall, and behind it the kitchen and the storehouse
	carve(g, 3, 8, 12, 15)
	setc(g, 13, 11, ".")
	carve(g, 3, 3, 7, 6)
	carve(g, 9, 3, 12, 6)
	setc(g, 5, 7, ".")
	setc(g, 10, 7, ".")
	# Lower Street, the well square, the east gate
	carve(g, 14, 10, 36, 13)
	carve(g, 21, 8, 27, 15)
	carve(g, 37, 11, 38, 12)
	# the houses: a front room and a back room each, a door between, a door to the street
	for hh in HOUSES:
		var x0: int = hh[0]
		if hh[1] == "n":
			carve(g, x0, 3, x0 + 4, 5)
			carve(g, x0, 7, x0 + 4, 8)
			setc(g, x0 + 2, 6, ".")
			setc(g, x0 + 2, 9, ".")
		else:
			carve(g, x0, 15, x0 + 4, 16)
			carve(g, x0, 18, x0 + 4, 20)
			setc(g, x0 + 2, 17, ".")
			setc(g, x0 + 2, 14, ".")
	# (Joe, 27 Nov: "all we really see is the floor") walls just over head height, so rooms read from above
	build_grid(a, g, root, "", {"R": [3.4, "rock", true]})
	var c := func(x: float, z: float) -> Vector3: return cell(a, x, z)
	var o: Vector3 = origin[a]
	# floors: dressed blocks outside, planks in the tavern and the houses, flags in the kitchen and store
	box(root, Vector3(80.0, 1.0, 44.0), o + Vector3(40.0, -0.5, 22.0), block_mat(Color(0.52, 0.49, 0.45), 0.9), true)
	plank_floor(root, c.call(7.5, 11.5), 20.0, 16.0)
	plank_floor(root, c.call(5.0, 4.5), 10.0, 8.0, "flags")
	plank_floor(root, c.call(10.5, 4.5), 8.0, 8.0, "flags")
	for hh in HOUSES:
		var x0: int = hh[0]
		var zf: float = 7.5 if hh[1] == "n" else 15.5
		var zb: float = 4.0 if hh[1] == "n" else 19.0
		plank_floor(root, c.call(x0 + 2.0, zf), 10.0, 4.0)
		plank_floor(root, c.call(x0 + 2.0, zb), 10.0, 6.0)
	# the fronts on the street
	for hh in HOUSES:
		var x0: int = hh[0]
		if hh[1] == "n":
			carved_front(root, c.call(x0 + 2, 9), Vector3(0, 0, 1), 2)
		else:
			carved_front(root, c.call(x0 + 2, 14), Vector3(0, 0, -1), 2)
	carved_front(root, c.call(13, 11), Vector3(1, 0, 0), 5, "THE ANVIL & ALE", true)
	# ---- the hall: a great hearth in the west wall, the bar along the south, tables, the notice board by the door
	var hz := c.call(3, 11.5) as Vector3
	var hx := o.x + 6.0          # the west wall's face
	var hst := block_mat(Color(0.56, 0.5, 0.44), 0.45)
	box(root, Vector3(1.2, 3.2, 6.4), Vector3(hx + 0.6, 1.6, hz.z), hst, true)
	box(root, Vector3(0.5, 0.45, 7.2), Vector3(hx + 1.15, 3.1, hz.z), block_mat(Color(0.66, 0.6, 0.52), 0.3), false)
	box(root, Vector3(0.3, 1.9, 4.0), Vector3(hx + 1.08, 1.0, hz.z), mat("dark"), false)
	box(root, Vector3(0.6, 0.18, 3.4), Vector3(hx + 1.0, 0.15, hz.z), mat("flame"), false)
	for k in 5:
		box(root, Vector3(0.18, 0.18, 1.6), Vector3(hx + 1.0, 0.32 + (k % 2) * 0.12, hz.z - 1.2 + k * 0.6), mat("timber"), false, false, 0.3 * (k % 3))
	lamp(root, Vector3(hx + 1.6, 0.8, hz.z), Color(1.0, 0.5, 0.18), 3.4, 16.0, true, false)
	var bar := c.call(7.0, 14.3) as Vector3
	box(root, Vector3(10.0, 1.1, 0.8), bar + Vector3(0, 0.55, 0), mat("timber"), true)
	box(root, Vector3(10.2, 0.08, 1.0), bar + Vector3(0, 1.12, 0), mat("plank"), false)
	for k in 4:
		cask(root, c.call(4.5 + k * 1.6, 15.4) as Vector3 + Vector3(0, 0, 0.3))
	for t in [[5.5, 9.5], [9.5, 9.5], [5.5, 12.0], [9.5, 12.0]]:
		table_set(root, c.call(t[0], t[1]))
	var nb := c.call(11.5, 8.0) as Vector3
	nb.z = o.z + 16.0
	box(root, Vector3(1.6, 1.2, 0.12), nb + Vector3(0, 1.6, 0.08), mat("plank"), false)
	for k in 4:
		box(root, Vector3(0.32, 0.4, 0.02), nb + Vector3(-0.5 + k * 0.33, 1.65 + (k % 2) * 0.12, 0.16), mat("paper"), false)
	usable(root, "notice_board", "The notice board", nb + Vector3(0, 0, 0.7), Vector3(1.8, 2.4, 1.2))
	lamp(root, c.call(8.0, 11.0) + Vector3(0, 2.6, 0), Color(1.0, 0.7, 0.4), 1.2, 12.0, false, false)
	# ---- the kitchen: an oven cut into the wall, the cauldron on its fire, a work table, shelves
	var kz := o.z + 6.0
	box(root, Vector3(3.0, 2.4, 1.0), c.call(4.0, 3.0) as Vector3 + Vector3(0, 1.2, -0.5), hst, true)
	box(root, Vector3(1.4, 0.9, 0.2), c.call(4.0, 3.0) as Vector3 + Vector3(0, 0.8, 0.02), mat("dark"), false)
	lamp(root, c.call(4.0, 3.0) as Vector3 + Vector3(0, 0.7, 0.4), Color(1.0, 0.5, 0.2), 1.6, 8.0, false, false)
	prop(root, "res://assets/models/props/firepit_cauldron.glb", c.call(6.0, 4.0), 1.3)
	lamp(root, c.call(6.0, 4.0) + Vector3(0, 0.5, 0), Color(1.0, 0.55, 0.2), 1.2, 6.0, false, false)
	box(root, Vector3(2.6, 0.9, 1.1), c.call(4.5, 5.5) as Vector3 + Vector3(0, 0.45, 0), mat("timber"), true)
	shelf(root, c.call(7.0, 3.0) as Vector3 + Vector3(0.4, 0, -0.55), 0.0)
	# ---- the storehouse: crates, barrels and sacks, and the trapdoor to the cellar
	for k in 5:
		box(root, Vector3(0.9, 0.9, 0.9), c.call(9.3 + (k % 3) * 0.9, 3.2 + (k / 3) * 0.9) as Vector3 + Vector3(0, 0.45 + (k / 3) * 0.0, 0), mat("crate"), true, false, 0.1 * k)
	for k in 3:
		cask(root, c.call(12.2, 3.5 + k * 0.9))
	for k in 4:
		sack(root, c.call(9.5 + k * 0.6, 6.4))
	var trap := c.call(11.0, 5.5) as Vector3
	box(root, Vector3(1.6, 0.06, 1.6), trap + Vector3(0, 0.03, 0), mat("door"), false)
	box(root, Vector3(0.12, 0.08, 0.5), trap + Vector3(0.5, 0.08, 0), mat("iron"), false)
	gateway(root, "to_cellar", "The cellar", trap, Vector3(2.0, 1.6, 2.0))
	# ---- the houses' rooms
	var hr := RandomNumberGenerator.new()
	hr.seed = 33
	for hh in HOUSES:
		var x0: int = hh[0]
		var n: bool = hh[1] == "n"
		var front := c.call(x0 + 2.0, 7.5 if n else 15.5) as Vector3
		var backr := c.call(x0 + 2.0, 4.0 if n else 19.0) as Vector3
		# the front room: a hearth cut into the side wall, a table, a shelf
		var hearth_x: float = o.x + x0 * CELL + 0.45
		box(root, Vector3(0.9, 2.2, 2.4), Vector3(hearth_x, 1.1, front.z), hst, true)
		box(root, Vector3(0.2, 0.9, 1.2), Vector3(hearth_x + 0.46, 0.55, front.z), mat("dark"), false)
		lamp(root, Vector3(hearth_x + 0.9, 0.5, front.z), Color(1.0, 0.5, 0.18), 1.3, 7.0, false, false)
		table_set(root, front + Vector3(2.0, 0, 0), true)
		shelf(root, Vector3(o.x + (x0 + 5) * CELL - 0.35, 0, front.z), PI * 0.5)
		# the back room: a bed or two, a chest, a rug
		var beds := 1 + hr.randi() % 2
		for k in beds:
			bed(root, Vector3(o.x + x0 * CELL + 1.2 + k * 2.2, 0, backr.z + (-1.6 if n else 1.6)), 0.0 if n else PI)
		box(root, Vector3(1.0, 0.6, 0.6), backr + Vector3(3.2, 0.3, (1.9 if n else -1.9)), mat("crate"), true)
		box(root, Vector3(3.0, 0.02, 2.0), backr + Vector3(0, 0.02, 0), mat("rug"), false)
		lamp(root, backr + Vector3(0, 2.2, 0), Color(1.0, 0.65, 0.35), 0.7, 6.0, false, false)
	spots[a] = {
		"start": c.call(9.0, 11.5), "nb": nb + Vector3(0, 0, 1.4), "barkeep": c.call(7.0, 15.0),
		"patron1": c.call(4.6, 10.0), "patron2": c.call(10.4, 12.6), "patron3": c.call(5.5, 12.8),
		"cook": c.call(4.5, 4.4), "house_n1": c.call(17.0, 7.6), "house_s2": c.call(31.0, 19.0),
		"door": c.call(13.0, 11.0), "street": c.call(18.0, 11.5), "gate": c.call(38.0, 11.5),
		"from_out": c.call(35.0, 11.5), "well": c.call(24.0, 11.5), "from_cellar": trap + Vector3(-1.6, 0, 0),
	}
	for lx in [17.0, 22.0, 28.0, 33.0]:
		post_lamp(root, c.call(lx, 10.0) + Vector3(0, 0, -0.4))
		post_lamp(root, c.call(lx + 2.0, 13.0) + Vector3(0, 0, 0.4))
	var wl := spots[a]["well"] as Vector3
	box(root, Vector3(1.8, 0.8, 1.8), wl + Vector3(0, 0.4, 0), block_mat(Color(0.5, 0.47, 0.43), 0.35), true)
	box(root, Vector3(1.3, 0.05, 1.3), wl + Vector3(0, 0.78, 0), mat("water"), false)
	for sx in [-0.8, 0.8]:
		box(root, Vector3(0.14, 1.6, 0.14), wl + Vector3(sx, 1.4, 0), mat("timber"), false)
	box(root, Vector3(1.8, 0.14, 0.14), wl + Vector3(0, 2.2, 0), mat("timber"), false)
	carved_front(root, c.call(37, 11.5), Vector3(-1, 0, 0), 3, "THE UNDERCLIFF", true, 2.0, false)
	gateway(root, "to_undercliff", "The Undercliff", spots[a]["gate"] as Vector3 + Vector3(0.5, 0, 0), Vector3(2.4, 2.8, 4.0))
	bake(a, root)


# ================================================================ furniture
func plank_floor(root: Node3D, at: Vector3, w: float, d: float, kind := "plank") -> void:
	if kind == "plank":
		var n := int(d / 0.5)
		for k in n:
			box(root, Vector3(w, 0.04, 0.48), at + Vector3(0, 0.02, -d * 0.5 + 0.25 + k * 0.5), mat("plank" if k % 3 != 1 else "plank2"), false)
	else:
		box(root, Vector3(w, 0.04, d), at + Vector3(0, 0.02, 0), block_mat(Color(0.48, 0.45, 0.42), 0.5), false)


func table_set(root: Node3D, at: Vector3, small := false) -> void:
	var w := 1.2 if small else 1.6
	box(root, Vector3(w, 0.08, 0.9), at + Vector3(0, 0.78, 0), mat("plank"), false)
	box(root, Vector3(w - 0.2, 0.74, 0.7), at + Vector3(0, 0.37, 0), mat("timber"), true)
	for sx in [-1.0, 1.0]:
		box(root, Vector3(0.45, 0.45, 0.45), at + Vector3(sx * (w * 0.5 + 0.4), 0.23, 0), mat("timber"), true)
	box(root, Vector3(0.12, 0.16, 0.12), at + Vector3(0.2, 0.9, 0.1), mat("brass"), false)
	lamp(root, at + Vector3(-0.2, 0.95, -0.1), Color(1.0, 0.6, 0.28), 0.6, 3.5, false, true)


func cask(root: Node3D, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.36
	cm.bottom_radius = 0.36
	cm.height = 0.95
	cm.radial_segments = 12
	mi.mesh = cm
	mi.material_override = mat("timber")
	mi.position = at + Vector3(0, 0.48, 0)
	root.add_child(mi)
	for y in [0.2, 0.75]:
		var band := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.375
		bm.bottom_radius = 0.375
		bm.height = 0.06
		band.mesh = bm
		band.material_override = mat("iron")
		band.position = at + Vector3(0, y, 0)
		root.add_child(band)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 0.38
	cy.height = 1.0
	cs.shape = cy
	cs.position.y = 0.5
	sb.add_child(cs)
	sb.position = at
	root.add_child(sb)


func sack(root: Node3D, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.32
	sm.height = 0.6
	mi.mesh = sm
	mi.material_override = mat("canvas")
	mi.position = at + Vector3(0, 0.28, 0)
	mi.scale = Vector3(1.0, 1.0, 0.8)
	root.add_child(mi)


func shelf(root: Node3D, at: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = yaw
	root.add_child(n)
	for y in [0.6, 1.2, 1.8]:
		box(n, Vector3(1.8, 0.06, 0.4), Vector3(0, y, 0), mat("plank"), false)
	for sx in [-0.88, 0.88]:
		box(n, Vector3(0.06, 2.0, 0.4), Vector3(sx, 1.0, 0), mat("timber"), false)
	for k in 5:
		box(n, Vector3(0.18, 0.22, 0.18), Vector3(-0.7 + k * 0.35, 1.34, 0), mat(["brass", "canvas", "iron"][k % 3]), false)


func bed(root: Node3D, at: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = yaw
	root.add_child(n)
	box(n, Vector3(1.2, 0.45, 2.1), Vector3(0, 0.23, 0), mat("timber"), true)
	box(n, Vector3(1.1, 0.12, 1.5), Vector3(0, 0.5, 0.25), mat("rug"), false)
	box(n, Vector3(0.9, 0.14, 0.4), Vector3(0, 0.52, -0.75), mat("canvas"), false)


## A way between places, made obvious: the click area, a pulsing ring on the floor, and the place's name over it.
func gateway(root: Node3D, use: String, label: String, at: Vector3, size := Vector3(2.4, 2.8, 2.4)) -> Area3D:
	var ar := usable(root, use, label, at, size)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.75
	tm.outer_radius = 0.95
	tm.rings = 32
	ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(1.0, 0.75, 0.35, 0.8)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = rm
	ring.scale = Vector3(1.0, 0.06, 1.0)
	ring.position = at + Vector3(0, 0.06, 0)
	root.add_child(ring)
	var t := ring.create_tween().set_loops()
	t.tween_property(ring, "scale", Vector3(1.25, 0.06, 1.25), 0.9).set_trans(Tween.TRANS_SINE)
	t.tween_property(ring, "scale", Vector3(1.0, 0.06, 1.0), 0.9).set_trans(Tween.TRANS_SINE)
	var l := Label3D.new()
	l.text = "▸ " + label.to_upper()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0012
	l.font_size = 26
	l.outline_size = 8
	l.modulate = Color(1.0, 0.82, 0.5)
	l.position = at + Vector3(0, 2.6, 0)
	root.add_child(l)
	ar.set_meta("gateway", true)
	return ar


## A front carved into the rock: a dressed-stone face with a doorway (a door, or open for a hall or a gate), lit
## windows either side, a cornice, a step, and a name cut over the door if it has one. at is the doorway's cell (cut
## into the rock), out the way it faces (into the street), w the width of dressed face either side, dw half the
## doorway's width.
func carved_front(root: Node3D, at: Vector3, out: Vector3, w: int, name := "", open := false, dw := 1.0, windows := true) -> void:
	var side := Vector3(out.z, 0, -out.x).abs()
	var thick := out.abs()
	var face := at + out * 1.0          # the rock's face, where the cell meets the street
	var back := at - out * 1.0          # the back of the doorway's cut
	var yaw := atan2(out.x, out.z)
	var dressed := block_mat(Color(0.64, 0.58, 0.5), 0.5)
	var trim := block_mat(Color(0.72, 0.66, 0.56), 0.3)
	for s in [-1.0, 1.0]:
		var p: Vector3 = face + side * float(s) * (dw + w * 0.5) + out * 0.06
		box(root, side * w + Vector3(0, 3.3, 0) + thick * 0.12, p + Vector3(0, 1.65, 0), dressed, false)
		# (Joe, 27 Nov) homes cut into rock have few windows, and only on the street: one small one, on one side
		if windows and s > 0.0:
			box(root, side * 0.5 + Vector3(0, 0.6, 0) + thick * 0.04, p + out * 0.08 + Vector3(0, 1.85, 0), mat("window"), false)
			box(root, side * 0.05 + Vector3(0, 0.6, 0) + thick * 0.06, p + out * 0.1 + Vector3(0, 1.85, 0), mat("timber"), false)
			box(root, side * 0.7 + Vector3(0, 0.1, 0) + thick * 0.25, p + out * 0.16 + Vector3(0, 1.5, 0), trim, false)
		box(root, side * 0.4 + Vector3(0, 2.7, 0) + thick * 0.4, face + side * float(s) * (dw + 0.15) + out * 0.1 + Vector3(0, 1.35, 0), trim, false)
	box(root, side * (dw * 2.0 + 0.9) + Vector3(0, 0.45, 0) + thick * 0.45, face + out * 0.1 + Vector3(0, 2.9, 0), trim, false)
	box(root, side * (dw * 2.0 + w * 2.0 + 0.6) + Vector3(0, 0.25, 0) + thick * 0.35, face + out * 0.12 + Vector3(0, 3.38, 0), trim, false)
	box(root, side * (dw * 2.0 + 0.4) + Vector3(0, 0.14, 0) + thick * 0.8, face + out * 0.4 + Vector3(0, 0.07, 0), trim, false)
	if not open:
		box(root, side * (dw * 2.0) + Vector3(0, 2.9, 0) + thick * 0.1, back + out * 0.1 + Vector3(0, 1.45, 0), mat("door"), false)
		box(root, side * 0.12 + Vector3(0, 0.12, 0) + thick * 0.1, back + out * 0.2 + side * 0.6 + Vector3(0, 1.3, 0), mat("brass"), false)
	lamp(root, face + out * 0.6 + side * (dw + 0.6) + Vector3(0, 2.6, 0), Color(1.0, 0.62, 0.3), 1.0, 6.0)
	if name != "":
		var l := Label3D.new()
		l.text = name
		l.font_size = 64
		l.pixel_size = 0.006
		l.modulate = Color(0.25, 0.18, 0.1)
		l.outline_size = 0
		l.position = face + out * 0.36 + Vector3(0, 2.9, 0)
		l.rotation.y = yaw
		root.add_child(l)


# ================================================================ the Greystone Mine
func build_mine() -> void:
	var a := "mine"
	var root := Node3D.new()
	root.name = "Mine"
	game.add_child(root)
	var g := grid(44, 30, "R")
	carve(g, 3, 23, 9, 28)          # the entrance hall
	carve(g, 5, 18, 6, 22)          # up the first tunnel
	carve(g, 2, 11, 13, 17)         # the sorting room: two goblins and an archer
	carve(g, 14, 13, 19, 14)        # east tunnel
	carve(g, 20, 8, 30, 19)         # the old cavern: three goblins and an archer
	carve(g, 24, 3, 25, 7)          # the deep tunnel
	carve(g, 26, 1, 42, 7)          # the bottom: the boss, and the miners in the goblins' cage
	carve(g, 37, 1, 41, 2, "c")     # the cage (bars along its front, row 3)
	carve(g, 37, 3, 41, 3, "c")
	setc(g, 39, 3, "d")             # its door
	carve(g, 38, 1, 40, 2)          # inside the cage
	setc(g, 6, 29, "X")
	carve(g, 5, 29, 6, 29)
	setc(g, 6, 29, "X")
	build_grid(a, g, root, "floor_stone", {"R": [WALL_H + 0.6, "rock", true], "c": [2.6, "iron", false], "d": [2.6, "brass", false]})
	# (build 3.1) the art's mine kit over the blocks: packed-earth floors, rough rock walls, timber frames
	for n in root.get_children():
		if n is MeshInstance3D and not (n in doors) and (n as MeshInstance3D).material_override != mat("iron"):
			(n as MeshInstance3D).visible = false
	kit_walls(a, g, root, "structure/floor_mine_2m", ["structure/wall_rock_2m_a", "structure/wall_rock_2m_b"])
	var c := func(x: float, z: float) -> Vector3: return cell(a, x, z)
	# shoring frames across the tunnels (4 m wide: the tunnels are two cells), boarding between some
	for t in [[5.5, 21.5, 0.0], [5.5, 19.0, 0.0], [15.5, 13.5, 90.0], [18.0, 13.5, 90.0], [24.5, 6.5, 0.0], [24.5, 4.0, 0.0]]:
		var tp := cell(a, float(t[0]), float(t[1])) - Vector3(0, 0, 0)
		kit(root, "props/shoring_frame", tp + Vector3(0, 0, 0), deg_to_rad(float(t[2])), true)
	# rails up the entrance and into the sorting room, with the ore cart on them
	for z in range(23, 29):
		kit(root, "structure/rails_straight_2m", c.call(6.0, float(z)) + Vector3(-1.0, 0.0, 0), PI * 0.5)
	for z in range(18, 23):
		kit(root, "structure/rails_straight_2m", c.call(5.5, float(z)), PI * 0.5)
	kit(root, "props/ore_cart", c.call(5.5, 24.5) + Vector3(-0.5, 0, 0), PI * 0.5, false, true)
	kit(root, "props/ore_cart", c.call(3.0, 14.0), 0.5, false, true)
	kit(root, "props/broken_wheel", c.call(8.3, 27.4), 0.4)
	kit(root, "props/beam_stack", c.call(8.0, 24.0), PI * 0.5, false, true)
	kit(root, "props/rubble_pile", c.call(3.3, 23.5), 0.0, false, true)
	# lantern posts in the rooms (warm: colour 1.0 0.6 0.25, energy about 3, range about 7)
	for l in [[4.0, 26.5], [3.0, 11.5], [12.5, 16.5], [21.0, 8.5], [29.5, 18.5], [27.0, 1.5], [33.5, 6.5], [41.5, 6.5]]:
		var lp: Vector3 = c.call(float(l[0]), float(l[1]))
		kit(root, "props/lantern_post", lp, 0.0, false, true)
		lamp(root, lp + Vector3(0, 2.0, 0), Color(1.0, 0.6, 0.25), 2.6, 8.0, false, false)
	# ore veins against the walls, the gold seam to the room
	for v in [[2.0, 16.6, 0.0], [13.0, 11.4, PI], [20.0, 18.6, 0.0], [30.0, 10.0, -PI * 0.5], [42.0, 4.0, -PI * 0.5]]:
		kit(root, "props/ore_vein", c.call(float(v[0]), float(v[1])), float(v[2]), false, true)
	# the goblins' camp in the old cavern: tents, a fire, bones, a totem, and a barricade to shoot from
	var fire := c.call(25.0, 13.0) as Vector3
	kit(root, "props/campfire", fire, 0.0, false, false)
	lamp(root, fire + Vector3(0, 0.6, 0), Color(1.0, 0.5, 0.15), 2.8, 12.0, true, false)
	kit(root, "props/goblin_tent", c.call(21.5, 17.5), 0.6, false, true)
	kit(root, "props/goblin_tent", c.call(28.5, 17.0), -0.5, false, true)
	kit(root, "props/bone_pile", c.call(22.0, 9.5), 0.0)
	kit(root, "props/goblin_totem", c.call(25.0, 15.5), 0.0, false, true)
	kit(root, "props/goblin_totem", c.call(33.0, 3.0), 0.0, false, true)
	for bp in [[24.5, 10.5, 0.0], [12.0, 14.0, PI * 0.5]]:
		var bar := kit(root, "props/goblin_barricade", c.call(float(bp[0]), float(bp[1])), float(bp[2]), false, true)
		if bar:
			bar.add_to_group("cover")
	kit(root, "props/bone_pile", c.call(36.0, 5.5), 1.0)
	kit(root, "props/treasure_chest", c.call(35.5, 1.6), PI, false, true)
	var hoard := usable(root, "goblin_hoard", "The goblins' hoard", c.call(35.5, 2.2), Vector3(1.6, 1.2, 1.6))
	hoard.set_meta("loot", {"gp": 25, "sp": 40, "potion_healing": 1})
	hoard.set_meta("title", "THE GOBLINS' HOARD")
	# the cage: a door in its front, the miners and their overseer inside
	var cage_door := c.call(39.0, 3.0) as Vector3
	usable(root, "cage", "The cage door", cage_door + Vector3(0, 0, 0.9), Vector3(2.0, 2.4, 1.2))
	gateway(root, "to_undercliff_back", "Out to the Undercliff", c.call(6.0, 28.6), Vector3(3.6, 2.6, 2.4))
	box(root, Vector3(3.6, 3.0, 0.2), c.call(5.5, 29.0) + Vector3(0, 1.5, 0.8), mat("dark"), false)
	spots[a] = {
		"entry": c.call(6.0, 27.0), "to_town": c.call(6.0, 28.5),
		"cage_door": cage_door + Vector3(0, 0, 1.6),
		"miner1": c.call(38.3, 1.4), "miner2": c.call(39.6, 1.2), "miner3": c.call(40.6, 1.6), "overseer": c.call(39.3, 2.2),
	}
	# who's waiting where: [sheet, cell x, cell z, group]
	spots[a]["foes"] = [
		["goblin", 5.0, 13.0, 1], ["goblin", 9.0, 15.0, 1], ["goblin_archer", 11.5, 12.0, 1],
		["goblin", 23.0, 12.0, 2], ["goblin", 26.0, 16.0, 2], ["goblin", 27.0, 11.0, 2], ["goblin_archer", 29.0, 9.0, 2],
		["goblin_boss", 34.0, 4.0, 3], ["goblin", 31.0, 2.5, 3], ["goblin", 32.0, 6.0, 3],
	]
	bake(a, root)


# ================================================================ the Undercliff: the open cavern between the town and the mine
## (Joe, 27 Nov) built by the Iron & Gold cave builder (tools/caves/undercliff.py): water-cut halls, pillars and a
## pond, and no roof, since it's seen from above. Rock that stands between the camera and the party is cut away.
func make_cave_mat() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec3 focus = vec3(0.0);
uniform vec3 cam = vec3(0.0, 20.0, 20.0);
varying vec3 wp;
varying vec3 ln;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; ln = NORMAL; }
float tri(vec3 p, vec3 w, float s) {
	return texture(detail, p.zy * s).r * w.x + texture(detail, p.xz * s).r * w.y + texture(detail, p.xy * s).r * w.z;
}
void fragment() {
	// the cutaway: rock above head height, on the camera's side of the party, close to the line between them
	vec2 toc = normalize(cam.xz - focus.xz);
	vec2 v = wp.xz - focus.xz;
	float along = dot(v, toc);
	float lat = length(v - toc * along);
	if (wp.y > focus.y + 1.6 && along > 0.5 && along < 30.0 && lat < 4.0 + along * 0.45) {
		discard;
	}
	vec3 w = pow(abs(ln), vec3(4.0));
	w /= (w.x + w.y + w.z);
	float a = tri(wp, w, 0.21);
	float b = tri(wp, w, 0.04);
	ALBEDO = COLOR.rgb * 1.45 * (0.62 + 0.55 * a) * (0.8 + 0.4 * b);
	// the tops of the rock, where it stops: darker, so the eye reads them as above
	ALBEDO *= mix(1.0, 0.45, smoothstep(5.0, 8.0, wp.y - focus.y));
	float wet = COLOR.a * smoothstep(0.35, 0.65, b + 0.2);
	ROUGHNESS = mix(0.93, 0.22, wet);
}
"""
	cave_mat = ShaderMaterial.new()
	cave_mat.shader = sh
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_CELLULAR
	fn.frequency = 0.02
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = 4
	nt.noise = fn
	cave_mat.set_shader_parameter("detail", nt)


func load_cave(path: String, parent: Node3D, at: Vector3) -> void:
	var f := FileAccess.open(path + ".bin", FileAccess.READ)
	if f == null:
		push_error("no cave at " + path)
		return
	f.get_buffer(4)
	var nch := f.get_32()
	var faces := PackedVector3Array()
	for i in nch:
		for k in 6:
			f.get_float()
		var nv := f.get_32()
		var ni := f.get_32()
		var raw := f.get_32()
		var cl := f.get_32()
		var data := f.get_buffer(cl).decompress(raw, FileAccess.COMPRESSION_DEFLATE)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = data.slice(0, nv * 12).to_vector3_array()
		arr[Mesh.ARRAY_NORMAL] = data.slice(nv * 12, nv * 24).to_vector3_array()
		arr[Mesh.ARRAY_COLOR] = data.slice(nv * 24, nv * 40).to_color_array()
		arr[Mesh.ARRAY_INDEX] = data.slice(nv * 40, nv * 40 + ni * 4).to_int32_array()
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.material_override = cave_mat
		mi.position = at
		parent.add_child(mi)
		faces.append_array(am.get_faces())
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = shape
	sb.add_child(cs)
	sb.position = at
	parent.add_child(sb)


func build_undercliff() -> void:
	var a := "undercliff"
	var o: Vector3 = origin[a]
	var root := Node3D.new()
	root.name = "Undercliff"
	game.add_child(root)
	make_cave_mat()
	load_cave("res://assets/caves/undercliff", root, o)
	var J: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/caves/undercliff.json"))
	var v := func(p) -> Vector3: return o + Vector3(float(p[0]), float(p[1]), float(p[2]))
	var sp: Dictionary = {}
	for k in J["spots"]:
		sp[k] = v.call(J["spots"][k])
	# the pond
	for w in J.get("water", []):
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.0
		cm.bottom_radius = 1.0
		cm.height = 0.04
		cm.radial_segments = 40
		mi.mesh = cm
		mi.material_override = mat("water")
		mi.scale = Vector3(float(w["r"][0]), 1.0, float(w["r"][1]))
		mi.position = v.call(w["c"])
		root.add_child(mi)
	# the gate back to town, and the mine's mouth, timbered
	var gb: Vector3 = sp["gate_back"]
	box(root, Vector3(0.3, 4.0, 6.0), gb + Vector3(-0.5, 2.0, 0), mat("dark"), false)
	gateway(root, "to_town", "Lower Street", gb + Vector3(3.0, 0, 0), Vector3(3.0, 2.8, 5.0))
	lamp(root, gb + Vector3(3.0, 2.6, 2.4), Color(1.0, 0.62, 0.3), 1.6, 10.0)
	var mm: Vector3 = sp["mine_mouth"]
	for sz in [-2.4, 2.4]:
		box(root, Vector3(0.35, 4.2, 0.35), mm + Vector3(-2.0, 2.1, sz), mat("timber"), false)
	box(root, Vector3(0.45, 0.4, 5.6), mm + Vector3(-2.0, 4.2, 0), mat("timber"), false)
	box(root, Vector3(0.3, 5.0, 8.0), mm + Vector3(3.5, 2.5, 0), mat("dark"), false)
	lamp(root, mm + Vector3(-3.0, 3.2, 2.8), Color(1.0, 0.58, 0.28), 2.0, 12.0)
	var lab := Label3D.new()
	lab.text = "GREYSTONE"
	lab.font_size = 64
	lab.pixel_size = 0.006
	lab.modulate = Color(0.85, 0.72, 0.45)
	lab.position = mm + Vector3(-2.25, 4.2, 0)
	lab.rotation.y = -PI * 0.5
	root.add_child(lab)
	gateway(root, "to_mine", "The Greystone Mine", mm + Vector3(-1.0, 0, 0), Vector3(3.6, 3.0, 6.0))
	# what's to gather: iron in the rock, mushrooms. And Iron & Gold's fungi: mushroom trees, giant mushrooms in the
	# Grove, glowcap clusters in the damp. Underground, so it's dark: the fungi and the road's lanterns are the light
	var sc: Dictionary = J["scatter"]
	var frng := RandomNumberGenerator.new()
	frng.seed = 2727
	for p in sc.get("iron", []):
		harvestable(root, "iron", v.call(p), float(p[3]))
	for p in sc.get("mushroom", []):
		harvestable(root, "mushroom", v.call(p), float(p[3]))
	for p in sc.get("mushtree", []):
		mushtree(root, v.call(p), frng)
	# (build 3.1) the art's giant mushrooms (walk under them; teal gills and a teal light under the cap), its mushroom
	# clusters beside Iron & Gold's glowcaps, amber crystals by the iron
	for p in sc.get("giant_mush", []):
		var gm := kit(root, "props/giant_mushroom", v.call(p), frng.randf() * TAU, false, false)
		kit_glow(gm, Color(0.3, 0.95, 0.8), 0.35, 1.6, 6.0, 3.6)
		if gm:
			# the stem blocks; the cap doesn't
			var sb := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.5
			cyl.height = 3.0
			cs.shape = cyl
			cs.position = Vector3(0, 1.5, 0)
			sb.add_child(cs)
			gm.add_child(sb)
	var gi := 0
	for p in sc.get("glowcap", []):
		if gi % 2 == 0:
			glowcaps(root, v.call(p), frng)
		else:
			kit_glow(kit(root, "props/mushroom_cluster", v.call(p), frng.randf() * TAU), Color(0.3, 0.95, 0.8), 0.3, 1.0, 4.0, 1.2)
		gi += 1
	var ci := 0
	for p in sc.get("iron", []):
		if ci % 2 == 0:
			var off := Vector3(1.6, 0, 0.8).rotated(Vector3.UP, float(p[3]) * TAU)
			kit_glow(kit(root, "props/crystal_cluster", v.call(p) + off, float(p[3]) * TAU, false, true), Color(1.0, 0.65, 0.25), 0.4, 1.2, 4.0, 1.0)
		ci += 1
	# the camp by the landing: the party's place for a short rest
	var camp: Vector3 = sp["landing"] + Vector3(4.0, 0, 5.0)
	var cf := kit(root, "props/campfire", ground_at(camp), 0.3)
	lamp(root, ground_at(camp) + Vector3(0, 0.7, 0), Color(1.0, 0.6, 0.25), 2.6, 9.0, false, false)
	usable(root, "campfire", "The old campfire: click to take a short rest", ground_at(camp), Vector3(2.4, 1.4, 2.4))
	for k in ["landing", "rat_hall", "grove"]:
		lamp(root, sp[k] + Vector3(0, 10.0, 0), Color(0.5, 0.55, 0.7), 1.0, 30.0, false, false)
	var road: Array = J.get("road", [])
	for i in range(1, road.size() - 1, 4):
		var lp: Vector3 = v.call(road[i]) + Vector3(0, 0, 2.8)
		if kit(root, "props/lantern_post", lp, PI, false, true) == null:
			post_lamp(root, lp)
		lamp(root, lp + Vector3(0, 2.0, 0), Color(1.0, 0.6, 0.25), 1.8, 8.0, false, false)
	path_points = []
	for p in road:
		path_points.append(v.call(p))
	spots[a] = sp
	spots[a]["rats"] = []
	for p in sc.get("rat", []):
		(spots[a]["rats"] as Array).append(v.call(p))
	bake(a, root)


## Something to gather: walk up, click, and it goes in the pack.
## The ground's height under a point (the cave floor isn't flat), by a ray down onto the colliders.
func ground_at(p: Vector3) -> Vector3:
	var space := game.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 6, 0), p + Vector3(0, -8, 0))
	var hit := space.intersect_ray(q)
	return hit["position"] if not hit.is_empty() else p


func harvestable(root: Node3D, kind: String, at: Vector3, r: float) -> void:
	var n: Node3D
	if kind == "iron":
		n = prop(root, "res://assets/models/props/iron_node.glb", at, 0.9 + r * 0.4, r * TAU)
	else:
		n = prop(root, "res://assets/models/props/mushroom.glb", at, 0.7 + r * 0.4, r * TAU)
	var ar := usable(root, "harvest", "Iron ore: click to mine it" if kind == "iron" else "Cave mushrooms: click to pick them", at, Vector3(1.4, 1.6, 1.4))
	ar.set_meta("kind", kind)
	ar.set_meta("node", n)
	harvest.append(ar)


# ================================================================ Iron & Gold's fungi (from Iron & Gold v2's main.gd)
func fungus_mat(c: Color, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


func solid_cyl(parent: Node3D, r: float, h: float, at: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = r
	cy.height = h
	cs.shape = cy
	cs.position = Vector3(0, h * 0.5, 0)
	sb.add_child(cs)
	sb.position = at
	parent.add_child(sb)


func cyl_mesh(parent: Node3D, top: float, bottom: float, h: float, at: Vector3, m: Material, tilt := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = 12
	mi.mesh = cm
	mi.material_override = m
	mi.position = at
	mi.rotation_degrees = tilt
	parent.add_child(mi)
	return mi


func cap_mesh(parent: Node3D, r: float, h: float, at: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = h
	sm.is_hemisphere = true
	mi.mesh = sm
	mi.material_override = m
	mi.position = at
	parent.add_child(mi)


## A mushroom tree: a tall pale stem, a broad cap, softly glowing gills underneath.
func mushtree(parent: Node3D, at: Vector3, r: RandomNumberGenerator) -> void:
	var hgt := r.randf_range(2.8, 5.0)
	var capc: Color = [Color(0.48, 0.36, 0.55), Color(0.55, 0.42, 0.32), Color(0.4, 0.44, 0.52)][r.randi() % 3]
	var lean := Vector3(r.randf_range(-6, 6), 0, r.randf_range(-6, 6))
	cyl_mesh(parent, 0.2, 0.32, hgt, at + Vector3(0, hgt * 0.5, 0), fungus_mat(Color(0.72, 0.68, 0.6)), lean)
	var cr := r.randf_range(1.2, 2.0)
	cap_mesh(parent, cr, cr * 0.55, at + Vector3(0, hgt, 0), fungus_mat(capc))
	cyl_mesh(parent, cr * 0.9, 0.3, 0.12, at + Vector3(0, hgt - 0.02, 0), fungus_mat(Color(0.9, 0.72, 0.5), 0.6))
	if r.randf() < 0.4:
		lamp(parent, at + Vector3(0, hgt - 0.5, 0), Color(0.9, 0.72, 0.5), 0.45, 6.0, false, false)
	solid_cyl(parent, 0.35, hgt, at)


## A giant glowing mushroom, the Grove's: a long stem and a great cap with a glowing rim.
func giant_mush(parent: Node3D, at: Vector3, r: RandomNumberGenerator) -> void:
	var gh := r.randf_range(6.0, 9.0)
	var gr := r.randf_range(2.6, 4.2)
	var gcol: Color = [Color(0.4, 0.25, 0.55), Color(0.27, 0.37, 0.55), Color(0.46, 0.27, 0.45)][r.randi() % 3]
	var grim: Color = [Color(0.7, 0.42, 0.95), Color(0.38, 0.68, 0.95), Color(0.85, 0.45, 0.85)][r.randi() % 3]
	cyl_mesh(parent, gr * 0.09, gr * 0.14, gh, at + Vector3(0, gh * 0.5, 0), fungus_mat(Color(0.72, 0.69, 0.66)))
	cap_mesh(parent, gr, gr * 0.5, at + Vector3(0, gh, 0), fungus_mat(gcol))
	cyl_mesh(parent, gr * 0.93, gr * 0.12, 0.3, at + Vector3(0, gh - 0.05, 0), fungus_mat(grim, 1.1))
	lamp(parent, at + Vector3(0, gh - 1.5, 0), grim.lerp(Color.WHITE, 0.2), 0.9, gr * 2.4, false, false)
	solid_cyl(parent, maxf(0.45, gr * 0.14), gh, at)


## A little cluster of glowcaps on the floor, each on its own stem.
func glowcaps(parent: Node3D, at: Vector3, r: RandomNumberGenerator) -> void:
	var gcc: Color = [Color(0.55, 0.35, 0.9), Color(0.3, 0.72, 0.85), Color(0.45, 0.85, 0.5)][r.randi() % 3]
	var stem := fungus_mat(Color(0.62, 0.6, 0.57))
	var cap := fungus_mat(gcc, 1.2)
	for j in 3:
		var o := Vector3(r.randf_range(-0.3, 0.3), 0, r.randf_range(-0.3, 0.3))
		var s := r.randf_range(0.08, 0.18)
		cyl_mesh(parent, 0.02, 0.03, s * 1.6, at + o + Vector3(0, s * 0.8, 0), stem)
		cap_mesh(parent, s, s * 0.6, at + o + Vector3(0, s * 1.55, 0), cap)


# ================================================================ the old road through the Undercliff
## (Joe, 27 Nov) a worn track, packed earth with rough stones laid in it here and there, following the road's line
## and sitting on the real floor. Needs the rock in the physics world, so it's laid a frame after the build.
func lay_path() -> void:
	if path_points.size() < 2:
		return
	var space := game.get_world_3d().direct_space_state
	var dense: Array = []
	for i in range(path_points.size() - 1):
		var a0: Vector3 = path_points[i]
		var a1: Vector3 = path_points[i + 1]
		var n := maxi(1, int(a0.distance_to(a1) / 1.0))
		for k in n:
			dense.append(a0.lerp(a1, float(k) / n))
	dense.append(path_points[path_points.size() - 1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var nz := FastNoiseLite.new()
	nz.frequency = 0.15
	for i in dense.size():
		var p: Vector3 = dense[i]
		var d: Vector3 = (dense[mini(i + 1, dense.size() - 1)] - dense[maxi(i - 1, 0)])
		d.y = 0
		d = d.normalized()
		var side := Vector3(-d.z, 0, d.x)
		var w := 1.5 + nz.get_noise_1d(i * 1.0) * 0.5
		var l := ground(space, p + side * w)
		var rr := ground(space, p - side * w)
		if i > 0:
			for q in [[prev_l, rr, l], [prev_l, prev_r, rr]]:
				for v in q:
					st.set_uv(Vector2(v.x, v.z))
					st.set_normal(Vector3.UP)
					st.add_vertex(v)
		prev_l = l
		prev_r = rr
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec3 g = texture(grain, wp.xz * 0.18).rgb;
	vec3 dirt = vec3(0.46, 0.4, 0.33) * (0.65 + 0.6 * g.r);
	// rough stones laid in it, not every place: irregular blocks, some missing, worn round
	vec2 p = wp.xz / vec2(1.1, 0.8);
	p.x += mod(floor(p.y), 2.0) * 0.5;
	vec2 id = floor(p);
	vec2 f = fract(p);
	float keep = step(0.55, h(id)) * step(0.3, h(floor(wp.xz / 4.0)));
	float e = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float stone = keep * smoothstep(0.06, 0.16, e + (h(id + 3.1) - 0.5) * 0.08);
	vec3 sc = vec3(0.6, 0.57, 0.52) * (0.7 + 0.4 * h(id + 7.7)) * (0.7 + 0.5 * g.r);
	ALBEDO = mix(dirt, sc, stone);
	ROUGHNESS = mix(0.98, 0.85, stone);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("grain", load("res://assets/materials/cave_rock/albedo.jpg"))
	mi.material_override = m
	game.add_child(mi)


func ground(space: PhysicsDirectSpaceState3D, p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 3.0, 0), p + Vector3(0, -3.0, 0), 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return p + Vector3(0, 0.04, 0)
	return (hit["position"] as Vector3) + Vector3(0, 0.04, 0)


# ================================================================ the Anvil & Ale's cellar
func build_cellar() -> void:
	var a := "cellar"
	var root := Node3D.new()
	root.name = "Cellar"
	game.add_child(root)
	var g := grid(14, 10, "R")
	carve(g, 1, 1, 12, 8)
	carve(g, 5, 4, 6, 5, "R")          # a pillar holding the hall up
	build_grid(a, g, root, "floor_stone", {"R": [3.4, "rock", true]})
	var c := func(x: float, z: float) -> Vector3: return cell(a, x, z)
	# the stair up (a ladder and a hatch's light), rows of casks, ale racks, a chest in the far corner
	var up := c.call(2.0, 1.5) as Vector3
	for k in 4:
		box(root, Vector3(1.4, 0.08, 0.2), up + Vector3(0, 0.4 + k * 0.6, -1.0), mat("timber"), false)
	for sx in [-0.7, 0.7]:
		box(root, Vector3(0.1, 2.8, 0.1), up + Vector3(sx, 1.4, -1.0), mat("timber"), false)
	lamp(root, up + Vector3(0, 3.0, -0.6), Color(1.0, 0.75, 0.45), 1.2, 7.0, false, false)
	gateway(root, "from_cellar", "Up to the storehouse", up, Vector3(2.2, 2.4, 2.2))
	for row in [3.0, 6.5]:
		for k in 5:
			cask(root, c.call(8.0 + k * 0.9, row))
	for k in 6:
		box(root, Vector3(0.9, 0.9, 0.9), c.call(1.5 + (k % 3) * 0.9, 7.6 - (k / 3) * 0.9), mat("crate"), true, false, 0.2 * k)
	var chest := c.call(11.5, 8.0) as Vector3
	prop(root, "res://assets/models/props/stone_chest.glb", chest, 0.8, PI)
	var ca := usable(root, "loot_chest", "An old chest", chest, Vector3(1.4, 1.2, 1.4))
	ca.set_meta("loot", {"potion_healing": 2, "sp": 14, "gp": 3})
	ca.set_meta("title", "AN OLD CHEST")
	for l in [[4.0, 3.0], [10.0, 5.0], [3.0, 7.0]]:
		lamp(root, cell(a, float(l[0]), float(l[1]), 2.0), Color(1.0, 0.6, 0.3), 1.2, 7.0)
	spots[a] = {"entry": up + Vector3(1.6, 0, 1.4), "rats": [c.call(9.0, 4.8), c.call(10.5, 5.2)]}
	bake(a, root)
