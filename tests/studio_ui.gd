extends SceneTree
## Local synthetic Studio smoke, headless or genuine rendering on an isolated QA directory.
const MAIN=preload("res://ui/main.tscn")
const W=preload("res://core/studio.gd")
const F=preload("res://core/forge.gd")
const T=preload("res://core/terrain.gd")
var count:=0
var failures:=0

func expect(ok:bool,why:String):
	count+=1
	if not ok:failures+=1;printerr("FAIL "+why)

func _initialize():call_deferred("_run")

func pick(screen,path:String):
	screen.dialog.hide()
	screen.dialog.file_selected.emit(path)

func capture(path:String)->bool:
	var image:=root.get_texture().get_image()
	return image!=null and not image.is_empty() and image.save_png(path)==OK

func _run():
	var destination:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	var visible:bool=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	if destination.is_empty():destination=ProjectSettings.globalize_path("user://studio_ui_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(destination)
	root.size=Vector2i(1280,720)
	var old_aspect:int=int(root.content_scale_aspect)
	var workbench=MAIN.instantiate();root.add_child(workbench)
	await process_frame
	await process_frame
	var initial:String=T.json_text(workbench.plan)
	workbench.world_button.pressed.emit()
	await process_frame
	await process_frame
	var screen=workbench.world_studio
	expect(screen.visible and not workbench.main_panel.visible,"real studio header action opens independent screen")
	expect(root.size==Vector2i(1280,720) and root.content_scale_aspect==Window.CONTENT_SCALE_ASPECT_EXPAND,"studio fills wide window without changing default workbench")
	expect(screen.advanced_button.get_global_rect().end.y<=screen.generate_button.get_global_rect().position.y and screen.advanced_button.is_visible_in_tree(),"advanced JSON button directly visible above Generate")
	if screen.result.is_empty():quit(2);return
	expect(not screen.dirty and screen.result.siting.summary.valid_candidates==5 and screen.result.corridors.summary.geometric_candidates==4 and screen.result.corridors.summary.held_routes==1,"actual preset builds three dependent layers")
	expect(screen.preview.texture!=null and not screen.export_button.disabled and not screen.save_button.disabled and not screen.validate_button.disabled,"current verified result has preview and enabled exports")
	expect(screen.banner.text.contains("5/5") and screen.banner.text.contains("4/5") and screen.banner.text.contains("HOLD"),"visible RU counts are exact")
	expect(screen.continent_button.get_global_rect().end.x<=screen.islands_button.get_global_rect().position.x and screen.export_button.get_global_rect().end.x<=screen.validate_button.get_global_rect().position.x,"toolbar does not overlap")
	expect(screen.generate_button.get_global_rect().end.x<=screen.preview.get_global_rect().position.x,"controls and map are separate")
	expect(screen.preview.get_global_rect().end.y<=screen.details.get_global_rect().position.y,"map and detail region separate")
	screen.stage_picker.select(0);screen.stage_picker.item_selected.emit(0)
	await process_frame
	expect(screen.details.text.contains("Суша") and screen.details.text.contains("полный сток") and screen.preview.texture!=null and screen.marker_rows().is_empty(),"terrain stage chooses native map and explicitly full drainage")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(destination.path_join("studio_continent_terrain_ru.png")),"actual terrain RU frame")
	screen.stage_picker.select(1);screen.stage_picker.item_selected.emit(1)
	await process_frame
	expect(screen.details.text.contains("#5 market_role_01") and screen.preview.texture!=null and screen.stage_picker.get_item_text(1)=="Площадки","site stage shows mapped marker IDs and corrected title")
	var markers:Array=screen.marker_rows()
	expect(markers.size()==5 and markers[0].number==1 and markers[4].number==5 and markers[4].site_id=="market_role_01","numbered overlay exactly matches ordered source slots")
	var inside:=true
	for marker in markers:
		if not Rect2(Vector2.ZERO,screen.preview.size).has_point(marker.center):inside=false
	expect(inside,"native marker centres lie in actual resized texture")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(destination.path_join("studio_continent_sites_ru.png")),"actual site RU frame")
	screen.language_button.pressed.emit()
	screen.stage_picker.select(2);screen.stage_picker.item_selected.emit(2)
	await process_frame
	expect(screen.details.text.contains("#1–#2 grain_mill") and screen.details.text.contains("HOLD_DRAINAGE_CONTACT") and screen.banner.text.contains("Sites 5/5"),"EN corridor view and honest HOLD")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(destination.path_join("studio_continent_corridors_en.png")),"actual 1280x720 corridor frame")
	var presetpath:String=destination.path_join("studio_saved_preset.json")
	screen.save_button.pressed.emit();await process_frame
	expect(screen.dialog.visible and screen.action=="preset","save preset opens local dialog")
	pick(screen,presetpath);await process_frame
	var preset:=F.read_json(presetpath)
	expect(preset.ok and T.json_text(screen.source)==FileAccess.get_file_as_string(presetpath),"saved preset is exact canonical source")
	var folder:String=destination.path_join("studio_gui_export")
	screen.export_button.pressed.emit();await process_frame
	expect(screen.dialog.visible and screen.action=="export","export uses user-selected new folder path")
	pick(screen,folder);await process_frame
	var verified:=W.validate_folder(screen.source,folder)
	expect(verified.ok and verified.files==10 and verified.source_replayed,"GUI folder validates with exact source and all ten files")
	screen.validate_button.pressed.emit();await process_frame
	expect(screen.action=="validate" and screen.dialog.visible,"validate picks existing folder")
	screen.dialog.hide();screen.dialog.dir_selected.emit(folder);await process_frame
	expect(screen.status.text.contains("Done:"),"GUI reports actual strict validation")
	var old_height:Array=screen.result.terrain.height_m.duplicate()
	var old_seed:int=screen.source.terrain.seed
	screen.fields["seed"].value=old_seed+1;await process_frame
	expect(screen.dirty and screen.result.is_empty() and screen.preview.texture==null and screen.save_button.disabled and screen.export_button.disabled and screen.validate_button.disabled,"edit invalidates old outputs and preview")
	var stale:String=destination.path_join("stale_should_not_exist")
	screen.action="export";screen._file_selected(stale)
	expect(not DirAccess.dir_exists_absolute(stale),"stale programmatic export cannot write")
	screen.generate_button.pressed.emit();await process_frame
	expect(not screen.dirty and screen.source.terrain.seed==old_seed+1 and screen.result.terrain.height_m!=old_height,"actual seed changes height samples")
	screen.open_button.pressed.emit();await process_frame
	pick(screen,presetpath);await process_frame
	expect(screen.source.terrain.seed==old_seed and screen.result.terrain.height_m==old_height,"load saved preset restores exact geography")
	screen.advanced_button.pressed.emit();await process_frame
	expect(screen.advanced_dialog.visible and screen.advanced_text.text.contains("wf.world_studio.v1"),"advanced editable source access")
	var changed:Dictionary=screen.source.duplicate(true);changed.corridors.drainage_mode="BLOCK"
	screen.advanced_text.text=T.json_text(changed);screen.advanced_dialog.get_ok_button().pressed.emit();await process_frame
	expect(not screen.dirty and screen.result.corridors.routes[0].status=="HOLD_NO_PATH" and screen.result.corridors.routes[0].path_samples_xz.is_empty(),"advanced source edit applies strict policy")
	screen.islands_button.pressed.emit();await process_frame
	screen.stage_picker.select(2);screen.stage_picker.item_selected.emit(2);await process_frame
	expect(screen.result.siting.summary.valid_candidates==3 and screen.result.corridors.summary.geometric_candidates==1 and screen.result.corridors.summary.held_routes==3 and screen.details.text.contains("HOLD_NO_PATH"),"other preset shows actual disconnected and unavailable candidates")
	markers=screen.marker_rows()
	expect(markers.size()==4 and markers[0].number==1 and markers[0].site_id=="spring_role_01" and markers[3].number==4 and screen.details.text.contains("#3–#5 missing_camp"),"held authored slot marker retained, unplaced #5 not drawn, route list exact endpoints")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(destination.path_join("studio_island_corridors_en.png")),"actual island corridor frame")
	var malformed:Dictionary=screen.source.duplicate(true);malformed.siting.locks[0].x=-10
	expect(not screen.apply_source(malformed) and screen.dirty and screen.result.is_empty() and screen.banner.text.contains("ERROR") and screen.export_button.disabled,"invalid input explicitly refused, no stale export")
	screen.continent_button.pressed.emit();await process_frame
	expect(not screen.dirty and screen.result.siting.summary.valid_candidates==5,"valid retry recovers")
	screen.back_button.pressed.emit();await process_frame
	expect(not screen.visible and workbench.main_panel.visible and T.json_text(workbench.plan)==initial and int(root.content_scale_aspect)==old_aspect,"return to exact untouched original workbench and restore original aspect")
	workbench.queue_free();await process_frame
	print("WORLD_STUDIO_GUI %d/%d; failures=%d"%[count-failures,count,failures])
	quit(0 if failures==0 else 2)
