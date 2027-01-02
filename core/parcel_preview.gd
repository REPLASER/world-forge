extends RefCounted
## Bounded grid-only extension hypotheses. No inferred ownership, parcel use,
## build permission, physical access, terrain/water or economic changes.
const F=preload("res://core/forge.gd")
const PROPOSAL:="GEOMETRY_PROPOSAL"
const NO_ROUTE:="HOLD_ROAD_NETWORK_UNAVAILABLE"
const UNSUPPORTED:="HOLD_UNSUPPORTED_FOOTPRINT"
const NO_EXTENSION:="HOLD_NO_GEOMETRIC_EXTENSION"
const COMPETING:="HOLD_COMPETING_PROPOSALS"

static func pin(doc:Dictionary)->String:
	return JSON.stringify(doc,"",true,true).sha256_text()

static func cell_set(points:Array)->Dictionary:
	var result:Dictionary={}
	for p in points:result[F.as_vec(p)]=true
	return result

static func intersects(a:Dictionary,b:Dictionary)->bool:
	for cell in a:
		if b.has(cell):return true
	return false

static func reached_from_boundary(roads:Dictionary,w:int,h:int)->Dictionary:
	var seen:Dictionary={}
	var queue:Array=[]
	for p:Vector2i in roads:
		if p.x==0 or p.y==0 or p.x==w-1 or p.y==h-1:
			queue.append(p);seen[p]=true
	var index:=0
	while index<queue.size():
		var cell:Vector2i=queue[index];index+=1
		for d:Vector2i in F.CARD:
			var next:=cell+d
			if roads.has(next) and not seen.has(next):
				queue.append(next);seen[next]=true
	return seen

static func local_to_grid(row:Dictionary,u:int,v:int)->Vector2i:
	return row.anchor+row.tangent*u+row.inward*v

static func _prefer(a:Dictionary,b:Dictionary)->bool:
	if a.extra.size()!=b.extra.size():return a.extra.size()>b.extra.size()
	if a.rear!=b.rear:return a.rear>b.rear
	if a.lo+a.hi!=b.lo+b.hi:return a.lo+a.hi<b.lo+b.hi
	if a.lo!=b.lo:return a.lo<b.lo
	return a.hi<b.hi

static func _bump(reasons:Dictionary,key:String):
	reasons[key]=int(reasons.get(key,0))+1

static func _choices(row:Dictionary,grid:Dictionary)->Dictionary:
	var choices:Array=[];var rejected:Dictionary={}
	if not row.rectangular:return {"choices":choices,"rejected":{"unsupported_footprint":1}}
	var w:int=grid.w;var h:int=grid.h
	for rear in range(mini(2,int(row.depth))+1):
		for lo in range(2):
			for hi in range(2):
				if rear+lo+hi==0:continue
				if (lo==1 and not grid.reached.has(local_to_grid(row,int(row.u0)-1,-1))) or (hi==1 and not grid.reached.has(local_to_grid(row,int(row.u1)+1,-1))):
					_bump(rejected,"side_without_street_frontage");continue
				var whole:Dictionary={};var extra:Dictionary={}
				for u in range(int(row.u0)-lo,int(row.u1)+hi+1):
					for v in range(int(row.depth)+rear):
						var cell:=local_to_grid(row,u,v)
						whole[cell]=true
						if not row.footprint.has(cell):extra[cell]=true
				var outside:=false
				for cell:Vector2i in extra:
					if not F.inside(cell,w,h):outside=true;break
				if outside:_bump(rejected,"out_of_bounds");continue
				var blocked:=false
				for pair in [["building",grid.occupied],["road",grid.roads],["reserve",grid.reserve]]:
					if intersects(extra,pair[1]):
						_bump(rejected,"blocked_"+str(pair[0]));blocked=true
				if blocked:continue
				if not extra.is_empty():choices.append({"extra":extra,"whole":whole,"rear":rear,"lo":lo,"hi":hi})
	choices.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return _prefer(a,b))
	return {"choices":choices,"rejected":rejected}

static func _geometry(doc:Dictionary,kits:Dictionary)->Dictionary:
	var w:int=int(doc.width);var h:int=int(doc.height)
	var roads:=cell_set(doc.roads);var reserve:=cell_set(doc.get("reserved",[]))
	var reached:=reached_from_boundary(roads,w,h)
	var occupied:Dictionary={};var rows:Dictionary={}
	for b in doc.buildings:
		var kit:Dictionary=kits[b.kit]
		var anchor:=F.as_vec(b.door)
		var face:=F.spin(F.CARD[F.CARD_NAMES.find(kit.port[2])],int(b.turns))
		var tangent:=Vector2i(-face.y,face.x);var inward:Vector2i=-face
		var footprint:Dictionary={};var coords:Dictionary={}
		var u0:=9999;var u1:=-9999;var v1:=-9999
		for p:Vector2i in F.world_cells(kit,anchor,int(b.turns)):
			footprint[p]=true;occupied[p]=true
			var delta:=p-anchor
			var local:=Vector2i(delta.x*tangent.x+delta.y*tangent.y,delta.x*inward.x+delta.y*inward.y)
			coords[local]=true
			u0=mini(u0,local.x);u1=maxi(u1,local.x);v1=maxi(v1,local.y)
		var depth:int=v1+1
		var rectangular:bool=depth>0 and coords.size()==(u1-u0+1)*depth
		if rectangular:
			for u in range(u0,u1+1):
				for v in range(depth):
					if not coords.has(Vector2i(u,v)):rectangular=false
		rows[b.id]={"kit":b.kit,"anchor":anchor,"face":face,"tangent":tangent,"inward":inward,
			"footprint":footprint,"front_road":anchor+face,"u0":u0,"u1":u1,"depth":depth,"rectangular":rectangular}
	return {"w":w,"h":h,"roads":roads,"reserve":reserve,"reached":reached,"occupied":occupied,"rows":rows,
		"network_ok":not reached.is_empty() and reached.size()==roads.size()}

static func analyze(doc:Variant)->Dictionary:
	# Reject all malformed, disconnected or doorway-invalid source plans,
	# even if a subset could otherwise be proposed. No mutation to the input.
	var valid:=F.validate(doc)
	if not valid.ok:return valid
	var kits:Dictionary=F.checked_catalog(doc.catalog).kits
	var grid:=_geometry(doc,kits)
	var w:int=grid.w;var h:int=grid.h
	var ids:Array=grid.rows.keys();ids.sort()
	var rows:Dictionary={};var pool:Dictionary={}
	for id in ids:
		var row:Dictionary=grid.rows[id]
		var road_ok:bool=grid.network_ok and grid.reached.has(row.front_road)
		var out:Dictionary={"id":id,"kit":row.kit,"door":F.pair(row.anchor),"facing":F.pair(row.face),"front_road_cell":F.pair(row.front_road),
			"door_adjacent_to_road":grid.roads.has(row.front_road),"door_has_grid_boundary_route":road_ok,"door_has_physical_route_proof":false,
			"footprint_cells":F.ordered_cells(row.footprint,w,h),"footprint_cells_n":row.footprint.size(),
			"base_frontage_width_cells":int(row.u1)-int(row.u0)+1,"base_depth_cells":row.depth,
			"status":NO_ROUTE,"candidate_count_before_competition":0,"additional_cells":[],"proposed_envelope_cells":[],
			"additional_cells_n":0,"candidate_rejection_reasons":{}}
		if road_ok:
			var evaluated:=_choices(row,grid)
			out.status=NO_EXTENSION if row.rectangular else UNSUPPORTED
			out.candidate_count_before_competition=evaluated.choices.size()
			out.candidate_rejection_reasons=evaluated.rejected
			if not evaluated.choices.is_empty():pool[id]=evaluated.choices
		rows[id]=out
	var claimed:Dictionary={}
	# Minimize remaining option count first; stable ID breaks ties. This is
	# deterministic but is not a claimed optimum or land allocation.
	while not pool.is_empty():
		var winner:String="";var best:Array=[];var best_count:=999999
		for id:String in ids:
			if not pool.has(id):continue
			var available:Array=[]
			for option in pool[id]:
				if not intersects(option.extra,claimed):available.append(option)
			if available.size()<best_count:
				winner=id;best=available;best_count=available.size()
		var out:Dictionary=rows[winner]
		if best.is_empty():out.status=COMPETING
		else:
			var option:Dictionary=best[0]
			for cell in option.extra:claimed[cell]=true
			out.status=PROPOSAL
			out.additional_cells=F.ordered_cells(option.extra,w,h)
			out.proposed_envelope_cells=F.ordered_cells(option.whole,w,h)
			out.additional_cells_n=option.extra.size()
			out["rear_extension_rows"]=option.rear
			out["low_u_side_extension"]=option.lo
			out["high_u_side_extension"]=option.hi
		pool.erase(winner)
	var ordered:Array=[];var seen:Dictionary={};var statuses:Dictionary={};var proposed:=0;var routed:=0
	for id in ids:
		var row:Dictionary=rows[id];ordered.append(row)
		_bump(statuses,row.status)
		if row.door_has_grid_boundary_route:routed+=1
		if row.status!=PROPOSAL:
			if not row.additional_cells.is_empty() or not row.proposed_envelope_cells.is_empty():return F.issue("HOLD has geometry.")
			continue
		var extra:=cell_set(row.additional_cells)
		var envelope:=cell_set(row.proposed_envelope_cells)
		var footprint:Dictionary=grid.rows[id].footprint
		if extra.is_empty() or not row.door_has_grid_boundary_route or intersects(extra,grid.occupied) or intersects(extra,grid.roads) or intersects(extra,grid.reserve) or intersects(extra,seen) or not F.connected(envelope):
			return F.issue("Parcel preview geometric invariant failed.")
		if envelope.size()!=footprint.size()+extra.size():return F.issue("Parcel envelope mismatch.")
		for cell:Vector2i in footprint:
			if not envelope.has(cell):return F.issue("Parcel footprint mismatch.")
		for cell:Vector2i in extra:
			if not F.inside(cell,w,h) or not envelope.has(cell):return F.issue("Parcel envelope bounds mismatch.")
			seen[cell]=true
		proposed+=1
	var open_cells:int=w*h-grid.occupied.size()-grid.roads.size()-grid.reserve.size()
	var metrics:Dictionary={"reviewed_modules":ordered.size(),"source_footprint_cells":grid.occupied.size(),
		"valid_adjacent_doors":ordered.size(),"doors_with_boundary_route":routed,
		"road_cells":grid.roads.size(),"road_cells_reached_from_boundary":grid.reached.size(),"reserve_cells":grid.reserve.size(),
		"source_open_cells":open_cells,"proposal_count":proposed,"hold_count":ordered.size()-proposed,"statuses":statuses,
		"proposed_extra_cells":seen.size(),"remaining_open_cells":open_cells-seen.size(),
		"intersections_with_road_cells":0,"intersections_with_reserved_cells":0,"intersections_with_source_footprint_cells":0,
		"pairwise_proposal_conflict_cells":0,"valid_boundary_route_for_all_proposals":true if proposed>0 else null,
		"physical_access_verified":false,"separate_water_mask":"NOT_EXPOSED_BY_SOURCE"}
	return {"ok":true,"value":{"source_pin":pin(doc),"rows":ordered,"metrics":metrics}}
