extends SceneTree
const MAIN=preload("res://ui/main.tscn")
const T=preload("res://core/terrain.gd")
const F=preload("res://core/forge.gd")
const D=preload("res://core/adoption.gd")
const M=preload("res://core/metric.gd")
const PROFILE:="res://examples/profile.survival.json"
const WRONG:="res://examples/profile.fantasy.json"
const SMALL:="res://examples/profile.survival.islands.scenario.json"
const FULL:="res://examples/profile.survival.scenario.json"
const EXPECTED:="res://examples/adoption.islands.json"
var count:=0
var failures:=0
var canceled_events:=0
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
func choice(control:OptionButton,id:String)->int:
	for i in control.item_count:
		if control.get_item_metadata(i)==id:return i
	return -1
func choose(control:OptionButton,id:String)->bool:
	var index:=choice(control,id)
	if index<0 or control.get_popup().is_item_disabled(index):return false
	control.select(index);control.item_selected.emit(index);return true
func count_canceled():canceled_events+=1
func cancel_wizard(ed)->bool:
	var previous:int=canceled_events
	ed.get_cancel_button().pressed.emit()
	# ConfirmationDialog emits canceled before the native hide. Await the
	# actual visibility event when it has not yet hidden, rather than
	# racing process_frame and starting a new draft in the closing window.
	if ed.visible:await ed.visibility_changed
	# Window visibility is emitted before the RenderingServer has finished
	# deactivating that viewport. Resume a real UI operation only after the
	# next rendered frame completes, not reentrantly from the hide signal.
	if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
	else:await process_frame
	print("DECLARATION_CANCEL_RENDER_CYCLE visible=",ed.visible," draft_empty=",ed.draft.is_empty()," canceled_delta=",canceled_events-previous," nested_visible=",ed.file_dialog.visible," rendered=",DisplayServer.get_name()!="headless")
	return not ed.visible and ed.draft.is_empty() and ed.site_rows.is_empty() and ed.route_rows.is_empty() and not ed.file_dialog.visible and canceled_events==previous+1
func pick_local(ed,path:String):
	ed.file_dialog.hide();ed.file_dialog.file_selected.emit(path)
func pick(screen,path:String):
	screen.dialog.hide();screen.dialog.file_selected.emit(path)
func layout_ok(ed,actions:Array,tag:String)->bool:
	var local:Rect2=ed.get_visible_rect();var parent_rect:Rect2=root.get_visible_rect()
	var window_rect:=Rect2(Vector2(ed.position),Vector2(ed.size))
	var footer:Rect2=ed.get_ok_button().get_global_rect();var cancel:Rect2=ed.get_cancel_button().get_global_rect();var status:Rect2=ed.summary.get_global_rect()
	var area:Rect2=ed.tabs.get_tab_control(ed.tabs.current_tab).get_global_rect()
	print("DECLARATION_LAYOUT ",tag," parent=",parent_rect," window=",window_rect," local=",local," status=",status," footer=",footer," scroll=",area)
	var good:bool=area.end.y<=status.position.y and status.end.y<=footer.position.y and not ed.wrap_controls and parent_rect.encloses(window_rect) and local.encloses(ed.body_panel.get_global_rect()) and local.encloses(footer) and local.encloses(cancel) and local.encloses(status) and ed.get_ok_button().is_visible_in_tree() and ed.get_cancel_button().is_visible_in_tree() and ed.summary.is_visible_in_tree()
	for c in actions:
		var rect:Rect2=c.get_global_rect()
		print("DECLARATION_CONTROL ",tag," rect=",rect)
		if not c.is_visible_in_tree() or not area.encloses(rect) or not local.encloses(rect):good=false
	return good
func no_assignments(ed)->bool:
	for row in ed.site_rows:
		if not row.candidate_site_id.is_empty() or row.cell_mm!=null or not row.source_ref.is_empty():return false
	for row in ed.route_rows:
		if not row.candidate_route_id.is_empty() or not row.source_ref.is_empty() or not row.capacity_source_ref.is_empty() or not row.travel_cost_source_ref.is_empty():return false
	return true
func set_site(ed,i:int,row:Dictionary)->bool:
	select_row(ed.site_list,i)
	var selected:bool=choose(ed.site_candidate,str(row.candidate_site_id))
	edit(ed.site_cell,str(int(row.cell_mm)));edit(ed.site_ref,str(row.source_ref))
	return selected
func set_route(ed,i:int,row:Dictionary)->bool:
	select_row(ed.route_list,i)
	var selected:bool=choose(ed.route_candidate,str(row.candidate_route_id))
	for key in ["source_ref","capacity_source_ref","travel_cost_source_ref"]:edit(ed.route_refs[key],str(row[key]))
	return selected
func load_inputs(ed,scenario:String):
	ed.profile_button.pressed.emit()
	pick_local(ed,PROFILE)
	ed.scenario_button.pressed.emit()
	pick_local(ed,scenario)
func _run():
	var dest:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	var visible:bool=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	if dest.is_empty():dest=ProjectSettings.globalize_path("user://declaration_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(dest);root.size=Vector2i(1280,720)
	var old_aspect:int=int(root.content_scale_aspect)
	var wb=MAIN.instantiate();root.add_child(wb);await process_frame;await process_frame
	var original_plan:String=T.json_text(wb.plan)
	wb.world_button.pressed.emit();await process_frame
	var screen=wb.world_studio;var menu:PopupMenu=screen.author_menu.get_popup()
	screen.islands_button.pressed.emit();await process_frame
	var original_source:String=T.json_text(screen.source);var candidate_pin:String=T.json_text(screen.result.atlas);var terrain_pin:String=T.json_text(screen.result.terrain);var road_pin:String=T.json_text(screen.result.corridors)
	var expected:=F.read_json(EXPECTED);expect(expected.ok,"neutral original declaration available")
	if not expected.ok:quit(2);return
	expect(not screen.author_ready() and not menu.is_item_disabled(9),"wizard enables clean generated world without prior approval")
	menu.id_pressed.emit(9);await process_frame;await process_frame
	var ed=screen.declaration_editor
	ed.canceled.connect(count_canceled)
	expect(ed.visible and ed.tabs.get_tab_count()==3 and ed.draft.profile==null and ed.draft.scenario==null and ed.site_rows.is_empty() and ed.route_rows.is_empty(),"first open empty by design; no hidden approval")
	expect(layout_ok(ed,[ed.profile_button,ed.scenario_button,ed.reset_button,ed.demo_button,ed.author_id],"RU inputs"),"first native input modal and footer visible")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("declaration_empty_ru.png")),"actual initial empty wizard")
	ed.get_ok_button().pressed.emit();await process_frame
	expect(ed.visible and ed.summary.text.contains("Load an explicit") and not screen.author_ready(),"empty apply refuses and source remains unapproved")
	ed.profile_button.pressed.emit();await process_frame
	expect(ed.file_dialog.visible and ed.file_kind=="profile","explicit local profile file picker")
	pick_local(ed,WRONG);await process_frame
	expect(ed.draft.profile==null and ed.summary.text.contains("Profile ID differs") and ed.scenario_button.disabled,"wrong profile refused; no site or route choice")
	ed.profile_button.pressed.emit();await process_frame;pick_local(ed,PROFILE);await process_frame
	expect(ed.draft.profile.id=="neutral_survival" and not ed.scenario_button.disabled and ed.profile_button.disabled,"matching declared profile accepted as input only")
	ed.scenario_button.pressed.emit();await process_frame;pick_local(ed,SMALL);await process_frame
	expect(ed.site_rows.size()==3 and ed.route_rows.size()==1 and no_assignments(ed) and not screen.author_ready(),"input loading preserves all scenario rows without choices")
	edit(ed.author_id,str(expected.value.id))
	ed.tabs.current_tab=1;await process_frame;await process_frame
	expect(layout_ok(ed,[ed.site_list,ed.site_candidate,ed.site_cell,ed.site_ref],"RU sites"),"actual site picker fields and footer visible")
	var held:=choice(ed.site_candidate,"spring_role_01");var eligible:=choice(ed.site_candidate,"spring_role_02")
	expect(held>=0 and eligible>=0 and ed.site_candidate.get_popup().is_item_disabled(held) and not ed.site_candidate.get_popup().is_item_disabled(eligible) and ed.site_candidate.selected==0,"held authored site displayed disabled; no auto-selection")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("declaration_choice_ru.png")),"actual no-autoselection site view")
	var choices_ok:=true
	for i in expected.value.site_approvals.size():
		if not set_site(ed,i,expected.value.site_approvals[i]):choices_ok=false
	expect(choices_ok and ed.site_rows[0].candidate_site_id=="spring_role_02" and not screen.author_ready(),"explicit site bindings selected only by user")
	ed.tabs.current_tab=2;await process_frame;await process_frame
	expect(ed.route_rows[0].candidate_route_id.is_empty() and ed.route_candidate.selected==0 and ed.route_note.text.contains("1"),"single eligible road is not auto-bound")
	expect(layout_ok(ed,[ed.route_list,ed.route_candidate,ed.route_refs.capacity_source_ref],"RU route"),"route metadata and footer visible")
	expect(set_route(ed,0,expected.value.route_approvals[0]),"explicit matching geometric path selected")
	ed.tabs.current_tab=1;select_row(ed.site_list,0);edit(ed.site_cell,"0")
	ed.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(ed.visible and ed.summary.text.contains("Invalid") and not screen.author_ready() and T.json_text(screen.result.atlas)==candidate_pin,"invalid cell size refused through existing adoption; no accepted design")
	expect(layout_ok(ed,[ed.site_list,ed.site_cell,ed.site_ref],"RU refusal"),"first-open RU refusal strip visible and not covered by scroll content")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("declaration_refusal_ru.png")),"actual validation refusal")
	edit(ed.site_cell,"2000")
	ed.tabs.current_tab=2;await process_frame
	expect(ed.route_rows[0].candidate_route_id=="spring_station" and ed.route_refs.capacity_source_ref.text==str(expected.value.route_approvals[0].capacity_source_ref),"route choices remained explicit, no hidden reset")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("declaration_route_ru.png")),"actual explicit route provenance")
	ed.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(not ed.visible and screen.author_ready() and screen.author_result.value.approved_sites==3 and screen.author_result.value.enabled_routes==1 and screen.author_result.value.atlas_status=="HOLD","valid declaration exactly selected; honest remaining economic HOLD")
	expect(T.json_text(screen.author_doc)==T.json_text(expected.value) and not screen.author_result.value.physical_or_service_authority and T.json_text(screen.result.atlas)==candidate_pin and T.json_text(screen.result.terrain)==terrain_pin and T.json_text(screen.result.corridors)==road_pin,"new explicit declaration exact neutral baseline; original world unchanged")
	var accepted:String=T.json_text(screen.author_doc);var author_sha:String=str(screen.author_result.value.author_document_sha256)
	expect(M.digest(accepted.to_utf8_buffer())==author_sha,"canonical exact declaration hash")
	var authored_paths:Array=screen.author_path_rows();expect(authored_paths.size()==1 and authored_paths[0].candidate_route_id=="spring_station","only user-selected route becomes design overlay")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("declaration_result_ru.png")),"actual accepted author design overlay")
	var doc_path:String=dest.path_join("wizard-author.json")
	menu.id_pressed.emit(8);await process_frame;screen.privacy.get_ok_button().pressed.emit();await process_frame;pick(screen,doc_path);await process_frame
	var parsed:=F.read_json(doc_path)
	expect(parsed.ok and T.json_text(parsed.value)==accepted and M.digest(FileAccess.get_file_as_bytes(doc_path))==author_sha,"saved wizard declaration exact canonical replay and SHA")
	var folder:String=dest.path_join("wizard-design")
	menu.id_pressed.emit(4);await process_frame;screen.privacy.get_ok_button().pressed.emit();await process_frame;pick(screen,folder);await process_frame
	expect(D.validate_folder(screen.source,screen.author_doc,folder).ok,"existing strict local export and replay")
	menu.id_pressed.emit(1);await process_frame;pick(screen,doc_path);await process_frame
	expect(screen.author_ready() and T.json_text(screen.author_doc)==accepted and screen.author_result.value.author_document_sha256==author_sha,"existing load workflow reloads wizard declaration exact")
	# A full scenario includes an additional held connection. It may not
	# be silently deleted, promoted or replaced by a fictional path.
	screen.language_button.pressed.emit();await process_frame
	menu.id_pressed.emit(9);await process_frame
	expect(ed.visible and ed.prior_note.text.contains("previously accepted") and ed.draft.profile==null,"new draft does not replace prior accepted design")
	load_inputs(ed,FULL);await process_frame
	expect(ed.site_rows.size()==3 and ed.route_rows.size()==2 and no_assignments(ed),"full scenario preserves both explicit routes, including missing one")
	ed.tabs.current_tab=1;await process_frame
	choices_ok=true
	for i in expected.value.site_approvals.size():
		if not set_site(ed,i,expected.value.site_approvals[i]):choices_ok=false
	expect(choices_ok,"explicit full scenario site picks")
	ed.tabs.current_tab=2;await process_frame
	expect(set_route(ed,0,expected.value.route_approvals[0]),"first full scenario valid geometric path")
	select_row(ed.route_list,1);await process_frame;await process_frame
	var missing:=choice(ed.route_candidate,"station_camp")
	expect(missing>=0 and ed.route_candidate.get_popup().is_item_disabled(missing) and ed.route_candidate.selected==0 and ed.route_note.text.contains("eligible paths 0"),"actual held path visible and cannot be adopted")
	expect(layout_ok(ed,[ed.route_list,ed.route_candidate,ed.route_refs.capacity_source_ref],"EN held route"),"actual held route and footer visible")
	ed.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(ed.visible and ed.summary.text.contains("unassigned scenario route delivery") and ed.route_rows.size()==2 and T.json_text(screen.author_doc)==accepted and T.json_text(screen.result.atlas)==candidate_pin,"missing route refuses whole draft; no silent removal or old-author mutation")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("declaration_held_route_en.png")),"actual explicit full-scenario HOLD/refusal")
	var canceled_ok:bool=await cancel_wizard(ed)
	var unchanged:bool=screen.author_ready() and T.json_text(screen.author_doc)==accepted and screen.author_result.value.author_document_sha256==author_sha
	expect(canceled_ok and unchanged,"cancel keeps previously accepted exact author and one native signal, draft empty")
	if not canceled_ok or not unchanged:quit(2);return
	# Reset is explicit and local only. A stale authorization cannot replace
	# a newer accepted declaration/source even if its document was valid.
	menu.id_pressed.emit(9);await process_frame
	var reopened:bool=ed.visible and not ed.draft.is_empty() and ed.draft.profile==null and ed.draft.scenario==null and not ed.demo_button.disabled
	expect(reopened,"reopen after native close creates a fresh draft")
	if not reopened:quit(2);return
	ed.demo_button.pressed.emit();await process_frame
	var demo_ok:bool=ed.draft.get("profile") is Dictionary and ed.draft.profile.id=="neutral_survival" and ed.site_rows.size()==3 and ed.route_rows.size()==1 and no_assignments(ed)
	expect(demo_ok,"explicit bundled neutral inputs work without automatic bindings")
	if not demo_ok:quit(2);return
	ed.reset_button.pressed.emit();await process_frame
	expect(ed.draft.profile==null and ed.draft.scenario==null and ed.site_rows.is_empty() and ed.route_rows.is_empty() and T.json_text(screen.author_doc)==accepted,"explicit reset clears draft only")
	canceled_ok=await cancel_wizard(ed)
	expect(canceled_ok and screen.author_ready() and T.json_text(screen.author_doc)==accepted,"reset then cancel closes natively without changing accepted author")
	if not canceled_ok:quit(2);return
	var stale:Dictionary=screen._apply_declaration(expected.value,original_source+"stale",author_sha)
	expect(not stale.ok and T.json_text(screen.author_doc)==accepted,"stale source pin rejected")
	stale=screen._apply_declaration(expected.value,original_source,author_sha+"stale")
	expect(not stale.ok and T.json_text(screen.author_doc)==accepted,"stale prior-author pin rejected")
	screen.fields["seed"].value=int(screen.source.terrain.seed)+1;await process_frame
	expect(screen.dirty and menu.is_item_disabled(9) and not screen.author_ready(),"dirty source refuses new wizard until generation")
	screen.back_button.pressed.emit();await process_frame
	expect(wb.main_panel.visible and T.json_text(wb.plan)==original_plan and int(root.content_scale_aspect)==old_aspect,"old workbench unchanged")
	print("WORLD_DECLARATION_UI %d/%d; failures=%d"%[count-failures,count,failures])
	wb.queue_free();await process_frame
	quit(0 if failures==0 else 2)
