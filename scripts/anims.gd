class_name Anims
## Animation clips shared across the rigged models (build 3.1). The art's party glbs and the goblins come with idle
## and walk at most; the attack, nod, look-around, fall and sit clips live in the older Iron & Gold dwarves, all on
## the same Mixamo skeleton (body D). For another skeleton (the goblins, rigged in Tripo Studio with Mixamo names),
## each clip is retargeted: every bone takes the source bone's turn away from its T-pose, in world space, so bones
## whose local axes point differently still move the same way.

const SOURCES := {
	"idle": ["crew_dwarf", "idle"], "walk": ["crew_dwarf", "walk"], "slash": ["crew_dwarf", "slash"],
	"agree": ["crew_dwarf", "agree"], "look_around": ["rivet", "look_around"], "fall": ["hrolf", "fall"],
	"sit": ["laird", "sit"],
}
const FPS := 30.0

static var _src_cache := {}       # model -> [Skeleton3D (not in tree), AnimationPlayer]
static var _out_cache := {}       # target key -> {clip: Animation}


static func _source(model: String) -> Array:
	if not _src_cache.has(model):
		var s: Node = (load("res://assets/models/people/%s.glb" % model) as PackedScene).instantiate()
		_src_cache[model] = [s.find_child("Skeleton3D", true, false), s.find_child("AnimationPlayer", true, false), s]
	return _src_cache[model]


## Gives an AnimationPlayer every shared clip it lacks. key names the target model (for the cache); direct means
## the target is body D itself, so tracks copy as they are (only the path prefix changes).
static func equip(ap: AnimationPlayer, sk: Skeleton3D, key: String, direct: bool) -> void:
	var lib: AnimationLibrary
	if ap.has_animation_library(""):
		lib = ap.get_animation_library("")
	else:
		lib = AnimationLibrary.new()
		ap.add_animation_library("", lib)
	var prefix := String(ap.get_node(ap.root_node).get_path_to(sk))
	if not _out_cache.has(key):
		_out_cache[key] = {}
	var made: Dictionary = _out_cache[key]
	for clip in SOURCES:
		if ap.has_animation(clip) and not made.has(clip):
			continue
		if not made.has(clip):
			var src: Array = _source(SOURCES[clip][0])
			var sap := src[1] as AnimationPlayer
			if sap == null or not sap.has_animation(SOURCES[clip][1]):
				continue
			var a: Animation = sap.get_animation(SOURCES[clip][1])
			made[clip] = _copy(a, prefix) if direct else _retarget(a, src[0], sk, prefix)
		lib.add_animation(clip, made[clip])
	for n in ["idle", "walk", "look_around", "sit"]:
		if ap.has_animation(n):
			ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR


static func _copy(a: Animation, prefix: String) -> Animation:
	var b: Animation = a.duplicate(true)
	for t in b.get_track_count():
		var p := String(b.track_get_path(t))
		var bone := p.get_slice(":", 1)
		b.track_set_path(t, NodePath("%s:%s" % [prefix, bone]))
	return b


static func _globals_rest(sk: Skeleton3D) -> Array:
	var g: Array = []
	g.resize(sk.get_bone_count())
	for i in sk.get_bone_count():
		var r := sk.get_bone_rest(i).basis.get_rotation_quaternion()
		var p := sk.get_bone_parent(i)
		g[i] = (g[p] as Quaternion) * r if p >= 0 else r
	return g


static func _order(sk: Skeleton3D) -> Array:
	# parents before children
	var out: Array = []
	var seen := {}
	for i in sk.get_bone_count():
		var chain: Array = []
		var b := i
		while b >= 0 and not seen.has(b):
			chain.push_front(b)
			b = sk.get_bone_parent(b)
		for c in chain:
			seen[c] = true
			out.append(c)
	return out


## A skeleton's frame relative to its model's root (the goblins' armature is turned 90° inside the glb).
static func _frame(sk: Skeleton3D) -> Quaternion:
	var q := Quaternion.IDENTITY
	var n: Node = sk
	while n != null and n.get_parent() != null:
		if n is Node3D:
			q = (n as Node3D).transform.basis.get_rotation_quaternion() * q
		n = n.get_parent()
		if n.owner == null and n.get_parent() == null:
			break
	return q


static func _retarget(a: Animation, ss: Skeleton3D, ts: Skeleton3D, prefix: String) -> Animation:
	# both models face +Z at their roots; R turns the target skeleton's frame into the source's
	var R: Quaternion = _frame(ss).inverse() * _frame(ts)
	var Ri := R.inverse()
	var rot_tr := {}           # source bone index -> track
	var hips_pos := -1
	for t in a.get_track_count():
		var bone := String(a.track_get_path(t)).get_slice(":", 1)
		var bi := ss.find_bone(bone)
		if bi < 0:
			continue
		if a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			rot_tr[bi] = t
		elif a.track_get_type(t) == Animation.TYPE_POSITION_3D and ss.get_bone_parent(bi) < 0:
			hips_pos = t
	var gs_rest := _globals_rest(ss)
	var gt_rest := _globals_rest(ts)
	var s_order := _order(ss)
	var t_order := _order(ts)
	var map := {}              # target bone -> source bone
	for i in ts.get_bone_count():
		var j := ss.find_bone(ts.get_bone_name(i))
		if j >= 0:
			map[i] = j
	var s_root := ss.find_bone("mixamorig_Hips")
	var t_root := ts.find_bone("mixamorig_Hips")
	var k := 1.0
	if s_root >= 0 and t_root >= 0 and ss.get_bone_rest(s_root).origin.y > 0.001:
		k = ts.get_bone_rest(t_root).origin.y / ss.get_bone_rest(s_root).origin.y
	var b := Animation.new()
	b.length = a.length
	var tracks := {}
	for i in ts.get_bone_count():
		var tr := b.add_track(Animation.TYPE_ROTATION_3D)
		b.track_set_path(tr, NodePath("%s:%s" % [prefix, ts.get_bone_name(i)]))
		tracks[i] = tr
	var pos_tr := -1
	if hips_pos >= 0 and t_root >= 0:
		pos_tr = b.add_track(Animation.TYPE_POSITION_3D)
		b.track_set_path(pos_tr, NodePath("%s:%s" % [prefix, ts.get_bone_name(t_root)]))
	var n := maxi(2, int(ceil(a.length * FPS)) + 1)
	var gs: Array = []
	gs.resize(ss.get_bone_count())
	var gt: Array = []
	gt.resize(ts.get_bone_count())
	for f in n:
		var time := minf(a.length, f / FPS)
		for i in s_order:
			var l: Quaternion
			if rot_tr.has(i):
				l = a.rotation_track_interpolate(rot_tr[i], time)
			else:
				l = ss.get_bone_rest(i).basis.get_rotation_quaternion()
			var p := ss.get_bone_parent(i)
			gs[i] = (gs[p] as Quaternion) * l if p >= 0 else l
		for i in t_order:
			var p := ts.get_bone_parent(i)
			var g: Quaternion
			if map.has(i):
				var j: int = map[i]
				g = Ri * (gs[j] as Quaternion) * (gs_rest[j] as Quaternion).inverse() * R * (gt_rest[i] as Quaternion)
			else:
				var lr := ts.get_bone_rest(i).basis.get_rotation_quaternion()
				g = (gt[p] as Quaternion) * lr if p >= 0 else lr
			gt[i] = g
			var local: Quaternion = (gt[p] as Quaternion).inverse() * g if p >= 0 else g
			b.rotation_track_insert_key(tracks[i], time, local.normalized())
		if pos_tr >= 0:
			b.position_track_insert_key(pos_tr, time, Ri * (a.position_track_interpolate(hips_pos, time) * k))
	return b
