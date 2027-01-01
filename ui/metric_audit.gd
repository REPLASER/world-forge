extends PanelContainer
## Local read-only metric inspector. This screen never mutates the workbench.
signal close_requested
const M=preload("res://core/metric.gd")
const DEMO:="res://examples/metric.complex_reserves.json"
const ROAD_DEMO:="res://examples/metric.road_network.json"
var ru:=true
var active_path:=""
var source:Dictionary={}
var report:Dictionary={}
var action:=""
var confirmed_hash:=""
var title_label:Label
var file_label:Label
var banner:Label
var caption:Label
var notice:Label
var details:RichTextLabel
var preview:TextureRect
var open_button:Button
var demo_button:Button
var road_demo_button:Button
var report_button:Button
var svg_button:Button
var language_button:Button
var back_button:Button
var dialog:FileDialog
var warning:ConfirmationDialog

func _ready():
	mouse_filter=Control.MOUSE_FILTER_STOP
	var paper:=StyleBoxFlat.new()
	paper.bg_color=Color("#202d29")
	add_theme_stylebox_override("panel",paper)
	var margins:=MarginContainer.new()
	add_child(margins)
	for side in ["left","right","top","bottom"]:margins.add_theme_constant_override("margin_"+side,20)
	var layout:=VBoxContainer.new()
	layout.add_theme_constant_override("separation",10)
	margins.add_child(layout)
	var header:=HBoxContainer.new()
	layout.add_child(header)
	title_label=Label.new()
	title_label.add_theme_font_size_override("font_size",25)
	title_label.add_theme_color_override("font_color",Color("#efd395"))
	title_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(title_label)
	language_button=make_button(header,_switch_language)
	back_button=make_button(header,_close)
	var actions:=HBoxContainer.new()
	layout.add_child(actions)
	open_button=make_button(actions,_open_file)
	demo_button=make_button(actions,load_metric.bind(DEMO))
	road_demo_button=make_button(actions,load_metric.bind(ROAD_DEMO))
	var gap:=Control.new()
	gap.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	actions.add_child(gap)
	report_button=make_button(actions,_request_report)
	svg_button=make_button(actions,_choose_save.bind("svg"))
	file_label=Label.new()
	file_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(file_label)
	banner=Label.new()
	banner.add_theme_font_size_override("font_size",18)
	banner.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(banner)
	var split:=HBoxContainer.new()
	split.size_flags_vertical=Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation",16)
	layout.add_child(split)
	var left:=VBoxContainer.new()
	left.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio=1.25
	split.add_child(left)
	preview=TextureRect.new()
	preview.custom_minimum_size=Vector2(340,230)
	preview.size_flags_vertical=Control.SIZE_EXPAND_FILL
	preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	left.add_child(preview)
	caption=Label.new()
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_size_override("font_size",12)
	left.add_child(caption)
	details=RichTextLabel.new()
	details.bbcode_enabled=false
	details.fit_content=false
	details.scroll_active=true
	details.selection_enabled=true
	details.custom_minimum_size.x=340
	details.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	details.size_flags_vertical=Control.SIZE_EXPAND_FILL
	split.add_child(details)
	notice=Label.new()
	notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	notice.add_theme_color_override("font_color",Color("#e7cc99"))
	layout.add_child(notice)
	dialog=FileDialog.new()
	dialog.access=FileDialog.ACCESS_FILESYSTEM
	dialog.use_native_dialog=false
	dialog.current_dir=ProjectSettings.globalize_path("res://examples")
	dialog.file_selected.connect(_file_selected)
	dialog.canceled.connect(_dialog_cancelled)
	add_child(dialog)
	warning=ConfirmationDialog.new()
	warning.dialog_autowrap=true
	warning.confirmed.connect(_confirm_report)
	warning.canceled.connect(_warning_cancelled)
	add_child(warning)
	_apply_language()
	_set_exports()

func make_button(parent:Control,callback:Callable)->Button:
	var b:=Button.new()
	parent.add_child(b)
	b.pressed.connect(callback)
	return b

func say(first:String,second:String)->String:
	return first if ru else second

func open_screen(language_ru:bool):
	ru=language_ru
	_apply_language()
	show()
	if report.is_empty():load_metric(DEMO)
	else:_render_details()
	open_button.grab_focus()

func _close():
	action=""
	confirmed_hash=""
	hide()
	close_requested.emit()

func _switch_language():
	ru=not ru
	_apply_language()
	if not report.is_empty():_render_details()

func _apply_language():
	title_label.text=say("ПРОВЕРКА ПЛАНИРОВКИ","METRIC SITE AUDIT")
	open_button.text=say("Открыть JSON","Open JSON")
	demo_button.text=say("Демо: резервы","Demo: reserves")
	road_demo_button.text=say("Демо: дороги","Demo: roads")
	report_button.text=say("Сохранить отчёт","Save report")
	svg_button.text=say("Сохранить SVG","Save SVG")
	language_button.text="EN" if ru else "RU"
	back_button.text=say("Назад","Back")
	caption.text=say("Проектная геометрия. Золото — порог, голубой — дверь. Подписи и подробности доступны справа и в SVG.",
		"Design geometry. Gold = threshold, blue = door. Labels and details are at right and in the SVG.")
	notice.text=say("Только локальная проверка. Физический проход, права и работа служб не подтверждаются.",
		"Local design audit only. Physical access, rights and operating services are not verified.")
	if report.is_empty():
		file_label.text=say("Выбери исходный метрический JSON.","Choose a metric source JSON.")
	if not report.is_empty() and report.schema in ["wf.metric_site.result.v3","wf.metric_site.result.v4"]:
		var tag:String="v4" if report.schema=="wf.metric_site.result.v4" else "v3"
		notice.text=say("Внимание: JSON-отчёт %s включает полный исходный файл. Не публикуй отчёт приватной карты.","Privacy: %s JSON report includes the complete original source. Do not share a report of private input.")%tag
		if source.data.schema=="wf.metric_site.v4":
			caption.text=say("Зелёная точка — заданная связь; янтарное кольцо — HOLD; пунктирный исходный путь не ребро графа.","Green dot: declared junction; amber ring: HOLD; dashed source paths are not graph edges.")


func has_original_bytes()->bool:
	return not report.is_empty() and source.data.schema in ["wf.metric_site.v3","wf.metric_site.v4"]

func _set_exports():
	report_button.disabled=report.is_empty()
	svg_button.disabled=report.is_empty()

func _error_text(message:String):
	banner.text=message
	banner.add_theme_color_override("font_color",Color("#f8a499"))

func _clear_result(message:String):
	active_path=""
	source.clear()
	report.clear()
	confirmed_hash=""
	details.text=""
	preview.texture=null
	_apply_language()
	_set_exports()
	_error_text(message)

func load_metric(path:String)->bool:
	var loaded:=M.read_source(path)
	if not loaded.ok:
		_clear_result(say("Не удалось прочитать источник: ","Cannot read source: ")+str(loaded.error))
		return false
	var result:=M.analyze_source(loaded)
	if not result.ok:
		_clear_result(say("Источник не принят: ","Source refused: ")+str(result.error))
		return false
	source=loaded
	report=result.value
	active_path=path
	confirmed_hash=""
	_apply_language()
	_render_details()
	_set_exports()
	return true

func _state(code:String)->String:
	if not ru:return code
	var names:Dictionary={"HOLD":"HOLD · не подтверждено","CONFLICT":"CONFLICT · конфликт","PASS_DESIGN_ONLY":"PASS · только проект",
		"CONNECTED_DESIGN":"связан по исходной схеме","CONNECTED":"связан проектно","HOLD_CANDIDATE_ONLY":"только геометрический кандидат",
		"DECLARED_OFF_BOUNDARY":"задан вне контура","DECLARED_ON_BOUNDARY":"задан на контуре",
		"ALIGNED_DESIGN":"точка на границе, проектная","HOLD_UNKNOWN":"неизвестно","HOLD_NO_EVIDENCE":"нет независимого наблюдения",
		"PROVIDED_UNVERIFIED":"ссылка дана, не проверена","HOLD_DISTINCT_POINTS_NO_LINK":"точки различны, связь не задана",
		"COLOCATED_DESIGN_ONLY":"совпадают только проектно","ERROR_OFF_BOUNDARY":"ошибка: вне границы","ERROR":"ошибка"}
	return str(names.get(code,code))

func _render_details():
	file_label.text=active_path.get_file()+"  |  "+str(report.site_id)+"  |  "+str(source.data.schema)
	banner.text=_state(str(report.status))+say("  |  Ошибки: %d  |  Не подтверждено: %d","  |  Errors: %d  |  Holds: %d")%[report.errors,report.holds]
	banner.add_theme_color_override("font_color",Color("#fca79d") if report.errors>0 else (Color("#f2cb80") if report.holds>0 else Color("#b3e1b8")))
	var lines:=PackedStringArray([say("ИСХОДНИК · без изменений","SOURCE · unchanged"),
		"SHA-256: "+str(report.source_sha256),say("Физический доступ / права / услуги: не подтверждены.","Physical access / rights / service: not verified.")])
	var provenance:bool=source.data.schema!="wf.metric_site.v1"
	if has_original_bytes():
		lines.append(say("Кольца в отчёте: разобранная Godot геометрия; исходные байты сохранены отдельно.","Report rings: Godot-parsed geometry; original bytes preserved separately."))
	if not provenance:lines.append(say("v1: заявленная дверь; формат не различает порог и отдельное доказательство.","v1: declared door; this schema does not distinguish threshold and independent evidence."))
	if source.data.schema=="wf.metric_site.v4":
		lines.append(say("Дороги: %d · явные связи: %d · исходные пути вне графа: %d","Roads: %d · declared graph joins: %d · source paths outside graph: %d")%[report.roads.size(),report.junctions.filter(func(j):return j.graph_edge).size(),report.source_routes.size()])
	lines.append("")
	lines.append(say("РОЛИ · план / есть / подход / дверь","ROLES · planned / existing / approach / door"))
	for row in report.roles:
		if provenance:
			lines.append("%s: %s / %d / %d / %d  |  "%[row.role,str(row.planned),row.existing_declared,row.named_approaches_connected,row.aligned_design_boundary_doors]+say("физ. 0","physical 0"))
		else:
			lines.append("%s: %s / %d / %d"%[row.role,str(row.planned),row.existing_declared,row.connected_design])
	lines.append("")
	lines.append(say("ДИАГНОСТИКА · коды и объекты","DIAGNOSTICS · codes and objects"))
	var shown:=0
	for row in report.diagnostics:
		if shown>=60:break
		shown+=1
		lines.append("%s  %s  %s"%[row.level,row.code,", ".join(PackedStringArray(row.ids))])
		lines.append("  "+str(row.detail))
	if report.diagnostics.size()>shown:lines.append(say("Остальные диагностики — в полном JSON-отчёте.","Remaining diagnostics are in the full JSON report."))
	if source.data.schema=="wf.metric_site.v4":
		lines.append("")
		lines.append(say("ИСХОДНЫЕ ДОРОГИ · ID / статус / слой","SOURCE ROADS · ID / status / layer"))
		for row in report.roads:
			lines.append(str(row.source_id)+" · "+str(row.status)+" · "+str(row.elevation_layer))
		lines.append(say("Связи и исходные пути","Junctions and source paths"))
		for j in report.junctions:
			lines.append("%s [%d] → %s [%d] · %s"%[j.source_road_a,j.vertex_a,j.source_road_b,j.vertex_b,j.status])
		for row in report.source_routes:lines.append(str(row.source_id)+" · "+str(row.status))
	lines.append("")
	lines.append(say("ПОСТРОЙКИ И ДОСТУП","BUILDINGS AND ACCESS"))
	shown=0
	for row in report.buildings:
		if shown>=40:break
		shown+=1
		lines.append(str(row.id)+" · "+str(row.role)+" · "+_state(str(row.status)))
		if provenance:
			lines.append("  "+say("Порог: ","Threshold: ")+_state(str(row.threshold_status))+"  |  "+say("Дверь: ","Door: ")+_state(str(row.boundary_door_status)))
			lines.append("  "+say("Подход: ","Approach: ")+_state(str(row.approach_status))+"  |  "+say("Связь порог-дверь: ","Threshold-door: ")+_state(str(row.threshold_door_link_status)))
			lines.append("  "+say("Физическое наблюдение: ","Physical observation: ")+_state(str(row.physical_evidence_status))+"  |  "+say("не проверено","not verified"))
			if source.data.schema=="wf.metric_site.v4" and row.source_access!=null:
				lines.append("  "+say("Исходная дорога / путь: ","Source road / path: ")+str(row.source_access.source_road_id)+" / "+str(row.source_access.source_path_id)+" · "+str(row.source_access.source_state))
		else:lines.append("  "+say("Проектная дорога: ","Design road: ")+str(row.road))
	if report.buildings.size()>shown:lines.append(say("Остальные записи — в полном JSON-отчёте.","Remaining buildings are in the full JSON report."))
	details.text="\n".join(lines)
	details.scroll_to_line(0)
	var raster:=Image.new()
	var code:=raster.load_svg_from_string(M.svg_text(source.data,report),1.0)
	if code==OK:
		# Existing SVG text labels are not guaranteed in Godot rasterization.
		# Only crop the diagnostic drawing area; details remain live at right.
		var region:=raster.get_region(Rect2i(0,0,mini(740,raster.get_width()),raster.get_height()))
		preview.texture=ImageTexture.create_from_image(region)
	else:
		preview.texture=null
		caption.text=say("Предпросмотр недоступен. Отчёт и SVG можно сохранить.","Preview unavailable; JSON report and SVG can still be saved.")

func _open_file():
	confirmed_hash=""
	action="open"
	dialog.title=say("Открыть метрический источник","Open metric source")
	dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	dialog.filters=PackedStringArray(["*.json ; JSON"])
	dialog.current_file=""
	dialog.popup_centered(Vector2i(760,520))

func _request_report():
	if report.is_empty():return
	confirmed_hash=""
	if has_original_bytes():
		var tag:String="v4" if source.data.schema=="wf.metric_site.v4" else "v3"
		warning.title=say("Отчёт содержит полный исходник","Full source is included")
		warning.dialog_text=say("JSON-отчёт %s хранит точную копию всех байтов исходной карты, включая приватные координаты. Не делись им без проверки содержимого. Сохранить локально?",
			"The %s JSON report contains an exact copy of all original map bytes, including private coordinates. Do not share it without checking its contents. Save locally?")%tag
		warning.ok_button_text=say("Сохранить локально","Save locally")
		warning.cancel_button_text=say("Отмена","Cancel")
		warning.popup_centered(Vector2i(520,230))
	else:_choose_save("report")

func _confirm_report():
	if not has_original_bytes():return
	confirmed_hash=source.sha256
	_choose_save("report")

func _warning_cancelled():
	confirmed_hash=""
	action=""

func _choose_save(kind:String):
	if report.is_empty():return
	if kind=="report" and has_original_bytes() and confirmed_hash!=source.sha256:return
	action=kind
	dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE
	dialog.title=say("Сохранить локально без перезаписи","Save locally without replacing files")
	dialog.filters=PackedStringArray(["*.json ; JSON report"] if kind=="report" else ["*.svg ; SVG preview"])
	dialog.current_file="metric-report.json" if kind=="report" else "metric-preview.svg"
	dialog.popup_centered(Vector2i(760,520))

func _dialog_cancelled():
	action=""
	confirmed_hash=""

func _file_selected(path:String):
	var selected:String=action
	action=""
	if selected=="open":load_metric(path)
	elif selected=="report" or selected=="svg":save_output(path,selected)

func save_output(path:String,kind:String)->bool:
	if report.is_empty() or not (kind in ["report","svg"]):return false
	if kind=="report" and has_original_bytes() and confirmed_hash!=source.sha256:
		var tag:String="v4" if source.data.schema=="wf.metric_site.v4" else "v3"
		_error_text(say("Для JSON %s требуется подтверждение копии исходника.","Confirm the embedded-source warning before saving %s JSON.")%tag)
		return false
	confirmed_hash=""
	if FileAccess.file_exists(path):
		_error_text(say("Файл уже существует. Выбери другое имя.","File exists. Choose a new filename."))
		return false
	var current:=M.read_source(active_path)
	if not current.ok or current.sha256!=source.sha256:
		_clear_result(say("Исходник изменился или исчез. Открой его повторно.","Source changed or disappeared. Reopen it."))
		return false
	var verified:=M.audit_source(current,report)
	if not verified.ok:
		_clear_result(say("Точная перепроверка не пройдена: ","Exact replay failed: ")+str(verified.error))
		return false
	var saved:Dictionary=M.write_report(path,report) if kind=="report" else M.write_svg(path,current.data,report)
	if not saved.ok:
		_error_text(say("Не сохранено: ","Not saved: ")+str(saved.error))
		return false
	_render_details()
	banner.text+=say("  |  Сохранено: ","  |  Saved: ")+path.get_file()
	return true
