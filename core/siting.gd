extends RefCounted
## Terrain-constrained deterministic candidate sites, not declared settlements.
## No stock, roads, trade permission, terrain grading or physical access.
const F=preload("res://core/forge.gd")
const R=preload("res://core/region.gd")
const T=preload("res://core/terrain.gd")
const K=preload("res://core/cartography.gd")
const M=preload("res://core/metric.gd")

static func slot_id(role:String,ordinal:int)->String:
	return "%s_%02d"%[role,ordinal]

static func checked(p:Variant,w:int,h:int)->Dictionary:
	if not p is Dictionary or p.size()!=8 or p.get("schema")!="wf.siting_params.v1" or not R.ascii_id(p.get("id")) or not R.ascii_id(p.get("profile_id")) or not F.valid_int(p.get("seed"),0,1000000000) or not F.valid_int(p.get("min_spacing_cells"),1,32) or not F.valid_int(p.get("display_min_catchment"),0,1024) or not p.get("requests") is Array or p.requests.is_empty() or p.requests.size()>8 or not p.get("locks") is Array or p.locks.size()>16:
		return F.issue("Expected explicit wf.siting_params.v1 profile ID, seed, spacing, display threshold, requests and locks.")
	var requests:Array=[];var slots:Dictionary={};var roles:Dictionary={}
	for request in p.requests:
		if not request is Dictionary or request.size()!=7 or not R.ascii_id(request.get("role_id")) or request.role_id.length()>24 or roles.has(request.role_id) or not F.valid_int(request.get("count"),1,8) or not request.get("allowed_biomes") is Array or request.allowed_biomes.is_empty() or request.allowed_biomes.size()>6 or not F.valid_int(request.get("pad_radius_cells"),1,2) or not F.valid_int(request.get("max_slope_permille"),0,2000) or not F.valid_int(request.get("min_height_above_sea_m"),1,3000):
			return F.issue("Invalid or duplicate candidate role/biome/pad/slope/height request.")
		var water:Variant=request.get("water")
		if not water is Dictionary or water.size()!=2 or not water.has("max_distance_cells") or not (water.get("kind") in ["NONE","SEA","RIVER","EITHER"]):return F.issue("Explicit candidate water proximity constraint required.")
		if (water.kind=="NONE" and water.max_distance_cells!=null) or (water.kind!="NONE" and not F.valid_int(water.max_distance_cells,0,256)):
			return F.issue("Water proximity requires null for NONE or bounded cells for SEA/RIVER/EITHER.")
		var biomes:Array=[]
		for b in request.allowed_biomes:
			if not b is String or b=="sea" or not T.BIOMES.has(b) or biomes.has(b):return F.issue("Candidate pad must use unique known land biomes.")
			biomes.append(b)
		var row:Dictionary={"role_id":request.role_id,"count":int(request.count),"allowed_biomes":biomes,"pad_radius_cells":int(request.pad_radius_cells),
			"max_slope_permille":int(request.max_slope_permille),"min_height_above_sea_m":int(request.min_height_above_sea_m),
			"water":{"kind":water.kind,"max_distance_cells":null if water.kind=="NONE" else int(water.max_distance_cells)}}
		roles[row.role_id]=row
		requests.append(row)
		for k in range(1,row.count+1):slots[slot_id(row.role_id,k)]=row
	if slots.size()>16:return F.issue("At most 16 requested candidates.")
	var locks:Dictionary={};var ordered:Array=[]
	for lock in p.locks:
		if not lock is Dictionary or lock.size()!=3 or not R.ascii_id(lock.get("site_id")) or not slots.has(lock.site_id) or locks.has(lock.site_id) or not F.valid_int(lock.get("x"),0,w-1) or not F.valid_int(lock.get("z"),0,h-1):return F.issue("Invalid authored lock ID, out-of-grid coordinates or duplicate site lock.")
		var row:Dictionary={"site_id":lock.site_id,"x":int(lock.x),"z":int(lock.z)}
		ordered.append(row);locks[row.site_id]=row
	var canonical:Dictionary={"schema":"wf.siting_params.v1","id":p.id,"profile_id":p.profile_id,"seed":int(p.seed),"min_spacing_cells":int(p.min_spacing_cells),"display_min_catchment":int(p.display_min_catchment),"requests":requests,"locks":ordered}
	return {"ok":true,"params":canonical,"locks":locks,"slots":slots}

# Manhattan sample distance only. Not walking distance, source quality, flow
# volume, hydrological entitlement or a navigable transport graph.
static func distances(terrain:Dictionary,kind:String)->Array:
	var w:int=terrain.parameters.width;var h:int=terrain.parameters.height
	var n:int=w*h
	var dist:Array=[];dist.resize(n);dist.fill(-1)
	var queue:Array=[]
	if kind=="SEA" or kind=="EITHER":
		for i in n:
			if terrain.biome_ids[i]==0:dist[i]=0;queue.append(i)
	if kind=="RIVER" or kind=="EITHER":
		for e in terrain.river_edges:
			var i:int=e[0]
			if dist[i]<0:dist[i]=0;queue.append(i)
	var at:=0
	while at<queue.size():
		var i:int=queue[at];at+=1
		var x:int=i%w;var z:=T.div_floor(i,w)
		for d in F.CARD:
			var xx:int=x+d.x;var zz:int=z+d.y
			if xx<0 or zz<0 or xx>=w or zz>=h:continue
			var j:int=zz*w+xx
			if dist[j]<0:dist[j]=int(dist[i])+1;queue.append(j)
	return dist

static func evidence(t:Dictionary,request:Dictionary,dist:Array,x:int,z:int)->Dictionary:
	var w:int=t.parameters.width;var h:int=t.parameters.height;var step:int=t.parameters.cell_m
	var rad:int=request.pad_radius_cells
	var idx:int=z*w+x
	var reasons:Array=[]
	var water_distance:Variant=null if request.water.kind=="NONE" or dist[idx]<0 else int(dist[idx])
	if request.water.kind!="NONE" and (water_distance==null or int(water_distance)>int(request.water.max_distance_cells)):reasons.append("WATER_PROXIMITY_UNMET")
	var bounds:Array=[x-rad,z-rad,x+rad,z+rad]
	var evidence_row:Dictionary={"reasons":reasons,"pad_bounds_samples":bounds,"center_biome":T.BIOMES[t.biome_ids[idx]],"sample_height_m":t.height_m[idx],
		"pad_min_height_m":null,"pad_max_height_m":null,"pad_max_cardinal_slope_permille":null,"water_distance_cells":water_distance}
	if bounds[0]<0 or bounds[1]<0 or bounds[2]>=w or bounds[3]>=h:reasons.append("PAD_OUTSIDE_GRID");return evidence_row
	var dry:=true;var biome_ok:=true;var elevation_ok:=true
	var lo:=6001;var hi:=-5001;var rise:=0
	for zz in range(bounds[1],bounds[3]+1):
		for xx in range(bounds[0],bounds[2]+1):
			var j:int=zz*w+xx
			var height:int=t.height_m[j]
			lo=mini(lo,height);hi=maxi(hi,height)
			if t.biome_ids[j]==0:dry=false
			if not request.allowed_biomes.has(T.BIOMES[t.biome_ids[j]]):biome_ok=false
			if height-int(t.parameters.sea_level_m)<int(request.min_height_above_sea_m):elevation_ok=false
			if xx<bounds[2]:rise=maxi(rise,absi(height-int(t.height_m[j+1])))
			if zz<bounds[3]:rise=maxi(rise,absi(height-int(t.height_m[j+w])))
	evidence_row.pad_min_height_m=lo;evidence_row.pad_max_height_m=hi
	evidence_row.pad_max_cardinal_slope_permille=T.div_floor(rise*1000+step-1,step)
	if not dry:reasons.append("PAD_INCLUDES_SEA")
	if not biome_ok:reasons.append("PAD_BIOME_UNMET")
	if not elevation_ok:reasons.append("PAD_ELEVATION_UNMET")
	if rise*1000>int(request.max_slope_permille)*step:reasons.append("PAD_SLOPE_UNMET")
	return evidence_row

static func conflicts(a:Dictionary,b:Dictionary,spacing:int)->bool:
	var pa:Array=a.sample_xz;var pb:Array=b.sample_xz
	var dx:int=absi(int(pa[0])-int(pb[0]));var dz:int=absi(int(pa[1])-int(pb[1]))
	var sum:int=int(a.pad_radius_cells)+int(b.pad_radius_cells)
	return dx*dx+dz*dz<spacing*spacing or (dx<=sum and dz<=sum)

static func row_for(id:String,request:Dictionary,t:Dictionary,x:int,z:int,locked:bool,ev:Dictionary)->Dictionary:
	var status:String="LOCKED_CANDIDATE" if locked else "GENERATED_CANDIDATE"
	if not ev.reasons.is_empty():status="HOLD_AUTHORED_LOCK" if locked else "HOLD_NO_SUITABLE_SAMPLE"
	var row:Dictionary={"site_id":id,"role_id":request.role_id,"author_locked":locked,"sample_xz":[x,z],"author_frame_candidate_xz_m":[x*int(t.parameters.cell_m),z*int(t.parameters.cell_m)],
		"pad_radius_cells":request.pad_radius_cells,"status":status,"selection_rank":null}
	for k in ev:row[k]=ev[k]
	return row

static func rank_less(a:Dictionary,b:Dictionary)->bool:
	var ae:Dictionary=a.evidence;var be:Dictionary=b.evidence
	if ae.pad_max_cardinal_slope_permille!=be.pad_max_cardinal_slope_permille:return ae.pad_max_cardinal_slope_permille<be.pad_max_cardinal_slope_permille
	var aw:int=int(ae.water_distance_cells) if ae.water_distance_cells!=null else 0
	var bw:int=int(be.water_distance_cells) if be.water_distance_cells!=null else 0
	if aw!=bw:return aw<bw
	if a.tie!=b.tie:return a.tie<b.tie
	return a.index<b.index

static func generate(terrain_params:Variant,terrain_result:Variant,site_params:Variant)->Dictionary:
	var audited:=T.audit(terrain_params,terrain_result)
	if not audited.ok:return audited
	var generated:=T.generate(terrain_params)
	if not generated.ok:return generated
	var terrain:Dictionary=generated.value;var w:int=terrain.parameters.width;var h:int=terrain.parameters.height
	var ck:=checked(site_params,w,h)
	if not ck.ok:return ck
	var q:Dictionary=ck.params
	var water_cache:Dictionary={"NONE":[]}
	for request in q.requests:
		var kind:String=request.water.kind
		if not water_cache.has(kind):water_cache[kind]=distances(terrain,kind)
	var reserved:Array=[];var lock_rows:Dictionary={}
	for lock in q.locks:
		var request:Dictionary=ck.slots[lock.site_id]
		var ev:=evidence(terrain,request,water_cache[request.water.kind],lock.x,lock.z)
		var row:=row_for(lock.site_id,request,terrain,lock.x,lock.z,true,ev)
		lock_rows[lock.site_id]=row;reserved.append(row)
	for i in reserved.size():
		for j in range(i+1,reserved.size()):
			var a:Dictionary=reserved[i];var b:Dictionary=reserved[j]
			if conflicts(a,b,q.min_spacing_cells):
				a.status="HOLD_AUTHORED_LOCK";b.status="HOLD_AUTHORED_LOCK"
				if not a.reasons.has("SPACING_WITH_AUTHORED_LOCK"):a.reasons.append("SPACING_WITH_AUTHORED_LOCK")
				if not b.reasons.has("SPACING_WITH_AUTHORED_LOCK"):b.reasons.append("SPACING_WITH_AUTHORED_LOCK")
	var rows:Array=[];var by_role:Array=[]
	var valid_total:=0;var missing_total:=0
	for role_index in q.requests.size():
		var request:Dictionary=q.requests[role_index]
		var feasible:Array=[]
		for z in h:
			for x in w:
				var ev:=evidence(terrain,request,water_cache[request.water.kind],x,z)
				if not ev.reasons.is_empty():continue
				feasible.append({"index":z*w+x,"x":x,"z":z,"tie":T.hash31(q.seed,x,z,51+role_index),"evidence":ev})
		feasible.sort_custom(rank_less)
		var stats:Dictionary={"role_id":request.role_id,"requested":request.count,"eligible_pad_samples_before_spacing":feasible.size(),"generated_candidates":0,"valid_locked_candidates":0,"held_locked":0,"unplaced":0}
		for k in range(1,request.count+1):
			var id:=slot_id(request.role_id,k)
			if lock_rows.has(id):
				var locked:Dictionary=lock_rows[id];rows.append(locked)
				if locked.status=="LOCKED_CANDIDATE":stats.valid_locked_candidates=int(stats.valid_locked_candidates)+1;valid_total+=1
				else:stats.held_locked=int(stats.held_locked)+1;missing_total+=1
				continue
			var chosen:Dictionary={}
			for i in feasible.size():
				var pick:Dictionary=feasible[i]
				var test:=row_for(id,request,terrain,pick.x,pick.z,false,pick.evidence)
				var clear:=true
				for old in reserved:
					if conflicts(test,old,q.min_spacing_cells):clear=false;break
				if clear:
					chosen=test;chosen.selection_rank=i+1;break
			if chosen.is_empty():
				rows.append({"site_id":id,"role_id":request.role_id,"author_locked":false,"sample_xz":null,"author_frame_candidate_xz_m":null,"pad_radius_cells":request.pad_radius_cells,
					"status":"HOLD_NO_SUITABLE_SAMPLE","selection_rank":null,"reasons":["NO_FEASIBLE_PAD_AFTER_CONSTRAINTS_AND_SPACING"],
					"pad_bounds_samples":null,"center_biome":null,"sample_height_m":null,"pad_min_height_m":null,"pad_max_height_m":null,"pad_max_cardinal_slope_permille":null,"water_distance_cells":null})
				stats.unplaced=int(stats.unplaced)+1;missing_total+=1
			else:
				rows.append(chosen);reserved.append(chosen);stats.generated_candidates=int(stats.generated_candidates)+1;valid_total+=1
		by_role.append(stats)
	var result:Dictionary={"schema":"wf.siting.result.v1","algorithm":"terrain-candidate-pads-1","request_params":q,"terrain_result_sha256":M.digest(T.json_text(terrain).to_utf8_buffer()),
		"frame":terrain.frame,"sites":rows,"summary":{"requested_sites":rows.size(),"valid_candidates":valid_total,"unmet_sites":missing_total,"author_locks":q.locks.size(),"by_role":by_role,
			"status":"HOLD" if missing_total>0 else "CANDIDATES_ONLY"},"scope":{"candidate_only":true,"settlements_approved":0,"roads_generated":0,"stock_generated":false,"physical_or_service_authority":false}}
	return {"ok":true,"value":result,"terrain":terrain}

static func audit(terrain_params:Variant,terrain_result:Variant,site_params:Variant,result:Variant)->Dictionary:
	var rebuilt:=generate(terrain_params,terrain_result,site_params)
	if not rebuilt.ok:return rebuilt
	if R.normalized(rebuilt.value)!=R.normalized(result):return F.issue("Candidate report differs from exact terrain, requests or deterministic selection.")
	return {"ok":true,"status":rebuilt.value.summary.status,"valid_candidates":rebuilt.value.summary.valid_candidates,"unmet_sites":rebuilt.value.summary.unmet_sites}

static func atlas_scaffold(result:Dictionary)->Dictionary:
	var features:Array=[]
	for row in result.sites:
		if row.sample_xz==null:continue
		var state:String="HOLD_AUTHORED_LOCK" if row.status=="HOLD_AUTHORED_LOCK" else "GEOMETRIC_CANDIDATE"
		features.append({"type":"Feature","id":row.site_id,"geometry":{"type":"Point","coordinates":row.author_frame_candidate_xz_m.duplicate()},
			"properties":{"kind":"settlement","label":row.site_id,"source_state":state,"candidate_status":row.status,"role_id":row.role_id,"author_locked":row.author_locked,"sample_height_m":row.sample_height_m}})
	return {"schema":"wf.atlas_bridge.v1","id":result.request_params.id,"profile_id":result.request_params.profile_id,
		"frame":{"kind":"LOCAL_PROJECTED_XZ","id":"generated_terrain_frame","unit":"m","axes":"xz","bounds":result.frame.sample_extents_xz_m.duplicate(),
			"source_ref":"Candidate points derived from terrain SHA256 "+result.terrain_result_sha256},
		"feature_collection":{"type":"FeatureCollection","features":features},"site_bindings":[],"route_bindings":[],"project":null}

static func svg_text(terrain:Dictionary,result:Dictionary,cartographic:bool=false,readable_atlas:bool=false)->String:
	# Display threshold only; all candidate water distances used the full
	# original drainage graph. Do not alter input terrain or generated edges.
	var display:Dictionary=terrain.duplicate(false)
	display["river_edges"]=[]
	var threshold:int=result.request_params.display_min_catchment
	for e in terrain.river_edges:
		if int(e[2])>=threshold:display.river_edges.append(e)
	display["summary"]=terrain.summary.duplicate(true);display.summary.river_edge_count=display.river_edges.size()
	var base:String=K.svg_text(display,readable_atlas) if cartographic or readable_atlas else T.svg_text(display)
	if base.is_empty():return ""
	base=base.replace('height="690" viewBox="0 0 1160 690"','height="925" viewBox="0 0 1160 925"').replace('<rect width="1160" height="690"','<rect width="1160" height="925"')
	base=base.replace("</svg>","")
	var w:int=terrain.parameters.width;var h:int=terrain.parameters.height;var scale:=minf(790.0/float(w),510.0/float(h))
	var lines:=PackedStringArray([base,T.label(28,686,"SITE CANDIDATES | %d of %d suitable | %d unmet | no economics or road approval"%[result.summary.valid_candidates,result.summary.requested_sites,result.summary.unmet_sites],"#f1e3bf",19),
		T.label(28,710,"Display: %d/%d drainage segments; proximity used full original graph. Candidate pad rectangles are sample-level checks."%[display.river_edges.size(),terrain.river_edges.size()],"#d8d3bd",13)])
	for i in result.sites.size():
		var row:Dictionary=result.sites[i]
		var color:String="#f4d17d" if row.status=="GENERATED_CANDIDATE" else ("#83d8b6" if row.status=="LOCKED_CANDIDATE" else "#e58976")
		if row.sample_xz!=null:
			var x:float=28+(float(row.sample_xz[0])+0.5)*scale;var z:float=84+(float(row.sample_xz[1])+0.5)*scale
			if row.status!="HOLD_AUTHORED_LOCK":
				var pad:float=(int(row.pad_radius_cells)*2+1)*scale
				if readable_atlas:lines.append('<rect x="%.3f" y="%.3f" width="%.3f" height="%.3f" fill="none" stroke="#526a54" stroke-width="1.1" stroke-opacity="1" stroke-dasharray="3 2"/>'%[x-pad/2.0,z-pad/2.0,pad,pad])
				else:lines.append('<rect x="%.3f" y="%.3f" width="%.3f" height="%.3f" fill="none" stroke="%s" stroke-opacity="0.8" stroke-dasharray="3 2"/>'%[x-pad/2.0,z-pad/2.0,pad,pad,color])
			if not readable_atlas:
				lines.append('<circle cx="%.3f" cy="%.3f" r="8" fill="%s" stroke="#20332f" stroke-width="1.6"/>'%[x,z,color])
				lines.append('<text x="%.3f" y="%.3f" text-anchor="middle" font-size="11" font-weight="bold" fill="#23312b">%d</text>'%[x,z+4,i+1])
		var col:int=T.div_floor(i,8)
		var at_x:float=28.0+col*570.0;var at_y:float=737.0+(i%8)*22.0
		lines.append(T.label(at_x,at_y,"%d  %s | %s"%[i+1,row.site_id,row.status],color,12))
	lines.append("</svg>")
	return "\n".join(lines)+"\n"
