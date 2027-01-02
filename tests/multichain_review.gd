extends SceneTree
## Source-only neutral fixture; native acceptance must run after explicit GO.
const F=preload("res://core/forge.gd")
const G=preload("res://core/profile.gd")
const R=preload("res://core/region.gd")
const P=preload("res://core/project.gd")
const C=preload("res://core/plausibility.gd")
const IDS=["roots","fish","water","wool","hides","logs","ore","cloth","leather","timber","fuelwood","ingot","tools","stew","preserved_fish","residue"]
const PURPOSE={"residue":"Synthetic mass-accounting remainder only; no physical waste recovery claim."}
var checks:=0
var failures:=0

func expect(ok:bool,label:String):
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+label)

func lookup(rows:Array,key:String)->Dictionary:
	var out:Dictionary={}
	for row in rows:out[row[key]]=row
	return out

func check_case(profile:Dictionary,scenario:Dictionary,closed:bool)->Dictionary:
	var compiled:=G.compile(profile,scenario)
	expect(compiled.ok,"explicit profile scenario compiles")
	if not compiled.ok:return {}
	var spec:Dictionary=compiled.value
	expect(G.audit(profile,scenario,spec).ok,"exact profile expansion")
	var result:=P.solve(spec)
	expect(result.ok,"regional and planning solve")
	if not result.ok:return {}
	var report:Dictionary=result.value
	var region:Dictionary=report.region
	var mass:Dictionary=region.mass_balance_g
	expect(region.resource_order==IDS and region.totals.size()==16 and report.sites.size()==7,"all 16 goods / 7 unique settlement records")
	expect(mass.opening_g==150 and mass.final_consumed_g==(94 if closed else 112) and mass.remaining_g==(56 if closed else 38),"synthetic mass balance")
	expect(mass.recipe_consumed_g==(130 if closed else 170) and mass.recipe_produced_g==mass.recipe_consumed_g,"conserved processing, no partial recipe")
	expect(region.conserved and region.mass_conserved and region.route_capacity_ok,"ledger/route conservation")
	var moved:=0
	for id in IDS:moved+=int(region.totals[id].imports);expect(region.totals[id].imports==region.totals[id].exports,"aggregate transfer conservation "+id)
	expect(moved==(156 if closed else 184),"exact regional moved grams")
	expect(region.complete==(not closed) and report.regional_complete==(not closed),"regional completion reflects ore closure")
	expect(region.totals.tools.final_consumed==(0 if closed else 18) and region.totals.tools.unmet==(18 if closed else 0) and region.totals.ingot.produced==(0 if closed else 10),"metal/tool chain")
	expect(region.totals.residue.remaining==(26 if closed else 38),"accounting residue remains; not deleted or sold")
	var actual_batches:=0;var missing_batches:=0;var templates:=0
	for site in region.sites:
		for recipe in site.recipes:
			templates+=1;actual_batches+=int(recipe.actual_batches);missing_batches+=int(recipe.missing_batches)
		for id in IDS:
			var x:Dictionary=site.ledger[id]
			expect(int(x.opening)+int(x.produced)+int(x.imports)==int(x.exports)+int(x.final_consumed)+int(x.recipe_consumed)+int(x.remaining) and int(x.final_consumed)+int(x.unmet)==int(x.final_demand) and int(x.remaining)>=0,"per-site resource conservation "+site.id+"/"+id)
	expect(templates==7 and actual_batches==(6 if closed else 8) and missing_batches==(2 if closed else 0),"distinct recipes and exact batch counts")
	var site_rows:=lookup(region.sites,"id")
	var forge_recipes:=lookup(site_rows.forge.recipes,"id")
	expect(forge_recipes.smelt.actual_batches==(0 if closed else 1) and forge_recipes.make_tools.actual_batches==(0 if closed else 1),"missing ore propagates to tools")
	var routes:=lookup(region.routes,"id")
	expect(routes.pit_forge.enabled==(not closed) and routes.pit_forge.configured_capacity==100 and routes.pit_forge.active_capacity==(0 if closed else 100) and routes.pit_forge.used==(0 if closed else 10),"explicit ore route open vs disabled")
	var expected_edges:Dictionary={"farm_craft":20,"farm_market":20,"landing_market":40,"wood_forge":20,"wood_market":40,"pit_forge":0 if closed else 10,"craft_market":16,"forge_market":0 if closed else 18}
	for id in expected_edges:expect(routes[id].used==expected_edges[id],"exact route use "+id)
	# Functional plans are intentionally checked independently of completed economy.
	expect(report.all_local_plans_generated,"7 local functional plans fit (native check; never inferred from economics)")
	expect(report.realized_capacity_warnings==0,"no realized mass exceeds declared planned role capacity")
	var planned_buildings:=0
	for row in report.sites:planned_buildings+=int(row.planned_building_total)
	expect(planned_buildings==40,"planned infrastructure unchanged despite shortage")
	for row in report.sites:
		expect(row.layout_status=="planned" and row.plan!=null,"actual local plan "+row.id)
		if row.plan!=null:expect(F.validate(row.plan).ok,"validated exact local plan "+row.id)
	# Helper verifies exact replay (P.audit) and only exposes design evidence.
	var before:Variant=R.normalized(report)
	var visible:=C.inspect(profile,scenario,report,PURPOSE)
	expect(R.normalized(report)==before,"coverage never mutates exact source report")
	expect(visible.ok,"read-only resource coverage audited")
	if not visible.ok:return {}
	var view:Dictionary=visible.value
	expect(view.scope=="DESIGN_ONLY_MASS_PLAN" and view.resource_order==IDS and view.rows.size()==16 and view.replayed and view.summary.resources_listed==16 and view.summary.resources_with_declared_activity==16,"complete dynamic coverage")
	expect(view.regional_complete==(not closed) and view.all_local_plans_generated==report.all_local_plans_generated,"economic vs plan status kept distinct")
	for field in ["actual_source_provenance","worker_labor","duration_and_seasonality","physical_service_execution","resource_renewal","prices_and_money","physical_site_or_path_rights"]:
		expect(view.not_modeled.get(field)=="NOT_MODELED","honest scope "+field)
	var by_id:=lookup(view.rows,"resource")
	for id in IDS:
		expect(R.normalized(by_id[id].totals)==R.normalized(region.totals[id]),"exact result totals "+id)
	expect(by_id.residue.remainder_purpose.state=="DECLARED_REVIEW_NOTE_ONLY" and by_id.residue.remainder_purpose.amount_g==(26 if closed else 38),"remainder note not new stock or buyer")
	expect(by_id.roots.opening_declarations.size()==1 and by_id.roots.opening_declarations[0].state=="DECLARED_STOCK_ONLY" and by_id.roots.consuming_recipes.size()==1 and by_id.roots.final_demands.size()==1,"declared stock and distinct consuming recipe/final demand")
	expect(by_id.stew.producing_recipes.size()==1 and by_id.stew.role_rows.size()>=2,"producer and mass-serving role")
	var mass_role:=false
	for row in by_id.stew.role_rows:
		if row.kind=="final_service":
			mass_role=row.unit=="g_per_named_interval" and row.scope=="MASS_SERVING_CAPACITY_ONLY"
	expect(mass_role,"existing final_service means mass-serving capacity, not actual services")
	expect(by_id.tools.flags.has("HOLD_UNMET_FINAL_DEMAND")==closed and by_id.tools.flags.has("HOLD_MISSING_PRODUCTION_BATCHES")==closed,"missing supply vs verified delivery")
	if closed:
		expect(by_id.ore.remainder_purpose.state=="UNKNOWN_PURPOSE" and by_id.ore.flags.has("REVIEW_UNASSIGNED_REMAINDER"),"do not invent use for stranded ore")
	return {"spec":spec,"report":report,"view":view}

func run_checks()->bool:
	var p:=F.read_json("res://examples/profile.multichain.json")
	var o:=F.read_json("res://examples/profile.multichain.scenario.json")
	var c:=F.read_json("res://examples/profile.multichain.closed.scenario.json")
	expect(p.ok and o.ok and c.ok,"three isolated fixtures read")
	if not p.ok or not o.ok or not c.ok:return false
	var profile:Dictionary=p.value
	var open:Dictionary=o.value
	var closed:Dictionary=c.value
	expect(profile.id=="neutral_multi_chain" and profile.resources==IDS and profile.quantity_unit=="g" and profile.archetypes.size()==7 and open.routes.size()==8 and open.period=="synthetic test interval","exact bounded synthetic fixture identity")
	var same:Dictionary=open.duplicate(true)
	for route in same.routes:
		if route.id=="pit_forge":route.enabled=false
	expect(R.normalized(same)==R.normalized(closed),"one changed boolean only")
	var a:=check_case(profile,open,false);var b:=check_case(profile,closed,true)
	if a.is_empty() or b.is_empty():return false
	for id in ["roots","fish","water","wool","hides","cloth","leather","stew","preserved_fish"]:
		expect(R.normalized(a.report.region.totals[id])==R.normalized(b.report.region.totals[id]),"unrelated food/textile unchanged "+id)
	var ax:=lookup(a.report.region.sites,"id");var bx:=lookup(b.report.region.sites,"id")
	for id in ["farm","landing","craft","market"]:
		expect(R.normalized(ax[id].recipes)==R.normalized(bx[id].recipes),"unrelated recipes unchanged "+id)
	var pa:=lookup(a.report.sites,"id");var pb:=lookup(b.report.sites,"id")
	for id in pa:
		expect(R.normalized(pa[id].plan)==R.normalized(pb[id].plan),"shortage never demolishes or relocates planned buildings "+id)
	# Refuse duplicate transfer, mutated consumption and non-conserving/unknown source.
	var dup:Dictionary=a.report.region.duplicate(true)
	dup.transfers.append(dup.transfers[0].duplicate(true))
	expect(not R.audit(a.spec.region,dup).ok,"duplicate transfer refused")
	var bad_report:Dictionary=a.report.duplicate(true)
	bad_report.region.sites[0].ledger.roots.recipe_consumed+=1
	expect(not R.audit(a.spec.region,bad_report.region).ok,"altered consumption refused")
	expect(not C.inspect(profile,open,bad_report,PURPOSE).ok,"coverage refuses unaudited result")
	expect(not C.inspect(profile,open,a.report,{"unknown_good":"note"}).ok,"unknown purpose key refused")
	var bad:Dictionary=profile.duplicate(true);bad.resources[15]="roots"
	expect(not G.compile(bad,open).ok,"duplicate resource refused")
	bad=profile.duplicate(true);bad["invented_authority"]=true
	expect(not G.compile(bad,open).ok,"unknown profile field refused")
	bad=profile.duplicate(true);bad.archetypes[2].recipes[0].outputs_g.timber+=1
	expect(not G.compile(bad,open).ok,"nonconserving recipe refused")
	bad=profile.duplicate(true);bad.resources.push_front("tools");bad.resources.remove_at(bad.resources.find("tools",1))
	expect(not G.compile(bad,open).ok,"output before inputs refused")
	bad=profile.duplicate(true);bad.archetypes[2].recipes[0].inputs_g["invented_resource"]=1
	expect(not G.compile(bad,open).ok,"unknown recipe input refused")
	var wrong:Dictionary=open.duplicate(true);wrong.sites[0].stock["invented_resource"]=1
	expect(not G.compile(profile,wrong).ok,"unknown opening stock refused")
	return true

func _initialize():
	if not run_checks():expect(false,"runner completed")
	print("MULTICHAIN checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 else 0)
