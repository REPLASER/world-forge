extends SceneTree
## Actual Studio events plus exact legacy folder replay; test files are written
## only into a unique QA subdirectory. Older exports and link fixtures are
## optionally supplied as absolute paths by the external native runner.
const MAIN=preload("res://ui/main.tscn")
const F=preload("res://core/forge.gd")
const T=preload("res://core/terrain.gd")
const D=preload("res://core/adoption.gd")
const B=preload("res://core/bundle.gd")
const W=preload("res://core/studio.gd")
var checks:=0
var failures:=0

func expect(ok:bool,message:String):
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+message)

func _initialize():call_deferred("_run")

func pick(screen,path:String):
	screen.author_menu.get_popup().id_pressed.emit(13)
	screen.dialog.hide()
	screen.dialog.dir_selected.emit(path)

func stamp(screen)->String:
	return T.json_text({"source":screen.source,"controls":screen.current_spec(),"author":screen.author_doc,"result":screen.author_result.get("value",{}),"dirty":screen.dirty})

func put(path:String,bytes:PackedByteArray)->bool:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return false
	f.store_buffer(bytes);f.flush()
	var ok:bool=f.get_error()==OK
	f.close()
	return ok

func same_files(snapshot:Dictionary,path:String)->bool:
	for name in snapshot.files:
		if FileAccess.get_file_as_bytes(path.path_join(name))!=snapshot.files[name]:return false
	return true

func capture(path:String)->bool:
	var im:=root.get_texture().get_image()
	return im!=null and not im.is_empty() and im.save_png(path)==OK

func _run():
	var parent:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	if parent.is_empty():parent=ProjectSettings.globalize_path("user://")
	var destination:String=parent.path_join("resume_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	if DirAccess.dir_exists_absolute(destination) or DirAccess.make_dir_recursive_absolute(destination)!=OK:
		expect(false,"new isolated QA destination");_finish();return
	var preset:=F.read_json("res://examples/world.islands.json")
	var open:=F.read_json("res://examples/adoption.islands.json")
	var closed:=F.read_json("res://examples/adoption.islands.closed.json")
	if not preset.ok or not open.ok or not closed.ok:
		expect(false,"fixtures available");_finish();return
	var opened:String=destination.path_join("open")
	var disabled:String=destination.path_join("closed")
	var good:=D.export_folder(preset.value,open.value,opened)
	var blocked:=D.export_folder(preset.value,closed.value,disabled)
	expect(good.ok and blocked.ok,"create exact ordinary design folders")
	if not good.ok or not blocked.ok:_finish();return
	var first:=D.open_design_folder(opened)
	var second:=D.open_design_folder(disabled)
	expect(first.ok and second.ok,"strict reconstruction of complete open and closed designs")
	if not first.ok or not second.ok:_finish();return
	expect(first.adopted.value.enabled_routes==1 and second.adopted.value.disabled_routes==1 and second.adopted.value.enabled_routes==0,"preserve explicit enabled/disabled route choices")
	expect(first.adopted.value.atlas_status=="HOLD" and second.adopted.value.atlas_status=="HOLD" and not second.adopted.value.physical_or_service_authority,"both actual HOLD and lack of physical authority retained")
	expect(T.json_text(first.author)==T.json_text(open.value) and T.json_text(second.author)==T.json_text(closed.value),"embedded exact author documents")
	expect(D.recheck_design_folder(first).ok and D.validate_folder(preset.value,open.value,opened).ok,"new byte recheck and original validator agree")
	expect(not D.open_design_folder(opened.path_join("..")).ok and not D.open_design_folder("res://examples").ok and not D.open_design_folder("//bad/share").ok,"relative aliases, traversal and network namespace refused before input")
	var malformed:String=destination.path_join("no_manifest")
	expect(DirAccess.make_dir_absolute(malformed)==OK and not D.open_design_folder(malformed).ok,"incomplete directory refused")
	var extra:String=opened.path_join("unused.txt")
	expect(B.write_bytes(extra,"not input".to_utf8_buffer()) and not D.open_design_folder(opened).ok,"unexpected file refused")
	expect(DirAccess.remove_absolute(extra)==OK and D.recheck_design_folder(first).ok,"only own test extra removed; original bytes intact")
	var approval:String=opened.path_join("author-approval.json")
	var original:PackedByteArray=FileAccess.get_file_as_bytes(approval)
	var oversized:=PackedByteArray();oversized.resize(F.MAX_BYTES+1)
	expect(put(approval,oversized) and not D.open_design_folder(opened).ok,"2 MiB source bound checked before parsing")
	expect(put(approval,original),"restore own test approval")
	var empty_author:=D.template(preset.value)
	expect(empty_author.ok and put(approval,T.json_text(empty_author.value).to_utf8_buffer()) and not D.open_design_folder(opened).ok,"empty declaration template cannot resume as accepted")
	expect(put(approval,original) and D.recheck_design_folder(first).ok,"restore exact source after template test")

	# Actual legacy exports from earlier release, if supplied, are not changed.
	var old_paths:Array=[]
	for key in ["WORLD_FORGE_RESUME_OLD_OPEN","WORLD_FORGE_RESUME_OLD_CLOSED","WORLD_FORGE_RESUME_OLD_FRONTIER","WORLD_FORGE_RESUME_OLD_FRONTIER_RESTRICTED"]:
		var old_path:String=OS.get_environment(key)
		if old_path.is_empty():continue
		var legacy:=D.open_design_folder(old_path)
		expect(legacy.ok,"exact earlier release "+key+": "+str(legacy.get("error","")))
		if legacy.ok:
			expect(D.recheck_design_folder(legacy).ok and not legacy.adopted.value.physical_or_service_authority,"legacy same byte replay and no rights "+key)
			old_paths.append(old_path)

	for key in ["WORLD_FORGE_RESUME_LINK_ROOT","WORLD_FORGE_RESUME_LINK_PARENT","WORLD_FORGE_RESUME_LINK_FILE","WORLD_FORGE_RESUME_LINK_BUNDLE"]:
		var link_path:String=OS.get_environment(key)
		if link_path.is_empty():continue
		var refused:=D.open_design_folder(link_path)
		expect(not refused.ok and str(refused.get("error","")).contains("Linked"),"link/reparse refusal before file read "+key)

	root.size=Vector2i(1280,760)
	var workbench=MAIN.instantiate();root.add_child(workbench)
	await process_frame
	await process_frame
	var local:String=T.json_text(workbench.plan)
	workbench.world_button.pressed.emit();await process_frame
	var screen=workbench.world_studio
	var menu:PopupMenu=screen.author_menu.get_popup()
	expect(menu.item_count==14 and not menu.is_item_disabled(13),"resume visible without current approval")
	var initial:String=stamp(screen)
	menu.id_pressed.emit(13);await process_frame
	expect(screen.dialog.visible and screen.action=="author_resume" and screen.dialog.file_mode==FileDialog.FILE_MODE_OPEN_DIR,"resume chooses directory, not individual JSON")
	screen.dialog.hide();screen.dialog.dir_selected.emit(opened);await process_frame
	expect(screen.resume_dialog.visible and not screen.resume_pending.is_empty() and stamp(screen)==initial and not screen.author_ready(),"preview did not adopt or mutate visible world")
	expect(screen.resume_dialog.dialog_text.contains("HOLD") and screen.resume_dialog.dialog_text.contains(str(first.author.id)),"preview discloses actual identity and HOLD")
	if OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1":
		await RenderingServer.frame_post_draw
		expect(capture(destination.path_join("resume_preview_ru.png")),"native confirmation capture")
	screen.resume_dialog.get_cancel_button().pressed.emit();await process_frame
	expect(screen.resume_pending.is_empty() and stamp(screen)==initial,"cancel preserves current state")
	pick(screen,opened);await process_frame
	screen.resume_dialog.get_ok_button().pressed.emit();await process_frame
	expect(screen.author_ready() and screen.stage_key()=="design" and T.json_text(screen.author_doc)==T.json_text(first.author),"explicit confirm restores world and author together")
	expect(T.json_text(screen.result)==T.json_text(first.adopted.world) and screen.banner.text.contains("HOLD") and not screen.author_result.value.physical_or_service_authority,"same geographic evidence, HOLD and no rights")
	var opened_stamp:String=stamp(screen)
	pick(screen,disabled);await process_frame
	expect(screen.resume_dialog.visible and stamp(screen)==opened_stamp,"second preview leaves earlier design intact")
	var report_path:String=disabled.path_join("adoption-report.json")
	var report_bytes:=FileAccess.get_file_as_bytes(report_path)
	var altered:=report_bytes.duplicate();altered[0]=32 if altered[0]!=32 else 33
	expect(put(report_path,altered),"mutate own test report after preview")
	screen.resume_dialog.get_ok_button().pressed.emit();await process_frame
	expect(screen.resume_pending.is_empty() and stamp(screen)==opened_stamp and screen.author_ready(),"same-length tampering between preview and consent refuses without replacement")
	expect(put(report_path,report_bytes) and D.recheck_design_folder(second).ok,"restore exact report")
	pick(screen,malformed);await process_frame
	expect(not screen.resume_dialog.visible and stamp(screen)==opened_stamp,"invalid input preserves current accepted design")
	pick(screen,disabled);await process_frame
	screen.fields["seed"].value=int(screen.source.terrain.seed)+1;await process_frame
	var dirty_stamp:String=stamp(screen)
	screen.resume_dialog.get_ok_button().pressed.emit();await process_frame
	expect(screen.dirty and stamp(screen)==dirty_stamp and screen.resume_pending.is_empty(),"changed workspace pin refuses stale consent")
	pick(screen,disabled);await process_frame
	expect(screen.resume_dialog.visible and screen.dirty,"resume also available with unsaved dirty controls")
	screen.resume_dialog.get_ok_button().pressed.emit();await process_frame
	expect(screen.author_ready() and not screen.dirty and T.json_text(screen.author_doc)==T.json_text(second.author),"new explicit consent replaces dirty controls")
	expect(screen.author_result.value.enabled_routes==0 and screen.author_result.value.disabled_routes==1 and screen.details.text.contains("DISABLED"),"closed route overlay and evidence restored")
	screen.language_button.pressed.emit();await process_frame
	expect(screen.details.text.contains("unmet") and screen.banner.text.contains("HOLD") and screen.notice.text.contains("not physical rights"),"English deficit and limits still disclosed")
	if OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1":
		await RenderingServer.frame_post_draw
		expect(capture(destination.path_join("resumed_closed_en.png")),"native resumed design capture")
	var reexport:String=destination.path_join("reexport_closed")
	expect(D.export_folder(screen.source,screen.author_doc,reexport).ok and same_files(second,reexport) and D.recheck_design_folder(second).ok,"resumed design reexports exact original bytes; source files unchanged")
	for old_path in old_paths:
		var old_expected:=D.open_design_folder(old_path)
		pick(screen,old_path);await process_frame
		expect(screen.resume_dialog.visible,"legacy exact folder opens in actual UI")
		screen.resume_dialog.get_ok_button().pressed.emit();await process_frame
		expect(screen.author_ready() and old_expected.ok and T.json_text(screen.author_doc)==T.json_text(old_expected.author),"legacy UI accepted exact author")
		var export_path:String=destination.path_join("legacy_"+str(old_paths.find(old_path)))
		expect(D.export_folder(screen.source,screen.author_doc,export_path).ok and same_files(old_expected,export_path),"legacy reexport byte-identical")
	screen.back_button.pressed.emit();await process_frame
	expect(T.json_text(workbench.plan)==local,"settlement workbench remains untouched")
	workbench.queue_free();await process_frame
	# A genuinely new scene instance starts without the previous Studio state.
	var fresh=MAIN.instantiate();root.add_child(fresh);await process_frame;await process_frame
	fresh.world_button.pressed.emit();await process_frame
	screen=fresh.world_studio
	expect(not screen.author_ready(),"fresh workspace has no cached acceptance")
	pick(screen,opened);await process_frame
	screen.resume_dialog.get_ok_button().pressed.emit();await process_frame
	expect(screen.author_ready() and T.json_text(screen.author_doc)==T.json_text(first.author),"fresh Studio instance resumes exact saved project")
	fresh.queue_free();await process_frame
	_finish()

func _finish():
	print("WORLD_RESUME_GUI %d/%d; failures=%d"%[checks-failures,checks,failures])
	quit(0 if failures==0 else 2)
