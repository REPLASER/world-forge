extends SceneTree
## Actual two synthetic rulesets and explicit serial planning scenarios.
const F=preload("res://core/forge.gd")
const V=preload("res://core/ruleset.gd")
const T=preload("res://core/terrain.gd")
const P=preload("res://core/typed_plan.gd")
var checks:=0
var failures:=0

func expect(ok:bool,label:String):
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+label)

func by(rows:Array,key:String)->Dictionary:
	var out:Dictionary={}
	for row in rows:out[row[key]]=row
	return out

func reason(row:Dictionary,code:String)->bool:
	for q in row.limits:
		if q.code==code:return true
	return false

func check_common(doc:Dictionary,scenario:Dictionary,report:Dictionary)->void:
	expect(report.schema=="wf.typed_plan.result.v1" and report.scope=="DESIGN_ONLY_SERIAL_PLAN" and report.execution_mode=="SERIAL_PROCESSES_THEN_SERVICES","typed scope")
	expect(report.conserved and not report.physical_or_service_authority and report.status=="HOLD" and not report.complete,"honest design status")
	expect(report.stock_rows.size()==5 and report.request_rows.size()==1 and report.capacity_rows.size()==1 and report.flow_rows.size()==1,"typed kinds stay distinct")
	expect(report.process_rows.size()==4 and report.service_rows.size()==1 and report.external_budgets.size()==2,"all explicitly declared rows")
	expect(report.ruleset_canonical_sha256==T.json_text(doc).sha256_text() and report.scenario_canonical_sha256==T.json_text(scenario).sha256_text(),"source canonical identity")
	for r in report.stock_rows:
		expect(int(r.opening_base)+int(r.balanced_produced_base)+int(r.external_in_base)==int(r.balanced_consumed_base)+int(r.external_out_base)+int(r.delivered_base)+int(r.remaining_base) and int(r.demand_base)==int(r.delivered_base)+int(r.unmet_base) and int(r.remaining_base)>=0,"independent exact stock ledger "+r.resource)
	for r in report.dimension_rows:
		expect(r.balanced_produced_base==r.balanced_consumed_base and int(r.opening_base)+int(r.external_in_base)==int(r.external_out_base)+int(r.delivered_base)+int(r.remaining_base),"independent balanced dimension "+r.dimension)
	for row in report.capacity_rows:
		expect(int(row.budget_base)==int(row.used_base)+int(row.remaining_base),"capacity conserved "+row.resource)
	for row in report.external_budgets:
		expect(int(row.allowance_base)==int(row.used_base)+int(row.remaining_base) and V.valid_ref(row.reference),"finite author external allowance "+row.process)
	for row in report.request_rows:
		expect(int(row.demand_base)==int(row.delivered_base)+int(row.unmet_base),"request separate accounting")
	expect(int(report.elapsed.budget_base)==int(report.elapsed.used_base)+int(report.elapsed.remaining_base) and report.elapsed.budget_base<=report.elapsed.period_base,"serial elapsed budget")
	expect(report.flow_rows[0].state=="NOT_MODELED" and report.not_modeled.transport=="NOT_MODELED" and report.not_modeled.parallel_scheduling=="NOT_MODELED" and report.not_modeled.actual_services=="NOT_MODELED" and report.not_modeled.actual_source_and_sink_authority=="NOT_MODELED","no implied transport, schedules or rights")
	var replay:=P.solve(doc,scenario)
	expect(replay.ok and P.equal_report(report,replay.value),"deterministic exact repeated calculation")
	expect(P.audit(doc,scenario,report).ok and P.audit(doc,scenario,JSON.parse_string(T.json_text(report))).ok,"exact saved JSON integer spelling replay")
	var altered:Dictionary=report.duplicate(true);altered.stock_rows[0].remaining_base+=1
	expect(not P.audit(doc,scenario,altered).ok,"one unit changed report refused")
	altered=report.duplicate(true);altered.stock_rows[0].remaining_base=float(altered.stock_rows[0].remaining_base)+.25
	expect(not P.audit(doc,scenario,altered).ok,"fractional altered report refused without epsilon")
	altered=report.duplicate(true);altered.physical_or_service_authority=true
	expect(not P.audit(doc,scenario,altered).ok,"false authority report refused")

func fantasy_case(doc:Dictionary,scenario:Dictionary)->bool:
	var frozen:=T.json_text({"doc":doc,"scenario":scenario});var got:=P.solve(doc,scenario)
	expect(got.ok,"fantasy actual finite scenario solves")
	if not got.ok:return false
	var r:Dictionary=got.value;check_common(doc,scenario,r)
	expect(T.json_text({"doc":doc,"scenario":scenario})==frozen,"fantasy source unchanged")
	var p:=by(r.process_rows,"id");var s:=by(r.stock_rows,"resource");var d:=by(r.dimension_rows,"dimension")
	expect(p.wool_source.completed_batches==1 and p.wool_source.blocked_batches==1 and reason(p.wool_source,"HOLD_EXTERNAL_ALLOWANCE"),"source finite external allowance")
	expect(p.weave.completed_batches==2 and p.weave.blocked_batches==1 and reason(p.weave,"HOLD_INSUFFICIENT_INPUT"),"stock-limited whole batches")
	expect(p.tool_mass_display.completed_batches==0 and reason(p.tool_mass_display,"HOLD_REPRESENTATION_ONLY") and s.tool_mass_view.balanced_produced_base==0 and s.tool_each.balanced_consumed_base==0,"representation doesn't create or consume stock")
	expect(p.residue_sink.completed_batches==1 and p.residue_sink.blocked_batches==1 and reason(p.residue_sink,"HOLD_EXTERNAL_ALLOWANCE") and s.fiber_residue.external_out_base==100,"finite explicit sink")
	expect(s.wool.opening_base==1000 and s.wool.external_in_base==1000 and s.wool.balanced_consumed_base==2000 and s.wool.remaining_base==0,"actual wool ledger")
	expect(s.cloth.balanced_produced_base==1800 and s.cloth.delivered_base==1800 and s.cloth.unmet_base==200,"cloth shortage")
	expect(s.fiber_residue.balanced_produced_base==200 and s.fiber_residue.delivered_base==50 and s.fiber_residue.remaining_base==50,"residue retained")
	expect(s.tool_each.opening_base==2 and s.tool_each.delivered_base==1 and s.tool_each.remaining_base==1 and s.tool_mass_view.unmet_base==400,"count/mass distinct")
	expect(d.mass.opening_base==1000 and d.mass.external_in_base==1000 and d.mass.external_out_base==100 and d.mass.delivered_base==1850 and d.mass.remaining_base==50 and d.mass.unmet_base==600,"mass conservation exact")
	expect(d["count"].opening_base==2 and d["count"].delivered_base==1 and d["count"].remaining_base==1,"count dimension separate")
	var task:Dictionary=r.service_rows[0];var cap:Dictionary=r.capacity_rows[0];var req:Dictionary=r.request_rows[0]
	expect(task.id=="repair" and task.completed_tasks==1 and task.blocked_tasks==2 and reason(task,"HOLD_CAPACITY"),"worker-time limited service")
	expect(req.demand_base==3 and req.delivered_base==1 and req.unmet_base==2 and req.dimension=="count","discrete request")
	expect(cap.dimension=="worker_time" and cap.budget_base==90 and cap.used_base==75 and cap.remaining_base==15,"worker capacity consumed explicitly")
	expect(r.elapsed.period_base==120 and r.elapsed.budget_base==120 and r.elapsed.used_base==85 and r.elapsed.remaining_base==35,"shared elapsed time used separately")
	# Change only explicit authored order: no implicit optimizer or automatic retry.
	var changed:Dictionary=scenario.duplicate(true);var first:Dictionary=changed.processes.pop_front();changed.processes.insert(1,first)
	var ordered:=P.solve(doc,changed)
	expect(ordered.ok,"reordered valid plan")
	if ordered.ok:
		expect(ordered.value.process_rows[0].id=="weave" and ordered.value.process_rows[0].completed_batches==1 and by(ordered.value.stock_rows,"resource").wool.remaining_base==1000,"author order determines feasibility; no retry")
	# Explicitly complete a small plan; surplus stock need not be removed.
	changed=scenario.duplicate(true)
	changed.opening[0].amount=0
	changed.stock_demands[1].amount=900;changed.stock_demands[1].unit="g";changed.stock_demands[2].amount=0;changed.stock_demands[3].amount=0;changed.stock_demands[4].amount=0
	changed.service_demands[0].amount=1
	for i in changed.processes.size():
		changed.processes[i].planned_batches=0 if i==2 else 1
		changed.processes[i].batch_limit=0 if i==2 else 1
	changed.services[0].planned_tasks=1
	var complete:=P.solve(doc,changed)
	expect(complete.ok and complete.value.complete and complete.value.status=="PASS_DESIGN_ONLY" and not complete.value.physical_or_service_authority,"actual complete design-only planning case")
	if complete.ok:
		expect(by(complete.value.stock_rows,"resource").cloth.delivered_base==900 and complete.value.elapsed.used_base==65 and complete.value.capacity_rows[0].used_base==55,"complete exact accounting")
	# Capacity, duration and request limitations remain explicit.
	changed=scenario.duplicate(true);changed.processes[0].batch_limit=0
	var cap_limited:=P.solve(doc,changed)
	expect(cap_limited.ok and cap_limited.value.process_rows[0].completed_batches==0 and reason(cap_limited.value.process_rows[0],"HOLD_BATCH_LIMIT"),"explicit batch ceiling")
	changed=scenario.duplicate(true);changed.processes[1].duration=null
	var unknown:=P.solve(doc,changed)
	expect(unknown.ok and unknown.value.process_rows[1].completed_batches==0 and reason(unknown.value.process_rows[1],"HOLD_UNKNOWN_DURATION"),"unknown process duration blocks")
	var changed_doc:Dictionary=doc.duplicate(true);changed_doc.services[0].duration=null
	unknown=P.solve(changed_doc,scenario)
	expect(unknown.ok and unknown.value.service_rows[0].completed_tasks==0 and reason(unknown.value.service_rows[0],"HOLD_UNKNOWN_DURATION"),"unknown service duration blocks")
	changed=scenario.duplicate(true);changed.service_demands[0].amount=0
	unknown=P.solve(doc,changed)
	expect(unknown.ok and unknown.value.service_rows[0].completed_tasks==0 and reason(unknown.value.service_rows[0],"HOLD_REQUEST_LIMIT"),"no demand cannot execute service")
	return true

func orbital_case(doc:Dictionary,scenario:Dictionary)->bool:
	var frozen:=T.json_text({"doc":doc,"scenario":scenario});var got:=P.solve(doc,scenario)
	expect(got.ok,"orbital synthetic scenario solves")
	if not got.ok:return false
	var r:Dictionary=got.value;check_common(doc,scenario,r)
	expect(T.json_text({"doc":doc,"scenario":scenario})==frozen,"orbital source unchanged")
	var p:=by(r.process_rows,"id");var s:=by(r.stock_rows,"resource");var d:=by(r.dimension_rows,"dimension")
	expect(p.external_oxygen_source.completed_batches==1 and reason(p.external_oxygen_source,"HOLD_EXTERNAL_ALLOWANCE"),"finite synthetic source")
	expect(p.oxygen_accounting.completed_batches==2 and s.oxygen_buffer.delivered_base==2000 and s.oxygen_buffer.unmet_base==500,"actual synthetic mass balance")
	expect(p.water_display.completed_batches==0 and reason(p.water_display,"HOLD_REPRESENTATION_ONLY") and s.water_volume.delivered_base==2000 and s.water_volume.remaining_base==2000 and s.water_mass_view.unmet_base==2000,"volume/mass mapping never executed")
	expect(p.energy_sink.completed_batches==2 and s.battery_energy.external_out_base==14400 and s.battery_energy.remaining_base==0,"exact finite synthetic energy allowance")
	expect(d.mass.opening_base==1000 and d.mass.external_in_base==1000 and d.mass.delivered_base==2000 and d.mass.remaining_base==0 and d.mass.unmet_base==2500,"separate mass ledger")
	expect(d.volume.opening_base==4000 and d.volume.delivered_base==2000 and d.volume.remaining_base==2000,"separate volume ledger")
	expect(d.energy.opening_base==14400 and d.energy.external_out_base==14400 and d.energy.remaining_base==0,"separate energy ledger")
	var task:Dictionary=r.service_rows[0];var cap:Dictionary=r.capacity_rows[0]
	expect(task.id=="dock" and task.completed_tasks==2 and task.blocked_tasks==2 and reason(task,"HOLD_ELAPSED_BUDGET") and reason(task,"HOLD_CAPACITY"),"slot and serial elapsed limits separately reported")
	expect(cap.dimension=="slot_time" and cap.budget_base==60 and cap.used_base==40 and cap.remaining_base==20,"slot budget not elapsed time")
	expect(r.elapsed.budget_base==90 and r.elapsed.used_base==90 and r.elapsed.remaining_base==0 and r.request_rows[0].unmet_base==2,"finite period and unmet discrete requests")
	return true

func refusals(doc:Dictionary,scenario:Dictionary):
	var d:Dictionary=scenario.duplicate(true);d.schema="wf.region.v3"
	expect(not P.solve(doc,d).ok,"v3 no implicit migration")
	d=scenario.duplicate(true);d.unexpected=true
	expect(not P.solve(doc,d).ok,"unknown scenario field refused")
	d=scenario.duplicate(true);d.period_id="wrong"
	expect(not P.solve(doc,d).ok,"period mismatch refused")
	d=scenario.duplicate(true);d.execution_mode="PARALLEL"
	expect(not P.solve(doc,d).ok,"unsupported implicit concurrency refused")
	d=scenario.duplicate(true);d.opening.pop_back()
	expect(not P.solve(doc,d).ok,"missing explicit opening quantity refused")
	d=scenario.duplicate(true);d.stock_demands[0]=d.stock_demands[1].duplicate(true)
	expect(not P.solve(doc,d).ok,"duplicate demand refused")
	d=scenario.duplicate(true);d.opening[0].resource="cart_cargo_flow"
	expect(not P.solve(doc,d).ok,"flow cannot be stock")
	d=scenario.duplicate(true);d.opening[0].unit="each"
	expect(not P.solve(doc,d).ok,"incompatible count/mass unit refused")
	d=scenario.duplicate(true);d.opening[0].amount=-1
	expect(not P.solve(doc,d).ok,"negative quantity refused")
	d=scenario.duplicate(true);d.opening[0].amount=.5
	expect(not P.solve(doc,d).ok,"fractional input refused")
	d=scenario.duplicate(true);d.capacity_budgets=[]
	expect(not P.solve(doc,d).ok,"missing capacity refused")
	d=scenario.duplicate(true);d.elapsed_budget.amount=121
	expect(not P.solve(doc,d).ok,"elapsed budget exceeds declared period")
	d=scenario.duplicate(true);d.elapsed_budget.unit="worker_min"
	expect(not P.solve(doc,d).ok,"worker time not elapsed time")
	d=scenario.duplicate(true);d.processes[0].erase("duration")
	expect(not P.solve(doc,d).ok,"missing process duration field refused; explicit null allowed")
	d=scenario.duplicate(true);d.processes[0].planned_batches=10001
	expect(not P.solve(doc,d).ok,"batch count bound")
	d=scenario.duplicate(true);d.processes[0].capacity=[{"resource":"wool","amount":1,"unit":"g"}]
	expect(not P.solve(doc,d).ok,"stock cannot be capacity")
	d=scenario.duplicate(true);d.processes[0].id=d.processes[1].id
	expect(not P.solve(doc,d).ok,"duplicate process refused")
	d=scenario.duplicate(true);d.services=[]
	expect(not P.solve(doc,d).ok,"missing explicit service plan")
	d=scenario.duplicate(true);d.external_budgets.pop_back()
	expect(not P.solve(doc,d).ok,"no inferred source or sink allowance")
	d=scenario.duplicate(true);d.external_budgets[0].process="weave"
	expect(not P.solve(doc,d).ok,"non-source external allowance refused")
	d=scenario.duplicate(true);d.external_budgets[0].amount=0
	var zero:=P.solve(doc,d)
	expect(zero.ok and zero.value.process_rows[0].completed_batches==0 and reason(zero.value.process_rows[0],"HOLD_EXTERNAL_ALLOWANCE"),"explicit zero allowance is valid but blocks source")
	var x:Dictionary=doc.duplicate(true);x.period.duration=null
	expect(V.checked(x).ok and not P.solve(x,scenario).ok,"unknown interval not invented")
	x=doc.duplicate(true);x["script"]="no"
	expect(not P.solve(x,scenario).ok,"entry always uses underlying ruleset validator")
	x=doc.duplicate(true);x.units.append({"id":"third_g","dimension":"mass","numerator":1,"denominator":3})
	d=scenario.duplicate(true);d.opening[0].amount=0;d.opening[0].unit="third_g"
	zero=P.solve(x,d)
	expect(zero.ok and zero.value.stock_rows[0].opening_base==0,"zero canonical amount in explicitly compatible rational unit")
	d.opening[0].amount=1
	expect(not P.solve(x,d).ok,"nonintegral canonical quantity refused")
	d.opening[0].amount=3
	zero=P.solve(x,d)
	expect(zero.ok and zero.value.stock_rows[0].opening_base==1,"exact rational normalization")
	x=doc.duplicate(true);x.units.append({"id":"mega_g","dimension":"mass","numerator":1000000,"denominator":1})
	d=scenario.duplicate(true);d.opening[0].amount=1000000;d.opening[0].unit="mega_g"
	expect(not P.solve(x,d).ok,"stock accumulation beyond canonical bound refused")
	d=scenario.duplicate(true);d.opening[0].amount=1000000;d.opening[0].unit="mega_g";d.opening[1].amount=1000000;d.opening[1].unit="mega_g"
	for row in d.processes:row.planned_batches=0
	expect(not P.solve(x,d).ok,"dimension aggregate overflow refused")
	x=doc.duplicate(true);x.processes[1].inputs[0].amount=1000000000;x.processes[1].inputs[0].unit="g"
	x.processes[1].outputs[0].amount=900000000;x.processes[1].outputs[1].amount=100000000
	d=scenario.duplicate(true);d.processes[1].planned_batches=10000;d.processes[1].batch_limit=10000
	expect(V.checked(x).ok and not P.solve(x,d).ok,"bounded product before execution refused")

func _initialize():
	var f:=F.read_json("res://examples/ruleset.fantasy.json");var fs:=F.read_json("res://examples/typed-plan.fantasy.json")
	var o:=F.read_json("res://examples/ruleset.orbital.json");var os:=F.read_json("res://examples/typed-plan.orbital.json")
	expect(f.ok and fs.ok and o.ok and os.ok,"four actual neutral input files")
	if f.ok and fs.ok and o.ok and os.ok:
		fantasy_case(f.value,fs.value);orbital_case(o.value,os.value);refusals(f.value,fs.value)
	print("TYPED_PLAN checks=%d failures=%d"%[checks,failures])
	quit(0 if failures==0 else 2)
