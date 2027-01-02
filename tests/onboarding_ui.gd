extends SceneTree
const MAIN=preload("res://ui/main.tscn")
const F=preload("res://core/forge.gd")
const T=preload("res://core/terrain.gd")
const M=preload("res://core/metric.gd")
const SMALL:="res://examples/profile.survival.islands.scenario.json"
const AUTHOR:="res://examples/adoption.islands.json"
const CUSTOM_SCENARIO:="res://examples/profile.workshop.scenario.json"
var count:=0
var failures:=0
func expect(ok:bool,why:String):
	count+=1
	if not ok:failures+=1;printerr("FAIL "+why)
func _initialize():call_deferred("_run")
func capture(path:String)->bool:
	var image:=root.get_texture().get_image()
	return image!=null and not image.is_empty() and image.get_width()==1280 and image.get_height()==720 and image.save_png(path)==OK
func edit(control:LineEdit,text:String):
	control.text=text;control.text_changed.emit(text)
func select_row(control:ItemList,index:int):
	control.select(index);control.item_selected.emit(index)
func choose(control:OptionButton,id:String)->bool:
	for i in control.item_count:
		if control.get_item_metadata(i)==id and not control.get_popup().is_item_disabled(i):control.select(i);control.item_selected.emit(i);return true
	return false
func pick_local(ed,path:String):
	ed.file_dialog.hide();ed.file_dialog.file_selected.emit(path)
func pick(screen,path:String):
	screen.dialog.hide();screen.dialog.file_selected.emit(path)
func finish_close(ed,ok:bool=false):
	if ok:ed.get_ok_button().pressed.emit()
	else:ed.get_cancel_button().pressed.emit()
	if ed.visible:await ed.visibility_changed
	if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
	else:await process_frame
func no_choices(wizard)->bool:
	for row in wizard.site_rows:
		if not str(row.candidate_site_id).is_empty() or row.cell_mm!=null or not str(row.source_ref).is_empty():return false
	for row in wizard.route_rows:
		if not str(row.candidate_route_id).is_empty() or not str(row.source_ref).is_empty() or not str(row.capacity_source_ref).is_empty() or not str(row.travel_cost_source_ref).is_empty():return false
	return wizard.draft.site_approvals.is_empty() and wizard.draft.route_approvals.is_empty()
func fill_scenario(ed,doc:Dictionary)->bool:
	edit(ed.period,str(doc.period));ed.tabs.current_tab=1
	for row in doc.sites:
		ed.add_site_button.pressed.emit();edit(ed.site_id,str(row.id));edit(ed.site_name,str(row.name))
		if not choose(ed.role_picker,str(row.archetype)):return false
		for key in ["seed","width","height","max_occupied_cells"]:edit(ed.geometry[key],str(int(row[key])))
		if not row.reserved.is_empty():return false
		ed.reserves.button_pressed=true
		for group in ["stock","demand","recipe_targets","provisioning_targets","base_quotas"]:
			for key in row[group]:
				if ed.draft.sites[ed.si][group][key]!=null:return false
				edit(ed.values_controls[group][key],str(int(row[group][key])))
	ed.tabs.current_tab=2
	for row in doc.routes:
		ed.add_route_button.pressed.emit();edit(ed.route_id,str(row.id))
		if not choose(ed.route_a,str(row.a)) or not choose(ed.route_b,str(row.b)):return false
		ed.route_state.select(1 if row.enabled else 2);ed.route_state.item_selected.emit(ed.route_state.selected)
		edit(ed.route_fields.capacity,str(int(row.capacity)));edit(ed.route_fields.length,str(int(row.length)))
	return true
func save_scenario(ed,path:String):
	ed.consent.button_pressed=true;ed.get_ok_button().pressed.emit();await process_frame;pick_local(ed,path);await process_frame
func handoff(ed):
	ed.continue_button.pressed.emit()
	if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
	else:await process_frame
	await process_frame;await process_frame
func footer_ok(ed)->bool:
	var local:Rect2=ed.get_visible_rect();var advance:Rect2=ed.continue_button.get_global_rect();var okay:Rect2=ed.get_ok_button().get_global_rect();var cancel:Rect2=ed.get_cancel_button().get_global_rect()
	print("ONBOARDING_FOOTER ",local," advance=",advance," save=",okay," cancel=",cancel)
	return local.encloses(advance) and local.encloses(okay) and local.encloses(cancel) and not advance.intersects(okay) and not advance.intersects(cancel) and not okay.intersects(cancel)
func guide_ok(screen)->bool:
	var dialog:AcceptDialog=screen.start_guide;var rect:=Rect2(Vector2(dialog.position),Vector2(dialog.size))
	return dialog.visible and root.get_visible_rect().encloses(rect) and dialog.get_visible_rect().encloses(dialog.get_ok_button().get_global_rect())
func _run():
	var dest:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	var visible:bool=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	if dest.is_empty():dest=ProjectSettings.globalize_path("user://onboarding_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(dest);root.size=Vector2i(1280,720)
	var original_aspect:int=int(root.content_scale_aspect)
	var wb=MAIN.instantiate();root.add_child(wb);await process_frame;await process_frame
	var original_plan:String=T.json_text(wb.plan)
	wb.world_button.pressed.emit();await process_frame
	var screen=wb.world_studio;var menu:PopupMenu=screen.author_menu.get_popup();screen.islands_button.pressed.emit();await process_frame
	var expected:=F.read_json(SMALL);var author:=F.read_json(AUTHOR);var custom:=F.read_json(CUSTOM_SCENARIO)
	expect(expected.ok and author.ok and custom.ok,"existing neutral and workshop examples")
	if not expected.ok or not author.ok or not custom.ok:quit(2);return
	var original_source:String=T.json_text(screen.source);var original_map:String=T.json_text(screen.result.atlas)
	menu.id_pressed.emit(12);await process_frame;await process_frame
	expect(guide_ok(screen) and screen.start_guide.dialog_text.contains("Экспорт мира") and screen.start_guide.dialog_text.contains("Экспорт проекта") and screen.export_button.text=="Экспорт мира","visible RU guide distinguishes candidate and accepted design exports")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("onboarding_guide_ru.png")),"actual Russian startup guide")
	await finish_close(screen.start_guide,true)
	# Scenario author using a bundled profile needs no internal PCK path.
	menu.id_pressed.emit(9);await process_frame
	var wizard=screen.declaration_editor
	wizard.builtin_profile_button.pressed.emit();await process_frame
	expect(wizard.draft.profile is Dictionary and wizard.draft.profile.id=="neutral_survival" and wizard.draft.scenario==null and wizard.site_rows.is_empty() and wizard.route_rows.is_empty(),"compatible bundled profile alone loads no scenario or mappings")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("onboarding_builtin_profile_ru.png")),"actual standalone bundled profile only, no scenario")
	# Prior old 0.29 actual saved file supplied in the same clean-install QA.
	var previous_path:String=dest.path_join("authored-scenario.json")
	var previous:=F.read_json(previous_path)
	expect(previous.ok and T.json_text(previous.value)==T.json_text(expected.value),"actual previously saved scenario available")
	if not previous.ok:quit(2);return
	wizard.scenario_button.pressed.emit();await process_frame;pick_local(wizard,previous_path);await process_frame
	expect(T.json_text(wizard.draft.scenario)==T.json_text(expected.value) and no_choices(wizard) and not screen.author_ready(),"separate local scenario with bundled profile, all mappings blank")
	await finish_close(wizard)
	expect(not wizard.visible and not screen.author_ready(),"cancel manual input path creates no approval")
	menu.id_pressed.emit(10);await process_frame
	var ed=screen.scenario_editor
	expect(ed.continue_button.disabled,"continue unavailable before any actual save")
	ed.bundled_button.pressed.emit();await process_frame
	expect(fill_scenario(ed,expected.value),"explicit authored neutral scenario")
	var stale_path:String=dest.path_join("stale-onboarding.json")
	await save_scenario(ed,stale_path)
	expect(not ed.continue_button.disabled and footer_ok(ed) and not screen.author_ready(),"verified local save enables distinct continuation button")
	edit(ed.period,"changed draft interval");await process_frame
	expect(ed.continue_button.disabled,"draft edit invalidates exact saved continuation")
	ed._custom_action("continue_declaration");await process_frame
	expect(ed.visible and not wizard.visible and ed.summary.text.contains("Save the current exact scenario"),"invoking stale continuation refuses and opens no wizard")
	edit(ed.period,str(expected.value.period));await process_frame
	var tampered:String=dest.path_join("tampered-onboarding.json");await save_scenario(ed,tampered)
	expect(not ed.continue_button.disabled,"fresh saved snapshot enables next step")
	var f:=FileAccess.open(tampered,FileAccess.WRITE);f.store_string("{\"changed\":true}");f.close()
	ed.continue_button.pressed.emit();await process_frame
	expect(ed.continue_button.disabled and not wizard.visible and ed.summary.text.contains("Saved local scenario changed"),"tampered saved file refuses handoff")
	var final_path:String=dest.path_join("onboarding-neutral.json");await save_scenario(ed,final_path)
	expect(not ed.continue_button.disabled and footer_ok(ed) and F.read_json(final_path).ok,"fresh valid saved file, real native footer controls nonoverlap")
	if not F.read_json(final_path).ok:quit(2);return
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("onboarding_continue_ru.png")),"actual explicit local save and continue")
	var handoff_doc:Dictionary={"profile":ed.profile.duplicate(true),"scenario":F.read_json(final_path).value,"profile_text":T.json_text(ed.profile),"scenario_text":FileAccess.get_file_as_string(final_path),"source_pin":original_source+"stale","path":final_path}
	expect(not screen._handoff_checked(handoff_doc).ok,"stale world/source pin refuses")
	await handoff(ed)
	expect(not ed.visible and wizard.visible and wizard.tabs.current_tab==1 and no_choices(wizard) and T.json_text(wizard.draft.scenario)==T.json_text(expected.value),"direct handoff opens exact scenario/blank wizard mappings, no profile picker roundtrip")
	var transfer_exact:bool=T.json_text(wizard.draft.profile)==T.json_text(author.value.profile) and wizard.source_pin==original_source and not screen.author_ready() and T.json_text(screen.result.atlas)==original_map
	expect(transfer_exact,"exact selected profile and original source retained, no adopted sites")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("onboarding_handoff_ru.png")),"actual new blank mapping from saved scenario")
	edit(wizard.author_id,str(author.value.id));var mapped:=true
	for i in author.value.site_approvals.size():
		var row:Dictionary=author.value.site_approvals[i];select_row(wizard.site_list,i)
		if not choose(wizard.site_candidate,str(row.candidate_site_id)):mapped=false
		edit(wizard.site_cell,str(int(row.cell_mm)));edit(wizard.site_ref,str(row.source_ref))
	expect(mapped,"author chooses every site explicitly after handoff")
	wizard.tabs.current_tab=2;select_row(wizard.route_list,0);await process_frame
	var route:Dictionary=author.value.route_approvals[0];expect(choose(wizard.route_candidate,str(route.candidate_route_id)),"explicit route mapping after handoff")
	for key in ["source_ref","capacity_source_ref","travel_cost_source_ref"]:edit(wizard.route_refs[key],str(route[key]))
	wizard.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(screen.author_ready() and T.json_text(screen.author_doc)==T.json_text(author.value) and T.json_text(screen.result.atlas)==original_map,"existing exact author result only after explicit mapping and validation")
	menu.id_pressed.emit(4);await process_frame;screen.privacy.get_ok_button().pressed.emit();await process_frame
	pick(screen,dest.path_join("onboarding-design"));await process_frame
	expect(FileAccess.file_exists(dest.path_join("onboarding-design/manifest.json")),"validated design export after explicit adoption")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("onboarding_result_ru.png")),"actual accepted design result")
	# A custom profile was genuinely saved by 0.30 GUI regression earlier.
	screen.language_button.pressed.emit();await process_frame
	menu.id_pressed.emit(12);await process_frame;await process_frame
	expect(guide_ok(screen) and screen.start_guide.dialog_text.contains("World export") and screen.start_guide.dialog_text.contains("Export design folder"),"visible EN guide with distinct exports")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("onboarding_guide_en.png")),"actual English startup guide")
	await finish_close(screen.start_guide,true)
	screen.requirements_button.pressed.emit();await process_frame
	var req=screen.requirements_editor;edit(req.profile_id,"local_workshop");req.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(not screen.dirty and screen.source.siting.profile_id=="local_workshop" and not screen.author_ready(),"custom world profile ID must be selected explicitly, old author invalidated by changed source")
	var custom_profile_path:String=dest.path_join("authored-profile.json")
	var prior_profile:=F.read_json(custom_profile_path)
	expect(prior_profile.ok and prior_profile.value.id=="local_workshop","actual 0.30 author profile file available")
	if not prior_profile.ok:quit(2);return
	menu.id_pressed.emit(10);await process_frame;ed.profile_button.pressed.emit();await process_frame;pick_local(ed,custom_profile_path);await process_frame
	expect(T.json_text(ed.profile)==T.json_text(prior_profile.value) and fill_scenario(ed,custom.value),"custom profile explicit local input and actual custom scenario authored")
	var custom_path:String=dest.path_join("onboarding-custom.json");await save_scenario(ed,custom_path)
	expect(not ed.continue_button.disabled and F.read_json(custom_path).ok,"custom saved scenario enables same direct continuation")
	await handoff(ed)
	expect(wizard.visible and not ed.visible and T.json_text(wizard.draft.profile)==T.json_text(prior_profile.value) and T.json_text(wizard.draft.scenario)==T.json_text(custom.value) and no_choices(wizard),"direct custom profile/scenario handoff exact with zero mappings")
	expect(wizard.site_candidate.item_count==1 and wizard.site_candidate.selected==0 and not screen.author_ready(),"current candidate roles incompatible with custom archetype, no hidden change")
	wizard.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(wizard.visible and wizard.summary.text.contains("unassigned scenario site") and not screen.author_ready(),"custom scenario cannot be adopted without compatible explicit site choices")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("onboarding_custom_hold_en.png")),"actual English custom handoff honest unassigned site")
	await finish_close(wizard)
	expect(not wizard.visible and not screen.author_ready(),"cancel custom handoff no authority")
	screen.back_button.pressed.emit();await process_frame
	expect(wb.main_panel.visible and T.json_text(wb.plan)==original_plan and int(root.content_scale_aspect)==original_aspect,"old workbench unchanged")
	print("WORLD_ONBOARDING_UI %d/%d; failures=%d"%[count-failures,count,failures])
	wb.queue_free();await process_frame
	quit(0 if failures==0 else 2)
