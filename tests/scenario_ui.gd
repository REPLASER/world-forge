extends SceneTree
const MAIN=preload("res://ui/main.tscn")
const F=preload("res://core/forge.gd")
const G=preload("res://core/profile.gd")
const T=preload("res://core/terrain.gd")
const R=preload("res://core/region.gd")
const D=preload("res://core/adoption.gd")
const PROFILE:="res://examples/profile.survival.json"
const SMALL:="res://examples/profile.survival.islands.scenario.json"
const AUTHOR:="res://examples/adoption.islands.json"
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
func select_row(control:ItemList,index:int):
	control.select(index);control.item_selected.emit(index)
func choose(control:OptionButton,id:String)->bool:
	for i in control.item_count:
		if control.get_item_metadata(i)==id and not control.get_popup().is_item_disabled(i):
			control.select(i);control.item_selected.emit(i);return true
	return false
func pick_local(ed,path:String):
	ed.file_dialog.hide();ed.file_dialog.file_selected.emit(path)
func pick(screen,path:String):
	screen.dialog.hide();screen.dialog.file_selected.emit(path)
func count_cancel():cancel_events+=1
func close_modal(ed)->bool:
	var old:int=cancel_events
	ed.get_cancel_button().pressed.emit()
	if ed.visible:await ed.visibility_changed
	if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
	else:await process_frame
	return not ed.visible and ed.draft.is_empty() and not ed.file_dialog.visible and cancel_events==old+1
func layout_ok(ed,actions:Array,tag:String)->bool:
	var local:Rect2=ed.get_visible_rect();var target:=Rect2(Vector2(ed.position),Vector2(ed.size));var area:Rect2=ed.tabs.get_tab_control(ed.tabs.current_tab).get_global_rect()
	var consent:Rect2=ed.consent.get_global_rect();var status:Rect2=ed.summary.get_global_rect();var footer:Rect2=ed.get_ok_button().get_global_rect();var cancel:Rect2=ed.get_cancel_button().get_global_rect()
	print("SCENARIO_LAYOUT ",tag," parent=",root.get_visible_rect()," window=",target," scroll=",area," privacy=",consent," status=",status," footer=",footer)
	var good:bool=root.get_visible_rect().encloses(target) and local.encloses(ed.body_panel.get_global_rect()) and local.encloses(consent) and local.encloses(status) and local.encloses(footer) and local.encloses(cancel) and area.end.y<=consent.position.y and consent.end.y<=status.position.y and status.end.y<=footer.position.y
	for item in actions:
		var rect:Rect2=item.get_global_rect()
		if not item.is_visible_in_tree() or not area.encloses(rect):good=false
	return good
func add_site(ed,expected:Dictionary)->bool:
	ed.add_site_button.pressed.emit();edit(ed.site_id,str(expected.id));edit(ed.site_name,str(expected.name))
	var role_ok:bool=choose(ed.role_picker,str(expected.archetype))
	if not role_ok:return false
	for key in ["seed","width","height","max_occupied_cells"]:edit(ed.geometry[key],str(int(expected[key])))
	ed.reserves.button_pressed=true
	var row:Dictionary=ed.draft.sites[ed.si]
	for group in ["stock","demand","recipe_targets","provisioning_targets","base_quotas"]:
		if not expected[group].is_empty():
			for key in expected[group]:
				if row[group][key]!=null:return false
				edit(ed.values_controls[group][key],str(int(expected[group][key])))
	return true
func add_route(ed,expected:Dictionary)->bool:
	ed.add_route_button.pressed.emit();edit(ed.route_id,str(expected.id))
	var a:bool=choose(ed.route_a,str(expected.a));var b:bool=choose(ed.route_b,str(expected.b))
	ed.route_state.select(1 if expected.enabled else 2);ed.route_state.item_selected.emit(ed.route_state.selected)
	edit(ed.route_fields.capacity,str(int(expected.capacity)));edit(ed.route_fields.length,str(int(expected.length)))
	return a and b
func _run():
	var dest:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	var visible:bool=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	if dest.is_empty():dest=ProjectSettings.globalize_path("user://scenario_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(dest);root.size=Vector2i(1280,720)
	var original_aspect:int=int(root.content_scale_aspect)
	var wb=MAIN.instantiate();root.add_child(wb);await process_frame;await process_frame
	var old_plan:String=T.json_text(wb.plan)
	wb.world_button.pressed.emit();await process_frame
	var screen=wb.world_studio;screen.islands_button.pressed.emit();await process_frame
	var menu:PopupMenu=screen.author_menu.get_popup()
	var source_pin:String=T.json_text(screen.source);var candidate_pin:String=T.json_text(screen.result.atlas);var terrain_pin:String=T.json_text(screen.result.terrain)
	var reference:=F.read_json(SMALL);var p:=F.read_json(PROFILE);var approved:=F.read_json(AUTHOR)
	expect(reference.ok and p.ok and approved.ok,"neutral scenario/profile/author examples available")
	if not reference.ok or not p.ok or not approved.ok:quit(2);return
	expect(not menu.is_item_disabled(10) and not screen.author_ready(),"scenario creator enabled without design approval")
	menu.id_pressed.emit(10);await process_frame;await process_frame
	var ed=screen.scenario_editor;ed.canceled.connect(count_cancel)
	expect(ed.visible and ed.profile.is_empty() and ed.draft.period.is_empty() and ed.draft.sites.is_empty() and ed.draft.routes.is_empty(),"new wizard blank, no invented period/site/route/stock")
	expect(layout_ok(ed,[ed.profile_button,ed.bundled_button,ed.period],"RU first inputs"),"first modal input fields, consent, summary and native footer fully visible")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("scenario_empty_ru.png")),"actual blank scenario editor")
	ed.profile_button.pressed.emit();await process_frame;pick_local(ed,"res://examples/profile.fantasy.json");await process_frame
	expect(ed.profile.is_empty() and ed.summary.text.contains("Profile ID differs"),"incompatible profile refused")
	ed.profile_button.pressed.emit();await process_frame;pick_local(ed,PROFILE);await process_frame
	expect(T.json_text(ed.profile)==T.json_text(p.value) and ed.draft.sites.is_empty() and ed.draft.routes.is_empty(),"compatible profile supplies no quantities")
	edit(ed.period,str(reference.value.period));ed.tabs.current_tab=1;await process_frame
	ed.add_site_button.pressed.emit();await process_frame
	expect(ed.draft.sites[0].seed==null and ed.draft.sites[0].width==null and ed.draft.sites[0].reserved==null and ed.draft.sites[0].archetype.is_empty(),"blank geometry/role/reserve, no defaults")
	ed.remove_site_button.pressed.emit();await process_frame
	var filled:=true
	for row in reference.value.sites:
		if not add_site(ed,row):filled=false
	expect(filled and ed.draft.sites.size()==3,"each role-derived key was blank and manually filled")
	# Explicit null vs zero must be distinct in the existing compiler.
	select_row(ed.site_list,1);await process_frame;await process_frame
	expect(layout_ok(ed,[ed.site_list,ed.add_site_button,ed.remove_site_button,ed.site_id,ed.role_picker],"RU sites"),"actual top site fields and scroll boundary visible")
	edit(ed.values_controls.stock.filter_media,"")
	var invalid:Dictionary=screen._prepare_scenario(ed.profile,ed.draft,source_pin)
	expect(not invalid.ok and ed.draft.sites[1].stock.filter_media==null,"missing stock is refused, never silently zero")
	edit(ed.values_controls.stock.filter_media,"0")
	var zero:Dictionary=screen._prepare_scenario(ed.profile,ed.draft,source_pin)
	expect(zero.ok and zero.value.sites[1].stock.filter_media==0,"explicit integer zero is valid and retained")
	edit(ed.values_controls.stock.filter_media,"10");await process_frame
	var scroll:ScrollContainer=ed.tabs.get_tab_control(1)
	scroll.scroll_vertical=int(scroll.get_v_scroll_bar().max_value);await process_frame;await process_frame
	expect(scroll.get_v_scroll_bar().max_value>scroll.size.y and scroll.scroll_vertical>0,"site quantities independently scroll, no footer growth")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("scenario_quantities_ru.png")),"actual scrolled role quantities")
	ed.tabs.current_tab=2;await process_frame
	expect(add_route(ed,reference.value.routes[0]),"explicit route state, endpoints, capacity and cost")
	expect(layout_ok(ed,[ed.route_list,ed.add_route_button,ed.remove_route_button,ed.route_a,ed.route_fields.capacity],"RU route"),"route form, disclosure and footer visible")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("scenario_route_ru.png")),"actual complete route input")
	# Demonstrate no cascade: deleting camp leaves a second explicit route.
	expect(add_route(ed,{"id":"temporary_delivery","a":"station","b":"camp","enabled":false,"capacity":0,"length":1}),"explicit disabled route with zero capacity")
	ed.tabs.current_tab=1;select_row(ed.site_list,2);ed.remove_site_button.pressed.emit();await process_frame
	expect(ed.draft.sites.size()==2 and ed.draft.routes.size()==2 and ed.draft.routes[1].b=="camp","site removal retains dangling route unchanged")
	ed.tabs.current_tab=2;select_row(ed.route_list,1);await process_frame
	ed.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(ed.visible and ed.summary.text.contains("Invalid region route") and ed.draft.routes.size()==2 and not screen.author_ready(),"existing compiler refuses dangling route, no silent removal")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("scenario_dangling_ru.png")),"actual dangling route refusal")
	ed.tabs.current_tab=1;await process_frame;expect(add_site(ed,reference.value.sites[2]),"explicitly recreate removed camp")
	ed.tabs.current_tab=2;select_row(ed.route_list,1);ed.remove_route_button.pressed.emit();await process_frame
	expect(T.json_text(R.normalized(ed.draft))==T.json_text(R.normalized(reference.value)),"explicit corrected scenario same semantic neutral input")
	ed.get_ok_button().pressed.emit();await process_frame
	expect(ed.summary.text.contains("Confirm the local") and not ed.file_dialog.visible,"valid scenario still requires local privacy consent")
	ed.consent.button_pressed=true;ed.get_ok_button().pressed.emit();await process_frame
	expect(ed.file_dialog.visible and ed.file_action=="save" and not ed.pending_text.is_empty(),"valid consent opens new JSON picker")
	# In-flight write protection: edits invalidate pinned content and consent.
	edit(ed.period,"temporarily changed interval")
	var stale_file:String=dest.path_join("stale-scenario.json");pick_local(ed,stale_file);await process_frame
	expect(not FileAccess.file_exists(stale_file) and not ed.consent.button_pressed,"changed draft cannot complete stale save")
	edit(ed.period,str(reference.value.period));ed.consent.button_pressed=true;ed.get_ok_button().pressed.emit();await process_frame
	var output:String=dest.path_join("authored-scenario.json");pick_local(ed,output);await process_frame
	var loaded:=F.read_json(output)
	expect(loaded.ok and T.json_text(loaded.value)==T.json_text(reference.value) and FileAccess.get_file_as_string(output)==T.json_text(loaded.value),"actual saved scenario exact canonical original neutral example")
	var compiled:=G.compile(p.value,loaded.value);var direct:=G.compile(p.value,reference.value)
	expect(compiled.ok and direct.ok and T.json_text(R.normalized(compiled.value))==T.json_text(R.normalized(direct.value)),"compiled explicit scenario matches original exact project economics/config")
	expect(ed.summary.text.contains("Сохранён") and not ed.consent.button_pressed and not screen.author_ready() and T.json_text(screen.result.atlas)==candidate_pin,"saved scenario doesn't approve any design")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("scenario_saved_ru.png")),"actual local save status")
	var saved_text:String=FileAccess.get_file_as_string(output);ed.consent.button_pressed=true;ed.get_ok_button().pressed.emit();await process_frame;pick_local(ed,output);await process_frame
	expect(ed.summary.text.contains("new local") and FileAccess.get_file_as_string(output)==saved_text,"existing file never overwritten")
	var close_ok:bool=await close_modal(ed)
	expect(close_ok,"native close after save discards local draft only")
	if not close_ok:quit(2);return
	# Integrate with the existing wizard by opening the actual saved scenario;
	# explicit selections, no automatic authority.
	menu.id_pressed.emit(9);await process_frame
	var wizard=screen.declaration_editor
	wizard.profile_button.pressed.emit();await process_frame;pick_local(wizard,PROFILE);await process_frame
	wizard.scenario_button.pressed.emit();await process_frame;pick_local(wizard,output);await process_frame
	expect(wizard.draft.scenario is Dictionary and T.json_text(wizard.draft.scenario)==saved_text and wizard.site_rows.size()==3 and wizard.route_rows.size()==1 and wizard.site_candidate.selected==0,"new scenario is directly loadable without automatic bindings")
	edit(wizard.author_id,str(approved.value.id));wizard.tabs.current_tab=1;await process_frame
	var mapped:=true
	for i in approved.value.site_approvals.size():
		var row:Dictionary=approved.value.site_approvals[i];select_row(wizard.site_list,i)
		if not choose(wizard.site_candidate,str(row.candidate_site_id)):mapped=false
		edit(wizard.site_cell,str(int(row.cell_mm)));edit(wizard.site_ref,str(row.source_ref))
	expect(mapped,"explicit wizard site choices from new scenario")
	wizard.tabs.current_tab=2;select_row(wizard.route_list,0);await process_frame
	var route:Dictionary=approved.value.route_approvals[0]
	expect(choose(wizard.route_candidate,str(route.candidate_route_id)),"explicit wizard route after authored scenario")
	for key in ["source_ref","capacity_source_ref","travel_cost_source_ref"]:edit(wizard.route_refs[key],str(route[key]))
	wizard.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(screen.author_ready() and T.json_text(screen.author_doc)==T.json_text(approved.value) and screen.author_result.value.atlas_status=="HOLD" and not screen.author_result.value.physical_or_service_authority,"newly authored scenario produces prior exact accepted design")
	var folder:String=dest.path_join("scenario-design");menu.id_pressed.emit(4);await process_frame;screen.privacy.get_ok_button().pressed.emit();await process_frame;pick(screen,folder);await process_frame
	expect(D.validate_folder(screen.source,screen.author_doc,folder).ok,"accepted new scenario strict design export")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("scenario_result_ru.png")),"actual resulting authored design")
	var accepted:String=T.json_text(screen.author_doc);var accepted_sha:String=screen._author_pin()
	screen.language_button.pressed.emit();await process_frame;menu.id_pressed.emit(10);await process_frame
	ed.bundled_button.pressed.emit();await process_frame;ed.tabs.current_tab=1;ed.add_site_button.pressed.emit();await process_frame
	expect(ed.profile.id=="neutral_survival" and ed.draft.sites.size()==1 and ed.draft.sites[0].stock.is_empty(),"explicit bundled profile convenience still blank quantities")
	close_ok=await close_modal(ed)
	expect(close_ok and screen.author_ready() and screen._author_pin()==accepted_sha and T.json_text(screen.author_doc)==accepted,"cancel new blank scenario retains accepted design")
	if not close_ok:quit(2);return
	expect(T.json_text(screen.result.terrain)==terrain_pin and T.json_text(screen.result.atlas)==candidate_pin and T.json_text(screen.source)==source_pin,"original geometry and candidate source unchanged")
	var stale:Dictionary=screen._prepare_scenario(p.value,reference.value,source_pin+"stale")
	expect(not stale.ok,"stale world pin rejected for scenario save")
	screen.fields["seed"].value=int(screen.source.terrain.seed)+1;await process_frame
	expect(screen.dirty and menu.is_item_disabled(10),"dirty candidate world refuses opening new scenario editor")
	screen.back_button.pressed.emit();await process_frame
	expect(wb.main_panel.visible and T.json_text(wb.plan)==old_plan and int(root.content_scale_aspect)==original_aspect,"old workbench and aspect unchanged")
	print("WORLD_SCENARIO_UI %d/%d; failures=%d"%[count-failures,count,failures])
	wb.queue_free();await process_frame
	quit(0 if failures==0 else 2)
