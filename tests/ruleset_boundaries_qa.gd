extends SceneTree
## QA-only boundary controls; not part of the sealed source candidate.
const F=preload("res://core/forge.gd")
const V=preload("res://core/ruleset.gd")
var checks:=0
var failures:=0
func expect(ok:bool,label:String):
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+label)
func run_checks()->bool:
	var fixture:=F.read_json("res://examples/ruleset.fantasy.json")
	expect(fixture.ok,"neutral declaration loads")
	if not fixture.ok:return false
	var original:Dictionary=fixture.value
	var d:Dictionary=original.duplicate(true)
	d.units.append({"id":"million_each","dimension":"count","numerator":1000000,"denominator":1})
	d.units.append({"id":"million_g","dimension":"mass","numerator":1000000,"denominator":1})
	d.conversions[0].from_base=1000000
	d.conversions[0].to_base=1000000
	d.processes[2].inputs[0].amount=1000000
	d.processes[2].inputs[0].unit="million_each"
	d.processes[2].outputs[0].amount=1000000
	d.processes[2].outputs[0].unit="million_g"
	var near:=V.checked(d)
	expect(near.ok,"exact maximum canonical amounts and conversion cross-products 1e18")
	if near.ok:
		expect(near.value.processes[2].inputs[0].base_amount==1000000000000 and near.value.processes[2].outputs[0].base_amount==1000000000000,"max boundary exact integers")
	d.conversions[0].to_base=999999
	expect(not V.checked(d).ok,"near-max unequal cross-products refused")
	d.conversions[0].to_base=1000000
	d.processes[0].outputs[0].amount=1000000000
	d.processes[0].outputs[0].unit="million_g"
	expect(not V.checked(d).ok,"safe intermediate 1e15 beyond canonical bound refused")
	d=original.duplicate(true)
	d.units.append({"id":"third_g","dimension":"mass","numerator":1,"denominator":3})
	d.processes[0].outputs[0].amount=3
	d.processes[0].outputs[0].unit="third_g"
	var one:=V.checked(d)
	expect(one.ok,"three thirds normalize without rounding")
	if one.ok:expect(one.value.processes[0].outputs[0].base_amount==1,"one canonical gram exactly")
	d.processes[0].outputs[0].amount=1
	expect(not V.checked(d).ok,"fractional canonical mass refused")
	d=original.duplicate(true)
	d.units.append({"id":"third_each","dimension":"count","numerator":1,"denominator":3})
	d.services[0].request.amount=3
	d.services[0].request.unit="third_each"
	one=V.checked(d)
	expect(one.ok,"three declared subunits normalize to one discrete request")
	if one.ok:expect(one.value.services[0].request.base_amount==1,"one discrete request exactly")
	d.services[0].request.amount=2
	expect(not V.checked(d).ok,"nonintegral canonical request refused")
	d=original.duplicate(true)
	d.conversions[0].from_base=3;d.conversions[0].to_base=1
	d.processes[2].inputs[0].amount=3;d.processes[2].outputs[0].amount=1
	one=V.checked(d)
	expect(one.ok,"authored 3:1 mapping exact at one-unit output")
	d.processes[2].inputs[0].amount=2
	expect(not V.checked(d).ok,"nonmatching one-unit cross-dimension ratio refused")
	return true
func _initialize():
	if not run_checks():expect(false,"runner completed")
	print("RULESET_BOUNDARIES checks=%d failures=%d"%[checks,failures])
	quit(1 if failures>0 else 0)
