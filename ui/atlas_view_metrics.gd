extends RefCounted
## Source-only proposal for the generated-world Atlas view. Not a generator or saved schema.
## Keep world_studio.sample_center() as the sole actual display transform.
## Callers pass its three measured control-local sample anchors to scale_bar().
const SITE_SYMBOLS = {"GENERATED_CANDIDATE":"CIRCLE","LOCKED_CANDIDATE":"DIAMOND","HOLD_AUTHORED_LOCK":"TRIANGLE_H"}
const NO_PATH = ["HOLD_NO_PATH","HOLD_ENDPOINT_UNAVAILABLE","HOLD_OUTPUT_LIMIT"]

static func exact_int(v:Variant, lo:int, hi:int)->bool:
	return (v is int or v is float) and is_finite(float(v)) and v==int(v) and v>=lo and v<=hi

static func vector_is(v:Variant, expected:Array)->bool:
	if not v is Array or v.size()!=expected.size():return false
	for i in expected.size():
		if not exact_int(v[i],int(expected[i]),int(expected[i])):return false
	return true

static func metric_frame(terrain:Dictionary, dirty:bool=false)->Dictionary:
	# Only the explicitly metric, generated xz frame. Never infer an imported CRS.
	var refused:Dictionary={"ok":false,"reason":"NO_VALID_GENERATED_METRIC_FRAME"}
	if dirty or not terrain.get("schema") in ["wf.terrain.result.v1","wf.terrain.result.v2"]:return refused
	var params:Variant=terrain.get("parameters")
	var frame:Variant=terrain.get("frame")
	if not params is Dictionary or not frame is Dictionary:return refused
	if not exact_int(params.get("width"),32,128) or not exact_int(params.get("height"),32,128) or not exact_int(params.get("cell_m"),1,1000):return refused
	var w:int=int(params.width);var h:int=int(params.height);var step:int=int(params.cell_m)
	var extent:Vector2i=Vector2i((w-1)*step,(h-1)*step)
	if frame.get("axes")!="xz" or frame.get("unit")!="m" or frame.get("height_axis")!="y" or not exact_int(frame.get("sample_spacing_m"),step,step):return refused
	if not vector_is(frame.get("sample_origin_xz_m"),[0,0]) or not vector_is(frame.get("sample_extents_xz_m"),[0,0,extent.x,extent.y]):return refused
	return {"ok":true,"width":w,"height":h,"extent_m":extent,"step_m":step}

static func sample_is(metric:Dictionary, sample:Variant)->bool:
	return metric.get("ok",false) and sample is Array and sample.size()==2 and exact_int(sample[0],0,metric.width-1) and exact_int(sample[1],0,metric.height-1)

static func scale_bar(metric:Dictionary,p0:Vector2,px:Vector2,pz:Vector2,available_px:float)->Dictionary:
	# p0=sample_center([0,0]); px=sample_center([width-1,0]); pz=sample_center([0,height-1]).
	# Real preview, texture fit and DPI/layout are already embodied in these anchors.
	var out:Dictionary={"available":false,"extent_m":null,"reason":"NO_VALID_GENERATED_METRIC_FRAME"}
	if not metric.get("ok",false):return out
	out.extent_m=metric.extent_m;out.reason="SCALE_UNAVAILABLE"
	if not p0.is_finite() or not px.is_finite() or not pz.is_finite() or not is_finite(available_px) or available_px<=0:return out
	var dx:Vector2=px-p0;var dz:Vector2=pz-p0
	# Generated raster axes: +X right, +Z down. Reject different/nonuniform transforms.
	if dx.x<=0 or dz.y<=0 or absf(dx.y)>0.01 or absf(dz.x)>0.01:return out
	var sx:float=float(dx.x)/float(metric.extent_m.x)
	var sz:float=float(dz.y)/float(metric.extent_m.y)
	if sx<=0 or sz<=0 or absf(sx-sz)>maxf(0.00000001,maxf(sx,sz)*0.0001):return out
	# Largest nice whole-metre 1, 2, 5 * 10^k. Width budget is supplied by the actual bar Control.
	var budget:float=minf(available_px,150.0)
	var chosen:int=0;var power:int=1
	while power<=int(metric.extent_m.x):
		for n:int in [1,2,5]:
			var length_m:int=n*power
			if length_m<=int(metric.extent_m.x) and float(length_m)*sx<=budget:chosen=maxi(chosen,length_m)
		power*=10
	if chosen<=0:return out
	out.available=true;out.reason="";out.bar_m=chosen;out.bar_px=float(chosen)*sx;out.px_per_m=sx
	return out

static func site_view(metric:Dictionary,row:Dictionary)->Dictionary:
	var none:Dictionary={"symbol":"NONE","sample":null,"detail":"UNSUPPORTED_SITE"}
	if not metric.get("ok",false):return none
	if row.get("sample_xz")==null:
		none.detail="NOT_PLACED" if row.get("status")=="HOLD_NO_SUITABLE_SAMPLE" else "UNSUPPORTED_SITE"
		return none
	if not sample_is(metric,row.sample_xz):return none
	var status:String=str(row.get("status",""))
	if not SITE_SYMBOLS.has(status):return none
	# Authored lock is not approval. Mismatched datum does not create a symbol.
	if row.get("author_locked")!=(status!="GENERATED_CANDIDATE"):return none
	return {"symbol":SITE_SYMBOLS[status],"sample":row.sample_xz.duplicate(),"detail":status}

static func route_view(metric:Dictionary,row:Dictionary)->Dictionary:
	var none:Dictionary={"stroke":"NONE","samples":[],"detail":"UNSUPPORTED_ROUTE"}
	if not metric.get("ok",false):return none
	var samples:Variant=row.get("path_samples_xz")
	var status:String=str(row.get("status",""))
	if not samples is Array:return none
	if samples.is_empty():
		if NO_PATH.has(status):none.detail=status
		return none
	if samples.size()<2 or not status in ["GEOMETRIC_CANDIDATE","HOLD_DRAINAGE_CONTACT"]:return none
	var previous:Vector2i=Vector2i(-1,-1)
	for sample in samples:
		if not sample_is(metric,sample):return none
		var p:Vector2i=Vector2i(int(sample[0]),int(sample[1]))
		if previous.x>=0 and absi(previous.x-p.x)+absi(previous.y-p.y)!=1:return none
		previous=p
	# No added edge, join, preview shortcut or geometry for absence; order remains exact.
	return {"stroke":"DASHED_REVIEW" if status=="HOLD_DRAINAGE_CONTACT" else "SOLID_CANDIDATE","samples":samples.duplicate(true),"detail":status}

static func legend_keys(stage:String,terrain:Dictionary)->Array:
	# Stable symbol IDs for localized native legend controls; no fake map symbols.
	# Not a report of observed physical water/path/right status.
	if stage=="terrain":
		var keys:Array=["LAND","WATER","CONTOUR_200M","DERIVED_DRAINAGE"]
		var summary:Variant=terrain.get("summary")
		if summary is Dictionary and exact_int(summary.get("locked_height_count"),1,16384):keys.append("HEIGHT_LOCK")
		return keys
	if stage=="sites":return ["CIRCLE","DIAMOND","TRIANGLE_H","NOT_PLACED_ROW"]
	if stage=="corridors":return ["SOLID_CANDIDATE","DASHED_REVIEW","NO_PATH_ROW","CIRCLE","DIAMOND","TRIANGLE_H","NOT_PLACED_ROW"]
	return []
