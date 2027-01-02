extends RefCounted
## Display-only summary of an already accepted design; no recomputation, writes or rights.
const D=preload("res://core/adoption.gd")

static func say(ru:bool,a:String,b:String)->String:return a if ru else b

static func snapshot(adopted:Dictionary)->Dictionary:
	if not adopted.get("ok",false):return {}
	var actual:Dictionary=adopted.value;var report:Dictionary=adopted.report
	var project:Dictionary=report.project_report;var region:Dictionary=project.region
	var bundle:Dictionary=adopted.bundle;var world:Dictionary=bundle.world
	var buildings:=0;var unmet:=0;var shortages:Array=[];var routes:Array=[];var plans:Array=[];var reasons:Array=[]
	for site in project.sites:buildings+=int(site.planned_building_total)
	for site in region.sites:
		for resource in region.resource_order:
			var n:int=int(site.ledger[resource].unmet)
			unmet+=n
			if n>0:shortages.append({"site":site.id,"resource":resource,"unmet":n})
	var bound:=D.lookup(region.routes,"id")
	for row in actual.route_approvals:
		if not bound.has(row.route_id):return {}
		var route:Dictionary=bound[row.route_id]
		routes.append({"id":row.route_id,"enabled":row.source_state=="DECLARED_DESIGN","used":route.used,"configured":route.configured_capacity,"active":route.active_capacity})
	var site_approvals:=D.lookup(actual.site_approvals,"site_id")
	for item in world.sites:
		if item.local_plan_file==null:continue
		var name:String=str(item.local_plan_file)
		if not bundle.files.has(name) or not site_approvals.has(item.site_id):return {}
		var mm:int=int(site_approvals[item.site_id].cell_mm)
		plans.append({"file":"bundle/"+name,"cell_mm":mm,"site":item.site_id})
	for issue in report.diagnostics:
		reasons.append({"scope":"atlas","level":issue.level,"code":issue.code,"ids":issue.ids})
	for issue in world.placement_diagnostics:
		reasons.append({"scope":"placement","level":"HOLD","code":issue.code,"ids":issue.site_ids})
	var held:bool=actual.atlas_status!="PASS_DESIGN_ONLY" or world.bundle_status!="DESIGN_ONLY" or not actual.regional_complete or not actual.all_local_plans_generated
	return {"sites":project.sites.size(),"plans":world.planned_site_count,"buildings":buildings,"placements":world.placement_rows,"enabled":actual.enabled_routes,"disabled":actual.disabled_routes,"unmet":unmet,"shortages":shortages,"routes":routes,"local_plans":plans,"atlas_status":actual.atlas_status,"bundle_status":world.bundle_status,"regional_complete":actual.regional_complete,"all_local_plans":actual.all_local_plans_generated,"atlas_holds":report.holds,"placement_holds":world.placement_diagnostics.size(),"held":held,"reasons":reasons,"files":D.OUTER_FILES.size()+bundle.files.size()}

static func metric_cards(data:Dictionary,ru:bool)->Array:
	if data.is_empty():return []
	var declared:int=int(data.enabled)+int(data.disabled)
	return [
		{"caption":say(ru,"Планы поселений","Settlement plans"),"value":"%d/%d"%[data.plans,data.sites],"help":say(ru,"Созданные локальные планы / все поселения проекта.","Generated local plans / all design settlements."),"attention":data.plans!=data.sites},
		{"caption":say(ru,"Здания по плану","Planned buildings"),"value":str(data.buildings),"help":say(ru,"Здания в проектных планах, не физически построенные объекты.","Buildings in design plans, not physically built objects."),"attention":false},
		{"caption":say(ru,"Маршруты вкл.","Routes enabled") if declared>0 else say(ru,"Нет маршрутов","No declared routes"),"value":"%d/%d"%[data.enabled,declared] if declared>0 else "—","help":say(ru,"Включённые / все явно заданные маршруты. Это декларация, а не факт проезда.","Enabled / all explicitly declared routes. This is a declaration, not proof of a traversable road.") if declared>0 else say(ru,"В проекте нет явно заданных маршрутов.","No explicit routes are declared in this design."),"attention":data.disabled>0},
		{"caption":say(ru,"Суммарный дефицит","Total unmet"),"value":say(ru,"%d г","%d g")%data.unmet,"help":say(ru,"Сумма неудовлетворённых потребностей по всем ресурсам региона.","Unmet demand summed across all regional resources."),"attention":data.unmet>0}
	]

# First lines are the actionable exact IDs and quantities; full summary and
# original ledger remain below in the same selectable scrolling details.
static func detail_lines(data:Dictionary,ru:bool)->PackedStringArray:
	var out:=PackedStringArray([])
	if data.is_empty():return out
	if not data.routes.is_empty():
		var r:Dictionary=data.routes[0]
		out.append(say(ru,"%s: %d из %d г (%s)","%s: %d of %d g (%s)")%[r.id,r.used,r.configured,say(ru,"включён","enabled") if r.enabled else say(ru,"отключён","disabled")]+(" · "+say(ru,"первый маршрут","first route") if data.routes.size()>1 else ""))
	if not data.shortages.is_empty():
		var q:Dictionary=data.shortages[0]
		out.append(say(ru,"%s / %s: не хватает %d г","%s / %s: unmet %d g")%[q.site,q.resource,q.unmet])
	out.append_array(lines(data,ru))
	return out

static func lines(data:Dictionary,ru:bool)->PackedStringArray:
	var out:=PackedStringArray([])
	if data.is_empty():return out
	out.append(say(ru,"Результат: планы %d/%d · зданий по плану %d · строк размещения %d","Result: plans %d/%d · planned buildings %d · placement rows %d")%[data.plans,data.sites,data.buildings,data.placements])
	var path:String=say(ru,"Маршруты: %d вкл. / %d откл.","Routes: %d enabled / %d disabled")%[data.enabled,data.disabled]
	if not data.routes.is_empty():
		var r:Dictionary=data.routes[0]
		path+=" | "+say(ru,"%s: %d из %d г (%s)","%s: %d of %d g (%s)")%[r.id,r.used,r.configured,say(ru,"включён","enabled") if r.enabled else say(ru,"отключён","disabled")]
		if data.routes.size()>1:path+=" · "+say(ru,"первый маршрут","first route")
	out.append(path)
	var deficit:String=say(ru,"Суммарный дефицит: %d г","Total unmet: %d g")%data.unmet
	if not data.shortages.is_empty():
		var q:Dictionary=data.shortages[0]
		deficit+=" | "+say(ru,"%s / %s: не хватает %d г","%s / %s: unmet %d g")%[q.site,q.resource,q.unmet]
	out.append(deficit)
	out.append(say(ru,"Ограничения: атлас %d · размещение %d; %s","Review items: atlas %d · placement %d; %s")%[data.atlas_holds,data.placement_holds,"HOLD" if data.held else "PASS_DESIGN_ONLY"])
	return out

static func exact_reasons(data:Dictionary,ru:bool)->PackedStringArray:
	var out:=PackedStringArray([])
	for q in data.get("reasons",[]):
		out.append(say(ru,"Проверка ","Review ")+str(q.scope)+" | "+str(q.level)+" "+str(q.code)+(" | "+str(q.ids) if not q.ids.is_empty() else ""))
	return out

static func next_step(data:Dictionary,ru:bool)->String:
	if data.is_empty():return say(ru,"Сначала проверь данные проекта.","Review design data first.")
	if data.held:
		return say(ru,"Далее: «Баланс региона». Планы можно экспортировать с ограничениями.","Next: Regional balance. Plans may be exported with review items.")
	return say(ru,"Далее: «Результат и экспорт…». Физическая проверка отдельно.","Next: Review & export… Physical verification is separate.")

static func local_plan_help(data:Dictionary,ru:bool)->PackedStringArray:
	var out:=PackedStringArray([])
	if data.local_plans.is_empty():
		out.append(say(ru,"Готовых локальных планов нет: см. ограничения.","No local plans are available: review the limitations."))
		return out
	var names:=PackedStringArray([]);var fine_scale:=false
	for i in data.local_plans.size():
		var row:Dictionary=data.local_plans[i]
		if int(row.cell_mm)%500!=0:fine_scale=true
		if i<3:names.append("%s (%s %s)"%[row.file,str(float(row.cell_mm)/1000.0),say(ru,"м/клетка","m/cell")])
	out.append(say(ru,"Локальные планы: ","Local plans: ")+" · ".join(names)+(say(ru," · ещё %d"," · plus %d")%(data.local_plans.size()-3) if data.local_plans.size()>3 else ""))
	out.append(say(ru,"Назад → Домой → Открыть проект → План поселения (.json) → Экспорт 3D (.tscn). Масштаб из bundle/world.json.","Back → Home → Open a project → Settlement plan (.json) → 3D export (.tscn). Scale from bundle/world.json."))
	if fine_scale:out.append(say(ru,"Шаг масштаба в редакторе 0,5 м. Для точного дробного масштаба используй CLI scene; не округляй.","Editor scale steps are 0.5 m. For exact finer spacing, use CLI scene; do not round."))
	return out

static func export_sections(data:Dictionary,ru:bool)->Array:
	return [
		{"title":say(ru,"Результат","Result"),"body":"\n".join(lines(data,ru))},
		{"title":say(ru,"Файлы","Files"),"body":"\n".join(PackedStringArray([
			say(ru,"Локальная папка: %d файлов JSON/CSV (пресет, декларация, отчёты, планы и placements.csv).","Local folder: %d JSON/CSV files (preset, declaration, reports, plans and placements.csv).")%data.files,
			say(ru,"Отдельно: «Экспорт черновой карты» даёт terrain.obj и SVG. Сцены TSCN создаются из отдельных планов в редакторе поселений.","Separate: Export draft map contains terrain.obj and SVG. TSCN scenes come from individual plans in the settlement editor."),
			say(ru,"Масштаб плана — в bundle/world.json (в редакторе шаг 0,5 м; для более точного шага — CLI scene).","Plan scale is in bundle/world.json (editor steps 0.5 m; finer exact scale via CLI scene).")
		]))},
		{"title":say(ru,"Ограничения и приватность","Limitations & privacy"),"body":"\n".join(PackedStringArray([
			say(ru,"Это текущий принятый проект, не незавершённый ввод. Высота Y размещений не подтверждена; нет физической проверки, навигации или прав.","This is the current accepted design, not pending input. Placement elevation Y is unverified; no physical verification, navigation or rights."),
			say(ru,"Полные координаты и запасы автора могут быть приватными. Новая папка, без перезаписи. Продолжить?","Full author coordinates and stocks may be private. New folder, no overwrite. Continue?")
		]))}
	]

static func export_prompt(data:Dictionary,ru:bool)->String:
	var out:=PackedStringArray([])
	for section in export_sections(data,ru):out.append(section.title+"\n"+section.body)
	return "\n\n".join(out)
