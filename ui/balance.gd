extends ConfirmationDialog
## Edit only explicit economic quantities of an already accepted declaration.
## Profile, topology, candidate hashes, site anchors, layout geometry and physical
## rights are immutable in this bounded editor. Failed/cancelled drafts do not apply.
const F=preload("res://core/forge.gd")
const T=preload("res://core/terrain.gd")
const D=preload("res://core/adoption.gd")
const RT=preload("res://core/road_topology.gd")
const GROUPS=["stock","demand","recipe_targets","provisioning_targets","base_quotas"]
const ROUTE_KEYS=["capacity","length","enabled"]
const REF_KEYS=["source_ref","capacity_source_ref","travel_cost_source_ref"]
var ru:=true
var filling:=false
var base:Dictionary={}
var draft:Dictionary={}
var base_pin:=""
var commit:Callable
var words:Array=[]
var body_panel:VBoxContainer
var tabs:TabContainer
var summary:RichTextLabel
var report_view:RichTextLabel
var site_list:ItemList
var route_list:ItemList
var site_form:VBoxContainer
var site_info:Label
var route_form:VBoxContainer
var site_index:=-1
var route_index:=-1
var site_controls:Dictionary={}
var route_controls:Dictionary={}
var reference_controls:Dictionary={}
var period_control:LineEdit
var route_enabled:CheckBox
var route_info:Label

static func fresh_reference(row:Dictionary,previous:Dictionary,key:String)->bool:
	return RT.opaque(row.get(key)) and str(row[key]).strip_edges()!=str(previous[key]).strip_edges()

static func check_edit(previous:Dictionary,updated:Dictionary)->Dictionary:
	# Construct the only allowed document from the original. Exact shape
	# comparison prevents modifying profile/recipe definitions, geometry,
	# approvals, route endpoints, IDs or silently adding/removing resources.
	if not updated.get("scenario") is Dictionary or not updated.get("route_approvals") is Array:
		return F.issue("Incomplete economic declaration.")
	var expected:Dictionary=previous.duplicate(true)
	var scenario:Dictionary=updated.scenario
	for name in ["sites","routes"]:
		if not scenario.get(name) is Array or scenario[name].size()!=expected.scenario[name].size():
			return F.issue("Site and route identities cannot change here.")
	if updated.route_approvals.size()!=expected.route_approvals.size():
		return F.issue("Route approvals cannot be added or removed here.")
	expected.scenario.period=scenario.get("period")
	for i in expected.scenario.sites.size():
		var row:Variant=scenario.sites[i]
		if not row is Dictionary:return F.issue("Invalid economic site row.")
		for group in GROUPS:
			var values:Variant=row.get(group)
			var original:Dictionary=previous.scenario.sites[i][group]
			if not values is Dictionary or values.size()!=original.size():return F.issue("Resource and role keys must remain explicit.")
			for key in original:
				if not values.has(key):return F.issue("Unknown or missing resource/role key: "+str(key))
			expected.scenario.sites[i][group]=values.duplicate(true)
	for i in expected.scenario.routes.size():
		var route:Variant=scenario.routes[i]
		if not route is Dictionary:return F.issue("Invalid economic route row.")
		for key in ROUTE_KEYS:expected.scenario.routes[i][key]=route.get(key)
	for i in expected.route_approvals.size():
		var refs:Variant=updated.route_approvals[i]
		if not refs is Dictionary:return F.issue("Invalid route approval references.")
		for key in REF_KEYS:expected.route_approvals[i][key]=refs.get(key)
	if T.json_text(expected)!=T.json_text(updated):return F.issue("Only explicit economic values and route provenance may change.")
	var old_refs:=D.lookup(previous.route_approvals,"route_id")
	var new_refs:=D.lookup(updated.route_approvals,"route_id")
	var old_edges:=D.lookup(previous.scenario.routes,"id")
	for row in updated.scenario.routes:
		var old:Dictionary=old_edges[row.id]
		var before:Dictionary=old_refs[row.id];var after:Dictionary=new_refs[row.id]
		if row.enabled!=old.enabled and not fresh_reference(after,before,"source_ref"):
			return F.issue(str(row.id)+": changed enabled state needs a new design source reference.")
		if (row.capacity!=old.capacity or scenario.period!=previous.scenario.period) and not fresh_reference(after,before,"capacity_source_ref"):
			return F.issue(str(row.id)+": changed capacity or interval needs a new capacity source reference.")
		if row.length!=old.length and not fresh_reference(after,before,"travel_cost_source_ref"):
			return F.issue(str(row.id)+": changed abstract cost needs a new travel-cost source reference.")
	return {"ok":true}

func say(a:String,b:String)->String:return a if ru else b
func label(parent:Control,a:String,b:String,static_text:bool=true)->Label:
	var item:=Label.new();parent.add_child(item);item.text=say(a,b)
	if static_text:words.append([item,a,b])
	return item

func field(parent:Control,a:String,b:String,item:Control,localized:bool=true):
	var row:=HBoxContainer.new();parent.add_child(row)
	var name:=label(row,a,b,localized);name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	name.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;name.custom_minimum_size.x=220
	row.add_child(item);item.custom_minimum_size.x=260

func tab_list()->Array:
	var scroll:=ScrollContainer.new();tabs.add_child(scroll);scroll.custom_minimum_size.y=350
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	var split:=HBoxContainer.new();scroll.add_child(split);split.size_flags_horizontal=Control.SIZE_EXPAND_FILL;split.add_theme_constant_override("separation",18)
	var left:=VBoxContainer.new();split.add_child(left);left.custom_minimum_size.x=260
	var list:=ItemList.new();left.add_child(list);list.custom_minimum_size.y=170
	var form:=VBoxContainer.new();split.add_child(form);form.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return [left,list,form]

func _ready():
	wrap_controls=false;dialog_hide_on_ok=false;dialog_autowrap=false
	var panel:=VBoxContainer.new();add_child(panel);body_panel=panel;panel.custom_minimum_size=Vector2(920,440);panel.add_theme_constant_override("separation",5)
	var heading:=label(panel,"БАЛАНС РЕГИОНА • ЧЕРНОВИК","REGIONAL BALANCE • DRAFT");heading.add_theme_font_size_override("font_size",19)
	label(panel,"Только явные величины; карта и выбранные площадки не меняются.","Explicit quantities only; the map and adopted site bindings do not change.")
	tabs=TabContainer.new();panel.add_child(tabs);tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL;tabs.custom_minimum_size.y=350
	var a:Array=tab_list();var site_left:VBoxContainer=a[0];site_list=a[1]
	label(site_left,"Выбери существующую площадку","Select an existing site")
	site_list.item_selected.connect(_fill_site)
	var site_right:VBoxContainer=a[2]
	site_info=label(site_right,"","",false);site_info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	site_form=VBoxContainer.new();site_right.add_child(site_form)
	var b:Array=tab_list();var route_left:VBoxContainer=b[0];route_list=b[1];route_form=b[2]
	label(route_left,"Только утверждённые связи","Explicitly adopted routes only")
	route_list.item_selected.connect(_fill_route)
	period_control=LineEdit.new();field(route_form,"Расчётный интервал (название)","Planning interval (name)",period_control)
	period_control.text_changed.connect(_period)
	var interval_note:=label(route_form,"Изменение интервала требует заново указать источники мощности каждого маршрута. Никакого автоматического пересчёта.","Changing the interval requires new capacity references on every route. No automatic scaling.")
	interval_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	route_info=label(route_form,"","",false);route_info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	route_enabled=CheckBox.new();field(route_form,"Включён в расчёт","Enabled in calculation",route_enabled)
	route_enabled.toggled.connect(_route_value.bind("enabled"))
	for row in [["capacity","Мощность, г / интервал","Capacity, g / interval"],["length","Условная стоимость (не метры)","Abstract cost (not metres)"]]:
		var control:=LineEdit.new();field(route_form,row[1],row[2],control);route_controls[row[0]]=control
		control.text_changed.connect(_route_number.bind(row[0]))
	for row in [["source_ref","Источник решения о маршруте","Route decision reference"],["capacity_source_ref","Источник мощности","Capacity reference"],["travel_cost_source_ref","Источник условной стоимости","Abstract cost reference"]]:
		var control:=LineEdit.new();field(route_form,row[1],row[2],control);reference_controls[row[0]]=control
		control.text_changed.connect(_route_ref.bind(row[0]))
	var note:=label(route_form,"Для изменённых величин укажи новый непустой источник. Это проектное решение, не физический доступ.","Changed values need a new nonempty reference. Design only, not physical access.")
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	report_view=RichTextLabel.new();tabs.add_child(report_view);report_view.bbcode_enabled=false;report_view.scroll_active=true;report_view.selection_enabled=true;report_view.custom_minimum_size.y=350
	summary=RichTextLabel.new();panel.add_child(summary);summary.bbcode_enabled=false;summary.fit_content=false;summary.scroll_active=true;summary.selection_enabled=true;summary.custom_minimum_size.y=65
	confirmed.connect(_apply);canceled.connect(_cancel)

func language():
	for row in words:row[0].text=say(row[1],row[2])
	title=say("Редактор экономики","Economy editor")
	tabs.set_tab_title(0,say("Площадки","Sites"));tabs.set_tab_title(1,say("Маршруты и интервал","Routes & interval"));tabs.set_tab_title(2,say("Принятый расчёт","Accepted calculation"))
	get_ok_button().text=say("Применить и проверить","Apply and validate");get_cancel_button().text=say("Отмена","Cancel")

static func integer_text(value:Variant)->String:
	if value is int or value is float:return str(int(value))
	return "" if value==null else str(value)

static func explicit_integer(value:String)->Variant:
	# Do not silently clamp an invalid/out-of-range user entry.
	return int(value) if value.is_valid_int() and value.length()<=12 else value

func open_draft(author:Dictionary,actual:Dictionary,language_ru:bool,callback:Callable):
	base=author.duplicate(true);draft=author.duplicate(true);base_pin=str(actual.value.author_document_sha256);commit=callback
	ru=language_ru;language();tabs.current_tab=0
	filling=true;site_list.clear();route_list.clear()
	for row in draft.scenario.sites:
		var label_text:String="%s | %s"%[row.id,row.name];site_list.add_item(label_text);site_list.set_item_tooltip(site_list.item_count-1,label_text)
	for row in draft.scenario.routes:
		var label_text:String="%s: %s → %s"%[row.id,row.a,row.b];route_list.add_item(label_text);route_list.set_item_tooltip(route_list.item_count-1,label_text)
	period_control.text=str(draft.scenario.period)
	if site_list.item_count>0:site_list.select(0)
	if route_list.item_count>0:route_list.select(0)
	filling=false;_fill_site(0 if site_list.item_count>0 else -1);_fill_route(0 if route_list.item_count>0 else -1)
	report_view.text=calculation_text(actual,ru);_summary()
	# Same explicit bounded first-open sizing as the requirements editor.
	var available:Vector2=get_parent().get_viewport().get_visible_rect().size
	var target:=Vector2i(maxi(240,mini(1000,int(available.x)-40)),maxi(180,mini(640,int(available.y)-40)))
	min_size=Vector2i.ZERO;max_size=target;min_size=target;size=target
	popup_centered(target)

func _valid_site()->bool:return not draft.is_empty() and site_index>=0 and site_index<draft.scenario.sites.size()
func _valid_route()->bool:return not draft.is_empty() and route_index>=0 and route_index<draft.scenario.routes.size()

func _fill_site(index:int):
	site_index=index;filling=true
	for child in site_form.get_children():
		site_form.remove_child(child);child.queue_free()
	site_controls={}
	if _valid_site():
		var row:Dictionary=draft.scenario.sites[index];var profile:Dictionary=D.lookup(draft.profile.archetypes,"id")[row.archetype]
		site_info.text=say("Площадка %s • профиль %s. Рецепты и геометрия неизменны.","Site %s • archetype %s. Recipes and geometry are unchanged.")%[row.id,row.archetype]
		for i in GROUPS.size():
			var group:String=GROUPS[i];var values:Dictionary=row[group]
			if values.is_empty():continue
			var heading:=label(site_form,["Начальный запас, г","Конечная потребность, г","План партий","Цели обеспечения, г","Количество базовых зданий"][i],["Opening stock, g","Final demand, g","Target batches","Provisioning targets, g","Base building counts"][i],false)
			heading.add_theme_color_override("font_color",Color("#ecd198"))
			var controls:Dictionary={}
			for key in values:
				var text_name:String=str(key)
				if group=="recipe_targets":
					for recipe in profile.recipes:
						if recipe.id==key:
							var info_text:String="%s → %s g"%[JSON.stringify(recipe.inputs_g),JSON.stringify(recipe.outputs_g)]
							var info:=label(site_form,info_text,info_text,false);info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;info.add_theme_font_size_override("font_size",12)
				var entry:=LineEdit.new();field(site_form,text_name,text_name,entry,false);entry.text=integer_text(values[key])
				entry.text_changed.connect(_site_number.bind(group,str(key)));controls[key]=entry
			site_controls[group]=controls
	filling=false

func _fill_route(index:int):
	route_index=index;filling=true
	var valid:bool=_valid_route()
	route_enabled.disabled=not valid
	for key in route_controls:route_controls[key].editable=valid
	for key in reference_controls:reference_controls[key].editable=valid
	if valid:
		var row:Dictionary=draft.scenario.routes[index]
		var refs:Dictionary=D.lookup(draft.route_approvals,"route_id")[row.id]
		route_info.text="%s: %s → %s | %s"%[row.id,row.a,row.b,refs.candidate_route_id]
		route_enabled.button_pressed=bool(row.enabled)
		for key in route_controls:route_controls[key].text=integer_text(row[key])
		for key in REF_KEYS:
			reference_controls[key].text=str(refs[key]);reference_controls[key].tooltip_text=str(refs[key])
	else:
		route_info.text=say("В декларации нет маршрутов.","No route in this declaration.")
		route_enabled.button_pressed=false
		for key in route_controls:route_controls[key].text=""
		for key in REF_KEYS:reference_controls[key].text=""
	filling=false

func _site_number(text:String,group:String,key:String):
	if filling or not _valid_site():return
	draft.scenario.sites[site_index][group][key]=explicit_integer(text);_summary()

func _route_value(value:Variant,key:String):
	if filling or not _valid_route():return
	draft.scenario.routes[route_index][key]=value;_summary()

func _route_number(text:String,key:String):
	_route_value(explicit_integer(text),key)

func _route_ref(text:String,key:String):
	if filling or not _valid_route():return
	var id:String=draft.scenario.routes[route_index].id
	for row in draft.route_approvals:
		if row.route_id==id:row[key]=text;break
	reference_controls[key].tooltip_text=text
	_summary()

func _period(text:String):
	if filling:return
	draft.scenario.period=text;_summary()

func _summary():
	var edited:bool=T.json_text(base)!=T.json_text(draft)
	summary.text=say("Есть изменения; принятый расчёт пока прежний.","Draft changed; accepted calculation is still unchanged.") if edited else say("Черновик совпадает с принятой декларацией.","Draft matches the accepted declaration.")
	summary.text+="\n"+say("Проверка не подтверждает физические права, доступ или реальную производительность.","Validation does not confirm physical rights, access, or real-world throughput.")
	var check:=check_edit(base,draft)
	if not check.ok:summary.text+="\n"+say("Отказ: ","Refused: ")+str(check.error)

func _apply():
	var change:=check_edit(base,draft)
	if change.ok:change=commit.call(draft.duplicate(true),base_pin)
	if not change.ok:
		summary.text=say("Отказ: ","Refused: ")+str(change.error)+"\n"+say("Принятый проект не изменён.","Accepted project unchanged.");return
	hide();_cancel()

func _cancel():
	draft={};base={};base_pin="";commit=Callable()

static func calculation_text(actual:Dictionary,language_ru:bool)->String:
	var project:Dictionary=actual.report.project_report;var region:Dictionary=project.region;var lines:Array=[]
	lines.append("ПРИНЯТЫЙ РАСЧЁТ (не черновик)" if language_ru else "ACCEPTED CALCULATION (not draft)")
	lines.append(("Интервал: %s | граммы, не реальная экономика" if language_ru else "Interval: %s | grams, not a runtime economy")%region.period)
	lines.append("Регион • по каждому ресурсу" if language_ru else "Region • each resource")
	for key in region.resource_order:
		var row:Dictionary=region.totals[key]
		lines.append(("%s: дефицит %d | остаток %d | ввоз %d | вывоз %d г" if language_ru else "%s: unmet %d | remaining %d | imports %d | exports %d g")%[key,row.unmet,row.remaining,row.imports,row.exports])
	var site_plans:=D.lookup(project.sites,"id")
	for row in region.sites:
		var plan:Dictionary=site_plans[row.id]
		lines.append("")
		lines.append(("%s • план зданий %d | %s" if language_ru else "%s • planned buildings %d | %s")%[row.id,plan.planned_building_total,plan.layout_status])
		for key in region.resource_order:
			var value:Dictionary=row.ledger[key]
			lines.append(("%s: начало %d | выпуск %d | ввоз %d | вывоз %d | спрос %d/%d | остаток %d | дефицит %d г" if language_ru else "%s: opening %d | made %d | in %d | out %d | final %d/%d | left %d | unmet %d g")%[key,value.opening,value.produced,value.imports,value.exports,value.final_consumed,value.final_demand,value.remaining,value.unmet])
		for recipe in row.recipes:
			lines.append(("%s: партий выполнено %d / план %d" if language_ru else "%s: realized batches %d / target %d")%[recipe.id,recipe.actual_batches,recipe.target_batches])
		for item in plan.derivation:
			if item.operational_equivalents==null:
				lines.append(("%s: %d базовых зданий, использование не выводится" if language_ru else "%s: %d base buildings, use not inferred")%[item.kit,item.planned_buildings])
			else:
				lines.append(("%s: план зданий %d | экв. использования %d | цель %d / расчёт %d" if language_ru else "%s: planned buildings %d | use equivalents %d | target %d / realized %d")%[item.kit,item.planned_buildings,item.operational_equivalents,item.planned_units,item.realized_units])
	lines.append("")
	lines.append("Расчёт использования не означает фактическое занятие здания или право доступа." if language_ru else "Use equivalents are not runtime occupancy or physical access rights.")
	return "\n".join(lines)

