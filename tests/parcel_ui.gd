extends SceneTree
## Independent proof fixture plus real editor events and original exports.
const MAIN=preload("res://ui/main.tscn")
const F=preload("res://core/forge.gd")
const T=preload("res://core/terrain.gd")
const R=preload("res://core/region.gd")
const PP=preload("res://core/parcel_preview.gd")
var checks:=0
var failures:=0

func expect(ok:bool,message:String):
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+message)

func _initialize():call_deferred("_run")

func _finish():
	print("PARCEL_PREVIEW_UI %d/%d; failures=%d"%[checks-failures,checks,failures])
	quit(0 if failures==0 else 2)

func lookup(rows:Array,id:String)->Dictionary:
	for row in rows:
		if row.id==id:return row
	return {}

func audit_cells(doc:Dictionary,preview:Dictionary)->bool:
	var existing:Dictionary={}
	for point in doc.roads:existing[F.as_vec(point)]=true
	for point in doc.get("reserved",[]):existing[F.as_vec(point)]=true
	var kits:Dictionary=F.checked_catalog(doc.catalog).kits
	for b in doc.buildings:
		for cell in F.world_cells(kits[b.kit],F.as_vec(b.door),int(b.turns)):existing[cell]=true
	var used:Dictionary={}
	for row in preview.rows:
		if row.status!=PP.PROPOSAL:
			if not row.additional_cells.is_empty() or not row.proposed_envelope_cells.is_empty():return false
			continue
		var cells:Dictionary={}
		for pair in row.proposed_envelope_cells:cells[F.as_vec(pair)]=true
		if not F.connected(cells) or row.additional_cells.is_empty() or not row.door_has_grid_boundary_route:return false
		for pair in row.additional_cells:
			var cell:=F.as_vec(pair)
			if not F.inside(cell,int(doc.width),int(doc.height)) or existing.has(cell) or used.has(cell):return false
			used[cell]=true
	return used.size()==preview.metrics.proposed_extra_cells

func empty_approach()->Dictionary:
	var catalog:Dictionary={"schema":"wf.catalog.v1","kits":[{"id":"hut","name":"Hut","color":"#ac7558","variants":1,"cells":[[0,0]],"port":[0,0,"E"]}]}
	return {"schema":"wf.plan.v2","algorithm":"street-weave-2","seed":91,"width":16,"height":12,"target":1,
		"catalog":catalog,"roads":[[5,5]],"reserved":[],"buildings":[{"id":"B001","kit":"hut","door":[4,5],"turns":0,"variant":0}]}

func capture(path:String)->bool:
	var im:=root.get_texture().get_image()
	return im!=null and not im.is_empty() and im.save_png(path)==OK

# This is a deliberately narrow comparator for known self-contained text
# emitted by the blockout exporter, not a general TSCN parser. Only exact
# declaration/reference IDs and validated positive node unique_id tokens vary.
func canonical_scene(blob:PackedByteArray)->Dictionary:
	if blob.is_empty() or blob.size()>33554432:return {"ok":false}
	var text:String=blob.get_string_from_utf8()
	if text.to_utf8_buffer()!=blob:return {"ok":false}
	var sub:=RegEx.new();var node:=RegEx.new();var ref:=RegEx.new()
	if sub.compile('^\\[sub_resource type="(StandardMaterial3D|BoxMesh)" id="([A-Za-z0-9_]+)"\\]$')!=OK:return {"ok":false}
	if node.compile('^\\[node name="([A-Za-z0-9_]+)" type="(Node3D|MeshInstance3D|Marker3D)"(?: parent="([A-Za-z0-9_./]+)")? unique_id=([1-9][0-9]{0,9})\\]$')!=OK:return {"ok":false}
	if ref.compile('^(material|mesh) = SubResource\\("([A-Za-z0-9_]+)"\\)$')!=OK:return {"ok":false}
	var ids:Dictionary={};var types:Dictionary={};var node_ids:Dictionary={};var node_paths:Dictionary={};var used:Dictionary={}
	var output:=PackedStringArray();var references:=0;var lines:=text.split("\n",true)
	if lines.is_empty() or lines[0]!="[gd_scene format=3]":return {"ok":false}
	for idx in lines.size():
		var line:String=lines[idx]
		if idx==0:output.append(line);continue
		if line.begins_with("[sub_resource"):
			var declared:=sub.search(line)
			if declared==null or not node_paths.is_empty():return {"ok":false}
			var original:String=declared.get_string(2)
			if ids.has(original):return {"ok":false}
			var token:String="__RESOURCE_%04d"%ids.size()
			ids[original]=token;types[original]=declared.get_string(1)
			output.append(line.substr(0,declared.get_start(2))+token+line.substr(declared.get_end(2)))
		elif line.begins_with("[node"):
			var declared:=node.search(line)
			if declared==null:return {"ok":false}
			var uid:int=int(declared.get_string(4))
			if uid<=0 or node_ids.has(uid):return {"ok":false}
			var name:String=declared.get_string(1);var parent:String=declared.get_string(3);var path:String
			if node_paths.is_empty():
				if not parent.is_empty() or name!="WorldForgeBlockout" or declared.get_string(2)!="Node3D":return {"ok":false}
				path="."
			else:
				if parent.is_empty() or not node_paths.has(parent):return {"ok":false}
				path=name if parent=="." else parent+"/"+name
			if node_paths.has(path):return {"ok":false}
			node_ids[uid]=true;node_paths[path]=true
			var start:int=declared.get_start(4)-" unique_id=".length()
			output.append(line.substr(0,start)+line.substr(declared.get_end(4)))
		elif line.strip_edges().begins_with("[") or line.contains("ExtResource"):
			return {"ok":false}
		elif line.contains("SubResource"):
			var used_ref:=ref.search(line)
			if used_ref==null:return {"ok":false}
			var original:String=used_ref.get_string(2)
			var expected_type:String="StandardMaterial3D" if used_ref.get_string(1)=="material" else "BoxMesh"
			if not ids.has(original) or types[original]!=expected_type:return {"ok":false}
			used[original]=true;references+=1
			output.append(line.substr(0,used_ref.get_start(2))+str(ids[original])+line.substr(used_ref.get_end(2)))
		else:
			output.append(line)
	if ids.is_empty() or node_paths.is_empty() or used.size()!=ids.size():return {"ok":false}
	return {"ok":true,"text":"\n".join(output),"resources":ids.size(),"references":references,"nodes":node_paths.size()}

func canonical_negative_controls(blob:PackedByteArray,reference:Dictionary):
	var text:=blob.get_string_from_utf8()
	var original:="transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 36, -0.14, 24)"
	var moved:String=text.replace(original,"transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 37, -0.14, 24)")
	var geometry:=canonical_scene(moved.to_utf8_buffer())
	expect(moved!=text and geometry.ok and geometry.text!=reference.get("text",""),"canonical comparison detects changed real geometry in memory")
	var rx:=RegEx.new()
	if rx.compile('SubResource\\("([A-Za-z0-9_]+)"\\)')!=OK:
		expect(false,"compile negative control");return
	var match_ref:=rx.search(text)
	if match_ref==null:
		expect(false,"find actual reference");return
	var broken:String=text.substr(0,match_ref.get_start(1))+"__MISSING_RESOURCE"+text.substr(match_ref.get_end(1))
	expect(not canonical_scene(broken.to_utf8_buffer()).ok,"canonical comparison refuses broken reference in memory")
	var sub:=RegEx.new()
	if sub.compile('(?m)^\\[sub_resource type="(?:StandardMaterial3D|BoxMesh)" id="([A-Za-z0-9_]+)"\\]$')!=OK:
		expect(false,"compile duplicate declaration control");return
	var matches:=sub.search_all(text)
	if matches.size()<2:
		expect(false,"find declarations");return
	var a:RegExMatch=matches[0];var b:RegExMatch=matches[1]
	var duplicate:String=text.substr(0,b.get_start(1))+a.get_string(1)+text.substr(b.get_end(1))
	expect(not canonical_scene(duplicate.to_utf8_buffer()).ok,"canonical comparison refuses duplicate declaration in memory")

func export_pair(screen,dir:String,suffix:String)->Dictionary:
	var json:String=dir.path_join(suffix+".json")
	var scene:String=dir.path_join(suffix+".tscn")
	screen.action="save";screen._chosen(json)
	screen.action="scene";screen._chosen(scene)
	return {"json":FileAccess.get_file_as_bytes(json),"scene":FileAccess.get_file_as_bytes(scene)}

func send_key(code:Key,shift:bool=false):
	var key:=InputEventKey.new();key.keycode=code;key.physical_keycode=code;key.shift_pressed=shift;key.pressed=true
	root.push_input(key)
	key=InputEventKey.new();key.keycode=code;key.physical_keycode=code;key.shift_pressed=shift;key.pressed=false
	root.push_input(key)

func within(screen,control:Control)->bool:
	var outer:Rect2=screen.main_panel.get_global_rect()
	var inner:Rect2=control.get_global_rect()
	return inner.position.x>=outer.position.x-.5 and inner.position.y>=outer.position.y-.5 and inner.end.x<=outer.end.x+.5 and inner.end.y<=outer.end.y+.5

func _run():
	var src:=F.read_json("res://examples/market.plan.json")
	var expected:=F.read_json("res://tests/parcel_expected.json")
	expect(src.ok and expected.ok,"neutral source and independently frozen probe available")
	if not src.ok or not expected.ok:_finish();return
	var before:String=T.json_text(src.value)
	var checked:=PP.analyze(src.value)
	expect(checked.ok,"valid complete neutral source accepts transient preview")
	if not checked.ok:_finish();return
	var preview:Dictionary=checked.value
	expect(preview.source_pin==PP.pin(src.value) and T.json_text(src.value)==before,"source exact and overlay pinned to source")
	expect(R.normalized(preview.metrics)==R.normalized(expected.value.metrics),"every independent probe metric exact")
	expect(preview.metrics.proposal_count==13 and preview.metrics.proposed_extra_cells==75 and preview.metrics.hold_count==3,"13/16, +75 cells, three HOLD")
	for expected_row in expected.value.rows:
		var actual:=lookup(preview.rows,expected_row.id)
		expect(R.normalized(actual)==R.normalized(expected_row),"independent per-ID complete canonical probe: "+str(expected_row.id))
	expect(audit_cells(src.value,preview),"independent no footprint/road/reserve/bounds/pairwise conflict and connected envelopes")
	expect(not preview.metrics.physical_access_verified and preview.metrics.separate_water_mask=="NOT_EXPOSED_BY_SOURCE","no physical or separate water evidence inferred")
	var repeated:=PP.analyze(src.value)
	expect(repeated.ok and T.json_text(repeated.value)==T.json_text(preview),"deterministic exact replay")
	var malformed:Dictionary=src.value.duplicate(true)
	var door_road:Array=lookup(preview.rows,"B002").front_road_cell
	for i in range(malformed.roads.size()):
		if F.as_vec(malformed.roads[i])==F.as_vec(door_road):malformed.roads.remove_at(i);break
	expect(not F.validate(malformed).ok and not PP.analyze(malformed).ok,"missing actual door frontage refuses entire invalid source")
	var enclosed:=empty_approach()
	var denied:=PP.analyze(enclosed)
	expect(F.validate(enclosed).ok and denied.ok and denied.value.metrics.proposal_count==0 and denied.value.rows[0].status==PP.NO_ROUTE,"valid internal road without boundary remains HOLD")
	var disconnected:=enclosed.duplicate(true);disconnected.roads.append([12,9])
	expect(not PP.analyze(disconnected).ok,"disconnected road source refused entirely")
	var bad:Dictionary=src.value.duplicate(true);bad.buildings[0].door=bad.buildings[1].door.duplicate()
	expect(not PP.analyze(bad).ok,"invalid overlap or variant refused entirely")
	var parent:String=OS.get_environment("WORLD_FORGE_QA_DIR")
	if parent.is_empty():parent=ProjectSettings.globalize_path("user://")
	var dest:String=parent.path_join("parcel_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	expect(not DirAccess.dir_exists_absolute(dest) and DirAccess.make_dir_recursive_absolute(dest)==OK,"new test output folder")
	var actual_frames:bool=OS.get_environment("WORLD_FORGE_GUI_CAPTURE")=="1"
	root.size=Vector2i(1140,760)
	var screen=MAIN.instantiate();root.add_child(screen)
	await process_frame;await process_frame
	expect(not screen.parcel_button.button_pressed and screen.map.parcel_preview.is_empty() and screen.parcel_button.visible,"opt-in defaults OFF")
	expect(T.json_text(screen.plan)==before,"startup example is exact source")
	var old_undo:String=T.json_text(screen.previous_plan)
	var prior_files:=export_pair(screen,dest,"original")
	expect(not prior_files.json.is_empty() and not prior_files.scene.is_empty(),"existing plan and TSCN export available")
	if actual_frames:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("parcel_off_ru_1140.png")),"native baseline RU frame")
	screen.parcel_button.grab_focus();await process_frame
	expect(root.gui_get_focus_owner()==screen.parcel_button and screen.parcel_button.focus_mode==Control.FOCUS_ALL,"toggle reachable by keyboard focus")
	send_key(KEY_ENTER);await process_frame
	expect(screen.parcel_button.button_pressed and not screen.map.parcel_preview.is_empty(),"Enter turns preview ON")
	expect(T.json_text(screen.plan)==before and T.json_text(screen.previous_plan)==old_undo and screen.map.parcel_cells.size()==75,"preview doesn't modify source or undo, correct overlay count")
	expect(screen.parcel_summary.text.contains("13/16") and screen.parcel_summary.text.contains("75") and screen.parcel_summary.text.contains("H"),"Russian summary displays true counts and HOLD")
	expect(within(screen,screen.parcel_button) and within(screen,screen.parcel_summary) and within(screen,screen.map),"changed controls fit at 1140x760")
	if actual_frames:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("parcel_on_ru_1140.png")),"native actual RU proposal frame")
	var after_files:=export_pair(screen,dest,"with-preview")
	expect(after_files.json==prior_files.json,"active preview excluded from actual original JSON export byte-for-byte")
	var scene_before:=canonical_scene(prior_files.scene);var scene_after:=canonical_scene(after_files.scene)
	expect(scene_before.ok and scene_after.ok and scene_before.get("resources")==30 and scene_after.get("resources")==30 and scene_before.get("nodes")==380 and scene_after.get("nodes")==380 and scene_before.get("references")==359 and scene_after.get("references")==359 and scene_before.get("text")!=null and scene_before.get("text")==scene_after.get("text"),"complete canonical TSCN unchanged, excluding only validated generated IDs")
	canonical_negative_controls(prior_files.scene,scene_before)
	# Projection remains identical to the underlying plan cell, also after resize.
	root.size=Vector2i(1280,720);await process_frame;await process_frame
	var projected:=true
	for cell:Vector2i in screen.map.parcel_cells:
		if screen.map.cell_at(screen.map.origin+(Vector2(cell)+Vector2(.5,.5))*screen.map.scale_px)!=cell:projected=false
	expect(projected and within(screen,screen.parcel_summary) and within(screen,screen.parcel_button),"resized map preserves projection and controls fit")
	screen.map.select_building("B002");screen.map.picked.emit(screen.map.by_id["B002"]);await process_frame
	expect(screen.inspector.text.contains("H") and screen.inspector.text.contains("непрямоугольный"),"selected HOLD keeps actual module and reason")
	screen.lang.pressed.emit();await process_frame
	expect(screen.parcel_button.button_pressed and screen.map.selected=="B002" and T.json_text(screen.plan)==before and screen.inspector.text.contains("non-rectangular") and screen.parcel_summary.text.contains("No land rights"),"EN switch preserves preview source and selection, localized HOLD and limits")
	if actual_frames:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("parcel_hold_en_1280.png")),"native actual EN selected HOLD frame")
	var undo_before:String=T.json_text(screen.previous_plan)
	screen._edit("delete");await process_frame
	expect(T.json_text(screen.plan)==before and T.json_text(screen.previous_plan)==undo_before and T.json_text(screen.map.parcel_preview)==T.json_text(preview),"rejected quota edit recomputes overlay without changing source/undo")
	var reserve_cell:Vector2i=F.as_vec(lookup(preview.rows,"B001").additional_cells[0])
	screen.mask_button.button_pressed=true;screen._paint(reserve_cell,true);await process_frame
	expect(T.json_text(screen.plan)!=before and screen.map.parcel_preview.source_pin==PP.pin(screen.plan) and not screen.map.parcel_cells.has(reserve_cell),"real reserve edit recalculates without covering reserve")
	var reserve_stamp:String=T.json_text(screen.plan);var edit_undo:String=T.json_text(screen.previous_plan)
	var road:Vector2i=F.as_vec(screen.plan.roads[0]);screen._paint(road,true);await process_frame
	expect(T.json_text(screen.plan)==reserve_stamp and T.json_text(screen.previous_plan)==edit_undo and screen.map.parcel_preview.source_pin==PP.pin(screen.plan),"rejected road reservation preserves source/undo and refreshes")
	screen.mask_button.button_pressed=false;screen._undo();await process_frame
	expect(T.json_text(screen.plan)==before and T.json_text(screen.map.parcel_preview)==T.json_text(preview),"undo restores exact proposed cells")
	screen._load_example(2);await process_frame
	expect(screen.parcel_button.button_pressed and screen.map.parcel_preview.source_pin==PP.pin(screen.plan),"reload valid free-layout plan recomputes as opt-in")
	screen._undo();await process_frame
	expect(T.json_text(screen.plan)==before and T.json_text(screen.map.parcel_preview)==T.json_text(preview),"reload undo restores exact geometry")
	screen.use_plan(enclosed);await process_frame
	expect(screen.map.parcel_cells.is_empty() and screen.parcel_summary.text.contains("0/1") and screen.parcel_summary.text.contains("H (held): 1"),"empty boundary-approach state visible, no proposals")
	screen.map.select_building("B001");screen.map.picked.emit(screen.map.by_id["B001"]);await process_frame
	expect(screen.inspector.text.contains("no grid road route to boundary"),"explicit localized reason for empty boundary approach")
	if actual_frames:
		await RenderingServer.frame_post_draw
		expect(capture(dest.path_join("parcel_empty_en_1280.png")),"native actual refused/empty geometry frame")
	screen.parcel_button.grab_focus();await process_frame
	send_key(KEY_TAB);await process_frame
	expect(root.gui_get_focus_owner()!=screen.parcel_button and root.gui_get_focus_owner()!=null,"Tab moves onward from toggle")
	send_key(KEY_TAB,true);await process_frame
	expect(root.gui_get_focus_owner()==screen.parcel_button,"Shift+Tab returns to toggle")
	send_key(KEY_ESCAPE);await process_frame
	expect(not screen.parcel_button.button_pressed and screen.map.parcel_preview.is_empty(),"Escape clears only the focused transient preview")
	expect(T.json_text(screen.plan)==T.json_text(enclosed),"toggle off changes no plan data")
	screen.queue_free();await process_frame
	_finish()
