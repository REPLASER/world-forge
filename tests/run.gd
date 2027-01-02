extends SceneTree
const F=preload("res://core/forge.gd")
const S=preload("res://core/scene_export.gd")
const R=preload("res://core/region.gd")
const P=preload("res://core/project.gd")
const M=preload("res://core/metric.gd")
const A=preload("res://core/atlas.gd")
const G=preload("res://core/profile.gd")
const B=preload("res://core/bundle.gd")
const T=preload("res://core/terrain.gd")
const H=preload("res://core/hydrology.gd")
const K=preload("res://core/cartography.gd")
const Q=preload("res://core/siting.gd")
const C=preload("res://core/corridor.gd")
const W=preload("res://core/studio.gd")
const D=preload("res://core/adoption.gd")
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
	verify_region()
	verify_integrated_project()
	verify_mass_region_project()
	verify_metric_site()
	verify_metric_precision()
	verify_metric_provenance()
	verify_complex_reserves()
	verify_source_road_network()
	verify_atlas_bridge()
	verify_scalable_region()
	verify_game_profiles()
	verify_world_bundle()
	verify_terrain_generator()
	verify_candidate_sites()
	verify_corridor_routes()
	verify_world_studio()
	verify_author_adoption()
	verify_organic_terrain()
	verify_cartography()
	verify_hydrology()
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

func verify_region():
	var input:=F.read_json("res://examples/region.grain.json")
	var closed:=F.read_json("res://examples/region.closed.json")
	var expected:=F.read_json("res://examples/region.grain.result.json")
	var expected_closed:=F.read_json("res://examples/region.closed.result.json")
	expect(input.ok and closed.ok and expected.ok and expected_closed.ok,"regional fixtures")
	if not input.ok or not closed.ok or not expected.ok or not expected_closed.ok:return
	var a:=R.solve(input.value)
	var b:=R.solve(closed.value)
	expect(a.ok and normalized(a.value)==normalized(expected.value),"regional base matches independent oracle")
	expect(b.ok and normalized(b.value)==normalized(expected_closed.value),"closed route matches independent oracle")
	if not a.ok or not b.ok:return
	expect(a.value.conserved and a.value.route_capacity_ok and not a.value.complete,"incomplete but conserved base")
	expect(int(a.value.totals.grain.opening)==18 and int(a.value.totals.grain.remaining)==4 and int(a.value.totals.flour.produced)==7 and int(a.value.totals.bread.produced)==14,"actual staged grain flour bread")
	expect(int(a.value.totals.bread.final_consumed)==10 and int(a.value.totals.bread.unmet)==5 and int(a.value.totals.bread.remaining)==4,"explicit unmet and stranded surplus")
	expect(int(a.value.routes[0].used)==14 and int(a.value.routes[1].used)==7 and a.value.transfers.size()==2,"shared route capacity exhausted")
	expect(int(b.value.totals.flour.remaining)==7 and int(b.value.totals.bread.produced)==0 and int(b.value.totals.bread.unmet)==15 and b.value.transfers.size()==1,"closed route blocks dependent production")
	expect(R.audit(input.value,a.value).ok and R.audit(closed.value,b.value).ok,"independent replay accepts actual reports")
	var fake:Dictionary=a.value.duplicate(true)
	fake.totals.bread.produced=15
	expect(not R.audit(input.value,fake).ok,"fabricated output rejected")
	fake=a.value.duplicate(true);fake.transfers[0].amount=15
	expect(not R.audit(input.value,fake).ok,"over-capacity shipment rejected")
	fake=a.value.duplicate(true);fake.transfers[0].route=["valley"]
	expect(not R.audit(input.value,fake).ok,"disconnected path rejected")
	fake=a.value.duplicate(true);fake.transfers.remove_at(0)
	expect(not R.audit(input.value,fake).ok,"omitted feasible transfer rejected")
	fake=a.value.duplicate(true);fake.transfers.reverse()
	expect(not R.audit(input.value,fake).ok,"resource order cannot become fake temporal supply")
	fake=a.value.duplicate(true);fake.routes[0].used=13
	expect(not R.audit(input.value,fake).ok,"falsified route ledger rejected")
	fake=a.value.duplicate(true);fake.sites[2].recipes[0].actual_batches=8
	expect(not R.audit(input.value,fake).ok,"falsified recipe batch rejected")
	var malformed:Dictionary=input.value.duplicate(true)
	malformed.routes[0].capacity=true
	expect(not R.solve(malformed).ok,"bool capacity rejected")
	malformed=input.value.duplicate(true);malformed.settlements[0].stock.grain=-1
	expect(not R.solve(malformed).ok,"negative stock rejected")
	malformed=input.value.duplicate(true);malformed.settlements[1].recipes[0].output="grain"
	expect(not R.solve(malformed).ok,"recipe cycle/self conversion rejected")
	malformed=input.value.duplicate(true);malformed.routes.append({"id":"dup","a":"mill","b":"fields","length":1,"capacity":1,"enabled":true})
	expect(not R.solve(malformed).ok,"parallel undirected capacity rejected")
	# Same physical edge is shared by opposite-direction resources.
	var reverse:={"schema":"wf.region.v1","resources":["grain","bread"],"settlements":[{"id":"a","name":"A","stock":{"grain":5},"demand":{"bread":5},"recipes":[]},{"id":"b","name":"B","stock":{"bread":5},"demand":{"grain":5},"recipes":[]}],"routes":[{"id":"road","a":"a","b":"b","length":2,"capacity":5,"enabled":true}]}
	var reverse_result:=R.solve(reverse)
	expect(reverse_result.ok and reverse_result.value.totals.grain.unmet==0 and reverse_result.value.totals.bread.unmet==5 and reverse_result.value.routes[0].used==5,"opposite direction consumes same edge capacity")
	reverse.resources.reverse()
	var reprioritized:=R.solve(reverse)
	expect(reprioritized.ok and reprioritized.value.totals.bread.unmet==0 and reprioritized.value.totals.grain.unmet==5,"explicit resource priority order")
	# Transit node is not a buyer or sender merely because a shipment crosses it.
	var multi:={"schema":"wf.region.v1","resources":["salt"],"settlements":[{"id":"a","name":"A","stock":{"salt":4},"demand":{},"recipes":[]},{"id":"b","name":"B","stock":{},"demand":{},"recipes":[]},{"id":"c","name":"C","stock":{},"demand":{"salt":4},"recipes":[]}],"routes":[{"id":"ab","a":"a","b":"b","length":2,"capacity":3,"enabled":true},{"id":"bc","a":"b","b":"c","length":1,"capacity":3,"enabled":true}]}
	var trip:=R.solve(multi)
	expect(trip.ok and trip.value.transfers.size()==1 and trip.value.transfers[0].route==["ab","bc"] and trip.value.transfers[0].distance==3 and trip.value.sites[1].ledger.salt.imports==0 and trip.value.sites[1].ledger.salt.exports==0 and trip.value.totals.salt.unmet==1,"multi-edge physical route and no fake transit trade")
	var partial:Dictionary=input.value.duplicate(true)
	partial.routes[0].capacity=13
	var part:=R.solve(partial)
	expect(part.ok and part.value.totals.flour.produced==6 and part.value.sites[1].ledger.grain.remaining==1,"partial recipe batch cannot round input or output")

func verify_integrated_project():
	var input:=F.read_json("res://examples/project.open.json")
	var closed:=F.read_json("res://examples/project.closed.json")
	var expected:=F.read_json("res://examples/project.open.result.json")
	var expected_closed:=F.read_json("res://examples/project.closed.result.json")
	expect(input.ok and closed.ok and expected.ok and expected_closed.ok,"project fixtures")
	if not input.ok or not closed.ok or not expected.ok or not expected_closed.ok:return
	var a:=P.solve(input.value)
	var b:=P.solve(closed.value)
	expect(a.ok and normalized(a.value)==normalized(expected.value),"integrated open report matches independent oracle")
	expect(b.ok and normalized(b.value)==normalized(expected_closed.value),"integrated closed report matches independent oracle")
	if not a.ok or not b.ok:return
	expect(a.value.all_local_plans_generated and b.value.all_local_plans_generated and not a.value.regional_complete and not b.value.regional_complete,"valid physical planning with honest regional deficit")
	expect(a.value.region.totals.bread.unmet==5 and b.value.region.totals.bread.unmet==15,"closed route changes realized deficit")
	for i in range(3):
		var sa:Dictionary=a.value.sites[i]
		var sb:Dictionary=b.value.sites[i]
		expect(normalized(sa.plan)==normalized(sb.plan) and normalized(sa.brief)==normalized(sb.brief),"closure keeps planned site infrastructure: "+str(sa.id))
		expect(F.validate(sa.plan).ok and F.validate(sb.plan).ok,"both local program plans validate")
	var towns:Array=b.value.sites.filter(func(x):return x.id=="town")
	var town:Dictionary=towns[0]
	var bakery:Array=town.derivation.filter(func(x):return x.kit=="bakery")
	var market:Array=town.derivation.filter(func(x):return x.kit=="market")
	expect(bakery[0].planned_buildings==3 and bakery[0].operational_equivalents==0 and bakery[0].idle_building_equivalents==3 and bakery[0].realized_units==0,"closed road retains bakeries but no fake baking")
	expect(market[0].planned_buildings==2 and market[0].operational_equivalents==0,"unserved final demand retains planned market")
	expect(P.audit(input.value,a.value).ok and P.audit(closed.value,b.value).ok,"unified report replay")
	var altered:Dictionary=a.value.duplicate(true)
	altered.sites[0].derivation[1].planned_buildings=99
	expect(not P.audit(input.value,altered).ok,"fake derived requirement rejected")
	var changed:Dictionary=input.value.duplicate(true)
	for site in changed.sites:
		if site.id=="town":
			for profile in site.profiles:
				if profile.kit=="bakery":profile.capacity=4
	var changed_output:=P.solve(changed)
	expect(changed_output.ok,"capacity change generates a project")
	if changed_output.ok:
		var c:Array=changed_output.value.sites.filter(func(x):return x.id=="town")
		expect(c[0].brief.quotas.bakery==2 and c[0].planned_building_total==13 and c[0].layout_status=="planned","data-defined throughput changes count and layout")
	changed=input.value.duplicate(true)
	for site in changed.sites:
		if site.id=="fields":
			for profile in site.profiles:
				if profile.kit=="food_depot":profile.planned_units=0
	var blocked:=P.solve(changed)
	expect(blocked.ok and not blocked.value.all_local_plans_generated,"valid region report can contain blocked site")
	if blocked.ok:
		var rows:Array=blocked.value.sites.filter(func(x):return x.id=="fields")
		expect(rows[0].layout_status=="blocked" and rows[0].plan==null and not P.extract(blocked.value,"fields").ok,"no fictional supplying role or plan on missing planned dependency")
	changed=input.value.duplicate(true)
	changed.sites[0].profiles[0].kit="home"
	expect(not P.solve(changed).ok,"reject duplicate role profile/base quota")
	var extracted:=P.extract(a.value,"town")
	expect(extracted.ok and F.validate(extracted.value).ok,"extract validated functional plan")
	if extracted.ok:
		var scene:=S.assemble(extracted.value,2.0)
		expect(scene.ok,"real export API accepts extracted local plan")
		if scene.ok:
			var root_node:Node3D=scene.value
			expect(root_node.has_meta("functional_brief") and root_node.get_node("Buildings").get_child_count()==14,"extracted scene exact planned count")
			root_node.free()

func verify_mass_region_project():
	var open:=F.read_json("res://examples/region.mass.open.json")
	var closed:=F.read_json("res://examples/region.mass.closed.json")
	var expected:=F.read_json("res://examples/region.mass.open.result.json")
	var expected_closed:=F.read_json("res://examples/region.mass.closed.result.json")
	expect(open.ok and closed.ok and expected.ok and expected_closed.ok,"mass regional fixtures")
	if not open.ok or not closed.ok or not expected.ok or not expected_closed.ok:return
	var a:=R.solve(open.value)
	var b:=R.solve(closed.value)
	expect(a.ok and b.ok,"mass regional solve")
	if not a.ok or not b.ok:return
	expect(normalized(a.value)==normalized(expected.value) and normalized(b.value)==normalized(expected_closed.value),"mass regional reports match closed-form independent fixture proof")
	expect(a.value.mass_conserved and b.value.mass_conserved and a.value.conserved and b.value.conserved and a.value.route_capacity_ok and b.value.route_capacity_ok,"mass and capacity conserved")
	expect(a.value.mass_balance_g.opening_g==78 and a.value.mass_balance_g.remaining_g==38 and a.value.mass_balance_g.final_consumed_g==40 and a.value.mass_balance_g.recipe_consumed_g==108 and a.value.mass_balance_g.recipe_produced_g==108,"open explicit global gram balance")
	expect(b.value.mass_balance_g.remaining_g==78 and b.value.mass_balance_g.final_consumed_g==0 and int(b.value.mass_balance_g.recipe_produced_g)==60,"closed remaining grams retained")
	var bake:Dictionary=a.value.sites[2].recipes[0]
	expect(bake.target_batches==3 and bake.actual_batches==2 and bake.missing_batches==1 and bake.limiting_inputs==["water","fuel"],"simultaneous fuel and water shortage limits whole batches")
	expect(bake.input_deficit_g.water==6 and bake.input_deficit_g.fuel==3 and bake.input_deficit_g.meal==0,"limiting amounts are per input")
	expect(a.value.totals.bread.final_consumed==40 and a.value.totals.bread.unmet==20 and a.value.totals.meal.remaining==15,"actual bread deficit and retained meal")
	expect(a.value.totals.bran.remaining==12 and a.value.totals.trim.remaining==3 and a.value.totals.vapor.remaining==2 and a.value.totals.spent_fuel.remaining==6,"all coproducts and residues present")
	expect(a.value.routes[0].used==60 and a.value.routes[1].used==45 and b.value.routes[1].used==0,"shared route gram limits")
	expect(b.value.totals.meal.remaining==45 and b.value.totals.bread.unmet==60 and b.value.sites[2].recipes[0].actual_batches==0 and b.value.sites[2].recipes[0].limiting_inputs==["meal"],"closed road cannot create a batch")
	expect(R.audit(open.value,a.value).ok and R.audit(closed.value,b.value).ok,"mass replay accepts exact reports")
	var altered:Dictionary=a.value.duplicate(true)
	altered.sites[2].recipes[0].output_produced_g.vapor=0
	expect(not R.audit(open.value,altered).ok,"tampered waste rejected")
	altered=a.value.duplicate(true);altered.sites[2].recipes[0].input_consumed_g.fuel=5
	expect(not R.audit(open.value,altered).ok,"tampered input rejected")
	altered=a.value.duplicate(true);altered.mass_balance_g.remaining_g=37
	expect(not R.audit(open.value,altered).ok,"tampered total mass rejected")
	altered=a.value.duplicate(true);altered.sites[2].recipes[0].input_deficit_g.water=0
	expect(not R.audit(open.value,altered).ok,"tampered shortage rejected")
	altered=a.value.duplicate(true);altered.transfers[1].amount=46
	expect(not R.audit(open.value,altered).ok,"tampered shared route capacity rejected")
	altered=a.value.duplicate(true);altered.transfers.remove_at(1)
	expect(not R.audit(open.value,altered).ok,"omitted feasible delivery rejected")
	var test:Dictionary=open.value.duplicate(true)
	test.settlements[2].stock.water=18;test.settlements[2].stock.fuel=9
	var enough:=R.solve(test)
	expect(enough.ok and enough.value.complete and enough.value.mass_conserved and enough.value.totals.bread.unmet==0 and enough.value.sites[2].recipes[0].actual_batches==3,"adequate supplies deliver all three whole batches")
	test=open.value.duplicate(true);test.settlements[2].stock.water=0
	var none:=R.solve(test)
	expect(none.ok and none.value.mass_conserved and none.value.sites[2].recipes[0].actual_batches==0 and none.value.totals.meal.remaining==45 and none.value.totals.fuel.remaining==6,"no partial debit when any required input is absent")
	test=open.value.duplicate(true);test.routes[1].capacity=44
	var narrow:=R.solve(test)
	expect(narrow.ok and narrow.value.mass_conserved and narrow.value.sites[1].ledger.meal.remaining==1 and narrow.value.sites[2].ledger.meal.remaining==14 and narrow.value.sites[2].recipes[0].actual_batches==2,"non-divisible delivery retains both residues")
	test=open.value.duplicate(true);test.settlements[2].recipes[0].inputs_g.water=5.5
	expect(not R.solve(test).ok,"fractional gram rejected")
	test=open.value.duplicate(true);test.settlements[2].recipes[0].inputs_g.water=0
	expect(not R.solve(test).ok,"zero recipe input rejected")
	test=open.value.duplicate(true);test.settlements[2].recipes[0].outputs_g.vapor=-1
	expect(not R.solve(test).ok,"negative output rejected")
	test=open.value.duplicate(true);test.settlements[2].recipes[0].outputs_g.bread=21
	expect(not R.solve(test).ok,"nonconserved mass recipe rejected")
	test=open.value.duplicate(true);test.settlements[2].recipes[0].inputs_g["unknown"]=1
	expect(not R.solve(test).ok,"unknown resource rejected")
	test=open.value.duplicate(true);test.settlements[2].recipes[0].outputs_g.erase("bread");test.settlements[2].recipes[0].outputs_g["grain"]=20
	expect(not R.solve(test).ok,"backward or cyclic recipe rejected")
	test=open.value.duplicate(true);test.settlements[2].recipes[0].outputs_g.erase("bread");test.settlements[2].recipes[0].outputs_g["meal"]=20
	expect(not R.solve(test).ok,"self-output cycle rejected")
	test=open.value.duplicate(true);test.settlements[2].recipes.append(test.settlements[2].recipes[0].duplicate(true))
	expect(not R.solve(test).ok,"duplicate recipe id rejected")
	test=open.value.duplicate(true);test.settlements[2].recipes[0].max_batches=true
	expect(not R.solve(test).ok,"boolean batch count rejected")
	test=open.value.duplicate(true);test.settlements[2].recipes[0].inputs_g={"meal":1000000,"fuel":1};test.settlements[2].recipes[0].outputs_g={"bread":1000000,"vapor":1}
	expect(not R.solve(test).ok,"whole batch gram bound rejected")
	test=open.value.duplicate(true);test.quantity_unit="kg"
	expect(not R.solve(test).ok,"mixed or unknown unit rejected")
	test=open.value.duplicate(true);test.period=""
	expect(not R.solve(test).ok,"planning interval required")
	test=open.value.duplicate(true);test.settlements[2].recipes[0].inputs_g.water=true
	expect(not R.solve(test).ok,"boolean gram amount rejected")
	var reverse:Dictionary={"schema":"wf.region.v2","quantity_unit":"g","period":"test","resources":["grain","bread"],"settlements":[{"id":"a","name":"A","stock":{"grain":5},"demand":{"bread":5},"recipes":[]},{"id":"b","name":"B","stock":{"bread":5},"demand":{"grain":5},"recipes":[]}],"routes":[{"id":"road","a":"a","b":"b","length":2,"capacity":5,"enabled":true}]}
	var shared:=R.solve(reverse)
	expect(shared.ok and shared.value.mass_conserved and shared.value.totals.grain.unmet==0 and shared.value.totals.bread.unmet==5 and shared.value.routes[0].used==5,"opposite-direction goods share gram carrying capacity")
	var ps:=F.read_json("res://examples/project.mass.open.json")
	var pc:=F.read_json("res://examples/project.mass.closed.json")
	var pe:=F.read_json("res://examples/project.mass.open.result.json")
	var pce:=F.read_json("res://examples/project.mass.closed.result.json")
	expect(ps.ok and pc.ok and pe.ok and pce.ok,"mass project fixtures")
	if not ps.ok or not pc.ok or not pe.ok or not pce.ok:return
	var pa:=P.solve(ps.value)
	var pb:=P.solve(pc.value)
	expect(pa.ok and pb.ok,"mass project solves")
	if not pa.ok or not pb.ok:return
	expect(normalized(pa.value)==normalized(pe.value) and normalized(pb.value)==normalized(pce.value),"integrated mass projects match independent proof and layouts")
	expect(P.audit(ps.value,pa.value).ok and P.audit(pc.value,pb.value).ok,"mass project replay")
	expect(pa.value.all_local_plans_generated and pb.value.all_local_plans_generated,"mass recipes derive valid planned layouts")
	for i in range(3):
		expect(normalized(pa.value.sites[i].plan)==normalized(pb.value.sites[i].plan) and normalized(pa.value.sites[i].brief)==normalized(pb.value.sites[i].brief),"closures preserve planned mass project layouts")
	var town_open:Dictionary=pa.value.sites[2]
	var town_closed:Dictionary=pb.value.sites[2]
	var open_bakery:Array=town_open.derivation.filter(func(row):return row.kit=="bakery")
	var closed_bakery:Array=town_closed.derivation.filter(func(row):return row.kit=="bakery")
	expect(open_bakery[0].planned_buildings==3 and open_bakery[0].operational_equivalents==2 and closed_bakery[0].planned_buildings==3 and closed_bakery[0].operational_equivalents==0,"planned bakeries persist while actual equivalents decrease")
	var plan:=P.extract(pa.value,"town")
	expect(plan.ok and F.validate(plan.value).ok,"mass project validated local extraction")
	if plan.ok:
		var scene:=S.assemble(plan.value,2.0)
		expect(scene.ok,"mass project portable scene assembly")
		if scene.ok:
			var block:Node3D=scene.value
			expect(block.get_node("Buildings").get_child_count()==15,"mass town actual blockout count")
			block.free()

func metric_code(report:Dictionary,code:String)->bool:
	for d in report.diagnostics:
		if d.code==code:return true
	return false

func verify_metric_site():
	var good:=M.read_source("res://examples/metric.existing.json")
	var bad:=M.read_source("res://examples/metric.conflicts.json")
	expect(good.ok and bad.ok,"metric source byte hashes")
	if not good.ok or not bad.ok:return
	var original:String=JSON.stringify(good.data)
	var a:=M.analyze(good.data,good.sha256)
	var b:=M.analyze(bad.data,bad.sha256)
	expect(a.ok and b.ok,"metric fixtures accepted as source shapes")
	if not a.ok or not b.ok:return
	expect(a.value.source_sha256==good.sha256 and a.value.source_modified==false and JSON.stringify(good.data)==original,"raw metric source unchanged")
	expect(a.value.status=="HOLD" and a.value.errors==0 and a.value.holds==2 and a.value.physical_or_service_authority==false,"valid design geometry but planned home gap")
	expect(a.value.roads.size()==3 and a.value.roads[0].length_m==16.0 and a.value.roads[1].length_m==20.0 and a.value.roads[2].length_m==17.0,"metric roads precisely remeasured")
	expect(a.value.buildings.size()==3 and a.value.buildings[0].id=="store_01" and a.value.buildings[0].approach_length_m==2.0 and a.value.buildings[1].approach_length_m==3.0 and a.value.buildings[2].approach_length_m==2.0,"existing exact IDs and approach lengths")
	expect(a.value.buildings[0].status=="CONNECTED" and a.value.buildings[1].status=="CONNECTED" and a.value.buildings[2].status=="CONNECTED","all three declared doors have entry-connected design access")
	var homes:Array=a.value.roles.filter(func(x):return x.role=="home")
	expect(homes[0].planned==2 and homes[0].existing_declared==1 and homes[0].connected_design==1 and homes[0].count_gap==1 and homes[0].access_gap==1,"planned vs existing and design connected count, no new building")
	expect(b.value.status=="CONFLICT" and b.value.errors>0 and b.value.holds>0,"conflicted metric source reports diagnostics rather than generating replacement")
	for code in ["BUILDING_OVERLAP","BUILDING_RESERVED","ROAD_RESERVED","DOOR_OFF_FOOTPRINT","ACCESS_START_MISMATCH","ROAD_DISCONNECTED","ACCESS_ROAD_UNAVAILABLE","DOOR_UNKNOWN","ACCESS_UNKNOWN","ROLE_TARGET_UNKNOWN","ROLE_ACCESS_GAP"]:
		expect(metric_code(b.value,code),"actual expected metric conflict/hold "+code)
	homes=b.value.roles.filter(func(x):return x.role=="home")
	expect(homes[0].planned==2 and homes[0].existing_declared==2 and homes[0].connected_design==0 and homes[0].count_gap==0 and homes[0].access_gap==2,"added declared footprint meets count but no fake connected access")
	var stores:Array=b.value.roles.filter(func(x):return x.role=="warehouse")
	expect(stores[0].planned==1 and stores[0].existing_declared==2 and stores[0].connected_design==0 and stores[0].extra_declared==1,"overlap shows excess and unavailable service geometry")
	expect(M.audit(good.data,good.sha256,a.value).ok and M.audit(bad.data,bad.sha256,b.value).ok,"metric report exact deterministic replay")
	var fake:Dictionary=a.value.duplicate(true)
	fake.roles[1].existing_declared=2
	expect(not M.audit(good.data,good.sha256,fake).ok,"tampered metric role count rejected")
	fake=a.value.duplicate(true);fake.buildings[0].door_xz=[9,7]
	expect(not M.audit(good.data,good.sha256,fake).ok,"tampered door report rejected")
	fake=a.value.duplicate(true);fake.source_sha256="0".repeat(64)
	expect(not M.audit(good.data,good.sha256,fake).ok,"tampered source hash rejected")
	var test:Dictionary=good.data.duplicate(true)
	test.roads[0].points_xz[0]=[3,10]
	var altered:=M.analyze(test,good.sha256)
	expect(altered.ok and metric_code(altered.value,"ROAD_ENDPOINT_MISMATCH"),"road endpoint is verified rather than snapped")
	test=good.data.duplicate(true);test.buildings[0].access.anchor_xz=[9,11];test.buildings[0].access.path_xz[-1]=[9,11]
	altered=M.analyze(test,good.sha256)
	expect(altered.ok and metric_code(altered.value,"ANCHOR_OFF_ROAD"),"approach anchor checked against named road")
	test=good.data.duplicate(true);test.buildings[0].access.path_xz=[[9,8],[14,14],[9,10]]
	altered=M.analyze(test,good.sha256)
	expect(altered.ok and metric_code(altered.value,"ACCESS_CROSSES_FOOTPRINT"),"path crossing another footprint rejected")
	test=good.data.duplicate(true);test.roads[0].width_m=6
	altered=M.analyze(test,good.sha256)
	expect(altered.ok and metric_code(altered.value,"ROAD_BUILDING_OVERLAP"),"road width corridor, not only centerline, checked")
	test=good.data.duplicate(true);test.entry_nodes=[]
	altered=M.analyze(test,good.sha256)
	expect(altered.ok and metric_code(altered.value,"ENTRY_UNKNOWN") and altered.value.buildings[0].status=="HOLD","missing source entry is not fabricated reachability")
	test=good.data.duplicate(true);test.buildings[0].footprint_xz=[[6,3],[12,8],[6,8],[12,3]]
	expect(not M.analyze(test,good.sha256).ok,"self-intersecting footprint rejected")
	test=good.data.duplicate(true);test.buildings[0].id=test.buildings[1].id
	expect(not M.analyze(test,good.sha256).ok,"duplicate stable ID rejected")
	test=good.data.duplicate(true);test.coordinate_unit="cm"
	expect(not M.analyze(test,good.sha256).ok,"wrong coordinate unit rejected")
	test=good.data.duplicate(true);test.buildings[0].access.road="invented"
	expect(not M.analyze(test,good.sha256).ok,"unknown access road rejected")
	test=good.data.duplicate(true);test.planned_roles.home=true
	expect(not M.analyze(test,good.sha256).ok,"boolean role count rejected")
	test=good.data.duplicate(true);test.buildings[0].id="source:warehouse/1"
	altered=M.analyze(test,good.sha256)
	expect(altered.ok and altered.value.buildings[0].id=="source:warehouse/1","qualified original IDs preserved")

func verify_metric_precision():
	var source:=M.read_source("res://examples/metric.fractional.json")
	expect(source.ok,"fractional source bytes and SHA")
	if not source.ok:return
	var result:=M.analyze(source.data,source.sha256)
	expect(result.ok and result.value.status=="HOLD" and result.value.errors==0,"fractional geometry accepted with existing role gap")
	if not result.ok:return
	var before:Dictionary=result.value
	var legacy:Variant=JSON.parse_string(JSON.stringify(before,"",true,false))
	expect(not M.audit(source.data,source.sha256,legacy).ok,"legacy default JSON precision reproduces exact replay defect")
	var serialized:=M.report_text(before)
	var restored:Variant=JSON.parse_string(serialized)
	expect(M.audit(source.data,source.sha256,restored).ok,"lossless metric JSON roundtrip exactly replays")
	expect(serialized==M.report_text(M.analyze(source.data,source.sha256).value),"metric report serialization deterministic")
	expect(restored.buildings[0].door_xz==source.data.buildings[0].door_xz and restored.source_sha256==source.sha256,"fractional source coordinate and byte hash unchanged")
	var changed:Dictionary=restored.duplicate(true)
	changed.buildings[0].approach_length_m=float(changed.buildings[0].approach_length_m)+0.000000000001
	expect(not M.audit(source.data,source.sha256,changed).ok,"tiny changed measurement is still rejected by exact equality")
	changed=restored.duplicate(true)
	changed.buildings[0].door_xz[0]=float(changed.buildings[0].door_xz[0])+0.000000000001
	expect(not M.audit(source.data,source.sha256,changed).ok,"tiny changed source door remains rejected")
	changed=restored.duplicate(true);changed.source_sha256="0".repeat(64)
	expect(not M.audit(source.data,source.sha256,changed).ok,"wrong byte hash remains rejected")

func verify_metric_provenance():
	var src:=M.read_source("res://examples/metric.provenance.json")
	expect(src.ok,"opt-in metric provenance fixture")
	if not src.ok:return
	var original:=JSON.stringify(src.data,"",true,true)
	var a:=M.analyze(src.data,src.sha256)
	expect(a.ok and a.value.schema=="wf.metric_site.result.v2","opt-in metric v2 result")
	if not a.ok:return
	expect(a.value.status=="HOLD" and a.value.errors==0 and a.value.physical_or_service_authority==false,"all design facts retained yet physical authority HOLD")
	expect(a.value.source_sha256==src.sha256 and JSON.stringify(src.data,"",true,true)==original,"v2 exact immutable source")
	var w:Dictionary=a.value.buildings[0]
	var b:Dictionary=a.value.buildings[1]
	var h:Dictionary=a.value.buildings[2]
	# Godot JSON parses all number tokens as FLOAT; Array recursive equality
	# is type-sensitive. Only normalize integral numeric representation for
	# this literal comparison; keep exact source and semantic assertions.
	print("METRIC_PROVENANCE_DIAGNOSTIC ",JSON.stringify({"threshold_xz":w.threshold_xz,"variant_types":[typeof(w.threshold_xz[0]),typeof(w.threshold_xz[1])],"untyped_literal_types":[TYPE_INT,TYPE_FLOAT],"raw_literal_equal":w.threshold_xz==[9,8.5],"threshold_status":w.threshold_status,"boundary_door_xz":w.boundary_door_xz,"boundary_door_status":w.boundary_door_status,"approach_status":w.approach_status},"",true,true))
	expect(typeof(w.threshold_xz[0])==TYPE_FLOAT and typeof(w.threshold_xz[1])==TYPE_FLOAT,"source threshold number types are JSON floats")
	expect(not (w.threshold_xz==[9,8.5]),"legacy mixed numeric Variant array assertion is type-sensitive")
	expect(normalized(w.threshold_xz)==normalized([9,8.5]) and w.threshold_xz==src.data.buildings[0].threshold_xz,"threshold coordinates numerically exact and identical to JSON source")
	expect(w.threshold_status=="DECLARED_OFF_BOUNDARY","off-boundary source threshold recognized without error")
	expect(w.boundary_door_xz==null and w.boundary_door_status=="HOLD_UNKNOWN","unknown boundary door remains distinct")
	expect(w.approach_status=="CONNECTED_DESIGN" and w.approach_geometry_connected,"explicit named threshold approach remains design connected")
	expect(w.physical_evidence_status=="HOLD_NO_EVIDENCE" and not w.physical_access_verified,"approach not physical verification")
	expect(b.threshold_status=="DECLARED_OFF_BOUNDARY" and b.boundary_door_status=="ALIGNED_DESIGN" and b.threshold_door_link_status=="HOLD_DISTINCT_POINTS_NO_LINK" and b.approach_status=="CONNECTED_DESIGN","declared boundary door and threshold independent; no connector inferred")
	expect(b.physical_evidence_status=="PROVIDED_UNVERIFIED" and b.physical_access_evidence.id=="demo_observation_reference" and not b.physical_access_verified,"supplied external observation reference retained, not verified")
	expect(h.threshold_status=="DECLARED_ON_BOUNDARY" and h.boundary_door_status=="HOLD_UNKNOWN" and h.approach_geometry_connected and h.approach_status=="HOLD_CANDIDATE_ONLY","threshold on boundary is not an explicitly declared door; candidate road not declared binding")
	var hr:Array=a.value.roles.filter(func(x):return x.role=="home")
	var br:Array=a.value.roles.filter(func(x):return x.role=="bakery")
	expect(hr[0].planned==2 and hr[0].existing_declared==1 and hr[0].geometric_approaches_connected==1 and hr[0].named_approaches_connected==0 and hr[0].aligned_design_boundary_doors==0 and hr[0].physical_access_verified==0,"geometry candidates and named approach counts remain separate")
	expect(br[0].physical_evidence_supplied==1 and br[0].physical_access_verified==0 and br[0].aligned_design_boundary_doors==1,"reference counts cannot become physical proof")
	for code in ["BOUNDARY_DOOR_UNKNOWN","PHYSICAL_EVIDENCE_UNKNOWN","PHYSICAL_EVIDENCE_NOT_VERIFIED","THRESHOLD_DOOR_LINK_UNKNOWN","ROAD_BINDING_CANDIDATE_ONLY","ROLE_BOUNDARY_DOOR_GAP","ROLE_NAMED_APPROACH_GAP"]:
		expect(metric_code(a.value,code),"explicit provenance HOLD "+code)
	expect(not metric_code(a.value,"DOOR_OFF_FOOTPRINT"),"source threshold never treated as v1 footprint door")
	var serialized:=M.report_text(a.value)
	expect(M.audit(src.data,src.sha256,JSON.parse_string(serialized)).ok,"v2 lossless report roundtrip")
	var tampered:Dictionary=a.value.duplicate(true)
	tampered.buildings[1].physical_access_verified=true
	expect(not M.audit(src.data,src.sha256,tampered).ok,"forged physical verification rejected")
	tampered=a.value.duplicate(true);tampered.buildings[1].physical_access_evidence.sha256="0".repeat(64)
	expect(not M.audit(src.data,src.sha256,tampered).ok,"tampered evidence reference hash rejected")
	tampered=a.value.duplicate(true);tampered.buildings[0].threshold_xz[1]=8.0
	expect(not M.audit(src.data,src.sha256,tampered).ok,"tampered threshold rejected")
	tampered=a.value.duplicate(true);tampered.source_sha256="0".repeat(64)
	expect(not M.audit(src.data,src.sha256,tampered).ok,"tampered source SHA rejected")
	var changed:Dictionary=src.data.duplicate(true)
	changed.buildings[1].boundary_door_xz=[14,14]
	var bad:=M.analyze(changed,src.sha256)
	expect(bad.ok and bad.value.status=="CONFLICT" and metric_code(bad.value,"BOUNDARY_DOOR_OFF_FOOTPRINT") and bad.value.buildings[1].approach_status=="CONNECTED_DESIGN","real declared boundary-door conflict separated from valid threshold approach")
	changed=src.data.duplicate(true);changed.buildings[0].threshold_xz=null;changed.buildings[0].threshold_ref=null
	bad=M.analyze(changed,src.sha256)
	expect(bad.ok and bad.value.buildings[0].approach_status=="HOLD_UNKNOWN" and not bad.value.buildings[0].approach_geometry_connected and metric_code(bad.value,"THRESHOLD_UNKNOWN"),"unknown threshold prevents claimed approach start")
	changed=src.data.duplicate(true);changed.buildings[1].physical_access_evidence.sha256="not-a-hash"
	expect(not M.analyze(changed,src.sha256).ok,"invalid evidence digest is malformed input")
	changed=src.data.duplicate(true);changed.buildings[1].physical_access_evidence.verified=true
	expect(not M.analyze(changed,src.sha256).ok,"source cannot inject verification flag")
	changed=src.data.duplicate(true);changed.buildings[2].access.binding="VERIFIED_PHYSICAL"
	expect(not M.analyze(changed,src.sha256).ok,"unsupported binding authority rejected")
	changed=src.data.duplicate(true);changed.buildings[2].boundary_door_xz=changed.buildings[2].threshold_xz.duplicate(true);changed.buildings[2].boundary_door_ref="design:home_01/boundary"
	bad=M.analyze(changed,src.sha256)
	expect(bad.ok and bad.value.buildings[2].threshold_door_link_status=="COLOCATED_DESIGN_ONLY" and not bad.value.buildings[2].physical_access_verified,"co-located design points still not physical access")

func closed_rect(x0:float,z0:float,x1:float,z1:float)->Array:
	return [[x0,z0],[x1,z0],[x1,z1],[x0,z1],[x0,z0]]

func open_rect(x0:float,z0:float,x1:float,z1:float)->Array:
	return closed_rect(x0,z0,x1,z1).slice(0,4)

func verify_complex_reserves():
	var src:=M.read_source("res://examples/metric.complex_reserves.json")
	expect(src.ok,"v3 complex reserve synthetic fixture loads")
	if not src.ok:return
	var original:=JSON.stringify(src.data,"",true,true)
	var a:=M.analyze(src.data,src.sha256)
	expect(a.ok,"v3 two closed holes and independent components accepted")
	if not a.ok:return
	expect(a.value.schema=="wf.metric_site.result.v3" and a.value.status=="HOLD" and a.value.errors==0 and a.value.holds==2,"v3 hole/gap design clear but physical proof remains HOLD")
	expect(a.value.reserve_geometry_parsed==src.data.reserved and a.value.source_sha256==src.sha256 and JSON.stringify(src.data,"",true,true)==original,"full original ring arrays/order/closing vertices immutable")
	expect(a.value.reserve_geometry_parsed[0].geometry_xz.coordinates.size()==3 and a.value.reserve_geometry_parsed[1].geometry_xz.coordinates.size()==2,"both holes and two islands retained")
	for row in a.value.buildings:
		expect(row.approach_status=="CONNECTED_DESIGN" and row.approach_geometry_connected and row.boundary_door_status=="ALIGNED_DESIGN" and not row.physical_access_verified,"inside hole or between reserve components: design approach only")
	for row in a.value.roads:expect(row.status=="CONNECTED","road corridor entirely within hole or outside reserve")
	expect(a.value.physical_or_service_authority==false and not a.value.source_modified,"v3 never grants authority or edits source")
	var parsed:Variant=JSON.parse_string(M.report_text(a.value))
	expect(M.audit(src.data,src.sha256,parsed).ok,"exact v3 report replay full precision")
	expect(a.value.source_fidelity=="PARSED_ONLY_NO_ORIGINAL_BYTES" and not a.value.has("source_document_base64"),"pure v3 analysis explicitly lacks original-byte evidence")
	var file_backed:=M.analyze_source(src)
	expect(file_backed.ok,"file-backed v3 report carries original byte evidence")
	if not file_backed.ok:return
	var raw:PackedByteArray=src.raw_bytes
	var exact_report:Dictionary=file_backed.value
	expect(raw.get_string_from_utf8().contains("27.635074545576698") and raw.get_string_from_utf8().contains("35.263599816199398"),"neutral original fractional lexemes kept unmodified")
	expect(exact_report.source_fidelity=="ORIGINAL_SOURCE_BYTES_EMBEDDED_BASE64" and exact_report.source_document_bytes==raw.size(),"file report exact raw-byte provenance labelled")
	expect(Marshalls.base64_to_raw(exact_report.source_document_base64)==raw and M.digest(raw)==src.sha256,"decoded source exactly original raw bytes and hash")
	expect(exact_report.reserve_geometry_parsed==src.data.reserved and exact_report.reserve_geometry_parsed==a.value.reserve_geometry_parsed,"computational geometry remains separately parsed")
	var replay_bytes:=M.report_text(exact_report).to_utf8_buffer()
	var replay:Variant=JSON.parse_string(replay_bytes.get_string_from_utf8())
	expect(M.audit_source(src,replay,replay_bytes).ok,"actual source-byte plus parsed geometry audit succeeds")
	expect(not M.audit_source(src,parsed).ok,"parsed-only report cannot pass original-byte file audit")
	expect(not M.audit(src.data,src.sha256,replay).ok,"pure parsed audit cannot authenticate original-byte evidence")
	var encoded:String=exact_report.source_document_base64
	var evidence_tamper:Dictionary=replay.duplicate(true)
	evidence_tamper.source_document_base64=("A" if encoded[0]!="A" else "B")+encoded.substr(1)
	expect(not M.audit_source(src,evidence_tamper).ok,"single changed raw base64 character refused")
	evidence_tamper=replay.duplicate(true);evidence_tamper.source_document_base64="%%%bad!"
	expect(not M.audit_source(src,evidence_tamper).ok,"malicious noncanonical base64 rejected before decode")
	evidence_tamper=replay.duplicate(true);evidence_tamper.source_document_base64="A".repeat(M.MAX_SOURCE_BASE64_CHARS+1)
	expect(not M.audit_source(src,evidence_tamper).ok,"oversized base64 rejected before decode")
	evidence_tamper=replay.duplicate(true);evidence_tamper.source_sha256="0".repeat(64)
	expect(not M.audit_source(src,evidence_tamper).ok,"source hash tamper refused even with original base64")
	evidence_tamper=replay.duplicate(true);evidence_tamper.source_document_bytes+=1
	expect(not M.audit_source(src,evidence_tamper).ok,"declared byte count tamper refused")
	evidence_tamper=replay.duplicate(true);evidence_tamper.source_fidelity="PARSED_ONLY_NO_ORIGINAL_BYTES"
	expect(not M.audit_source(src,evidence_tamper).ok,"fidelity label tamper refused")
	evidence_tamper=replay.duplicate(true);evidence_tamper.reserve_geometry_parsed[0].geometry_xz.coordinates.pop_back()
	expect(not M.audit_source(src,evidence_tamper).ok,"parsed geometry tamper refused even with original byte evidence")
	var forged_src:Dictionary=src.duplicate(true)
	forged_src.raw_bytes=PackedByteArray([1,2,3])
	expect(not M.analyze_source(forged_src).ok,"mismatched source raw bytes refused")
	forged_src=src.duplicate(true);forged_src.data.reserved[0].geometry_xz.coordinates.pop_back()
	expect(not M.analyze_source(forged_src).ok,"raw bytes cannot authenticate different parsed source")
	expect(not M.source_length_allowed(0) and M.source_length_allowed(1) and M.source_length_allowed(M.MAX_SOURCE_BYTES) and not M.source_length_allowed(M.MAX_SOURCE_BYTES+1),"exact source byte cap boundary")
	expect(not M.v3_report_length_allowed(0) and M.v3_report_length_allowed(1) and M.v3_report_length_allowed(M.MAX_V3_REPORT_BYTES) and not M.v3_report_length_allowed(M.MAX_V3_REPORT_BYTES+1),"exact v3 report cap boundary")

	var tampered:Dictionary=parsed.duplicate(true)
	tampered.reserve_geometry_parsed[0].geometry_xz.coordinates.pop_back()
	expect(not M.audit(src.data,src.sha256,tampered).ok,"tampering by deleting hole rejected")
	tampered=parsed.duplicate(true);tampered.reserve_geometry_parsed[1].geometry_xz.coordinates.reverse()
	expect(not M.audit(src.data,src.sha256,tampered).ok,"component order tampering rejected")
	tampered=parsed.duplicate(true);tampered.reserve_geometry_parsed[0].geometry_xz.coordinates[1][1][0]+=0.000001
	expect(not M.audit(src.data,src.sha256,tampered).ok,"small source vertex tampering rejected")
	var checked:=M.checked(src.data)
	expect(checked.ok,"v3 validated topology cache")
	if not checked.ok:return
	var donut:Variant=checked.reserves["rough_ground"]
	var islands:Variant=checked.reserves["separate_gardens"]
	expect(not M.complex_conflict(M.packed(open_rect(10,8,14,12)),donut,true),"shape entirely inside hole is geometrically clear")
	expect(not M.complex_conflict(M.packed(open_rect(7,27,10,30)),donut,true),"second hole independent clear")
	expect(M.complex_conflict(M.packed(open_rect(7,24,10,25)),donut,true),"solid annulus area forbidden")
	expect(M.complex_conflict(M.packed(open_rect(4,8,7,12)),donut,true),"building crossing hole boundary forbidden")
	expect(M.complex_conflict(M.packed(open_rect(5,8,7,12)),donut,true),"tangent hole boundary forbidden")
	expect(M.complex_conflict(M.packed(open_rect(5.004,8,7,12)),donut,true),"within 5mm boundary treated conservatively")
	expect(not M.complex_conflict(M.packed(open_rect(5.012,8,7,12)),donut,true),"positive greater-than-5mm hole separation clear")
	expect(M.complex_conflict(M.packed(open_rect(1,1,31,36)),donut,true),"polygon enclosing protected component forbidden")
	expect(not M.complex_conflict(M.packed(open_rect(42,4,46,8)),islands,true),"gap between components is not fictitious solid union")
	expect(M.complex_conflict(M.packed(open_rect(36,5,39,8)),islands,true),"first protected component intersection")
	expect(M.complex_conflict(M.packed(open_rect(49,5,53,8)),islands,true),"second protected component intersection")
	expect(not M.complex_conflict(M.packed([[8,8],[24,20]]),donut,false),"path inside hole clear")
	expect(M.complex_conflict(M.packed([[8,8],[4,13],[24,20]]),donut,false),"path crosses boundary and solid")
	expect(M.complex_conflict(M.packed([[8,8],[5,13],[24,20]]),donut,false),"point tangent on hole edge forbidden")
	expect(M.complex_conflict(M.packed([[5,10],[5,20]]),donut,false),"path on hole boundary forbidden")
	expect(M.complex_conflict(M.packed([[7,24],[10,24]]),donut,false),"path entirely in solid forbidden")
	expect(not M.complex_conflict(M.packed([[41,5],[47,9]]),islands,false),"path traverses multi-component gap without union")
	expect(M.complex_conflict(M.packed([[40,6],[47,9]]),islands,false),"path touches island exterior boundary")
	var t:Dictionary=src.data.duplicate(true)
	t.buildings[0].footprint_xz=open_rect(4,8,7,12)
	var bad:=M.analyze(t,src.sha256)
	expect(bad.ok and metric_code(bad.value,"BUILDING_RESERVED") and bad.value.buildings[0].status=="ERROR","building audit calls complex reserve predicate")
	t=src.data.duplicate(true);t.roads[0].width_m=16.0
	bad=M.analyze(t,src.sha256)
	expect(bad.ok and metric_code(bad.value,"ROAD_RESERVED") and bad.value.roads[0].status=="ERROR","tangent road corridor blocked")
	t=src.data.duplicate(true);t.roads[0].width_m=18.0
	bad=M.analyze(t,src.sha256)
	expect(bad.ok and metric_code(bad.value,"ROAD_RESERVED"),"road width crossing protected area blocked")
	t=src.data.duplicate(true);t.buildings[0].access.path_xz=[[12,12],[5,13],[12,15]]
	bad=M.analyze(t,src.sha256)
	expect(bad.ok and metric_code(bad.value,"ACCESS_CROSSES_RESERVE") and bad.value.buildings[0].approach_status=="ERROR" and not bad.value.buildings[0].approach_geometry_connected,"audit cannot falsely clear tangent approach")
	t=src.data.duplicate(true);t.buildings[0].access.path_xz=[[12,12],[4,13],[12,15]]
	bad=M.analyze(t,src.sha256)
	expect(bad.ok and metric_code(bad.value,"ACCESS_CROSSES_RESERVE"),"audit cannot falsely clear crossing approach")
	# Topology invalid cases; no union, clipping or auto-repair.
	t=src.data.duplicate(true);t.reserved[0].geometry_xz.coordinates[0].pop_back()
	expect(not M.analyze(t,src.sha256).ok,"unclosed exterior refused")
	t=src.data.duplicate(true);t.reserved[0].geometry_xz.coordinates[0]=[[2,2],[30,35],[30,2],[2,35],[2,2]]
	expect(not M.analyze(t,src.sha256).ok,"self-intersecting exterior refused")
	t=src.data.duplicate(true);t.reserved[0].geometry_xz.coordinates[0]=[[2,2],[30,2],[20,2],[30,35],[2,35],[2,2]]
	expect(not M.analyze(t,src.sha256).ok,"adjacent ring backtracking refused")
	t=src.data.duplicate(true);t.reserved[0].geometry_xz.coordinates[1]=closed_rect(0,5,10,12)
	expect(not M.analyze(t,src.sha256).ok,"partly exterior hole refused")
	t=src.data.duplicate(true);t.reserved[0].geometry_xz.coordinates[1]=closed_rect(2,5,20,22)
	expect(not M.analyze(t,src.sha256).ok,"hole contacting exterior refused")
	t=src.data.duplicate(true);t.reserved[0].geometry_xz.coordinates[2]=closed_rect(8,8,10,10)
	expect(not M.analyze(t,src.sha256).ok,"nested hole refused")
	t=src.data.duplicate(true);t.reserved[0].geometry_xz.coordinates[2]=closed_rect(6,22,12,32)
	expect(not M.analyze(t,src.sha256).ok,"overlapping holes refused")
	t=src.data.duplicate(true);t.reserved[0].geometry_xz.coordinates[2]=closed_rect(6,23,12,32)
	expect(not M.analyze(t,src.sha256).ok,"tangent holes refused")
	t=src.data.duplicate(true);t.reserved[1].geometry_xz.coordinates[1]=[closed_rect(39,8,45,16)]
	expect(not M.analyze(t,src.sha256).ok,"overlapping MultiPolygon components refused")
	t=src.data.duplicate(true);t.reserved[1].geometry_xz.coordinates[1]=[closed_rect(40,12,45,16)]
	expect(not M.analyze(t,src.sha256).ok,"point-touching components refused explicitly")
	t=src.data.duplicate(true);t.reserved[1].geometry_xz.coordinates[1]=[closed_rect(36,5,37,6)]
	expect(not M.analyze(t,src.sha256).ok,"nested occupied components refused")
	# Legitimate island inside a hole is conserved, not flattened.
	var nested:Dictionary={"type":"MultiPolygon","coordinates":[src.data.reserved[0].geometry_xz.coordinates,[closed_rect(18,8,20,10)]]}
	var separated:=M.complex_reserve(nested,src.data.bounds)
	expect(separated.ok,"distinct occupied island inside hole allowed")
	if separated.ok:
		expect(M.complex_conflict(M.packed([[19,8.5],[19,9.5]]),separated.parts,false),"nested island itself remains protected")
		expect(not M.complex_conflict(M.packed([[17,8.5],[17,9.5]]),separated.parts,false),"remaining hole interior stays separate")
	t=src.data.duplicate(true);t.reserved[0].geometry_xz.type="GeometryCollection"
	expect(not M.analyze(t,src.sha256).ok,"unknown geometry type refused")
	t=src.data.duplicate(true);t.reserved[0].geometry_xz.coordinates=[]
	expect(not M.analyze(t,src.sha256).ok,"empty topology refused")
	t=src.data.duplicate(true);t.reserved[1].geometry_xz.coordinates=[]
	for i in range(33):t.reserved[1].geometry_xz.coordinates.append([closed_rect(1,1,2,2)])
	expect(not M.analyze(t,src.sha256).ok,"component count bounded")
	t=src.data.duplicate(true);t.schema="wf.metric_site.v2"
	expect(not M.analyze(t,src.sha256).ok,"v3 reserves cannot silently alter v2 contract")

func row_by_id(rows:Array,id:String)->Dictionary:
	for row in rows:
		if row.id==id:return row
	return {}

func verify_source_road_network():
	var source:=M.read_source("res://examples/metric.road_network.json")
	expect(source.ok,"v4 neutral road network source loads")
	if not source.ok:return
	var original:=JSON.stringify(source.data,"",true,true)
	var result:=M.analyze_source(source)
	expect(result.ok,"v4 source road/junction/path schema accepted")
	if not result.ok:return
	var report:Dictionary=result.value
	expect(report.schema=="wf.metric_site.result.v4" and report.errors==0 and report.status=="HOLD","source graph audit honestly incomplete")
	expect(report.source_fidelity=="ORIGINAL_SOURCE_BYTES_EMBEDDED_BASE64" and Marshalls.base64_to_raw(report.source_document_base64)==source.raw_bytes and JSON.stringify(source.data,"",true,true)==original,"v4 exact original bytes, source unchanged")
	expect(report.source_sha256==source.sha256 and not report.physical_or_service_authority,"v4 no physical or service authority")
	var main:Dictionary=row_by_id(report.roads,"main")
	var branch:Dictionary=row_by_id(report.roads,"branch")
	var left:Dictionary=row_by_id(report.roads,"candidate_left")
	var right:Dictionary=row_by_id(report.roads,"candidate_right")
	var high:Dictionary=row_by_id(report.roads,"upper")
	var inactive:Dictionary=row_by_id(report.roads,"disabled")
	var crossing:Dictionary=row_by_id(report.roads,"crossing")
	expect(main.source_id=="Main market street" and branch.source_id=="Market lane north" and left.source_id=="Market_lane_north","opaque IDs preserved, no sanitized alias collision")
	expect(main.status=="CONNECTED" and branch.status=="CONNECTED","explicit endpoint to original interior vertex design connection")
	expect(left.status=="HOLD_CANDIDATE" and right.status=="HOLD_CANDIDATE","multiple exact candidate targets do not imply connection")
	expect(high.status=="HOLD_CANDIDATE" and row_by_id(report.junctions,"layer_hold").status=="HOLD_DIFFERENT_LAYER","declared different known layers remain unresolved")
	expect(inactive.status=="DISABLED" and not row_by_id(report.junctions,"disabled_join").graph_edge,"disabled source road unconnected")
	expect(crossing.status=="HOLD_UNRESOLVED","geometric line intersection alone never connects roads")
	expect(main.points_xz==source.data.roads[0].points_xz and main.segment_lineage.size()==2 and main.segment_lineage[0].first_vertex_index==0 and main.segment_lineage[0].last_vertex_index==1 and main.segment_lineage[1].first_vertex_index==1 and main.segment_lineage[1].last_vertex_index==3,"original source vertex ranges follow only declared graph join; no new point")
	expect(main.segment_lineage[0].source_id==main.source_id and main.segment_lineage[1].source_id==main.source_id,"source lineage uses exact opaque ID")
	var declared:Dictionary=row_by_id(report.junctions,"declared_branch")
	expect(declared.graph_edge and declared.source_road_a=="Main market street" and declared.source_road_b=="Market lane north" and declared.vertex_a==1 and declared.point_a_xz==source.data.roads[0].points_xz[1],"explicit source pair and exact original point retained")
	expect(not row_by_id(report.junctions,"left_candidate").graph_edge and not row_by_id(report.junctions,"right_candidate").graph_edge,"candidate nodes excluded from graph")
	var route:Dictionary=row_by_id(report.source_routes,"old_ferry")
	expect(route.source_id=="Former ferry service route" and route.source_state=="DISABLED" and route.points_xz==source.data.source_routes[0].points_xz and route.width_m==null and not route.graph_contribution,"disabled standalone path preserved and no graph edge")
	expect(not row_by_id(report.source_routes,"lane_sketch").graph_contribution,"standalone design sketch never becomes a graph connection")
	var good:Dictionary=row_by_id(report.buildings,"shop")
	var weak:Dictionary=row_by_id(report.buildings,"home")
	var disabled:Dictionary=row_by_id(report.buildings,"hut")
	expect(good.approach_status=="CONNECTED_DESIGN" and good.source_access.source_road_id=="Market lane north" and good.source_access.source_path_id=="shop original approach" and not good.physical_access_verified,"authored named source approach design-only")
	expect(weak.approach_status=="HOLD_UNKNOWN" and not weak.approach_geometry_connected,"building cannot use unresolved candidate road")
	expect(disabled.approach_status=="HOLD_SOURCE_DISABLED" and disabled.source_access.source_state=="DISABLED" and not disabled.approach_geometry_connected,"disabled approach not activated even on connected road")
	expect(metric_code(report,"JUNCTION_CANDIDATE_ONLY") and metric_code(report,"JUNCTION_DIFFERENT_LAYER") and metric_code(report,"ROAD_SOURCE_DISABLED") and metric_code(report,"SOURCE_ROUTE_DISABLED"),"explicit unresolved source diagnoses")
	var replay_bytes:=M.report_text(report).to_utf8_buffer()
	expect(M.audit_source(source,JSON.parse_string(replay_bytes.get_string_from_utf8()),replay_bytes).ok,"v4 exact file-backed raw source and parsed topology replay")
	var fake:Dictionary=report.duplicate(true);fake.roads[0].source_id="Main_market_street"
	expect(not M.audit_source(source,fake).ok,"tampered original source ID rejected")
	fake=report.duplicate(true);fake.junctions[1].graph_edge=true
	expect(not M.audit_source(source,fake).ok,"fabricated junction graph edge rejected")
	fake=report.duplicate(true);fake.source_routes[0].graph_contribution=true
	expect(not M.audit_source(source,fake).ok,"tampered disabled source route activation rejected")
	fake=report.duplicate(true);fake.roads[0].segment_lineage[0].last_vertex_index=2
	expect(not M.audit_source(source,fake).ok,"tampered segment lineage rejected")
	var edited:Dictionary=source.data.duplicate(true)
	edited.roads[2].source_id=edited.roads[1].source_id
	expect(not M.analyze(edited,source.sha256).ok,"duplicate original road identity refused")
	edited=source.data.duplicate(true);edited.buildings[0].access.source_road_id="Market_lane_north"
	expect(not M.analyze(edited,source.sha256).ok,"approach local road alias must match exact original source road ID")
	edited=source.data.duplicate(true);edited.roads[1].a=edited.roads[0].a
	expect(not M.analyze(edited,source.sha256).ok,"shared endpoint node cannot bypass explicit source junction")
	edited=source.data.duplicate(true);edited.junctions[0].vertex_a=99
	expect(not M.analyze(edited,source.sha256).ok,"original vertex index out of range refused")
	edited=source.data.duplicate(true)
	edited.junctions.append({"id":"duplicate_pair","road_a":"branch","vertex_a":0,"road_b":"main","vertex_b":1,"binding":"GEOMETRIC_CANDIDATE","source_ref":"example:dup"})
	expect(not M.analyze(edited,source.sha256).ok,"duplicate reverse original vertex pair refused")
	edited=source.data.duplicate(true);edited.junctions[0].vertex_a=0
	var changed:=M.analyze(edited,source.sha256)
	expect(changed.ok and metric_code(changed.value,"JUNCTION_VERTEX_MISMATCH") and not row_by_id(changed.value.junctions,"declared_branch").graph_edge and row_by_id(changed.value.roads,"branch").status.begins_with("HOLD"),"mismatched authored vertex coordinates cannot snap/connect")
	edited=source.data.duplicate(true);edited.junctions[1].binding="DECLARED_SOURCE"
	changed=M.analyze(edited,source.sha256)
	expect(changed.ok and row_by_id(changed.value.roads,"candidate_left").status=="CONNECTED" and row_by_id(changed.value.roads,"candidate_right").status=="HOLD_CANDIDATE" and row_by_id(changed.value.roads,"main").segment_lineage.size()==3,"only explicit new author declaration joins one candidate and adds original range")
	edited=source.data.duplicate(true);edited.roads[1].elevation_layer=null
	changed=M.analyze(edited,source.sha256)
	expect(changed.ok and row_by_id(changed.value.junctions,"declared_branch").graph_edge and metric_code(changed.value,"JUNCTION_ELEVATION_UNKNOWN") and not changed.value.physical_or_service_authority,"declared design join with unknown elevation explicit HOLD, never physical")
	edited=source.data.duplicate(true);edited.schema="wf.metric_site.v3"
	expect(not M.analyze(edited,source.sha256).ok,"v4 graph fields do not silently alter v3 input contract")

func atlas_source(data:Dictionary)->Dictionary:
	var raw:=JSON.stringify(data,"",true,true).to_utf8_buffer()
	return {"ok":true,"data":JSON.parse_string(raw.get_string_from_utf8()),"raw_bytes":raw,"sha256":M.digest(raw)}

func atlas_has_code(report:Dictionary,code:String)->bool:
	for item in report.diagnostics:
		if item.code==code:return true
	return false

func verify_atlas_bridge():
	var source:=A.read_source("res://examples/atlas.local.json")
	expect(source.ok,"local projected atlas source loads")
	if not source.ok:return
	var original:=JSON.stringify(source.data,"",true,true)
	var result:=A.analyze_source(source)
	expect(result.ok,"atlas bridge executes with explicit local frame")
	if not result.ok:return
	var report:Dictionary=result.value
	expect(report.schema=="wf.atlas_bridge.result.v1" and report.frame.kind=="LOCAL_PROJECTED_XZ" and report.frame.bounds==source.data.frame.bounds and not report.projection_performed,"world frame explicit, no CRS conversion")
	expect(report.source_sha256==source.sha256 and Marshalls.base64_to_raw(report.source_document_base64)==source.raw_bytes and JSON.stringify(source.data,"",true,true)==original and not report.source_modified,"atlas exact source byte evidence, no original rewrites")
	expect(report.features_parsed==source.data.feature_collection.features and report.feature_inventory.size()==10,"opaque source IDs and original feature geometry retained")
	var atlas_svg:=A.svg_text(report)
	expect(atlas_svg.contains('text-anchor="end">Unbound site</text>') and atlas_svg.contains('cx="678.000" cy="414.000"'),"right-edge point label inward without moving source geometry")
	expect(report.status=="HOLD" and report.errors==0 and report.holds==3 and report.project_status=="ANALYZED_DESIGN_ONLY" and not report.physical_or_service_authority,"bounded project analyzed; unbound/unmet holds, no physical rights")
	expect(atlas_has_code(report,"ATLAS_SITE_UNBOUND") and atlas_has_code(report,"ATLAS_ROUTE_UNBOUND") and atlas_has_code(report,"PROJECT_REGIONAL_UNMET"),"unbound extra site, route and regional deficit explicit")
	expect(report.site_bindings.size()==3 and report.route_bindings.size()==2 and report.site_exports.size()==3,"only explicitly mapped three sites/two edges, no extra generated site")
	expect(report.site_bindings[0].feature_id=="farm original" and report.site_bindings[0].site_id=="fields" and report.site_exports[0].local_scene,"stable source mapping, local scenes not silently positioned")
	expect(report.route_bindings[0].geometric_length_m>6000.0 and report.route_bindings[0].travel_cost.value==6 and report.route_bindings[0].capacity.value==60,"metre geometry separate from author project travel cost and capacity")
	var existing:=P.solve(source.data.project)
	expect(existing.ok and R.normalized(existing.value)==R.normalized(report.project_report),"atlas delegates unchanged project solver exactly")
	expect(report.project_report.region.totals.bread.final_consumed==40 and report.project_report.region.totals.bread.unmet==20 and report.project_report.all_local_plans_generated,"regional mass outcomes and authored local plans retained")
	var plan:=P.extract(report.project_report,"town")
	expect(plan.ok and F.validate(plan.value).ok,"existing selected local plan extractor")
	var decoded:Variant=JSON.parse_string(A.report_text(report))
	expect(A.audit_source(source,decoded).ok,"atlas exact raw bytes and nested project strict replay")
	var fake:Dictionary=decoded.duplicate(true)
	fake.site_exports[0].origin_xz[0]+=1
	expect(not A.audit_source(source,fake).ok,"local origin tamper refused")
	fake=decoded.duplicate(true);fake.project_report.region.totals.bread.unmet=0
	expect(not A.audit_source(source,fake).ok,"nested regional outcome tamper refused")
	fake=decoded.duplicate(true);fake.source_document_base64="A"+str(fake.source_document_base64).substr(1)
	expect(not A.audit_source(source,fake).ok,"raw source byte evidence tamper refused")
	var t:Dictionary=source.data.duplicate(true)
	t.route_bindings[0].binding="GEOMETRIC_CANDIDATE"
	var changed:=A.analyze_source(atlas_source(t))
	expect(changed.ok and changed.value.project_status=="HOLD_BINDINGS" and changed.value.project_report==null and atlas_has_code(changed.value,"ROUTE_CANDIDATE_ONLY"),"candidate edge cannot activate economics")
	t=source.data.duplicate(true);t.feature_collection.features[6].properties.source_state="GEOMETRIC_CANDIDATE"
	changed=A.analyze_source(atlas_source(t))
	expect(changed.ok and changed.value.project_report==null and atlas_has_code(changed.value,"ROUTE_SOURCE_STATE_MISMATCH"),"declared binding cannot override original candidate state")
	t=source.data.duplicate(true);t.route_bindings[1].capacity.value=44
	changed=A.analyze_source(atlas_source(t))
	expect(changed.ok and changed.value.project_report==null and atlas_has_code(changed.value,"ROUTE_CAPACITY_COST_MISMATCH"),"author capacity mismatch HOLD; no guessed capacity")
	t=source.data.duplicate(true);t.route_bindings[0].travel_cost.value=1000
	changed=A.analyze_source(atlas_source(t))
	expect(changed.ok and changed.value.project_report==null and atlas_has_code(changed.value,"ROUTE_CAPACITY_COST_MISMATCH"),"travel cost mismatch cannot be inferred from line distance")
	t=source.data.duplicate(true);t.route_bindings[0].capacity.period="other"
	changed=A.analyze_source(atlas_source(t))
	expect(changed.ok and changed.value.project_report==null and atlas_has_code(changed.value,"ROUTE_CAPACITY_COST_MISMATCH"),"capacity period mismatch rejected")
	t=source.data.duplicate(true);t.feature_collection.features[6].geometry.coordinates[0]=[2001,5000]
	changed=A.analyze_source(atlas_source(t))
	expect(changed.ok and changed.value.project_report==null and atlas_has_code(changed.value,"ROUTE_ENDPOINT_MISMATCH"),"no proximity-based route connection")
	t=source.data.duplicate(true);t.site_bindings[0].origin_xz=[2001,5000]
	changed=A.analyze_source(atlas_source(t))
	expect(changed.ok and changed.value.project_report==null and atlas_has_code(changed.value,"SITE_ORIGIN_MISMATCH"),"local site origin mismatch cannot snap")
	t=source.data.duplicate(true);t.site_bindings.pop_back()
	changed=A.analyze_source(atlas_source(t))
	expect(changed.ok and changed.value.project_report==null and atlas_has_code(changed.value,"SITE_BINDING_MISSING"),"missing atlas site binding cannot invent local plan")
	t=source.data.duplicate(true);t.route_bindings.pop_back()
	changed=A.analyze_source(atlas_source(t))
	expect(changed.ok and changed.value.project_report==null and atlas_has_code(changed.value,"ROUTE_BINDING_MISSING"),"missing regional edge binding cannot be inferred")
	t=source.data.duplicate(true);t.route_bindings[1].source_state="DISABLED";t.feature_collection.features[7].properties.source_state="DISABLED"
	changed=A.analyze_source(atlas_source(t))
	expect(changed.ok and changed.value.project_report==null and atlas_has_code(changed.value,"ROUTE_STATE_MISMATCH"),"disabled source cannot silently keep project edge enabled")
	t.project.region.routes[1].enabled=false
	changed=A.analyze_source(atlas_source(t))
	expect(changed.ok and changed.value.project_status=="ANALYZED_DESIGN_ONLY" and changed.value.route_bindings[1].status=="BOUND_DISABLED" and changed.value.project_report.region.totals.bread.final_consumed==0,"explicit source and project disabled retain no traffic, project honest deficit")
	t=source.data.duplicate(true);t.feature_collection.features[1].id=t.feature_collection.features[0].id
	expect(not A.analyze_source(atlas_source(t)).ok,"duplicate exact source feature ID refused")
	t=source.data.duplicate(true);t.feature_collection.features[0].geometry.coordinates[0].pop_back()
	expect(not A.analyze_source(atlas_source(t)).ok,"unclosed region ring refused rather than repaired")
	t=source.data.duplicate(true);t.frame.unit="km"
	expect(not A.analyze_source(atlas_source(t)).ok,"undisclosed local frame unit conversion refused")
	t=source.data.duplicate(true);t.frame={"kind":"UNKNOWN","id":"unresolved_frame","unit":null,"axes":null,"bounds":null,"source_ref":"example:unknown"}
	changed=A.analyze_source(atlas_source(t))
	expect(changed.ok and changed.value.project_status=="HOLD_CRS" and changed.value.project_report==null and changed.value.site_exports.is_empty() and not changed.value.projection_performed,"unknown CRS with valid project remains inventory only")
	var geo:=A.read_source("res://examples/atlas.geojson")
	expect(geo.ok,"bare RFC 7946 shaped source loads")
	if not geo.ok:return
	var bare:=A.analyze_source(geo)
	expect(bare.ok and bare.value.frame.kind=="WGS84_LONLAT" and bare.value.frame.unit=="degree" and bare.value.project_status=="HOLD_CRS" and bare.value.project_report==null and atlas_has_code(bare.value,"CRS_HOLD_FOR_METRIC"),"bare GeoJSON longitude/latitude never treated as metres")
	expect(not bare.value.projection_performed and Marshalls.base64_to_raw(bare.value.source_document_base64)==geo.raw_bytes,"bare original numeric ID lexeme and every byte preserved")


func verify_scalable_region():
	var five:=F.read_json("res://examples/region.scalable.five.json")
	var expected_five:=F.read_json("res://examples/region.scalable.five.result.json")
	var sixteen:=F.read_json("res://examples/region.scalable.sixteen.json")
	var expected_sixteen:=F.read_json("res://examples/region.scalable.sixteen.result.json")
	expect(five.ok and expected_five.ok and sixteen.ok and expected_sixteen.ok,"scalable fixtures and independent exhaustive oracle outcomes")
	if not (five.ok and expected_five.ok and sixteen.ok and expected_sixteen.ok):return
	var a:=R.solve(five.value)
	var b:=R.solve(sixteen.value)
	expect(a.ok and b.ok,"v3 five-site and sixteen-site explicit graph")
	if not a.ok or not b.ok:return
	var r:Dictionary=a.value
	var large:Dictionary=b.value
	expect(normalized(r)==normalized(expected_five.value) and normalized(large)==normalized(expected_sixteen.value),"both complete ledgers match independent exhaustive simple-path enumeration")
	expect(r.schema=="wf.region.result.v3" and r.quantity_unit=="g" and r.mass_conserved and r.conserved and r.route_capacity_ok and not r.complete,"larger opt-in mass schema and honest unmet")
	expect(r.totals.bread.final_consumed==75 and r.totals.bread.unmet==25 and r.mass_balance_g.opening_g==140 and r.mass_balance_g.remaining_g==65,"grain water fuel flour bread and coproducts conserve actual grams")
	expect(row_by_id(r.routes,"cross_mill").used==150 and row_by_id(r.routes,"cross_bake").used==90 and row_by_id(r.routes,"mill_market").used==10 and row_by_id(r.routes,"bake_market").used==85,"shared across goods and both directions including alternate route")
	expect(r.transfers[3].route==["cross_mill","cross_bake"] and r.transfers[3].amount==50 and r.transfers[4].route==["mill_market","bake_market"] and r.transfers[4].amount==10,"bottleneck reroutes only through declared remaining-capacity graph")
	expect(large.sites.size()==16 and large.routes.size()==48 and large.transfers[0].route.size()==15 and large.transfers[0].amount==60 and large.transfers[1].route==["express"] and large.transfers[1].amount==40,"maximum bounded graph and 15-hop transfer")
	expect(large.totals.salt.final_consumed==100 and large.totals.grain.unmet==100 and large.transfers.size()==2 and large.mass_balance_g.opening_g==200 and large.mass_balance_g.remaining_g==100,"reverse demand cannot reuse saturated capacity")
	var disabled_ok:=true
	for route in large.routes:
		if not route.enabled and (route.used!=0 or route.active_capacity!=0):disabled_ok=false
	expect(disabled_ok,"all 32 original disabled edges retained with zero active capacity/use")
	expect(R.audit(five.value,JSON.parse_string(JSON.stringify(r,"",true))).ok and R.audit(sixteen.value,JSON.parse_string(JSON.stringify(large,"",true))).ok,"new report strict source and transfer replay")
	var edit:Dictionary=five.value.duplicate(true)
	edit.schema="wf.region.v2"
	expect(not R.solve(edit).ok,"legacy v2 remains bounded to its old contract")
	edit=sixteen.value.duplicate(true);edit.settlements.append({"id":"n16","name":"Extra","stock":{},"demand":{},"recipes":[]})
	expect(not R.solve(edit).ok,"17-site graph refuses rather than silently truncates")
	edit=sixteen.value.duplicate(true);edit.routes.append(edit.routes[0].duplicate(true))
	expect(not R.solve(edit).ok,"49-edge graph refuses rather than silently truncates")
	edit=five.value.duplicate(true);var parallel:Dictionary=edit.routes[0].duplicate(true);parallel.id="parallel";edit.routes.append(parallel)
	expect(not R.solve(edit).ok,"parallel edge remains invalid")
	edit=five.value.duplicate(true);edit.settlements.reverse();edit.routes.reverse()
	var permutation:=R.solve(edit)
	expect(permutation.ok and normalized(permutation.value)==normalized(r),"site and route input order do not change deterministic v3 result")
	var fake:Dictionary=r.duplicate(true);fake.transfers[4].amount=11
	expect(not R.audit(five.value,fake).ok,"over-capacity alternate route refused")
	fake=large.duplicate(true);fake.transfers[0].route[0]="closed_shortcut"
	expect(not R.audit(sixteen.value,fake).ok,"disabled or discontinuous invented route refused")
	fake=large.duplicate(true);fake.transfers[0].route.append("chain_00")
	expect(not R.audit(sixteen.value,fake).ok,"excess hops/cyclic route refused")
	fake=r.duplicate(true);fake.totals.bread.unmet=0
	expect(not R.audit(five.value,fake).ok,"forged totals refused")
	var closed:Dictionary=five.value.duplicate(true)
	for e in closed.routes:
		if e.id=="cross_bake":e.enabled=false
	var shut:=R.solve(closed)
	expect(shut.ok and shut.value.totals.bread.final_consumed==0 and shut.value.totals.bread.unmet==100 and shut.value.mass_balance_g.remaining_g==140 and row_by_id(shut.value.routes,"cross_bake").used==0,"closed road yields real shortage, all mass remains")
	var tie:Dictionary={"schema":"wf.region.v3","quantity_unit":"g","period":"tie","resources":["salt"],"settlements":[{"id":"a","name":"A","stock":{"salt":10},"demand":{},"recipes":[]},{"id":"b","name":"B","stock":{},"demand":{},"recipes":[]},{"id":"c","name":"C","stock":{},"demand":{},"recipes":[]},{"id":"d","name":"D","stock":{},"demand":{"salt":10},"recipes":[]}],"routes":[{"id":"a_first","a":"a","b":"b","length":1,"capacity":5,"enabled":true},{"id":"z_second","a":"b","b":"d","length":1,"capacity":5,"enabled":true},{"id":"b_first","a":"a","b":"c","length":1,"capacity":5,"enabled":true},{"id":"a_second","a":"c","b":"d","length":1,"capacity":5,"enabled":true}]}
	var tied:=R.solve(tie)
	expect(tied.ok and tied.value.complete and tied.value.transfers[0].route==["a_first","z_second"] and tied.value.transfers[1].route==["b_first","a_second"],"equal-distance tie uses lexical edge sequence, then residual alternate")
	if tied.ok:
		fake=tied.value.duplicate(true);fake.transfers.reverse()
		expect(not R.audit(tie,fake).ok,"strict v3 rejects reordered otherwise feasible equal-path shipments")
	var atlas:=A.read_source("res://examples/atlas.scalable.five.json")
	expect(atlas.ok and normalized(atlas.data.project.region)==normalized(five.value),"five-site atlas embeds exact explicit economic spec")
	if not atlas.ok:return
	var solved:=A.analyze_source(atlas)
	expect(solved.ok and solved.value.project_status=="ANALYZED_DESIGN_ONLY" and solved.value.site_exports.size()==5 and solved.value.route_bindings.size()==5,"five explicit mapped sites and five authored edges reach existing project")
	if not solved.ok or solved.value.project_report==null:return
	var rr:Dictionary=solved.value
	expect(rr.status=="HOLD" and rr.holds==1 and atlas_has_code(rr,"PROJECT_REGIONAL_UNMET") and rr.project_report.all_local_plans_generated and normalized(rr.project_report.region)==normalized(r),"exact v3 balance and generated local plans, outstanding shortage honest")
	var bakery:Dictionary=row_by_id(rr.project_report.sites,"bakery")
	var oven:Dictionary={}
	for item in bakery.derivation:
		if item.kit=="bakery":oven=item
	expect(oven.planned_buildings==4 and oven.operational_equivalents==3 and F.validate(bakery.plan).ok,"planned bakehouses separate from actual operational use")
	expect(A.audit_source(atlas,JSON.parse_string(A.report_text(rr))).ok,"five-site atlas raw bytes and strict regional/local replay")
	var altered:Dictionary=atlas.data.duplicate(true)
	for bind in altered.route_bindings:
		if bind.route_id=="cross_bake":bind.source_state="DISABLED"
	for feature in altered.feature_collection.features:
		if feature.id=="cross_bake road original":feature.properties.source_state="DISABLED"
	altered.project.region=closed
	var closed_atlas:=A.analyze_source(atlas_source(altered))
	expect(closed_atlas.ok and closed_atlas.value.project_status=="ANALYZED_DESIGN_ONLY" and closed_atlas.value.project_report.all_local_plans_generated and normalized(closed_atlas.value.project_report.region)==normalized(shut.value),"explicit closed atlas edge keeps plans but records actual loss")
	if closed_atlas.ok and closed_atlas.value.project_report!=null:
		var other:Dictionary=row_by_id(closed_atlas.value.project_report.sites,"bakery")
		var idle:Dictionary={}
		for item in other.derivation:
			if item.kit=="bakery":idle=item
		expect(idle.planned_buildings==4 and idle.operational_equivalents==0 and normalized(other.plan)==normalized(bakery.plan),"no automatic demolition when transport stops")


func profile_site(rows:Array,id:String)->Dictionary:
	for row in rows:
		if row.id==id:return row
	return {}

func profile_role(rows:Array,kit:String)->Dictionary:
	for row in rows:
		if row.kit==kit:return row
	return {}

func verify_game_profiles():
	var fp:=F.read_json("res://examples/profile.fantasy.json")
	var fs:=F.read_json("res://examples/profile.fantasy.scenario.json")
	var sp:=F.read_json("res://examples/profile.survival.json")
	var ss:=F.read_json("res://examples/profile.survival.scenario.json")
	var original:=A.read_source("res://examples/atlas.scalable.five.json")
	expect(fp.ok and fs.ok and sp.ok and ss.ok and original.ok,"two independent data profiles and explicit scenario inputs")
	if not (fp.ok and fs.ok and sp.ok and ss.ok and original.ok):return
	var before_profile:String=JSON.stringify(fp.value,"",true,true)
	var before_scenario:String=JSON.stringify(fs.value,"",true,true)
	var fantasy:=G.compile(fp.value,fs.value)
	var survival:=G.compile(sp.value,ss.value)
	expect(fantasy.ok and survival.ok,"neutral profiles compile via same data-only expansion")
	if not fantasy.ok or not survival.ok:return
	expect(normalized(fantasy.value)==normalized(original.data.project),"fantasy data profile reproduces exact existing five-site project")
	expect(JSON.stringify(fp.value,"",true,true)==before_profile and JSON.stringify(fs.value,"",true,true)==before_scenario,"source data unchanged by expansion")
	expect(G.audit(fp.value,fs.value,JSON.parse_string(JSON.stringify(fantasy.value,"",true))).ok and G.audit(sp.value,ss.value,survival.value).ok,"strict profile/scenario/project expansion replay")
	expect(survival.value.region.resources==["raw_water","filter_media","filtered_water","spent_media"] and survival.value.region.quantity_unit=="g" and survival.value.catalog!=fantasy.value.catalog and survival.value.sites.size()==3,"independent resource order, kit vocabulary, site archetypes and mass contract")
	var alt:=P.solve(survival.value)
	expect(alt.ok and alt.value.all_local_plans_generated,"alternate survival profile reaches existing project solver with valid plans")
	if not alt.ok:return
	var ar:Dictionary=alt.value
	expect(ar.region.mass_conserved and ar.region.mass_balance_g.opening_g==70 and ar.region.mass_balance_g.remaining_g==30 and ar.region.totals.filtered_water.final_consumed==40 and ar.region.totals.filtered_water.unmet==20,"actual mass and deficit, no invented treatment stock or quality")
	var station:Dictionary=profile_site(ar.sites,"station")
	var camp:Dictionary=profile_site(ar.sites,"camp")
	expect(profile_role(station.derivation,"process_station").planned_buildings==3 and profile_role(station.derivation,"process_station").operational_equivalents==2 and station.planned_building_total==9 and camp.planned_building_total==7 and F.validate(station.plan).ok,"different genre roles drive actual existing planned blockout")
	var atlas_data:Dictionary=original.data.duplicate(true);atlas_data.project=fantasy.value
	var mapped:=A.analyze_source(atlas_source(atlas_data))
	expect(mapped.ok and mapped.value.project_status=="ANALYZED_DESIGN_ONLY" and mapped.value.site_exports.size()==5 and mapped.value.project_report.all_local_plans_generated,"compiled fantasy profile integrates with explicit existing atlas and five local scenes")
	var altered:Dictionary=ss.value.duplicate(true);profile_site(altered.sites,"station").stock.filter_media=15
	var changed:=G.compile(sp.value,altered)
	var changed_project:Dictionary=P.solve(changed.value) if changed.ok else {"ok":false}
	expect(changed_project.ok and changed_project.value.region.totals.filtered_water.produced==60 and changed_project.value.region.totals.filtered_water.final_consumed==40 and changed_project.value.region.totals.filtered_water.unmet==20 and normalized(profile_site(changed_project.value.sites,"station").plan)==normalized(station.plan),"explicit additional input improves actual throughput, route cap remains and premises do not change")
	altered=ss.value.duplicate(true);profile_site(altered.sites,"camp").demand.filtered_water=90
	changed=G.compile(sp.value,altered);changed_project=P.solve(changed.value) if changed.ok else {"ok":false}
	expect(changed_project.ok and changed_project.value.region.totals.filtered_water.unmet==50 and profile_role(profile_site(changed_project.value.sites,"camp").derivation,"service_point").planned_buildings==3 and profile_site(changed_project.value.sites,"camp").layout_status=="blocked","demand grows quota, but insufficient receiving premises block planning and cannot invent supply")
	profile_site(altered.sites,"camp").provisioning_targets.receiving_tank=90
	changed=G.compile(sp.value,altered);changed_project=P.solve(changed.value) if changed.ok else {"ok":false}
	expect(changed_project.ok and changed_project.value.all_local_plans_generated and profile_site(changed_project.value.sites,"camp").planned_building_total==9 and changed_project.value.region.totals.filtered_water.unmet==50,"explicit matching provisioning target restores premises, not material supply")
	altered=ss.value.duplicate(true)
	var second:Dictionary=profile_site(altered.sites,"spring").duplicate(true);second.id="spring_two";second.name="Second source";second.stock.raw_water=0;second.provisioning_targets.water_tank=0;second.provisioning_targets.dispatch_pad=0;second.base_quotas.shelter=1
	altered.sites.append(second)
	changed=G.compile(sp.value,altered);changed_project=P.solve(changed.value) if changed.ok else {"ok":false}
	expect(changed_project.ok and changed.value.region.routes.size()==2 and changed.value.sites.size()==4 and profile_site(changed_project.value.sites,"spring_two").planned_building_total==1 and profile_site(changed_project.value.region.sites,"spring_two").ledger.raw_water.opening==0,"one archetype reused with explicit zero stock and targets; no inferred route")
	var bad:Dictionary=ss.value.duplicate(true);bad.profile_id="unknown"
	expect(not G.compile(sp.value,bad).ok,"wrong profile ID refused")
	bad=ss.value.duplicate(true);profile_site(bad.sites,"spring").stock.erase("raw_water")
	expect(not G.compile(sp.value,bad).ok,"missing explicit stock even when zero not defaulted")
	bad=ss.value.duplicate(true);profile_site(bad.sites,"camp").demand["raw_water"]=1
	expect(not G.compile(sp.value,bad).ok,"demand resource outside archetype refused")
	bad=ss.value.duplicate(true);profile_site(bad.sites,"station").recipe_targets.erase("process")
	expect(not G.compile(sp.value,bad).ok,"missing whole-batch target refused")
	bad=ss.value.duplicate(true);profile_site(bad.sites,"spring").provisioning_targets.erase("water_tank")
	expect(not G.compile(sp.value,bad).ok,"missing planned provisioning target refused")
	bad=ss.value.duplicate(true);profile_site(bad.sites,"spring").base_quotas.erase("shelter")
	expect(not G.compile(sp.value,bad).ok,"missing explicit base role target refused")
	bad=ss.value.duplicate(true);profile_site(bad.sites,"station").archetype="unknown"
	expect(not G.compile(sp.value,bad).ok,"unknown archetype refused")
	bad=ss.value.duplicate(true);bad.routes[0].b="made_up"
	expect(not G.compile(sp.value,bad).ok,"route endpoint cannot be inferred")
	bad=sp.value.duplicate(true);bad.quantity_unit="kg"
	expect(not G.compile(bad,ss.value).ok,"unsupported unit not silently converted")
	bad=sp.value.duplicate(true);profile_site(bad.archetypes,"station_role").recipes[0].outputs_g.filtered_water=100
	expect(not G.compile(bad,ss.value).ok,"non-conserving recipe template refused")
	bad=sp.value.duplicate(true);var unused:Dictionary=profile_site(bad.archetypes,"station_role").duplicate(true);unused.id="unused";unused.recipes[0].inputs_g.raw_water=0;bad.archetypes.append(unused)
	expect(not G.compile(bad,ss.value).ok,"unused invalid archetype refused too")
	bad=sp.value.duplicate(true);bad.archetypes.append(bad.archetypes[0].duplicate(true))
	expect(not G.compile(bad,ss.value).ok,"duplicate archetype ID refused")
	bad=sp.value.duplicate(true);profile_site(bad.archetypes,"station_role").links[0].resource="unknown"
	expect(not G.compile(bad,ss.value).ok,"unknown functional resource refused")
	bad=survival.value.duplicate(true);profile_site(bad.region.settlements,"spring").stock.raw_water=61
	expect(not G.audit(sp.value,ss.value,bad).ok,"tampered compiled stock not accepted as source expansion")


func bundle_site(rows:Array,id:String)->Dictionary:
	for row in rows:
		if row.site_id==id:return row
	return {}

func move_explicit_source_site(data:Dictionary,id:String,pos:Array):
	var fid:String=""
	for bind in data.site_bindings:
		if bind.site_id==id:
			fid=bind.feature_id;bind.origin_xz=pos.duplicate()
	for feature in data.feature_collection.features:
		if feature.id==fid:feature.geometry.coordinates=pos.duplicate()
	for bind in data.route_bindings:
		if bind.from_feature_id!=fid and bind.to_feature_id!=fid:continue
		for feature in data.feature_collection.features:
			if feature.id!=bind.feature_id:continue
			if bind.from_feature_id==fid:feature.geometry.coordinates[0]=pos.duplicate()
			if bind.to_feature_id==fid:feature.geometry.coordinates[-1]=pos.duplicate()

func bundle_rows_withheld(csv:PackedByteArray,id:String)->bool:
	var count:=0
	for line in csv.get_string_from_utf8().split("\n",false):
		var cols:=line.split(",",true)
		if cols[0]!=id:continue
		count+=1
		if cols.size()!=15 or cols[6].is_empty() or cols[8].is_empty():return false
		for j in range(10,15):
			if not cols[j].is_empty():return false
	return count>0

func verify_world_bundle():
	var src:=A.read_source("res://examples/atlas.scalable.five.json")
	expect(src.ok,"explicit five-site atlas source for neutral bundle")
	if not src.ok:return
	var result:=A.analyze_source(src)
	expect(result.ok,"actual atlas source for portable data")
	if not result.ok:return
	var bundle:=B.build(src,result.value)
	expect(bundle.ok,"strict atlas replay builds portable bundle")
	if not bundle.ok:return
	var out:Dictionary=bundle
	expect(out.manifest.schema=="wf.world_bundle.v1" and out.manifest.unit=="m" and out.manifest.axis_order=="xz" and out.manifest.status=="HOLD" and out.manifest.site_count==5 and out.manifest.planned_site_count==5 and out.manifest.placement_rows==42 and out.files.size()==8,"manifest names five plans and 42 placement annotations; honest regional HOLD")
	expect(not out.manifest.raw_source_embedded and out.manifest.derived_data_may_be_sensitive and not out.manifest.physical_or_service_authority and out.manifest.world_elevation_status=="UNKNOWN_NOT_EXPORTED" and out.manifest.source_sha256==src.sha256,"explicit privacy and no physical/elevation inference")
	var hashes:=true
	for rec in out.manifest.files:
		if not out.files.has(rec.path) or M.digest(out.files[rec.path])!=rec.sha256 or out.files[rec.path].size()!=rec.bytes:hashes=false
	expect(hashes and out.manifest.files.size()==7,"payload file byte hashes and counts")
	expect(out.world.region_design_balance==result.value.project_report.region and out.world.routes.size()==5 and out.world.features.size()==11 and out.world.placement_diagnostics.is_empty(),"explicit graph and economics preserved separately from local scene")
	var site:Dictionary=bundle_site(out.world.sites,"bakery")
	expect(site.author_origin_xz_m==[11300.0,6500.0] and site.derived_extent_xz_m==[11300.0,6500.0,11372.0,6548.0] and site.placement_status=="DERIVED_XZ_UNVERIFIED","declared origin and derived unverified extent distinct")
	var plan:Variant=JSON.parse_string(out.files[site.local_plan_file].get_string_from_utf8())
	expect(F.validate(plan).ok and normalized(plan)==normalized(profile_site(result.value.project_report.sites,"bakery").plan),"sanitized ordinary plan remains exact for neutral source")
	var csv:PackedStringArray=out.files["placements.csv"].get_string_from_utf8().split("\n",false)
	expect(csv.size()==43 and csv[1].begins_with("bakery,B001,") and csv[1].ends_with(",") and csv[1].split(",",true).size()==15,"CSV deterministic building rows and empty world elevation")
	var again:=B.build(src,JSON.parse_string(A.report_text(result.value)))
	var same_files:bool=again.ok
	if again.ok:
		for name in out.files:
			if again.files.get(name)!=out.files[name]:same_files=false
	expect(same_files,"file-backed decoded report produces exact bundle bytes")
	var fake:Dictionary=result.value.duplicate(true);fake.site_exports[0].origin_xz[0]+=1
	expect(not B.build(src,fake).ok,"tampered source origin cannot produce bundle")
	var geo:=A.read_source("res://examples/atlas.geojson")
	var inventory:=A.analyze_source(geo)
	expect(inventory.ok and not B.build(geo,inventory.value).ok,"geographic/unknown frame cannot silently export world placements")
	var prior:=A.read_source("res://examples/atlas.local.json");var prior_report:=A.analyze_source(prior)
	var old_bundle:=B.build(prior,prior_report.value)
	expect(old_bundle.ok and old_bundle.world.features.size()==10 and old_bundle.world.routes.size()==2 and old_bundle.manifest.planned_site_count==3,"unbound source route geometry remains inventory, not invented graph edge")
	var note:String="PRIVATE_FIXTURE_METADATA_SENTINEL"
	var edited:Dictionary=src.data.duplicate(true)
	edited.frame.source_ref=note
	edited.feature_collection.features[0].properties["extra"]=note
	edited.project.catalog.kits[0]["extra"]=note
	edited.route_bindings[0].source_ref=note;edited.route_bindings[0].capacity.source_ref=note;edited.route_bindings[0].travel_cost.source_ref=note
	var private_src:=atlas_source(edited);var private_result:=A.analyze_source(private_src)
	var sanitized:Dictionary=B.build(private_src,private_result.value) if private_result.ok else {"ok":false}
	var clean:bool=sanitized.ok
	if sanitized.ok:
		for name in sanitized.files:
			var body:String=sanitized.files[name].get_string_from_utf8()
			if body.contains(note) or body.contains("source_document_base64"):clean=false
	expect(clean,"arbitrary source metadata, raw bytes and provenance strings excluded, known names/coords remain intentional")
	edited=src.data.duplicate(true);move_explicit_source_site(edited,"market",[18990,9900])
	var changed:=atlas_source(edited);var changed_report:=A.analyze_source(changed)
	var changed_bundle:Dictionary=B.build(changed,changed_report.value) if changed_report.ok else {"ok":false}
	expect(changed_bundle.ok and bundle_site(changed_bundle.world.sites,"market").placement_status=="HOLD_EXTENT_OUTSIDE_FRAME" and bundle_rows_withheld(changed_bundle.files["placements.csv"],"market"),"outside author frame retains local plan, withholds derived world coordinates")
	# Canonical writer vs file decoder may disagree by a representable derived
	# route length. Exact original report bytes, never tolerance, are the proof.
	var raw_report:PackedByteArray=A.report_text(changed_report.value).to_utf8_buffer()
	var parsed_report:Variant=JSON.parse_string(raw_report.get_string_from_utf8())
	var exact_file:=A.audit_source(changed,parsed_report,raw_report)
	expect(exact_file.ok,"fresh canonical atlas report accepted with exact file evidence")
	var mismatch:bool=normalized(parsed_report)!=normalized(changed_report.value)
	if mismatch:
		expect(exact_file.get("canonical_file_replay",false) and not A.audit_source(changed,parsed_report).ok,"numeric decoder discrepancy accepted only with canonical file byte proof")
		var padded:PackedByteArray=raw_report.duplicate()
		padded.append(10)
		expect(not A.audit_source(changed,parsed_report,padded).ok,"noncanonical differently decoded report is still refused")
	var paired:Dictionary=parsed_report.duplicate(true)
	paired.route_bindings[4].geometric_length_m+=1.0
	expect(not A.audit_source(changed,paired,raw_report).ok,"mismatched parsed object cannot borrow canonical file bytes")
	var needle:String=JSON.stringify(changed_report.value.route_bindings[4].geometric_length_m,"",true,true)
	var edited_text:String=raw_report.get_string_from_utf8().replace(needle,JSON.stringify(float(changed_report.value.route_bindings[4].geometric_length_m)+1.0,"",true,true))
	var edited_bytes:PackedByteArray=edited_text.to_utf8_buffer()
	expect(edited_bytes!=raw_report and not A.audit_source(changed,JSON.parse_string(edited_text),edited_bytes).ok and not A.audit_source(changed,parsed_report,edited_bytes).ok,"changed canonical body and mismatched raw/parsed pair refused")
	var held_file_bundle:=B.build(changed,parsed_report,raw_report)
	var same_held:bool=held_file_bundle.ok
	if held_file_bundle.ok:
		for name in changed_bundle.files:
			if held_file_bundle.files.get(name)!=changed_bundle.files[name]:same_held=false
	expect(same_held,"file-proven held bundle uses exact canonical derived data")

	edited=src.data.duplicate(true);move_explicit_source_site(edited,"market",[11310,6510])
	changed=atlas_source(edited);changed_report=A.analyze_source(changed)
	changed_bundle=B.build(changed,changed_report.value) if changed_report.ok else {"ok":false}
	expect(changed_bundle.ok and bundle_site(changed_bundle.world.sites,"market").placement_status=="HOLD_EXTENT_OVERLAP" and bundle_site(changed_bundle.world.sites,"bakery").placement_status=="HOLD_EXTENT_OVERLAP" and bundle_rows_withheld(changed_bundle.files["placements.csv"],"market") and bundle_rows_withheld(changed_bundle.files["placements.csv"],"bakery"),"intersecting rectangular extents are HOLD, not falsely merged or physically cleared")
	edited=src.data.duplicate(true);profile_site(edited.project.sites,"market").max_occupied_cells=1
	changed=atlas_source(edited);changed_report=A.analyze_source(changed)
	changed_bundle=B.build(changed,changed_report.value) if changed_report.ok else {"ok":false}
	expect(changed_bundle.ok and bundle_site(changed_bundle.world.sites,"market").placement_status=="HOLD_NO_LOCAL_PLAN" and bundle_site(changed_bundle.world.sites,"market").local_plan_file==null and changed_bundle.manifest.planned_site_count==4 and not changed_bundle.files.has("site_market.json"),"blocked local site preserved explicitly, no invented blank scene")


func verify_terrain_generator():
	var c:=F.read_json("res://examples/terrain.continent.json")
	var i:=F.read_json("res://examples/terrain.islands.json")
	expect(c.ok and i.ok,"two seed/landform parameter fixtures")
	if not c.ok or not i.ok:return
	var a:=T.generate(c.value);var b:=T.generate(i.value)
	expect(a.ok and b.ok,"terrain generator produces both actual heightfields")
	if not a.ok or not b.ok:return
	var ar:Dictionary=a.value;var br:Dictionary=b.value
	expect(ar.summary.samples==6144 and ar.summary.land_samples==3184 and ar.summary.sea_samples==2960 and ar.summary.land_components_cardinal==1 and ar.summary.largest_land_component_samples==3184 and ar.summary.river_edge_count==153,"one contiguous seeded continent with accurate land/water/drainage sample counts")
	expect(br.summary.samples==6144 and br.summary.land_samples==1677 and br.summary.sea_samples==4467 and br.summary.land_components_cardinal==4 and br.summary.river_edge_count==187 and br.landform_bias_centers.size()==5,"distinct seeded archipelago, centers are not a guaranteed island count")
	expect(ar.summary.runoff_to_sea_cells==3174 and ar.summary.runoff_to_internal_sink_cells==10 and ar.summary.interior_sink_cells==1 and ar.summary.runoff_conserved and br.summary.runoff_to_sea_cells==1677 and br.summary.runoff_to_internal_sink_cells==0 and br.summary.runoff_conserved,"known downhill drainage counts conserve all contributing land samples including real internal sink")
	expect(ar.summary.biome_counts.snow==63 and ar.summary.biome_counts.woodland==736 and br.summary.biome_counts.woodland==619 and ar.scope.schematic_climate and ar.scope.settlements_generated==0 and not ar.scope.physical_or_service_authority,"schematic climatic variety without invented settlements or physical claims")
	expect(ar.frame.sample_spacing_m==250 and ar.frame.sample_extents_xz_m==[0,0,23750,15750] and ar.frame.height_axis=="y","explicit local metre grid sample extent")
	expect(ar.height_m[32*96+48]==650 and ar.summary.locked_height_count==1,"authored height sampled exactly")
	var exact:=T.generate(c.value)
	expect(exact.ok and T.json_text(exact.value)==T.json_text(ar) and T.svg_text(exact.value)==T.svg_text(ar) and T.obj_text(exact.value)==T.obj_text(ar),"same seed, params, locks reproduce exact report/map/mesh bytes")
	expect(ar.height_m!=br.height_m and T.svg_text(ar)!=T.svg_text(br),"different seed and landform generate visibly different underlying samples/map")
	var paths_ok:=true
	for r in [ar,br]:
		var w:int=r.parameters.width
		for j in r.flow_to_index.size():
			var k:int=r.flow_to_index[j]
			if k<0:continue
			if k>=r.height_m.size() or int(r.height_m[k])>=int(r.height_m[j]) or absi(k%w-j%w)>1 or absi(T.div_floor(k,w)-T.div_floor(j,w))>1:paths_ok=false
	expect(paths_ok,"every declared drainage edge strictly lowers terrain and reaches adjacent sample")
	var changed:Dictionary=c.value.duplicate(true);changed.seed=9138
	var alternate:=T.generate(changed)
	expect(alternate.ok and alternate.value.height_m!=ar.height_m and alternate.value.height_m[32*96+48]==650,"seed changes actual heightfield but exact authored lock persists")
	changed=c.value.duplicate(true);changed.sea_level_m=350
	alternate=T.generate(changed)
	expect(alternate.ok and alternate.value.height_m==ar.height_m and alternate.value.summary.sea_samples>ar.summary.sea_samples and alternate.value.summary.runoff_conserved,"sea threshold changes coastline/classification without rewriting heights")
	changed=c.value.duplicate(true);changed.seed=11;changed.width=32;changed.height=32;changed.sea_level_m=2000;changed.height_locks=[]
	alternate=T.generate(changed)
	expect(alternate.ok and alternate.value.summary.sea_samples==1024 and alternate.value.summary.land_samples==0 and alternate.value.summary.runoff_to_sea_cells==0 and alternate.value.summary.runoff_to_internal_sink_cells==0 and alternate.value.river_edges.is_empty(),"all-sea parameter edge remains honest, no fabricated land or flow")
	changed=c.value.duplicate(true);changed.width=129
	expect(not T.generate(changed).ok,"unsupported larger resolution refused")
	changed=c.value.duplicate(true);changed.height_locks.append(changed.height_locks[0].duplicate(true))
	expect(not T.generate(changed).ok,"duplicate authored lock refused")
	changed=c.value.duplicate(true);changed.height_locks[0].x=-1
	expect(not T.generate(changed).ok,"out-of-grid lock refused")
	changed=i.value.duplicate(true);changed.island_centers=1
	expect(not T.generate(changed).ok,"explicit landform center range")
	changed=i.value.duplicate(true);changed.seed=1.5
	expect(not T.generate(changed).ok,"fractional seed refused rather than rounded")
	changed=i.value.duplicate(true);changed.cell_m=0
	expect(not T.generate(changed).ok,"missing/nonpositive spatial scale refused")
	expect(T.audit(c.value,JSON.parse_string(T.json_text(ar))).ok and T.audit(i.value,JSON.parse_string(T.json_text(br))).ok,"strict deterministic file-shaped replay on both integer terrains")
	var fake:Dictionary=ar.duplicate(true);fake.height_m[0]+=1
	expect(not T.audit(c.value,fake).ok,"tampered height refused")
	fake=ar.duplicate(true);fake.flow_to_index[0]=1
	expect(not T.audit(c.value,fake).ok,"fabricated drainage edge refused")
	fake=ar.duplicate(true);fake.summary.runoff_to_sea_cells+=1
	expect(not T.audit(c.value,fake).ok,"changed mass-count summary refused")
	var mesh:String=T.obj_text(ar)
	var vertices:=0;var faces:=0
	for line in mesh.split("\n",false):
		if line.begins_with("v "):vertices+=1
		if line.begins_with("f "):faces+=1
	expect(vertices==6144 and faces==11970 and mesh.contains("v 12000 650 8000"),"portable actual integer vertex grid and both triangles per cell quad, authored lock geometry")


func candidate_site(rows:Array,id:String)->Dictionary:
	for row in rows:
		if row.site_id==id:return row
	return {}

func verify_candidate_sites():
	var cp:=F.read_json("res://examples/terrain.continent.json")
	var ip:=F.read_json("res://examples/terrain.islands.json")
	var cs:=F.read_json("res://examples/siting.continent.json")
	var iss:=F.read_json("res://examples/siting.islands.json")
	expect(cp.ok and ip.ok and cs.ok and iss.ok,"two candidate terrain and role scenarios")
	if not (cp.ok and ip.ok and cs.ok and iss.ok):return
	var ct:=T.generate(cp.value);var it:=T.generate(ip.value)
	expect(ct.ok and it.ok,"actual deterministic terrain basis for candidate pads")
	if not ct.ok or not it.ok:return
	var a:=Q.generate(cp.value,ct.value,cs.value)
	var b:=Q.generate(ip.value,it.value,iss.value)
	expect(a.ok and b.ok,"terrain-aware candidate selection")
	if not a.ok or not b.ok:return
	var ar:Dictionary=a.value;var br:Dictionary=b.value
	expect(ar.summary.status=="CANDIDATES_ONLY" and ar.summary.requested_sites==5 and ar.summary.valid_candidates==5 and ar.summary.unmet_sites==0 and ar.summary.author_locks==1,"five explicit terrain-constrained candidate slots")
	expect(br.summary.status=="HOLD" and br.summary.requested_sites==5 and br.summary.valid_candidates==3 and br.summary.unmet_sites==2 and br.summary.author_locks==1,"archipelago honest unsuitable lock and unplaced candidate")
	expect(candidate_site(ar.sites,"fields_role_01").sample_xz==[68,34] and candidate_site(ar.sites,"mill_role_01").sample_xz==[21,29] and candidate_site(ar.sites,"market_role_01").sample_xz==[47,52] and candidate_site(ar.sites,"market_role_01").status=="LOCKED_CANDIDATE","independently expected ranked locations and exact valid author lock")
	var bad_lock:Dictionary=candidate_site(br.sites,"spring_role_01")
	var unplaced:Dictionary=candidate_site(br.sites,"camp_role_02")
	expect(bad_lock.sample_xz==[5,5] and bad_lock.author_locked and bad_lock.status=="HOLD_AUTHORED_LOCK" and bad_lock.reasons.has("PAD_INCLUDES_SEA") and bad_lock.reasons.has("PAD_ELEVATION_UNMET"),"invalid authored point preserved without relocation or invented site")
	expect(unplaced.sample_xz==null and unplaced.author_frame_candidate_xz_m==null and unplaced.status=="HOLD_NO_SUITABLE_SAMPLE","infeasible slot no fabricated coordinates")
	expect(candidate_site(br.sites,"station_role_01").sample_xz==[11,43] and candidate_site(br.sites,"station_role_01").water_distance_cells==4,"explicit sea proximity in grid cells")
	var separated:=true
	for pair in [ar,br]:
		for x in pair.sites.size():
			var s:Dictionary=pair.sites[x]
			if s.sample_xz==null or not s.reasons.is_empty():continue
			for y in range(x+1,pair.sites.size()):
				var other:Dictionary=pair.sites[y]
				if other.sample_xz!=null and other.reasons.is_empty() and Q.conflicts(s,other,pair.request_params.min_spacing_cells):separated=false
	expect(separated,"every selected candidate pad nonoverlap and global spacing")
	expect(ar.scope.candidate_only and ar.scope.settlements_approved==0 and ar.scope.roads_generated==0 and not ar.scope.stock_generated and not ar.scope.physical_or_service_authority,"no economy roads or physical rights created")
	var again:=Q.generate(cp.value,ct.value,cs.value)
	expect(again.ok and normalized(again.value)==normalized(ar),"same seed and constraints reproduce exact candidate result")
	var altered:Dictionary=cs.value.duplicate(true);altered.display_min_catchment=0
	var differently_displayed:=Q.generate(cp.value,ct.value,altered)
	expect(differently_displayed.ok and normalized(differently_displayed.value.sites)==normalized(ar.sites) and Q.svg_text(ct.value,differently_displayed.value)!=Q.svg_text(ct.value,ar) and ct.value.river_edges.size()==153,"display-only major channel selection does not change candidate source or positions")
	var scaffold:=Q.atlas_scaffold(ar);var held_scaffold:=Q.atlas_scaffold(br)
	expect(scaffold.project==null and scaffold.site_bindings.is_empty() and scaffold.route_bindings.is_empty() and scaffold.feature_collection.features.size()==5 and held_scaffold.feature_collection.features.size()==4,"candidate-only atlas scaffold, unplaced row contributes no point")
	var source:=atlas_source(held_scaffold);var report:=A.analyze_source(source)
	expect(report.ok and report.value.status=="HOLD" and report.value.project_status=="HOLD_NO_PROJECT" and report.value.project_report==null and report.value.route_bindings.is_empty(),"scaffold accepted for inventory without author economic activation")
	altered=cs.value.duplicate(true);altered.locks.append({"site_id":"fields_role_01","x":47,"z":52})
	var conflict_result:=Q.generate(cp.value,ct.value,altered)
	expect(conflict_result.ok and candidate_site(conflict_result.value.sites,"fields_role_01").sample_xz==[47,52] and candidate_site(conflict_result.value.sites,"market_role_01").sample_xz==[47,52] and candidate_site(conflict_result.value.sites,"market_role_01").status=="HOLD_AUTHORED_LOCK" and candidate_site(conflict_result.value.sites,"fields_role_01").reasons.has("SPACING_WITH_AUTHORED_LOCK"),"overlapping authored locks retained and both held")
	altered=iss.value.duplicate(true);altered.locks=[];altered.requests=[altered.requests[2].duplicate(true)];altered.requests[0].count=1;altered.requests[0].allowed_biomes=["snow"]
	var impossible:=Q.generate(ip.value,it.value,altered)
	expect(impossible.ok and impossible.value.summary.valid_candidates==0 and impossible.value.sites[0].sample_xz==null,"no eligible biome remains explicit unmet not relaxed")
	var fake:Dictionary=ar.duplicate(true);fake.sites[0].sample_xz[0]+=1
	expect(not Q.audit(cp.value,ct.value,cs.value,fake).ok,"tampered candidate source location refused")
	var small_params:Dictionary=cp.value.duplicate(true);small_params.width=32;small_params.height=32;small_params.height_locks=[]
	var small:=T.generate(small_params)
	var invalid:Dictionary=cs.value.duplicate(true);invalid.locks=[];invalid.requests=[invalid.requests[0].duplicate(true)];invalid.requests[0].allowed_biomes=["sea"]
	expect(not Q.generate(small_params,small.value,invalid).ok,"sea cannot be required buildable biome")
	invalid=cs.value.duplicate(true);invalid.locks=[];invalid.requests=[invalid.requests[0].duplicate(true)];invalid.requests[0].water={"kind":"NONE","max_distance_cells":1}
	expect(not Q.generate(small_params,small.value,invalid).ok,"NONE does not ambiguously accept proximity")
	invalid=cs.value.duplicate(true);invalid.locks=[{"site_id":"fields_role_01","x":4,"z":4},{"site_id":"fields_role_01","x":5,"z":5}]
	expect(not Q.generate(small_params,small.value,invalid).ok,"duplicate author site lock refused")
	invalid=cs.value.duplicate(true);invalid.locks=[{"site_id":"unknown","x":4,"z":4}]
	expect(not Q.generate(small_params,small.value,invalid).ok,"unknown authored site lock refused")
	invalid=cs.value.duplicate(true);invalid.locks=[{"site_id":"fields_role_01","x":-1,"z":4}]
	expect(not Q.generate(small_params,small.value,invalid).ok,"out-of-grid author lock refused without clamping")
	var terrain_fake:Dictionary=small.value.duplicate(true);terrain_fake.height_m[0]+=1
	expect(not Q.generate(small_params,terrain_fake,invalid).ok,"noncanonical terrain rejected before siting")


func corridor_row(rows:Array,id:String)->Dictionary:
	for row in rows:
		if row.route_id==id:return row
	return {}

func verify_corridor_routes():
	var tp:=F.read_json("res://examples/terrain.continent.json");var ip:=F.read_json("res://examples/terrain.islands.json")
	var sp:=F.read_json("res://examples/siting.continent.json");var isp:=F.read_json("res://examples/siting.islands.json")
	var cp:=F.read_json("res://examples/corridor.continent.json");var icp:=F.read_json("res://examples/corridor.islands.json")
	expect(tp.ok and ip.ok and sp.ok and isp.ok and cp.ok and icp.ok,"explicit two terrain corridor fixtures")
	if not (tp.ok and ip.ok and sp.ok and isp.ok and cp.ok and icp.ok):return
	var ct:=T.generate(tp.value);var it:=T.generate(ip.value)
	var cs:=Q.generate(tp.value,ct.value,sp.value);var iss:=Q.generate(ip.value,it.value,isp.value)
	var ar:=C.generate(tp.value,ct.value,sp.value,cs.value,cp.value)
	var br:=C.generate(ip.value,it.value,isp.value,iss.value,icp.value)
	expect(ar.ok and br.ok,"actual terrain and exact candidate report corridor analysis")
	if not ar.ok or not br.ok:return
	var a:Dictionary=ar.value;var b:Dictionary=br.value
	expect(a.summary.geometric_candidates==4 and a.summary.held_routes==1 and a.summary.candidate_component_count==2 and a.summary.undeclared_contact_pairs==7 and a.summary.status=="HOLD","continental route graph cannot pretend held connection to mill or inferred junction")
	expect(b.summary.geometric_candidates==1 and b.summary.held_routes==3 and b.summary.candidate_component_count==2 and b.summary.unmet_site_slots==2 and b.summary.status=="HOLD","islands cannot invent water route or missing endpoints")
	var mill:=corridor_row(a.routes,"grain_mill");var station:=corridor_row(b.routes,"spring_station")
	expect(mill.status=="HOLD_DRAINAGE_CONTACT" and mill.path_samples_xz.size()==81 and mill.drainage_contact_samples_xz.size()==4 and mill.horizontal_length_m==20000 and mill.abstract_cost==199 and mill.max_grade_permille==296,"review-only drainage path has independent known route length and samples")
	expect(station.status=="GEOMETRIC_CANDIDATE" and station.path_samples_xz.size()==15 and station.horizontal_length_m==3500 and station.abstract_cost==56 and station.drainage_contact_samples_xz.is_empty(),"dry island pair candidate")
	expect(corridor_row(b.routes,"station_camp").status=="HOLD_NO_PATH" and corridor_row(b.routes,"station_camp").path_samples_xz.is_empty() and corridor_row(b.routes,"held_spring").status=="HOLD_ENDPOINT_UNAVAILABLE" and corridor_row(b.routes,"missing_camp").status=="HOLD_ENDPOINT_UNAVAILABLE","no false cross-water or missing-slot geometry")
	var blocked:Dictionary=cp.value.duplicate(true);blocked.drainage_mode="BLOCK"
	var blocked_result:=C.generate(tp.value,ct.value,sp.value,cs.value,blocked)
	expect(blocked_result.ok and corridor_row(blocked_result.value.routes,"grain_mill").status=="HOLD_NO_PATH" and corridor_row(blocked_result.value.routes,"grain_mill").path_samples_xz.is_empty(),"strict drainage policy yields no held crossing geometry")
	expect(blocked_result.ok and corridor_row(blocked_result.value.routes,"fields_crossing")==corridor_row(a.routes,"fields_crossing"),"dry candidates invariant under stricter drainage contact rule")
	var all_geometry:=true
	for item in [ar,br]:
		var terrain:Dictionary=item.terrain;var sites:Dictionary=item.siting;var w:int=terrain.parameters.width
		var river:Dictionary={}
		for edge in terrain.river_edges:river[int(edge[0])]=true;river[int(edge[1])]=true
		for row in item.value.routes:
			if row.path_samples_xz.is_empty():continue
			var start:=candidate_site(sites.sites,row.from_site_id);var finish:=candidate_site(sites.sites,row.to_site_id)
			var pads:=C.pad_mask(sites.sites,row.from_site_id,row.to_site_id,w,terrain.parameters.height)
			if row.path_samples_xz[0]!=start.sample_xz or row.path_samples_xz[-1]!=finish.sample_xz:all_geometry=false
			var prev:Array=[];var cost:=0;var count:=0
			for p in row.path_samples_xz:
				var i:int=int(p[1])*w+int(p[0])
				if pads[i]!=0 or terrain.biome_ids[i]==0:all_geometry=false
				if river.has(i):count+=1
				if not prev.is_empty():
					var j:int=int(prev[1])*w+int(prev[0])
					if absi(int(p[0])-int(prev[0]))+absi(int(p[1])-int(prev[1]))!=1 or absi(int(terrain.height_m[i])-int(terrain.height_m[j]))*1000>int(item.value.request_params.max_grade_permille)*int(terrain.parameters.cell_m):all_geometry=false
					cost+=int(item.value.request_params.biome_costs[T.BIOMES[terrain.biome_ids[i]]])+int(item.value.request_params.biome_costs[T.BIOMES[terrain.biome_ids[j]]])
				prev=p
			if cost!=row.abstract_cost or count!=row.drainage_contact_samples_xz.size() or (row.path_samples_xz.size()-1)*int(terrain.parameters.cell_m)!=row.horizontal_length_m:all_geometry=false
			if row.status=="GEOMETRIC_CANDIDATE" and count!=0:all_geometry=false
	expect(all_geometry,"every actual corridor obeys cardinal endpoints, protected pads, land, grade and exact cost/contact accounting")
	expect(a.scope.roads_approved==0 and a.scope.junctions_inferred==0 and not a.scope.physical_access_verified and not a.scope.transport_capacity_generated and not a.scope.terrain_edited,"no physical or economic claims")
	expect(a.candidate_components==[["bakery_role_01","crossing_role_01","fields_role_01","market_role_01"],["mill_role_01"]],"component graph uses declared valid endpoints only")
	var scaffold:=C.atlas_scaffold(ar.siting,a);var held_scaffold:=C.atlas_scaffold(br.siting,b)
	expect(scaffold.project==null and scaffold.site_bindings.is_empty() and scaffold.route_bindings.is_empty() and scaffold.feature_collection.features.size()==10 and held_scaffold.feature_collection.features.size()==5,"scaffold preserves existing points and actual path geometries only")
	var atlas:=A.analyze_source(atlas_source(scaffold))
	expect(atlas.ok and atlas.value.project_status=="HOLD_NO_PROJECT" and atlas.value.project_report==null and atlas.value.route_bindings.is_empty(),"atlas scaffold cannot authorize regional economy")
	var changed:Dictionary=cp.value.duplicate(true);changed.routes.append({"route_id":"duplicate","from_site_id":"mill_role_01","to_site_id":"fields_role_01"})
	expect(not C.checked(changed,cs.value.sites).ok,"undirected duplicates refused")
	changed=cp.value.duplicate(true);changed.routes[0].route_id="fields_role_01"
	expect(not C.checked(changed,cs.value.sites).ok,"route IDs cannot collide with site IDs")
	changed=cp.value.duplicate(true);changed.routes[0].to_site_id="unknown"
	expect(not C.checked(changed,cs.value.sites).ok,"unknown endpoint refused")
	changed=cp.value.duplicate(true);changed.biome_costs.erase("coast")
	expect(not C.checked(changed,cs.value.sites).ok,"missing explicit biome policy refused")
	changed=cp.value.duplicate(true);changed.biome_costs.coast=0
	expect(not C.checked(changed,cs.value.sites).ok,"nonpositive weights refused")
	changed=cp.value.duplicate(true);changed.max_grade_permille=-1
	expect(not C.checked(changed,cs.value.sites).ok,"invalid grade refused")
	var fake:Dictionary=a.duplicate(true);fake.routes[0].path_samples_xz[1][0]+=1
	expect(not C.audit(tp.value,ct.value,sp.value,cs.value,cp.value,fake).ok,"tampered corridor report refused")
	var svg:String=C.svg_text(ar.terrain,ar.siting,a)
	expect(svg.contains('stroke-dasharray="6 4"') and svg.contains("CORRIDOR CANDIDATES") and svg.contains("Displayed segments: 78") and svg.contains("no candidate path"),"preview distinguishes actual candidates and HOLD with display-only drainage")
	# Small exact independent path checks on artificial flat grid: not a public terrain report.
	var flat:Dictionary={"parameters":{"width":3,"height":3,"cell_m":10},"height_m":[0,0,0,0,0,0,0,0,0]}
	var costs:=PackedInt32Array([1,1,1,1,1,1,1,1,1]);var pads:=PackedByteArray([0,0,0,0,1,0,0,0,0]);var river:=PackedByteArray([0,0,0,0,0,0,0,0,0])
	var path:=C.shortest(flat,3,5,costs,pads,river,true,0)
	expect(path.indices==[3,0,1,2,5] and path.cost==8,"deterministic lower-row-index tie and protected central pad detour")
	river[1]=1
	path=C.shortest(flat,3,5,costs,pads,river,true,0)
	expect(path.indices==[3,6,7,8,5],"dry route avoids drainage sample")
	flat.height_m[7]=10
	expect(C.shortest(flat,3,5,costs,pads,river,true,0).is_empty(),"grade constraint blocks remaining route without terrain grading")
	pads[4]=0;costs[4]=0
	expect(C.shortest(flat,3,5,costs,pads,river,true,0).is_empty(),"explicit biome blocking cannot be silently relaxed")


func verify_world_studio():
	var preset:=F.read_json("res://examples/world.continent.json")
	var alt:=F.read_json("res://examples/world.islands.json")
	expect(preset.ok and alt.ok,"two standalone composite presets")
	if not preset.ok or not alt.ok:return
	var built:=W.prepare(preset.value)
	expect(built.ok,"world studio exact integrated preparation")
	if not built.ok:return
	expect(built.files.size()==10 and built.manifest.files.size()==9 and built.manifest.siting_summary.valid_candidates==5 and built.manifest.corridor_summary.geometric_candidates==4,"one preset yields nine exact artifacts and final manifest")
	expect(built.manifest.candidate_only and not built.manifest.physical_or_economic_authority and built.manifest.contains_preset_source_data,"studio provenance and privacy explicit")
	var atlas:Dictionary=JSON.parse_string(built.files["candidate-atlas.json"].get_string_from_utf8())
	expect(atlas.project==null and atlas.site_bindings.is_empty() and atlas.route_bindings.is_empty(),"studio scaffold cannot activate project")
	var bad:Dictionary=preset.value.duplicate(true);bad.extra=true
	expect(not W.generate(bad).ok,"invalid composite preset refused")


func verify_author_adoption():
	var preset:=F.read_json("res://examples/world.islands.json")
	var author:=F.read_json("res://examples/adoption.islands.json")
	var closed:=F.read_json("res://examples/adoption.islands.closed.json")
	expect(preset.ok and author.ok and closed.ok,"explicit author fixtures load")
	if not preset.ok or not author.ok or not closed.ok:return
	expect(D.check_site(author.value.site_approvals[0]) and D.check_route(author.value.route_approvals[0]),"complete explicit site and route approval contracts")
	var missing:Dictionary=author.value.route_approvals[0].duplicate(true);missing.capacity_source_ref=""
	expect(not D.check_route(missing),"missing author capacity provenance refused")
	missing=author.value.site_approvals[0].duplicate(true);missing.cell_mm=499
	expect(not D.check_site(missing),"site cell scale bound in explicit integer millimetres")
	var adopted:=D.adopt(preset.value,author.value)
	expect(adopted.ok,"valid explicit author adoption connects actual dry path with profile: "+str(adopted.get("error","")))
	if not adopted.ok:return
	expect(adopted.value.approved_sites==3 and adopted.value.enabled_routes==1 and adopted.value.atlas_project_status=="ANALYZED_DESIGN_ONLY" and not adopted.value.regional_complete and adopted.value.all_local_plans_generated,"real economic HOLD with three generated local plans")
	expect(adopted.world.atlas.project==null and adopted.world.atlas.site_bindings.is_empty() and adopted.world.atlas.route_bindings.is_empty() and not adopted.value.physical_or_service_authority and not adopted.value.stock_and_capacity_inferred,"original candidate source not promoted and no invented authority")
	var region:Dictionary=adopted.report.project_report.region
	var sites:=D.lookup(region.sites,"id")
	expect(region.mass_conserved and region.route_capacity_ok and region.mass_balance_g.opening_g==70 and region.mass_balance_g.remaining_g==70 and region.mass_balance_g.final_consumed_g==0,"mass conserved through actual design chain; no imaginary final consumption")
	expect(sites.station.recipes[0].actual_batches==2 and sites.station.ledger.filtered_water.remaining==40 and sites.camp.ledger.filtered_water.unmet==60,"explicit inputs and disconnected camp create actual deficit")


func verify_organic_terrain():
	var expected:Dictionary={"continent":[2036,280,[2036]],"islands":[1797,490,[662,477,246,229,171,12]],"alternate":[2427,306,[2426,1]]}
	var all_heights:Array=[]
	for label in ["continent","islands","alternate"]:
		var input:=F.read_json("res://examples/world.organic."+label+".json")
		expect(input.ok,"organic fixture "+label)
		if not input.ok:return
		var q:Dictionary=input.value.terrain
		var built:=T.generate(q)
		expect(built.ok,"organic generator "+label+" "+str(built.get("error","")))
		if not built.ok:return
		var t:Dictionary=built.value
		var s:Dictionary=t.summary
		expect(t.schema=="wf.terrain.result.v2" and t.algorithm=="integer-organic-terrain-2" and t.parameters.schema=="wf.terrain_params.v2","versioned organic result")
		expect(s.land_samples==expected[label][0] and s.coast_edges_cardinal==expected[label][1] and s.land_component_samples_desc==expected[label][2],"independent integer geography oracle "+label)
		expect(s.runoff_to_sea_cells+s.runoff_to_internal_sink_cells==s.land_samples and s.runoff_conserved and not t.scope.physical_or_service_authority,"conserved downhill graph/no service proof")
		expect(t.landform_bias_centers.size()==(4 if q.landform=="CONTINENT" else q.island_centers),"explicit seeded lobe biases, not component guarantee")
		var locks_ok:=true
		for lock in q.height_locks:
			if t.height_m[int(lock.z)*int(q.width)+int(lock.x)]!=int(lock.height_m):locks_ok=false
		expect(locks_ok,"all authored height locks exact")
		expect(T.audit(q,t).ok,"exact deterministic organic replay")
		var tampered:Dictionary=t.duplicate(true);tampered.height_m[0]+=1
		expect(not T.audit(q,tampered).ok,"changed height even by 1m refused")
		var svg:String=T.svg_text(t)
		expect(svg.contains("organic v2, hillshade") and svg.contains("Coast: %d sample edges"%s.coast_edges_cardinal) and svg.contains("not water volume"),"actual v2 preview labels its presentation layer")
		all_heights.append(t.height_m)
		var bad:Dictionary=q.duplicate(true);bad.erase("coast_warp_permille")
		expect(not T.checked(bad).ok,"missing v2 parameter refused")
		bad=q.duplicate(true);bad.coast_detail_permille=1001
		expect(not T.checked(bad).ok,"out of bounds v2 detail refused")
		bad=q.duplicate(true);bad.ridge_strength_permille=3.5
		expect(not T.checked(bad).ok,"fractional v2 value refused")
		bad=q.duplicate(true);bad.schema="wf.terrain_params.v1"
		expect(not T.checked(bad).ok,"classic source cannot silently acquire optional fields")
	expect(all_heights.size()==3 and all_heights[0]!=all_heights[1] and all_heights[0]!=all_heights[2],"alternate seed and distinct landform are real geometry changes")
	var base:Dictionary=F.read_json("res://examples/world.organic.islands.json").value.terrain
	base.width=32;base.height=32;base.height_locks=[]
	var a:=T.generate(base)
	expect(a.ok,"small organic control baseline")
	if not a.ok:return
	for key in T.ORGANIC_KEYS:
		var changed:Dictionary=base.duplicate(true);changed[key]=0
		var b:=T.generate(changed)
		expect(b.ok and b.value.height_m!=a.value.height_m,"explicit optional control changes actual heights: "+key)


func verify_cartography():
	expect(K.rational(0,0,8)==[0,0,1] and K.rational(2,4,2)==[1,2,1] and K.rational(-2,-4,-2)==[1,2,1],"canonical rational points")
	expect(K.intersection([0,0,-100],[1,0,300],0)==[1,0,4] and K.intersection([1,0,300],[0,0,-100],0)==[1,0,4],"same exact crossing both edge directions")
	var tri:Array=[[0,0,-100],[0,1,300],[1,0,300]]
	var coast:Array=K.line_at(tri,0)
	expect(coast.size()==2 and coast.has([0,1,4]) and coast.has([1,0,4]),"actual triangle sea crossings")
	expect(K.polygon_at(tri,0,true).size()==4 and K.polygon_at(tri,0,false).size()==3,"exact clipped land quadrilateral and water triangle")
	expect(K.line_at([[0,0,0],[1,0,0],[0,1,0]],0).is_empty(),"flat plateau has no arbitrary contour")
	expect(K.line_at([[0,0,0],[1,0,10],[0,1,10]],0).is_empty(),"single touching vertex has no fake line")
	expect(K.line_at([[0,0,0],[1,0,0],[0,1,10]],0).size()==2,"level-collinear edge kept exactly")
	var t:Dictionary={"parameters":{"width":2,"height":2},"height_m":[200,-200,-200,200]}
	var a:=K.line_at(K.triangle(t,0,0,false),0);var b:=K.line_at(K.triangle(t,0,0,true),0)
	expect(a.size()==2 and b.size()==2 and a.has([1,0,2]) and a.has([0,1,2]) and b.has([2,1,2]) and b.has([1,2,2]),"saddle resolved by actual OBJ diagonal, no guessed join")
	expect(K.svg_point([0,0,1],[790,96])=="32.115 88.115","rational projection rounds to centered sample")
	expect(K.segment_key(a[0],a[1])==K.segment_key(a[1],a[0]),"reverse contour edge deduplication")
	var doc:=F.read_json("res://examples/world.organic.continent.json")
	var generated:=T.generate(doc.value.terrain)
	expect(generated.ok,"native source for cartographic presentation")
	if not generated.ok:return
	var before:String=T.json_text(generated.value)
	var grid:String=T.svg_text(generated.value)
	var map:String=K.svg_text(generated.value)
	expect(map.contains('id="interpolated-coast"') and map.contains('class="elevation-contour"') and map.contains('id="land-triangles"') and map.contains("No new height samples") and map.contains("200 m contours"),"map actually clips and contours same heightfield")
	expect(T.json_text(generated.value)==before and T.svg_text(generated.value)==grid,"presentation never mutates source or grid preview")
	expect(map==K.svg_text(generated.value),"cartographic output deterministic")
	expect(not W.save_map({}, "terrain",true,"unused.svg").ok,"unvalidated source cannot export map")


func tiny_flow(y:Array,w:int,h:int,sea:int)->Array:
	var land:Array=[]
	for a in y:land.append(int(a)>sea)
	return T.drain(y,land,w,h,2).flow_to

func verify_hydrology():
	var pit:Array=[]
	for z in 5:
		for x in 5:pit.append(-2 if x in [0,4] or z in [0,4] else (1 if x==2 and z==2 else 5))
	var result:=H.compute(pit,5,5,0,2,tiny_flow(pit,5,5,0))
	expect(result.ok and result.status=="CONDITIONAL_SPILL_POTENTIAL","explicit synthetic ring with dry pit")
	if not result.ok:return
	expect(result.summary.land_samples==9 and result.summary.source_to_dry_sink_land_cells==1 and result.summary.source_to_boundary_connected_land_cells==8 and result.summary.potential_conditional_land_cells==1 and result.summary.potential_outlet_land_cells==9,"exact pit source vs hypothetical contributing-cell accounting")
	expect(result.spill_surface_m[12]==5 and result.fill_gap_m[12]==4 and result.overflow_to_index[12]==6 and result.conditional_overflow[12],"center's hypothetical fill gap and earlier-rank overflow path")
	expect(result.basins.size()==1 and result.basins[0]=={"basin_id":"basin_0001","lowest_sample_index":12,"sample_count":1,"spill_elevation_m":5,"minimum_source_height_m":1,"maximum_fill_gap_m":4,"bounds_samples_xz":[2,2,2,2]},"exact basin identity and extent")
	expect(result.overflow_edges==[[6,0,2,1,false]],"potential downstream contribution carries conditional count even on a downhill edge")
	var enclosed:Array=pit.duplicate();enclosed[12]=-2
	var e:=H.compute(enclosed,5,5,0,2,tiny_flow(enclosed,5,5,0))
	expect(e.ok and not e.boundary_connected_below_sea[12] and e.source_terminal_class[12]==2 and e.summary.enclosed_below_sea_samples==1 and e.summary.source_to_enclosed_below_sea_land_cells==2,"enclosed below-sea basin never seeded as boundary sea")
	expect(e.spill_surface_m[12]==5 and e.fill_gap_m[12]==7 and e.overflow_to_index[12]>=0,"enclosed low sample only a hypothetical fill gap, not zero-level outlet")
	var closed:Array=[];closed.resize(25);closed.fill(5);closed[12]=1
	var c:=H.compute(closed,5,5,0,2,tiny_flow(closed,5,5,0))
	expect(c.ok and c.status=="HOLD_NO_OCEAN_OUTLET" and c.summary.closed_no_outlet_land_cells==25 and c.summary.potential_outlet_land_cells==0 and c.overflow_edges.is_empty() and c.spill_surface_m[12]==null,"closed domain does not invent off-grid outlet")
	var isolated:Array=closed.duplicate();isolated[12]=-2
	var z:=H.compute(isolated,5,5,0,2,tiny_flow(isolated,5,5,0))
	expect(z.ok and z.status=="HOLD_NO_OCEAN_OUTLET" and z.summary.enclosed_below_sea_samples==1 and z.summary.closed_no_outlet_land_cells==24,"enclosed-water-only domain explicitly closed")
	var wet:Array=[];wet.resize(25);wet.fill(-2)
	var w:=H.compute(wet,5,5,0,2,tiny_flow(wet,5,5,0))
	expect(w.ok and w.status=="NO_LAND_SAMPLES" and w.summary.boundary_connected_below_sea_samples==25 and w.summary.potential_outlet_land_cells==0,"all below-sea source does not invent contributing land")
	var independent:Dictionary={"continent":[326,326,13,16,60,115],"islands":[10,7,3,3,6,70],"alternate":[670,653,16,69,243,154]}
	for name in ["continent","islands","alternate"]:
		var preset:=F.read_json("res://examples/world.organic."+name+".json")
		var t:=T.generate(preset.value.terrain)
		expect(t.ok,"actual seeded terrain for hydrology")
		if not t.ok:return
		var before:String=T.json_text(t.value);var mesh:String=T.obj_text(t.value)
		var h:=H.analyze(t.value)
		expect(h.ok,"source-backed optional hydrology result "+name)
		if not h.ok:return
		var d:Dictionary=h.value;var s:Dictionary=d.summary;var x:Array=independent[name]
		expect([s.source_to_dry_sink_land_cells,s.potential_conditional_land_cells,s.land_basins,s.land_fill_gap_samples,s.maximum_land_fill_gap_m,s.potential_edge_count]==x,"independent integer full-grid expected hydrology measures "+name)
		expect(s.source_to_dry_sink_land_cells+s.source_to_boundary_connected_land_cells+s.source_to_enclosed_below_sea_land_cells==s.land_samples and s.potential_outlet_land_cells+s.closed_no_outlet_land_cells==s.land_samples and s.potential_downhill_land_cells+s.potential_conditional_land_cells==s.potential_outlet_land_cells,"strict and potential contributor balances exact")
		var valid:=true
		for i in d.overflow_to_index.size():
			var parent:int=d.overflow_to_index[i]
			if parent>=0 and (d.flood_rank[parent]>=d.flood_rank[i] or d.spill_surface_m[parent]>d.spill_surface_m[i]):valid=false
			if d.conditional_catchment_cells[i]>d.overflow_catchment_cells[i]:valid=false
		expect(valid,"acyclic earlier-rank routes and conditional count bounded")
		expect(T.json_text(t.value)==before and T.obj_text(t.value)==mesh and not d.scope.terrain_modified and not d.scope.actual_water_volume and not d.scope.used_by_site_or_road_constraints and not d.scope.physical_or_service_authority,"optional report never mutates terrain/OBJ or claims physical resource")
		expect(H.audit(t.value,d).ok,"exact hydrology replay")
		var tamper:Dictionary=d.duplicate(true);tamper.summary.potential_conditional_land_cells+=1
		expect(not H.audit(t.value,tamper).ok,"tampered hydrology summary refused")
		expect(H.svg_text(t.value,d,true).contains("Amber is hypothetical, not water") and H.svg_text(t.value,d,false).contains("Original source contributors"),"native grid/cartography analysis labels distinguish scope")
