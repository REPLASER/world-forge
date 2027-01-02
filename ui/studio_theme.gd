extends RefCounted
## Local presentation tokens for the start page and simple Workbench only.
const BG:=Color("#1b2420")
const PANEL:=Color("#24312b")
const TEXT:=Color("#f1efe5")
const MUTED:=Color("#b9c9b8")
const STROKE:=Color("#819382")
const GOLD:=Color("#efd395")
const GOLD_INK:=Color("#18221d")
const FOCUS:=Color("#fff2d1")

static func box(fill:Color,stroke:Color,width:int=1,radius:int=8,padding:int=10)->StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=fill;s.border_color=stroke;s.set_border_width_all(width);s.set_corner_radius_all(radius)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:s.set_content_margin(side,padding)
	return s

static func focus_box()->StyleBoxFlat:
	var s:=box(Color(0,0,0,0),FOCUS,2,8,10)
	s.draw_center=false
	return s

static func make()->Theme:
	var t:=Theme.new();t.default_font_size=15
	t.set_color("font_color","Label",TEXT)
	t.set_color("font_color","RichTextLabel",TEXT)
	t.set_color("default_color","RichTextLabel",TEXT)
	for control in ["Button","OptionButton","CheckButton"]:
		t.set_color("font_color",control,TEXT)
		t.set_color("font_hover_color",control,TEXT)
		t.set_color("font_pressed_color",control,TEXT)
		t.set_color("font_focus_color",control,TEXT)
		t.set_color("font_disabled_color",control,MUTED.darkened(.18))
	for typ in ["Button","OptionButton"]:
		t.set_stylebox("normal",typ,box(PANEL,STROKE))
		t.set_stylebox("hover",typ,box(PANEL.lightened(.07),FOCUS))
		t.set_stylebox("pressed",typ,box(PANEL.lightened(.12),STROKE))
		t.set_stylebox("disabled",typ,box(BG,STROKE.darkened(.45)))
		t.set_stylebox("focus",typ,focus_box())
	t.set_stylebox("focus","CheckButton",focus_box())
	t.set_color("font_color","LineEdit",TEXT)
	t.set_color("font_uneditable_color","LineEdit",MUTED)
	t.set_stylebox("normal","LineEdit",box(PANEL,STROKE,1,6,6))
	t.set_stylebox("read_only","LineEdit",box(BG,STROKE.darkened(.3),1,6,6))
	t.set_stylebox("focus","LineEdit",focus_box())
	t.set_type_variation("PrimaryButton","Button")
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		t.set_color(key,"PrimaryButton",GOLD_INK)
	t.set_stylebox("normal","PrimaryButton",box(GOLD,GOLD))
	t.set_stylebox("hover","PrimaryButton",box(GOLD.lightened(.12),FOCUS))
	t.set_stylebox("pressed","PrimaryButton",box(GOLD.darkened(.09),GOLD))
	t.set_stylebox("focus","PrimaryButton",focus_box())
	t.set_stylebox("panel","PanelContainer",box(PANEL,STROKE,1,8,12))
	return t
