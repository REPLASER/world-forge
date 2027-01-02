extends Control
signal home_requested(language_ru:bool)
const Presentation = preload("res://ui/studio_theme.gd")
const F = preload("res://core/forge.gd")
const PP = preload("res://core/parcel_preview.gd")
const S = preload("res://core/scene_export.gd")
const P = preload("res://core/project.gd")
const R = preload("res://core/region.gd")
const MapCanvas = preload("res://ui/plan_canvas.gd")
const MetricAudit = preload("res://ui/metric_audit.gd")
const WorldStudio = preload("res://ui/world_studio.gd")
var ru := true
var plan := {}
var catalog := {}
var label_pairs := []
var editor_fields := {}
var map
var headline: Label
var status: Label
var legend: Label
var inspector: Label
var lang: Button
var dialog: FileDialog
var action := ""
var current_building := {}
var sample_idx := 0
var previous_plan := {}
var mask_button: CheckButton
var parcel_button: CheckButton
var parcel_summary: Label
var parcel_error:=""

var replacement: OptionButton
var replace_button: Button
var rotate_button: Button
var delete_button: Button
var undo_button: Button
var rebuild_prompt: ConfirmationDialog
var pending_next := false
var scale_control: SpinBox
var detach_button: Button
var validation_links := []
var project_report := {}
var project_picker: OptionButton
var project_save: Button
var main_panel: MarginContainer
var metric_audit
var metric_button: Button
var world_button: Button
var world_studio
var simple_mode:=false
var refs:Dictionary={}
var home_button:Button
var advanced_toggle:CheckButton
var data_toggle:CheckButton
var help_toggle:CheckButton
var export_toggle:Button
var example_prompt:ConfirmationDialog
var count_reason:Label
var origin_kind:="example"
var previous_origin_kind:="example"
var example_pin:=""
var previous_example_pin:=""
var layout_valid:=false

func _ready():
	var full := MarginContainer.new()
	add_child(full)
	main_panel=full
	full.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for s in ["left","right","top","bottom"]: full.add_theme_constant_override("margin_"+s,20)
	var root := VBoxContainer.new()
	full.add_child(root);refs.root=root
	root.add_theme_constant_override("separation",10)
	var mast := HBoxContainer.new()
	root.add_child(mast);refs.mast=mast
	var title := Label.new()
	title.text = "WORLD FORGE"
	title.add_theme_font_size_override("font_size",28)
	title.add_theme_color_override("font_color",Color("#efd395"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mast.add_child(title);refs.title=title
	metric_button=button(mast,"Проверить карту","Metric audit",_open_metric_audit)
	world_button=button(mast,"Студия мира","World studio",_open_world_studio)
	lang = Button.new()
	mast.add_child(lang)
	lang.pressed.connect(_language)
	var sub := Label.new()
	root.add_child(sub);refs.subtitle=sub
	words(sub,"Верстак планировок  /  улицы, модули и доступные входы","Settlement workbench  /  streets, modules and accessible doors")
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation",18)
	root.add_child(split)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(260,0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll);refs.scroll=scroll
	var side := VBoxContainer.new()
	scroll.add_child(side);refs.side=side
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation",5)
	heading(side,"ПАРАМЕТРЫ","PARAMETERS")
	field(side,"seed","Ключ","Seed",0,1000000000,42)
	field(side,"width","Ширина","Width",16,64,32)
	field(side,"height","Высота","Height",12,48,20)
	field(side,"target","Число зданий","Building target",1,128,18)
	refs.rebuild=button(side,"Пересобрать план","Rebuild plan",request_rebuild.bind(false))
	refs.next=button(side,"Следующий ключ →","Next seed →",request_rebuild.bind(true))
	side.add_child(HSeparator.new())
	heading(side,"ДАННЫЕ","DATA")
	refs.catalog=button(side,"Открыть каталог…","Load kit catalog…",_choose.bind("catalog"))
	refs.program=button(side,"Открыть ТЗ…","Load functional brief…",_choose.bind("program"))
	refs.project=button(side,"Открыть проект…","Open regional project…",_choose.bind("project"))
	project_save=button(side,"Сохранить отчёт…","Save project report…",_choose.bind("save_project"))
	project_save.disabled=true
	detach_button=button(side,"Свободный режим","Free layout",_detach_program)
	refs.open_plan=button(side,"Открыть план…","Open plan…",_choose.bind("plan"))
	refs.save_plan=button(side,"Сохранить план JSON…","Save plan JSON…",_choose.bind("save"))
	heading(side,"ЭКСПОРТ 3D","3D EXPORT")
	var scale_row:=HBoxContainer.new()
	side.add_child(scale_row);refs.scale_row=scale_row
	var scale_label:=Label.new()
	scale_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scale_row.add_child(scale_label)
	words(scale_label,"Клетка, м","Cell, m")
	scale_control=SpinBox.new()
	scale_control.min_value=.5
	scale_control.max_value=8.0
	scale_control.step=.5
	scale_control.value=2.0
	scale_control.custom_minimum_size.x=90
	scale_row.add_child(scale_control)
	refs.scene=button(side,"Сцена Godot .tscn…","Godot scene .tscn…",_choose.bind("scene"))
	side.add_child(HSeparator.new())
	heading(side,"КАТАЛОГ","KIT CATALOG")
	legend = Label.new()
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(legend)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(right);refs.right=right
	headline = Label.new()
	headline.add_theme_font_size_override("font_size",19)
	right.add_child(headline)
	var toolbar:=HBoxContainer.new()
	right.add_child(toolbar);refs.toolbar=toolbar
	mask_button=CheckButton.new()
	toolbar.add_child(mask_button)
	words(mask_button,"Резерв: кисть","Reserve brush")
	mask_button.toggled.connect(_brush)
	refs.clear_reserve=button(toolbar,"Очистить резерв","Clear reserve",_clear_reserve)
	project_picker=OptionButton.new()
	project_picker.fit_to_longest_item=false
	project_picker.clip_text=true
	project_picker.custom_minimum_size.x=155
	project_picker.visible=false
	toolbar.add_child(project_picker)
	project_picker.item_selected.connect(_select_project_site)
	var gap:=Control.new()
	gap.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	toolbar.add_child(gap)
	refs.example=button(toolbar,"Другой пример","Other example",_next_example)
	var parcel_bar:=HBoxContainer.new()
	right.add_child(parcel_bar);refs.parcel_bar=parcel_bar
	parcel_button=CheckButton.new()
	parcel_bar.add_child(parcel_button)
	words(parcel_button,"Эскиз участков","Parcel preview")
	parcel_button.toggled.connect(_toggle_parcels)
	parcel_button.gui_input.connect(_parcel_key)
	parcel_summary=Label.new()
	parcel_summary.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parcel_summary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parcel_summary.add_theme_font_size_override("font_size",12)
	parcel_bar.add_child(parcel_summary)
	parcel_summary.hide()
	map = MapCanvas.new()
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(map)
	map.picked.connect(_pick)
	map.painted.connect(_paint)
	inspector = Label.new()
	inspector.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(inspector)
	var edits:=HBoxContainer.new()
	right.add_child(edits)
	replacement=OptionButton.new()
	replacement.fit_to_longest_item=false
	replacement.clip_text=true
	replacement.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	replacement.custom_minimum_size.x=120
	edits.add_child(replacement)
	replace_button=button(edits,"Заменить","Replace",_edit.bind("replace"))
	rotate_button=button(edits,"Повернуть","Rotate",_edit.bind("rotate"))
	delete_button=button(edits,"Удалить","Remove",_edit.bind("delete"))
	undo_button=button(edits,"Отмена","Undo",_undo)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(status)
	dialog = FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.json ; JSON"])
	dialog.file_selected.connect(_chosen)
	dialog.canceled.connect(_file_cancelled)
	add_child(dialog)
	dialog.current_dir = ProjectSettings.globalize_path("res://")
	rebuild_prompt=ConfirmationDialog.new()
	rebuild_prompt.dialog_autowrap=true
	add_child(rebuild_prompt)
	rebuild_prompt.confirmed.connect(_confirm_rebuild)
	apply_language()
	_load_example(3)
	metric_audit=MetricAudit.new()
	add_child(metric_audit)
	metric_audit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	metric_audit.hide()
	metric_audit.close_requested.connect(_close_metric_audit)
	world_studio=WorldStudio.new()
	add_child(world_studio)
	world_studio.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world_studio.hide()
	world_studio.close_requested.connect(_close_world_studio)

# Only the new start scene opts into this presentation. The same actual
# controls and callbacks are reparented once; res://ui/main.tscn stays legacy.
func _retitle(control:Control,a:String,b:String):
	for pair in label_pairs:
		if pair[0]==control:
			pair[1]=a;pair[2]=b;control.text=a if ru else b;return
	words(control,a,b)

func _move_control(control:Control,parent:Control):
	control.reparent(parent,false);control.show()

func _section(parent:VBoxContainer,a:String,b:String)->Dictionary:
	var toggle:=CheckButton.new();parent.add_child(toggle);words(toggle,a,b)
	toggle.custom_minimum_size.y=36
	var body:=VBoxContainer.new();body.add_theme_constant_override("separation",6);parent.add_child(body);body.hide()
	toggle.toggled.connect(func(enabled:bool):body.visible=enabled)
	return {"toggle":toggle,"body":body}

func _help(parent:Control,a:String,b:String)->Label:
	var text:=Label.new();text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_color_override("font_color",Presentation.MUTED);parent.add_child(text);words(text,a,b)
	return text

func set_simple_mode(enabled:bool=true)->bool:
	if not enabled:return not simple_mode
	if simple_mode:return true
	simple_mode=true;main_panel.theme=Presentation.make();world_studio.set_guided_mode()
	var mast:HBoxContainer=refs.mast;var root:VBoxContainer=refs.root
	var title:Label=refs.title;title.add_theme_font_size_override("font_size",24)
	root.add_theme_constant_override("separation",6)
	main_panel.add_theme_constant_override("margin_top",14);main_panel.add_theme_constant_override("margin_bottom",14)
	home_button=button(mast,"Домой","Home",_go_home);mast.move_child(home_button,0)
	home_button.custom_minimum_size.y=40
	var side:VBoxContainer=refs.side
	for child in side.get_children():child.hide()
	var basic:=VBoxContainer.new();side.add_child(basic);basic.add_theme_constant_override("separation",6)
	heading(basic,"РАЗМЕР УЧАСТКА","LAYOUT SIZE")
	for key in ["width","height","target"]:_move_control(editor_fields[key].get_parent(),basic)
	count_reason=_help(basic,"Число задано правилами поселения.","Set by settlement rules.")
	count_reason.add_theme_font_size_override("font_size",12)
	_move_control(refs.rebuild,basic);_retitle(refs.rebuild,"Обновить план","Rebuild layout")
	_move_control(refs.example,basic)
	refs.rebuild.custom_minimum_size.y=40;refs.example.custom_minimum_size.y=40
	var section:=_section(side,"Доп. настройки","Layout options");advanced_toggle=section.toggle
	var body:VBoxContainer=section.body
	var seed_row:Control=editor_fields.seed.get_parent();_move_control(seed_row,body)
	_retitle(seed_row.get_child(0),"Вариант генерации","Layout seed")
	editor_fields.seed.tooltip_text="Одно число воспроизводит тот же план при тех же параметрах / Same number reproduces the layout for the same inputs."
	_move_control(refs.next,body);_retitle(refs.next,"Следующий вариант","Next seed")
	_move_control(detach_button,body);_retitle(detach_button,"Свободная расстановка","Allow free layout")
	_help(body,"Правила поселения отвязываются; геометрия сохраняется.","Detaches the rules; keeps the layout.")
	section=_section(side,"Данные и проверка","Data & validation");data_toggle=section.toggle;body=section.body
	for control in [refs.open_plan,refs.catalog,refs.program,refs.project,project_save,metric_button,refs.clear_reserve]:
		_move_control(control,body)
	_retitle(refs.program,"Открыть правила…","Open settlement rules…")
	_retitle(metric_button,"Проверить план","Audit layout")
	section=_section(side,"Справка и модули","Help & kits");help_toggle=section.toggle;body=section.body
	_help(body,"Правила поселения задают число модулей, допустимую площадь и связи по улицам. Эскиз показывает возможность, а не разрешение на строительство.",
		"Settlement rules define module quotas, area and street links. The preview is a geometric hypothesis, not building permission.")
	_move_control(legend,body)
	# Save and the explicit export action are always visible in the header.
	var sub:Label=refs.subtitle;sub.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;sub.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_move_control(refs.save_plan,mast);mast.move_child(refs.save_plan,2);_retitle(refs.save_plan,"Сохранить план…","Save layout…")
	refs.save_plan.theme_type_variation="PrimaryButton";refs.save_plan.custom_minimum_size.y=40
	export_toggle=Button.new();mast.add_child(export_toggle);mast.move_child(export_toggle,3);words(export_toggle,"Экспорт 3D","3D export")
	export_toggle.toggle_mode=true;export_toggle.custom_minimum_size.y=40
	var export_body:=VBoxContainer.new();side.add_child(export_body);export_body.hide()
	heading(export_body,"МАСШТАБ 3D СХЕМЫ","3D BLOCKOUT SCALE")
	_move_control(refs.scale_row,export_body);_move_control(refs.scene,export_body)
	_retitle(refs.scene,"Сохранить сцену Godot…","Save Godot scene…")
	export_toggle.toggled.connect(func(active:bool):
		export_body.visible=active
		if active:refs.scroll.call_deferred("ensure_control_visible",refs.scene))
	var toolbar:HBoxContainer=refs.toolbar
	_move_control(parcel_button,toolbar);toolbar.move_child(parcel_button,1)
	_retitle(mask_button,"Оставить место","Reserve space");_retitle(parcel_button,"Варианты расширения","Plot extensions")
	_retitle(undo_button,"Отменить правку","Undo edit")
	var right:VBoxContainer=refs.right
	var map_legend:=_help(right,"Здания · улицы · штриховка: резерв · пунктир: вариант · H: нет варианта",
		"Buildings · streets · hatch: reserve · dashed: proposal · H: held")
	map_legend.add_theme_font_size_override("font_size",12)
	right.move_child(map_legend,map.get_index()+1)
	example_prompt=ConfirmationDialog.new();example_prompt.dialog_autowrap=true;add_child(example_prompt)
	example_prompt.confirmed.connect(func():_load_example((sample_idx+1)%4))
	apply_language()
	return true

func _go_home():
	# Do not hide open editors/file dialogs or implicitly cancel a draft.
	if not main_panel.visible or dialog.visible or rebuild_prompt.visible or (is_instance_valid(example_prompt) and example_prompt.visible):return
	home_requested.emit(ru)

func _remember_plan():
	previous_plan=plan.duplicate(true)
	previous_origin_kind=origin_kind;previous_example_pin=example_pin

func _file_cancelled():
	if simple_mode and action in ["plan","project","catalog","program"]:
		action="";notice("Не открыто. Предыдущий план сохранён." if ru else "Not opened. Previous layout unchanged.")

func _open_world_studio():
	main_panel.hide()
	world_studio.open_screen(ru)

func _close_world_studio():
	main_panel.show()


func _open_metric_audit():
	main_panel.hide()
	metric_audit.open_screen(ru)

func _close_metric_audit():
	main_panel.show()
	metric_button.grab_focus()


func words(node: Control, first: String, second: String):
	label_pairs.append([node,first,second])
	node.set("text",first if ru else second)

func heading(parent: Control, first: String, second: String):
	var l := Label.new()
	l.add_theme_font_size_override("font_size",12)
	l.add_theme_color_override("font_color",Color("#d4b57e"))
	parent.add_child(l)
	words(l,first,second)

func field(parent: Control,key:String,first:String,second:String,low:int,high:int,initial:int):
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	words(l,first,second)
	var n := SpinBox.new()
	n.min_value = low
	n.max_value = high
	n.step = 1
	n.value = initial
	n.rounded = true
	n.custom_minimum_size.x = 127
	row.add_child(n)
	editor_fields[key]=n

func button(parent: Control, first:String,second:String, callback:Callable) -> Button:
	var b:=Button.new()
	parent.add_child(b)
	words(b,first,second)
	b.pressed.connect(callback)
	return b

func n(key: String) -> int:
	return int(editor_fields[key].value)

func request_rebuild(next:bool):
	pending_next=next
	rebuild_prompt.title="Пересобрать план?" if ru else "Rebuild layout?"
	rebuild_prompt.dialog_text="Расположение улиц и зданий изменится. Резерв останется. Предыдущий план можно вернуть кнопкой «Отмена»." if ru else "Street and building positions will change. The reserve stays. Undo restores the previous plan."
	rebuild_prompt.ok_button_text="Пересобрать" if ru else "Rebuild"
	rebuild_prompt.cancel_button_text="Не менять" if ru else "Keep layout"
	rebuild_prompt.popup_centered(Vector2i(460,180))

func _confirm_rebuild():
	if pending_next: next_seed()
	else: regenerate()

func next_seed():
	editor_fields.seed.value = (n("seed")+1) % 1000000001
	regenerate()

func build_current(cat:Variant)->Dictionary:
	if plan.has("program"):
		return F.generate_program(cat,n("seed"),n("width"),n("height"),plan.program,plan.get("reserved",[]))
	return F.generate(cat,n("seed"),n("width"),n("height"),n("target"),plan.get("reserved",[]))

func _detach_program():
	if not plan.has("program"):return
	var result:=F.detach_program(plan)
	if not result.ok:
		notice(explain(result.error),true)
		return
	_remember_plan()
	use_plan(result.value)
	notice("ТЗ снято, план и здания сохранены. Теперь доступны свободные правки." if ru else "Brief detached; geometry retained. Free editing is now available.")

func regenerate():
	var result := build_current(catalog)
	if not result.ok:
		notice(("Пересборка отклонена. Проверь размер и резерв. " if ru else "Rebuild rejected. ")+explain(result.error),true)
		return
	_remember_plan()
	use_plan(result.value)
	notice("План пересобран с учётом резерва. Золотая метка — вход." if ru else "Rebuilt around reserved cells. Gold ticks mark doors.")

func use_plan(value: Dictionary, keep_selected: String=""):
	plan=value
	catalog=value.catalog
	var validated:=F.validate(value)
	layout_valid=validated.ok;validation_links=validated.get("program_links",[])
	detach_button.disabled=not value.has("program")
	editor_fields.target.editable=not value.has("program")
	for prop in ["seed","width","height","target"]: editor_fields[prop].value = int(plan[prop])
	map.set_plan(value)
	current_building={}
	if not keep_selected.is_empty():
		for b in value.buildings:
			if b.id==keep_selected:
				current_building=b
				map.select_building(b.id)
				break
	_refresh_parcels()
	refresh_summary()

func _parcel_key(event:InputEvent):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE and parcel_button.button_pressed:
		parcel_button.button_pressed=false
		parcel_button.accept_event()

func _toggle_parcels(_enabled:bool):
	_refresh_parcels()
	_pick(current_building)

func _refresh_parcels():
	parcel_error=""
	if not parcel_button.button_pressed:
		map.set_parcel_preview({})
		_parcel_text()
		return
	var checked:=PP.analyze(plan)
	if not checked.ok:
		parcel_error=str(checked.error);map.set_parcel_preview({})
	elif not map.set_parcel_preview(checked.value):
		parcel_error="Source changed."
	_parcel_text()

func _parcel_text():
	parcel_summary.visible=parcel_button.button_pressed
	if simple_mode:refs.parcel_bar.visible=parcel_button.button_pressed
	if not parcel_button.button_pressed:
		parcel_summary.text=""
		return
	if not parcel_error.is_empty():
		parcel_summary.text=("Эскиз отклонён (план не изменён): " if ru else "Preview refused (plan unchanged): ")+explain(parcel_error)
		return
	if map.parcel_preview.is_empty():return
	var m:Dictionary=map.parcel_preview.metrics
	if simple_mode:
		if m.proposal_count==0:
			parcel_summary.text="Нет вариантов: выбери здание. Только геометрия; без прав на землю; вода и высоты неизвестны." if ru else "No extensions: select a building. Geometry only; no land rights; water and heights unknown."
		else:
			parcel_summary.text=("Варианты %d/%d · +%d кл. · H: %d. Только геометрия; без прав на землю; вода и высоты неизвестны." if ru else "Proposals %d/%d · +%d cells · H: %d. Geometry only; no land rights; water and heights unknown.")%[m.proposal_count,m.reviewed_modules,m.proposed_extra_cells,m.hold_count]
		return
	parcel_summary.text=("Варианты %d/%d · +%d кл. · H (нет варианта): %d. Только геометрия; вода и высоты неизвестны. Без прав на землю." if ru else "Proposals %d/%d · +%d cells · H (held): %d. Geometry only; water and heights unknown. No land rights.")%[m.proposal_count,m.reviewed_modules,m.proposed_extra_cells,m.hold_count]

func _parcel_reason(code:String)->String:
	match code:
		PP.PROPOSAL:return "геометрический вариант" if ru else "geometry proposal"
		PP.NO_ROUTE:return "нет выхода по дорогам к границе" if ru else "no grid road route to boundary"
		PP.UNSUPPORTED:return "непрямоугольный модуль" if ru else "non-rectangular module"
		PP.NO_EXTENSION:return "нет свободного места" if ru else "no feasible extension"
		PP.COMPETING:return "место занято другим вариантом" if ru else "competing proposal"
	return code

func refresh_summary():
	if plan.is_empty(): return
	var count: int = plan.buildings.size()
	var cap := int(plan.target)
	headline.text = ("Участок %d · %d/%d зданий · резерв %d" if ru else "Site %d · %d/%d buildings · reserve %d") % [int(plan.seed),count,cap,plan.get("reserved",[]).size()]
	if simple_mode:
		var origin:String
		match origin_kind:
			"example":origin="Пример · учебные данные" if ru else "Example · sample data"
			"regional":origin="Региональный план" if ru else "Regional layout"
			_:origin="Локальный план" if ru else "Local layout"
		var quality:String=("План прошёл проектную проверку" if ru else "Plan passed layout checks") if layout_valid else ("План не прошёл проверку" if ru else "Layout did not pass checks")
		refs.subtitle.text=origin+" · "+quality
		headline.text=("%d из %d зданий · %d×%d клеток" if ru else "%d of %d buildings · %d×%d cells")%[count,cap,int(plan.width),int(plan.height)]
		count_reason.visible=plan.has("program");refs.clear_reserve.visible=not plan.get("reserved",[]).is_empty()
	if count < cap: headline.text += " · недобор" if ru else " · shortfall"
	if plan.has("program"):headline.text+=((" · %d связей" if ru else " · %d links") if simple_mode else (" · ТЗ: %d связей" if ru else " · brief: %d links"))%validation_links.size()
	var totals := {}
	for b in plan.buildings: totals[b.kit] = int(totals.get(b.kit,0))+1
	var rows := PackedStringArray()
	for k in catalog.kits: rows.append("%s  ·  %d" % [k.name,int(totals.get(k.id,0))])
	legend.text = "\n".join(rows)
	replacement.clear()
	for k in catalog.kits:
		replacement.add_item(k.name)
		replacement.set_item_metadata(replacement.item_count-1,k.id)
	_pick(current_building)
	undo_button.disabled=previous_plan.is_empty()

func _language():
	ru = not ru
	apply_language()
	notice("План не изменён." if ru else "Plan unchanged.")

func apply_language():
	for row in label_pairs: row[0].set("text",row[1] if ru else row[2])
	lang.text = "EN" if ru else "РУС"
	map.lang_ru = ru
	map.queue_redraw()
	_parcel_text()
	refresh_summary()

func _pick(info: Dictionary):
	current_building=info
	var can_edit: bool=not info.is_empty() and not map.brush
	replace_button.disabled=not can_edit
	rotate_button.disabled=not can_edit
	delete_button.disabled=not can_edit
	replacement.disabled=not can_edit
	if simple_mode and not can_edit:replacement.select(-1)
	if map.brush:
		inspector.text="Кисть: проведи по свободным клеткам. Повторный штрих снимает резерв." if ru else "Brush: paint free cells. Start on a reserved cell to erase."
		return
	if info.is_empty():
		inspector.text = ("Выбери здание на карте, чтобы увидеть вход, тип и доступные правки." if ru else "Select a building on the map to see its entrance, type and available edits.") if simple_mode else ("Нажми на здание: увидишь модуль, поворот и координаты входа." if ru else "Select a building to inspect its kit, rotation and entrance.")
		return
	var kit: Dictionary = map.kits[info.kit]
	for i in replacement.item_count:
		if replacement.get_item_metadata(i)==info.kit:
			replacement.select(i)
			break
	inspector.text = ("%s · %s · %d° · вход (%d, %d) · вариант %d" if ru else "%s · %s · %d° · door (%d, %d) · variant %d") % [info.id,kit.name,int(info.turns)*90,int(info.door[0]),int(info.door[1]),int(info.variant)+1]
	var details:=PackedStringArray()
	for e in validation_links:
		if e.consumer==info.id or e.supplier==info.id:
			details.append("%s %s→%s %d/%d"%[e.resource,e.supplier,e.consumer,int(e.steps),int(e.max_steps)])
	var links_text:=""
	if not details.is_empty():
		links_text="\n"+("Маршруты: " if ru else "Road links: ")+"  ·  ".join(details.slice(0,4))
		if details.size()>4:links_text+="  +%d"%(details.size()-4)
	if not simple_mode:inspector.text+=links_text
	if map.parcel_rows.has(info.id):
		var parcel:Dictionary=map.parcel_rows[info.id]
		var heading_text:String="Эскиз: " if ru else "Preview: "
		if simple_mode and parcel.status!=PP.PROPOSAL:heading_text="H · Нет варианта: " if ru else "H · Held: "
		inspector.text+=("  |  " if simple_mode else "\n")+heading_text+("H · " if not simple_mode and parcel.status!=PP.PROPOSAL else "")+_parcel_reason(parcel.status)+(" · +%d кл." if ru else " · +%d cells")%parcel.additional_cells_n
	if simple_mode:inspector.text+=links_text

func _load_example(index:int):
	var paths:=["res://examples/woodlot.plan.json","res://examples/wetland.plan.json","res://examples/market.free.plan.json","res://examples/market.plan.json"]
	var path:String=paths[index]
	var read:=F.read_json(path)
	if not read.ok:
		notice(explain(read.error),true)
		return
	var valid:=F.validate(read.value)
	if not valid.ok:
		notice(explain(valid.error),true)
		return
	_remember_plan()
	sample_idx=index;origin_kind="example";example_pin=PP.pin(read.value)
	use_plan(read.value)
	var names_ru:=["Лесной резерв","Влажная низина","Случайное размещение","Функциональный план: квоты и рыночные связи"]
	var names_en:=["Reserved woodlot","Reserved wetland","Random placement","Functional plan: quotas and market links"]
	notice(("Пример: " if ru else "Example: ")+(names_ru[index] if ru else names_en[index]))

func _next_example():
	if simple_mode and (origin_kind!="example" or PP.pin(plan)!=example_pin):
		example_prompt.title="Другой пример?" if ru else "Switch example?"
		example_prompt.dialog_text="Текущий план будет заменён учебным примером. Его можно вернуть отменой правки; файлы не меняются." if ru else "Replace the current layout with a sample? Undo restores it; no files are changed."
		example_prompt.get_ok_button().text="Заменить" if ru else "Replace"
		example_prompt.get_cancel_button().text="Отмена" if ru else "Cancel"
		example_prompt.popup_centered(Vector2i(560,220));return
	_load_example((sample_idx+1)%4)

func _brush(active:bool):
	map.set_brush(active)
	_pick({})
	notice("Резерв не может перекрыть здания и улицы." if ru else "A reserve cannot cover streets or buildings.")

func _paint(cell:Vector2i, reserve:bool):
	if map.reserved.has(cell)==reserve: return
	var result:=F.change_reserve(plan,[F.pair(cell)],reserve)
	if not result.ok:
		notice(explain(result.error)+(" План не изменён." if ru else " Plan unchanged."),true)
		return
	_remember_plan()
	use_plan(result.value)
	notice("Резерв обновлён. Застройка сохранена." if ru else "Mask edited; streets and buildings unchanged.")

func _clear_reserve():
	var result:=F.change_reserve(plan,plan.get("reserved",[]),false)
	if not result.ok:
		notice(explain(result.error),true)
		return
	_remember_plan()
	use_plan(result.value)
	notice("Резерв очищен. Застройка сохранена." if ru else "Reserve cleared; layout unchanged.")

func _edit(operation:String):
	if current_building.is_empty(): return
	var id: String=current_building.id
	var kit: String=str(replacement.get_selected_metadata()) if operation=="replace" else ""
	var result:=F.edit_building(plan,id,operation,kit)
	if not result.ok:
		if simple_mode:
			var detail:String=str(result.error)
			var why:String="Причина: " if ru else "Reason: "
			if detail.begins_with("Edit rejected: Program quota mismatch: "):
				why="Не выполнено обязательное число зданий данного типа. " if ru else "Required building count not met. "
			notice(why+detail,true);status.tooltip_text=detail
		else:notice(explain(result.error)+(" План не изменён." if ru else " Plan unchanged."),true)
		return
	_remember_plan()
	use_plan(result.value,id)
	notice("Правка проверена и сохранена в плане." if ru else "Edit validated and applied to plan.")

func _undo():
	if previous_plan.is_empty(): return
	var restore:=previous_plan
	previous_plan={};origin_kind=previous_origin_kind;example_pin=previous_example_pin
	use_plan(restore)
	notice("Последняя правка отменена." if ru else "Last edit undone.")

# Store the replay-verified report separately. Local map edits affect a copy.
func _load_project(spec:Variant):
	var result:=P.solve(spec)
	if not result.ok:
		notice((("Не открыто. Предыдущий план сохранён. " if ru else "Not opened. Previous layout unchanged. ") if simple_mode else "")+explain(result.error),true)
		return
	project_report=result.value
	project_picker.clear()
	for site in project_report.sites:
		if site.layout_status=="planned":
			project_picker.add_item(site.name)
			project_picker.set_item_metadata(project_picker.item_count-1,site.id)
	project_picker.visible=project_picker.item_count>0
	project_save.disabled=false
	if project_picker.item_count>0:
		project_picker.select(0)
		_select_project_site(0)
	else:
		notice("У проекта нет допустимых планов. Сохрани отчёт для проверки блокеров." if ru else "No valid local plans. Save report to inspect blockers.",true)

func _select_project_site(index:int):
	var id:String=str(project_picker.get_item_metadata(index))
	var extracted:=P.extract(project_report,id)
	if not extracted.ok:
		notice(explain(extracted.error),true)
		return
	_remember_plan();origin_kind="regional";example_pin=""
	use_plan(extracted.value)
	var unmet:=0
	for good in project_report.region.resource_order:
		unmet+=int(project_report.region.totals[good].unmet)
	for site in project_report.sites:
		if site.id!=id:continue
		var planned:=int(site.planned_building_total)
		var usage:=0
		var operational_planned:=0
		for row in site.derivation:
			if row.kind!="explicit_base_quota":
				usage+=int(row.operational_equivalents)
				operational_planned+=int(row.planned_buildings)
		var summary:String=("Проект: %s · план %d · рабочие эквиваленты %d/%d · неудовлетворённый спрос региона %d. Правки здесь не меняют исходный отчёт." if ru else "Project: %s · planned %d · operational equivalents %d/%d · regional unmet units %d. Edits affect a local copy.")%[site.name,planned,usage,operational_planned,unmet]
		if project_report.region.get("quantity_unit")=="g":summary+=" | "+("в граммах" if ru else "in grams")
		notice(summary)
		break

func _choose(mode: String):
	action=mode
	var saving: bool=mode=="save" or mode=="scene" or mode=="save_project"
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	dialog.filters=PackedStringArray(["*.tscn ; Godot scene"]) if mode=="scene" else PackedStringArray(["*.json ; JSON"])
	if mode=="save_project":
		dialog.title="Сохранить региональный проект" if ru else "Save regional project report"
		dialog.current_file="world-forge-project.json"
	elif mode=="scene":
		dialog.title="Экспорт 3D схемы" if ru else "Export 3D blockout"
		dialog.current_file="world-forge-%d.tscn"%int(plan.seed)
	else:
		dialog.title=("Сохранить план" if ru else "Save plan") if mode=="save" else ("Открыть JSON" if ru else "Open JSON")
		dialog.current_file=("world-forge-%d.json" % int(plan.seed)) if mode=="save" else ""
	dialog.popup_centered_ratio(0.75)

func _chosen(path:String):
	var result: Dictionary
	if action=="save_project":
		result=R.write_result(path,project_report)
		if result.ok:notice(("Отчёт сохранён: " if ru else "Project report saved: ")+path.get_file())
	elif action=="scene":
		result=S.write_scene(path,plan,scale_control.value)
		if result.ok: notice(("3D схема сохранена: " if ru else "3D blockout saved: ")+path.get_file())
	elif action=="save":
		result=F.write_plan(path,plan)
		if result.ok: notice("Сохранено: "+path.get_file() if ru else "Saved: "+path.get_file())
	else:
		result=F.read_json(path)
		if result.ok and action=="catalog":
			var checked:=F.checked_catalog(result.value)
			if checked.ok:
				var proposal:=build_current(result.value)
				if proposal.ok:
					_remember_plan()
					use_plan(proposal.value)
					notice("Каталог загружен, план пересобран." if ru else "Catalog loaded; layout rebuilt.")
					return
				result=proposal
			else:
				result=checked
		elif result.ok and action=="project":
			_load_project(result.value)
			return
		elif result.ok and action=="program":
			var proposal:=F.generate_program(catalog,n("seed"),n("width"),n("height"),result.value,plan.get("reserved",[]))
			if proposal.ok:
				_remember_plan()
				use_plan(proposal.value)
				notice("ТЗ выполнено: квоты, площадь и маршруты проверены." if ru else "Functional brief satisfied: quotas, area and routes verified.")
				return
			result=proposal
		elif result.ok and action=="plan":
			var checked:=F.validate(result.value)
			if checked.ok:
				_remember_plan();origin_kind="plan";example_pin=""
				use_plan(result.value)
				notice("План прочитан и проверен." if ru else "Plan loaded and validated.")
				return
			result=checked
	if not result.ok: notice((("Не открыто. Предыдущий план сохранён. " if ru else "Not opened. Previous layout unchanged. ") if simple_mode and action in ["plan","project","program","catalog"] else "")+explain(result.error),true)

func notice(s: String, problem:bool=false):
	# A rejected edit leaves the original plan, but still refresh the opt-in
	# overlay from that actual source rather than an attempted change.
	if problem and is_instance_valid(parcel_button) and parcel_button.button_pressed:
		_refresh_parcels();_pick(current_building)
	if simple_mode and problem and not s.begins_with("Не открыто") and not s.begins_with("Not opened"):
		s=("Действие отклонено. План сохранён. " if ru else "Action refused. Layout unchanged. ")+s
	status.text=s
	if simple_mode:status.tooltip_text=""
	status.modulate=Color("#ffa98d") if problem else Color("#b9c9b8")


const ERROR_RU := {
	"Source changed.":"Исходный план изменился.",
	"HOLD has geometry.":"Удержанный вариант содержит недопустимую геометрию.",
	"Parcel preview geometric invariant failed.":"Не пройдена проверка геометрии эскиза.",
	"Parcel envelope mismatch.":"Границы эскиза не совпадают.",
	"Parcel footprint mismatch.":"Эскиз не включает исходный модуль.",
	"Parcel envelope bounds mismatch.":"Эскиз вышел за допустимые границы.",
	"Program requires wf.program.v1, quotas and links.":"Нужно ТЗ формата wf.program.v1 с квотами и связями.",
	"Program requires an integer footprint-cell budget.":"Укажи допустимый бюджет клеток застройки.",
	"Program supports 1-16 roles and 0-12 links.":"Допустимо 1–16 ролей и 0–12 связей.",
	"Program supports up to 64 total buildings.":"ТЗ поддерживает до 64 зданий.",
	"Invalid or unknown program role.":"Недопустимая или неизвестная роль.",
	"Program footprint budget exceeded: ":"Превышен бюджет площади: ",
	"Invalid program link.":"Некорректная связь в ТЗ.",
	"Program capacity shortage: ":"Недостаточно мощности поставщиков: ",
	"Program supplier graph has a cycle; this planner needs a DAG.":"Связи поставщиков содержат цикл; нужна последовательная цепочка.",
	"Program quota mismatch: ":"Нарушена квота роли: ",
	"Program route unreachable within limit: ":"Нет маршрута в пределах лимита: ",
	"Program route/capacity matching failed: ":"Не найдено распределение по мощности и расстоянию: ",
	"Program exceeds unreserved site area.":"ТЗ не вмещается в свободную площадь.",
	"Grid scale must be 0.5-8 metres.":"Масштаб клетки должен быть от 0,5 до 8 м.",
	"Scene file must end in .tscn.":"Имя сцены должно завершаться на .tscn.",
	"Cannot pack blockout.":"Не удалось собрать 3D схему.",
	"Cannot save blockout: ":"Не удалось записать 3D схему. Код: ",
	"Expected wf.catalog.v1 with a kits array.":"Нужен каталог wf.catalog.v1 с массивом kits.",
	"Use 1-48 kits.":"Каталог должен содержать от 1 до 48 модулей.",
	"Kit must be an object.":"Описание модуля должно быть JSON-объектом.",
	"Kit id must be unique and use a short ASCII identifier.":"У модуля должен быть уникальный короткий латинский идентификатор.",
	"Invalid kit name: ":"Недопустимое имя модуля: ",
	"Use #RRGGBB: ":"Цвет должен быть в формате #RRGGBB: ",
	"Invalid variants or footprint: ":"Недопустимый набор вариантов или форма модуля: ",
	"Bad or duplicate footprint cell: ":"Недопустимая или повторная клетка модуля: ",
	"Footprint not connected: ":"Клетки модуля не образуют связную форму: ",
	"Invalid street door: ":"Недопустимый вход на улицу: ",
	"Door is not on the outside: ":"Вход должен быть на наружной границе: ",
	"Cannot open file.":"Не удалось открыть файл.",
	"File exceeds 2 MiB.":"Файл больше 2 МиБ.",
	"JSON line ":"Строка JSON ",
	"Cannot write file.":"Не удалось создать файл.",
	"Write failed.":"Запись файла не удалась.",
	"Invalid reserve mask size.":"Недопустимый размер маски резерва.",
	"Invalid or duplicate reserved cell.":"Клетка резерва вне участка или повторяется.",
	"Unknown building.":"Здание не найдено.",
	"Unknown replacement kit.":"Модуль замены не найден.",
	"Unknown building edit.":"Неизвестная правка здания.",
	"Bounds: seed 0-1e9, width 16-64, height 12-48, buildings 1-128.":"Допустимо: ключ 0–1 млрд, ширина 16–64, высота 12–48, здания 1–128.",
	"The reserve leaves no viable intended street.":"Резерв не оставляет места для намеченных улиц.",
	"Expected a versioned plan.":"Нужен JSON-план с номером версии.",
	"Unsupported plan version.":"Версия плана не поддерживается.",
	"Reserve mask requires plan v2.":"Для резерва нужен формат плана v2.",
	"Invalid width":"Недопустимая ширина.",
	"Invalid height":"Недопустимая высота.",
	"Invalid target":"Недопустимое целевое число зданий.",
	"Invalid seed":"Недопустимый ключ.",
	"Invalid road count.":"Недопустимое число дорожных клеток.",
	"Invalid, reserved or duplicate road.":"Улица перекрывает резерв, выходит за границы или повторяется.",
	"Street network disconnected.":"Улицы не образуют единую связную сеть.",
	"Invalid building count.":"Недопустимое число зданий.",
	"Invalid or duplicate building id.":"Недопустимый или повторный идентификатор здания.",
	"Invalid kit, door or orientation: ":"Недопустимый модуль, вход или поворот: ",
	"Door misses street: ":"Вход не выходит на улицу: ",
	"Invalid stable variant: ":"Недопустимый вариант модуля: ",
	"Footprint conflict: ":"Пересечение здания с границей/дорогой/резервом/зданием: "
}

func explain(message:String)->String:
	if not ru: return message
	for prefix in ["Cannot change reserve: ","Edit rejected: "]:
		if message.begins_with(prefix):
			return ("Резерв: " if prefix.begins_with("Cannot") else "Правка: ")+explain(message.substr(prefix.length()))
	for key in ERROR_RU:
		if message==key or (key.ends_with(" ") and message.begins_with(key)):
			return ERROR_RU[key]+message.substr(key.length())
	return "Ошибка проверки: "+message
