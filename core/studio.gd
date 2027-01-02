extends RefCounted
## Integrated, local, deterministic authoring of terrain, site and corridor
## candidates. No implicit adoption or economy; preset is explicit source data.
const F=preload("res://core/forge.gd")
const R=preload("res://core/region.gd")
const T=preload("res://core/terrain.gd")
const K=preload("res://core/cartography.gd")
const Q=preload("res://core/siting.gd")
const C=preload("res://core/corridor.gd")
const M=preload("res://core/metric.gd")
const B=preload("res://core/bundle.gd")
const MAX_TOTAL:=16777216

static func generate(spec:Variant)->Dictionary:
	if not spec is Dictionary or spec.size()!=5 or spec.get("schema")!="wf.world_studio.v1" or not R.ascii_id(spec.get("id")) or not spec.get("terrain") is Dictionary or not spec.get("siting") is Dictionary or not spec.get("corridors") is Dictionary:
		return F.issue("Expected wf.world_studio.v1 with id, terrain, siting and corridors.")
	var t:=T.generate(spec.terrain)
	if not t.ok:return F.issue("Terrain: "+str(t.error))
	var sites:=Q.generate(spec.terrain,t.value,spec.siting)
	if not sites.ok:return F.issue("Sites: "+str(sites.error))
	var paths:=C.generate(spec.terrain,t.value,spec.siting,sites.value,spec.corridors)
	if not paths.ok:return F.issue("Corridors: "+str(paths.error))
	var preset:Dictionary={"schema":"wf.world_studio.v1","id":spec.id,"terrain":t.value.parameters,"siting":sites.value.request_params,"corridors":paths.value.request_params}
	var canonical:=T.json_text(preset)
	if canonical.to_utf8_buffer().size()>F.MAX_BYTES:return F.issue("Canonical preset exceeds the local reader limit.")
	var scaffold:=C.atlas_scaffold(sites.value,paths.value)
	return {"ok":true,"preset":preset,"terrain":t.value,"siting":sites.value,"corridors":paths.value,"atlas":scaffold}

static func svg(result:Dictionary,stage:String,cartographic:bool=false)->String:
	match stage:
		"terrain":return K.svg_text(result.terrain) if cartographic else T.svg_text(result.terrain)
		"sites":return Q.svg_text(result.terrain,result.siting,cartographic)
		"corridors":return C.svg_text(result.terrain,result.siting,result.corridors,cartographic)
	return ""

static func save_map(result:Dictionary,stage:String,cartographic:bool,path:String)->Dictionary:
	if not result.get("ok",false) or stage not in ["terrain","sites","corridors"]:return F.issue("A current validated candidate map and explicit stage are required.")
	var body:String=svg(result,stage,cartographic)
	if body.is_empty() or body.to_utf8_buffer().size()>K.MAX_SVG_BYTES:return F.issue("Map preview exceeds bounded SVG size or is unavailable.")
	return T.write_new(path,"svg",body)

static func prepare(spec:Variant)->Dictionary:
	var built:=generate(spec)
	if not built.ok:return built
	var documents:Dictionary={"preset.json":built.preset,"terrain.json":built.terrain,"sites.json":built.siting,"corridors.json":built.corridors,"candidate-atlas.json":built.atlas}
	var files:Dictionary={}
	for n in documents:
		var payload:PackedByteArray=T.json_text(documents[n]).to_utf8_buffer()
		if payload.size()>F.MAX_BYTES:return F.issue("A world studio JSON file exceeds the 2 MiB reader limit.")
		files[n]=payload
	for stage in ["terrain","sites","corridors"]:files[stage+".svg"]=svg(built,stage).to_utf8_buffer()
	files["terrain.obj"]=T.obj_text(built.terrain).to_utf8_buffer()
	var names:Array=files.keys();names.sort()
	var entries:Array=[];var total:=0
	for n in names:
		var bytes:PackedByteArray=files[n]
		total+=bytes.size()
		if total>MAX_TOTAL:return F.issue("World studio export exceeds the 16 MiB data cap.")
		entries.append({"path":n,"bytes":bytes.size(),"sha256":M.digest(bytes)})
	var doc:Dictionary={"schema":"wf.world_studio_export.v1","algorithm":"studio-candidate-pipeline-1","preset_sha256":M.digest(files["preset.json"]),"unit":"m","axes":"xz",
		"candidate_only":true,"physical_or_economic_authority":false,"contains_preset_source_data":true,"terrain_summary":built.terrain.summary,"siting_summary":built.siting.summary,"corridor_summary":built.corridors.summary,"files":entries}
	files["manifest.json"]=T.json_text(doc).to_utf8_buffer()
	return {"ok":true,"files":files,"manifest":doc}

static func write_preset(path:String,preset:Variant)->Dictionary:
	var built:=generate(preset)
	if not built.ok:return built
	return T.write_new(path,"json",T.json_text(built.preset))

static func export_folder(spec:Variant,directory:String)->Dictionary:
	var path:=B.absolute(directory)
	if path.is_empty() or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path):return F.issue("World studio destination must be a new folder, no overwrite.")
	if not DirAccess.dir_exists_absolute(path.get_base_dir()):return F.issue("World studio parent directory must already exist.")
	var built:=prepare(spec)
	if not built.ok:return built
	if DirAccess.make_dir_absolute(path)!=OK:return F.issue("Cannot create world studio folder.")
	var names:Array=built.files.keys();names.erase("manifest.json");names.sort()
	for name in names:
		if not B.write_bytes(path.path_join(name),built.files[name]):return F.issue("Incomplete world studio folder; no valid manifest. Choose a new folder.")
	if not B.write_bytes(path.path_join("manifest.json"),built.files["manifest.json"]):return F.issue("Incomplete world studio manifest. Choose a new folder.")
	return {"ok":true,"candidate_only":true,"files":built.files.size(),"status":built.manifest.corridor_summary.status,"preset_sha256":built.manifest.preset_sha256}

static func validate_folder(spec:Variant,directory:String)->Dictionary:
	var built:=prepare(spec)
	if not built.ok:return built
	var path:=B.absolute(directory)
	if path.is_empty():return F.issue("World studio folder unavailable.")
	var parent:=DirAccess.open(path.get_base_dir())
	if parent==null or parent.is_link(path.get_file()):return F.issue("Linked or unavailable world studio folder.")
	var dir:=DirAccess.open(path)
	if dir==null:return F.issue("World studio folder unavailable.")
	dir.include_hidden=true;dir.include_navigational=false
	var names:=dir.get_files();names.sort()
	var expected:=PackedStringArray(built.files.keys());expected.sort()
	if names!=expected or not dir.get_directories().is_empty():return F.issue("World studio file set differs: unexpected or missing entries.")
	for name in expected:
		if dir.is_link(name):return F.issue("World studio links are not supported.")
		var f:=FileAccess.open(path.path_join(name),FileAccess.READ)
		var bytes:PackedByteArray=built.files[name]
		if f==null or f.get_length()!=bytes.size() or f.get_buffer(f.get_length())!=bytes:return F.issue("World studio file differs from exact replay: "+name)
	return {"ok":true,"candidate_only":true,"files":expected.size(),"status":built.manifest.corridor_summary.status,"preset_sha256":built.manifest.preset_sha256,"source_replayed":true}
