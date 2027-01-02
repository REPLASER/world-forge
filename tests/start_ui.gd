extends SceneTree
## Actual application start path plus simple/legacy comparison. The legacy
## scene remains a separate control test, not a substitute for default boot.
const F=preload("res://core/forge.gd")
const T=preload("res://core/terrain.gd")
const D=preload("res://core/adoption.gd")
const PP=preload("res://core/parcel_preview.gd")
var checks:=0
var failures:=0

func expect(ok:bool,message:String):
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+message)

func _initialize():call_deferred("_run")

func _finish():
	print("WORLD_START_UI %d/%d; failures=%d"%[checks-failures,checks,failures])
	quit(0 if failures==0 else 2)

func capture(path:String)->bool:
	var im:=root.get_texture().get_image()
	return im!=null and not im.is_empty() and im.save_png(path)==OK

func keypress(code:Key,shift:bool=false):
	var e:=InputEventKey.new();e.keycode=code;e.physical_keycode=code;e.shift_pressed=shift;e.pressed=true;root.push_input(e)
	e=InputEventKey.new();e.keycode=code;e.physical_keycode=code;e.shift_pressed=shift;e.pressed=false;root.push_input(e)

func export_pair(workbench,dest:String,name:String)->Dictionary:
	var json:String=dest.path_join(name+".json");var scene:String=dest.path_join(name+".tscn")
	workbench.action="save";workbench._chosen(json)
	workbench.action="scene";workbench._chosen(scene)
	return {"json":FileAccess.get_file_as_bytes(json),"scene":FileAccess.get_file_as_bytes(scene)}

func contained(parent:Control,item:Control)->bool:
	var a:=parent.get_global_rect();var b:=item.get_global_rect()
	return b.position.x>=a.position.x-.5 and b.position.y>=a.position.y-.5 and b.end.x<=a.end.x+.5 and b.end.y<=a.end.y+.5 and item.is_visible_in_tree()

func landing_fits(start)->bool:
	return start.home_header.size.y<=60 and start.language_button.size.y<=60 and start.version_label.size.x>=start.version_label.get_minimum_size().x and contained(start.home,start.footer_label) and not start.home_scroll.get_v_scroll_bar().visible

func effective_paper(workbench)->Vector2:
	# The real canvas computes its board from (size.x-44,size.y-64), then
	# KEEP scales the logical content to fit the actual requested window.
	var w:float=float(workbench.plan.width);var h:float=float(workbench.plan.height)
	var scale:float=maxf(1.0,minf((workbench.map.size.x-44.0)/w,(workbench.map.size.y-64.0)/h))
	var screen_scale:float=minf(float(root.size.x)/1140.0,float(root.size.y)/760.0)
	return Vector2(w,h)*scale*screen_scale

func select_module(workbench,id:String):
	workbench.map.select_building(id);workbench.map.picked.emit(workbench.map.by_id[id])

func _run():
	var primary:String=ProjectSettings.get_setting("application/run/main_scene")
	expect(primary=="res://ui/start.tscn","actual project default is new start")
	if primary!="res://ui/start.tscn":_finish();return
	var src:=F.read_json("res://examples/market.plan.json")
	var preset:=F.read_json("res://examples/world.islands.json")
	var author:=F.read_json("res://examples/adoption.islands.json")
	if not src.ok or not preset.ok or not author.ok:expect(false,"neutral fixture exists");_finish();return
	var source_text:String=T.json_text(src.value)
	var parent:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	if parent.is_empty():parent=ProjectSettings.globalize_path("user://")
	var dest:String=parent.path_join("startup_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	expect(not DirAccess.dir_exists_absolute(dest) and DirAccess.make_dir_recursive_absolute(dest)==OK,"new local test output directory")
	var actual:bool=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	root.size=Vector2i(1140,760)
	# Real default scene from project metadata, not hard-coded legacy preload.
	var boot:PackedScene=load(primary);var start=boot.instantiate();root.add_child(start)
	await process_frame;await process_frame
	expect(start.home.visible and not is_instance_valid(start.workbench) and start.cards.size()==3,"start screen only, no auto loaded legacy workspace")
	expect(contained(start.home,start.example_button) and contained(start.home,start.world_button) and contained(start.home,start.open_button),"three actual actions visible at 1140")
	expect(landing_fits(start),"RU compact landing header and footer fit without vertical scroll at 1140")
	expect(start.example_button.text=="Попробовать" and start.world_button.text=="Создать мир","first start RU labels")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("start_ru_1140.png")),"native default RU capture")
	start.language_button.pressed.emit();await process_frame
	expect(start.example_button.text=="Try it" and start.world_button.text=="Create world" and not is_instance_valid(start.workbench),"language switch without generating anything")
	expect(landing_fits(start),"EN compact landing header and footer fit at 1140")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("start_en_1140.png")),"native default EN capture")
	root.size=Vector2i(1280,720);await process_frame;await process_frame
	expect(contained(start.home,start.world_button) and contained(start.home,start.open_button),"actions visible on smaller effective content")
	expect(landing_fits(start),"EN compact landing header and footer fit at requested 1280x720")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("start_en_1280.png")),"native EN second resolution")
	start.language_button.pressed.emit();await process_frame
	expect(landing_fits(start),"RU compact landing header and footer fit at requested 1280x720")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("start_ru_1280.png")),"native RU second resolution")
	root.size=Vector2i(940,760);await process_frame;await process_frame
	expect(start.vertical_cards and start.cards[0].get_parent()==start.column,"narrow width vertically stacks the same controls")
	root.size=Vector2i(1140,760);await process_frame;await process_frame
	expect(not start.vertical_cards and start.cards[0].get_parent()==start.row,"wide mode returns the same controls")
	start.open_button.pressed.emit();await process_frame
	expect(start.chooser.visible and not is_instance_valid(start.workbench),"open type chooser does not instantiate a world")
	start.chooser.get_cancel_button().pressed.emit();await process_frame
	expect(start.home.visible and not start.chooser.visible and not is_instance_valid(start.workbench),"cancel chooser leaves landing")
	start.example_button.grab_focus();await process_frame
	keypress(KEY_TAB);await process_frame
	expect(root.gui_get_focus_owner()==start.world_button,"Tab between primary cards")
	keypress(KEY_TAB,true);await process_frame
	expect(root.gui_get_focus_owner()==start.example_button,"Shift+Tab returns to example")
	keypress(KEY_ENTER);await process_frame;await process_frame
	expect(is_instance_valid(start.workbench) and not start.home.visible,"Enter opens example directly from real start")
	if not is_instance_valid(start.workbench):_finish();return
	var wb=start.workbench
	expect(wb.simple_mode and wb.main_panel.visible and T.json_text(wb.plan)==source_text and wb.validation_links.size()==15,"simple default 16/16 exact example with 15 links")
	expect(wb.origin_kind=="example" and wb.refs.subtitle.text.contains("Пример") and wb.count_reason.visible and not wb.editor_fields.target.editable,"honest example and disabled quota explanation")
	expect(wb.home_button.visible and wb.export_toggle.visible and contained(wb.main_panel,wb.export_toggle) and contained(wb.main_panel,wb.map),"map and prominent export fit")
	expect(not wb.advanced_toggle.button_pressed and not wb.data_toggle.button_pressed and not wb.help_toggle.button_pressed and not wb.refs.open_plan.is_visible_in_tree(),"data/tools progressively hidden")
	expect(wb.map.size.x>=640 and wb.map.size.y>=300,"map remains substantial")
	expect(wb.refs.mast.size.y<=52 and wb.refs.save_plan.get_parent()==wb.refs.mast and wb.export_toggle.get_parent()==wb.refs.mast,"compact actual main header")
	expect(wb.replacement.disabled and wb.replacement.selected==-1,"no arbitrary kit in empty inspector")
	var default_paper:=effective_paper(wb);expect(default_paper.x>=568.0 and default_paper.y>=378.0,"default map paper at least prior 0.33 frame size")
	var before:String=T.json_text(wb.plan);var undo_before:String=T.json_text(wb.previous_plan)
	var simple_export:=export_pair(wb,dest,"simple_seed")
	expect(not simple_export.json.is_empty() and not simple_export.scene.is_empty(),"simple actual save/export callback")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("simple_ru_1140.png")),"simple same sample RU native")
	wb.lang.pressed.emit();await process_frame
	expect(wb.refs.subtitle.text.contains("Example") and not wb.parcel_button.button_pressed and T.json_text(wb.plan)==before,"simple EN preserves sample")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("simple_en_1140.png")),"simple same sample EN native")
	root.size=Vector2i(1280,720);await process_frame;await process_frame
	wb.parcel_button.button_pressed=true;select_module(wb,"B002");await process_frame
	expect(wb.map.parcel_cells.size()==75 and wb.map.parcel_preview.metrics.hold_count==3 and wb.inspector.text.contains("non-rectangular"),"real simple 13+75/3 HOLD inspector")
	expect(contained(wb.main_panel,wb.map) and contained(wb.main_panel,wb.export_toggle),"resized effective content fits")
	var held_paper:=effective_paper(wb);expect(held_paper.x>=440.0 and held_paper.y>=290.0,"selected HOLD effective paper at least 440x290")
	expect(wb.replacement.get_selected_metadata()==wb.current_building.kit and wb.parcel_summary.text.contains("No land rights".to_lower()) and wb.parcel_summary.text.contains("water and heights unknown"),"selected kit ID and original rights caveat preserved")
	print("START_LAYOUT_METRICS ",JSON.stringify({"default_paper":str(default_paper),"hold_paper":str(held_paper),"mast_height":wb.refs.mast.size.y,"landing_header_height":start.home_header.size.y}))
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("simple_hold_en_1280.png")),"simple EN selected HOLD actual native")
	wb.lang.pressed.emit();await process_frame
	expect(wb.map.selected=="B002" and wb.inspector.text.contains("Нет варианта"),"selected HOLD preserved in RU")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("simple_hold_ru_1280.png")),"simple RU selected HOLD actual native")
	var expected_refusal:Dictionary=F.edit_building(wb.plan,"B002","delete")
	wb._edit("delete");await process_frame
	expect(T.json_text(wb.plan)==before and T.json_text(wb.previous_plan)==undo_before and wb.status.text.contains("отклонено"),"refusal preserves source/undo and visible old state")
	expect(not expected_refusal.ok and wb.status.text.contains(str(expected_refusal.error)) and wb.status.tooltip_text==str(expected_refusal.error),"human-facing refusal retains exact validator detail")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("simple_refused_ru.png")),"actual refused edit native")
	wb.export_toggle.button_pressed=true;await process_frame;await process_frame
	expect(wb.refs.scene.is_visible_in_tree() and wb.scale_control.is_visible_in_tree(),"3D export reveals actual existing scale and scene action")
	wb.export_toggle.button_pressed=false
	wb.advanced_toggle.button_pressed=true;wb.data_toggle.button_pressed=true;wb.help_toggle.button_pressed=true;await process_frame
	expect(wb.editor_fields.seed.is_visible_in_tree() and wb.refs.open_plan.is_visible_in_tree() and wb.metric_button.is_visible_in_tree() and wb.legend.is_visible_in_tree(),"all advanced real controls reachable")
	wb.advanced_toggle.button_pressed=false;wb.data_toggle.button_pressed=false;wb.help_toggle.button_pressed=false
	var reserve_cell:Vector2i=F.as_vec(wb.map.parcel_preview.rows[0].additional_cells[0])
	wb.mask_button.button_pressed=true;wb._paint(reserve_cell,true);wb.mask_button.button_pressed=false;await process_frame
	var edited:String=T.json_text(wb.plan);expect(edited!=before and not wb.map.parcel_cells.has(reserve_cell),"simple valid actual reserve edit updates preview")
	wb.refs.example.pressed.emit();await process_frame
	expect(wb.example_prompt.visible and T.json_text(wb.plan)==edited,"explicit confirmation before replacing changed layout with example")
	wb.example_prompt.get_cancel_button().pressed.emit();await process_frame
	expect(T.json_text(wb.plan)==edited,"cancel replacement preserves edit")
	wb.home_button.pressed.emit();await process_frame
	expect(start.home.visible and not wb.visible and start.example_button.text=="Продолжить","true home return preserves one live Workbench")
	start.example_button.pressed.emit();await process_frame
	expect(start.workbench==wb and T.json_text(wb.plan)==edited and wb.parcel_button.button_pressed,"continue never silently reloads example")
	wb.undo_button.pressed.emit();await process_frame
	expect(T.json_text(wb.plan)==before and wb.map.parcel_cells.size()==75,"undo remains exact after Home roundtrip")
	# Compare actual old view and exports using a separate legacy test instance,
	# not a second editor in the actual startup session.
	start.hide()
	root.size=Vector2i(1140,760);await process_frame
	var legacy:PackedScene=load("res://ui/main.tscn");var old=legacy.instantiate();root.add_child(old);await process_frame;await process_frame
	expect(not old.simple_mode and old.main_panel.visible and T.json_text(old.plan)==before,"legacy main remains reachable and defaults unchanged")
	var legacy_export:=export_pair(old,dest,"legacy_seed")
	expect(legacy_export.json==simple_export.json and not legacy_export.scene.is_empty(),"simple and legacy exact JSON; actual TSCN pairs saved for independent canonical comparison")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("legacy_ru_1140.png")),"legacy same source actual frame")
	root.size=Vector2i(1280,720);await process_frame;await process_frame
	old.lang.pressed.emit();old.parcel_button.button_pressed=true;select_module(old,"B002");await process_frame
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("legacy_hold_en_1280.png")),"legacy same selected HOLD actual frame")
	expect(old.map.parcel_cells==wb.map.parcel_cells,"legacy and simple overlay geometry identical")
	old.queue_free();await process_frame;start.show()
	wb.home_button.pressed.emit();await process_frame
	start.world_button.pressed.emit();await process_frame
	var studio=wb.world_studio
	expect(studio.visible and not wb.main_panel.visible and studio.guided_mode and studio.source.is_empty() and not studio.author_ready(),"create world enters explicit guided Studio without auto-generation")
	studio.guide.generate.pressed.emit();await process_frame
	expect(not studio.source.is_empty() and not studio.author_ready(),"explicit starter action creates candidates only")
	var world_before:String=T.json_text(studio.source)
	studio.back_button.pressed.emit();await process_frame
	expect(wb.main_panel.visible and wb.plan.buildings.size()==16,"Studio Back returns same simple workspace")
	wb.home_button.pressed.emit();await process_frame
	expect(start.world_button.text=="Продолжить","Home correctly changes action to continue world")
	# Valid type-specific open requests use the actual existing dialogs.
	var saved_dir:String=dest.path_join("saved-design")
	expect(D.export_folder(preset.value,author.value,saved_dir).ok,"existing exact local design fixture")
	start.open_button.pressed.emit();await process_frame;start.folder_button.pressed.emit();await process_frame;await process_frame
	expect(studio.visible and studio.dialog.visible and studio.action=="author_resume" and T.json_text(studio.source)==world_before,"explicit saved-folder entry uses existing folder picker, no reset")
	studio.dialog.hide();studio.dialog.dir_selected.emit(saved_dir);await process_frame
	expect(studio.resume_dialog.visible and not studio.author_ready() and T.json_text(studio.source)==world_before,"read-only preview retains original candidate until explicit consent")
	studio.resume_dialog.get_cancel_button().pressed.emit();await process_frame
	expect(not studio.author_ready() and T.json_text(studio.source)==world_before,"resume cancel unchanged")
	studio._choose("author_resume");await process_frame;studio.dialog.hide();studio.dialog.dir_selected.emit(saved_dir);await process_frame
	studio.resume_dialog.get_ok_button().pressed.emit();await process_frame
	expect(studio.author_ready() and T.json_text(studio.author_doc)==T.json_text(author.value),"existing explicit confirmed exact design open")
	var accepted_world:String=T.json_text(studio.source);var accepted_author:String=T.json_text(studio.author_doc)
	studio.back_button.pressed.emit();await process_frame;wb.home_button.pressed.emit();await process_frame
	start.world_button.pressed.emit();await process_frame
	expect(T.json_text(studio.source)==accepted_world and T.json_text(studio.author_doc)==accepted_author and studio.author_ready(),"continue world preserves accepted design")
	studio.back_button.pressed.emit();await process_frame;wb.home_button.pressed.emit();await process_frame
	start.open_button.pressed.emit();await process_frame;start.plan_button.pressed.emit();await process_frame;await process_frame
	expect(wb.dialog.visible and wb.action=="plan","explicit settlement-plan file action")
	wb.dialog.hide();wb.dialog.file_selected.emit("res://examples/market.program.json");await process_frame
	expect(T.json_text(wb.plan)==before and wb.status.text.contains("Не открыто"),"wrong separate JSON type refused without modifying previous plan")
	wb.home_button.pressed.emit();await process_frame;start.open_button.pressed.emit();await process_frame;start.plan_button.pressed.emit();await process_frame;await process_frame
	wb.dialog.hide();wb.dialog.canceled.emit();await process_frame
	expect(wb.main_panel.visible and T.json_text(wb.plan)==before and wb.status.text.contains("Не открыто"),"cancel actual file picker preserves visible previous plan")
	wb.home_button.pressed.emit();await process_frame;start.open_button.pressed.emit();await process_frame;start.plan_button.pressed.emit();await process_frame;await process_frame
	wb.dialog.hide();wb.dialog.file_selected.emit("res://examples/market.plan.json");await process_frame
	expect(wb.origin_kind=="plan" and T.json_text(wb.plan)==before,"valid explicitly selected settlement plan")
	wb.home_button.pressed.emit();await process_frame;start.open_button.pressed.emit();await process_frame;start.regional_button.pressed.emit();await process_frame;await process_frame
	expect(wb.dialog.visible and wb.action=="project","explicit regional brief action is separate")
	wb.dialog.hide();wb.dialog.file_selected.emit("res://examples/project.open.json");await process_frame
	expect(not wb.project_report.is_empty() and wb.origin_kind=="regional" and wb.project_picker.visible,"existing regional report and real planned site loaded")
	expect(T.json_text(studio.source)==accepted_world and T.json_text(studio.author_doc)==accepted_author,"other open actions do not mutate accepted world")
	wb.data_toggle.button_pressed=true;wb.metric_button.pressed.emit();await process_frame
	expect(wb.metric_audit.visible and not wb.main_panel.visible,"audit still reachable from advanced data section")
	wb.metric_audit.back_button.pressed.emit();await process_frame
	expect(wb.main_panel.visible and wb.origin_kind=="regional","audit returns to same simple workspace")
	start.queue_free();await process_frame
	_finish()
