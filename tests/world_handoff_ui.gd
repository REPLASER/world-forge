extends SceneTree
## Guided results and actual export/validation entry points, not mock reports.
const F=preload("res://core/forge.gd")
const W=preload("res://core/studio.gd")
const D=preload("res://core/adoption.gd")
const T=preload("res://core/terrain.gd")
const H=preload("res://ui/design_handoff.gd")
const THEME=preload("res://ui/studio_theme.gd")
var checks:=0
var failures:=0
var actual:=false
var dest:=""
func _initialize():call_deferred("_run")
func expect(ok:bool,label:String):
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+label)
func finish():
	print("WORLD_HANDOFF_UI %d/%d; failures=%d"%[checks-failures,checks,failures])
	quit(0 if failures==0 else 2)
func pin(studio)->String:
	return T.json_text({"source":studio.source,"result":studio.result,"author":studio.author_doc,"adopted":studio.author_result,"dirty":studio.dirty})
func capture(name:String)->bool:
	var im:=root.get_texture().get_image()
	return im!=null and not im.is_empty() and im.save_png(dest.path_join(name))==OK
func take(name:String):
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(name),"native frame "+name)
func click(control:Control):
	var at:=control.get_global_rect().get_center()
	for pressed in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=at;event.global_position=at;event.button_index=MOUSE_BUTTON_LEFT;event.pressed=pressed
		event.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(event,true)
func key(code:Key):
	for pressed in [true,false]:
		var event:=InputEventKey.new();event.keycode=code;event.pressed=pressed;root.push_input(event,true)
func contained(parent:Control,item:Control)->bool:
	var a:=parent.get_global_rect();var b:=item.get_global_rect()
	return b.position.x>=a.position.x-.5 and b.position.y>=a.position.y-.5 and b.end.x<=a.end.x+.5 and b.end.y<=a.end.y+.5 and item.is_visible_in_tree()
func card_values(studio)->Array:
	var values:Array=[]
	for label in studio.guide.metric_values:values.append(label.text)
	return values
func card_fit(studio)->bool:
	var row:HBoxContainer=studio.guide.metrics_row
	if not contained(studio,row) or row.size.y>52:return false
	for i in 4:
		var card:Control=row.get_child(i);var caption:Label=studio.guide.metric_captions[i];var value:Label=studio.guide.metric_values[i]
		if not contained(row,card) or not contained(card,caption) or not contained(card,value) or not card.tooltip_text.contains(value.text):return false
		if caption.get_theme_font("font").get_string_size(caption.text,HORIZONTAL_ALIGNMENT_LEFT,-1,caption.get_theme_font_size("font_size")).x>caption.size.x+.5:return false
		if value.get_theme_font("font").get_string_size(value.text,HORIZONTAL_ALIGNMENT_LEFT,-1,value.get_theme_font_size("font_size")).x>value.size.x+.5:return false
	return true
func fit(studio)->bool:
	var cards:bool=studio.guide.metrics_row.visible
	var budget:bool=card_fit(studio) and studio.preview.size.y>=371 and studio.details.size.y>=52 if cards else studio.preview.size.y>=335 and studio.details.size.y>=106
	return contained(studio,studio.guide.project_export) and contained(studio,studio.validate_button) and contained(studio,studio.preview) and contained(studio,studio.details) and contained(studio,studio.status) and contained(studio,studio.notice) and not studio.guide_refs.scroll.visible and budget
func metric(studio,label:String):
	print("HANDOFF_LAYOUT "+JSON.stringify({"state":label,"window":str(root.size),"logical":str(studio.size),"map_panel":str(studio.preview.size),"details":studio.details.size.y,"metrics_visible":studio.guide.metrics_row.visible,"metrics_height":studio.guide.metrics_row.size.y,"metric_values":card_values(studio),"card_fit":card_fit(studio) if studio.guide.metrics_row.visible else true,"fit":fit(studio)}))
func exact_files(path:String,expected:Dictionary)->bool:
	var actual_names:Array=[]
	for n in DirAccess.get_files_at(path):actual_names.append(n)
	for sub in DirAccess.get_directories_at(path):
		for n in DirAccess.get_files_at(path.path_join(sub)):actual_names.append(sub+"/"+n)
		if not DirAccess.get_directories_at(path.path_join(sub)).is_empty():return false
	var names:Array=expected.keys();names.sort();actual_names.sort()
	if names!=actual_names:return false
	for n in names:
		if FileAccess.get_file_as_bytes(path.path_join(n))!=expected[n]:return false
	return true

func _run():
	var parent:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	if parent.is_empty():parent=ProjectSettings.globalize_path("user://")
	dest=parent.path_join("world-handoff_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	expect(not DirAccess.dir_exists_absolute(dest) and DirAccess.make_dir_recursive_absolute(dest)==OK,"new scoped evidence folder")
	actual=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1";root.size=Vector2i(1140,760)
	var scene:PackedScene=load(ProjectSettings.get_setting("application/run/main_scene"))
	var start=scene.instantiate();root.add_child(start);await process_frame;await process_frame
	start.world_button.pressed.emit();await process_frame;await process_frame
	var studio=start.workbench.world_studio;var g=studio.guide
	expect(studio.guided_mode and not studio.author_ready() and H.snapshot(studio.author_result).is_empty(),"empty guided starting point")
	expect(studio.validate_button.text=="Проверить карту" and studio.validate_button.disabled and g.project_export.disabled,"empty does not offer accepted export")
	expect(not g.metrics_row.visible and H.metric_cards({},true).is_empty(),"empty world has no accepted metric strip")
	g.form.select(1);g.form.item_selected.emit(1);g.algorithm.select(0);g.algorithm.item_selected.emit(0);await process_frame
	click(g.generate);await process_frame;await process_frame
	expect(studio.stage_key()=="terrain" and not studio.author_ready() and studio.validate_button.text=="Проверить карту","draft is separate from accepted design")
	var cp:=pin(studio);var candidate:=W.prepare(studio.source)
	expect(candidate.ok and candidate.files.size()==10,"actual draft map prepare result 10 files")
	click(studio.export_button);await process_frame
	expect(studio.dialog.visible and studio.action=="export","actual draft export chooser")
	var candidate_dir:=dest.path_join("candidate")
	studio.dialog.hide();studio.dialog.file_selected.emit(candidate_dir);await process_frame
	expect(exact_files(candidate_dir,candidate.files) and pin(studio)==cp and studio.status.text.contains("OBJ") and studio.status.text.contains("SVG"),"actual draft export exact and plainly described")
	click(studio.validate_button);await process_frame
	expect(studio.dialog.visible and studio.action=="validate","draft validator actual action")
	studio.dialog.hide();studio.dialog.dir_selected.emit(candidate_dir);await process_frame
	expect(studio.status.text.contains("10 файлов") and pin(studio)==cp,"draft checks exact source; no adoption")
	click(g.steps[3]);await process_frame
	expect(studio.banner.text.contains("экономика ещё не рассчитана") and g.profile.theme_type_variation=="PrimaryButton" and g.project_export.disabled and not g.metrics_row.visible and fit(studio),"unaccepted Economy shows next action, no accepted export")
	metric(studio,"unaccepted_ru");await take("handoff_unaccepted_ru.png")
	g.demo_menu.get_popup().id_pressed.emit(0);await process_frame
	expect(g.confirm.visible and pin(studio)==cp and not studio.author_ready(),"sample still explicit confirmation")
	g.confirm.get_ok_button().pressed.emit();await process_frame;await process_frame
	var data:=H.snapshot(studio.author_result)
	expect(studio.author_ready() and data.sites==3 and data.plans==3 and data.buildings==22 and data.placements==22 and data.files==13,"actual open design 3 plans/22 planned and placement rows/13 export files")
	expect(data.held and data.atlas_status=="HOLD" and data.bundle_status=="HOLD" and not data.regional_complete and data.all_local_plans,"accepted is not complete")
	expect(data.enabled==1 and data.disabled==0 and data.routes.size()==1 and data.routes[0].id=="supply" and data.routes[0].enabled and data.routes[0].used==60 and data.routes[0].configured==60,"actual enabled supply usage")
	expect(data.unmet==60 and data.shortages.size()==1 and data.shortages[0].site=="camp" and data.shortages[0].resource=="filtered_water" and data.shortages[0].unmet==60,"isolated camp actual shortage")
	expect(data.atlas_holds==2 and data.placement_holds==0 and data.reasons.size()==2,"actual atlas/placement limits")
	expect(g.balance.theme_type_variation=="PrimaryButton" and not g.project_export.disabled and studio.validate_button.text=="Проверить проект","HOLD balance next action and allowed export")
	expect(studio.banner.text.contains("HOLD") and studio.details.text.begins_with("supply: 60 из 60 г (включён)") and studio.details.text.contains("Результат: планы 3/3") and studio.details.text.contains("supply: 60 из 60 г (включён)") and studio.details.text.contains("camp / filtered_water: не хватает 60 г") and studio.details.text.contains("ATLAS_SITE_UNBOUND") and studio.details.text.contains("PROJECT_REGIONAL_UNMET") and fit(studio),"actual Russian visible summary and full exact reasons")
	var open_pin:=pin(studio)
	expect(g.metrics_row.visible and card_values(studio)==["3/3","22","1/1","60 г"] and card_fit(studio),"actual four visible Russian design metrics fit and have full tooltips")
	expect(g.metric_captions[0].text=="Планы поселений" and g.metric_captions[1].text=="Здания по плану" and g.metric_captions[2].text=="Маршруты вкл." and g.metric_captions[3].text=="Суммарный дефицит" and g.metric_values[3].get_theme_color("font_color")==Color("#f2a66d"),"localized metric roles and nonzero unmet attention")
	metric(studio,"open_ru");await take("handoff_open_ru.png")
	# Presentation-only controls; never claim these synthetic values are model results.
	var no_routes:=data.duplicate(true);no_routes.enabled=0;no_routes.disabled=0;no_routes.routes=[]
	g._refresh_metrics(no_routes,true);await process_frame;await process_frame
	expect(card_values(studio)[2]=="—" and g.metric_captions[2].text=="Нет маршрутов" and g.metrics_row.get_child(2).tooltip_text.contains("нет явно заданных") and card_fit(studio) and pin(studio)==open_pin,"zero route denominator is explicitly unavailable, not 0/0")
	var large:=data.duplicate(true);large.unmet=987654321123456;large.buildings=1234567890
	g._refresh_metrics(large,true);await process_frame;await process_frame
	expect(card_values(studio)[1]=="1234567890" and card_values(studio)[3]=="987654321123456 г" and g.metrics_row.get_child(3).tooltip_text.contains("987654321123456 г") and g.metrics_row.size.y<=52 and contained(studio,studio.preview) and pin(studio)==open_pin,"large display numbers keep literal values and exact tooltips without growing the row")
	g.refresh();await process_frame;await process_frame
	expect(card_values(studio)==["3/3","22","1/1","60 г"] and card_fit(studio) and pin(studio)==open_pin,"actual metrics restore after presentation control")
	click(g.project_export);await process_frame;await process_frame
	var prompt:String=studio.privacy_review_body.get_parsed_text()
	expect(studio.privacy.visible and studio.privacy_kind=="author_export" and studio.privacy.title=="Результат и локальный экспорт" and prompt.contains("13 файлов JSON/CSV") and prompt.contains("terrain.obj") and prompt.contains("TSCN") and prompt.contains("bundle/world.json") and prompt.contains("CLI scene") and prompt.contains("Новая папка, без перезаписи") and pin(studio)==open_pin,"review actual scope and consent without writes")
	expect(studio.privacy.size.x<=studio.size.x and studio.privacy.size.y<=studio.size.y and studio.privacy_review_body.visible and not studio.privacy.get_label().visible and studio.privacy_review_body.get_parsed_text()==H.export_prompt(data,true) and studio.privacy_review_body.get_content_height()<=studio.privacy_review_body.size.y,"visible full review body fits logical view")
	print("HANDOFF_MODAL "+JSON.stringify({"state":"review_ru","window":str(studio.privacy.size),"body":str(studio.privacy_review_body.size),"content_height":studio.privacy_review_body.get_content_height(),"position":str(studio.privacy.position)}))
	expect(prompt.begins_with("Результат\n") and prompt.contains("\n\nФайлы\n") and prompt.contains("\n\nОграничения и приватность\n") and studio.privacy.theme==studio.privacy_review_theme and studio.privacy.theme.get_stylebox("panel","AcceptDialog").bg_color==THEME.BG and studio.privacy.get_ok_button().theme_type_variation=="PrimaryButton","three actual review sections and scoped theme")
	# Presentation-only overflow and literal authored text controls.
	var long_text:String=(prompt+"\n").repeat(10)+"[b]author literal[/b]"
	studio._fill_privacy_review([{"title":"Test","body":long_text}]);await process_frame;await process_frame
	expect(studio.privacy_review_body.get_parsed_text()=="Test\n"+long_text and studio.privacy_review_body.get_content_height()>studio.privacy_review_body.size.y and studio.privacy_review_body.get_v_scroll_bar().visible and studio.privacy.size.y<=studio.size.y and pin(studio)==open_pin,"overflow scrolls; literal bracketed author text is not markup")
	studio._fill_privacy_review(H.export_sections(data,true));studio.privacy_review_body.scroll_to_line(0);await process_frame;await process_frame
	expect(studio.privacy_review_body.get_parsed_text()==H.export_prompt(data,true) and not studio.privacy_review_body.get_v_scroll_bar().visible,"full actual styled prompt restored without a scrollbar")
	await take("handoff_review_ru.png")
	key(KEY_ESCAPE);await process_frame
	expect(not studio.privacy.visible and not studio.dialog.visible and studio.privacy_kind.is_empty() and pin(studio)==open_pin and studio.status.text.contains("отменено"),"actual Escape cancel retains accepted data")
	click(g.project_export);await process_frame
	studio.privacy.get_ok_button().pressed.emit();await process_frame
	expect(studio.dialog.visible and studio.action=="author_export" and pin(studio)==open_pin,"confirm opens original new-folder chooser")
	studio.dialog.hide();studio.dialog.canceled.emit();await process_frame
	expect(studio.action.is_empty() and studio.confirmed_author_sha.is_empty() and pin(studio)==open_pin,"cancel chooser retains accepted data and clears confirmation")
	click(g.project_export);await process_frame
	studio.privacy_pin="stale-test";studio.privacy.get_ok_button().pressed.emit();await process_frame
	expect(not studio.dialog.visible and studio.status.text.contains("устарело") and pin(studio)==open_pin,"stale confirmation refuses export")
	studio.author_menu.get_popup().id_pressed.emit(8);await process_frame
	expect(studio.privacy.visible and studio.privacy_kind=="author_save" and studio.privacy.get_label().visible and not studio.privacy_review_body.visible and studio.privacy.dialog_text.contains("JSON") and studio.privacy.theme==null and studio.privacy.get_ok_button().theme_type_variation=="" and pin(studio)==open_pin,"existing author-save confirmation restores its visible original text")
	key(KEY_ESCAPE);await process_frame
	expect(not studio.privacy.visible and studio.privacy_kind.is_empty() and pin(studio)==open_pin,"existing author-save cancel unchanged")
	click(g.project_export);await process_frame;studio.privacy.get_ok_button().pressed.emit();await process_frame
	var open_dir:=dest.path_join("accepted_open")
	var open_bytes:=D.prepare(studio.source,studio.author_doc)
	expect(open_bytes.ok and open_bytes.files.size()==13 and studio.action=="author_export","actual canonical accepted folder prepared for comparison")
	studio.dialog.hide();studio.dialog.file_selected.emit(open_dir);await process_frame
	expect(exact_files(open_dir,open_bytes.files) and pin(studio)==open_pin and studio.status.text.contains("13 файлов"),"actual accepted 13 files exact")
	expect(studio.details.text.begins_with("Локальные планы:") and studio.details.text.contains("bundle/site_camp.json ("+str(2.0)+" м/клетка)") and studio.details.text.contains("bundle/site_spring.json") and studio.details.text.contains("bundle/site_station.json") and studio.details.text.contains("Открыть проект → План поселения (.json) → Экспорт 3D") and studio.details.text.contains("bundle/world.json"),"actual saved plan names and exact manual handoff")
	metric(studio,"saved_ru");await take("handoff_saved_ru.png")
	var fine:=data.duplicate(true)
	fine.local_plans[0].cell_mm=1251
	var fine_text:String="\n".join(H.local_plan_help(fine,true))
	expect(fine_text.contains("1.251") and fine_text.contains("0,5 м") and fine_text.contains("CLI scene") and pin(studio)==open_pin,"view-only fine-scale display control warns rather than rounding or modifying source")
	# Wrong folder and new-folder overwrite guard, using actual existing callbacks.
	click(studio.validate_button);await process_frame
	expect(studio.dialog.visible and studio.action=="author_validate","contextual accepted validator actual action")
	studio.dialog.hide();studio.dialog.dir_selected.emit(candidate_dir);await process_frame
	expect(studio.status.text.contains("Отказ") and pin(studio)==open_pin,"draft folder cannot masquerade as accepted")
	click(studio.validate_button);await process_frame
	studio.dialog.hide();studio.dialog.dir_selected.emit(open_dir);await process_frame
	expect(studio.status.text.contains("13 файлов") and studio.status.text.contains("HOLD") and pin(studio)==open_pin,"actual accepted exact replay remains HOLD")
	click(g.project_export);await process_frame;studio.privacy.get_ok_button().pressed.emit();await process_frame
	studio.dialog.hide();studio.dialog.file_selected.emit(open_dir);await process_frame
	expect(studio.status.text.contains("Отказ") and exact_files(open_dir,open_bytes.files) and pin(studio)==open_pin and studio.details.text.begins_with("supply:") and studio.details.text.contains("Результат:"),"existing folder refused, old bytes exact, stale post-save text cleared")
	root.size=Vector2i(1280,720);studio.language_button.pressed.emit();await process_frame;await process_frame
	expect(studio.banner.text.contains("Accepted design") and studio.validate_button.text=="Validate design" and pin(studio)==open_pin and card_values(studio)==["3/3","22","1/1","60 g"] and fit(studio),"English landscape retains accepted source and controls")
	# Existing advanced demo path remains explicit, no new automatic mode.
	studio.author_menu.get_popup().id_pressed.emit(3);await process_frame
	expect(g.confirm.visible and pin(studio)==open_pin,"closed sample requires confirmation")
	g.confirm.get_ok_button().pressed.emit();await process_frame;await process_frame
	data=H.snapshot(studio.author_result)
	expect(studio.author_ready() and data.plans==3 and data.buildings==22 and data.placements==22 and data.files==13 and data.held,"closed design still 3 plans/22 rows, HOLD")
	expect(data.enabled==0 and data.disabled==1 and data.routes.size()==1 and data.routes[0].id=="supply" and not data.routes[0].enabled and data.routes[0].used==0 and data.routes[0].configured==60 and data.unmet==60,"actual disabled supply 0/60; same isolated demand")
	expect(studio.details.text.contains("Routes: 0 enabled / 1 disabled") and studio.details.text.contains("supply: 0 of 60 g (disabled)") and studio.details.text.contains("camp / filtered_water: unmet 60 g") and studio.banner.text.contains("HOLD") and fit(studio),"actual readable English closed result")
	var closed_pin:=pin(studio)
	expect(g.metrics_row.visible and card_values(studio)==["3/3","22","0/1","60 g"] and card_fit(studio) and g.metric_values[2].get_theme_color("font_color")==Color("#f2a66d") and g.metric_captions[2].text=="Routes enabled","actual disabled-route distinction and English metrics fit")
	metric(studio,"closed_en");await take("handoff_closed_en.png")
	click(g.project_export);await process_frame
	var en_prompt:String=studio.privacy_review_body.get_parsed_text()
	expect(studio.privacy.visible and studio.privacy_review_body.visible and not studio.privacy.get_label().visible and en_prompt==H.export_prompt(data,false) and en_prompt.begins_with("Result\n") and en_prompt.contains("\n\nFiles\n") and en_prompt.contains("\n\nLimitations & privacy\n") and en_prompt.contains("13 JSON/CSV files") and en_prompt.contains("0 of 60 g (disabled)") and en_prompt.contains("Placement elevation Y is unverified") and studio.privacy_review_body.get_content_height()<=studio.privacy_review_body.size.y and studio.privacy.size.y<=studio.size.y and pin(studio)==closed_pin,"full visible English scope reflects disabled branch and unknown Y")
	print("HANDOFF_MODAL "+JSON.stringify({"state":"review_en","window":str(studio.privacy.size),"body":str(studio.privacy_review_body.size),"content_height":studio.privacy_review_body.get_content_height(),"position":str(studio.privacy.position)}))
	await take("handoff_review_en.png")
	studio.privacy.get_ok_button().pressed.emit();await process_frame
	var closed_dir:=dest.path_join("accepted_closed");var closed_bytes:=D.prepare(studio.source,studio.author_doc)
	expect(closed_bytes.ok and studio.action=="author_export","closed actual writer available")
	studio.dialog.hide();studio.dialog.file_selected.emit(closed_dir);await process_frame
	expect(exact_files(closed_dir,closed_bytes.files) and exact_files(open_dir,open_bytes.files) and pin(studio)==closed_pin and studio.status.text.contains("13 files"),"closed actual folder exact and prior open untouched")
	click(studio.validate_button);await process_frame
	studio.dialog.hide();studio.dialog.dir_selected.emit(closed_dir);await process_frame
	expect(studio.status.text.contains("13 files") and studio.status.text.contains("HOLD") and pin(studio)==closed_pin,"closed accepted exact replay")
	await take("handoff_validated_en.png")
	click(g.steps[0]);await process_frame
	expect(studio.validate_button.text=="Validate draft" and pin(studio)==closed_pin and not g.metrics_row.visible and studio.details.size.y>=106,"accepted source can still validate separate candidate geometry; metrics hidden on terrain")
	click(studio.validate_button);await process_frame
	expect(studio.action=="validate","draft validation remains explicit")
	studio.dialog.hide();studio.dialog.canceled.emit();await process_frame
	expect(pin(studio)==closed_pin and studio.status.text.contains("cancelled") and exact_files(candidate_dir,candidate.files),"cancel unrelated draft validation preserves all files and accepted data")
	start.queue_free();await process_frame;await process_frame
	finish()
