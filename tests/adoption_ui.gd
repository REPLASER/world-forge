extends SceneTree
## Actual GUI acceptance of explicit author-declaration workflow.
const MAIN=preload("res://ui/main.tscn")
const T=preload("res://core/terrain.gd")
const F=preload("res://core/forge.gd")
const D=preload("res://core/adoption.gd")
const OPEN:="res://examples/adoption.islands.json"
const CLOSED:="res://examples/adoption.islands.closed.json"
var checks:=0
var failures:=0

func expect(ok:bool,why:String):
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+why)

func _initialize():call_deferred("_run")

func pick(screen,path:String):
	screen.dialog.hide();screen.dialog.file_selected.emit(path)

func capture(path:String)->bool:
	var im:=root.get_texture().get_image()
	return im!=null and not im.is_empty() and im.save_png(path)==OK

func _run():
	var destination:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	var visible:bool=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	if destination.is_empty():destination=ProjectSettings.globalize_path("user://adoption_ui_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(destination)
	root.size=Vector2i(1280,720);var old_aspect:int=int(root.content_scale_aspect)
	var workbench=MAIN.instantiate();root.add_child(workbench)
	await process_frame
	await process_frame
	var original:String=T.json_text(workbench.plan)
	workbench.world_button.pressed.emit();await process_frame;await process_frame
	var screen=workbench.world_studio
	var menu:PopupMenu=screen.author_menu.get_popup()
	expect(screen.visible and root.size==Vector2i(1280,720) and screen.author_menu.is_visible_in_tree(),"actual Studio design menu in wide window")
	expect(screen.author_menu.get_global_rect().end.x<=screen.export_button.get_global_rect().position.x,"design toolbar does not overlap candidate export")
	expect(not screen.author_ready() and menu.is_item_disabled(4) and menu.is_item_disabled(5) and not menu.is_item_disabled(0),"no implicit approval on generated preset")
	var continent:String=T.json_text(screen.result.atlas)
	menu.id_pressed.emit(0);await process_frame
	expect(screen.dialog.visible and screen.action=="author_template","empty template uses local save dialog")
	var template:String=destination.path_join("gui_author_template.json")
	pick(screen,template);await process_frame
	var raw:=F.read_json(template);var exact:=D.template(screen.source)
	expect(raw.ok and exact.ok and T.json_text(raw.value)==T.json_text(exact.value) and raw.value.profile==null and raw.value.scenario==null and raw.value.site_approvals.is_empty(),"template exactly pins source without invented data")
	menu.id_pressed.emit(1);await process_frame
	expect(screen.dialog.visible and screen.action=="author_load","open author declaration uses local dialog")
	pick(screen,OPEN);await process_frame
	expect(not screen.author_ready() and menu.is_item_disabled(4) and screen.author_error.contains("hash") and T.json_text(screen.result.atlas)==continent and not screen.dirty,"wrong world hash refuses declaration without changing candidate map")
	menu.id_pressed.emit(2);await process_frame;await process_frame
	expect(screen.author_ready() and screen.author_demo and screen.stage_key()=="design" and not menu.is_item_disabled(4),"explicit neutral enabled demo loads valid author declaration")
	expect(screen.author_result.value.approved_sites==3 and screen.author_result.value.enabled_routes==1 and screen.author_result.value.atlas_status=="HOLD" and screen.banner.text.contains("HOLD") and screen.status.text.contains("60"),"valid design remains honest HOLD demand")
	var candidate:String=T.json_text(screen.result.atlas)
	var marked:Array=screen.marker_rows();var approved:=0
	for m in marked:
		if m.author_approved:approved+=1
	expect(marked.size()==4 and approved==3 and not marked[0].author_approved and marked[0].number==1 and marked[3].number==4,"exact numbered selected markers, red held site retained, absent #5 omitted")
	var paths:Array=screen.author_path_rows()
	expect(paths.size()==1 and paths[0].state=="DECLARED_DESIGN" and paths[0].points.size()==15 and paths[0].points[0].distance_to(marked[1].center)<0.01 and paths[0].points[-1].distance_to(marked[2].center)<0.01,"author path overlay follows exact candidate coordinates and endpoints")
	expect(screen.details.text.contains("60/60") and screen.details.text.contains("camp") and screen.details.text.contains("HOLD") and screen.notice.text.contains("автора"),"RU actual capacity, gap and privacy evidence visible")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(destination.path_join("adoption_enabled_ru.png")),"actual wide author enabled scene capture")
	var forbidden:String=destination.path_join("unconfirmed_adoption")
	screen.action="author_export";screen._file_selected(forbidden)
	expect(not DirAccess.dir_exists_absolute(forbidden),"unconfirmed local data export refused")
	menu.id_pressed.emit(4);await process_frame
	expect(screen.privacy.visible and not screen.dialog.visible and screen.confirmed_author_sha.is_empty(),"privacy confirmation before export folder picker")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(destination.path_join("adoption_privacy_ru.png")),"actual privacy dialog capture")
	screen.privacy.get_cancel_button().pressed.emit();await process_frame
	expect(not screen.privacy.visible and not screen.dialog.visible and screen.confirmed_author_sha.is_empty(),"cancellation does not authorize export")
	menu.id_pressed.emit(4);await process_frame
	screen.privacy.get_ok_button().pressed.emit();await process_frame
	expect(screen.dialog.visible and screen.action=="author_export" and not screen.confirmed_author_sha.is_empty(),"explicit confirmation opens local new-folder picker")
	var out_open:String=destination.path_join("gui-adopt-open")
	pick(screen,out_open);await process_frame
	expect(screen.status.text.contains("Готово") and FileAccess.file_exists(out_open.path_join("manifest.json")) and screen.confirmed_author_sha.is_empty(),"actual design export writes outer manifest and consumes confirmation")
	menu.id_pressed.emit(5);await process_frame
	expect(screen.dialog.visible and screen.action=="author_validate","design validation picks existing folder")
	screen.dialog.hide();screen.dialog.dir_selected.emit(out_open);await process_frame
	expect(screen.status.text.contains("Готово"),"strict existing design validates via UI")
	menu.id_pressed.emit(6);await process_frame
	expect(not screen.author_ready() and menu.is_item_disabled(4) and T.json_text(screen.result.atlas)==candidate and screen.author_path_rows().is_empty(),"clear removes only author layer; candidate source byte-identical")
	screen.language_button.pressed.emit();await process_frame
	menu.id_pressed.emit(1);await process_frame
	pick(screen,CLOSED);await process_frame
	expect(screen.author_ready() and not screen.author_demo and screen.author_result.value.enabled_routes==0 and screen.author_result.value.disabled_routes==1 and screen.author_result.value.all_local_plans_generated,"local disabled declaration preserves plans and no active edge")
	expect(screen.details.text.contains("DISABLED") and screen.details.text.contains("0/60") and screen.details.text.contains("unmet 60 g") and screen.banner.text.contains("1 disabled"),"EN disabled path and actual unmet demand disclosed")
	paths=screen.author_path_rows()
	expect(paths.size()==1 and paths[0].state=="DISABLED" and paths[0].points.size()==15,"disabled author route retains exact geometric path")
	if visible:
		await RenderingServer.frame_post_draw
		expect(capture(destination.path_join("adoption_disabled_en.png")),"actual disabled author design capture")
	menu.id_pressed.emit(4);await process_frame;screen.privacy.get_ok_button().pressed.emit();await process_frame
	var out_closed:String=destination.path_join("gui-adopt-closed");pick(screen,out_closed);await process_frame
	expect(screen.status.text.contains("Done:") and FileAccess.file_exists(out_closed.path_join("manifest.json")),"explicit disabled design export")
	menu.id_pressed.emit(4);await process_frame;screen.privacy.get_ok_button().pressed.emit();await process_frame
	expect(not screen.confirmed_author_sha.is_empty(),"pending export has matching author hash")
	screen.fields["seed"].value=int(screen.source.terrain.seed)+1;await process_frame
	expect(screen.dirty and not screen.author_ready() and screen.author_doc.is_empty() and screen.confirmed_author_sha.is_empty() and menu.is_item_disabled(4) and screen.preview.texture==null,"parameter edit invalidates author and pending confirmation")
	var stale:String=destination.path_join("stale_adoption")
	pick(screen,stale);await process_frame
	expect(not DirAccess.dir_exists_absolute(stale),"stale confirmed path cannot write")
	screen.generate_button.pressed.emit();await process_frame
	expect(not screen.dirty and not screen.author_ready() and menu.is_item_disabled(4),"new world never auto-adopts previous declaration")
	menu.id_pressed.emit(1);await process_frame;pick(screen,OPEN);await process_frame
	expect(not screen.author_ready() and screen.author_error.contains("hash") and not screen.dirty,"new seed rejects stale declaration but retains valid candidate world")
	screen.back_button.pressed.emit();await process_frame
	expect(not screen.visible and workbench.main_panel.visible and T.json_text(workbench.plan)==original and int(root.content_scale_aspect)==old_aspect,"return unchanged workbench and original aspect")
	workbench.queue_free();await process_frame
	print("WORLD_ADOPTION_GUI %d/%d; failures=%d"%[checks-failures,checks,failures])
	quit(0 if failures==0 else 2)
