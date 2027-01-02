extends PanelContainer
## One authoring workspace for a local preset. Does not mutate settlement workbench.
signal close_requested
const F=preload("res://core/forge.gd")
const W=preload("res://core/studio.gd")
const E=preload("res://ui/requirements.gd")
const EB=preload("res://ui/balance.gd")
const AW=preload("res://ui/declaration.gd")
const SE=preload("res://ui/scenario_editor.gd")
const PE=preload("res://ui/profile_editor.gd")
const G=preload("res://core/profile.gd")
const R=preload("res://core/region.gd")
const D=preload("res://core/adoption.gd")
const T=preload("res://core/terrain.gd")
const H=preload("res://core/hydrology.gd")
const Guide=preload("res://ui/world_guide.gd")
const Handoff=preload("res://ui/design_handoff.gd")
const THEME=preload("res://ui/studio_theme.gd")
const AtlasMetrics=preload("res://ui/atlas_view_metrics.gd")
const AtlasLegend=preload("res://ui/atlas_legend.gd")
const MapPreview=preload("res://ui/map_preview.gd")
const CONTINENT:="res://examples/world.continent.json"
const ISLANDS:="res://examples/world.islands.json"
const ORGANIC_CONTINENT:="res://examples/world.organic.continent.json"
const ORGANIC_ISLANDS:="res://examples/world.organic.islands.json"
const ORGANIC_ALTERNATE:="res://examples/world.organic.alternate.json"
const DEMO_OPEN:="res://examples/adoption.islands.json"
const DEMO_CLOSED:="res://examples/adoption.islands.closed.json"
var ru:=true
var guided_mode:=false
var guide:Guide
var guide_refs:Dictionary={}
var guide_requirements_pin:=""
var source:Dictionary={}
var result:Dictionary={}
var dirty:=true
var filling:=false
var fields:Dictionary={}
var words:Array=[]
var action:=""
var preview:MapPreview
var map_toolbar:PanelContainer
var map_controls:BoxContainer
var map_fit_button:Button
var map_minus_button:Button
var map_plus_button:Button
var map_zoom_label:Label
var map_source_pin:=""
var marker_overlay:Control
var active_window:Window
var saved_aspect:Window.ContentScaleAspect=Window.CONTENT_SCALE_ASPECT_KEEP
var aspect_saved:=false
var banner:Label
var status:Label
var notice:Label
var spec_info:Label
var details:RichTextLabel
var stage_picker:OptionButton
var style_picker:OptionButton
var save_map_button:Button
var hydro_button:Button
var hydro_result:Dictionary={}
var hydro_error:=""
var map_stage:=""
var map_style:=false
var map_style_index:=-1
var map_pin:=""
var atlas_preferred:=false
var atlas_legend:AtlasLegend
var form_picker:OptionButton
var algorithm_picker:OptionButton
var organic_menu:MenuButton
var organic_fields:VBoxContainer
var drainage_picker:OptionButton
var generate_button:Button
var save_button:Button
var export_button:Button
var validate_button:Button
var continent_button:Button
var islands_button:Button
var open_button:Button
var back_button:Button
var language_button:Button
var advanced_button:Button
var requirements_button:Button
var requirements_editor:E
var balance_editor:EB
var declaration_editor:AW
var scenario_editor:SE
var profile_editor:PE
var dialog:FileDialog
var advanced_dialog:ConfirmationDialog
var advanced_text:TextEdit
var author_menu:MenuButton
var privacy:ConfirmationDialog
var privacy_review_body:RichTextLabel
var privacy_review_theme:Theme
var start_guide:AcceptDialog
var resume_dialog:ConfirmationDialog
var resume_pending:Dictionary={}
var resume_state_pin:=""
var handoff_in_progress:=false
var handoff_epoch:=0
var author_doc:Dictionary={}
var author_result:Dictionary={}
var author_error:=""
var author_label:=""
var author_demo:=false
var confirmed_author_sha:=""
var privacy_kind:=""
var privacy_pin:=""

func say(a:String,b:String)->String:return a if ru else b

func translate(control:Control,a:String,b:String):
	words.append([control,a,b])
	control.text=say(a,b)

func button(parent:Control,a:String,b:String,callback:Callable)->Button:
	var item:=Button.new();parent.add_child(item);translate(item,a,b);item.pressed.connect(callback)
	return item

func title(parent:Control,a:String,b:String,size:int=16)->Label:
	var item:=Label.new();parent.add_child(item);translate(item,a,b)
	item.add_theme_font_size_override("font_size",size)
	item.add_theme_color_override("font_color",Color("#ecd198"))
	return item

func field(parent:Control,key:String,a:String,b:String,lo:int,hi:int):
	var row:=HBoxContainer.new();parent.add_child(row)
	var label:=Label.new();row.add_child(label);translate(label,a,b)
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var box:=SpinBox.new();row.add_child(box);box.min_value=lo;box.max_value=hi;box.step=1;box.custom_minimum_size.x=112
	box.value_changed.connect(_mark_dirty);fields[key]=box

func picker(parent:Control,a:String,b:String)->OptionButton:
	var row:=HBoxContainer.new();parent.add_child(row)
	var label:=Label.new();row.add_child(label);translate(label,a,b);label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var pick:=OptionButton.new();row.add_child(pick);pick.fit_to_longest_item=false;pick.custom_minimum_size.x=122;pick.item_selected.connect(_mark_dirty)
	return pick

func _ready():
	mouse_filter=Control.MOUSE_FILTER_STOP
	var panel:=StyleBoxFlat.new();panel.bg_color=Color("#1c2d2b");add_theme_stylebox_override("panel",panel)
	var margins:=MarginContainer.new();add_child(margins)
	for side in ["left","right","top","bottom"]:margins.add_theme_constant_override("margin_"+side,14)
	var layout:=VBoxContainer.new();margins.add_child(layout);layout.add_theme_constant_override("separation",8);guide_refs.layout=layout
	var head:=HBoxContainer.new();layout.add_child(head)
	var heading:=title(head,"СТУДИЯ МИРА","WORLD STUDIO",27);heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	language_button=button(head,"EN","RU",_switch_language);back_button=button(head,"Назад","Back",_close)
	var toolbar:=HBoxContainer.new();layout.add_child(toolbar);guide_refs.toolbar=toolbar
	continent_button=button(toolbar,"Континент","Continent",load_preset.bind(CONTINENT))
	islands_button=button(toolbar,"Архипелаг","Islands",load_preset.bind(ISLANDS))
	organic_menu=MenuButton.new();toolbar.add_child(organic_menu);translate(organic_menu,"Органика","Organic")
	organic_menu.get_popup().id_pressed.connect(_organic_selected)
	for i in 3:organic_menu.get_popup().add_item("",i)
	open_button=button(toolbar,"Открыть пресет","Open preset",_choose.bind("load"))
	save_button=button(toolbar,"Сохранить пресет","Save preset",_choose.bind("preset"))
	author_menu=MenuButton.new();toolbar.add_child(author_menu);translate(author_menu,"Проект","Design")
	author_menu.get_popup().id_pressed.connect(_author_selected)
	for i in 14:author_menu.get_popup().add_item("",i)
	var spacer:=Control.new();toolbar.add_child(spacer);spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	export_button=button(toolbar,"Экспорт мира","World export",_choose.bind("export"))
	validate_button=button(toolbar,"Проверить","Validate folder",_request_visible_validation)
	var split:=HBoxContainer.new();layout.add_child(split);split.size_flags_vertical=Control.SIZE_EXPAND_FILL;split.add_theme_constant_override("separation",14)
	var left:=VBoxContainer.new();split.add_child(left);left.custom_minimum_size.x=280;guide_refs.left=left
	guide_refs.left_heading=title(left,"ПАРАМЕТРЫ","PARAMETERS")
	var sc:=ScrollContainer.new();left.add_child(sc);sc.size_flags_vertical=Control.SIZE_EXPAND_FILL;sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;guide_refs.scroll=sc
	var settings:=VBoxContainer.new();sc.add_child(settings);settings.size_flags_horizontal=Control.SIZE_EXPAND_FILL;settings.add_theme_constant_override("separation",4)
	algorithm_picker=picker(settings,"Алгоритм","Algorithm");algorithm_picker.add_item("Classic v1");algorithm_picker.add_item("Organic v2");algorithm_picker.item_selected.connect(_algorithm_changed)
	field(settings,"seed","Seed","Seed",0,1000000000)
	form_picker=picker(settings,"Форма суши","Landform");form_picker.add_item("Continent");form_picker.add_item("Archipelago");form_picker.item_selected.connect(_form_changed)
	field(settings,"width","Ширина","Width",32,128);field(settings,"height","Высота","Height",32,128)
	field(settings,"cell_m","Шаг, м","Grid, m",1,1000)
	field(settings,"island_centers","Центры островов","Island centers",1,6)
	field(settings,"relief_m","Рельеф, м","Relief, m",100,2400)
	field(settings,"sea_level_m","Уровень моря, м","Sea level, m",-2000,2000)
	organic_fields=VBoxContainer.new();settings.add_child(organic_fields);organic_fields.add_theme_constant_override("separation",4)
	field(organic_fields,"coast_warp_permille","Изгибы берега, ‰","Coast warp, ‰",0,1000)
	field(organic_fields,"coast_detail_permille","Детали берега, ‰","Coast detail, ‰",0,1000)
	field(organic_fields,"ridge_strength_permille","Горные хребты, ‰","Ridge strength, ‰",0,1000)
	field(organic_fields,"island_size_spread_permille","Разброс островов, ‰","Island size spread, ‰",0,1000)
	field(settings,"land_bias_permille","Смещение суши, ‰","Land bias, ‰",-400,400)
	field(settings,"warmth_permille","Тепло, ‰","Warmth, ‰",0,1000)
	field(settings,"wetness_permille","Влага, ‰","Wetness, ‰",0,1000)
	field(settings,"river_min_catchment","Порог стока","Drainage limit",2,1024)
	field(settings,"display_min_catchment","Порог на карте","Display threshold",0,1024)
	field(settings,"max_grade_permille","Уклон дорог, ‰","Road grade, ‰",0,2000)
	drainage_picker=picker(settings,"Сток и дороги","Drainage policy");drainage_picker.add_item("Review");drainage_picker.add_item("Block")
	spec_info=Label.new();settings.add_child(spec_info);spec_info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	requirements_button=button(left,"Роли, фиксации, маршруты","Site & route requirements",_requirements)
	advanced_button=button(left,"Все параметры JSON","All parameters JSON",_advanced)
	generate_button=button(left,"Создать мир","Generate world",regenerate)
	generate_button.add_theme_font_size_override("font_size",17);generate_button.custom_minimum_size.y=38
	var right:=VBoxContainer.new();split.add_child(right);right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var top:=HBoxContainer.new();right.add_child(top)
	banner=Label.new();top.add_child(banner);banner.size_flags_horizontal=Control.SIZE_EXPAND_FILL;banner.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;banner.add_theme_font_size_override("font_size",17)
	stage_picker=OptionButton.new();top.add_child(stage_picker);stage_picker.fit_to_longest_item=false;stage_picker.custom_minimum_size.x=150
	stage_picker.add_item("Terrain");stage_picker.add_item("Sites");stage_picker.add_item("Corridors");stage_picker.add_item("Design");stage_picker.add_item("Hydrology");stage_picker.item_selected.connect(_stage_changed)
	style_picker=OptionButton.new();top.add_child(style_picker);style_picker.fit_to_longest_item=false;style_picker.custom_minimum_size.x=152
	style_picker.add_item("Grid");style_picker.add_item("Cartographic");style_picker.add_item("Readable atlas");style_picker.item_selected.connect(_style_changed)
	save_map_button=button(top,"SVG карты","Map SVG",_choose.bind("map"))
	save_map_button.tooltip_text="Local, new SVG; no physical approval."
	hydro_button=button(top,"Сток JSON","Hydro JSON",_choose.bind("hydro_report"));hydro_button.hide()
	preview=MapPreview.new();right.add_child(preview);preview.size_flags_vertical=Control.SIZE_EXPAND_FILL;preview.custom_minimum_size=Vector2(320,180)
	marker_overlay=Control.new();preview.add_child(marker_overlay)
	marker_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marker_overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
	marker_overlay.draw.connect(_draw_markers)
	# A compact viewport-local toolbar; never consumes an additional layout row.
	map_toolbar=PanelContainer.new();preview.add_child(map_toolbar)
	map_toolbar.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	# Vertical controls fit the narrower side gutter of both previous styles.
	map_toolbar.offset_left=-90;map_toolbar.offset_right=-4;map_toolbar.offset_top=4;map_toolbar.offset_bottom=90
	map_toolbar.grow_horizontal=Control.GROW_DIRECTION_BEGIN
	var toolbar_panel:=StyleBoxFlat.new();toolbar_panel.bg_color=Color("#1c2d2b");toolbar_panel.border_color=Color("#6b8176")
	toolbar_panel.set_border_width_all(1);toolbar_panel.set_corner_radius_all(4)
	for margin in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:toolbar_panel.set_content_margin(margin,3)
	map_toolbar.add_theme_stylebox_override("panel",toolbar_panel)
	map_toolbar.mouse_filter=Control.MOUSE_FILTER_STOP;map_toolbar.mouse_force_pass_scroll_events=false
	map_controls=BoxContainer.new();map_controls.vertical=true;map_toolbar.add_child(map_controls)
	map_controls.add_theme_constant_override("separation",2)
	map_controls.mouse_filter=Control.MOUSE_FILTER_STOP;map_controls.mouse_force_pass_scroll_events=false
	map_fit_button=button(map_controls,"Вписать","Fit",_map_fit);map_fit_button.custom_minimum_size.x=62
	var zoom_row:=HBoxContainer.new();map_controls.add_child(zoom_row);zoom_row.add_theme_constant_override("separation",2)
	zoom_row.mouse_filter=Control.MOUSE_FILTER_STOP;zoom_row.mouse_force_pass_scroll_events=false
	map_minus_button=button(zoom_row,"−","−",_map_zoom.bind(-1));map_minus_button.custom_minimum_size.x=30
	map_plus_button=button(zoom_row,"+","+",_map_zoom.bind(1));map_plus_button.custom_minimum_size.x=30
	map_minus_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;map_plus_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	map_zoom_label=Label.new();map_controls.add_child(map_zoom_label);map_zoom_label.custom_minimum_size.x=40;map_zoom_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	map_zoom_label.add_theme_font_size_override("font_size",13);map_zoom_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for action_button:Button in [map_fit_button,map_minus_button,map_plus_button]:
		action_button.mouse_force_pass_scroll_events=false;action_button.add_theme_font_size_override("font_size",13)
		for item in ["normal","hover","pressed","disabled","focus"]:
			var compact_style:StyleBox=action_button.get_theme_stylebox(item).duplicate()
			compact_style.set_content_margin(SIDE_TOP,5);compact_style.set_content_margin(SIDE_BOTTOM,5)
			action_button.add_theme_stylebox_override(item,compact_style)
	map_toolbar.item_rect_changed.connect(marker_overlay.queue_redraw)
	map_toolbar.hide()
	preview.view_changed.connect(_refresh_markers)
	atlas_legend=AtlasLegend.new();right.add_child(atlas_legend);atlas_legend.hide()
	details=RichTextLabel.new();right.add_child(details);details.custom_minimum_size.y=106;details.bbcode_enabled=false;details.scroll_active=true;details.selection_enabled=true
	details.add_theme_font_size_override("normal_font_size",13)
	status=Label.new();layout.add_child(status);status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	notice=Label.new();layout.add_child(notice);notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;notice.add_theme_font_size_override("font_size",12);notice.add_theme_color_override("font_color",Color("#e4c793"))
	dialog=FileDialog.new();add_child(dialog);dialog.access=FileDialog.ACCESS_FILESYSTEM;dialog.use_native_dialog=false
	dialog.current_dir=ProjectSettings.globalize_path("res://");dialog.file_selected.connect(_file_selected);dialog.dir_selected.connect(_file_selected);dialog.canceled.connect(_cancel)
	advanced_dialog=ConfirmationDialog.new();add_child(advanced_dialog);advanced_dialog.title="Preset JSON";advanced_dialog.confirmed.connect(_apply_advanced)
	advanced_text=TextEdit.new();advanced_dialog.add_child(advanced_text);advanced_text.custom_minimum_size=Vector2(720,460);advanced_text.wrap_mode=TextEdit.LINE_WRAPPING_NONE
	requirements_editor=E.new();add_child(requirements_editor)
	balance_editor=EB.new();add_child(balance_editor)
	declaration_editor=AW.new();add_child(declaration_editor)
	scenario_editor=SE.new();add_child(scenario_editor);scenario_editor.continue_requested.connect(_continue_scenario)
	profile_editor=PE.new();add_child(profile_editor)
	privacy=ConfirmationDialog.new();add_child(privacy);privacy.dialog_autowrap=true;privacy.confirmed.connect(_confirm_author_export);privacy.canceled.connect(_cancel)
	start_guide=AcceptDialog.new();add_child(start_guide);start_guide.dialog_autowrap=true;start_guide.wrap_controls=false
	resume_dialog=ConfirmationDialog.new();add_child(resume_dialog);resume_dialog.dialog_autowrap=true
	resume_dialog.confirmed.connect(_confirm_resume);resume_dialog.canceled.connect(_cancel_resume_request)
	organic_fields.hide();_language();_exports()


func set_guided_mode():
	if guided_mode:return
	guided_mode=true;guide=Guide.new();guide.build(self,guide_refs);_language();_exports()

func open_screen(language_ru:bool):
	ru=language_ru;_language()
	if not aspect_saved:
		active_window=get_window()
		saved_aspect=active_window.content_scale_aspect;aspect_saved=true
		active_window.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
	show()
	if source.is_empty():
		if guided_mode:guide.refresh()
		else:load_preset(CONTINENT)
	else:_render()
	if guided_mode:
		if guide.input_active:guide.generate.grab_focus()
		else:guide.steps[clampi(stage_picker.selected,0,3)].grab_focus()
	else:generate_button.grab_focus()

func _close():
	if guided_mode:guide.cancel_pending();guide.confirm.hide()
	handoff_epoch+=1;handoff_in_progress=false
	if is_instance_valid(requirements_editor) and requirements_editor.visible:requirements_editor.hide();requirements_editor._cancel()
	if is_instance_valid(balance_editor) and balance_editor.visible:balance_editor.hide();balance_editor._cancel()
	if is_instance_valid(declaration_editor) and declaration_editor.visible:declaration_editor.hide();declaration_editor._cancel()
	if is_instance_valid(scenario_editor) and scenario_editor.visible:scenario_editor.hide();scenario_editor._cancel()
	if is_instance_valid(profile_editor) and profile_editor.visible:profile_editor.hide();profile_editor._cancel()
	_cancel_resume();resume_dialog.hide()
	action="";confirmed_author_sha="";map_pin="";privacy_kind="";privacy_pin="";hide();_restore_aspect();close_requested.emit()

func _restore_aspect():
	if aspect_saved and is_instance_valid(active_window):active_window.content_scale_aspect=saved_aspect
	aspect_saved=false

func _exit_tree():
	_restore_aspect()

func _switch_language():
	ru=not ru;_language();_render()

func _language():
	for row in words:row[0].text=say(row[1],row[2])
	algorithm_picker.set_item_text(0,say("Классика v1","Classic v1"));algorithm_picker.set_item_text(1,say("Органика v2","Organic v2"))
	var presets:=organic_menu.get_popup()
	for i in 3:presets.set_item_text(i,say(["Органический континент","Органический архипелаг","Другой seed"][i],["Organic continent","Organic archipelago","Alternate seed"][i]))
	form_picker.set_item_text(0,say("Континент","Continent"));form_picker.set_item_text(1,say("Архипелаг","Archipelago"))
	drainage_picker.set_item_text(0,say("Проверка","Review"));drainage_picker.set_item_text(1,say("Запрет","Block"))
	style_picker.set_item_text(0,say("Сетка","Grid"));style_picker.set_item_text(1,say("Картография","Cartographic"));style_picker.set_item_text(2,say("Читаемый атлас","Readable atlas"))
	map_fit_button.tooltip_text=say("Вписать всю карту (Home).","Fit the whole map (Home).")
	map_minus_button.tooltip_text=say("Отдалить (−).","Zoom out (−).")
	map_plus_button.tooltip_text=say("Приблизить (+). Колесо над картой; перетяни карту для перемещения.","Zoom in (+). Wheel over map; drag to pan.")
	preview.tooltip_text=say("Колесо над картой: масштаб. Перетяни увеличенную карту. Home — вписать.","Wheel over map to zoom; drag enlarged map to pan. Home fits.")
	for i in 5:stage_picker.set_item_text(i,say(["Рельеф","Площадки","Дороги","Проект","Гидрология"][i],["Terrain","Sites","Corridors","Design","Hydrology"][i]))
	var menu:=author_menu.get_popup()
	for i in 13:menu.set_item_text(i,say(["Сохранить пустой шаблон","Открыть декларацию","Пример: острова, включено","Пример: острова, отключено","Экспорт проектной папки","Проверить проектную папку","Снять декларацию","Редактор баланса региона","Сохранить декларацию локально","Мастер новой декларации","Редактор экономического сценария","Редактор профиля и каталога","Как начать: от профиля к проекту"][i],["Save empty approval template","Open author declaration","Demo: islands, enabled","Demo: islands, disabled","Export design folder","Validate design folder","Clear declaration","Regional balance editor","Save declaration locally","New declaration wizard","Economic scenario editor","Profile & catalog editor","Quick start: profile to design"][i]))
	menu.set_item_text(13,say("Открыть сохранённую папку проекта","Open saved design folder"))
	resume_dialog.title=say("Проверенный проект","Verified saved design")
	resume_dialog.get_ok_button().text=say("Открыть проект","Open design")
	resume_dialog.get_cancel_button().text=say("Отмена","Cancel")
	privacy.title=say("Локальный проектный экспорт","Local design export")
	privacy.get_ok_button().text=say("Экспорт локально","Export locally")
	privacy.get_cancel_button().text=say("Отмена","Cancel")
	export_button.tooltip_text=say("Экспорт рельефа и кандидатов, не принятого проекта.","Exports terrain and candidate geometry, not an accepted design.")
	notice.text=say("Кандидаты, не утверждённые поселения и дороги. Экспорт локальный; пресет и координаты могут быть конфиденциальными.",
		"Candidates only, not approved roads or settlements. Local export retains preset data and coordinates; they may be sensitive.")
	advanced_dialog.title=say("Все параметры пресета JSON","All preset parameters JSON")
	advanced_dialog.get_ok_button().text=say("Применить","Apply")
	if guided_mode:guide.language()

func _exports():
	var disabled:bool=dirty or result.is_empty()
	requirements_button.disabled=source.is_empty()
	save_button.disabled=disabled;export_button.disabled=disabled;validate_button.disabled=disabled
	save_map_button.disabled=disabled or atlas_readable() or stage_key()=="design" or (stage_key()=="hydrology" and (hydro_result.is_empty() or preview.texture==null))
	_atlas_ui()
	hydro_button.visible=stage_key()=="hydrology";hydro_button.disabled=disabled or hydro_result.is_empty();_author_controls()
	if guided_mode:
		if preview.texture==null:save_map_button.disabled=true
		guide.refresh()

func _organic_selected(index:int):
	if index>=0 and index<3:load_preset([ORGANIC_CONTINENT,ORGANIC_ISLANDS,ORGANIC_ALTERNATE][index])

func _algorithm_changed(index:int):
	organic_fields.visible=index==1

func _form_changed(index:int):
	if filling:return
	var centers:SpinBox=fields["island_centers"]
	centers.value=1 if index==0 else maxi(2,int(centers.value))

func _mark_dirty(_value:Variant=null):
	if filling:return
	if guided_mode and author_ready():
		populate(source);status.text=say("Изменяй принятый мир через явный ввод параметров или требования.","Edit accepted geography through explicit input or requirements.");return
	dirty=true;result={};hydro_result={};hydro_error="";preview.texture=null;details.text="";_drop_author();_refresh_markers()
	banner.text=say("Параметры изменены","Parameters changed")
	status.text=say("Создай мир заново. Старый результат не экспортируется.","Regenerate. Old results cannot be exported.")
	_exports()

func populate(spec:Dictionary):
	filling=true
	for key in fields:
		var box:SpinBox=fields[key]
		if key=="display_min_catchment":box.value=int(spec.siting[key])
		elif key=="max_grade_permille":box.value=int(spec.corridors[key])
		elif key in T.ORGANIC_KEYS:box.value=int(spec.terrain.get(key,T.ORGANIC_DEFAULTS[T.ORGANIC_KEYS.find(key)]))
		else:box.value=int(spec.terrain[key])
	algorithm_picker.select(1 if spec.terrain.schema=="wf.terrain_params.v2" else 0)
	_algorithm_changed(algorithm_picker.selected)
	form_picker.select(0 if spec.terrain.landform=="CONTINENT" else 1)
	drainage_picker.select(0 if spec.corridors.drainage_mode=="REVIEW" else 1)
	filling=false

func current_spec()->Dictionary:
	if source.is_empty():return {}
	var doc:Dictionary=source.duplicate(true)
	for key in fields:
		var box:SpinBox=fields[key]
		if key=="display_min_catchment":doc.siting[key]=int(box.value)
		elif key=="max_grade_permille":doc.corridors[key]=int(box.value)
		elif key in T.ORGANIC_KEYS:
			if algorithm_picker.selected==1:doc.terrain[key]=int(box.value)
			else:doc.terrain.erase(key)
		else:doc.terrain[key]=int(box.value)
	doc.terrain.schema="wf.terrain_params.v2" if algorithm_picker.selected==1 else "wf.terrain_params.v1"
	doc.terrain.landform="CONTINENT" if form_picker.selected==0 else "ARCHIPELAGO"
	doc.corridors.drainage_mode="REVIEW" if drainage_picker.selected==0 else "BLOCK"
	return doc

func _fail(message:String):
	dirty=true;result={};hydro_result={};hydro_error="";preview.texture=null;details.text="";_drop_author();_refresh_markers()
	banner.text=say("ОШИБКА / HOLD","ERROR / HOLD")
	status.text=say("Не создано. Исправь параметры и повтори: ","Not generated. Correct the source and retry: ")+message
	_exports()

func apply_source(spec:Variant)->bool:
	if guided_mode:return guide.request_candidate(spec,0)
	var built:=W.generate(spec)
	if not built.ok:_fail(str(built.error));return false
	return _accept_built(built)

func _accept_built(built:Dictionary,verified_raster:Image=null,verified_svg_sha:String="")->bool:
	_drop_author();hydro_result={};hydro_error="";source=built.preset;result=built;dirty=false;populate(source);_render(verified_raster,verified_svg_sha);_exports()
	return not dirty

func load_preset(path:String)->bool:
	var read:=F.read_json(path)
	if not read.ok:
		if guided_mode:guide.refuse(str(read.error))
		else:_fail(str(read.error))
		return false
	return apply_source(read.value)

func regenerate():
	apply_source(current_spec())

func _requirements(confirmed:bool=false):
	if source.is_empty():return
	if guided_mode:
		if author_ready() and not confirmed:guide.ask_requirements();return
		guide_requirements_pin=_author_pin()
	var doc:Dictionary=current_spec()
	var rows:Array=[] if dirty or result.is_empty() else result.siting.sites
	requirements_editor.open_draft(doc,rows,ru,_commit_requirements)

func _commit_requirements(built:Dictionary,pin:String)->bool:
	if guided_mode and _author_pin()!=guide_requirements_pin:return false
	if source.is_empty() or T.json_text(current_spec())!=pin or not built.get("ok",false):return false
	if not dirty and T.json_text(built.preset)==T.json_text(source):return true
	var stage:String="corridors" if stage_key()=="design" else ("terrain" if stage_key()=="hydrology" else stage_key())
	var probe:=Image.new()
	var use_style:int=2 if atlas_readable() or (guided_mode and atlas_preferred) else (1 if cartographic() else 0)
	var body:String=W.svg(built,stage,use_style==1,use_style==2)
	if body.is_empty() or probe.load_svg_from_string(body,1.0)!=OK:
		use_style=0;body=W.svg(built,stage,false)
		if body.is_empty() or probe.load_svg_from_string(body,1.0)!=OK:return false
	if guided_mode:
		guide.resumed();stage_picker.select(2 if stage=="corridors" else (1 if stage=="sites" else 0));style_picker.select(use_style)
		return _accept_built(built,probe,body.sha256_text())
	return _accept_built(built)

func _advanced():
	if source.is_empty():return
	advanced_text.text=T.json_text(current_spec())
	advanced_dialog.popup_centered(Vector2i(780,540))

func _apply_advanced():
	var parser:=JSON.new()
	if parser.parse(advanced_text.text)!=OK:
		var issue:String=say("Неверный JSON: ","Invalid JSON: ")+parser.get_error_message()
		if guided_mode:guide.refuse(issue)
		else:_fail(issue)
		return
	apply_source(parser.data)

func _stage_changed(_unused:int):
	map_pin=""
	_sync_atlas_style(true);_render();_exports()

func _style_changed(index:int):
	map_pin="";atlas_preferred=index==2
	_sync_atlas_style(false);_render();_exports()

func cartographic()->bool:return style_picker.selected==1
func atlas_supported()->bool:return stage_key() in ["terrain","sites","corridors"]
func atlas_readable()->bool:return style_picker.selected==2 and atlas_supported()

func _sync_atlas_style(restore:bool=false):
	var supported:bool=atlas_supported()
	style_picker.set_item_disabled(2,not supported)
	if not supported and style_picker.selected==2:
		atlas_preferred=true;style_picker.select(1)
	elif supported and restore and atlas_preferred:style_picker.select(2)

func _atlas_ui():
	_map_view_controls()
	if not is_instance_valid(atlas_legend) or not is_instance_valid(details):return
	var active:bool=atlas_readable() and not dirty and not result.is_empty() and preview.texture!=null
	atlas_legend.visible=active;_detail_budget()
	style_picker.custom_minimum_size.x=176.0 if atlas_readable() else 152.0
	save_map_button.tooltip_text=say("Атлас только для просмотра; SVG доступен в сетке или картографии.","Atlas preview only; use Grid or Cartographic for SVG.") if atlas_readable() else say("Новый локальный SVG; не подтверждение физических прав.","Local SVG; no physical approval.")
	if not active:atlas_legend.clear_view();return
	var metric:Dictionary=AtlasMetrics.metric_frame(result.terrain,dirty)
	if not metric.ok:atlas_legend.set_view(metric,stage_key(),result.terrain,ru,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO);return
	atlas_legend.set_view(metric,stage_key(),result.terrain,ru,sample_center([0,0]),sample_center([metric.width-1,0]),sample_center([0,metric.height-1]))

func _detail_budget():
	var show_metrics:bool=guided_mode and guide!=null and is_instance_valid(guide.metrics_row) and guide.metrics_row.visible
	details.custom_minimum_size.y=52 if show_metrics else (88 if atlas_legend.visible else 106)

func _atlas_fit_rect()->Rect2:return preview.map_rect()

func _map_view_controls():
	if not is_instance_valid(map_controls):return
	var map_ready:bool=not dirty and not result.is_empty() and preview.texture!=null
	preview.set_navigation_enabled(map_ready)
	map_toolbar.visible=map_ready
	map_fit_button.disabled=not map_ready or preview.zoom_index==0
	map_minus_button.disabled=not map_ready or preview.zoom_index==0
	map_plus_button.disabled=not map_ready or preview.zoom_index>=MapPreview.STEPS.size()-1
	map_zoom_label.text="%d%%"%roundi(preview.zoom_factor()*100.0)
	if map_ready:_map_toolbar_layout()

func _map_toolbar_layout():
	var fitted:=preview.map_rect()
	# Wide custom maps may have no right gutter at Fit, but a generous top
	# gutter. Rotate the same controls without changing the viewport size.
	var horizontal:bool=preview.zoom_index==0 and preview.size.x-fitted.end.x<90.0 and fitted.position.y>=38.0
	map_controls.vertical=not horizontal
	map_toolbar.offset_left=-180.0 if horizontal else -90.0
	map_toolbar.offset_right=-4.0
	map_toolbar.offset_top=2.0 if horizontal else 4.0
	map_toolbar.offset_bottom=38.0 if horizontal else 90.0

func _map_toolbar_exclusion()->Rect2:
	if not map_toolbar.visible:return Rect2()
	var panel:=Rect2(map_toolbar.get_global_rect().position-marker_overlay.get_global_rect().position,map_toolbar.size)
	return panel.grow(14.0) if panel.intersects(preview.clip_rect()) else Rect2()

func _map_fit():
	if preview.navigation_enabled:preview.reset_view()

func _map_zoom(delta:int):
	if preview.navigation_enabled:preview.zoom_center(delta)

func stage_key()->String:
	return ["terrain","sites","corridors","design","hydrology"][maxi(0,stage_picker.selected)]

func status_name(code:String)->String:
	var text:String=_localized_status(code)
	return text+" ["+code+"]" if (guided_mode or atlas_readable()) and ru and code.begins_with("HOLD_") else text

func _localized_status(code:String)->String:
	if not ru:return code
	match code:
		"GEOMETRIC_CANDIDATE":return "геометрический кандидат"
		"GENERATED_CANDIDATE":return "кандидат"
		"LOCKED_CANDIDATE":return "зафиксирован"
		"HOLD_AUTHORED_LOCK":return "HOLD: авторская точка непригодна"
		"HOLD_NO_SUITABLE_SAMPLE":return "HOLD: нет площадки"
		"HOLD_DRAINAGE_CONTACT":return "HOLD: контакт со стоком"
		"HOLD_ENDPOINT_UNAVAILABLE":return "HOLD: нет конечной точки"
		"HOLD_NO_PATH":return "HOLD: нет маршрута"
		"HOLD_OUTPUT_LIMIT":return "HOLD: лимит вывода"
	return code

func _map_svg(stage:String)->String:
	return H.svg_text(result.terrain,hydro_result,cartographic()) if stage=="hydrology" and not hydro_result.is_empty() else W.svg(result,"corridors" if stage=="design" else ("terrain" if stage=="hydrology" else stage),cartographic(),atlas_readable())

# Regenerate the already rendered SVG only on the first 200%+ view of its
# exact identity. No retained full SVG, no new model/geometry, no export write.
func _load_map_detail(svg_sha:String,full_size:Vector2i,crop:Rect2i,source_sha:String,stage:String,style:int)->Texture2D:
	if dirty or result.is_empty() or stage_key()!=stage or style_picker.selected!=style or map_source_pin.sha256_text()!=source_sha or T.json_text(source)!=map_source_pin:return null
	# Exact canvas contracts from terrain/cartography, siting.gd and
	# corridor.gd. Corridor requests are validated with MAX_ROUTES=32.
	# Unknown future dimensions retain 1x; max 2320x2708 RGBA8 <24 MiB.
	var height:=690
	match stage:
		"terrain","hydrology":pass
		"sites":height=925
		"corridors","design":
			var count:int=result.corridors.routes.size()
			if count<1 or count>32:return null
			height=1002+T.div_floor(count+1,2)*22
		_:return null
	if full_size!=Vector2i(1160,height) or full_size.x*full_size.y*16>24*1024*1024 or crop.size.x<=0 or crop.size.y<=0 or not Rect2i(Vector2i.ZERO,full_size).encloses(crop):return null
	var body:String=_map_svg(stage)
	if body.is_empty() or body.sha256_text()!=svg_sha or body.to_utf8_buffer().size()>12000000:return null
	var detailed:=Image.new()
	if detailed.load_svg_from_string(body,2.0)!=OK or detailed.get_size()!=full_size*2:return null
	var doubled:=Rect2i(crop.position*2,crop.size*2)
	if not Rect2i(Vector2i.ZERO,detailed.get_size()).encloses(doubled):return null
	var region:=detailed.get_region(doubled)
	if region.is_empty() or region.get_size()!=crop.size*2:return null
	return ImageTexture.create_from_image(region)

func _render(verified_raster:Image=null,verified_svg_sha:String=""):
	_sync_atlas_style()
	if not source.is_empty():
		var count:=0
		for req in source.siting.requests:count+=int(req.count)
		spec_info.text=say("%d площадок • %d фиксаций • %d пар дорог. Детали — JSON.","%d site slots • %d locks • %d route pairs. Details: JSON.")%[count,source.siting.locks.size(),source.corridors.routes.size()]
	if dirty or result.is_empty():
		_atlas_ui()
		if guided_mode:guide.refresh()
		return
	var t:Dictionary=result.terrain;var s:Dictionary=result.siting.summary;var c:Dictionary=result.corridors.summary
	banner.text=say("Площадки %d/%d | пути %d/%d | HOLD: точек %d, путей %d","Sites %d/%d | paths %d/%d | HOLD: sites %d, paths %d")%[s.valid_candidates,s.requested_sites,c.geometric_candidates,c.requested_routes,s.unmet_sites,c.held_routes]
	banner.add_theme_color_override("font_color",Color("#f2a66d") if c.status=="HOLD" else Color("#d7e8b7"))
	status.text=say("Кандидатный граф: %d компоненты; %d пар общих узлов без перекрёстка. Пресет: %s.",
		"Candidate graph: %d components; %d shared-sample pairs without a junction. Preset: %s.")%[c.candidate_component_count,c.undeclared_contact_pairs,source.id]
	var raster:Image=verified_raster if verified_raster!=null else Image.new();var stage:=stage_key()
	notice.text=say("Кандидаты, не утверждённые поселения и дороги. Экспорт локальный; пресет и координаты могут быть конфиденциальными.",
		"Candidates only, not approved roads or settlements. Local export retains preset data and coordinates; they may be sensitive.")
	if stage=="design":
		if author_ready():
			var actual:Dictionary=author_result.value;var project:Dictionary=author_result.report.project_report;var region:Dictionary=project.region
			var buildings:=0;var planned:=0;var unmet:=0
			for site in project.sites:
				buildings+=int(site.planned_building_total)
				if site.layout_status=="planned":planned+=1
			for site in region.sites:
				for resource in region.resource_order:unmet+=int(site.ledger[resource].unmet)
			banner.text=say("Проект: %d площадок | %d включено | %d отключено | %s","Design: %d sites | %d enabled | %d disabled | %s")%[actual.approved_sites,actual.enabled_routes,actual.disabled_routes,actual.atlas_status]
			banner.add_theme_color_override("font_color",Color("#f2a66d") if actual.atlas_status=="HOLD" else Color("#d7e8b7"))
			status.text=say("Планы %d/%d | зданий %d | суммарный дефицит %d г | остаток %d г.","Plans %d/%d | buildings %d | aggregate unmet %d g | remaining %d g.")%[planned,project.sites.size(),buildings,unmet,region.mass_balance_g.remaining_g]
			notice.text=say("Проектная декларация, не физические права. Экспорт хранит полные данные автора и копию проектного атласа.",
				"Author design only, not physical rights. Local export retains full author data and a copy of the declared atlas.")
		else:
			banner.text=say("HOLD — нет принятой декларации","HOLD — no accepted declaration")
			banner.add_theme_color_override("font_color",Color("#f2a66d"))
			status.text=say("Выбери декларацию в меню «Проект». Кандидаты сохранены.","Choose a declaration under Design. Candidates unchanged.")
	if stage=="hydrology":
		if hydro_result.is_empty() and hydro_error.is_empty():
			var analyzed:=H.analyze(t)
			if analyzed.ok:hydro_result=analyzed.value
			else:hydro_error=str(analyzed.error)
		if hydro_result.is_empty():
			banner.text=say("HOLD • Анализ стока недоступен","HOLD • Hydrology unavailable")
			status.text=hydro_error
		else:
			var hydro:Dictionary=hydro_result.summary
			banner.text=say("Отсчёты во впадинах %d | условно %d","Source sink contributors %d | conditional %d")%[hydro.source_to_dry_sink_land_cells,hydro.potential_conditional_land_cells]
			if hydro_result.status=="HOLD_NO_OCEAN_OUTLET":banner.text=say("HOLD • Нет выхода к берегу","HOLD • No boundary-connected outlet")
			banner.add_theme_color_override("font_color",Color("#f2a66d"))
			status.text=say("Впадины %d | макс. дефицит высоты %d м | отсчёты, не объём.","Basins %d | max fill gap %d m | contributing samples, not volume.")%[hydro.land_basins,hydro.maximum_land_fill_gap_m]
		notice.text=say("Расчёт возможности перелива, не реальная вода. Высоты и условия площадок не меняются; локальный отчёт может быть конфиденциальным.","Hypothetical overflow, not water. Terrain and site constraints unchanged; local report may be sensitive.")
	hydro_button.visible=stage=="hydrology";hydro_button.disabled=hydro_result.is_empty()
	save_map_button.disabled=atlas_readable() or stage=="design" or (stage=="hydrology" and hydro_result.is_empty())
	var svg_sha:String=verified_svg_sha
	if verified_raster==null:
		var body:String=_map_svg(stage)
		if body.is_empty() or raster.load_svg_from_string(body,1.0)!=OK:
			if atlas_readable():
				style_picker.select(1);atlas_preferred=false;_render();status.text=say("Атлас недоступен; показана картография.","Atlas unavailable; Cartographic shown.");return
			if cartographic():
				style_picker.select(0);_render();status.text=say("Картография недоступна; показан исходный сеточный вид.","Cartography unavailable; original grid shown.");return
			if stage=="hydrology":
				preview.texture=null;save_map_button.disabled=true;status.text=say("Вид стока недоступен; исходный мир сохранён.","Hydrology view unavailable; original world retained.");return
			if guided_mode:
				preview.texture=null;save_map_button.disabled=true;_refresh_markers()
				status.text=say("Вид карты недоступен; исходный мир сохранён.","Map view unavailable; original world retained.");return
			_fail(say("Не удалось создать карту.","Map render failed."));return
		svg_sha=body.sha256_text()
	var w:int=t.parameters.width;var h:int=t.parameters.height;var scale:=minf(790.0/float(w),510.0/float(h))
	var crop:=Rect2i(16,72,ceili(float(w)*scale)+24,ceili(float(h)*scale)+24)
	var next_map_source_pin:=T.json_text(source)
	if next_map_source_pin!=map_source_pin:
		map_source_pin=next_map_source_pin;preview.reset_view()
	var source_sha:String=next_map_source_pin.sha256_text()
	var detail_identity:String="" if svg_sha.is_empty() else "%s|%s|%d|%s|%s|%s"%[source_sha,stage,style_picker.selected,svg_sha,str(crop),str(raster.get_size())]
	preview.set_raster(ImageTexture.create_from_image(raster.get_region(crop)),detail_identity,_load_map_detail.bind(svg_sha,raster.get_size(),crop,source_sha,stage,style_picker.selected));_refresh_markers()
	var lines:=PackedStringArray([])
	if stage=="hydrology":
		if hydro_result.is_empty():lines.append(hydro_error)
		else:
			var hs:Dictionary=hydro_result.summary
			lines.append(say("Исходный сток: к берегу %d | замкнутая низина %d | сухие впадины %d.","Source downhill: to boundary sea %d | enclosed low cells %d | dry sinks %d.")%[hs.source_to_boundary_connected_land_cells,hs.source_to_enclosed_below_sea_land_cells,hs.source_to_dry_sink_land_cells])
			lines.append(say("Потенциал: вниз %d | условно %d | без выхода %d.","Potential: downhill %d | conditional %d | no outlet %d.")%[hs.potential_downhill_land_cells,hs.potential_conditional_land_cells,hs.closed_no_outlet_land_cells])
			lines.append(say("Синий: исходный граф • зелёный: потенциальный • янтарный пунктир: условный.","Blue: source graph • green: potential • dashed amber: conditional."))
			lines.append(say("Янтарь: дефицит высоты • фиолетовый: замкнутые низины • красное кольцо: исходная впадина.","Amber cells: fill gap • violet: enclosed below sea • red rings: source dry sinks."))
	elif stage=="design":
		lines.append_array(_design_detail_lines())
	elif stage=="terrain":
		if t.parameters.schema=="wf.terrain_params.v2":lines.append(say("Органика v2 | берег: %d рёбер сетки | рельефная подсветка только для карты.","Organic v2 | coast: %d grid edges | hillshade is map-only.")%t.summary.coast_edges_cardinal)
		lines.append(say("Суша: %d | море: %d | массивы суши: %d","Land: %d | sea: %d | land masses: %d")%[t.summary.land_samples,t.summary.sea_samples,t.summary.land_components_cardinal])
		lines.append(say("Высота: %d..%d м; полный сток: %d сегментов, не объём воды.","Height: %d..%d m; full drainage: %d segments, not water volume.")%[t.summary.minimum_height_m,t.summary.maximum_height_m,t.summary.river_edge_count])
		lines.append(say("Порог показа стока применяется только к площадкам и дорогам.","Drainage display threshold applies only to sites and corridors."))
		if atlas_readable():lines.append(say("Атлас: те же треугольники OBJ, берег и горизонтали 200 м. Суша/вода, не биомы.","Atlas: same OBJ triangles, coast and 200 m contours. Land/water, not biomes."))
		elif cartographic():lines.append(say("Картография: интерполяция треугольников OBJ, горизонтали 200 м, новых отсчётов нет. Цвет высот, не биомов.","Cartography: same OBJ triangles, 200 m contours, no new samples. Height tint, not biomes."))
		else:lines.append(say("Синий: море • песочный: берег • светло-зелёный: луг • тёмно-зелёный: лес • охра: сухая степь • серый: горы • белый: снег","Blue: sea • tan: coast • light green: grassland • dark green: woodland • ochre: dryland • gray: mountain • white: snow"))
	elif stage=="sites":
		if cartographic() or atlas_readable():lines.append(say("Берег и горизонтали интерполированы; точки остаются исходными.","Interpolated coastline / contours; original site samples unchanged."))
		if not atlas_readable():lines.append(say("Золото: кандидат • зелёный: фиксация • красный: HOLD","Gold: candidate • green: locked • red: HOLD"))
		for row in result.siting.sites:lines.append("#%d %s | %s"%[marker_number(row.site_id),row.site_id,status_name(row.status)])
	else:
		if cartographic() or atlas_readable():lines.append(say("Картография только меняет фон; исходные пути не изменены.","Cartographic base only; original route samples unchanged."))
		if not atlas_readable():lines.append(say("Светлый: кандидат • пунктир: HOLD • без линии: нет пути","Cream: candidate • dashed: HOLD • no line: no path"))
		for row in result.corridors.routes:
			var length:String="" if row.horizontal_length_m==null else " | %d m"%row.horizontal_length_m
			lines.append("#%d–#%d %s | %s%s"%[marker_number(row.from_site_id),marker_number(row.to_site_id),row.route_id,status_name(row.status),length])
	if atlas_readable():
		if stage=="sites":
			var blocker:Dictionary={}
			for row in result.siting.sites:
				if row.sample_xz==null:blocker=row;break
			if blocker.is_empty():
				for row in result.siting.sites:
					if str(row.status).begins_with("HOLD"):blocker=row;break
			if not blocker.is_empty():
				lines.insert(0,say("Проверить: ","Review: ")+"#%d %s · %s"%[marker_number(blocker.site_id),blocker.site_id,status_name(blocker.status)]+(say(" · нет места на карте"," · not placed on map") if blocker.sample_xz==null else ""))
		elif stage=="corridors":
			for row in result.corridors.routes:
				if str(row.status).begins_with("HOLD"):
					lines.insert(0,say("Проверить: ","Review: ")+str(row.route_id)+" · "+status_name(row.status)+(say(" · нет линии"," · no line") if row.path_samples_xz.is_empty() else ""));break
		notice.text=say("Атлас только для просмотра. Геометрия не подтверждает реальные дороги, воду или права.","Atlas preview only. Design geometry does not establish real roads, water or rights.")
	elif not atlas_supported() and atlas_preferred:
		notice.text+=" "+say("Атлас: только рельеф, поселения и дороги.","Atlas: Terrain, Settlements and Roads only.")
	details.text="\n".join(lines);_atlas_ui()
	if guided_mode:guide.refresh()

func marker_rows()->Array:
	var rows:Array=[]
	if dirty or result.is_empty() or preview.texture==null or stage_key() in ["terrain","hydrology"]:return rows
	var approved:Dictionary={}
	if author_ready() and stage_key()=="design":
		for row in author_result.value.site_approvals:approved[row.candidate_site_id]=true
	for i in result.siting.sites.size():
		var row:Dictionary=result.siting.sites[i]
		if row.sample_xz==null:continue
		var color:Color=Color("#f4d17d") if row.status=="GENERATED_CANDIDATE" else (Color("#83d8b6") if row.status=="LOCKED_CANDIDATE" else Color("#e58976"))
		var shown:Dictionary={"number":i+1,"site_id":row.site_id,"center":sample_center(row.sample_xz),"color":color,"author_approved":approved.has(row.site_id)}
		if atlas_readable():
			var symbol:Dictionary=AtlasMetrics.site_view(AtlasMetrics.metric_frame(result.terrain,dirty),row)
			if symbol.symbol=="NONE":continue
			shown["symbol"]=symbol.symbol
		rows.append(shown)
	return rows

# Pure presentation callouts: actual marker_rows() centers remain the exact
# authoritative transformed source samples. Nearby labels cannot erase each
# other. Deterministic candidate positions; no source/SVG export changes.
func marker_callouts()->Array:
	var rows:Array=marker_rows();var clustered:Dictionary={};var occupied:Array=[];var out:Array=[]
	var bounds:=Rect2(Vector2(12,12),marker_overlay.size-Vector2(24,24))
	if atlas_readable() or preview.zoom_index>0:bounds=bounds.intersection(_atlas_fit_rect().grow(-12.0))
	var toolbar_exclusion:=_map_toolbar_exclusion()
	if preview.zoom_index>0:
		var shown_map:=preview.clip_rect()
		rows=rows.filter(func(row):return shown_map.has_point(row.center))
	for i in rows.size():
		if (preview.zoom_index>0 and not bounds.has_point(rows[i].center)) or toolbar_exclusion.has_point(rows[i].center):clustered[i]=true
	for i in rows.size():
		for j in range(i+1,rows.size()):
			if rows[i].center.distance_to(rows[j].center)<26.0:clustered[i]=true;clustered[j]=true
	for i in rows.size():
		var row:Dictionary=rows[i].duplicate(true);row["label_center"]=row.center;row["leader"]=clustered.has(i);row["label_visible"]=true
		out.append(row)
		if not row.leader:occupied.append(row.center)
	var directions:Array=[Vector2(-1,-1),Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(0,-1),Vector2(0,1),Vector2(-1,0),Vector2(1,0)]
	for i in rows.size():
		if not clustered.has(i):continue
		var anchor:Vector2=rows[i].center;var chosen:Variant=null
		for radius in [25.0,39.0,53.0,67.0,81.0,95.0,109.0,123.0,137.0]:
			for direction in directions:
				var pos:Vector2=anchor+Vector2(direction)*float(radius)
				if not bounds.has_point(pos) or toolbar_exclusion.has_point(pos):continue
				var free:=true
				for existing in occupied:
					if pos.distance_to(existing)<26.0:free=false;break
				if not free:continue
				for other in rows:
					if pos.distance_to(other.center)<14.0:free=false;break
				if free:chosen=pos;break
			if chosen!=null:break
		if chosen==null:
			# At an exceptionally tiny view, show exact anchors and the existing
			# numbered detail rows rather than drawing a false/unreadable label.
			out[i].label_visible=false;continue
		out[i].label_center=chosen;occupied.append(chosen)
	return out

func _atlas_marker(at:Vector2,shape:String,color:Color,r:float):
	var ink:=Color("#23312b")
	match shape:
		"DIAMOND":
			marker_overlay.draw_colored_polygon(AtlasLegend.diamond(at,r),ink)
			marker_overlay.draw_colored_polygon(AtlasLegend.diamond(at,r-2.0),color)
		"TRIANGLE_H":
			marker_overlay.draw_colored_polygon(AtlasLegend.triangle(at,r+1.0),ink)
			marker_overlay.draw_colored_polygon(AtlasLegend.triangle(at,r-1.0),color)
		_:
			marker_overlay.draw_circle(at,r,ink);marker_overlay.draw_circle(at,r-2.0,color)

func _draw_atlas_markers():
	if dirty or result.is_empty() or preview.texture==null:return
	var metric:Dictionary=AtlasMetrics.metric_frame(result.terrain,dirty)
	if not metric.ok:return
	var a:Vector2=sample_center([0,0]);var b:Vector2=sample_center([metric.width-1,metric.height-1])
	# This frame encloses source samples, not continents or the padded raster.
	marker_overlay.draw_rect(Rect2(a,b-a),Color("#d8d7be"),false,1.0,true)
	var font:Font=marker_overlay.get_theme_default_font()
	for marker in marker_callouts():
		var center:Vector2=marker.label_center
		if marker.leader:
			if marker.label_visible:
				marker_overlay.draw_line(marker.center,center,Color("#23312b"),3.0,true)
				marker_overlay.draw_line(marker.center,center,marker.color,1.2,true)
			_atlas_marker(marker.center,str(marker.symbol),marker.color,5.0)
		if not marker.label_visible:continue
		_atlas_marker(center,str(marker.symbol),marker.color,11.0)
		var label_text:String=("H" if marker.symbol=="TRIANGLE_H" else "")+str(marker.number)
		var font_size:int=10 if marker.symbol=="TRIANGLE_H" else 12
		var width:float=font.get_string_size(label_text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
		var y:float=(font.get_ascent(font_size)-font.get_descent(font_size))*.5
		marker_overlay.draw_string(font,center+Vector2(-width*.5,y+1.0),label_text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color("#23312b"))

func _draw_markers():
	if atlas_readable():_draw_atlas_markers();return
	var font:Font=marker_overlay.get_theme_default_font()
	for route in author_path_rows():
		var points:PackedVector2Array=route.points
		marker_overlay.draw_polyline(points,Color("#1c3029"),5.0,true)
		marker_overlay.draw_polyline(points,Color("#44dabb") if route.state=="DECLARED_DESIGN" else Color("#a5a5a0"),2.7,true)
	var callouts:Array=marker_callouts()
	for marker in callouts:
		if not marker.leader:continue
		if marker.label_visible:marker_overlay.draw_line(marker.center,marker.label_center,Color("#26312b"),3.1,true);marker_overlay.draw_line(marker.center,marker.label_center,marker.color,1.4,true)
		if marker.author_approved:marker_overlay.draw_circle(marker.center,5.0,Color("#44dabb"))
		marker_overlay.draw_circle(marker.center,3.6,Color("#26312b"));marker_overlay.draw_circle(marker.center,2.5,marker.color)
	for marker in callouts:
		if not marker.label_visible:continue
		var center:Vector2=marker.label_center
		if marker.author_approved:marker_overlay.draw_circle(center,12.5,Color("#44dabb"))
		marker_overlay.draw_circle(center,10.5,Color("#23312b"))
		marker_overlay.draw_circle(center,9.0,marker.color)
		var label:String=str(marker.number)
		var width:float=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
		var baseline:float=(font.get_ascent(12)-font.get_descent(12))*0.5
		marker_overlay.draw_string(font,center+Vector2(-width*0.5,baseline),label,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#1c3029"))

func _refresh_markers():
	if is_instance_valid(marker_overlay):marker_overlay.queue_redraw()
	_atlas_ui()

func marker_number(site_id:String)->int:
	for i in result.siting.sites.size():
		if result.siting.sites[i].site_id==site_id:return i+1
	return 0


func author_ready()->bool:
	return not dirty and not result.is_empty() and not author_result.is_empty()

func _author_controls():
	if not is_instance_valid(author_menu):return
	var menu:=author_menu.get_popup()
	var no_world:bool=dirty or result.is_empty()
	menu.set_item_disabled(0,no_world);menu.set_item_disabled(1,no_world)
	menu.set_item_disabled(4,not author_ready());menu.set_item_disabled(5,not author_ready())
	menu.set_item_disabled(6,author_doc.is_empty() and author_error.is_empty())
	menu.set_item_disabled(7,not author_ready());menu.set_item_disabled(8,not author_ready())
	menu.set_item_disabled(9,no_world);menu.set_item_disabled(10,no_world)

func _drop_author():
	author_doc={};author_result={};author_error="";author_label="";author_demo=false;confirmed_author_sha="";privacy_kind="";privacy_pin=""
	_author_controls()

func _clear_author(confirmed:bool=false):
	if guided_mode and author_ready() and not confirmed:guide.ask_clear();return
	_drop_author();_render()
	if guided_mode:_exports()
	status.text=say("Декларация снята. Карта кандидатов не изменена.","Declaration cleared. Candidate map unchanged.")

func _author_selected(id:int):
	match id:
		0:_choose("author_template")
		1:_choose("author_load")
		2:_author_demo(false)
		3:_author_demo(true)
		4:_request_author_export()
		5:_choose("author_validate")
		6:_clear_author()
		7:_open_balance()
		8:_request_author_save()
		9:_open_declaration()
		10:_open_scenario()
		11:_open_profile()
		12:_show_start_guide()
		13:_choose("author_resume")

func _author_demo(closed:bool):
	if guided_mode:
		var p:=F.read_json(ISLANDS);var path:String=DEMO_CLOSED if closed else DEMO_OPEN;var a:=F.read_json(path)
		if not p.ok or not a.ok:guide.refuse(str(p.get("error",a.get("error","Demo unavailable"))));return
		guide.request_author(p.value,a.value,path.get_file(),true);return
	if not load_preset(ISLANDS):return
	load_author(DEMO_CLOSED if closed else DEMO_OPEN,true)

func load_author(path:String,is_demo:bool=false)->bool:
	if dirty or result.is_empty():return false
	if guided_mode:
		var prospective:=F.read_json(path)
		if not prospective.ok:guide.refuse(str(prospective.error));return false
		if not prospective.value is Dictionary:guide.refuse("Expected an author declaration dictionary.");return false
		return guide.request_author(source,prospective.value,path.get_file(),is_demo)
	_drop_author()
	var read:=F.read_json(path)
	if not read.ok:
		author_error=str(read.error);stage_picker.select(3);_render();_exports();return false
	var audited:=D.adopt(source,read.value)
	if not audited.ok:
		author_error=str(audited.error);stage_picker.select(3);_render();_author_controls();return false
	author_doc=read.value;author_result=audited
	author_demo=is_demo;author_label=path.get_file()
	stage_picker.select(3);_render();_exports()
	return true

func _open_balance():
	if not author_ready():return
	balance_editor.open_draft(author_doc,author_result,ru,_apply_balance)

func _apply_balance(updated:Dictionary,base_pin:String)->Dictionary:
	if not author_ready() or base_pin!=str(author_result.value.author_document_sha256):
		return F.issue("Accepted declaration changed while editing. Open a fresh draft.")
	var check:=EB.check_edit(author_doc,updated)
	if not check.ok:return check
	if T.json_text(updated)==T.json_text(author_doc):return {"ok":true}
	var serialized:=_canonical_author(updated)
	if not serialized.ok:return serialized
	var accepted:Dictionary=serialized.value
	var canonical:String=serialized.text
	var canonical_check:=EB.check_edit(author_doc,accepted)
	if not canonical_check.ok:return canonical_check
	if canonical==T.json_text(author_doc):return {"ok":true}
	var audited:=D.adopt(source,accepted)
	if not audited.ok:return audited
	# Commit atomic after exact file-backed and existing adoption validation.
	author_doc=accepted;author_result=audited;author_error="";author_demo=false
	author_label=say("Отредактированная декларация","Edited declaration")
	confirmed_author_sha="";privacy_kind="";privacy_pin="";action=""
	stage_picker.select(3);_render();_exports()
	return {"ok":true}

func _canonical_author(updated:Dictionary)->Dictionary:
	var text:String=T.json_text(updated)
	if text.to_utf8_buffer().size()>F.MAX_BYTES:return F.issue("Edited declaration exceeds the 2 MiB input cap.")
	# The existing file reader decodes integral JSON numbers as floats.
	# Canonicalize only this new edit to its exact file-backed representation;
	# never loosen the profile validator or numeric equality. Otherwise an
	# in-memory integer would save as 15 and reopen as 15.0, changing the
	# declaration SHA and design-folder bytes despite identical economics.
	var parser:=JSON.new()
	if parser.parse(text)!=OK or not parser.data is Dictionary:return F.issue("Edited declaration could not be read as exact JSON.")
	var accepted:Dictionary=parser.data
	var before_semantics:Dictionary=R.normalized(updated)
	var after_semantics:Dictionary=R.normalized(accepted)
	var canonical:String=T.json_text(accepted)
	if T.json_text(before_semantics)!=T.json_text(after_semantics) or canonical.to_utf8_buffer().size()>F.MAX_BYTES:return F.issue("Edited declaration changed numeric semantics on JSON replay.")
	var replay:=JSON.new()
	if replay.parse(canonical)!=OK or not replay.data is Dictionary or T.json_text(replay.data)!=canonical:return F.issue("Edited declaration has no exact canonical file replay.")
	return {"ok":true,"value":accepted,"text":canonical}

func _author_pin()->String:
	return str(author_result.value.author_document_sha256) if author_ready() else ""

func _open_profile():
	profile_editor.open_draft(ru,_prepare_profile)

func _prepare_profile(doc:Dictionary)->Dictionary:
	var catalog:=F.checked_catalog(doc.get("catalog"))
	if not catalog.ok:return catalog
	var checked:=G.checked(doc)
	if not checked.ok:return checked
	var canonical:=_canonical_author(doc)
	if not canonical.ok:return canonical
	var exact:=G.checked(canonical.value)
	if not exact.ok:return exact
	return canonical

func _show_start_guide():
	start_guide.title=say("От профиля к проекту","From profile to design")
	start_guide.get_ok_button().text=say("Понятно","Got it")
	start_guide.dialog_text=say(
		"1. Создай мир. В требованиях выбери ID профиля и необходимые роли. Для знакомства выбери классические острова.\n\n2. Проект → редактор сценария: открой подходящий локальный или встроенный профиль; введи явные площадки, запасы, цели и маршруты. Сохрани новый JSON.\n\n3. Нажми «В мастер декларации». Или открой в мастере только встроенный профиль и свой сценарий. Все назначения будут пустыми: выбери кандидатов, размеры и источники явно.\n\nЭкспорт мира — рельеф и кандидаты. Экспорт проекта в меню «Проект» — принятая декларация и рассчитанные локальные планы. Ни один экспорт не подтверждает физические права. Для собственных правил открой редактор профиля и каталога.",
		"1. Generate a world. In Requirements choose its profile ID and required roles. For a first walkthrough use classic Islands.\n\n2. Design → Economic scenario editor: open a compatible local or bundled profile, explicitly enter sites, stock, targets and routes. Save a new JSON.\n\n3. Choose Continue to declaration, or open a bundled profile only and your own scenario in the wizard. Every mapping starts blank: choose candidates, cell sizes and references.\n\nWorld export is terrain and candidate geometry. Export design folder in Design is the accepted declaration and calculated local plans. Neither proves physical rights. For custom rules use the Profile & catalog editor.")
	start_guide.min_size=Vector2i.ZERO;start_guide.max_size=Vector2i(670,440);start_guide.min_size=Vector2i(670,440);start_guide.size=Vector2i(670,440);start_guide.popup_centered(Vector2i(670,440))

func _handoff_checked(handoff:Dictionary)->Dictionary:
	if dirty or result.is_empty() or T.json_text(source)!=handoff.get("source_pin"):
		return F.issue("Candidate source changed; open a fresh scenario.")
	if not handoff.get("profile") is Dictionary or not handoff.get("scenario") is Dictionary or T.json_text(handoff.profile)!=handoff.get("profile_text") or T.json_text(handoff.scenario)!=handoff.get("scenario_text"):
		return F.issue("Validated profile/scenario copies differ.")
	if not handoff.get("path") is String or not SE.file_matches(handoff.path,handoff.scenario_text):
		return F.issue("Saved local scenario changed; save a fresh file.")
	var exact:=_prepare_scenario(handoff.profile,handoff.scenario,handoff.source_pin)
	if not exact.ok:return exact
	if exact.text!=handoff.scenario_text:return F.issue("Scenario canonical replay changed.")
	return {"ok":true}

func _continue_scenario(handoff:Dictionary):
	if handoff_in_progress or not scenario_editor.visible:return
	var checked:=_handoff_checked(handoff)
	if not checked.ok:scenario_editor._refuse(str(checked.error));return
	var previous_author:String=_author_pin()
	handoff_in_progress=true
	var epoch:int=handoff_epoch
	# Both modal viewports need a completed close before opening the next.
	# The copies remain private, not a scenario or site approval.
	scenario_editor.hide();scenario_editor._cancel()
	if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
	else:await get_tree().process_frame
	if epoch!=handoff_epoch:return
	handoff_in_progress=false
	checked=_handoff_checked(handoff)
	if not visible or not checked.ok or _author_pin()!=previous_author:
		status.text=say("Передача черновика отклонена: ","Draft handoff refused: ")+(str(checked.error) if not checked.ok else "Current accepted design changed.");return
	var template:=D.template(source)
	if not template.ok:status.text=str(template.error);return
	declaration_editor.open_draft(template.value,result,T.json_text(source),previous_author,ru,_apply_declaration)
	var loaded:=declaration_editor.load_validated_handoff(handoff)
	if not loaded.ok:declaration_editor._refuse(str(loaded.error))

func _open_scenario():
	if dirty or result.is_empty():return
	scenario_editor.open_draft(source.siting.profile_id,T.json_text(source),ru,_prepare_scenario)

func _prepare_scenario(profile:Dictionary,scenario:Dictionary,source_pin:String)->Dictionary:
	if dirty or result.is_empty() or T.json_text(source)!=source_pin or profile.get("id")!=source.siting.profile_id:
		return F.issue("Current world/profile changed. Open a fresh scenario draft.")
	var compiled:=G.compile(profile,scenario)
	if not compiled.ok:return compiled
	var canonical:=_canonical_author(scenario)
	if not canonical.ok:return canonical
	var verified:=G.compile(profile,canonical.value)
	if not verified.ok:return verified
	if T.json_text(R.normalized(compiled.value))!=T.json_text(R.normalized(verified.value)):
		return F.issue("Scenario changed profile expansion on exact file replay.")
	return {"ok":true,"value":canonical.value,"text":canonical.text}

func _open_declaration():
	if dirty or result.is_empty():return
	var template:=D.template(source)
	if not template.ok:status.text=str(template.error);return
	declaration_editor.open_draft(template.value,result,T.json_text(source),_author_pin(),ru,_apply_declaration)

func _apply_declaration(document:Dictionary,source_pin:String,prior_pin:String)->Dictionary:
	if dirty or result.is_empty() or T.json_text(source)!=source_pin or _author_pin()!=prior_pin:
		return F.issue("Candidate source or previously accepted design changed. Open a fresh declaration.")
	var prepared:=_canonical_author(document)
	if not prepared.ok:return prepared
	var audited:=D.adopt(source,prepared.value)
	if not audited.ok:return audited
	# Previous accepted authority stays untouched until a new exact document
	# passes every existing profile, geometry, route and economic check.
	author_doc=prepared.value;author_result=audited;author_error="";author_demo=false
	author_label=say("Новая декларация","New declaration")
	confirmed_author_sha="";privacy_kind="";privacy_pin="";action=""
	stage_picker.select(3);_render();_exports()
	return {"ok":true}

func _resume_busy()->bool:
	return handoff_in_progress or requirements_editor.visible or balance_editor.visible or declaration_editor.visible or scenario_editor.visible or profile_editor.visible or advanced_dialog.visible or privacy.visible or (guided_mode and guide.confirm.visible)

func _resume_pin()->String:
	var state:Dictionary={"source":source,"controls":current_spec(),"dirty":dirty,"author":author_doc,"author_pin":_author_pin(),"stage":stage_key(),"style":cartographic(),"style_index":style_picker.selected,"atlas_preferred":atlas_preferred,"epoch":handoff_epoch}
	if guided_mode:state["guided_draft"]=guide.state_pin()
	return T.json_text(state)

func _cancel_resume():
	resume_pending={};resume_state_pin=""

func _cancel_resume_request():
	_cancel_resume()
	status.text=say("Не открыто. Предыдущие данные мира сохранены.","Not opened. Previous world workspace unchanged.")

func _resume_refuse(message:String):
	_cancel_resume()
	status.text=say("Открытие отклонено, текущий проект сохранён: ","Open refused; current workspace unchanged: ")+message

func _preview_resume(path:String):
	_cancel_resume()
	if not visible or _resume_busy():return
	var replay:=D.open_design_folder(path)
	if not replay.ok:_resume_refuse(str(replay.error));return
	var actual:Dictionary=replay.adopted.value
	var project:Dictionary=replay.adopted.report.project_report
	var region:Dictionary=project.region
	var unmet:=0
	for site in region.sites:
		for resource in region.resource_order:unmet+=int(site.ledger[resource].unmet)
	# Build the prospective map without touching the visible source. Refuse
	# if this exact world cannot be rendered, rather than clearing it on load.
	var use_cartography:bool=cartographic() or style_picker.selected==2
	var raster:=Image.new()
	var body:String=W.svg(replay.adopted.world,"corridors",use_cartography)
	if body.is_empty() or raster.load_svg_from_string(body,1.0)!=OK:
		use_cartography=false
		body=W.svg(replay.adopted.world,"corridors",false)
		raster=Image.new()
		if body.is_empty() or raster.load_svg_from_string(body,1.0)!=OK:
			_resume_refuse("Saved map render unavailable.");return
	resume_pending=replay
	resume_pending["raster"]=raster
	resume_pending["svg_sha"]=body.sha256_text()
	resume_pending["cartographic"]=use_cartography
	resume_state_pin=_resume_pin()
	var identity:String="%s / %s / %s / %s"%[replay.adopted.world.preset.id,replay.author.profile.id,replay.author.scenario.period,replay.author.id]
	var counts:String=say("Площадок: %d | дорог включено: %d | отключено: %d","Sites: %d | routes enabled: %d | disabled: %d")%[actual.approved_sites,actual.enabled_routes,actual.disabled_routes]
	var balance:String=say("Статус: %s | дефицит: %d г","Status: %s | unmet demand: %d g")%[actual.atlas_status,unmet]
	resume_dialog.dialog_text=say("Проверены все файлы повторным расчётом. Новые проектные решения не приняты.","Every file matched an exact replay. No new design decisions were made.")+"\n\n"+identity+"\n"+counts+"\n"+balance+"\n\n"+say("Открытие заменит текущие данные Студии (включая несохранённые изменения). Файлы остаются без изменений. Это проектные решения, не физические права.","Opening replaces the current Studio workspace, including unsaved changes. Files are unchanged. This is design data, not physical rights.")
	resume_dialog.min_size=Vector2i(640,280)
	resume_dialog.popup_centered()

func _confirm_resume():
	if resume_pending.is_empty():return
	if not visible or _resume_busy() or _resume_pin()!=resume_state_pin:
		_resume_refuse("Current workspace changed since preview.");return
	var checked:=D.recheck_design_folder(resume_pending)
	if not checked.ok:_resume_refuse(str(checked.error));return
	var chosen:Dictionary=resume_pending
	_cancel_resume()
	# All validation, consent and prospective rendering are complete. Commit
	# both linked sources together; no generation or new decisions on apply.
	_drop_author()
	hydro_result={};hydro_error=""
	result=chosen.adopted.world;source=result.preset;dirty=false
	author_doc=chosen.author;author_result=chosen.adopted
	author_error="";author_demo=false;author_label=str(chosen.path).get_file()
	action="";map_pin=""
	populate(source)
	if guided_mode:guide.resumed()
	stage_picker.select(3);style_picker.select(1 if chosen.cartographic else 0)
	_render(chosen.raster,chosen.svg_sha);_exports()
	status.text=say("Открыт сохранённый проект: ","Opened saved design: ")+str(author_doc.id)+" | "+status.text

func _request_author_save():
	if not author_ready():return
	_reset_privacy_review_body()
	confirmed_author_sha="";privacy_kind="author_save";privacy_pin=str(author_result.value.author_document_sha256)
	privacy.title=say("Локальная декларация автора","Local author declaration")
	privacy.get_ok_button().text=say("Сохранить локально","Save locally")
	privacy.dialog_text=say("JSON включает выбранные площадки, ресурсы, запасы и источники решений. Не делись приватными данными. Сохранить новый локальный файл?",
		"JSON contains selected sites, resources, stocks and design references. Do not share private data. Save a new local file?")
	privacy.popup_centered(Vector2i(590,240))

func _request_author_export():
	if not author_ready() or (guided_mode and (privacy.visible or dialog.visible or resume_dialog.visible)):return
	_reset_privacy_review_body()
	confirmed_author_sha="";privacy_kind="author_export";privacy_pin=str(author_result.value.author_document_sha256)
	privacy.title=say("Локальный экспорт проекта","Local design export")
	privacy.get_ok_button().text=say("Экспорт локально","Export locally")
	privacy.dialog_text=say("Локальная папка включает полную декларацию автора, координаты, запасы, производственные цели и копию проектного атласа в отчёте. Не публикуй приватные данные. Продолжить локальный экспорт?",
		"The local folder includes the complete author declaration, coordinates, stocks, production targets and a copy of the declared atlas in its report. Do not share private data. Export locally?")
	if guided_mode:
		var summary:=Handoff.snapshot(author_result)
		if not summary.is_empty():
			privacy.title=say("Результат и локальный экспорт","Design result & local export")
			privacy.get_ok_button().text=say("Выбрать новую папку","Choose new folder")
			privacy.get_cancel_button().text=say("Отмена","Cancel")
			_show_privacy_review(Handoff.export_sections(summary,ru))
			return
	privacy.popup_centered(Vector2i(590,240))

# Existing ConfirmationDialog kept; its built-in wrapped Label can make a
# long review grow vertically at a narrow implicit minimum. A scrolling body
# has a bounded logical size and never removes information or consent.
# https://docs.godotengine.org/en/stable/classes/class_acceptdialog.html
# https://docs.godotengine.org/en/stable/classes/class_richtextlabel.html
func _show_privacy_review(sections:Array):
	if not is_instance_valid(privacy_review_body):
		privacy_review_body=RichTextLabel.new();privacy.add_child(privacy_review_body)
		privacy_review_body.bbcode_enabled=false;privacy_review_body.fit_content=false
		privacy_review_body.scroll_active=true;privacy_review_body.selection_enabled=true
		privacy_review_body.focus_mode=Control.FOCUS_ALL
		privacy_review_body.add_theme_font_size_override("normal_font_size",15)
	if privacy_review_theme==null:
		privacy_review_theme=THEME.make()
		privacy_review_theme.set_stylebox("panel","AcceptDialog",THEME.box(THEME.BG,THEME.STROKE,1,6,8))
		privacy_review_theme.set_color("title_color","Window",THEME.TEXT)
	privacy.theme=privacy_review_theme
	privacy.get_ok_button().theme_type_variation="PrimaryButton"
	var body_size:=Vector2(clampf(size.x-80.0,320.0,640.0),clampf(size.y-120.0,240.0,440.0))
	privacy_review_body.custom_minimum_size=body_size
	privacy.dialog_text="";privacy.get_label().hide()
	_fill_privacy_review(sections);privacy_review_body.show()
	privacy.popup_centered(Vector2i(body_size)+Vector2i(20,60))
	privacy_review_body.scroll_to_line.call_deferred(0)

func _fill_privacy_review(sections:Array):
	# Trusted headings are styled; author content is literal text, never BBCode.
	privacy_review_body.clear()
	for i in sections.size():
		var section:Dictionary=sections[i]
		if i>0:privacy_review_body.add_text("\n\n")
		privacy_review_body.push_color(THEME.GOLD);privacy_review_body.push_bold()
		privacy_review_body.add_text(section.title);privacy_review_body.pop();privacy_review_body.pop()
		privacy_review_body.add_text("\n"+section.body)

func _reset_privacy_review_body():
	privacy.theme=null;privacy.get_ok_button().theme_type_variation=""
	if is_instance_valid(privacy_review_body):
		privacy_review_body.hide();privacy_review_body.clear()
		privacy_review_body.custom_minimum_size=Vector2.ZERO
		privacy.get_label().show()

func _confirm_author_export():
	var kind:String=privacy_kind;var pin:String=privacy_pin;privacy_kind="";privacy_pin=""
	if author_ready() and kind in ["author_export","author_save"] and pin==str(author_result.value.author_document_sha256):
		confirmed_author_sha=pin
		_choose(kind)
	elif guided_mode and kind=="author_export":
		status.text=say("Подтверждение устарело. Проект сохранён без изменений.","Confirmation expired. Design unchanged.")

func _design_detail_lines()->PackedStringArray:
	var out:=PackedStringArray([])
	var snapshot:Dictionary=Handoff.snapshot(author_result) if guided_mode and author_ready() else {}
	if not snapshot.is_empty():out.append_array(Handoff.detail_lines(snapshot,ru))
	out.append_array(PackedStringArray(_author_details()))
	if guided_mode:
		if author_ready():out.append_array(Handoff.exact_reasons(snapshot,ru))
		else:out.append("HOLD — "+say("нет принятой декларации","no accepted declaration"))
	return out

func _author_details()->Array:
	var lines:Array=[]
	if not author_ready():
		lines.append(say("Карта кандидатов не изменена; утверждённого проекта нет.","Candidate map unchanged; no author-approved design loaded."))
		if not author_error.is_empty():lines.append(say("HOLD: декларация отклонена: ","HOLD: declaration refused: ")+author_error)
		else:lines.append(say("Открой декларацию автора или сохрани пустой шаблон в меню «Проект».","Open an author declaration or save an empty template under Design."))
		return lines
	var actual:Dictionary=author_result.value;var project:Dictionary=author_result.report.project_report;var region:Dictionary=project.region
	lines.append(say("Бирюзовая рамка: утверждённая площадка; бирюзовый путь: включён; серый: отключён; остальное кандидаты.",
		"Teal ring: author-design site; teal route: enabled; gray: disabled; other markers remain candidates."))
	lines.append(say("Декларация: %s | %s | проектный расчёт, не физические права.","Declaration: %s | %s | design calculation, not physical rights.")%[say("Нейтральный пример","Neutral example") if author_demo else author_label,actual.atlas_status])
	for row in actual.route_approvals:
		var bound:Dictionary=D.lookup(region.routes,"id")[row.route_id]
		lines.append(say("%s: %s | %d/%d г | условная стоимость %d","%s: %s | %d/%d g | abstract cost %d")%[row.route_id,row.source_state,bound.used,row.capacity.value,row.travel_cost.value])
		lines.append(say("Источник мощности: ","Capacity source: ")+row.capacity.source_ref)
	for site in region.sites:
		for resource in region.resource_order:
			var unmet:int=site.ledger[resource].unmet
			if unmet>0:lines.append(say("HOLD: %s / %s — дефицит %d г","HOLD: %s / %s — unmet %d g")%[site.id,resource,unmet])
	for site in project.sites:lines.append(say("%s: планируемых зданий %d | %s","%s: planned buildings %d | %s")%[site.id,site.planned_building_total,site.layout_status])
	for resource in region.resource_order:
		var row:Dictionary=region.totals[resource]
		lines.append(say("%s: дефицит %d | остаток %d | ввоз %d | вывоз %d г","%s: unmet %d | remaining %d | imports %d | exports %d g")%[resource,row.unmet,row.remaining,row.imports,row.exports])
	lines.append(say("Полный расчёт ресурсов и использования: меню «Проект» → редактор баланса.","Full resource and usage calculation: Design → Regional balance editor."))
	return lines

func sample_center(sample:Array)->Vector2:
	var t:Dictionary=result.terrain
	var w:int=t.parameters.width;var h:int=t.parameters.height
	var scale:float=minf(790.0/float(w),510.0/float(h))
	var q:=Vector2(28+(float(sample[0])+0.5)*scale-16,84+(float(sample[1])+0.5)*scale-72)
	return preview.project_texture(q)

func author_path_rows()->Array:
	var paths:Array=[]
	if not author_ready() or stage_key()!="design" or preview.texture==null:return paths
	var candidates:=D.lookup(result.corridors.routes,"route_id")
	for row in author_result.value.route_approvals:
		var candidate:Dictionary=candidates[row.candidate_route_id]
		var points:=PackedVector2Array([])
		for sample in candidate.path_samples_xz:points.append(sample_center(sample))
		paths.append({"candidate_route_id":row.candidate_route_id,"route_id":row.route_id,"state":row.source_state,"points":points})
	return paths

func _request_visible_validation():
	_choose("author_validate" if guided_mode and stage_key()=="design" and author_ready() else "validate")

func _choose(kind:String):
	if kind=="author_resume":
		if _resume_busy():return
		_cancel_resume()
	elif dirty or result.is_empty():
		if kind!="load":return
	if kind in ["author_export","author_validate","author_save"] and not author_ready():return
	if kind in ["author_export","author_save"] and confirmed_author_sha!=str(author_result.value.author_document_sha256):return
	if kind in ["map","hydro_report"]:
		if stage_key()=="design" or (stage_key()=="hydrology" and hydro_result.is_empty()):return
		if kind=="hydro_report" and stage_key()!="hydrology":return
		if kind=="map" and (preview.texture==null or atlas_readable() or style_picker.selected==2):return
		map_stage=stage_key();map_style=cartographic();map_style_index=style_picker.selected;map_pin=T.json_text(source)
	action=kind;dialog.clear_filters()
	if kind in ["load","author_load"]:
		dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE;dialog.add_filter("*.json","World studio preset")
		dialog.title=say("Открыть декларацию","Open author declaration") if kind=="author_load" else say("Открыть пресет","Open preset")
	elif kind=="hydro_report":
		dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE;dialog.add_filter("*.json","Hydrology report")
		dialog.current_file=source.id+"-hydrology.json";dialog.title=say("Новый отчёт стока","New hydrology report")
	elif kind=="map":
		dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE;dialog.add_filter("*.svg","SVG map")
		dialog.current_file=source.id+"-"+map_stage+("-cartographic.svg" if map_style else "-grid.svg")
		dialog.title=say("Новый SVG карты","New map SVG")
	elif kind=="author_save":
		dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE;dialog.add_filter("*.json","Author declaration")
		dialog.current_file=str(author_doc.id)+"-edited.json";dialog.title=say("Новая локальная декларация","New local declaration")
	elif kind in ["preset","author_template"]:
		dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE;dialog.add_filter("*.json","World studio preset");dialog.current_file=source.id+".json"
		dialog.title=say("Новый шаблон декларации","New approval template") if kind=="author_template" else say("Новый JSON пресет","New JSON preset")
		if kind=="author_template":dialog.current_file=source.id+"-approval.json"
	elif kind in ["export","author_export"]:
		dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE;dialog.current_file=source.id+"-world"
		dialog.title=say("Имя новой папки проекта","Name of new design folder") if kind=="author_export" else say("Имя новой папки экспорта","Name of new export folder")
		if kind=="author_export":dialog.current_file=str(author_doc.id)+"-design"
	else:
		dialog.file_mode=FileDialog.FILE_MODE_OPEN_DIR
		dialog.title=say("Выбери сохранённую папку проекта","Choose saved design folder") if kind=="author_resume" else say("Выбери экспорт для проверки","Export folder to validate")
		if guided_mode and kind=="author_validate":dialog.title=say("Выбери папку принятого проекта","Choose accepted design folder")
		elif guided_mode and kind=="validate":dialog.title=say("Выбери папку черновой карты","Choose draft map folder")
	dialog.popup_centered_ratio(0.78)

func _cancel():
	var was_resume:bool=action=="author_resume"
	var was_handoff:bool=guided_mode and (action=="author_export" or privacy_kind=="author_export" or action in ["author_validate","validate"])
	action="";confirmed_author_sha="";map_pin="";privacy_kind="";privacy_pin=""
	if was_resume:status.text=say("Не открыто. Предыдущие данные мира сохранены.","Not opened. Previous world workspace unchanged.")
	elif was_handoff:status.text=say("Действие отменено. Текущие данные сохранены.","Action cancelled. Current workspace unchanged.")

func _file_selected(path:String):
	var kind:String=action;action=""
	var pinned_map:String=map_pin;map_pin=""
	if kind=="load":load_preset(path);return
	if kind=="author_load":load_author(path);return
	if kind=="author_resume":_preview_resume(path);return
	if kind in ["author_export","author_validate","author_save"] and not author_ready():return
	if kind in ["author_export","author_save"]:
		var confirmed:bool=confirmed_author_sha==str(author_result.value.author_document_sha256)
		confirmed_author_sha=""
		if not confirmed:return
	if dirty or result.is_empty():return
	var answer:Dictionary={}
	match kind:
		"map":
			if style_picker.selected==2 or stage_key()=="design" or map_stage!=stage_key() or map_style_index!=style_picker.selected or map_style!=cartographic() or pinned_map!=T.json_text(source):return
			if map_stage=="hydrology":
				if hydro_result.is_empty():return
				var svg:String=H.svg_text(result.terrain,hydro_result,map_style)
				answer=T.write_new(path,"svg",svg) if not svg.is_empty() else F.issue("Hydrology map unavailable.")
			else:answer=W.save_map(result,map_stage,map_style,path)
		"hydro_report":
			if stage_key()!="hydrology" or map_style_index!=style_picker.selected or pinned_map!=T.json_text(source) or hydro_result.is_empty():return
			answer=T.write_new(path,"json",T.json_text(hydro_result))
		"preset":answer=W.write_preset(path,source)
		"author_template":
			var template:=D.template(source)
			answer=T.write_new(path,"json",T.json_text(template.value)) if template.ok else template
		"author_save":answer=T.write_new(path,"json",T.json_text(author_doc))
		"author_export":answer=D.export_folder(source,author_doc,path)
		"author_validate":answer=D.validate_folder(source,author_doc,path)
		"export":answer=W.export_folder(source,path)
		"validate":answer=W.validate_folder(source,path)
		_:return
	if answer.ok:
		status.text=say("Готово: ","Done: ")+kind+" | "+path.get_file()
		if guided_mode:_handoff_result(kind,answer,path.get_file())
	else:
		status.text=say("Отказ: ","Refused: ")+str(answer.error)
		if guided_mode and kind=="author_export" and stage_key()=="design":
			details.text="\n".join(_design_detail_lines());details.scroll_to_line(0)

func _handoff_result(kind:String,answer:Dictionary,folder:String):
	if kind=="author_export":
		status.text=say("Сохранено: %s · %d файлов. Далее: проверить проект.","Saved: %s · %d files. Next: validate design.")%[folder,answer.files]
		if stage_key()=="design" and author_ready():
			var data:=Handoff.snapshot(author_result)
			if not data.is_empty():
				var lines:=Handoff.local_plan_help(data,ru)
				lines.append_array(_design_detail_lines());details.text="\n".join(lines)
				details.scroll_to_line(0)
		elif stage_key()!="design":
			status.text+=" "+say("Проверка: этап «Экономика».","Validate in Economy.")
	elif kind=="author_validate":
		status.text=say("Проверено: %d файлов совпали с текущим проектом. Статус: %s.","Verified: %d files match current design. Status: %s.")%[answer.files,answer.atlas_status]
	elif kind=="export":
		status.text=say("Сохранено: %s · %d файлов карты, включая OBJ и SVG.","Saved: %s · %d draft map files, including OBJ and SVG.")%[folder,answer.files]
	elif kind=="validate":
		status.text=say("Проверено: %d файлов черновой карты. Это кандидаты, не принятый проект.","Verified: %d draft map files. Candidates, not accepted design.")%answer.files
