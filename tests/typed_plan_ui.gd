extends SceneTree
## Actual start scene and typed-plan desktop workflow; local file-dialog callbacks
## use explicitly created QA files, never an external/private user document.
const F=preload("res://core/forge.gd")
const T=preload("res://core/terrain.gd")
const P=preload("res://core/typed_plan.gd")
var checks:=0
var failures:=0

func expect(ok:bool,description:String):
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+description)

func finish():
	print("TYPED_PLAN_UI %d/%d; failures=%d"%[checks-failures,checks,failures]);quit(0 if failures==0 else 2)

func _initialize():call_deferred("_run")

func keypress(code:Key):
	var event:=InputEventKey.new();event.keycode=code;event.physical_keycode=code;event.pressed=true;root.push_input(event,true)
	event=InputEventKey.new();event.keycode=code;event.physical_keycode=code;event.pressed=false;root.push_input(event,true)

func keyboard_button(button:Button):
	button.grab_focus();await process_frame
	keypress(KEY_ENTER);await process_frame;await process_frame

func capture(path:String)->bool:
	var image:=root.get_texture().get_image()
	return image!=null and not image.is_empty() and image.save_png(path)==OK

func inside(parent:Control,child:Control)->bool:
	return child.is_visible_in_tree() and parent.get_global_rect().grow(.5).encloses(child.get_global_rect())

func fit(view)->bool:
	if not inside(view,view.header) or not inside(view,view.footer) or not inside(view,view.language_button):return false
	if view.fantasy_button.size.y>50 or view.orbital_button.size.y>50:return false
	for item in [view.rules_button,view.scenario_button,view.fantasy_button,view.orbital_button,view.calculate_button,view.save_button,view.status,view.notice]:
		if not inside(view,item):return false
	if view.report.is_empty():return inside(view,view.empty)
	var result=view.result_view
	if not inside(view,result.tabs) or not inside(view,result.summary_values[3]):return false
	var tree:Tree=result.resource_tree if result.tabs.current_tab==0 else result.work_tree
	var details:RichTextLabel=result.resource_details if result.tabs.current_tab==0 else result.work_details
	return inside(view,tree) and inside(view,details) and tree.size.y>=140 and tree.size.x>=tree.get_minimum_size().x

func log_fit(view,id:String):
	var result=view.result_view
	var tree:Tree=result.resource_tree if result.tabs.current_tab==0 else result.work_tree
	print("TYPED_UI_LAYOUT "+JSON.stringify({"id":id,"window":[root.size.x,root.size.y],"view":[view.size.x,view.size.y],"header":[view.header.size.x,view.header.size.y],"tree":[tree.size.x,tree.size.y],"footer_end":view.footer.get_global_rect().end.y}))

func cells(item:TreeItem,expected:Array)->bool:
	if item==null:return false
	for i in expected.size():
		if item.get_text(i)!=str(expected[i]):return false
	return true

func write_fixture(path:String,body:String)->bool:
	if FileAccess.file_exists(path):return false
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return false
	f.store_string(body);f.flush();return f.get_error()==OK

func select_file(view,button:Button,path:String,kind:String):
	button.pressed.emit();await process_frame;await process_frame
	expect(view.dialog.visible and view.dialog_kind==kind,"real embedded file picker "+kind)
	view.dialog.hide();view.dialog.file_selected.emit(path);await process_frame;await process_frame

func _run():
	var parent:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	if parent.is_empty():parent=ProjectSettings.globalize_path("user://")
	var dest:String=parent.path_join("typed-ui_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	expect(not DirAccess.dir_exists_absolute(dest) and DirAccess.make_dir_recursive_absolute(dest)==OK,"new isolated output directory")
	var actual:=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	var source_paths:=["res://examples/ruleset.fantasy.json","res://examples/typed-plan.fantasy.json","res://examples/ruleset.orbital.json","res://examples/typed-plan.orbital.json"]
	var source_hashes:Dictionary={}
	for path in source_paths:source_hashes[path]=FileAccess.get_sha256(path)
	var f_rules:=F.read_json(source_paths[0]);var f_scenario:=F.read_json(source_paths[1]);var o_rules:=F.read_json(source_paths[2]);var o_scenario:=F.read_json(source_paths[3])
	expect(f_rules.ok and f_scenario.ok and o_rules.ok and o_scenario.ok,"exact shipped pair files")
	if not (f_rules.ok and f_scenario.ok and o_rules.ok and o_scenario.ok):finish();return
	var f_expected:=P.solve(f_rules.value,f_scenario.value);var o_expected:=P.solve(o_rules.value,o_scenario.value)
	expect(f_expected.ok and o_expected.ok,"accepted exact core returns both results")
	if not (f_expected.ok and o_expected.ok):finish();return
	root.size=Vector2i(1140,760)
	var primary:String=ProjectSettings.get_setting("application/run/main_scene")
	expect(primary=="res://ui/start.tscn","real application start scene")
	var packed:PackedScene=load(primary);var start=packed.instantiate();root.add_child(start)
	await process_frame;await process_frame
	expect(start.home.visible and start.cards.size()==3 and not is_instance_valid(start.typed_view) and not is_instance_valid(start.workbench),"secondary action does not load any workspace at startup")
	expect(inside(start.home,start.typed_button) and inside(start.home,start.footer_label) and not start.home_scroll.get_v_scroll_bar().visible,"new Home secondary action and original footer fit")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("typed_home_ru.png")),"actual Home RU")
	await keyboard_button(start.typed_button)
	expect(is_instance_valid(start.typed_view) and not start.home.visible and not is_instance_valid(start.workbench),"real keyboard entry is lazy and independent")
	if not is_instance_valid(start.typed_view):finish();return
	var view=start.typed_view;var rv=view.result_view
	expect(view.visible and view.fantasy_button.has_focus() and view.report.is_empty() and view.calculate_button.disabled and view.save_button.disabled,"empty screen and correct initial focus")
	expect(view.status.text=="Выбери входные данные" and view.footer.text.contains("не моделируются") and fit(view),"empty Russian screen and honest scope fit")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("typed_empty_ru.png")),"actual empty RU")
	await keyboard_button(view.fantasy_button)
	expect(view.demo=="fantasy" and view.state=="ready" and not view.calculate_button.disabled and view.save_button.disabled and view.report.is_empty(),"built-in pair validated but not solved")
	expect(view.rules_name.text=="ruleset.fantasy.json" and view.scenario_name.text=="typed-plan.fantasy.json","actual selected filenames visible")
	await keyboard_button(view.calculate_button)
	expect(view.state=="result" and T.json_text(view.report)==T.json_text(f_expected.value) and P.audit(f_rules.value,f_scenario.value,view.report).ok,"fantasy exact audited result")
	expect(view.status.text.contains("HOLD") and not view.save_button.disabled and rv.visible and not view.empty.visible,"valid HOLD distinguished from refusal and report can be saved")
	expect(rv.summary_values[0].text=="2" and rv.summary_values[1].text=="4" and rv.summary_values[2].text=="1" and rv.summary_values[3].text=="85 / 120 мин","fantasy separate summary types and elapsed")
	expect(cells(rv.resource_items.get("cloth"),["Ткань","г",0,2000,1800,200,0]),"visible fantasy cloth balance")
	expect(cells(rv.resource_items.get("tool_mass_view"),["Масса инструментов (справка)","г",0,400,0,400,0]),"visible representation deficit, no production")
	expect(cells(rv.resource_items.get("repair_request"),["Заявки на ремонт","шт.","—",3,1,2,"—"]),"visible service request ledger")
	expect(cells(rv.resource_items.get("craft_work"),["Рабочее время","раб.-мин",90,"—",75,"—",15]),"visible worker capacity, no mixed units")
	expect(rv.resource_details.text.contains("cloth") and rv.resource_details.text.contains("1800 г") and rv.resource_details.text.contains("200 г"),"selected shortage has exact full ledger details")
	expect(fit(view),"fantasy RU resource layout fits")
	log_fit(view,"fantasy_resources_ru")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("typed_fantasy_resources_ru.png")),"actual fantasy resource result")
	rv.tabs.current_tab=1;await process_frame;await process_frame
	expect(cells(rv.work_items.get("wool_source"),["Поступление шерсти","1 / 2",1,"10 мин","Лимит внешнего учёта"]),"visible finite source limit")
	expect(cells(rv.work_items.get("weave"),["Ткачество","2 / 3",1,"40 мин","Не хватает сырья"]),"visible whole-batch stock limit")
	expect(cells(rv.work_items.get("tool_mass_display"),["Пересчёт массы (справка)","0 / 1",1,"0 мин","Только справка, не производство"]),"visible representation HOLD")
	expect(cells(rv.work_items.get("repair"),["Ремонт","1 / 3",2,"30 мин","Не хватает времени +1"]),"visible service tasks separate")
	expect(rv.work_items.get("cart_cargo_flow").get_text(4)=="Не моделируется","flow is not fabricated")
	var repair:TreeItem=rv.work_items.get("repair");repair.select(0)
	rv._selected(rv.work_tree,rv.work_details)
	expect(rv.work_details.text.contains("HOLD_CAPACITY") and rv.work_details.text.contains("45 раб.-мин") and rv.work_details.text.contains("HOLD_ELAPSED_BUDGET"),"full exact limit details remain available")
	expect(fit(view),"fantasy RU operation layout fits")
	log_fit(view,"fantasy_work_ru")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("typed_fantasy_work_ru.png")),"actual fantasy work result")
	var frozen:String=T.json_text(view.report)
	view.save_button.pressed.emit();await process_frame
	expect(view.dialog.visible and view.dialog.file_mode==FileDialog.FILE_MODE_SAVE_FILE and view.dialog_kind=="save","actual local save chooser")
	view.dialog.get_cancel_button().pressed.emit();await process_frame;await process_frame
	expect(not view.dialog.visible and view.dialog_kind.is_empty() and T.json_text(view.report)==frozen and view.save_button.has_focus(),"save cancel preserves report and focus")
	var fantasy_path:=dest.path_join("fantasy.json")
	await select_file(view,view.save_button,fantasy_path,"save")
	expect(view.state=="saved" and FileAccess.get_file_as_string(fantasy_path)==T.json_text(f_expected.value),"saved fantasy exact CLI serialization")
	var first_hash:=FileAccess.get_sha256(fantasy_path)
	await select_file(view,view.save_button,fantasy_path,"save")
	expect(view.state=="save_refused" and FileAccess.get_sha256(fantasy_path)==first_hash and T.json_text(view.report)==frozen and not view.save_button.disabled,"existing destination refused; validated report retained")
	view.language_button.pressed.emit();await process_frame;await process_frame
	expect(not view.ru and T.json_text(view.report)==frozen and rv.tabs.current_tab==1 and rv.summary_values[3].text=="85 / 120 min","English switch preserves report and selected tab")
	root.size=Vector2i(1280,720);await process_frame;await process_frame
	await keyboard_button(view.orbital_button)
	expect(view.demo=="orbital" and view.state=="ready" and view.report.is_empty() and rv.resource_items.is_empty() and rv.work_items.is_empty() and view.save_button.disabled,"changing pair invalidates stale report and all visible rows")
	await keyboard_button(view.calculate_button)
	expect(T.json_text(view.report)==T.json_text(o_expected.value) and view.status.text.contains("HOLD"),"orbital exact audited HOLD result")
	rv.tabs.current_tab=0;await process_frame;await process_frame
	expect(rv.summary_values[0].text=="2" and rv.summary_values[2].text=="1" and rv.summary_values[3].text=="90 / 90 min","orbital distinct count and time")
	expect(cells(rv.resource_items.get("oxygen_buffer"),["Oxygen buffer","g",0,2500,2000,500,0]),"visible orbital mass balance")
	expect(cells(rv.resource_items.get("water_volume"),["Water volume","ml",4000,2000,2000,0,2000]),"visible orbital volume ledger separate")
	expect(cells(rv.resource_items.get("water_mass_view"),["Water mass (reference)","g",0,2000,0,2000,0]),"visible orbital representation deficit")
	expect(cells(rv.resource_items.get("dock_request"),["Dock requests","each","—",4,2,2,"—"]),"visible orbital requests")
	expect(cells(rv.resource_items.get("dock_slot"),["Dock slot time","slot_min",60,"—",40,"—",20]),"visible slot capacity")
	expect(rv.resource_items.get("battery_energy").get_text(1)=="J" and rv.resource_items.get("battery_energy").get_text(2)=="14400","energy kept separate")
	expect(fit(view),"orbital EN resource layout fits landscape")
	log_fit(view,"orbital_resources_en")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("typed_orbital_resources_en.png")),"actual orbital EN resources")
	rv.tabs.current_tab=1;await process_frame;await process_frame
	expect(rv.work_items.get("dock").get_text(1)=="2 / 4" and rv.work_items.get("dock").get_text(2)=="2" and rv.work_items.get("supply_flow").get_text(4)=="Not modeled","orbital tasks and unmodeled flow shown")
	expect(fit(view),"orbital EN operation layout fits landscape")
	log_fit(view,"orbital_work_en")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("typed_orbital_work_en.png")),"actual orbital EN work")
	var orbital_path:=dest.path_join("orbital.json")
	await select_file(view,view.save_button,orbital_path,"save")
	expect(view.state=="saved" and FileAccess.get_file_as_string(orbital_path)==T.json_text(o_expected.value),"saved orbital exact CLI serialization")
	root.size=Vector2i(1000,700);await process_frame;await process_frame
	expect(fit(view),"modest narrow EN layout fits with detail scroll")
	log_fit(view,"narrow_en")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("typed_narrow_en.png")),"actual narrow EN")
	var local_rules:=dest.path_join("local.rules.json");var local_scenario:=dest.path_join("local.scenario.json");var bad:=dest.path_join("bad.json")
	expect(write_fixture(local_rules,T.json_text(f_rules.value)) and write_fixture(local_scenario,T.json_text(f_scenario.value)) and write_fixture(bad,"{ invalid"),"explicit local fixtures")
	frozen=T.json_text(view.report);var rules_before:String=view.rules_path
	view.rules_button.pressed.emit();await process_frame
	expect(view.dialog.visible and view.dialog.file_mode==FileDialog.FILE_MODE_OPEN_FILE,"actual local input chooser")
	view.dialog.get_cancel_button().pressed.emit();await process_frame;await process_frame
	expect(view.rules_path==rules_before and T.json_text(view.report)==frozen and view.rules_button.has_focus(),"input cancel preserves selection report and focus")
	await select_file(view,view.rules_button,local_rules,"rules")
	expect(view.state=="refused" and view.report.is_empty() and view.calculate_button.disabled and view.save_button.disabled and not rv.visible and view.status.text.contains("refused"),"mismatched selection refuses instead of stale HOLD")
	await select_file(view,view.scenario_button,bad,"scenario")
	expect(view.state=="refused" and view.notice.text.contains("JSON line") and view.report.is_empty(),"malformed local JSON refused")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("typed_refused_en.png")),"actual refusal, not HOLD")
	await select_file(view,view.scenario_button,local_scenario,"scenario")
	expect(view.state=="ready" and view.demo.is_empty() and view.report.is_empty(),"custom valid pair ready only")
	await keyboard_button(view.calculate_button)
	expect(T.json_text(view.report)==T.json_text(f_expected.value) and rv.resource_items.get("cloth").get_text(0)=="cloth","custom pair exact with unmodified author IDs")
	var modified:Dictionary=f_scenario.value.duplicate(true)
	modified.opening[0].amount=0
	modified.stock_demands[1].amount=900;modified.stock_demands[1].unit="g"
	modified.stock_demands[2].amount=0;modified.stock_demands[3].amount=0;modified.stock_demands[4].amount=0;modified.service_demands[0].amount=1
	for i in modified.processes.size():
		modified.processes[i].planned_batches=0 if i==2 else 1
		modified.processes[i].batch_limit=0 if i==2 else 1
	modified.services[0].planned_tasks=1
	# Explicit QA edit to our own generated test fixture, not a source file.
	var changed_file:=FileAccess.open(local_scenario,FileAccess.WRITE)
	expect(changed_file!=null,"QA fixture may be changed explicitly")
	if changed_file==null:finish();return
	changed_file.store_string(T.json_text(modified));changed_file.close()
	view.save_button.pressed.emit();await process_frame;await process_frame
	expect(view.state=="changed" and view.report.is_empty() and not view.dialog.visible and view.save_button.disabled and rv.resource_items.is_empty(),"external canonical change invalidates old result before save")
	await keyboard_button(view.calculate_button)
	expect(view.report.status=="PASS_DESIGN_ONLY" and view.status.text=="No marked limits · Design only" and not view.report.physical_or_service_authority,"custom complete plan honest design-only PASS")
	expect(rv.summary_values[0].text=="0" and rv.summary_values[1].text=="0" and rv.summary_values[2].text=="0" and rv.summary_values[3].text=="65 / 120 min","pass actual totals and zero shortages")
	expect(rv.work_items.get("tool_mass_display").get_text(4)=="Not planned","zero planned process not shown as produced")
	rv.tabs.current_tab=0;await process_frame;await process_frame
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("typed_complete_en.png")),"actual design-only PASS")
	frozen=T.json_text(view.report)
	await keyboard_button(view.home_button)
	expect(start.home.visible and start.typed_button.has_focus() and not start.ru and not view.visible and start.typed_button.text=="Resources & work","return to Home restores locale and focus")
	root.size=Vector2i(1140,760);await process_frame;await process_frame
	start.world_button.pressed.emit();await process_frame;await process_frame
	var wb=start.workbench;var studio=wb.world_studio;var guide=studio.guide
	expect(studio.visible and studio.source.is_empty() and studio.author_doc.is_empty(),"existing World Studio still opens empty")
	guide.demo_menu.show_popup();await process_frame
	guide.demo_menu.get_popup().hide();guide.demo_menu.get_popup().id_pressed.emit(0);await process_frame
	expect(guide.confirm.visible and studio.author_doc.is_empty(),"original preview/approval still required")
	guide.confirm.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(studio.author_ready(),"real accepted original World Studio example")
	var world_pin:=T.json_text({"source":studio.source,"author":studio.author_doc,"result":studio.author_result,"layout":wb.plan})
	studio.back_button.pressed.emit();await process_frame;wb.home_button.pressed.emit();await process_frame
	await keyboard_button(start.typed_button)
	expect(view.visible and T.json_text(view.report)==frozen and start.typed_view==view,"lazy typed workspace resumes without recalculation")
	await keyboard_button(view.home_button)
	start.world_button.pressed.emit();await process_frame;await process_frame
	expect(start.workbench==wb and studio.author_ready() and T.json_text({"source":studio.source,"author":studio.author_doc,"result":studio.author_result,"layout":wb.plan})==world_pin,"typed workflow preserves existing exact accepted world and settlement layout")
	expect(FileAccess.get_sha256(fantasy_path)==first_hash and FileAccess.get_file_as_string(orbital_path)==T.json_text(o_expected.value),"saved results unchanged by later actions")
	var intact:=true
	for path in source_paths:intact=intact and FileAccess.get_sha256(path)==source_hashes[path]
	expect(intact,"all original pair files unchanged")
	start.queue_free();await process_frame;await process_frame
	finish()
