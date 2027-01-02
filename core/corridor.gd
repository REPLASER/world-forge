extends RefCounted
## Deterministic terrain-grid corridor candidates. No grading, bridge, inferred
## junction, transport capacity, traversability or rights are created.
const F=preload("res://core/forge.gd")
const R=preload("res://core/region.gd")
const T=preload("res://core/terrain.gd")
const Q=preload("res://core/siting.gd")
const M=preload("res://core/metric.gd")
const MAX_ROUTES:=32
const MAX_PATH_VERTICES:=1024
const MAX_ATLAS_POINTS:=8192
const INF:=1<<60

static func checked(spec:Variant,sites:Array)->Dictionary:
	if not spec is Dictionary or spec.size()!=6 or spec.get("schema")!="wf.corridor_params.v1" or not R.ascii_id(spec.get("id")) or not F.valid_int(spec.get("max_grade_permille"),0,2000) or not (spec.get("drainage_mode") in ["BLOCK","REVIEW"]) or not spec.get("biome_costs") is Dictionary or spec.biome_costs.size()!=6 or not spec.get("routes") is Array or spec.routes.is_empty() or spec.routes.size()>MAX_ROUTES:
		return F.issue("Expected explicit wf.corridor_params.v1 bounded routes, land-biome costs, maximum grade and drainage mode.")
	var biome_costs:Dictionary={}
	for b in T.BIOMES:
		if b=="sea":continue
		if not spec.biome_costs.has(b):return F.issue("Every land biome requires an explicit integer cost or null (blocked).")
		var value:Variant=spec.biome_costs[b]
		if value!=null and not F.valid_int(value,1,1000):return F.issue("Land-biome corridor costs are null or integers 1-1000.")
		biome_costs[b]=null if value==null else int(value)
	var known:Dictionary={};var ids:Dictionary={};var pairs:Dictionary={}
	for row in sites:known[row.site_id]=row
	var requests:Array=[]
	for request in spec.routes:
		if not request is Dictionary or request.size()!=3 or not R.ascii_id(request.get("route_id")) or known.has(request.route_id) or ids.has(request.route_id) or not R.ascii_id(request.get("from_site_id")) or not R.ascii_id(request.get("to_site_id")) or not known.has(request.from_site_id) or not known.has(request.to_site_id) or request.from_site_id==request.to_site_id:
			return F.issue("Route IDs must be unique and distinct from sites; endpoints must name different declared slots.")
		var names:Array=[request.from_site_id,request.to_site_id];names.sort()
		var pair:String="|".join(names)
		if pairs.has(pair):return F.issue("Duplicate undirected endpoint pair.")
		pairs[pair]=true;ids[request.route_id]=true
		requests.append({"route_id":request.route_id,"from_site_id":request.from_site_id,"to_site_id":request.to_site_id})
	return {"ok":true,"params":{"schema":"wf.corridor_params.v1","id":spec.id,"max_grade_permille":int(spec.max_grade_permille),"drainage_mode":spec.drainage_mode,"biome_costs":biome_costs,"routes":requests},"sites":known}

static func less(a:Array,b:Array)->bool:
	return int(a[0])<int(b[0]) or (a[0]==b[0] and int(a[1])<int(b[1]))

static func heap_push(heap:Array,pair:Array):
	heap.append(pair)
	var at:int=heap.size()-1
	while at>0:
		var parent:int=(at-1)>>1
		if not less(pair,heap[parent]):break
		heap[at]=heap[parent];at=parent
	heap[at]=pair

static func heap_pop(heap:Array)->Array:
	var first:Array=heap[0];var last:Array=heap.pop_back()
	if heap.is_empty():return first
	var at:=0
	while at*2+1<heap.size():
		var child:int=at*2+1
		if child+1<heap.size() and less(heap[child+1],heap[child]):child+=1
		if not less(heap[child],last):break
		heap[at]=heap[child];at=child
	heap[at]=last
	return first

static func pad_mask(sites:Array,a:String,b:String,w:int,h:int)->PackedByteArray:
	var blocked:=PackedByteArray();blocked.resize(w*h);blocked.fill(0)
	for row in sites:
		if row.site_id==a or row.site_id==b or row.pad_bounds_samples==null:continue
		var box:Array=row.pad_bounds_samples
		for z in range(maxi(0,box[1]),mini(h,box[3]+1)):
			for x in range(maxi(0,box[0]),mini(w,box[2]+1)):blocked[z*w+x]=1
	return blocked

static func eligible(i:int,costs:PackedInt32Array,pads:PackedByteArray,river:PackedByteArray,dry:bool)->bool:
	return costs[i]>0 and pads[i]==0 and (not dry or river[i]==0)

# Symmetric cost sum of the two explicit biome weights. No time/capacity.
# Queue keyed by (distance,row-major index); equal distances retain first parent.
static func shortest(t:Dictionary,start:int,goal:int,costs:PackedInt32Array,pads:PackedByteArray,river:PackedByteArray,dry:bool,max_grade:int)->Dictionary:
	var w:int=t.parameters.width;var h:int=t.parameters.height;var step:int=t.parameters.cell_m
	if not eligible(start,costs,pads,river,dry) or not eligible(goal,costs,pads,river,dry):return {}
	var n:int=w*h;var dist:=PackedInt64Array();dist.resize(n);dist.fill(INF)
	var prev:=PackedInt32Array();prev.resize(n);prev.fill(-1)
	var heap:Array=[];dist[start]=0;heap_push(heap,[0,start])
	while not heap.is_empty():
		var item:=heap_pop(heap);var score:int=item[0];var i:int=item[1]
		if score!=dist[i]:continue
		if i==goal:break
		var x:int=i%w;var z:int=T.div_floor(i,w)
		for d in F.CARD:
			var xx:int=x+d.x;var zz:int=z+d.y
			if xx<0 or zz<0 or xx>=w or zz>=h:continue
			var j:int=zz*w+xx
			if not eligible(j,costs,pads,river,dry):continue
			if absi(int(t.height_m[i])-int(t.height_m[j]))*1000>max_grade*step:continue
			var proposed:int=score+costs[i]+costs[j]
			if proposed<dist[j]:
				dist[j]=proposed;prev[j]=i;heap_push(heap,[proposed,j])
	if dist[goal]==INF:return {}
	var path:Array=[];var cursor:int=goal
	while cursor>=0:
		path.append(cursor)
		if cursor==start:break
		cursor=prev[cursor]
	if path[-1]!=start:return {}
	path.reverse()
	return {"indices":path,"cost":dist[goal]}

static func row_for(req:Dictionary)->Dictionary:
	return {"route_id":req.route_id,"from_site_id":req.from_site_id,"to_site_id":req.to_site_id,"status":"HOLD_ENDPOINT_UNAVAILABLE",
		"reasons":[],"path_samples_xz":[],"path_xz_m":[],"horizontal_length_m":null,"abstract_cost":null,"max_grade_permille":null,
		"drainage_contact_samples_xz":[]}

static func graph_components(sites:Array,rows:Array)->Array:
	var adjacent:Dictionary={}
	for site in sites:
		if site.status in ["GENERATED_CANDIDATE","LOCKED_CANDIDATE"]:adjacent[site.site_id]=[]
	for row in rows:
		if row.status!="GEOMETRIC_CANDIDATE":continue
		adjacent[row.from_site_id].append(row.to_site_id);adjacent[row.to_site_id].append(row.from_site_id)
	var ordered:Array=adjacent.keys();ordered.sort()
	var seen:Dictionary={};var components:Array=[]
	for id in ordered:
		if seen.has(id):continue
		var queue:Array=[id];seen[id]=true;var at:=0
		while at<queue.size():
			var current:String=queue[at];at+=1
			for next in adjacent[current]:
				if not seen.has(next):seen[next]=true;queue.append(next)
		queue.sort();components.append(queue)
	return components

# Shared samples are disclosure only: no crossings, intersections, junction
# capacity or extra adjacency are inferred from independent path shapes.
static func contacts(rows:Array,sites:Dictionary,w:int)->Array:
	var result:Array=[]
	for i in rows.size():
		var a:Dictionary=rows[i]
		if a.path_samples_xz.is_empty():continue
		var points:Dictionary={}
		for v in a.path_samples_xz:points[int(v[1])*w+int(v[0])]=true
		for j in range(i+1,rows.size()):
			var b:Dictionary=rows[j]
			if b.path_samples_xz.is_empty():continue
			var shared_explicit:Dictionary={}
			for id in [a.from_site_id,a.to_site_id]:
				if id==b.from_site_id or id==b.to_site_id:
					var v:Array=sites[id].sample_xz
					shared_explicit[int(v[1])*w+int(v[0])]=true
			var count:=0
			for v in b.path_samples_xz:
				var key:int=int(v[1])*w+int(v[0])
				if points.has(key) and not shared_explicit.has(key):count+=1
			if count>0:result.append({"route_ids":[a.route_id,b.route_id],"shared_nonendpoint_samples":count,"status":"HOLD_NO_DECLARED_JUNCTION"})
	return result

static func generate(tp:Variant,tr:Variant,sp:Variant,sr:Variant,spec:Variant)->Dictionary:
	var proposed:=Q.generate(tp,tr,sp)
	if not proposed.ok:return proposed
	if R.normalized(proposed.value)!=R.normalized(sr):return F.issue("Siting report differs from exact terrain or request replay.")
	var sites:Dictionary=proposed.value;var terrain:Dictionary=proposed.terrain
	var ck:=checked(spec,sites.sites)
	if not ck.ok:return ck
	var q:Dictionary=ck.params;var w:int=terrain.parameters.width;var h:int=terrain.parameters.height;var step:int=terrain.parameters.cell_m
	var n:int=w*h;var costs:=PackedInt32Array();costs.resize(n);costs.fill(0)
	var river:=PackedByteArray();river.resize(n);river.fill(0)
	for i in n:
		var b:String=T.BIOMES[terrain.biome_ids[i]]
		if b!="sea" and q.biome_costs[b]!=null:costs[i]=int(q.biome_costs[b])
	for e in terrain.river_edges:
		river[int(e[0])]=1;river[int(e[1])]=1
	var rows:Array=[];var valid:=0;var held:=0;var point_budget:=MAX_ATLAS_POINTS
	for site in sites.sites:
		if site.sample_xz!=null:point_budget-=1
	for req in q.routes:
		var row:=row_for(req)
		var a:Dictionary=ck.sites[req.from_site_id];var b:Dictionary=ck.sites[req.to_site_id]
		if not a.reasons.is_empty():row.reasons.append("FROM_SITE_"+a.status)
		if not b.reasons.is_empty():row.reasons.append("TO_SITE_"+b.status)
		if not row.reasons.is_empty():held+=1;rows.append(row);continue
		var start:int=int(a.sample_xz[1])*w+int(a.sample_xz[0])
		var goal:int=int(b.sample_xz[1])*w+int(b.sample_xz[0])
		var pads:=pad_mask(sites.sites,a.site_id,b.site_id,w,h)
		var path:=shortest(terrain,start,goal,costs,pads,river,true,q.max_grade_permille)
		if path.is_empty() and q.drainage_mode=="REVIEW":path=shortest(terrain,start,goal,costs,pads,river,false,q.max_grade_permille)
		if path.is_empty():
			row.status="HOLD_NO_PATH";row.reasons=["NO_PATH_WITH_EXPLICIT_CONSTRAINTS"]
		elif path.indices.size()>MAX_PATH_VERTICES or path.indices.size()>point_budget:
			row.status="HOLD_OUTPUT_LIMIT";row.reasons=["ATLAS_POINT_BUDGET_EXCEEDED"]
		else:
			point_budget-=path.indices.size()
			var max_rise:=0;var previous:=-1
			for index in path.indices:
				var x:int=int(index)%w;var z:int=T.div_floor(index,w)
				row.path_samples_xz.append([x,z]);row.path_xz_m.append([x*step,z*step])
				if river[int(index)]!=0:row.drainage_contact_samples_xz.append([x,z])
				if previous>=0:max_rise=maxi(max_rise,absi(int(terrain.height_m[index])-int(terrain.height_m[previous])))
				previous=int(index)
			row.horizontal_length_m=(path.indices.size()-1)*step;row.abstract_cost=path.cost
			row.max_grade_permille=T.div_floor(max_rise*1000+step-1,step)
			if row.drainage_contact_samples_xz.is_empty():
				row.status="GEOMETRIC_CANDIDATE";valid+=1
			else:
				row.status="HOLD_DRAINAGE_CONTACT";row.reasons=["DRAINAGE_SAMPLE_CONTACT_REQUIRES_EXPLICIT_CROSSING_REVIEW"]
		if row.status!="GEOMETRIC_CANDIDATE":held+=1
		rows.append(row)
	var components:=graph_components(sites.sites,rows)
	var contact_rows:=contacts(rows,ck.sites,w)
	var status:String="HOLD" if held>0 or components.size()!=1 or sites.summary.unmet_sites>0 or not contact_rows.is_empty() else "CANDIDATES_ONLY"
	var doc:Dictionary={"schema":"wf.corridor.result.v1","algorithm":"cardinal-terrain-corridor-1","request_params":q,"terrain_result_sha256":sites.terrain_result_sha256,
		"siting_result_sha256":M.digest(T.json_text(sites).to_utf8_buffer()),"frame":terrain.frame,"routes":rows,"shared_sample_contacts":contact_rows,"candidate_components":components,
		"summary":{"status":status,"requested_routes":rows.size(),"geometric_candidates":valid,"held_routes":held,"valid_site_candidates":sites.summary.valid_candidates,"unmet_site_slots":sites.summary.unmet_sites,
			"candidate_component_count":components.size(),"undeclared_contact_pairs":contact_rows.size(),"atlas_points":MAX_ATLAS_POINTS-point_budget},
		"scope":{"candidate_only":true,"roads_approved":0,"junctions_inferred":0,"transport_capacity_generated":false,"physical_access_verified":false,"terrain_edited":false}}
	return {"ok":true,"value":doc,"terrain":terrain,"siting":sites}

static func audit(tp:Variant,tr:Variant,sp:Variant,sr:Variant,spec:Variant,result:Variant)->Dictionary:
	var rebuilt:=generate(tp,tr,sp,sr,spec)
	if not rebuilt.ok:return rebuilt
	if R.normalized(rebuilt.value)!=R.normalized(result):return F.issue("Corridor report differs from exact input replay.")
	return {"ok":true,"summary":rebuilt.value.summary}

static func atlas_scaffold(sites:Dictionary,result:Dictionary)->Dictionary:
	var scaffold:=Q.atlas_scaffold(sites)
	scaffold.id=result.request_params.id
	scaffold.frame.source_ref="Terrain and corridor candidates from SHA256 "+result.terrain_result_sha256
	for row in result.routes:
		if row.path_xz_m.is_empty():continue
		scaffold.feature_collection.features.append({"type":"Feature","id":row.route_id,"geometry":{"type":"LineString","coordinates":row.path_xz_m.duplicate(true)},
			"properties":{"kind":"route","label":row.route_id,"source_state":row.status,"candidate_status":row.status,"from_site_id":row.from_site_id,"to_site_id":row.to_site_id}})
	return scaffold

static func svg_text(t:Dictionary,sites:Dictionary,result:Dictionary,cartographic:bool=false)->String:
	var base:String=Q.svg_text(t,sites,cartographic).replace("River segments: ","Displayed segments: ")
	if base.is_empty():return ""
	var bottom:int=1002+T.div_floor(result.routes.size()+1,2)*22
	base=base.replace('height="925" viewBox="0 0 1160 925"','height="%d" viewBox="0 0 1160 %d"'%[bottom,bottom]).replace('<rect width="1160" height="925"','<rect width="1160" height="%d"'%bottom)
	var w:int=t.parameters.width;var h:int=t.parameters.height;var scale:=minf(790.0/float(w),510.0/float(h))
	var strokes:=PackedStringArray([])
	for row in result.routes:
		if row.path_samples_xz.is_empty():continue
		var points:=PackedStringArray([])
		for p in row.path_samples_xz:points.append("%.3f,%.3f"%[28+(float(p[0])+0.5)*scale,84+(float(p[1])+0.5)*scale])
		var pts:String=" ".join(points)
		var held:bool=row.status!="GEOMETRIC_CANDIDATE"
		var dash:String=' stroke-dasharray="6 4"' if held else ""
		var color:String="#f2a66d" if held else "#fff0bc"
		strokes.append('<polyline points="%s" stroke="#23312b" stroke-width="4.2" fill="none" stroke-linejoin="round"%s/>'%[pts,dash])
		strokes.append('<polyline points="%s" stroke="%s" stroke-width="2.3" fill="none" stroke-linejoin="round"%s/>'%[pts,color,dash])
	var marker:String=T.label(28,686,"SITE CANDIDATES | %d of %d suitable | %d unmet | no economics or road approval"%[sites.summary.valid_candidates,sites.summary.requested_sites,sites.summary.unmet_sites],"#f1e3bf",19)
	base=base.replace(marker,"\n".join(strokes)+"\n"+marker).replace("</svg>","")
	var lines:=PackedStringArray([base,T.label(28,943,"CORRIDOR CANDIDATES | %d geometric | %d HOLD | %d candidate components"%[result.summary.geometric_candidates,result.summary.held_routes,result.summary.candidate_component_count],"#f1e3bf",19),
		T.label(28,967,"Cream: sample-level candidate | dashed amber: drainage-contact HOLD | no line: no candidate path. No inferred junction or rights.","#d8d3bd",13),
		T.label(28,989,"Shared non-endpoint samples: %d route pairs (HOLD junction review); horizontal length, not travel time."%result.summary.undeclared_contact_pairs,"#d8d3bd",13)])
	for i in result.routes.size():
		var row:Dictionary=result.routes[i]
		var color:String="#fff0bc" if row.status=="GEOMETRIC_CANDIDATE" else "#f2a66d"
		var length:String="no path" if row.horizontal_length_m==null else "%d m"%row.horizontal_length_m
		lines.append(T.label(28.0+(i%2)*570.0,1016.0+T.div_floor(i,2)*22.0,"%s | %s | %s"%[row.route_id,row.status,length],color,12))
	lines.append("</svg>")
	return "\n".join(lines)+"\n"
