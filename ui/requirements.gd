extends ConfirmationDialog
## Structured, local draft for the existing World Studio source schema.
## No automatic references, role defaults, authority, source edit or relocation.
const Q=preload("res://core/siting.gd")
const T=preload("res://core/terrain.gd")
const W=preload("res://core/studio.gd")
const BIOMES=["coast","grassland","woodland","dryland","mountain","snow"]
const RU_BIOMES=["Берег","Луг","Лес","Сухая степь","Горы","Снег"]
const WATERS=["","NONE","SEA","RIVER","EITHER"]
var ru:=true
var draft:Dictionary={}
var candidates:Dictionary={}
var base_pin:=""
var commit:Callable
var filling:=false
var words:Array=[]
var tabs:TabContainer
var summary:RichTextLabel
var body_panel:VBoxContainer
var role_list:ItemList
var lock_list:ItemList
var route_list:ItemList
var role_idx:=-1
var lock_idx:=-1
var route_idx:=-1
var role_form:VBoxContainer
var lock_form:VBoxContainer
var route_form:VBoxContainer
var role_id:LineEdit
var role_count:SpinBox
var role_pad:SpinBox
var role_slope:SpinBox
var role_height:SpinBox
var role_water:OptionButton
var role_distance:LineEdit
var biome_controls:Dictionary={}
var siting_seed:SpinBox
var spacing:SpinBox
var profile_id:LineEdit
var role_add:Button
var lock_add:Button
var route_add:Button
var clone_button:Button
var role_remove:Button
var lock_site:OptionButton
var lock_x:SpinBox
var lock_z:SpinBox
var lock_remove:Button
var copy_button:Button
var route_id:LineEdit
var route_from:OptionButton
var route_to:OptionButton
var route_remove:Button
var cost_controls:Dictionary={}

func say(a:String,b:String)->String:return a if ru else b

func translated(parent:Control,a:String,b:String)->Label:
	var l:=Label.new();parent.add_child(l);words.append([l,a,b]);l.text=say(a,b);return l

func button(parent:Control,a:String,b:String,fn:Callable)->Button:
	var item:=Button.new();parent.add_child(item);words.append([item,a,b]);item.text=say(a,b);item.pressed.connect(fn);return item

func field(parent:Control,a:String,b:String,item:Control)->Control:
	var row:=HBoxContainer.new();parent.add_child(row)
	var label:=translated(row,a,b);label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(item);item.custom_minimum_size.x=180
	return item

func spin(parent:Control,a:String,b:String,lo:int,hi:int)->SpinBox:
	var v:=SpinBox.new();v.min_value=lo;v.max_value=hi;v.step=1
	field(parent,a,b,v);return v

func line(parent:Control,a:String,b:String)->LineEdit:
	var v:=LineEdit.new();field(parent,a,b,v);return v

func choose(parent:Control,a:String,b:String)->OptionButton:
	var v:=OptionButton.new();v.fit_to_longest_item=false;field(parent,a,b,v);return v

func split_tab()->Array:
	# Scroll tab content independently rather than allowing its form/list
	# minimum to expand the entire dialog beyond the viewport. The footer
	# (status and native confirmation buttons) is deliberately outside it.
	var scroll:=ScrollContainer.new();tabs.add_child(scroll);scroll.custom_minimum_size.y=350;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	var box:=VBoxContainer.new();scroll.add_child(box);box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var split:=HBoxContainer.new();box.add_child(split);split.size_flags_vertical=Control.SIZE_EXPAND_FILL;split.add_theme_constant_override("separation",18)
	var left:=VBoxContainer.new();split.add_child(left);left.custom_minimum_size.x=285
	var list:=ItemList.new();left.add_child(list);list.size_flags_vertical=Control.SIZE_EXPAND_FILL;list.custom_minimum_size.y=155
	var right:=VBoxContainer.new();split.add_child(right);right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return [box,left,list,right]

func _ready():
	# AcceptDialog normally auto-grows to child get_bound_minimum_size.
	# The scroll tabs already own overflow; never let a transient wrapping
	# measurement on first open grow the window/confirmation footer.
	# Godot 4.8 Window.wrap_controls and AcceptDialog sizing contract.
	wrap_controls=false;dialog_hide_on_ok=false;dialog_autowrap=false
	var root:=VBoxContainer.new();add_child(root);body_panel=root;root.custom_minimum_size=Vector2(920,440);root.add_theme_constant_override("separation",5)
	var heading:=translated(root,"ТРЕБОВАНИЯ К МИРУ • ЧЕРНОВИК","WORLD REQUIREMENTS • DRAFT");heading.add_theme_font_size_override("font_size",19)
	translated(root,"Черновик не меняет мир до проверки и применения.","Draft does not change the world until Apply validates it.")
	tabs=TabContainer.new();root.add_child(tabs);tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL;tabs.custom_minimum_size.y=350
	var a:Array=split_tab();var left:VBoxContainer=a[1];role_list=a[2];role_form=a[3]
	role_list.item_selected.connect(_fill_role)
	role_add=button(left,"Новая пустая роль","New blank role",_new_role.bind(false));clone_button=button(left,"Клонировать требования","Clone requirements",_new_role.bind(true));role_remove=button(left,"Удалить выбранную роль","Remove selected role",_remove_role)
	role_id=line(role_form,"ID роли (1–24)","Role ID (1–24)");role_id.max_length=24;role_id.text_changed.connect(_role_value.bind("role_id"))
	role_count=spin(role_form,"Количество (1–8)","Count (1–8)",0,8);role_count.value_changed.connect(_role_number.bind("count"))
	role_pad=spin(role_form,"Радиус площадки (1–2)","Pad radius (1–2)",0,2);role_pad.value_changed.connect(_role_number.bind("pad_radius_cells"))
	role_slope=spin(role_form,"Макс. уклон, ‰","Maximum slope, ‰",-1,2000);role_slope.value_changed.connect(_role_number.bind("max_slope_permille"))
	role_height=spin(role_form,"Мин. над морем, м","Minimum above sea, m",0,3000);role_height.value_changed.connect(_role_number.bind("min_height_above_sea_m"))
	translated(role_form,"Допустимые биомы суши (отметь явно)","Allowed land biomes (select explicitly)")
	var biome_grid:=GridContainer.new();role_form.add_child(biome_grid);biome_grid.columns=3
	for i in BIOMES.size():
		var check:=CheckBox.new();biome_grid.add_child(check);words.append([check,RU_BIOMES[i],BIOMES[i].capitalize()]);check.toggled.connect(_biome.bind(BIOMES[i]));biome_controls[BIOMES[i]]=check
	role_water=choose(role_form,"Близость воды","Water proximity");role_water.item_selected.connect(_water_kind)
	for w in WATERS:role_water.add_item(w)
	role_distance=line(role_form,"Макс. дистанция, клетки","Max distance, cells");role_distance.text_changed.connect(_water_distance)
	var global_box:=HBoxContainer.new();a[0].add_child(global_box)
	translated(global_box,"Seed площадок","Site seed");siting_seed=SpinBox.new();global_box.add_child(siting_seed);siting_seed.min_value=0;siting_seed.max_value=1000000000;siting_seed.custom_minimum_size.x=125;siting_seed.value_changed.connect(_global_number.bind("seed"))
	translated(global_box,"Интервал, клетки","Spacing, cells");spacing=SpinBox.new();global_box.add_child(spacing);spacing.min_value=1;spacing.max_value=32;spacing.value_changed.connect(_global_number.bind("min_spacing_cells"))
	translated(global_box,"ID профиля","Profile ID");profile_id=LineEdit.new();global_box.add_child(profile_id);profile_id.size_flags_horizontal=Control.SIZE_EXPAND_FILL;profile_id.text_changed.connect(_profile)
	var b:Array=split_tab();var locks_left:VBoxContainer=b[1];lock_list=b[2];lock_form=b[3]
	lock_list.item_selected.connect(_fill_lock)
	lock_add=button(locks_left,"Новая фиксация","New lock",_new_lock);lock_remove=button(locks_left,"Удалить фиксацию","Remove selected lock",_remove_lock)
	lock_site=choose(lock_form,"ID площадки","Site slot ID");lock_site.item_selected.connect(_lock_choice)
	lock_x=spin(lock_form,"X отсчёт (0…ширина−1)","X sample (0…width−1)",-1,127);lock_x.value_changed.connect(_lock_number.bind("x"))
	lock_z=spin(lock_form,"Z отсчёт (0…высота−1)","Z sample (0…height−1)",-1,127);lock_z.value_changed.connect(_lock_number.bind("z"))
	copy_button=button(lock_form,"Взять координаты текущего кандидата","Copy current candidate coordinates",_copy_candidate)
	var lock_note:=translated(lock_form,"Фиксация — точная координата сетки, не подтверждение пригодности. HOLD сохраняется и не переносится автоматически.","A lock is an exact grid coordinate, not approval. HOLD remains and never moves automatically.")
	lock_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var c:Array=split_tab();var routes_left:VBoxContainer=c[1];route_list=c[2];route_form=c[3]
	route_list.item_selected.connect(_fill_route)
	route_add=button(routes_left,"Новая пара","New route pair",_new_route);route_remove=button(routes_left,"Удалить выбранную пару","Remove selected pair",_remove_route)
	route_id=line(route_form,"ID маршрута","Route ID");route_id.text_changed.connect(_route_id_change)
	route_from=choose(route_form,"От площадки","From site");route_from.item_selected.connect(_route_choice.bind("from_site_id"))
	route_to=choose(route_form,"К площадке","To site");route_to.item_selected.connect(_route_choice.bind("to_site_id"))
	var route_note:=translated(route_form,"Пары не создают физических дорог, пропускной способности или прав. Неизвестные ссылки нужно исправить явно.","Pairs do not create physical roads, capacity or rights. Missing references must be fixed explicitly.")
	route_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	translated(route_form,"Стоимость биома: 1–1000 или blocked","Biome cost: 1–1000 or blocked")
	var cost_grid:=GridContainer.new();route_form.add_child(cost_grid);cost_grid.columns=2
	for i in BIOMES.size():
		var item:=LineEdit.new();field(cost_grid,RU_BIOMES[i],BIOMES[i].capitalize(),item);item.custom_minimum_size.x=82;item.text_changed.connect(_cost.bind(BIOMES[i]));cost_controls[BIOMES[i]]=item
	summary=RichTextLabel.new();root.add_child(summary);summary.bbcode_enabled=false;summary.fit_content=false;summary.scroll_active=true;summary.custom_minimum_size.y=62;summary.selection_enabled=true
	confirmed.connect(_apply);canceled.connect(_cancel)

func language():
	for row in words:row[0].text=say(row[1],row[2])
	title=say("Редактор требований","Requirements editor")
	tabs.set_tab_title(0,say("Роли и площадки","Roles & sites"));tabs.set_tab_title(1,say("Фиксации","Authored locks"));tabs.set_tab_title(2,say("Пары маршрутов","Route pairs"))
	for i in WATERS.size():role_water.set_item_text(i,say(["Выбрать","Не требуется","Море","Сток / река","Море или сток"][i],["Choose","None","Sea","Drainage / river","Either"][i]))
	get_ok_button().text=say("Применить и создать","Apply and build")
	get_cancel_button().text=say("Отмена","Cancel")

func open_draft(spec:Dictionary,actual_rows:Array,language_ru:bool,callback:Callable):
	draft=spec.duplicate(true);base_pin=T.json_text(spec);commit=callback
	candidates={}
	for row in actual_rows:
		if row.sample_xz!=null:candidates[row.site_id]=row.sample_xz.duplicate()
	ru=language_ru;language();tabs.current_tab=0
	filling=true
	siting_seed.value=int(draft.siting.seed);spacing.value=int(draft.siting.min_spacing_cells);profile_id.text=str(draft.siting.profile_id)
	lock_x.max_value=127;lock_z.max_value=127 # Keep out-of-bounds authored values visible rather than clamping them.
	for b in BIOMES:cost_controls[b].text="blocked" if draft.corridors.biome_costs[b]==null else str(draft.corridors.biome_costs[b])
	filling=false
	role_idx=0 if not draft.siting.requests.is_empty() else -1
	lock_idx=0 if not draft.siting.locks.is_empty() else -1
	route_idx=0 if not draft.corridors.routes.is_empty() else -1
	_refresh_lists()
	# Explicit logical content bound from the parent viewport before showing.
	# No first-frame growth or timer-based size correction. Godot lays out
	# the native footer/control rects on visibility/size notifications.
	var available:Vector2=get_parent().get_viewport().get_visible_rect().size
	var target:=Vector2i(maxi(240,mini(1000,int(available.x)-40)),maxi(180,mini(640,int(available.y)-40)))
	min_size=Vector2i.ZERO;max_size=target;min_size=target;size=target
	print("REQUIREMENTS_POPUP target=",target," content_min_before=",get_contents_minimum_size()," wrap=",wrap_controls)
	popup_centered(target)

func valid_role()->bool:return not draft.is_empty() and role_idx>=0 and role_idx<draft.siting.requests.size()
func valid_lock()->bool:return not draft.is_empty() and lock_idx>=0 and lock_idx<draft.siting.locks.size()
func valid_route()->bool:return not draft.is_empty() and route_idx>=0 and route_idx<draft.corridors.routes.size()

func slots()->Array:
	var out:Array=[]
	for r in draft.siting.requests:
		if str(r.role_id).is_empty():continue
		for i in range(1,int(r.count)+1):
			var id:String=Q.slot_id(str(r.role_id),i)
			if not out.has(id):out.append(id)
	return out

func role_label(row:Dictionary)->String:
	return "%s ×%d"%[row.role_id if not str(row.role_id).is_empty() else say("[новая роль]","[new role]"),row.count]

func lock_label(row:Dictionary)->String:
	return "%s @ %d,%d"%[row.site_id if not str(row.site_id).is_empty() else say("[выбрать слот]","[choose slot]"),row.x,row.z]

func route_label(row:Dictionary)->String:
	return "%s: %s → %s"%[row.route_id if not str(row.route_id).is_empty() else "[ID]",row.from_site_id,row.to_site_id]

func _refresh_lists():
	filling=true
	role_list.clear();lock_list.clear();route_list.clear()
	for row in draft.siting.requests:
		role_list.add_item(role_label(row));role_list.set_item_tooltip(role_list.item_count-1,role_label(row))
	for row in draft.siting.locks:
		lock_list.add_item(lock_label(row));lock_list.set_item_tooltip(lock_list.item_count-1,lock_label(row))
	for row in draft.corridors.routes:
		route_list.add_item(route_label(row));route_list.set_item_tooltip(route_list.item_count-1,route_label(row))
	if valid_role():role_list.select(role_idx)
	if valid_lock():lock_list.select(lock_idx)
	if valid_route():route_list.select(route_idx)
	filling=false
	_fill_role(role_idx);_fill_lock(lock_idx);_fill_route(route_idx);_summary()

func _fill_role(index:int):
	role_idx=index;filling=true;var ok:bool=valid_role()
	role_form.visible=ok;role_add.disabled=draft.siting.requests.size()>=8;clone_button.disabled=not ok or draft.siting.requests.size()>=8;role_remove.disabled=not ok
	if ok:
		var row:Dictionary=draft.siting.requests[index]
		role_id.text=str(row.role_id);role_count.value=int(row.count);role_pad.value=int(row.pad_radius_cells);role_slope.value=int(row.max_slope_permille);role_height.value=int(row.min_height_above_sea_m)
		for b in BIOMES:biome_controls[b].button_pressed=row.allowed_biomes.has(b)
		role_water.select(maxi(0,WATERS.find(row.water.kind)))
		role_distance.text="" if row.water.max_distance_cells==null else str(row.water.max_distance_cells)
		role_distance.editable=role_water.selected>1
	filling=false

func _role_value(value:Variant,key:String):
	if filling or not valid_role():return
	draft.siting.requests[role_idx][key]=value
	role_list.set_item_text(role_idx,role_label(draft.siting.requests[role_idx]))
	if key in ["role_id","count"]:_refresh_choices()
	_summary()

func _role_number(value:float,key:String):
	_role_value(int(value),key)

func _biome(on:bool,id:String):
	if filling or not valid_role():return
	var list:Array=draft.siting.requests[role_idx].allowed_biomes
	if on and not list.has(id):list.append(id)
	elif not on:list.erase(id)
	_summary()

func _water_kind(index:int):
	if filling or not valid_role():return
	var water:Dictionary=draft.siting.requests[role_idx].water
	var previous:String=water.kind
	water.kind=WATERS[index]
	if index<=1 or previous in ["","NONE"]:
		water.max_distance_cells=null;filling=true;role_distance.text="";filling=false
	role_distance.editable=index>1
	_summary()

func _water_distance(value:String):
	if filling or not valid_role():return
	var water:Dictionary=draft.siting.requests[role_idx].water
	water.max_distance_cells=int(value) if not value.is_empty() and value.is_valid_int() and water.kind not in ["","NONE"] else null
	_summary()

func _global_number(value:float,key:String):
	if filling:return
	draft.siting[key]=int(value);_summary()

func _profile(value:String):
	if filling:return
	draft.siting.profile_id=value;_summary()

func _new_role(clone:bool):
	if draft.siting.requests.size()>=8:return
	var row:Dictionary
	if clone:
		if not valid_role():return
		row=draft.siting.requests[role_idx].duplicate(true);row.role_id="";row.count=0
	else:row={"role_id":"","count":0,"allowed_biomes":[],"pad_radius_cells":0,"max_slope_permille":-1,"min_height_above_sea_m":0,"water":{"kind":"","max_distance_cells":null}}
	draft.siting.requests.append(row);role_idx=draft.siting.requests.size()-1;_refresh_lists()

func _remove_role():
	if not valid_role():return
	draft.siting.requests.remove_at(role_idx);role_idx=mini(role_idx,draft.siting.requests.size()-1);_refresh_lists()

func _slot_picker(control:OptionButton,id:String):
	control.clear();control.add_item(say("Выбрать явно","Choose explicitly"));control.set_item_metadata(0,"")
	var chosen:int=0
	for key in slots():
		control.add_item(key);var index:int=control.item_count-1;control.set_item_metadata(index,key)
		if key==id:chosen=index
	if not id.is_empty() and chosen==0:
		control.add_item(say("Нет ссылки: ","Missing: ")+id);chosen=control.item_count-1;control.set_item_metadata(chosen,id)
	control.select(chosen)

func _refresh_choices():
	filling=true
	if valid_lock():_slot_picker(lock_site,draft.siting.locks[lock_idx].site_id)
	if valid_route():
		_slot_picker(route_from,draft.corridors.routes[route_idx].from_site_id);_slot_picker(route_to,draft.corridors.routes[route_idx].to_site_id)
	filling=false
	_copy_status()

func _fill_lock(index:int):
	lock_idx=index;filling=true;var ok:bool=valid_lock()
	lock_form.visible=ok;lock_add.disabled=draft.siting.locks.size()>=16;lock_remove.disabled=not ok
	if ok:
		var row:Dictionary=draft.siting.locks[index]
		_slot_picker(lock_site,row.site_id);lock_x.value=int(row.x);lock_z.value=int(row.z)
	filling=false;_copy_status()

func _lock_choice(index:int):
	if filling or not valid_lock():return
	draft.siting.locks[lock_idx].site_id=str(lock_site.get_item_metadata(index));lock_list.set_item_text(lock_idx,lock_label(draft.siting.locks[lock_idx]));_copy_status();_summary()

func _lock_number(value:float,key:String):
	if filling or not valid_lock():return
	draft.siting.locks[lock_idx][key]=int(value);lock_list.set_item_text(lock_idx,lock_label(draft.siting.locks[lock_idx]));_summary()

func _copy_status():
	copy_button.disabled=not valid_lock() or not candidates.has(str(draft.siting.locks[lock_idx].site_id))

func _copy_candidate():
	if not valid_lock():return
	var id:String=draft.siting.locks[lock_idx].site_id
	if not candidates.has(id):return
	var p:Array=candidates[id];draft.siting.locks[lock_idx].x=int(p[0]);draft.siting.locks[lock_idx].z=int(p[1])
	lock_list.set_item_text(lock_idx,lock_label(draft.siting.locks[lock_idx]));_fill_lock(lock_idx);_summary()

func _new_lock():
	if draft.siting.locks.size()>=16:return
	draft.siting.locks.append({"site_id":"","x":-1,"z":-1});lock_idx=draft.siting.locks.size()-1;_refresh_lists()

func _remove_lock():
	if not valid_lock():return
	draft.siting.locks.remove_at(lock_idx);lock_idx=mini(lock_idx,draft.siting.locks.size()-1);_refresh_lists()

func _fill_route(index:int):
	route_idx=index;filling=true;var ok:bool=valid_route()
	route_id.editable=ok;route_from.disabled=not ok;route_to.disabled=not ok;route_add.disabled=draft.corridors.routes.size()>=32;route_remove.disabled=not ok
	if ok:
		var row:Dictionary=draft.corridors.routes[index]
		route_id.text=str(row.route_id);_slot_picker(route_from,row.from_site_id);_slot_picker(route_to,row.to_site_id)
	else:
		route_id.text="";_slot_picker(route_from,"");_slot_picker(route_to,"")
	filling=false

func _route_id_change(value:String):
	if filling or not valid_route():return
	draft.corridors.routes[route_idx].route_id=value;route_list.set_item_text(route_idx,route_label(draft.corridors.routes[route_idx]));_summary()

func _route_choice(index:int,key:String):
	if filling or not valid_route():return
	var control:OptionButton=route_from if key=="from_site_id" else route_to
	draft.corridors.routes[route_idx][key]=str(control.get_item_metadata(index));route_list.set_item_text(route_idx,route_label(draft.corridors.routes[route_idx]));_summary()

func _cost(value:String,id:String):
	if filling:return
	var trimmed:String=value.strip_edges().to_lower()
	draft.corridors.biome_costs[id]=null if trimmed=="blocked" else (int(trimmed) if trimmed.is_valid_int() else trimmed)
	_summary()

func _new_route():
	if draft.corridors.routes.size()>=32:return
	draft.corridors.routes.append({"route_id":"","from_site_id":"","to_site_id":""});route_idx=draft.corridors.routes.size()-1;_refresh_lists()

func _remove_route():
	if not valid_route():return
	draft.corridors.routes.remove_at(route_idx);route_idx=mini(route_idx,draft.corridors.routes.size()-1);_refresh_lists()

func _summary():
	if draft.is_empty():return
	var known:Array=slots();var missing:Array=[]
	for v in draft.siting.locks:
		if not known.has(v.site_id):missing.append(str(v.site_id) if not str(v.site_id).is_empty() else "[lock ID]")
	for v in draft.corridors.routes:
		for key in ["from_site_id","to_site_id"]:
			if not known.has(v[key]):missing.append(str(v[key]) if not str(v[key]).is_empty() else "[endpoint]")
	summary.text=say("Черновик: %d ролей | %d ID площадок | %d фиксаций | %d пар.","Draft: %d roles | %d site IDs | %d locks | %d pairs.")%[draft.siting.requests.size(),known.size(),draft.siting.locks.size(),draft.corridors.routes.size()]
	if not missing.is_empty():
		var shown:Array=missing.slice(0,4)
		summary.text+="\n"+say("Неразрешённые ссылки (%d): ","Missing references (%d): ")%missing.size()+", ".join(shown)
	summary.modulate=Color("#f1c28c") if not missing.is_empty() else Color.WHITE

func _apply():
	if draft.is_empty() or not commit.is_valid():return
	var built:=W.generate(draft)
	if not built.ok:
		summary.text=say("ОТКАЗ. Прежний мир не изменён: ","REFUSED. Previous world unchanged: ")+str(built.error);summary.modulate=Color("#f1a483");return
	if not bool(commit.call(built,base_pin)):
		summary.text=say("ОТКАЗ. Изменился источник или недоступен вид карты. Прежний мир сохранён.","REFUSED. Source changed or preview unavailable. Previous world retained.");summary.modulate=Color("#f1a483");return
	hide();_cancel()

func _cancel():
	draft={};candidates={};base_pin="";commit=Callable()

