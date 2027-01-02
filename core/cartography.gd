extends RefCounted
## Optional cartographic presentation of the same exported OBJ triangles.
## Rational crossings, display coordinates rounded to .001 SVG pixel.
## No new terrain samples, terrain edits, climate or physical approval.
const T=preload("res://core/terrain.gd")
const INTERVAL_M:=200
const MAX_SVG_BYTES:=12000000
const EDGES=[[0,1],[1,2],[2,0]]

static func gcd(a:int,b:int)->int:
	a=absi(a);b=absi(b)
	while b!=0:
		var rem:int=a%b;a=b;b=rem
	return a

# Points are sample-index rational XZ [x numerator, z numerator, denominator].
static func rational(x:int,z:int,d:int)->Array:
	if d<0:x=-x;z=-z;d=-d
	var divisor:int=maxi(1,gcd(gcd(x,z),d))
	return [T.div_floor(x,divisor),T.div_floor(z,divisor),T.div_floor(d,divisor)]

static func vertex(v:Array)->Array:return [v[0],v[1],1]

static func intersection(a:Array,b:Array,level:int)->Array:
	if a[2]==level:return vertex(a)
	if b[2]==level:return vertex(b)
	var d:int=int(b[2])-int(a[2]);var n:int=level-int(a[2])
	return rational(int(a[0])*d+(int(b[0])-int(a[0]))*n,int(a[1])*d+(int(b[1])-int(a[1]))*n,d)

static func point_key(p:Array)->String:return "%d,%d/%d"%p

static func segment_key(a:Array,b:Array)->String:
	var x:String=point_key(a);var y:String=point_key(b)
	return x+";"+y if x<y else y+";"+x

static func line_at(vertices:Array,level:int)->Array:
	# Entirely flat triangles have no distinct contour. Boundary-collinear
	# edges are valid and globally deduplicated; a single touching vertex is not.
	if vertices[0][2]==level and vertices[1][2]==level and vertices[2][2]==level:return []
	var points:Array=[];var seen:Dictionary={}
	for edge in EDGES:
		var a:Array=vertices[edge[0]];var b:Array=vertices[edge[1]]
		if a[2]==level and not seen.has(point_key(vertex(a))):
			points.append(vertex(a));seen[point_key(vertex(a))]=true
		if (a[2]<level and b[2]>level) or (a[2]>level and b[2]<level):
			var cut:Array=intersection(a,b,level)
			if not seen.has(point_key(cut)):points.append(cut);seen[point_key(cut)]=true
	return points if points.size()==2 else []

static func polygon_at(vertices:Array,level:int,land:bool)->Array:
	var poly:Array=[]
	for i in 3:
		var a:Array=vertices[(i+2)%3];var b:Array=vertices[i]
		var inside_a:bool=(a[2]>level)==land;var inside_b:bool=(b[2]>level)==land
		if inside_a!=inside_b:poly.append(intersection(a,b,level))
		if inside_b:poly.append(vertex(b))
	var out:Array=[]
	for p in poly:
		if out.is_empty() or out[-1]!=p:out.append(p)
	if out.size()>1 and out[0]==out[-1]:out.pop_back()
	return out if out.size()>=3 else []

static func triangle(t:Dictionary,x:int,z:int,second:bool)->Array:
	var w:int=t.parameters.width
	var a:Array=[x,z,int(t.height_m[z*w+x])]
	var b:Array=[x+1,z,int(t.height_m[z*w+x+1])]
	var c:Array=[x,z+1,int(t.height_m[(z+1)*w+x])]
	var d:Array=[x+1,z+1,int(t.height_m[(z+1)*w+x+1])]
	return [b,c,d] if second else [a,c,b]

static func map_scale(q:Dictionary)->Array:
	return [790,int(q.width)] if 790*int(q.height)<=510*int(q.width) else [510,int(q.height)]

static func coord(num:int,den:int,scale:Array,origin:int)->String:
	# Centered sample locations match existing numbered markers/paths.
	# Rational nearest millipixel; all terms bounded under safe integer range.
	var d:int=2*den*int(scale[1])
	var n:int=(2*num+den)*int(scale[0])*1000
	var millipixel:int=origin*1000+T.div_floor(2*n+d,2*d)
	return "%d.%03d"%[T.div_floor(millipixel,1000),millipixel%1000]

static func svg_point(p:Array,scale:Array)->String:
	return coord(p[0],p[2],scale,28)+" "+coord(p[1],p[2],scale,84)

static func path_polygon(poly:Array,scale:Array)->String:
	if poly.size()<3:return ""
	var parts:=PackedStringArray([])
	for p in poly:parts.append(svg_point(p,scale))
	return "M "+" L ".join(parts)+" Z"

static func path_line(line:Array,scale:Array)->String:
	return "M "+svg_point(line[0],scale)+" L "+svg_point(line[1],scale)

static func shade_at(t:Dictionary,x:int,z:int)->int:
	var q:Dictionary=t.parameters;var w:int=q.width;var h:int=q.height
	var west:int=t.height_m[z*w+maxi(0,x-1)];var east:int=t.height_m[z*w+mini(w-1,x+1)]
	var north:int=t.height_m[maxi(0,z-1)*w+x];var south:int=t.height_m[mini(h-1,z+1)*w+x]
	return clampi(T.div_floor((west-east+north-south)*25,q.relief_m),-7,7)

static func tint(t:Dictionary,vs:Array,land:bool,shade:int)->String:
	var q:Dictionary=t.parameters;var sea:int=q.sea_level_m
	var height:int=0;var count:int=0
	for v in vs:
		if (int(v[2])>sea)==land:height+=absi(int(v[2])-sea);count+=1
	var band:int=clampi(T.div_floor(height*16,maxi(1,count)*int(q.relief_m)),0,20)
	var color:Color
	if land:
		if band<3:color=Color("#d0c69a").lerp(Color("#abb98a"),float(band)/3.0)
		elif band<9:color=Color("#abb98a").lerp(Color("#74916e"),float(band-3)/6.0)
		elif band<15:color=Color("#74916e").lerp(Color("#9a9586"),float(band-9)/6.0)
		else:color=Color("#9a9586").lerp(Color("#e6e4d7"),float(band-15)/5.0)
		if shade>0:color=color.lightened(float(shade)*0.024)
		elif shade<0:color=color.darkened(float(-shade)*0.031)
	else:
		color=Color("#568b91").lerp(Color("#1f4257"),float(mini(band,16))/16.0)
	return "#"+color.to_html(false)

static func add_path(groups:Dictionary,color:String,path:String):
	if path.is_empty():return
	if not groups.has(color):groups[color]=[]
	groups[color].append(path)

static func svg_text(t:Dictionary,readable_atlas:bool=false)->String:
	var q:Dictionary=t.parameters;var w:int=q.width;var h:int=q.height;var sea:int=q.sea_level_m
	var scale:Array=map_scale(q)
	var s:float=float(scale[0])/float(scale[1])
	var water:Dictionary={};var land:Dictionary={};var coasts:Dictionary={};var contours:Dictionary={}
	var shade:Array=[]
	if not readable_atlas:
		for z in h:
			for x in w:shade.append(shade_at(t,x,z))
	for z in range(h-1):
		for x in range(w-1):
			for second in [false,true]:
				var vs:Array=triangle(t,x,z,second)
				var low:int=mini(vs[0][2],mini(vs[1][2],vs[2][2]));var high:int=maxi(vs[0][2],maxi(vs[1][2],vs[2][2]))
				var light:int=0
				if not readable_atlas:
					for v in vs:light+=int(shade[int(v[1])*w+int(v[0])])
					light=T.div_floor(light,3)
				if low<=sea:
					add_path(water,"#37566b" if readable_atlas else tint(t,vs,false,light),path_polygon(polygon_at(vs,sea,false),scale))
				if high>sea:
					add_path(land,"#d8d7be" if readable_atlas else tint(t,vs,true,light),path_polygon(polygon_at(vs,sea,true),scale))
					if low<=sea:
						var shore:Array=line_at(vs,sea)
						if not shore.is_empty():coasts[segment_key(shore[0],shore[1])]=path_line(shore,scale)
					var a:int=maxi(T.div_floor(sea,INTERVAL_M)+1,-T.div_floor(-low,INTERVAL_M))
					var b:int=T.div_floor(high,INTERVAL_M)
					for band in range(a,b+1):
						var level:int=band*INTERVAL_M
						var line:Array=line_at(vs,level)
						if line.is_empty():continue
						if not contours.has(level):contours[level]={}
						contours[level][segment_key(line[0],line[1])]=path_line(line,scale)
	var lines:=PackedStringArray(['<svg xmlns="http://www.w3.org/2000/svg" width="1160" height="690" viewBox="0 0 1160 690" font-family="sans-serif">',
		'<rect width="1160" height="690" fill="#1c2d2b"/>',T.label(28,33,("READABLE ATLAS PREVIEW | " if readable_atlas else "CARTOGRAPHIC VIEW | ")+q.id,"#f1e3bf",25),
		T.label(28,58,q.landform+" | seed "+str(q.seed)+" | same OBJ triangles | 200 m contours"),
		'<rect x="28" y="84" width="%.3f" height="%.3f" fill="#203b43"/>'%[w*s,h*s],
		'<g id="interpolated-triangle-fills" shape-rendering="geometricPrecision">'])
	for group_index in 2:
		var group:Dictionary=water if group_index==0 else land
		var group_id:String="water-triangles" if group_index==0 else "land-triangles"
		lines.append('<g id="%s">'%group_id)
		var colors:Array=group.keys();colors.sort()
		for color in colors:lines.append('<path fill="%s" stroke="%s" stroke-width="0.13" d="%s"/>'%[color,color," ".join(PackedStringArray(group[color]))])
		lines.append("</g>")
	lines.append("</g>")
	var levels:Array=contours.keys();levels.sort()
	var contour_count:int=0
	for level in levels:
		var parts:Dictionary=contours[level];var keys:Array=parts.keys();keys.sort()
		var paths:=PackedStringArray([])
		for key in keys:paths.append(parts[key])
		contour_count+=paths.size()
		if readable_atlas:lines.append('<path class="elevation-contour" data-height-m="%d" data-segments="%d" d="%s" fill="none" stroke="#526a54" stroke-opacity="1" stroke-width="1"/>'%[level,paths.size()," ".join(paths)])
		else:lines.append('<path class="elevation-contour" data-height-m="%d" data-segments="%d" d="%s" fill="none" stroke="#495e53" stroke-opacity="0.45" stroke-width="0.65"/>'%[level,paths.size()," ".join(paths)])
	var shore_keys:Array=coasts.keys();shore_keys.sort();var coast_paths:=PackedStringArray([])
	for key in shore_keys:coast_paths.append(coasts[key])
	if not coast_paths.is_empty():
		var shore_d:String=" ".join(coast_paths)
		lines.append('<path id="coast-shadow" d="%s" fill="none" stroke="#21434a" stroke-width="1.9"/>'%shore_d)
		lines.append('<path id="interpolated-coast" data-segments="%d" d="%s" fill="none" stroke="#e8d3a3" stroke-width="0.95" stroke-linejoin="round"/>'%[coast_paths.size(),shore_d])
	for e in t.river_edges:
		var start:int=e[0];var dest:int=e[1]
		var ax:float=28+(float(start%w)+0.5)*s;var az:float=84+(float(T.div_floor(start,w))+0.5)*s
		var bx:float=28+(float(dest%w)+0.5)*s;var bz:float=84+(float(T.div_floor(dest,w))+0.5)*s
		var ribbon:float=clampf(0.8+float(e[2])/float(q.river_min_catchment)*0.16,0.9,2.35)
		lines.append('<line x1="%.3f" y1="%.3f" x2="%.3f" y2="%.3f" stroke="#214c62" stroke-width="%.2f" stroke-linecap="round"/>'%[ax,az,bx,bz,ribbon+0.65])
		lines.append('<line x1="%.3f" y1="%.3f" x2="%.3f" y2="%.3f" stroke="#79c8d3" stroke-width="%.2f" stroke-linecap="round"/>'%[ax,az,bx,bz,ribbon])
	for lock in q.height_locks:
		lines.append('<circle cx="%.3f" cy="%.3f" r="3.2" stroke="#fff0ba" stroke-width="1.1" fill="#aa6e42"/>'%[28+(float(lock.x)+0.5)*s,84+(float(lock.z)+0.5)*s])
	if readable_atlas:
		# The native atlas owns its real legend and metric bar. No hidden legacy tint legend.
		lines.append("</svg>")
		var preview:String="\n".join(lines)+"\n"
		return preview if preview.to_utf8_buffer().size()<=MAX_SVG_BYTES else ""
	var summary:Dictionary=t.summary
	lines.append(T.label(850,104,"CARTOGRAPHY","#f1e3bf",19))
	lines.append(T.label(850,132,"%d × %d original samples"%[w,h]))
	lines.append(T.label(850,158,"%d m spacing; no new samples"%q.cell_m))
	lines.append(T.label(850,184,"Land: %d | sea: %d"%[summary.land_samples,summary.sea_samples]))
	lines.append(T.label(850,210,"Sea level: %d m"%sea))
	lines.append(T.label(850,236,"River segments: %d"%summary.river_edge_count))
	lines.append(T.label(850,262,"Coast pieces: %d"%coast_paths.size()))
	lines.append(T.label(850,288,"Contour pieces: %d"%contour_count))
	lines.append(T.label(850,314,"Height locks: %d"%summary.locked_height_count))
	lines.append(T.label(850,350,"HEIGHT TINT; NOT BIOMES","#f1e3bf",16))
	for i in 5:
		var palette:Array=["#568b91","#d0c69a","#abb98a","#74916e","#e6e4d7"]
		var labels:Array=["Sea depth","Near shore","Low hills","Higher terrain","Highest tint"]
		lines.append('<rect x="850" y="%d" width="16" height="12" fill="%s"/>'%[365+i*23,palette[i]])
		lines.append(T.label(874,376+i*23,labels[i],"#f1e3bf",13))
	lines.append('<line x1="850" y1="492" x2="866" y2="492" stroke="#495e53" stroke-width="1.4"/>')
	lines.append(T.label(874,497,"200 m contour","#f1e3bf",13))
	lines.append('<line x1="850" y1="518" x2="866" y2="518" stroke="#79c8d3" stroke-width="2"/>')
	lines.append(T.label(874,523,"Derived drainage","#f1e3bf",13))
	lines.append('<circle cx="858" cy="544" r="3.2" stroke="#fff0ba" fill="#aa6e42"/>')
	lines.append(T.label(874,549,"Height lock","#f1e3bf",13))
	lines.append(T.label(28,625,"Coast and contours interpolate the same OBJ triangles; rounded for display. No new height samples or edited terrain."))
	lines.append(T.label(28,650,"Schematic elevation tint and drainage; not biome survey, water volume, road approval or realistic hydrology."))
	lines.append("</svg>")
	var svg:String="\n".join(lines)+"\n"
	return svg if svg.to_utf8_buffer().size()<=MAX_SVG_BYTES else ""

