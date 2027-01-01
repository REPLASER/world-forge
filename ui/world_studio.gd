extends PanelContainer
## One authoring workspace for a local preset. Does not mutate settlement workbench.
signal close_requested
const F=preload("res://core/forge.gd")
const W=preload("res://core/studio.gd")
const T=preload("res://core/terrain.gd")
const CONTINENT:="res://examples/world.continent.json"
const ISLANDS:="res://examples/world.islands.json"
var ru:=true
var source:Dictionary={}
var result:Dictionary={}
var dirty:=true
var filling:=false
var fields:Dictionary={}
var words:Array=[]
var action:=""
var preview:TextureRect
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
var form_picker:OptionButton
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
var dialog:FileDialog
var advanced_dialog:ConfirmationDialog
var advanced_text:TextEdit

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
	var layout:=VBoxContainer.new();margins.add_child(layout);layout.add_theme_constant_override("separation",8)
	var head:=HBoxContainer.new();layout.add_child(head)
	var heading:=title(head,"СТУДИЯ МИРА","WORLD STUDIO",27);heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	language_button=button(head,"EN","RU",_switch_language);back_button=button(head,"Назад","Back",_close)
	var toolbar:=HBoxContainer.new();layout.add_child(toolbar)
	continent_button=button(toolbar,"Континент","Continent",load_preset.bind(CONTINENT))
	islands_button=button(toolbar,"Архипелаг","Islands",load_preset.bind(ISLANDS))
	open_button=button(toolbar,"Открыть пресет","Open preset",_choose.bind("load"))
	save_button=button(toolbar,"Сохранить пресет","Save preset",_choose.bind("preset"))
	var spacer:=Control.new();toolbar.add_child(spacer);spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	export_button=button(toolbar,"Экспорт папки","Export folder",_choose.bind("export"))
	validate_button=button(toolbar,"Проверить","Validate folder",_choose.bind("validate"))
	var split:=HBoxContainer.new();layout.add_child(split);split.size_flags_vertical=Control.SIZE_EXPAND_FILL;split.add_theme_constant_override("separation",14)
	var left:=VBoxContainer.new();split.add_child(left);left.custom_minimum_size.x=280
	title(left,"ПАРАМЕТРЫ","PARAMETERS")
	var sc:=ScrollContainer.new();left.add_child(sc);sc.size_flags_vertical=Control.SIZE_EXPAND_FILL;sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var settings:=VBoxContainer.new();sc.add_child(settings);settings.size_flags_horizontal=Control.SIZE_EXPAND_FILL;settings.add_theme_constant_override("separation",4)
	field(settings,"seed","Seed","Seed",0,1000000000)
	form_picker=picker(settings,"Форма суши","Landform");form_picker.add_item("Continent");form_picker.add_item("Archipelago");form_picker.item_selected.connect(_form_changed)
	field(settings,"width","Ширина","Width",32,128);field(settings,"height","Высота","Height",32,128)
	field(settings,"cell_m","Шаг, м","Grid, m",1,1000)
	field(settings,"island_centers","Центры островов","Island centers",1,6)
	field(settings,"relief_m","Рельеф, м","Relief, m",100,2400)
	field(settings,"sea_level_m","Уровень моря, м","Sea level, m",-2000,2000)
	field(settings,"land_bias_permille","Смещение суши, ‰","Land bias, ‰",-400,400)
	field(settings,"warmth_permille","Тепло, ‰","Warmth, ‰",0,1000)
	field(settings,"wetness_permille","Влага, ‰","Wetness, ‰",0,1000)
	field(settings,"river_min_catchment","Порог стока","Drainage limit",2,1024)
	field(settings,"display_min_catchment","Порог на карте","Display threshold",0,1024)
	field(settings,"max_grade_permille","Уклон дорог, ‰","Road grade, ‰",0,2000)
	drainage_picker=picker(settings,"Сток и дороги","Drainage policy");drainage_picker.add_item("Review");drainage_picker.add_item("Block")
	spec_info=Label.new();settings.add_child(spec_info);spec_info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	advanced_button=button(left,"Все параметры JSON","All parameters JSON",_advanced)
	generate_button=button(left,"Создать мир","Generate world",regenerate)
	generate_button.add_theme_font_size_override("font_size",17);generate_button.custom_minimum_size.y=38
	var right:=VBoxContainer.new();split.add_child(right);right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var top:=HBoxContainer.new();right.add_child(top)
	banner=Label.new();top.add_child(banner);banner.size_flags_horizontal=Control.SIZE_EXPAND_FILL;banner.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;banner.add_theme_font_size_override("font_size",17)
	stage_picker=OptionButton.new();top.add_child(stage_picker);stage_picker.fit_to_longest_item=false;stage_picker.custom_minimum_size.x=150
	stage_picker.add_item("Terrain");stage_picker.add_item("Sites");stage_picker.add_item("Corridors");stage_picker.item_selected.connect(_stage_changed)
	preview=TextureRect.new();right.add_child(preview);preview.size_flags_vertical=Control.SIZE_EXPAND_FILL;preview.custom_minimum_size=Vector2(320,180)
	preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	marker_overlay=Control.new();preview.add_child(marker_overlay)
	marker_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marker_overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
	marker_overlay.draw.connect(_draw_markers);preview.resized.connect(_refresh_markers)
	details=RichTextLabel.new();right.add_child(details);details.custom_minimum_size.y=106;details.bbcode_enabled=false;details.scroll_active=true;details.selection_enabled=true
	details.add_theme_font_size_override("normal_font_size",13)
	status=Label.new();layout.add_child(status);status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	notice=Label.new();layout.add_child(notice);notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;notice.add_theme_font_size_override("font_size",12);notice.add_theme_color_override("font_color",Color("#e4c793"))
	dialog=FileDialog.new();add_child(dialog);dialog.access=FileDialog.ACCESS_FILESYSTEM;dialog.use_native_dialog=false
	dialog.current_dir=ProjectSettings.globalize_path("res://");dialog.file_selected.connect(_file_selected);dialog.dir_selected.connect(_file_selected);dialog.canceled.connect(_cancel)
	advanced_dialog=ConfirmationDialog.new();add_child(advanced_dialog);advanced_dialog.title="Preset JSON";advanced_dialog.confirmed.connect(_apply_advanced)
	advanced_text=TextEdit.new();advanced_dialog.add_child(advanced_text);advanced_text.custom_minimum_size=Vector2(720,460);advanced_text.wrap_mode=TextEdit.LINE_WRAPPING_NONE
	_language();_exports()

func open_screen(language_ru:bool):
	ru=language_ru;_language()
	if not aspect_saved:
		active_window=get_window()
		saved_aspect=active_window.content_scale_aspect;aspect_saved=true
		active_window.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
	show()
	if source.is_empty():load_preset(CONTINENT)
	else:_render()
	generate_button.grab_focus()

func _close():
	action="";hide();_restore_aspect();close_requested.emit()

func _restore_aspect():
	if aspect_saved and is_instance_valid(active_window):active_window.content_scale_aspect=saved_aspect
	aspect_saved=false

func _exit_tree():
	_restore_aspect()

func _switch_language():
	ru=not ru;_language();_render()

func _language():
	for row in words:row[0].text=say(row[1],row[2])
	form_picker.set_item_text(0,say("Континент","Continent"));form_picker.set_item_text(1,say("Архипелаг","Archipelago"))
	drainage_picker.set_item_text(0,say("Проверка","Review"));drainage_picker.set_item_text(1,say("Запрет","Block"))
	for i in 3:stage_picker.set_item_text(i,say(["Рельеф","Площадки","Дороги"][i],["Terrain","Sites","Corridors"][i]))
	notice.text=say("Кандидаты, не утверждённые поселения и дороги. Экспорт локальный; пресет и координаты могут быть конфиденциальными.",
		"Candidates only, not approved roads or settlements. Local export retains preset data and coordinates; they may be sensitive.")
	advanced_dialog.title=say("Все параметры пресета JSON","All preset parameters JSON")
	advanced_dialog.get_ok_button().text=say("Применить","Apply")

func _exports():
	var disabled:bool=dirty or result.is_empty()
	save_button.disabled=disabled;export_button.disabled=disabled;validate_button.disabled=disabled

func _form_changed(index:int):
	if filling:return
	var centers:SpinBox=fields["island_centers"]
	centers.value=1 if index==0 else maxi(2,int(centers.value))

func _mark_dirty(_value:Variant=null):
	if filling:return
	dirty=true;result={};preview.texture=null;details.text="";_refresh_markers()
	banner.text=say("Параметры изменены","Parameters changed")
	status.text=say("Создай мир заново. Старый результат не экспортируется.","Regenerate. Old results cannot be exported.")
	_exports()

func populate(spec:Dictionary):
	filling=true
	for key in fields:
		var box:SpinBox=fields[key]
		if key=="display_min_catchment":box.value=int(spec.siting[key])
		elif key=="max_grade_permille":box.value=int(spec.corridors[key])
		else:box.value=int(spec.terrain[key])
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
		else:doc.terrain[key]=int(box.value)
	doc.terrain.landform="CONTINENT" if form_picker.selected==0 else "ARCHIPELAGO"
	doc.corridors.drainage_mode="REVIEW" if drainage_picker.selected==0 else "BLOCK"
	return doc

func _fail(message:String):
	dirty=true;result={};preview.texture=null;details.text="";_refresh_markers()
	banner.text=say("ОШИБКА / HOLD","ERROR / HOLD")
	status.text=say("Не создано. Исправь параметры и повтори: ","Not generated. Correct the source and retry: ")+message
	_exports()

func apply_source(spec:Variant)->bool:
	var built:=W.generate(spec)
	if not built.ok:_fail(str(built.error));return false
	source=built.preset;result=built;dirty=false;populate(source);_render();_exports()
	return not dirty

func load_preset(path:String)->bool:
	var read:=F.read_json(path)
	if not read.ok:_fail(str(read.error));return false
	return apply_source(read.value)

func regenerate():
	apply_source(current_spec())

func _advanced():
	if source.is_empty():return
	advanced_text.text=T.json_text(current_spec())
	advanced_dialog.popup_centered(Vector2i(780,540))

func _apply_advanced():
	var parser:=JSON.new()
	if parser.parse(advanced_text.text)!=OK:_fail(say("Неверный JSON: ","Invalid JSON: ")+parser.get_error_message());return
	apply_source(parser.data)

func _stage_changed(_unused:int):
	_render()

func stage_key()->String:
	return ["terrain","sites","corridors"][maxi(0,stage_picker.selected)]

func status_name(code:String)->String:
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

func _render():
	if not source.is_empty():
		var count:=0
		for req in source.siting.requests:count+=int(req.count)
		spec_info.text=say("%d площадок • %d фиксаций • %d пар дорог. Детали — JSON.","%d site slots • %d locks • %d route pairs. Details: JSON.")%[count,source.siting.locks.size(),source.corridors.routes.size()]
	if dirty or result.is_empty():return
	var t:Dictionary=result.terrain;var s:Dictionary=result.siting.summary;var c:Dictionary=result.corridors.summary
	banner.text=say("Площадки %d/%d | пути %d/%d | HOLD: точек %d, путей %d","Sites %d/%d | paths %d/%d | HOLD: sites %d, paths %d")%[s.valid_candidates,s.requested_sites,c.geometric_candidates,c.requested_routes,s.unmet_sites,c.held_routes]
	banner.add_theme_color_override("font_color",Color("#f2a66d") if c.status=="HOLD" else Color("#d7e8b7"))
	status.text=say("Кандидатный граф: %d компоненты; %d пар общих узлов без перекрёстка. Пресет: %s.",
		"Candidate graph: %d components; %d shared-sample pairs without a junction. Preset: %s.")%[c.candidate_component_count,c.undeclared_contact_pairs,source.id]
	var raster:=Image.new();var stage:=stage_key()
	if raster.load_svg_from_string(W.svg(result,stage),1.0)!=OK:_fail(say("Не удалось создать карту.","Map render failed."));return
	var w:int=t.parameters.width;var h:int=t.parameters.height;var scale:=minf(790.0/float(w),510.0/float(h))
	var crop:=Rect2i(16,72,ceili(float(w)*scale)+24,ceili(float(h)*scale)+24)
	preview.texture=ImageTexture.create_from_image(raster.get_region(crop));_refresh_markers()
	var lines:=PackedStringArray([])
	if stage=="terrain":
		lines.append(say("Суша: %d | море: %d | массивы суши: %d","Land: %d | sea: %d | land masses: %d")%[t.summary.land_samples,t.summary.sea_samples,t.summary.land_components_cardinal])
		lines.append(say("Высота: %d..%d м; полный сток: %d сегментов, не объём воды.","Height: %d..%d m; full drainage: %d segments, not water volume.")%[t.summary.minimum_height_m,t.summary.maximum_height_m,t.summary.river_edge_count])
		lines.append(say("Порог показа стока применяется только к площадкам и дорогам.","Drainage display threshold applies only to sites and corridors."))
		lines.append(say("Синий: море • песочный: берег • светло-зелёный: луг • тёмно-зелёный: лес • охра: сухая степь • серый: горы • белый: снег","Blue: sea • tan: coast • light green: grassland • dark green: woodland • ochre: dryland • gray: mountain • white: snow"))
	elif stage=="sites":
		lines.append(say("Золото: кандидат • зелёный: фиксация • красный: HOLD","Gold: candidate • green: locked • red: HOLD"))
		for row in result.siting.sites:lines.append("#%d %s | %s"%[marker_number(row.site_id),row.site_id,status_name(row.status)])
	else:
		lines.append(say("Светлый: кандидат • пунктир: HOLD • без линии: нет пути","Cream: candidate • dashed: HOLD • no line: no path"))
		for row in result.corridors.routes:
			var length:String="" if row.horizontal_length_m==null else " | %d m"%row.horizontal_length_m
			lines.append("#%d–#%d %s | %s%s"%[marker_number(row.from_site_id),marker_number(row.to_site_id),row.route_id,status_name(row.status),length])
	details.text="\n".join(lines)

func marker_rows()->Array:
	var rows:Array=[]
	if dirty or result.is_empty() or preview.texture==null or stage_key()=="terrain":return rows
	var t:Dictionary=result.terrain
	var w:int=t.parameters.width;var h:int=t.parameters.height
	var scale:float=minf(790.0/float(w),510.0/float(h))
	var texture_size:Vector2=preview.texture.get_size()
	if texture_size.x<=0 or texture_size.y<=0:return rows
	var factor:float=minf(preview.size.x/texture_size.x,preview.size.y/texture_size.y)
	var offset:Vector2=(preview.size-texture_size*factor)*0.5
	for i in result.siting.sites.size():
		var row:Dictionary=result.siting.sites[i]
		if row.sample_xz==null:continue
		var q:=Vector2(28+(float(row.sample_xz[0])+0.5)*scale-16,84+(float(row.sample_xz[1])+0.5)*scale-72)
		var color:Color=Color("#f4d17d") if row.status=="GENERATED_CANDIDATE" else (Color("#83d8b6") if row.status=="LOCKED_CANDIDATE" else Color("#e58976"))
		rows.append({"number":i+1,"site_id":row.site_id,"center":offset+q*factor,"color":color})
	return rows

func _draw_markers():
	var font:Font=marker_overlay.get_theme_default_font()
	for marker in marker_rows():
		var center:Vector2=marker.center
		marker_overlay.draw_circle(center,10.5,Color("#23312b"))
		marker_overlay.draw_circle(center,9.0,marker.color)
		var label:String=str(marker.number)
		var width:float=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
		var baseline:float=(font.get_ascent(12)-font.get_descent(12))*0.5
		marker_overlay.draw_string(font,center+Vector2(-width*0.5,baseline),label,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#1c3029"))

func _refresh_markers():
	if is_instance_valid(marker_overlay):marker_overlay.queue_redraw()

func marker_number(site_id:String)->int:
	for i in result.siting.sites.size():
		if result.siting.sites[i].site_id==site_id:return i+1
	return 0

func _choose(kind:String):
	if kind!="load" and (dirty or result.is_empty()):return
	action=kind;dialog.clear_filters()
	if kind=="load":
		dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE;dialog.add_filter("*.json","World studio preset")
		dialog.title=say("Открыть пресет","Open preset")
	elif kind=="preset":
		dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE;dialog.add_filter("*.json","World studio preset");dialog.current_file=source.id+".json"
		dialog.title=say("Новый JSON пресет","New JSON preset")
	elif kind=="export":
		dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE;dialog.current_file=source.id+"-world"
		dialog.title=say("Имя новой папки экспорта","Name of new export folder")
	else:
		dialog.file_mode=FileDialog.FILE_MODE_OPEN_DIR;dialog.title=say("Папка экспорта для проверки","Export folder to validate")
	dialog.popup_centered_ratio(0.78)

func _cancel():action=""

func _file_selected(path:String):
	var kind:String=action;action=""
	if kind=="load":load_preset(path);return
	if dirty or result.is_empty():return
	var answer:Dictionary={}
	match kind:
		"preset":answer=W.write_preset(path,source)
		"export":answer=W.export_folder(source,path)
		"validate":answer=W.validate_folder(source,path)
		_:return
	if answer.ok:status.text=say("Готово: ","Done: ")+kind+" | "+path.get_file()
	else:status.text=say("Отказ: ","Refused: ")+str(answer.error)
