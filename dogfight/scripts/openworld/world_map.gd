class_name WorldMap
extends Control
## The map of the open world, full screen.
##
## The land is drawn from the ground map's own heights (coloured by height,
## shaded from the north-west, the cliffs picked out in white, the sea
## shallower along the coast), once, the first time the map is opened. Over
## it: every airfield with its runways to scale, every town, village,
## landmark and farm, the storms where they are now, where the pilot is and
## which way they face, their base, and where the mission in hand wants them.
##
## A drag pans it, a pinch or the mouse wheel zooms it, and the buttons zoom,
## put the pilot back in the middle, or close it. It does not stop the world:
## an aeroplane flies on, trimmed, while its pilot reads the map.

signal closed

## The texture is this many metres to a pixel.
const METRES_PER_PIXEL: float = 160.0
## How far the map reaches east of the land's west edge, and north and south.
const EAST_REACH: float = 58000.0
const HALF_HEIGHT: float = 40000.0
## Zoom: screen pixels per metre. It opens showing about 30 km top to bottom.
const OPEN_SPAN: float = 30000.0
const LEAST_SPAN: float = 90000.0
const MOST_SPAN: float = 3000.0
## Names of villages, landmarks and farms appear once the map shows less
## than this much ground top to bottom.
const VILLAGE_NAMES_WITHIN: float = 40000.0
const LANDMARK_NAMES_WITHIN: float = 22000.0
const FARMS_WITHIN: float = 14000.0

const SEA_DEEP: Color = Color("2a6a98")
const SEA_SHALLOW: Color = Color("4c9cc6")
const LOW: Color = Color("a7d27a")
const MIDDLE: Color = Color("78b153")
const HIGH: Color = Color("5e8c43")
const CLIFF: Color = Color("f4f2ea")
const TOWN: Color = Color("e2cfa1")
const AIRFIELD: Color = Color("3d4450")
const MARK_COLOURS: Dictionary[String, Color] = {"radar": Color("d9483b"), "lighthouse": Color("ffffff"), "castle": Color("c9bfa6"),
		"martello": Color("c9bfa6"), "windmill": Color("f2efe6"), "observer": Color("5d8ae0"), "searchlight": Color("f2d25a"),
		"flak": Color("8f9a5a")}

var open_world: OpenWorld

var _texture: ImageTexture
var _west: float = 0.0
var _zoom: float = 0.03
var _centre: Vector2 = Vector2.ZERO
var _touches: Dictionary[int, Vector2] = {}
var _buttons: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override(&"separation", 12)
	_buttons.anchor_left = 1.0
	_buttons.anchor_right = 1.0
	_buttons.offset_left = -640.0
	_buttons.offset_right = -30.0
	_buttons.offset_top = 24.0
	_buttons.alignment = BoxContainer.ALIGNMENT_END
	add_child(_buttons)
	_button("−", zoom_by.bind(0.6), Teams.COLOR_BLUE)
	_button("+", zoom_by.bind(1.65), Teams.COLOR_BLUE)
	_button("ME", centre_on_pilot, Teams.COLOR_BLUE)
	_button("CLOSE", close, UiStyle.GOLD)


## Opens the map with the pilot in the middle.
func open() -> void:
	if _texture == null:
		_draw_land()
	_zoom = size.y / OPEN_SPAN if size.y > 0.0 else 0.036
	centre_on_pilot()
	visible = true


func close() -> void:
	if visible:
		visible = false
		_touches.clear()
		closed.emit()


func centre_on_pilot() -> void:
	var here: Vector3 = _pilot_position()
	_centre = Vector2(here.x, here.z)
	queue_redraw()


## Zooms in ([param factor] > 1) or out about the middle of the screen.
func zoom_by(factor: float) -> void:
	var wanted: float = size.y / _zoom / factor
	_zoom = size.y / clampf(wanted, MOST_SPAN, LEAST_SPAN)
	queue_redraw()


## How much ground the map shows top to bottom now (m).
func span() -> float:
	return size.y / _zoom


## Where a place in the world (x, z) is on the screen.
func to_screen(place: Vector2) -> Vector2:
	return (place - _centre) * _zoom + size * 0.5


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var touch: InputEventScreenTouch = event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			_touches[touch.index] = touch.position
		else:
			_touches.erase(touch.index)
		accept_event()
		return
	var drag: InputEventScreenDrag = event as InputEventScreenDrag
	if drag != null:
		if _touches.size() >= 2 and _touches.has(drag.index):
			var other: Vector2 = Vector2.ZERO
			for index: int in _touches:
				if index != drag.index:
					other = _touches[index]
			var before: float = maxf(_touches[drag.index].distance_to(other), 1.0)
			var after: float = maxf(drag.position.distance_to(other), 1.0)
			zoom_by(after / before)
		else:
			_centre -= drag.relative / _zoom
		_touches[drag.index] = drag.position
		accept_event()
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT != 0:
		_centre -= motion.relative / _zoom
		accept_event()
		return
	var wheel: InputEventMouseButton = event as InputEventMouseButton
	if wheel != null and wheel.pressed:
		if wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(1.15)
		elif wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / 1.15)
		accept_event()


# ---------------------------------------------------------------------------
# The land, once
# ---------------------------------------------------------------------------

func _draw_land() -> void:
	var map: GroundMap = open_world.world.ground_map
	_west = map.west_edge()
	var width: int = ceili(EAST_REACH / METRES_PER_PIXEL)
	var height: int = ceili(HALF_HEIGHT * 2.0 / METRES_PER_PIXEL)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(width * height)
	var land: PackedByteArray = PackedByteArray()
	land.resize(width * height)
	for row: int in range(height):
		var z: float = -HALF_HEIGHT + (float(row) + 0.5) * METRES_PER_PIXEL
		var coast: float = map.coast_x(z)
		for column: int in range(width):
			var x: float = _west + (float(column) + 0.5) * METRES_PER_PIXEL
			var index: int = row * width + column
			land[index] = 1 if x < coast else 0
			heights[index] = map.height(x, z) if x < coast else coast - x
	var image: Image = Image.create(width, height, false, Image.FORMAT_RGB8)
	for row: int in range(height):
		for column: int in range(width):
			var index: int = row * width + column
			var colour: Color
			if land[index] == 0:
				# heights holds how far out to sea it is (negative).
				colour = SEA_SHALLOW.lerp(SEA_DEEP, clampf(-heights[index] / 3000.0, 0.0, 1.0))
			elif column + 1 < width and land[index + 1] == 0:
				colour = CLIFF
			else:
				var level: float = clampf((heights[index] - 24.0) / 260.0, 0.0, 1.0)
				colour = LOW.lerp(MIDDLE, minf(level * 2.0, 1.0)).lerp(HIGH, maxf(level * 2.0 - 1.0, 0.0))
				if row > 0 and column > 0 and land[index - width - 1] == 1:
					var slope: float = (heights[index] - heights[index - width - 1]) / METRES_PER_PIXEL
					colour = colour.lightened(clampf(slope * 4.0, 0.0, 0.25)).darkened(clampf(-slope * 4.0, 0.0, 0.3))
			image.set_pixel(column, row, colour)
	_texture = ImageTexture.create_from_image(image)


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiStyle.NAVY, 0.97))
	if _texture == null or open_world == null:
		return
	var corner: Vector2 = to_screen(Vector2(_west, -HALF_HEIGHT))
	draw_texture_rect(_texture, Rect2(corner, Vector2(EAST_REACH, HALF_HEIGHT * 2.0) * _zoom), false)
	var world: WorldBuilder = open_world.world
	var showing: float = span()
	# Storms.
	var weather: Weather = open_world.world_manager.weather
	if weather != null:
		for storm: Weather.Storm in weather.storms:
			if storm.strength > 0.05:
				var middle: Vector2 = to_screen(Vector2(storm.x, storm.z))
				draw_circle(middle, storm.radius * _zoom, Color(0.18, 0.2, 0.27, 0.5 * storm.strength))
				draw_arc(middle, storm.radius * _zoom, 0.0, TAU, 48, Color(0.85, 0.88, 0.95, 0.6 * storm.strength), 2.0)
	# Farms, then landmarks, villages, towns and airfields on top.
	if showing < FARMS_WITHIN:
		for farm: WorldBuilder.Site in world.farms:
			var at: Vector2 = to_screen(Vector2(farm.position.x, farm.position.z))
			draw_rect(Rect2(at - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), Color("8a5a3a"))
			UiStyle.draw_outlined_text(self, farm.name, at + Vector2(-90.0, 20.0), 13, Color(0.95, 0.9, 0.82), 180.0, 4)
	for mark: WorldBuilder.Site in world.landmarks:
		var at: Vector2 = to_screen(Vector2(mark.position.x, mark.position.z))
		var colour: Color = MARK_COLOURS.get(mark.kind, Color.WHITE)
		var diamond: PackedVector2Array = PackedVector2Array([at + Vector2(0, -8), at + Vector2(7, 0), at + Vector2(0, 8), at + Vector2(-7, 0)])
		draw_colored_polygon(diamond, colour)
		draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), UiStyle.OUTLINE, 2.0)
		if showing < LANDMARK_NAMES_WITHIN:
			UiStyle.draw_outlined_text(self, mark.name, at + Vector2(-120.0, 26.0), 18, colour.lightened(0.2), 240.0, 5)
	for village: Dictionary in world.village_sites:
		var place: Vector3 = village["position"]
		var at: Vector2 = to_screen(Vector2(place.x, place.z))
		draw_circle(at, maxf(WorldBuilder.VILLAGE_RADIUS * _zoom, 5.0), TOWN)
		draw_arc(at, maxf(WorldBuilder.VILLAGE_RADIUS * _zoom, 5.0), 0.0, TAU, 20, UiStyle.OUTLINE, 2.0)
		if showing < VILLAGE_NAMES_WITHIN:
			UiStyle.draw_outlined_text(self, str(village["name"]), at + Vector2(-110.0, -12.0), 20, Color.WHITE, 220.0, 5)
	for town: WorldBuilder.Site in world.towns:
		var at: Vector2 = to_screen(Vector2(town.position.x, town.position.z))
		var radius: float = maxf(town.radius * _zoom, 9.0 if town.kind == "city" else 7.0)
		draw_circle(at, radius, TOWN)
		draw_arc(at, radius, 0.0, TAU, 28, UiStyle.OUTLINE, 3.0)
		UiStyle.draw_outlined_text(self, town.name.to_upper(), at + Vector2(-160.0, -radius - 8.0), 28 if town.kind == "city" else 25, UiStyle.GOLD, 320.0, 6)
	var home: Airfield = open_world.world_manager.home_base()
	for field: Airfield in world.airfields:
		var at: Vector2 = to_screen(Vector2(field.global_position.x, field.global_position.z))
		for line: PackedVector3Array in field.runways_in_world():
			draw_line(to_screen(Vector2(line[0].x, line[0].z)), to_screen(Vector2(line[1].x, line[1].z)), AIRFIELD, maxf(Airfield.RUNWAY_WIDTH * _zoom, 3.0))
		draw_arc(at, maxf(900.0 * _zoom, 12.0), 0.0, TAU, 32, Color("9fc3ff"), 2.0)
		var label: String = "RAF %s" % WorldBuilder.spoken(field.site_name)
		if field == home:
			label += "  (BASE)"
		UiStyle.draw_outlined_text(self, label, at + Vector2(-160.0, maxf(900.0 * _zoom, 12.0) + 24.0), 22, Color("cfe0ff"), 320.0, 5)
	# Where the mission wants the pilot, and the pilot.
	var goal: Dictionary = open_world.missions.waypoint()
	if not goal.is_empty():
		var goal_place: Vector3 = goal["position"]
		var at: Vector2 = to_screen(Vector2(goal_place.x, goal_place.z))
		var diamond: PackedVector2Array = PackedVector2Array([at + Vector2(0, -14), at + Vector2(12, 0), at + Vector2(0, 14), at + Vector2(-12, 0)])
		draw_colored_polygon(diamond, UiStyle.GOLD)
		draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), UiStyle.OUTLINE, 3.0)
		UiStyle.draw_outlined_text(self, str(goal["label"]), at + Vector2(-120.0, -20.0), 19, UiStyle.GOLD, 240.0, 5)
	var heard: Dictionary = open_world.events.waypoint() if open_world.events != null else {}
	if not heard.is_empty():
		var heard_place: Vector3 = heard["position"]
		var spot: Vector2 = to_screen(Vector2(heard_place.x, heard_place.z))
		draw_circle(spot, 11.0, Color("ff8a3c"))
		draw_arc(spot, 11.0, 0.0, TAU, 16, UiStyle.OUTLINE, 3.0)
		UiStyle.draw_outlined_text(self, str(heard["label"]), spot + Vector2(-120.0, -18.0), 19, Color("ffb35c"), 240.0, 5)
	var here: Vector3 = _pilot_position()
	var at_pilot: Vector2 = to_screen(Vector2(here.x, here.z))
	var facing: Vector3 = _pilot_facing()
	var ahead: Vector2 = Vector2(facing.x, facing.z).normalized() if Vector2(facing.x, facing.z).length() > 0.01 else Vector2.UP
	var side: Vector2 = ahead.orthogonal()
	var arrow: PackedVector2Array = PackedVector2Array([at_pilot + ahead * 18.0, at_pilot - ahead * 11.0 + side * 11.0, at_pilot - ahead * 5.0, at_pilot - ahead * 11.0 - side * 11.0])
	draw_colored_polygon(arrow, Color("ff5a3c"))
	draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]), Color.WHITE, 3.0)
	_draw_furniture()


## The title, north, and the scale bar.
func _draw_furniture() -> void:
	UiStyle.draw_outlined_text(self, "MAP", Vector2(34.0, 64.0), 40, UiStyle.GOLD, 200.0, 7)
	UiStyle.draw_outlined_text(self, "N", Vector2(46.0, 140.0), 30, Color.WHITE, 60.0, 6)
	draw_line(Vector2(60.0, 175.0), Vector2(60.0, 150.0), Color.WHITE, 4.0)
	var metres: float = 1000.0
	for nice: float in [1000.0, 2000.0, 5000.0, 10000.0, 20000.0]:
		if nice * _zoom <= size.x * 0.22:
			metres = nice
	var length: float = metres * _zoom
	var origin: Vector2 = Vector2(40.0, size.y - 50.0)
	draw_rect(Rect2(origin - Vector2(0.0, 6.0), Vector2(length, 12.0)), Color.WHITE)
	draw_rect(Rect2(origin - Vector2(0.0, 6.0), Vector2(length * 0.5, 12.0)), UiStyle.OUTLINE)
	UiStyle.draw_outlined_text(self, "%d km" % roundi(metres / 1000.0), origin + Vector2(length + 14.0, 8.0), 20, Color.WHITE, 120.0, 5)


func _pilot_position() -> Vector3:
	if open_world == null:
		return Vector3.ZERO
	return open_world.pilot.global_position if open_world.mode == OpenWorld.Mode.ON_FOOT else open_world.plane.global_position


func _pilot_facing() -> Vector3:
	if open_world.mode == OpenWorld.Mode.ON_FOOT:
		return -open_world.pilot.global_transform.basis.z
	return open_world.plane.forward()


func _button(caption: String, action: Callable, colour: Color) -> void:
	var button: Button = Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(130.0 if caption.length() > 2 else 96.0, 90.0)
	UiStyle.style_button(button, colour, 30)
	button.pressed.connect(action)
	_buttons.add_child(button)
