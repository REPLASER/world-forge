extends RefCounted
## Data-only game/era archetypes -> existing explicit mass project.
## Stock, need, quantity and world routes are provided by the scenario, not
## invented by the profile. No genre-specific runtime or external execution.
const F=preload("res://core/forge.gd")
const R=preload("res://core/region.gd")
const P=preload("res://core/project.gd")
const T=preload("res://core/road_topology.gd")

static func id_list(v:Variant,allowed:Variant,limit:int)->bool:
	if not v is Array or v.size()>limit:return false
	var seen:Dictionary={}
	for item in v:
		if not R.ascii_id(item) or seen.has(item) or (allowed!=null and not allowed.has(item)):return false
		seen[item]=true
	return true

static func exact_values(v:Variant,keys:Array,low:int,high:int)->bool:
	if not v is Dictionary or v.size()!=keys.size():return false
	for key in keys:
		if not v.has(key) or not F.valid_int(v[key],low,high):return false
	return true

static func checked_archetype(a:Variant,resources:Array,kits:Dictionary)->Dictionary:
	if not a is Dictionary or a.size()!=7 or not R.ascii_id(a.get("id")) or not id_list(a.get("stock_resources"),resources,16) or not id_list(a.get("demand_resources"),resources,16) or not id_list(a.get("base_roles"),kits,16) or not a.get("recipes") is Array or a.recipes.size()>4 or not a.get("profiles") is Array or a.profiles.size()>16 or not a.get("links") is Array or a.links.size()>12:
		return F.issue("Invalid site archetype; stocks, demands, base roles, recipe templates, profiles and links must be explicit.")
	var recipes:Dictionary={}
	var recipe_ids:Array=[]
	for r in a.recipes:
		if not r is Dictionary or r.size()!=3 or not r.has("id") or not r.has("inputs_g") or not r.has("outputs_g"):return F.issue("Recipe template needs explicit ID and gram input/output maps.")
		var candidate:Dictionary=r.duplicate(true)
		candidate["max_batches"]=1
		if not R.valid_mass_recipe(candidate,resources,recipes):return F.issue("Invalid or non-conserving mass recipe template: "+str(r.get("id","unknown")))
		recipes[r.id]=r
		recipe_ids.append(r.id)
	var roles:Dictionary={}
	for kit in a.base_roles:roles[kit]=true
	var provisioning:Array=[]
	for prof in a.profiles:
		if not prof is Dictionary or not prof.get("kit") is String or not kits.has(prof.kit) or roles.has(prof.kit) or not F.valid_int(prof.get("capacity"),1,1000000) or not prof.get("kind") is String:
			return F.issue("Unknown, duplicate or invalid archetype role/capacity.")
		roles[prof.kit]=true
		match prof.kind:
			"recipe_batches":
				if prof.size()!=4 or not prof.get("recipe") is String or not recipes.has(prof.recipe):return F.issue("Recipe capacity role needs an existing archetype recipe.")
			"final_service":
				if prof.size()!=4 or not prof.get("resource") is String or not a.demand_resources.has(prof.resource):return F.issue("Final service role needs an explicit archetype demand resource.")
			"provisioning":
				if prof.size()!=5 or not prof.get("resource") is String or not resources.has(prof.resource) or not prof.get("metric") is String or not P.STOCK_METRICS.has(prof.metric):return F.issue("Provisioning template requires metric/resource/capacity, not an invented target.")
				provisioning.append(prof.kit)
			_:return F.issue("Unknown archetype role kind.")
	var seen_links:Dictionary={}
	for link in a.links:
		if not link is Dictionary or link.size()!=5 or not link.get("resource") is String or not resources.has(link.resource) or seen_links.has(link.resource) or not link.get("supplier") is String or not link.get("consumer") is String or link.supplier==link.consumer or not roles.has(link.supplier) or not roles.has(link.consumer) or not F.valid_int(link.get("capacity"),1,64) or not F.valid_int(link.get("max_steps"),0,512):
			return F.issue("Invalid or unknown archetype functional link/resource/role.")
		seen_links[link.resource]=true
	return {"ok":true,"value":a,"recipe_ids":recipe_ids,"provisioning":provisioning}

static func checked(profile:Variant)->Dictionary:
	if not profile is Dictionary or profile.size()!=7 or profile.get("schema")!="wf.profile.v1" or not R.ascii_id(profile.get("id")) or not T.opaque(profile.get("label")) or profile.label.length()>64 or profile.get("quantity_unit")!="g" or not id_list(profile.get("resources"),null,16) or profile.resources.is_empty() or not profile.get("archetypes") is Array or profile.archetypes.is_empty() or profile.archetypes.size()>16:
		return F.issue("Expected explicit wf.profile.v1 label, grams, resources, kit catalog and archetypes.")
	var catalog:=F.checked_catalog(profile.get("catalog"))
	if not catalog.ok:return catalog
	var ar:Dictionary={}
	for a in profile.archetypes:
		var ck:=checked_archetype(a,profile.resources,catalog.kits)
		if not ck.ok:return ck
		if ar.has(a.id):return F.issue("Duplicate archetype ID.")
		ar[a.id]=ck
	return {"ok":true,"archetypes":ar}

static func compile(profile:Variant,scenario:Variant)->Dictionary:
	var ck:=checked(profile)
	if not ck.ok:return ck
	if not scenario is Dictionary or scenario.size()!=5 or scenario.get("schema")!="wf.profile_scenario.v1" or scenario.get("profile_id")!=profile.id or not scenario.get("period") is String or scenario.period.is_empty() or scenario.period.length()>48 or not scenario.get("sites") is Array or scenario.sites.size()<2 or scenario.sites.size()>16 or not scenario.get("routes") is Array or scenario.routes.size()>48:
		return F.issue("Expected matching wf.profile_scenario.v1 with named period, 2-16 sites and explicit routes.")
	var seen:Dictionary={}
	var settlement_rows:Array=[]
	var layout_rows:Array=[]
	for site in scenario.sites:
		if not site is Dictionary or site.size()!=13 or not R.ascii_id(site.get("id")) or seen.has(site.id) or not site.get("name") is String or site.name.is_empty() or site.name.length()>48 or not site.get("archetype") is String or not ck.archetypes.has(site.archetype) or not site.has("seed") or not site.has("width") or not site.has("height") or not site.has("reserved") or not site.has("max_occupied_cells"):
			return F.issue("Unknown or invalid scenario site/archetype/geometry.")
		seen[site.id]=true
		var record:Dictionary=ck.archetypes[site.archetype]
		var ar:Dictionary=record.value
		if not exact_values(site.get("stock"),ar.stock_resources,0,R.MAX_Q) or not exact_values(site.get("demand"),ar.demand_resources,0,R.MAX_Q) or not exact_values(site.get("recipe_targets"),record.recipe_ids,0,10000) or not exact_values(site.get("provisioning_targets"),record.provisioning,0,10000000) or not exact_values(site.get("base_quotas"),ar.base_roles,1,64):
			return F.issue("Site "+str(site.id)+" must provide every stock, demand, batch, provisioning and base-role target explicitly; unknown targets are refused.")
		var recipes:Array=[]
		for r in ar.recipes:
			var made:Dictionary=r.duplicate(true)
			made["max_batches"]=site.recipe_targets[r.id]
			recipes.append(made)
		var profiles:Array=[]
		for prof in ar.profiles:
			var made:Dictionary=prof.duplicate(true)
			if prof.kind=="provisioning":made["planned_units"]=site.provisioning_targets[prof.kit]
			profiles.append(made)
		settlement_rows.append({"id":site.id,"name":site.name,"stock":site.stock.duplicate(true),"demand":site.demand.duplicate(true),"recipes":recipes})
		layout_rows.append({"id":site.id,"seed":site.seed,"width":site.width,"height":site.height,"reserved":site.reserved,"max_occupied_cells":site.max_occupied_cells,
			"base_quotas":site.base_quotas.duplicate(true),"profiles":profiles,"links":ar.links.duplicate(true)})
	var project:Dictionary={"schema":"wf.project.v1","catalog":profile.catalog.duplicate(true),"region":{"schema":"wf.region.v3","quantity_unit":"g","period":scenario.period,
		"resources":profile.resources.duplicate(),"settlements":settlement_rows,"routes":scenario.routes.duplicate(true)},"sites":layout_rows}
	var valid:=P.checked(project)
	if not valid.ok:return valid
	# Do not write a project so large that the existing reader cannot validate it.
	if JSON.stringify(project,"\t",true).to_utf8_buffer().size()+1>F.MAX_BYTES:return F.issue("Compiled project exceeds the existing 2 MiB reader limit.")
	return {"ok":true,"value":project.duplicate(true)}

static func audit(profile:Variant,scenario:Variant,project:Variant)->Dictionary:
	var rebuilt:=compile(profile,scenario)
	if not rebuilt.ok:return rebuilt
	if R.normalized(project)!=R.normalized(rebuilt.value):return F.issue("Project differs from exact profile and explicit scenario expansion.")
	return {"ok":true,"profile_id":profile.id,"sites":rebuilt.value.sites.size(),"routes":rebuilt.value.region.routes.size()}
