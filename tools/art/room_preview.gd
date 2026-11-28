extends Node3D
# args: room.json kit_root out_prefix   Builds a room from a layout file and renders two isometric shots.
func _ready():
	var a = OS.get_cmdline_user_args()
	var d = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	for p in d["pieces"]:
		var gs = GLTFState.new(); var doc = GLTFDocument.new(); doc.append_from_file(a[1] + "/" + p[0] + ".glb", gs)
		var s = doc.generate_scene(gs); add_child(s)
		s.position = Vector3(p[1][0], p[1][1], p[1][2]); s.rotation_degrees.y = p[2]
	var env = WorldEnvironment.new(); var e = Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.03,0.03,0.04)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.35,0.42,0.55); e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC; e.glow_enabled = true; env.environment = e; add_child(env)
	var sun = DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-60, 35, 0); sun.light_energy = 0.35; sun.light_color = Color(0.6,0.7,0.9); sun.shadow_enabled = true; add_child(sun)
	for l in d["lights"]:
		var o = OmniLight3D.new(); o.position = Vector3(l[0], l[1], l[2]); o.shadow_enabled = true
		if l[3] == "warm": o.light_color = Color(1.0,0.6,0.25); o.light_energy = 3.0; o.omni_range = 7.0
		else: o.light_color = Color(0.3,0.95,0.8); o.light_energy = 1.4; o.omni_range = 4.0
		add_child(o)
	var cam = Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = d["size"]; add_child(cam)
	var c = Vector3(d["center"][0], d["center"][1], d["center"][2])
	var dirs = [Vector3(1,1.15,1).normalized(), Vector3(-1,1.15,1).normalized()]
	for i in 2:
		cam.position = c + dirs[i] * 40; cam.look_at(c, Vector3.UP); cam.current = true
		for k in 4: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%d.png" % [a[2], i])
	get_tree().quit()
