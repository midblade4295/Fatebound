class_name WaypointMarker
extends Control
## Where the mission wants the pilot to go: a gold diamond over the place
## with its name and how far it is, or an arrow on the edge of the screen
## when it is out of view. Works on foot and in the air: it asks whichever
## camera is in use.

const EDGE_MARGIN: float = 90.0

var place: Vector3 = Vector3.ZERO
var caption: String = ""
var shown: bool = false
var colour: Color = UiStyle.GOLD


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if not shown or camera == null or size.x <= EDGE_MARGIN * 2.0 or size.y <= EDGE_MARGIN * 2.0:
		return
	var distance: float = camera.global_position.distance_to(place)
	var text: String = "%s  %.1f km" % [caption, distance / 1000.0] if distance >= 1000.0 else "%s  %d m" % [caption, roundi(distance)]
	var in_front: bool = not camera.is_position_behind(place)
	var at: Vector2 = camera.unproject_position(place) if in_front else Vector2.ZERO
	var safe: Rect2 = Rect2(Vector2.ZERO, size).grow(-EDGE_MARGIN)
	if in_front and safe.has_point(at):
		var diamond: PackedVector2Array = PackedVector2Array([at + Vector2(0.0, -16.0), at + Vector2(13.0, 0.0), at + Vector2(0.0, 16.0), at + Vector2(-13.0, 0.0)])
		draw_colored_polygon(diamond, colour)
		draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), UiStyle.OUTLINE, 3.0, true)
		UiStyle.draw_outlined_text(self, text, at + Vector2(-160.0, -26.0), 20, colour, 320.0, 5)
		return
	var centre: Vector2 = size * 0.5
	var relative: Vector3 = camera.global_transform.basis.inverse() * (place - camera.global_position)
	var direction: Vector2 = Vector2(relative.x, -relative.y)
	direction = direction.normalized() if direction.length_squared() > 0.0001 else Vector2.UP
	var reach: float = minf((size.x * 0.5 - EDGE_MARGIN) / maxf(absf(direction.x), 0.0001), (size.y * 0.5 - EDGE_MARGIN) / maxf(absf(direction.y), 0.0001))
	var tip: Vector2 = centre + direction * reach
	var side: Vector2 = direction.orthogonal() * 14.0
	var arrow: PackedVector2Array = PackedVector2Array([tip, tip - direction * 28.0 + side, tip - direction * 28.0 - side])
	draw_colored_polygon(arrow, colour)
	draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[0]]), UiStyle.OUTLINE, 3.0, true)
	UiStyle.draw_outlined_text(self, text, tip - direction * 60.0 + Vector2(-160.0, 4.0), 20, colour, 320.0, 5)
