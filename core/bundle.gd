extends RefCounted
## Engine-neutral, replayable bundle. Never embeds the source bytes or arbitrary
## source properties. Known authored names/IDs/geometry may still be sensitive.
const F=preload("res://core/forge.gd")
const A=preload("res://core/atlas.gd")
const M=preload("res://core/metric.gd")
const P=preload("res://core/project.gd")
const R=preload("res://core/region.gd")
const MAX_TOTAL:=16777216
const MAX_WORLD:=4194304
const CSV_HEADER:="site_id,building_id,kit_id,variant,turns,placement_status,local_anchor_x_m,local_anchor_z_m,local_door_x_m,local_door_z_m,derived_world_anchor_x_m,derived_world_anchor_z_m,derived_world_door_x_m,derived_world_door_z_m,world_elevation_m"

static func json_bytes(data:Variant)->PackedByteArray:
	return (JSON.stringify(data,"\t",true,true)+"\n").to_utf8_buffer()

static func subset(d:Dictionary,keys:Array)->Dictionary:
	var out:Dictionary={}
	for key in keys:
		if d.has(key):out[key]=d[key]
	return out.duplicate(true)

static func sanitize_plan(plan:Dictionary)->Dictionary:
	# Preserve standard plan/kit geometry and semantics only, never arbitrary
	# source extensions or property bags attached to the catalog.
	var value:Dictionary=subset(plan,["schema","algorithm","attempt","seed","width","height","target","roads","reserved"])
	var kits:Array=[]
	for kit in plan.catalog.kits:kits.append(subset(kit,["id","name","color","variants","cells","port"]))
	value["catalog"]={"schema":"wf.catalog.v1","kits":kits}
	var buildings:Array=[]
	for row in plan.buildings:buildings.append(subset(row,["id","kit","door","turns","variant"]))
	value["buildings"]=buildings
	var links:Array=[]
	for link in plan.program.links:links.append(subset(link,["resource","supplier","consumer","capacity","max_steps"]))
	value["program"]={"schema":plan.program.schema,"quotas":plan.program.quotas.duplicate(true),"max_occupied_cells":plan.program.max_occupied_cells,"links":links}
	return value

static func extent(origin:Array,plan:Dictionary,m:float)->Array:
	return [float(origin[0]),float(origin[1]),float(origin[0])+int(plan.width)*m,float(origin[1])+int(plan.height)*m]

static func encloses(frame:Array,e:Array)->bool:
	return frame[0]<=e[0] and frame[1]<=e[1] and frame[2]>=e[2] and frame[3]>=e[3]

static func overlap(a:Array,b:Array)->bool:
	# Positive-area extent intersection, not physical collision or terrain.
	return minf(float(a[2]),float(b[2]))>maxf(float(a[0]),float(b[0])) and minf(float(a[3]),float(b[3]))>maxf(float(a[1]),float(b[1]))

static func decimal(v:float)->String:
	return JSON.stringify(v,"",true,true)

static func placement_lines(site:Dictionary,plan:Dictionary)->Dictionary:
	var cat:=F.checked_catalog(plan.catalog)
	if not cat.ok:return cat
	var lines:=PackedStringArray()
	var m:float=site.cell_m
	var origin:Array=site.author_origin_xz_m
	for row in plan.buildings:
		if not R.ascii_id(row.id) or not R.ascii_id(row.kit) or not R.ascii_id(site.site_id):return F.issue("Unsafe placement identifier.")
		var kit:Dictionary=cat.kits[row.kit]
		var face:Vector2i=F.spin(F.CARD[F.CARD_NAMES.find(kit.port[2])],int(row.turns))
		var anchor_x:float=(float(row.door[0])+0.5)*m
		var anchor_z:float=(float(row.door[1])+0.5)*m
		var door_x:float=anchor_x+float(face.x)*m*0.5
		var door_z:float=anchor_z+float(face.y)*m*0.5
		var cols:=PackedStringArray([site.site_id,row.id,row.kit,str(int(row.variant)),str(int(row.turns)),site.placement_status,
			decimal(anchor_x),decimal(anchor_z),decimal(door_x),decimal(door_z)])
		if site.placement_status=="DERIVED_XZ_UNVERIFIED":
			cols.append_array(PackedStringArray([decimal(float(origin[0])+anchor_x),decimal(float(origin[1])+anchor_z),decimal(float(origin[0])+door_x),decimal(float(origin[1])+door_z)]))
		else:cols.append_array(PackedStringArray(["","","",""]))
		cols.append("") # unknown world elevation
		lines.append(",".join(cols))
	return {"ok":true,"lines":lines}

static func build(source:Dictionary,report:Variant,report_bytes:PackedByteArray=PackedByteArray())->Dictionary:
	var audit:=A.audit_source(source,report,report_bytes)
	if not audit.ok:return audit
	var fresh:=A.analyze_source(source)
	if not fresh.ok:return fresh
	var atlas:Dictionary=fresh.value
	if atlas.frame.kind!="LOCAL_PROJECTED_XZ" or atlas.project_report==null:return F.issue("Bundle requires an explicitly bound local-metre atlas project. CRS/project HOLD cannot export world placements.")
	var world:Dictionary={"schema":"wf.world_bundle.world.v1","atlas_id":atlas.id,"profile_id":atlas.profile_id,"source_sha256":source.sha256,
		"atlas_status":atlas.status,"atlas_project_status":atlas.project_status,"frame":subset(atlas.frame,["kind","id","unit","axes","bounds"]),
		"raw_source_embedded":false,"derived_data_may_be_sensitive":true,"physical_or_service_authority":false,"world_elevation_status":"UNKNOWN_NOT_EXPORTED",
		"region_design_balance":atlas.project_report.region.duplicate(true),"features":[],"routes":[],"sites":[],"atlas_diagnostics":[],"placement_diagnostics":[]}
	for f in atlas.features_parsed:
		var kind:String=A.feature_kind(f)
		if not A.appropriate(kind,f.geometry.type):kind="UNMAPPED"
		var props:Variant=f.get("properties")
		var status:Variant=props.get("source_state") if props is Dictionary else null
		if not (status in ["DECLARED_DESIGN","DISABLED","GEOMETRIC_CANDIDATE"]):status=null
		world.features.append({"source_id":f.id,"kind":kind,"source_state":status,"author_geometry":subset(f.geometry,["type","coordinates"])})
	for row in atlas.route_bindings:
		var item:Dictionary=subset(row,["feature_id","route_id","from_feature_id","to_feature_id","binding","source_state","status","geometric_length_m"])
		item["capacity"]=subset(row.capacity,["value","unit","period"])
		item["travel_cost"]=subset(row.travel_cost,["value","unit"])
		world.routes.append(item)
	for q in atlas.diagnostics:world.atlas_diagnostics.append(subset(q,["level","code","ids"]))
	var plans:Dictionary={}
	var files:Dictionary={}
	var planned:=0
	for rec in atlas.site_exports:
		var item:Dictionary={"site_id":rec.site_id,"feature_id":rec.feature_id,"author_origin_xz_m":rec.origin_xz.duplicate(),"cell_m":rec.cell_m,
			"axis_order":"xz","layout_status":rec.layout_status,"planned_building_total":rec.planned_building_total,"local_plan_file":null,"derived_extent_xz_m":null,
			"placement_status":"HOLD_NO_LOCAL_PLAN","placement_count":0}
		if rec.layout_status=="planned":
			var plan:=P.extract(atlas.project_report,rec.site_id)
			if not plan.ok:return plan
			var clean:=sanitize_plan(plan.value)
			var verified:=F.validate(clean)
			if not verified.ok:return verified
			var name:String="site_"+str(rec.site_id)+".json"
			var payload:=json_bytes(clean)
			if payload.size()>F.MAX_BYTES:return F.issue("A bundled local plan exceeds the 2 MiB reader limit.")
			files[name]=payload
			plans[rec.site_id]=clean
			planned+=1
			item.local_plan_file=name
			item.derived_extent_xz_m=extent(item.author_origin_xz_m,clean,float(item.cell_m))
			item.placement_count=clean.buildings.size()
			item.placement_status="DERIVED_XZ_UNVERIFIED"
			if not encloses(world.frame.bounds,item.derived_extent_xz_m):
				item.placement_status="HOLD_EXTENT_OUTSIDE_FRAME"
				world.placement_diagnostics.append({"code":"HOLD_EXTENT_OUTSIDE_FRAME","site_ids":[rec.site_id]})
		else:
			world.placement_diagnostics.append({"code":"HOLD_NO_LOCAL_PLAN","site_ids":[rec.site_id]})
		world.sites.append(item)
	for i in world.sites.size():
		var a:Dictionary=world.sites[i]
		if a.derived_extent_xz_m==null:continue
		for j in range(i+1,world.sites.size()):
			var b:Dictionary=world.sites[j]
			if b.derived_extent_xz_m!=null and overlap(a.derived_extent_xz_m,b.derived_extent_xz_m):
				if a.placement_status=="DERIVED_XZ_UNVERIFIED":a.placement_status="HOLD_EXTENT_OVERLAP"
				if b.placement_status=="DERIVED_XZ_UNVERIFIED":b.placement_status="HOLD_EXTENT_OVERLAP"
				world.placement_diagnostics.append({"code":"HOLD_EXTENT_OVERLAP","site_ids":[a.site_id,b.site_id]})
	var lines:=PackedStringArray([CSV_HEADER])
	var placements:=0
	for item in world.sites:
		if not plans.has(item.site_id):continue
		var rows:=placement_lines(item,plans[item.site_id])
		if not rows.ok:return rows
		lines.append_array(rows.lines)
		placements+=rows.lines.size()
	world["bundle_status"]="HOLD" if atlas.status!="PASS_DESIGN_ONLY" or not world.placement_diagnostics.is_empty() else "DESIGN_ONLY"
	world["placement_rows"]=placements
	world["planned_site_count"]=planned
	world["placement_basis"]="LOCAL_GRID_ANCHOR_AND_ANNOTATION_PLUS_AUTHOR_ORIGIN_XZ; NO_ELEVATION_OR_PHYSICAL_VALIDATION"
	files["world.json"]=json_bytes(world)
	files["placements.csv"]=("\n".join(lines)+"\n").to_utf8_buffer()
	var names:Array=files.keys()
	names.sort()
	var manifest_rows:Array=[]
	var total:=0
	for name in names:
		var bytes:PackedByteArray=files[name]
		total+=bytes.size()
		if bytes.size()>MAX_WORLD or total>MAX_TOTAL:return F.issue("Bundle exceeds bounded portable data size.")
		manifest_rows.append({"path":name,"bytes":bytes.size(),"sha256":M.digest(bytes)})
	var proof_hash:String=M.digest(A.report_text(atlas).to_utf8_buffer())
	var manifest:Dictionary={"schema":"wf.world_bundle.v1","algorithm":"portable-world-bundle-1","source_sha256":source.sha256,
		"atlas_replay_sha256":proof_hash,"unit":"m","axis_order":"xz","status":world.bundle_status,"world_elevation_status":"UNKNOWN_NOT_EXPORTED",
		"raw_source_embedded":false,"derived_data_may_be_sensitive":true,"physical_or_service_authority":false,"site_count":world.sites.size(),
		"planned_site_count":planned,"placement_rows":placements,"files":manifest_rows}
	files["manifest.json"]=json_bytes(manifest)
	return {"ok":true,"files":files,"manifest":manifest,"world":world}

static func absolute(path:String)->String:
	if path.is_empty():return ""
	if path.begins_with("res://") or path.begins_with("user://"):return ProjectSettings.globalize_path(path).simplify_path()
	if path.is_absolute_path():return path.simplify_path()
	return ProjectSettings.globalize_path("res://"+path).simplify_path()

static func write_bytes(path:String,bytes:PackedByteArray)->bool:
	if FileAccess.file_exists(path):return false
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return false
	f.store_buffer(bytes);f.flush()
	var good:bool=f.get_error()==OK
	f.close()
	return good

static func export_bundle(source:Dictionary,report:Variant,directory:String,report_bytes:PackedByteArray=PackedByteArray())->Dictionary:
	var path:=absolute(directory)
	if path.is_empty() or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path):return F.issue("Bundle destination must be a new folder; no overwrite.")
	if not DirAccess.dir_exists_absolute(path.get_base_dir()):return F.issue("Bundle parent directory must already exist.")
	var built:=build(source,report,report_bytes)
	if not built.ok:return built
	if DirAccess.make_dir_absolute(path)!=OK:return F.issue("Cannot create new bundle folder.")
	var names:Array=built.files.keys()
	names.erase("manifest.json");names.sort()
	for name in names:
		if not write_bytes(path.path_join(name),built.files[name]):return F.issue("Incomplete bundle folder; no valid manifest. Choose a new folder.")
	if not write_bytes(path.path_join("manifest.json"),built.files["manifest.json"]):return F.issue("Incomplete bundle manifest. Choose a new folder.")
	return {"ok":true,"status":built.manifest.status,"sites":built.manifest.site_count,"planned_sites":built.manifest.planned_site_count,"placement_rows":built.manifest.placement_rows,
		"raw_source_embedded":false,"derived_data_may_be_sensitive":true}

static func validate_bundle(source:Dictionary,report:Variant,directory:String,report_bytes:PackedByteArray=PackedByteArray())->Dictionary:
	var rebuilt:=build(source,report,report_bytes)
	if not rebuilt.ok:return rebuilt
	var path:=absolute(directory)
	if path.is_empty():return F.issue("Bundle folder unavailable.")
	var parent:=DirAccess.open(path.get_base_dir())
	if parent==null or parent.is_link(path.get_file()):return F.issue("Linked or unavailable bundle folder.")
	var dir:=DirAccess.open(path)
	if dir==null:return F.issue("Bundle folder unavailable.")
	dir.include_hidden=true
	dir.include_navigational=false
	var names:=dir.get_files()
	names.sort()
	var expected:=PackedStringArray(rebuilt.files.keys());expected.sort()
	if names!=expected or not dir.get_directories().is_empty():return F.issue("Bundle file set differs, unexpected or missing entries.")
	for name in expected:
		if dir.is_link(name):return F.issue("Bundle links are not supported.")
		var f:=FileAccess.open(path.path_join(name),FileAccess.READ)
		var bytes:PackedByteArray=rebuilt.files[name]
		if f==null or f.get_length()!=bytes.size() or f.get_buffer(f.get_length())!=bytes:return F.issue("Bundle file differs from exact replay: "+name)
	return {"ok":true,"status":rebuilt.manifest.status,"sites":rebuilt.manifest.site_count,"planned_sites":rebuilt.manifest.planned_site_count,"placement_rows":rebuilt.manifest.placement_rows,"source_replayed":true}
