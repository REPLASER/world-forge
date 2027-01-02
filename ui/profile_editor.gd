extends ConfirmationDialog
## Explicit data profile/catalog authoring. Geometry is only a grid kit,
## not a mesh, physical clearance or a legal/operational authority.
const F=preload("res://core/forge.gd")
const G=preload("res://core/profile.gd")
const T=preload("res://core/terrain.gd")
const KINDS=["","recipe_batches","final_service","provisioning"]
const SECTIONS=["recipes","profiles","links"]
var ru:=true
var filling:=false
var draft:Dictionary={}
var commit:Callable
var words:Array=[]
var body_panel:Control
var tabs:TabContainer
var status:RichTextLabel
var consent:CheckBox
var profile_id:LineEdit
var profile_label:LineEdit
var unit:OptionButton
var resources:TextEdit
var kit_list:ItemList
var kit_form:VBoxContainer
var kit_add:Button
var kit_remove:Button
var catalog_load:Button
var kit_fields:Dictionary={}
var kit_cells:TextEdit
var door_x:LineEdit
var door_z:LineEdit
var door_direction:OptionButton
var archetype_list:ItemList
var archetype_form:VBoxContainer
var archetype_add:Button
var archetype_remove:Button
var archetype_id:LineEdit
var archetype_fields:Dictionary={}
var detail_archetype:OptionButton
var detail_section:OptionButton
var detail_list:ItemList
var detail_add:Button
var detail_remove:Button
var detail_fields:Dictionary={}
var detail_form:VBoxContainer
var ki:=-1
var ai:=-1
var di:=-1
var section:="recipes"
var file_dialog:FileDialog
var file_action:=""
var pending_text:=""
var pinned_draft:=""

func say(a:String,b:String)->String:return a if ru else b
func label(parent:Control,a:String,b:String,translate:bool=true)->Label:
	var item:=Label.new();parent.add_child(item);item.text=say(a,b)
	if translate:words.append([item,a,b])
	return item
func note(parent:Control,a:String,b:String,translate:bool=true)->Label:
	var item:=label(parent,a,b,translate);item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;return item
func button(parent:Control,a:String,b:String,callback:Callable)->Button:
	var item:=Button.new();parent.add_child(item);item.text=say(a,b);words.append([item,a,b]);item.pressed.connect(callback);return item
func field(parent:Control,a:String,b:String,item:Control,translate:bool=true):
	var row:=HBoxContainer.new();parent.add_child(row);var heading:=label(row,a,b,translate);heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL;heading.custom_minimum_size.x=230;heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	row.add_child(item);item.custom_minimum_size.x=280
func line(parent:Control,a:String,b:String,translate:bool=true)->LineEdit:
	var item:=LineEdit.new();field(parent,a,b,item,translate);return item
func multiline(parent:Control,a:String,b:String,translate:bool=true)->TextEdit:
	var item:=TextEdit.new();item.custom_minimum_size.y=72;item.wrap_mode=TextEdit.LINE_WRAPPING_NONE;field(parent,a,b,item,translate);return item
func picker(parent:Control,a:String,b:String,translate:bool=true)->OptionButton:
	var item:=OptionButton.new();item.fit_to_longest_item=false;field(parent,a,b,item,translate);return item
func split_tab()->Array:
	var scroll:=ScrollContainer.new();tabs.add_child(scroll);scroll.custom_minimum_size.y=350;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	var split:=HBoxContainer.new();scroll.add_child(split);split.size_flags_horizontal=Control.SIZE_EXPAND_FILL;split.add_theme_constant_override("separation",14)
	var left:=VBoxContainer.new();split.add_child(left);left.custom_minimum_size.x=270
	var list:=ItemList.new();left.add_child(list);list.custom_minimum_size.y=140
	var right:=VBoxContainer.new();split.add_child(right);right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return [left,list,right]

func _ready():
	wrap_controls=false;dialog_hide_on_ok=false;dialog_autowrap=false
	var box:=Control.new();add_child(box);body_panel=box;box.custom_minimum_size=Vector2(920,440)
	var heading:=label(box,"НОВЫЙ ПРОФИЛЬ И КАТАЛОГ • ЧЕРНОВИК","NEW PROFILE & CATALOG • DRAFT");heading.add_theme_font_size_override("font_size",19);heading.anchor_right=1.0;heading.offset_bottom=27
	var subtitle:=label(box,"Правила и типы, не запасы и не права. Сценарий создаётся отдельно.","Rules and types, not stocks or rights. Author the scenario separately.");subtitle.anchor_right=1.0;subtitle.offset_top=30;subtitle.offset_bottom=55
	tabs=TabContainer.new();box.add_child(tabs);tabs.anchor_right=1.0;tabs.anchor_bottom=1.0;tabs.offset_top=58;tabs.offset_bottom=-99;tabs.custom_minimum_size.y=350
	var home_scroll:=ScrollContainer.new();tabs.add_child(home_scroll);home_scroll.custom_minimum_size.y=350
	var home:=VBoxContainer.new();home_scroll.add_child(home);home.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	profile_id=line(home,"ID профиля","Profile ID");profile_id.text_changed.connect(_identity.bind("id"))
	profile_label=line(home,"Название профиля","Profile label");profile_label.text_changed.connect(_identity.bind("label"))
	unit=picker(home,"Единица (выбрать явно)","Unit (explicit selection)");unit.item_selected.connect(_unit)
	resources=multiline(home,"Ресурсы (по одному ID, сверху вниз)","Resources (one ID per line, ordered)");resources.text_changed.connect(_resources)
	note(home,"Текущий формат поддерживает граммы. Все входы рецепта должны предшествовать выходам в порядке ресурсов. Масса входов и выходов равна.","The current format supports grams. Every recipe input must precede its outputs in resource order. Input and output mass must balance.")
	var c:Array=split_tab();var left:VBoxContainer=c[0];kit_list=c[1];kit_form=c[2];kit_list.item_selected.connect(_fill_kit)
	catalog_load=button(left,"Импортировать каталог / каталог профиля","Import catalog / profile catalog",_choose_catalog)
	kit_add=button(left,"Добавить пустой модуль","Add blank kit",_add_kit);kit_remove=button(left,"Удалить выбранный модуль","Remove selected kit",_remove_kit)
	note(left,"Модули — клетки планировки, не 3D-модели. Удаление не меняет чужие ссылки.","Kits are layout cells, not 3D assets. Removal does not rewrite references.")
	for row in [["id","ID модуля","Kit ID"],["name","Название","Name"],["color","Цвет #RRGGBB","Color #RRGGBB"],["variants","Варианты (1–64)","Variants (1–64)"]]:
		var item:=line(kit_form,row[1],row[2]);item.text_changed.connect(_kit_field.bind(row[0]));kit_fields[row[0]]=item
	kit_cells=multiline(kit_form,"Клетки X,Z (одна пара на строку)","Footprint X,Z (one pair per line)");kit_cells.text_changed.connect(_kit_cell_text)
	door_x=line(kit_form,"Дверь X","Door X");door_x.text_changed.connect(_door.bind(0))
	door_z=line(kit_form,"Дверь Z","Door Z");door_z.text_changed.connect(_door.bind(1))
	door_direction=picker(kit_form,"Направление двери (явно)","Door facing (explicit)");door_direction.item_selected.connect(_direction)
	note(kit_form,"Клетки связаны по сторонам; дверь находится на внешней границе. Это не доказательство реального прохода.","Cells must be edge-connected; the door must face outward. This is not verified real-world access.")
	var a:Array=split_tab();var aleft:VBoxContainer=a[0];archetype_list=a[1];archetype_form=a[2];archetype_list.item_selected.connect(_fill_archetype)
	archetype_add=button(aleft,"Добавить пустой архетип","Add blank archetype",_add_archetype);archetype_remove=button(aleft,"Удалить архетип","Remove archetype",_remove_archetype)
	note(aleft,"Выбирай существующие ID. Пустой список означает явное отсутствие соответствующих ключей.","Use existing IDs. An empty list explicitly means no such keys.")
	archetype_id=line(archetype_form,"ID архетипа","Archetype ID");archetype_id.text_changed.connect(_archetype_id)
	for row in [["stock_resources","Ключи запасов (ID по строкам)","Stock keys (IDs per line)"],["demand_resources","Ключи потребностей (ID по строкам)","Demand keys (IDs per line)"],["base_roles","Базовые модули (ID по строкам)","Base kits (IDs per line)"]]:
		var item:=multiline(archetype_form,row[1],row[2]);item.text_changed.connect(_archetype_list.bind(row[0]));archetype_fields[row[0]]=item
	var d:Array=split_tab();var dleft:VBoxContainer=d[0];detail_list=d[1];detail_form=d[2];detail_list.item_selected.connect(_fill_detail)
	label(dleft,"Архетип","Archetype");detail_archetype=OptionButton.new();dleft.add_child(detail_archetype);detail_archetype.fit_to_longest_item=false;detail_archetype.item_selected.connect(_detail_archetype)
	label(dleft,"Раздел","Section");detail_section=OptionButton.new();dleft.add_child(detail_section);detail_section.fit_to_longest_item=false;detail_section.item_selected.connect(_detail_section)
	detail_add=button(dleft,"Добавить пустую строку","Add blank row",_add_detail);detail_remove=button(dleft,"Удалить строку","Remove row",_remove_detail)
	note(dleft,"Рецепты, роли и связи не добавляются автоматически. Неизвестные ссылки отклоняются.","Recipes, roles and links are never added automatically. Unknown references are refused.")
	consent=CheckBox.new();box.add_child(consent);words.append([consent,"Разрешаю новый локальный профиль JSON; не публикую приватные данные.","Save a new local profile JSON; do not share private data."])
	consent.anchor_right=1.0;consent.anchor_top=1.0;consent.anchor_bottom=1.0;consent.offset_top=-96;consent.offset_bottom=-70
	status=RichTextLabel.new();box.add_child(status);status.bbcode_enabled=false;status.fit_content=false;status.scroll_active=true;status.selection_enabled=true;status.custom_minimum_size.y=65;status.anchor_right=1.0;status.anchor_top=1.0;status.anchor_bottom=1.0;status.offset_top=-65
	confirmed.connect(_save);canceled.connect(_cancel)
	file_dialog=FileDialog.new();add_child(file_dialog);file_dialog.access=FileDialog.ACCESS_FILESYSTEM;file_dialog.use_native_dialog=false;file_dialog.add_filter("*.json","World Forge JSON");file_dialog.current_dir=ProjectSettings.globalize_path("res://examples");file_dialog.file_selected.connect(_file_selected);file_dialog.canceled.connect(_file_cancel)

func language():
	for row in words:row[0].text=say(row[1],row[2])
	title=say("Редактор профиля","Profile editor");tabs.set_tab_title(0,say("Профиль и ресурсы","Profile & resources"));tabs.set_tab_title(1,say("Каталог","Catalog"));tabs.set_tab_title(2,say("Архетипы","Archetypes"));tabs.set_tab_title(3,say("Рецепты, роли, связи","Recipes, roles, links"))
	unit.clear();unit.add_item(say("— выбрать —","— select —"));unit.add_item(say("Граммы (g)","Grams (g)"))
	door_direction.clear();door_direction.add_item(say("— выбрать —","— select —"))
	for item in ["N","E","S","W"]:door_direction.add_item(item)
	detail_section.clear()
	for item in [say("Рецепты","Recipes"),say("Роли","Capacity roles"),say("Связи","Links")]:detail_section.add_item(item)
	get_ok_button().text=say("Проверить и сохранить","Validate & save");get_cancel_button().text=say("Закрыть черновик","Close draft")

func open_draft(language_ru:bool,callback:Callable):
	ru=language_ru;commit=callback;language()
	draft={"schema":"wf.profile.v1","id":"","label":"","quantity_unit":"","resources":[],"catalog":{"schema":"wf.catalog.v1","kits":[]},"archetypes":[]}
	ki=-1;ai=-1;di=-1;section="recipes";pending_text="";pinned_draft="";file_action=""
	filling=true;profile_id.text="";profile_label.text="";unit.select(0);resources.text="";detail_section.select(0);consent.button_pressed=false;filling=false
	tabs.current_tab=0;_refresh();_summary()
	var available:Vector2=get_parent().get_viewport().get_visible_rect().size
	var target:=Vector2i(maxi(240,mini(1000,int(available.x)-40)),maxi(180,mini(640,int(available.y)-40)))
	min_size=Vector2i.ZERO;max_size=target;min_size=target;size=target;popup_centered(target)

# These are explicit author-input grammars, not inferred geometry/amounts.
# Bad rows are retained as text and refused by the existing validators.
static func ids(text:String)->Array:
	var out:Array=[]
	for raw in text.split("\n"):
		var item:String=raw.strip_edges()
		if not item.is_empty():out.append(item)
	return out
static func number(text:String)->Variant:
	if text.is_empty():return null
	return int(text) if text.is_valid_int() and text.length()<=12 else text
static func show_number(value:Variant)->String:
	if value==null:return ""
	return str(int(value)) if value is int or value is float else str(value)
static func parse_cells(text:String)->Variant:
	var out:Array=[]
	for row in ids(text):
		var cell:PackedStringArray=str(row).split(",")
		if cell.size()!=2 or not cell[0].strip_edges().is_valid_int() or not cell[1].strip_edges().is_valid_int():return text
		var x:Variant=number(cell[0].strip_edges());var z:Variant=number(cell[1].strip_edges())
		if not x is int or not z is int:return text
		out.append([x,z])
	return out
static func cell_text(value:Variant)->String:
	if not value is Array:return str(value)
	var rows:Array=[]
	for row in value:rows.append("%d,%d"%[row[0],row[1]])
	return "\n".join(rows)
static func parse_mass(text:String)->Variant:
	var result:Dictionary={}
	for row in ids(text):
		var parts:PackedStringArray=str(row).split("=")
		if parts.size()!=2:return text
		var key:String=parts[0].strip_edges();var qty:Variant=number(parts[1].strip_edges())
		if key.is_empty() or result.has(key) or not qty is int:return text
		result[key]=qty
	return result
static func mass_text(value:Variant)->String:
	if not value is Dictionary:return str(value)
	var rows:Array=[]
	for key in value:rows.append("%s=%d"%[key,value[key]])
	return "\n".join(rows)

func _identity(text:String,key:String):
	if filling or draft.is_empty():return
	draft[key]=text;_changed()
func _unit(index:int):
	if filling or draft.is_empty():return
	draft.quantity_unit="g" if index==1 else "";_changed()
func _resources():
	if filling or draft.is_empty():return
	draft.resources=ids(resources.text);_changed()

func _valid_kit()->bool:return not draft.is_empty() and ki>=0 and ki<draft.catalog.kits.size()
func _valid_archetype()->bool:return not draft.is_empty() and ai>=0 and ai<draft.archetypes.size()
func _valid_detail()->bool:return _valid_archetype() and di>=0 and di<draft.archetypes[ai][section].size()
func _refresh():
	filling=true;kit_list.clear();archetype_list.clear();detail_archetype.clear()
	for row in draft.catalog.kits:kit_list.add_item(str(row.id) if not str(row.id).is_empty() else say("[новый модуль]","[blank kit]"))
	for i in draft.archetypes.size():
		var row:Dictionary=draft.archetypes[i];var title_text:String=str(row.id) if not str(row.id).is_empty() else say("[новый архетип]","[blank archetype]")
		archetype_list.add_item(title_text);detail_archetype.add_item(title_text);detail_archetype.set_item_metadata(i,i)
	if _valid_kit():kit_list.select(ki)
	if _valid_archetype():archetype_list.select(ai);detail_archetype.select(ai)
	filling=false
	kit_add.disabled=draft.catalog.kits.size()>=48;catalog_load.disabled=not draft.catalog.kits.is_empty();kit_remove.disabled=not _valid_kit()
	archetype_add.disabled=draft.archetypes.size()>=16;archetype_remove.disabled=not _valid_archetype()
	_fill_kit(ki);_fill_archetype(ai);_detail_refresh()
func _add_kit():
	if draft.catalog.kits.size()>=48:return
	draft.catalog.kits.append({"id":"","name":"","color":"","variants":null,"cells":[],"port":[null,null,""]});ki=draft.catalog.kits.size()-1;_refresh();_changed()
func _remove_kit():
	if not _valid_kit():return
	draft.catalog.kits.remove_at(ki);ki=mini(ki,draft.catalog.kits.size()-1);_refresh();_changed()
func _fill_kit(index:int):
	ki=index;filling=true;kit_form.visible=_valid_kit()
	if _valid_kit():
		var row:Dictionary=draft.catalog.kits[index]
		for key in kit_fields:kit_fields[key].text=show_number(row[key]) if key=="variants" else str(row[key])
		kit_cells.text=cell_text(row.cells);door_x.text=show_number(row.port[0]);door_z.text=show_number(row.port[1]);door_direction.select(maxi(0,["","N","E","S","W"].find(row.port[2])))
	filling=false
func _kit_field(text:String,key:String):
	if filling or not _valid_kit():return
	draft.catalog.kits[ki][key]=number(text) if key=="variants" else text
	if key=="id":kit_list.set_item_text(ki,text)
	_changed()
func _kit_cell_text():
	if filling or not _valid_kit():return
	draft.catalog.kits[ki].cells=parse_cells(kit_cells.text);_changed()
func _door(text:String,index:int):
	if filling or not _valid_kit():return
	draft.catalog.kits[ki].port[index]=number(text);_changed()
func _direction(index:int):
	if filling or not _valid_kit():return
	draft.catalog.kits[ki].port[2]=["","N","E","S","W"][index];_changed()

func _add_archetype():
	if draft.archetypes.size()>=16:return
	draft.archetypes.append({"id":"","stock_resources":[],"demand_resources":[],"base_roles":[],"recipes":[],"profiles":[],"links":[]});ai=draft.archetypes.size()-1;di=-1;_refresh();_changed()
func _remove_archetype():
	if not _valid_archetype():return
	draft.archetypes.remove_at(ai);ai=mini(ai,draft.archetypes.size()-1);di=-1;_refresh();_changed()
func _fill_archetype(index:int):
	ai=index;filling=true;archetype_form.visible=_valid_archetype()
	if _valid_archetype():
		var row:Dictionary=draft.archetypes[index];archetype_id.text=str(row.id)
		for key in archetype_fields:archetype_fields[key].text="\n".join(row[key])
		detail_archetype.select(ai)
	filling=false;di=-1;_detail_refresh()
func _archetype_id(text:String):
	if filling or not _valid_archetype():return
	draft.archetypes[ai].id=text;archetype_list.set_item_text(ai,text);detail_archetype.set_item_text(ai,text);_changed()
func _archetype_list(key:String):
	if filling or not _valid_archetype():return
	draft.archetypes[ai][key]=ids(archetype_fields[key].text);_changed()

func _detail_archetype(index:int):
	if filling:return
	ai=index
	if _valid_archetype():archetype_list.select(ai);_fill_archetype(ai)
	di=-1;_detail_refresh()
func _detail_section(index:int):
	if filling:return
	section=SECTIONS[index];di=-1;_detail_refresh()
func _detail_refresh():
	filling=true;detail_list.clear()
	var valid:bool=_valid_archetype()
	if valid:
		for row in draft.archetypes[ai][section]:
			var name:String=str(row.get("id",row.get("kit",row.get("resource",""))))
			detail_list.add_item(name if not name.is_empty() else say("[пустая строка]","[blank row]"))
	if _valid_detail():detail_list.select(di)
	filling=false
	var limit:int=4 if section=="recipes" else (16 if section=="profiles" else 12)
	detail_add.disabled=not valid or (valid and draft.archetypes[ai][section].size()>=limit);detail_remove.disabled=not _valid_detail()
	_fill_detail(di)
func _add_detail():
	if not _valid_archetype():return
	var limit:int=4 if section=="recipes" else (16 if section=="profiles" else 12)
	var rows:Array=draft.archetypes[ai][section]
	if rows.size()>=limit:return
	match section:
		"recipes":rows.append({"id":"","inputs_g":{},"outputs_g":{}})
		"profiles":rows.append({"kit":"","kind":"","capacity":null})
		"links":rows.append({"resource":"","supplier":"","consumer":"","capacity":null,"max_steps":null})
	di=rows.size()-1;_detail_refresh();_changed()
func _remove_detail():
	if not _valid_detail():return
	draft.archetypes[ai][section].remove_at(di);di=mini(di,draft.archetypes[ai][section].size()-1);_detail_refresh();_changed()

func _detail_line(row:Dictionary,key:String,a:String,b:String,numeric:bool=false):
	var item:=line(detail_form,a,b,false);item.text=show_number(row[key]) if numeric else str(row[key]);item.text_changed.connect(_detail_value.bind(key,numeric));detail_fields[key]=item
func _fill_detail(index:int):
	di=index;filling=true
	for child in detail_form.get_children():detail_form.remove_child(child);child.queue_free()
	detail_fields={};detail_form.visible=_valid_detail()
	if _valid_detail():
		var row:Dictionary=draft.archetypes[ai][section][di]
		if section=="recipes":
			_detail_line(row,"id",say("ID рецепта","Recipe ID"),say("ID рецепта","Recipe ID"))
			for key in ["inputs_g","outputs_g"]:
				var title_text:String=say("Входы (ресурс=г, по строкам)","Inputs (resource=g, per line)") if key=="inputs_g" else say("Выходы (ресурс=г, по строкам)","Outputs (resource=g, per line)")
				var item:=multiline(detail_form,title_text,title_text,false);item.text=mass_text(row[key]);item.text_changed.connect(_detail_mass.bind(key));detail_fields[key]=item
			note(detail_form,"Сумма входов равна выходам; побочные продукты тоже явные.","Input and output mass must balance; coproducts are explicit.",false)
		elif section=="profiles":
			_detail_line(row,"kit",say("ID модуля","Kit ID"),say("ID модуля","Kit ID"))
			var kind:=picker(detail_form,say("Тип мощности","Capacity kind"),say("Тип мощности","Capacity kind"),false);kind.add_item(say("— выбрать явно —","— select explicitly —"))
			for item in KINDS.slice(1):kind.add_item(item)
			kind.select(maxi(0,KINDS.find(row.kind)));kind.disabled=not str(row.kind).is_empty();kind.item_selected.connect(_kind);detail_fields["kind"]=kind
			_detail_line(row,"capacity",say("Мощность: г/интервал или партий","Capacity: g/interval or batches"),say("Мощность: г/интервал или партий","Capacity: g/interval or batches"),true)
			if row.kind=="recipe_batches":_detail_line(row,"recipe",say("ID рецепта","Recipe ID"),say("ID рецепта","Recipe ID"))
			if row.kind in ["provisioning","final_service"]:_detail_line(row,"resource",say("ID ресурса","Resource ID"),say("ID ресурса","Resource ID"))
			if row.kind=="provisioning":_detail_line(row,"metric",say("Метрика (opening/produced/imports/exports/remaining)","Metric (opening/produced/imports/exports/remaining)"),say("Метрика (opening/produced/imports/exports/remaining)","Metric (opening/produced/imports/exports/remaining)"))
			note(detail_form,"Тип фиксируется для строки; изменить можно явным удалением и добавлением новой.","Kind is fixed for a row; explicitly remove/add to change it.",false)
		else:
			_detail_line(row,"resource",say("ID ресурса","Resource ID"),say("ID ресурса","Resource ID"))
			_detail_line(row,"supplier",say("Модуль поставщика","Supplier kit"),say("Модуль поставщика","Supplier kit"))
			_detail_line(row,"consumer",say("Модуль потребителя","Consumer kit"),say("Модуль потребителя","Consumer kit"))
			_detail_line(row,"capacity",say("Связей на производство (1–64)","Link capacity (1–64)"),say("Связей на производство (1–64)","Link capacity (1–64)"),true)
			_detail_line(row,"max_steps",say("Макс. шагов (0–512)","Max steps (0–512)"),say("Макс. шагов (0–512)","Max steps (0–512)"),true)
	filling=false
func _detail_value(value:String,key:String,numeric:bool):
	if filling or not _valid_detail():return
	draft.archetypes[ai][section][di][key]=number(value) if numeric else value
	if key==["id","kit","resource"][SECTIONS.find(section)]:detail_list.set_item_text(di,value)
	_changed()
func _detail_mass(key:String):
	if filling or not _valid_detail():return
	draft.archetypes[ai][section][di][key]=parse_mass(detail_fields[key].text);_changed()
func _kind(index:int):
	if filling or not _valid_detail() or index<=0:return
	var row:Dictionary=draft.archetypes[ai][section][di]
	if not str(row.kind).is_empty():return
	row.kind=KINDS[index]
	if row.kind=="recipe_batches":row.recipe=""
	else:
		row.resource=""
		if row.kind=="provisioning":row.metric=""
	_fill_detail(di);_changed()

func _choose_catalog():
	if not draft.catalog.kits.is_empty():return
	file_action="catalog";file_dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE;file_dialog.title=say("Открыть каталог или профиль","Open catalog or profile");file_dialog.popup_centered_ratio(0.8)
func _file_cancel():
	file_action="";pending_text="";pinned_draft=""
func _file_selected(path:String):
	var action:String=file_action;file_action=""
	if not visible or draft.is_empty():return
	if action=="catalog":
		if not draft.catalog.kits.is_empty():return
		var read:=F.read_json(path)
		if not read.ok:_refuse(str(read.error));return
		var value:Variant=read.value
		if value is Dictionary and value.get("schema")=="wf.profile.v1":
			var check:=G.checked(value)
			if not check.ok:_refuse(str(check.error));return
			value=value.catalog
		var catalog:=F.checked_catalog(value)
		if not catalog.ok:_refuse(str(catalog.error));return
		draft.catalog=value.duplicate(true);ki=0;_refresh();_changed();return
	if action!="save":return
	var text:String=pending_text;var pin:String=pinned_draft;pending_text="";pinned_draft=""
	if not consent.button_pressed or text.is_empty() or pin!=T.json_text(draft):_refuse("Stale profile save refused.");return
	var rebuilt:Dictionary=commit.call(draft)
	if not rebuilt.ok or rebuilt.text!=text:_refuse("Profile validation changed before save.");return
	var saved:=T.write_new(path,"json",text)
	if not saved.ok:_refuse(str(saved.error));return
	consent.button_pressed=false
	status.text=say("Сохранён профиль: ","Saved profile: ")+path.get_file()+"\n"+say("Выбери его ID в требованиях мира и открой профиль в редакторе сценария.","Set its ID in world requirements and open the profile in the scenario editor.")
func _changed():
	pending_text="";pinned_draft="";consent.button_pressed=false;_summary()
func _summary():
	status.text=say("Черновик: ресурсов %d | модулей %d | архетипов %d. Ни одной единицы запасов не создано.","Draft: resources %d | kits %d | archetypes %d. No stock quantities are created.")%[draft.resources.size(),draft.catalog.kits.size(),draft.archetypes.size()]
func _refuse(message:String):
	status.text=say("Отказ: ","Refused: ")+message+"\n"+say("Карта и принятые проекты не изменены.","World and accepted designs unchanged.")
func _save():
	var validated:Dictionary=commit.call(draft)
	if not validated.ok:_refuse(str(validated.error));return
	if not consent.button_pressed:_refuse("Confirm the new local profile JSON before saving.");return
	pending_text=validated.text;pinned_draft=T.json_text(draft);file_action="save"
	file_dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE;file_dialog.title=say("Новый локальный профиль","New local profile");file_dialog.current_file=str(draft.id)+"-profile.json";file_dialog.popup_centered_ratio(0.8)
func _cancel():
	file_dialog.hide();file_action="";pending_text="";pinned_draft="";draft={};commit=Callable();ai=-1;ki=-1;di=-1
