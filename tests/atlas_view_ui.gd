extends SceneTree
## Pure frozen-vector oracles, exact old exports and actual native atlas
## controls. A status/legend is presentation, not terrain or physical approval.
const F=preload("res://core/forge.gd")
const W=preload("res://core/studio.gd")
const D=preload("res://core/adoption.gd")
const T=preload("res://core/terrain.gd")
const H=preload("res://core/metric.gd")
const A=preload("res://ui/atlas_view_metrics.gd")
const R=preload("res://core/region.gd")
const BASELINE_COMMIT:="02b5f7be20c7cfd78e1ea10874e4cf71f11f02ac"
const BASELINE_SOURCE_PIN:="97ae66b49602dd5d93608bab98c5c865466870d1d9319dbe2620e7294b3026fa"
const WINDOWS_FIXTURE_PIN:="0da5bdb9a7b53bc3e1dbc0fc1a4a1fe2d381bb646d298b28af950bf8740e2abc"
const BASELINE_ENGINE:="4.8.stable.official.6b1d9928d"
var checks:=0
var failures:=0
var points_checked:=0
var vectors:Dictionary={}
var legacy:Dictionary={}
var actual:=false

func expect(ok:bool,msg:String):
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)

func _initialize():call_deferred("_run")
func finish():
	print("ATLAS_MODEL_POINTS ",points_checked)
	print("WORLD_ATLAS_UI %d/%d; failures=%d"%[checks-failures,checks,failures])
	quit(0 if failures==0 else 2)

func vec(x:Array)->Vector2:return Vector2(float(x[0]),float(x[1]))

func capture(path:String)->bool:
	var im:=root.get_texture().get_image()
	return im!=null and not im.is_empty() and im.save_png(path)==OK

func find_row(rows:Array,key:String,value:String)->Dictionary:
	for row in rows:
		if row.get(key)==value:return row
	return {}

func pin(studio)->String:
	return T.json_text({"source":studio.source,"result":studio.result,"author":studio.author_doc,"adopted":studio.author_result,"dirty":studio.dirty})

func contained(parent:Control,item:Control)->bool:
	var a:=parent.get_global_rect();var b:=item.get_global_rect()
	return b.position.x>=a.position.x-.5 and b.position.y>=a.position.y-.5 and b.end.x<=a.end.x+.5 and b.end.y<=a.end.y+.5 and item.is_visible_in_tree()

func model_center(sample:Array,w:int,h:int,control:Vector2,texture:Vector2)->Vector2:
	var raw:float=minf(790.0/w,510.0/h)
	var fit:float=minf(control.x/texture.x,control.y/texture.y)
	return (control-texture*fit)*.5+(Vector2(12,12)+(vec(sample)+Vector2(.5,.5))*raw)*fit

func probe_vector(case:Dictionary):
	var metric:=A.metric_frame(case.metric_frame)
	expect(metric.ok and metric.extent_m==Vector2i(23750,15750),case.case+" exact 95×63 intervals")
	for site in case.sites:
		var result:=A.site_view(metric,site)
		expect(result.symbol==site.expect_symbol and result.detail==site.expect_detail and result.sample==site.sample_xz,case.case+" "+site.site_id+" exact symbol")
	for route in case.routes:
		var result:=A.route_view(metric,route)
		expect(result.stroke==route.expect_stroke and result.samples==route.path_samples_xz,case.case+" "+route.route_id+" exact ordered samples")
	for view in case.views:
		var bar:=A.scale_bar(metric,vec(view.sample_origin_px),vec(view.sample_east_px),vec(view.sample_south_px),float(view.budget_px))
		expect(bar.available and bar.bar_m==view.bar_m and absf(bar.bar_px-float(view.bar_px))<=.5,case.case+" modeled nice metre scale")
		var valid:=true
		for row in view.sites:
			var site:=find_row(case.sites,"site_id",row.site_id)
			if row.anchor_px==null:
				valid=valid and site.sample_xz==null;continue
			var p:=model_center(site.sample_xz,metric.width,metric.height,vec(view.control_px),vec(view.modeled_texture_px))
			valid=valid and p.distance_to(vec(row.anchor_px))<.01;points_checked+=1
		for row in view.routes:
			var route:=find_row(case.routes,"route_id",row.route_id)
			valid=valid and row.point_count==route.path_samples_xz.size() and row.projected_px.size()==row.point_count
			for i in range(int(row.point_count)):
				var p:=model_center(route.path_samples_xz[i],metric.width,metric.height,vec(view.control_px),vec(view.modeled_texture_px))
				valid=valid and p.distance_to(vec(row.projected_px[i]))<.01;points_checked+=1
		expect(valid,case.case+" independent projected vertices and points")
	var bad:Dictionary=case.metric_frame.duplicate(true);bad.frame.sample_extents_xz_m=[0,0,24000,16000]
	expect(not A.metric_frame(bad).ok and not A.metric_frame(case.metric_frame,true).ok,"reject padded extent / dirty")
	bad=case.metric_frame.duplicate(true);bad.frame.unit="degree"
	expect(not A.metric_frame(bad).ok,"reject unknown metrics")
	expect(not A.scale_bar(metric,Vector2.ZERO,Vector2.ZERO,Vector2(0,10),100).available and not A.scale_bar(metric,Vector2.ZERO,Vector2(100,0),Vector2(0,5),100).available,"reject degenerate/nonuniform transform")
	var wrong:=A.route_view(metric,{"status":"GEOMETRIC_CANDIDATE","path_samples_xz":[[0,0],[1,1]]})
	expect(wrong.stroke=="NONE" and wrong.samples.is_empty(),"reject injected diagonal path")

func attr(line:String,key:String)->String:
	var token:String=" "+key+"=\"";var i:int=line.find(token)
	if i<0:return ""
	i+=token.length();var j:int=line.find("\"",i)
	return line.substr(i,j-i) if j>=i else ""

# Group fills by geometry, not tint or SVG grouping order. The old and new
# presentation use the identical rational polygons/contours/coast pieces.
func geometry(svg:String)->Dictionary:
	var out:Dictionary={"water":[],"land":[],"coast":[],"contours":[],"drain":[],"locks":[],"pads":[],"routes":[]}
	var group:=""
	for line in svg.split("\n"):
		if line=='<g id="water-triangles">':group="water";continue
		if line=='<g id="land-triangles">':group="land";continue
		if line=="</g>":group="";continue
		if not group.is_empty() and line.begins_with("<path "):
			for poly in attr(line,"d").split(" Z",false):
				if not poly.strip_edges().is_empty():out[group].append(poly.strip_edges())
		elif line.begins_with('<path id="interpolated-coast"'):
			out.coast.append([attr(line,"data-segments"),attr(line,"d")])
		elif line.begins_with('<path class="elevation-contour"'):
			out.contours.append([attr(line,"data-height-m"),attr(line,"data-segments"),attr(line,"d")])
		elif line.begins_with("<line x1=") and float(attr(line,"x1"))<840.0:
			out.drain.append([attr(line,"x1"),attr(line,"y1"),attr(line,"x2"),attr(line,"y2")])
		elif line.begins_with("<circle cx=") and attr(line,"r")=="3.2" and float(attr(line,"cx"))<840.0:
			out.locks.append([attr(line,"cx"),attr(line,"cy"),attr(line,"r")])
		elif line.begins_with("<rect ") and attr(line,"stroke-dasharray")=="3 2":
			out.pads.append([attr(line,"x"),attr(line,"y"),attr(line,"width"),attr(line,"height")])
		elif line.begins_with("<polyline "):
			out.routes.append([attr(line,"points"),attr(line,"stroke-dasharray")])
	out.water.sort();out.land.sort()
	return out

# All platforms keep the independent frozen source vectors and the exact
# prior-output gate. Linux additionally replays the immutable old release:
# old presentation rounding may differ by engine platform, never source data.
func baseline_header_ok(doc:Variant)->bool:
	return doc is Dictionary and doc.size()==7 and doc.get("schema")=="wf.atlas.baseline.v1" and doc.get("base_commit")==BASELINE_COMMIT and doc.get("source_pin_sha256")==BASELINE_SOURCE_PIN and doc.get("windows_fixture_sha256")==WINDOWS_FIXTURE_PIN and doc.get("engine")==BASELINE_ENGINE and doc.get("platform")=="Linux" and doc.get("files") is Dictionary

func bytes_match(bytes:PackedByteArray,record:Variant)->bool:
	return record is Dictionary and record.size()==2 and record.has("bytes") and record.has("sha256") and bytes.size()==record.bytes and H.digest(bytes)==record.sha256

func exact_bytes(bytes:PackedByteArray,record:Dictionary,label:String)->bool:
	var same:=bytes_match(bytes,record)
	if not same:print("ATLAS_BYTE_MISMATCH ",JSON.stringify({"file":label,"expected":record,"actual":{"bytes":bytes.size(),"sha256":H.digest(bytes)}}))
	return same

func baseline_matches(doc:Variant,root_path:String,windows:Dictionary)->bool:
	if not baseline_header_ok(doc) or not root_path.is_absolute_path() or doc.files.size()!=windows.size():return false
	var total:=0
	for key in windows:
		if not doc.files.get(key) is Dictionary or doc.files[key].size()!=windows[key].size():return false
		var svg_diff:=false
		for name in windows[key]:
			if not doc.files[key].get(name) is Dictionary:return false
			var record:Dictionary=doc.files[key][name]
			var filename:String=name+".svg" if key=="organic_continent_cartographic" else name
			var path:=root_path.path_join(key).path_join(filename)
			var old_file:=FileAccess.open(path,FileAccess.READ)
			if old_file==null or old_file.get_length()>F.MAX_BYTES or not bytes_match(old_file.get_buffer(old_file.get_length()),record):return false
			if record!=windows[key][name] and filename.get_extension()=="svg":svg_diff=true
			total+=1
		for name in windows[key]:
			if doc.files[key][name]==windows[key][name]:continue
			if key=="organic_continent_cartographic":continue
			if key not in ["classic_continent","organic_continent","classic_islands"]:return false
			if str(name).get_extension()!="svg" and not (name=="manifest.json" and svg_diff):return false
	return total==45

func baseline_controls():
	var d:Dictionary={"schema":"wf.atlas.baseline.v1","base_commit":BASELINE_COMMIT,"source_pin_sha256":BASELINE_SOURCE_PIN,"windows_fixture_sha256":WINDOWS_FIXTURE_PIN,"engine":BASELINE_ENGINE,"platform":"Linux","files":{}}
	expect(baseline_header_ok(d) and not baseline_header_ok({}),"explicit baseline header, reject absent baseline")
	var wrong:=d.duplicate(true);wrong.base_commit="unverified"
	expect(not baseline_header_ok(wrong),"reject wrong prior commit")
	wrong=d.duplicate(true);wrong.source_pin_sha256="unverified"
	expect(not baseline_header_ok(wrong),"reject wrong prior source pin")
	var bytes:PackedByteArray="abc".to_utf8_buffer();var record:Dictionary={"bytes":bytes.size(),"sha256":H.digest(bytes)}
	expect(bytes_match(bytes,record) and not bytes_match("abd".to_utf8_buffer(),record) and not bytes_match(bytes,{}),"reject changed raw bytes and missing hash record")
	expect(not baseline_matches(d,"",legacy),"reject absent baseline folder and membership")

func platform_legacy()->bool:
	baseline_controls()
	if OS.get_name()=="Windows":return true
	if OS.get_name()!="Linux":
		expect(false,"only Windows frozen and verified Linux prior-platform replay supported");return false
	var path:String=OS.get_environment("WORLD_FORGE_ATLAS_BASELINE")
	if path.is_empty() or not path.is_absolute_path() or path.get_file()!="baseline.json":
		expect(false,"Linux requires explicit verified pinned 0.35 baseline.json from tools/build_atlas_baseline.py");return false
	var raw:=F.read_json(path)
	var checked:bool=raw.ok and baseline_matches(raw.value,path.get_base_dir(),legacy)
	expect(checked,"all 45 prior Linux baseline output files exact, presentation-only platform differences")
	if not checked:return false
	var tampered:Dictionary=raw.value.duplicate(true);tampered.files.classic_islands["terrain.json"].sha256="changed"
	expect(not baseline_matches(tampered,path.get_base_dir(),legacy),"reject tampered prior-platform hash/bytes")
	tampered=raw.value.duplicate(true);tampered.files.classic_islands.erase("terrain.json")
	expect(not baseline_matches(tampered,path.get_base_dir(),legacy),"reject missing prior-platform file record")
	legacy=raw.value.files
	print("ATLAS_LEGACY_PLATFORM Linux pinned prior 0.35 exact 45 output files")
	return true

func exact_artifacts(result:Dictionary,case:String):
	var prepared:=W.prepare(result.preset)
	var wanted:Dictionary=legacy[case]
	expect(prepared.ok and prepared.files.size()==wanted.size(),case+" old export file set")
	var exact:=true
	for name in wanted:
		var bytes:PackedByteArray=prepared.files.get(name,PackedByteArray())
		exact=exact_bytes(bytes,wanted[name],case+"/"+name) and exact
	expect(exact,case+" every old default export file exact")
	if case=="organic_continent":
		for stage in ["terrain","corridors"]:
			var body:PackedByteArray=W.svg(result,stage,true).to_utf8_buffer()
			var prior:Dictionary=legacy.organic_continent_cartographic[stage]
			expect(exact_bytes(body,prior,case+"/cartographic/"+stage),case+" old cartography bytes exact "+stage)
	for stage in ["terrain","sites","corridors"]:
		var old_svg:String=W.svg(result,stage,true);var atlas_svg:String=W.svg(result,stage,true,true)
		var a:=geometry(old_svg);var b:=geometry(atlas_svg)
		expect(not atlas_svg.is_empty() and T.json_text(a)==T.json_text(b),case+" exact rational polygons, coast, contour, drain, pad, route "+stage)
		expect(atlas_svg.contains('fill="#37566b"') and atlas_svg.contains('fill="#d8d7be"'),case+" flat sea and land "+stage)
		if stage!="terrain":expect(old_svg.contains('r="8"') and not atlas_svg.contains('r="8"'),case+" no baked marker doubles "+stage)
		if stage=="corridors":
			var metric:=A.metric_frame(result.terrain);var count:=0;var dashed:=0
			for row in result.corridors.routes:
				var p:=A.route_view(metric,row)
				if p.stroke!="NONE":count+=2
				if p.stroke=="DASHED_REVIEW":dashed+=2
			var actual_dashed:=0
			for row in b.routes:
				if row[1]=="6 4":actual_dashed+=1
			expect(b.routes.size()==count and actual_dashed==dashed,case+" only actual path strokes, absent paths not drawn")

# JSON stores numeric values as floats, while the generator creates integers.
# Only exact finite integral floats normalize; order, null, strings, booleans
# and fractional values are not relaxed. Both row membership and counts matter.
func source_rows_equal(actual_sites:Array,actual_routes:Array,case:Dictionary)->bool:
	if actual_sites.size()!=case.sites.size() or actual_routes.size()!=case.routes.size():return false
	var seen:Dictionary={}
	for row in case.sites:
		if seen.has(row.site_id):return false
		seen[row.site_id]=true
		var a:=find_row(actual_sites,"site_id",row.site_id)
		if a.is_empty() or not a.has("sample_xz") or not a.has("author_locked") or not a.author_locked is bool or not row.author_locked is bool:return false
		if R.normalized(a.sample_xz)!=R.normalized(row.sample_xz) or a.status!=row.status or a.author_locked!=row.author_locked:return false
	seen.clear()
	for row in case.routes:
		if seen.has(row.route_id):return false
		seen[row.route_id]=true
		var a:=find_row(actual_routes,"route_id",row.route_id)
		if a.is_empty() or not a.get("path_samples_xz") is Array or not row.path_samples_xz is Array:return false
		if R.normalized(a.path_samples_xz)!=R.normalized(row.path_samples_xz) or a.status!=row.status:return false
	return true

func source_compare_controls():
	var a:Array=[{"site_id":"test","sample_xz":[3,5],"author_locked":false,"status":"GENERATED_CANDIDATE"}]
	var b:Array=[{"route_id":"test_route","path_samples_xz":[[3,5],[3,6]],"status":"GEOMETRIC_CANDIDATE"}]
	var frozen:Dictionary=JSON.parse_string(JSON.stringify({"sites":a,"routes":b}))
	expect(source_rows_equal(a,b,frozen),"exact integral JSON coordinates compare by value")
	var x:=a.duplicate(true);x[0].sample_xz[0]=4
	expect(not source_rows_equal(x,b,frozen),"reject altered site coordinate")
	x=a.duplicate(true);x[0].sample_xz[0]=3.25
	expect(not source_rows_equal(x,b,frozen),"reject fractional coordinate")
	x=a.duplicate(true);x[0].sample_xz=null
	expect(not source_rows_equal(x,b,frozen),"reject changed null coordinate")
	x=a.duplicate(true);x[0].author_locked=true
	expect(not source_rows_equal(x,b,frozen),"reject changed author lock")
	x=a.duplicate(true);x[0].status="HOLD_AUTHORED_LOCK"
	expect(not source_rows_equal(x,b,frozen),"reject changed site status")
	x=b.duplicate(true);x[0].path_samples_xz.reverse()
	expect(not source_rows_equal(a,x,frozen),"reject ordered path reversal")
	x=b.duplicate(true);x[0].path_samples_xz[1][1]=7
	expect(not source_rows_equal(a,x,frozen),"reject altered route coordinate")
	x=b.duplicate(true);x[0].status="HOLD_NO_PATH"
	expect(not source_rows_equal(a,x,frozen),"reject changed route status")
	x=a.duplicate(true);x[0].site_id="other"
	expect(not source_rows_equal(x,b,frozen) and not source_rows_equal(a,[],frozen),"reject changed or missing row membership")

func real_source(studio,case:Dictionary):
	var t:Dictionary=studio.result.terrain;var metric:=A.metric_frame(t)
	expect(metric.ok and metric.extent_m==Vector2i(23750,15750),"actual exact frame "+case.case)
	var actual_sites:Array=studio.result.siting.sites;var actual_routes:Array=studio.result.corridors.routes
	var type_rows:Dictionary={"case":case.case,"site_count":actual_sites.size(),"route_count":actual_routes.size(),"route_points":0,"site_types":[],"route_types":[]}
	for row in case.sites:
		var a:=find_row(actual_sites,"site_id",row.site_id)
		if not a.is_empty() and a.sample_xz!=null and row.sample_xz!=null:
			type_rows.site_types.append({"id":row.site_id,"actual":type_string(typeof(a.sample_xz[0])),"json":type_string(typeof(row.sample_xz[0]))})
		elif not a.is_empty():
			type_rows.site_types.append({"id":row.site_id,"actual":type_string(typeof(a.sample_xz)),"json":type_string(typeof(row.sample_xz))})
	for row in case.routes:
		var a:=find_row(actual_routes,"route_id",row.route_id)
		if not a.is_empty():
			type_rows.route_points+=a.path_samples_xz.size()
			if not a.path_samples_xz.is_empty() and not row.path_samples_xz.is_empty():
				type_rows.route_types.append({"id":row.route_id,"actual":type_string(typeof(a.path_samples_xz[0][0])),"json":type_string(typeof(row.path_samples_xz[0][0])),"points":a.path_samples_xz.size()})
	print("ATLAS_SOURCE_TYPES ",JSON.stringify(type_rows))
	expect(source_rows_equal(actual_sites,actual_routes,case),"actual exact source IDs/counts/coordinates/status/locks/ordered paths "+case.case)
	exact_artifacts(studio.result,case.case)

func atlas_layout(studio,state:String):
	var l=studio.atlas_legend
	var metric:=A.metric_frame(studio.result.terrain,studio.dirty)
	var tex:Vector2=studio.preview.texture.get_size()
	var scale_px:float=(studio.sample_center([metric.width-1,0]).x-studio.sample_center([0,0]).x)/float(metric.extent_m.x)
	expect(studio.atlas_readable() and l.visible and studio.save_map_button.disabled and l.legend_layout().fits and l.scale_layout_fits() and studio.preview.size.y>=300,"atlas map/legend/actions fit "+state)
	expect(contained(studio,l) and contained(studio,studio.status) and contained(studio,studio.notice) and tex==Vector2(789,534),"visible legend, footer and exact crop "+state)
	expect(l.scale_data.available and absf(l.scale_data.bar_px-float(l.scale_data.bar_m)*scale_px)<=.5,"actual metre bar error <=0.5 logical px "+state)
	if actual:expect(absf(l.drawn_bar_px-l.scale_data.bar_px)<=.5,"native drawn scale line exact "+state)
	var valid:=true
	var count:=0
	for row in studio.result.siting.sites:
		if row.sample_xz==null:continue
		var expected:=model_center(row.sample_xz,metric.width,metric.height,studio.preview.size,tex)
		valid=valid and expected.distance_to(studio.sample_center(row.sample_xz))<.01;count+=1
	for row in studio.result.corridors.routes:
		for point in row.path_samples_xz:
			valid=valid and model_center(point,metric.width,metric.height,studio.preview.size,tex).distance_to(studio.sample_center(point))<.01;count+=1
	expect(valid,"actual preview transform agrees for source markers/path points "+state)
	print("ATLAS_LAYOUT ",JSON.stringify({"state":state,"window":str(root.size),"logical":str(studio.size),"map_panel":str(studio.preview.size),"texture":str(tex),"extent_m":str(metric.extent_m),"bar_m":l.scale_data.bar_m,"bar_px":l.scale_data.bar_px,"drawn_bar_px":l.drawn_bar_px,"projected_points":count}))

func check_markers(studio,case:Dictionary):
	var actual_rows:Array=studio.marker_rows()
	var expected_count:=0;var good:=true
	for site in case.sites:
		var row:=find_row(actual_rows,"site_id",site.site_id)
		if site.expect_symbol=="NONE":good=good and row.is_empty();continue
		expected_count+=1
		good=good and not row.is_empty() and row.get("symbol")==site.expect_symbol
		if not row.is_empty():good=good and row.center.distance_to(studio.sample_center(site.sample_xz))<.01
	expect(good and actual_rows.size()==expected_count,"actual marker shapes, source anchors and missing-marker refusal "+case.case)
	var callouts:Array=studio.marker_callouts();var separated:=true
	for i in callouts.size():
		for j in range(i+1,callouts.size()):
			if callouts[i].label_visible and callouts[j].label_visible and callouts[i].label_center.distance_to(callouts[j].label_center)<23.0:separated=false
	expect(separated,"visible callout symbols do not overlap "+case.case)

func set_style(studio,index:int):
	studio.style_picker.select(index);studio.style_picker.item_selected.emit(index)

func check_folder(path:String,key:String):
	var wanted:Dictionary=legacy[key];var exact:=true
	for rel in wanted:
		var bytes:=FileAccess.get_file_as_bytes(path.path_join(rel))
		exact=exact_bytes(bytes,wanted[rel],key+"/saved/"+rel) and exact
	expect(exact,key+" actual saved legacy export bytes exact")

func _run():
	var v:=F.read_json("res://tests/atlas_vectors.json");var l:=F.read_json("res://tests/atlas_legacy_hashes.json")
	if not v.ok or not l.ok:expect(false,"frozen public fixtures available");finish();return
	vectors=v.value;legacy=l.value
	if H.digest(FileAccess.get_file_as_bytes("res://tests/atlas_legacy_hashes.json"))!=WINDOWS_FIXTURE_PIN or H.digest(FileAccess.get_file_as_bytes("res://tests/atlas_baseline_source.json"))!=BASELINE_SOURCE_PIN:
		expect(false,"frozen prior source/output pins changed");finish();return
	if not platform_legacy():finish();return
	source_compare_controls()
	for case in vectors.cases:probe_vector(case)
	expect(points_checked==int(vectors.positive_points_checked),"all frozen modeled vertices checked")
	var folder:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	if folder.is_empty():folder=ProjectSettings.globalize_path("user://")
	var dest:String=folder.path_join("atlas_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	expect(DirAccess.make_dir_recursive_absolute(dest)==OK,"new local QA output")
	actual=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	root.size=Vector2i(1140,760)
	var boot:PackedScene=load(ProjectSettings.get_setting("application/run/main_scene"))
	var start=boot.instantiate();root.add_child(start);await process_frame
	start.world_button.pressed.emit();await process_frame;await process_frame
	var studio=start.workbench.world_studio;var g=studio.guide
	expect(studio.source.is_empty() and studio.cartographic() and not studio.atlas_readable() and not studio.atlas_legend.visible,"readable atlas opt-in, no implicit generation")
	g.generate.pressed.emit();await process_frame;await process_frame
	var organic:=find_row(vectors.cases,"case","organic_continent")
	real_source(studio,organic);var source_before:=pin(studio)
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("organic_old_ru.png")),"native old organic same terrain")
	# Real old SVG save before selecting atlas.
	studio._choose("map");await process_frame
	var old_path:String=dest.path_join("organic_old.svg");studio.dialog.hide();studio.dialog.file_selected.emit(old_path);await process_frame
	expect(exact_bytes(FileAccess.get_file_as_bytes(old_path),legacy.organic_continent_cartographic.terrain,"organic saved cartographic terrain"),"actual old map export exact")
	studio._choose("map");await process_frame
	set_style(studio,2);await process_frame;studio.dialog.hide()
	var stale_path:String=dest.path_join("stale_atlas.svg");studio.dialog.file_selected.emit(stale_path);await process_frame
	expect(not FileAccess.file_exists(stale_path) and pin(studio)==source_before,"stale old SVG dialog refused after atlas selection")
	studio._choose("map");await process_frame
	expect(not studio.dialog.visible and studio.action!="map","direct atlas SVG action refused")
	if actual:
		await RenderingServer.frame_post_draw
	atlas_layout(studio,"organic_terrain_ru")
	if actual:expect(capture(dest.path_join("organic_atlas_ru.png")),"native atlas organic same terrain")
	g.steps[1].pressed.emit();await process_frame;await process_frame
	if actual:
		await RenderingServer.frame_post_draw
	atlas_layout(studio,"organic_sites_ru");check_markers(studio,organic)
	expect(pin(studio)==source_before,"view/stage unchanged source")
	if actual:expect(capture(dest.path_join("organic_sites_ru.png")),"native atlas site shapes")
	# Actual classic continent has an 81-sample held drainage-review route.
	studio.load_preset("res://examples/world.continent.json");await process_frame
	expect(g.confirm.visible and pin(studio)==source_before,"next explicit input preserves old source pending")
	g.confirm.get_ok_button().pressed.emit();await process_frame;await process_frame
	var classic:=find_row(vectors.cases,"case","classic_continent");real_source(studio,classic)
	root.size=Vector2i(1280,720);studio.language_button.pressed.emit();await process_frame;await process_frame
	g.steps[2].pressed.emit();await process_frame;await process_frame
	if actual:
		await RenderingServer.frame_post_draw
	atlas_layout(studio,"classic_continent_roads_en");check_markers(studio,classic)
	var held:=find_row(studio.result.corridors.routes,"route_id","grain_mill")
	expect(held.status=="HOLD_DRAINAGE_CONTACT" and held.path_samples_xz.size()==81 and A.route_view(A.metric_frame(studio.result.terrain),held).stroke=="DASHED_REVIEW","real 81-point held path remains dashed")
	if actual:expect(capture(dest.path_join("classic_continent_roads_en.png")),"native held drainage path atlas")
	# Classic islands include one actual null site and several missing routes.
	studio.load_preset("res://examples/world.islands.json");await process_frame;g.confirm.get_ok_button().pressed.emit();await process_frame;await process_frame
	var islands:=find_row(vectors.cases,"case","classic_islands");real_source(studio,islands)
	var islands_pin:=pin(studio);set_style(studio,1);await process_frame;await process_frame
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("islands_old_en.png")),"native old classic islands")
	set_style(studio,2);await process_frame;await process_frame
	if actual:
		await RenderingServer.frame_post_draw
	atlas_layout(studio,"islands_terrain_en")
	if actual:expect(capture(dest.path_join("islands_atlas_en.png")),"native atlas same classic islands")
	g.steps[1].pressed.emit();await process_frame;await process_frame
	if actual:
		await RenderingServer.frame_post_draw
	atlas_layout(studio,"islands_sites_en");check_markers(studio,islands)
	expect(studio.details.text.split("\n")[0].contains("camp_role_02") and studio.details.text.split("\n")[0].contains("not placed"),"actual null site detail first, never a marker")
	if actual:expect(capture(dest.path_join("islands_sites_en.png")),"native held and unplaced states")
	g.steps[2].pressed.emit();await process_frame;await process_frame
	if actual:
		await RenderingServer.frame_post_draw
	atlas_layout(studio,"islands_roads_en");check_markers(studio,islands)
	expect(studio.details.text.split("\n")[0].contains("HOLD") and studio.details.text.split("\n")[0].contains("no line") and pin(studio)==islands_pin,"actual missing-route detail first and no source change")
	if actual:expect(capture(dest.path_join("islands_roads_en.png")),"native missing paths no invented lines")
	g.hydro_view.pressed.emit();await process_frame
	expect(studio.stage_key()=="hydrology" and studio.cartographic() and studio.style_picker.is_item_disabled(2) and not studio.atlas_legend.visible and studio.notice.text.contains("Atlas:") and pin(studio)==islands_pin,"unsupported hydrology falls back without data change")
	g.steps[2].pressed.emit();await process_frame
	expect(studio.atlas_readable() and pin(studio)==islands_pin,"return from unsupported restores session atlas choice")
	g.steps[3].pressed.emit();await process_frame
	expect(studio.stage_key()=="design" and studio.cartographic() and studio.style_picker.is_item_disabled(2) and studio.notice.text.contains("Atlas:") and pin(studio)==islands_pin,"unsupported design fallback explicit")
	g.steps[0].pressed.emit();await process_frame
	expect(studio.atlas_readable() and pin(studio)==islands_pin,"return to terrain source equal")
	# Atlas changes no existing candidate folder or accepted design export.
	g.steps[2].pressed.emit();await process_frame
	studio.export_button.pressed.emit();await process_frame;studio.dialog.hide()
	var candidate_path:String=dest.path_join("candidate");studio.dialog.file_selected.emit(candidate_path);await process_frame
	expect(W.validate_folder(studio.source,candidate_path).ok and pin(studio)==islands_pin,"real world folder from atlas validated")
	check_folder(candidate_path,"classic_islands")
	studio._author_demo(false);await process_frame;g.confirm.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(studio.author_ready() and studio.cartographic() and not studio.atlas_legend.visible,"accepted design retains original view")
	var author_pin:=pin(studio)
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("accepted_fallback_en.png")),"native accepted design fallback")
	g.steps[1].pressed.emit();await process_frame
	expect(studio.atlas_readable() and pin(studio)==author_pin,"atlas site view never changes accepted declaration")
	g.steps[3].pressed.emit();await process_frame
	expect(studio.cartographic() and pin(studio)==author_pin,"accepted context unchanged through fallback")
	g.project_export.pressed.emit();await process_frame;studio.privacy.get_ok_button().pressed.emit();await process_frame;studio.dialog.hide()
	var design_path:String=dest.path_join("accepted");studio.dialog.file_selected.emit(design_path);await process_frame
	expect(D.validate_folder(studio.source,studio.author_doc,design_path).ok and pin(studio)==author_pin,"real accepted export validates")
	check_folder(design_path,"accepted_islands")
	start.queue_free();await process_frame;finish()
