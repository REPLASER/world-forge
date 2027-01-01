extends SceneTree
const F=preload("res://core/forge.gd")
const S=preload("res://core/scene_export.gd")
var checks:=0
var failures:=0

func expect(condition:bool,label:String):
	checks+=1
	if not condition:
		failures+=1
		printerr("FAIL "+label)

func normalized(v: Variant) -> Variant:
	if v is float and v == int(v): return int(v)
	if v is Array:
		var a := []
		for item in v: a.append(normalized(item))
		return a
	if v is Dictionary:
		var d := {}
		for key in v: d[key] = normalized(v[key])
		return d
	return v

func _initialize():
	var r:=F.read_json("res://examples/catalog.json")
	expect(r.ok,"catalog loads")
	if not r.ok: quit(2); return
	var cat:Dictionary=r.value
	var one:=F.generate(cat,42,32,20,18)
	expect(one.ok,"default generated")
	if not one.ok: quit(2); return
	var plan:Dictionary=one.value
	expect(plan.buildings.size()==18,"default target fits")
	expect(F.validate(plan).ok,"default validates")
	expect(JSON.stringify(plan)==JSON.stringify(F.generate(cat,42,32,20,18).value),"byte stable")
	expect(JSON.stringify(plan.roads)!=JSON.stringify(F.generate(cat,43,32,20,18).value.roads),"different road geometry")
	var short:=F.generate(cat,42,32,20,8)
	expect(short.ok and short.value.buildings==plan.buildings.slice(0,8),"target growth preserves prefix")
	var shuffled:Dictionary=cat.duplicate(true)
	shuffled.kits.reverse()
	expect(F.generate(shuffled,42,32,20,18).value.buildings==plan.buildings,"catalog order independent placement")
	var fixture:=F.read_json("res://examples/seed42.json")
	expect(fixture.ok and F.validate(fixture.value).ok,"independent seed42 fixture validates")
	if fixture.ok:
		expect(plan.roads==normalized(fixture.value.roads) and plan.buildings==normalized(fixture.value.buildings),"independent road and placement oracle")
	var directions:={}
	var rotations:={}
	for key in range(32):
		var a:=F.generate(cat,key,16+key%8,12+key%7,48)
		expect(a.ok,"seed %d"%key)
		if not a.ok: continue
		var roundtrip=JSON.parse_string(JSON.stringify(a.value))
		expect(F.validate(roundtrip).ok,"serialized seed %d"%key)
		for b in a.value.buildings: rotations[int(b.turns)]=true
		for p in a.value.roads: directions[str(p)]=true
	expect(rotations.size()==4 and directions.size()>24,"rotation / roads vary")
	var cap:=F.generate(cat,17,16,12,128)
	expect(cap.ok and cap.value.buildings.size()<128 and F.validate(cap.value).ok,"no placement beyond capacity")
	var invalids:Array=[null,{},{"schema":false},{"schema":5},{"schema":[]},{"schema":"wf.plan.v1","algorithm":false},{"schema":"wf.plan.v1","algorithm":7},[1]]
	for bad in invalids: expect(not F.validate(bad).ok,"bad plan shape")
	for change in [["width",15],["height",49],["target",false],["seed",42.5],["roads",[[1,1],[4,4]]],["buildings",null]]:
		var d:=plan.duplicate(true)
		d[change[0]]=change[1]
		expect(not F.validate(d).ok,"bad "+str(change[0]))
	var duplicate:=plan.duplicate(true)
	duplicate.roads.append(duplicate.roads[0])
	expect(not F.validate(duplicate).ok,"duplicate road")
	var bbad:=plan.duplicate(true)
	bbad.buildings[1].id=bbad.buildings[0].id
	expect(not F.validate(bbad).ok,"duplicate building ID")
	bbad=plan.duplicate(true)
	bbad.buildings[1]=bbad.buildings[0].duplicate(true)
	bbad.buildings[1].id="UniqueId"
	expect(not F.validate(bbad).ok,"two footprints overlap")
	bbad=plan.duplicate(true)
	bbad.buildings[0].turns=9
	expect(not F.validate(bbad).ok,"invalid rotation")
	bbad=plan.duplicate(true)
	bbad.buildings[0].door=[-1,2]
	expect(not F.validate(bbad).ok,"door out of map")
	bbad=plan.duplicate(true)
	bbad.buildings[0].variant=63
	expect(not F.validate(bbad).ok,"variant not stable")
	var isolated:=plan.duplicate(true)
	var kit:Dictionary=F.checked_catalog(cat).kits[plan.buildings[0].kit]
	var b:Dictionary=plan.buildings[0]
	var entry:=F.as_vec(b.door)+F.spin(F.CARD[F.CARD_NAMES.find(kit.port[2])],int(b.turns))
	isolated.roads.erase(F.pair(entry))
	expect(not F.validate(isolated).ok,"detached entrance")
	for bad_catalog in [null,[],{},{"schema":false},{"schema":7},{"schema":[]},{"schema":"wf.catalog.v1","kits":false}]:
		expect(not F.checked_catalog(bad_catalog).ok,"bad catalog shape")
	for change in [["id",""],["id",false],["variants","3"],["cells",[[0,0],[3,3]]],["cells",[[0,0],[0,0]]],["cells",[[false,0]]],["port",[0,0,"E"]],["port",[0,0,false]],["color","zzzzzz"]]:
		var bad:=cat.duplicate(true)
		bad.kits[0][change[0]]=change[1]
		expect(not F.checked_catalog(bad).ok,"bad kit "+str(change[0]))
	expect(not F.generate(cat,-1,32,20,18).ok,"unsupported seed")
	verify_edits(cat)
	verify_blockout_source_api()
	verify_functional_brief()
	print("WORLD_FORGE ",checks-failures,"/",checks,"; failures=",failures)
	quit(0 if failures==0 else 2)


func verify_edits(cat:Dictionary):
	var got_replace := false
	var got_replace_reject := false
	var got_rotate := false
	var got_rotate_reject := false
	for name in ["woodlot","wetland"]:
		var fixture:=F.read_json("res://examples/"+name+".plan.json")
		expect(fixture.ok and F.validate(fixture.value).ok,"valid v2 fixture "+name)
		if not fixture.ok: continue
		var p:Dictionary=fixture.value
		var reference:=F.generate(cat,int(p.seed),int(p.width),int(p.height),int(p.target),p.reserved)
		expect(reference.ok and normalized(reference.value)==normalized(p),"v2 geometry oracle "+name)
		var reverse: Array=p.reserved.duplicate(true)
		reverse.reverse()
		var reordered:=F.generate(cat,int(p.seed),int(p.width),int(p.height),int(p.target),reverse)
		expect(reordered.ok and normalized(reordered.value)==normalized(p),"mask order independent")
		var saved := JSON.stringify(p)
		var conflict:=F.change_reserve(p,[p.roads[0]],true)
		expect(not conflict.ok and JSON.stringify(p)==saved,"reserve street rejection is atomic")
		conflict=F.change_reserve(p,[p.buildings[0].door],true)
		expect(not conflict.ok and JSON.stringify(p)==saved,"reserve door rejection is atomic")
		var free := {}
		for y in int(p.height):
			for x in int(p.width): free[Vector2i(x,y)]=true
		for q in p.roads: free.erase(F.as_vec(q))
		for q in p.reserved: free.erase(F.as_vec(q))
		var kits:Dictionary=F.checked_catalog(p.catalog).kits
		for row in p.buildings:
			for q: Vector2i in F.world_cells(kits[row.kit],F.as_vec(row.door),int(row.turns)): free.erase(q)
		expect(not free.is_empty(),"free plot exists")
		if not free.is_empty():
			var pos:=F.pair(free.keys()[0])
			var plus:=F.change_reserve(p,[pos],true)
			expect(plus.ok and plus.value.roads==p.roads and plus.value.buildings==p.buildings and F.validate(plus.value).ok,"add reserve without lost layout")
			if plus.ok:
				var minus:=F.change_reserve(plus.value,[pos],false)
				expect(minus.ok and normalized(minus.value)==normalized(p),"erase reserve roundtrip")
		var removed:=F.edit_building(p,p.buildings[0].id,"delete")
		expect(removed.ok and removed.value.buildings==p.buildings.slice(1) and removed.value.roads==p.roads and removed.value.reserved==p.reserved,"remove only selected building")
		for row in p.buildings:
			var turn:=F.edit_building(p,row.id,"rotate")
			if turn.ok:
				got_rotate=true
				expect(F.validate(turn.value).ok and turn.value.roads==p.roads and turn.value.reserved==p.reserved and turn.value.buildings.size()==p.buildings.size(),"valid rotated plan")
			else:
				got_rotate_reject=true
			for kit_id: String in kits:
				if kit_id==row.kit: continue
				var switched:=F.edit_building(p,row.id,"replace",kit_id)
				if switched.ok:
					got_replace=true
					var match_rows: Array=switched.value.buildings.filter(func(b): return b.id==row.id)
					expect(match_rows.size()==1 and match_rows[0].kit==kit_id and match_rows[0].door==row.door,"replacement keeps same entrance anchor")
					var untouched: Array=p.buildings.filter(func(b): return b.id!=row.id)
					var after_untouched: Array=switched.value.buildings.filter(func(b): return b.id!=row.id)
					expect(untouched==after_untouched and switched.value.roads==p.roads and switched.value.reserved==p.reserved and F.validate(switched.value).ok,"replace preserves other geometry")
				else:
					got_replace_reject=true
		expect(JSON.stringify(p)==saved,"all edits leave original input unchanged")
		var invalid:=p.duplicate(true)
		invalid.reserved.append(invalid.roads[0])
		expect(not F.validate(invalid).ok,"import cannot mask a road")
		invalid=p.duplicate(true)
		invalid.reserved.append(invalid.buildings[0].door)
		expect(not F.validate(invalid).ok,"import cannot mask a building")
		invalid=p.duplicate(true)
		invalid.reserved.append(invalid.reserved[0])
		expect(not F.validate(invalid).ok,"duplicate reserve")
		invalid=p.duplicate(true)
		invalid.reserved=[true]
		expect(not F.validate(invalid).ok,"malformed reserve")
	expect(got_replace and got_replace_reject,"both accepted and rejected replacements")
	expect(got_rotate_reject,"reject invalid rotation")
	var corner_catalog:={"schema":"wf.catalog.v1","kits":[{"id":"kiosk","name":"Kiosk","color":"#445566","variants":2,"cells":[[0,0]],"port":[0,0,"N"]}]}
	var corner:={"schema":"wf.plan.v2","algorithm":"street-weave-2","seed":2,"width":16,"height":12,"target":1,"catalog":corner_catalog,"roads":[[5,4],[6,4],[6,5]],"reserved":[],"buildings":[{"id":"B001","kit":"kiosk","door":[5,5],"turns":0,"variant":F.variant_for(2,"kiosk",Vector2i(5,5),0,2)}]}
	var corner_rotated:=F.edit_building(corner,"B001","rotate")
	expect(corner_rotated.ok and corner_rotated.value.buildings[0].turns==1 and F.validate(corner_rotated.value).ok and corner.buildings[0].turns==0,"90-degree turn at connected corner succeeds")
	if got_rotate: print("At least one generated layout also allows a turn.")
	var full := []
	for y in 12:
		for x in 16: full.append([x,y])
	expect(not F.generate(cat,7,16,12,9,full).ok,"whole site reserved")
	var divider := []
	for y in 12: divider.append([8,y])
	var split:=F.generate(cat,11,16,12,35,divider)
	expect(split.ok and F.validate(split.value).ok and F.validate(split.value).reserved_cells==12,"disconnected terrain chooses one connected street domain")
	var old:=F.read_json("res://examples/seed42.json")
	var migrated:=F.editable(old.value)
	expect(old.value.schema=="wf.plan.v1" and migrated.ok and migrated.value.schema=="wf.plan.v2" and migrated.value.buildings==old.value.buildings and migrated.value.roads==old.value.roads and migrated.value.reserved.is_empty(),"old plan upgrades without geometry change")

func verify_blockout_source_api():
	var fixture:=F.read_json("res://examples/woodlot.plan.json")
	expect(fixture.ok,"scene plan fixture")
	if not fixture.ok:return
	var p:Dictionary=fixture.value
	expect(not S.assemble(p,0.0).ok and not S.assemble(p,8.5).ok,"reject invalid grid scale")
	expect(not S.write_scene("unused.not-tscn",p,2.0).ok,"scene export extension")
	var broken:=p.duplicate(true)
	broken.roads.append(broken.reserved[0])
	expect(not S.assemble(broken,2.0).ok,"do not export invalid plan")
	var made:=S.assemble(p,2.5)
	expect(made.ok,"assemble validated blockout")
	if not made.ok:return
	var block:Node3D=made.value
	expect(block.get_child_count()==4 and block.get_node("Roads").get_child_count()==p.roads.size() and block.get_node("Reserve").get_child_count()==p.reserved.size() and block.get_node("Buildings").get_child_count()==p.buildings.size(),"blockout exact group counts")
	var kits:Dictionary=F.checked_catalog(p.catalog).kits
	for b in p.buildings:
		var node:Node3D=block.get_node("Buildings/"+b.id)
		var kit:Dictionary=kits[b.kit]
		var face:=F.spin(F.CARD[F.CARD_NAMES.find(kit.port[2])],int(b.turns))
		var anchor:=F.as_vec(b.door)
		var target:=S.cell_center(anchor,2.5)+Vector3(face.x,0,face.y)*1.25
		var marker:Marker3D=node.get_node("Door")
		expect((node.transform*marker.position).distance_to(target)<.0001 and marker.get_meta("street_cell")==anchor+face and node.get_meta("kit_id")==b.kit and node.get_child_count()==kit.cells.size()+1,"actual transformed doorway and kit")
	block.free()

func verify_functional_brief():
	var sample:=F.read_json("res://examples/market.plan.json")
	var prior:=F.read_json("res://examples/market.free.plan.json")
	var oracle:=F.read_json("res://examples/market.proof.json")
	expect(sample.ok and prior.ok and oracle.ok,"functional fixtures")
	if not sample.ok or not prior.ok or not oracle.ok:return
	var p:Dictionary=sample.value
	var result:=F.generate_program(p.catalog,int(p.seed),int(p.width),int(p.height),p.program,p.reserved)
	expect(result.ok and normalized(result.value)==normalized(p),"functional generation matches independent oracle")
	if not result.ok:return
	var v:=F.validate(result.value)
	expect(v.ok and v.program_links.size()==15 and int(v.program_occupied_cells)==71,"actual exact quota area and fifteen links")
	if not v.ok:return
	expect(normalized(v.program_links)==normalized(oracle.value),"actual matching equals independent capacity/route proof")
	var max_path:=0
	for edge in v.program_links:max_path=maxi(max_path,int(edge.steps))
	expect(max_path==7,"longest checked street path")
	var free:=F.generate(p.catalog,int(p.seed),int(p.width),int(p.height),int(p.target),p.reserved)
	expect(free.ok and normalized(free.value)==normalized(prior.value),"same site freely generated comparison")
	var missing_mill:=true
	for b in free.value.buildings:
		if b.kit=="mill":missing_mill=false
	expect(missing_mill,"free plan has no mill despite fifteen other roles")
	var bad:Dictionary=p.program.duplicate(true)
	bad.links[1].capacity=1
	expect(not F.generate_program(p.catalog,91,36,24,bad,p.reserved).ok,"aggregate supplier capacity refuses impossible brief")
	bad=p.program.duplicate(true);bad.max_occupied_cells=70
	expect(not F.generate_program(p.catalog,91,36,24,bad,p.reserved).ok,"footprint budget refuses impossible brief")
	bad=p.program.duplicate(true);bad.links.append({"resource":"cycle","supplier":"home","consumer":"grain_store","capacity":1,"max_steps":20})
	expect(not F.generate_program(p.catalog,91,36,24,bad,p.reserved).ok,"cycle rejected before generation")
	bad=p.program.duplicate(true);bad.quotas["mill"]=false
	expect(not F.generate_program(p.catalog,91,36,24,bad,p.reserved).ok,"malformed role count rejected")
	bad=p.program.duplicate(true);bad.links[0].max_steps=false
	expect(not F.generate_program(p.catalog,91,36,24,bad,p.reserved).ok,"malformed route limit rejected")
	var invalid:=p.duplicate(true);invalid.program.links[0].max_steps=0
	expect(not F.validate(invalid).ok,"route limit validates actual path, not Euclidean guess")
	invalid=p.duplicate(true);invalid.buildings[0].kit="home"
	expect(not F.validate(invalid).ok,"invalid role/geometry rejected")
	var full:=[]
	for y in 12:
		for x in 16:full.append([x,y])
	expect(not F.generate_program(p.catalog,91,16,12,p.program,full).ok,"impossible land mask rejected")
	var old_bytes:=JSON.stringify(p)
	expect(not F.edit_building(p,p.buildings[0].id,"delete").ok and JSON.stringify(p)==old_bytes,"quota break refused atomically")
	var detached:=F.detach_program(p)
	expect(detached.ok and detached.value.schema=="wf.plan.v2" and detached.value.buildings==p.buildings and detached.value.roads==p.roads and F.validate(detached.value).ok,"explicit detach preserves geometry")
	if detached.ok:expect(F.edit_building(detached.value,p.buildings[0].id,"delete").ok,"free mode allows removal")
	# A greedy assignment would fail here; augmenting path must move client 0.
	var owners:=[-1,-1]
	expect(F.augment(0,[[0,1],[0]],owners,{}) and F.augment(1,[[0,1],[0]],owners,{}) and owners==[1,0],"matching reassigns capacity instead of rejecting greedy trap")
	# Independent physically separated suppliers: aggregate capacity = 2, but
	# both consumers only reach one supplier. Prove actual path capacity fails.
	var small:={"schema":"wf.catalog.v1","kits":[{"id":"s","name":"Supply","color":"#556677","cells":[[0,0]],"port":[0,0,"S"],"variants":1},{"id":"c","name":"Client","color":"#997766","cells":[[0,0]],"port":[0,0,"S"],"variants":1}]}
	var roads:=[]
	for x in range(1,13):roads.append([x,5])
	var constrained:={"schema":"wf.plan.v3","algorithm":"street-program-1","seed":4,"width":16,"height":12,"target":4,"catalog":small,"roads":roads,"reserved":[],"attempt":0,"program":{"schema":"wf.program.v1","quotas":{"s":2,"c":2},"max_occupied_cells":4,"links":[{"resource":"test","supplier":"s","consumer":"c","capacity":1,"max_steps":3}]},"buildings":[{"id":"S1","kit":"s","door":[2,4],"turns":0,"variant":0},{"id":"S2","kit":"s","door":[10,4],"turns":0,"variant":0},{"id":"C1","kit":"c","door":[1,4],"turns":0,"variant":0},{"id":"C2","kit":"c","door":[3,4],"turns":0,"variant":0}]}
	var refused:=F.validate(constrained)
	expect(not refused.ok and str(refused.error).begins_with("Program route/capacity matching failed"),"capacity cannot be claimed when second supplier is too far")
	constrained.buildings[1].door=[4,4]
	var accepted:=F.validate(constrained)
	expect(accepted.ok and accepted.program_links.size()==2,"nearby second supplier satisfies both demand slots")
	var made:=S.assemble(result.value,2.0)
	expect(made.ok,"functional blockout assembles")
	if made.ok:
		var root_node:Node3D=made.value
		expect(root_node.has_meta("functional_brief") and normalized(root_node.get_meta("verified_program_links"))==normalized(v.program_links),"portable blockout carries complete verified program")
		var count:=0
		for node in root_node.get_node("Buildings").get_children():
			count+=node.get_meta("verified_program_links").size()
		expect(count==30,"each relationship appears on both endpoints")
		root_node.free()
