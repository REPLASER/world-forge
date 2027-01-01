extends SceneTree
const MAIN=preload("res://ui/main.tscn")
const T=preload("res://core/terrain.gd")
const W=preload("res://core/studio.gd")
const F=preload("res://core/forge.gd")
var count:=0
var failures:=0
func expect(ok:bool,why:String):
	count+=1
	if not ok:failures+=1;printerr("FAIL "+why)
func _initialize():call_deferred("_run")
func capture(path:String)->bool:
	var image:=root.get_texture().get_image()
	return image!=null and not image.is_empty() and image.get_width()==1280 and image.get_height()==720 and image.save_png(path)==OK
func _run():
	var destination:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	if destination.is_empty():destination=ProjectSettings.globalize_path("user://organic_ui_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	var visible:bool=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	DirAccess.make_dir_recursive_absolute(destination);root.size=Vector2i(1280,720)
	var old_aspect:int=int(root.content_scale_aspect)
	var workbench=MAIN.instantiate();root.add_child(workbench)
	await process_frame
	await process_frame
	var original:String=T.json_text(workbench.plan)
	workbench.world_button.pressed.emit();await process_frame
	var screen=workbench.world_studio
	expect(screen.visible and not screen.organic_fields.visible and screen.algorithm_picker.selected==0,"classic remains initial default without organic controls")
	expect(screen.source.terrain.schema=="wf.terrain_params.v1" and screen.current_spec().terrain.size()==15,"classic source retains exact keyed contract")
	screen.organic_menu.get_popup().id_pressed.emit(0);await process_frame
	if screen.result.is_empty():quit(2);return
	expect(screen.source.terrain.schema=="wf.terrain_params.v2" and screen.source.terrain.size()==19 and screen.algorithm_picker.selected==1 and screen.organic_fields.visible,"direct menu populates organic controls")
	expect(screen.result.terrain.summary.land_samples==2036 and screen.result.terrain.summary.coast_edges_cardinal==280,"generated organic geography visible")
	expect(screen.organic_menu.get_global_rect().end.x<=screen.open_button.get_global_rect().position.x and screen.export_button.get_global_rect().end.x<=screen.validate_button.get_global_rect().position.x,"wide toolbar no overlap")
	expect(screen.algorithm_picker.get_global_rect().end.x<=screen.preview.get_global_rect().position.x and screen.generate_button.get_global_rect().end.x<=screen.preview.get_global_rect().position.x,"controls outside the actual preview")
	screen.stage_picker.select(0);screen.stage_picker.item_selected.emit(0);await process_frame
	expect(screen.details.text.contains("v2") and screen.preview.texture!=null,"real terrain stage displays new relief information")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(destination.path_join("organic_continent_ru.png")),"native continent map frame at 1280x720")
	screen.stage_picker.select(1);screen.stage_picker.item_selected.emit(1);await process_frame
	expect(screen.marker_rows().size()>0 and screen.preview.texture!=null,"organic terrain leads into actual site preview")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(destination.path_join("organic_sites_ru.png")),"native candidate site frame")
	screen.language_button.pressed.emit()
	screen.stage_picker.select(2);screen.stage_picker.item_selected.emit(2);await process_frame
	expect(screen.details.text.contains("no path") and not screen.dirty,"actual corridor outcomes, not approved roads")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(destination.path_join("organic_corridors_en.png")),"native candidate corridor frame")
	var first:Array=screen.result.terrain.height_m.duplicate()
	var export_dir:String=destination.path_join("organic_gui_export")
	screen.export_button.pressed.emit();await process_frame
	expect(screen.action=="export" and screen.dialog.visible,"organic world export uses actual path dialog")
	screen.dialog.hide();screen.dialog.file_selected.emit(export_dir);await process_frame
	expect(W.validate_folder(screen.source,export_dir).ok,"organic GUI export exact ten-file replay")
	screen.organic_menu.get_popup().id_pressed.emit(1);await process_frame
	screen.stage_picker.select(0);screen.stage_picker.item_selected.emit(0);await process_frame
	expect(screen.result.terrain.summary.land_samples==1797 and screen.result.terrain.summary.land_components_cardinal==6 and screen.result.terrain.height_m!=first,"actual archipelago differs and has varied component sizes")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(destination.path_join("organic_islands_en.png")),"native archipelago frame")
	screen.organic_menu.get_popup().id_pressed.emit(2);await process_frame
	expect(screen.result.terrain.summary.land_samples==2427 and screen.result.terrain.height_m!=first,"alternate seed actual terrain")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(destination.path_join("organic_alternate_en.png")),"native alternate seed frame")
	var locked:Array=screen.source.terrain.height_locks.duplicate(true)
	screen.fields["coast_detail_permille"].value=0;await process_frame
	expect(screen.dirty and screen.result.is_empty() and screen.preview.texture==null and screen.export_button.disabled,"organic edit invalidates stale preview/export")
	expect(screen.current_spec().terrain.coast_detail_permille==0 and screen.current_spec().terrain.height_locks==locked,"authored height locks retained in edited source")
	screen.algorithm_picker.select(0);screen.algorithm_picker.item_selected.emit(0);await process_frame
	expect(not screen.organic_fields.visible and screen.current_spec().terrain.schema=="wf.terrain_params.v1" and screen.current_spec().terrain.size()==15,"explicit classic switch strips only optional keys")
	screen.continent_button.pressed.emit();await process_frame
	expect(screen.source.terrain.schema=="wf.terrain_params.v1" and screen.source.terrain.seed==9137 and screen.result.terrain.summary.land_samples==3184,"old classic preset returns unchanged geography")
	screen.back_button.pressed.emit();await process_frame
	expect(workbench.main_panel.visible and int(root.content_scale_aspect)==old_aspect and T.json_text(workbench.plan)==original,"leave Studio restores aspect and settlement plan")
	print("WORLD_FORGE_ORGANIC_UI ",count-failures,"/",count,"; failures=",failures)
	workbench.queue_free();await process_frame
	quit(0 if failures==0 else 2)
