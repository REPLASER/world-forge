extends SceneTree
## Local synthetic workflow smoke. Run in a normal Godot window to also render the audit.
const M=preload("res://core/metric.gd")
const MAIN=preload("res://ui/main.tscn")
const V4:="res://examples/metric.road_network.json"
const V3:="res://examples/metric.complex_reserves.json"
const V2:="res://examples/metric.provenance.json"
const V1:="res://examples/metric.existing.json"
var failures:=0
var checks:=0

func expect(value:bool,what:String):
	checks+=1
	if not value:failures+=1;printerr("FAIL "+what)

func _initialize():
	call_deferred("_run")

func _pick(modal,path:String):
	modal.dialog.hide()
	modal.dialog.file_selected.emit(path)

func _capture(path:String)->bool:
	var image:=root.get_texture().get_image()
	if image==null or image.is_empty():return false
	return image.save_png(path)==OK

func _run():
	var destination:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	var capture:bool=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	var owned:bool=destination.is_empty()
	if owned:destination=ProjectSettings.globalize_path("user://metric_ui_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(destination)
	var workbench=MAIN.instantiate()
	root.add_child(workbench)
	await process_frame
	await process_frame
	var baseline:=JSON.stringify(workbench.plan,"",true,true)
	var original:=M.read_source(V3)
	expect(original.ok,"synthetic source accessible")
	workbench.metric_button.pressed.emit()
	await process_frame
	await process_frame
	var modal=workbench.metric_audit
	expect(modal.visible and not workbench.main_panel.visible,"actual header button opens exclusive read-only screen")
	if modal.report.is_empty():quit(2);return
	expect(modal.source.data.schema=="wf.metric_site.v3" and modal.report.status=="HOLD","safe example loads with honest HOLD")
	expect(modal.report.source_fidelity=="ORIGINAL_SOURCE_BYTES_EMBEDDED_BASE64" and not modal.report.physical_or_service_authority,"raw provenance and authority distinguished")
	expect(modal.preview.texture!=null,"native geometry texture rendered")
	expect(modal.banner.text.contains("HOLD") and modal.details.text.contains("Физическое наблюдение") and modal.notice.text.contains("полный исходный файл"),"RU status, distinct evidence, privacy notice")
	expect(modal.open_button.get_global_rect().end.x<=modal.demo_button.get_global_rect().position.x and modal.report_button.get_global_rect().end.x<=modal.svg_button.get_global_rect().position.x,"toolbar controls do not overlap")
	expect(modal.preview.get_global_rect().end.x<=modal.details.get_global_rect().position.x,"preview and details separated")
	if capture:
		await process_frame
		await RenderingServer.frame_post_draw
		expect(_capture(destination.path_join("metric_audit_ru.png")),"real RU demo frame captured")
	var unapproved:=destination.path_join("unapproved.json")
	expect(not modal.save_output(unapproved,"report") and not FileAccess.file_exists(unapproved),"v3 JSON export denied without privacy confirmation")
	modal.report_button.pressed.emit()
	await process_frame
	expect(modal.warning.visible and not modal.dialog.visible and modal.warning.dialog_text.contains("исходной карты"),"explicit privacy dialog precedes file selection")
	if capture:
		await RenderingServer.frame_post_draw
		expect(_capture(destination.path_join("metric_audit_privacy.png")),"real local privacy confirmation captured")

	modal.warning.get_cancel_button().pressed.emit()
	await process_frame
	expect(not modal.warning.visible and modal.confirmed_hash.is_empty() and not modal.dialog.visible,"warning cancelled; no save dialog")
	modal.language_button.pressed.emit()
	await process_frame
	expect(modal.open_button.text=="Open JSON" and modal.banner.text.contains("HOLD") and modal.details.text.contains("Physical observation") and modal.notice.text.contains("complete original source"),"EN UI and privacy label")
	if capture:
		await process_frame
		await RenderingServer.frame_post_draw
		expect(_capture(destination.path_join("metric_audit_en.png")),"real EN demo frame captured")
	root.size=Vector2i(960,640)
	await process_frame
	await process_frame
	expect(modal.preview.get_global_rect().end.x<=modal.details.get_global_rect().position.x and modal.report_button.get_global_rect().end.x<=modal.svg_button.get_global_rect().position.x,"audit layout remains non-overlapping at second window size")
	if capture:
		await RenderingServer.frame_post_draw
		expect(_capture(destination.path_join("metric_audit_small.png")),"real smaller-window native frame captured")

	root.size=Vector2i(1140,760)
	await process_frame

	modal.report_button.pressed.emit()
	await process_frame
	expect(modal.warning.visible and modal.warning.dialog_text.contains("original map bytes"),"EN explicit privacy warning")
	modal.warning.get_ok_button().pressed.emit()
	await process_frame
	expect(modal.dialog.visible and modal.action=="report" and modal.confirmed_hash==modal.source.sha256,"confirmed warning opens save FileDialog")
	var report_path:=destination.path_join("gui_metric_report.json")
	_pick(modal,report_path)
	await process_frame
	expect(FileAccess.file_exists(report_path),"user-selected report saved")
	var proof:=M.read_metric_report(report_path,original)
	expect(proof.ok and M.audit_source(original,proof.value,proof.get("raw_bytes",PackedByteArray())).ok,"GUI report exact strict source replay")
	if not proof.ok:quit(2);return
	var first_hash:=M.digest(FileAccess.get_file_as_bytes(report_path))
	modal.report_button.pressed.emit()
	await process_frame
	modal.warning.get_ok_button().pressed.emit()
	await process_frame
	_pick(modal,report_path)
	expect(M.digest(FileAccess.get_file_as_bytes(report_path))==first_hash and modal.banner.text.contains("File exists"),"existing report never overwritten")
	modal.svg_button.pressed.emit()
	await process_frame
	expect(modal.dialog.visible and modal.action=="svg","SVG uses user-selected path dialog")
	var svg_path:=destination.path_join("gui_metric_preview.svg")
	_pick(modal,svg_path)
	# Existing SVG contract is generated directly from a fresh source analysis.
	# JSON-decoding the report preserves numeric semantics but converts role
	# integer Variants into floats; Godot prints integral floats with a .0.
	var fresh:=M.analyze_source(original)
	expect(fresh.ok,"fresh source-based SVG recomputation")
	if not fresh.ok:quit(2);return
	var direct_svg:=M.svg_text(original.data,fresh.value)
	var decoded_svg:=M.svg_text(original.data,proof.value)
	var direct_bytes:=direct_svg.to_utf8_buffer()
	var decoded_bytes:=decoded_svg.to_utf8_buffer()
	var first_difference:=-1
	for i in mini(direct_bytes.size(),decoded_bytes.size()):
		if direct_bytes[i]!=decoded_bytes[i]:first_difference=i;break
	var predicted_decoded:=direct_svg.replace("home / 1 / 1 / 1 / 1","home / 1.0 / 1 / 1 / 1").replace("workshop / 1 / 1 / 1 / 1","workshop / 1.0 / 1 / 1 / 1")
	print("METRIC_UI_SVG_DIAGNOSTIC ",JSON.stringify({"fresh_planned_type":typeof(fresh.value.roles[0].planned),"decoded_planned_type":typeof(proof.value.roles[0].planned),"fresh_text":str(fresh.value.roles[0].planned),"decoded_text":str(proof.value.roles[0].planned),"first_differing_byte":first_difference,"fresh_sha256":M.digest(direct_bytes),"decoded_sha256":M.digest(decoded_bytes),"fresh_length":direct_bytes.size(),"decoded_length":decoded_bytes.size()}, "",true,true))
	expect(typeof(fresh.value.roles[0].planned)==TYPE_INT and typeof(proof.value.roles[0].planned)==TYPE_FLOAT,"fresh and JSON-decoded role numeric Variants differ")
	expect(decoded_svg==predicted_decoded and decoded_svg!=direct_svg and first_difference>=0,"decoded SVG differs solely at integral float labels; not source-generation contract")
	expect(FileAccess.file_exists(svg_path) and FileAccess.get_file_as_bytes(svg_path)==direct_bytes,"GUI saved SVG byte-identical to fresh source diagnostic generator")
	expect(M.read_source(V3).sha256==original.sha256,"demo source unchanged")
	modal.open_button.pressed.emit()
	await process_frame
	expect(modal.dialog.visible and modal.action=="open","local user-selected input dialog")
	_pick(modal,ProjectSettings.globalize_path(V1))
	expect(modal.report.schema=="wf.metric_site.result.v1" and modal.details.text.contains("v1: declared door"),"v1 remains honest design-only")
	var v1out:=destination.path_join("gui_v1.json")
	modal.report_button.pressed.emit()
	await process_frame
	expect(modal.dialog.visible and not modal.warning.visible,"v1 export continues without v3 raw-copy warning")
	_pick(modal,v1out)
	var v1source:=M.read_source(V1);var v1proof:=M.read_metric_report(v1out,v1source)
	expect(v1proof.ok and M.audit_source(v1source,v1proof.value).ok and not v1proof.value.has("source_document_base64"),"old v1 report replay and no new raw evidence")
	modal.open_button.pressed.emit()
	await process_frame
	_pick(modal,ProjectSettings.globalize_path(V2))
	expect(modal.report.schema=="wf.metric_site.result.v2" and modal.details.text.contains("Threshold-door") and modal.details.text.contains("not verified"),"v2 separate provenance shown without proof claim")
	modal.road_demo_button.pressed.emit()
	await process_frame
	expect(modal.report.schema=="wf.metric_site.result.v4" and modal.details.text.contains("Market lane north") and modal.details.text.contains("HOLD_DIFFERENT_LAYER") and modal.notice.text.contains("v4 JSON"),"v4 neutral source IDs and unresolved junctions in local GUI")
	expect(modal.preview.texture!=null,"v4 junction geometry rendered")
	if capture:
		await RenderingServer.frame_post_draw
		expect(_capture(destination.path_join("metric_audit_roads.png")),"real v4 road demo frame")
	modal.report_button.pressed.emit()
	await process_frame
	expect(modal.warning.visible and modal.warning.dialog_text.contains("v4 JSON report"),"v4 raw-source privacy warning required")
	modal.warning.get_ok_button().pressed.emit()
	await process_frame
	var v4out:=destination.path_join("gui_v4.json")
	_pick(modal,v4out)
	var v4source:=M.read_source(V4);var v4proof:=M.read_metric_report(v4out,v4source)
	expect(v4proof.ok and M.audit_source(v4source,v4proof.value,v4proof.get("raw_bytes",PackedByteArray())).ok,"v4 GUI exact source-backed report replay")
	modal.svg_button.pressed.emit()
	await process_frame
	var v4svg:=destination.path_join("gui_v4.svg")
	_pick(modal,v4svg)
	expect(FileAccess.file_exists(v4svg),"v4 GUI diagnostic SVG saved locally")

	var invalid_path:=destination.path_join("gui_invalid.json")
	var f:=FileAccess.open(invalid_path,FileAccess.WRITE)
	f.store_string("{}");f.close()
	modal.open_button.pressed.emit()
	await process_frame
	_pick(modal,invalid_path)
	expect(modal.report.is_empty() and modal.report_button.disabled and modal.svg_button.disabled and modal.preview.texture==null and modal.banner.text.contains("refused"),"malformed source clears stale report and preview")
	modal.demo_button.pressed.emit()
	expect(not modal.report.is_empty() and not modal.report_button.disabled,"demo button recovers valid local source")
	# Make and alter only our own synthetic test copy, not any original input.
	var stale_path:=destination.path_join("gui_stale_source.json")
	f=FileAccess.open(stale_path,FileAccess.WRITE)
	f.store_buffer(original.raw_bytes);f.close()
	modal.open_button.pressed.emit()
	await process_frame
	_pick(modal,stale_path)
	f=FileAccess.open(stale_path,FileAccess.READ_WRITE)
	f.seek_end();f.store_string(" ");f.close()
	var stale_output:=destination.path_join("stale_output.svg")
	modal.svg_button.pressed.emit()
	await process_frame
	_pick(modal,stale_output)
	expect(not FileAccess.file_exists(stale_output) and modal.report.is_empty() and modal.banner.text.contains("Source changed"),"source changed after load cannot be exported")
	modal.back_button.pressed.emit()
	await process_frame
	expect(not modal.visible and workbench.main_panel.visible and JSON.stringify(workbench.plan,"",true,true)==baseline,"back restores exact existing grid workbench plan")
	expect(M.read_source(V3).sha256==original.sha256,"fixture original unchanged after local workflow")
	# Delete only files created by this test when not asked to retain QA evidence.
	if owned:
		for file in [report_path,svg_path,v1out,v4out,v4svg,invalid_path,stale_path]:
			if FileAccess.file_exists(file):DirAccess.remove_absolute(file)
		DirAccess.remove_absolute(destination)
	print("METRIC_UI ",checks-failures,"/",checks,"; failures=",failures)
	workbench.queue_free()
	await process_frame
	quit(0 if failures==0 else 2)
