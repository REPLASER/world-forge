extends RefCounted
## v4-only author-declared graph. Source vertex pairs are never merged by position.
## A valid whole source road is a contiguous design edge; lineage is a view of
## explicit vertex ranges, not generated geometry or independently walkable segments.
static func opaque(v:Variant)->bool:
	if not v is String or v.strip_edges().is_empty() or v.length()>256:return false
	for i in v.length():
		var c:int=v.unicode_at(i)
		if c<32 or c==127:return false
	return true

static func point_equal(a:Array,b:Array)->bool:
	return float(a[0])==float(b[0]) and float(a[1])==float(b[1])

static func length(path:PackedVector2Array)->float:
	var n:=0.0
	for i in range(1,path.size()):n+=path[i-1].distance_to(path[i])
	return n

static func diag(issues:Array,level:String,code:String,ids:Array,detail:String):
	issues.append({"level":level,"code":code,"ids":ids,"detail":detail})

static func evaluate(d:Dictionary,ck:Dictionary,issues:Array,blocked:Dictionary)->Dictionary:
	var recs:Dictionary={}
	var eligible:Dictionary={}
	var breaks:Dictionary={}
	var unresolved:Dictionary={}
	var reached:Dictionary={}
	for row in d.roads:
		recs[row.id]=row
		breaks[row.id]=[0,row.points_xz.size()-1]
		if row.source_state=="DISABLED":
			diag(issues,"HOLD","ROAD_SOURCE_DISABLED",[row.id],"Source road explicitly disabled; excluded from design reachability and active corridor checks.")
		elif not blocked.has(row.id):
			eligible[row.id]=true
			if ck.entries.has(row.a) or ck.entries.has(row.b):reached[row.id]=true
	if ck.entries.is_empty():diag(issues,"HOLD","ENTRY_UNKNOWN",[],"No source entry nodes declared; reachability is unknown.")
	var links:Array=[]
	var junction_rows:Array=[]
	for j in d.junctions:
		var a:Dictionary=recs[j.road_a]
		var b:Dictionary=recs[j.road_b]
		var ai:int=int(j.vertex_a)
		var bi:int=int(j.vertex_b)
		var p:Array=a.points_xz[ai]
		var q:Array=b.points_xz[bi]
		var layer_status:String="UNKNOWN" if a.elevation_layer==null or b.elevation_layer==null else ("MATCH" if a.elevation_layer==b.elevation_layer else "DIFFERENT")
		var status:="HOLD_CANDIDATE_ONLY"
		var graph_edge:=false
		var declared:bool=j.binding=="DECLARED_SOURCE"
		var names:Array=[j.id,a.id,b.id]
		if not point_equal(p,q):
			status="ERROR_VERTEX_MISMATCH" if declared else "HOLD_ALIGNMENT_UNRESOLVED"
			diag(issues,"ERROR" if declared else "HOLD","JUNCTION_VERTEX_MISMATCH",names,"Original vertex coordinates differ; no snapping or connection.")
		elif not eligible.has(a.id) or not eligible.has(b.id):
			status="HOLD_ROAD_UNAVAILABLE"
			diag(issues,"HOLD","JUNCTION_ROAD_UNAVAILABLE",names,"One referenced source road is disabled or conflicts with declared geometry.")
		elif layer_status=="DIFFERENT":
			status="HOLD_DIFFERENT_LAYER"
			diag(issues,"HOLD","JUNCTION_DIFFERENT_LAYER",names,"Known elevation layers differ; no transition or grade connection is inferred.")
		elif not declared:
			diag(issues,"HOLD","JUNCTION_CANDIDATE_ONLY",names,"Coincident original vertices are a candidate, not an authored road connection.")
		else:
			status="DECLARED_DESIGN_CONNECTION"
			graph_edge=true
			if layer_status=="UNKNOWN":
				diag(issues,"HOLD","JUNCTION_ELEVATION_UNKNOWN",names,"Author declared this design join, but its elevation is not independently established.")
			links.append([a.id,b.id])
			if not breaks[a.id].has(ai):breaks[a.id].append(ai)
			if not breaks[b.id].has(bi):breaks[b.id].append(bi)
		if not graph_edge:
			unresolved[a.id]=true
			unresolved[b.id]=true
		var result:Dictionary=j.duplicate(true)
		result["source_road_a"]=a.source_id
		result["source_road_b"]=b.source_id
		result["point_a_xz"]=p
		result["point_b_xz"]=q
		result["layer_status"]=layer_status
		result["status"]=status
		result["graph_edge"]=graph_edge
		junction_rows.append(result)
	# Never look for coordinate intersections or distinct roads sharing xz.
	for _step in recs.size():
		var changed:=false
		for link in links:
			if reached.has(link[0]) and not reached.has(link[1]):reached[link[1]]=true;changed=true
			if reached.has(link[1]) and not reached.has(link[0]):reached[link[0]]=true;changed=true
		if not changed:break
	var roads_out:Array=[]
	var road_connected:Dictionary={}
	for row in d.roads:
		var status:String="DISABLED" if row.source_state=="DISABLED" else ("ERROR" if blocked.has(row.id) else ("CONNECTED" if reached.has(row.id) else ("HOLD_CANDIDATE" if unresolved.has(row.id) else "HOLD_UNRESOLVED")))
		if status=="HOLD_CANDIDATE":diag(issues,"HOLD","ROAD_CANDIDATE_UNRESOLVED",[row.id],"No declared entry-connected path; one or more candidate or unresolved joins remain.")
		if status=="HOLD_UNRESOLVED":diag(issues,"HOLD","ROAD_GRAPH_UNRESOLVED",[row.id],"No declared entry-connected path; incomplete source graph is not proof of disconnection.")
		var indices:Array=breaks[row.id]
		indices.sort()
		var lineage:Array=[]
		for i in range(1,indices.size()):
			lineage.append({"source_id":row.source_id,"first_vertex_index":indices[i-1],"last_vertex_index":indices[i],"basis":"ORIGINAL_VERTEX_RANGE"})
		road_connected[row.id]=status
		roads_out.append({"id":row.id,"a":row.a,"b":row.b,"length_m":snappedf(length(ck.roads[row.id]),0.000001),"width_m":row.width_m,
			"status":status,"source_id":row.source_id,"source_ref":row.source_ref,"source_state":row.source_state,
			"elevation_layer":row.elevation_layer,"points_xz":row.points_xz,"segment_lineage":lineage})
	var routes:Array=[]
	for row in d.source_routes:
		var result:Dictionary=row.duplicate(true)
		result["graph_contribution"]=false
		result["status"]="HOLD_SOURCE_DISABLED" if row.source_state=="DISABLED" else "SOURCE_DESIGN_RETAINED_NOT_GRAPH_EDGE"
		if row.source_state=="DISABLED":diag(issues,"HOLD","SOURCE_ROUTE_DISABLED",[row.id],"Disabled source path retained unchanged; not an active graph edge or approach.")
		routes.append(result)
	return {"roads":roads_out,"road_connected":road_connected,"junctions":junction_rows,"source_routes":routes}
