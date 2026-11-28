class_name GameUI
extends CanvasLayer
## The screen: the party's portraits and hit points, the action bar, the log where every roll is written out, the
## turn order, the quest, conversations, and the banner and fade.

signal action(id: String)
signal choice(id: String)
signal select(u)

var party_box: VBoxContainer
var rows := {}                 # unit -> {"panel", "name", "bar", "hp", "state"}
var bar: HBoxContainer
var bar_note: Label
var log_text: RichTextLabel
var turns: HBoxContainer
var round_label: Label
var quest_title: Label
var quest_body: RichTextLabel
var dlg: PanelContainer
var dlg_title: Label
var dlg_body: RichTextLabel
var dlg_choices: VBoxContainer
var hover: Label
var banner: Label
var fader: ColorRect
var help: Label
var pack_label: Label
var packs: PanelContainer
var packs_box: HBoxContainer
var tip_panel: PanelContainer
var tip_text: Label

const GOLD := Color(0.91, 0.77, 0.42)


func panel(c: Color = Color(0.05, 0.045, 0.04, 0.86)) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.border_color = Color(0.55, 0.42, 0.22, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	return p


func _ready() -> void:
	layer = 10
	# the party, bottom left
	var pp := panel()
	pp.position = Vector2(14, 0)
	pp.anchor_top = 1.0
	pp.anchor_bottom = 1.0
	pp.offset_top = -258
	pp.offset_bottom = -14
	pp.offset_left = 14
	pp.offset_right = 330
	add_child(pp)
	party_box = VBoxContainer.new()
	party_box.add_theme_constant_override("separation", 6)
	pp.add_child(party_box)
	# the log, bottom right
	var lp := panel()
	lp.anchor_left = 1.0
	lp.anchor_right = 1.0
	lp.anchor_top = 1.0
	lp.anchor_bottom = 1.0
	lp.offset_left = -500
	lp.offset_right = -14
	lp.offset_top = -330
	lp.offset_bottom = -14
	add_child(lp)
	var lv := VBoxContainer.new()
	lp.add_child(lv)
	var lt := Label.new()
	lt.text = "THE ROLLS"
	lt.add_theme_color_override("font_color", GOLD)
	lt.add_theme_font_size_override("font_size", 13)
	lv.add_child(lt)
	log_text = RichTextLabel.new()
	log_text.bbcode_enabled = true
	log_text.scroll_following = true
	log_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_text.add_theme_font_size_override("normal_font_size", 14)
	log_text.add_theme_font_size_override("bold_font_size", 14)
	lv.add_child(log_text)
	# the action bar, bottom middle
	var bp := panel()
	bp.anchor_left = 0.5
	bp.anchor_right = 0.5
	bp.anchor_top = 1.0
	bp.anchor_bottom = 1.0
	bp.offset_left = -250
	bp.offset_right = 250
	bp.offset_top = -96
	bp.offset_bottom = -14
	bp.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(bp)
	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bp.add_child(bv)
	bar_note = Label.new()
	bar_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar_note.add_theme_font_size_override("font_size", 13)
	bar_note.add_theme_color_override("font_color", Color(0.85, 0.82, 0.75))
	bv.add_child(bar_note)
	bar = HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 6)
	bv.add_child(bar)
	# the turn order, top middle
	var tv := VBoxContainer.new()
	tv.anchor_left = 0.5
	tv.anchor_right = 0.5
	tv.offset_left = -400
	tv.offset_right = 400
	tv.offset_top = 10
	tv.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(tv)
	round_label = Label.new()
	round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	round_label.add_theme_color_override("font_color", GOLD)
	round_label.add_theme_font_size_override("font_size", 16)
	tv.add_child(round_label)
	turns = HBoxContainer.new()
	turns.alignment = BoxContainer.ALIGNMENT_CENTER
	turns.add_theme_constant_override("separation", 4)
	tv.add_child(turns)
	# the quest, top right
	var qp := panel()
	qp.anchor_left = 1.0
	qp.anchor_right = 1.0
	qp.offset_left = -360
	qp.offset_right = -14
	qp.offset_top = 14
	add_child(qp)
	var qv := VBoxContainer.new()
	qp.add_child(qv)
	quest_title = Label.new()
	quest_title.add_theme_color_override("font_color", GOLD)
	quest_title.add_theme_font_size_override("font_size", 15)
	qv.add_child(quest_title)
	quest_body = RichTextLabel.new()
	quest_body.bbcode_enabled = true
	quest_body.fit_content = true
	quest_body.custom_minimum_size = Vector2(320, 0)
	quest_body.add_theme_font_size_override("normal_font_size", 14)
	qv.add_child(quest_body)
	# controls, top left
	help = Label.new()
	help.position = Vector2(16, 12)
	help.add_theme_font_size_override("font_size", 13)
	help.add_theme_color_override("font_color", Color(0.75, 0.72, 0.66, 0.8))
	help.text = "Left click: move / talk / use / target   ·   Right click: cancel\nQ / E: turn the camera   ·   Wheel: zoom   ·   WASD: look around   ·   Space: end turn"
	add_child(help)
	# the pack, under the controls
	pack_label = Label.new()
	pack_label.position = Vector2(16, 56)
	pack_label.add_theme_font_size_override("font_size", 14)
	pack_label.add_theme_color_override("font_color", GOLD)
	add_child(pack_label)
	# a tip, middle left
	tip_panel = panel(Color(0.04, 0.07, 0.09, 0.92))
	tip_panel.position = Vector2(16, 110)
	tip_panel.custom_minimum_size = Vector2(380, 0)
	tip_panel.visible = false
	add_child(tip_panel)
	tip_text = Label.new()
	tip_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_text.custom_minimum_size = Vector2(360, 0)
	tip_text.add_theme_font_size_override("font_size", 14)
	tip_text.add_theme_color_override("font_color", Color(0.75, 0.9, 1.0))
	tip_panel.add_child(tip_text)
	# everyone's packs, in the middle
	packs = panel(Color(0.06, 0.05, 0.04, 0.96))
	packs.anchor_left = 0.5
	packs.anchor_right = 0.5
	packs.anchor_top = 0.5
	packs.anchor_bottom = 0.5
	packs.offset_left = -470
	packs.offset_right = 470
	packs.offset_top = -190
	packs.grow_horizontal = Control.GROW_DIRECTION_BOTH
	packs.grow_vertical = Control.GROW_DIRECTION_BOTH
	packs.visible = false
	add_child(packs)
	var pv := VBoxContainer.new()
	packs.add_child(pv)
	var ph := HBoxContainer.new()
	pv.add_child(ph)
	var pt := Label.new()
	pt.text = "PACKS"
	pt.add_theme_color_override("font_color", GOLD)
	pt.add_theme_font_size_override("font_size", 18)
	pt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph.add_child(pt)
	var pc := Button.new()
	pc.text = "Close (I)"
	pc.pressed.connect(func(): packs.visible = false)
	ph.add_child(pc)
	packs_box = HBoxContainer.new()
	packs_box.add_theme_constant_override("separation", 14)
	pv.add_child(packs_box)
	# a conversation, in the middle
	dlg = panel(Color(0.06, 0.05, 0.04, 0.95))
	dlg.anchor_left = 0.5
	dlg.anchor_right = 0.5
	dlg.anchor_top = 0.5
	dlg.anchor_bottom = 0.5
	dlg.offset_left = -330
	dlg.offset_right = 330
	dlg.offset_top = -200
	dlg.grow_horizontal = Control.GROW_DIRECTION_BOTH
	dlg.grow_vertical = Control.GROW_DIRECTION_BOTH
	dlg.visible = false
	add_child(dlg)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 10)
	dlg.add_child(dv)
	dlg_title = Label.new()
	dlg_title.add_theme_color_override("font_color", GOLD)
	dlg_title.add_theme_font_size_override("font_size", 19)
	dv.add_child(dlg_title)
	dlg_body = RichTextLabel.new()
	dlg_body.bbcode_enabled = true
	dlg_body.fit_content = true
	dlg_body.custom_minimum_size = Vector2(620, 0)
	dlg_body.add_theme_font_size_override("normal_font_size", 16)
	dv.add_child(dlg_body)
	dlg_choices = VBoxContainer.new()
	dlg_choices.add_theme_constant_override("separation", 6)
	dv.add_child(dlg_choices)
	# hover, banner, fade
	hover = Label.new()
	hover.add_theme_font_size_override("font_size", 14)
	hover.add_theme_color_override("font_outline_color", Color.BLACK)
	hover.add_theme_constant_override("outline_size", 6)
	hover.visible = false
	add_child(hover)
	banner = Label.new()
	banner.anchor_left = 0.5
	banner.anchor_right = 0.5
	banner.offset_left = -400
	banner.offset_right = 400
	banner.offset_top = 150
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 42)
	banner.add_theme_color_override("font_color", GOLD)
	banner.add_theme_color_override("font_outline_color", Color.BLACK)
	banner.add_theme_constant_override("outline_size", 10)
	banner.modulate.a = 0.0
	add_child(banner)
	fader = ColorRect.new()
	fader.color = Color.BLACK
	fader.set_anchors_preset(Control.PRESET_FULL_RECT)
	fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fader.modulate.a = 0.0
	add_child(fader)


# ================================================================ the party
func set_party(units: Array) -> void:
	for c in party_box.get_children():
		c.queue_free()
	rows.clear()
	for u in units:
		# (build 3) the approved portraits beside each name
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		party_box.add_child(row)
		if u.sheet.has("portrait") and ResourceLoader.exists(str(u.sheet["portrait"])):
			var pf := PanelContainer.new()
			var fs := StyleBoxFlat.new()
			fs.bg_color = Color(0.1, 0.08, 0.06)
			fs.border_color = Color(0.55, 0.42, 0.2)
			fs.set_border_width_all(2)
			pf.add_theme_stylebox_override("panel", fs)
			var tr := TextureRect.new()
			tr.texture = load(str(u.sheet["portrait"]))
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.custom_minimum_size = Vector2(46, 54)
			pf.add_child(tr)
			row.add_child(pf)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		row.add_child(v)
		var top := HBoxContainer.new()
		v.add_child(top)
		var nm := Label.new()
		nm.text = "%s" % u.sheet["name"]
		nm.add_theme_color_override("font_color", u.sheet["colour"])
		nm.add_theme_font_size_override("font_size", 15)
		top.add_child(nm)
		var cl := Label.new()
		cl.text = "  %s %d  ·  AC %d" % [u.sheet["class"], u.sheet["level"], u.sheet["ac"]]
		cl.add_theme_font_size_override("font_size", 12)
		cl.add_theme_color_override("font_color", Color(0.7, 0.67, 0.6))
		top.add_child(cl)
		var hb := HBoxContainer.new()
		v.add_child(hb)
		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(210, 12)
		pb.show_percentage = false
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0.7, 0.18, 0.14)
		pb.add_theme_stylebox_override("fill", fill)
		var bgs := StyleBoxFlat.new()
		bgs.bg_color = Color(0.15, 0.12, 0.1)
		pb.add_theme_stylebox_override("background", bgs)
		hb.add_child(pb)
		var hp := Label.new()
		hp.add_theme_font_size_override("font_size", 12)
		hb.add_child(hp)
		rows[u] = {"panel": row, "bar": pb, "hp": hp, "name": nm, "class": cl}
		v.mouse_filter = Control.MOUSE_FILTER_STOP
		v.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: select.emit(u))
		v.tooltip_text = "Click: %s carries what's gathered and taken" % u.sheet["name"]
	refresh_party(null)


func refresh_party(active) -> void:
	for u in rows:
		var r: Dictionary = rows[u]
		(r["bar"] as ProgressBar).max_value = u.max_hp
		(r["bar"] as ProgressBar).value = u.hp
		var st := ""
		if not u.alive:
			st = "  dead"
		elif u.down:
			st = "  down"
		(r["hp"] as Label).text = " %d / %d%s" % [u.hp, u.max_hp, st]
		(r["panel"] as Control).modulate = Color(1, 1, 1, 1) if u == active or active == null else Color(0.75, 0.75, 0.75, 1)
		(r["name"] as Label).text = ("▶ " if u == active else "") + str(u.sheet["name"])
		(r["class"] as Label).text = "  %s %d  ·  AC %d" % [u.sheet["class"], u.sheet["level"], u.ac()]


# ================================================================ the action bar
func set_actions(note: String, items: Array) -> void:
	bar_note.text = note
	for c in bar.get_children():
		c.queue_free()
	for it in items:
		# [id, text, enabled, tooltip]
		var b := Button.new()
		b.text = str(it[1])
		b.disabled = not bool(it[2])
		b.tooltip_text = str(it[3]) if it.size() > 3 else ""
		b.custom_minimum_size = Vector2(0, 34)
		b.add_theme_font_size_override("font_size", 14)
		var id: String = it[0]
		b.pressed.connect(func(): action.emit(id))
		bar.add_child(b)


# ================================================================ the log
func write(txt: String) -> void:
	log_text.append_text(txt + "\n")


# ================================================================ turn order
func set_turns(order: Array, active, round_n: int) -> void:
	for c in turns.get_children():
		c.queue_free()
	round_label.text = ("ROUND %d" % round_n) if round_n > 0 else ""
	for u in order:
		if not u.alive:
			continue
		var p := panel(Color(0.08, 0.07, 0.06, 0.9) if u != active else Color(0.3, 0.22, 0.08, 0.95))
		var l := Label.new()
		l.text = "%s %d" % [u.sheet["name"], u.get_meta("init", 0)]
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", u.sheet["colour"] if u.team == "party" else Color(0.85, 0.5, 0.4))
		p.add_child(l)
		turns.add_child(p)


# ================================================================ quest, conversation, banner, fade
func set_quest(title: String, body: String) -> void:
	quest_title.text = title
	quest_body.text = body
	quest_title.get_parent().get_parent().visible = title != ""


func say(title: String, body: String, choices: Array) -> void:
	dlg_title.text = title
	dlg_body.text = body
	for c in dlg_choices.get_children():
		c.queue_free()
	for ch in choices:
		var b := Button.new()
		b.text = str(ch[1])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 15)
		var id: String = ch[0]
		b.pressed.connect(func(): choice.emit(id))
		dlg_choices.add_child(b)
	dlg.visible = true


func close_dialog() -> void:
	dlg.visible = false


func flash_banner(txt: String) -> void:
	banner.text = txt
	var t := create_tween()
	banner.modulate.a = 0.0
	t.tween_property(banner, "modulate:a", 1.0, 0.25)
	t.tween_interval(1.2)
	t.tween_property(banner, "modulate:a", 0.0, 0.6)


func fade(to: float, secs := 0.35) -> void:
	var t := create_tween()
	t.tween_property(fader, "modulate:a", to, secs)
	await t.finished


func show_hover(txt: String, at: Vector2) -> void:
	hover.text = txt
	hover.position = at + Vector2(18, 14)
	hover.visible = txt != ""


func set_pack(p: Dictionary) -> void:
	var bits: Array = []
	for k in p:
		bits.append("%s %d" % [k, p[k]])
	pack_label.text = ("PACK:  " + "  ·  ".join(bits)) if not bits.is_empty() else ""


func show_tip(txt: String) -> void:
	tip_text.text = txt
	tip_panel.visible = true
	var t := create_tween()
	tip_panel.modulate.a = 1.0
	t.tween_interval(14.0)
	t.tween_property(tip_panel, "modulate:a", 0.0, 1.0)
	t.tween_callback(func(): tip_panel.visible = false)


func show_packs(units: Array, sel) -> void:
	for c in packs_box.get_children():
		c.queue_free()
	for i in units.size():
		var u = units[i]
		var col := VBoxContainer.new()
		col.custom_minimum_size = Vector2(215, 0)
		packs_box.add_child(col)
		var nm := Button.new()
		nm.text = ("▶ " if u == sel else "") + str(u.sheet["name"])
		nm.flat = true
		nm.add_theme_color_override("font_color", u.sheet["colour"])
		nm.tooltip_text = "Make %s the one who carries what's gathered and taken" % u.sheet["name"]
		nm.pressed.connect(func(): select.emit(u))
		col.add_child(nm)
		var coins := Label.new()
		coins.text = "%d gold, %d silver" % [int(u.inv.get("gp", 0)), int(u.inv.get("sp", 0))]
		coins.add_theme_color_override("font_color", GOLD)
		coins.add_theme_font_size_override("font_size", 13)
		col.add_child(coins)
		for k in u.inv:
			var it: Array = Rules.ITEMS.get(k, [k, "", ""])
			if it[2] == "coin":
				continue
			var row := HBoxContainer.new()
			col.add_child(row)
			var l := Label.new()
			l.text = "%s%s" % [it[0], (" ×%d" % u.inv[k]) if int(u.inv[k]) > 1 else ""]
			l.tooltip_text = it[1]
			l.mouse_filter = Control.MOUSE_FILTER_PASS
			l.add_theme_font_size_override("font_size", 13)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l)
			if k == "potion_healing":
				var b := Button.new()
				b.text = "Drink"
				b.add_theme_font_size_override("font_size", 12)
				var idx := i
				b.pressed.connect(func(): action.emit("drink:%d" % idx))
				row.add_child(b)
	packs.visible = true
