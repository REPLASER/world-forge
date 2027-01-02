extends SceneTree
const MAIN=preload("res://ui/main.tscn")
const T=preload("res://core/terrain.gd")
const H=preload("res://core/hydrology.gd")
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
func pick(screen,path:String):
	screen.dialog.hide();screen.dialog.file_selected.emit(path)
func _run():
	var dest:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	var visible:bool=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	if dest.is_empty():dest=ProjectSettings.globalize_path("user://hydrology_ui_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(dest);root.size=Vector2i(1280,720)
	var original_aspect:int=int(root.content_scale_aspect)
	var workbench=MAIN.instantiate();root.add_child(workbench)
	await process_frame
	await process_frame
	var original:String=T.json_text(workbench.plan)
	workbench.world_button.pressed.emit();await process_frame
	var screen=workbench.world_studio
	expect(not screen.hydro_button.visible and screen.hydro_result.is_empty(),"original Studio default has no eager hydrology")
	screen.organic_menu.get_popup().id_pressed.emit(0);await process_frame
	var terrain:String=T.json_text(screen.result.terrain)
	var sites:String=T.json_text(screen.result.siting);var corridors:String=T.json_text(screen.result.corridors);var pin:String=T.json_text(screen.source)
	screen.stage_picker.select(4);screen.stage_picker.item_selected.emit(4);await process_frame
	await process_frame
	expect(screen.stage_key()=="hydrology" and screen.hydro_button.visible and not screen.hydro_button.disabled and screen.marker_rows().is_empty(),"new explicit analysis stage and local report control")
	if screen.hydro_result.is_empty():quit(2);return
	expect(screen.hydro_result.summary.source_to_dry_sink_land_cells==326 and screen.hydro_result.summary.potential_conditional_land_cells==326 and screen.hydro_result.summary.land_basins==13,"actual continent source and conditional analysis")
	expect(T.json_text(screen.result.terrain)==terrain and T.json_text(screen.result.siting)==sites and T.json_text(screen.result.corridors)==corridors and T.json_text(screen.source)==pin and not screen.dirty,"analysis does not mutate source, candidate geometry or routes")
	var panel:Rect2=screen.get_global_rect()
	expect(panel.encloses(screen.hydro_button.get_global_rect()) and screen.save_map_button.get_global_rect().end.x<=screen.hydro_button.get_global_rect().position.x,"actual report visible, no controls overlap in wide logical frame")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("hydrology_continent_grid_ru.png")),"native grid hydrology view")
	screen.style_picker.select(1);screen.style_picker.item_selected.emit(1);await process_frame
	expect(screen.cartographic() and not screen.dirty and H.audit(screen.result.terrain,screen.hydro_result).ok,"alternate presentation of exact report")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("hydrology_continent_cartographic_ru.png")),"native cartographic hydrology view")
	screen.hydro_button.pressed.emit();await process_frame
	expect(screen.dialog.visible and screen.action=="hydro_report","explicit local report path")
	var report_path:String=dest.path_join("gui-hydrology.json");pick(screen,report_path);await process_frame
	expect(FileAccess.get_file_as_string(report_path)==T.json_text(screen.hydro_result),"GUI report exact")
	screen.save_map_button.pressed.emit();await process_frame
	var svg_path:String=dest.path_join("gui-hydrology.svg");pick(screen,svg_path);await process_frame
	expect(FileAccess.get_file_as_string(svg_path)==H.svg_text(screen.result.terrain,screen.hydro_result,true),"GUI map exact current style")
	screen.language_button.pressed.emit();screen.stage_picker.select(1);screen.stage_picker.item_selected.emit(1);await process_frame
	expect(not screen.hydro_button.visible and T.json_text(screen.result.siting)==sites and screen.marker_rows().size()==5,"normal candidate stage unchanged and analysis export hidden")
	screen.stage_picker.select(4);screen.stage_picker.item_selected.emit(4);await process_frame
	expect(screen.hydro_result.summary.potential_conditional_land_cells==326 and screen.details.text.contains("Potential: downhill") and screen.details.text.contains("conditional"),"EN actual source vs potential detail")
	screen.organic_menu.get_popup().id_pressed.emit(1);await process_frame
	expect(screen.hydro_result.summary.potential_conditional_land_cells==7 and screen.hydro_result.summary.source_to_dry_sink_land_cells==10,"actual islands potential alternative")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("hydrology_islands_en.png")),"native islands hydrology")
	screen.organic_menu.get_popup().id_pressed.emit(2);await process_frame
	expect(screen.hydro_result.summary.potential_conditional_land_cells==653 and screen.hydro_result.summary.maximum_land_fill_gap_m==243,"actual alternate large spill gap displayed")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("hydrology_alternate_en.png")),"native alternate hydrology")
	screen.hydro_button.pressed.emit();await process_frame
	screen.fields["relief_m"].value=100;screen.fields["sea_level_m"].value=-2000;await process_frame
	expect(screen.dirty and screen.hydro_result.is_empty() and screen.hydro_button.disabled,"source edits invalidate hydrology")
	pick(screen,dest.path_join("stale-hydrology.json"))
	expect(not FileAccess.file_exists(dest.path_join("stale-hydrology.json")),"stale report blocked")
	screen.generate_button.pressed.emit();await process_frame
	expect(not screen.dirty and screen.hydro_result.status=="HOLD_NO_OCEAN_OUTLET" and screen.hydro_result.summary.closed_no_outlet_land_cells==6144 and screen.hydro_result.overflow_edges.is_empty(),"actual all-land world closed without fictional outlet")
	expect(screen.banner.text.contains("HOLD") and screen.notice.text.contains("not water"),"closed status and no physical water claim visible")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("hydrology_closed_en.png")),"native closed no-outlet analysis")
	screen.hydro_button.pressed.emit();await process_frame
	pick(screen,dest.path_join("closed-hydrology.json"));await process_frame
	expect(T.write_new(dest.path_join("closed-terrain.json"),"json",T.json_text(screen.result.terrain)).ok and FileAccess.file_exists(dest.path_join("closed-hydrology.json")),"actual closed-domain report and canonical terrain evidence")
	# A currently accepted author design is not revoked merely by inspecting hydraulics.
	screen._author_demo(false);await process_frame
	var author_pin:String=T.json_text(screen.author_result.value)
	screen.stage_picker.select(4);screen.stage_picker.item_selected.emit(4);await process_frame
	expect(screen.author_ready() and T.json_text(screen.author_result.value)==author_pin and not screen.hydro_result.scope.used_by_site_or_road_constraints,"analysis is not used to approve or mutate author design")
	screen.back_button.pressed.emit();await process_frame
	expect(workbench.main_panel.visible and T.json_text(workbench.plan)==original and int(root.content_scale_aspect)==original_aspect,"leave Studio restores settlement workbench")
	print("WORLD_HYDROLOGY_UI ",count-failures,"/",count,"; failures=",failures)
	workbench.queue_free();await process_frame
	quit(0 if failures==0 else 2)
