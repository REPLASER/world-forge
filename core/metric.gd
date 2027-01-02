extends RefCounted
## Immutable design-site intake. Only explicit source geometry and roles.
const F=preload("res://core/forge.gd")
const R=preload("res://core/region.gd")
const T=preload("res://core/road_topology.gd")
const EPS:=0.005
const AREA_EPS:=0.000025
const MAX_COORD:=10000.0
const MAX_SOURCE_BYTES:=2097152
const MAX_V3_REPORT_BYTES:=8388608
const MAX_SOURCE_BASE64_CHARS:=2796204

static func identifier(v:Variant)->bool:
	if not v is String or v.is_empty() or v.length()>96:return false
	for i in v.length():
		var x:int=v.unicode_at(i)
		if not ((x>=48 and x<=57) or (x>=65 and x<=90) or (x>=97 and x<=122) or x in [45,46,47,58,62,95]):
			return false
	return true

static func number(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and absf(float(v))<=MAX_COORD

static func vec(v:Array)->Vector2:
	return Vector2(float(v[0]),float(v[1]))

static func point_ok(v:Variant,bounds:Array)->bool:
	if not v is Array or v.size()!=2 or not number(v[0]) or not number(v[1]):return false
	return float(v[0])>=float(bounds[0]) and float(v[0])<=float(bounds[2]) and float(v[1])>=float(bounds[1]) and float(v[1])<=float(bounds[3])

static func packed(points:Array)->PackedVector2Array:
	var out:=PackedVector2Array()
	for p in points:out.append(vec(p))
	return out

static func area(poly:PackedVector2Array)->float:
	var a:=0.0
	for i in poly.size():a+=poly[i].cross(poly[(i+1)%poly.size()])
	return absf(a)*0.5

static func length(path:PackedVector2Array)->float:
	var total:=0.0
	for i in range(1,path.size()):total+=path[i-1].distance_to(path[i])
	return total

static func near_line(p:Vector2,path:PackedVector2Array,closed:bool)->bool:
	var segments:int=path.size() if closed else path.size()-1
	for i in segments:
		var q:=Geometry2D.get_closest_point_to_segment(p,path[i],path[(i+1)%path.size()])
		if p.distance_to(q)<=EPS:return true
	return false

# A simple unclosed ring or open polyline, no degenerate or touching non-adjacent segments.
static func line_ok(points:Variant,bounds:Array,ring:bool)->bool:
	var minimum:int=3 if ring else 2
	if not points is Array or points.size()<minimum or points.size()>128:return false
	for p in points:
		if not point_ok(p,bounds):return false
	var poly:=packed(points)
	var count:int=poly.size() if ring else poly.size()-1
	for i in count:
		if poly[i].distance_to(poly[(i+1)%poly.size()])<=EPS:return false
		for j in range(i+2,count):
			if ring and i==0 and j==count-1:continue
			var closest:=Geometry2D.get_closest_points_between_segments(poly[i],poly[(i+1)%poly.size()],poly[j],poly[(j+1)%poly.size()])
			if closest.size()!=2 or closest[0].distance_to(closest[1])<=EPS:return false
	return not ring or (area(poly)>AREA_EPS and not Geometry2D.triangulate_polygon(poly).is_empty())

static func records(v:Variant,limit:int)->bool:
	return v is Array and v.size()<=limit

# Strict known source fields; absent source access is explicit null, never inferred.
static func checked(d:Variant)->Dictionary:
	if not d is Dictionary or not (d.get("schema") in ["wf.metric_site.v1","wf.metric_site.v2","wf.metric_site.v3","wf.metric_site.v4"]) or d.size()!=(12 if d.get("schema")=="wf.metric_site.v4" else 10) or d.get("coordinate_unit")!="m" or not identifier(d.get("id")):
		return F.issue("Expected metric site v1-v4, coordinate_unit=m and a site ID.")
	var v4:bool=d.schema=="wf.metric_site.v4"
	var v3:bool=d.schema=="wf.metric_site.v3" or v4
	var v2:bool=d.schema=="wf.metric_site.v2" or v3
	var bounds:Variant=d.get("bounds")
	if not bounds is Array or bounds.size()!=4:return F.issue("Metric bounds must be [min_x,min_z,max_x,max_z].")
	for v in bounds:
		if not number(v):return F.issue("Finite metric coordinates within +/-10000 m required.")
	if float(bounds[2])-float(bounds[0])<=EPS or float(bounds[3])-float(bounds[1])<=EPS:return F.issue("Metric bounds must have positive width and height.")
	if not records(d.get("nodes"),128) or not records(d.get("roads"),128) or not records(d.get("reserved"),64) or not records(d.get("buildings"),128) or not records(d.get("entry_nodes"),16) or not d.get("planned_roles") is Dictionary or d.planned_roles.size()>32:
		return F.issue("Invalid or excessive metric site records.")
	var nodes:={}
	var roads:={}
	var road_sources:={}
	var road_records:={}
	var seen_source_roads:={}
	var used_endpoints:={}
	var reserves:={}
	var buildings:={}
	var ids:={}
	for n in d.nodes:
		if not n is Dictionary or n.size()!=2 or not identifier(n.get("id")) or ids.has(n.id) or not point_ok(n.get("xz"),bounds):
			return F.issue("Invalid or duplicate metric road node.")
		nodes[n.id]=vec(n.xz)
		ids[n.id]=true
	var entries:={}
	for n in d.entry_nodes:
		if not n is String or not nodes.has(n) or entries.has(n):return F.issue("Entry node must be unique and declared.")
		entries[n]=true
	for row in d.roads:
		if not row is Dictionary or row.size()!=(9 if v4 else 5) or not identifier(row.get("id")) or ids.has(row.id) or not row.get("a") is String or not row.get("b") is String or row.a==row.b or not nodes.has(row.a) or not nodes.has(row.b) or not number(row.get("width_m")) or float(row.width_m)<0.2 or float(row.width_m)>20.0 or not line_ok(row.get("points_xz"),bounds,false):
			return F.issue("Invalid metric road: unique ID, distinct declared endpoints, simple centerline and 0.2-20 m width required.")
		if v4:
			if not T.opaque(row.get("source_id")) or seen_source_roads.has(row.source_id) or not T.opaque(row.get("source_ref")) or not row.has("elevation_layer") or (row.elevation_layer!=null and not T.opaque(row.elevation_layer)) or not (row.get("source_state") in ["DECLARED_DESIGN","DISABLED"]):
				return F.issue("Invalid/duplicate original road identity, layer or source state.")
			if used_endpoints.has(row.a) or used_endpoints.has(row.b):return F.issue("v4 road endpoints must have distinct local node IDs; declare junctions explicitly.")
			used_endpoints[row.a]=true;used_endpoints[row.b]=true
			seen_source_roads[row.source_id]=true
			road_sources[row.id]=row.source_id
			road_records[row.id]=row
		roads[row.id]=packed(row.points_xz)
		ids[row.id]=true
	if v4:
		for entry in d.entry_nodes:
			if not used_endpoints.has(entry):return F.issue("v4 entry must be a road endpoint node, not an inferred intersection.")
		var topology_check:=check_source_topology(d,road_records,bounds,ids)
		if not topology_check.ok:return topology_check
	var reserve_vertices:=0
	for row in d.reserved:
		if not row is Dictionary or row.size()!=2 or not identifier(row.get("id")) or ids.has(row.id):
			return F.issue("Invalid or duplicate metric reserve polygon.")
		if v3:
			var checked_reserve:=complex_reserve(row.get("geometry_xz"),bounds)
			if not checked_reserve.ok:return F.issue("Reserve "+str(row.id)+": "+str(checked_reserve.error))
			reserve_vertices+=int(checked_reserve.vertices)
			if reserve_vertices>1024:return F.issue("Complex reserve aggregate exceeds 1024 unique ring vertices.")
			reserves[row.id]=checked_reserve.parts
		else:
			if not line_ok(row.get("polygon_xz"),bounds,true):return F.issue("Invalid or duplicate metric reserve polygon.")
			reserves[row.id]=packed(row.polygon_xz)
		ids[row.id]=true
	for row in d.buildings:
		if not row is Dictionary or not identifier(row.get("id")) or ids.has(row.id) or not identifier(row.get("role")) or not line_ok(row.get("footprint_xz"),bounds,true):
			return F.issue("Invalid or duplicate metric building or footprint.")
		if v2:
			if not valid_entry_v2(row,roads,bounds,v4,road_sources):return F.issue("Invalid v4 threshold, source road identity/path provenance or physical evidence reference." if v4 else "Invalid v2 threshold, boundary door, approach provenance or physical evidence reference.")
		else:
			if row.size()!=5 or not row.has("door_xz") or not row.has("access"):return F.issue("Invalid or duplicate metric building or footprint.")
			if row.door_xz!=null and not point_ok(row.door_xz,bounds):return F.issue("Building door must be a metric point or null.")
			if row.access!=null:
				var a:Variant=row.access
				if not a is Dictionary or a.size()!=3 or not identifier(a.get("road")) or not roads.has(a.road) or not point_ok(a.get("anchor_xz"),bounds) or not line_ok(a.get("path_xz"),bounds,false):
					return F.issue("Access must name a declared road, metric anchor and path, or be null.")
		buildings[row.id]=packed(row.footprint_xz)
		ids[row.id]=true
	for role in d.planned_roles:
		if not identifier(role) or not F.valid_int(d.planned_roles[role],0,128):return F.issue("Planned role count must be 0-128.")
	return {"ok":true,"nodes":nodes,"roads":roads,"reserves":reserves,"buildings":buildings,"entries":entries,"v2":v2,"v3":v3,"v4":v4}

# Opt-in provenance schema. A reference is an opaque source identifier, not a
# URL/file lookup or permission. A supplied evidence hash is syntax checked only.
static func point_reference(point:Variant,source_ref:Variant,bounds:Array)->bool:
	return (point==null and source_ref==null) or (point_ok(point,bounds) and identifier(source_ref))

# Informational source paths may contain repeated points: they are retained
# but never made graph edges. Active named building approaches still use line_ok.
static func informational_path_ok(points:Variant,bounds:Array)->bool:
	if not points is Array or points.size()<2 or points.size()>128:return false
	for point in points:
		if not point_ok(point,bounds):return false
	return true

static func check_source_topology(d:Dictionary,roads:Dictionary,bounds:Array,ids:Dictionary)->Dictionary:
	if not records(d.get("junctions"),512) or not records(d.get("source_routes"),512):return F.issue("v4 requires bounded junctions and source_routes arrays.")
	var pairs:Dictionary={}
	for row in d.junctions:
		if not row is Dictionary or row.size()!=7 or not identifier(row.get("id")) or ids.has(row.id) or not row.get("road_a") is String or not row.get("road_b") is String or row.road_a==row.road_b or not roads.has(row.road_a) or not roads.has(row.road_b):
			return F.issue("Invalid v4 junction identity or road pair.")
		if not F.valid_int(row.get("vertex_a"),0,roads[row.road_a].points_xz.size()-1) or not F.valid_int(row.get("vertex_b"),0,roads[row.road_b].points_xz.size()-1) or not (row.get("binding") in ["DECLARED_SOURCE","GEOMETRIC_CANDIDATE"]) or not T.opaque(row.get("source_ref")):
			return F.issue("v4 junction requires original vertex indices, explicit binding and opaque source ref.")
		var key:String="%s|%d|%s|%d"%[row.road_a,row.vertex_a,row.road_b,row.vertex_b] if row.road_a<row.road_b else "%s|%d|%s|%d"%[row.road_b,row.vertex_b,row.road_a,row.vertex_a]
		if pairs.has(key):return F.issue("Duplicate v4 original vertex pair.")
		pairs[key]=true;ids[row.id]=true
	var source_ids:Dictionary={}
	for row in d.source_routes:
		if not row is Dictionary or row.size()!=8 or not identifier(row.get("id")) or ids.has(row.id) or not T.opaque(row.get("source_id")) or source_ids.has(row.source_id) or not T.opaque(row.get("source_ref")) or not T.opaque(row.get("source_kind")) or not (row.get("source_state") in ["SOURCE_DESIGN_PATH_NOT_RUNTIME","DISABLED"]) or not informational_path_ok(row.get("points_xz"),bounds):
			return F.issue("Invalid or duplicate v4 informational source path.")
		if not row.has("width_m") or not row.has("reported_length_m") or (row.width_m!=null and (not number(row.width_m) or float(row.width_m)<=0.0 or float(row.width_m)>20.0)) or (row.reported_length_m!=null and (not number(row.reported_length_m) or float(row.reported_length_m)<0.0)):
			return F.issue("v4 source path measurements must be optional explicit metric numbers.")
		source_ids[row.source_id]=true;ids[row.id]=true
	return {"ok":true}

static func valid_entry_v2(row:Dictionary,roads:Dictionary,bounds:Array,v4:bool=false,road_sources:Dictionary={})->bool:
	if row.size()!=9 or not row.has("threshold_xz") or not row.has("threshold_ref") or not row.has("boundary_door_xz") or not row.has("boundary_door_ref") or not row.has("access") or not row.has("physical_access_evidence"):
		return false
	if not point_reference(row.threshold_xz,row.threshold_ref,bounds) or not point_reference(row.boundary_door_xz,row.boundary_door_ref,bounds):return false
	if row.access!=null:
		var a:Variant=row.access
		if not a is Dictionary or a.size()!=(8 if v4 else 5) or not identifier(a.get("road")) or not roads.has(a.road) or not point_ok(a.get("anchor_xz"),bounds) or not (a.get("binding") in ["NAMED_SOURCE","GEOMETRIC_CANDIDATE"]):return false
		if v4:
			if not T.opaque(a.get("source_ref")) or not T.opaque(a.get("source_road_id")) or road_sources[a.road]!=a.source_road_id or not T.opaque(a.get("source_path_id")) or not (a.get("source_state") in ["SOURCE_DESIGN_PATH_NOT_RUNTIME","DISABLED"]):return false
			if a.source_state=="DISABLED":
				if not informational_path_ok(a.get("path_xz"),bounds):return false
			elif not line_ok(a.get("path_xz"),bounds,false):return false
		else:
			if not line_ok(a.get("path_xz"),bounds,false) or not identifier(a.get("source_ref")):return false
	if row.physical_access_evidence!=null:
		var e:Variant=row.physical_access_evidence
		if not e is Dictionary or e.size()!=4 or not identifier(e.get("id")) or e.get("kind")!="PHYSICAL_ACCESS_OBSERVATION" or not identifier(e.get("source_ref")) or not e.get("sha256") is String or e.sha256.length()!=64 or not e.sha256.is_valid_hex_number():
			return false
	return true

static func overlap(a:PackedVector2Array,b:PackedVector2Array)->bool:
	for part in Geometry2D.intersect_polygons(a,b):
		if area(part)>AREA_EPS:return true
	return false

# Positive-length intersection through the interior, not merely a point or an
# exterior boundary contact at a doorway.
static func crosses_interior(path:PackedVector2Array,poly:PackedVector2Array)->bool:
	for part in Geometry2D.intersect_polyline_with_polygon(path,poly):
		for i in range(1,part.size()):
			var mid:Vector2=(part[i-1]+part[i])*0.5
			if part[i-1].distance_to(part[i])>EPS and not near_line(mid,poly,true):return true
	return false

# v3 only: preserve closed source rings and independent components. Internal
# predicates work on temporary unclosed vectors. Conservative boundary contact
# (<= EPS) is a protected-reserve conflict; no polygon union/subtraction.
static func box(poly:PackedVector2Array)->Rect2:
	var b:=Rect2(poly[0],Vector2.ZERO)
	for v in poly:b=b.expand(v)
	return b

static func rings_touch(a:PackedVector2Array,b:PackedVector2Array,a_closed:bool,b_closed:bool)->bool:
	if not box(a).grow(EPS).intersects(box(b),true):return false
	var na:int=a.size() if a_closed else a.size()-1
	var nb:int=b.size() if b_closed else b.size()-1
	for i in na:
		for j in nb:
			var nearest:=Geometry2D.get_closest_points_between_segments(a[i],a[(i+1)%a.size()],b[j],b[(j+1)%b.size()])
			if nearest.size()!=2 or nearest[0].distance_to(nearest[1])<=EPS:return true
	return false

static func in_component(p:Vector2,rings:Array)->bool:
	if not Geometry2D.is_point_in_polygon(p,rings[0]):return false
	for i in range(1,rings.size()):
		if Geometry2D.is_point_in_polygon(p,rings[i]):return false
	return true

static func strict_ring(raw:Variant,bounds:Array)->PackedVector2Array:
	if not raw is Array or raw.size()<4 or raw.size()>129:return PackedVector2Array()
	if not point_ok(raw[0],bounds) or not point_ok(raw[-1],bounds):return PackedVector2Array()
	if float(raw[0][0])!=float(raw[-1][0]) or float(raw[0][1])!=float(raw[-1][1]):return PackedVector2Array()
	var open:Array=raw.slice(0,raw.size()-1)
	if not line_ok(open,bounds,true):return PackedVector2Array()
	var ring:=packed(open)
	# Adjacent backtracking/overlap is illegal even though adjacent ordinary
	# endpoint contacts are expected. Very narrow returns are unsupported.
	for i in ring.size():
		var u:Vector2=ring[(i-1+ring.size())%ring.size()]-ring[i]
		var v:Vector2=ring[(i+1)%ring.size()]-ring[i]
		if u.dot(v)>0.0 and absf(u.cross(v))<=EPS*maxf(u.length(),v.length()):return PackedVector2Array()
	return ring

static func components_conflict(a:Array,b:Array)->bool:
	for ar in a:
		for br in b:
			if rings_touch(ar,br,true,true):return true
	# Without edge contacts, an exterior vertex inside the other's solid
	# proves nested occupied area. Nesting entirely inside a hole is allowed.
	return in_component(a[0][0],b) or in_component(b[0][0],a)

static func complex_reserve(g:Variant,bounds:Array)->Dictionary:
	if not g is Dictionary or g.size()!=2 or not (g.get("type") in ["Polygon","MultiPolygon"]) or not g.get("coordinates") is Array:return F.issue("Expected closed Polygon or MultiPolygon geometry_xz.")
	var polys:Array=[g.coordinates] if g.type=="Polygon" else g.coordinates
	if polys.is_empty() or polys.size()>32:return F.issue("Expected 1-32 explicit reserve components.")
	var parts:Array=[]
	var vertices:=0
	for poly in polys:
		if not poly is Array or poly.is_empty() or poly.size()>9:return F.issue("Component requires exterior and 0-8 hole rings.")
		var rings:Array=[]
		for raw in poly:
			var ring:=strict_ring(raw,bounds)
			if ring.is_empty():return F.issue("Malformed, degenerate, touching or unclosed reserve ring.")
			vertices+=ring.size()
			if vertices>1024:return F.issue("Reserve exceeds 1024 unique ring vertices.")
			if not rings.is_empty():
				var outer:PackedVector2Array=rings[0]
				if rings_touch(ring,outer,true,true) or not Geometry2D.is_point_in_polygon(ring[0],outer):return F.issue("Hole must be strictly inside its exterior, separated by more than 5 mm.")
				for i in range(1,rings.size()):
					var other:PackedVector2Array=rings[i]
					if rings_touch(ring,other,true,true) or Geometry2D.is_point_in_polygon(ring[0],other) or Geometry2D.is_point_in_polygon(other[0],ring):return F.issue("Holes must be mutually disjoint and separated by more than 5 mm.")
			rings.append(ring)
		for other in parts:
			if components_conflict(rings,other):return F.issue("MultiPolygon components overlap or contact within 5 mm; no union is inferred.")
		parts.append(rings)
	return {"ok":true,"parts":parts,"vertices":vertices}

static func complex_conflict(shape:PackedVector2Array,parts:Array,is_polygon:bool)->bool:
	for rings in parts:
		if not box(shape).grow(EPS).intersects(box(rings[0]),true):continue
		for ring in rings:
			if rings_touch(shape,ring,is_polygon,true):return true
		# No crossings: any shape vertex in solid reserve is conflict.
		# A polygon may also wholly enclose occupied reserve, so test its
		# exterior point against the shape. A path cannot enclose an area.
		if in_component(shape[0],rings):return true
		if is_polygon and Geometry2D.is_point_in_polygon(rings[0][0],shape):return true
	return false

static func reserve_area_conflict(shape:PackedVector2Array,geometry:Variant,v3:bool)->bool:
	return complex_conflict(shape,geometry,true) if v3 else overlap(shape,geometry)

static func reserve_path_conflict(path:PackedVector2Array,geometry:Variant,v3:bool)->bool:
	return complex_conflict(path,geometry,false) if v3 else crosses_interior(path,geometry)

static func diagnostic(out:Array,level:String,code:String,ids:Array,detail:String):
	out.append({"level":level,"code":code,"ids":ids,"detail":detail})

static func digest(raw:PackedByteArray)->String:
	var hash:=HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256)!=OK or hash.update(raw)!=OK:return ""
	return hash.finish().hex_encode()

static func source_length_allowed(n:int)->bool:
	return n>0 and n<=MAX_SOURCE_BYTES

static func v3_report_length_allowed(n:int)->bool:
	return n>0 and n<=MAX_V3_REPORT_BYTES

static func read_source(path:String)->Dictionary:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or not source_length_allowed(f.get_length()):return F.issue("Metric JSON source must exist and be 1-2097152 bytes.")
	var raw:=f.get_buffer(f.get_length())
	var source_sha:=digest(raw)
	var parser:=JSON.new()
	if not source_sha.is_valid_hex_number() or parser.parse(raw.get_string_from_utf8())!=OK:return F.issue("Invalid metric JSON source.")
	var source:Dictionary={"ok":true,"data":parser.data,"sha256":source_sha}
	if parser.data is Dictionary and parser.data.get("schema") in ["wf.metric_site.v3","wf.metric_site.v4"]:source["raw_bytes"]=raw
	return source

# v3 only: source evidence is original bytes, not the JSON-decoded coordinates.
# Report read has a separate bounded cap because base64 contains a whole source
# document. Old metric v1/v2 report reading and all other readers are unchanged.
static func read_metric_report(path:String,source:Dictionary)->Dictionary:
	if not source.data is Dictionary or not (source.data.get("schema") in ["wf.metric_site.v3","wf.metric_site.v4"]):return F.read_json(path)
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or not v3_report_length_allowed(f.get_length()):return F.issue("Metric v4 report must exist and be 1-8388608 bytes." if source.data.schema=="wf.metric_site.v4" else "Metric v3 report must exist and be 1-8388608 bytes.")
	var raw:=f.get_buffer(f.get_length())
	var parser:=JSON.new()
	if parser.parse(raw.get_string_from_utf8())!=OK:return F.issue("Invalid metric v4 report JSON." if source.data.schema=="wf.metric_site.v4" else "Invalid metric v3 report JSON.")
	return {"ok":true,"value":parser.data,"raw_bytes":raw}

static func analyze_source(source:Dictionary)->Dictionary:
	if not source.data is Dictionary or not (source.data.get("schema") in ["wf.metric_site.v3","wf.metric_site.v4"]):
		return analyze(source.data,source.sha256)
	var original:Variant=source.get("raw_bytes")
	if not original is PackedByteArray or not source_length_allowed(original.size()) or digest(original)!=source.sha256:
		return F.issue("Metric v4 exact original source bytes with matching SHA-256 required." if source.data.schema=="wf.metric_site.v4" else "Metric v3 exact original source bytes with matching SHA-256 required.")
	var parser:=JSON.new()
	if parser.parse(original.get_string_from_utf8())!=OK or R.normalized(parser.data)!=R.normalized(source.data):
		return F.issue("Metric v4 byte evidence and parsed source disagree." if source.data.schema=="wf.metric_site.v4" else "Metric v3 byte evidence and parsed source disagree.")
	var result:=analyze(source.data,source.sha256)
	if not result.ok:return result
	result.value["source_fidelity"]="ORIGINAL_SOURCE_BYTES_EMBEDDED_BASE64"
	result.value["source_document_bytes"]=original.size()
	result.value["source_document_base64"]=Marshalls.raw_to_base64(original)
	return result

static func audit_source(source:Dictionary,report:Variant,report_bytes:PackedByteArray=PackedByteArray())->Dictionary:
	if not source.data is Dictionary or not (source.data.get("schema") in ["wf.metric_site.v3","wf.metric_site.v4"]):
		return audit(source.data,source.sha256,report)
	var rebuilt:=analyze_source(source)
	if not rebuilt.ok:return rebuilt
	if not report is Dictionary or not report.get("source_document_base64") is String:
		return F.issue("Metric v4 requires exact original-byte evidence." if source.data.schema=="wf.metric_site.v4" else "Metric v3 requires exact original-byte evidence.")
	var encoded:String=report.source_document_base64
	# Fail closed *before* decode: canonical expected base64 is recomputed
	# from approved original bytes; untrusted oversized/invalid input is not decoded.
	if encoded.length()>MAX_SOURCE_BASE64_CHARS or encoded!=rebuilt.value.source_document_base64:
		return F.issue("Metric v4 original-byte evidence differs from source." if source.data.schema=="wf.metric_site.v4" else "Metric v3 original-byte evidence differs from source.")
	var restored:=Marshalls.base64_to_raw(encoded)
	if restored!=source.raw_bytes or digest(restored)!=source.sha256:
		return F.issue("Metric v4 original-byte evidence fails exact decoding or hash." if source.data.schema=="wf.metric_site.v4" else "Metric v3 original-byte evidence fails exact decoding or hash.")
	# Preserve exact in-memory comparison. File replay also proves the
	# supplied parsed value belongs to its original report bytes. If the exact
	# writer -> engine decoder roundtrip for this report is not idempotent,
	# require the entire regenerated canonical file: no epsilon, no author
	# coordinate rounding and no alternate byte representation in that case.
	var expected:Variant=R.normalized(rebuilt.value)
	var supplied:Variant=R.normalized(report)
	var canonical_file_replay:=false
	if not report_bytes.is_empty():
		if not v3_report_length_allowed(report_bytes.size()):return F.issue("Metric report bytes exceed the bounded format.")
		var decoded_report:=JSON.new()
		if decoded_report.parse(report_bytes.get_string_from_utf8())!=OK or decoded_report.data!=report:return F.issue("Metric report value does not correspond to supplied file bytes.")
		var canonical_text:=report_text(rebuilt.value)
		var canonical:=JSON.new()
		if canonical.parse(canonical_text)!=OK:return F.issue("Metric canonical report could not be decoded.")
		if R.normalized(canonical.data)!=expected:
			if report_bytes!=canonical_text.to_utf8_buffer():return F.issue("Metric report differs from exact source hash or recomputed geometry/roles.")
			canonical_file_replay=true
		elif supplied!=expected:return F.issue("Metric report differs from exact source hash or recomputed geometry/roles.")
	elif supplied!=expected:return F.issue("Metric report differs from exact source hash or recomputed geometry/roles.")
	var verified:Dictionary={"ok":true,"status":rebuilt.value.status,"errors":rebuilt.value.errors,"holds":rebuilt.value.holds,"source_sha256":source.sha256}
	if canonical_file_replay:verified["canonical_file_replay"]=true
	return verified

static func analyze(d:Variant,source_sha:String)->Dictionary:
	var ck:=checked(d)
	if not ck.ok:return ck
	if source_sha.length()!=64 or not source_sha.is_valid_hex_number():return F.issue("Source SHA-256 required.")
	var issues:Array=[]
	var blocked_buildings:={}
	var blocked_roads:={}
	# Exact geometry retains original JSON coordinate values; temporary Vector2 calculations never rewrite source.
	for i in d.buildings.size():
		var a:Dictionary=d.buildings[i]
		for j in range(i+1,d.buildings.size()):
			var b:Dictionary=d.buildings[j]
			if overlap(ck.buildings[a.id],ck.buildings[b.id]):
				diagnostic(issues,"ERROR","BUILDING_OVERLAP",[a.id,b.id],"Footprints have positive interior overlap.")
				blocked_buildings[a.id]=true;blocked_buildings[b.id]=true
		for reserve in d.reserved:
			if reserve_area_conflict(ck.buildings[a.id],ck.reserves[reserve.id],ck.v3):
				diagnostic(issues,"ERROR","BUILDING_RESERVED",[a.id,reserve.id],"Footprint intersects protected reserve or contacts its boundary within 5 mm." if ck.v3 else "Footprint intersects protected reserve.")
				blocked_buildings[a.id]=true
	for row in d.roads:
		if ck.v4 and row.source_state=="DISABLED":continue
		var path:PackedVector2Array=ck.roads[row.id]
		if path[0].distance_to(ck.nodes[row.a])>EPS or path[path.size()-1].distance_to(ck.nodes[row.b])>EPS:
			diagnostic(issues,"ERROR","ROAD_ENDPOINT_MISMATCH",[row.id,row.a,row.b],"Road centerline endpoints differ from declared graph nodes.")
			blocked_roads[row.id]=true
		var corridors:=Geometry2D.offset_polyline(path,float(row.width_m)*0.5,Geometry2D.JOIN_SQUARE,Geometry2D.END_BUTT)
		if corridors.is_empty():
			diagnostic(issues,"ERROR","ROAD_ENVELOPE_INVALID",[row.id],"Road corridor could not be evaluated.")
			blocked_roads[row.id]=true
		for building in d.buildings:
			for part in corridors:
				if overlap(part,ck.buildings[building.id]):
					diagnostic(issues,"ERROR","ROAD_BUILDING_OVERLAP",[row.id,building.id],"Declared road width intersects footprint.")
					blocked_roads[row.id]=true;blocked_buildings[building.id]=true
					break
		for reserve in d.reserved:
			for part in corridors:
				if reserve_area_conflict(part,ck.reserves[reserve.id],ck.v3):
					diagnostic(issues,"ERROR","ROAD_RESERVED",[row.id,reserve.id],"Declared road width intersects protected reserve or contacts its boundary within 5 mm." if ck.v3 else "Declared road width intersects protected reserve.")
					blocked_roads[row.id]=true
					break
	if ck.v4:
		var topology:=T.evaluate(d,ck,issues,blocked_roads)
		return analyze_entry_v2(d,source_sha,ck,issues,blocked_buildings,topology.roads,topology.road_connected,topology)
	# Only graph edges with valid declared geometry contribute to design reachability.
	var reachable:Dictionary=ck.entries.duplicate(true)
	if reachable.is_empty():diagnostic(issues,"HOLD","ENTRY_UNKNOWN",[],"No source entry nodes declared; reachability is unknown.")
	for _step in ck.nodes.size():
		var changed:=false
		for row in d.roads:
			if blocked_roads.has(row.id):continue
			if reachable.has(row.a) and not reachable.has(row.b):reachable[row.b]=true;changed=true
			if reachable.has(row.b) and not reachable.has(row.a):reachable[row.a]=true;changed=true
		if not changed:break
	var roads_out:Array=[]
	var road_connected:={}
	for row in d.roads:
		var status:String="ERROR" if blocked_roads.has(row.id) else ("HOLD" if ck.entries.is_empty() else ("CONNECTED" if reachable.has(row.a) and reachable.has(row.b) else "DISCONNECTED"))
		if status=="DISCONNECTED":diagnostic(issues,"ERROR","ROAD_DISCONNECTED",[row.id],"Road has no source graph path to an entry.")
		road_connected[row.id]=status
		roads_out.append({"id":row.id,"a":row.a,"b":row.b,"length_m":snappedf(length(ck.roads[row.id]),0.000001),"width_m":row.width_m,"status":status})
	if ck.v2:
		return analyze_entry_v2(d,source_sha,ck,issues,blocked_buildings,roads_out,road_connected)
	var buildings_out:Array=[]
	var roles:={}
	for role in d.planned_roles:
		roles[role]={"planned":int(d.planned_roles[role]),"existing":0,"connected":0}
	for row in d.buildings:
		var id:String=row.id
		var status:String="ERROR" if blocked_buildings.has(id) else "CONNECTED"
		var measured:Variant=null
		var road:Variant=null
		if row.door_xz==null:
			diagnostic(issues,"HOLD","DOOR_UNKNOWN",[id],"No source door coordinate.")
			if status!="ERROR":status="HOLD"
		elif not near_line(vec(row.door_xz),ck.buildings[id],true):
			diagnostic(issues,"ERROR","DOOR_OFF_FOOTPRINT",[id],"Door is not on its footprint boundary.")
			status="ERROR"
		if row.access==null:
			diagnostic(issues,"HOLD","ACCESS_UNKNOWN",[id],"No source approach path.")
			if status!="ERROR":status="HOLD"
		else:
			var a:Dictionary=row.access
			road=a.road
			var path:=packed(a.path_xz)
			measured=snappedf(length(path),0.000001)
			if row.door_xz==null or path[0].distance_to(vec(row.door_xz))>EPS:
				diagnostic(issues,"ERROR","ACCESS_START_MISMATCH",[id],"Approach starts away from its source door.")
				status="ERROR"
			if path[path.size()-1].distance_to(vec(a.anchor_xz))>EPS:
				diagnostic(issues,"ERROR","ACCESS_END_MISMATCH",[id,a.road],"Approach ends away from its declared road anchor.")
				status="ERROR"
			if not near_line(vec(a.anchor_xz),ck.roads[a.road],false):
				diagnostic(issues,"ERROR","ANCHOR_OFF_ROAD",[id,a.road],"Anchor is not on the named road centerline.")
				status="ERROR"
			for other in d.buildings:
				if crosses_interior(path,ck.buildings[other.id]):
					diagnostic(issues,"ERROR","ACCESS_CROSSES_FOOTPRINT",[id,other.id],"Approach crosses footprint interior.")
					status="ERROR"
			for reserve in d.reserved:
				if crosses_interior(path,ck.reserves[reserve.id]):
					diagnostic(issues,"ERROR","ACCESS_CROSSES_RESERVE",[id,reserve.id],"Approach crosses protected reserve interior.")
					status="ERROR"
			if road_connected[a.road]!="CONNECTED":
				var level:String="HOLD" if road_connected[a.road]=="HOLD" else "ERROR"
				diagnostic(issues,level,"ACCESS_ROAD_UNAVAILABLE",[id,a.road],"Named road is not entry-connected with valid declared geometry.")
				if status!="ERROR":status=level
		if not roles.has(row.role):roles[row.role]={"planned":null,"existing":0,"connected":0}
		roles[row.role].existing=int(roles[row.role].existing)+1
		if status=="CONNECTED":roles[row.role].connected=int(roles[row.role].connected)+1
		buildings_out.append({"id":id,"role":row.role,"door_xz":row.door_xz,"road":road,"approach_length_m":measured,"status":status})
	var role_rows:Array=[]
	var names:Array=roles.keys()
	names.sort()
	for name in names:
		var l:Dictionary=roles[name]
		var planned:Variant=l.planned
		var existing:int=l.existing
		var connected:int=l.connected
		var missing:Variant=null
		var unserved:Variant=null
		var extra:Variant=null
		if planned==null:diagnostic(issues,"HOLD","ROLE_TARGET_UNKNOWN",[name],"No planned role quota stated.")
		else:
			missing=maxi(0,int(planned)-existing)
			unserved=maxi(0,int(planned)-connected)
			extra=maxi(0,existing-int(planned))
			if missing>0:diagnostic(issues,"HOLD","ROLE_COUNT_GAP",[name],"Declared existing count falls short of planned count.")
			if unserved>0:diagnostic(issues,"HOLD","ROLE_ACCESS_GAP",[name],"Entry-connected design count falls short of planned count.")
		role_rows.append({"role":name,"planned":planned,"existing_declared":existing,"connected_design":connected,"count_gap":missing,"access_gap":unserved,"extra_declared":extra})
	var errors:=0
	var holds:=0
	for row in issues:
		if row.level=="ERROR":errors+=1
		else:holds+=1
	var status:String="CONFLICT" if errors>0 else ("HOLD" if holds>0 else "PASS_DESIGN_ONLY")
	var reserved_ids:Array=[]
	for row in d.reserved:reserved_ids.append(row.id)
	return {"ok":true,"value":{"schema":"wf.metric_site.result.v1","algorithm":"fixed-metric-audit-1","site_id":d.id,"source_sha256":source_sha,"coordinate_unit":"m","bounds":d.bounds.duplicate(true),"position_tolerance_m":EPS,"area_tolerance_m2":AREA_EPS,"status":status,"errors":errors,"holds":holds,"roads":roads_out,"buildings":buildings_out,"roles":role_rows,"reserve_ids":reserved_ids,"diagnostics":issues,"physical_or_service_authority":false,"source_modified":false}}

# This is intentionally separate from v1's boundary-door approach contract.
# Approach geometry is independent of boundary-door geometry and evidence refs.
static func building_v2(row:Dictionary,d:Dictionary,ck:Dictionary,issues:Array,blocked_buildings:Dictionary,road_connected:Dictionary)->Dictionary:
	var id:String=row.id
	var threshold_status:String="HOLD_UNKNOWN"
	var door_status:String="HOLD_UNKNOWN"
	var approach_status:String="HOLD_UNKNOWN"
	var link_status:String="HOLD_UNKNOWN"
	var physical_status:String="HOLD_NO_EVIDENCE"
	var geometric:bool=false
	var status:String="ERROR" if blocked_buildings.has(id) else "HOLD"
	var measured:Variant=null
	var road:Variant=null
	var binding:Variant=null
	var access_ref:Variant=null
	if row.threshold_xz==null:
		diagnostic(issues,"HOLD","THRESHOLD_UNKNOWN",[id],"No source design threshold.")
	else:
		threshold_status="DECLARED_ON_BOUNDARY" if near_line(vec(row.threshold_xz),ck.buildings[id],true) else "DECLARED_OFF_BOUNDARY"
	if row.boundary_door_xz==null:
		diagnostic(issues,"HOLD","BOUNDARY_DOOR_UNKNOWN",[id],"No separately declared boundary door; threshold is not a door.")
	elif near_line(vec(row.boundary_door_xz),ck.buildings[id],true):
		door_status="ALIGNED_DESIGN"
	else:
		door_status="ERROR_OFF_BOUNDARY"
		diagnostic(issues,"ERROR","BOUNDARY_DOOR_OFF_FOOTPRINT",[id],"Declared boundary door does not lie on its design footprint.")
		status="ERROR"
	if row.boundary_door_xz!=null and row.threshold_xz!=null:
		if vec(row.boundary_door_xz).distance_to(vec(row.threshold_xz))<=EPS:
			link_status="COLOCATED_DESIGN_ONLY"
		else:
			link_status="HOLD_DISTINCT_POINTS_NO_LINK"
			diagnostic(issues,"HOLD","THRESHOLD_DOOR_LINK_UNKNOWN",[id],"Threshold and boundary door differ; no connecting path is inferred.")
	if row.access==null:
		diagnostic(issues,"HOLD","APPROACH_UNKNOWN",[id],"No source path from threshold to road.")
	elif ck.v4 and row.access.source_state=="DISABLED":
		road=row.access.road;binding=row.access.binding;access_ref=row.access.source_ref
		measured=snappedf(length(packed(row.access.path_xz)),0.000001)
		approach_status="HOLD_SOURCE_DISABLED"
		diagnostic(issues,"HOLD","APPROACH_SOURCE_DISABLED",[id],"Explicitly disabled source path retained; no entry-connected approach is inferred.")
	else:
		var a:Dictionary=row.access
		road=a.road;binding=a.binding;access_ref=a.source_ref
		var path:=packed(a.path_xz)
		measured=snappedf(length(path),0.000001)
		var err:bool=blocked_buildings.has(id)
		var unknown:bool=row.threshold_xz==null
		if row.threshold_xz!=null and path[0].distance_to(vec(row.threshold_xz))>EPS:
			diagnostic(issues,"ERROR","APPROACH_START_MISMATCH",[id],"Approach starts away from declared design threshold.")
			err=true
		if path[path.size()-1].distance_to(vec(a.anchor_xz))>EPS:
			diagnostic(issues,"ERROR","ACCESS_END_MISMATCH",[id,a.road],"Approach ends away from declared road anchor.")
			err=true
		if not near_line(vec(a.anchor_xz),ck.roads[a.road],false):
			diagnostic(issues,"ERROR","ANCHOR_OFF_ROAD",[id,a.road],"Anchor is not on the named road centerline.")
			err=true
		for other in d.buildings:
			if crosses_interior(path,ck.buildings[other.id]):
				diagnostic(issues,"ERROR","ACCESS_CROSSES_FOOTPRINT",[id,other.id],"Approach crosses footprint interior.")
				err=true
		for reserve in d.reserved:
			if reserve_path_conflict(path,ck.reserves[reserve.id],ck.v3):
				diagnostic(issues,"ERROR","ACCESS_CROSSES_RESERVE",[id,reserve.id],"Approach crosses protected reserve or contacts its boundary within 5 mm." if ck.v3 else "Approach crosses protected reserve interior.")
				err=true
		if road_connected[a.road]!="CONNECTED":
			var level:String="HOLD" if road_connected[a.road]=="HOLD" or (ck.v4 and (str(road_connected[a.road]).begins_with("HOLD") or road_connected[a.road]=="DISABLED")) else "ERROR"
			diagnostic(issues,level,"ACCESS_ROAD_UNAVAILABLE",[id,a.road],"Referenced road is not entry-connected with valid declared geometry.")
			if level=="ERROR":err=true
			else:unknown=true
		geometric=not err and not unknown
		if a.binding=="GEOMETRIC_CANDIDATE":
			diagnostic(issues,"HOLD","ROAD_BINDING_CANDIDATE_ONLY",[id,a.road],"Geometry candidate is not a declared source road assignment.")
		if err:approach_status="ERROR";status="ERROR"
		elif unknown:approach_status="HOLD_UNKNOWN"
		elif a.binding=="GEOMETRIC_CANDIDATE":approach_status="HOLD_CANDIDATE_ONLY"
		else:approach_status="CONNECTED_DESIGN"
	if row.physical_access_evidence==null:
		diagnostic(issues,"HOLD","PHYSICAL_EVIDENCE_UNKNOWN",[id],"Independent physical access observation not provided.")
	else:
		physical_status="PROVIDED_UNVERIFIED"
		diagnostic(issues,"HOLD","PHYSICAL_EVIDENCE_NOT_VERIFIED",[id,row.physical_access_evidence.id],"Opaque evidence reference supplied, not independently opened or verified by the metric audit.")
	var entry_result:Dictionary={"id":id,"role":row.role,"threshold_xz":row.threshold_xz,"threshold_ref":row.threshold_ref,"threshold_status":threshold_status,"boundary_door_xz":row.boundary_door_xz,"boundary_door_ref":row.boundary_door_ref,"boundary_door_status":door_status,"threshold_door_link_status":link_status,
		"approach_road":road,"approach_binding":binding,"approach_ref":access_ref,"approach_length_m":measured,"approach_geometry_connected":geometric,"approach_status":approach_status,"physical_access_evidence":row.physical_access_evidence,"physical_evidence_status":physical_status,"physical_access_verified":false,"status":status}
	if ck.v4:
		entry_result["source_access"]=row.access.duplicate(true) if row.access!=null else null
	return entry_result

static func analyze_entry_v2(d:Dictionary,source_sha:String,ck:Dictionary,issues:Array,blocked_buildings:Dictionary,roads_out:Array,road_connected:Dictionary,topology:Dictionary={})->Dictionary:
	var buildings_out:Array=[]
	var roles:={}
	for role in d.planned_roles:
		roles[role]={"planned":int(d.planned_roles[role]),"existing":0,"geometric":0,"named":0,"doors":0,"evidence":0}
	for row in d.buildings:
		var result:=building_v2(row,d,ck,issues,blocked_buildings,road_connected)
		buildings_out.append(result)
		if not roles.has(row.role):roles[row.role]={"planned":null,"existing":0,"geometric":0,"named":0,"doors":0,"evidence":0}
		var role_row:Dictionary=roles[row.role]
		role_row.existing=int(role_row.existing)+1
		if result.approach_geometry_connected:role_row.geometric=int(role_row.geometric)+1
		if result.approach_status=="CONNECTED_DESIGN":role_row.named=int(role_row.named)+1
		if result.boundary_door_status=="ALIGNED_DESIGN":role_row.doors=int(role_row.doors)+1
		if result.physical_evidence_status=="PROVIDED_UNVERIFIED":role_row.evidence=int(role_row.evidence)+1
	var role_rows:Array=[]
	var names:Array=roles.keys()
	names.sort()
	for name in names:
		var l:Dictionary=roles[name]
		var planned:Variant=l.planned
		var missing:Variant=null
		var approach_gap:Variant=null
		var door_gap:Variant=null
		var extra:Variant=null
		if planned==null:diagnostic(issues,"HOLD","ROLE_TARGET_UNKNOWN",[name],"No planned role quota stated.")
		else:
			missing=maxi(0,int(planned)-int(l.existing))
			approach_gap=maxi(0,int(planned)-int(l.named))
			door_gap=maxi(0,int(planned)-int(l.doors))
			extra=maxi(0,int(l.existing)-int(planned))
			if missing>0:diagnostic(issues,"HOLD","ROLE_COUNT_GAP",[name],"Declared count falls short of planned count.")
			if approach_gap>0:diagnostic(issues,"HOLD","ROLE_NAMED_APPROACH_GAP",[name],"Declared entry-connected design approaches fall short of planned count.")
			if door_gap>0:diagnostic(issues,"HOLD","ROLE_BOUNDARY_DOOR_GAP",[name],"Aligned declared design doors fall short of planned count.")
		role_rows.append({"role":name,"planned":planned,"existing_declared":l.existing,"geometric_approaches_connected":l.geometric,"named_approaches_connected":l.named,"aligned_design_boundary_doors":l.doors,"physical_evidence_supplied":l.evidence,"physical_access_verified":0,"count_gap":missing,"named_approach_gap":approach_gap,"boundary_door_gap":door_gap,"extra_declared":extra})
	var errors:=0
	var holds:=0
	for row in issues:
		if row.level=="ERROR":errors+=1
		else:holds+=1
	var status:String="CONFLICT" if errors>0 else ("HOLD" if holds>0 else "PASS_DESIGN_ONLY")
	var reserved_ids:Array=[]
	for row in d.reserved:reserved_ids.append(row.id)
	var report_value:Dictionary={"schema":"wf.metric_site.result.v3" if ck.v3 else "wf.metric_site.result.v2","algorithm":"fixed-metric-complex-reserves-3" if ck.v3 else "fixed-metric-provenance-2","site_id":d.id,"source_sha256":source_sha,"coordinate_unit":"m","bounds":d.bounds.duplicate(true),"position_tolerance_m":EPS,"area_tolerance_m2":AREA_EPS,"status":status,"errors":errors,"holds":holds,"roads":roads_out,"buildings":buildings_out,"roles":role_rows,"reserve_ids":reserved_ids,"diagnostics":issues,"physical_or_service_authority":false,"source_modified":false}
	if ck.v3:
		report_value["reserve_geometry_parsed"]=d.reserved.duplicate(true)
		report_value["source_fidelity"]="PARSED_ONLY_NO_ORIGINAL_BYTES"
	if ck.v4:
		report_value["schema"]="wf.metric_site.result.v4"
		report_value["algorithm"]="fixed-metric-source-graph-4"
		report_value["junctions"]=topology.junctions
		report_value["source_routes"]=topology.source_routes
	return {"ok":true,"value":report_value}

static func audit(d:Variant,source_sha:String,report:Variant)->Dictionary:
	var rebuilt:=analyze(d,source_sha)
	if not rebuilt.ok:return rebuilt
	if R.normalized(rebuilt.value)!=R.normalized(report):return F.issue("Metric report differs from exact source hash or recomputed geometry/roles.")
	return {"ok":true,"status":rebuilt.value.status,"errors":rebuilt.value.errors,"holds":rebuilt.value.holds,"source_sha256":source_sha}

# Metric reports contain binary floats (source coordinates and measured lengths).
# Full precision is required for Godot's exact JSON decode/replay contract.
# Do not relax audit equality or normalize source coordinate precision.
static func report_text(report:Dictionary)->String:
	return JSON.stringify(report,"\t",true,true)+"\n"

static func write_report(path:String,report:Dictionary)->Dictionary:
	if path.get_extension().to_lower()!="json":return F.issue("Metric report requires .json output.")
	var serialized:=report_text(report)
	if report.schema in ["wf.metric_site.result.v3","wf.metric_site.result.v4"] and not v3_report_length_allowed(serialized.to_utf8_buffer().size()):
		return F.issue("Metric v4 report exceeds 8 MiB." if report.schema=="wf.metric_site.result.v4" else "Metric v3 report exceeds 8 MiB.")
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return F.issue("Cannot write metric report.")
	f.store_string(serialized)
	f.flush()
	return {"ok":true} if f.get_error()==OK else F.issue("Metric report write failed.")

static func readable(report:Dictionary)->String:
	var lines:=PackedStringArray(["FIXED METRIC SITE | "+str(report.site_id)+" | "+str(report.status),"Read-only source SHA-256: "+str(report.source_sha256),"Declared existing geometry, not actual operational buildings. No automatic replacement."])
	for row in report.roles:
		if report.schema in ["wf.metric_site.result.v2","wf.metric_site.result.v3","wf.metric_site.result.v4"]:
			lines.append("%s: planned=%s existing=%d geometric approaches=%d named=%d design doors=%d evidence refs=%d physically verified=0"%[row.role,str(row.planned),row.existing_declared,row.geometric_approaches_connected,row.named_approaches_connected,row.aligned_design_boundary_doors,row.physical_evidence_supplied])
		else:
			lines.append("%s: planned=%s existing=%d connected=%d count gap=%s access gap=%s extra=%s"%[row.role,str(row.planned),row.existing_declared,row.connected_design,str(row.count_gap),str(row.access_gap),str(row.extra_declared)])
	if report.schema in ["wf.metric_site.result.v3","wf.metric_site.result.v4"]:
		lines.append("Numeric geometry is parsed by Godot; source fidelity: "+str(report.source_fidelity))
		if report.has("source_document_base64"):lines.append("This report includes the complete original source bytes. Do not share reports of private inputs.")
	if report.schema=="wf.metric_site.result.v4":
		lines.append("Source road identities: %d | declared junction graph edges: %d | standalone source routes (not graph edges): %d"%[report.roads.size(),report.junctions.filter(func(j):return j.graph_edge).size(),report.source_routes.size()])
	for row in report.diagnostics:
		lines.append("%s %s %s | %s"%[row.level,row.code,JSON.stringify(row.ids),row.detail])
	return "\n".join(lines)

# A neutral standalone diagnostic SVG, not a regenerated or shifted site.
static func screen(p:Array,bounds:Array,scale:float)->Vector2:
	return Vector2(36.0+(float(p[0])-float(bounds[0]))*scale,90.0+(float(p[1])-float(bounds[1]))*scale)

static func svg_points(points:Array,bounds:Array,scale:float)->String:
	var values:=PackedStringArray()
	for p in points:
		var v:=screen(p,bounds,scale)
		values.append("%.4f,%.4f"%[v.x,v.y])
	return " ".join(values)

static func svg_label(pos:Vector2,text:String,color:String="#e9ece2",size:int=13)->String:
	return '<text x="%.3f" y="%.3f" font-size="%d" fill="%s">%s</text>'%[pos.x,pos.y,size,color,text.xml_escape()]

static func svg_text(d:Dictionary,report:Dictionary)->String:
	var v4:bool=d.schema=="wf.metric_site.v4"
	var v3:bool=d.schema=="wf.metric_site.v3" or v4
	var v2:bool=d.schema=="wf.metric_site.v2" or v3
	var scale:=minf(690.0/(float(d.bounds[2])-float(d.bounds[0])),490.0/(float(d.bounds[3])-float(d.bounds[1])))
	var height:int=maxi(660,280+report.roles.size()*28)
	var lines:=PackedStringArray(['<svg xmlns="http://www.w3.org/2000/svg" width="1120" height="%d" viewBox="0 0 1120 %d" font-family="sans-serif">'%[height,height],'<rect width="1120" height="%d" fill="#18231f"/>'%height,svg_label(Vector2(36,34),"FIXED METRIC SITE | "+str(d.id),"#f3d39e",22),svg_label(Vector2(36,58),"Source geometry unchanged | design-only diagnostic | "+str(report.status)), '<rect x="36" y="90" width="%.4f" height="%.4f" fill="#dfdfc7"/>'%[(float(d.bounds[2])-float(d.bounds[0]))*scale,(float(d.bounds[3])-float(d.bounds[1]))*scale]])
	for row in d.reserved:
		if v3:
			var g:Dictionary=row.geometry_xz
			var components:Array=[g.coordinates] if g.type=="Polygon" else g.coordinates
			for poly in components:
				var commands:=PackedStringArray()
				for ring in poly:
					var part:=PackedStringArray()
					for i in range(ring.size()-1):
						var rp:=screen(ring[i],d.bounds,scale)
						part.append(("%s %.4f %.4f" % ["M" if i==0 else "L",rp.x,rp.y]))
					commands.append(" ".join(part)+" Z")
				lines.append('<path d="%s" fill="#80a984" fill-rule="evenodd" stroke="#467052" stroke-width="1.5"/>'%" ".join(commands))
			lines.append(svg_label(screen(components[0][0][0],d.bounds,scale)+Vector2(2,-4),row.id,"#38593d",10))
		else:
			lines.append('<polygon points="%s" fill="#80a984" stroke="#467052" stroke-width="1.5"/>'%svg_points(row.polygon_xz,d.bounds,scale))
			lines.append(svg_label(screen(row.polygon_xz[0],d.bounds,scale)+Vector2(2,-4),row.id,"#38593d",10))
	for i in d.roads.size():
		var row:Dictionary=d.roads[i]
		var color:String="#a68b65" if report.roads[i].status=="CONNECTED" else "#b64d52"
		if v4 and str(report.roads[i].status).begins_with("HOLD"):color="#d8ad63"
		if v4 and report.roads[i].status=="DISABLED":color="#81908a"
		lines.append('<polyline points="%s" fill="none" stroke="%s" stroke-width="%.4f" stroke-linejoin="bevel" stroke-linecap="butt"/>'%[svg_points(row.points_xz,d.bounds,scale),color,float(row.width_m)*scale])
	if v4:
		for row in report.source_routes:
			lines.append('<polyline points="%s" fill="none" stroke="#73827d" stroke-width="2" stroke-dasharray="3 4"/>'%svg_points(row.points_xz,d.bounds,scale))
		# Draw declared dots first, then unresolved rings. A co-located
		# unresolved candidate cannot hide an independently declared join.
		for j in report.junctions:
			if j.graph_edge:
				var dot:=screen(j.point_a_xz,d.bounds,scale)
				lines.append('<circle cx="%.4f" cy="%.4f" r="4" fill="#77c7a3" stroke="#263a31"/>'%[dot.x,dot.y])
		for j in report.junctions:
			if not j.graph_edge:
				var ring:=screen(j.point_a_xz,d.bounds,scale)
				lines.append('<circle cx="%.4f" cy="%.4f" r="7" fill="none" stroke="#e9a953" stroke-width="2"/>'%[ring.x,ring.y])
	for i in d.buildings.size():
		var row:Dictionary=d.buildings[i]
		var status:String=report.buildings[i].status
		if v2 and status!="ERROR" and report.buildings[i].approach_status=="CONNECTED_DESIGN":status="CONNECTED"
		var color:String="#5b886e" if status=="CONNECTED" else ("#c98d4d" if status=="HOLD" else "#b64d52")
		lines.append('<polygon points="%s" fill="%s" stroke="#263a31" stroke-width="1.5"/>'%[svg_points(row.footprint_xz,d.bounds,scale),color])
		if row.access!=null:lines.append('<polyline points="%s" stroke="#25473f" stroke-width="2" stroke-dasharray="5 3" fill="none"/>'%svg_points(row.access.path_xz,d.bounds,scale))
		if v2:
			if row.threshold_xz!=null:
				var point:=screen(row.threshold_xz,d.bounds,scale)
				lines.append('<rect x="%.4f" y="%.4f" width="8" height="8" fill="#ffe08d" stroke="#263a31"/>'%[point.x-4,point.y-4])
			if row.boundary_door_xz!=null:
				var door_point:=screen(row.boundary_door_xz,d.bounds,scale)
				lines.append('<circle cx="%.4f" cy="%.4f" r="4" fill="#8edbff" stroke="#263a31"/>'%[door_point.x,door_point.y])
		elif row.door_xz!=null:
			var dp:=screen(row.door_xz,d.bounds,scale)
			lines.append('<circle cx="%.4f" cy="%.4f" r="4" fill="#ffe08d" stroke="#263a31"/>'%[dp.x,dp.y])
		lines.append(svg_label(screen(row.footprint_xz[0],d.bounds,scale)+Vector2(3,13),row.id,"#fff9e0",10))
	lines.append(svg_label(Vector2(760,100),"ROLE RECONCILIATION","#f3d39e",18))
	lines.append(svg_label(Vector2(760,126),"ROLE / PLAN / EXISTS / APPROACH / DOOR" if v2 else "ROLE / PLAN / EXISTS / ACCESS"))
	for i in report.roles.size():
		var row:Dictionary=report.roles[i]
		if v2:
			var gap:bool=(row.named_approach_gap!=null and int(row.named_approach_gap)>0) or (row.boundary_door_gap!=null and int(row.boundary_door_gap)>0)
			lines.append(svg_label(Vector2(760,156+28*i),"%s / %s / %d / %d / %d"%[row.role,str(row.planned),row.existing_declared,row.named_approaches_connected,row.aligned_design_boundary_doors],"#ffc47f" if gap else "#e9ece2",14))
		else:
			var gap:bool=row.access_gap!=null and int(row.access_gap)>0
			lines.append(svg_label(Vector2(760,156+28*i),"%s / %s / %d / %d"%[row.role,str(row.planned),row.existing_declared,row.connected_design],"#ffc47f" if gap else "#e9ece2",14))
	var bottom:int=180+report.roles.size()*28
	lines.append(svg_label(Vector2(760,bottom),"Errors %d | Unresolved %d"%[report.errors,report.holds],"#ffc47f" if report.errors>0 or report.holds>0 else "#b8dfbd",15))
	lines.append(svg_label(Vector2(760,bottom+24),"Green: named connected approach only" if v2 else "Green: connected design"))
	lines.append(svg_label(Vector2(760,bottom+44),"Red: conflict / disconnected"))
	lines.append(svg_label(Vector2(760,bottom+64),"Gold square: threshold / blue circle: door" if v2 else "Gold: declared door / unresolved"))
	if v2:
		var evidence_refs:=0
		for row in report.roles:evidence_refs+=int(row.physical_evidence_supplied)
		lines.append(svg_label(Vector2(760,bottom+84),"Physical references: %d | verified: 0"%evidence_refs,"#ffc47f",12))
	if v4:lines.append(svg_label(Vector2(36,height-42),"Green junction = declared; amber ring = unresolved. Dashed paths are informational, not graph edges.","#f3d39e",12))
	lines.append(svg_label(Vector2(36,height-22),"No physical navigation, ownership or service permission is inferred."))
	lines.append("</svg>")
	return "\n".join(lines)+"\n"

static func write_svg(path:String,d:Dictionary,report:Dictionary)->Dictionary:
	if path.get_extension().to_lower()!="svg":return F.issue("Metric preview requires .svg output.")
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return F.issue("Cannot write SVG.")
	f.store_string(svg_text(d,report))
	f.flush()
	return {"ok":true} if f.get_error()==OK else F.issue("Metric SVG write failed.")
