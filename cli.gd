extends SceneTree
const F=preload("res://core/forge.gd")
const S=preload("res://core/scene_export.gd")
const R=preload("res://core/region.gd")
const P=preload("res://core/project.gd")
const M=preload("res://core/metric.gd")
const A=preload("res://core/atlas.gd")
const G=preload("res://core/profile.gd")
const B=preload("res://core/bundle.gd")
const T=preload("res://core/terrain.gd")
const Q=preload("res://core/siting.gd")
const C=preload("res://core/corridor.gd")
const W=preload("res://core/studio.gd")
const H=preload("res://core/hydrology.gd")
const D=preload("res://core/adoption.gd")
const RULES=preload("res://core/ruleset.gd")
const COVERAGE=preload("res://core/plausibility.gd")
const TYPED=preload("res://core/typed_plan.gd")

func _initialize():
	var args:=OS.get_cmdline_user_args()
	if args.size()==4 and args[0] in ["typed-plan","validate-typed-plan"]:
		var rules:=F.read_json(args[1]);var scenario:=F.read_json(args[2])
		if not rules.ok:fail(rules.error);return
		if not scenario.ok:fail(scenario.error);return
		if args[0]=="validate-typed-plan":
			var report:=F.read_json(args[3])
			if not report.ok:fail(report.error);return
			var verified:=TYPED.audit(rules.value,scenario.value,report.value)
			if not verified.ok:fail(verified.error);return
			print(JSON.stringify(verified));quit(0);return
		var plan:=TYPED.solve(rules.value,scenario.value)
		if not plan.ok:fail(plan.error);return
		var saved:=write_review(args[3],plan.value)
		if not saved.ok:fail(saved.error);return
		print(JSON.stringify({"ok":true,"scope":plan.value.scope,"status":plan.value.status,"conserved":plan.value.conserved,"physical_or_service_authority":false}));quit(0);return
	# Optional author review commands; no existing solver or schema changes.
	if args.size()==3 and args[0]=="ruleset-check":
		var doc:=F.read_json(args[1])
		if not doc.ok:fail(doc.error);return
		var checked:=RULES.checked(doc.value)
		if not checked.ok:fail(checked.error);return
		var saved:=write_review(args[2],checked.value)
		if not saved.ok:fail(saved.error);return
		print(JSON.stringify({"ok":true,"scope":checked.value.scope,"ruleset_id":checked.value.ruleset_id,"resource_count":checked.value.resource_count,"physical_or_service_authority":false}));quit(0);return
	if args.size()==5 and args[0]=="plausibility-review":
		var profile:=F.read_json(args[1]);var scenario:=F.read_json(args[2]);var report:=F.read_json(args[3])
		for item in [profile,scenario,report]:
			if not item.ok:fail(item.error);return
		var checked:=COVERAGE.inspect(profile.value,scenario.value,report.value)
		if not checked.ok:fail(checked.error);return
		var saved:=write_review(args[4],checked.value)
		if not saved.ok:fail(saved.error);return
		print(JSON.stringify({"ok":true,"scope":checked.value.scope,"resource_count":checked.value.summary.resources_listed,"regional_complete":checked.value.regional_complete,"replayed":checked.value.replayed,"physical_or_service_authority":false}));quit(0);return
	if args.size()==3 and args[0]=="adoption-template":
		var preset:=F.read_json(args[1])
		if not preset.ok:fail(preset.error);return
		var template:=D.template(preset.value)
		if not template.ok:fail(template.error);return
		var saved:=T.write_new(args[2],"json",T.json_text(template.value))
		if not saved.ok:fail(saved.error);return
		print(JSON.stringify({"ok":true,"template_only":true,"approval":false,"stock_inferred":false}));quit(0);return
	if args.size()==4 and (args[0] in ["world-adopt","validate-adoption"]):
		var preset:=F.read_json(args[1]);var author:=F.read_json(args[2])
		if not preset.ok:fail(preset.error);return
		if not author.ok:fail(author.error);return
		var result:Dictionary=D.export_folder(preset.value,author.value,args[3]) if args[0]=="world-adopt" else D.validate_folder(preset.value,author.value,args[3])
		if not result.ok:fail(result.error);return
		print(JSON.stringify(result));quit(0);return

	if (args.size()==3 and args[0] in ["world-hydrology","validate-hydrology"]) or (args.size()==4 and args[0]=="world-hydrology-map"):
		var preset:=F.read_json(args[1])
		if not preset.ok:fail(preset.error);return
		var built:=W.generate(preset.value)
		if not built.ok:fail(built.error);return
		if args[0]=="validate-hydrology":
			var proof:=F.read_json(args[2])
			if not proof.ok:fail(proof.error);return
			var verified:=H.audit(built.terrain,proof.value)
			if not verified.ok:fail(verified.error);return
			print(JSON.stringify(verified));quit(0);return
		var analysis:=H.analyze(built.terrain)
		if not analysis.ok:fail(analysis.error);return
		var saved:Dictionary
		if args[0]=="world-hydrology":
			saved=T.write_new(args[2],"json",T.json_text(analysis.value))
		else:
			if args[2] not in ["grid","cartographic"]:fail("Hydrology map style must be grid or cartographic.");return
			var body:String=H.svg_text(built.terrain,analysis.value,args[2]=="cartographic")
			if body.is_empty():fail("Hydrology map unavailable or oversized.");return
			saved=T.write_new(args[3],"svg",body)
		if not saved.ok:fail(saved.error);return
		print(JSON.stringify({"ok":true,"status":analysis.value.status,"summary":analysis.value.summary,"physical_or_service_authority":false}));quit(0);return
	if args.size()==5 and args[0]=="world-map":
		if args[2] not in ["terrain","sites","corridors"] or args[3] not in ["grid","cartographic"]:fail("Expected world-map PRESET terrain|sites|corridors grid|cartographic OUTPUT.svg");return
		var doc:=F.read_json(args[1])
		if not doc.ok:fail(doc.error);return
		var built:=W.generate(doc.value)
		if not built.ok:fail(built.error);return
		var saved:=W.save_map(built,args[2],args[3]=="cartographic",args[4])
		if not saved.ok:fail(saved.error);return
		print(JSON.stringify({"ok":true,"stage":args[2],"style":args[3],"presentation_only":true,"terrain_samples_changed":0}));quit(0);return
	if args.size()==3 and (args[0] in ["world-build","validate-world"]):
		var doc:=F.read_json(args[1])
		if not doc.ok:fail(doc.error);return
		var result:Dictionary=W.export_folder(doc.value,args[2]) if args[0]=="world-build" else W.validate_folder(doc.value,args[2])
		if not result.ok:fail(result.error);return
		print(JSON.stringify(result));quit(0);return

	if (args.size()==7 and (args[0] in ["corridor-generate","corridor-preview","validate-corridors"])) or (args.size()==8 and args[0]=="corridor-atlas"):
		var tp:=F.read_json(args[1]);var tr:=F.read_json(args[2]);var sp:=F.read_json(args[3]);var sr:=F.read_json(args[4]);var cp:=F.read_json(args[5])
		for item in [tp,tr,sp,sr,cp]:
			if not item.ok:fail(item.error);return
		var proposed:=C.generate(tp.value,tr.value,sp.value,sr.value,cp.value)
		if not proposed.ok:fail(proposed.error);return
		if args[0]=="validate-corridors" or args[0]=="corridor-atlas":
			var proof:=F.read_json(args[6])
			if not proof.ok:fail(proof.error);return
			if R.normalized(proposed.value)!=R.normalized(proof.value):fail("Corridor report differs from exact input replay.");return
			if args[0]=="validate-corridors":print(JSON.stringify({"ok":true,"summary":proposed.value.summary}));quit(0);return
			var scaffold:=T.write_new(args[7],"json",T.json_text(C.atlas_scaffold(proposed.siting,proposed.value)))
			if not scaffold.ok:fail(scaffold.error);return
			print(JSON.stringify({"ok":true,"candidate_scaffold_only":true,"project":null,"roads_approved":0}));quit(0);return
		var saved:Dictionary=T.write_new(args[6],"svg",C.svg_text(proposed.terrain,proposed.siting,proposed.value)) if args[0]=="corridor-preview" else T.write_new(args[6],"json",T.json_text(proposed.value))
		if not saved.ok:fail(saved.error);return
		print(JSON.stringify({"ok":true,"summary":proposed.value.summary,"candidate_only":true}));quit(0);return

	if (args.size()==5 and (args[0] in ["site-generate","site-preview","validate-sites"])) or (args.size()==6 and args[0]=="site-atlas"):
		var tp:=F.read_json(args[1]);var tr:=F.read_json(args[2]);var sp:=F.read_json(args[3])
		if not tp.ok:fail(tp.error);return
		if not tr.ok:fail(tr.error);return
		if not sp.ok:fail(sp.error);return
		if args[0]=="validate-sites" or args[0]=="site-atlas":
			var proof:=F.read_json(args[4])
			if not proof.ok:fail(proof.error);return
			var verified:=Q.audit(tp.value,tr.value,sp.value,proof.value)
			if not verified.ok:fail(verified.error);return
			if args[0]=="validate-sites":print(JSON.stringify(verified));quit(0);return
			var output:=T.write_new(args[5],"json",T.json_text(Q.atlas_scaffold(proof.value)))
			if not output.ok:fail(output.error);return
			print(JSON.stringify({"ok":true,"candidate_scaffold_only":true,"project":null,"roads_generated":0}));quit(0);return
		var proposals:=Q.generate(tp.value,tr.value,sp.value)
		if not proposals.ok:fail(proposals.error);return
		var output:Dictionary=T.write_new(args[4],"svg",Q.svg_text(proposals.terrain,proposals.value)) if args[0]=="site-preview" else T.write_new(args[4],"json",T.json_text(proposals.value))
		if not output.ok:fail(output.error);return
		print(JSON.stringify({"ok":true,"summary":proposals.value.summary,"candidate_only":true}));quit(0);return

	if (args.size()==3 and (args[0] in ["terrain-generate","terrain-preview","validate-terrain"])) or (args.size()==4 and args[0]=="terrain-mesh"):
		var spec:=F.read_json(args[1])
		if not spec.ok:fail(spec.error);return
		if args[0]=="validate-terrain" or args[0]=="terrain-mesh":
			var proof:=F.read_json(args[2])
			if not proof.ok:fail(proof.error);return
			var verified:=T.audit(spec.value,proof.value)
			if not verified.ok:fail(verified.error);return
			if args[0]=="validate-terrain":print(JSON.stringify(verified));quit(0);return
			var mesh:=T.write_new(args[3],"obj",T.obj_text(proof.value))
			if not mesh.ok:fail(mesh.error);return
			print(JSON.stringify({"ok":true,"vertices":proof.value.summary.samples,"faces":2*(int(proof.value.parameters.width)-1)*(int(proof.value.parameters.height)-1),"local_metres":true}));quit(0);return
		var terrain:=T.generate(spec.value)
		if not terrain.ok:fail(terrain.error);return
		var saved:Dictionary=T.write_new(args[2],"svg",T.svg_text(terrain.value)) if args[0]=="terrain-preview" else T.write_new(args[2],"json",T.json_text(terrain.value))
		if not saved.ok:fail(saved.error);return
		print(JSON.stringify({"ok":true,"summary":terrain.value.summary,"design_only":true}));quit(0);return

	if args.size()==4 and (args[0]=="bundle-export" or args[0]=="validate-bundle"):
		var source:=A.read_source(args[1])
		if not source.ok:fail(source.error);return
		var proof:=A.read_report(args[2])
		if not proof.ok:fail(proof.error);return
		var result:Dictionary=B.export_bundle(source,proof.value,args[3],proof.raw_bytes) if args[0]=="bundle-export" else B.validate_bundle(source,proof.value,args[3],proof.raw_bytes)
		if not result.ok:fail(result.error);return
		if args[0]=="bundle-export":print("Bundle excludes original source bytes; derived authored geometry, IDs and names may still be sensitive.")
		print(JSON.stringify(result));quit(0);return

	if args.size()==4 and (args[0]=="profile-compile" or args[0]=="validate-profile"):
		var profile:=F.read_json(args[1])
		var scenario:=F.read_json(args[2])
		if not profile.ok:fail(profile.error);return
		if not scenario.ok:fail(scenario.error);return
		if args[0]=="validate-profile":
			var existing:=F.read_json(args[3])
			if not existing.ok:fail(existing.error);return
			var verified:=G.audit(profile.value,scenario.value,existing.value)
			if not verified.ok:fail(verified.error);return
			print(JSON.stringify(verified));quit(0);return
		if FileAccess.file_exists(args[3]):fail("Output exists. Choose a new file.");return
		var result:=G.compile(profile.value,scenario.value)
		if not result.ok:fail(result.error);return
		var saved:=R.write_result(args[3],result.value)
		if not saved.ok:fail(saved.error);return
		print(JSON.stringify({"ok":true,"profile_id":profile.value.id,"sites":result.value.sites.size(),"routes":result.value.region.routes.size(),"design_spec_only":true}));quit(0);return

	if args.size()==3 and (args[0]=="atlas" or args[0]=="atlas-preview" or args[0]=="validate-atlas"):
		var source:=A.read_source(args[1])
		if not source.ok:fail(source.error);return
		if args[0]=="validate-atlas":
			var proof:=A.read_report(args[2])
			if not proof.ok:fail(proof.error);return
			var verified:=A.audit_source(source,proof.value,proof.raw_bytes)
			if not verified.ok:fail(verified.error);return
			print(JSON.stringify(verified));quit(0);return
		if FileAccess.file_exists(args[2]):fail("Output exists. Choose a new file.");return
		var result:=A.analyze_source(source)
		if not result.ok:fail(result.error);return
		var saved:Dictionary=A.write_svg(args[2],result.value) if args[0]=="atlas-preview" else A.write_report(args[2],result.value)
		if not saved.ok:fail(saved.error);return
		print("ATLAS DESIGN ONLY | "+str(result.value.status)+" | "+str(result.value.project_status))
		if args[0]=="atlas":print("Report includes complete original source bytes. Do not share private inputs.")
		print(JSON.stringify({"ok":true,"status":result.value.status,"project_status":result.value.project_status,"errors":result.value.errors,"holds":result.value.holds,"source_sha256":result.value.source_sha256}))
		quit(0);return
	if args.size()==5 and args[0]=="atlas-site":
		var source:=A.read_source(args[1])
		if not source.ok:fail(source.error);return
		var proof:=A.read_report(args[2])
		if not proof.ok:fail(proof.error);return
		var saved:=A.project_site(source,proof.value,args[3],args[4],proof.raw_bytes)
		if not saved.ok:fail(saved.error);return
		print(JSON.stringify(saved));quit(0);return
	if args.size()==3 and (args[0]=="metric" or args[0]=="metric-preview" or args[0]=="validate-metric"):
		var source:=M.read_source(args[1])
		if not source.ok:fail(source.error);return
		if args[0]=="validate-metric":
			var proof:=M.read_metric_report(args[2],source)
			if not proof.ok:fail(proof.error);return
			var verified:=M.audit_source(source,proof.value,proof.get("raw_bytes",PackedByteArray()))
			if not verified.ok:fail(verified.error);return
			print(JSON.stringify(verified))
			quit(0);return
		if FileAccess.file_exists(args[2]):fail("Output exists. Choose a new file.");return
		var result:=M.analyze_source(source)
		if not result.ok:fail(result.error);return
		var saved:Dictionary=M.write_svg(args[2],source.data,result.value) if args[0]=="metric-preview" else M.write_report(args[2],result.value)
		if not saved.ok:fail(saved.error);return
		print(M.readable(result.value))
		print(JSON.stringify({"ok":true,"status":result.value.status,"errors":result.value.errors,"holds":result.value.holds,"source_sha256":source.sha256}))
		quit(0);return
	if args.size()==3 and args[0]=="project":
		if FileAccess.file_exists(args[2]):fail("Output exists. Choose a new file.");return
		var spec:=F.read_json(args[1])
		if not spec.ok:fail(spec.error);return
		var result:=P.solve(spec.value)
		if not result.ok:fail(result.error);return
		var saved:=R.write_result(args[2],result.value)
		if not saved.ok:fail(saved.error);return
		print(P.readable(result.value))
		print(JSON.stringify({"ok":true,"regional_complete":result.value.regional_complete,"all_local_plans_generated":result.value.all_local_plans_generated,"realized_capacity_warnings":result.value.realized_capacity_warnings}))
		quit(0)
		return
	if args.size()==3 and args[0]=="validate-project":
		var spec:=F.read_json(args[1])
		var report:=F.read_json(args[2])
		if not spec.ok:fail(spec.error);return
		if not report.ok:fail(report.error);return
		var valid:=P.audit(spec.value,report.value)
		if not valid.ok:fail(valid.error);return
		print(JSON.stringify(valid))
		quit(0)
		return
	if args.size()==4 and args[0]=="project-site":
		if FileAccess.file_exists(args[3]):fail("Output exists. Choose a new file.");return
		var report:=F.read_json(args[1])
		if not report.ok:fail(report.error);return
		var extracted:=P.extract(report.value,args[2])
		if not extracted.ok:fail(extracted.error);return
		var saved:=F.write_plan(args[3],extracted.value)
		if not saved.ok:fail(saved.error);return
		print(JSON.stringify(F.validate(extracted.value)))
		quit(0)
		return
	if args.size()==3 and args[0]=="region":
		if FileAccess.file_exists(args[2]):fail("Output exists. Choose a new file.");return
		var input:=F.read_json(args[1])
		if not input.ok:fail(input.error);return
		var solved:=R.solve(input.value)
		if not solved.ok:fail(solved.error);return
		var saved:=R.write_result(args[2],solved.value)
		if not saved.ok:fail(saved.error);return
		print(R.readable(solved.value))
		print(JSON.stringify({"ok":true,"complete":solved.value.complete,"conserved":solved.value.conserved,"route_capacity_ok":solved.value.route_capacity_ok}))
		quit(0)
		return
	if args.size()==3 and args[0]=="validate-region":
		var specification:=F.read_json(args[1])
		var proof:=F.read_json(args[2])
		if not specification.ok:fail(specification.error);return
		if not proof.ok:fail(proof.error);return
		var verified:=R.audit(specification.value,proof.value)
		if not verified.ok:fail(verified.error);return
		print(JSON.stringify(verified))
		quit(0)
		return
	if (args.size()==7 or args.size()==8) and args[0]=="program":
		if FileAccess.file_exists(args[6]):fail("Output exists. Choose a new file.");return
		for i in range(2,5):
			if not args[i].is_valid_int():fail("Invalid integer: "+args[i]);return
		var cat:=F.read_json(args[1])
		var brief:=F.read_json(args[5])
		if not cat.ok:fail(cat.error);return
		if not brief.ok:fail(brief.error);return
		var reserve:Variant=[]
		if args.size()==8:
			var mr:=F.read_json(args[7])
			if not mr.ok:fail(mr.error);return
			reserve=mr.value
		var made:=F.generate_program(cat.value,args[2].to_int(),args[3].to_int(),args[4].to_int(),brief.value,reserve)
		if not made.ok:fail(made.error);return
		var written:=F.write_plan(args[6],made.value)
		if not written.ok:fail(written.error);return
		print(JSON.stringify(F.validate(made.value)))
		quit(0)
		return
	if args.size()==4 and args[0]=="scene":
		if FileAccess.file_exists(args[3]): fail("Output exists. Choose a new file."); return
		if not args[2].is_valid_float(): fail("Invalid cell size.");return
		var scene_input:=F.read_json(args[1])
		if not scene_input.ok: fail(scene_input.error); return
		var exported:=S.write_scene(args[3],scene_input.value,args[2].to_float())
		if not exported.ok: fail(exported.error);return
		print(JSON.stringify(exported))
		quit(0)
		return
	if args.size()==2 and args[0]=="validate":
		var read:=F.read_json(args[1])
		if not read.ok: fail(read.error); return
		var checks:=F.validate(read.value)
		if not checks.ok: fail(checks.error); return
		print(JSON.stringify(checks))
		quit(0)
		return
	if (args.size()!=7 and args.size()!=8) or args[0]!="generate":
		fail("generate CATALOG SEED WIDTH HEIGHT TARGET OUTPUT [MASK_JSON] | program CATALOG SEED WIDTH HEIGHT BRIEF OUTPUT [MASK_JSON] | validate PLAN | scene PLAN SCALE_M OUTPUT.tscn | region INPUT OUTPUT.json | validate-region INPUT RESULT | project SPEC OUTPUT.json | validate-project SPEC REPORT | project-site REPORT SITE OUTPUT.json | metric SITE OUTPUT.json | metric-preview SITE OUTPUT.svg | validate-metric SITE REPORT | atlas SOURCE OUTPUT.json | atlas-preview SOURCE OUTPUT.svg | validate-atlas SOURCE REPORT | atlas-site SOURCE REPORT SITE_ID OUTPUT.json_OR_tscn | profile-compile PROFILE SCENARIO OUTPUT.json | validate-profile PROFILE SCENARIO PROJECT.json | bundle-export ATLAS_SOURCE REPORT NEW_DIRECTORY | validate-bundle ATLAS_SOURCE REPORT DIRECTORY | terrain-generate PARAMS OUTPUT.json | terrain-preview PARAMS OUTPUT.svg | validate-terrain PARAMS RESULT.json | terrain-mesh PARAMS RESULT.json OUTPUT.obj | site-generate TERRAIN_PARAMS TERRAIN_RESULT REQUESTS OUTPUT.json | site-preview TERRAIN_PARAMS TERRAIN_RESULT REQUESTS OUTPUT.svg | validate-sites TERRAIN_PARAMS TERRAIN_RESULT REQUESTS REPORT.json | site-atlas TERRAIN_PARAMS TERRAIN_RESULT REQUESTS REPORT.json OUTPUT.json | corridor-generate TERRAIN_PARAMS TERRAIN_RESULT SITE_REQUESTS SITE_REPORT CORRIDORS OUTPUT.json | corridor-preview TERRAIN_PARAMS TERRAIN_RESULT SITE_REQUESTS SITE_REPORT CORRIDORS OUTPUT.svg | validate-corridors TERRAIN_PARAMS TERRAIN_RESULT SITE_REQUESTS SITE_REPORT CORRIDORS REPORT.json | corridor-atlas TERRAIN_PARAMS TERRAIN_RESULT SITE_REQUESTS SITE_REPORT CORRIDORS REPORT.json OUTPUT.json | world-hydrology PRESET REPORT.json | validate-hydrology PRESET REPORT.json | world-hydrology-map PRESET grid|cartographic OUTPUT.svg | world-map PRESET STAGE STYLE OUTPUT.svg | world-build PRESET NEW_FOLDER | validate-world PRESET FOLDER | adoption-template PRESET OUTPUT.json | world-adopt PRESET AUTHOR_JSON NEW_FOLDER | validate-adoption PRESET AUTHOR_JSON FOLDER | ruleset-check RULESET OUTPUT.json | plausibility-review PROFILE SCENARIO PROJECT_REPORT OUTPUT.json | typed-plan RULESET SCENARIO OUTPUT.json | validate-typed-plan RULESET SCENARIO REPORT.json")
		return
	for i in range(2,6):
		if not args[i].is_valid_int(): fail("Invalid integer: "+args[i]); return
	if FileAccess.file_exists(args[6]): fail("Output exists. Choose a new file."); return
	var read:=F.read_json(args[1])
	if not read.ok: fail(read.error); return
	var mask: Variant=[]
	if args.size()==8:
		var mask_read:=F.read_json(args[7])
		if not mask_read.ok: fail(mask_read.error); return
		mask=mask_read.value
	var result:=F.generate(read.value,args[2].to_int(),args[3].to_int(),args[4].to_int(),args[5].to_int(),mask)
	if not result.ok: fail(result.error); return
	var saved:=F.write_plan(args[6],result.value)
	if not saved.ok: fail(saved.error); return
	print(JSON.stringify(F.validate(result.value)))
	quit(0)

# Review outputs contain authored declarations and can be sensitive. Write
# only to the explicit new local JSON path; never modify source or v3 files.
func write_review(path:String,doc:Dictionary)->Dictionary:
	var body:String=T.json_text(doc)
	if body.to_utf8_buffer().size()>F.MAX_BYTES:return F.issue("Review output exceeds the existing 2 MiB reader limit.")
	return T.write_new(path,"json",body)

func fail(message:String):
	printerr(message)
	quit(2)

