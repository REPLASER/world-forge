extends RefCounted
## Explicit author-adoption bridge. A generated candidate is never authority
## until a new, separately authored design declaration selects its exact source.
const F=preload("res://core/forge.gd")
const R=preload("res://core/region.gd")
const T=preload("res://core/terrain.gd")
const W=preload("res://core/studio.gd")
const G=preload("res://core/profile.gd")
const A=preload("res://core/atlas.gd")
const B=preload("res://core/bundle.gd")
const M=preload("res://core/metric.gd")
const RT=preload("res://core/road_topology.gd")
const MAX_TOTAL:=33554432
const ORIGIN_POLICY:="CANDIDATE_SAMPLE_AS_LOCAL_ORIGIN"

static func hashes(built:Dictionary)->Dictionary:
	return {"preset_sha256":M.digest(T.json_text(built.preset).to_utf8_buffer()),"siting_result_sha256":M.digest(T.json_text(built.siting).to_utf8_buffer()),"corridor_result_sha256":M.digest(T.json_text(built.corridors).to_utf8_buffer())}

static func template(spec:Variant)->Dictionary:
	var built:=W.generate(spec)
	if not built.ok:return built
	var h:=hashes(built)
	return {"ok":true,"value":{"schema":"wf.world_adoption.v1","id":"adoption_"+str(built.preset.id).left(23),"preset_sha256":h.preset_sha256,"siting_result_sha256":h.siting_result_sha256,
		"corridor_result_sha256":h.corridor_result_sha256,"profile":null,"scenario":null,"site_approvals":[],"route_approvals":[]}}

static func lookup(rows:Array,key:String)->Dictionary:
	var output:Dictionary={}
	for row in rows:output[row[key]]=row
	return output

static func check_site(row:Variant)->bool:
	return row is Dictionary and row.size()==6 and R.ascii_id(row.get("site_id")) and R.ascii_id(row.get("candidate_site_id")) and row.get("decision")=="ACCEPT_DESIGN" and RT.opaque(row.get("source_ref")) and F.valid_int(row.get("cell_mm"),500,8000) and row.get("origin_policy")==ORIGIN_POLICY

static func check_route(row:Variant)->bool:
	return row is Dictionary and row.size()==6 and R.ascii_id(row.get("route_id")) and R.ascii_id(row.get("candidate_route_id")) and row.get("decision")=="ACCEPT_DESIGN" and RT.opaque(row.get("source_ref")) and RT.opaque(row.get("capacity_source_ref")) and RT.opaque(row.get("travel_cost_source_ref"))

static func find_feature(rows:Array,id:String)->Dictionary:
	for f in rows:
		if f.id==id:return f
	return {}

static func adopt(preset:Variant,author:Variant)->Dictionary:
	if not author is Dictionary or author.size()!=9 or author.get("schema")!="wf.world_adoption.v1" or not R.ascii_id(author.get("id")) or not author.get("profile") is Dictionary or not author.get("scenario") is Dictionary or not author.get("site_approvals") is Array or not author.get("route_approvals") is Array:
		return F.issue("Complete explicit wf.world_adoption.v1 profile, scenario and design approvals required. Template is not approval.")
	var world:=W.generate(preset)
	if not world.ok:return world
	var h:=hashes(world)
	for key in h:
		if author.get(key)!=h[key]:return F.issue("Adoption source differs from exact current preset/siting/corridor hash: "+key)
	if author.profile.get("id")!=world.preset.siting.profile_id:return F.issue("Author profile must match the preset's declared candidate role profile.")
	var compiled:=G.compile(author.profile,author.scenario)
	if not compiled.ok:return F.issue("Explicit profile/scenario: "+str(compiled.error))
	var project:Dictionary=compiled.value
	if author.site_approvals.size()!=author.scenario.sites.size() or author.route_approvals.size()!=author.scenario.routes.size():return F.issue("Every explicit scenario site and route requires exactly one approval; no automatic bindings.")
	var candidate_sites:=lookup(world.siting.sites,"site_id");var candidate_routes:=lookup(world.corridors.routes,"route_id")
	var scenario_sites:=lookup(author.scenario.sites,"id");var scenario_routes:=lookup(author.scenario.routes,"id")
	var used_candidates:Dictionary={};var bound_sites:Dictionary={};var used_routes:Dictionary={};var bound_routes:Dictionary={}
	var declared:Dictionary=world.atlas.duplicate(true);declared.id=author.id;declared.project=project
	var features:Array=declared.feature_collection.features
	var site_records:Array=[];var route_records:Array=[]
	var spacing_mm:int=int(world.terrain.parameters.cell_m)*1000
	for row in author.site_approvals:
		if not check_site(row) or not scenario_sites.has(row.site_id) or not candidate_sites.has(row.candidate_site_id) or bound_sites.has(row.site_id) or used_candidates.has(row.candidate_site_id):
			return F.issue("Invalid, unknown or duplicate explicit site design approval.")
		var slot:Dictionary=candidate_sites[row.candidate_site_id];var site:Dictionary=scenario_sites[row.site_id]
		if not (slot.status in ["GENERATED_CANDIDATE","LOCKED_CANDIDATE"]) or slot.sample_xz==null or not slot.reasons.is_empty():return F.issue("Held or absent site cannot be adopted: "+row.candidate_site_id)
		if slot.role_id!=site.archetype:return F.issue("Site candidate role differs from the explicit scenario archetype: "+row.site_id)
		var origin:Array=slot.author_frame_candidate_xz_m
		var cell:int=int(row.cell_mm)
		var x:int=int(origin[0])*1000;var z:int=int(origin[1])*1000
		var extent_mm:Array=[x,z,x+int(site.width)*cell,z+int(site.height)*cell]
		var box:Array=slot.pad_bounds_samples
		var pad_mm:Array=[int(box[0])*spacing_mm,int(box[1])*spacing_mm,int(box[2])*spacing_mm,int(box[3])*spacing_mm]
		if not B.encloses(pad_mm,extent_mm):return F.issue("Local layout extent exceeds the candidate checked sample pad: "+row.site_id)
		var feature:=find_feature(features,row.candidate_site_id)
		if feature.is_empty():return F.issue("Candidate point missing from exact source scaffold.")
		feature.properties["source_state"]="DECLARED_DESIGN"
		feature.properties["design_approval_ref"]=row.source_ref
		feature.properties["original_candidate_status"]=slot.status
		var cell_m:float=float(cell)/1000.0
		declared.site_bindings.append({"feature_id":row.candidate_site_id,"site_id":row.site_id,"source_ref":row.source_ref,"origin_xz":origin.duplicate(),"cell_m":cell_m})
		bound_sites[row.site_id]=row.candidate_site_id;used_candidates[row.candidate_site_id]=true
		site_records.append({"site_id":row.site_id,"candidate_site_id":row.candidate_site_id,"original_candidate_status":slot.status,"role_id":slot.role_id,"origin_xz_m":origin.duplicate(),"cell_mm":cell,"sample_pad_extent_mm":pad_mm,"layout_extent_mm":extent_mm,"origin_policy":ORIGIN_POLICY,"approval_ref":row.source_ref})
	for row in author.route_approvals:
		if not check_route(row) or not scenario_routes.has(row.route_id) or not candidate_routes.has(row.candidate_route_id) or bound_routes.has(row.route_id) or used_routes.has(row.candidate_route_id):
			return F.issue("Invalid, unknown or duplicate explicit route design approval.")
		var candidate:Dictionary=candidate_routes[row.candidate_route_id];var edge:Dictionary=scenario_routes[row.route_id]
		if candidate.status!="GEOMETRIC_CANDIDATE" or candidate.path_xz_m.is_empty() or not candidate.drainage_contact_samples_xz.is_empty():
			return F.issue("Held/disconnected/drainage-contact route cannot be adopted: "+row.candidate_route_id)
		if not bound_sites.has(edge.a) or not bound_sites.has(edge.b) or bound_sites[edge.a]!=candidate.from_site_id or bound_sites[edge.b]!=candidate.to_site_id:
			return F.issue("Route endpoint order differs from explicitly approved site bindings: "+row.route_id)
		# Existing path contact rows are conservative: without an authored
		# topology/capacity model, adopting two such candidates is refused.
		for contact in world.corridors.shared_sample_contacts:
			if contact.route_ids.has(row.candidate_route_id):
				for id in contact.route_ids:
					if used_routes.has(id):return F.issue("Selected routes share non-endpoint samples; explicit topology/capacity authority required.")
		var feature:=find_feature(features,row.candidate_route_id)
		if feature.is_empty():return F.issue("Candidate route missing from exact source scaffold.")
		var state:String="DECLARED_DESIGN" if edge.enabled else "DISABLED"
		feature.properties["source_state"]=state
		feature.properties["original_candidate_status"]=candidate.status
		feature.properties["design_approval_ref"]=row.source_ref
		var binding:Dictionary={"feature_id":row.candidate_route_id,"route_id":row.route_id,"from_feature_id":candidate.from_site_id,"to_feature_id":candidate.to_site_id,
			"binding":"DECLARED_SOURCE","source_state":state,"source_ref":row.source_ref,
			"capacity":{"value":int(edge.capacity),"unit":"g","period":author.scenario.period,"source_ref":row.capacity_source_ref},
			"travel_cost":{"value":int(edge.length),"unit":"PROJECT_LENGTH_UNITS","source_ref":row.travel_cost_source_ref}}
		declared.route_bindings.append(binding)
		used_routes[row.candidate_route_id]=true;bound_routes[row.route_id]=true
		route_records.append({"route_id":row.route_id,"candidate_route_id":row.candidate_route_id,"original_candidate_status":candidate.status,"source_state":state,
			"from_site_id":edge.a,"to_site_id":edge.b,"horizontal_length_m":candidate.horizontal_length_m,"path_sha256":M.digest(T.json_text({"path_xz_m":candidate.path_xz_m}).to_utf8_buffer()),
			"capacity":binding.capacity,"travel_cost":binding.travel_cost,"approval_ref":row.source_ref})
	# No geometry is rewritten. New source explicitly records design declarations
	# separately from immutable generated evidence.
	var raw:PackedByteArray=T.json_text(declared).to_utf8_buffer()
	if not M.source_length_allowed(raw.size()):return F.issue("Declared atlas exceeds existing source cap.")
	var parser:=JSON.new()
	if parser.parse(raw.get_string_from_utf8())!=OK:return F.issue("Declared atlas JSON serialization failed.")
	var source:Dictionary={"ok":true,"data":parser.data,"raw_bytes":raw,"sha256":M.digest(raw)}
	var analyzed:=A.analyze_source(source)
	if not analyzed.ok:return analyzed
	var report:Dictionary=analyzed.value
	if report.errors!=0 or report.project_status!="ANALYZED_DESIGN_ONLY" or report.project_report==null:return F.issue("Explicit adoption did not yield an analyzable atlas project: "+report.project_status)
	# report is freshly generated in-memory. Do not pretend it has been decoded
	# from supplied file bytes; exported file-backed replay is checked separately.
	var bundle:=B.build(source,report)
	if not bundle.ok:return bundle
	var enabled:=0
	for row in route_records:
		if row.source_state=="DECLARED_DESIGN":enabled+=1
	var adoption_doc:Dictionary={"schema":"wf.world_adoption.result.v1","id":author.id,"source_hashes":h,"author_document_sha256":M.digest(T.json_text(author).to_utf8_buffer()),
		"candidate_atlas_sha256":M.digest(T.json_text(world.atlas).to_utf8_buffer()),"declared_atlas_sha256":source.sha256,"scope":"EXPLICIT_AUTHOR_DESIGN_ONLY",
		"site_approvals":site_records,"route_approvals":route_records,"approved_sites":site_records.size(),"enabled_routes":enabled,"disabled_routes":route_records.size()-enabled,
		"atlas_project_status":report.project_status,"atlas_status":report.status,"regional_complete":report.project_report.regional_complete,"all_local_plans_generated":report.project_report.all_local_plans_generated,
		"physical_or_service_authority":false,"geometry_modified":false,"candidate_source_modified":false,"stock_and_capacity_inferred":false}
	return {"ok":true,"value":adoption_doc,"world":world,"declared_source":source,"report":report,"bundle":bundle}

static func prepare(preset:Variant,author:Variant)->Dictionary:
	var built:=adopt(preset,author)
	if not built.ok:return built
	return _prepare_adopted(built,author)

static func _prepare_adopted(built:Dictionary,author:Dictionary)->Dictionary:
	var files:Dictionary={"preset.json":T.json_text(built.world.preset).to_utf8_buffer(),"author-approval.json":T.json_text(author).to_utf8_buffer(),
		"candidate-atlas.json":T.json_text(built.world.atlas).to_utf8_buffer(),"declared-atlas.json":built.declared_source.raw_bytes,
		"atlas-report.json":A.report_text(built.report).to_utf8_buffer(),"adoption-report.json":T.json_text(built.value).to_utf8_buffer()}
	for n in built.bundle.files:files["bundle/"+str(n)]=built.bundle.files[n]
	var names:Array=files.keys();names.sort()
	var total:=0;var entries:Array=[]
	for n in names:
		var bytes:PackedByteArray=files[n]
		total+=bytes.size()
		if total>MAX_TOTAL:return F.issue("Adoption export exceeds bounded 32 MiB data cap.")
		entries.append({"path":n,"bytes":bytes.size(),"sha256":M.digest(bytes)})
	var doc:Dictionary={"schema":"wf.world_adoption_export.v1","source_hashes":built.value.source_hashes,"author_document_sha256":built.value.author_document_sha256,"declared_atlas_sha256":built.value.declared_atlas_sha256,
		"atlas_status":built.value.atlas_status,"atlas_project_status":built.value.atlas_project_status,"regional_complete":built.value.regional_complete,"all_local_plans_generated":built.value.all_local_plans_generated,
		"physical_or_service_authority":false,"contains_author_data_and_raw_declared_atlas":true,"files":entries}
	files["manifest.json"]=T.json_text(doc).to_utf8_buffer()
	return {"ok":true,"files":files,"manifest":doc,"adoption":built.value}

static func export_folder(preset:Variant,author:Variant,directory:String)->Dictionary:
	var path:=B.absolute(directory)
	if path.is_empty() or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path):return F.issue("Adoption output must be a new folder; no overwrite.")
	if not DirAccess.dir_exists_absolute(path.get_base_dir()):return F.issue("Adoption parent directory must already exist.")
	var built:=prepare(preset,author)
	if not built.ok:return built
	if DirAccess.make_dir_absolute(path)!=OK or DirAccess.make_dir_absolute(path.path_join("bundle"))!=OK:return F.issue("Cannot create adoption folder. No valid outer manifest.")
	var names:Array=built.files.keys();names.erase("manifest.json");names.erase("bundle/manifest.json");names.sort()
	for n in names:
		if not B.write_bytes(path.path_join(n),built.files[n]):return F.issue("Incomplete adoption folder; no valid outer manifest. Choose a new folder.")
	if not B.write_bytes(path.path_join("bundle/manifest.json"),built.files["bundle/manifest.json"]):return F.issue("Incomplete portable bundle; no valid outer manifest.")
	if not B.write_bytes(path.path_join("manifest.json"),built.files["manifest.json"]):return F.issue("Incomplete adoption manifest.")
	return {"ok":true,"files":built.files.size(),"atlas_status":built.manifest.atlas_status,"regional_complete":built.manifest.regional_complete,"local_plans":built.manifest.all_local_plans_generated,"physical_or_service_authority":false}

# Resume an existing export, not a new approval. Only fixed local filenames
# are read. Never follow paths in a supplied manifest or load exported scenes.
const MAX_RESUME_ENTRIES:=128
const OUTER_FILES:=["adoption-report.json","atlas-report.json","author-approval.json","candidate-atlas.json","declared-atlas.json","manifest.json","preset.json"]

static func _plain_dir(directory:String)->Dictionary:
	var path:String=directory.replace("\\","/").trim_suffix("/")
	if path.is_empty() or path.length()>2048 or path.begins_with("//"):
		return F.issue("Select an ordinary absolute local design folder.")
	var start:String="/"
	var tail:String=path.substr(1)
	if OS.get_name()=="Windows":
		if path.length()<4 or path.substr(1,2)!=":/" or not "ABCDEFGHIJKLMNOPQRSTUVWXYZ".contains(path.substr(0,1).to_upper()):
			return F.issue("Use a local drive path, not a network or device path.")
		start=path.left(3);tail=path.substr(3)
	elif not path.begins_with("/"):
		return F.issue("Use an absolute local folder path.")
	var parts:=tail.split("/",true)
	if parts.size()>64:return F.issue("Design path is too deep.")
	var cursor:String=start
	var directory_handle:=DirAccess.open(cursor)
	if directory_handle==null:return F.issue("Design folder root unavailable.")
	for part in parts:
		if part.is_empty() or part=="." or part==".." or part.contains(":") or part.ends_with(".") or part.ends_with(" "):
			return F.issue("Ambiguous design folder path.")
		# Check every component BEFORE opening it. On Windows Godot is_link
		# checks FILE_ATTRIBUTE_REPARSE_POINT, including directory junctions.
		if directory_handle.is_link(part) or not directory_handle.dir_exists(part):
			return F.issue("Linked or unavailable design directory.")
		cursor=cursor.path_join(part)
		directory_handle=DirAccess.open(cursor)
		if directory_handle==null:return F.issue("Design directory unavailable.")
	return {"ok":true,"path":cursor,"dir":directory_handle}

static func _directory_entries(directory:DirAccess)->Dictionary:
	directory.include_hidden=true;directory.include_navigational=false
	if directory.list_dir_begin()!=OK:return F.issue("Cannot list design directory.")
	var names:Array=[];var dirs:Array=[]
	var name:String=directory.get_next()
	while not name.is_empty():
		if names.size()+dirs.size()>=MAX_RESUME_ENTRIES or directory.is_link(name) or name.contains("/") or name.contains("\\") or name.contains(":"):
			directory.list_dir_end()
			return F.issue("Linked, ambiguous or oversized design directory.")
		if directory.current_is_dir():dirs.append(name)
		else:names.append(name)
		name=directory.get_next()
	directory.list_dir_end()
	names.sort();dirs.sort()
	return {"ok":true,"files":names,"dirs":dirs}

static func _design_entries(directory:String)->Dictionary:
	var outer:=_plain_dir(directory)
	if not outer.ok:return outer
	var listed:=_directory_entries(outer.dir)
	if not listed.ok:return listed
	if listed.dirs!=["bundle"] or listed.files!=OUTER_FILES:return F.issue("Adoption file or directory set differs.")
	var inner:=_plain_dir(str(outer.path).path_join("bundle"))
	if not inner.ok:return inner
	var sub:=_directory_entries(inner.dir)
	if not sub.ok:return sub
	if not sub.dirs.is_empty():return F.issue("Unexpected bundle subdirectories.")
	return {"ok":true,"path":outer.path,"outer":listed.files,"inner":sub.files}

static func _read_design_file(path:String,name:String,limit:int,expected_size:int=-1)->Dictionary:
	# path is the parent directory; name is fixed code or an independently
	# reproduced export filename, never an input manifest path.
	var folder:=_plain_dir(path)
	if not folder.ok:return folder
	var dir:DirAccess=folder.dir
	if dir.is_link(name) or not dir.file_exists(name):return F.issue("Linked or unavailable design file: "+name)
	var f:=FileAccess.open(str(folder.path).path_join(name),FileAccess.READ)
	if f==null:return F.issue("Cannot read design file: "+name)
	var length:int=f.get_length()
	if length<0 or length>limit or (expected_size>=0 and length!=expected_size):
		f.close()
		return F.issue("Design file size differs or exceeds cap: "+name)
	var bytes:=f.get_buffer(length)
	var stable:bool=bytes.size()==length and f.get_length()==length
	f.close()
	if not stable:return F.issue("Design file changed during read: "+name)
	return {"ok":true,"bytes":bytes}

static func _parse_design_input(path:String,name:String)->Dictionary:
	var raw:=_read_design_file(path,name,F.MAX_BYTES)
	if not raw.ok:return raw
	var json:=JSON.new()
	if json.parse(raw.bytes.get_string_from_utf8())!=OK or not json.data is Dictionary:
		return F.issue("Invalid design JSON: "+name)
	return {"ok":true,"value":json.data}

static func _verify_prepared_folder(files:Dictionary,directory:String)->Dictionary:
	var listing:=_design_entries(directory)
	if not listing.ok:return listing
	var outer:Array=[];var inner:Array=[]
	for name in files:
		if str(name).begins_with("bundle/"):inner.append(str(name).get_file())
		else:outer.append(name)
	outer.sort();inner.sort()
	if listing.outer!=outer or listing.inner!=inner:return F.issue("Adoption file set differs.")
	# Existing 32 MiB data limit excludes the outer manifest. Match the exact
	# reconstructed byte lengths rather than trusting sizes supplied by files.
	var total:=0
	for name in files:
		var bytes:PackedByteArray=files[name]
		total+=bytes.size()
		if total>MAX_TOTAL+F.MAX_BYTES:return F.issue("Adoption replay exceeds bounded data and manifest caps.")
		var parent:String=listing.path if not str(name).begins_with("bundle/") else str(listing.path).path_join("bundle")
		var read:=_read_design_file(parent,str(name).get_file(),bytes.size(),bytes.size())
		if not read.ok:return read
		if read.bytes!=bytes:return F.issue("Adoption file differs from exact replay: "+str(name))
	return {"ok":true,"files":files.size()}

static func open_design_folder(directory:String)->Dictionary:
	# No mutation, no adoption from manifest metadata; all approvals must
	# already exist as the exact independently validated source documents.
	var listing:=_design_entries(directory)
	if not listing.ok:return listing
	var path:String=listing.path
	var preset:=_parse_design_input(path,"preset.json")
	if not preset.ok:return preset
	var author:=_parse_design_input(path,"author-approval.json")
	if not author.ok:return author
	var adopted:=adopt(preset.value,author.value)
	if not adopted.ok:return adopted
	var prepared:=_prepare_adopted(adopted,author.value)
	if not prepared.ok:return prepared
	var validated:=_verify_prepared_folder(prepared.files,path)
	if not validated.ok:return validated
	# Retain the exact replay snapshot only in memory, for a second byte check
	# after explicit consent. No second geography/economy calculation needed.
	return {"ok":true,"path":path,"author":author.value,"adopted":adopted,"files":prepared.files}

static func recheck_design_folder(snapshot:Dictionary)->Dictionary:
	return _verify_prepared_folder(snapshot.files,snapshot.path)

static func validate_folder(preset:Variant,author:Variant,directory:String)->Dictionary:
	var built:=prepare(preset,author)
	if not built.ok:return built
	# Preserve the existing CLI relative/res:// output interpretation.
	var verified:=_verify_prepared_folder(built.files,B.absolute(directory))
	if not verified.ok:return verified
	return {"ok":true,"files":built.files.size(),"atlas_status":built.manifest.atlas_status,"regional_complete":built.manifest.regional_complete,"source_replayed":true,"physical_or_service_authority":false}
