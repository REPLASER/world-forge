extends RefCounted
## Atlas bridge: typed source features and explicit author bindings to the
## existing project solver. No CRS conversion, inferred graph, or source edits.
const F=preload("res://core/forge.gd")
const R=preload("res://core/region.gd")
const P=preload("res://core/project.gd")
const S=preload("res://core/scene_export.gd")
const M=preload("res://core/metric.gd")
const T=preload("res://core/road_topology.gd")
const MAX_COORD:=10000000.0
const MAX_FEATURES:=256
const MAX_VERTICES:=8192

static func num(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and absf(float(v))<=MAX_COORD

static func point(v:Variant)->bool:
	return v is Array and v.size()==2 and num(v[0]) and num(v[1])

static func same(a:Array,b:Array)->bool:
	return float(a[0])==float(b[0]) and float(a[1])==float(b[1])

static func inside(v:Array,b:Array)->bool:
	return v[0]>=b[0] and v[0]<=b[2] and v[1]>=b[1] and v[1]<=b[3]

static func box_ok(b:Variant)->bool:
	if not b is Array or b.size()!=4:return false
	for n in b:
		if not num(n):return false
	return float(b[2])>float(b[0]) and float(b[3])>float(b[1])

static func ring_ok(r:Variant)->bool:
	if not r is Array or r.size()<4 or r.size()>1025:return false
	for p in r:
		if not point(p):return false
	return same(r[0],r[-1])

# Structural inventory only. Do not call this a region polygon/topology
# validator, nor measure a geographic CRS as metres.
static func geometry_points(g:Variant)->Dictionary:
	if not g is Dictionary or not g.get("type") is String:return F.issue("Missing or unsupported geometry.")
	var coords:Variant=g.get("coordinates")
	var points:Array=[]
	match g.type:
		"Point":
			if not point(coords):return F.issue("Expected a finite 2D point.")
			points.append(coords)
		"LineString":
			if not coords is Array or coords.size()<2 or coords.size()>1024:return F.issue("Invalid 2D line.")
			for v in coords:
				if not point(v):return F.issue("Invalid line point.")
				points.append(v)
		"Polygon","MultiPolygon":
			if not coords is Array or coords.is_empty():return F.issue("Empty polygon geometry.")
			var polys:Array=[coords] if g.type=="Polygon" else coords
			if polys.size()>32:return F.issue("Too many polygon components.")
			for rings in polys:
				if not rings is Array or rings.is_empty() or rings.size()>9:return F.issue("Invalid exterior/hole rings.")
				for ring in rings:
					if not ring_ok(ring):return F.issue("Malformed, non-2D or unclosed ring.")
					points.append_array(ring)
		_:return F.issue("Unsupported geometry type for the atlas view.")
	if points.size()>MAX_VERTICES:return F.issue("Too many atlas coordinates.")
	return {"ok":true,"points":points}

static func diagnostic(issues:Array,level:String,code:String,ids:Array,detail:String):
	issues.append({"level":level,"code":code,"ids":ids,"detail":detail})

static func frame_ok(f:Variant)->bool:
	if not f is Dictionary or f.size()!=6 or not T.opaque(f.get("id")) or not T.opaque(f.get("source_ref")) or not f.has("bounds") or not f.has("unit") or not f.has("axes"):return false
	match f.get("kind"):
		"LOCAL_PROJECTED_XZ":return f.unit=="m" and f.axes=="xz" and box_ok(f.bounds)
		"WGS84_LONLAT":return f.unit=="degree" and f.axes=="lonlat" and (f.bounds==null or box_ok(f.bounds))
		"UNKNOWN":return f.unit==null and f.axes==null and (f.bounds==null or box_ok(f.bounds))
	return false

static func read_source(path:String)->Dictionary:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or not M.source_length_allowed(f.get_length()):return F.issue("Atlas source must exist and be 1-2097152 bytes.")
	var raw:=f.get_buffer(f.get_length())
	var parsed:=JSON.new()
	if parsed.parse(raw.get_string_from_utf8())!=OK:return F.issue("Invalid atlas JSON source.")
	return {"ok":true,"data":parsed.data,"sha256":M.digest(raw),"raw_bytes":raw}

static func read_report(path:String)->Dictionary:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or not M.v3_report_length_allowed(f.get_length()):return F.issue("Atlas report must exist and be 1-8388608 bytes.")
	var raw:=f.get_buffer(f.get_length())
	var parser:=JSON.new()
	if parser.parse(raw.get_string_from_utf8())!=OK:return F.issue("Invalid atlas report JSON.")
	return {"ok":true,"value":parser.data,"raw_bytes":raw}

static func feature_kind(g:Dictionary)->String:
	var p:Variant=g.get("properties")
	if p is Dictionary and p.get("kind") is String:return p.kind
	return "UNMAPPED"

static func feature_label(g:Dictionary)->String:
	var p:Variant=g.get("properties")
	if p is Dictionary and T.opaque(p.get("label")):return p.label
	var candidate:String=str(g.get("id","source feature"))
	return candidate if T.opaque(candidate) else "source feature"

static func appropriate(kind:String,geometry_type:String)->bool:
	return (kind=="region" and geometry_type in ["Polygon","MultiPolygon"]) or (kind=="settlement" and geometry_type=="Point") or (kind=="resource" and geometry_type=="Point") or (kind=="route" and geometry_type=="LineString")

static func declared_length_m(line:Array)->float:
	var total:=0.0
	for i in range(1,line.size()):
		var dx:float=float(line[i][0])-float(line[i-1][0])
		var dz:float=float(line[i][1])-float(line[i-1][1])
		total+=sqrt(dx*dx+dz*dz)
	return total

static func read_frame_and_features(d:Variant)->Dictionary:
	if not d is Dictionary:return F.issue("Expected an atlas bridge or GeoJSON FeatureCollection.")
	var bare:bool=d.get("type")=="FeatureCollection"
	var collection:Variant=d if bare else d.get("feature_collection")
	if not collection is Dictionary or collection.get("type")!="FeatureCollection" or not collection.get("features") is Array or collection.features.size()>MAX_FEATURES:return F.issue("Expected bounded FeatureCollection with at most 256 features.")
	var frame:Dictionary={}
	if bare:
		var unknown:bool=d.has("crs") and d.crs!=null
		frame={"kind":"UNKNOWN" if unknown else "WGS84_LONLAT","id":"UNDECLARED_CRS" if unknown else "OGC:CRS84","unit":null if unknown else "degree","axes":null if unknown else "lonlat","bounds":null,"source_ref":"GeoJSON inventory only; no projection performed"}
	else:
		if d.size()!=8 or d.get("schema")!="wf.atlas_bridge.v1" or not T.opaque(d.get("id")) or not T.opaque(d.get("profile_id")) or not frame_ok(d.get("frame")) or not d.get("site_bindings") is Array or not d.get("route_bindings") is Array or not d.has("project"):return F.issue("Invalid wf.atlas_bridge.v1: explicit frame, feature collection, bindings and optional project required.")
		if d.site_bindings.size()>256 or d.route_bindings.size()>512:return F.issue("Too many atlas bindings.")
		frame=d.frame
	var local:bool=frame.kind=="LOCAL_PROJECTED_XZ"
	var issues:Array=[]
	var features:Dictionary={}
	var inventory:Array=[]
	var all_points:Array=[]
	var draw_indices:Array=[]
	for i in collection.features.size():
		var row:Variant=collection.features[i]
		if not row is Dictionary or row.get("type")!="Feature" or not row.has("geometry"):return F.issue("Atlas requires Feature objects with explicit geometry.")
		var geometry:Variant=row.geometry
		var sid:Variant=row.get("id")
		var kind:String=feature_kind(row)
		var g:=geometry_points(geometry)
		var gtype:String=str(geometry.get("type","unknown")) if geometry is Dictionary else "null"
		var recognized:bool=appropriate(kind,gtype)
		if local:
			if not T.opaque(sid) or features.has(sid):return F.issue("Local atlas feature IDs must be unique exact nonblank strings.")
			if not g.ok:return F.issue("Feature "+str(sid)+": "+str(g.error))
			for v in g.points:
				if not inside(v,frame.bounds):return F.issue("Feature outside declared local metre frame: "+str(sid))
			features[sid]=row
			if not recognized:diagnostic(issues,"HOLD","FEATURE_KIND_UNMAPPED",[sid],"Feature geometry retained, but its explicit planning kind is not mapped.")
		elif not g.ok:
			diagnostic(issues,"HOLD","SOURCE_GEOMETRY_INVENTORY_ONLY",[str(i)],"Source geometry retained exactly; bounded 2D atlas preview unavailable for this feature.")
		if g.ok:
			if all_points.size()+g.points.size()>MAX_VERTICES:return F.issue("Atlas aggregate coordinate cap exceeded (8192).")
			all_points.append_array(g.points)
			draw_indices.append(i)
		inventory.append({"feature_index":i,"source_id":sid,"kind":kind,"geometry_type":gtype,"points":g.points.size() if g.ok else null,"planning_kind_recognized":recognized if local else false,"preview_supported":g.ok})
	var display_bounds:Array=[]
	if local:display_bounds=frame.bounds
	elif not all_points.is_empty():
		var x0:float=all_points[0][0];var x1:float=x0;var z0:float=all_points[0][1];var z1:float=z0
		for v in all_points:
			x0=minf(x0,float(v[0]));x1=maxf(x1,float(v[0]));z0=minf(z0,float(v[1]));z1=maxf(z1,float(v[1]))
		# Display bounds only, never used as metric distances or conversion.
		display_bounds=[x0,z0,x1 if x1>x0 else x0+1.0,z1 if z1>z0 else z0+1.0]
	return {"ok":true,"bare":bare,"local":local,"frame":frame,"source_features":collection.features,
		"features":features,"inventory":inventory,"issues":issues,"draw_indices":draw_indices,"display_bounds":display_bounds}

static func checked_site_binding(v:Variant)->bool:
	return v is Dictionary and v.size()==5 and T.opaque(v.get("feature_id")) and R.ascii_id(v.get("site_id")) and T.opaque(v.get("source_ref")) and point(v.get("origin_xz")) and num(v.get("cell_m")) and S.valid_scale(float(v.cell_m))

static func checked_route_binding(v:Variant)->bool:
	if not v is Dictionary or v.size()!=9 or not T.opaque(v.get("feature_id")) or not R.ascii_id(v.get("route_id")) or not T.opaque(v.get("from_feature_id")) or not T.opaque(v.get("to_feature_id")) or v.from_feature_id==v.to_feature_id or not (v.get("binding") in ["DECLARED_SOURCE","GEOMETRIC_CANDIDATE"]) or not (v.get("source_state") in ["DECLARED_DESIGN","DISABLED"]) or not T.opaque(v.get("source_ref")):return false
	var c:Variant=v.get("capacity")
	var t:Variant=v.get("travel_cost")
	return c is Dictionary and c.size()==4 and F.valid_int(c.get("value"),0,1000000) and c.get("unit")=="g" and T.opaque(c.get("period")) and T.opaque(c.get("source_ref")) and t is Dictionary and t.size()==3 and F.valid_int(t.get("value"),1,100000) and t.get("unit")=="PROJECT_LENGTH_UNITS" and T.opaque(t.get("source_ref"))

static func bridge(d:Dictionary,ck:Dictionary,issues:Array)->Dictionary:
	var report:Dictionary={"project_status":"HOLD_NO_PROJECT","site_bindings":[],"route_bindings":[],"project_report":null,"site_exports":[]}
	var spec:Variant=d.project
	if spec==null:
		diagnostic(issues,"HOLD","PROJECT_NOT_PROVIDED",[],"No explicit regional project supplied.")
		return {"ok":true,"value":report}
	# Explicit mass-region v2 or opt-in scalable v3; the author supplies
	# the graph, grams and named period. No inferred transport.
	if not spec is Dictionary or not spec.get("region") is Dictionary or not (spec.region.get("schema") in ["wf.region.v2","wf.region.v3"]):
		report.project_status="HOLD_UNSUPPORTED_PROJECT"
		diagnostic(issues,"HOLD","PROJECT_PROFILE_UNSUPPORTED",[],"Atlas bridge requires an explicit mass-region v2 or v3 project.")
		return {"ok":true,"value":report}
	var validation:=P.checked(spec)
	if not validation.ok:
		report.project_status="HOLD_PROJECT_SPEC"
		diagnostic(issues,"HOLD","PROJECT_SPEC_UNSUPPORTED",[],str(validation.error))
		return {"ok":true,"value":report}
	var sites:Dictionary={}
	var edges:Dictionary={}
	for row in spec.region.settlements:sites[row.id]=row
	for row in spec.region.routes:edges[row.id]=row
	var mapped_features:Dictionary={}
	var mapped_sites:Dictionary={}
	var route_features:Dictionary={}
	var mapped_routes:Dictionary={}
	var failed:=false
	for row in d.site_bindings:
		if not checked_site_binding(row) or mapped_features.has(row.feature_id) or mapped_sites.has(row.site_id):return F.issue("Invalid or duplicate explicit atlas site binding.")
		var entry:Dictionary=row.duplicate(true)
		var status:="BOUND_DESIGN"
		if not ck.features.has(row.feature_id) or feature_kind(ck.features[row.feature_id])!="settlement" or ck.features[row.feature_id].geometry.type!="Point" or not sites.has(row.site_id):
			status="HOLD_TARGET_UNKNOWN"
			diagnostic(issues,"HOLD","SITE_BINDING_TARGET_UNKNOWN",[row.feature_id,row.site_id],"Binding target must identify an original settlement point and supplied project site.")
		elif not same(row.origin_xz,ck.features[row.feature_id].geometry.coordinates):
			status="HOLD_ORIGIN_MISMATCH"
			diagnostic(issues,"HOLD","SITE_ORIGIN_MISMATCH",[row.feature_id,row.site_id],"Explicit local origin differs from the original settlement point; no snap.")
		entry["status"]=status
		mapped_features[row.feature_id]=entry;mapped_sites[row.site_id]=entry
		report.site_bindings.append(entry)
		if status!="BOUND_DESIGN":failed=true
	for id in sites:
		if not mapped_sites.has(id):
			failed=true;diagnostic(issues,"HOLD","SITE_BINDING_MISSING",[id],"Project settlement has no explicit atlas binding.")
	for row in d.route_bindings:
		if not checked_route_binding(row) or route_features.has(row.feature_id) or mapped_routes.has(row.route_id):return F.issue("Invalid or duplicate explicit atlas route binding.")
		var entry:Dictionary=row.duplicate(true)
		var status:="BOUND_DESIGN"
		if not ck.features.has(row.feature_id) or feature_kind(ck.features[row.feature_id])!="route" or ck.features[row.feature_id].geometry.type!="LineString" or not edges.has(row.route_id) or not mapped_features.has(row.from_feature_id) or not mapped_features.has(row.to_feature_id) or mapped_features[row.from_feature_id].status!="BOUND_DESIGN" or mapped_features[row.to_feature_id].status!="BOUND_DESIGN":
			status="HOLD_TARGET_UNKNOWN"
			diagnostic(issues,"HOLD","ROUTE_BINDING_TARGET_UNKNOWN",[row.feature_id,row.route_id],"Route and both original site bindings must exist explicitly.")
		else:
			var line:Array=ck.features[row.feature_id].geometry.coordinates
			var edge:Dictionary=edges[row.route_id]
			var props:Variant=ck.features[row.feature_id].get("properties")
			var stated:Variant=props.get("source_state") if props is Dictionary else null
			entry["geometric_length_m"]=declared_length_m(line)
			if float(entry.geometric_length_m)<=0.0 or not same(line[0],ck.features[row.from_feature_id].geometry.coordinates) or not same(line[-1],ck.features[row.to_feature_id].geometry.coordinates) or edge.a!=mapped_features[row.from_feature_id].site_id or edge.b!=mapped_features[row.to_feature_id].site_id:
				status="HOLD_ENDPOINT_MISMATCH"
				diagnostic(issues,"HOLD","ROUTE_ENDPOINT_MISMATCH",[row.feature_id,row.route_id],"Original line endpoints and explicit project endpoint order must agree; no nearest-neighbor link.")
			elif stated!=null and ((stated=="GEOMETRIC_CANDIDATE" and row.binding!="GEOMETRIC_CANDIDATE") or (stated in ["DECLARED_DESIGN","DISABLED"] and stated!=row.source_state) or not (stated in ["GEOMETRIC_CANDIDATE","DECLARED_DESIGN","DISABLED"])):
				status="HOLD_SOURCE_STATE_MISMATCH"
				diagnostic(issues,"HOLD","ROUTE_SOURCE_STATE_MISMATCH",[row.feature_id,row.route_id],"Binding cannot override the source feature's stated disabled/candidate/unknown state.")
			elif row.binding!="DECLARED_SOURCE":
				status="HOLD_CANDIDATE_ONLY"
				diagnostic(issues,"HOLD","ROUTE_CANDIDATE_ONLY",[row.feature_id,row.route_id],"Candidate cannot activate project economic edge.")
			elif edge.enabled!=(row.source_state=="DECLARED_DESIGN"):
				status="HOLD_STATE_MISMATCH"
				diagnostic(issues,"HOLD","ROUTE_STATE_MISMATCH",[row.feature_id,row.route_id],"Source disabled/design state differs from explicit project edge state.")
			elif row.capacity.value!=edge.capacity or row.capacity.period!=spec.region.period or row.travel_cost.value!=edge.length:
				status="HOLD_CAPACITY_OR_COST_MISMATCH"
				diagnostic(issues,"HOLD","ROUTE_CAPACITY_COST_MISMATCH",[row.feature_id,row.route_id],"Author-supplied capacity, period or travel cost differs from project edge. Geometry is not an implicit cost or capacity.")
			elif not edge.enabled:status="BOUND_DISABLED"
		entry["status"]=status
		route_features[row.feature_id]=entry;mapped_routes[row.route_id]=entry
		report.route_bindings.append(entry)
		if not (status in ["BOUND_DESIGN","BOUND_DISABLED"]):failed=true
	for id in edges:
		if not mapped_routes.has(id):
			failed=true;diagnostic(issues,"HOLD","ROUTE_BINDING_MISSING",[id],"Project edge has no explicit atlas source route binding.")
	for id in ck.features:
		var kind:=feature_kind(ck.features[id])
		if kind=="settlement" and not mapped_features.has(id):diagnostic(issues,"HOLD","ATLAS_SITE_UNBOUND",[id],"Atlas settlement retained outside this bounded project; no local capacity or buildings inferred.")
		if kind=="route" and not route_features.has(id):diagnostic(issues,"HOLD","ATLAS_ROUTE_UNBOUND",[id],"Atlas route retained outside the declared project graph; no automatic edge.")
	if failed:
		report.project_status="HOLD_BINDINGS"
		return {"ok":true,"value":report}
	var solved:=P.solve(spec)
	if not solved.ok:
		report.project_status="HOLD_PROJECT_SOLVER"
		diagnostic(issues,"HOLD","PROJECT_SOLVER_BLOCKED",[],str(solved.error))
		return {"ok":true,"value":report}
	report.project_status="ANALYZED_DESIGN_ONLY"
	report.project_report=solved.value
	if not solved.value.regional_complete:diagnostic(issues,"HOLD","PROJECT_REGIONAL_UNMET",[],"Regional design demand remains unmet; actual modeled throughput is not planned capacity.")
	if not solved.value.all_local_plans_generated:diagnostic(issues,"HOLD","PROJECT_LAYOUT_BLOCKED",[],"One or more explicitly bound local layouts could not be generated.")
	for row in solved.value.sites:
		var b:Dictionary=mapped_sites[row.id]
		report.site_exports.append({"site_id":row.id,"feature_id":b.feature_id,"origin_xz":b.origin_xz,"cell_m":b.cell_m,
			"axis_order":"xz","local_scene":true,"layout_status":row.layout_status,"planned_building_total":row.planned_building_total})
	return {"ok":true,"value":report}

static func analyze_source(source:Dictionary)->Dictionary:
	var raw:Variant=source.get("raw_bytes")
	if not raw is PackedByteArray or not M.source_length_allowed(raw.size()) or M.digest(raw)!=source.sha256:return F.issue("Atlas original-byte evidence missing or invalid.")
	var verify:=JSON.new()
	if verify.parse(raw.get_string_from_utf8())!=OK or R.normalized(verify.data)!=R.normalized(source.data):return F.issue("Atlas parsed data disagrees with original bytes.")
	var ck:=read_frame_and_features(source.data)
	if not ck.ok:return ck
	var issues:Array=ck.issues
	var project:Dictionary={"project_status":"HOLD_CRS","site_bindings":[],"route_bindings":[],"project_report":null,"site_exports":[]}
	if not ck.local:
		diagnostic(issues,"HOLD","CRS_HOLD_FOR_METRIC",[],"Geographic/unknown coordinate source is an inventory and schematic only. No conversion to metres or project activation.")
	elif not ck.bare:
		var mapped:=bridge(source.data,ck,issues)
		if not mapped.ok:return mapped
		project=mapped.value
	var errors:=0;var holds:=0
	for item in issues:
		if item.level=="ERROR":errors+=1
		else:holds+=1
	var result:Dictionary={"schema":"wf.atlas_bridge.result.v1","algorithm":"explicit-atlas-bridge-1","id":"source_inventory" if ck.bare else source.data.id,
		"profile_id":null if ck.bare else source.data.profile_id,"frame":ck.frame,"status":"CONFLICT" if errors>0 else ("HOLD" if holds>0 else "PASS_DESIGN_ONLY"),
		"errors":errors,"holds":holds,"diagnostics":issues,"source_sha256":source.sha256,"source_document_bytes":raw.size(),
		"source_document_base64":Marshalls.raw_to_base64(raw),"source_fidelity":"ORIGINAL_SOURCE_BYTES_EMBEDDED_BASE64",
		"features_parsed":ck.source_features.duplicate(true),"feature_inventory":ck.inventory,"draw_indices":ck.draw_indices,"display_bounds":ck.display_bounds,
		"source_modified":false,"projection_performed":false,"physical_or_service_authority":false}
	for key in project:result[key]=project[key]
	return {"ok":true,"value":result}

static func audit_source(source:Dictionary,report:Variant,report_bytes:PackedByteArray=PackedByteArray())->Dictionary:
	var rebuilt:=analyze_source(source)
	if not rebuilt.ok:return rebuilt
	if not report is Dictionary or not report.get("source_document_base64") is String:return F.issue("Atlas requires exact original byte evidence.")
	var encoded:String=report.source_document_base64
	if encoded.length()>M.MAX_SOURCE_BASE64_CHARS or encoded!=rebuilt.value.source_document_base64:return F.issue("Atlas original-byte evidence differs.")
	var decoded:=Marshalls.base64_to_raw(encoded)
	if decoded!=source.raw_bytes or M.digest(decoded)!=source.sha256:return F.issue("Atlas byte evidence failed exact hash/decoding.")
	# File bytes must decode to exactly the supplied report. Some engine JSON
	# decoders round a freshly serialized derived floating-point distance by
	# one representable value. Never use a tolerance: where parsed semantic
	# comparison fails, only the exact canonical file bytes can prove replay.
	if not report_bytes.is_empty():
		if not M.v3_report_length_allowed(report_bytes.size()):return F.issue("Atlas report bytes exceed the bounded format.")
		var raw_report:=JSON.new()
		if raw_report.parse(report_bytes.get_string_from_utf8())!=OK or raw_report.data!=report:return F.issue("Atlas report value does not correspond to supplied file bytes.")
	var canonical_file_replay:=false
	if R.normalized(rebuilt.value)!=R.normalized(report):
		if report_bytes.is_empty() or report_bytes!=report_text(rebuilt.value).to_utf8_buffer():return F.issue("Atlas report differs from exact source or recomputed bindings/project.")
		canonical_file_replay=true
	if rebuilt.value.project_report!=null:
		var verified:=P.audit(source.data.project,report.project_report)
		if not verified.ok:return verified
	var result:Dictionary={"ok":true,"status":rebuilt.value.status,"project_status":rebuilt.value.project_status,"source_sha256":source.sha256}
	if canonical_file_replay:result["canonical_file_replay"]=true
	return result

static func report_text(report:Dictionary)->String:
	return JSON.stringify(report,"\t",true,true)+"\n"

static func write_report(path:String,report:Dictionary)->Dictionary:
	var body:=report_text(report)
	if path.get_extension().to_lower()!="json" or not M.v3_report_length_allowed(body.to_utf8_buffer().size()):return F.issue("Atlas report requires JSON and <=8 MiB.")
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return F.issue("Cannot write local atlas report.")
	f.store_string(body);f.flush()
	return {"ok":true} if f.get_error()==OK else F.issue("Atlas report write failed.")

static func project_site(source:Dictionary,report:Variant,id:String,path:String,report_bytes:PackedByteArray=PackedByteArray())->Dictionary:
	if FileAccess.file_exists(path):return F.issue("Output exists. Choose a new file.")
	var valid:=audit_source(source,report,report_bytes)
	if not valid.ok:return valid
	if report.project_report==null:return F.issue("Atlas project is HOLD; no site export.")
	var exports:Array=report.site_exports
	if valid.get("canonical_file_replay",false):
		var fresh:=analyze_source(source)
		if not fresh.ok:return fresh
		# Retain P's independently audited original plan serialization. For
		# file-decoder disagreements only, use canonical authored transforms.
		exports=fresh.value.site_exports
	for row in exports:
		if row.site_id!=id:continue
		var extracted:=P.extract(report.project_report,id)
		if not extracted.ok:return extracted
		var saved:Dictionary
		match path.get_extension().to_lower():
			"json":saved=F.write_plan(path,extracted.value)
			"tscn":saved=S.write_scene(path,extracted.value,float(row.cell_m))
			_:return F.issue("Atlas selected site export requires JSON or TSCN.")
		if not saved.ok:return saved
		return {"ok":true,"site_id":id,"origin_xz":row.origin_xz,"axis_order":"xz","cell_m":row.cell_m,"local_scene":true}
	return F.issue("No explicitly bound project site.")

static func screen(p:Array,b:Array,scale:float)->Vector2:
	return Vector2(30.0+(float(p[0])-float(b[0]))*scale,90.0+(float(p[1])-float(b[1]))*scale)

static func points_text(points:Array,b:Array,scale:float)->String:
	var items:=PackedStringArray()
	for p in points:
		var q:=screen(p,b,scale)
		items.append("%.3f,%.3f"%[q.x,q.y])
	return " ".join(items)

static func label(pos:Vector2,text:String,color:String="#f2deb0",size:int=14,anchor_end:bool=false)->String:
	var anchor:String=' text-anchor="end"' if anchor_end else ""
	return '<text x="%.3f" y="%.3f" fill="%s" font-size="%d"%s>%s</text>'%[pos.x,pos.y,color,size,anchor,text.xml_escape()]

static func point_label(q:Vector2,title:String,right_edge:float)->String:
	# Keep the label on the light map near its unchanged source point.
	# A conservative width estimate avoids dark-on-dark overflow at the edge.
	var left:float=maxf(0.0,q.x-39.0)
	var right:float=maxf(0.0,right_edge-q.x-9.0)
	var estimate:float=float(title.length())*13.0
	var end:bool=estimate>right and left>right
	var available:float=left if end else right
	var max_chars:int=maxi(1,floori(available/13.0))
	var caption:String=title if title.length()<=max_chars else title.left(maxi(0,max_chars-1))+"…"
	return label(q+Vector2(-9 if end else 9,-8),caption,"#233e33",13,end)

static func svg_text(report:Dictionary)->String:
	var lines:=PackedStringArray(['<svg xmlns="http://www.w3.org/2000/svg" width="1120" height="680" viewBox="0 0 1120 680" font-family="sans-serif">',
		'<rect width="1120" height="680" fill="#202d29"/>',label(Vector2(30,34),"WORLD ATLAS | "+str(report.id), "#f2deb0",24),
		label(Vector2(30,59),str(report.frame.kind)+" | "+str(report.status)+" | "+str(report.project_status))])
	var b:Array=report.display_bounds
	var local:bool=report.frame.kind=="LOCAL_PROJECTED_XZ"
	if not b.is_empty():
		var scale:=minf(720.0/(float(b[2])-float(b[0])),530.0/(float(b[3])-float(b[1])))
		lines.append('<rect x="30" y="90" width="%.3f" height="%.3f" fill="#e7dfca"/>'%[(float(b[2])-float(b[0]))*scale,(float(b[3])-float(b[1]))*scale])
		var site_status:Dictionary={}
		var route_status:Dictionary={}
		for row in report.site_bindings:site_status[row.feature_id]=row.status
		for row in report.route_bindings:route_status[row.feature_id]=row.status
		for phase in ["regions","routes","points"]:
			for i in report.draw_indices:
				var f:Dictionary=report.features_parsed[int(i)]
				var g:Dictionary=f.geometry
				var id:Variant=f.get("id")
				var title:=feature_label(f)
				if phase=="regions" and g.type in ["Polygon","MultiPolygon"]:
					var polys:Array=[g.coordinates] if g.type=="Polygon" else g.coordinates
					for rings in polys:
						var commands:=PackedStringArray()
						for ring in rings:
							var parts:=PackedStringArray()
							for j in range(ring.size()-1):
								var q:=screen(ring[j],b,scale)
								parts.append("%s %.3f %.3f"%["M" if j==0 else "L",q.x,q.y])
							commands.append(" ".join(parts)+" Z")
						lines.append('<path d="%s" fill="#94b394" fill-rule="evenodd" stroke="#67866a"/>'%" ".join(commands))
					lines.append(label(screen(polys[0][0][0],b,scale)+Vector2(5,16),title,"#304c3b",13))
				elif phase=="routes" and g.type=="LineString":
					var status:String=str(route_status.get(id,"UNBOUND"))
					var color:String="#b08855" if status=="BOUND_DESIGN" else ("#778980" if status=="BOUND_DISABLED" else "#d49442")
					var dash:String="" if status=="BOUND_DESIGN" else ' stroke-dasharray="6 5"'
					lines.append('<polyline points="%s" fill="none" stroke="%s" stroke-width="3"%s/>'%[points_text(g.coordinates,b,scale),color,dash])
				elif phase=="points" and g.type=="Point":
					var q:=screen(g.coordinates,b,scale)
					var color:String="#37654f" if site_status.get(id)=="BOUND_DESIGN" else "#d49442"
					lines.append('<circle cx="%.3f" cy="%.3f" r="6" fill="%s" stroke="#263e34"/>'%[q.x,q.y,color])
					lines.append(point_label(q,title,30.0+(float(b[2])-float(b[0]))*scale))
	else:
		lines.append(label(Vector2(30,110),"No supported bounded 2D source geometry. Inventory retained."))
	lines.append(label(Vector2(775,105),"ATLAS SUMMARY","#f2deb0",18))
	lines.append(label(Vector2(775,138),"Features: %d | site bindings: %d"%[report.feature_inventory.size(),report.site_bindings.size()]))
	lines.append(label(Vector2(775,164),"Route bindings: %d"%report.route_bindings.size()))
	lines.append(label(Vector2(775,190),"Errors %d | HOLD %d"%[report.errors,report.holds]))
	if not local:lines.append(label(Vector2(775,218),"CRS HOLD: schematic source only.","#ffca83",13))
	else:lines.append(label(Vector2(775,218),"Local metres, no physical route proof.","#ffca83",13))
	for i in mini(8,report.diagnostics.size()):
		var row:Dictionary=report.diagnostics[i]
		lines.append(label(Vector2(775,252+24*i),row.level+" "+str(row.code),"#ffca83",12))
	lines.append(label(Vector2(30,646),"Green points = explicitly bound sites; dashed routes = unresolved/disabled; source geometry unchanged."))
	lines.append(label(Vector2(30,666),"SOURCE DATA PRIVATE WHEN EMBEDDED | design planning only, no automatic map conversion or operational rights.", "#f2deb0",12))
	lines.append("</svg>")
	return "\n".join(lines)+"\n"

static func write_svg(path:String,report:Dictionary)->Dictionary:
	if path.get_extension().to_lower()!="svg":return F.issue("Atlas preview requires SVG.")
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return F.issue("Cannot write local atlas preview.")
	f.store_string(svg_text(report));f.flush()
	return {"ok":true} if f.get_error()==OK else F.issue("Atlas SVG write failed.")
