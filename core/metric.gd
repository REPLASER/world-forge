extends RefCounted
## Immutable design-site intake. Only explicit source geometry and roles.
const F=preload("res://core/forge.gd")
const R=preload("res://core/region.gd")
const EPS:=0.005
const AREA_EPS:=0.000025
const MAX_COORD:=10000.0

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
	if not d is Dictionary or d.size()!=10 or d.get("schema")!="wf.metric_site.v1" or d.get("coordinate_unit")!="m" or not identifier(d.get("id")):
		return F.issue("Expected wf.metric_site.v1, coordinate_unit=m and a site ID.")
	var bounds:Variant=d.get("bounds")
	if not bounds is Array or bounds.size()!=4:return F.issue("Metric bounds must be [min_x,min_z,max_x,max_z].")
	for v in bounds:
		if not number(v):return F.issue("Finite metric coordinates within +/-10000 m required.")
	if float(bounds[2])-float(bounds[0])<=EPS or float(bounds[3])-float(bounds[1])<=EPS:return F.issue("Metric bounds must have positive width and height.")
	if not records(d.get("nodes"),128) or not records(d.get("roads"),128) or not records(d.get("reserved"),64) or not records(d.get("buildings"),128) or not records(d.get("entry_nodes"),16) or not d.get("planned_roles") is Dictionary or d.planned_roles.size()>32:
		return F.issue("Invalid or excessive metric site records.")
	var nodes:={}
	var roads:={}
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
		if not row is Dictionary or row.size()!=5 or not identifier(row.get("id")) or ids.has(row.id) or not row.get("a") is String or not row.get("b") is String or row.a==row.b or not nodes.has(row.a) or not nodes.has(row.b) or not number(row.get("width_m")) or float(row.width_m)<0.2 or float(row.width_m)>20.0 or not line_ok(row.get("points_xz"),bounds,false):
			return F.issue("Invalid metric road: unique ID, distinct declared endpoints, simple centerline and 0.2-20 m width required.")
		roads[row.id]=packed(row.points_xz)
		ids[row.id]=true
	for row in d.reserved:
		if not row is Dictionary or row.size()!=2 or not identifier(row.get("id")) or ids.has(row.id) or not line_ok(row.get("polygon_xz"),bounds,true):
			return F.issue("Invalid or duplicate metric reserve polygon.")
		reserves[row.id]=packed(row.polygon_xz)
		ids[row.id]=true
	for row in d.buildings:
		if not row is Dictionary or row.size()!=5 or not identifier(row.get("id")) or ids.has(row.id) or not identifier(row.get("role")) or not line_ok(row.get("footprint_xz"),bounds,true) or not row.has("door_xz") or not row.has("access"):
			return F.issue("Invalid or duplicate metric building or footprint.")
		if row.door_xz!=null and not point_ok(row.door_xz,bounds):return F.issue("Building door must be a metric point or null.")
		if row.access!=null:
			var a:Variant=row.access
			if not a is Dictionary or a.size()!=3 or not identifier(a.get("road")) or not roads.has(a.road) or not point_ok(a.get("anchor_xz"),bounds) or not line_ok(a.get("path_xz"),bounds,false):
				return F.issue("Access must name a declared road, metric anchor and path, or be null.")
		buildings[row.id]=packed(row.footprint_xz)
		ids[row.id]=true
	for role in d.planned_roles:
		if not identifier(role) or not F.valid_int(d.planned_roles[role],0,128):return F.issue("Planned role count must be 0-128.")
	return {"ok":true,"nodes":nodes,"roads":roads,"reserves":reserves,"buildings":buildings,"entries":entries}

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

static func diagnostic(out:Array,level:String,code:String,ids:Array,detail:String):
	out.append({"level":level,"code":code,"ids":ids,"detail":detail})

static func digest(raw:PackedByteArray)->String:
	var hash:=HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256)!=OK or hash.update(raw)!=OK:return ""
	return hash.finish().hex_encode()

static func read_source(path:String)->Dictionary:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_length()<=0 or f.get_length()>2097152:return F.issue("Metric JSON source must exist and be 1-2097152 bytes.")
	var raw:=f.get_buffer(f.get_length())
	var source_sha:=digest(raw)
	var parser:=JSON.new()
	if not source_sha.is_valid_hex_number() or parser.parse(raw.get_string_from_utf8())!=OK:return F.issue("Invalid metric JSON source.")
	return {"ok":true,"data":parser.data,"sha256":source_sha}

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
			if overlap(ck.buildings[a.id],ck.reserves[reserve.id]):
				diagnostic(issues,"ERROR","BUILDING_RESERVED",[a.id,reserve.id],"Footprint intersects protected reserve.")
				blocked_buildings[a.id]=true
	for row in d.roads:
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
				if overlap(part,ck.reserves[reserve.id]):
					diagnostic(issues,"ERROR","ROAD_RESERVED",[row.id,reserve.id],"Declared road width intersects protected reserve.")
					blocked_roads[row.id]=true
					break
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
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return F.issue("Cannot write metric report.")
	f.store_string(report_text(report))
	f.flush()
	return {"ok":true} if f.get_error()==OK else F.issue("Metric report write failed.")

static func readable(report:Dictionary)->String:
	var lines:=PackedStringArray(["FIXED METRIC SITE | "+str(report.site_id)+" | "+str(report.status),"Read-only source SHA-256: "+str(report.source_sha256),"Declared existing geometry, not actual operational buildings. No automatic replacement."])
	for row in report.roles:
		lines.append("%s: planned=%s existing=%d connected=%d count gap=%s access gap=%s extra=%s"%[row.role,str(row.planned),row.existing_declared,row.connected_design,str(row.count_gap),str(row.access_gap),str(row.extra_declared)])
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

static func write_svg(path:String,d:Dictionary,report:Dictionary)->Dictionary:
	if path.get_extension().to_lower()!="svg":return F.issue("Metric preview requires .svg output.")
	var scale:=minf(690.0/(float(d.bounds[2])-float(d.bounds[0])),490.0/(float(d.bounds[3])-float(d.bounds[1])))
	var height:int=maxi(660,280+report.roles.size()*28)
	var lines:=PackedStringArray(['<svg xmlns="http://www.w3.org/2000/svg" width="1120" height="%d" viewBox="0 0 1120 %d" font-family="sans-serif">'%[height,height],'<rect width="1120" height="%d" fill="#18231f"/>'%height,svg_label(Vector2(36,34),"FIXED METRIC SITE | "+str(d.id),"#f3d39e",22),svg_label(Vector2(36,58),"Source geometry unchanged | design-only diagnostic | "+str(report.status)), '<rect x="36" y="90" width="%.4f" height="%.4f" fill="#dfdfc7"/>'%[(float(d.bounds[2])-float(d.bounds[0]))*scale,(float(d.bounds[3])-float(d.bounds[1]))*scale]])
	for row in d.reserved:
		lines.append('<polygon points="%s" fill="#80a984" stroke="#467052" stroke-width="1.5"/>'%svg_points(row.polygon_xz,d.bounds,scale))
		lines.append(svg_label(screen(row.polygon_xz[0],d.bounds,scale)+Vector2(2,-4),row.id,"#38593d",10))
	for i in d.roads.size():
		var row:Dictionary=d.roads[i]
		var color:String="#a68b65" if report.roads[i].status=="CONNECTED" else "#b64d52"
		lines.append('<polyline points="%s" fill="none" stroke="%s" stroke-width="%.4f" stroke-linejoin="bevel" stroke-linecap="butt"/>'%[svg_points(row.points_xz,d.bounds,scale),color,float(row.width_m)*scale])
	for i in d.buildings.size():
		var row:Dictionary=d.buildings[i]
		var status:String=report.buildings[i].status
		var color:String="#5b886e" if status=="CONNECTED" else ("#c98d4d" if status=="HOLD" else "#b64d52")
		lines.append('<polygon points="%s" fill="%s" stroke="#263a31" stroke-width="1.5"/>'%[svg_points(row.footprint_xz,d.bounds,scale),color])
		if row.access!=null:lines.append('<polyline points="%s" stroke="#25473f" stroke-width="2" stroke-dasharray="5 3" fill="none"/>'%svg_points(row.access.path_xz,d.bounds,scale))
		if row.door_xz!=null:
			var dp:=screen(row.door_xz,d.bounds,scale)
			lines.append('<circle cx="%.4f" cy="%.4f" r="4" fill="#ffe08d" stroke="#263a31"/>'%[dp.x,dp.y])
		lines.append(svg_label(screen(row.footprint_xz[0],d.bounds,scale)+Vector2(3,13),row.id,"#fff9e0",10))
	lines.append(svg_label(Vector2(760,100),"ROLE RECONCILIATION","#f3d39e",18))
	lines.append(svg_label(Vector2(760,126),"ROLE / PLAN / EXISTS / ACCESS"))
	for i in report.roles.size():
		var row:Dictionary=report.roles[i]
		var gap:bool=row.access_gap!=null and int(row.access_gap)>0
		lines.append(svg_label(Vector2(760,156+28*i),"%s / %s / %d / %d"%[row.role,str(row.planned),row.existing_declared,row.connected_design],"#ffc47f" if gap else "#e9ece2",14))
	var bottom:int=180+report.roles.size()*28
	lines.append(svg_label(Vector2(760,bottom),"Errors %d | Unresolved %d"%[report.errors,report.holds],"#ffc47f" if report.errors>0 or report.holds>0 else "#b8dfbd",15))
	lines.append(svg_label(Vector2(760,bottom+24),"Green: connected design"))
	lines.append(svg_label(Vector2(760,bottom+44),"Red: conflict / disconnected"))
	lines.append(svg_label(Vector2(760,bottom+64),"Gold: declared door / unresolved"))
	lines.append(svg_label(Vector2(36,height-22),"No physical navigation, ownership or service permission is inferred."))
	lines.append("</svg>")
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return F.issue("Cannot write SVG.")
	f.store_string("\n".join(lines)+"\n")
	f.flush()
	return {"ok":true} if f.get_error()==OK else F.issue("Metric SVG write failed.")
