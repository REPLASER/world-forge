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
func select_row(control:ItemList,index:int):
	control.select(index);control.item_selected.emit(index)
func text_input(control:LineEdit,value:String):
	control.text=value;control.text_changed.emit(value)
func choose_slot(control:OptionButton,id:String)->bool:
	for i in control.item_count:
		if str(control.get_item_metadata(i))==id:
			control.select(i);control.item_selected.emit(i);return true
	return false
func pick(screen,path:String):
	screen.dialog.hide();screen.dialog.file_selected.emit(path)
func layout_ok(ed,actions:Array,label:String)->bool:
	# Window-local logical coordinates versus the parent logical viewport;
	# never compare logical positions to the physical 1280 framebuffer size.
	var local:Rect2=ed.get_visible_rect()
	var parent_rect:Rect2=root.get_visible_rect()
	var window_rect:=Rect2(Vector2(ed.position),Vector2(ed.size))
	var ok_rect:Rect2=ed.get_ok_button().get_global_rect()
	var cancel_rect:Rect2=ed.get_cancel_button().get_global_rect()
	var status_rect:Rect2=ed.summary.get_global_rect()
	var scroll:Control=ed.tabs.get_tab_control(ed.tabs.current_tab)
	var scroll_rect:Rect2=scroll.get_global_rect()
	print("REQUIREMENTS_LAYOUT ",label," parent=",parent_rect," window=",window_rect," local=",local," ok=",ok_rect," cancel=",cancel_rect," summary=",status_rect," scroll=",scroll_rect," bound_content=",ed.get_contents_minimum_size()," wrap=",ed.wrap_controls)
	var good:bool=not ed.wrap_controls and parent_rect.encloses(window_rect) and local.encloses(ed.body_panel.get_global_rect()) and local.encloses(ok_rect) and local.encloses(cancel_rect) and local.encloses(status_rect) and ed.get_ok_button().is_visible_in_tree() and ed.get_cancel_button().is_visible_in_tree() and ed.summary.is_visible_in_tree()
	for control in actions:
		var rect:Rect2=control.get_global_rect()
		print("REQUIREMENTS_ACTION ",control.text," rect=",rect)
		if not control.is_visible_in_tree() or not scroll_rect.encloses(rect) or not local.encloses(rect):good=false
	return good

func collision_labels(screen)->bool:
	var original:Array=screen.marker_rows();var labels:Array=screen.marker_callouts()
	if original.size()!=5 or labels.size()!=5 or labels!=screen.marker_callouts():return false
	var held_one:Dictionary={};var held_five:Dictionary={}
	for i in labels.size():
		var row:Dictionary=labels[i]
		if row.center!=original[i].center or row.number!=original[i].number or row.site_id!=original[i].site_id or not row.label_visible:return false
		if row.number==1:held_one=row
		if row.number==5:held_five=row
	for i in labels.size():
		for j in range(i+1,labels.size()):
			if labels[i].label_center.distance_to(labels[j].label_center)<23.0:return false
	if held_one.is_empty() or held_five.is_empty():return false
	print("REQUIREMENTS_CALLOUT_1 ",held_one," CALLOUT_5 ",held_five)
	return held_one.leader and held_five.leader and held_one.center.distance_to(held_five.center)<26.0 and held_one.label_center!=held_one.center and held_five.label_center!=held_five.center

func _run():
	var dest:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	if dest.is_empty():dest=ProjectSettings.globalize_path("user://requirements_ui_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	var visible:bool=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	DirAccess.make_dir_recursive_absolute(dest);root.size=Vector2i(1280,720)
	var original_aspect:int=int(root.content_scale_aspect)
	var workbench=MAIN.instantiate();root.add_child(workbench)
	await process_frame
	await process_frame
	var original:String=T.json_text(workbench.plan)
	workbench.world_button.pressed.emit();await process_frame
	var screen=workbench.world_studio
	screen.islands_button.pressed.emit();await process_frame
	var base:String=T.json_text(screen.source)
	var base_terrain:String=T.json_text(screen.result.terrain)
	expect(screen.requirements_button.is_visible_in_tree() and not screen.requirements_button.disabled and screen.result.siting.summary.requested_sites==5,"native entry visible on real Studio")
	screen.requirements_button.pressed.emit();await process_frame
	await process_frame
	var ed=screen.requirements_editor
	expect(ed.visible and ed.tabs.get_tab_count()==3 and T.json_text(ed.draft)==base,"structured draft opens exact existing data in three tabs")
	expect(ed.get_ok_button().text=="Применить и создать" and ed.get_cancel_button().text=="Отмена","RU native editor controls localized")
	expect(layout_ok(ed,[ed.role_add,ed.clone_button,ed.role_remove],"roles"),"actual full modal, footer and role actions inside visible window")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("requirements_roles_ru.png")),"actual RU roles editor")
	select_row(ed.role_list,2);ed.role_count.value=1;await process_frame
	expect(ed.draft.siting.requests[2].role_id=="camp_role" and ed.draft.siting.requests[2].count==1 and ed.draft.corridors.routes.size()==4,"draft edit no silent route deletion")
	expect(ed.draft.corridors.routes[3].to_site_id=="camp_role_02" and ed.summary.text.contains("camp_role_02"),"dangling reference exact and visible")
	expect(T.json_text(screen.source)==base and T.json_text(screen.result.terrain)==base_terrain,"draft does not alter source or terrain")
	ed.get_ok_button().pressed.emit();await process_frame
	await process_frame
	expect(layout_ok(ed,[ed.role_add,ed.clone_button,ed.role_remove],"refusal"),"invalid draft footer and refusal remain within visible window")
	expect(ed.visible and ed.summary.text.contains("ОТКАЗ") and ed.summary.text.contains("endpoints") and T.json_text(screen.source)==base,"atomic validator refuses dangling endpoint and preserves previous world")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("requirements_refusal_ru.png")),"actual refusal and still-open draft")
	ed.get_cancel_button().pressed.emit();await process_frame
	expect(not ed.visible and T.json_text(screen.source)==base and T.json_text(screen.result.terrain)==base_terrain,"Cancel discards draft and retains map")
	screen.language_button.pressed.emit();screen.requirements_button.pressed.emit();await process_frame
	expect(ed.visible and ed.get_ok_button().text=="Apply and build" and ed.get_cancel_button().text=="Cancel","EN editor localized")
	select_row(ed.role_list,2);ed.role_count.value=1
	ed.tabs.current_tab=2;select_row(ed.route_list,3)
	expect(ed.route_to.get_item_text(ed.route_to.selected).contains("Missing: camp_role_02"),"still-visible unresolved endpoint in route editor")
	ed.route_remove.pressed.emit();await process_frame
	expect(ed.draft.corridors.routes.size()==3 and ed.draft.siting.requests[2].count==1,"explicit route removal fixes only chosen pair")
	ed.get_ok_button().pressed.emit();await process_frame
	expect(not ed.visible and not screen.dirty and screen.source.siting.requests[2].count==1 and screen.source.corridors.routes.size()==3,"atomic Apply accepts corrected world")
	expect(screen.result.siting.summary.requested_sites==4 and screen.source.siting.locks[0]=={"site_id":"spring_role_01","x":5,"z":5},"prior author lock preserved exactly")
	var site_candidate:Array=[]
	for row in screen.result.siting.sites:
		if row.site_id=="spring_role_02" and row.sample_xz!=null:site_candidate=row.sample_xz.duplicate()
	expect(not site_candidate.is_empty(),"existing candidate to copy explicitly")
	screen.requirements_button.pressed.emit();await process_frame
	select_row(ed.role_list,2);ed.clone_button.pressed.emit();await process_frame
	expect(ed.draft.siting.requests.size()==4 and ed.draft.siting.requests[3].role_id=="" and ed.draft.siting.requests[3].count==0,"explicit clone needs author ID/count, no hidden values")
	text_input(ed.role_id,"scout_role");ed.role_count.value=1
	ed.role_water.select(3);ed.role_water.item_selected.emit(3)
	expect(ed.draft.siting.requests[3].water.kind=="RIVER" and ed.draft.siting.requests[3].water.max_distance_cells==null and ed.role_distance.text.is_empty(),"new water policy requires explicit distance")
	text_input(ed.role_distance,"6");ed.biome_controls["dryland"].button_pressed=true
	expect(ed.draft.siting.requests[3].water.max_distance_cells==6 and ed.draft.siting.requests[3].allowed_biomes.has("dryland"),"explicit role biome/water fields update draft")
	ed.tabs.current_tab=1;ed.lock_add.pressed.emit();await process_frame
	expect(ed.draft.siting.locks[1]=={"site_id":"","x":-1,"z":-1},"new lock requires explicit site and coords")
	expect(choose_slot(ed.lock_site,"spring_role_02") and not ed.copy_button.disabled,"explicit source slot and available sample")
	ed.copy_button.pressed.emit();await process_frame
	expect(ed.draft.siting.locks[1].x==site_candidate[0] and ed.draft.siting.locks[1].z==site_candidate[1],"copied only the explicitly selected current sample")
	ed.lock_add.pressed.emit();expect(choose_slot(ed.lock_site,"scout_role_01"),"new role slot available to lock")
	ed.lock_x.value=5;ed.lock_z.value=6;await process_frame
	expect(ed.draft.siting.locks[2]=={"site_id":"scout_role_01","x":5,"z":6},"explicit coordinate inputs preserved in draft")
	await process_frame
	expect(layout_ok(ed,[ed.lock_add,ed.lock_remove,ed.copy_button],"locks"),"lock actions, footer and actual coordinates visible")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("requirements_locks_en.png")),"actual lock coordinate editor")
	ed.tabs.current_tab=2;ed.route_add.pressed.emit();await process_frame
	expect(ed.draft.corridors.routes[3]=={"route_id":"","from_site_id":"","to_site_id":""},"new pair has no implicit endpoints")
	text_input(ed.route_id,"station_scout")
	expect(choose_slot(ed.route_from,"station_role_01") and choose_slot(ed.route_to,"scout_role_01"),"explicit endpoints selected")
	text_input(ed.cost_controls["dryland"],"3")
	expect(ed.draft.corridors.biome_costs.dryland==3 and ed.draft.corridors.biome_costs.snow==null,"explicit cost edit, blocked retained")
	await process_frame
	expect(layout_ok(ed,[ed.route_add,ed.route_remove],"routes"),"route actions, footer and actual form visible")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("requirements_routes_en.png")),"actual route editor and explicit biome costs")
	ed.get_ok_button().pressed.emit();await process_frame
	expect(not ed.visible and not screen.dirty and screen.source.siting.requests[3].role_id=="scout_role" and screen.result.siting.summary.requested_sites==5,"new explicit role and pairs applied as real generated world")
	expect(screen.source.siting.locks[1].x==site_candidate[0] and screen.source.siting.locks[1].z==site_candidate[1] and screen.source.siting.locks[2].x==5 and screen.source.siting.locks[2].z==6,"actual copied and manual locks unchanged")
	var scout:Dictionary={}
	for row in screen.result.siting.sites:
		if row.site_id=="scout_role_01":scout=row
	expect(not scout.is_empty() and scout.sample_xz==[5,6] and scout.status=="HOLD_AUTHORED_LOCK","unsuitable explicit lock visibly HOLD and never moved")
	screen.stage_picker.select(2);screen.stage_picker.item_selected.emit(2);await process_frame
	expect(screen.details.text.contains("station_scout") and screen.result.atlas.project==null and screen.result.atlas.route_bindings.is_empty(),"new candidate route visible, no automatic author approval")
	await process_frame
	expect(collision_labels(screen),"exact held source markers #1/#5, separated deterministic numbered callouts")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("requirements_result_en.png")),"actual resulting map and held site/corridor")
	var edited:String=T.json_text(screen.source)
	screen.save_button.pressed.emit();await process_frame
	var preset:String=dest.path_join("requirements-preset.json");pick(screen,preset);await process_frame
	expect(FileAccess.get_file_as_string(preset)==edited,"saved exact edited old-schema preset")
	screen.export_button.pressed.emit();await process_frame
	var folder:String=dest.path_join("requirements-world");pick(screen,folder);await process_frame
	expect(W.validate_folder(screen.source,folder).ok,"edited world exact ten-file replay")
	screen.requirements_button.pressed.emit();await process_frame
	select_row(ed.role_list,3);text_input(ed.role_id,"discarded")
	ed.get_cancel_button().pressed.emit();await process_frame
	expect(not ed.visible and T.json_text(screen.source)==edited,"late draft Cancel retains accepted source")
	screen._author_demo(false);await process_frame
	var author_before:String=T.json_text(screen.author_result.value)
	expect(screen.author_ready(),"existing author design unchanged feature")
	screen.requirements_button.pressed.emit();await process_frame
	ed.get_ok_button().pressed.emit();await process_frame
	expect(not ed.visible and screen.author_ready() and T.json_text(screen.author_result.value)==author_before,"unchanged valid Apply preserves current author declaration")
	screen.back_button.pressed.emit();await process_frame
	expect(workbench.main_panel.visible and T.json_text(workbench.plan)==original and int(root.content_scale_aspect)==original_aspect,"exit restores untouched settlement workbench")
	print("WORLD_REQUIREMENTS_UI ",count-failures,"/",count,"; failures=",failures)
	workbench.queue_free();await process_frame
	quit(0 if failures==0 else 2)
