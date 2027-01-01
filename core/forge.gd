extends RefCounted
## Grid units are arbitrary; these are layout constraints, not architectural clearance.
const CARD := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const CARD_NAMES := ["N", "E", "S", "W"]
const MAX_BYTES := 2097152

static func issue(message: String) -> Dictionary:
	return {"ok": false, "error": message}

static func valid_int(v: Variant, low: int, high: int) -> bool:
	if not (v is int or v is float): return false
	return is_finite(float(v)) and v >= low and v <= high and v == int(v)

static func point(v: Variant, low: int, high: int) -> bool:
	return v is Array and v.size() == 2 and valid_int(v[0], low, high) and valid_int(v[1], low, high)

static func as_vec(p: Array) -> Vector2i:
	return Vector2i(int(p[0]), int(p[1]))

static func pair(p: Vector2i) -> Array:
	return [p.x, p.y]

static func spin(p: Vector2i, turns: int) -> Vector2i:
	match turns:
		1: return Vector2i(-p.y, p.x)
		2: return -p
		3: return Vector2i(p.y, -p.x)
	return p

static func connected(cells: Dictionary) -> bool:
	if cells.is_empty(): return false
	var todo: Array = [cells.keys()[0]]
	var seen: Dictionary = {todo[0]: true}
	var i := 0
	while i < todo.size():
		var p: Vector2i = todo[i]
		i += 1
		for d: Vector2i in CARD:
			var n := p + d
			if cells.has(n) and not seen.has(n):
				seen[n] = true
				todo.append(n)
	return seen.size() == cells.size()

static func checked_catalog(data: Variant) -> Dictionary:
	if not data is Dictionary or not data.get("schema") is String or data.get("schema") != "wf.catalog.v1" or not data.get("kits") is Array:
		return issue("Expected wf.catalog.v1 with a kits array.")
	if data.kits.is_empty() or data.kits.size() > 48: return issue("Use 1–48 kits.")
	var kits := {}
	for row in data.kits:
		if not row is Dictionary: return issue("Kit must be an object.")
		var id = row.get("id")
		if not id is String or id.length() > 32 or not id.is_valid_ascii_identifier() or kits.has(id):
			return issue("Kit id must be unique and use a short ASCII identifier.")
		if not row.get("name") is String or row.name.strip_edges().is_empty() or row.name.length() > 48:
			return issue("Invalid kit name: " + id)
		if not row.get("color") is String or row.color.length() != 7 or not row.color.begins_with("#") or not row.color.substr(1).is_valid_hex_number():
			return issue("Use #RRGGBB: " + id)
		if not valid_int(row.get("variants"), 1, 64) or not row.get("cells") is Array or row.cells.is_empty() or row.cells.size() > 64:
			return issue("Invalid variants or footprint: " + id)
		var cells := {}
		for p in row.cells:
			if not point(p, -12, 12) or cells.has(as_vec(p)): return issue("Bad or duplicate footprint cell: " + id)
			cells[as_vec(p)] = true
		if not connected(cells): return issue("Footprint not connected: " + id)
		var a = row.get("port")
		if not a is Array or a.size() != 3 or not point([a[0],a[1]], -12, 12) or not a[2] is String or not CARD_NAMES.has(a[2]):
			return issue("Invalid street door: " + id)
		var door := Vector2i(int(a[0]),int(a[1]))
		var outward: Vector2i = CARD[CARD_NAMES.find(a[2])]
		if not cells.has(door) or cells.has(door + outward): return issue("Door is not on the outside: " + id)
		kits[id] = row
	return {"ok": true, "kits": kits}

static func read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return issue("Cannot open file.")
	if f.get_length() > MAX_BYTES: return issue("File exceeds 2 MiB.")
	var json := JSON.new()
	if json.parse(f.get_as_text()) != OK:
		return issue("JSON line %d: %s" % [json.get_error_line(), json.get_error_message()])
	return {"ok": true, "value": json.data}

static func write_plan(path: String, plan: Dictionary) -> Dictionary:
	var verified := validate(plan)
	if not verified.ok: return verified
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return issue("Cannot write file.")
	f.store_string(JSON.stringify(plan, "\t", true) + "\n")
	f.flush()
	if f.get_error() != OK: return issue("Write failed.")
	return {"ok": true}

# Park–Miller: explicitly versioned and independent of engine RNG implementation.
class Stream:
	var state: int
	func _init(key: int):
		state = 1 + key % 2147483646
	func draw(limit: int) -> int:
		state = (state * 48271) % 2147483647
		return state % limit
	func shuffle(a: Array):
		for i in range(a.size() - 1, 0, -1):
			var j := draw(i + 1)
			var t = a[i]
			a[i] = a[j]
			a[j] = t

static func variant_for(key: int, id: String, anchor: Vector2i, turns: int, choices: int) -> int:
	var s := "%d|%s|%d,%d|%d" % [key,id,anchor.x,anchor.y,turns]
	return s.sha256_text().substr(0, 7).hex_to_int() % choices

static func road_network(w: int, h: int, rng: Stream) -> Dictionary:
	var road := {}
	var y := clampi(h / 2 + rng.draw(3) - 1, 3, h - 4)
	var junctions := {}
	for x in w:
		road[Vector2i(x, y)] = true
		if x > 2 and x < w - 3 and x % 5 == 0:
			var q := clampi(y + rng.draw(3) - 1, 3, h - 4)
			road[Vector2i(x, q)] = true
			y = q
		junctions[x] = y
	var sign_y := 1 if rng.draw(2) != 0 else -1
	var x := 3 + rng.draw(3)
	while x < w - 3:
		y = junctions[x]
		var end_y := h - 3 - rng.draw(2) if sign_y > 0 else 2 + rng.draw(2)
		for z in range(mini(y,end_y), maxi(y,end_y) + 1):
			road[Vector2i(x,z)] = true
		sign_y *= -1
		x += 4 + rng.draw(3)
	return road

static func world_cells(kit: Dictionary, anchor: Vector2i, turns: int) -> Array:
	var cells := []
	var port := Vector2i(int(kit.port[0]),int(kit.port[1]))
	for p in kit.cells:
		cells.append(anchor + spin(as_vec(p) - port, turns))
	return cells

static func inside(p: Vector2i, w: int, h: int) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < w and p.y < h


static func checked_reserved(data: Variant, w: int, h: int) -> Dictionary:
	if not data is Array or data.size() > w*h: return issue("Invalid reserve mask size.")
	var cells := {}
	for p in data:
		if not point(p,0,64) or not inside(as_vec(p),w,h) or cells.has(as_vec(p)):
			return issue("Invalid or duplicate reserved cell.")
		cells[as_vec(p)] = true
	return {"ok":true,"cells":cells}

static func ordered_cells(cells: Dictionary, w: int, h: int) -> Array:
	var list := []
	for y in h:
		for x in w:
			if cells.has(Vector2i(x,y)): list.append([x,y])
	return list

# Keep the largest reachable group of intended street cells. Deterministic BFS
# bridges missing portions on unreserved land; never silently crosses a mask.
static func reroute(desired: Dictionary, mask: Dictionary, w: int, h: int) -> Dictionary:
	if mask.is_empty(): return desired
	var seen := {}
	var best := []
	for a in ordered_cells(desired,w,h):
		var start := as_vec(a)
		if mask.has(start) or seen.has(start): continue
		var queue: Array[Vector2i] = [start]
		var wanted: Array[Vector2i] = []
		seen[start]=true
		var i := 0
		while i < queue.size():
			var p := queue[i]
			i += 1
			if desired.has(p): wanted.append(p)
			for d: Vector2i in CARD:
				var n := p+d
				if inside(n,w,h) and not mask.has(n) and not seen.has(n):
					seen[n]=true
					queue.append(n)
		if wanted.size() > best.size(): best=wanted
	if best.is_empty(): return {}
	var remaining := {}
	for p in best: remaining[p]=true
	var result := {}
	absorb_streets([best[0]],remaining,result)
	while not remaining.is_empty():
		var queue := result.keys()
		var prev := {}
		for p in queue: prev[p]=p
		var goal := Vector2i(-1,-1)
		var i := 0
		while i < queue.size() and goal.x < 0:
			var p: Vector2i = queue[i]
			i += 1
			for d: Vector2i in CARD:
				var n := p+d
				if not inside(n,w,h) or mask.has(n) or prev.has(n): continue
				prev[n]=p
				queue.append(n)
				if remaining.has(n):
					goal=n
					break
		if goal.x < 0: break
		var route := []
		var cursor := goal
		while not result.has(cursor):
			route.append(cursor)
			cursor=prev[cursor]
		absorb_streets(route,remaining,result)
	return result

static func absorb_streets(start: Array, remaining: Dictionary, result: Dictionary):
	var todo := []
	for p in start:
		if not result.has(p):
			result[p]=true
			remaining.erase(p)
			todo.append(p)
	var i := 0
	while i < todo.size():
		var p: Vector2i = todo[i]
		i += 1
		for d: Vector2i in CARD:
			var n := p+d
			if not remaining.has(n): continue
			remaining.erase(n)
			result[n]=true
			todo.append(n)

# Edits are transactional: validate a deep copy, never mutate input on failure.
static func editable(doc: Variant) -> Dictionary:
	var v := validate(doc)
	if not v.ok: return v
	var plan: Dictionary = doc.duplicate(true)
	if plan.schema=="wf.plan.v1":
		plan.schema="wf.plan.v2"
		plan.algorithm="street-weave-2"
		plan.reserved=[]
	return {"ok":true,"value":plan}

static func change_reserve(doc: Variant, points: Variant, reserve: bool) -> Dictionary:
	var edited := editable(doc)
	if not edited.ok: return edited
	var plan: Dictionary=edited.value
	var w := int(plan.width)
	var h := int(plan.height)
	var mask: Dictionary=checked_reserved(plan.reserved,w,h).cells
	var update := checked_reserved(points,w,h)
	if not update.ok: return update
	for p in update.cells:
		if reserve: mask[p]=true
		else: mask.erase(p)
	plan.reserved=ordered_cells(mask,w,h)
	var v := validate(plan)
	if not v.ok: return issue("Cannot change reserve: "+v.error)
	return {"ok":true,"value":plan}

static func edit_building(doc: Variant, id: String, action: String, kit_id: String = "") -> Dictionary:
	var edited := editable(doc)
	if not edited.ok: return edited
	var plan: Dictionary=edited.value
	var index := -1
	for i in plan.buildings.size():
		if plan.buildings[i].id==id:
			index=i
			break
	if index < 0: return issue("Unknown building.")
	var row: Dictionary=plan.buildings[index]
	if action=="delete":
		plan.buildings.remove_at(index)
	elif action=="rotate" or action=="replace":
		var kits: Dictionary=checked_catalog(plan.catalog).kits
		if action=="rotate":
			row.turns=(int(row.turns)+1)%4
		else:
			if not kits.has(kit_id): return issue("Unknown replacement kit.")
			# Same door and world-facing direction; change footprint only.
			var face := posmod(CARD_NAMES.find(kits[row.kit].port[2])+int(row.turns),4)
			row.kit=kit_id
			row.turns=posmod(face-CARD_NAMES.find(kits[kit_id].port[2]),4)
		row.variant=variant_for(int(plan.seed),row.kit,as_vec(row.door),int(row.turns),int(kits[row.kit].variants))
	else:
		return issue("Unknown building edit.")
	var verified:=validate(plan)
	if not verified.ok: return issue("Edit rejected: "+verified.error)
	return {"ok":true,"value":plan}

static func generate(catalog: Variant, key: int, w: int, h: int, target: int, reserved: Variant = []) -> Dictionary:
	var ck := checked_catalog(catalog)
	if not ck.ok: return ck
	if not valid_int(key,0,1000000000) or not valid_int(w,16,64) or not valid_int(h,12,48) or not valid_int(target,1,128):
		return issue("Bounds: seed 0–1e9, width 16–64, height 12–48, buildings 1–128.")
	var ck_mask := checked_reserved(reserved,w,h)
	if not ck_mask.ok: return ck_mask
	var mask: Dictionary=ck_mask.cells
	var rng := Stream.new(key)
	var roads := reroute(road_network(w,h,rng),mask,w,h)
	if roads.is_empty(): return issue("The reserve leaves no viable intended street.")
	var occupied := roads.duplicate()
	for p in mask: occupied[p]=true
	var slots := []
	var line := []
	for y in h:
		for x in w:
			var cell := Vector2i(x,y)
			if not roads.has(cell): continue
			line.append(pair(cell))
			for d: Vector2i in CARD:
				var door := cell + d
				if inside(door,w,h) and not occupied.has(door): slots.append([door,-d])
	rng.shuffle(slots)
	var buildings := []
	var ids: Array = ck.kits.keys()
	ids.sort()
	for slot in slots:
		if buildings.size() >= target: break
		var door: Vector2i = slot[0]
		if occupied.has(door): continue
		var order := ids.duplicate()
		rng.shuffle(order)
		for id: String in order:
			var kit: Dictionary = ck.kits[id]
			var turns := posmod(CARD.find(slot[1]) - CARD_NAMES.find(kit.port[2]), 4)
			var cells := world_cells(kit,door,turns)
			var fits := true
			for p: Vector2i in cells:
				if not inside(p,w,h) or occupied.has(p):
					fits = false
					break
			if not fits: continue
			for p: Vector2i in cells: occupied[p] = true
			buildings.append({"id":"B%03d" % (buildings.size()+1), "kit":id, "door":pair(door), "turns":turns, "variant":variant_for(key,id,door,turns,int(kit.variants))})
			break
	var plan := {"schema":"wf.plan.v2","algorithm":"street-weave-2","seed":key,"width":w,"height":h,"target":target,"catalog":catalog.duplicate(true),"roads":line,"reserved":ordered_cells(mask,w,h),"buildings":buildings}
	var v := validate(plan)
	if not v.ok: return v
	return {"ok":true,"value":plan}

static func validate(doc: Variant) -> Dictionary:
	if not doc is Dictionary or not doc.get("schema") is String or not doc.get("algorithm") is String:
		return issue("Expected a versioned plan.")
	var v1: bool=doc.schema=="wf.plan.v1" and doc.algorithm=="street-weave-1"
	var v2: bool=doc.schema=="wf.plan.v2" and doc.algorithm=="street-weave-2"
	var v3: bool=doc.schema=="wf.plan.v3" and doc.algorithm=="street-program-1"
	if not v1 and not v2 and not v3: return issue("Unsupported plan version.")
	if v3 and not valid_int(doc.get("attempt"),0,PROGRAM_TRIES-1):return issue("Invalid program attempt.")
	if not v3 and doc.has("program"):return issue("Program requires plan v3.")
	if v1 and doc.has("reserved"): return issue("Reserve mask requires plan v2.")
	for spec in [["width",16,64],["height",12,48],["target",1,128],["seed",0,1000000000]]:
		if not valid_int(doc.get(spec[0]),spec[1],spec[2]): return issue("Invalid " + str(spec[0]))
	var ck := checked_catalog(doc.get("catalog"))
	if not ck.ok: return ck
	var w := int(doc.width)
	var h := int(doc.height)
	var ck_mask:=checked_reserved(doc.get("reserved") if v2 or v3 else [],w,h)
	if not ck_mask.ok: return ck_mask
	var mask: Dictionary=ck_mask.cells
	var roads := {}
	if not doc.get("roads") is Array or doc.roads.size() > w*h: return issue("Invalid road count.")
	for a in doc.roads:
		if not point(a,0,64) or not inside(as_vec(a),w,h) or roads.has(as_vec(a)) or mask.has(as_vec(a)): return issue("Invalid, reserved or duplicate road.")
		roads[as_vec(a)] = true
	if not connected(roads): return issue("Street network disconnected.")
	var occupied := roads.duplicate()
	for p in mask: occupied[p]=true
	var names := {}
	if not doc.get("buildings") is Array or doc.buildings.size() > int(doc.target): return issue("Invalid building count.")
	for row in doc.buildings:
		if not row is Dictionary or not row.get("id") is String or not row.id.is_valid_ascii_identifier() or row.id.length()>48 or names.has(row.id):
			return issue("Invalid or duplicate building id.")
		if not row.get("kit") is String or not ck.kits.has(row.kit) or not point(row.get("door"),0,64) or not valid_int(row.get("turns"),0,3):
			return issue("Invalid kit, door or orientation: " + row.id)
		var kit: Dictionary = ck.kits[row.kit]
		var door := as_vec(row.door)
		var face := spin(CARD[CARD_NAMES.find(kit.port[2])], int(row.turns))
		if not roads.has(door+face): return issue("Door misses street: " + row.id)
		if not valid_int(row.get("variant"),0,int(kit.variants)-1) or int(row.variant)!=variant_for(int(doc.seed),row.kit,door,int(row.turns),int(kit.variants)):
			return issue("Invalid stable variant: " + row.id)
		for p: Vector2i in world_cells(kit,door,int(row.turns)):
			if not inside(p,w,h) or occupied.has(p): return issue("Footprint conflict: " + row.id)
			occupied[p] = true
		names[row.id] = true
	var result:={"ok":true,"buildings":names.size(),"road_cells":roads.size(),"empty_cells":w*h-occupied.size(),"reserved_cells":mask.size()}
	if v3:
		var proof:=verify_program(doc,ck.kits,roads)
		if not proof.ok:return proof
		result.program_links=proof.links
		result.program_occupied_cells=proof.occupied_building_cells
	return result


# A functional brief is a finite design-time constraint, not an economy simulator.
# Capacity counts consumers served, not units of physically produced material.
const PROGRAM_TRIES := 6

static func checked_program(data:Variant,kits:Dictionary)->Dictionary:
	if not data is Dictionary or not data.get("schema") is String or data.schema!="wf.program.v1" or not data.get("quotas") is Dictionary or not data.get("links") is Array:
		return issue("Program requires wf.program.v1, quotas and links.")
	if data.size()!=4 or not valid_int(data.get("max_occupied_cells"),1,3072):
		return issue("Program requires an integer footprint-cell budget.")
	if data.quotas.is_empty() or data.quotas.size()>16 or data.links.size()>12:
		return issue("Program supports 1-16 roles and 0-12 links.")
	var total:=0
	var area:=0
	for role in data.quotas:
		if not role is String or not kits.has(role) or not valid_int(data.quotas[role],1,64):
			return issue("Invalid or unknown program role.")
		total+=int(data.quotas[role])
		area+=int(data.quotas[role])*kits[role].cells.size()
	if total>64:return issue("Program supports up to 64 total buildings.")
	if area>int(data.max_occupied_cells):
		return issue("Program footprint budget exceeded: %d > %d cells."%[area,int(data.max_occupied_cells)])
	var resources:={}
	var incoming:={}
	var outgoing:={}
	for role in data.quotas:
		incoming[role]=[]
		outgoing[role]=[]
	for edge in data.links:
		if not edge is Dictionary or edge.size()!=5 or not edge.get("resource") is String or not edge.get("supplier") is String or not edge.get("consumer") is String:
			return issue("Invalid program link.")
		if edge.resource.length()>32 or not edge.resource.is_valid_ascii_identifier() or resources.has(edge.resource):
			return issue("Program link resource IDs must be unique ASCII identifiers.")
		if edge.supplier==edge.consumer or not data.quotas.has(edge.supplier) or not data.quotas.has(edge.consumer):
			return issue("Program link needs two distinct roles with quotas.")
		if not valid_int(edge.get("capacity"),1,64) or not valid_int(edge.get("max_steps"),0,512):
			return issue("Program link needs capacity 1-64 and road steps 0-512.")
		if int(data.quotas[edge.supplier])*int(edge.capacity)<int(data.quotas[edge.consumer]):
			return issue("Program capacity shortage: %s (%d slots for %d consumers)."%[edge.resource,int(data.quotas[edge.supplier])*int(edge.capacity),int(data.quotas[edge.consumer])])
		resources[edge.resource]=true
		incoming[edge.consumer].append(edge)
		outgoing[edge.supplier].append(edge)
	# Acyclic supplier-first order. Prefer outbound roles, then large footprints.
	var waiting: Array=data.quotas.keys()
	waiting.sort()
	var order:=[]
	while not waiting.is_empty():
		var best:=""
		var rank:=-1
		for role: String in waiting:
			var ready:=true
			for e in incoming[role]:
				if not order.has(e.supplier):ready=false;break
			if not ready:continue
			var score: int=kits[role].cells.size()+(100 if not outgoing[role].is_empty() else 0)
			if score>rank:
				best=role
				rank=score
		if best.is_empty():return issue("Program supplier graph has a cycle; this planner needs a DAG.")
		order.append(best)
		waiting.erase(best)
	return {"ok":true,"order":order,"incoming":incoming,"outgoing":outgoing,"total":total,"area":area}

static func road_distances(roads:Dictionary,start:Vector2i)->Dictionary:
	if not roads.has(start):return {}
	var dist:Dictionary={start:0}
	var queue:Array[Vector2i]=[start]
	var i:=0
	while i<queue.size():
		var p:=queue[i]
		i+=1
		for d:Vector2i in CARD:
			var n:=p+d
			if roads.has(n) and not dist.has(n):
				dist[n]=int(dist[p])+1
				queue.append(n)
	return dist

static func road_path(roads:Dictionary,start:Vector2i,goal:Vector2i)->Array:
	if not roads.has(start) or not roads.has(goal):return []
	var prev:Dictionary={start:start}
	var queue:Array[Vector2i]=[start]
	var i:=0
	while i<queue.size() and not prev.has(goal):
		var p:=queue[i]
		i+=1
		for d:Vector2i in CARD:
			var n:=p+d
			if roads.has(n) and not prev.has(n):
				prev[n]=p
				queue.append(n)
	if not prev.has(goal):return []
	var path:Array=[goal]
	var current:=goal
	while current!=start:
		current=prev[current]
		path.append(current)
	path.reverse()
	return path

static func street_of(row:Dictionary,kits:Dictionary)->Vector2i:
	var kit:Dictionary=kits[row.kit]
	return as_vec(row.door)+spin(CARD[CARD_NAMES.find(kit.port[2])],int(row.turns))

# Bipartite matching to individual supplier capacity slots. Augmenting paths
# prevent the validator from rejecting a valid assignment due to greedy ties.
static func augment(client:int,options:Array,owner:Array,seen:Dictionary)->bool:
	for slot: int in options[client]:
		if seen.has(slot):continue
		seen[slot]=true
		var previous:int=owner[slot]
		if previous<0 or augment(previous,options,owner,seen):
			owner[slot]=client
			return true
	return false

static func verify_program(doc:Dictionary,kits:Dictionary,roads:Dictionary)->Dictionary:
	var ck:=checked_program(doc.get("program"),kits)
	if not ck.ok:return ck
	if int(doc.target)!=ck.total:return issue("Program target does not equal exact role quotas.")
	var quotas:Dictionary=doc.program.quotas
	var by_role:={}
	var by_id:={}
	for role in quotas:by_role[role]=[]
	for row in doc.buildings:
		if not quotas.has(row.kit):return issue("Program contains an unrequested role: "+str(row.kit))
		by_role[row.kit].append(row.id)
		by_id[row.id]=row
	for role in quotas:
		if by_role[role].size()!=int(quotas[role]):
			return issue("Program quota mismatch: %s requires %d, found %d."%[role,int(quotas[role]),by_role[role].size()])
		by_role[role].sort()
	var links:=[]
	for edge in doc.program.links:
		var sources:Array=by_role[edge.supplier]
		var clients:Array=by_role[edge.consumer]
		var fields:={}
		var slots:=[]
		var slots_by_source:={}
		for sid in sources:
			fields[sid]=road_distances(roads,street_of(by_id[sid],kits))
			slots_by_source[sid]=[]
			for _i in mini(int(edge.capacity),clients.size()):
				slots_by_source[sid].append(slots.size())
				slots.append(sid)
		var options:=[]
		for cid in clients:
			var target:=street_of(by_id[cid],kits)
			var ranked:=[]
			for sid in sources:
				var steps:int=fields[sid].get(target,513)
				if steps<=int(edge.max_steps):ranked.append([steps,sid])
			ranked.sort_custom(func(a,b):return a[0]<b[0] or (a[0]==b[0] and a[1]<b[1]))
			var choices:=[]
			for pair_value in ranked:choices.append_array(slots_by_source[pair_value[1]])
			if choices.is_empty():
				return issue("Program route unreachable within limit: %s (%s, %d steps)." % [cid,edge.resource,int(edge.max_steps)])
			options.append(choices)
		var owners:=[]
		owners.resize(slots.size())
		owners.fill(-1)
		for ci in clients.size():
			if not augment(ci,options,owners,{}):
				return issue("Program route/capacity matching failed: "+str(edge.resource))
		var chosen:={}
		for i in owners.size():
			if int(owners[i])>=0:chosen[int(owners[i])]=slots[i]
		for ci in clients.size():
			var sid:String=chosen[ci]
			var cid:String=clients[ci]
			var steps:int=fields[sid][street_of(by_id[cid],kits)]
			links.append({"resource":edge.resource,"supplier":sid,"consumer":cid,"steps":steps,"max_steps":int(edge.max_steps),"capacity":int(edge.capacity)})
	return {"ok":true,"links":links,"occupied_building_cells":ck.area}

static func generate_program(catalog:Variant,key:int,w:int,h:int,program:Variant,reserved:Variant=[])->Dictionary:
	var ck:=checked_catalog(catalog)
	if not ck.ok:return ck
	if not valid_int(key,0,1000000000) or not valid_int(w,16,64) or not valid_int(h,12,48):
		return issue("Bounds: seed 0-1e9, width 16-64, height 12-48.")
	var brief:=checked_program(program,ck.kits)
	if not brief.ok:return brief
	var mr:=checked_reserved(reserved,w,h)
	if not mr.ok:return mr
	var mask:Dictionary=mr.cells
	if int(brief.area)>w*h-mask.size():return issue("Program exceeds unreserved site area.")
	var best_failure:="No usable street network."
	var max_placed:=-1
	for attempt in PROGRAM_TRIES:
		var rng:=Stream.new(key+attempt*104729)
		var roads:=reroute(road_network(w,h,rng),mask,w,h)
		if roads.is_empty():continue
		if int(brief.area)>w*h-mask.size()-roads.size():
			if max_placed<0:best_failure="Program exceeds free area after streets."
			continue
		var placements:=program_attempt(ck.kits,key,w,h,roads,mask,rng,program,brief)
		if not placements.ok:
			if int(placements.placed)>max_placed:
				max_placed=int(placements.placed)
				best_failure=placements.error
			continue
		var plan:={"schema":"wf.plan.v3","algorithm":"street-program-1","seed":key,"width":w,"height":h,"target":int(brief.total),"catalog":catalog.duplicate(true),"roads":ordered_cells(roads,w,h),"reserved":ordered_cells(mask,w,h),"buildings":placements.value,"program":program.duplicate(true),"attempt":attempt}
		var checked:=validate(plan)
		if checked.ok:return {"ok":true,"value":plan}
		best_failure=checked.error
	return issue("Program found no complete plan in %d bounded attempts. %s"%[PROGRAM_TRIES,best_failure])

static func program_attempt(kits:Dictionary,key:int,w:int,h:int,roads:Dictionary,mask:Dictionary,rng:Stream,program:Dictionary,brief:Dictionary)->Dictionary:
	var occupied:=roads.duplicate()
	for p in mask:occupied[p]=true
	var slots:=[]
	for a in ordered_cells(roads,w,h):
		var street:=as_vec(a)
		for d:Vector2i in CARD:
			var pos:=street+d
			if inside(pos,w,h) and not occupied.has(pos):slots.append([pos,-d])
	rng.shuffle(slots)
	var rows:=[]
	var usage:={}
	for role:String in brief.order:
		var kit:Dictionary=kits[role]
		var incoming:=[]
		for edge in brief.incoming[role]:
			var sources:=[]
			for row in rows:
				if row.kit==edge.supplier:
					sources.append({"key":str(edge.resource)+"|"+str(row.id),"field":road_distances(roads,street_of(row,kits))})
			incoming.append({"edge":edge,"sources":sources})
		for number in int(program.quotas[role]):
			var best_slot:=[]
			var best_turn:=0
			var best_cells:=[]
			var best_reservations:=[]
			var best_score:=10000000
			for slot in slots:
				var door:Vector2i=slot[0]
				if occupied.has(door):continue
				var turns:=posmod(CARD.find(slot[1])-CARD_NAMES.find(kit.port[2]),4)
				var footprint:=world_cells(kit,door,turns)
				var fits:=true
				for p:Vector2i in footprint:
					if not inside(p,w,h) or occupied.has(p):fits=false;break
				if not fits:continue
				var road:Vector2i=door+slot[1]
				var score:=0
				var source_keys:=[]
				for entry in incoming:
					var chosen:=""
					var distance:=513
					for source in entry.sources:
						var steps:int=source.field.get(road,513)
						if steps<=int(entry.edge.max_steps) and steps<distance and int(usage.get(source.key,0))<int(entry.edge.capacity):
							chosen=source.key
							distance=steps
					if chosen.is_empty():fits=false;break
					score+=distance*16
					source_keys.append(chosen)
				if not fits:continue
				# Prefer a central location for service sources when distance ties.
				if not brief.outgoing[role].is_empty():score+=absi(w-2*door.x)+absi(h-2*door.y)
				if score<best_score:
					best_score=score
					best_slot=slot
					best_turn=turns
					best_cells=footprint
					best_reservations=source_keys
			if best_slot.is_empty():
				return {"ok":false,"placed":rows.size(),"error":"Could not place %s %d/%d with footprint, route and capacity constraints."%[role,number+1,int(program.quotas[role])]}
			for p in best_cells:occupied[p]=true
			for k in best_reservations:usage[k]=int(usage.get(k,0))+1
			var door:Vector2i=best_slot[0]
			rows.append({"id":"B%03d"%(rows.size()+1),"kit":role,"door":pair(door),"turns":best_turn,"variant":variant_for(key,role,door,best_turn,int(kit.variants))})
	return {"ok":true,"value":rows}

static func detach_program(doc:Variant)->Dictionary:
	var ed:=editable(doc)
	if not ed.ok:return ed
	var p:Dictionary=ed.value
	if p.schema=="wf.plan.v3":
		p.schema="wf.plan.v2"
		p.algorithm="street-weave-2"
		p.erase("program")
		p.erase("attempt")
	return {"ok":true,"value":p}
