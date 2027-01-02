extends RefCounted
## Optional design analysis of an existing integer heightfield.
## Boundary-connected below-sea seeds; minimax spill elevation and acyclic
## hypothetical overflow. Source elevations/strict drainage never edited.
const F=preload("res://core/forge.gd")
const T=preload("res://core/terrain.gd")
const K=preload("res://core/cartography.gd")
const C=preload("res://core/corridor.gd")
const M=preload("res://core/metric.gd")
const R=preload("res://core/region.gd")
const SOURCE_CLASSES=["UNCLASSIFIED","BOUNDARY_CONNECTED_BELOW_SEA","ENCLOSED_BELOW_SEA","DRY_SOURCE_SINK"]

static func neighbors(i:int,w:int,h:int,diagonal:bool)->Array:
	var x:int=i%w;var z:int=T.div_floor(i,w);var out:Array=[]
	for zz in range(maxi(0,z-1),mini(h,z+2)):
		for xx in range(maxi(0,x-1),mini(w,x+2)):
			if xx==x and zz==z:continue
			if not diagonal and absi(xx-x)+absi(zz-z)!=1:continue
			out.append(zz*w+xx)
	return out

static func ocean_mask(y:Array,w:int,h:int,sea:int)->Array:
	var mask:Array=[];mask.resize(y.size());mask.fill(false)
	var queue:Array=[]
	for i in y.size():
		var x:int=i%w;var z:int=T.div_floor(i,w)
		if (x==0 or z==0 or x==w-1 or z==h-1) and int(y[i])<=sea:
			mask[i]=true;queue.append(i)
	var at:int=0
	while at<queue.size():
		var i:int=queue[at];at+=1
		for j in neighbors(i,w,h,false):
			if not mask[j] and int(y[j])<=sea:mask[j]=true;queue.append(j)
	return mask

static func source_classes(y:Array,flow:Array,ocean:Array,sea:int)->Dictionary:
	var types:Array=[];types.resize(y.size());types.fill(0)
	var ordered:Array=[]
	for i in y.size():
		if int(y[i])<=sea:types[i]=1 if ocean[i] else 2
		else:ordered.append(i)
	ordered.sort_custom(func(a,b):return int(a)<int(b) if y[a]==y[b] else int(y[a])<int(y[b]))
	var counts:Array=[0,0,0,0]
	for i in ordered:
		var p:int=flow[i]
		if p<0:types[i]=3
		elif p>=y.size() or int(y[p])>=int(y[i]) or int(types[p])==0:return F.issue("Source strict downhill graph differs.")
		else:types[i]=types[p]
		counts[int(types[i])]=int(counts[int(types[i])])+1
	return {"ok":true,"terminal_class":types,"counts":counts}

static func basin_rows(y:Array,spill:Array,depth:Array,w:int,h:int,sea:int)->Dictionary:
	var n:int=y.size();var ids:Array=[];ids.resize(n);ids.fill(-1)
	var rows:Array=[];var filled:int=0;var max_depth:int=0
	for start in n:
		if ids[start]>=0 or int(y[start])<=sea or depth[start]==null or int(depth[start])<=0:continue
		var id:int=rows.size();var level:int=spill[start]
		var queue:Array=[start];ids[start]=id;var at:int=0;var count:int=0
		var lo:int=y[start];var deep:int=0
		var xmin:int=start%w;var xmax:int=xmin;var zmin:int=T.div_floor(start,w);var zmax:int=zmin
		while at<queue.size():
			var i:int=queue[at];at+=1;count+=1
			lo=mini(lo,int(y[i]));deep=maxi(deep,int(depth[i]))
			var x:int=i%w;var z:int=T.div_floor(i,w)
			xmin=mini(xmin,x);xmax=maxi(xmax,x);zmin=mini(zmin,z);zmax=maxi(zmax,z)
			for j in neighbors(i,w,h,false):
				if ids[j]<0 and int(y[j])>sea and depth[j]!=null and int(depth[j])>0 and int(spill[j])==level:
					ids[j]=id;queue.append(j)
		rows.append({"basin_id":"basin_%04d"%(id+1),"lowest_sample_index":start,"sample_count":count,"spill_elevation_m":level,"minimum_source_height_m":lo,"maximum_fill_gap_m":deep,"bounds_samples_xz":[xmin,zmin,xmax,zmax]})
		filled+=count;max_depth=maxi(max_depth,deep)
	return {"rows":rows,"indices":ids,"filled_land":filled,"maximum_gap_m":max_depth}

# Bounded calculation over explicit source heights and source downhill graph.
# Tiny supplied arrays are useful for independent basin/adversarial tests.
static func compute(y:Array,w:int,h:int,sea:int,threshold:int,source_flow:Array)->Dictionary:
	if w<2 or h<2 or w>128 or h>128 or y.size()!=w*h or source_flow.size()!=y.size() or sea<-2000 or sea>2000 or threshold<2 or threshold>1024:return F.issue("Bounded hydrology source frame required.")
	var n:int=y.size()
	var land_count:int=0;var ocean_count:int=0;var enclosed_count:int=0
	for i in n:
		if not F.valid_int(y[i],-5000,6000) or not F.valid_int(source_flow[i],-1,n-1):return F.issue("Invalid hydrology source sample.")
		if int(y[i])>sea:land_count+=1
	var ocean:Array=ocean_mask(y,w,h,sea)
	for i in n:
		if ocean[i]:ocean_count+=1
		elif int(y[i])<=sea:enclosed_count+=1
	var strict:=source_classes(y,source_flow,ocean,sea)
	if not strict.ok:return strict
	var spill:Array=[];spill.resize(n);spill.fill(null)
	var parent:Array=[];parent.resize(n);parent.fill(-1)
	var rank:Array=[];rank.resize(n);rank.fill(-1)
	var depth:Array=[];depth.resize(n);depth.fill(null)
	var conditional:Array=[];conditional.resize(n);conditional.fill(false)
	var count:Array=[];count.resize(n);count.fill(0)
	var conditional_count:Array=[];conditional_count.resize(n);conditional_count.fill(0)
	var order:Array=[];var heap:Array=[]
	# Seed only explicitly boundary-connected below-sea cells; use the
	# declared sea level as the hypothetical outlet surface, not bed height.
	for i in n:
		if ocean[i]:spill[i]=sea;C.heap_push(heap,[sea,i])
	while not heap.is_empty():
		var next:Array=C.heap_pop(heap);var i:int=next[1];var level:int=next[0]
		if rank[i]>=0 or spill[i]!=level:continue
		rank[i]=order.size();order.append(i)
		for j in neighbors(i,w,h,true):
			if ocean[j] or rank[j]>=0:continue
			var candidate:int=maxi(level,int(y[j]))
			if spill[j]==null or candidate<int(spill[j]):
				spill[j]=candidate;parent[j]=i;C.heap_push(heap,[candidate,j])
	if ocean_count>0 and order.size()!=n:return F.issue("Potential spill traversal incomplete.")
	var direct_land:int=0;var conditional_land:int=0;var outlet_land:int=0;var closed_land:int=0;var outlet_conditional:int=0
	if ocean_count>0:
		for i in order:
			if ocean[i]:continue
			# All eligible earlier neighbors have a verified minimax route.
			# Prefer lower spill, then lower exact source height and row index.
			var best:int=parent[i]
			for j in neighbors(i,w,h,true):
				if rank[j]>=rank[i] or spill[j]>spill[i]:continue
				if best<0 or spill[j]<spill[best] or (spill[j]==spill[best] and (int(y[j])<int(y[best]) or (y[j]==y[best] and j<best))):best=j
			if best<0 or rank[best]>=rank[i] or spill[best]>spill[i]:return F.issue("Potential overflow predecessor failed.")
			parent[i]=best;depth[i]=maxi(0,int(spill[i])-int(y[i]))
			conditional[i]=int(depth[i])>0 or int(y[best])>=int(y[i]) or bool(conditional[best])
			if int(y[i])>sea:
				count[i]=1
				if conditional[i]:conditional_land+=1;conditional_count[i]=1
				else:direct_land+=1
		for at in range(order.size()-1,-1,-1):
			var i:int=order[at]
			if ocean[i]:outlet_land+=int(count[i]);outlet_conditional+=int(conditional_count[i])
			else:
				count[parent[i]]=int(count[parent[i]])+int(count[i])
				conditional_count[parent[i]]=int(conditional_count[parent[i]])+int(conditional_count[i])
	else:closed_land=land_count
	if outlet_land+closed_land!=land_count or direct_land+conditional_land!=outlet_land or outlet_conditional!=conditional_land:return F.issue("Potential runoff contributors do not conserve.")
	var rivers:Array=[]
	if ocean_count>0:
		for i in n:
			if parent[i]>=0 and int(count[i])>=threshold:rivers.append([i,parent[i],count[i],conditional_count[i],conditional[i]])
	var basin:=basin_rows(y,spill,depth,w,h,sea)
	var state:String="HOLD_NO_OCEAN_OUTLET" if ocean_count==0 else ("NO_LAND_SAMPLES" if land_count==0 else ("CONDITIONAL_SPILL_POTENTIAL" if conditional_land>0 else "DOWNHILL_POTENTIAL_ONLY"))
	return {"ok":true,"status":state,"boundary_connected_below_sea":ocean,"source_terminal_class":strict.terminal_class,
		"spill_surface_m":spill,"fill_gap_m":depth,"overflow_to_index":parent,"flood_rank":rank,"conditional_overflow":conditional,
		"overflow_catchment_cells":count,"conditional_catchment_cells":conditional_count,"overflow_edges":rivers,"basin_index":basin.indices,"basins":basin.rows,
		"summary":{"samples":n,"land_samples":land_count,"boundary_connected_below_sea_samples":ocean_count,"enclosed_below_sea_samples":enclosed_count,
			"source_to_boundary_connected_land_cells":strict.counts[1],"source_to_enclosed_below_sea_land_cells":strict.counts[2],"source_to_dry_sink_land_cells":strict.counts[3],
			"potential_outlet_land_cells":outlet_land,"potential_downhill_land_cells":direct_land,"potential_conditional_land_cells":conditional_land,"closed_no_outlet_land_cells":closed_land,
			"potential_edge_count":rivers.size(),"land_fill_gap_samples":basin.filled_land,"land_basins":basin.rows.size(),"maximum_land_fill_gap_m":basin.maximum_gap_m,"contributing_land_cells_conserved":true}}

static func analyze(t:Dictionary)->Dictionary:
	# Caller provides a canonical terrain generated/replayed from its source.
	var q:Dictionary=t.parameters
	var checked:=compute(t.height_m,q.width,q.height,q.sea_level_m,q.river_min_catchment,t.flow_to_index)
	if not checked.ok:return checked
	var s:Dictionary=checked.summary
	if s.source_to_dry_sink_land_cells!=t.summary.runoff_to_internal_sink_cells or s.source_to_boundary_connected_land_cells+s.source_to_enclosed_below_sea_land_cells!=t.summary.runoff_to_sea_cells or s.land_samples!=t.summary.land_samples:return F.issue("Source runoff terminal counts differ.")
	checked.erase("ok")
	checked["schema"]="wf.hydrology.result.v1";checked["algorithm"]="boundary-sea-minimax-spill-1"
	checked["terrain_result_sha256"]=M.digest(T.json_text(t).to_utf8_buffer())
	checked["frame"]=t.frame.duplicate(true)
	checked["source_parameters"]={"terrain_schema":t.schema,"id":q.id,"width":q.width,"height":q.height,"cell_m":q.cell_m,"sea_level_m":q.sea_level_m,"min_catchment_cells":q.river_min_catchment}
	checked["source_terminal_class_legend"]=SOURCE_CLASSES.duplicate()
	checked["scope"]={"design_only":true,"terrain_modified":false,"outlet_policy":"BOUNDARY_CONNECTED_BELOW_SEA_CARDINAL","potential_neighbor_mode":"D8_EARLIER_FLOOD_RANK",
		"runoff_unit":"CONTRIBUTING_LAND_SAMPLE_CELLS","fill_gap_unit":"ELEVATION_METRES_NOT_WATER_VOLUME","actual_water_volume":false,"physical_or_service_authority":false,"used_by_site_or_road_constraints":false}
	if T.json_text(checked).to_utf8_buffer().size()>F.MAX_BYTES:return F.issue("Hydrology report exceeds 2 MiB reader limit.")
	return {"ok":true,"value":checked}

static func audit(t:Dictionary,doc:Variant)->Dictionary:
	var current:=analyze(t)
	if not current.ok:return current
	if R.normalized(current.value)!=R.normalized(doc):return F.issue("Hydrology report differs from exact terrain and potential spill replay.")
	return {"ok":true,"source_replayed":true,"status":current.value.status,"summary":current.value.summary,"physical_or_service_authority":false}

static func point(i:int,w:int,scale:float)->Vector2:
	return Vector2(28+(float(i%w)+0.5)*scale,84+(float(T.div_floor(i,w))+0.5)*scale)

static func svg_text(t:Dictionary,result:Dictionary,cartographic:bool=false)->String:
	var q:Dictionary=t.parameters;var w:int=q.width;var h:int=q.height
	var scale:float=minf(790.0/float(w),510.0/float(h))
	var display:Dictionary=t.duplicate(false);display.river_edges=[];display.summary=t.summary.duplicate(true);display.summary.river_edge_count=0
	var base:String=K.svg_text(display) if cartographic else T.svg_text(display)
	if base.is_empty():return ""
	base=base.replace("CARTOGRAPHIC VIEW | ","HYDROLOGY ANALYSIS | ").replace("WORLD TERRAIN | ","HYDROLOGY ANALYSIS | ").replace("</svg>","")
	var lines:=PackedStringArray([base,'<g id="hydrology-analysis-overlay">'])
	for z in h:
		var x:int=0
		while x<w:
			var i:int=z*w+x
			var amber:bool=int(t.height_m[i])>int(q.sea_level_m) and result.fill_gap_m[i]!=null and int(result.fill_gap_m[i])>0
			var purple:bool=int(t.height_m[i])<=int(q.sea_level_m) and not result.boundary_connected_below_sea[i]
			var tone:String="#eca85b" if amber else ("#b88ad0" if purple else "")
			if tone.is_empty():x+=1;continue
			var end:int=x+1
			while end<w:
				var j:int=z*w+end
				var other_amber:bool=int(t.height_m[j])>int(q.sea_level_m) and result.fill_gap_m[j]!=null and int(result.fill_gap_m[j])>0
				var other_purple:bool=int(t.height_m[j])<=int(q.sea_level_m) and not result.boundary_connected_below_sea[j]
				if other_amber!=amber or other_purple!=purple:break
				end+=1
			lines.append('<rect x="%.3f" y="%.3f" width="%.3f" height="%.3f" fill="%s" fill-opacity="0.44"/>'%[28+x*scale,84+z*scale,(end-x)*scale,scale,tone]);x=end
	# Original graph behind the distinct hypothetical overflow graph.
	for e in t.river_edges:
		var a:Vector2=point(e[0],w,scale);var b:Vector2=point(e[1],w,scale)
		lines.append('<line x1="%.3f" y1="%.3f" x2="%.3f" y2="%.3f" stroke="#79b9de" stroke-width="0.9" stroke-opacity="0.7"/>'%[a.x,a.y,b.x,b.y])
	for e in result.overflow_edges:
		var a:Vector2=point(e[0],w,scale);var b:Vector2=point(e[1],w,scale)
		var width:float=clampf(1.0+float(e[2])/float(q.river_min_catchment)*0.16,1.0,2.8)
		var has_condition:bool=int(e[3])>0 or bool(e[4])
		var tone:String="#f5c46d" if has_condition else "#7be2c1";var dash:String=' stroke-dasharray="4 2"' if has_condition else ""
		lines.append('<line x1="%.3f" y1="%.3f" x2="%.3f" y2="%.3f" stroke="#27494b" stroke-width="%.2f"%s/>'%[a.x,a.y,b.x,b.y,width+0.5,dash])
		lines.append('<line x1="%.3f" y1="%.3f" x2="%.3f" y2="%.3f" stroke="%s" stroke-width="%.2f"%s/>'%[a.x,a.y,b.x,b.y,tone,width,dash])
	for i in t.flow_to_index.size():
		if t.biome_ids[i]==0 or t.flow_to_index[i]>=0:continue
		var p:Vector2=point(i,w,scale)
		lines.append('<circle cx="%.3f" cy="%.3f" r="2.8" fill="none" stroke="#f28b76" stroke-width="1.5"/>'%[p.x,p.y])
	for lock in q.height_locks:
		var p:Vector2=point(int(lock.z)*w+int(lock.x),w,scale)
		lines.append('<circle cx="%.3f" cy="%.3f" r="3.2" stroke="#fff0ba" stroke-width="1.1" fill="#aa6e42"/>'%[p.x,p.y])
	lines.append("</g>")
	# Replace the original base map legend with this explicit analysis key.
	lines.append('<rect x="840" y="80" width="320" height="527" fill="#1c2d2b"/>')
	lines.append('<rect x="20" y="607" width="1125" height="75" fill="#1c2d2b"/>')
	var s:Dictionary=result.summary
	lines.append(T.label(850,104,"DRAINAGE DESIGN","#f1e3bf",19))
	lines.append(T.label(850,128,"Original source contributors"))
	lines.append(T.label(850,150,"To connected sea: %d"%s.source_to_boundary_connected_land_cells))
	lines.append(T.label(850,172,"To enclosed low cells: %d"%s.source_to_enclosed_below_sea_land_cells))
	lines.append(T.label(850,194,"To dry sinks: %d"%s.source_to_dry_sink_land_cells))
	lines.append(T.label(850,224,"Hypothetical outlet routing","#f1e3bf",17))
	lines.append(T.label(850,246,"Downhill-only: %d"%s.potential_downhill_land_cells))
	lines.append(T.label(850,268,"Conditional: %d"%s.potential_conditional_land_cells))
	lines.append(T.label(850,290,"Closed/no outlet: %d"%s.closed_no_outlet_land_cells))
	lines.append(T.label(850,312,"Fill-gap land samples: %d"%s.land_fill_gap_samples))
	lines.append(T.label(850,334,"Basins: %d | max gap: %d m"%[s.land_basins,s.maximum_land_fill_gap_m]))
	lines.append(T.label(850,364,"LEGEND","#f1e3bf",16))
	for line in [[386,"#79b9de","Source downhill edges"],[408,"#7be2c1","Downhill potential"],[430,"#f5c46d","Conditional overflow"],[452,"#eca85b","Land fill-gap samples"],[474,"#b88ad0","Enclosed below-sea samples"],[496,"#f28b76","Original dry sink"]]:
		lines.append('<rect x="850" y="%d" width="16" height="10" fill="%s"/>'%[line[0]-9,line[1]])
		lines.append(T.label(874,line[0],line[2],"#f1e3bf",12))
	lines.append(T.label(850,525,"Land contributors, not litres.","#ecc793",13))
	lines.append(T.label(850,548,"Status: "+("HOLD: no outlet" if result.status=="HOLD_NO_OCEAN_OUTLET" else "Design potential"),"#ecc793",13))
	lines.append(T.label(28,625,"The original heightfield, strict drainage and candidate constraints are unchanged. Amber is hypothetical, not water."))
	lines.append(T.label(28,650,"Only boundary-connected lower-than-or-equal-sea samples seed outlets; no physical water, volume or service authority."))
	lines.append("</svg>")
	var svg:String="\n".join(lines)+"\n"
	return svg if svg.to_utf8_buffer().size()<=K.MAX_SVG_BYTES else ""

