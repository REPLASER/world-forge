extends SceneTree
const MAIN=preload("res://ui/main.tscn")
const T=preload("res://core/terrain.gd")
const W=preload("res://core/studio.gd")
var count:=0
var failures:=0
func expect(ok:bool,why:String):
	count+=1
	if not ok:failures+=1;printerr("FAIL "+why)
func _initialize():call_deferred("_run")
func capture(path:String)->bool:
	var image:=root.get_texture().get_image()
	return image!=null and not image.is_empty() and image.get_width()==1280 and image.get_height()==720 and image.save_png(path)==OK
func pick(screen,path:String):
	screen.dialog.hide();screen.dialog.file_selected.emit(path)
func identity(rows:Array)->Array:
	var out:Array=[]
	for m in rows:out.append({"number":m.number,"site_id":m.site_id,"color":m.color,"author_approved":m.author_approved})
	return out

func centers_match(screen)->bool:
	# Independently project canonical source samples through the current
	# logical (not physical framebuffer) texture-fit/crop transform.
	var terrain:Dictionary=screen.result.terrain
	var scale:float=minf(790.0/float(terrain.parameters.width),510.0/float(terrain.parameters.height))
	var texture_size:Vector2=screen.preview.texture.get_size()
	var fit:float=minf(screen.preview.size.x/texture_size.x,screen.preview.size.y/texture_size.y)
	var offset:Vector2=(screen.preview.size-texture_size*fit)*0.5
	var rows:Array=screen.marker_rows();var i:int=0
	for number in screen.result.siting.sites.size():
		var row:Dictionary=screen.result.siting.sites[number]
		if row.sample_xz==null:continue
		if i>=rows.size():return false
		var m:Dictionary=rows[i]
		var pos:=Vector2(28+(float(row.sample_xz[0])+0.5)*scale-16,84+(float(row.sample_xz[1])+0.5)*scale-72)
		var expected:Vector2=offset+pos*fit
		if m.number!=number+1 or m.site_id!=row.site_id or m.center!=expected:return false
		i+=1
	return i==rows.size()

func _run():
	var dest:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	var visible:bool=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	if dest.is_empty():dest=ProjectSettings.globalize_path("user://cartography_ui_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(dest);root.size=Vector2i(1280,720)
	var old_aspect:int=int(root.content_scale_aspect)
	var workbench=MAIN.instantiate();root.add_child(workbench)
	await process_frame
	await process_frame
	var original:String=T.json_text(workbench.plan)
	workbench.world_button.pressed.emit();await process_frame
	var screen=workbench.world_studio
	expect(screen.visible and not screen.cartographic() and not screen.save_map_button.disabled,"original grid style default")
	screen.organic_menu.get_popup().id_pressed.emit(0);await process_frame
	screen.stage_picker.select(0);screen.stage_picker.item_selected.emit(0);await process_frame
	if screen.result.is_empty():quit(2);return
	var pin:String=T.json_text(screen.source)
	var terrain:String=T.json_text(screen.result.terrain)
	var grid:String=W.svg(screen.result,"terrain")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("grid_continent_ru.png")),"actual pre-toggle original grid frame")
	screen.style_picker.select(1);screen.style_picker.item_selected.emit(1);await process_frame
	await process_frame
	expect(screen.cartographic() and not screen.dirty and T.json_text(screen.source)==pin and T.json_text(screen.result.terrain)==terrain and W.svg(screen.result,"terrain")==grid,"same world after presentation toggle")
	# Control rects use the logical expanded Studio coordinate frame; root.size
	# is physical window pixels, not a comparable content-space bound.
	var panel:Rect2=screen.get_global_rect()
	var stage_rect:Rect2=screen.stage_picker.get_global_rect();var style_rect:Rect2=screen.style_picker.get_global_rect();var button_rect:Rect2=screen.save_map_button.get_global_rect()
	print("CARTO_LAYOUT logical_panel=",panel," stage=",stage_rect," style=",style_rect," save=",button_rect," physical_root=",root.size," visible_rect=",root.get_visible_rect())
	expect(screen.preview.texture!=null and screen.stage_picker.is_visible_in_tree() and screen.style_picker.is_visible_in_tree() and screen.save_map_button.is_visible_in_tree() and panel.encloses(stage_rect) and panel.encloses(style_rect) and panel.encloses(button_rect) and stage_rect.end.x<=style_rect.position.x and style_rect.end.x<=button_rect.position.x,"actual cartography controls visible/nonoverlap within logical Studio")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("cartographic_continent_ru.png")),"actual cartographic terrain frame")
	screen.save_map_button.pressed.emit();await process_frame
	expect(screen.action=="map" and screen.dialog.visible,"SVG local path selection")
	var saved:String=dest.path_join("gui_cartographic_terrain.svg")
	pick(screen,saved);await process_frame
	expect(FileAccess.get_file_as_string(saved)==W.svg(screen.result,"terrain",true),"local SVG matches exact selected layer")
	screen.stage_picker.select(1);screen.stage_picker.item_selected.emit(1);await process_frame
	var marks:Array=screen.marker_rows()
	expect(marks.size()==5 and centers_match(screen),"all original candidate/held points remain; independently computed current positions")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("cartographic_sites_ru.png")),"actual cartographic sites")
	screen.style_picker.select(0);screen.style_picker.item_selected.emit(0);await process_frame
	expect(screen.marker_rows()==marks,"same native marker coordinates both styles")
	screen.style_picker.select(1);screen.style_picker.item_selected.emit(1);await process_frame
	screen.language_button.pressed.emit();screen.stage_picker.select(2);screen.stage_picker.item_selected.emit(2);await process_frame
	await process_frame
	var marks_en:Array=screen.marker_rows()
	print("CARTO_MARKERS_RU ",marks)
	print("CARTO_MARKERS_EN ",marks_en)
	expect(screen.details.text.contains("original route samples unchanged") and identity(marks_en)==identity(marks) and centers_match(screen),"cross-language source identity/status and exact independently projected current centers")
	# Pixel positions can move after translation changes the logical panel width;
	# exact style invariance must compare the same language and layout.
	screen.style_picker.select(0);screen.style_picker.item_selected.emit(0);await process_frame
	await process_frame
	expect(screen.marker_rows()==marks_en and centers_match(screen),"exact marker positions same EN corridor layout in grid")
	screen.style_picker.select(1);screen.style_picker.item_selected.emit(1);await process_frame
	await process_frame
	expect(screen.marker_rows()==marks_en and centers_match(screen),"exact marker positions same EN corridor layout in cartography")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("cartographic_corridors_en.png")),"actual cartographic corridors")
	screen.save_map_button.pressed.emit();await process_frame
	pick(screen,dest.path_join("gui_cartographic_corridors.svg"));await process_frame
	expect(FileAccess.file_exists(dest.path_join("gui_cartographic_corridors.svg")),"corridor SVG separate export")
	screen.save_map_button.pressed.emit();await process_frame
	screen.style_picker.select(0);screen.style_picker.item_selected.emit(0)
	pick(screen,dest.path_join("stale_map_should_not_exist.svg"))
	expect(not FileAccess.file_exists(dest.path_join("stale_map_should_not_exist.svg")),"changed presentation refuses stale file picker")
	screen.style_picker.select(1);screen.style_picker.item_selected.emit(1);await process_frame
	screen.organic_menu.get_popup().id_pressed.emit(1);await process_frame
	screen.stage_picker.select(0);screen.stage_picker.item_selected.emit(0);await process_frame
	expect(screen.cartographic() and screen.result.terrain.summary.land_samples==1797 and screen.details.text.contains("no new samples"),"second actual map retains cartographic selection")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("cartographic_islands_en.png")),"actual cartographic islands")
	screen._author_demo(false);await process_frame
	expect(screen.stage_key()=="design" and screen.author_ready() and screen.cartographic() and screen.save_map_button.disabled,"author design overlay stays valid but candidate SVG save disabled")
	var author_pin:String=T.json_text(screen.author_result.value)
	screen.style_picker.select(0);screen.style_picker.item_selected.emit(0);await process_frame
	expect(screen.author_ready() and T.json_text(screen.author_result.value)==author_pin,"style switch does not reapprove/revoke author declaration")
	screen.stage_picker.select(0);screen.stage_picker.item_selected.emit(0);await process_frame
	screen.save_map_button.pressed.emit();await process_frame
	screen.fields["seed"].value=int(screen.fields["seed"].value)+1;await process_frame
	pick(screen,dest.path_join("dirty_map_should_not_exist.svg"))
	expect(screen.dirty and screen.save_map_button.disabled and not FileAccess.file_exists(dest.path_join("dirty_map_should_not_exist.svg")),"dirty source cannot export stale map")
	screen.back_button.pressed.emit();await process_frame
	expect(workbench.main_panel.visible and int(root.content_scale_aspect)==old_aspect and T.json_text(workbench.plan)==original,"leave Studio restores prior workbench")
	print("WORLD_CARTOGRAPHY_UI ",count-failures,"/",count,"; failures=",failures)
	workbench.queue_free();await process_frame
	quit(0 if failures==0 else 2)
