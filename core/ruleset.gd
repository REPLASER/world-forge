extends RefCounted
## Optional genre-neutral declaration validator. New documents only, no v3 migration.
## No solver, execution, balances across dimensions, map generation or physical authority.
const F=preload("res://core/forge.gd")
const BASE_UNITS={"mass":"g","volume":"ml","count":"each","energy":"J","elapsed_time":"min","worker_time":"worker_min","slot_time":"slot_min","length":"mm"}
const PHYSICAL=["mass","volume","count","energy"]
const FRAMES=["terrain_grid","node_graph"]
const MAX_AMOUNT:=1000000000
const MAX_FACTOR:=1000000
const MAX_BASE:=1000000000000

static func shape(v:Variant,fields:Array)->bool:
	if not v is Dictionary or v.size()!=fields.size():return false
	for field in fields:
		if not v.has(field):return false
	return true

static func identifier(v:Variant)->bool:
	return v is String and not v.is_empty() and v.length()<=32 and v.is_valid_ascii_identifier()

static func valid_ref(v:Variant)->bool:
	return v is String and not v.strip_edges().is_empty() and v.length()<=256

static func tags(v:Variant,minimum:int)->bool:
	if not v is Array or v.size()<minimum or v.size()>8:return false
	var seen:Dictionary={}
	for tag in v:
		if not identifier(tag) or seen.has(tag):return false
		seen[tag]=true
	return true

static func kind_ok(kind:Variant,dimension:String)->bool:
	match kind:
		"STOCK","FLOW":return dimension in PHYSICAL
		"CAPACITY":return dimension in PHYSICAL or dimension in ["worker_time","slot_time"]
		"SERVICE_REQUEST":return dimension=="count"
	return false

static func amount_in_base(amount:Variant,unit:Variant,units:Dictionary,dimension:String)->Dictionary:
	if not F.valid_int(amount,1,MAX_AMOUNT) or not identifier(unit) or not units.has(unit):return F.issue("Quantity needs a known unit and positive bounded integer amount.")
	var u:Dictionary=units[unit]
	if u.dimension!=dimension:return F.issue("Incompatible quantity dimension.")
	# Multiplication <= 1e15; exact divisibility is checked before converting.
	var product:int=int(amount)*int(u.numerator);var denominator:int=int(u.denominator)
	if product%denominator!=0:return F.issue("Fractional canonical amount cannot be rounded.")
	var base:int=int(float(product)/float(denominator))
	if base<1 or base>MAX_BASE:return F.issue("Canonical quantity exceeds bounds.")
	return {"ok":true,"value":{"amount":int(amount),"unit":unit,"dimension":dimension,"base_amount":base,"base_unit":BASE_UNITS[dimension]}}

static func bare_qty(v:Variant,units:Dictionary,dimension:String)->Dictionary:
	if not shape(v,["amount","unit"]):return F.issue("Typed amount needs amount and unit only.")
	return amount_in_base(v.amount,v.unit,units,dimension)

static func optional_qty(v:Variant,units:Dictionary,dimension:String)->Dictionary:
	return {"ok":true,"value":null} if v==null else bare_qty(v,units,dimension)

static func resource_qty(v:Variant,units:Dictionary,resources:Dictionary,kinds:Array)->Dictionary:
	if not shape(v,["resource","amount","unit"]) or not identifier(v.resource) or not resources.has(v.resource):return F.issue("Quantity needs an explicit known resource.")
	var r:Dictionary=resources[v.resource]
	if not r.kind in kinds:return F.issue("Incompatible resource kind; stock, flow, capacity and request are separate.")
	var normalized:=amount_in_base(v.amount,v.unit,units,str(units[r.unit].dimension))
	if not normalized.ok:return normalized
	normalized.value["resource"]=v.resource;normalized.value["kind"]=r.kind
	return normalized

static func amounts(values:Variant,units:Dictionary,resources:Dictionary,kinds:Array,limit:int=16)->Dictionary:
	if not values is Array or values.size()>limit:return F.issue("Quantity list exceeds declaration bound.")
	var rows:Array=[];var seen:Dictionary={}
	for v in values:
		var ck:=resource_qty(v,units,resources,kinds)
		if not ck.ok:return ck
		if seen.has(ck.value.resource):return F.issue("Duplicate resource in one quantity list.")
		seen[ck.value.resource]=true;rows.append(ck.value)
	return {"ok":true,"value":rows}

static func homogeneous(rows:Array)->bool:
	if rows.is_empty():return false
	for row in rows:
		if row.dimension!=rows[0].dimension:return false
	return true

static func total(rows:Array)->int:
	var out:=0
	for row in rows:out+=int(row.base_amount)
	return out

static func process_row(v:Variant,units:Dictionary,resources:Dictionary,conversions:Dictionary)->Dictionary:
	if not shape(v,["id","mode","inputs","outputs","reference","conversion_id"]) or not identifier(v.id):return F.issue("Invalid process declaration.")
	var input:=amounts(v.inputs,units,resources,["STOCK"]);var output:=amounts(v.outputs,units,resources,["STOCK"])
	if not input.ok:return input
	if not output.ok:return output
	var ins:Array=input.value;var outs:Array=output.value
	match v.mode:
		"BALANCED":
			if ins.is_empty() or outs.is_empty() or not homogeneous(ins+outs) or total(ins)!=total(outs) or v.reference!=null or v.conversion_id!=null:
				return F.issue("Balanced process requires equal canonical quantities in one stock dimension only.")
		"SOURCE":
			if not ins.is_empty() or not homogeneous(outs) or not valid_ref(v.reference) or v.conversion_id!=null:return F.issue("Source declaration requires outputs, one dimension and an authored reference; never actual extraction.")
		"SINK":
			if not outs.is_empty() or not homogeneous(ins) or not valid_ref(v.reference) or v.conversion_id!=null:return F.issue("Sink declaration requires inputs, one dimension and an authored reference; never actual disposal.")
		"CONVERSION":
			if ins.size()!=1 or outs.size()!=1 or v.reference!=null or not identifier(v.conversion_id) or not conversions.has(v.conversion_id):
				return F.issue("Cross-dimension representation requires one explicit declared conversion.")
			var c:Dictionary=conversions[v.conversion_id]
			if ins[0].resource!=c.from_resource or outs[0].resource!=c.to_resource or int(ins[0].base_amount)*int(c.to_base)!=int(outs[0].base_amount)*int(c.from_base):
				return F.issue("Conversion resources or exact authored ratio differ.")
		_:return F.issue("Unknown process mode; no executable rules.")
	return {"ok":true,"value":{"id":v.id,"mode":v.mode,"inputs":ins,"outputs":outs,"reference":v.reference,"conversion_id":v.conversion_id,"scope":"DECLARED_ONLY"}}

static func service_row(v:Variant,units:Dictionary,resources:Dictionary)->Dictionary:
	if not shape(v,["id","request","capacity","duration","reference"]) or not identifier(v.id) or not valid_ref(v.reference):return F.issue("Service declaration needs explicit request, capacity, duration/reference.")
	var req:=resource_qty(v.request,units,resources,["SERVICE_REQUEST"])
	var cap:=amounts(v.capacity,units,resources,["CAPACITY"],8)
	var duration:=optional_qty(v.duration,units,"elapsed_time")
	if not req.ok:return req
	if not cap.ok:return cap
	if not duration.ok:return duration
	if cap.value.is_empty():return F.issue("Service needs at least one declared capacity dimension.")
	return {"ok":true,"value":{"id":v.id,"request":req.value,"capacity":cap.value,"duration":duration.value,"reference":v.reference,"capacity_scope":"TASK_REQUIREMENT_ONLY","scope":"DECLARED_ONLY"}}

static func place_row(v:Variant,units:Dictionary)->Dictionary:
	if not shape(v,["id","frame","required_tags","max_slope_permille","min_clearance","reference"]) or not identifier(v.id) or not v.frame in FRAMES or not tags(v.required_tags,1) or not valid_ref(v.reference):
		return F.issue("Invalid place rule declaration.")
	if v.max_slope_permille!=null and (v.frame!="terrain_grid" or not F.valid_int(v.max_slope_permille,0,2000)):
		return F.issue("Slope only has a declared terrain-grid meaning.")
	var clear:=optional_qty(v.min_clearance,units,"length")
	if not clear.ok:return clear
	return {"ok":true,"value":{"id":v.id,"frame":v.frame,"required_tags":v.required_tags.duplicate(),"max_slope_permille":v.max_slope_permille,"min_clearance":clear.value,"reference":v.reference,"scope":"DECLARED_ONLY"}}

static func route_row(v:Variant,units:Dictionary,resources:Dictionary,places:Dictionary)->Dictionary:
	if not shape(v,["id","frame","mode","from_place","to_place","required_tags","max_distance","capacity","reference"]) or not identifier(v.id) or not identifier(v.mode) or not v.frame in FRAMES or not tags(v.required_tags,0) or not valid_ref(v.reference):
		return F.issue("Invalid route rule declaration.")
	if not identifier(v.from_place) or not identifier(v.to_place) or not places.has(v.from_place) or not places.has(v.to_place):
		return F.issue("Route needs known place-rule endpoints.")
	if places[v.from_place].frame!=v.frame or places[v.to_place].frame!=v.frame:return F.issue("Route/place frame mismatch.")
	var dist:=optional_qty(v.max_distance,units,"length")
	if not dist.ok:return dist
	var cap:Dictionary={"ok":true,"value":null} if v.capacity==null else resource_qty(v.capacity,units,resources,["FLOW","CAPACITY"])
	if not cap.ok:return cap
	return {"ok":true,"value":{"id":v.id,"frame":v.frame,"mode":v.mode,"from_place":v.from_place,"to_place":v.to_place,"required_tags":v.required_tags.duplicate(),
		"max_distance":dist.value,"capacity":cap.value,"capacity_scope":"NOT_DECLARED" if cap.value==null else "NAMED_INTERVAL_LIMIT_ONLY","reference":v.reference,"scope":"DECLARED_ONLY"}}

static func checked(doc:Variant)->Dictionary:
	if not shape(doc,["schema","id","label","period","units","resources","conversions","processes","services","place_rules","route_rules"]) or doc.schema!="wf.ruleset.v1" or not identifier(doc.id) or not valid_ref(doc.label) or doc.label.length()>80:
		return F.issue("Expected optional wf.ruleset.v1; no implicit v3 migration.")
	var limits={"units":24,"resources":32,"conversions":16,"processes":32,"services":16,"place_rules":16,"route_rules":32}
	for field in limits:
		if not doc[field] is Array or doc[field].size()>limits[field]:return F.issue("Invalid declaration collection: "+field)
	if doc.units.is_empty() or doc.resources.is_empty():return F.issue("Declare units and resources explicitly.")
	var units:Dictionary={};var resources:Dictionary={};var conversions:Dictionary={};var pairs:Dictionary={};var resource_rows:Array=[]
	for u in doc.units:
		if not shape(u,["id","dimension","numerator","denominator"]) or not identifier(u.id) or units.has(u.id) or not u.dimension is String or not BASE_UNITS.has(u.dimension) or not F.valid_int(u.numerator,1,MAX_FACTOR) or not F.valid_int(u.denominator,1,MAX_FACTOR):
			return F.issue("Unknown/duplicate unit, dimension or rational scale.")
		for canonical_dim in BASE_UNITS:
			if str(u.id).to_lower()==str(BASE_UNITS[canonical_dim]).to_lower() and (u.dimension!=canonical_dim or int(u.numerator)!=int(u.denominator)):
				return F.issue("Reserved canonical unit label must keep its dimension and 1:1 scale.")
		units[u.id]=u
	if not shape(doc.period,["id","duration"]) or not identifier(doc.period.id):return F.issue("Explicit named interval and optional elapsed duration required.")
	var duration:=optional_qty(doc.period.duration,units,"elapsed_time")
	if not duration.ok:return duration
	for r in doc.resources:
		if not shape(r,["id","kind","unit","category"]) or not identifier(r.id) or resources.has(r.id) or not identifier(r.category) or not identifier(r.unit) or not units.has(r.unit) or not kind_ok(r.kind,str(units[r.unit].dimension)):
			return F.issue("Unknown or duplicate resource, unit or resource kind.")
		resources[r.id]=r
		var dimension:String=str(units[r.unit].dimension)
		resource_rows.append({"id":r.id,"kind":r.kind,"category":r.category,"declared_unit":r.unit,"dimension":dimension,"base_unit":BASE_UNITS[dimension]})
	for c in doc.conversions:
		if not shape(c,["id","from_resource","to_resource","from_base","to_base","evidence_ref"]) or not identifier(c.id) or conversions.has(c.id) or not identifier(c.from_resource) or not identifier(c.to_resource) or not resources.has(c.from_resource) or not resources.has(c.to_resource) or not F.valid_int(c.from_base,1,MAX_FACTOR) or not F.valid_int(c.to_base,1,MAX_FACTOR) or not valid_ref(c.evidence_ref):
			return F.issue("Cross-dimension mapping requires known resources, exact ratio and authored reference.")
		var a:Dictionary=resources[c.from_resource];var b:Dictionary=resources[c.to_resource]
		var pair:String=c.from_resource+"|"+c.to_resource
		if a.kind!="STOCK" or b.kind!="STOCK" or units[a.unit].dimension==units[b.unit].dimension or pairs.has(pair):
			return F.issue("Mapping only between distinct stock dimensions; no duplicate pair or inferred conversion.")
		pairs[pair]=true;conversions[c.id]=c
	var processes:Array=[];var services:Array=[];var place_rules:Array=[];var route_rules:Array=[]
	var process_ids:Dictionary={};var service_ids:Dictionary={};var places:Dictionary={};var route_ids:Dictionary={}
	for row in doc.processes:
		var pr:=process_row(row,units,resources,conversions)
		if not pr.ok:return pr
		if process_ids.has(pr.value.id):return F.issue("Duplicate process ID.")
		process_ids[pr.value.id]=true;processes.append(pr.value)
	for row in doc.services:
		var se:=service_row(row,units,resources)
		if not se.ok:return se
		if service_ids.has(se.value.id):return F.issue("Duplicate service ID.")
		service_ids[se.value.id]=true;services.append(se.value)
	for row in doc.place_rules:
		var pl:=place_row(row,units)
		if not pl.ok:return pl
		if places.has(pl.value.id):return F.issue("Duplicate place rule ID.")
		places[pl.value.id]=pl.value;place_rules.append(pl.value)
	for row in doc.route_rules:
		var rt:=route_row(row,units,resources,places)
		if not rt.ok:return rt
		if route_ids.has(rt.value.id):return F.issue("Duplicate route rule ID.")
		route_ids[rt.value.id]=true;route_rules.append(rt.value)
	return {"ok":true,"value":{
		"schema":"wf.ruleset.review.v1","ruleset_id":doc.id,"scope":"DECLARATIONS_ONLY",
		"period":{"id":doc.period.id,"duration":duration.value},"unit_count":units.size(),"resource_count":resources.size(),
		"resource_rows":resource_rows,"conversions":doc.conversions.duplicate(true),"processes":processes,"services":services,"place_rules":place_rules,"route_rules":route_rules,
		"not_modeled":{"solver":"NOT_MODELED","source_and_sink_authority":"NOT_MODELED","physical_geometry":"NOT_MODELED","runtime_production":"NOT_MODELED",
			"actual_services":"NOT_MODELED","seasonality":"NOT_MODELED","labor_scheduling":"NOT_MODELED","ownership":"NOT_MODELED"}
	}}
