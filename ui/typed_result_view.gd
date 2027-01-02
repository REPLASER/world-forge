extends VBoxContainer
## Read-only view of the exact typed-plan report. No production or unit conversion.
const P=preload("res://ui/studio_theme.gd")
const HOLD:=Color("#efba86")
const OK_COLOR:=Color("#c3dbb4")
const DASH:="—"
var ru:=true
var demo:=""
var report:Dictionary={}
var summary_values:Array[Label]=[]
var summary_titles:Array[Label]=[]
var tabs:TabContainer
var resource_tree:Tree
var work_tree:Tree
var resource_details:RichTextLabel
var work_details:RichTextLabel
var resource_items:Dictionary={}
var work_items:Dictionary={}

func say(a:String,b:String)->String:return a if ru else b

func _ready():
	add_theme_constant_override("separation",8)
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	var strip:=HBoxContainer.new();add_child(strip);strip.add_theme_constant_override("separation",8)
	for i in 4:
		var card:=PanelContainer.new();strip.add_child(card);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel",P.box(P.PANEL,P.STROKE,1,6,8))
		var stack:=VBoxContainer.new();card.add_child(stack);stack.add_theme_constant_override("separation",2)
		var caption:=Label.new();stack.add_child(caption);caption.add_theme_font_size_override("font_size",13)
		caption.add_theme_color_override("font_color",P.MUTED);caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		var value:=Label.new();stack.add_child(value);value.add_theme_font_size_override("font_size",21)
		summary_titles.append(caption);summary_values.append(value)
	tabs=TabContainer.new();add_child(tabs);tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var local:=P.make()
	local.set_stylebox("panel","TabContainer",P.box(P.PANEL,P.STROKE,1,6,8))
	local.set_stylebox("tab_selected","TabContainer",P.box(P.PANEL.lightened(.08),P.GOLD,1,5,8))
	local.set_stylebox("tab_unselected","TabContainer",P.box(P.BG,P.STROKE,1,5,8))
	local.set_stylebox("tab_hovered","TabContainer",P.box(P.PANEL.lightened(.12),P.FOCUS,1,5,8))
	local.set_color("font_selected_color","TabContainer",P.GOLD)
	local.set_color("font_unselected_color","TabContainer",P.MUTED)
	tabs.theme=local
	var stock:=make_page(7);resource_tree=stock.tree;resource_details=stock.details
	var ops:=make_page(5);work_tree=ops.tree;work_details=ops.details
	hide()

func make_page(columns:int)->Dictionary:
	var page:=VBoxContainer.new();tabs.add_child(page);page.add_theme_constant_override("separation",6)
	var tree:=Tree.new();page.add_child(tree);tree.columns=columns;tree.hide_root=true
	tree.size_flags_vertical=Control.SIZE_EXPAND_FILL;tree.column_titles_visible=true;tree.select_mode=Tree.SELECT_ROW
	tree.add_theme_font_size_override("font_size",15);tree.add_theme_font_size_override("title_button_font_size",13)
	tree.add_theme_color_override("font_color",P.TEXT);tree.add_theme_color_override("font_selected_color",P.TEXT)
	tree.add_theme_color_override("title_button_color",P.MUTED)
	tree.add_theme_stylebox_override("panel",P.box(P.BG,P.STROKE.darkened(.3),1,4,4))
	tree.add_theme_stylebox_override("selected",P.box(P.PANEL.lightened(.12),P.STROKE,1,3,2))
	tree.add_theme_stylebox_override("selected_focus",P.box(P.PANEL.lightened(.12),P.FOCUS,1,3,2))
	tree.set_column_custom_minimum_width(0,210)
	for i in range(1,columns):tree.set_column_custom_minimum_width(i,72)
	if columns==5:tree.set_column_custom_minimum_width(4,240)
	var details:=RichTextLabel.new();page.add_child(details);details.custom_minimum_size.y=78
	details.add_theme_font_size_override("normal_font_size",14);details.scroll_active=true;details.selection_enabled=true
	details.bbcode_enabled=false
	tree.item_selected.connect(_selected.bind(tree,details))
	return {"tree":tree,"details":details}

func _selected(tree:Tree,details:RichTextLabel):
	var item:=tree.get_selected()
	if item!=null:details.text=str(item.get_metadata(0));details.scroll_to_line(0)

func unit(key:String)->String:
	if not ru:return key
	return str({"g":"г","ml":"мл","J":"Дж","each":"шт.","min":"мин","worker_min":"раб.-мин","slot_min":"слот-мин","mm":"мм"}.get(key,key))

func amount(n:Variant,u:String)->String:return str(int(n))+" "+unit(u)

func title(id:String)->String:
	# Only exact bundled examples receive translated display names.
	# User-authored identifiers are never rewritten or guessed.
	if demo.is_empty():return id
	var names:Dictionary={
		"wool":["Шерсть","Wool"],"cloth":["Ткань","Cloth"],"fiber_residue":["Остатки волокна","Fiber residue"],
		"tool_each":["Инструменты","Tools"],"tool_mass_view":["Масса инструментов (справка)","Tool mass (reference)"],
		"cart_cargo_flow":["Перевозка груза","Cart cargo flow"],"repair_request":["Заявки на ремонт","Repair requests"],
		"craft_work":["Рабочее время","Craft work"],"wool_source":["Поступление шерсти","Wool supply"],
		"weave":["Ткачество","Weaving"],"tool_mass_display":["Пересчёт массы (справка)","Tool mass reference"],
		"residue_sink":["Отвод остатков","Residue outflow"],"repair":["Ремонт","Repair"],
		"oxygen_feed":["Исходный кислород","Oxygen feed"],"oxygen_buffer":["Запас кислорода","Oxygen buffer"],
		"water_volume":["Объём воды","Water volume"],"water_mass_view":["Масса воды (справка)","Water mass (reference)"],
		"battery_energy":["Энергия","Battery energy"],"supply_flow":["Поток снабжения","Supply flow"],
		"dock_request":["Заявки на стыковку","Dock requests"],"dock_slot":["Время места стыковки","Dock slot time"],
		"external_oxygen_source":["Поступление кислорода","Oxygen supply"],"oxygen_accounting":["Учёт кислорода","Oxygen accounting"],
		"water_display":["Пересчёт воды (справка)","Water reference"],"energy_sink":["Расход энергии","Energy outflow"],"dock":["Стыковка","Dock"]
	}
	return str(names[id][0 if ru else 1]) if names.has(id) else id

func heading(tree:Tree,item:TreeItem,text:String)->TreeItem:
	var row:=tree.create_item(item);row.set_text(0,text)
	row.set_expand_right(0,true);row.set_custom_color(0,P.GOLD)
	for c in tree.columns:row.set_selectable(c,false)
	return row

func add_row(tree:Tree,parent:TreeItem,cells:Array,detail:String,warning:bool=false,key:String="")->TreeItem:
	var row:=tree.create_item(parent)
	for i in cells.size():
		row.set_text(i,str(cells[i]))
		row.set_tooltip_text(i,str(cells[i]) if i>0 else (str(cells[i])+"\n"+key))
	row.set_metadata(0,detail)
	if warning:row.set_custom_color(0,HOLD)
	return row

func fields(tree:Tree,headings:Array):
	tree.clear()
	for i in headings.size():tree.set_column_title(i,headings[i])

func set_result(value:Dictionary,language_ru:bool,example:String):
	var tab:int=tabs.current_tab;report=value;ru=language_ru;demo=example
	if value.is_empty():
		resource_tree.clear();work_tree.clear();resource_items.clear();work_items.clear()
		resource_details.text="";work_details.text=""
		for item in summary_values:item.text=""
		hide();return
	var shortages:=0;var blocked:=0;var requests:=0
	for r in report.stock_rows:
		if int(r.unmet_base)>0:shortages+=1
	for p in report.process_rows:
		if int(p.blocked_batches)>0:blocked+=1
	for r in report.request_rows:
		if int(r.unmet_base)>0:requests+=1
	var captions:=[say("Ресурсы с дефицитом","Stock types short"),say("Процессы с ограничениями","Processes blocked"),say("Виды незакрытых заявок","Request types short"),say("Занято / доступно","Elapsed used / budget")]
	var vals:=[str(shortages),str(blocked),str(requests),"%d / %d %s"%[report.elapsed.used_base,report.elapsed.budget_base,unit("min")]]
	for i in 4:
		summary_titles[i].text=captions[i];summary_values[i].text=vals[i]
		summary_values[i].add_theme_color_override("font_color",HOLD if i<3 and vals[i]!="0" else P.TEXT)
	tabs.set_tab_title(0,say("Ресурсы","Resources"));tabs.set_tab_title(1,say("Работы и ограничения","Work & limits"))
	fill_resources();fill_work();tabs.current_tab=clampi(tab,0,1);show()

func fill_resources():
	fields(resource_tree,[say("Ресурс","Resource"),say("Ед.","Unit"),say("Запас / лимит","Start / budget"),say("Нужно","Demand"),say("Выдано / занято","Allocated / used"),say("Дефицит","Short"),say("Остаток","Remaining")])
	resource_items.clear()
	var root_item:=resource_tree.create_item()
	var stock:=heading(resource_tree,root_item,say("МАТЕРИАЛЬНЫЕ ЗАПАСЫ","MATERIAL STOCKS"))
	var first:TreeItem=null
	for r in report.stock_rows:
		var u:String=r.base_unit;var id:String=r.resource
		var d:String=say("ID: ","ID: ")+id+" · "+u+"\n"+say("Начало","Opening")+" "+amount(r.opening_base,u)+" · "+say("Произведено","Produced")+" "+amount(r.balanced_produced_base,u)+" · "+say("Поступило извне","External in")+" "+amount(r.external_in_base,u)+"\n"+say("Потреблено в процессах","Consumed in processes")+" "+amount(r.balanced_consumed_base,u)+" · "+say("Отведено наружу","External out")+" "+amount(r.external_out_base,u)+"\n"+say("Выдано на спрос","Allocated to demand")+" "+amount(r.delivered_base,u)+" · "+say("Остаток","Remaining")+" "+amount(r.remaining_base,u)+" · "+say("Дефицит","Unmet")+" "+amount(r.unmet_base,u)
		var row:=add_row(resource_tree,stock,[title(id),unit(u),r.opening_base,r.demand_base,r.delivered_base,r.unmet_base,r.remaining_base],d,int(r.unmet_base)>0,id)
		if int(r.unmet_base)>0:row.set_custom_color(5,HOLD)
		resource_items[id]=row
		if first==null and int(r.unmet_base)>0:first=row
	if not report.request_rows.is_empty():
		var section:=heading(resource_tree,root_item,say("ЗАЯВКИ НА УСЛУГИ (ПЛАН)","SERVICE REQUESTS (PLAN)"))
		for r in report.request_rows:
			var id:String=r.resource;var u:String=r.base_unit
			var d:=id+" · "+u+"\n"+say("Нужно","Demand")+" "+amount(r.demand_base,u)+" · "+say("Учтено в плане","Accounted in plan")+" "+amount(r.delivered_base,u)+" · "+say("Не закрыто","Unmet")+" "+amount(r.unmet_base,u)+"\n"+say("Это не выполненная в игре услуга.","This is not a service executed in a game.")
			var row:=add_row(resource_tree,section,[title(id),unit(u),DASH,r.demand_base,r.delivered_base,r.unmet_base,DASH],d,int(r.unmet_base)>0,id)
			if int(r.unmet_base)>0:row.set_custom_color(5,HOLD)
			resource_items[id]=row
	if not report.capacity_rows.is_empty():
		var section:=heading(resource_tree,root_item,say("ЛИМИТЫ РАБОТ / МОЩНОСТЕЙ","WORK / CAPACITY BUDGETS"))
		for r in report.capacity_rows:
			var id:String=r.resource;var u:String=r.base_unit
			var d:=id+" · "+u+"\n"+say("Доступно","Budget")+" "+amount(r.budget_base,u)+" · "+say("Занято","Used")+" "+amount(r.used_base,u)+" · "+say("Осталось","Remaining")+" "+amount(r.remaining_base,u)
			resource_items[id]=add_row(resource_tree,section,[title(id),unit(u),r.budget_base,DASH,r.used_base,DASH,r.remaining_base],d,false,id)
	var timing:=heading(resource_tree,root_item,say("ВРЕМЯ ПОСЛЕДОВАТЕЛЬНОГО ПЛАНА","SERIAL PLAN TIME"))
	var t:Dictionary=report.elapsed
	var time_row:=add_row(resource_tree,timing,[say("Общее время","Elapsed time"),unit("min"),t.budget_base,DASH,t.used_base,DASH,t.remaining_base],say("Период","Period")+" "+amount(t.period_base,"min")+" · "+say("Доступно","Budget")+" "+amount(t.budget_base,"min")+" · "+say("Занято","Used")+" "+amount(t.used_base,"min")+" · "+say("Осталось","Remaining")+" "+amount(t.remaining_base,"min"),false,"elapsed")
	if first==null:first=time_row
	first.select(0);_selected(resource_tree,resource_details)

func reason(code:String)->String:
	match code:
		"HOLD_BATCH_LIMIT":return say("Лимит партий","Batch limit")
		"HOLD_REPRESENTATION_ONLY":return say("Только справка, не производство","Reference only, not production")
		"HOLD_UNKNOWN_DURATION":return say("Не задано время","Duration unknown")
		"HOLD_ELAPSED_BUDGET":return say("Не хватает времени","Elapsed budget")
		"HOLD_CAPACITY":return say("Лимит мощности","Capacity budget")
		"HOLD_INSUFFICIENT_INPUT":return say("Не хватает сырья","Insufficient input")
		"HOLD_EXTERNAL_ALLOWANCE":return say("Лимит внешнего учёта","External allowance")
		"HOLD_REQUEST_LIMIT":return say("Лимит заявок","Request limit")
	return code

func reason_text(row:Dictionary,planned:int)->String:
	if planned==0:return say("Не запланировано","Not planned")
	if row.limits.is_empty():return say("Учтено в плане","Accounted in plan")
	return reason(row.limits[0].code)+(" +%d"%(row.limits.size()-1) if row.limits.size()>1 else "")

func limit_details(rows:Array)->String:
	if rows.is_empty():return say("Ограничения: не отмечены.","Limits: none marked.")
	var lines:=PackedStringArray()
	for r in rows:
		var line:String=reason(r.code)+" ["+r.code+"] · "+r.id+" · "+say("максимум","max")+" "+str(r.max_count)
		if r.has("available_base"):line+=" · "+say("доступно","available")+" "+amount(r.available_base,r.base_unit)+" / "+say("на операцию","per operation")+" "+amount(r.per_batch_base,r.base_unit)
		lines.append(line)
	return "\n".join(lines)

func quantities(rows:Array)->String:
	var values:=PackedStringArray()
	for r in rows:values.append(title(r.resource)+" ["+r.resource+"]: "+amount(r.accounted_base,r.base_unit)+" ("+say("на операцию","per operation")+" "+amount(r.per_batch_base,r.base_unit)+")")
	return " · ".join(values) if not values.is_empty() else DASH

func fill_work():
	fields(work_tree,[say("Операция / учёт","Operation / account"),say("Учтено / план","Accounted / plan"),say("Заблокировано","Blocked"),say("Время","Time"),say("Ограничение / остаток","Limit / remaining")])
	work_items.clear()
	var root_item:=work_tree.create_item();var first:TreeItem=null
	var section:=heading(work_tree,root_item,say("ПРОЦЕССЫ · ПАРТИИ","PROCESSES · BATCHES"))
	for r in report.process_rows:
		var id:String=r.id
		var d:=id+" · "+str(r.mode)+" · "+say("Разрешённый предел партий","Declared batch limit")+" "+str(r.batch_limit)+"\n"+say("Входы","Inputs")+": "+quantities(r.inputs)+"\n"+say("Выходы","Outputs")+": "+quantities(r.outputs)+"\n"+say("Мощности","Capacity")+": "+quantities(r.capacity)+"\n"+say("Время на партию","Duration per batch")+": "+(say("не задано","unknown") if r.duration_per_batch_base==null else amount(r.duration_per_batch_base,"min"))+"\n"+limit_details(r.limits)
		if r.reference!=null:d+="\n"+say("Основание учёта","Accounting reference")+": "+str(r.reference)
		var row:=add_row(work_tree,section,[title(id),"%d / %d"%[r.completed_batches,r.planned_batches],r.blocked_batches,amount(r.elapsed_used_base,"min"),reason_text(r,int(r.planned_batches))],d,int(r.blocked_batches)>0,id)
		if int(r.blocked_batches)>0:row.set_custom_color(2,HOLD);row.set_custom_color(4,HOLD)
		work_items[id]=row
		if first==null:first=row
	if not report.service_rows.is_empty():
		var services:=heading(work_tree,root_item,say("УСЛУГИ · ЗАДАЧИ (ПЛАН)","SERVICES · TASKS (PLAN)"))
		for r in report.service_rows:
			var id:String=r.id
			var d:=id+"\n"+say("Заявка","Request")+": "+quantities([r.request])+"\n"+say("Мощности","Capacity")+": "+quantities(r.capacity)+"\n"+say("Время на задачу","Duration per task")+": "+(say("не задано","unknown") if r.duration_per_task_base==null else amount(r.duration_per_task_base,"min"))+"\n"+limit_details(r.limits)+"\n"+say("Фактическое оказание услуги не проверяется.","Actual service execution is not verified.")
			var row:=add_row(work_tree,services,[title(id),"%d / %d"%[r.completed_tasks,r.planned_tasks],r.blocked_tasks,amount(r.elapsed_used_base,"min"),reason_text(r,int(r.planned_tasks))],d,int(r.blocked_tasks)>0,id)
			if int(r.blocked_tasks)>0:row.set_custom_color(2,HOLD);row.set_custom_color(4,HOLD)
			work_items[id]=row
			if first==null:first=row
	if not report.external_budgets.is_empty():
		var external:=heading(work_tree,root_item,say("ВНЕШНИЕ ПОСТУПЛЕНИЯ И ОТВОД · ЛИМИТЫ","EXTERNAL INFLOW & OUTFLOW · ALLOWANCES"))
		for r in report.external_budgets:
			var key:String=r.process+"|"+r.resource;var u:String=r.base_unit
			var d:String=key+" · "+r.direction+"\n"+say("Лимит","Allowance")+" "+amount(r.allowance_base,u)+" · "+say("Учтено","Used")+" "+amount(r.used_base,u)+" · "+say("Осталось","Remaining")+" "+amount(r.remaining_base,u)+"\n"+str(r.reference)+"\n"+say("Не подтверждает право или реальный источник.","Does not establish rights or an actual source.")
			var row:=add_row(work_tree,external,[title(r.resource)+" · "+(say("приход","in") if r.direction=="IN" else say("отвод","out")),amount(r.used_base,u)+" / "+amount(r.allowance_base,u),DASH,DASH,amount(r.remaining_base,u)],d,false,key)
			work_items[key]=row
			if first==null:first=row
	if not report.flow_rows.is_empty():
		var flows:=heading(work_tree,root_item,say("ПОТОКИ · НЕ РАССЧИТЫВАЮТСЯ","FLOWS · NOT MODELED"))
		for r in report.flow_rows:
			var row:=add_row(work_tree,flows,[title(r.resource),DASH,DASH,DASH,say("Не моделируется","Not modeled")],r.resource+" · "+r.base_unit+" · "+r.state,false,r.resource)
			work_items[r.resource]=row
			if first==null:first=row
	if first!=null:first.select(0);_selected(work_tree,work_details)
	else:work_details.text=say("Нет заданных операций.","No declared operations.")
