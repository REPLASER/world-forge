extends ConfirmationDialog
## Explicit candidate-to-profile author declaration. No automatic approval,
## inferred economics, capacity, route rights or automatic dropping of HOLD rows.
const F=preload("res://core/forge.gd")
const G=preload("res://core/profile.gd")
const D=preload("res://core/adoption.gd")
const T=preload("res://core/terrain.gd")
const REF_KEYS=["source_ref","capacity_source_ref","travel_cost_source_ref"]
var ru:=true
var filling:=false
var base:Dictionary={}
var world:Dictionary={}
var draft:Dictionary={}
var site_rows:Array=[]
var route_rows:Array=[]
var commit:Callable
var source_pin:=""
var accepted_pin:=""
var words:Array=[]
var body_panel:Control
var tabs:TabContainer
var summary:RichTextLabel
var profile_button:Button
var scenario_button:Button
var reset_button:Button
var demo_button:Button
var builtin_profile_button:Button
var profile_summary:Label
var scenario_summary:Label
var author_id:LineEdit
var prior_note:Label
var file_dialog:FileDialog
var file_kind:=""
var site_list:ItemList
var site_form:VBoxContainer
var site_info:Label
var site_candidate:OptionButton
var site_cell:LineEdit
var site_ref:LineEdit
var site_anchor:Label
var route_list:ItemList
var route_form:VBoxContainer
var route_info:Label
var route_candidate:OptionButton
var route_refs:Dictionary={}
var route_note:Label
var si:=-1
var ri:=-1

func say(a:String,b:String)->String:return a if ru else b
func label(parent:Control,a:String,b:String,static_text:bool=true)->Label:
	var item:=Label.new();parent.add_child(item);item.text=say(a,b)
	if static_text:words.append([item,a,b])
	return item
func button(parent:Control,a:String,b:String,fn:Callable)->Button:
	var item:=Button.new();parent.add_child(item);item.text=say(a,b);words.append([item,a,b]);item.pressed.connect(fn);return item
func field(parent:Control,a:String,b:String,item:Control):
	var row:=HBoxContainer.new();parent.add_child(row)
	var name:=label(row,a,b);name.size_flags_horizontal=Control.SIZE_EXPAND_FILL;name.custom_minimum_size.x=240
	name.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	row.add_child(item);item.custom_minimum_size.x=290
func note(parent:Control,a:String,b:String,static_text:bool=true)->Label:
	var item:=label(parent,a,b,static_text);item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;return item
func split_tab()->Array:
	var sc:=ScrollContainer.new();tabs.add_child(sc);sc.custom_minimum_size.y=350
	sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	var split:=HBoxContainer.new();sc.add_child(split);split.size_flags_horizontal=Control.SIZE_EXPAND_FILL;split.add_theme_constant_override("separation",14)
	var left:=VBoxContainer.new();split.add_child(left);left.custom_minimum_size.x=255
	var list:=ItemList.new();left.add_child(list);list.custom_minimum_size.y=170
	var form:=VBoxContainer.new();split.add_child(form);form.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return [left,list,form]

func _ready():
	wrap_controls=false;dialog_hide_on_ok=false;dialog_autowrap=false
	# A plain, bounded body does not forward the transient minimum sizes
	# of initially hidden/wrapped tab content into AcceptDialog on first
	# open. Only the scroll panes own overflow. The native confirmation
	# footer remains external and the summary has a fixed anchored strip.
	var box:=Control.new();add_child(box);body_panel=box;box.custom_minimum_size=Vector2(920,440)
	var heading:=label(box,"НОВАЯ ДЕКЛАРАЦИЯ • ЧЕРНОВИК","NEW AUTHOR DECLARATION • DRAFT");heading.add_theme_font_size_override("font_size",19)
	heading.anchor_right=1.0;heading.offset_bottom=27
	prior_note=label(box,"","",false);prior_note.anchor_right=1.0;prior_note.offset_top=30;prior_note.offset_bottom=55
	tabs=TabContainer.new();box.add_child(tabs);tabs.anchor_right=1.0;tabs.anchor_bottom=1.0;tabs.offset_top=58;tabs.offset_bottom=-70;tabs.custom_minimum_size.y=350
	var input_scroll:=ScrollContainer.new();tabs.add_child(input_scroll);input_scroll.custom_minimum_size.y=350;input_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	var inputs:=VBoxContainer.new();input_scroll.add_child(inputs);inputs.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var input_buttons:=HBoxContainer.new();inputs.add_child(input_buttons)
	profile_button=button(input_buttons,"Открыть профиль JSON","Open profile JSON",_choose.bind("profile"))
	scenario_button=button(input_buttons,"Открыть сценарий JSON","Open scenario JSON",_choose.bind("scenario"))
	reset_button=button(input_buttons,"Сбросить черновик","Reset draft inputs",_reset)
	builtin_profile_button=button(inputs,"Выбрать только встроенный профиль","Choose built-in profile only",_builtin_profile_only)
	demo_button=button(inputs,"Нейтральный пример входов (без назначений)","Neutral example inputs (no mappings)",_demo_inputs)
	note(inputs,"Открытие профиля и сценария не утверждает ни одну площадку или дорогу. Для замены входов используй явный сброс черновика.","Loading profile and scenario approves no site or road. To replace inputs, explicitly reset the draft.")
	author_id=LineEdit.new();field(inputs,"ID новой декларации","New declaration ID",author_id);author_id.text_changed.connect(_id_changed)
	profile_summary=note(inputs,"","",false);scenario_summary=note(inputs,"","",false)
	var a:Array=split_tab();var left:VBoxContainer=a[0];site_list=a[1];site_form=a[2];site_list.item_selected.connect(_fill_site)
	note(left,"Выбери каждую площадку сценария. HOLD нельзя назначить.","Select every scenario site. HOLD cannot be adopted.")
	site_info=note(site_form,"","",false)
	site_candidate=OptionButton.new();site_candidate.fit_to_longest_item=false;field(site_form,"Кандидат (выбрать явно)","Candidate (explicit selection)",site_candidate);site_candidate.item_selected.connect(_site_choice)
	site_cell=LineEdit.new();field(site_form,"Размер ячейки плана, мм (500–8000)","Layout cell size, mm (500–8000)",site_cell);site_cell.text_changed.connect(_site_cell)
	site_ref=LineEdit.new();field(site_form,"Источник решения автора","Author decision reference",site_ref);site_ref.text_changed.connect(_site_reference)
	site_anchor=note(site_form,"","",false)
	note(site_form,"Начало локального плана — точный отсчёт кандидата; физические входы, доступ и право владения не подтверждаются.","Local layout origin is the exact candidate sample; no verified physical entrances, access, or ownership.")
	var b:Array=split_tab();var left_routes:VBoxContainer=b[0];route_list=b[1];route_form=b[2];route_list.item_selected.connect(_fill_route)
	note(left_routes,"Выбери каждый маршрут сценария. Список не удаляет недоступный маршрут.","Select every scenario route. Missing routes are never removed.")
	route_info=note(route_form,"","",false)
	route_candidate=OptionButton.new();route_candidate.fit_to_longest_item=false;field(route_form,"Кандидат пути (выбрать явно)","Path candidate (explicit selection)",route_candidate);route_candidate.item_selected.connect(_route_choice)
	for row in [["source_ref","Источник проектного решения","Design decision reference"],["capacity_source_ref","Источник мощности, г / интервал","Capacity reference, g / interval"],["travel_cost_source_ref","Источник условной стоимости","Abstract cost reference"]]:
		var entry:=LineEdit.new();field(route_form,row[1],row[2],entry);entry.text_changed.connect(_route_ref.bind(row[0]));route_refs[row[0]]=entry
	route_note=note(route_form,"","",false)
	note(route_form,"Включённость, мощность и стоимость взяты только из выбранного сценария. Их можно изменить после применения в редакторе баланса.","Enabled state, capacity and cost come solely from the selected scenario. Edit them after Apply in the balance editor.")
	summary=RichTextLabel.new();box.add_child(summary);summary.bbcode_enabled=false;summary.fit_content=false;summary.scroll_active=true;summary.selection_enabled=true;summary.custom_minimum_size.y=65
	summary.anchor_right=1.0;summary.anchor_top=1.0;summary.anchor_bottom=1.0;summary.offset_top=-65;summary.offset_bottom=0
	confirmed.connect(_apply);canceled.connect(_cancel)
	file_dialog=FileDialog.new();add_child(file_dialog);file_dialog.access=FileDialog.ACCESS_FILESYSTEM;file_dialog.use_native_dialog=false;file_dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.add_filter("*.json","World Forge JSON");file_dialog.current_dir=ProjectSettings.globalize_path("res://examples")
	file_dialog.file_selected.connect(_file_selected);file_dialog.canceled.connect(_file_cancel)

func language():
	for row in words:row[0].text=say(row[1],row[2])
	title=say("Мастер декларации","Declaration wizard")
	tabs.set_tab_title(0,say("Профиль и сценарий","Profile & scenario"));tabs.set_tab_title(1,say("Площадки","Sites"));tabs.set_tab_title(2,say("Маршруты","Routes"))
	get_ok_button().text=say("Применить проект","Apply design");get_cancel_button().text=say("Отмена","Cancel")

func open_draft(template:Dictionary,actual:Dictionary,pin:String,prior:String,language_ru:bool,callback:Callable):
	base=template.duplicate(true);world={"siting":actual.siting.duplicate(true),"corridors":actual.corridors.duplicate(true),"spacing_m":actual.terrain.parameters.cell_m,"profile_id":actual.preset.siting.profile_id}
	source_pin=pin;accepted_pin=prior;commit=callback;ru=language_ru;language()
	prior_note.text=say("Применить = заменить прежний проект; отмена сохраняет его.","Apply replaces the previously accepted design; Cancel preserves it.") if not prior.is_empty() else say("Явные решения автора; применение не подтверждает физические права.","Explicit author decisions only; Apply does not verify physical rights.")
	_reset()
	var available:Vector2=get_parent().get_viewport().get_visible_rect().size
	var target:=Vector2i(maxi(240,mini(1000,int(available.x)-40)),maxi(180,mini(640,int(available.y)-40)))
	min_size=Vector2i.ZERO;max_size=target;min_size=target;size=target
	popup_centered(target)

func _reset():
	draft=base.duplicate(true);site_rows=[];route_rows=[];file_kind="";si=-1;ri=-1
	filling=true;author_id.text=str(draft.id);filling=false
	tabs.current_tab=0;_refresh_inputs();_refresh_lists();_summary()

func _ready_inputs()->bool:return not draft.is_empty() and draft.profile is Dictionary and draft.scenario is Dictionary

func _refresh_inputs():
	profile_button.disabled=draft.profile!=null
	scenario_button.disabled=draft.profile==null or draft.scenario!=null
	builtin_profile_button.disabled=draft.profile!=null or str(world.profile_id) not in ["neutral_fantasy","neutral_survival"]
	demo_button.disabled=draft.profile!=null or str(world.profile_id)!="neutral_survival"
	tabs.set_tab_disabled(1,not _ready_inputs());tabs.set_tab_disabled(2,not _ready_inputs())
	profile_summary.text=say("Требуется профиль ID %s, граммы. Профиль пока не выбран.","Required profile ID %s, grams. No profile selected.")%world.profile_id
	if draft.profile is Dictionary:
		profile_summary.text=say("Профиль: %s (%s) | ресурсов %d | ролей %d","Profile: %s (%s) | resources %d | archetypes %d")%[draft.profile.label,draft.profile.id,draft.profile.resources.size(),draft.profile.archetypes.size()]+"\n"+", ".join(PackedStringArray(draft.profile.resources))
	scenario_summary.text=say("Сценарий пока не выбран; значения не создаются автоматически.","No scenario selected; no values are created automatically.")
	if draft.scenario is Dictionary:
		scenario_summary.text=say("Сценарий: %s | площадок %d | маршрутов %d. Требуется каждое назначение.","Scenario: %s | sites %d | routes %d. Every mapping is required.")%[draft.scenario.period,draft.scenario.sites.size(),draft.scenario.routes.size()]
		for row in draft.scenario.sites:scenario_summary.text+="\n%s: %s"%[row.id,row.archetype]
		for row in draft.scenario.routes:scenario_summary.text+="\n%s: %s → %s | %d g / %d"%[row.id,row.a,row.b,row.capacity,row.length]

func _id_changed(value:String):
	if filling or draft.is_empty():return
	draft.id=value;_summary()

func _choose(kind:String):
	if draft.is_empty():return
	if kind=="profile" and draft.profile!=null:return
	if kind=="scenario" and (draft.profile==null or draft.scenario!=null):return
	file_kind=kind;file_dialog.title=say("Открыть профиль","Open profile") if kind=="profile" else say("Открыть сценарий","Open scenario")
	file_dialog.popup_centered_ratio(0.8)

func _builtin_profile_only():
	if draft.is_empty() or draft.profile!=null or str(world.profile_id) not in ["neutral_fantasy","neutral_survival"]:return
	file_kind="profile";_file_selected("res://examples/profile.survival.json" if world.profile_id=="neutral_survival" else "res://examples/profile.fantasy.json")

func _demo_inputs():
	# Explicit built-in data files only; useful even in a portable build.
	# They remain neutral example quantities, and never select mappings.
	if draft.is_empty() or draft.profile!=null or str(world.profile_id)!="neutral_survival":return
	file_kind="profile";_file_selected("res://examples/profile.survival.json")
	if draft.profile!=null:
		file_kind="scenario";_file_selected("res://examples/profile.survival.islands.scenario.json")

func _file_cancel():file_kind=""

func _file_selected(path:String):
	var kind:String=file_kind;file_kind=""
	if not visible or draft.is_empty() or kind not in ["profile","scenario"]:return
	var read:=F.read_json(path)
	if not read.ok:_refuse(str(read.error));return
	if kind=="profile":
		if draft.profile!=null:return
		var checked:=G.checked(read.value)
		if not checked.ok:_refuse(str(checked.error));return
		if read.value.id!=world.profile_id:_refuse("Profile ID differs from the current candidate role profile.");return
		draft.profile=read.value
	else:
		if draft.profile==null or draft.scenario!=null:return
		var compiled:=G.compile(draft.profile,read.value)
		if not compiled.ok:_refuse(str(compiled.error));return
		draft.scenario=read.value
		_empty_rows()
	_refresh_inputs();si=0 if not site_rows.is_empty() else -1;ri=0 if not route_rows.is_empty() else -1;_refresh_lists();_summary()

func _empty_rows():
	# Every scenario row remains with explicit empty selections and refs.
	site_rows=[];route_rows=[]
	for row in draft.scenario.sites:site_rows.append({"site_id":row.id,"candidate_site_id":"","cell_mm":null,"source_ref":""})
	for row in draft.scenario.routes:route_rows.append({"route_id":row.id,"candidate_route_id":"","source_ref":"","capacity_source_ref":"","travel_cost_source_ref":""})

func load_validated_handoff(handoff:Dictionary)->Dictionary:
	if not visible or draft.is_empty() or draft.profile!=null or draft.scenario!=null or handoff.source_pin!=source_pin:
		return F.issue("Declaration draft/source is no longer fresh.")
	if T.json_text(handoff.profile)!=handoff.profile_text or T.json_text(handoff.scenario)!=handoff.scenario_text:
		return F.issue("Handoff profile/scenario differs from exact validated copies.")
	var checked:=G.checked(handoff.profile)
	if not checked.ok:return checked
	if handoff.profile.id!=world.profile_id:return F.issue("Handoff profile differs from candidate role profile.")
	var compiled:=G.compile(handoff.profile,handoff.scenario)
	if not compiled.ok:return compiled
	draft.profile=handoff.profile.duplicate(true);draft.scenario=handoff.scenario.duplicate(true)
	_empty_rows();_refresh_inputs();si=0 if not site_rows.is_empty() else -1;ri=0 if not route_rows.is_empty() else -1;_refresh_lists();tabs.current_tab=1;_summary()
	return {"ok":true}

func _valid_site()->bool:return _ready_inputs() and si>=0 and si<site_rows.size()
func _valid_route()->bool:return _ready_inputs() and ri>=0 and ri<route_rows.size()

func _refresh_lists():
	filling=true;site_list.clear();route_list.clear()
	for row in site_rows:site_list.add_item(str(row.site_id))
	for row in route_rows:route_list.add_item(str(row.route_id))
	if _valid_site():site_list.select(si)
	if _valid_route():route_list.select(ri)
	filling=false;_fill_site(si);_fill_route(ri)

func _add_choice(control:OptionButton,text:String,id:String,blocked:bool=false):
	control.add_item(text);var index:int=control.item_count-1;control.set_item_metadata(index,id);control.set_item_disabled(index,blocked);control.get_popup().set_item_tooltip(index,text)

func _select_choice(control:OptionButton,id:String):
	for i in control.item_count:
		if control.get_item_metadata(i)==id:control.select(i);return
	if not id.is_empty():
		_add_choice(control,say("Недоступное прежнее назначение: ","Incompatible prior mapping: ")+id,id,true)
		control.select(control.item_count-1)
	else:control.select(0)

func _fill_site(index:int):
	si=index;filling=true;site_form.visible=_valid_site()
	if _valid_site():
		var row:Dictionary=site_rows[index];var spec:Dictionary=draft.scenario.sites[index]
		site_info.text=("%s | %s | %d × %d"%[spec.id,spec.archetype,spec.width,spec.height])+"\n"+say("Запасы: ","Opening: ")+JSON.stringify(spec.stock)+" | "+say("Потребности: ","Demand: ")+JSON.stringify(spec.demand)
		site_candidate.clear();_add_choice(site_candidate,say("— выбрать явно —","— select explicitly —"),"")
		for cand in world.siting.sites:
			if cand.role_id!=spec.archetype:continue
			var allowed:bool=cand.status in ["GENERATED_CANDIDATE","LOCKED_CANDIDATE"] and cand.sample_xz!=null and cand.reasons.is_empty()
			var used:bool=false
			for j in site_rows.size():
				if j!=index and site_rows[j].candidate_site_id==cand.site_id:used=true
			var text_name:String="%s | %s"%[cand.site_id,cand.status]
			if cand.sample_xz!=null:text_name+=" @ "+str(cand.sample_xz)
			if used:text_name+=say(" | занято"," | already selected")
			_add_choice(site_candidate,text_name,str(cand.site_id),not allowed or used)
		_select_choice(site_candidate,str(row.candidate_site_id))
		site_cell.text="" if row.cell_mm==null else (str(int(row.cell_mm)) if F.valid_int(row.cell_mm,-100000000,100000000) else str(row.cell_mm))
		site_ref.text=str(row.source_ref);site_ref.tooltip_text=site_ref.text;_site_anchor()
	filling=false

func _site_anchor():
	var row:Dictionary=site_rows[si];var cand:Dictionary=D.lookup(world.siting.sites,"site_id").get(row.candidate_site_id,{})
	if cand.is_empty() or cand.sample_xz==null:
		site_anchor.text=say("Координаты пока не назначены.","No coordinate assigned.");return
	site_anchor.text=say("Координаты XZ, м: %s | границы площадки, отсчёты: %s","Coordinates XZ, m: %s | pad bounds, samples: %s")%[cand.author_frame_candidate_xz_m,cand.pad_bounds_samples]

func _site_choice(index:int):
	if filling or not _valid_site():return
	site_rows[si].candidate_site_id=str(site_candidate.get_item_metadata(index));_site_anchor()
	var row:Dictionary=site_rows[si]
	var title_text:String=str(row.site_id)+" → "+str(row.candidate_site_id)
	site_list.set_item_text(si,title_text);site_list.set_item_tooltip(si,title_text)
	# Do not silently discard a now incompatible chosen route. Keep it
	# visible as invalid until explicitly corrected or reset by the author.
	_fill_route(ri);_summary()

func _site_cell(value:String):
	if filling or not _valid_site():return
	site_rows[si].cell_mm=null if value.is_empty() else (int(value) if value.is_valid_int() and value.length()<=10 else value);_summary()

func _site_reference(value:String):
	if filling or not _valid_site():return
	site_rows[si].source_ref=value;site_ref.tooltip_text=value;_summary()

func _fill_route(index:int):
	ri=index;filling=true;route_form.visible=_valid_route()
	if _valid_route():
		var row:Dictionary=route_rows[index];var edge:Dictionary=draft.scenario.routes[index]
		route_info.text=("%s: %s → %s"%[edge.id,edge.a,edge.b])+"\n"+say("Мощность %d г / интервал | условная стоимость %d | %s","Capacity %d g / interval | abstract cost %d | %s")%[edge.capacity,edge.length,say("включён","enabled") if edge.enabled else say("отключён","disabled")]
		var site_bind:=D.lookup(site_rows,"site_id")
		var a:String=site_bind[edge.a].candidate_site_id;var b:String=site_bind[edge.b].candidate_site_id
		route_candidate.clear();_add_choice(route_candidate,say("— выбрать явно —","— select explicitly —"),"")
		var compatible:=0
		if not a.is_empty() and not b.is_empty():
			for cand in world.corridors.routes:
				if cand.from_site_id!=a or cand.to_site_id!=b:continue
				var permitted:bool=cand.status=="GEOMETRIC_CANDIDATE" and not cand.path_xz_m.is_empty() and cand.drainage_contact_samples_xz.is_empty()
				var used:bool=false
				for j in route_rows.size():
					if j!=index and route_rows[j].candidate_route_id==cand.route_id:used=true
				if permitted and not used:compatible+=1
				_add_choice(route_candidate,"%s | %s"%[cand.route_id,cand.status],str(cand.route_id),not permitted or used)
		_select_choice(route_candidate,str(row.candidate_route_id))
		route_note.text=say("Назначения: %s → %s | допустимых путей %d. Ничего не создаётся автоматически.","Site mapping: %s → %s | eligible paths %d. No path is invented.")%[a,b,compatible]
		for key in REF_KEYS:route_refs[key].text=str(row[key]);route_refs[key].tooltip_text=str(row[key])
	filling=false

func _route_choice(index:int):
	if filling or not _valid_route():return
	route_rows[ri].candidate_route_id=str(route_candidate.get_item_metadata(index))
	var row:Dictionary=route_rows[ri]
	var title_text:String=str(row.route_id)+" → "+str(row.candidate_route_id)
	route_list.set_item_text(ri,title_text);route_list.set_item_tooltip(ri,title_text);_summary()

func _route_ref(value:String,key:String):
	if filling or not _valid_route():return
	route_rows[ri][key]=value;route_refs[key].tooltip_text=value;_summary()

func _make_document()->Dictionary:
	if not _ready_inputs():return F.issue("Load an explicit matching profile and scenario first.")
	var document:Dictionary=draft.duplicate(true)
	for row in site_rows:
		if row.candidate_site_id.is_empty():return F.issue("HOLD: unassigned scenario site "+str(row.site_id)+". No automatic selection.")
		document.site_approvals.append({"site_id":row.site_id,"candidate_site_id":row.candidate_site_id,"decision":"ACCEPT_DESIGN","source_ref":row.source_ref,"cell_mm":row.cell_mm,"origin_policy":D.ORIGIN_POLICY})
	for row in route_rows:
		if row.candidate_route_id.is_empty():return F.issue("HOLD: unassigned scenario route "+str(row.route_id)+". Missing paths are retained.")
		document.route_approvals.append({"route_id":row.route_id,"candidate_route_id":row.candidate_route_id,"decision":"ACCEPT_DESIGN","source_ref":row.source_ref,"capacity_source_ref":row.capacity_source_ref,"travel_cost_source_ref":row.travel_cost_source_ref})
	return {"ok":true,"value":document}

func _summary():
	var mapped_sites:=0;var mapped_routes:=0
	for row in site_rows:
		if not row.candidate_site_id.is_empty():mapped_sites+=1
	for row in route_rows:
		if not row.candidate_route_id.is_empty():mapped_routes+=1
	summary.text=say("Черновик: площадки %d/%d | маршруты %d/%d. До проверки нет нового принятого проекта.","Draft: site mappings %d/%d | routes %d/%d. No new accepted design before validation.")%[mapped_sites,site_rows.size(),mapped_routes,route_rows.size()]
	var result:=_make_document()
	if not result.ok:summary.text+="\n"+str(result.error)
	else:summary.text+="\n"+say("Применение запускает строгую проверку всех назначений и экономики.","Apply runs strict validation of every mapping and the economy.")

func _refuse(message:String):
	summary.text=say("Отказ: ","Refused: ")+message+"\n"+say("Принятый мир и проект не изменены.","Accepted world and design unchanged.")

func _apply():
	var result:=_make_document()
	if result.ok:result=commit.call(result.value,source_pin,accepted_pin)
	if not result.ok:_refuse(str(result.error));return
	hide();_cancel()

func _cancel():
	if is_instance_valid(file_dialog):file_dialog.hide()
	base={};draft={};world={};source_pin="";accepted_pin="";site_rows=[];route_rows=[];file_kind="";commit=Callable()
