extends SceneTree
const MAIN=preload("res://ui/main.tscn")
const F=preload("res://core/forge.gd")
const G=preload("res://core/profile.gd")
const T=preload("res://core/terrain.gd")
const R=preload("res://core/region.gd")
const E=preload("res://ui/profile_editor.gd")
const EXPECTED:="res://examples/profile.workshop.json"
const SCENARIO:="res://examples/profile.workshop.scenario.json"
var count:=0
var failures:=0
var cancel_events:=0
func expect(ok:bool,why:String):
	count+=1
	if not ok:failures+=1;printerr("FAIL "+why)
func _initialize():call_deferred("_run")
func capture(path:String)->bool:
	var image:=root.get_texture().get_image()
	return image!=null and not image.is_empty() and image.get_width()==1280 and image.get_height()==720 and image.save_png(path)==OK
func edit(control:LineEdit,text:String):
	control.text=text;control.text_changed.emit(text)
func edit_multi(control:TextEdit,text:String):
	control.text=text;control.text_changed.emit()
func choose_index(control:OptionButton,index:int):
	control.select(index);control.item_selected.emit(index)
func select_row(control:ItemList,index:int):
	control.select(index);control.item_selected.emit(index)
func pick_local(ed,path:String):
	ed.file_dialog.hide();ed.file_dialog.file_selected.emit(path)
func count_cancel():cancel_events+=1
func close_modal(ed)->bool:
	var previous:int=cancel_events
	ed.get_cancel_button().pressed.emit()
	if ed.visible:await ed.visibility_changed
	if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
	else:await process_frame
	return not ed.visible and ed.draft.is_empty() and not ed.file_dialog.visible and cancel_events==previous+1
func layout_ok(ed,actions:Array,tag:String)->bool:
	var local:Rect2=ed.get_visible_rect();var window_rect:=Rect2(Vector2(ed.position),Vector2(ed.size));var area:Rect2=ed.tabs.get_tab_control(ed.tabs.current_tab).get_global_rect()
	var consent:Rect2=ed.consent.get_global_rect();var status:Rect2=ed.status.get_global_rect();var ok:Rect2=ed.get_ok_button().get_global_rect();var cancel:Rect2=ed.get_cancel_button().get_global_rect()
	print("PROFILE_LAYOUT ",tag," parent=",root.get_visible_rect()," window=",window_rect," scroll=",area," consent=",consent," status=",status," footer=",ok)
	var valid:bool=root.get_visible_rect().encloses(window_rect) and local.encloses(ed.body_panel.get_global_rect()) and local.encloses(consent) and local.encloses(status) and local.encloses(ok) and local.encloses(cancel) and area.end.y<=consent.position.y and consent.end.y<=status.position.y and status.end.y<=ok.position.y
	for item in actions:
		if not item.is_visible_in_tree() or not area.encloses(item.get_global_rect()):valid=false
	return valid
func fill_kit(ed,row:Dictionary):
	ed.kit_add.pressed.emit()
	for key in ["id","name","color"]:edit(ed.kit_fields[key],str(row[key]))
	edit(ed.kit_fields.variants,str(int(row.variants)));edit_multi(ed.kit_cells,E.cell_text(row.cells));edit(ed.door_x,str(int(row.port[0])));edit(ed.door_z,str(int(row.port[1])));choose_index(ed.door_direction,["","N","E","S","W"].find(row.port[2]))
func fill_archetype(ed,row:Dictionary):
	ed.archetype_add.pressed.emit();edit(ed.archetype_id,str(row.id))
	for key in ["stock_resources","demand_resources","base_roles"]:edit_multi(ed.archetype_fields[key],"\n".join(row[key]))
func fill_recipe(ed,row:Dictionary):
	ed.detail_add.pressed.emit();edit(ed.detail_fields.id,str(row.id));edit_multi(ed.detail_fields.inputs_g,E.mass_text(row.inputs_g));edit_multi(ed.detail_fields.outputs_g,E.mass_text(row.outputs_g))
func fill_role(ed,row:Dictionary):
	ed.detail_add.pressed.emit();edit(ed.detail_fields.kit,str(row.kit));choose_index(ed.detail_fields.kind,E.KINDS.find(row.kind));edit(ed.detail_fields.capacity,str(int(row.capacity)))
	for key in ["recipe","resource","metric"]:
		if row.has(key):edit(ed.detail_fields[key],str(row[key]))
func fill_link(ed,row:Dictionary):
	ed.detail_add.pressed.emit()
	for key in ["resource","supplier","consumer"]:edit(ed.detail_fields[key],str(row[key]))
	for key in ["capacity","max_steps"]:edit(ed.detail_fields[key],str(int(row[key])))
func _run():
	var dest:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	var visible:bool=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	if dest.is_empty():dest=ProjectSettings.globalize_path("user://profile_ui_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(dest);root.size=Vector2i(1280,720)
	var wb=MAIN.instantiate();root.add_child(wb);await process_frame;await process_frame
	var old_plan:String=T.json_text(wb.plan);var old_aspect:int=int(root.content_scale_aspect)
	wb.world_button.pressed.emit();await process_frame
	var screen=wb.world_studio;var menu:PopupMenu=screen.author_menu.get_popup();var source:String=T.json_text(screen.source);var candidate_pin:String=T.json_text(screen.result.atlas)
	var expected:=F.read_json(EXPECTED);var scenario:=F.read_json(SCENARIO)
	expect(expected.ok and scenario.ok,"independent neutral profile and scenario available")
	if not expected.ok or not scenario.ok:quit(2);return
	menu.id_pressed.emit(11);await process_frame;await process_frame
	var ed=screen.profile_editor;ed.canceled.connect(count_cancel)
	expect(ed.visible and ed.draft.id.is_empty() and ed.draft.quantity_unit.is_empty() and ed.draft.resources.is_empty() and ed.draft.catalog.kits.is_empty() and ed.draft.archetypes.is_empty(),"new profile starts entirely explicit blank")
	expect(layout_ok(ed,[ed.profile_id,ed.profile_label,ed.unit,ed.resources],"RU inputs"),"first-open profile inputs consent/status/footer visible")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("profile_empty_ru.png")),"actual new explicit blank profile")
	edit(ed.profile_id,str(expected.value.id));edit(ed.profile_label,str(expected.value.label));choose_index(ed.unit,1);edit_multi(ed.resources,"\n".join(expected.value.resources))
	ed.tabs.current_tab=1;await process_frame
	ed.kit_add.pressed.emit();await process_frame
	expect(ed.draft.catalog.kits[0].cells.is_empty() and ed.draft.catalog.kits[0].variants==null and ed.draft.catalog.kits[0].port==[null,null,""],"new kit has no artificial footprint or door")
	ed.kit_remove.pressed.emit();await process_frame
	for row in expected.value.catalog.kits:fill_kit(ed,row)
	select_row(ed.kit_list,1);await process_frame;await process_frame
	expect(layout_ok(ed,[ed.kit_list,ed.kit_add,ed.kit_fields.id,ed.kit_cells],"RU catalog"),"actual kit list and footprint fields bounded")
	edit_multi(ed.kit_cells,"0,0\n2,0");ed.get_ok_button().pressed.emit();await process_frame
	expect(ed.status.text.contains("Footprint not connected") and ed.visible and not screen.author_ready(),"disconnected kit refused")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("profile_kit_refusal_ru.png")),"actual disconnected kit refusal")
	edit_multi(ed.kit_cells,E.cell_text(expected.value.catalog.kits[1].cells))
	ed.tabs.current_tab=2;await process_frame
	for row in expected.value.archetypes:fill_archetype(ed,row)
	expect(ed.draft.archetypes.size()==2 and ed.draft.archetypes[1].recipes.is_empty() and ed.draft.archetypes[1].profiles.is_empty() and ed.draft.archetypes[1].links.is_empty(),"archetype keys explicit, no generated roles or recipes")
	expect(layout_ok(ed,[ed.archetype_list,ed.archetype_add,ed.archetype_id,ed.archetype_fields.stock_resources],"RU archetype"),"archetype list and keys visible")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("profile_archetype_ru.png")),"actual explicit archetype key lists")
	ed.tabs.current_tab=3;await process_frame
	for i in expected.value.archetypes.size():
		var role:Dictionary=expected.value.archetypes[i]
		choose_index(ed.detail_archetype,i)
		choose_index(ed.detail_section,0)
		for row in role.recipes:fill_recipe(ed,row)
		choose_index(ed.detail_section,1)
		for row in role.profiles:fill_role(ed,row)
		choose_index(ed.detail_section,2)
		for row in role.links:fill_link(ed,row)
	expect(T.json_text(R.normalized(ed.draft))==T.json_text(R.normalized(expected.value)),"fully authored profile keys/cells/recipes/capacity/links equal independent fixture")
	choose_index(ed.detail_archetype,1);choose_index(ed.detail_section,0);select_row(ed.detail_list,0);await process_frame
	edit_multi(ed.detail_fields.outputs_g,"ingot=8\nslag=3")
	ed.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(ed.visible and ed.status.text.contains("non-conserving mass recipe") and not screen.author_ready(),"true nonconserving gram recipe refused")
	expect(layout_ok(ed,[ed.detail_list,ed.detail_add,ed.detail_fields.inputs_g,ed.detail_fields.outputs_g],"RU recipe refusal"),"recipe refusal/status and inputs in bounded modal")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("profile_recipe_refusal_ru.png")),"actual nonconserving recipe refusal")
	edit_multi(ed.detail_fields.outputs_g,"ingot=8\nslag=2")
	choose_index(ed.detail_section,2);select_row(ed.detail_list,0);edit(ed.detail_fields.consumer,"unknown_kit")
	ed.get_ok_button().pressed.emit();await process_frame
	expect(ed.status.text.contains("functional link") and ed.visible,"unknown link refused without auto rewrite")
	edit(ed.detail_fields.consumer,"smelter")
	expect(ed.detail_fields.capacity.text=="2" and ed.draft.archetypes[1].links[0].capacity==2,"explicit two consumer link slots authored, not invented by solver")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("profile_link_capacity_ru.png")),"actual explicit two-slot functional link")
	choose_index(ed.detail_section,1);select_row(ed.detail_list,1);await process_frame;await process_frame
	expect(ed.detail_fields.kind.selected==1 and ed.detail_fields.capacity.text=="1" and ed.detail_fields.recipe.text=="smelt","explicit recipe capacity role selected")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("profile_capacity_ru.png")),"actual recipe capacity")
	# Reordering the resource dependency order is never corrected silently.
	ed.tabs.current_tab=0;edit_multi(ed.resources,"ingot\nore\nslag")
	var invalid:Dictionary=screen._prepare_profile(ed.draft)
	expect(not invalid.ok,"resource dependency ordering enforced")
	edit_multi(ed.resources,"ore\ningot\nslag")
	var valid:Dictionary=screen._prepare_profile(ed.draft)
	expect(valid.ok and T.json_text(valid.value)==T.json_text(expected.value),"strict canonical valid profile exact independent fixture")
	ed.get_ok_button().pressed.emit();await process_frame
	expect(ed.status.text.contains("Confirm the new local") and not ed.file_dialog.visible,"save needs explicit local-data consent")
	ed.consent.button_pressed=true;ed.get_ok_button().pressed.emit();await process_frame
	expect(ed.file_dialog.visible and ed.file_action=="save","confirmed local new profile file picker")
	edit(ed.profile_label,"Temporary changed label")
	var stale_path:String=dest.path_join("stale-profile.json");pick_local(ed,stale_path);await process_frame
	expect(not FileAccess.file_exists(stale_path) and not ed.consent.button_pressed,"draft edits invalidate pending save")
	edit(ed.profile_label,str(expected.value.label));ed.consent.button_pressed=true;ed.get_ok_button().pressed.emit();await process_frame
	var path:String=dest.path_join("authored-profile.json");pick_local(ed,path);await process_frame
	var read:=F.read_json(path)
	expect(read.ok and T.json_text(read.value)==T.json_text(expected.value) and FileAccess.get_file_as_string(path)==T.json_text(read.value),"saved custom profile canonical byte replay")
	if not read.ok:quit(2);return
	var project:=G.compile(read.value,scenario.value);var baseline:=G.compile(expected.value,scenario.value)
	expect(project.ok and baseline.ok and T.json_text(R.normalized(project.value))==T.json_text(R.normalized(baseline.value)),"actual custom profile compiles explicit two-site scenario exact")
	expect(ed.status.text.contains("Сохранён профиль") and T.json_text(screen.source)==source and T.json_text(screen.result.atlas)==candidate_pin and not screen.author_ready(),"saved profile has no authority over current generated world")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("profile_saved_ru.png")),"actual save status")
	var original_file:String=FileAccess.get_file_as_string(path)
	ed.consent.button_pressed=true;ed.get_ok_button().pressed.emit();await process_frame;pick_local(ed,path);await process_frame
	expect(ed.status.text.contains("new local") and FileAccess.get_file_as_string(path)==original_file,"profile cannot overwrite existing file")
	var closed:bool=await close_modal(ed)
	expect(closed,"close profile draft after native rendered close")
	if not closed:quit(2);return
	# Independently import existing profile catalog, not its archetypes.
	menu.id_pressed.emit(11);await process_frame;ed.tabs.current_tab=1;await process_frame;ed.catalog_load.pressed.emit();await process_frame;pick_local(ed,path);await process_frame
	expect(ed.draft.catalog.kits.size()==4 and T.json_text(ed.draft.catalog)==T.json_text(expected.value.catalog) and ed.draft.archetypes.is_empty() and ed.draft.resources.is_empty(),"explicit imported profile catalog only, no economic inference")
	closed=await close_modal(ed);expect(closed,"cancel catalog-only draft")
	if not closed:quit(2);return
	# Explicitly set matching ID using existing world requirements editor.
	screen.requirements_button.pressed.emit();await process_frame;await process_frame
	var req=screen.requirements_editor;edit(req.profile_id,"local_workshop");req.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(not screen.dirty and screen.source.siting.profile_id=="local_workshop" and not screen.author_ready(),"new profile ID chosen explicitly via world requirements")
	menu.id_pressed.emit(10);await process_frame
	var se=screen.scenario_editor;se.canceled.connect(count_cancel);se.profile_button.pressed.emit();await process_frame;pick_local(se,path);await process_frame
	expect(se.profile.id=="local_workshop" and T.json_text(se.profile)==T.json_text(expected.value) and se.draft.sites.is_empty() and se.draft.routes.is_empty(),"authored profile directly opens in 0.29 scenario editor without quantities")
	se.tabs.current_tab=1;await process_frame;se.add_site_button.pressed.emit();await process_frame
	choose_index(se.role_picker,1);await process_frame
	expect(se.draft.sites[0].archetype=="pit_role" and se.draft.sites[0].stock.ore==null and se.draft.sites[0].provisioning_targets.store==null,"new profile derives only required custom stock/target keys, blank values")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("profile_scenario_ru.png")),"actual custom profile used by scenario editor")
	closed=await close_modal(se);expect(closed and not screen.author_ready(),"cancel compatible scenario with no candidate approval")
	if not closed:quit(2);return
	screen.back_button.pressed.emit();await process_frame
	expect(wb.main_panel.visible and T.json_text(wb.plan)==old_plan and int(root.content_scale_aspect)==old_aspect,"settlement workbench unchanged")
	print("WORLD_PROFILE_UI %d/%d; failures=%d"%[count-failures,count,failures])
	wb.queue_free();await process_frame
	quit(0 if failures==0 else 2)
