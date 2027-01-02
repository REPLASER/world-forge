extends RefCounted
## Bounded, opt-in, single serial planning interval. Never executes a game,
## migrates v3 or treats representation conversions as stock creation.
const F=preload("res://core/forge.gd")
const V=preload("res://core/ruleset.gd")
const T=preload("res://core/terrain.gd")
const MAX_BASE:=V.MAX_BASE
const MAX_COUNT:=10000
const STOCK_FIELDS=["opening_base","balanced_produced_base","balanced_consumed_base","external_in_base","external_out_base","demand_base","delivered_base","unmet_base","remaining_base"]

static func indexed(rows:Array)->Dictionary:
	var out:Dictionary={}
	for row in rows:out[row.id]=row
	return out

static func zero_qty(row:Variant,units:Dictionary,resources:Dictionary,kinds:Array)->Dictionary:
	if not V.shape(row,["resource","amount","unit"]) or not V.identifier(row.resource) or not resources.has(row.resource) or not F.valid_int(row.amount,0,V.MAX_AMOUNT) or not V.identifier(row.unit) or not units.has(row.unit):
		return F.issue("Explicit quantity needs known resource, unit and bounded nonnegative integer.")
	var r:Dictionary=resources[row.resource];var dimension:String=units[r.unit].dimension
	if not r.kind in kinds or units[row.unit].dimension!=dimension:return F.issue("Incompatible resource kind or quantity dimension.")
	if int(row.amount)>0:return V.resource_qty(row,units,resources,kinds)
	return {"ok":true,"value":{"resource":row.resource,"kind":r.kind,"amount":0,"unit":row.unit,"dimension":dimension,"base_unit":V.BASE_UNITS[dimension],"base_amount":0}}

static func zero_time(row:Variant,units:Dictionary)->Dictionary:
	if not V.shape(row,["amount","unit"]) or not F.valid_int(row.amount,0,V.MAX_AMOUNT) or not V.identifier(row.unit) or not units.has(row.unit) or units[row.unit].dimension!="elapsed_time":
		return F.issue("Explicit elapsed budget needs a known elapsed-time unit and bounded nonnegative amount.")
	if int(row.amount)==0:return {"ok":true,"value":{"base_amount":0,"dimension":"elapsed_time","base_unit":"min"}}
	return V.bare_qty(row,units,"elapsed_time")

static func exact_budget(values:Variant,units:Dictionary,resources:Dictionary,kind:String)->Dictionary:
	var expected:Dictionary={}
	for k in resources:
		if resources[k].kind==kind:expected[k]=true
	if not values is Array or values.size()!=expected.size():return F.issue("Provide every "+kind+" resource quantity explicitly, including zero.")
	var out:Dictionary={}
	for row in values:
		var q:=zero_qty(row,units,resources,[kind])
		if not q.ok:return q
		if not expected.has(q.value.resource) or out.has(q.value.resource):return F.issue("Unknown or duplicate "+kind+" quantity.")
		out[q.value.resource]=q.value
	return {"ok":true,"value":out}

static func bounded_products(rows:Array,count:int)->bool:
	for row in rows:
		if int(row.base_amount)*count>MAX_BASE:return false
	return true

static func checked_scenario(doc:Dictionary,review:Dictionary,scenario:Variant)->Dictionary:
	if not V.shape(scenario,["schema","ruleset_id","period_id","execution_mode","opening","stock_demands","service_demands","capacity_budgets","elapsed_budget","processes","services","external_budgets"]) or scenario.schema!="wf.typed_plan.v1" or scenario.ruleset_id!=doc.id or scenario.period_id!=doc.period.id or scenario.execution_mode!="SERIAL_PROCESSES_THEN_SERVICES":
		return F.issue("Expected wf.typed_plan.v1 for this exact ruleset/period and explicit serial mode; no migration.")
	if review.period.duration==null:return F.issue("Typed planning requires a declared finite period duration, not an assumed interval.")
	var units:=indexed(doc.units);var resources:=indexed(doc.resources)
	var opening:=exact_budget(scenario.opening,units,resources,"STOCK")
	var demand:=exact_budget(scenario.stock_demands,units,resources,"STOCK")
	var requests:=exact_budget(scenario.service_demands,units,resources,"SERVICE_REQUEST")
	var capacity:=exact_budget(scenario.capacity_budgets,units,resources,"CAPACITY")
	var elapsed:=zero_time(scenario.elapsed_budget,units)
	for checked in [opening,demand,requests,capacity,elapsed]:
		if not checked.ok:return checked
	if elapsed.value.base_amount>review.period.duration.base_amount:return F.issue("Explicit serial elapsed budget exceeds declared period.")
	var proc_by_id:=indexed(review.processes);var service_by_id:=indexed(review.services)
	if not scenario.processes is Array or scenario.processes.size()!=proc_by_id.size() or not scenario.services is Array or scenario.services.size()!=service_by_id.size():
		return F.issue("Plan every declared process/service exactly once and in explicit author order, including zero counts.")
	var process_rows:Array=[];var service_rows:Array=[];var seen:Dictionary={}
	for row in scenario.processes:
		if not V.shape(row,["id","planned_batches","batch_limit","duration","capacity"]) or not V.identifier(row.id) or not proc_by_id.has(row.id) or seen.has(row.id) or not F.valid_int(row.planned_batches,0,MAX_COUNT) or not F.valid_int(row.batch_limit,0,MAX_COUNT):
			return F.issue("Unknown/duplicate process or missing/invalid planned batch count and explicit batch limit.")
		seen[row.id]=true
		var p:Dictionary=proc_by_id[row.id]
		var duration:=V.optional_qty(row.duration,units,"elapsed_time")
		var cap:=V.amounts(row.capacity,units,resources,["CAPACITY"],8)
		if not duration.ok:return duration
		if not cap.ok:return cap
		var n:int=int(row.planned_batches)
		if not bounded_products(p.inputs+p.outputs+cap.value,n) or (duration.value!=null and int(duration.value.base_amount)*n>MAX_BASE):
			return F.issue("Process planned canonical quantity exceeds planning bound.")
		process_rows.append({"id":row.id,"definition":p,"planned":n,"batch_limit":int(row.batch_limit),"duration":duration.value,"capacity":cap.value})
	seen.clear()
	for row in scenario.services:
		if not V.shape(row,["id","planned_tasks"]) or not V.identifier(row.id) or not service_by_id.has(row.id) or seen.has(row.id) or not F.valid_int(row.planned_tasks,0,MAX_COUNT):
			return F.issue("Unknown/duplicate service or invalid explicit task count.")
		seen[row.id]=true
		var s:Dictionary=service_by_id[row.id];var n:int=int(row.planned_tasks)
		if not bounded_products([s.request]+s.capacity,n) or (s.duration!=null and int(s.duration.base_amount)*n>MAX_BASE):
			return F.issue("Service planned canonical quantity exceeds planning bound.")
		service_rows.append({"id":row.id,"definition":s,"planned":n})
	# Finite external allowances are explicit per source/sink process and
	# affected stock resource. They are accounting declarations, never rights.
	var ext_expected:Dictionary={}
	for p in review.processes:
		if p.mode not in ["SOURCE","SINK"]:continue
		var rows:Array=p.outputs if p.mode=="SOURCE" else p.inputs
		for q in rows:ext_expected[p.id+"|"+q.resource]={"process":p.id,"resource":q.resource,"direction":"IN" if p.mode=="SOURCE" else "OUT","reference":p.reference}
	if not scenario.external_budgets is Array or scenario.external_budgets.size()!=ext_expected.size():return F.issue("Provide a finite explicit allowance for every source/sink process/resource, including zero.")
	var external:Dictionary={}
	for row in scenario.external_budgets:
		if not V.shape(row,["process","resource","amount","unit"]) or not V.identifier(row.process) or not V.identifier(row.resource):return F.issue("Invalid explicit external allowance.")
		var key:String=row.process+"|"+row.resource
		if not ext_expected.has(key) or external.has(key):return F.issue("Unknown or duplicate source/sink allowance.")
		var q:=zero_qty({"resource":row.resource,"amount":row.amount,"unit":row.unit},units,resources,["STOCK"])
		if not q.ok:return q
		var meta:Dictionary=ext_expected[key].duplicate(true)
		meta.merge({"dimension":q.value.dimension,"base_unit":q.value.base_unit,"allowance_base":q.value.base_amount,"used_base":0,"remaining_base":q.value.base_amount})
		external[key]=meta
	return {"ok":true,"opening":opening.value,"demand":demand.value,"requests":requests.value,"capacity":capacity.value,
		"elapsed":elapsed.value.base_amount,"period_duration":review.period.duration.base_amount,"processes":process_rows,"services":service_rows,"external":external}

@warning_ignore("integer_division")
static func whole_batches(available:int,per_batch:int)->int:
	return available/per_batch

static func limit(rows:Array,planned:int,code:String,id:String,available:int,per_batch:int,dimension:String,unit:String)->int:
	var n:=whole_batches(available,per_batch)
	if n<planned:
		rows.append({"code":code,"id":id,"available_base":available,"per_batch_base":per_batch,"max_count":n,"dimension":dimension,"base_unit":unit})
	return n

static func add_bounded(row:Dictionary,field:String,delta:int)->bool:
	var n:int=int(row[field])+delta
	if n<0 or n>MAX_BASE:return false
	row[field]=n
	return true

static func spend(row:Dictionary,n:int)->bool:
	return add_bounded(row,"remaining_base",-n) and add_bounded(row,"used_base",n)

static func quantified(rows:Array,n:int)->Array:
	var out:Array=[]
	for q in rows:
		out.append({"resource":q.resource,"dimension":q.dimension,"base_unit":q.base_unit,"per_batch_base":q.base_amount,"accounted_base":int(q.base_amount)*n})
	return out

static func process_step(plan:Dictionary,stock:Dictionary,capacity:Dictionary,elapsed:Dictionary,external:Dictionary)->Dictionary:
	var p:Dictionary=plan.definition;var planned:int=plan.planned;var n:int=mini(planned,plan.batch_limit);var limits:Array=[]
	if n<planned:limits.append({"code":"HOLD_BATCH_LIMIT","id":p.id,"max_count":n})
	if planned>0 and p.mode=="CONVERSION":
		n=0;limits.append({"code":"HOLD_REPRESENTATION_ONLY","id":p.conversion_id,"max_count":0})
	elif planned>0:
		if plan.duration==null:
			n=0;limits.append({"code":"HOLD_UNKNOWN_DURATION","id":p.id,"max_count":0})
		else:n=mini(n,limit(limits,planned,"HOLD_ELAPSED_BUDGET","serial",int(elapsed.remaining_base),int(plan.duration.base_amount),"elapsed_time","min"))
		for q in plan.capacity:
			n=mini(n,limit(limits,planned,"HOLD_CAPACITY",q.resource,int(capacity[q.resource].remaining_base),int(q.base_amount),q.dimension,q.base_unit))
		for q in p.inputs:
			n=mini(n,limit(limits,planned,"HOLD_INSUFFICIENT_INPUT",q.resource,int(stock[q.resource].remaining_base),int(q.base_amount),q.dimension,q.base_unit))
		if p.mode in ["SOURCE","SINK"]:
			var rows:Array=p.outputs if p.mode=="SOURCE" else p.inputs
			for q in rows:
				var key:String=p.id+"|"+q.resource
				n=mini(n,limit(limits,planned,"HOLD_EXTERNAL_ALLOWANCE",key,int(external[key].remaining_base),int(q.base_amount),q.dimension,q.base_unit))
	# Complete only whole batches, with the entire batch-group's inputs
	# reserved before outputs become available to the next authored row.
	if n>0:
		for q in p.inputs:
			var used:int=int(q.base_amount)*n;var account:Dictionary=stock[q.resource]
			if not add_bounded(account,"remaining_base",-used):return F.issue("Typed stock input underflow.")
			if p.mode=="SINK":
				if not add_bounded(account,"external_out_base",used) or not spend(external[p.id+"|"+q.resource],used):return F.issue("External sink accounting exceeds bounds.")
			elif not add_bounded(account,"balanced_consumed_base",used):return F.issue("Typed cumulative consumption exceeds bounds.")
		for q in p.outputs:
			var made:int=int(q.base_amount)*n;var account:Dictionary=stock[q.resource]
			if not add_bounded(account,"remaining_base",made):return F.issue("Typed stock accumulation exceeds canonical bound.")
			if p.mode=="SOURCE":
				if not add_bounded(account,"external_in_base",made) or not spend(external[p.id+"|"+q.resource],made):return F.issue("External source accounting exceeds bounds.")
			elif not add_bounded(account,"balanced_produced_base",made):return F.issue("Typed cumulative production exceeds bounds.")
		for q in plan.capacity:
			if not spend(capacity[q.resource],int(q.base_amount)*n):return F.issue("Typed capacity accounting exceeds bounds.")
		if not spend(elapsed,int(plan.duration.base_amount)*n):return F.issue("Typed elapsed accounting exceeds bounds.")
	return {"ok":true,"value":{"id":p.id,"mode":p.mode,"reference":p.reference,"conversion_id":p.conversion_id,
		"planned_batches":planned,"batch_limit":plan.batch_limit,"completed_batches":n,"blocked_batches":planned-n,
		"duration_per_batch_base":null if plan.duration==null else plan.duration.base_amount,"elapsed_used_base":0 if n==0 else int(plan.duration.base_amount)*n,
		"inputs":quantified(p.inputs,n),"outputs":quantified(p.outputs,n),"capacity":quantified(plan.capacity,n),"limits":limits,"scope":"SERIAL_MATERIAL_PLAN_ONLY"}}

static func service_step(plan:Dictionary,requests:Dictionary,capacity:Dictionary,elapsed:Dictionary)->Dictionary:
	var s:Dictionary=plan.definition;var planned:int=plan.planned;var n:int=planned;var limits:Array=[]
	var request:Dictionary=requests[s.request.resource]
	if planned>0:
		n=mini(n,limit(limits,planned,"HOLD_REQUEST_LIMIT",s.request.resource,int(request.unmet_base),int(s.request.base_amount),"count","each"))
		if s.duration==null:
			n=0;limits.append({"code":"HOLD_UNKNOWN_DURATION","id":s.id,"max_count":0})
		else:n=mini(n,limit(limits,planned,"HOLD_ELAPSED_BUDGET","serial",int(elapsed.remaining_base),int(s.duration.base_amount),"elapsed_time","min"))
		for q in s.capacity:n=mini(n,limit(limits,planned,"HOLD_CAPACITY",q.resource,int(capacity[q.resource].remaining_base),int(q.base_amount),q.dimension,q.base_unit))
	if n>0:
		var delivered:int=int(s.request.base_amount)*n
		if not add_bounded(request,"unmet_base",-delivered) or not add_bounded(request,"delivered_base",delivered):return F.issue("Typed request accounting exceeds bounds.")
		for q in s.capacity:
			if not spend(capacity[q.resource],int(q.base_amount)*n):return F.issue("Typed service capacity exceeds bounds.")
		if not spend(elapsed,int(s.duration.base_amount)*n):return F.issue("Typed service elapsed budget exceeds bounds.")
	return {"ok":true,"value":{"id":s.id,"reference":s.reference,"planned_tasks":planned,"completed_tasks":n,"blocked_tasks":planned-n,
		"request":quantified([s.request],n)[0],"duration_per_task_base":null if s.duration==null else s.duration.base_amount,
		"elapsed_used_base":0 if n==0 else int(s.duration.base_amount)*n,"capacity":quantified(s.capacity,n),"limits":limits,"scope":"SERIAL_TASK_PLAN_ONLY"}}

static func conservation(row:Dictionary)->bool:
	return int(row.opening_base)+int(row.balanced_produced_base)+int(row.external_in_base)==int(row.balanced_consumed_base)+int(row.external_out_base)+int(row.delivered_base)+int(row.remaining_base) and int(row.demand_base)==int(row.delivered_base)+int(row.unmet_base)

static func solve(doc:Variant,scenario:Variant)->Dictionary:
	var verified:=V.checked(doc)
	if not verified.ok:return verified
	var review:Dictionary=verified.value
	var ck:=checked_scenario(doc,review,scenario)
	if not ck.ok:return ck
	var stock:Dictionary={};var requests:Dictionary={};var capacity:Dictionary={};var flows:Array=[]
	for r in review.resource_rows:
		var id:String=r.id
		match r.kind:
			"STOCK":
				var opening:int=ck.opening[id].base_amount;var demand:int=ck.demand[id].base_amount
				stock[id]={"resource":id,"dimension":r.dimension,"base_unit":r.base_unit,"opening_base":opening,"balanced_produced_base":0,"balanced_consumed_base":0,"external_in_base":0,"external_out_base":0,
					"demand_base":demand,"delivered_base":0,"unmet_base":demand,"remaining_base":opening}
			"SERVICE_REQUEST":
				var request_demand:int=ck.requests[id].base_amount
				requests[id]={"resource":id,"dimension":"count","base_unit":"each","demand_base":request_demand,"delivered_base":0,"unmet_base":request_demand}
			"CAPACITY":
				var n:int=ck.capacity[id].base_amount
				capacity[id]={"resource":id,"dimension":r.dimension,"base_unit":r.base_unit,"budget_base":n,"used_base":0,"remaining_base":n}
			"FLOW":flows.append({"resource":id,"dimension":r.dimension,"base_unit":r.base_unit,"state":"NOT_MODELED"})
	var elapsed:Dictionary={"dimension":"elapsed_time","base_unit":"min","period_base":ck.period_duration,"budget_base":ck.elapsed,"used_base":0,"remaining_base":ck.elapsed}
	var process_results:Array=[];var service_results:Array=[];var complete:=true
	for row in ck.processes:
		var outcome:=process_step(row,stock,capacity,elapsed,ck.external)
		if not outcome.ok:return outcome
		process_results.append(outcome.value)
		if int(outcome.value.blocked_batches)>0:complete=false
	for row in ck.services:
		var outcome:=service_step(row,requests,capacity,elapsed)
		if not outcome.ok:return outcome
		service_results.append(outcome.value)
		if int(outcome.value.blocked_tasks)>0:complete=false
	# Final stock allocations are distinct from recipe use and request service.
	var stock_rows:Array=[];var dimension_rows:Dictionary={}
	for id in stock:
		var row:Dictionary=stock[id];var supplied:int=mini(int(row.demand_base),int(row.remaining_base))
		row.delivered_base=supplied;row.unmet_base=int(row.demand_base)-supplied;row.remaining_base=int(row.remaining_base)-supplied
		if int(row.unmet_base)>0:complete=false
		if not conservation(row):return F.issue("Typed stock ledger failed exact conservation.")
		stock_rows.append(row)
		if not dimension_rows.has(row.dimension):
			var new_group:Dictionary={"dimension":row.dimension,"base_unit":row.base_unit}
			for field in STOCK_FIELDS:new_group[field]=0
			dimension_rows[row.dimension]=new_group
		var group:Dictionary=dimension_rows[row.dimension]
		for field in STOCK_FIELDS:
			if not add_bounded(group,field,int(row[field])):return F.issue("Typed dimension aggregate exceeds canonical bound.")
	for dimension in dimension_rows:
		var totals:Dictionary=dimension_rows[dimension]
		if not conservation(totals) or int(totals.balanced_produced_base)!=int(totals.balanced_consumed_base):return F.issue("Typed dimension ledger failed exact conservation.")
	var request_rows:Array=[];var cap_rows:Array=[];var external_rows:Array=[]
	for row in requests.values():
		if int(row.demand_base)!=int(row.delivered_base)+int(row.unmet_base):return F.issue("Typed service request accounting differs.")
		if int(row.unmet_base)>0:complete=false
		request_rows.append(row)
	for row in capacity.values():
		if int(row.budget_base)!=int(row.used_base)+int(row.remaining_base):return F.issue("Typed capacity accounting differs.")
		cap_rows.append(row)
	for row in ck.external.values():
		if int(row.allowance_base)!=int(row.used_base)+int(row.remaining_base):return F.issue("Typed external budget accounting differs.")
		external_rows.append(row)
	if int(elapsed.budget_base)!=int(elapsed.used_base)+int(elapsed.remaining_base):return F.issue("Typed elapsed accounting differs.")
	var report:Dictionary={"schema":"wf.typed_plan.result.v1","scope":"DESIGN_ONLY_SERIAL_PLAN","ruleset_id":doc.id,"period_id":doc.period.id,
		"ruleset_canonical_sha256":T.json_text(doc).sha256_text(),"scenario_canonical_sha256":T.json_text(scenario).sha256_text(),
		"execution_mode":scenario.execution_mode,"status":"PASS_DESIGN_ONLY" if complete else "HOLD","complete":complete,"conserved":true,
		"stock_rows":stock_rows,"dimension_rows":dimension_rows.values(),"request_rows":request_rows,"capacity_rows":cap_rows,"elapsed":elapsed,"external_budgets":external_rows,
		"process_rows":process_results,"service_rows":service_results,"flow_rows":flows,"physical_or_service_authority":false,
		"not_modeled":{"transport":"NOT_MODELED","physical_geometry":"NOT_MODELED","actual_source_and_sink_authority":"NOT_MODELED","actual_stock_provenance":"NOT_MODELED",
			"runtime_production":"NOT_MODELED","actual_services":"NOT_MODELED","parallel_scheduling":"NOT_MODELED","optimization":"NOT_MODELED","seasonality":"NOT_MODELED","prices_and_money":"NOT_MODELED"}}
	if T.json_text(report).to_utf8_buffer().size()>F.MAX_BYTES:return F.issue("Typed plan report exceeds existing reader bound.")
	return {"ok":true,"value":report}

# Exact integer semantic replay permits JSON's integral float spelling only.
# No float epsilon, rounding, additional fields or implicit data migration.
static func equal_report(expected:Variant,actual:Variant)->bool:
	if expected is int:return F.valid_int(actual,0,MAX_BASE) and int(actual)==expected
	if typeof(expected)!=typeof(actual):return false
	if expected is Array:
		if expected.size()!=actual.size():return false
		for i in expected.size():
			if not equal_report(expected[i],actual[i]):return false
		return true
	if expected is Dictionary:
		if expected.size()!=actual.size():return false
		for k in expected:
			if not actual.has(k) or not equal_report(expected[k],actual[k]):return false
		return true
	return expected==actual

static func audit(doc:Variant,scenario:Variant,report:Variant)->Dictionary:
	var rebuilt:=solve(doc,scenario)
	if not rebuilt.ok:return rebuilt
	if not equal_report(rebuilt.value,report):return F.issue("Typed plan report differs from exact scenario replay.")
	return {"ok":true,"scope":rebuilt.value.scope,"status":rebuilt.value.status,"conserved":true,"physical_or_service_authority":false}
