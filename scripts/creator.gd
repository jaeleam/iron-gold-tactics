class_name Creator
extends CanvasLayer
## The character creator (Joe, 27 Nov): a name, one of the party's four classes, a painted portrait, and ability
## scores by point buy (27 points, SRD 5.1) or rolled (4d6, drop the lowest, six times). Hill Dwarf: Con +2, Wis +1.

signal done(sheet: Dictionary)

var cls := "paladin"
var method := "buy"
var base := {"str": 15, "dex": 10, "con": 14, "int": 8, "wis": 12, "cha": 13}
var rolled: Array = []
var assign := {}               # (rolled) ability -> index into rolled
var portrait := 0
var name_edit: LineEdit
var class_box: HBoxContainer
var class_note: RichTextLabel
var port_box: HBoxContainer
var ab_box: GridContainer
var points_label: Label
var summary: RichTextLabel
var method_buy: Button
var method_roll: Button
var roll_btn: Button

const GOLD := Color(0.91, 0.77, 0.42)


func _ready() -> void:
	layer = 50
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.025, 0.02, 0.97)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 40)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	m.add_child(v)
	var t := Label.new()
	t.text = "IRON & GOLD: TACTICS  ·  WHO ARE YOU?"
	t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", GOLD)
	v.add_child(t)
	var sub := Label.new()
	sub.text = "A Hill Dwarf of Kald Hollow (Constitution +2, Wisdom +1). Your companions are Hrolf, Sigrun and Stitchbeard."
	sub.add_theme_color_override("font_color", Color(0.75, 0.7, 0.62))
	v.add_child(sub)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 30)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	# left: name, class, portrait
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(560, 0)
	left.add_theme_constant_override("separation", 10)
	cols.add_child(left)
	left.add_child(head("NAME"))
	name_edit = LineEdit.new()
	name_edit.text = "Thrain"
	name_edit.custom_minimum_size = Vector2(300, 36)
	name_edit.text_changed.connect(func(_t): refresh())
	left.add_child(name_edit)
	left.add_child(head("CLASS"))
	class_box = HBoxContainer.new()
	left.add_child(class_box)
	for k in ["paladin", "fighter", "ranger", "wizard"]:
		var b := Button.new()
		b.text = str(Rules.CLASSES[k]["name"])
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(130, 38)
		var kk: String = k
		b.pressed.connect(func(): cls = kk; refresh())
		class_box.add_child(b)
	class_note = RichTextLabel.new()
	class_note.bbcode_enabled = true
	class_note.fit_content = true
	class_note.custom_minimum_size = Vector2(540, 0)
	left.add_child(class_note)
	left.add_child(head("PORTRAIT"))
	port_box = HBoxContainer.new()
	port_box.add_theme_constant_override("separation", 8)
	left.add_child(port_box)
	for i in Rules.PORTRAITS.size():
		var tb := TextureButton.new()
		tb.texture_normal = load(Rules.PORTRAITS[i][0])
		tb.ignore_texture_size = true
		tb.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_COVERED
		tb.custom_minimum_size = Vector2(128, 160)
		tb.toggle_mode = true
		tb.tooltip_text = Rules.PORTRAITS[i][1]
		var ii := i
		tb.pressed.connect(func(): portrait = ii; refresh())
		var fr := PanelContainer.new()
		fr.add_child(tb)
		port_box.add_child(fr)
	# right: ability scores, then the summary and begin
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	right.add_child(head("ABILITY SCORES"))
	var mh := HBoxContainer.new()
	right.add_child(mh)
	method_buy = Button.new()
	method_buy.text = "Point buy (27)"
	method_buy.toggle_mode = true
	method_buy.pressed.connect(func(): method = "buy"; refresh())
	mh.add_child(method_buy)
	method_roll = Button.new()
	method_roll.text = "Roll 4d6, drop the lowest"
	method_roll.toggle_mode = true
	method_roll.pressed.connect(func():
		method = "roll"
		if rolled.is_empty():
			do_roll()
		refresh())
	mh.add_child(method_roll)
	roll_btn = Button.new()
	roll_btn.text = "Roll again"
	roll_btn.pressed.connect(func(): do_roll(); refresh())
	mh.add_child(roll_btn)
	var rec := Button.new()
	rec.text = "Suggest for my class"
	rec.pressed.connect(suggest)
	mh.add_child(rec)
	points_label = Label.new()
	points_label.add_theme_color_override("font_color", GOLD)
	right.add_child(points_label)
	ab_box = GridContainer.new()
	ab_box.columns = 6
	ab_box.add_theme_constant_override("h_separation", 12)
	right.add_child(ab_box)
	summary = RichTextLabel.new()
	summary.bbcode_enabled = true
	summary.fit_content = true
	summary.custom_minimum_size = Vector2(560, 0)
	right.add_child(summary)
	var go := Button.new()
	go.text = "Begin"
	go.custom_minimum_size = Vector2(200, 46)
	go.add_theme_font_size_override("font_size", 20)
	go.pressed.connect(finish)
	right.add_child(go)
	suggest()


func head(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_color_override("font_color", GOLD)
	l.add_theme_font_size_override("font_size", 14)
	return l


func do_roll() -> void:
	rolled.clear()
	var rl: Array = []
	for i in 6:
		var r: Array = Rules.dice(4, 6)
		var d: Array = (r[1] as Array).duplicate()
		d.sort()
		var kept: int = d[1] + d[2] + d[3]
		rolled.append(kept)
		rl.append("%s → %d" % [str(r[1]), kept])
	rolled.sort()
	rolled.reverse()
	assign.clear()
	var order: Array = Rules.CLASSES[cls]["order"]
	for i in 6:
		assign[order[i]] = i
	print("CREATOR rolled: ", rl)


func suggest() -> void:
	var order: Array = Rules.CLASSES[cls]["order"]
	if method == "buy":
		var arr := [15, 14, 13, 12, 10, 8]
		for i in 6:
			base[order[i]] = arr[i]
	else:
		for i in 6:
			assign[order[i]] = i
	refresh()


func spent() -> int:
	var t := 0
	for k in Rules.ABILITIES:
		t += int(Rules.POINT_COST[int(base[k])])
	return t


func scores() -> Dictionary:
	if method == "buy":
		return base.duplicate()
	var out := {}
	for k in Rules.ABILITIES:
		out[k] = int(rolled[int(assign.get(k, 0))]) if not rolled.is_empty() else 10
	return out


func refresh() -> void:
	for b in class_box.get_children():
		(b as Button).button_pressed = (b as Button).text == str(Rules.CLASSES[cls]["name"])
	var c: Dictionary = Rules.CLASSES[cls]
	class_note.text = "[color=#c9b89a]%s[/color]\n[color=#8a857a]Hit die d%d · %s[/color]" % [c["blurb"], c["hit_die"], c["armour"]]
	for i in port_box.get_child_count():
		var fr := port_box.get_child(i) as PanelContainer
		var tb := fr.get_child(0) as TextureButton
		tb.button_pressed = i == portrait
		tb.modulate = Color.WHITE if i == portrait else Color(0.5, 0.5, 0.5)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0)
		sb.border_color = GOLD if i == portrait else Color(0.2, 0.17, 0.13)
		sb.set_border_width_all(3)
		fr.add_theme_stylebox_override("panel", sb)
	method_buy.button_pressed = method == "buy"
	method_roll.button_pressed = method == "roll"
	for b in class_box.get_children():
		(b as Button).add_theme_color_override("font_color", GOLD if (b as Button).button_pressed else Color(0.7, 0.67, 0.6))
	roll_btn.visible = method == "roll"
	for b in [method_buy, method_roll]:
		(b as Button).add_theme_color_override("font_color", GOLD if (b as Button).button_pressed else Color(0.7, 0.67, 0.6))

	for ch in ab_box.get_children():
		ch.queue_free()
	var sc := scores()
	for k in Rules.ABILITIES:
		var cell := VBoxContainer.new()
		ab_box.add_child(cell)
		var nm := Label.new()
		nm.text = Rules.ABILITY_NAMES[k]
		nm.add_theme_font_size_override("font_size", 13)
		cell.add_child(nm)
		var bonus: int = int((Rules.RACE["bonus"] as Dictionary).get(k, 0))
		var final: int = int(sc[k]) + bonus
		cell.custom_minimum_size = Vector2(118, 0)
		var val := Label.new()
		val.text = "%d  (%s)" % [final, Rules.sgn(Rules.mod(final))]
		val.add_theme_font_size_override("font_size", 22)
		cell.add_child(val)
		var note := Label.new()
		note.text = ("%d + %d dwarf" % [int(sc[k]), bonus]) if bonus else ("%d" % int(sc[k]))
		note.add_theme_font_size_override("font_size", 11)
		note.add_theme_color_override("font_color", Color(0.6, 0.57, 0.5))
		cell.add_child(note)
		var row := HBoxContainer.new()
		cell.add_child(row)
		if method == "buy":
			var minus := Button.new()
			minus.custom_minimum_size = Vector2(36, 30)
			minus.text = "−"
			minus.disabled = int(base[k]) <= 8
			var kk: String = k
			minus.pressed.connect(func(): base[kk] = int(base[kk]) - 1; refresh())
			row.add_child(minus)
			var plus := Button.new()
			plus.custom_minimum_size = Vector2(36, 30)
			plus.text = "+"
			var nxt := int(base[k]) + 1
			plus.disabled = nxt > 15 or spent() - int(Rules.POINT_COST[int(base[k])]) + int(Rules.POINT_COST.get(nxt, 99)) > Rules.POINTS
			plus.pressed.connect(func(): base[kk] = int(base[kk]) + 1; refresh())
			row.add_child(plus)
		else:
			var ob := OptionButton.new()
			for i in rolled.size():
				ob.add_item(str(rolled[i]), i)
			ob.selected = int(assign.get(k, 0))
			var kk2: String = k
			ob.item_selected.connect(func(i):
				# swap with whoever had it
				for other in assign:
					if int(assign[other]) == i:
						assign[other] = assign[kk2]
				assign[kk2] = i
				refresh())
			row.add_child(ob)
	points_label.text = ("Points left: %d of %d" % [Rules.POINTS - spent(), Rules.POINTS]) if method == "buy" else ("Rolled: %s  ·  give each to an ability" % str(rolled))
	var sh := Rules.make_sheet(name_edit.text if name_edit.text.strip_edges() != "" else "Thrain", cls, sc, Rules.PORTRAITS[portrait][0])
	var atk: Array = sh["attacks"][0]
	var hit: int = Rules.mod(int(sh[str(atk[2])])) + 2
	summary.text = "[color=#e8c46a][b]%s[/b][/color], %s %s 1\nHit points [b]%d[/b] · Armour Class [b]%d[/b] (%s) · Speed 25 ft\n%s %s, %s\n[color=#8a857a]%s[/color]" % [
		sh["name"], Rules.RACE["name"], c["name"], sh["hp"], sh["ac"], sh["ac_note"], atk[0], Rules.sgn(hit),
		Rules.dmg_text([atk[3][0], atk[3][1], Rules.mod(int(sh[str(atk[2])])) if atk[3][2] else 0]), Rules.RACE["traits"]]


func finish() -> void:
	var nm := name_edit.text.strip_edges()
	if nm == "":
		nm = "Thrain"
	done.emit(Rules.make_sheet(nm, cls, scores(), Rules.PORTRAITS[portrait][0]))
	queue_free()
