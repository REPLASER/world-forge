extends RefCounted
## Portable architectural blockout, no scripts or external scene dependencies.
const F=preload("res://core/forge.gd")
const MIN_SCALE := 0.5
const MAX_SCALE := 8.0

static func valid_scale(m:float)->bool:
	return is_finite(m) and m>=MIN_SCALE and m<=MAX_SCALE

static func group(parent:Node3D, root:Node3D, title:String) -> Node3D:
	var node:=Node3D.new()
	node.name=title
	parent.add_child(node)
	node.owner=root
	return node

static func prism(dimensions: Vector3, tint: Color) -> BoxMesh:
	var box:=BoxMesh.new()
	box.size=dimensions
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=tint
	mat.roughness=0.92
	box.material=mat
	return box

static func mesh(parent:Node3D, root:Node3D, title:String, model:Mesh, at:Vector3)->MeshInstance3D:
	var item:=MeshInstance3D.new()
	item.name=title
	item.mesh=model
	item.position=at
	parent.add_child(item)
	item.owner=root
	return item

static func cell_center(p:Vector2i, size_m:float, y:float=0.0)->Vector3:
	return Vector3((p.x+0.5)*size_m,y,(p.y+0.5)*size_m)

static func assemble(plan:Variant, size_m:float)->Dictionary:
	var v:=F.validate(plan)
	if not v.ok: return v
	if not valid_scale(size_m): return F.issue("Grid scale must be 0.5-8 metres.")
	var root:=Node3D.new()
	root.name="WorldForgeBlockout"
	root.set_meta("format","wf.blockout.v1")
	root.set_meta("source_plan_schema",plan.schema)
	root.set_meta("source_seed",int(plan.seed))
	root.set_meta("grid_width",int(plan.width))
	root.set_meta("grid_height",int(plan.height))
	root.set_meta("cell_size_m",size_m)
	if plan.has("program"):
		root.set_meta("functional_brief",plan.program.duplicate(true))
		root.set_meta("verified_program_links",v.program_links.duplicate(true))
	var extent:=Vector2(int(plan.width)*size_m,int(plan.height)*size_m)
	mesh(root,root,"Ground",prism(Vector3(extent.x,0.12,extent.y),Color("#adb78e")),Vector3(extent.x*0.5,-0.14,extent.y*0.5))
	var roads:=group(root,root,"Roads")
	var reserves:=group(root,root,"Reserve")
	var buildings:=group(root,root,"Buildings")
	var road_mesh:=prism(Vector3(size_m,0.08,size_m),Color("#9a8263"))
	var reserve_mesh:=prism(Vector3(size_m,0.08,size_m),Color("#5d947d"))
	for q in plan.roads:
		var p:=F.as_vec(q)
		var node:=mesh(roads,root,"Road_%d_%d"%[p.x,p.y],road_mesh,cell_center(p,size_m,-0.04))
		node.set_meta("grid_cell",p)
	for q in plan.get("reserved",[]):
		var p:=F.as_vec(q)
		var node:=mesh(reserves,root,"Reserve_%d_%d"%[p.x,p.y],reserve_mesh,cell_center(p,size_m,-0.04))
		node.set_meta("grid_cell",p)
	var kits:Dictionary=F.checked_catalog(plan.catalog).kits
	var models:Dictionary={}
	var door_ew:=prism(Vector3(size_m*.09,0.06,size_m*.38),Color("#f3d58b"))
	var door_ns:=prism(Vector3(size_m*.38,0.06,size_m*.09),Color("#f3d58b"))
	var h:=maxf(2.0,size_m*1.15)
	for row in plan.buildings:
		var kit:Dictionary=kits[row.kit]
		var turn:=int(row.turns)
		var anchor:=F.as_vec(row.door)
		var local_port:=Vector2i(int(kit.port[0]),int(kit.port[1]))
		var local_face:Vector2i=F.CARD[F.CARD_NAMES.find(kit.port[2])]
		var world_face:=F.spin(local_face,turn)
		var building:=group(buildings,root,str(row.id))
		building.position=cell_center(anchor,size_m)
		# Grid Y maps to world +Z; a clockwise 2D turn is negative Y yaw.
		building.rotation.y=-PI*turn*.5
		building.set_meta("kit_id",row.kit)
		building.set_meta("kit_name",kit.name)
		building.set_meta("turns",turn)
		building.set_meta("variant",int(row.variant))
		building.set_meta("door_cell",anchor)
		building.set_meta("street_cell",anchor+world_face)
		if plan.has("program"):
			var relationships:=[]
			for edge in v.program_links:
				if edge.consumer==row.id or edge.supplier==row.id:relationships.append(edge.duplicate(true))
			building.set_meta("verified_program_links",relationships)
		var style_key: String="%s/%d"%[row.kit,int(row.variant)]
		if not models.has(style_key):
			var color:=Color(str(kit.color)).lightened(minf(.25,.022*int(row.variant)))
			models[style_key]=prism(Vector3(size_m,h,size_m),color)
		for i in kit.cells.size():
			var offset:=F.as_vec(kit.cells[i])-local_port
			var part:=mesh(building,root,"Module_%02d"%i,models[style_key],Vector3(offset.x*size_m,h*.5-.08,offset.y*size_m))
			part.set_meta("local_cell",F.as_vec(kit.cells[i]))
		var door:=Marker3D.new()
		door.name="Door"
		building.add_child(door)
		door.owner=root
		door.position=Vector3(local_face.x*size_m*.5,0,local_face.y*size_m*.5)
		door.set_meta("street_cell",anchor+world_face)
		door.set_meta("facing_grid",world_face)
		# Gold annotation lies just beyond the footprint, over the street;
		# it is not a collision mesh or a physical doorway.
		mesh(door,root,"DoorTick",door_ew if local_face.x!=0 else door_ns,Vector3(local_face.x*size_m*.10,0.035,local_face.y*size_m*.10))
	return {"ok":true,"value":root}

static func write_scene(path:String, plan:Variant, size_m:float)->Dictionary:
	if path.get_extension().to_lower()!="tscn": return F.issue("Scene file must end in .tscn.")
	var made:=assemble(plan,size_m)
	if not made.ok:return made
	var root:Node3D=made.value
	var packed:=PackedScene.new()
	var result:=packed.pack(root)
	root.free()
	if result!=OK:return F.issue("Cannot pack blockout.")
	# All resources are stored as embedded subresources; no scripts/externals.
	result=ResourceSaver.save(packed,path)
	if result!=OK:return F.issue("Cannot save blockout: "+str(result))
	return {"ok":true}
