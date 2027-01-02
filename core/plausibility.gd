extends RefCounted
## Read-only design evidence for all declared goods in the existing v3 mass ledger.
## No extraction, profession, service, elapsed time, permission or realism authority.
const F=preload("res://core/forge.gd")
const G=preload("res://core/profile.gd")
const P=preload("res://core/project.gd")

static func lookup(rows:Array,key:String)->Dictionary:
	var out:Dictionary={}
	for row in rows:out[row[key]]=row
	return out

static func note_for(good:String,amount:int,notes:Dictionary)->Dictionary:
	var state:String="NONE_REMAINING";var text:String=""
	if amount>0:
		state="DECLARED_REVIEW_NOTE_ONLY" if notes.has(good) else "UNKNOWN_PURPOSE"
		if notes.has(good):text=str(notes[good])
	return {"state":state,"amount_g":amount,"note":text}

static func role_for(good:String,site:Dictionary,profile_row:Dictionary,derived:Dictionary,recipes:Dictionary)->Dictionary:
	var kind:String=str(profile_row.kind)
	var relation:String="";var unit:String="g_per_named_interval";var scope:String="PROVISIONING_MASS_CAPACITY_ONLY"
	if kind=="recipe_batches":
		var recipe:Dictionary=recipes[profile_row.recipe]
		if recipe.inputs_g.has(good):relation="recipe_input"
		elif recipe.outputs_g.has(good):relation="recipe_output"
		else:return {}
		unit="batch_count_per_named_interval";scope="RECIPE_BATCH_CAPACITY_ONLY"
	else:
		if profile_row.resource!=good:return {}
		if kind=="final_service":relation="final_mass_demand";scope="MASS_SERVING_CAPACITY_ONLY"
		else:relation=str(profile_row.metric)
	var out:Dictionary=derived.duplicate(true)
	out["site"]=site.id;out["unit"]=unit;out["scope"]=scope;out["relation"]=relation
	return out

static func resource_row(good:String,spec:Dictionary,report:Dictionary,notes:Dictionary)->Dictionary:
	var region:Dictionary=report.region
	var totals:Dictionary=region.totals[good].duplicate(true)
	var receipts:Array=[];var producers:Array=[];var consumers:Array=[];var demand:Array=[]
	var roles:Array=[];var transfers:Array=[];var flags:Array=[]
	var plans:=lookup(report.sites,"id");var ledger_sites:=lookup(region.sites,"id")
	var local_specs:=lookup(spec.sites,"id")
	var touched_routes:Dictionary={};var missing_role:=false;var producer_missing:=false;var affected_input:=false;var limiting_input:=false
	for site in spec.region.settlements:
		var actual:Dictionary=ledger_sites[site.id]
		var local:Dictionary=local_specs[site.id]
		var line:Dictionary=actual.ledger[good]
		var recipes:=lookup(actual.recipes,"id")
		if site.stock.has(good):
			receipts.append({"site":site.id,"opening_g":line.opening,"state":"DECLARED_STOCK_ONLY"})
		if site.demand.has(good):
			demand.append({"site":site.id,"target_g":line.final_demand,"consumed_g":line.final_consumed,"unmet_g":line.unmet})
		for recipe in site.recipes:
			var rec:Dictionary=recipes[recipe.id]
			var relevant:bool=recipe.inputs_g.has(good) or recipe.outputs_g.has(good)
			if not relevant:continue
			var mapped:=false
			for prof in local.profiles:
				if prof.kind=="recipe_batches" and prof.recipe==recipe.id:mapped=true;break
			if not mapped and int(rec.target_batches)>0:missing_role=true
			var row:Dictionary={"site":site.id,"recipe":recipe.id,"target_batches":rec.target_batches,"actual_batches":rec.actual_batches,"missing_batches":rec.missing_batches,
				"limiting_inputs":rec.limiting_inputs.duplicate(true),"recipe_role_declared":mapped}
			if recipe.outputs_g.has(good):
				var produced:Dictionary=row.duplicate(true)
				produced["target_g"]=int(rec.target_batches)*int(recipe.outputs_g[good])
				produced["actual_g"]=rec.output_produced_g[good]
				producers.append(produced)
				if int(rec.missing_batches)>0:producer_missing=true
			if recipe.inputs_g.has(good):
				var consumed:Dictionary=row.duplicate(true)
				consumed["target_g"]=int(rec.target_batches)*int(recipe.inputs_g[good])
				consumed["actual_g"]=rec.input_consumed_g[good]
				consumers.append(consumed)
				if int(rec.missing_batches)>0:affected_input=true
				if rec.limiting_inputs.has(good):limiting_input=true
		var derived:=lookup(plans[site.id].derivation,"kit")
		for prof in local.profiles:
			var role:=role_for(good,site,prof,derived[prof.kit],recipes)
			if not role.is_empty():roles.append(role)
	for movement in region.transfers:
		if movement.resource!=good:continue
		transfers.append(movement.duplicate(true))
		for route_id in movement.route:touched_routes[route_id]=true
	var route_rows:Array=[]
	for route in region.routes:
		if touched_routes.has(route.id):route_rows.append(route.duplicate(true))
	var active:bool=not receipts.is_empty() or not producers.is_empty() or not consumers.is_empty() or not demand.is_empty()
	if not active:flags.append("REVIEW_NO_DECLARED_ACTIVITY")
	if int(totals.unmet)>0:flags.append("HOLD_UNMET_FINAL_DEMAND")
	if producer_missing:flags.append("HOLD_MISSING_PRODUCTION_BATCHES")
	if affected_input:flags.append("REVIEW_AFFECTED_CONSUMING_RECIPE")
	if limiting_input:flags.append("HOLD_LIMITING_INPUT")
	if int(totals.final_demand)+int(totals.recipe_input_target)>0 and int(totals.opening)+int(totals.produced)==0:
		flags.append("HOLD_NO_REALIZED_SUPPLY")
	if missing_role:flags.append("REVIEW_RECIPE_CAPACITY_ROLE_NOT_DECLARED")
	var purpose:=note_for(good,int(totals.remaining),notes)
	if purpose.state=="UNKNOWN_PURPOSE":flags.append("REVIEW_UNASSIGNED_REMAINDER")
	return {"resource":good,"totals":totals,"declared_activity":active,"opening_declarations":receipts,"producing_recipes":producers,"consuming_recipes":consumers,"final_demands":demand,
		"role_rows":roles,"capacity_mapping":"DECLARED_DESIGN_CAPACITY_ONLY" if not roles.is_empty() else "NO_CAPACITY_ROLE_DECLARED",
		"transfers":transfers,"used_route_rows":route_rows,"remainder_purpose":purpose,"flags":flags}

static func inspect(profile:Variant,scenario:Variant,report:Variant,remainder_notes:Variant={})->Dictionary:
	var compiled:=G.compile(profile,scenario)
	if not compiled.ok:return compiled
	var spec:Dictionary=compiled.value
	if not remainder_notes is Dictionary:return F.issue("Expected optional resource-keyed review notes, never a stock or rights declaration.")
	for id in remainder_notes:
		if not spec.region.resources.has(id) or not remainder_notes[id] is String or str(remainder_notes[id]).strip_edges().is_empty() or str(remainder_notes[id]).length()>256:
			return F.issue("Unknown resource or invalid remainder review note.")
	var replay:=P.audit(spec,report)
	if not replay.ok:return replay
	var exact:Dictionary=report
	var rows:Array=[];var active:=0;var flagged:=0
	for good:String in spec.region.resources:
		var row:=resource_row(good,spec,exact,remainder_notes)
		rows.append(row)
		if row.declared_activity:active+=1
		if not row.flags.is_empty():flagged+=1
	return {"ok":true,"value":{
		"scope":"DESIGN_ONLY_MASS_PLAN","replayed":true,"resource_order":spec.region.resources.duplicate(),
		"period":spec.region.period,"quantity_unit":"g","regional_complete":exact.regional_complete,"all_local_plans_generated":exact.all_local_plans_generated,
		"rows":rows,"route_rows":exact.region.routes.duplicate(true),
		"summary":{"resources_listed":rows.size(),"resources_with_declared_activity":active,"resources_flagged_for_review":flagged},
		"not_modeled":{"actual_source_provenance":"NOT_MODELED","worker_labor":"NOT_MODELED","duration_and_seasonality":"NOT_MODELED",
			"physical_service_execution":"NOT_MODELED","resource_renewal":"NOT_MODELED","prices_and_money":"NOT_MODELED","physical_site_or_path_rights":"NOT_MODELED"}
	}}
