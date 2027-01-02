extends SceneTree
## Real World Studio entry and GUI events. Viewing never changes authored data.
const W=preload("res://core/studio.gd")
const T=preload("res://core/terrain.gd")
const D=preload("res://core/adoption.gd")
const A=preload("res://ui/atlas_view_metrics.gd")
var checks:=0
var failures:=0
var actual:=false
var dest:=""
var failure_calls:=0
func _initialize():call_deferred("_run")
func expect(ok:bool,message:String):
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+message)
func finish():
	print("WORLD_MAP_NAVIGATION %d/%d; failures=%d"%[checks-failures,checks,failures])
	quit(0 if failures==0 else 2)

func pin(studio)->String:
	return T.json_text({"source":studio.source,"result":studio.result,"author":studio.author_doc,"adopted":studio.author_result,"dirty":studio.dirty,"approval":studio.confirmed_author_sha})

func capture(name:String)->bool:
	var im:=root.get_texture().get_image()
	return im!=null and not im.is_empty() and im.save_png(dest.path_join(name))==OK

func point(control:Control,local:Vector2)->Vector2:return control.get_global_rect().position+local

func mouse(at:Vector2,index:MouseButton,pressed:bool):
	var event:=InputEventMouseButton.new()
	event.position=at;event.global_position=at;event.button_index=index;event.pressed=pressed
	event.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed and index==MOUSE_BUTTON_LEFT else 0
	root.push_input(event,true)

func click(control:Control):
	var at:=control.get_global_rect().get_center()
	mouse(at,MOUSE_BUTTON_LEFT,true);mouse(at,MOUSE_BUTTON_LEFT,false)

func wheel(control:Control,local:Vector2,up:bool=true):
	var at:=point(control,local)
	var index:=MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	# Godot's Windows wheel dispatch synthesizes the matching release even
	# for a single physical detent. push_input needs that release explicitly;
	# otherwise the next click is still routed to the wheel's GUI focus.
	mouse(at,index,true);mouse(at,index,false)

func motion(at:Vector2,delta:Vector2):
	var event:=InputEventMouseMotion.new()
	event.position=at;event.global_position=at;event.relative=delta;event.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(event,true)

func key(code:Key):
	var event:=InputEventKey.new();event.keycode=code;event.pressed=true
	root.push_input(event,true)
	event=InputEventKey.new();event.keycode=code;event.pressed=false;root.push_input(event,true)

func center_map_focus(p:Control):
	var at:=p.get_global_rect().get_center()
	mouse(at,MOUSE_BUTTON_LEFT,true);mouse(at,MOUSE_BUTTON_LEFT,false)

func fit_point(studio,sample:Array)->Vector2:
	var t:Dictionary=studio.result.terrain
	var scale:float=minf(790.0/float(t.parameters.width),510.0/float(t.parameters.height))
	var tex:Vector2=studio.preview.texture.get_size();var panel:Vector2=studio.preview.size
	var fit:float=minf(panel.x/tex.x,panel.y/tex.y)
	var q:=Vector2(12+(float(sample[0])+.5)*scale,12+(float(sample[1])+.5)*scale)
	return (panel-tex*fit)*.5+q*fit

func projection_ok(studio,fit_only:bool=false)->bool:
	var p=studio.preview
	var good:=true
	var samples:Array=[[0,0],[studio.result.terrain.parameters.width-1,studio.result.terrain.parameters.height-1]]
	for row in studio.result.siting.sites:
		if row.sample_xz!=null:samples.append(row.sample_xz)
	for row in studio.result.corridors.routes:
		samples.append_array(row.path_samples_xz)
	for sample in samples:
		var base:=fit_point(studio,sample)
		var expected:Vector2=base if fit_only else p.size*.5+(base-p.size*.5)*p.zoom_factor()+p.pan_offset
		good=good and studio.sample_center(sample).distance_to(expected)<.01
	return good

func fit_ok(studio)->bool:
	var p=studio.preview
	return p.zoom_index==0 and p.pan_offset==Vector2.ZERO and p.image.texture==p.texture and p.image.position==Vector2.ZERO and p.image.size.is_equal_approx(p.size) and p.image.stretch_mode==TextureRect.STRETCH_KEEP_ASPECT_CENTERED and projection_ok(studio,true)

func detail_ok(studio)->bool:
	var p=studio.preview
	return p.detail_attempted and p.detail_texture!=null and p.detail_texture.get_size()==p.texture.get_size()*2.0 and p.image.texture==p.detail_texture

# Independent reconstruction of exact existing crop from declared samples.
func old_crop(studio)->Rect2i:
	var t:Dictionary=studio.result.terrain.parameters
	var factor:=minf(790.0/float(t.width),510.0/float(t.height))
	return Rect2i(16,72,ceili(float(t.width)*factor)+24,ceili(float(t.height)*factor)+24)

func exact_detail_pixels(studio,body:String)->bool:
	var crop:=old_crop(studio);var detailed:=Image.new()
	if detailed.load_svg_from_string(body,2.0)!=OK or detailed.get_size()!=Vector2i(2320,1380):return false
	var expected:=detailed.get_region(Rect2i(crop.position*2,crop.size*2))
	var measured:Image=studio.preview.detail_texture.get_image()
	if measured==null or measured.get_size()!=expected.get_size():return false
	expected.convert(Image.FORMAT_RGBA8);measured.convert(Image.FORMAT_RGBA8)
	return measured.get_data()==expected.get_data()

func visible_world_pixels(p)->Rect2i:
	var r:Rect2=p.clip_rect();r.position+=p.get_global_rect().position
	var a:=Vector2i(r.position.ceil());var b:=Vector2i(r.end.floor())
	return Rect2i(a,b-a)

func rendered_pixels(rect:Rect2i)->PackedByteArray:
	return root.get_texture().get_image().get_region(rect).get_data()

func failed_detail()->Texture2D:
	failure_calls+=1
	return null

func bounded(studio)->bool:
	var p=studio.preview
	var rect:Rect2=p.map_rect()
	var limit:Vector2=p.pan_limits()
	return absf(p.pan_offset.x)<=limit.x+.01 and absf(p.pan_offset.y)<=limit.y+.01 and p.clip_contents and p.image.position.is_equal_approx(rect.position) and p.image.size.is_equal_approx(rect.size) and projection_ok(studio)

func scale_ok(studio)->bool:
	var l=studio.atlas_legend
	var metric:=A.metric_frame(studio.result.terrain,studio.dirty)
	var px:float=(studio.sample_center([metric.width-1,0]).x-studio.sample_center([0,0]).x)/float(metric.extent_m.x)
	return l.visible and l.legend_layout().fits and l.scale_layout_fits() and l.scale_data.get("available",false) and absf(l.scale_data.bar_px-float(l.scale_data.bar_m)*px)<=.5 and (not actual or absf(l.drawn_bar_px-l.scale_data.bar_px)<=.5)

func contained(parent:Control,child:Control)->bool:
	var a:=parent.get_global_rect();var b:=child.get_global_rect()
	return b.position.x>=a.position.x-.5 and b.position.y>=a.position.y-.5 and b.end.x<=a.end.x+.5 and b.end.y<=a.end.y+.5

func set_style(studio,index:int):
	studio.style_picker.select(index);studio.style_picker.item_selected.emit(index)

func _run():
	actual=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	var folder:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	if folder.is_empty():folder=ProjectSettings.globalize_path("user://")
	dest=folder.path_join("map-navigation_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	expect(DirAccess.make_dir_recursive_absolute(dest)==OK,"new QA output")
	root.size=Vector2i(1140,760)
	var boot:PackedScene=load(ProjectSettings.get_setting("application/run/main_scene"))
	var start=boot.instantiate();root.add_child(start);await process_frame
	start.world_button.pressed.emit();await process_frame;await process_frame
	var studio=start.workbench.world_studio;var g=studio.guide;var p=studio.preview
	expect(p.texture==null and not p.navigation_enabled and not studio.map_toolbar.visible and not p.change_zoom(1,Vector2(10,10)),"empty world has no navigation")
	expect(p.detail_texture==null and p.detail_key.is_empty() and not p.detail_attempted,"empty map has no detail cache")
	g.generate.pressed.emit();await process_frame;await process_frame
	expect(studio.cartographic() and p.navigation_enabled and studio.map_toolbar.visible and fit_ok(studio),"actual generated draft map begins exact previous Fit")
	expect(studio.map_fit_button.disabled and studio.map_minus_button.disabled and not studio.map_plus_button.disabled and studio.map_zoom_label.text=="100%" and contained(p,studio.map_toolbar),"Fit controls readable and bounded")
	var fitted_world:Rect2=Rect2(p.get_global_rect().position+p.map_rect().position,p.map_rect().size)
	expect(not fitted_world.intersects(studio.map_toolbar.get_global_rect()),"toolbar fits existing gutter without covering default map")
	var original:=pin(studio);var initial_panel:Vector2=p.size
	var old_svg:String=W.svg(studio.result,"terrain",true)
	var old_base:Texture2D=p.texture;var initial_key:String=p.detail_key
	expect(not initial_key.is_empty() and p.detail_texture==null and not p.detail_attempted and p.image.texture==old_base,"verified generated map keeps lazy 1x fit")
	var fit_area:=Rect2i();var fit_bytes:=PackedByteArray()
	var gutter:=Vector2(4,p.size.y*.5)
	expect(not p.visible_map_hit(gutter),"test actual blank map gutter")
	wheel(p,gutter);await process_frame
	expect(fit_ok(studio),"wheel in gutter does not zoom")
	wheel(g.new_button,g.new_button.size*.5);await process_frame
	expect(fit_ok(studio) and pin(studio)==original,"sidebar wheel does not zoom world")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture("fit_ru.png"),"native Fit view")
		fit_area=visible_world_pixels(p);fit_bytes=rendered_pixels(fit_area)
		print("MAP_DETAIL_FIT_REGION ",JSON.stringify({"position":[fit_area.position.x,fit_area.position.y],"size":[fit_area.size.x,fit_area.size.y]}))
	# Wheel at a vertically offset source point: x remains centered while
	# the first zoom's vertical pan can keep that point exactly under cursor.
	var anchor:Vector2=p.map_rect().get_center()+Vector2(0,35)
	var uv:Vector2=(anchor-p.map_rect().position)/p.map_rect().size
	wheel(p,anchor);await process_frame
	var anchored:Vector2=p.map_rect().position+uv*p.map_rect().size
	expect(p.zoom_index==1 and anchored.distance_to(anchor)<.01 and bounded(studio),"actual mouse wheel holds pointer anchor without edge clamp")
	expect(p.size==initial_panel and studio.map_zoom_label.text=="150%" and pin(studio)==original,"zoom is view-only and preserves panel")
	expect(not p.detail_attempted and p.detail_texture==null and p.image.texture==old_base,"150% stays on original raster; detail is truly lazy")
	click(studio.map_plus_button);await process_frame
	expect(p.zoom_index==2 and bounded(studio) and studio.map_zoom_label.text=="200%","visible plus button actually zooms")
	expect(detail_ok(studio) and p.texture==old_base and p.detail_key==initial_key,"200% uses a separate exact-resolution detail texture with original logical raster")
	var first_detail_id:int=p.detail_texture.get_instance_id() if p.detail_texture!=null else 0
	if actual:
		await RenderingServer.frame_post_draw
		expect(detail_ok(studio) and exact_detail_pixels(studio,old_svg),"actual Cartographic detail pixels equal independent doubled SVG crop")
		expect(capture("cartographic_detail_ru.png"),"actual 2x Cartographic detail")
	# Actual Fit and then re-enter zoom: identical low pixels and same cache.
	click(studio.map_fit_button);await process_frame;await process_frame
	expect(fit_ok(studio) and p.texture==old_base and p.detail_texture!=null and p.detail_texture.get_instance_id()==first_detail_id and pin(studio)==original,"Fit restores original texture without discarding sole valid cache")
	if actual:
		await RenderingServer.frame_post_draw
		expect(visible_world_pixels(p)==fit_area and rendered_pixels(fit_area)==fit_bytes,"actual Fit paper pixels are byte-exact after detail zoom")
		expect(capture("fit_return_ru.png"),"native original Fit pixels restored")
	wheel(p,anchor);await process_frame;click(studio.map_plus_button);await process_frame
	expect(p.zoom_index==2 and detail_ok(studio) and p.detail_texture.get_instance_id()==first_detail_id and bounded(studio) and pin(studio)==original,"repeated high zoom reuses one cache and exact geometry")
	# An existing map SVG must retain source pixels/geometry, not the zoom crop.
	studio._choose("map");await process_frame;studio.dialog.hide()
	var old_path:String=dest.path_join("organic-before.svg");studio.dialog.file_selected.emit(old_path);await process_frame
	expect(FileAccess.get_file_as_string(old_path)==old_svg and pin(studio)==original,"actual zoomed old map SVG exported unchanged")
	# Atlas changes details height, but retains local zoom; fit/scale must align.
	set_style(studio,2);await process_frame;await process_frame
	var atlas_panel:Vector2=p.size
	expect(p.zoom_index==2 and studio.atlas_readable() and studio.save_map_button.disabled and bounded(studio) and studio.atlas_legend.visible,"atlas inherits view and keeps SVG refusal")
	expect(detail_ok(studio) and p.detail_key!=initial_key and p.detail_texture.get_instance_id()!=first_detail_id,"style change replaces rather than retains old detail cache")
	old_base=null
	var atlas_key:String=p.detail_key;var atlas_detail_id:int=p.detail_texture.get_instance_id() if p.detail_texture!=null else 0
	var atlas_svg:String=W.svg(studio.result,"terrain",false,true)
	if actual:await RenderingServer.frame_post_draw
	expect(scale_ok(studio),"zoomed native atlas scale from actual transformed source anchors")
	var legend_rect:Rect2=studio.atlas_legend.get_global_rect()
	var status_rect:Rect2=studio.status.get_global_rect()
	click(studio.map_plus_button);click(studio.map_plus_button);await process_frame;await process_frame
	if actual:await RenderingServer.frame_post_draw
	expect(p.zoom_index==4 and p.zoom_factor()==4.0 and studio.map_plus_button.disabled and bounded(studio) and scale_ok(studio),"max zoom clamps and scale adjusts")
	var max_pan:Vector2=p.pan_offset
	wheel(p,p.clip_rect().get_center());await process_frame
	expect(p.zoom_index==4 and p.pan_offset==max_pan,"wheel beyond maximum keeps exact bounded view")
	var outside:Vector2=studio.status.get_global_rect().get_center();var inside:=point(p,p.clip_rect().get_center())
	mouse(outside,MOUSE_BUTTON_LEFT,true);motion(inside,inside-outside);mouse(inside,MOUSE_BUTTON_LEFT,false);await process_frame
	expect(p.pan_offset==max_pan and not p.dragging,"drag originating outside displayed map cannot pan")
	expect(p.size==atlas_panel and studio.atlas_legend.get_global_rect()==legend_rect and studio.status.get_global_rect()==status_rect and contained(p,studio.map_toolbar),"legend/status fixed while zooming")
	expect(detail_ok(studio) and p.detail_key==atlas_key and p.detail_texture.get_instance_id()==atlas_detail_id,"400% still uses same cached 2x raster")
	if actual:
		await RenderingServer.frame_post_draw
		expect(detail_ok(studio) and exact_detail_pixels(studio,atlas_svg),"actual Atlas detail pixels equal independent doubled SVG crop")
		var zoom_area:=visible_world_pixels(p);var detailed_pixels:=rendered_pixels(zoom_area)
		expect(capture("atlas_zoom_ru.png"),"native zoomed detailed atlas")
		# Controlled A/B using the same live native renderer and view transform.
		# Only the display texture differs; no re-generation or altered source.
		p.image.texture=p.texture;await process_frame;await RenderingServer.frame_post_draw
		expect(capture("atlas_zoom_base_ru.png"),"native same-camera original 1x raster A/B")
		expect(visible_world_pixels(p)==zoom_area and rendered_pixels(zoom_area)!=detailed_pixels and pin(studio)==original,"actual A/B pixels differ, exact same rendered geometry and source")
		print("MAP_DETAIL_AB_REGION ",JSON.stringify({"position":[zoom_area.position.x,zoom_area.position.y],"size":[zoom_area.size.x,zoom_area.size.y]}))
		p._sync_view();await process_frame;await RenderingServer.frame_post_draw
		expect(p.image.texture==p.detail_texture and rendered_pixels(zoom_area)==detailed_pixels,"actual detail A/B restoration pixel exact")
	# Start drag inside map, then move actual pointer with left mask.
	var start_local:Vector2=p.clip_rect().get_center();var at:=point(p,start_local)
	var before:Vector2=p.pan_offset
	mouse(at,MOUSE_BUTTON_LEFT,true);motion(at+Vector2(24,22),Vector2(24,22));mouse(at+Vector2(24,22),MOUSE_BUTTON_LEFT,false);await process_frame
	expect(p.pan_offset!=before and not p.dragging and bounded(studio),"actual left drag pans and release cancels capture")
	before=p.pan_offset
	motion(at+Vector2(35,32),Vector2(11,10));await process_frame
	expect(p.pan_offset==before,"released drag never pans")
	p.pan_by(-p.pan_offset);await process_frame
	center_map_focus(p);await process_frame
	key(KEY_RIGHT);await process_frame
	expect(p.pan_offset.distance_to(Vector2(-32,0))<.01 and bounded(studio),"focused actual keyboard arrow pans map")
	# Extreme pan cannot expose extra blank space on a larger map axis.
	p.pan_by(Vector2(100000,100000));await process_frame
	expect(p.pan_offset.is_equal_approx(p.pan_limits()) and bounded(studio),"positive pan clamps")
	p.pan_by(Vector2(-200000,-200000));await process_frame
	expect(p.pan_offset.is_equal_approx(-p.pan_limits()) and bounded(studio),"negative pan clamps")
	expect(detail_ok(studio) and p.detail_texture.get_instance_id()==atlas_detail_id and p.detail_key==atlas_key,"drag keyboard and extreme pans never reraster current detail")
	g.steps[1].pressed.emit();await process_frame;await process_frame
	expect(p.zoom_index==4 and pin(studio)==original and bounded(studio),"layer switch retains exact source and current zoom")
	expect(detail_ok(studio) and p.detail_key!=atlas_key and p.detail_texture.get_instance_id()!=atlas_detail_id,"stage switch invalidates preceding detail raster")
	var sites_key:String=p.detail_key;var sites_detail_id:int=p.detail_texture.get_instance_id() if p.detail_texture!=null else 0
	var rows:Array=studio.marker_rows();var calls:Array=studio.marker_callouts();var all_visible:=true
	for row in calls:
		all_visible=all_visible and p.clip_rect().has_point(row.center) and (not row.label_visible or p.clip_rect().has_point(row.label_center))
	expect(rows.size()==5 and calls.size()<rows.size() and all_visible,"offscreen labels omitted without losing source anchors")
	# Move one real source marker under the toolbar, if a bounded pan permits.
	var old_pan:Vector2=p.pan_offset;var exclusion:Rect2=studio._map_toolbar_exclusion()
	var covered_id:=""
	for row in rows:
		var wanted:Vector2=old_pan+exclusion.get_center()-row.center
		if absf(wanted.x)<=p.pan_limits().x and absf(wanted.y)<=p.pan_limits().y:
			p.pan_by(wanted-p.pan_offset);covered_id=row.site_id;break
	await process_frame
	var label_ok:=false
	for row in studio.marker_callouts():
		if row.site_id==covered_id:label_ok=exclusion.has_point(row.center) and (not row.label_visible or not exclusion.has_point(row.label_center));break
	expect(not covered_id.is_empty() and label_ok,"actual marker under zoom toolbar has displaced label or exact anchor-only")
	p.pan_by(old_pan-p.pan_offset);await process_frame
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture("atlas_pan_ru.png"),"native clipped atlas pan")
	root.size=Vector2i(1280,720);studio.language_button.pressed.emit();await process_frame;await process_frame
	if actual:await RenderingServer.frame_post_draw
	expect(studio.map_fit_button.text=="Fit" and bounded(studio) and scale_ok(studio) and contained(p,studio.map_toolbar),"resize and EN stay clipped and metric")
	expect(detail_ok(studio) and p.detail_key==sites_key and p.detail_texture.get_instance_id()==sites_detail_id,"resize and localized UI reuse exact current detail identity")
	# Focus map by actual visible click then use Home keyboard.
	var center:Vector2=point(p,p.clip_rect().get_center())
	mouse(center,MOUSE_BUTTON_LEFT,true);mouse(center,MOUSE_BUTTON_LEFT,false);await process_frame
	expect(p.has_focus(),"map receives explicit click focus")
	key(KEY_HOME);await process_frame
	expect(fit_ok(studio) and pin(studio)==original and studio.map_zoom_label.text=="100%","focused Home restores exact current Fit")
	key(KEY_EQUAL);await process_frame
	expect(p.zoom_index==1 and bounded(studio),"focused plus keyboard zoom")
	key(KEY_MINUS);await process_frame
	expect(fit_ok(studio),"focused minus keyboard fit")
	click(studio.map_plus_button);await process_frame
	click(studio.map_minus_button);await process_frame
	expect(fit_ok(studio),"visible minus button restores fit")
	# Cancel a proposed parameter edit without changing current map or camera.
	click(studio.map_plus_button);await process_frame
	var zoom_before:int=p.zoom_index
	g.current_button.pressed.emit();await process_frame
	expect(g.input_active and p.navigation_enabled and p.zoom_index==zoom_before and pin(studio)==original,"current map remains inspectable during prospective edit")
	g.cancel_input.pressed.emit();await process_frame
	expect(not g.input_active and p.zoom_index==zoom_before and pin(studio)==original,"cancel preserves same map and view")
	# New actual geography resets camera instead of carrying stale transform.
	studio.load_preset("res://examples/world.islands.json");await process_frame
	expect(g.confirm.visible and pin(studio)==original and p.zoom_index==zoom_before,"pending replacement is not applied")
	g.confirm.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(fit_ok(studio) and pin(studio)!=original and p.navigation_enabled,"actual new map resets Fit")
	expect(not p.detail_attempted and p.detail_texture==null and p.detail_key!=sites_key,"actual new source invalidates previous cache")
	# Accepted design retains its actual route points when zoomed.
	studio._author_demo(false);await process_frame;g.confirm.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(studio.author_ready() and studio.stage_key()=="design" and studio.cartographic() and p.navigation_enabled and fit_ok(studio),"accepted design supports exact legacy Fit")
	var author_pin:=pin(studio)
	var author_before:=D.prepare(studio.source,studio.author_doc)
	click(studio.map_plus_button);click(studio.map_plus_button);await process_frame;await process_frame
	var routes:Array=studio.author_path_rows();var exact_routes:=true
	var candidate_lookup:Dictionary=D.lookup(studio.result.corridors.routes,"route_id")
	for route in routes:
		var samples:Array=candidate_lookup[route.candidate_route_id].path_samples_xz
		exact_routes=exact_routes and route.points.size()==samples.size()
		for i in samples.size():exact_routes=exact_routes and route.points[i].distance_to(studio.sample_center(samples[i]))<.01
	var author_after:=D.prepare(studio.source,studio.author_doc)
	expect(p.zoom_index==2 and bounded(studio) and routes.size()>0 and exact_routes and pin(studio)==author_pin,"accepted routes transformed exactly without changing declarations")
	expect(author_before.ok and author_after.ok and author_before.files==author_after.files,"accepted design export bytes untouched by zoom")
	expect(detail_ok(studio) and pin(studio)==author_pin,"actual verified accepted design supports detail with exact source markers")
	var accepted_base:Texture2D=p.texture
	var accepted_crop:=old_crop(studio);var source_sha:String=studio.map_source_pin.sha256_text()
	var accepted_full:=Vector2i(1160,1002+T.div_floor(studio.result.corridors.routes.size()+1,2)*22)
	expect(studio._load_map_detail("0".repeat(64),accepted_full,accepted_crop,source_sha,studio.stage_key(),studio.style_picker.selected)==null and studio._load_map_detail(studio._map_svg(studio.stage_key()).sha256_text(),accepted_full+Vector2i(1,0),accepted_crop,source_sha,studio.stage_key(),studio.style_picker.selected)==null,"actual detail loader refuses mismatched SVG identity at exact valid canvas and unknown width")
	# Explicit display-only failure control: no user data edits, no fabricated successful detail.
	p.set_raster(accepted_base,"test-fallback",failed_detail);var fail_rect:Rect2=p.map_rect()
	p.pan_by(Vector2(16,12));p.pan_by(Vector2(-16,-12));await process_frame
	expect(failure_calls==1 and p.detail_attempted and p.detail_texture==null and p.image.texture==accepted_base and p.texture==accepted_base and p.map_rect().size==fail_rect.size and projection_ok(studio) and pin(studio)==author_pin,"failed optional detail falls back once, geometry and source invariant")
	studio._render();await process_frame;await process_frame
	expect(detail_ok(studio) and p.detail_key!="test-fallback" and bounded(studio) and pin(studio)==author_pin,"real current identity restores actual detail after fallback control")
	accepted_base=null
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture("accepted_zoom_en.png"),"native accepted zoom")
	click(studio.map_fit_button);await process_frame
	expect(fit_ok(studio) and pin(studio)==author_pin,"visible Fit resets accepted map without author change")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture("fit_restored_en.png"),"native Fit restored")
	print("MAP_NAVIGATION_LAYOUT ",JSON.stringify({"logical":str(studio.size),"panel":str(p.size),"texture":str(p.texture.get_size()),"zoom":p.zoom_factor(),"fit":fit_ok(studio)}))
	# Explicit clear of synthetic demo, then the existing advanced edit path
	# invalidates the map. No navigation may operate on the stale result.
	studio._clear_author();await process_frame
	g.confirm.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(not studio.author_ready(),"explicit synthetic declaration clear")
	var wide:Dictionary=studio.source.duplicate(true)
	wide.terrain.width=128;wide.terrain.height=32
	root.size=Vector2i(1140,760)
	studio.apply_source(wide);await process_frame
	expect(g.confirm.visible,"wide custom source uses explicit candidate confirmation")
	g.confirm.get_ok_button().pressed.emit();await process_frame;await process_frame
	set_style(studio,1);await process_frame;await process_frame
	expect(studio.result.terrain.parameters.width==128 and studio.result.terrain.parameters.height==32 and fit_ok(studio),"actual valid wide world Fit, no geometry shortcut")
	var wide_map:Rect2=Rect2(p.get_global_rect().position+p.map_rect().position,p.map_rect().size)
	expect(not studio.map_controls.vertical and contained(p,studio.map_toolbar) and not wide_map.intersects(studio.map_toolbar.get_global_rect()),"wide Fit toolbar rotates into existing top gutter")
	root.size=Vector2i(1280,720);await process_frame;await process_frame
	wide_map=Rect2(p.get_global_rect().position+p.map_rect().position,p.map_rect().size)
	expect(fit_ok(studio) and contained(p,studio.map_toolbar) and not wide_map.intersects(studio.map_toolbar.get_global_rect()),"wide Fit at resized viewport keeps raster visible")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture("wide_fit_en.png"),"native wide custom map")
	studio.fields["seed"].value+=1;await process_frame
	expect(studio.dirty and p.texture==null and not p.navigation_enabled and not studio.map_toolbar.visible and not p.change_zoom(1,Vector2(10,10)) and not p.pan_by(Vector2(20,30)),"stale actual map clears camera and disables navigation")
	expect(p.detail_texture==null and p.detail_key.is_empty() and not p.detail_attempted and not p.detail_loader.is_valid(),"dirty invalidation clears all optional detail state")
	studio._close();await process_frame
	expect(not p.dragging,"closing Studio cancels drag")
	start.queue_free();await process_frame;finish()
