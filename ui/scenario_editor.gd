extends ConfirmationDialog
## Author explicit scenario inputs before placement. New site values stay
## blank until provided; only keys derive from the already checked profile.
signal continue_requested(handoff:Dictionary)
const F=preload("res://core/forge.gd")
const G=preload("res://core/profile.gd")
const T=preload("res://core/terrain.gd")
const GROUPS=["stock","demand","recipe_targets","provisioning_targets","base_quotas"]
const GEOMETRY=["seed","width","height","max_occupied_cells"]
var ru:=true
var filling:=false
var required_profile:=""
var source_pin:=""
var profile:Dictionary={}
var draft:Dictionary={}
var validate_cb:Callable
var words:Array=[]
var body_panel:Control
var tabs:TabContainer
var summary:RichTextLabel
var consent:CheckBox
var profile_button:Button
var bundled_button:Button
var profile_info:Label
var period:LineEdit
var site_list:ItemList
var route_list:ItemList
var site_form:VBoxContainer
var route_form:VBoxContainer
var add_site_button:Button
var remove_site_button:Button
var add_route_button:Button
var remove_route_button:Button
var site_id:LineEdit
var site_name:LineEdit
var role_picker:OptionButton
var reset_role:Button
var geometry:Dictionary={}
var reserves:CheckBox
var values_form:VBoxContainer
var values_controls:Dictionary={}
var route_id:LineEdit
var route_a:OptionButton
var route_b:OptionButton
var route_state:OptionButton
var route_fields:Dictionary={}
var si:=-1
var ri:=-1
var file_dialog:FileDialog
var file_action:=""
var pending_text:=""
var pending_draft:=""
var continue_button:Button
var saved_path:=""
var saved_text:=""
var saved_profile_text:=""
var saved_draft_pin:=""

func say(a:String,b:String)->String:return a if ru else b
func label(parent:Control,a:String,b:String,translate:bool=true)->Label:
	var item:=Label.new();parent.add_child(item);item.text=say(a,b)
	if translate:words.append([item,a,b])
	return item
func note(parent:Control,a:String,b:String,translate:bool=true)->Label:
	var item:=label(parent,a,b,translate);item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;return item
func button(parent:Control,a:String,b:String,fn:Callable)->Button:
	var item:=Button.new();parent.add_child(item);item.text=say(a,b);words.append([item,a,b]);item.pressed.connect(fn);return item
func field(parent:Control,a:String,b:String,control:Control,translate:bool=true):
	var row:=HBoxContainer.new();parent.add_child(row);var title_label:=label(row,a,b,translate);title_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;title_label.custom_minimum_size.x=240;title_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	row.add_child(control);control.custom_minimum_size.x=265
func picker(parent:Control,a:String,b:String)->OptionButton:
	var item:=OptionButton.new();item.fit_to_longest_item=false;field(parent,a,b,item);return item
func line(parent:Control,a:String,b:String)->LineEdit:
	var item:=LineEdit.new();field(parent,a,b,item);return item
func split()->Array:
	var scroll:=ScrollContainer.new();tabs.add_child(scroll);scroll.custom_minimum_size.y=350;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	var split_box:=HBoxContainer.new();scroll.add_child(split_box);split_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL;split_box.add_theme_constant_override("separation",14)
	var left:=VBoxContainer.new();split_box.add_child(left);left.custom_minimum_size.x=250
	var list:=ItemList.new();left.add_child(list);list.custom_minimum_size.y=150
	var right:=VBoxContainer.new();split_box.add_child(right);right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return [left,list,right]

func _ready():
	wrap_controls=false;dialog_hide_on_ok=false;dialog_autowrap=false
	# Pinned body/status/consent, independent tab scroll panes, native footer.
	var box:=Control.new();add_child(box);body_panel=box;box.custom_minimum_size=Vector2(920,440)
	var heading:=label(box,"ЭКОНОМИЧЕСКИЙ СЦЕНАРИЙ • ЧЕРНОВИК","ECONOMIC SCENARIO • DRAFT");heading.add_theme_font_size_override("font_size",19);heading.anchor_right=1.0;heading.offset_bottom=27
	var subtitle:=label(box,"Явные значения до карты; это не утверждение площадок или дорог.","Explicit inputs before the map; no site or road approval.");subtitle.anchor_right=1.0;subtitle.offset_top=30;subtitle.offset_bottom=55
	tabs=TabContainer.new();box.add_child(tabs);tabs.anchor_right=1.0;tabs.anchor_bottom=1.0;tabs.offset_top=58;tabs.offset_bottom=-99;tabs.custom_minimum_size.y=350
	var input_scroll:=ScrollContainer.new();tabs.add_child(input_scroll);input_scroll.custom_minimum_size.y=350
	var inputs:=VBoxContainer.new();input_scroll.add_child(inputs);inputs.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	profile_button=button(inputs,"Открыть локальный профиль JSON","Open local profile JSON",_choose_profile)
	bundled_button=button(inputs,"Явно выбрать нейтральный профиль","Explicitly choose neutral profile",_bundled_profile)
	profile_info=note(inputs,"","",false)
	period=line(inputs,"Название расчётного интервала","Planning interval name");period.text_changed.connect(_period_changed)
	note(inputs,"Новый сценарий создаётся пустым. Профиль задаёт ключи и рецепты, а не запасы или потребности. Профиль можно заменить, закрыв данный черновик.","The new scenario starts blank. The profile defines keys and recipes, not stock or demand. Close this draft to choose a different profile.")
	var a:Array=split();var left:VBoxContainer=a[0];site_list=a[1];site_form=a[2];site_list.item_selected.connect(_fill_site)
	add_site_button=button(left,"Добавить пустую площадку","Add blank site",_add_site)
	remove_site_button=button(left,"Удалить выбранную площадку","Remove selected site",_remove_site)
	note(left,"Удаление не удаляет связанные маршруты. Исправь их явно.","Removing a site never removes its routes. Correct references explicitly.")
	site_id=line(site_form,"ID площадки","Site ID");site_id.text_changed.connect(_site_value.bind("id"))
	site_name=line(site_form,"Название площадки","Site name");site_name.text_changed.connect(_site_value.bind("name"))
	role_picker=picker(site_form,"Архетип (выбрать явно)","Archetype (explicit selection)");role_picker.item_selected.connect(_choose_role)
	reset_role=button(site_form,"Явно сбросить роль и её величины","Explicitly reset role and its quantities",_reset_role)
	for row in [["seed","Seed локального плана","Local plan seed"],["width","Ширина, ячеек (16–64)","Width, cells (16–64)"],["height","Высота, ячеек (12–48)","Height, cells (12–48)"],["max_occupied_cells","Бюджет клеток (1–3072)","Occupied-cell budget (1–3072)"]]:
		var item:=line(site_form,row[1],row[2]);item.text_changed.connect(_site_number.bind(row[0]));geometry[row[0]]=item
	reserves=CheckBox.new();field(site_form,"Явно: без резервных клеток","Explicitly: no reserved cells",reserves);reserves.toggled.connect(_no_reserves)
	note(site_form,"Новое пустое резервирование нужно подтвердить. Сложные маски вводятся отдельно через существующий JSON.","Explicitly confirm an empty reserve mask. Custom masks use the existing JSON format.")
	values_form=VBoxContainer.new();site_form.add_child(values_form)
	var b:Array=split();var left_route:VBoxContainer=b[0];route_list=b[1];route_form=b[2];route_list.item_selected.connect(_fill_route)
	add_route_button=button(left_route,"Добавить пустой маршрут","Add blank route",_add_route)
	remove_route_button=button(left_route,"Удалить выбранный маршрут","Remove selected route",_remove_route)
	note(left_route,"Маршруты проектные, не геометрические и не физические.","Routes are design inputs, not geometric or physical roads.")
	route_id=line(route_form,"ID маршрута","Route ID");route_id.text_changed.connect(_route_value.bind("id"))
	route_a=picker(route_form,"От площадки","From site");route_a.item_selected.connect(_endpoint.bind("a"))
	route_b=picker(route_form,"До площадки","To site");route_b.item_selected.connect(_endpoint.bind("b"))
	route_state=picker(route_form,"Включённость (выбрать явно)","Enabled state (explicit selection)");route_state.item_selected.connect(_route_state)
	for row in [["capacity","Мощность, г / интервал","Capacity, g / interval"],["length","Условная стоимость (не метры)","Abstract cost (not metres)"]]:
		var item:=line(route_form,row[1],row[2]);item.text_changed.connect(_route_number.bind(row[0]));route_fields[row[0]]=item
	note(route_form,"Источники проектных решений, мощности и стоимости вводятся позже в мастере декларации. Здесь не создаётся доступ или право.","Design, capacity and cost references are authored later in the declaration wizard. No access or rights are created.")
	consent=CheckBox.new();box.add_child(consent);words.append([consent,"Разрешаю новый локальный JSON с запасами и параметрами; не публикую приватные данные.","Save a new local JSON with stocks and parameters; do not share private data."])
	consent.anchor_right=1.0;consent.anchor_top=1.0;consent.anchor_bottom=1.0;consent.offset_top=-96;consent.offset_bottom=-70
	summary=RichTextLabel.new();box.add_child(summary);summary.bbcode_enabled=false;summary.scroll_active=true;summary.selection_enabled=true;summary.fit_content=false;summary.custom_minimum_size.y=65;summary.anchor_right=1.0;summary.anchor_top=1.0;summary.anchor_bottom=1.0;summary.offset_top=-65
	continue_button=add_button("Continue to declaration",true,"continue_declaration");continue_button.disabled=true
	custom_action.connect(_custom_action)
	confirmed.connect(_validate_and_save);canceled.connect(_cancel)
	file_dialog=FileDialog.new();add_child(file_dialog);file_dialog.access=FileDialog.ACCESS_FILESYSTEM;file_dialog.use_native_dialog=false;file_dialog.add_filter("*.json","World Forge JSON");file_dialog.current_dir=ProjectSettings.globalize_path("res://examples")
	file_dialog.file_selected.connect(_file_selected);file_dialog.canceled.connect(_file_cancel)

func language():
	for row in words:row[0].text=say(row[1],row[2])
	title=say("Редактор сценария","Scenario editor");tabs.set_tab_title(0,say("Профиль и интервал","Profile & interval"));tabs.set_tab_title(1,say("Площадки","Sites"));tabs.set_tab_title(2,say("Маршруты","Routes"))
	get_ok_button().text=say("Проверить и сохранить","Validate & save");get_cancel_button().text=say("Закрыть черновик","Close draft")
	continue_button.text=say("В мастер декларации","Continue to declaration")
	route_state.clear();route_state.add_item(say("— выбрать явно —","— select explicitly —"));route_state.add_item(say("Включён","Enabled"));route_state.add_item(say("Отключён","Disabled"))

func open_draft(profile_id:String,pin:String,language_ru:bool,callback:Callable):
	required_profile=profile_id;source_pin=pin;validate_cb=callback;ru=language_ru;language()
	profile={};draft={"schema":"wf.profile_scenario.v1","profile_id":profile_id,"period":"","sites":[],"routes":[]}
	si=-1;ri=-1;file_action="";pending_text="";pending_draft="";_invalidate_saved();filling=true;period.text="";consent.button_pressed=false;filling=false
	tabs.current_tab=0;_profile_controls();_lists();_summary()
	var available:Vector2=get_parent().get_viewport().get_visible_rect().size
	var target:=Vector2i(maxi(240,mini(1000,int(available.x)-40)),maxi(180,mini(640,int(available.y)-40)))
	min_size=Vector2i.ZERO;max_size=target;min_size=target;size=target;popup_centered(target)

func _profile_controls():
	profile_button.disabled=not profile.is_empty();bundled_button.disabled=not profile.is_empty() or required_profile not in ["neutral_fantasy","neutral_survival"]
	tabs.set_tab_disabled(1,profile.is_empty());tabs.set_tab_disabled(2,profile.is_empty())
	profile_info.text=say("Требуется профиль %s; пока не выбран.","Required profile %s; not selected yet.")%required_profile
	if not profile.is_empty():
		profile_info.text=say("%s | ресурсов %d | ролей %d","%s | resources %d | archetypes %d")%[profile.id,profile.resources.size(),profile.archetypes.size()]+ "\n"+", ".join(PackedStringArray(profile.resources))

func _choose_profile():
	if not profile.is_empty() or draft.is_empty():return
	file_action="profile";file_dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE;file_dialog.title=say("Открыть профиль","Open profile");file_dialog.popup_centered_ratio(0.8)
func _bundled_profile():
	if not profile.is_empty() or required_profile not in ["neutral_fantasy","neutral_survival"]:return
	file_action="profile";_file_selected("res://examples/profile.survival.json" if required_profile=="neutral_survival" else "res://examples/profile.fantasy.json")

func _file_cancel():
	file_action="";pending_text="";pending_draft=""

func _file_selected(path:String):
	var action:String=file_action;file_action=""
	if not visible or draft.is_empty():return
	if action=="profile":
		if not profile.is_empty():return
		var read:=F.read_json(path)
		if not read.ok:_refuse(str(read.error));return
		var checked:=G.checked(read.value)
		if not checked.ok:_refuse(str(checked.error));return
		if read.value.id!=required_profile:_refuse("Profile ID differs from current world profile.");return
		profile=read.value;_profile_controls();_changed();return
	if action!="save":return
	var pinned:String=pending_text;var draft_pin:String=pending_draft;pending_text="";pending_draft=""
	if not consent.button_pressed or pinned.is_empty() or draft_pin!=T.json_text(draft):_refuse("Stale scenario save refused.");return
	var restored:Dictionary=validate_cb.call(profile,draft,source_pin)
	if not restored.ok or restored.text!=pinned:_refuse("Scenario source or canonical validation changed before save.");return
	var saved:=T.write_new(path,"json",pinned)
	if not saved.ok:_refuse(str(saved.error));return
	# Only an actual verified new local file enables the explicit handoff.
	if not file_matches(path,pinned):_refuse("Saved scenario file could not be verified.");return
	saved_path=path;saved_text=pinned;saved_profile_text=T.json_text(profile);saved_draft_pin=T.json_text(draft);continue_button.disabled=false
	consent.button_pressed=false
	summary.text=say("Сохранён новый сценарий: ","Saved a new scenario: ")+path.get_file()+"\n"+say("Нажми «В мастер декларации» или открой файл позже. Площадки и маршруты не назначены.","Continue to declaration or open this file later. No sites or roads have been adopted.")

static func quantity(value:String)->Variant:
	if value.is_empty():return null
	return int(value) if value.is_valid_int() and value.length()<=12 else value
static func display_value(value:Variant)->String:
	if value==null:return ""
	return str(int(value)) if value is int or value is float else str(value)

func _valid_site()->bool:return not draft.is_empty() and si>=0 and si<draft.sites.size()
func _valid_route()->bool:return not draft.is_empty() and ri>=0 and ri<draft.routes.size()
func site_label(row:Dictionary)->String:return (str(row.id) if not str(row.id).is_empty() else say("[пустая площадка]","[blank site]"))+" | "+str(row.archetype)
func route_label(row:Dictionary)->String:return (str(row.id) if not str(row.id).is_empty() else say("[пустой маршрут]","[blank route]"))+": "+str(row.a)+" → "+str(row.b)

func _lists():
	filling=true;site_list.clear();route_list.clear()
	for row in draft.sites:site_list.add_item(site_label(row))
	for row in draft.routes:route_list.add_item(route_label(row))
	if _valid_site():site_list.select(si)
	if _valid_route():route_list.select(ri)
	filling=false
	add_site_button.disabled=profile.is_empty() or draft.sites.size()>=16;add_route_button.disabled=profile.is_empty() or draft.routes.size()>=48
	remove_site_button.disabled=not _valid_site();remove_route_button.disabled=not _valid_route()
	_fill_site(si);_fill_route(ri)
func _add_site():
	if profile.is_empty() or draft.sites.size()>=16:return
	draft.sites.append({"id":"","name":"","archetype":"","seed":null,"width":null,"height":null,"max_occupied_cells":null,"reserved":null,"stock":{},"demand":{},"recipe_targets":{},"provisioning_targets":{},"base_quotas":{}})
	si=draft.sites.size()-1;_lists();_changed()
func _remove_site():
	if not _valid_site():return
	draft.sites.remove_at(si);si=mini(si,draft.sites.size()-1);_lists();_changed()
func _add_route():
	if profile.is_empty() or draft.routes.size()>=48:return
	draft.routes.append({"id":"","a":"","b":"","enabled":null,"capacity":null,"length":null});ri=draft.routes.size()-1;_lists();_changed()
func _remove_route():
	if not _valid_route():return
	draft.routes.remove_at(ri);ri=mini(ri,draft.routes.size()-1);_lists();_changed()

func _fill_site(index:int):
	si=index;filling=true;site_form.visible=_valid_site()
	if _valid_site():
		var row:Dictionary=draft.sites[index]
		site_id.text=str(row.id);site_name.text=str(row.name)
		role_picker.clear();role_picker.add_item(say("— выбрать явно —","— select explicitly —"));role_picker.set_item_metadata(0,"")
		for ar in profile.archetypes:
			role_picker.add_item(ar.id);role_picker.set_item_metadata(role_picker.item_count-1,ar.id)
		_select(role_picker,str(row.archetype));role_picker.disabled=not str(row.archetype).is_empty();reset_role.disabled=str(row.archetype).is_empty()
		for key in GEOMETRY:geometry[key].text=display_value(row[key])
		reserves.button_pressed=row.reserved is Array
		_rebuild_values(row)
	filling=false

func _rebuild_values(row:Dictionary):
	for child in values_form.get_children():values_form.remove_child(child);child.queue_free()
	values_controls={}
	for i in GROUPS.size():
		var group:String=GROUPS[i];var values:Dictionary=row[group]
		if values.is_empty():continue
		var h:=label(values_form,["Начальный запас, г","Конечная потребность, г","Целевые партии","Цели обеспечения, г","Базовые здания, шт."][i],["Opening stock, g","Final demand, g","Target batches","Provisioning targets, g","Base buildings, count"][i],false);h.add_theme_color_override("font_color",Color("#ecd198"))
		var controls:Dictionary={}
		for key in values:
			var item:=LineEdit.new();field(values_form,str(key),str(key),item,false);item.text=display_value(values[key]);item.text_changed.connect(_set_quantity.bind(group,str(key)));controls[key]=item
		values_controls[group]=controls

func _choose_role(index:int):
	if filling or not _valid_site():return
	var row:Dictionary=draft.sites[si]
	if not row.archetype.is_empty():return
	var id:String=str(role_picker.get_item_metadata(index))
	if id.is_empty():return
	var checked:=G.checked(profile)
	if not checked.ok or not checked.archetypes.has(id):return
	var record:Dictionary=checked.archetypes[id];var ar:Dictionary=record.value
	row.archetype=id
	var key_lists:Array=[ar.stock_resources,ar.demand_resources,record.recipe_ids,record.provisioning,ar.base_roles]
	for i in GROUPS.size():
		var values:Dictionary={}
		for key in key_lists[i]:values[key]=null
		row[GROUPS[i]]=values
	site_list.set_item_text(si,site_label(row));_fill_site(si);_changed()

func _reset_role():
	if not _valid_site():return
	var row:Dictionary=draft.sites[si];row.archetype=""
	for group in GROUPS:row[group]={}
	site_list.set_item_text(si,site_label(row));_fill_site(si);_changed()

func _site_value(value:String,key:String):
	if filling or not _valid_site():return
	draft.sites[si][key]=value
	if key=="id":
		site_list.set_item_text(si,site_label(draft.sites[si]));_fill_route(ri)
	_changed()
func _site_number(value:String,key:String):
	if filling or not _valid_site():return
	draft.sites[si][key]=quantity(value);_changed()
func _no_reserves(on:bool):
	if filling or not _valid_site():return
	draft.sites[si].reserved=[] if on else null;_changed()
func _set_quantity(value:String,group:String,key:String):
	if filling or not _valid_site():return
	draft.sites[si][group][key]=quantity(value);_changed()

func _select(control:OptionButton,id:String):
	for i in control.item_count:
		if control.get_item_metadata(i)==id:control.select(i);return
	if not id.is_empty():
		control.add_item(say("Неизвестная ссылка: ","Unknown reference: ")+id);control.set_item_metadata(control.item_count-1,id);control.set_item_disabled(control.item_count-1,true);control.select(control.item_count-1)
	else:control.select(0)
func _endpoints(control:OptionButton,id:String):
	control.clear();control.add_item(say("— выбрать явно —","— select explicitly —"));control.set_item_metadata(0,"")
	for row in draft.sites:
		if str(row.id).is_empty():continue
		control.add_item(str(row.id));control.set_item_metadata(control.item_count-1,row.id)
	_select(control,id)
func _fill_route(index:int):
	ri=index;filling=true;route_form.visible=_valid_route()
	if _valid_route():
		var row:Dictionary=draft.routes[index];route_id.text=str(row.id);_endpoints(route_a,str(row.a));_endpoints(route_b,str(row.b));route_state.select(0 if row.enabled==null else (1 if row.enabled else 2))
		for key in route_fields:route_fields[key].text=display_value(row[key])
	filling=false
func _route_value(value:Variant,key:String):
	if filling or not _valid_route():return
	draft.routes[ri][key]=value;route_list.set_item_text(ri,route_label(draft.routes[ri]));_changed()
func _endpoint(index:int,key:String):
	var control:OptionButton=route_a if key=="a" else route_b
	_route_value(str(control.get_item_metadata(index)),key)
func _route_state(index:int):
	_route_value(null if index==0 else index==1,"enabled")
func _route_number(value:String,key:String):
	_route_value(quantity(value),key)
func _period_changed(value:String):
	if filling or draft.is_empty():return
	draft.period=value;_changed()
static func file_matches(path:String,text:String)->bool:
	var source_file:=FileAccess.open(path,FileAccess.READ)
	return source_file!=null and source_file.get_length()<=F.MAX_BYTES and source_file.get_as_text()==text

func _invalidate_saved():
	saved_path="";saved_text="";saved_profile_text="";saved_draft_pin="";continue_button.disabled=true

func _changed():
	pending_text="";pending_draft="";_invalidate_saved();consent.button_pressed=false;_summary()

func _custom_action(action:String):
	if action!="continue_declaration":return
	if draft.is_empty() or saved_path.is_empty() or saved_draft_pin!=T.json_text(draft) or saved_profile_text!=T.json_text(profile):
		_invalidate_saved();_refuse("Save the current exact scenario before continuing.");return
	if not file_matches(saved_path,saved_text):
		_invalidate_saved();_refuse("Saved local scenario changed. Save a fresh file.");return
	var checked:Dictionary=validate_cb.call(profile,draft,source_pin)
	if not checked.ok or checked.text!=saved_text:
		_invalidate_saved();_refuse("Source or validated scenario changed. Save a fresh scenario.");return
	# Send exact, immutable copies to the coordinator, never assignments.
	continue_requested.emit({"profile":profile.duplicate(true),"scenario":checked.value.duplicate(true),"profile_text":saved_profile_text,"scenario_text":saved_text,"source_pin":source_pin,"path":saved_path})
func _summary():
	summary.text=say("Черновик: площадок %d | маршрутов %d. Заполни значения явно; схема не резервирует и не назначает кандидатов.","Draft: sites %d | routes %d. Enter explicit values; no candidates are reserved or adopted.")%[draft.sites.size(),draft.routes.size()]
	if profile.is_empty():summary.text+="\n"+say("Сначала выбери профиль.","Choose a profile first.")
func _refuse(message:String):
	summary.text=say("Отказ: ","Refused: ")+message+"\n"+say("Карта и прежний принятый проект не изменены.","World and previous accepted design unchanged.")

func _validate_and_save():
	if profile.is_empty():_refuse("An explicit compatible profile is required.");return
	var validated:Dictionary=validate_cb.call(profile,draft,source_pin)
	if not validated.ok:_refuse(str(validated.error));return
	if not consent.button_pressed:_refuse("Confirm the local scenario JSON before saving.");return
	pending_text=validated.text;pending_draft=T.json_text(draft);file_action="save"
	file_dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE;file_dialog.title=say("Новый локальный сценарий","New local scenario");file_dialog.current_file=str(required_profile)+"-scenario.json";file_dialog.popup_centered_ratio(0.8)

func _cancel():
	file_dialog.hide();file_action="";pending_text="";pending_draft="";_invalidate_saved();profile={};draft={};source_pin="";validate_cb=Callable();si=-1;ri=-1
