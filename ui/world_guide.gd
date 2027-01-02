extends RefCounted
## Guided presentation only. Source ownership and all generation/validation/
## export functions remain in World Studio. No persistent new document type.
const F=preload("res://core/forge.gd")
const W=preload("res://core/studio.gd")
const D=preload("res://core/adoption.gd")
const T=preload("res://core/terrain.gd")
const THEME=preload("res://ui/studio_theme.gd")
const Handoff=preload("res://ui/design_handoff.gd")
const TEMPLATES=[
	["res://examples/world.continent.json","res://examples/world.organic.continent.json"],
	["res://examples/world.islands.json","res://examples/world.organic.islands.json"]]
var studio
var input_panel:VBoxContainer
var choices:VBoxContainer
var info:Label
var context:Label
var form:OptionButton
var algorithm:OptionButton
var seed:SpinBox
var spacing:OptionButton
var input_title:Label
var empty_help:CenterContainer
var generate:Button
var new_button:Button
var current_button:Button
var cancel_input:Button
var previous:Button
var next:Button
var hydro_view:Button
var steps:Array[Button]=[]
var advanced:CheckButton
var demo_menu:MenuButton
var design_actions:VBoxContainer
var metrics_row:HBoxContainer
var metric_captions:Array[Label]=[]
var metric_values:Array[Label]=[]
var profile:Button
var scenario:Button
var declaration:Button
var balance:Button
var project_export:Button
var confirm:ConfirmationDialog
var draft:Dictionary={}
var draft_kind:="template"
var input_active:=true
var filling:=false
var seed_changed:=false
var pending:Dictionary={}

func say(a:String,b:String)->String:return studio.say(a,b)

func label(parent:Control,a:String,b:String)->Label:
	var n:=Label.new();parent.add_child(n);studio.translate(n,a,b)
	n.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return n

func button(parent:Control,a:String,b:String,action:Callable)->Button:
	var n:Button=studio.button(parent,a,b,action);n.custom_minimum_size.y=32
	return n

func select_field(parent:VBoxContainer,a:String,b:String)->OptionButton:
	var row:=HBoxContainer.new();parent.add_child(row)
	var text:=label(row,a,b);text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var pick:=OptionButton.new();row.add_child(pick);pick.custom_minimum_size.x=124;pick.fit_to_longest_item=false
	return pick

func build(owner,refs:Dictionary):
	studio=owner
	# Only the guided Studio has the compact presentation tokens.
	refs.layout.theme=THEME.make()
	_build_metrics()
	for old in [studio.continent_button,studio.islands_button,studio.organic_menu,studio.stage_picker]:old.hide()
	var nav:=HBoxContainer.new();refs.layout.add_child(nav);refs.layout.move_child(nav,2)
	previous=button(nav,"← Назад","← Previous",move_step.bind(-1))
	for i in 4:
		var step:=button(nav,["1 Рельеф","2 Поселения","3 Дороги","4 Экономика"][i],["1 Terrain","2 Settlements","3 Roads","4 Economy"][i],show_stage.bind(i))
		step.size_flags_horizontal=Control.SIZE_EXPAND_FILL;step.toggle_mode=true;steps.append(step)
	next=button(nav,"Далее →","Next →",move_step.bind(1))
	hydro_view=button(nav,"Сток","Hydrology",show_stage.bind(4))
	var left:VBoxContainer=refs.left
	input_panel=VBoxContainer.new();left.add_child(input_panel);left.move_child(input_panel,1)
	input_panel.add_theme_constant_override("separation",6)
	input_title=label(input_panel,"Настрой мир","Set up your world");input_title.add_theme_font_size_override("font_size",18)
	choices=VBoxContainer.new();input_panel.add_child(choices);choices.add_theme_constant_override("separation",4)
	form=select_field(choices,"Форма мира","Landform");form.add_item("Continent");form.add_item("Archipelago")
	algorithm=select_field(choices,"Рельеф","Terrain style");algorithm.add_item("Classic v1");algorithm.add_item("Organic v2")
	form.item_selected.connect(_template_changed);algorithm.item_selected.connect(_template_changed)
	var row:=HBoxContainer.new();input_panel.add_child(row)
	var seed_label:=label(row,"Вариант мира","World seed");seed_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	seed=SpinBox.new();row.add_child(seed);seed.min_value=0;seed.max_value=1000000000;seed.step=1;seed.rounded=true;seed.custom_minimum_size.x=124
	seed.value_changed.connect(_seed_edited)
	seed.tooltip_text="Same seed and exact inputs reproduce the same geography."
	spacing=select_field(input_panel,"Размер мира","World size");spacing.custom_minimum_size.x=165;spacing.item_selected.connect(_spacing_changed)
	info=label(input_panel,"","");info.add_theme_color_override("font_color",THEME.MUTED);info.add_theme_font_size_override("font_size",13)
	generate=button(input_panel,"Создать черновую карту","Generate draft map",generate_requested);generate.theme_type_variation="PrimaryButton";generate.custom_minimum_size.y=38
	cancel_input=button(input_panel,"Отмена ввода","Cancel input",cancel_draft)
	new_button=button(left,"Новый мир из шаблона…","New world from template…",begin_template);left.move_child(new_button,2)
	current_button=button(left,"Изменить вариант / размер…","Edit seed / size…",begin_current);left.move_child(current_button,3)
	context=label(left,"","");context.add_theme_font_size_override("font_size",13);left.move_child(context,4)
	# Reuse only the two existing neutral declarations. This is a shortcut,
	# not a replacement for the explicit custom scenario/design workflow.
	demo_menu=MenuButton.new();left.add_child(demo_menu);left.move_child(demo_menu,5)
	demo_menu.flat=false;demo_menu.focus_mode=Control.FOCUS_ALL;demo_menu.custom_minimum_size.y=40
	studio.translate(demo_menu,"Готовый пример мира…","Try a complete world…")
	demo_menu.get_popup().add_item("",0);demo_menu.get_popup().add_item("",1)
	demo_menu.get_popup().id_pressed.connect(_demo_selected)
	design_actions=VBoxContainer.new();left.add_child(design_actions);left.move_child(design_actions,6);design_actions.add_theme_constant_override("separation",4)
	profile=button(design_actions,"Профиль и каталог","Profile & catalog",studio._open_profile)
	scenario=button(design_actions,"Экономический сценарий","Economic scenario",studio._open_scenario)
	declaration=button(design_actions,"Мастер декларации","Declaration wizard",studio._open_declaration)
	balance=button(design_actions,"Баланс региона","Regional balance",studio._open_balance)
	advanced=CheckButton.new();left.add_child(advanced);left.move_child(advanced,7);studio.translate(advanced,"Доп. параметры","Advanced parameters")
	advanced.toggled.connect(func(_active:bool):refresh())
	project_export=button(refs.toolbar,"Результат и экспорт…","Review & export…",studio._request_author_export)
	project_export.theme_type_variation="PrimaryButton"
	# Replace only the labels in the active guided presentation, not callbacks.
	for pair in studio.words:
		if pair[0]==studio.export_button:pair[1]="Экспорт черновой карты";pair[2]="Export draft map"
		if pair[0]==refs.left_heading:pair[1]="СОЗДАНИЕ МИРА";pair[2]="WORLD CREATION"
	confirm=ConfirmationDialog.new();studio.add_child(confirm);confirm.dialog_autowrap=true
	confirm.confirmed.connect(_confirm);confirm.canceled.connect(cancel_pending)
	confirm.get_cancel_button().text=say("Отмена","Cancel")
	# A real empty-state help card, not a generated or illustrated map.
	empty_help=CenterContainer.new();studio.preview.add_child(empty_help)
	empty_help.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	empty_help.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var card:=PanelContainer.new();empty_help.add_child(card);card.custom_minimum_size.x=430
	var guide_text:=VBoxContainer.new();card.add_child(guide_text);guide_text.add_theme_constant_override("separation",12)
	var lead:=label(guide_text,"Твой мир начинается здесь","Your world starts here");lead.add_theme_font_size_override("font_size",25)
	lead.add_theme_color_override("font_color",THEME.GOLD)
	label(guide_text,"1. Выбери форму, рельеф и размер карты.","1. Choose landform, terrain and map size.")
	label(guide_text,"2. Проверь будущие поселения и пути между ними.","2. Review settlements and the roads between them.")
	label(guide_text,"3. Задай экономику и явно прими проект.","3. Define the economy and explicitly accept the design.")
	var hint:=label(guide_text,"Карта ещё не создана. Никаких решений за тебя.","No map yet. Nothing is approved for you.")
	hint.add_theme_color_override("font_color",THEME.MUTED)
	studio.style_picker.select(1)
	begin_template()

# Existing right-hand details budget is shared with a compact, view-only strip.
func _build_metrics():
	var parent:VBoxContainer=studio.details.get_parent()
	metrics_row=HBoxContainer.new();parent.add_child(metrics_row);parent.move_child(metrics_row,studio.details.get_index())
	metrics_row.add_theme_constant_override("separation",6)
	metrics_row.custom_minimum_size.y=48
	metrics_row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for i in 4:
		var card:=PanelContainer.new();metrics_row.add_child(card)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var panel:=THEME.box(THEME.PANEL,THEME.STROKE.darkened(.22),1,5,5)
		panel.set_content_margin(SIDE_TOP,2);panel.set_content_margin(SIDE_BOTTOM,2)
		card.add_theme_stylebox_override("panel",panel)
		card.mouse_filter=Control.MOUSE_FILTER_STOP;card.mouse_force_pass_scroll_events=true
		var stack:=VBoxContainer.new();card.add_child(stack);stack.add_theme_constant_override("separation",0)
		stack.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var caption:=Label.new();stack.add_child(caption)
		caption.add_theme_font_size_override("font_size",13);caption.add_theme_color_override("font_color",THEME.MUTED)
		caption.clip_text=true;caption.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		var value:=Label.new();stack.add_child(value);value.clip_text=true;value.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		value.add_theme_font_size_override("font_size",19)
		caption.mouse_filter=Control.MOUSE_FILTER_IGNORE;value.mouse_filter=Control.MOUSE_FILTER_IGNORE
		metric_captions.append(caption);metric_values.append(value)
		value.resized.connect(_fit_metric_value.bind(value))
	metrics_row.hide()

func _fit_metric_value(value:Label):
	var font:Font=value.get_theme_font("font")
	var chosen:=19
	while chosen>12 and font.get_string_size(value.text,HORIZONTAL_ALIGNMENT_LEFT,-1,chosen).x>value.size.x:chosen-=1
	if value.get_theme_font_size("font_size")!=chosen:value.add_theme_font_size_override("font_size",chosen)

func _refresh_metrics(data:Dictionary,visible_now:bool):
	var cards:Array=Handoff.metric_cards(data,studio.ru) if visible_now else []
	metrics_row.visible=cards.size()==4
	for i in metric_values.size():
		var value:Label=metric_values[i];var caption:Label=metric_captions[i]
		var card:Control=metrics_row.get_child(i)
		if not metrics_row.visible:
			value.text="";caption.text="";card.tooltip_text="";continue
		var entry:Dictionary=cards[i]
		caption.text=entry.caption;value.text=entry.value
		value.add_theme_color_override("font_color",Color("#f2a66d") if entry.attention else THEME.TEXT)
		card.tooltip_text=entry.caption+": "+entry.value+"\n"+entry.help
		_fit_metric_value(value)
	studio._detail_budget()

func language():
	form.set_item_text(0,say("Континент","Continent"));form.set_item_text(1,say("Архипелаг","Archipelago"))
	algorithm.set_item_text(0,say("Классический","Classic"));algorithm.set_item_text(1,say("Естественный","Organic"))
	algorithm.tooltip_text=say("Классика v1 или Органика v2; меняет только выбранные исходные требования.","Classic v1 or Organic v2; uses the chosen template input.")
	seed.tooltip_text=say("Один и тот же вариант и параметры дают ту же карту.","The same seed and exact inputs reproduce the same map.")
	demo_menu.get_popup().set_item_text(0,say("Поставка включена","Supply route enabled"))
	demo_menu.get_popup().set_item_text(1,say("Поставка отключена","Supply route disabled"))
	demo_menu.tooltip_text=say("Учебный архипелаг с готовым расчётом. Перед открытием нужно подтвердить замену.","A sample archipelago with a design calculation. Opening requires explicit confirmation.")
	if not draft.is_empty():_set_spacing(spacing_value())
	confirm.title=say("Явное подтверждение","Explicit confirmation")
	confirm.get_ok_button().text=say("Подтвердить","Confirm")
	confirm.get_cancel_button().text=say("Отмена","Cancel")
	refresh()

func size_text(width:int,height:int,m:int)->String:
	var x:float=float(width-1)*m/1000.0;var z:float=float(height-1)*m/1000.0
	return (("%.3f×%.3f км") if studio.ru else ("%.3f×%.3f km"))%[x,z]

func _set_spacing(value:int):
	spacing.clear()
	for m in [125,250,500]:
		spacing.add_item(size_text(int(draft.terrain.width),int(draft.terrain.height),m));spacing.set_item_metadata(spacing.item_count-1,m)
	if value not in [125,250,500]:
		spacing.add_item(size_text(int(draft.terrain.width),int(draft.terrain.height),value));spacing.set_item_metadata(spacing.item_count-1,value)
	for i in spacing.item_count:
		if int(spacing.get_item_metadata(i))==value:spacing.select(i);break

func template_path()->String:return TEMPLATES[form.selected][algorithm.selected]
func spacing_value()->int:return int(spacing.get_selected_metadata()) if spacing.selected>=0 else 250

func _template_changed(_index:int):
	if not filling and draft_kind=="template":_read_template(false)

func _seed_edited(_value:float):
	if not filling:seed_changed=true

func _spacing_changed(_index:int):refresh()

func _read_template(reset:bool):
	var checked:=F.read_json(template_path())
	if not checked.ok:
		draft={};studio.status.text=say("Шаблон недоступен: ","Template unavailable: ")+str(checked.error);refresh();return
	draft=checked.value
	filling=true
	if reset or not seed_changed:seed.value=int(draft.terrain.seed)
	var m:int=int(draft.terrain.cell_m) if reset else spacing_value()
	_set_spacing(m);filling=false;refresh()

func begin_template():
	if not draft.is_empty() and input_active and draft_kind=="template":return
	draft_kind="template";input_active=true;seed_changed=false
	form.select(0);algorithm.select(1);_read_template(true)

func begin_current():
	if studio.source.is_empty():return
	draft_kind="current";input_active=true;draft=studio.current_spec().duplicate(true)
	filling=true;seed.value=int(draft.terrain.seed);_set_spacing(int(draft.terrain.cell_m));filling=false
	refresh()

func cancel_draft():
	if studio.source.is_empty():return
	input_active=false;draft={};refresh();studio.status.text=say("Ввод отменён. Текущий мир сохранён.","Input cancelled. Current world unchanged.")

func draft_spec()->Dictionary:
	if draft.is_empty():return {}
	var spec:Dictionary=draft.duplicate(true);spec.terrain.seed=int(seed.value);spec.terrain.cell_m=spacing_value();return spec

func state_pin()->Dictionary:
	return {"active":input_active,"kind":draft_kind,"draft":draft_spec(),"form":form.selected,"algorithm":algorithm.selected}

func refresh():
	if not is_instance_valid(generate):return
	var ready:bool=not studio.dirty and not studio.result.is_empty()
	var has_source:bool=not studio.source.is_empty()
	var adopted:bool=studio.author_ready()
	var stage:int=studio.stage_picker.selected
	var handoff:Dictionary=Handoff.snapshot(studio.author_result) if adopted else {}
	_refresh_metrics(handoff,ready and adopted and stage==3)
	# Existing validation is context-specific only in the guided Studio.
	studio.validate_button.text=say("Проверить проект","Validate design") if adopted and stage==3 else say("Проверить карту","Validate draft")
	studio.validate_button.tooltip_text=say("Сверить папку с текущим принятым проектом, не незавершённым вводом.","Compare a folder with the current accepted design, not pending input.") if adopted and stage==3 else say("Сверить папку черновой карты с текущими кандидатами.","Compare a draft map folder with the current candidates.")
	project_export.theme_type_variation="PrimaryButton" if adopted and (handoff.is_empty() or not handoff.held or stage!=3) else ""
	balance.theme_type_variation="PrimaryButton" if adopted and not handoff.is_empty() and handoff.held and stage==3 else ""
	profile.theme_type_variation="PrimaryButton" if ready and not adopted and stage==3 else ""
	input_panel.visible=input_active;choices.visible=draft_kind=="template"
	input_title.text=say("Настрой мир","Set up your world") if draft_kind=="template" else say("Изменить параметры карты","Edit current map parameters")
	cancel_input.visible=has_source;new_button.visible=has_source and not input_active;current_button.visible=has_source and not input_active
	generate.disabled=draft.is_empty()
	if not draft.is_empty():
		var total:int=0
		for role in draft.siting.requests:total+=int(role.count)
		var m:int=spacing_value()
		var profile_id:String=str(draft.siting.profile_id)
		var profile_text:String=profile_id
		if profile_id=="neutral_fantasy":profile_text=say("Учебное фэнтези","Fantasy example")
		elif profile_id=="neutral_survival":profile_text=say("Учебное выживание","Survival example")
		info.text=say("%s · сетка %d×%d, %d м\nМеста: %d · связи: %d · фиксации: %d\nШаблон: %s. Без запасов и утверждения.",
			"%s · grid %d×%d, %d m\nSites: %d · connections: %d · locks: %d\nTemplate: %s. No stock or approvals.")%[size_text(int(draft.terrain.width),int(draft.terrain.height),m),draft.terrain.width,draft.terrain.height,m,total,draft.corridors.routes.size(),draft.siting.locks.size()+draft.terrain.height_locks.size(),profile_text]
		info.tooltip_text="Profile: "+profile_id+" | siting seed: "+str(draft.siting.seed)
	for i in steps.size():steps[i].disabled=not ready;steps[i].set_pressed_no_signal(stage==i if ready else i==0)
	previous.disabled=not ready or stage<=0 or stage==4;next.disabled=not ready or stage>=3
	hydro_view.disabled=not ready;project_export.disabled=not adopted
	studio.guide_refs.scroll.visible=advanced.button_pressed and has_source and not input_active
	studio.advanced_button.visible=advanced.button_pressed and has_source and not input_active
	studio.generate_button.visible=advanced.button_pressed and has_source and not input_active
	studio.generate_button.disabled=adopted
	studio.requirements_button.visible=has_source and not input_active and (stage in [0,1,2] or advanced.button_pressed)
	for key in studio.fields:studio.fields[key].editable=not adopted
	for pick in [studio.form_picker,studio.algorithm_picker,studio.drainage_picker]:pick.disabled=adopted
	advanced.visible=has_source and not input_active
	design_actions.visible=ready and stage==3 and not input_active
	demo_menu.visible=_demo_available()
	if not demo_menu.visible and demo_menu.get_popup().visible:demo_menu.get_popup().hide()
	context.visible=not input_active
	empty_help.visible=not has_source
	profile.disabled=not ready;scenario.disabled=not ready;declaration.disabled=not ready;balance.disabled=not adopted
	context.text=""
	if not ready:
		if not has_source:
			studio.banner.text=say("Черновая карта ещё не создана","No draft map yet")
			studio.status.text=say("Выбери размеры и создай черновую карту.","Choose the size and create a draft map.")
			studio.details.text=say("Учебный шаблон задаёт требования к будущим поселениям. Экономика и решения автора добавляются позже.","The sample template describes settlement requirements. Economics and author decisions come later.")
		return
	var s:Dictionary=studio.result.siting.summary;var c:Dictionary=studio.result.corridors.summary
	match stage:
		0:
			var terrain:Dictionary=studio.result.terrain.parameters
			studio.banner.text=say("Черновая карта · ","Draft map · ")+size_text(int(terrain.width),int(terrain.height),int(terrain.cell_m))
			studio.banner.add_theme_color_override("font_color",THEME.TEXT)
			context.text=say("Рельеф готов. Дальше проверь будущие поселения.","Terrain ready. Next review the proposed settlements.")
		1:
			studio.banner.text=say("Поселения %d/%d · Не размещены / требуют проверки: %d","Settlements %d/%d · Unplaced / review: %d")%[s.valid_candidates,s.requested_sites,s.unmet_sites]
			studio.banner.add_theme_color_override("font_color",Color("#f2a66d") if s.unmet_sites>0 else THEME.TEXT)
			context.text=say("Не размещены: уточни требования или фиксации. Красные метки требуют проверки.","Unplaced: review requirements or locks. Red markers need review.")
		2:
			studio.banner.text=say("Дороги %d/%d · Нет пути / проверка: %d","Roads %d/%d · No path / review: %d")%[c.geometric_candidates,c.requested_routes,c.held_routes]
			studio.banner.add_theme_color_override("font_color",Color("#f2a66d") if c.held_routes>0 else THEME.TEXT)
			context.text=say("Некоторые дороги не найдены или требуют проверки. Пути пока проектные.","Some roads are unavailable or need review. These are design paths only.")
		3:
			if adopted:
				if handoff.is_empty():
					studio.banner.text=say("Принятый проект · Сводка недоступна","Accepted design · Summary unavailable")
				else:
					studio.banner.text=say("Принят как проект · Требует проверки (HOLD)","Accepted design · Needs review (HOLD)") if handoff.held else say("Принят как проект · Без проектных ограничений","Accepted design · No flagged design limits")
					studio.banner.add_theme_color_override("font_color",Color("#f2a66d") if handoff.held else THEME.TEXT)
				context.text=Handoff.next_step(handoff,studio.ru)
			else:
				studio.banner.text=say("Проект не принят: экономика ещё не рассчитана","Design not accepted: economy not calculated")
				context.text=say("Далее: профиль и каталог → сценарий → декларация.","Next: profile & catalog → scenario → declaration.")
		4:context.text=say("Сток — расчёт возможности движения воды, а не реальная вода.","Hydrology is a model of possible runoff, not actual water.")
	if adopted and advanced.button_pressed:
		context.text+="\n"+say("Параметры принятого мира меняются через явный ввод ключа/масштаба, JSON или требования.","Accepted geography is edited through explicit seed/scale, JSON or requirements.")

func _demo_available()->bool:
	# A blank workspace may have an unsaved template draft (confirmed later).
	# All accepted designs, dirty maps, unrelated layers and edit drafts
	# keep the old advanced menu, not this beginner shortcut.
	if studio.source.is_empty():
		return studio.result.is_empty() and studio.author_doc.is_empty()
	return not studio.dirty and not studio.result.is_empty() and studio.author_doc.is_empty() and not studio.author_ready() and studio.stage_picker.selected==3 and not input_active

func _demo_selected(id:int):
	if id not in [0,1] or not demo_menu.is_visible_in_tree() or demo_menu.disabled or not _demo_available():return
	if studio._resume_busy() or studio.dialog.visible or studio.resume_dialog.visible or studio.start_guide.visible:return
	studio._author_demo(id==1)

func show_stage(index:int):
	if studio.dirty or studio.result.is_empty():return
	studio.stage_picker.select(clampi(index,0,4));studio._stage_changed(index);refresh()

func move_step(direction:int):
	if studio.stage_picker.selected==4:return
	show_stage(clampi(studio.stage_picker.selected+direction,0,3))

func refuse(message:String):
	studio.status.text=say("Отклонено, текущие данные сохранены: ","Refused; current workspace unchanged: ")+message

func generate_requested():
	var spec:Dictionary=draft_spec()
	if spec.is_empty():return
	request_candidate(spec,0)

func request_candidate(spec:Variant,stage:int=0)->bool:
	var built:=W.generate(spec)
	if not built.ok:refuse(str(built.error));return false
	# Exact candidate no-op preserves the existing accepted world and author.
	if not studio.dirty and T.json_text(built.preset)==T.json_text(studio.source):
		input_active=false;draft={};show_stage(stage);return true
	var p:=prospective(built,stage)
	if p.is_empty():return false
	if not studio.source.is_empty():
		ask(p,say("Новый кандидат заменит текущий мир, включая несохранённые параметры. Изменение географии снимает прежнюю декларацию, если она есть. Исходные файлы не меняются. Заменить?",
			"The candidate replaces the current world, including unsaved parameters. Changing geography clears its prior declaration, if any. Original files remain unchanged. Replace?"));return false
	commit(p);return true

func prospective(built:Dictionary,stage:int)->Dictionary:
	var layer:String="corridors" if stage==3 else ["terrain","sites","corridors"][clampi(stage,0,2)]
	var style:int=studio.style_picker.selected
	if stage==3 and style==2:style=1
	var raster:=Image.new()
	var body:String=W.svg(built,layer,style==1,style==2)
	if body.is_empty() or raster.load_svg_from_string(body,1.0)!=OK:
		style=0;body=W.svg(built,layer,false);raster=Image.new()
		if body.is_empty() or raster.load_svg_from_string(body,1.0)!=OK:refuse("Map preview could not be rendered.");return {}
	return {"kind":"candidate","built":built,"stage":stage,"style":style,"raster":raster,"svg_sha":body.sha256_text()}

func request_author(spec:Dictionary,document:Dictionary,label_text:String,is_demo:bool)->bool:
	var checked:=D.adopt(spec,document)
	if not checked.ok:refuse(str(checked.error));return false
	var p:=prospective(checked.world,3)
	if p.is_empty():return false
	p["kind"]="author";p["adopted"]=checked;p["author"]=document;p["label"]=label_text;p["demo"]=is_demo
	var message:String=say("Проверенная декларация заменит текущие проектные данные. Это проектные решения, не физические права. Применить?",
		"The validated declaration replaces current design data. This is design intent, not physical rights. Apply?")
	if is_demo:
		if studio.source.is_empty():
			message=say("Откроется учебный архипелаг с готовым проектным расчётом. Текущий ввод шаблона будет заменён. Исходные файлы не меняются; это вымышленные данные, не физические права. Открыть?",
				"Open a sample archipelago with a design calculation. Current template input will be replaced. Original files remain unchanged; fictional data, not physical rights. Open?")
		else:
			message=say("Учебный архипелаг заменит текущую карту и проектные данные, включая несохранённый ввод. Исходные файлы не меняются; это вымышленные данные, не физические права. Открыть?",
				"The sample archipelago replaces the current world and design data, including unsaved input. Original files remain unchanged; fictional data, not physical rights. Open?")
	ask(p,message)
	return false

func ask_requirements():
	ask({"kind":"requirements"},say("Другая проверенная планировка площадок/дорог снимет принятую декларацию. Отмена черновика или отказ сохранят текущие данные. Открыть требования?",
		"Applying different validated sites/routes clears the accepted declaration. Cancelling the draft or a refusal preserves current data. Open requirements?"))

func ask_clear():
	ask({"kind":"clear"},say("Снять принятую декларацию? Карта кандидатов сохранится; файлы не меняются.","Clear the accepted declaration? Candidate map and files remain unchanged."))

func ask(value:Dictionary,message:String):
	if confirm.visible:return
	pending=value;pending["pin"]=studio._resume_pin()
	confirm.dialog_text=message;confirm.popup_centered(Vector2i(590,230))

func cancel_pending():pending={}

func _confirm():
	if pending.is_empty():return
	var p:Dictionary=pending;pending={}
	if not studio.visible or p.pin!=studio._resume_pin():
		refuse("Current workspace changed since preview.");return
	commit(p)

func commit(p:Dictionary):
	if p.kind=="requirements":studio._requirements(true);return
	if p.kind=="clear":studio._clear_author(true);return
	input_active=false;draft={};studio.action="";studio.map_pin=""
	studio.stage_picker.select(int(p.stage));studio.style_picker.select(int(p.style))
	if p.kind=="author":
		studio._drop_author();studio.hydro_result={};studio.hydro_error=""
		studio.result=p.built;studio.source=p.built.preset;studio.dirty=false
		studio.author_doc=p.author;studio.author_result=p.adopted;studio.author_label=p.label;studio.author_demo=p.demo
		studio.populate(studio.source);studio._render(p.raster,p.svg_sha);studio._exports()
	else:studio._accept_built(p.built,p.raster,p.svg_sha)

func resumed():
	input_active=false;draft={};cancel_pending();refresh()
