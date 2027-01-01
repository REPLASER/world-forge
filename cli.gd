extends SceneTree
const F=preload("res://core/forge.gd")
const S=preload("res://core/scene_export.gd")

func _initialize():
	var args:=OS.get_cmdline_user_args()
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
		fail("generate CATALOG SEED WIDTH HEIGHT TARGET OUTPUT [MASK_JSON] | validate PLAN | scene PLAN SCALE_M OUTPUT.tscn")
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

func fail(message:String):
	printerr(message)
	quit(2)

