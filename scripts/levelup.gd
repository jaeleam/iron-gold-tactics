class_name LevelUp
extends CanvasLayer
## Level 2, at the quest's end (Joe, 27 Nov): each of the party in turn. Hit points rolled or the average, and the
## choices their class makes at level 2 (a fighting style, spells). Only choices the game actually plays are offered.

signal done

var units: Array = []
var i := 0
var hp_mode := ""               # "roll" / "avg"
var hp_roll := 0
var hp_dice: Array = []
var style := ""
var picks: Array = []
var box: VBoxContainer
var g: Node

const GOLD := Color(0.91, 0.77, 0.42)


func _init(game: Node, party: Array) -> void:
	g = game
	for u in party:
		if u.alive and int(u.sheet["level"]) < Rules.MAX_LEVEL:
			units.append(u)


func _ready() -> void:
	layer = 40
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.025, 0.02, 0.92)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(c)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.085, 0.06)
	sb.border_color = Color(0.55, 0.42, 0.2)
	sb.set_border_width_all(3)
	sb.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(900, 560)
	c.add_child(panel)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	show_one()


func lbl(t: String, size := 15, col := Color(0.85, 0.8, 0.72)) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(850, 0)
	return l


func cur() -> Unit:
	return units[i]


func show_one() -> void:
	if i >= units.size():
		done.emit()
		queue_free()
		return
	var u := cur()
	hp_mode = ""
	hp_roll = 0
	hp_dice = []
	style = ""
	picks.clear()
	var L2: Dictionary = Rules.LEVEL2[u.sheet["cls"]]
	if (L2["spells"] as Array).size() == int(L2["pick"]):
		picks = (L2["spells"] as Array).duplicate()
	redraw()


func redraw() -> void:
	for ch in box.get_children():
		ch.queue_free()
	var u := cur()
	var sh: Dictionary = u.sheet
	var L2: Dictionary = Rules.LEVEL2[sh["cls"]]
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	box.add_child(top)
	if sh.has("portrait"):
		var tr := TextureRect.new()
		tr.texture = load(str(sh["portrait"]))
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.custom_minimum_size = Vector2(96, 116)
		top.add_child(tr)
	var tv := VBoxContainer.new()
	top.add_child(tv)
	var t := lbl("LEVEL UP  ·  %s, %s 2   (%d of %d)" % [sh["name"], sh["class"], i + 1, units.size()], 24, GOLD)
	t.custom_minimum_size = Vector2(700, 0)
	tv.add_child(t)
	var gl := lbl(str(L2["gains"]), 14, Color(0.75, 0.72, 0.65))
	gl.custom_minimum_size = Vector2(700, 0)
	tv.add_child(gl)
	# hit points
	box.add_child(lbl("HIT POINTS  (now %d)" % u.max_hp, 14, GOLD))
	var hh := HBoxContainer.new()
	box.add_child(hh)
	var cm := Rules.mod(int(sh["con"]))
	var avg := Rules.hp_average(sh)
	var rb := Button.new()
	rb.text = "Roll 1d%d %s +1" % [int(sh["hit_die"]), Rules.sgn(cm)]
	rb.disabled = hp_mode != ""
	rb.pressed.connect(func():
		var r: Array = Rules.dice(1, int(sh["hit_die"]))
		hp_dice = r[1]
		hp_roll = maxi(1, int(r[0]) + cm + 1)
		hp_mode = "roll"
		g.ui.write("%s rolls for hit points: 1d%d [color=#f0d080]%d[/color] %s +1 (Dwarven Toughness) = [b]%d[/b]" % [sh["name"], int(sh["hit_die"]), r[0], Rules.sgn(cm), hp_roll])
		redraw())
	hh.add_child(rb)
	var ab := Button.new()
	ab.text = "Take the average: %d" % avg
	ab.disabled = hp_mode != ""
	ab.pressed.connect(func(): hp_mode = "avg"; hp_roll = avg; redraw())
	hh.add_child(ab)
	if hp_mode != "":
		hh.add_child(lbl("   +%d hit points%s" % [hp_roll, (" (rolled %d)" % int(hp_dice[0])) if hp_mode == "roll" else ""], 16, Color(0.6, 0.9, 0.5)))
	# fighting style
	if not (L2["styles"] as Array).is_empty():
		box.add_child(lbl("FIGHTING STYLE  (choose one)", 14, GOLD))
		var sr := HBoxContainer.new()
		sr.add_theme_constant_override("separation", 8)
		box.add_child(sr)
		for st in L2["styles"]:
			var b := Button.new()
			b.text = str(Rules.STYLES[st][0])
			b.toggle_mode = true
			b.button_pressed = style == st
			b.tooltip_text = str(Rules.STYLES[st][1])
			b.custom_minimum_size = Vector2(150, 34)
			var ss: String = st
			b.pressed.connect(func(): style = ss; redraw())
			sr.add_child(b)
		if style != "":
			box.add_child(lbl("   " + str(Rules.STYLES[style][1]), 13))
	# spells
	if int(L2["pick"]) > 0:
		var all_given := (L2["spells"] as Array).size() == int(L2["pick"])
		box.add_child(lbl(("SPELLS  (into the spellbook: both)" if all_given else "SPELLS  (choose %d)" % int(L2["pick"])) + "  ·  %d first-level slots" % int(L2["slots"]), 14, GOLD))
		for sp in L2["spells"]:
			var row := HBoxContainer.new()
			box.add_child(row)
			var b := CheckBox.new()
			b.text = str(Rules.SPELLS[sp][0])
			b.button_pressed = sp in picks
			b.disabled = all_given
			b.custom_minimum_size = Vector2(170, 0)
			var spp: String = sp
			b.toggled.connect(func(on):
				if on and not spp in picks:
					picks.append(spp)
					while picks.size() > int(L2["pick"]):
						picks.pop_front()
				elif not on:
					picks.erase(spp)
				redraw())
			row.add_child(b)
			var d := lbl(str(Rules.SPELLS[sp][1]), 13, Color(0.7, 0.67, 0.6))
			d.custom_minimum_size = Vector2(660, 0)
			row.add_child(d)
	var ready := hp_mode != "" and ((L2["styles"] as Array).is_empty() or style != "") and picks.size() == int(L2["pick"])
	var ok := Button.new()
	ok.text = "Confirm" if ready else "Make each choice to confirm"
	ok.disabled = not ready
	ok.custom_minimum_size = Vector2(240, 42)
	ok.pressed.connect(confirm)
	box.add_child(ok)


func confirm() -> void:
	var u := cur()
	Rules.level_up(u.sheet, hp_roll, style, picks)
	u.max_hp += hp_roll
	u.hp = mini(u.max_hp, u.hp + hp_roll)
	u.used["slots"] = int(u.sheet.get("slots", 0))
	u.used["hit_dice"] = int(u.used["hit_dice"]) + 1
	u.used["lay_on_hands"] = 5 * int(u.sheet["level"])
	var bits: Array = ["+%d hit points (%d)" % [hp_roll, u.max_hp]]
	if style != "":
		bits.append(str(Rules.STYLES[style][0]))
	for sp in picks:
		bits.append(str(Rules.SPELLS[sp][0]))
	var cls := str(u.sheet["cls"])
	if cls == "paladin":
		bits.append("Divine Smite")
	elif cls == "fighter":
		bits.append("Action Surge")
	elif cls == "wizard":
		bits.append("School of Evocation")
	g.ui.write("[color=#e8c46a][b]%s reaches level 2.[/b][/color] %s" % [u.sheet["name"], ", ".join(bits)])
	i += 1
	show_one()


## for the autotest: make every choice, the first on offer, and confirm
func auto() -> void:
	var L2: Dictionary = Rules.LEVEL2[cur().sheet["cls"]]
	hp_mode = "avg"
	hp_roll = Rules.hp_average(cur().sheet)
	if not (L2["styles"] as Array).is_empty():
		style = L2["styles"][0]
	picks = (L2["spells"] as Array).slice(0, int(L2["pick"]))
	confirm()
