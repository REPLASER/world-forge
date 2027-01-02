extends Control
## Session-only landing. One lazily created instance of the existing Workbench
## owns its world and audit screens for the entire session.
const MAIN=preload("res://ui/main.tscn")
const Presentation=preload("res://ui/studio_theme.gd")
const TypedView=preload("res://ui/typed_plan_view.gd")
var ru:=true
var home:PanelContainer
var home_scroll:ScrollContainer
var home_header:HBoxContainer
var version_label:Label
var footer_label:Label
var content:VBoxContainer
var row:HBoxContainer
var column:VBoxContainer
var cards:Array[PanelContainer]=[]
var labels:Array=[]
var language_button:Button
var example_button:Button
var world_button:Button
var open_button:Button
var example_title:Label
var world_title:Label
var example_sub:Label
var world_sub:Label
var chooser:ConfirmationDialog
var folder_button:Button
var plan_button:Button
var regional_button:Button
var workbench
var typed_view
var typed_button:Button
var layout_visited:=false
var vertical_cards:=false

func say(a:String,b:String)->String:return a if ru else b

func words(control:Control,a:String,b:String):
	labels.append([control,a,b]);control.text=say(a,b)

func label(parent:Control,a:String,b:String,points:int=15,secondary:bool=false)->Label:
	var item:=Label.new()
	item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size",points)
	if secondary:item.add_theme_color_override("font_color",Presentation.MUTED)
	parent.add_child(item);words(item,a,b)
	return item

func button(parent:Control,a:String,b:String,callback:Callable,primary:bool=false)->Button:
	var item:=Button.new();item.custom_minimum_size.y=44
	if primary:item.theme_type_variation="PrimaryButton"
	item.pressed.connect(callback);parent.add_child(item);words(item,a,b)
	return item

func _ready():
	home=PanelContainer.new();add_child(home);home.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	home.theme=Presentation.make()
	home.add_theme_stylebox_override("panel",Presentation.box(Presentation.BG,Presentation.BG,0,0,0))
	var margin:=MarginContainer.new();home.add_child(margin)
	for side in ["left","top","right","bottom"]:margin.add_theme_constant_override("margin_"+side,28)
	var scroll:=ScrollContainer.new();margin.add_child(scroll);home_scroll=scroll
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var center:=CenterContainer.new();scroll.add_child(center)
	center.size_flags_horizontal=Control.SIZE_EXPAND_FILL;center.size_flags_vertical=Control.SIZE_EXPAND_FILL
	content=VBoxContainer.new();center.add_child(content);content.add_theme_constant_override("separation",16)
	var header:=HBoxContainer.new();content.add_child(header);home_header=header;header.add_theme_constant_override("separation",12)
	var brand:=label(header,"WORLD FORGE","WORLD FORGE",24)
	brand.add_theme_color_override("font_color",Presentation.GOLD);brand.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	brand.autowrap_mode=TextServer.AUTOWRAP_OFF;brand.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	version_label=label(header,"0.42 · Preview","0.42 · Preview",14,true)
	version_label.autowrap_mode=TextServer.AUTOWRAP_OFF;version_label.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	language_button=button(header,"EN","РУС",_language);language_button.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	language_button.custom_minimum_size.x=56
	var space:=Control.new();space.custom_minimum_size.y=12;content.add_child(space)
	label(content,"Спроектируй свой игровой мир","Design your game world",32)
	label(content,"Рельеф, поселения, дороги, ресурсы и планы зданий.","Terrain, settlements, roads, resources and building layouts.",16,true)
	row=HBoxContainer.new();row.add_theme_constant_override("separation",16);content.add_child(row)
	column=VBoxContainer.new();column.add_theme_constant_override("separation",12);content.add_child(column);column.hide()
	var first:=make_card("01","Попробовать пример","Try an example","Готовая схема поселения","Explore a sample settlement","Попробовать","Try it",_begin_example,false)
	example_button=first.action;example_title=first.title;example_sub=first.subtitle
	var second:=make_card("02","Создать мир","Create a world","Континент или острова","Start with a continent or islands","Создать мир","Create world",_begin_world,true)
	world_button=second.action;world_title=second.title;world_sub=second.subtitle
	var third:=make_card("03","Открыть проект","Open a project","Продолжить локальную работу","Resume local work","Открыть","Open",_open_chooser,false)
	open_button=third.action
	var secondary:=HBoxContainer.new();content.add_child(secondary);secondary.add_theme_constant_override("separation",12)
	typed_button=button(secondary,"Ресурсы и работы","Resources & work",_begin_typed)
	var typed_note:=label(secondary,"Дефицит, партии производства и лимиты работ (без карты).","Shortages, production batches and work limits (without a map).",14,true)
	typed_note.size_flags_horizontal=Control.SIZE_EXPAND_FILL;typed_note.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	label(content,"На выходе: переносимые планировочные данные и 3D-схема, а не готовый игровой уровень.",
		"Export planning data and a 3D blockout, not a finished game level.",15)
	footer_label=label(content,"Без регистрации · MIT · локальные данные","No account required · MIT · local data",14,true)
	chooser=ConfirmationDialog.new();add_child(chooser);chooser.dialog_autowrap=true;chooser.get_ok_button().hide()
	var options:=VBoxContainer.new();chooser.add_child(options);options.custom_minimum_size=Vector2(500,230);options.add_theme_constant_override("separation",8);options.theme=Presentation.make()
	folder_button=button(options,"Сохранённая папка мира","Saved world design folder",_choose_type.bind("folder"))
	label(options,"Целая папка проектного экспорта, с явной проверкой перед заменой.","A complete exported design folder; verified before replacing anything.",14,true)
	plan_button=button(options,"План поселения (.json)","Settlement plan (.json)",_choose_type.bind("plan"))
	label(options,"Карта с каталогом, улицами и зданиями.","Layout with catalog, streets and buildings.",14,true)
	regional_button=button(options,"Региональные правила (.json)","Regional project brief (.json)",_choose_type.bind("project"))
	label(options,"Региональное ТЗ для расчёта планов поселений.","Regional specification for calculating settlement layouts.",14,true)
	chooser.canceled.connect(_cancel_chooser)
	resized.connect(_reflow);get_window().size_changed.connect(_reflow);_language_text();_reflow();example_button.grab_focus()

func make_card(number:String,a:String,b:String,sub_a:String,sub_b:String,action_a:String,action_b:String,callback:Callable,primary:bool)->Dictionary:
	var card:=PanelContainer.new();row.add_child(card);cards.append(card)
	card.custom_minimum_size=Vector2(300,210);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var inside:=VBoxContainer.new();card.add_child(inside);inside.add_theme_constant_override("separation",10)
	var marker:=label(inside,number,number,14,true)
	marker.add_theme_color_override("font_color",Presentation.GOLD)
	var title:=label(inside,a,b,22)
	var subtitle:=label(inside,sub_a,sub_b,15,true)
	var gap:=Control.new();gap.size_flags_vertical=Control.SIZE_EXPAND_FILL;inside.add_child(gap)
	var action_button:=button(inside,action_a,action_b,callback,primary)
	return {"title":title,"subtitle":subtitle,"action":action_button}

func _reflow():
	if not is_instance_valid(content):return
	var width:float=maxf(250.0,minf(1090.0,size.x-56.0))
	content.custom_minimum_size.x=width
	# KEEP can letterbox physical windows without changing logical Control size.
	# Choose layout by the effective smaller width, not the outer window alone.
	var win:Vector2i=get_window().size
	var effective:float=minf(float(win.x),size.x)
	if get_window().content_scale_aspect==Window.CONTENT_SCALE_ASPECT_KEEP:
		effective=minf(effective,float(win.y)*1140.0/760.0)
	var narrow:bool=effective<990.0
	var focus:Control=get_viewport().gui_get_focus_owner()
	if narrow!=vertical_cards:
		vertical_cards=narrow
		var destination:Control=column if narrow else row
		for card in cards:card.reparent(destination,false)
		row.visible=not narrow;column.visible=narrow
		if is_instance_valid(focus) and home.is_ancestor_of(focus):focus.grab_focus()
	for card in cards:card.custom_minimum_size=Vector2(minf(300.0,width),150 if narrow else 210)

func _language():
	ru=not ru;_language_text()

func _language_text():
	for pair in labels:pair[0].text=say(pair[1],pair[2])
	chooser.title=say("Что открываем?","Choose a project type")
	chooser.dialog_text=say("Выбери тип сохранённых данных. Исходные файлы не меняются.","Choose your saved data type. Original files remain unchanged.")
	chooser.get_cancel_button().text=say("Отмена","Cancel")
	if layout_visited:
		example_title.text=say("Продолжить план","Continue layout")
		example_sub.text=say("Вернуться к текущей схеме поселения","Return to the current settlement layout")
		example_button.text=say("Продолжить","Continue")
	if is_instance_valid(workbench) and not workbench.world_studio.source.is_empty():
		world_title.text=say("Продолжить мир","Continue world")
		world_sub.text=say("Вернуться к текущим данным мира","Return to the current world workspace")
		world_button.text=say("Продолжить","Continue")

func _begin_typed():
	if not is_instance_valid(typed_view):
		typed_view=TypedView.new();typed_view.hide();add_child(typed_view)
		typed_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		typed_view.home_requested.connect(_return_from_typed)
	home.hide();typed_view.show();typed_view.enter(ru)

func _return_from_typed(language_ru:bool):
	ru=language_ru;typed_view.hide();home.show();_language_text();_reflow();typed_button.grab_focus()

func _ensure_workbench():
	if is_instance_valid(workbench):return
	workbench=MAIN.instantiate();workbench.hide();add_child(workbench)
	workbench.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	workbench.set_simple_mode(true)
	workbench.home_requested.connect(_return_home)
	workbench.world_studio.close_requested.connect(_return_from_studio)
	workbench.metric_audit.close_requested.connect(_return_from_audit)

func _enter_workbench():
	_ensure_workbench();home.hide();workbench.show()
	workbench.ru=ru;workbench.apply_language()

func _begin_example():
	_enter_workbench();layout_visited=true;workbench.home_button.grab_focus()

func _begin_world():
	_enter_workbench();workbench._open_world_studio()

func _return_from_studio():
	layout_visited=true;ru=workbench.world_studio.ru;workbench.ru=ru;workbench.apply_language()
	workbench.world_button.grab_focus()

func _return_from_audit():
	ru=workbench.metric_audit.ru;workbench.ru=ru;workbench.apply_language()

func _return_home(language_ru:bool):
	ru=language_ru;layout_visited=true;workbench.hide();home.show()
	_language_text();_reflow();example_button.grab_focus()

func _open_chooser():
	chooser.popup_centered(Vector2i(560,330));folder_button.grab_focus()

func _cancel_chooser():
	open_button.grab_focus()

func _choose_type(kind:String):
	if not chooser.visible:return
	chooser.hide()
	_open_selected.call_deferred(kind)

func _open_selected(kind:String):
	if not home.visible:return
	_enter_workbench()
	if kind=="folder":
		workbench._open_world_studio();workbench.world_studio._choose("author_resume")
	else:
		layout_visited=true;workbench._choose(kind)
