extends Control
signal picked(info: Dictionary)
signal painted(cell: Vector2i, reserve: bool)
const F = preload("res://core/forge.gd")
const PP = preload("res://core/parcel_preview.gd")
const PAPER := Color("#e3dfbd")
const GRID := Color("#d1cfad")
const ROAD := Color("#a18c6b")
const INK := Color("#23372e")
const EDGE := Color("#e8cc7c")
const RESERVE := Color("#8fae9b")
const RESERVE_MARK := Color("#5f8575")
var plan: Dictionary = {}
var scale_px := 8.0
var origin := Vector2.ZERO
var selected := ""
var index := {}
var kits := {}
var lang_ru := true
var brush := false
var stroke_active := false
var stroke_value := true
var last_cell := Vector2i(-1,-1)
var reserved := {}
var by_id := {}
var road_set := {}
var program_links := []
const PARCEL_FILL:=Color("#abd17e")
const PARCEL_EDGE:=Color("#345623")
var parcel_preview:Dictionary={}
var parcel_rows:Dictionary={}
var parcel_cells:Dictionary={}


func _ready():
	clip_contents = true
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	resized.connect(queue_redraw)

func set_plan(value: Dictionary):
	set_parcel_preview({})
	plan = value
	selected = ""
	index.clear()
	reserved.clear()
	by_id.clear()
	road_set.clear()
	for p in value.roads:road_set[F.as_vec(p)]=true
	program_links=F.validate(value).get("program_links",[])
	for p in value.get("reserved",[]): reserved[F.as_vec(p)]=true
	kits = F.checked_catalog(value.catalog).kits
	for b in value.buildings:
		by_id[b.id]=b
		for p: Vector2i in F.world_cells(kits[b.kit],F.as_vec(b.door),int(b.turns)):
			index[p] = b
	queue_redraw()

# The overlay is a transient independent layer, not part of plan, index or
# hit testing. Refuse a stale source pin even if a caller bypasses the UI.
func set_parcel_preview(value:Dictionary)->bool:
	parcel_preview={};parcel_rows.clear();parcel_cells.clear()
	if not value.is_empty():
		if plan.is_empty() or value.get("source_pin")!=PP.pin(plan):
			queue_redraw();return false
		parcel_preview=value
		for row in value.rows:
			parcel_rows[row.id]=row
			for cell in row.additional_cells:parcel_cells[F.as_vec(cell)]=row.id
	queue_redraw()
	return true

func set_brush(enabled:bool):
	brush=enabled
	stroke_active=false
	selected=""
	queue_redraw()

func select_building(id:String):
	selected=id
	queue_redraw()

func cell_at(pos: Vector2) -> Vector2i:
	return Vector2i(((pos-origin)/scale_px).floor())

func paint(cell: Vector2i):
	if not F.inside(cell,int(plan.width),int(plan.height)) or cell==last_cell: return
	last_cell=cell
	painted.emit(cell,stroke_value)

func _gui_input(event: InputEvent):
	if plan.is_empty(): return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var cell := cell_at(event.position)
			if brush:
				stroke_active=true
				stroke_value=not reserved.has(cell)
				last_cell=Vector2i(-1,-1)
				paint(cell)
			else:
				var info: Dictionary = index.get(cell,{})
				select_building(info.get("id",""))
				picked.emit(info)
		else:
			stroke_active=false
		accept_event()
	elif brush and stroke_active and event is InputEventMouseMotion:
		if (event.button_mask & MOUSE_BUTTON_MASK_LEFT)==0:
			stroke_active=false
		else:
			paint(cell_at(event.position))
			accept_event()

func _draw_parcels():
	for cell:Vector2i in parcel_cells:
		draw_rect(Rect2(origin+Vector2(cell)*scale_px,Vector2.ONE*scale_px),PARCEL_FILL)
	for cell:Vector2i in parcel_cells:
		var owner:String=parcel_cells[cell]
		for d:Vector2i in F.CARD:
			if parcel_cells.get(cell+d,"")==owner:continue
			var mid:=origin+(Vector2(cell)+Vector2(.5,.5)+Vector2(d)*.5)*scale_px
			var tang:=Vector2(-d.y,d.x)*scale_px*.5
			draw_dashed_line(mid-tang,mid+tang,PARCEL_EDGE,2.0 if selected==owner else 1.5,maxf(2.0,scale_px*.22),true)

func _draw_parcel_hold(row:Dictionary,door:Vector2i,face:Vector2i,cells:Array):
	if parcel_preview.is_empty() or not parcel_rows.has(row.id) or parcel_rows[row.id].status==PP.PROPOSAL or scale_px<8.0:return
	# Keep the badge on the footprint, away from the street-facing entrance.
	var target:=door;var distance:=-1
	for cell:Vector2i in cells:
		var delta:=cell-door
		var score:=absi(delta.x)+absi(delta.y)
		if score>distance:distance=score;target=cell
	var center:=origin+(Vector2(target)+Vector2(.5,.5))*scale_px
	if target==door:center-=Vector2(face)*scale_px*.28
	var font:=ThemeDB.fallback_font
	var font_size:=clampi(roundi(scale_px*.62),8,12)
	var glyph:=font.get_string_size("H",HORIZONTAL_ALIGNMENT_LEFT,-1,font_size)
	var radius:=maxf(4.0,float(font_size)*.63)
	draw_circle(center,radius,Color("#fff2d1"))
	draw_circle(center,radius,PARCEL_EDGE,false,1.0,true)
	draw_string(font,center+Vector2(-glyph.x*.5,float(font_size)*.34),"H",HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,PARCEL_EDGE)

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("#232f29"))
	if plan.is_empty(): return
	var w := int(plan.width)
	var h := int(plan.height)
	scale_px = maxf(1.0,minf((size.x-44.0)/w,(size.y-64.0)/h))
	var board_size := Vector2(w,h)*scale_px
	origin = ((size-board_size)*0.5).floor()
	draw_rect(Rect2(origin,board_size),PAPER)
	for x in range(0,w+1,4):
		draw_line(origin+Vector2(x,0)*scale_px,origin+Vector2(x,h)*scale_px,GRID)
	for y in range(0,h+1,4):
		draw_line(origin+Vector2(0,y)*scale_px,origin+Vector2(w,y)*scale_px,GRID)
	for p: Vector2i in reserved:
		var xy := origin+Vector2(p)*scale_px
		draw_rect(Rect2(xy,Vector2.ONE*scale_px),RESERVE)
		draw_line(xy+Vector2(scale_px*.22,scale_px*.78),xy+Vector2(scale_px*.78,scale_px*.22),RESERVE_MARK,maxf(1.0,scale_px*.06))
		for d: Vector2i in F.CARD:
			if reserved.has(p+d): continue
			var mid := xy+(Vector2(0.5,0.5)+Vector2(d)*0.5)*scale_px
			var tangent := Vector2(-d.y,d.x)*scale_px*.5
			draw_line(mid-tangent,mid+tangent,RESERVE_MARK,1.0)
	_draw_parcels()
	for p in plan.roads:
		draw_rect(Rect2(origin+Vector2(F.as_vec(p))*scale_px,Vector2.ONE*scale_px),ROAD)
	# Show only the selected building's verified links, along the actual roads.
	if not selected.is_empty():
		for edge in program_links:
			if edge.consumer!=selected and edge.supplier!=selected:continue
			var route:=F.road_path(road_set,F.street_of(by_id[edge.supplier],kits),F.street_of(by_id[edge.consumer],kits))
			for i in range(1,route.size()):
				var a:=origin+(Vector2(route[i-1])+Vector2(.5,.5))*scale_px
				var b:=origin+(Vector2(route[i])+Vector2(.5,.5))*scale_px
				draw_line(a,b,Color("#225b78"),maxf(2.0,scale_px*.18),true)
			for p:Vector2i in route:
				draw_circle(origin+(Vector2(p)+Vector2(.5,.5))*scale_px,maxf(1.5,scale_px*.10),Color("#58d3e6"))
	for b in plan.buildings:
		var kit: Dictionary = kits[b.kit]
		var door := F.as_vec(b.door)
		var row_cells := {}
		var pigment := Color(str(kit.color)).lightened(minf(0.25,0.022*int(b.variant)))
		var cells := F.world_cells(kit,door,int(b.turns))
		for p: Vector2i in cells:
			row_cells[p] = true
			draw_rect(Rect2(origin+Vector2(p)*scale_px,Vector2.ONE*scale_px),pigment)
		for p: Vector2i in cells:
			for d: Vector2i in F.CARD:
				if row_cells.has(p+d): continue
				var mid := origin+(Vector2(p)+Vector2(0.5,0.5)+Vector2(d)*0.5)*scale_px
				var tang := Vector2(-d.y,d.x)*scale_px*0.5
				draw_line(mid-tang,mid+tang,Color.WHITE if selected==b.id else INK,2.0 if selected==b.id else 1.0)
		var face: Vector2i = F.spin(F.CARD[F.CARD_NAMES.find(kit.port[2])],int(b.turns))
		_draw_parcel_hold(b,door,face,cells)
		var center := origin+(Vector2(door)+Vector2(0.5,0.5))*scale_px
		draw_line(center+Vector2(face)*scale_px*.24,center+Vector2(face)*scale_px*.65,EDGE,maxf(2.0,scale_px*.18))
	var font := ThemeDB.fallback_font
	draw_string(font,Vector2(origin.x,maxf(15.0,origin.y-7.0)),"ПЛАН   /   %s × %s    ·    штриховка: резерв" % [w,h] if lang_ru else "PLAN   /   %s × %s    ·    hatched: reserved" % [w,h],HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#ced7c7"))

