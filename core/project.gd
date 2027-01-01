extends RefCounted
## Design-time bridge: regional targets -> planned site quotas;
## replayed outcomes -> operational equivalents, never automatic demolition.
const F=preload("res://core/forge.gd")
const R=preload("res://core/region.gd")
const STOCK_METRICS := ["opening","produced","imports","exports","remaining"]

static func checked(spec:Variant)->Dictionary:
	if not spec is Dictionary or spec.size()!=4 or not spec.get("schema") is String or spec.schema!="wf.project.v1" or not spec.get("sites") is Array:
		return F.issue("Expected wf.project.v1 with region, catalog and sites.")
	var region:=R.checked(spec.get("region"))
	if not region.ok:return region
	var catalog:=F.checked_catalog(spec.get("catalog"))
	if not catalog.ok:return catalog
	if spec.sites.size()!=region.sites.size():return F.issue("Project needs exactly one layout specification per settlement.")
	var sites:={}
	for s in spec.sites:
		if not s is Dictionary or s.size()!=9 or not R.ascii_id(s.get("id")) or not region.sites.has(s.id) or sites.has(s.id):
			return F.issue("Invalid or duplicate local project site.")
		if not F.valid_int(s.get("seed"),0,1000000000) or not F.valid_int(s.get("width"),16,64) or not F.valid_int(s.get("height"),12,48) or not F.valid_int(s.get("max_occupied_cells"),1,3072):
			return F.issue("Invalid site geometry or area budget: "+str(s.id))
		var mask:=F.checked_reserved(s.get("reserved"),int(s.width),int(s.height))
		if not mask.ok:return mask
		if not s.get("base_quotas") is Dictionary or not s.get("profiles") is Array or s.profiles.size()>16 or not s.get("links") is Array or s.links.size()>12:
			return F.issue("Invalid project role profiles or links.")
		var roles:={}
		for kit in s.base_quotas:
			if not kit is String or not catalog.kits.has(kit) or not F.valid_int(s.base_quotas[kit],1,64):
				return F.issue("Invalid explicit base quota.")
			roles[kit]=true
		for profile in s.profiles:
			if not profile is Dictionary or not profile.get("kit") is String or not catalog.kits.has(profile.kit) or roles.has(profile.kit) or not F.valid_int(profile.get("capacity"),1,1000000) or not profile.get("kind") is String:
				return F.issue("Invalid or duplicate capacity profile.")
			roles[profile.kit]=true
			match profile.kind:
				"recipe_batches":
					if profile.size()!=4 or not profile.get("recipe") is String:return F.issue("Recipe profile needs a recipe ID and capacity.")
					var found:=false
					for rec in region.sites[s.id].recipes:
						if rec.id==profile.recipe:found=true;break
					if not found:return F.issue("Unknown recipe profile: "+str(profile.recipe))
				"final_service":
					if profile.size()!=4 or not profile.get("resource") is String or not region.resources.has(profile.resource):return F.issue("Final service profile needs a known resource.")
				"provisioning":
					if profile.size()!=6 or not profile.get("resource") is String or not region.resources.has(profile.resource) or not profile.get("metric") is String or not STOCK_METRICS.has(profile.metric) or not F.valid_int(profile.get("planned_units"),0,10000000):
						return F.issue("Provisioning profile needs explicit planned units and known realized stock metric.")
				_:return F.issue("Unknown project profile kind.")
		var resources:={}
		for edge in s.links:
			if not edge is Dictionary or edge.size()!=5 or not R.ascii_id(edge.get("resource")) or resources.has(edge.resource) or not edge.get("supplier") is String or not edge.get("consumer") is String or edge.supplier==edge.consumer or not roles.has(edge.supplier) or not roles.has(edge.consumer) or not F.valid_int(edge.get("capacity"),1,64) or not F.valid_int(edge.get("max_steps"),0,512):
				return F.issue("Invalid local project link.")
			resources[edge.resource]=true
		sites[s.id]=s
	return {"ok":true,"sites":sites}

static func equiv(units:int,capacity:int)->int:
	return ceili(float(units)/float(capacity))

static func derive(site:Dictionary,regional:Dictionary)->Dictionary:
	var quotas:Dictionary=site.base_quotas.duplicate(true)
	var rows:=[]
	var base_ids:Array=site.base_quotas.keys()
	base_ids.sort()
	for kit:String in base_ids:
		rows.append({"kit":kit,"kind":"explicit_base_quota","planned_buildings":int(site.base_quotas[kit]),"operational_equivalents":null})
	var capacity_warnings:=0
	for profile in site.profiles:
		var planned:=0
		var actual:=0
		var metric:=""
		match profile.kind:
			"recipe_batches":
				metric=str(profile.recipe)
				for recipe in regional.recipes:
					if recipe.id==profile.recipe:
						planned=int(recipe.target_batches)
						actual=int(recipe.actual_batches)
						break
			"final_service":
				metric=str(profile.resource)
				var ledger:Dictionary=regional.ledger[profile.resource]
				planned=int(ledger.final_demand)
				actual=int(ledger.final_consumed)
			"provisioning":
				metric=str(profile.metric)+":"+str(profile.resource)
				planned=int(profile.planned_units)
				actual=int(regional.ledger[profile.resource][profile.metric])
		var cap:=int(profile.capacity)
		var count:=equiv(planned,cap)
		var operating:=equiv(actual,cap)
		if count>0:quotas[profile.kit]=count
		var overflow:=maxi(0,actual-count*cap)
		if overflow>0:capacity_warnings+=1
		rows.append({"kit":profile.kit,"kind":profile.kind,"metric":metric,"planned_units":planned,"realized_units":actual,"capacity_per_building":cap,"planned_buildings":count,"operational_equivalents":operating,"idle_building_equivalents":maxi(0,count-operating),"planned_unit_shortfall":maxi(0,planned-actual),"realized_units_above_planned_capacity":overflow})
	var links:=[]
	var inactive:=[]
	var blockers:=[]
	for e in site.links:
		if not quotas.has(e.consumer):
			inactive.append({"resource":e.resource,"reason":"No planned consumer role."})
		elif not quotas.has(e.supplier):
			blockers.append("Planned consumer "+str(e.consumer)+" lacks planned supplier "+str(e.supplier)+" for "+str(e.resource)+".")
		else:links.append(e.duplicate(true))
	var brief:={"schema":"wf.program.v1","quotas":quotas,"max_occupied_cells":int(site.max_occupied_cells),"links":links}
	var building_total:=0
	for qty in quotas.values():building_total+=int(qty)
	return {"id":site.id,"name":regional.name,"derivation":rows,"planned_building_total":building_total,"capacity_warnings":capacity_warnings,"brief":brief,"inactive_links":inactive,"blockers":blockers,"plan":null,"layout_status":"pending"}

static func solve(spec:Variant)->Dictionary:
	var ck:=checked(spec)
	if not ck.ok:return ck
	var regional:=R.solve(spec.region)
	if not regional.ok:return regional
	# Regional output is already replay-verified by R.solve. Local geometry
	# derives planned infrastructure separately from actual economic use.
	var reports:=[]
	var all_layouts:=true
	var warnings:=0
	for ledger_site in regional.value.sites:
		var site:Dictionary=ck.sites[ledger_site.id]
		var report:=derive(site,ledger_site)
		warnings+=int(report.capacity_warnings)
		if not report.blockers.is_empty():
			report.layout_status="blocked"
			all_layouts=false
		elif int(report.planned_building_total)==0:
			report.layout_status="no_planned_buildings"
		else:
			var layout:=F.generate_program(spec.catalog,int(site.seed),int(site.width),int(site.height),report.brief,site.reserved)
			if layout.ok:
				report.plan=layout.value
				report.layout_status="planned"
			else:
				report.layout_status="blocked"
				report.blockers.append(layout.error)
				all_layouts=false
		reports.append(report)
	return {"ok":true,"value":{"schema":"wf.project.result.v1","algorithm":"capacity-to-blueprint-1","region":regional.value,"regional_complete":regional.value.complete,"all_local_plans_generated":all_layouts,"realized_capacity_warnings":warnings,"sites":reports}}

static func audit(spec:Variant,report:Variant)->Dictionary:
	if not report is Dictionary or not report.get("schema") is String or report.schema!="wf.project.result.v1":
		return F.issue("Invalid project report.")
	var ck:=checked(spec)
	if not ck.ok:return ck
	var actual_region:=R.audit(spec.region,report.get("region"))
	if not actual_region.ok:return actual_region
	var expected:=solve(spec)
	if not expected.ok:return expected
	if R.normalized(expected.value)!=R.normalized(report):
		return F.issue("Project report differs from replayed region, derived capacities or validated plans.")
	return {"ok":true,"regional_complete":expected.value.regional_complete,"all_local_plans_generated":expected.value.all_local_plans_generated,"realized_capacity_warnings":expected.value.realized_capacity_warnings}

static func extract(report:Variant,id:String)->Dictionary:
	if not report is Dictionary or not report.get("schema") is String or report.schema!="wf.project.result.v1" or not report.get("sites") is Array:
		return F.issue("Invalid project report.")
	for row in report.sites:
		if not row is Dictionary or not row.get("id") is String or row.id!=id:continue
		if not row.get("layout_status") is String or row.layout_status!="planned" or not row.get("plan") is Dictionary:
			return F.issue("Site has no validated local plan: "+id)
		var verified:=F.validate(row.plan)
		if not verified.ok:return verified
		if row.plan.schema!="wf.plan.v3":return F.issue("Project site needs a functional plan.")
		return {"ok":true,"value":row.plan.duplicate(true)}
	return F.issue("Unknown project site: "+id)

static func readable(report:Dictionary)->String:
	var lines:=PackedStringArray(["REGIONAL PROJECT | regional complete="+str(report.regional_complete)+" | local layouts="+str(report.all_local_plans_generated),"Planning and actual throughput are separate. Building equivalents are not individual runtime occupancy."])
	if report.region.get("quantity_unit")=="g":
		lines.append("Resource amounts, provisioning and final service capacities are grams per "+str(report.region.period)+"; recipe throughput is batches.")
	for resource in report.region.resource_order:
		var total:Dictionary=report.region.totals[resource]
		if int(total.final_demand)>0:lines.append("%s: final %d/%d; unmet %d; residual %d"%[resource,total.final_consumed,total.final_demand,total.unmet,total.remaining])
	for site in report.sites:
		lines.append("%s: %d planned buildings | %s"%[site.name,site.planned_building_total,site.layout_status])
		for row in site.derivation:
			if row.kind=="explicit_base_quota":
				lines.append("  %s: %d explicitly specified (no inferred usage)"%[row.kit,row.planned_buildings])
			else:
				lines.append("  %s [%s]: target %d, realized %d; planned %d buildings, actual-use equivalents %d, idle equivalents %d, capacity excess %d units"%[row.kit,row.metric,row.planned_units,row.realized_units,row.planned_buildings,row.operational_equivalents,row.idle_building_equivalents,row.realized_units_above_planned_capacity])
		for blocker in site.blockers:lines.append("  BLOCKED: "+str(blocker))
	return "\n".join(lines)
