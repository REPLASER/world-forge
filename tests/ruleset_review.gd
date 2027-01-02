extends SceneTree
## Declaration validation only; no typed simulation, geography generation or v3 migration.
const F=preload("res://core/forge.gd")
const G=preload("res://core/profile.gd")
const V=preload("res://core/ruleset.gd")
var checks:=0
var failures:=0
func expect(ok:bool,label:String):
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+label)
func lookup(rows:Array)->Dictionary:
	var out:Dictionary={}
	for row in rows:out[row.id]=row
	return out
func valid_case(doc:Dictionary,orbital:bool)->bool:
	var frozen:=JSON.stringify(doc)
	var checked:=V.checked(doc)
	expect(checked.ok,"same schema accepts "+doc.id)
	expect(JSON.stringify(doc)==frozen,"input remains exact")
	if not checked.ok:return false
	var out:Dictionary=checked.value
	expect(out.scope=="DECLARATIONS_ONLY" and out.unit_count==(11 if orbital else 7) and out.resource_count==8 and out.resource_rows.size()==8,"review scope and coverage")
	expect(out.period.duration.base_amount==120 and out.period.duration.dimension=="elapsed_time","separate explicit period")
	for name in ["solver","source_and_sink_authority","physical_geometry","runtime_production","actual_services","seasonality","labor_scheduling","ownership"]:
		expect(out.not_modeled.get(name)=="NOT_MODELED","no false authority: "+name)
	var p:=lookup(out.processes);var s:=lookup(out.services);var places:=lookup(out.place_rules);var routes:=lookup(out.route_rules)
	if orbital:
		expect(p.oxygen_accounting.inputs[0].base_amount==1000 and p.oxygen_accounting.outputs[0].base_amount==1000,"kg to g exact in same dimension")
		expect(p.water_display.inputs[0].dimension=="volume" and p.water_display.outputs[0].dimension=="mass" and p.water_display.inputs[0].base_amount==2000 and p.water_display.outputs[0].base_amount==2000,"explicit evidence-linked cross-dimensional representation")
		expect(p.energy_sink.inputs[0].dimension=="energy" and p.energy_sink.inputs[0].base_amount==7200,"Wh to J declaration exact")
		expect(s.dock.request.kind=="SERVICE_REQUEST" and s.dock.request.dimension=="count" and s.dock.capacity[0].dimension=="slot_time" and s.dock.duration.dimension=="elapsed_time" and s.dock.capacity_scope=="TASK_REQUIREMENT_ONLY","discrete request, slot capacity, time separate")
		expect(places.habitat_module.frame=="node_graph" and places.habitat_module.max_slope_permille==null and routes.module_connection.frame=="node_graph" and routes.module_connection.max_distance==null and routes.module_connection.capacity.base_amount==10000 and routes.module_connection.capacity.kind=="FLOW" and routes.module_connection.capacity_scope=="NAMED_INTERVAL_LIMIT_ONLY","graph constraints not terrain; flow separate")
	else:
		expect(p.weave.inputs[0].base_amount==1000 and p.weave.outputs[0].base_amount+p.weave.outputs[1].base_amount==1000,"same dimension balance, mixed units normalized")
		expect(p.tool_mass_display.inputs[0].dimension=="count" and p.tool_mass_display.outputs[0].dimension=="mass" and p.tool_mass_display.outputs[0].base_amount==400,"declared item/mass representation only")
		expect(s.repair.request.kind=="SERVICE_REQUEST" and s.repair.request.dimension=="count" and s.repair.capacity[0].dimension=="worker_time" and s.repair.duration.dimension=="elapsed_time" and s.repair.capacity_scope=="TASK_REQUIREMENT_ONLY","service count, capacity, time distinct")
		expect(places.supply_place.frame=="terrain_grid" and places.supply_place.min_clearance.base_amount==3000 and routes.cart_connection.max_distance.base_amount==100000 and routes.cart_connection.capacity.base_amount==4000,"terrain profile length and flow typed")
	expect(out.conversions.size()==1 and out.processes.size()==4 and out.services.size()==1 and out.place_rules.size()==2 and out.route_rules.size()==1,"exact authored declaration rows")
	for row in out.processes:expect(row.scope=="DECLARED_ONLY","process never actual")
	return true
func run_checks()->bool:
	var f:=F.read_json("res://examples/ruleset.fantasy.json")
	var o:=F.read_json("res://examples/ruleset.orbital.json")
	expect(f.ok and o.ok,"two neutral genre declarations")
	if not f.ok or not o.ok:return false
	var fantasy:Dictionary=f.value;var orbital:Dictionary=o.value
	if not valid_case(fantasy,false) or not valid_case(orbital,true):return false
	var d:Dictionary=fantasy.duplicate(true);d.units[1].dimension="volume"
	expect(not V.checked(d).ok,"resource amount incompatible dimension")
	d=fantasy.duplicate(true);d.units[0].numerator=2
	expect(not V.checked(d).ok,"reserved canonical base identity cannot change")
	d=fantasy.duplicate(true);d.units[1].denominator=0
	expect(not V.checked(d).ok,"invalid conversion denominator")
	d=fantasy.duplicate(true);d.units.append({"id":"halfg","dimension":"mass","numerator":1,"denominator":2});d.processes[0].outputs[0].amount=1;d.processes[0].outputs[0].unit="halfg"
	expect(not V.checked(d).ok,"nonintegral base amount refused, never rounded")
	d=fantasy.duplicate(true);d.units.append(d.units[0].duplicate(true))
	expect(not V.checked(d).ok,"duplicate unit")
	d=fantasy.duplicate(true);d.resources.append(d.resources[0].duplicate(true))
	expect(not V.checked(d).ok,"duplicate resource")
	d=fantasy.duplicate(true);d.resources[0]["script"]="untrusted"
	expect(not V.checked(d).ok,"unknown behavior field, no script")
	d=fantasy.duplicate(true);d.processes[1].outputs[0].amount=899
	expect(not V.checked(d).ok,"nonconserving same-dimension process")
	d=fantasy.duplicate(true);d.processes[1].outputs[0].resource="tool_each";d.processes[1].outputs[0].unit="each"
	expect(not V.checked(d).ok,"balanced process cannot sum mass plus count")
	d=fantasy.duplicate(true);d.processes[2].conversion_id="missing_ref"
	expect(not V.checked(d).ok,"cross-dimension conversion needs declared mapping")
	d=fantasy.duplicate(true);d.conversions[0].evidence_ref=""
	expect(not V.checked(d).ok,"missing authored reference")
	d=fantasy.duplicate(true);d.processes[2].outputs[0].amount=399
	expect(not V.checked(d).ok,"wrong declared conversion ratio")
	d=fantasy.duplicate(true);d.processes[0].reference=null
	expect(not V.checked(d).ok,"source no reference")
	d=fantasy.duplicate(true);d.processes[3].reference=null
	expect(not V.checked(d).ok,"sink no reference")
	d=fantasy.duplicate(true);d.processes[0].outputs[0].resource="cart_cargo_flow"
	expect(not V.checked(d).ok,"flow not stock process")
	d=fantasy.duplicate(true);d.services[0].capacity[0].unit="min"
	expect(not V.checked(d).ok,"worker-minutes not elapsed minutes")
	d=fantasy.duplicate(true);d.services[0].request.amount=0.5
	expect(not V.checked(d).ok,"fractional discrete request refused")
	d=fantasy.duplicate(true);d.services[0].request.resource="tool_each"
	expect(not V.checked(d).ok,"stock count not service request")
	d=fantasy.duplicate(true);d.services[0].capacity[0].resource="cart_cargo_flow";d.services[0].capacity[0].unit="kg"
	expect(not V.checked(d).ok,"throughput not service capacity")
	d=fantasy.duplicate(true);d.route_rules[0].capacity.resource="wool"
	expect(not V.checked(d).ok,"stock is not route throughput")
	d=fantasy.duplicate(true);d.route_rules[0].to_place="missing"
	expect(not V.checked(d).ok,"unknown route place")
	d=orbital.duplicate(true);d.place_rules[0].max_slope_permille=50
	expect(not V.checked(d).ok,"no invented terrain slope for node graph")
	d=orbital.duplicate(true);d.route_rules[0].frame="terrain_grid"
	expect(not V.checked(d).ok,"incompatible route and place frames")
	d=fantasy.duplicate(true);d.place_rules[0].min_clearance.unit="kg"
	expect(not V.checked(d).ok,"length not mass")
	d=fantasy.duplicate(true);d.period.duration.unit="worker_min"
	expect(not V.checked(d).ok,"period elapsed duration not worker capacity")
	d=fantasy.duplicate(true);d.period.duration=null;d.route_rules[0].capacity=null
	var blank:=V.checked(d)
	expect(blank.ok,"explicit unknown period/capacity allowed without invented value")
	if blank.ok:expect(blank.value.period.duration==null and blank.value.route_rules[0].capacity==null and blank.value.route_rules[0].capacity_scope=="NOT_DECLARED","unknown quantities remain null")
	d=fantasy.duplicate(true);d.processes[0].outputs[0].amount=1000000001
	expect(not V.checked(d).ok,"bounded integer declaration")
	d=fantasy.duplicate(true);d["exec"]="arbitrary"
	expect(not V.checked(d).ok,"unknown executable data refused")
	# Existing v3 profile and scenario remain accepted by their existing validator
	# and are not silently migrated by the new optional declaration checker.
	var legacy:=F.read_json("res://examples/profile.fantasy.json")
	var scenario:=F.read_json("res://examples/profile.fantasy.scenario.json")
	expect(legacy.ok and scenario.ok,"legacy inputs still available")
	if legacy.ok and scenario.ok:
		expect(G.compile(legacy.value,scenario.value).ok and not V.checked(legacy.value).ok,"no v3 migration or behavior change")
	return true
func _initialize():
	if not run_checks():expect(false,"runner completed")
	print("RULESET checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 else 0)
