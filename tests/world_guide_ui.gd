extends SceneTree
## Real startup and guided Studio, not a mock view. Existing source and
## author pins must survive every presentation action and rejected proposal.
const F=preload("res://core/forge.gd")
const W=preload("res://core/studio.gd")
const D=preload("res://core/adoption.gd")
const T=preload("res://core/terrain.gd")
const Guide=preload("res://ui/world_guide.gd")
var checks:=0
var failures:=0

func expect(ok:bool,message:String):
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+message)

func _initialize():call_deferred("_run")
func finish():
	print("WORLD_GUIDED_UI %d/%d; failures=%d"%[checks-failures,checks,failures])
	quit(0 if failures==0 else 2)

func capture(path:String)->bool:
	var im:=root.get_texture().get_image()
	return im!=null and not im.is_empty() and im.save_png(path)==OK

func pins(studio)->String:
	return T.json_text({"source":studio.source,"result":studio.result,"author":studio.author_doc,"adopted":studio.author_result,"dirty":studio.dirty})

func find_row(rows:Array,key:String,value:String)->Dictionary:
	for row in rows:
		if row.get(key)==value:return row
	return {}

func contained(parent:Control,item:Control)->bool:
	var a:=parent.get_global_rect();var b:=item.get_global_rect()
	return b.position.x>=a.position.x-.5 and b.position.y>=a.position.y-.5 and b.end.x<=a.end.x+.5 and b.end.y<=a.end.y+.5 and item.is_visible_in_tree()

func visible_fit(studio)->bool:
	return studio.size.y<=760.5 and contained(studio,studio.status) and contained(studio,studio.notice)

# Open the actual visible MenuButton; exercise its PopupMenu item signal, not a direct demo handler.
func choose_demo(g,variant:int):
	expect(g.demo_menu.is_visible_in_tree() and not g.demo_menu.disabled,"visible contextual world example action")
	g.demo_menu.grab_focus();await process_frame
	expect(g.demo_menu.has_focus(),"world example action can receive keyboard focus")
	var popup:PopupMenu=g.demo_menu.get_popup()
	g.demo_menu.show_popup();await process_frame
	expect(popup.visible and popup.item_count==2 and popup.get_item_id(variant)==variant,"real two-choice example popup shown")
	popup.hide();popup.id_pressed.emit(variant);await process_frame

# Exercise the real focused MenuButton/PopupMenu keyboard route; direct
# item-signal tests above remain only for stale/duplicate-signal controls.
func send_menu_key(target:Viewport,code:Key):
	var event:=InputEventKey.new();event.keycode=code;event.physical_keycode=code;event.pressed=true;target.push_input(event,true)
	event=InputEventKey.new();event.keycode=code;event.physical_keycode=code;event.pressed=false;target.push_input(event,true)

# PopupMenu is an embedded subwindow of the root (same Window ID).
# Route real key events through the root dispatcher, not its inner viewport.
func keyboard_demo(g,variant:int,actual:bool,path:String,cancel:bool=false):
	g.demo_menu.grab_focus();await process_frame
	send_menu_key(root,KEY_ENTER);await process_frame;await process_frame
	var popup:PopupMenu=g.demo_menu.get_popup()
	expect(popup.visible and popup.item_count==2,"keyboard Enter opens real complete-world popup")
	if not popup.visible:return
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(path),"native popup visibly open before selection")
	if cancel:
		send_menu_key(root,KEY_ESCAPE);await process_frame;await process_frame
		expect(not popup.visible and not g.confirm.visible,"keyboard Escape closes popup without proposal")
		return
	if popup.get_focused_item()<0:
		send_menu_key(root,KEY_DOWN);await process_frame
	if popup.get_focused_item()!=variant:
		send_menu_key(root,KEY_DOWN if variant>popup.get_focused_item() else KEY_UP);await process_frame
	expect(popup.get_focused_item()==variant,"keyboard moves to exact requested example item")
	send_menu_key(root,KEY_ENTER);await process_frame;await process_frame
	expect(not popup.visible and g.confirm.visible,"keyboard selection opens explicit confirmation, not direct adoption")

func layout_metric(studio,label:String):
	print("GUIDE_LAYOUT_METRIC ",JSON.stringify({"state":label,"window_size":str(root.size),"logical_view":str(studio.size),"map_panel":str(studio.preview.size),"details_height":studio.details.size.y,"guide_visible":studio.guide.input_panel.visible}))

func _run():
	var parent:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	if parent.is_empty():parent=ProjectSettings.globalize_path("user://")
	var dest:String=parent.path_join("world-guide_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	expect(not DirAccess.dir_exists_absolute(dest) and DirAccess.make_dir_recursive_absolute(dest)==OK,"new local QA output")
	var actual:bool=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	root.size=Vector2i(1140,760)
	var primary:String=ProjectSettings.get_setting("application/run/main_scene")
	expect(primary=="res://ui/start.tscn","real default launch")
	var scene:PackedScene=load(primary);var start=scene.instantiate();root.add_child(start);await process_frame;await process_frame
	start.world_button.pressed.emit();await process_frame;await process_frame
	var studio=start.workbench.world_studio;var g=studio.guide
	expect(studio.visible and studio.guided_mode and studio.source.is_empty() and studio.result.is_empty() and studio.author_doc.is_empty(),"first guided entry did not auto-generate")
	expect(g.generate.visible and not g.generate.disabled and studio.preview.texture==null and studio.export_button.disabled and g.project_export.disabled,"empty stage has explicit candidate action no exports")
	expect(contained(studio,g.generate) and contained(studio,g.steps[3]) and contained(studio,g.project_export) and visible_fit(studio),"empty starter action/footer inside viewport")
	expect(g.empty_help.is_visible_in_tree() and g.form.selected==0 and g.algorithm.selected==1 and studio.cartographic() and studio.source.is_empty(),"plain empty guide defaults Organic continent/Cartographic, no generation")
	expect(g.generate.text=="Создать черновую карту" and g.steps[1].text.contains("Поселения") and g.spacing.get_item_text(1).contains("23.750×15.750"),"beginner labels and real size choices")
	var open_fixture:=F.read_json("res://examples/adoption.islands.json")
	var closed_fixture:=F.read_json("res://examples/adoption.islands.closed.json")
	expect(open_fixture.ok and closed_fixture.ok,"original two neutral world design fixtures available")
	if not open_fixture.ok or not closed_fixture.ok:finish();return
	expect(contained(studio,g.demo_menu) and g.demo_menu.text=="Готовый пример мира…" and g.demo_menu.get_popup().get_item_text(0)=="Поставка включена" and g.demo_menu.get_popup().get_item_text(1)=="Поставка отключена","empty starter exposes both clear RU demo choices")
	layout_metric(studio,"empty_ru")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("guide_empty_ru.png")),"native blank starter")
	# Nothing is generated/admitted simply by opening or selecting a demo.
	var blank_pin:=pins(studio);var blank_draft:=T.json_text(g.state_pin())
	await keyboard_demo(g,0,actual,dest.path_join("guide_demo_popup_ru.png"),true)
	expect(pins(studio)==blank_pin and T.json_text(g.state_pin())==blank_draft and g.pending.is_empty(),"keyboard popup cancel preserves blank input and source")
	await choose_demo(g,0)
	expect(g.confirm.visible and T.json_text(g.pending.get("author",{}))==T.json_text(open_fixture.value) and pins(studio)==blank_pin and T.json_text(g.state_pin())==blank_draft,"blank demo uses exact approved input preview, not implicit adoption")
	var first_pending:=T.json_text(g.pending.get("author",{}))
	g.demo_menu.get_popup().id_pressed.emit(1);await process_frame
	expect(g.confirm.visible and T.json_text(g.pending.get("author",{}))==first_pending and pins(studio)==blank_pin,"a second item signal during confirmation cannot replace pending consent")
	g.confirm.get_cancel_button().pressed.emit();await process_frame
	expect(not studio.author_ready() and not g.confirm.visible and g.pending.is_empty() and pins(studio)==blank_pin and T.json_text(g.state_pin())==blank_draft and contained(studio,g.demo_menu),"blank demo cancel keeps actual empty workspace and template")
	# All four controls select the actual bundled neutral template, without W.
	for land in 2:
		for algo in 2:
			g.form.select(land);g.form.item_selected.emit(land)
			g.algorithm.select(algo);g.algorithm.item_selected.emit(algo)
			var exact:=F.read_json(Guide.TEMPLATES[land][algo])
			expect(exact.ok and T.json_text(g.draft)==T.json_text(exact.value) and studio.source.is_empty(),"template %d/%d exact authored input, no generation"%[land,algo])
	# Classic islands known HOLD. Default seed remains fixture-specific.
	g.form.select(1);g.form.item_selected.emit(1);g.algorithm.select(0);g.algorithm.item_selected.emit(0);await process_frame
	var islands:=F.read_json("res://examples/world.islands.json")
	expect(islands.ok and int(g.seed.value)==2801 and g.spacing_value()==250 and g.info.text.contains("23.750×15.750"),"exact 95/63 intervals extent at 250 m")
	g.spacing.select(0);g.spacing.item_selected.emit(0)
	expect(g.info.text.contains("11.875×7.875") and g.spacing_value()==125 and g.spacing.get_item_text(0).contains("11.875×7.875"),"true 125 m extent and metadata")
	g.spacing.select(2);g.spacing.item_selected.emit(2)
	expect(g.info.text.contains("47.500×31.500") and g.spacing_value()==500 and g.spacing.get_item_text(2).contains("47.500×31.500"),"true 500 m extent and metadata")
	g.spacing.select(1);g.spacing.item_selected.emit(1)
	g.generate.pressed.emit();await process_frame;await process_frame
	var classic:=W.generate(islands.value)
	expect(classic.ok and T.json_text(studio.result)==T.json_text(classic) and not studio.author_ready(),"real candidate output identical to existing W generator")
	expect(studio.stage_key()=="terrain" and studio.preview.texture!=null and not studio.export_button.disabled and g.project_export.disabled and not g.demo_menu.visible,"terrain step genuine result, candidate-only export, shortcut hidden")
	expect(studio.result.terrain.frame.sample_extents_xz_m==[0,0,23750,15750],"actual terrain frame extent, not width times spacing")
	var candidate_pin:=pins(studio)
	layout_metric(studio,"terrain_ru")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("guide_terrain_ru.png")),"native candidate terrain")
	g.next.pressed.emit();await process_frame
	var held_site:=find_row(studio.result.siting.sites,"site_id","spring_role_01")
	expect(studio.stage_key()=="sites" and held_site.status=="HOLD_AUTHORED_LOCK" and held_site.sample_xz==[5,5] and studio.details.text.contains("HOLD"),"known lock HOLD with exact coordinates")
	expect(g.context.text.contains("Не размещены") and studio.details.text.contains("HOLD_AUTHORED_LOCK") and studio.requirements_button.visible and pins(studio)==candidate_pin and visible_fit(studio),"plain site context, original code, actual requirements action and fit")
	layout_metric(studio,"sites_ru")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("guide_sites_ru.png")),"native sites HOLD")
	root.size=Vector2i(1280,720);studio.language_button.pressed.emit();await process_frame;await process_frame
	g.next.pressed.emit();await process_frame
	var no_path:=find_row(studio.result.corridors.routes,"route_id","station_camp")
	var no_endpoint:=find_row(studio.result.corridors.routes,"route_id","held_spring")
	expect(studio.stage_key()=="corridors" and no_path.status=="HOLD_NO_PATH" and no_path.path_samples_xz.is_empty() and no_endpoint.status=="HOLD_ENDPOINT_UNAVAILABLE","known exact unavailable paths remain HOLD")
	expect(studio.details.text.contains("HOLD_NO_PATH") and pins(studio)==candidate_pin and g.context.text.contains("unavailable") and visible_fit(studio),"plain roads context and exact detailed reason, display only")
	layout_metric(studio,"roads_en")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("guide_roads_en.png")),"native roads HOLD")
	g.next.pressed.emit();await process_frame
	expect(studio.stage_key()=="design" and studio.banner.text.contains("Design not accepted") and studio.details.text.contains("HOLD") and g.design_actions.visible and g.balance.disabled and not g.scenario.disabled and not g.declaration.disabled and g.project_export.disabled,"economy explicit no author and existing tool actions")
	expect(pins(studio)==candidate_pin and not studio.author_ready(),"no inferred economy from step")
	expect(contained(studio,g.demo_menu) and g.demo_menu.text=="Try a complete world…" and g.demo_menu.get_popup().get_item_text(0)=="Supply route enabled" and g.demo_menu.get_popup().get_item_text(1)=="Supply route disabled" and visible_fit(studio),"unaccepted Economy has clear EN example action and full footer")
	layout_metric(studio,"economy_hold_en")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("guide_economy_hold_en.png")),"native economy HOLD")
	g.previous.pressed.emit();await process_frame
	g.hydro_view.pressed.emit();await process_frame
	expect(studio.stage_key()=="hydrology" and not studio.hydro_result.is_empty() and pins(studio)==candidate_pin,"hydrology separate display analysis")
	g.steps[0].pressed.emit();await process_frame
	studio.style_picker.select(0);studio.style_picker.item_selected.emit(0);await process_frame
	expect(not studio.cartographic() and pins(studio)==candidate_pin,"grid from default cartographic preserves source")
	studio.style_picker.select(1);studio.style_picker.item_selected.emit(1);await process_frame
	expect(studio.stage_key()=="terrain" and studio.cartographic() and pins(studio)==candidate_pin,"cartographic and step return preserve world")
	# Candidate export uses actual existing picker and verifier.
	studio.export_button.pressed.emit();await process_frame
	expect(studio.dialog.visible and studio.action=="export","candidate export distinct actual file action")
	studio.dialog.hide();var candidate_dir:String=dest.path_join("candidate");studio.dialog.file_selected.emit(candidate_dir);await process_frame
	expect(W.validate_folder(studio.source,candidate_dir).ok and pins(studio)==candidate_pin,"actual export verified with existing candidate verifier")
	# Existing accepted example is deliberate, never implicit in starter.
	studio._author_demo(false);await process_frame
	expect(g.confirm.visible and pins(studio)==candidate_pin,"demo requires explicit preview confirmation")
	g.confirm.get_cancel_button().pressed.emit();await process_frame
	expect(not studio.author_ready() and pins(studio)==candidate_pin,"cancel demo retains candidate")
	# From the actual Economy screen select the disabled route fixture.
	g.steps[3].pressed.emit();await process_frame
	await keyboard_demo(g,1,actual,dest.path_join("guide_demo_popup_en.png"))
	expect(g.confirm.visible and g.confirm.dialog_text.contains("replaces the current world") and T.json_text(g.pending.get("author",{}))==T.json_text(closed_fixture.value) and pins(studio)==candidate_pin,"existing world is explicitly identified as replacement, exact disabled demo waits")
	# Deliberate stage change while modal waits: old consent may no longer apply.
	g.previous.pressed.emit();await process_frame
	g.confirm.get_ok_button().pressed.emit();await process_frame
	expect(not studio.author_ready() and pins(studio)==candidate_pin and studio.status.text.contains("changed since preview"),"stale demo consent refuses adoption and keeps candidate")
	g.steps[3].pressed.emit();await process_frame
	await choose_demo(g,1)
	g.confirm.get_cancel_button().pressed.emit();await process_frame
	expect(not studio.author_ready() and pins(studio)==candidate_pin and g.pending.is_empty() and contained(studio,g.demo_menu),"Economy example cancellation keeps exact candidate")
	var expected_closed:=D.adopt(islands.value,closed_fixture.value)
	expect(expected_closed.ok,"closed fixture independently validates using existing D.adopt")
	if not expected_closed.ok:finish();return
	var before_demo_files:=DirAccess.get_files_at(dest);var before_demo_dirs:=DirAccess.get_directories_at(dest)
	await choose_demo(g,1)
	g.confirm.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(studio.author_ready() and studio.author_demo and T.json_text(studio.author_doc)==T.json_text(closed_fixture.value) and T.json_text(studio.author_result)==T.json_text(expected_closed),"visible disabled example accepts exact original source, geometry and all economic calculations")
	expect(studio.author_result.value.approved_sites==3 and studio.author_result.value.enabled_routes==0 and studio.author_result.value.disabled_routes==1 and studio.author_result.value.atlas_status=="HOLD" and studio.stage_key()=="design" and not g.demo_menu.visible and visible_fit(studio),"accepted example retains HOLD and disables starter shortcut")
	expect(DirAccess.get_files_at(dest)==before_demo_files and DirAccess.get_directories_at(dest)==before_demo_dirs,"view and accept sample did not write an export")
	var closed_pin:=pins(studio)
	g.demo_menu.get_popup().id_pressed.emit(0);await process_frame
	expect(not g.confirm.visible and pins(studio)==closed_pin,"accepted workspace refuses hidden shortcut signal")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("guide_demo_disabled_en.png")),"native accepted disabled-route example")
	# Existing advanced sample menu remains usable independently of the shortcut.
	studio.author_menu.get_popup().id_pressed.emit(2);await process_frame;g.confirm.get_ok_button().pressed.emit();await process_frame;await process_frame
	var author:=F.read_json("res://examples/adoption.islands.json")
	expect(studio.author_ready() and T.json_text(studio.author_doc)==T.json_text(author.value) and studio.stage_key()=="design","explicit demo accepted after real D.adopt")
	expect(g.project_export.visible and not g.project_export.disabled and not g.balance.disabled and studio.banner.text.contains("Accepted design") and visible_fit(studio),"plain accepted design exact export is available and fits")
	var adopted_pin:=pins(studio)
	var expected_open_result:=T.json_text(studio.author_result)
	layout_metric(studio,"accepted_en")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("guide_accepted_en.png")),"native accepted design")
	g.project_export.pressed.emit();await process_frame
	expect(studio.privacy.visible,"accepted design uses existing privacy flow")
	studio.privacy.get_ok_button().pressed.emit();await process_frame
	expect(studio.dialog.visible and studio.action=="author_export","accepted design export separate actual chooser")
	studio.dialog.hide();var accepted_dir:String=dest.path_join("accepted");studio.dialog.file_selected.emit(accepted_dir);await process_frame
	expect(D.validate_folder(studio.source,studio.author_doc,accepted_dir).ok and pins(studio)==adopted_pin,"actual accepted design export validates exactly")
	# An unchanged explicit seed/scale candidate is not a replacement.
	g.current_button.pressed.emit();await process_frame
	expect(g.input_active and g.draft_kind=="current" and pins(studio)==adopted_pin,"edit current starter makes a draft, no mutation")
	g.generate.pressed.emit();await process_frame;await process_frame
	expect(not g.confirm.visible and not g.input_active and studio.author_ready() and pins(studio)==adopted_pin,"exact accepted no-op retains original source/result/author")
	# No accepted loss even on raw scalar events, invalid source or cancellation.
	g.advanced.button_pressed=true;await process_frame
	expect(not studio.fields.seed.editable and studio.form_picker.disabled and studio.generate_button.disabled,"incidental raw accepted geography edits guarded")
	studio.fields.seed.value=int(studio.fields.seed.value)+1;await process_frame
	expect(int(studio.fields.seed.value)==int(studio.source.terrain.seed) and pins(studio)==adopted_pin,"bypassed raw signal refuses and restores existing controls")
	g.advanced.button_pressed=false
	studio.load_preset("res://examples/market.plan.json");await process_frame
	expect(studio.status.text.contains("Refused") and pins(studio)==adopted_pin,"invalid preset does not clear accepted context")
	studio.advanced_text.text="{broken JSON";studio._apply_advanced();await process_frame
	expect(studio.status.text.contains("Refused") and pins(studio)==adopted_pin,"invalid advanced JSON keeps accepted context")
	studio.load_author("res://examples/market.plan.json");await process_frame
	expect(studio.status.text.contains("Refused") and pins(studio)==adopted_pin,"invalid declaration keeps old context")
	studio._clear_author();await process_frame
	expect(g.confirm.visible and pins(studio)==adopted_pin,"clear is an explicit confirmation")
	g.confirm.get_cancel_button().pressed.emit();await process_frame
	expect(pins(studio)==adopted_pin,"clear cancel preserves exact author")
	g.steps[1].pressed.emit();await process_frame;studio.requirements_button.pressed.emit();await process_frame
	expect(g.confirm.visible and not studio.requirements_editor.visible and pins(studio)==adopted_pin,"requirements guarded before author-invalidating draft")
	g.confirm.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(studio.requirements_editor.visible and pins(studio)==adopted_pin,"consented requirements draft still preserves accepted context")
	studio.requirements_editor.hide();studio.requirements_editor._cancel();await process_frame
	expect(pins(studio)==adopted_pin,"requirement draft cancel unchanged")
	# Actual template change: prospective candidate pre-render and explicit consent.
	g.new_button.pressed.emit();await process_frame;g.form.select(0);g.form.item_selected.emit(0);g.algorithm.select(1);g.algorithm.item_selected.emit(1)
	g.seed.value=19271;g.spacing.select(2);g.spacing.item_selected.emit(2);await process_frame
	var cont:=F.read_json("res://examples/world.organic.continent.json")
	var chosen:Dictionary=cont.value.duplicate(true);chosen.terrain.seed=19271;chosen.terrain.cell_m=500
	expect(T.json_text(g.draft_spec())==T.json_text(chosen) and pins(studio)==adopted_pin,"only explicit seed/spacing in new template draft, old world retained")
	g.generate.pressed.emit();await process_frame
	expect(g.confirm.visible and pins(studio)==adopted_pin,"different valid candidate waits for confirmation")
	expect(visible_fit(studio) and not g.context.visible and not g.advanced.visible and not studio.requirements_button.visible and not g.design_actions.visible,"active draft hides unrelated stage actions, full footer fits")
	layout_metric(studio,"replacement_pending_en")
	if actual:
		await RenderingServer.frame_post_draw
		# Modal is embedded in the root viewport on this engine; actual capture
		# is retained exactly, not fabricated if a platform shows a separate window.
		expect(capture(dest.path_join("guide_replace_en.png")),"native pending replacement view")
	g.confirm.get_cancel_button().pressed.emit();await process_frame
	expect(studio.author_ready() and pins(studio)==adopted_pin and visible_fit(studio),"cancel prospective candidate preserves complete context and fit")
	g.cancel_input.pressed.emit();await process_frame;await process_frame
	expect(not g.input_active and g.context.visible and g.advanced.visible and visible_fit(studio) and pins(studio)==adopted_pin,"cancel input returns full prior workflow without clipping")
	layout_metric(studio,"cancelled_input_en")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("guide_cancelled_en.png")),"native cancelled input workflow")
	g.new_button.pressed.emit();await process_frame;g.seed.value=19271;g.spacing.select(2);g.spacing.item_selected.emit(2);await process_frame
	g.generate.pressed.emit();await process_frame
	# Deliberately change draft pin while prompt is pending; stale consent cannot apply.
	g.seed.value=int(g.seed.value)+1;g.confirm.get_ok_button().pressed.emit();await process_frame
	expect(studio.author_ready() and pins(studio)==adopted_pin and studio.status.text.contains("changed since preview"),"stale draft pin refused")
	g.seed.value=19271;g.generate.pressed.emit();await process_frame;g.confirm.get_ok_button().pressed.emit();await process_frame;await process_frame
	var expected:=W.generate(chosen)
	expect(expected.ok and T.json_text(studio.result)==T.json_text(expected) and studio.author_doc.is_empty() and not studio.author_ready(),"successful explicit replacement exact W result; prior author only now cleared")
	expect(studio.source.siting.seed==chosen.siting.seed and T.json_text({"locks":studio.source.siting.locks})==T.json_text({"locks":expected.preset.siting.locks}) and studio.result.terrain.frame.sample_extents_xz_m==[0,0,47500,31500],"siting seed and locks preserved, exact nondefault extent")
	var replacement_pin:=pins(studio)
	expect(studio.source.terrain.schema=="wf.terrain_params.v2" and studio.cartographic() and visible_fit(studio),"confirmed organic continent is a real cartographic draft")
	layout_metric(studio,"organic_continent_en")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("guide_organic_continent_en.png")),"native organic continent after confirmation")
	# Unsaved advanced controls on an unadopted candidate still need consent.
	g.advanced.button_pressed=true;await process_frame
	studio.fields.seed.value=int(studio.fields.seed.value)+1;await process_frame
	var dirty_pin:=pins(studio);var dirty_controls:String=T.json_text(studio.current_spec())
	expect(studio.dirty and not studio.author_ready() and dirty_pin!=replacement_pin and studio.result.is_empty(),"real unadopted advanced edit becomes dirty")
	g.advanced.button_pressed=false;g.new_button.pressed.emit();await process_frame;g.generate.pressed.emit();await process_frame
	expect(g.confirm.visible and pins(studio)==dirty_pin and T.json_text(studio.current_spec())==dirty_controls,"dirty candidate replacement requires explicit consent")
	g.confirm.get_cancel_button().pressed.emit();await process_frame
	expect(studio.dirty and pins(studio)==dirty_pin and T.json_text(studio.current_spec())==dirty_controls,"cancel keeps exact dirty advanced controls and source")
	# Saved design can be previewed and explicitly reopened; no surprise overwrite.
	studio._choose("author_resume");await process_frame;studio.dialog.hide();studio.dialog.dir_selected.emit(accepted_dir);await process_frame
	expect(studio.resume_dialog.visible and pins(studio)==dirty_pin and T.json_text(studio.current_spec())==dirty_controls and not studio.author_ready(),"saved folder prospective preview retains dirty workspace")
	studio.resume_dialog.get_ok_button().pressed.emit();await process_frame
	expect(studio.author_ready() and T.json_text(studio.author_doc)==T.json_text(author.value) and T.json_text(studio.source)==T.json_text(classic.preset),"resume exact prior accepted author")
	var resumed_pin:=pins(studio)
	expect(not studio.author_demo and not g.demo_menu.visible,"accepted non-demo saved project has no beginner shortcut")
	g.demo_menu.get_popup().id_pressed.emit(1);await process_frame
	expect(not g.confirm.visible and pins(studio)==resumed_pin,"stale item signal cannot replace an accepted saved project")
	# Fresh real launch: the enabled demo can be accepted directly from blank,
	# without generating a throwaway candidate or loading any manual JSON.
	start.queue_free();await process_frame
	root.size=Vector2i(1140,760)
	var fresh=scene.instantiate();root.add_child(fresh);await process_frame;await process_frame
	fresh.world_button.pressed.emit();await process_frame;await process_frame
	var fresh_studio=fresh.workbench.world_studio;var fresh_guide=fresh_studio.guide
	expect(fresh_studio.source.is_empty() and not fresh_studio.author_ready() and contained(fresh_studio,fresh_guide.demo_menu),"second actual blank launch has direct world demo, no generated candidate")
	await choose_demo(fresh_guide,0)
	expect(fresh_guide.confirm.visible and fresh_studio.source.is_empty(),"enabled sample waits for confirmation from blank Studio")
	fresh_guide.confirm.get_ok_button().pressed.emit();await process_frame;await process_frame
	expect(fresh_studio.author_ready() and fresh_studio.author_demo and T.json_text(fresh_studio.author_doc)==T.json_text(open_fixture.value) and T.json_text(fresh_studio.author_result)==expected_open_result,"enabled sample visible shortcut reproduces existing exact accepted result")
	expect(fresh_studio.author_result.value.approved_sites==3 and fresh_studio.author_result.value.enabled_routes==1 and fresh_studio.author_result.value.disabled_routes==0 and fresh_studio.stage_key()=="design" and not fresh_guide.demo_menu.visible and visible_fit(fresh_studio),"fresh confirmed demo shows accepted economy, no hidden reactivation")
	if actual:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("guide_demo_enabled_ru.png")),"native accepted enabled-route example from blank")
	fresh.queue_free();await process_frame;finish()
