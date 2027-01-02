extends Control
## View-only map camera. The logical 1x raster is never replaced by detail.
## At Fit the original TextureRect path and pixels remain unchanged.
signal view_changed
const STEPS:Array[float]=[1.0,1.5,2.0,3.0,4.0]
var zoom_index:=0
var pan_offset:=Vector2.ZERO
var navigation_enabled:=false
var dragging:=false
var image:TextureRect
# At most one optional, lazily rasterized 2x texture for the current view.
# Geometry and all coordinate methods below still use the original texture.
var detail_texture:Texture2D
var detail_key:=""
var detail_loader:Callable
var detail_attempted:=false
var texture:Texture2D:
	set(value):
		texture=value
		if texture==null:
			_clear_detail()
			zoom_index=0;pan_offset=Vector2.ZERO;dragging=false
		_sync_view()

func _clear_detail():
	if is_instance_valid(image) and image.texture==detail_texture:image.texture=texture
	detail_texture=null;detail_key="";detail_loader=Callable();detail_attempted=false

func set_raster(base:Texture2D,key:String,loader:Callable):
	# Release the old optional raster before creating the next; unchanged
	# source/stage/style/SVG identity can keep the one cached variant.
	if key!=detail_key or key.is_empty() or texture==null or base==null or base.get_size()!=texture.get_size():
		_clear_detail()
	detail_key=key;detail_loader=loader
	texture=base

func _display_texture()->Texture2D:
	if texture==null or zoom_factor()<2.0 or detail_key.is_empty():return texture
	if not detail_attempted:
		detail_attempted=true
		if detail_loader.is_valid():
			var candidate:Variant=detail_loader.call()
			if candidate is Texture2D and candidate.get_size()==texture.get_size()*2.0:
				detail_texture=candidate
	# A missing/invalid detail result is a stable fallback for this identity.
	return detail_texture if detail_texture!=null else texture

func _ready():
	clip_contents=true
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	focus_mode=Control.FOCUS_NONE
	image=TextureRect.new();image.name="MapRaster";add_child(image);move_child(image,0)
	image.mouse_filter=Control.MOUSE_FILTER_IGNORE
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.texture=texture
	resized.connect(_sync_view);mouse_exited.connect(_cancel_drag);focus_exited.connect(_cancel_drag);visibility_changed.connect(_cancel_drag)
	_sync_view()

func zoom_factor()->float:return STEPS[zoom_index]

func fit_factor()->float:
	if texture==null or size.x<=0.0 or size.y<=0.0:return 0.0
	var t:Vector2=texture.get_size()
	if t.x<=0.0 or t.y<=0.0:return 0.0
	return minf(size.x/t.x,size.y/t.y)

func draw_factor()->float:return fit_factor()*zoom_factor()

func map_rect()->Rect2:
	if texture==null:return Rect2()
	var shown:Vector2=texture.get_size()*draw_factor()
	return Rect2((size-shown)*0.5+pan_offset,shown)

func clip_rect()->Rect2:return Rect2(Vector2.ZERO,size).intersection(map_rect())
func project_texture(point:Vector2)->Vector2:return map_rect().position+point*draw_factor()

func visible_map_hit(point:Vector2)->bool:
	return navigation_enabled and texture!=null and point.is_finite() and clip_rect().has_point(point)

func pan_limits()->Vector2:
	if texture==null:return Vector2.ZERO
	var shown:Vector2=texture.get_size()*draw_factor()
	return Vector2(maxf(0.0,(shown.x-size.x)*0.5),maxf(0.0,(shown.y-size.y)*0.5))

func _clamp_pan():
	var limit:=pan_limits()
	pan_offset=Vector2(clampf(pan_offset.x,-limit.x,limit.x),clampf(pan_offset.y,-limit.y,limit.y))

func _sync_view():
	_clamp_pan()
	if is_instance_valid(image):
		var shown:Texture2D=_display_texture()
		if image.texture!=shown:image.texture=shown
		if zoom_index==0:
			# Identical to the 0.36 fit path, including native raster sampling.
			image.position=Vector2.ZERO;image.size=size
			image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		else:
			var rect:=map_rect()
			image.position=rect.position;image.size=rect.size
			image.stretch_mode=TextureRect.STRETCH_SCALE
	view_changed.emit()

func set_navigation_enabled(active:bool):
	if navigation_enabled==active:return
	navigation_enabled=active
	mouse_filter=Control.MOUSE_FILTER_PASS if active else Control.MOUSE_FILTER_IGNORE
	focus_mode=Control.FOCUS_CLICK if active else Control.FOCUS_NONE
	if not active:
		_cancel_drag()
		if has_focus():release_focus()

func _cancel_drag():
	dragging=false
	mouse_default_cursor_shape=Control.CURSOR_ARROW

func reset_view():
	_cancel_drag();zoom_index=0;pan_offset=Vector2.ZERO;_sync_view()

func change_zoom(delta:int,anchor:Vector2)->bool:
	if not navigation_enabled or texture==null or not anchor.is_finite():return false
	var old_rect:=map_rect()
	if old_rect.size.x<=0 or old_rect.size.y<=0:return false
	var next:int=clampi(zoom_index+delta,0,STEPS.size()-1)
	if next==zoom_index:return false
	# At fit the full raster is always centered; at other levels keep the
	# source point under the pointer unless a map edge requires clamping.
	var uv:Vector2=(anchor-old_rect.position)/old_rect.size
	_cancel_drag();zoom_index=next
	var shown:Vector2=texture.get_size()*draw_factor()
	pan_offset=Vector2.ZERO if next==0 else anchor-uv*shown-(size-shown)*0.5
	_sync_view();return true

func zoom_center(delta:int)->bool:return change_zoom(delta,clip_rect().get_center())

func pan_by(delta:Vector2)->bool:
	if not navigation_enabled or texture==null or zoom_index==0 or not delta.is_finite():return false
	var prior:=pan_offset
	pan_offset+=delta;_clamp_pan()
	if pan_offset==prior:return false
	_sync_view();return true

func _gui_input(event:InputEvent):
	if not navigation_enabled or texture==null:return
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			if visible_map_hit(event.position):
				change_zoom(1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1,event.position)
				accept_event()
		elif event.button_index==MOUSE_BUTTON_LEFT:
			if not event.pressed:
				if dragging:_cancel_drag();accept_event()
				return
			if not visible_map_hit(event.position):return
			grab_focus()
			if zoom_index>0 and pan_limits()!=Vector2.ZERO:
				dragging=true;mouse_default_cursor_shape=Control.CURSOR_DRAG;accept_event()
	elif event is InputEventMouseMotion and dragging:
		if (event.button_mask&MOUSE_BUTTON_MASK_LEFT)==0 or not visible_map_hit(event.position):
			_cancel_drag();return
		pan_by(event.relative);accept_event()
	elif event is InputEventKey and event.pressed and has_focus():
		if event.keycode in [KEY_PLUS,KEY_EQUAL,KEY_KP_ADD]:zoom_center(1)
		elif event.keycode in [KEY_MINUS,KEY_KP_SUBTRACT]:zoom_center(-1)
		elif event.keycode==KEY_HOME:reset_view()
		elif event.keycode==KEY_LEFT:pan_by(Vector2(32,0))
		elif event.keycode==KEY_RIGHT:pan_by(Vector2(-32,0))
		elif event.keycode==KEY_UP:pan_by(Vector2(0,32))
		elif event.keycode==KEY_DOWN:pan_by(Vector2(0,-32))
		else:return
		accept_event()
