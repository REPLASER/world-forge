extends SceneTree
const MAIN=preload("res://ui/main.tscn")
const T=preload("res://core/terrain.gd")
const D=preload("res://core/adoption.gd")
const F=preload("res://core/forge.gd")
const E=preload("res://ui/balance.gd")
const M=preload("res://core/metric.gd")
var count:=0
var failures:=0
func expect(ok:bool,why:String):
	count+=1
	if not ok:failures+=1;printerr("FAIL "+why)
func _initialize():call_deferred("_run")
func capture(path:String)->bool:
	var image:=root.get_texture().get_image()
	return image!=null and not image.is_empty() and image.get_width()==1280 and image.get_height()==720 and image.save_png(path)==OK
func select_row(list:ItemList,index:int):
	list.select(index);list.item_selected.emit(index)
func edit(control:LineEdit,value:String):
	control.text=value;control.text_changed.emit(value)
func pick(screen,path:String):
	screen.dialog.hide();screen.dialog.file_selected.emit(path)
func layout_ok(ed,actions:Array,tag:String)->bool:
	var local:Rect2=ed.get_visible_rect()
	var parent_rect:Rect2=root.get_visible_rect()
	var window_rect:=Rect2(Vector2(ed.position),Vector2(ed.size))
	var ok_rect:Rect2=ed.get_ok_button().get_global_rect()
	var cancel_rect:Rect2=ed.get_cancel_button().get_global_rect()
	var summary_rect:Rect2=ed.summary.get_global_rect()
	var area:Rect2=ed.tabs.get_tab_control(ed.tabs.current_tab).get_global_rect()
	print("BALANCE_LAYOUT ",tag," window=",window_rect," parent=",parent_rect," local=",local," status=",summary_rect," footer=",ok_rect," scroll=",area)
	var good:bool=not ed.wrap_controls and parent_rect.encloses(window_rect) and local.encloses(ed.body_panel.get_global_rect()) and local.encloses(ok_rect) and local.encloses(cancel_rect) and local.encloses(summary_rect) and ed.summary.is_visible_in_tree() and ed.get_ok_button().is_visible_in_tree() and ed.get_cancel_button().is_visible_in_tree()
	for control in actions:
		var rect:Rect2=control.get_global_rect()
		print("BALANCE_CONTROL ",tag," rect=",rect)
		if not control.is_visible_in_tree() or not area.encloses(rect) or not local.encloses(rect):good=false
	return good
func project(screen)->Dictionary:return screen.author_result.report.project_report
func station(screen)->Dictionary:return D.lookup(project(screen).region.sites,"id").station
func plan_pins(screen)->Dictionary:
	var result:Dictionary={}
	for site in project(screen).sites:result[site.id]=T.json_text(site.plan)
	return result
func document_pin(screen)->String:return T.json_text(screen.author_doc)
func _run():
	var dest:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	var visible:bool=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	if dest.is_empty():dest=ProjectSettings.globalize_path("user://balance_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(dest);root.size=Vector2i(1280,720)
	var prior_aspect:int=int(root.content_scale_aspect)
	var wb=MAIN.instantiate();root.add_child(wb)
	await process_frame;await process_frame
	var old_plan:String=T.json_text(wb.plan)
	wb.world_button.pressed.emit();await process_frame
	var screen=wb.world_studio;var menu:PopupMenu=screen.author_menu.get_popup()
	expect(menu.is_item_disabled(7) and menu.is_item_disabled(8),"editor and declaration save disabled without accepted source")
	menu.id_pressed.emit(2);await process_frame
	expect(screen.author_ready() and not menu.is_item_disabled(7) and not menu.is_item_disabled(8),"valid explicit neutral declaration enables editor")
	var candidate:String=T.json_text(screen.result.atlas);var terrain_pin:String=T.json_text(screen.result.terrain)
	var base:Dictionary=screen.author_doc.duplicate(true);var original:String=document_pin(screen);var original_profile:String=T.json_text(base.profile)
	var original_approval:String=T.json_text({"rows":base.site_approvals});var original_sha:String=str(screen.author_result.value.author_document_sha256)
	var original_plans:Dictionary=plan_pins(screen);var original_report:String=T.json_text(project(screen))
	expect(station(screen).recipes[0].actual_batches==2 and station(screen).recipes[0].target_batches==3,"actual baseline realizes 2 of 3 batches")
	# Exact bounded permissions, no hidden geometry/profile/role/route changes.
	var bad:Dictionary=base.duplicate(true);bad.profile.archetypes[1].recipes[0].inputs_g.filter_media=4
	expect(not E.check_edit(base,bad).ok,"edited recipe definition refused")
	bad=base.duplicate(true);bad.site_approvals[0].cell_mm=1000
	expect(not E.check_edit(base,bad).ok,"changed geometry binding refused")
	bad=base.duplicate(true);bad.scenario.routes[0].a="camp"
	expect(not E.check_edit(base,bad).ok,"changed topology endpoint refused")
	bad=base.duplicate(true);bad.scenario.sites[1].stock["invented"]=1
	expect(not E.check_edit(base,bad).ok,"invented stock key refused")
	bad=base.duplicate(true);bad.scenario.period="another named interval"
	expect(not E.check_edit(base,bad).ok,"interval change requires refreshed capacity references")
	bad.route_approvals[0].capacity_source_ref="New explicit interval capacity assumption"
	expect(E.check_edit(base,bad).ok,"explicit new capacity reference permits interval draft subject to validators")
	bad=base.duplicate(true);bad.scenario.routes[0].length=3
	expect(not E.check_edit(base,bad).ok,"changed abstract cost requires new cost provenance")
	bad.route_approvals[0].travel_cost_source_ref="New explicit abstract cost 3"
	expect(E.check_edit(base,bad).ok,"explicit new cost reference permits cost draft")
	menu.id_pressed.emit(7);await process_frame;await process_frame
	var ed=screen.balance_editor
	expect(ed.visible and ed.tabs.get_tab_count()==3 and T.json_text(ed.draft)==original,"first open bounded modal exact draft")
	select_row(ed.site_list,1);await process_frame;await process_frame
	expect(ed.site_index==1 and ed.site_controls.stock.filter_media.text=="10" and ed.site_info.text.contains("station"),"site controls populated from actual declaration")
	expect(layout_ok(ed,[ed.site_list,ed.site_controls.stock.filter_media,ed.site_controls.recipe_targets.process],"RU first site"),"first actual modal footer and visible site fields")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("balance_sites_ru.png")),"actual RU site editor")
	edit(ed.site_controls.stock.filter_media,"")
	ed.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(ed.visible and ed.summary.text.contains("Отказ") and ed.summary.text.contains("explicitly") and document_pin(screen)==original and T.json_text(project(screen))==original_report,"invalid quantity refusal preserves accepted result")
	expect(layout_ok(ed,[ed.site_list,ed.site_controls.stock.filter_media],"RU refusal"),"native refusal footer remains visible")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("balance_refusal_ru.png")),"actual invalid value and refusal")
	edit(ed.site_controls.stock.filter_media,"15")
	expect(document_pin(screen)==original and T.json_text(project(screen))==original_report and ed.report_view.text.contains("2 / план 3"),"draft change does not pretend new calculation")
	ed.get_cancel_button().pressed.emit();await process_frame
	expect(not ed.visible and document_pin(screen)==original and T.json_text(project(screen))==original_report,"cancel preserves exact accepted declaration")
	menu.id_pressed.emit(7);await process_frame
	select_row(ed.site_list,1);edit(ed.site_controls.stock.filter_media,"15");await process_frame
	ed.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(not ed.visible and screen.author_ready() and station(screen).recipes[0].actual_batches==3 and station(screen).recipes[0].target_batches==3 and project(screen).region.totals.filtered_water.remaining==60,"valid stock change actually realizes 3 batches")
	expect(project(screen).region.totals.filtered_water.unmet==60 and plan_pins(screen)==original_plans and str(screen.author_result.value.author_document_sha256)!=original_sha,"held demand honest and planned layouts remain exact")
	expect(T.json_text(screen.author_doc.profile)==original_profile and T.json_text({"rows":screen.author_doc.site_approvals})==original_approval and T.json_text(screen.result.atlas)==candidate and T.json_text(screen.result.terrain)==terrain_pin,"economic edits preserve profile and exact source/candidate")
	# Reopen result tab shows separately calculated current totals and units.
	menu.id_pressed.emit(7);await process_frame;ed.tabs.current_tab=2;await process_frame
	expect(ed.report_view.text.contains("filtered_water: дефицит 60 | остаток 60") and ed.report_view.text.contains("process: партий выполнено 3 / план 3") and ed.report_view.text.contains("экв. использования"),"current accepted calculation is resource-specific and planned/realized separate")
	expect(layout_ok(ed,[ed.report_view],"RU result"),"full current calculation viewport and footer visible")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("balance_result_ru.png")),"actual RU balance result")
	ed.get_cancel_button().pressed.emit();await process_frame
	screen.language_button.pressed.emit();await process_frame
	menu.id_pressed.emit(7);await process_frame;ed.tabs.current_tab=1;await process_frame;await process_frame
	expect(ed.route_index==0 and ed.route_controls.capacity.text=="60" and ed.route_controls.length.text=="2","actual explicit route details")
	expect(layout_ok(ed,[ed.route_list,ed.route_enabled,ed.route_controls.capacity,ed.reference_controls.capacity_source_ref],"EN route"),"route modal fields and footer visible")
	edit(ed.route_controls.capacity,"40");ed.get_ok_button().pressed.emit();await process_frame
	expect(ed.visible and ed.summary.text.contains("new capacity source reference") and screen.author_doc.scenario.routes[0].capacity==60,"changed capacity without new provenance refuses atomically")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("balance_route_refusal_en.png")),"actual route reference refusal")
	edit(ed.reference_controls.capacity_source_ref,"Neutral author scenario: explicit 40 g capacity assumption")
	await process_frame;ed.get_ok_button().pressed.emit();await process_frame
	expect(not ed.visible and project(screen).region.routes[0].used==40 and station(screen).recipes[0].actual_batches==2 and project(screen).region.totals.raw_water.remaining==20 and project(screen).region.totals.filter_media.remaining==5 and plan_pins(screen)==original_plans,"reduced route capacity changes throughput, not planned buildings")
	var accepted_active:String=document_pin(screen)
	var accepted_active_sha:String=str(screen.author_result.value.author_document_sha256)
	expect(typeof(screen.author_doc.scenario.sites[1].stock.filter_media)==TYPE_FLOAT and typeof(screen.author_doc.scenario.routes[0].capacity)==TYPE_FLOAT and M.digest(accepted_active.to_utf8_buffer())==accepted_active_sha,"canonical accepted edited numbers match parsed file and actual document SHA")
	# No local declaration writes without its own explicit privacy confirmation.
	var unconfirmed:String=dest.path_join("no_confirmation.json")
	screen.action="author_save";screen._file_selected(unconfirmed)
	expect(not FileAccess.file_exists(unconfirmed),"unconfirmed declaration write refused")
	menu.id_pressed.emit(8);await process_frame
	expect(screen.privacy.visible and screen.privacy.dialog_text.contains("stocks") and screen.privacy.get_ok_button().text=="Save locally","declaration privacy dialog")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("balance_save_privacy_en.png")),"actual local declaration privacy")
	screen.privacy.get_cancel_button().pressed.emit();await process_frame
	expect(screen.confirmed_author_sha.is_empty() and not screen.dialog.visible,"save cancellation no confirmation")
	menu.id_pressed.emit(8);await process_frame;screen.privacy.get_ok_button().pressed.emit();await process_frame
	expect(screen.dialog.visible and screen.action=="author_save","confirmed local declaration picker")
	var active_doc:String=dest.path_join("active-edited.json");pick(screen,active_doc);await process_frame
	expect(FileAccess.get_file_as_string(active_doc)==accepted_active and screen.confirmed_author_sha.is_empty(),"actual local exact declaration saved")
	var read_active:=F.read_json(active_doc)
	expect(read_active.ok and T.json_text(read_active.value)==accepted_active and M.digest(FileAccess.get_file_as_bytes(active_doc))==accepted_active_sha,"independent saved JSON parser exact canonical bytes and accepted SHA")
	print("BALANCE_CANONICAL_ACTIVE ",accepted_active_sha," edited_types=",typeof(screen.author_doc.scenario.sites[1].stock.filter_media),",",typeof(screen.author_doc.scenario.routes[0].capacity))
	menu.id_pressed.emit(4);await process_frame;screen.privacy.get_ok_button().pressed.emit();await process_frame
	var active_folder:String=dest.path_join("gui-active");pick(screen,active_folder);await process_frame
	expect(D.validate_folder(screen.source,screen.author_doc,active_folder).ok,"active GUI design exact existing strict replay")
	# Stale export authorization cannot survive a new accepted economic revision.
	menu.id_pressed.emit(4);await process_frame;screen.privacy.get_ok_button().pressed.emit();await process_frame
	expect(not screen.confirmed_author_sha.is_empty(),"pending prior design export pinned")
	screen.dialog.hide();menu.id_pressed.emit(7);await process_frame;ed.tabs.current_tab=1;await process_frame
	ed.route_enabled.button_pressed=false;await process_frame
	ed.get_ok_button().pressed.emit();await process_frame
	expect(ed.visible and ed.summary.text.contains("new design source reference") and document_pin(screen)==accepted_active,"disable needs explicit design reference")
	edit(ed.reference_controls.source_ref,"Neutral author scenario: deliberately closed supply route")
	await process_frame;ed.get_ok_button().pressed.emit();await process_frame
	expect(not ed.visible and screen.author_result.value.disabled_routes==1 and project(screen).region.routes[0].active_capacity==0 and station(screen).recipes[0].actual_batches==0 and project(screen).region.totals.filter_media.remaining==15 and project(screen).region.totals.raw_water.remaining==60,"actual disabled route has no realized transfer or production")
	expect(screen.confirmed_author_sha.is_empty() and plan_pins(screen)==original_plans and T.json_text(screen.result.atlas)==candidate,"new acceptance invalidates export confirmation and retains plans/geography")
	var stale:String=dest.path_join("stale_export")
	screen.action="author_export";screen._file_selected(stale)
	expect(not DirAccess.dir_exists_absolute(stale),"stale output refused")
	menu.id_pressed.emit(7);await process_frame;ed.tabs.current_tab=2;await process_frame
	expect(ed.report_view.text.contains("raw_water: unmet 0 | remaining 60") and ed.report_view.text.contains("filter_media: unmet 0 | remaining 15") and ed.report_view.text.contains("process: realized batches 0 / target 3"),"current accepted report shows specific residual stock and zero batches")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("balance_closed_result_en.png")),"actual disabled supply result")
	ed.get_cancel_button().pressed.emit();await process_frame
	var closed_doc:String=dest.path_join("closed-edited.json")
	menu.id_pressed.emit(8);await process_frame;screen.privacy.get_ok_button().pressed.emit();await process_frame;pick(screen,closed_doc);await process_frame
	expect(FileAccess.get_file_as_string(closed_doc)==document_pin(screen),"disabled declaration saved exact")
	var read_closed:=F.read_json(closed_doc)
	expect(read_closed.ok and T.json_text(read_closed.value)==document_pin(screen) and M.digest(FileAccess.get_file_as_bytes(closed_doc))==str(screen.author_result.value.author_document_sha256),"disabled declaration canonical file round trip exact SHA")
	print("BALANCE_CANONICAL_CLOSED ",screen.author_result.value.author_document_sha256)
	var prior_bytes:String=FileAccess.get_file_as_string(active_doc)
	menu.id_pressed.emit(8);await process_frame;screen.privacy.get_ok_button().pressed.emit();await process_frame;pick(screen,active_doc);await process_frame
	expect(FileAccess.get_file_as_string(active_doc)==prior_bytes and screen.status.text.contains("Refused"),"new declaration cannot overwrite existing file")
	var closed_folder:String=dest.path_join("gui-closed")
	menu.id_pressed.emit(4);await process_frame;screen.privacy.get_ok_button().pressed.emit();await process_frame;pick(screen,closed_folder);await process_frame
	expect(D.validate_folder(screen.source,screen.author_doc,closed_folder).ok,"closed GUI design strict replay")
	var before_stale:String=document_pin(screen)
	var old_draft:Dictionary=screen.author_doc.duplicate(true)
	var stale_answer:Dictionary=screen._apply_balance(old_draft,original_sha)
	expect(not stale_answer.ok and document_pin(screen)==before_stale,"stale draft source rejected")
	expect(T.json_text(screen.author_doc.profile)==original_profile and T.json_text({"rows":screen.author_doc.site_approvals})==original_approval and T.json_text(screen.result.terrain)==terrain_pin,"core author/geography invariant at end")
	# Saved declarations can be opened through existing workflow.
	menu.id_pressed.emit(1);await process_frame;pick(screen,active_doc);await process_frame
	expect(screen.author_ready() and document_pin(screen)==accepted_active and str(screen.author_result.value.author_document_sha256)==accepted_active_sha and station(screen).recipes[0].actual_batches==2,"independent reload of saved edited declaration")
	screen.fields["seed"].value=int(screen.source.terrain.seed)+1;await process_frame
	expect(screen.dirty and menu.is_item_disabled(7) and menu.is_item_disabled(8),"dirty source invalidates balance editor and save")
	screen.back_button.pressed.emit();await process_frame
	expect(wb.main_panel.visible and T.json_text(wb.plan)==old_plan and int(root.content_scale_aspect)==prior_aspect,"old settlement workbench unchanged")
	print("WORLD_BALANCE_UI %d/%d; failures=%d"%[count-failures,count,failures])
	wb.queue_free();await process_frame
	quit(0 if failures==0 else 2)

