extends RefCounted
## Seeded integer heightfield, schematic biomes and strictly downhill drainage.
## Original lattice/hash composition. Not a climate simulation or playable world.
const F=preload("res://core/forge.gd")
const R=preload("res://core/region.gd")
const BIOMES=["sea","coast","grassland","woodland","dryland","mountain","snow"]
const COLORS=["#2f6170","#d8c590","#a2b978","#587e5b","#c0ab76","#8c887c","#dce4df"]

static func div_floor(a:int,b:int)->int:
	return floori(float(a)/float(b))

static func checked(p:Variant)->Dictionary:
	if not p is Dictionary or p.size()!=15 or p.get("schema")!="wf.terrain_params.v1" or not R.ascii_id(p.get("id")) or not (p.get("landform") in ["CONTINENT","ARCHIPELAGO"]) or not p.get("height_locks") is Array or p.height_locks.size()>64:
		return F.issue("Expected explicit wf.terrain_params.v1 with landform and authored height locks.")
	for spec in [["seed",0,1000000000],["width",32,128],["height",32,128],["cell_m",1,1000],["island_centers",1,6],["relief_m",100,2400],["sea_level_m",-2000,2000],["land_bias_permille",-400,400],["warmth_permille",0,1000],["wetness_permille",0,1000],["river_min_catchment",2,1024]]:
		if not F.valid_int(p.get(spec[0]),spec[1],spec[2]):return F.issue("Invalid integer terrain parameter: "+spec[0])
	if (p.landform=="CONTINENT" and p.island_centers!=1) or (p.landform=="ARCHIPELAGO" and p.island_centers<2):return F.issue("Continent uses one bias center; archipelago uses 2-6 centers (not a guaranteed island count).")
	var q:Dictionary={"schema":"wf.terrain_params.v1","id":p.id,"landform":p.landform,"height_locks":[]}
	for k in ["seed","width","height","cell_m","island_centers","relief_m","sea_level_m","land_bias_permille","warmth_permille","wetness_permille","river_min_catchment"]:q[k]=int(p[k])
	var locks:Dictionary={}
	for lock in p.height_locks:
		if not lock is Dictionary or lock.size()!=3 or not F.valid_int(lock.get("x"),0,q.width-1) or not F.valid_int(lock.get("z"),0,q.height-1) or not F.valid_int(lock.get("height_m"),-5000,6000):return F.issue("Invalid authored height lock.")
		var at:int=int(lock.z)*q.width+int(lock.x)
		if locks.has(at):return F.issue("Duplicate authored height lock.")
		locks[at]=int(lock.height_m)
		q.height_locks.append({"x":int(lock.x),"z":int(lock.z),"height_m":int(lock.height_m)})
	return {"ok":true,"params":q,"locks":locks}

# Positive 31-bit hash; intermediates below signed 64-bit. No engine random
# state, external texture, external solver or platform noise library.
static func hash31(seed:int,x:int,z:int,channel:int)->int:
	var n:int=(seed ^ (x*374761393) ^ (z*668265263) ^ (channel*1442695041)) & 0x7fffffff
	n=((n ^ (n>>13))*1274126177) & 0x7fffffff
	return (n ^ (n>>16)) & 0x7fffffff

static func value(seed:int,x:int,z:int,channel:int)->int:
	return hash31(seed,x,z,channel)%2001-1000

static func smooth(r:int,span:int)->int:
	return div_floor(r*r*(3*span-2*r)*1000,span*span*span)

static func blend(a:int,b:int,t:int)->int:
	return div_floor(a*(1000-t)+b*t,1000)

static func lattice(seed:int,x:int,z:int,channel:int,span:int)->int:
	var ix:=div_floor(x,span)
	var iz:=div_floor(z,span)
	var tx:=smooth(x%span,span)
	var tz:=smooth(z%span,span)
	var upper:=blend(value(seed,ix,iz,channel),value(seed,ix+1,iz,channel),tx)
	var lower:=blend(value(seed,ix,iz+1,channel),value(seed,ix+1,iz+1,channel),tx)
	return blend(upper,lower,tz)

static func field(seed:int,x:int,z:int,channel:int)->int:
	return div_floor(55*lattice(seed,x,z,channel,24)+30*lattice(seed,x,z,channel+1,12)+15*lattice(seed,x,z,channel+2,6),100)

static func normalized_axis(i:int,n:int)->int:
	return div_floor(i*2000,n-1)-1000

static func centers(q:Dictionary)->Array:
	if q.landform=="CONTINENT":return [{"x_permille":0,"z_permille":0,"radius_permille":1000}]
	var rows:Array=[]
	var cols:int=2 if q.island_centers<=4 else 3
	var rows_count:int=div_floor(q.island_centers+cols-1,cols)
	for i in q.island_centers:
		var col:int=i%cols
		var row:=div_floor(i,cols)
		var x:int=-800+div_floor((2*col+1)*1600,2*cols)+hash31(q.seed,i,0,41)%161-80
		var z:int=-800+div_floor((2*row+1)*1600,2*rows_count)+hash31(q.seed,i,1,42)%161-80
		var radius:int=270+hash31(q.seed,i,2,43)%120
		rows.append({"x_permille":x,"z_permille":z,"radius_permille":radius})
	return rows

static func elevation(q:Dictionary,c:Array,x:int,z:int)->int:
	var nx:=normalized_axis(x,q.width)
	var nz:=normalized_axis(z,q.height)
	var noise:=field(q.seed,x,z,1)
	var envelope:int=-1600
	if q.landform=="CONTINENT":
		envelope=650-div_floor((nx*nx+nz*nz)*920,1000000)+div_floor(noise*55,100)
	else:
		for center in c:
			var dx:int=nx-int(center.x_permille)
			var dz:int=nz-int(center.z_permille)
			var radius:int=center.radius_permille
			envelope=maxi(envelope,620-div_floor((dx*dx+dz*dz)*1000,radius*radius))
		envelope+=div_floor(noise*32,100)
	var edge:int=mini(mini(x,q.width-1-x),mini(z,q.height-1-z))
	var score:int=clampi(envelope+int(q.land_bias_permille)-maxi(0,4-edge)*100,-1600,1600)
	return div_floor(score*int(q.relief_m),1000)

static func coast(land:Array,w:int,h:int,x:int,z:int)->bool:
	for d in F.CARD:
		var xx:int=x+d.x;var zz:int=z+d.y
		if xx>=0 and zz>=0 and xx<w and zz<h and not land[zz*w+xx]:return true
	return false

static func components(land:Array,w:int,h:int)->Dictionary:
	var seen:Dictionary={}
	var count:=0
	var largest:=0
	for start in land.size():
		if not land[start] or seen.has(start):continue
		count+=1
		var queue:Array=[start];seen[start]=true
		var i:=0
		while i<queue.size():
			var pos:int=queue[i];i+=1
			var x:int=pos%w;var z:=div_floor(pos,w)
			for d in F.CARD:
				var nx:int=x+d.x;var nz:int=z+d.y
				if nx<0 or nz<0 or nx>=w or nz>=h:continue
				var n:int=nz*w+nx
				if land[n] and not seen.has(n):seen[n]=true;queue.append(n)
		largest=maxi(largest,queue.size())
	return {"count":count,"largest":largest}

static func drain(heights:Array,land:Array,w:int,h:int,threshold:int)->Dictionary:
	var n:int=heights.size()
	var to:Array=[];to.resize(n);to.fill(-1)
	var catchment:Array=[];catchment.resize(n);catchment.fill(0)
	var order:Array=[]
	for i in n:
		if not land[i]:continue
		catchment[i]=1;order.append(i)
		var x:int=i%w;var z:=div_floor(i,w)
		var best:int=-1
		for zz in range(maxi(0,z-1),mini(h,z+2)):
			for xx in range(maxi(0,x-1),mini(w,x+2)):
				var j:int=zz*w+xx
				if int(heights[j])>=int(heights[i]):continue
				if best<0 or int(heights[j])<int(heights[best]) or (heights[j]==heights[best] and j<best):best=j
		to[i]=best
	order.sort_custom(func(a,b):return int(a)<int(b) if heights[a]==heights[b] else int(heights[a])>int(heights[b]))
	var mouth_runoff:=0
	var sink_runoff:=0
	var mouths:=0
	var sinks:=0
	for i in order:
		var downstream:int=to[i]
		if downstream<0:
			sink_runoff+=int(catchment[i]);sinks+=1
		elif not land[downstream]:
			mouth_runoff+=int(catchment[i]);mouths+=1
		else:catchment[downstream]=int(catchment[downstream])+int(catchment[i])
	var rivers:Array=[]
	for i in n:
		if to[i]>=0 and int(catchment[i])>=threshold:rivers.append([i,to[i],catchment[i]])
	return {"flow_to":to,"catchment_cells":catchment,"river_edges":rivers,"mouth_runoff":mouth_runoff,"sink_runoff":sink_runoff,"mouth_cells":mouths,"sink_cells":sinks}

static func generate(params:Variant)->Dictionary:
	var ck:=checked(params)
	if not ck.ok:return ck
	var q:Dictionary=ck.params
	var w:int=q.width;var h:int=q.height
	var c:=centers(q)
	var heights:Array=[]
	var land:Array=[]
	var land_count:=0
	var minimum:=6001;var maximum:=-5001
	for z in h:
		for x in w:
			var i:int=z*w+x
			var y:int=ck.locks[i] if ck.locks.has(i) else elevation(q,c,x,z)
			heights.append(y);minimum=mini(minimum,y);maximum=maxi(maximum,y)
			var above:bool=y>q.sea_level_m
			land.append(above)
			if above:land_count+=1
	var biomes:Array=[]
	var temperature:Array=[]
	var moisture:Array=[]
	var biome_counts:Dictionary={}
	for b in BIOMES:biome_counts[b]=0
	for z in h:
		for x in w:
			var i:int=z*w+x
			var alt:int=maxi(0,int(heights[i])-q.sea_level_m)
			var temp:int=clampi(q.warmth_permille-div_floor(absi(normalized_axis(z,h))*350,1000)-div_floor(alt*240,q.relief_m),0,1000)
			var wet:int=clampi(q.wetness_permille+div_floor(field(q.seed,x,z,17)*550,1000)-div_floor(alt*180,q.relief_m),0,1000)
			temperature.append(temp);moisture.append(wet)
			var biome:=0
			if land[i]:
				if temp<180 or (alt>div_floor(q.relief_m*95,100) and temp<350):biome=6
				elif alt>=div_floor(q.relief_m*60,100):biome=5
				elif alt<=maxi(10,div_floor(q.relief_m,8)) and coast(land,w,h,x,z):biome=1
				elif wet<320:biome=4
				elif wet>=570:biome=3
				else:biome=2
			biomes.append(biome);biome_counts[BIOMES[biome]]=int(biome_counts[BIOMES[biome]])+1
	var hydro:=drain(heights,land,w,h,q.river_min_catchment)
	if int(hydro.mouth_runoff)+int(hydro.sink_runoff)!=land_count:return F.issue("Internal drainage accounting failed.")
	var regions:=components(land,w,h)
	var result:Dictionary={"schema":"wf.terrain.result.v1","algorithm":"integer-lattice-terrain-1","parameters":q,
		"frame":{"axes":"xz","unit":"m","sample_origin_xz_m":[0,0],"sample_spacing_m":q.cell_m,"sample_extents_xz_m":[0,0,(w-1)*q.cell_m,(h-1)*q.cell_m],"height_axis":"y"},
		"landform_bias_centers":c,"height_m":heights,"biome_ids":biomes,"biome_legend":BIOMES.duplicate(),"temperature_index":temperature,"moisture_index":moisture,
		"flow_to_index":hydro.flow_to,"catchment_cells":hydro.catchment_cells,"river_edges":hydro.river_edges,
		"summary":{"samples":w*h,"land_samples":land_count,"sea_samples":w*h-land_count,"minimum_height_m":minimum,"maximum_height_m":maximum,
			"land_components_cardinal":regions.count,"largest_land_component_samples":regions.largest,"biome_counts":biome_counts,"river_edge_count":hydro.river_edges.size(),
			"sea_mouth_cells":hydro.mouth_cells,"interior_sink_cells":hydro.sink_cells,"runoff_to_sea_cells":hydro.mouth_runoff,"runoff_to_internal_sink_cells":hydro.sink_runoff,"runoff_conserved":true,"locked_height_count":ck.locks.size()},
		"scope":{"design_only":true,"schematic_climate":true,"runoff_unit":"CONTRIBUTING_LAND_SAMPLE_CELLS","settlements_generated":0,"physical_or_service_authority":false}}
	if json_text(result).to_utf8_buffer().size()>F.MAX_BYTES:return F.issue("Terrain report exceeds 2 MiB reader bound.")
	return {"ok":true,"value":result}

static func json_text(doc:Dictionary)->String:
	return JSON.stringify(doc,"\t",true,true)+"\n"

static func audit(params:Variant,result:Variant)->Dictionary:
	var rebuilt:=generate(params)
	if not rebuilt.ok:return rebuilt
	if R.normalized(rebuilt.value)!=R.normalized(result):return F.issue("Terrain result differs from deterministic height, biome, locks or drainage.")
	return {"ok":true,"samples":rebuilt.value.summary.samples,"runoff_conserved":true,"physical_or_service_authority":false}

static func color_for(b:int,y:int,q:Dictionary)->String:
	var alt:int=absi(y-int(q.sea_level_m))
	var band:=clampi(div_floor(alt*6,q.relief_m),0,6)
	var color:=Color(COLORS[b])
	if b==0:color=color.lerp(Color("#173742"),float(band)/7.0)
	elif b!=6:color=color.darkened(float(band)*0.025)
	return "#"+color.to_html(false)

static func label(x:float,y:float,t:String,color:String="#f1e3bf",size:int=14)->String:
	return '<text x="%.3f" y="%.3f" fill="%s" font-size="%d">%s</text>'%[x,y,color,size,t.xml_escape()]

static func svg_text(result:Dictionary)->String:
	var q:Dictionary=result.parameters;var w:int=q.width;var h:int=q.height
	var scale:=minf(790.0/float(w),510.0/float(h))
	var lines:=PackedStringArray(['<svg xmlns="http://www.w3.org/2000/svg" width="1160" height="690" viewBox="0 0 1160 690" font-family="sans-serif">',
		'<rect width="1160" height="690" fill="#1c2d2b"/>',label(28,33,"WORLD TERRAIN | "+q.id,"#f1e3bf",25),
		label(28,58,q.landform+" | seed "+str(q.seed)+" | local metres | schematic climate"),
		'<g shape-rendering="crispEdges">'])
	for z in h:
		var x:=0
		while x<w:
			var i:int=z*w+x
			var color:=color_for(result.biome_ids[i],result.height_m[i],q)
			var end:int=x+1
			while end<w and color_for(result.biome_ids[z*w+end],result.height_m[z*w+end],q)==color:end+=1
			lines.append('<rect x="%.3f" y="%.3f" width="%.3f" height="%.3f" fill="%s"/>'%[28+x*scale,84+z*scale,(end-x)*scale,scale,color])
			x=end
	lines.append("</g>")
	var shore:=PackedStringArray()
	for z in h:
		for x in w:
			var i:int=z*w+x
			if int(result.biome_ids[i])==0:continue
			var a:float=28+x*scale;var b:float=84+z*scale
			if z>0 and result.biome_ids[(z-1)*w+x]==0:shore.append("M %.3f %.3f h %.3f"%[a,b,scale])
			if z<h-1 and result.biome_ids[(z+1)*w+x]==0:shore.append("M %.3f %.3f h %.3f"%[a,b+scale,scale])
			if x>0 and result.biome_ids[z*w+x-1]==0:shore.append("M %.3f %.3f v %.3f"%[a,b,scale])
			if x<w-1 and result.biome_ids[z*w+x+1]==0:shore.append("M %.3f %.3f v %.3f"%[a+scale,b,scale])
	if not shore.is_empty():lines.append('<path d="%s" fill="none" stroke="#b8d4b4" stroke-width="0.8"/>'%" ".join(shore))
	for e in result.river_edges:
		var start:int=e[0];var dest:int=e[1]
		var ax:float=28+(float(start%w)+0.5)*scale
		var az:float=84+(float(div_floor(start,w))+0.5)*scale
		var bx:float=28+(float(dest%w)+0.5)*scale
		var bz:float=84+(float(div_floor(dest,w))+0.5)*scale
		var ribbon:float=clampf(0.9+float(e[2])/float(q.river_min_catchment)*0.18,1.0,2.6)
		lines.append('<line x1="%.3f" y1="%.3f" x2="%.3f" y2="%.3f" stroke="#205c74" stroke-width="%.2f" stroke-linecap="round"/>'%[ax,az,bx,bz,ribbon+0.6])
		lines.append('<line x1="%.3f" y1="%.3f" x2="%.3f" y2="%.3f" stroke="#73cbd6" stroke-width="%.2f" stroke-linecap="round"/>'%[ax,az,bx,bz,ribbon])
	for lock in q.height_locks:
		lines.append('<circle cx="%.3f" cy="%.3f" r="3.2" stroke="#fff0ba" stroke-width="1.1" fill="#aa6e42"/>'%[28+(float(lock.x)+0.5)*scale,84+(float(lock.z)+0.5)*scale])
	var s:Dictionary=result.summary
	lines.append(label(850,104,"GEOGRAPHY","#f1e3bf",19))
	lines.append(label(850,132,"%d × %d samples | %d m spacing"%[w,h,q.cell_m]))
	lines.append(label(850,158,"Land: %d | sea: %d"%[s.land_samples,s.sea_samples]))
	lines.append(label(850,184,"Height: %d to %d m"%[s.minimum_height_m,s.maximum_height_m]))
	lines.append(label(850,210,"Land components: %d"%s.land_components_cardinal))
	lines.append(label(850,236,"River segments: %d"%s.river_edge_count))
	lines.append(label(850,262,"Sea runoff: %d cells"%s.runoff_to_sea_cells))
	lines.append(label(850,288,"Interior runoff: %d cells"%s.runoff_to_internal_sink_cells))
	lines.append(label(850,314,"Authored height locks: %d"%s.locked_height_count))
	lines.append(label(850,350,"SCHEMATIC BIOMES","#f1e3bf",17))
	for i in BIOMES.size():
		lines.append('<rect x="850" y="%d" width="16" height="12" fill="%s"/>'%[365+i*23,COLORS[i]])
		lines.append(label(874,376+i*23,BIOMES[i].capitalize(),"#f1e3bf",13))
	lines.append('<line x1="850" y1="538" x2="866" y2="538" stroke="#73cbd6" stroke-width="2.5"/>')
	lines.append(label(874,543,"Drainage segment","#f1e3bf",13))
	lines.append('<circle cx="858" cy="560" r="3.2" stroke="#fff0ba" stroke-width="1.1" fill="#aa6e42"/>')
	lines.append(label(874,565,"Authored height lock","#f1e3bf",13))
	lines.append(label(28,625,"Rivers follow strictly lower adjacent samples. Runoff is sample count, not water volume; closed sinks remain explicit."))
	lines.append(label(28,650,"Original procedural raster. Height locks override only selected samples. No settlements, verified roads or simulated climate."))
	lines.append("</svg>")
	return "\n".join(lines)+"\n"

static func obj_text(result:Dictionary)->String:
	var q:Dictionary=result.parameters;var w:int=q.width;var h:int=q.height;var m:int=q.cell_m
	var lines:=PackedStringArray(["# World Forge terrain samples in local metres; y elevation; no water mesh or textures.","o WorldForgeTerrain"])
	for z in h:
		for x in w:lines.append("v %d %d %d"%[x*m,result.height_m[z*w+x],z*m])
	for z in range(h-1):
		for x in range(w-1):
			var a:int=z*w+x+1
			var b:int=a+1
			var c:int=a+w
			var d:int=c+1
			lines.append("f %d %d %d"%[a,c,b])
			lines.append("f %d %d %d"%[b,c,d])
	return "\n".join(lines)+"\n"

static func write_new(path:String,extension:String,body:String)->Dictionary:
	if path.get_extension().to_lower()!=extension or FileAccess.file_exists(path):return F.issue("Use a new local "+extension+" output file.")
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return F.issue("Cannot open terrain output.")
	f.store_string(body);f.flush()
	return {"ok":true} if f.get_error()==OK else F.issue("Terrain output write failed.")
