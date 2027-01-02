extends Control
## Native atlas legend and actual metric bar. The viewport transform is
## supplied by World Studio; this control does not reproject a single sample.
const M=preload("res://ui/atlas_view_metrics.gd")
const LAND:=Color("#d8d7be")
const WATER:=Color("#37566b")
const CONTOUR:=Color("#526a54")
const INK:=Color("#23312b")
const CANDIDATE:=Color("#f4d17d")
const LOCKED:=Color("#83d8b6")
const HELD:=Color("#e58976")
const TEXT:=Color("#f1efe5")
var ru:=true
var keys:Array=[]
var metric:Dictionary={}
var p0:=Vector2.ZERO
var px:=Vector2.ZERO
var pz:=Vector2.ZERO
var scale_data:Dictionary={}
var drawn_bar_px:=0.0

func _ready():
	custom_minimum_size.y=72
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	resized.connect(_compute)

func say(a:String,b:String)->String:return a if ru else b

func label_for(key:String)->String:
	match key:
		"LAND":return say("Суша","Land")
		"WATER":return say("Вода","Water")
		"CONTOUR_200M":return say("Горизонтали 200 м","200 m contours")
		"DERIVED_DRAINAGE":return say("Расчётный сток","Derived drainage")
		"HEIGHT_LOCK":return say("Фиксация высоты","Height lock")
		"CIRCLE":return say("Вариант","Candidate")
		"DIAMOND":return say("Фиксация","Locked candidate")
		"TRIANGLE_H":return say("Нужно проверить","Held location")
		"NOT_PLACED_ROW":return say("Нет места: только строка","Not placed: row only")
		"SOLID_CANDIDATE":return say("Вариант пути","Candidate path")
		"DASHED_REVIEW":return say("Путь на проверке","Path needs review")
		"NO_PATH_ROW":return say("Нет пути: без линии","No path: no line")
	return key

func set_view(values:Dictionary,stage:String,terrain:Dictionary,language_ru:bool,origin:Vector2,east:Vector2,south:Vector2):
	metric=values;keys=M.legend_keys(stage,terrain);ru=language_ru;p0=origin;px=east;pz=south
	_compute()

func clear_view():
	keys=[];metric={};scale_data={};drawn_bar_px=0.0;queue_redraw()

func extent_text()->String:
	if not metric.get("ok",false):return say("Метрический масштаб недоступен","No verified metric frame")
	var e:Vector2i=metric.extent_m
	return say("Между крайними отсчётами: %d×%d м · +X вправо, +Z вниз","Sample extent: %d×%d m · +X right, +Z down")%[e.x,e.y]

func metres_label(value:int)->String:
	if value<1000:return "%d %s"%[value,say("м","m")]
	return "%d %s"%[int(value/1000.0),say("км","km")]

func _compute():
	var font:Font=get_theme_default_font()
	var extent_width:float=font.get_string_size(extent_text(),HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
	var available:float=maxf(0.0,minf(150.0,size.x-extent_width-90.0))
	scale_data=M.scale_bar(metric,p0,px,pz,available)
	if scale_data.available:
		var end_width:float=font.get_string_size(metres_label(int(scale_data.bar_m)),HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
		if float(scale_data.bar_px)<end_width*.5+10.0 or maxf(174.0,8.0+float(scale_data.bar_px)+end_width*.5+10.0)+extent_width>size.x-8.0:
			scale_data.available=false;scale_data.reason="SCALE_LABEL_UNAVAILABLE"
	queue_redraw()

func scale_layout_fits()->bool:
	var font:Font=get_theme_default_font();var extent_width:float=font.get_string_size(extent_text(),HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
	if not scale_data.get("available",false):return extent_width+16.0<=size.x
	var end_width:float=font.get_string_size(metres_label(int(scale_data.bar_m)),HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
	return maxf(174.0,8.0+float(scale_data.bar_px)+end_width*.5+10.0)+extent_width<=size.x-8.0

func legend_layout()->Dictionary:
	var rows:Array=[];var font:Font=get_theme_default_font()
	var x:=8.0;var y:=11.0;var fits:=true
	for key in keys:
		var txt:String=label_for(key)
		var width:float=font.get_string_size(txt,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+39.0
		if x+width>size.x-4.0 and x>8.0:x=8.0;y+=20.0
		if y>31.0 or x+width>size.x:fits=false
		rows.append({"key":key,"center":Vector2(x+11.0,y),"text":txt})
		x+=width
	return {"items":rows,"fits":fits}

static func diamond(at:Vector2,r:float)->PackedVector2Array:
	return PackedVector2Array([at+Vector2(0,-r),at+Vector2(r,0),at+Vector2(0,r),at+Vector2(-r,0)])

static func triangle(at:Vector2,r:float)->PackedVector2Array:
	return PackedVector2Array([at+Vector2(0,-r),at+Vector2(r,r*.75),at+Vector2(-r,r*.75)])

func _symbol(key:String,at:Vector2):
	match key:
		"LAND","WATER":draw_rect(Rect2(at-Vector2(9,6),Vector2(18,12)),LAND if key=="LAND" else WATER)
		"CONTOUR_200M":
			draw_rect(Rect2(at-Vector2(9,6),Vector2(18,12)),LAND)
			draw_line(at-Vector2(8,-2),at+Vector2(8,-2),CONTOUR,2,true)
		"DERIVED_DRAINAGE":
			draw_rect(Rect2(at-Vector2(9,6),Vector2(18,12)),LAND)
			draw_line(at-Vector2(9,0),at+Vector2(9,0),Color("#214c62"),4,true)
			draw_line(at-Vector2(9,0),at+Vector2(9,0),Color("#79c8d3"),2,true)
		"HEIGHT_LOCK":
			draw_circle(at,6,Color("#fff0ba"));draw_circle(at,4.7,Color("#aa6e42"))
		"CIRCLE":
			draw_circle(at,8,INK);draw_circle(at,6,CANDIDATE)
		"DIAMOND":
			draw_colored_polygon(diamond(at,9),INK);draw_colored_polygon(diamond(at,6.5),LOCKED)
		"TRIANGLE_H":
			draw_colored_polygon(triangle(at,9),INK);draw_colored_polygon(triangle(at,6.5),HELD)
		"SOLID_CANDIDATE":
			draw_line(at-Vector2(10,0),at+Vector2(10,0),Color("#fff0bc"),3.0,true)
		"DASHED_REVIEW":
			draw_dashed_line(at-Vector2(10,0),at+Vector2(10,0),Color("#f2a66d"),3.0,5.0,true)
		"NOT_PLACED_ROW","NO_PATH_ROW":
			# A short textual dash in the legend is not a geographic feature.
			draw_string(get_theme_default_font(),at-Vector2(5,-4),"—",HORIZONTAL_ALIGNMENT_LEFT,-1,13,TEXT)

func _draw():
	drawn_bar_px=0.0
	var font:Font=get_theme_default_font()
	var layout:=legend_layout()
	for item in layout.items:
		if item.center.y>31.0:continue
		_symbol(item.key,item.center)
		draw_string(font,item.center+Vector2(15,5),item.text,HORIZONTAL_ALIGNMENT_LEFT,-1,14,TEXT)
	var extent:String=extent_text()
	if scale_data.get("available",false):
		var start:=Vector2(8,51);var finish:=start+Vector2(float(scale_data.bar_px),0)
		draw_line(start,finish,TEXT,2,true)
		for end in [start,finish]:draw_line(end-Vector2(0,4),end+Vector2(0,4),TEXT,2,true)
		drawn_bar_px=finish.x-start.x
		draw_string(font,start+Vector2(0,17),"0",HORIZONTAL_ALIGNMENT_LEFT,-1,13,TEXT)
		var label:String=metres_label(int(scale_data.bar_m))
		var label_width:float=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
		draw_string(font,finish+Vector2(-label_width*.5,17),label,HORIZONTAL_ALIGNMENT_LEFT,-1,13,TEXT)
		draw_string(font,Vector2(maxf(174.0,finish.x+label_width*.5+10.0),62),extent,HORIZONTAL_ALIGNMENT_LEFT,-1,13,TEXT)
	else:
		draw_string(font,Vector2(8,54),extent,HORIZONTAL_ALIGNMENT_LEFT,-1,13,TEXT)
		draw_string(font,Vector2(8,69),say("Масштаб недоступен","Scale unavailable"),HORIZONTAL_ALIGNMENT_LEFT,-1,13,TEXT)
