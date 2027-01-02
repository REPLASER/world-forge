extends Control
## Standalone design-time quantities. No map, world or author-state mutation.
signal home_requested(language_ru:bool)
const P=preload("res://ui/studio_theme.gd")
const F=preload("res://core/forge.gd")
const V=preload("res://core/ruleset.gd")
const T=preload("res://core/terrain.gd")
const TYPED=preload("res://core/typed_plan.gd")
const Result=preload("res://ui/typed_result_view.gd")
const DEMOS={"fantasy":["res://examples/ruleset.fantasy.json","res://examples/typed-plan.fantasy.json"],"orbital":["res://examples/ruleset.orbital.json","res://examples/typed-plan.orbital.json"]}
var ru:=true
var words:Array=[]
var backdrop:PanelContainer
var layout:VBoxContainer
var header:HBoxContainer
var home_button:Button
var language_button:Button
var fantasy_button:Button
var orbital_button:Button
var rules_button:Button
var scenario_button:Button
var calculate_button:Button
var save_button:Button
var rules_name:Label
var scenario_name:Label
var status:Label
var notice:Label
var footer:Label
var empty:PanelContainer
var result_view
var dialog:FileDialog
var dialog_kind:=""
var rules_path:=""
var scenario_path:=""
var demo:=""
var validated:Dictionary={}
var report:Dictionary={}
var state:="empty"
var error_text:=""
var saved_name:=""

func say(a:String,b:String)->String:return a if ru else b

func bind_text(c:Control,a:String,b:String):
	words.append([c,a,b]);c.text=say(a,b)

func label(parent:Control,a:String,b:String,points:int=15,muted:bool=false)->Label:
	var item:=Label.new();parent.add_child(item);bind_text(item,a,b)
	item.add_theme_font_size_override("font_size",points);item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if muted:item.add_theme_color_override("font_color",P.MUTED)
	return item

func button(parent:Control,a:String,b:String,callback:Callable,primary:bool=false)->Button:
	var item:=Button.new();parent.add_child(item);bind_text(item,a,b)
	item.custom_minimum_size.y=38;item.pressed.connect(callback)
	if primary:item.theme_type_variation="PrimaryButton"
	return item

func _ready():
	backdrop=PanelContainer.new();add_child(backdrop);backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.theme=P.make()
	backdrop.add_theme_stylebox_override("panel",P.box(P.BG,P.BG,0,0,0))
	var margin:=MarginContainer.new();backdrop.add_child(margin)
	for side in ["left","top","right","bottom"]:margin.add_theme_constant_override("margin_"+side,22)
	layout=VBoxContainer.new();margin.add_child(layout);layout.add_theme_constant_override("separation",9)
	header=HBoxContainer.new();layout.add_child(header);header.add_theme_constant_override("separation",12)
	home_button=button(header,"← На главную","← Home",_back)
	var heading:=label(header,"Ресурсы и работы","Resources & work",26)
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL;heading.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	heading.add_theme_color_override("font_color",P.GOLD)
	language_button=button(header,"EN","РУС",_toggle_language);language_button.custom_minimum_size.x=58
	var panel:=PanelContainer.new();layout.add_child(panel);panel.add_theme_stylebox_override("panel",P.box(P.PANEL,P.STROKE,1,8,10))
	var inputs:=VBoxContainer.new();panel.add_child(inputs);inputs.add_theme_constant_override("separation",6)
	var actions:=HBoxContainer.new();inputs.add_child(actions);actions.add_theme_constant_override("separation",8)
	var caption:=label(actions,"Примеры","Examples",14,true);caption.size_flags_vertical=Control.SIZE_SHRINK_CENTER;caption.autowrap_mode=TextServer.AUTOWRAP_OFF
	fantasy_button=button(actions,"Фэнтези: мастерская","Fantasy: workshop",_select_demo.bind("fantasy"))
	orbital_button=button(actions,"Космос: станция","Sci-fi: station",_select_demo.bind("orbital"))
	var stretch:=Control.new();actions.add_child(stretch);stretch.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	calculate_button=button(actions,"Рассчитать","Calculate",calculate,true)
	save_button=button(actions,"Сохранить JSON…","Save JSON…",_choose.bind("save"))
	var files:=HBoxContainer.new();inputs.add_child(files);files.add_theme_constant_override("separation",16)
	var first:=make_input(files,"1. Правила (.json)","1. Rules (.json)","rules")
	rules_name=first.name;rules_button=first.button
	var second:=make_input(files,"2. Сценарий (.json)","2. Scenario (.json)","scenario")
	scenario_name=second.name;scenario_button=second.button
	status=label(layout,"","",19);status.add_theme_color_override("font_color",P.TEXT)
	notice=label(layout,"","",14,true)
	empty=PanelContainer.new();layout.add_child(empty);empty.size_flags_vertical=Control.SIZE_EXPAND_FILL
	empty.add_theme_stylebox_override("panel",P.box(P.PANEL,P.STROKE.darkened(.3),1,8,22))
	var center:=CenterContainer.new();empty.add_child(center)
	var intro:=VBoxContainer.new();center.add_child(intro);intro.custom_minimum_size.x=480;intro.add_theme_constant_override("separation",14)
	var empty_title:=label(intro,"Проверь, хватит ли ресурсов","Will your resources cover the plan?",25);empty_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var a:=label(intro,"1. Выбери пару примеров или два своих JSON-файла.\n2. Нажми «Рассчитать»: увидишь дефицит, запасы и ограничения работ.\n3. Сохрани проверенный отчёт в новый файл.","1. Choose a sample pair or your own two JSON files.\n2. Calculate: see shortages, stocks and work limits.\n3. Save the verified report to a new file.",16,true);a.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	result_view=Result.new();layout.add_child(result_view)
	footer=label(layout,"Только последовательный план. География, перевозки и фактические услуги не моделируются. Файлы остаются на ПК.",
		"Serial plan only. Geography, transport and actual services are not modeled. Files stay on your computer.",14,true)
	dialog=FileDialog.new();add_child(dialog);dialog.theme=P.make()
	dialog.access=FileDialog.ACCESS_FILESYSTEM;dialog.use_native_dialog=false
	dialog.file_selected.connect(_file_selected);dialog.canceled.connect(_cancel_dialog)
	var documents:=OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	dialog.current_dir=documents if DirAccess.dir_exists_absolute(documents) else ProjectSettings.globalize_path("res://")
	refresh()

func make_input(parent:Control,a:String,b:String,kind:String)->Dictionary:
	var section:=HBoxContainer.new();parent.add_child(section);section.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var stack:=VBoxContainer.new();section.add_child(stack);stack.size_flags_horizontal=Control.SIZE_EXPAND_FILL;stack.add_theme_constant_override("separation",2)
	var cap:=label(stack,a,b,13,true);cap.autowrap_mode=TextServer.AUTOWRAP_OFF
	var selected:=Label.new();stack.add_child(selected);selected.clip_text=true;selected.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	selected.add_theme_font_size_override("font_size",15)
	var pick:=button(section,"Выбрать…","Choose…",_choose.bind(kind))
	pick.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	return {"name":selected,"button":pick}

func enter(language_ru:bool):
	ru=language_ru
	if not validated.is_empty():current_pair()
	refresh();fantasy_button.grab_focus()

func _toggle_language():
	ru=not ru;refresh()

func _back():
	if dialog.visible:return
	home_requested.emit(ru)

func _select_demo(kind:String):
	if not DEMOS.has(kind) or dialog.visible:return
	rules_path=DEMOS[kind][0];scenario_path=DEMOS[kind][1]
	validate_selection()

func demo_kind()->String:
	for k in DEMOS:
		if rules_path==DEMOS[k][0] and scenario_path==DEMOS[k][1]:return k
	return ""

func local_json(path:String)->bool:
	return path.is_absolute_path() and not path.begins_with("res://") and not path.begins_with("user://") and path.get_extension().to_lower()=="json"

func read_pair()->Dictionary:
	if rules_path.is_empty() or scenario_path.is_empty():return F.issue("Select both JSON files.")
	if not (local_json(rules_path) or rules_path in [DEMOS.fantasy[0],DEMOS.orbital[0]]) or not (local_json(scenario_path) or scenario_path in [DEMOS.fantasy[1],DEMOS.orbital[1]]):return F.issue("Choose local JSON files or an exact built-in pair.")
	var rules:=F.read_json(rules_path)
	if not rules.ok:return F.issue("Rules: "+rules.error)
	var scenario:=F.read_json(scenario_path)
	if not scenario.ok:return F.issue("Scenario: "+scenario.error)
	var checked:=V.checked(rules.value)
	if not checked.ok:return checked
	var plan:=TYPED.checked_scenario(rules.value,checked.value,scenario.value)
	if not plan.ok:return plan
	return {"ok":true,"rules":rules.value,"scenario":scenario.value,"rules_sha":T.json_text(rules.value).sha256_text(),"scenario_sha":T.json_text(scenario.value).sha256_text()}

func same_pair(a:Dictionary,b:Dictionary)->bool:
	return a.get("ok",false) and b.get("ok",false) and a.rules_sha==b.rules_sha and a.scenario_sha==b.scenario_sha

func invalidate():
	report={};saved_name="";error_text="";validated={}

func validate_selection():
	invalidate();demo=demo_kind()
	if rules_path.is_empty() or scenario_path.is_empty():state="empty"
	else:
		var pair:=read_pair()
		if pair.ok:validated=pair;state="ready"
		else:state="refused";error_text=pair.error
	refresh()

func current_pair()->bool:
	var pair:=read_pair()
	if same_pair(validated,pair):return true
	invalidate()
	if pair.ok:validated=pair;state="changed"
	else:state="refused";error_text=pair.error
	refresh();return false

func calculate():
	if validated.is_empty() or dialog.visible:return
	if not current_pair():return
	report={};saved_name="";error_text=""
	var solved:=TYPED.solve(validated.rules,validated.scenario)
	if not solved.ok:state="refused";error_text=solved.error;refresh();return
	var audited:=TYPED.audit(validated.rules,validated.scenario,solved.value)
	if not audited.ok:state="refused";error_text=audited.error;refresh();return
	report=solved.value;state="result";refresh()

func _choose(kind:String):
	if dialog.visible:return
	if kind=="save":
		if report.is_empty() or not current_pair():return
		dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE;dialog.title=say("Новый локальный отчёт","New local report")
		dialog.current_file=str(report.ruleset_id)+"-typed-plan.json"
	else:
		dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
		dialog.title=say("Файл правил","Rules file") if kind=="rules" else say("Файл сценария","Scenario file")
	dialog_kind=kind
	dialog.clear_filters();dialog.add_filter("*.json","JSON")
	dialog.popup_centered_ratio(.76)

func restore_focus(kind:String):
	# Re-shape local button captions after the embedded file picker closes.
	# On the compatibility renderer a resized dialog can invalidate cached glyphs
	# while unchanged text setters do not rebuild the button text layout.
	if not dialog.visible:
		for pair in words:
			if pair[0] is Button:
				var item:Button=pair[0];var caption:String=say(pair[1],pair[2])
				item.text="";item.text=caption
	match kind:
		"rules":rules_button.grab_focus()
		"scenario":scenario_button.grab_focus()
		"save":
			if not save_button.disabled:save_button.grab_focus()
			else:calculate_button.grab_focus()

func _cancel_dialog():
	var previous:=dialog_kind;dialog_kind="";restore_focus.call_deferred(previous)

func _file_selected(path:String):
	var kind:=dialog_kind;dialog_kind=""
	if kind=="save":
		save_report(path)
	elif kind in ["rules","scenario"]:
		if kind=="rules":rules_path=path
		else:scenario_path=path
		if local_json(path):validate_selection()
		else:
			invalidate();demo="";state="refused";error_text="Choose a local .json file.";refresh()
	restore_focus.call_deferred(kind)

func save_report(path:String):
	if report.is_empty() or not current_pair():return
	if not local_json(path):
		state="save_refused";error_text="Use a new local .json output file.";refresh();return
	var audited:=TYPED.audit(validated.rules,validated.scenario,report)
	if not audited.ok:
		invalidate();state="refused";error_text=audited.error;refresh();return
	var body:String=T.json_text(report)
	var answer:=F.issue("Review output exceeds the existing 2 MiB reader limit.") if body.to_utf8_buffer().size()>F.MAX_BYTES else T.write_new(path,"json",body)
	if answer.ok:state="saved";saved_name=path.get_file();error_text=""
	else:state="save_refused";error_text=answer.error;saved_name=""
	refresh()

func refresh():
	if not is_instance_valid(layout):return
	for pair in words:pair[0].text=say(pair[1],pair[2])
	rules_name.text=say("Файл не выбран","No file selected") if rules_path.is_empty() else rules_path.get_file()
	scenario_name.text=say("Файл не выбран","No file selected") if scenario_path.is_empty() else scenario_path.get_file()
	rules_name.tooltip_text=rules_path;scenario_name.tooltip_text=scenario_path
	fantasy_button.disabled=false;orbital_button.disabled=false
	calculate_button.disabled=validated.is_empty();save_button.disabled=report.is_empty()
	status.add_theme_color_override("font_color",P.TEXT)
	notice.add_theme_color_override("font_color",P.MUTED)
	notice.text=""
	if not report.is_empty():
		var held:bool=report.status=="HOLD"
		status.text=say("Есть ограничения · HOLD","Review needed · HOLD") if held else say("Без отмеченных ограничений · Только план","No marked limits · Design only")
		status.add_theme_color_override("font_color",Result.HOLD if held else Result.OK_COLOR)
		notice.text=say("Баланс учтён. Это расчёт по объявленным данным, не результат реального производства.","Balances accounted. This is a plan from declared data, not actual production.")
		if not demo.is_empty():notice.text=say("Учебный синтетический пример · ","Synthetic sample · ")+notice.text
		if state=="saved":notice.text=say("Отчёт сохранён: ","Report saved: ")+saved_name+" · "+notice.text
		elif state=="save_refused":notice.text=say("Сохранение отклонено: ","Save refused: ")+error_text;notice.add_theme_color_override("font_color",Result.HOLD)
		result_view.set_result(report,ru,demo)
		empty.hide()
	else:
		result_view.set_result({},ru,demo)
		empty.show()
		match state:
			"ready":
				status.text=say("Данные проверены · Можно рассчитать","Inputs checked · Ready to calculate")
				notice.text=say("Файлы совместимы. Результата ещё нет.","The files are compatible. No result yet.")
			"changed":
				status.text=say("Исходные данные изменились","Input files changed")
				notice.text=say("Старый отчёт удалён из вида. Проверь выбранные файлы и рассчитай заново.","Previous report cleared. Review selected files and calculate again.")
			"refused":
				status.text=say("Расчёт или файл отклонён","Input or calculation refused")
				status.add_theme_color_override("font_color",Result.HOLD);notice.text=error_text
			_:
				status.text=say("Выбери входные данные","Choose your inputs")
				notice.text=say("Примеры содержат готовую пару файлов. Свои данные не меняются.","Samples provide a matching pair. Your own files are not modified.")
