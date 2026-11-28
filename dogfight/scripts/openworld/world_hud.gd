class_name WorldHud
extends CanvasLayer
## What the open world adds to the screen: one big button for whatever can be
## done here (get in, get out, talk), where the pilot is, what they have been
## asked to do, a line of news now and then, and a panel for talking to
## people: a heading, what they say, and the answers there are to give.

signal dialog_closed

const TOAST_TIME: float = 4.5

## The marker over wherever the mission in hand wants the pilot to go.
var waypoint: WaypointMarker
## The map, and the button that opens it.
var map: WorldMap
var map_button: Button
## Where an answered radio call wants the pilot.
var event_marker: WaypointMarker

## A radio call: who is calling, what they say, and answer / ignore.
var _radio: PanelContainer
var _radio_title: Label
var _radio_text: Label
var _radio_answer: Callable
var _radio_buttons: HBoxContainer

var _action_button: Button
var _action: Callable
var _place_label: Label
var _task_label: Label
var _task_backing: PanelContainer
var _toast_label: Label
var _toast_time: float = 0.0
var _dialog: PanelContainer
var _dialog_title: Label
var _dialog_text: Label
var _dialog_options: VBoxContainer
var _fade: ColorRect


func _ready() -> void:
	layer = 2
	var root: Control = Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	waypoint = WaypointMarker.new()
	waypoint.name = "Waypoint"
	root.add_child(waypoint)
	event_marker = WaypointMarker.new()
	event_marker.name = "EventMarker"
	event_marker.colour = Color("ff8a3c")
	root.add_child(event_marker)
	_place_label = _label(root, 30, UiStyle.WHITE)
	_across_the_top(_place_label, 22.0)

	_task_label = _label(root, 24, UiStyle.GOLD)
	# Below the corner panel and the damage diagram, on a dark backing.
	_task_backing = PanelContainer.new()
	_task_backing.add_theme_stylebox_override(&"panel", UiStyle.panel(Color(UiStyle.NAVY, 0.72), 16))
	_task_backing.position = Vector2(30.0, 372.0)
	_task_backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_task_backing.visible = false
	root.add_child(_task_backing)
	_task_label.reparent(_task_backing)
	_task_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_task_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_task_label.custom_minimum_size = Vector2(560.0, 0.0)

	# News goes low on the screen, above the big button, out of the way.
	_toast_label = _label(root, 30, UiStyle.WHITE)
	_toast_label.anchor_left = 0.0
	_toast_label.anchor_right = 1.0
	_toast_label.anchor_top = 1.0
	_toast_label.anchor_bottom = 1.0
	_toast_label.offset_top = -262.0
	_toast_label.offset_bottom = -212.0

	_action_button = Button.new()
	_action_button.name = "ActionButton"
	_action_button.custom_minimum_size = Vector2(360.0, 120.0)
	_action_button.anchor_left = 0.5
	_action_button.anchor_right = 0.5
	_action_button.anchor_top = 1.0
	_action_button.anchor_bottom = 1.0
	_action_button.offset_left = -180.0
	_action_button.offset_right = 180.0
	_action_button.offset_top = -190.0
	_action_button.offset_bottom = -70.0
	UiStyle.style_button(_action_button, UiStyle.GOLD, 34)
	_action_button.visible = false
	_action_button.pressed.connect(press_action)
	root.add_child(_action_button)

	_dialog = PanelContainer.new()
	_dialog.name = "Dialog"
	_dialog.add_theme_stylebox_override(&"panel", UiStyle.panel(Color(UiStyle.NAVY, 0.95), 26, UiStyle.OUTLINE, 5, 26))
	_dialog.anchor_left = 0.5
	_dialog.anchor_right = 0.5
	_dialog.anchor_top = 0.5
	_dialog.anchor_bottom = 0.5
	_dialog.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_dialog.grow_vertical = Control.GROW_DIRECTION_BOTH
	_dialog.custom_minimum_size = Vector2(1040.0, 0.0)
	_dialog.visible = false
	root.add_child(_dialog)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 16)
	_dialog.add_child(column)
	_dialog_title = Label.new()
	UiStyle.style_label(_dialog_title, 38, UiStyle.GOLD, 8)
	column.add_child(_dialog_title)
	_dialog_text = Label.new()
	UiStyle.style_label(_dialog_text, 26, Color(0.9, 0.95, 1.0), 5)
	_dialog_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialog_text.custom_minimum_size = Vector2(980.0, 0.0)
	column.add_child(_dialog_text)
	_dialog_options = VBoxContainer.new()
	_dialog_options.add_theme_constant_override(&"separation", 10)
	column.add_child(_dialog_options)

	_build_radio(root)
	map_button = Button.new()
	map_button.name = "MapButton"
	map_button.text = "MAP"
	map_button.anchor_left = 1.0
	map_button.anchor_right = 1.0
	map_button.offset_left = -196.0
	map_button.offset_right = -36.0
	map_button.offset_top = 286.0
	map_button.offset_bottom = 370.0
	UiStyle.style_button(map_button, Teams.COLOR_BLUE, 30)
	root.add_child(map_button)
	map = WorldMap.new()
	map.name = "Map"
	root.add_child(map)

	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.03, 0.06, 0.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)


func _process(delta: float) -> void:
	map_button.visible = not map.visible and not _dialog.visible
	_toast_time = maxf(_toast_time - delta, 0.0)
	_toast_label.modulate.a = clampf(_toast_time, 0.0, 1.0)
	_fade.color.a = move_toward(_fade.color.a, 0.0, delta * 0.8)
	if Input.is_action_just_pressed(GameSession.ACTION_INTERACT):
		press_action()


## Offers one thing to do ([param caption] on the big button), or nothing
## with an empty caption.
func offer(caption: String, action: Callable) -> void:
	_action = action
	_action_button.text = caption
	_action_button.visible = caption != "" and not _dialog.visible and not map.visible


## Does whatever the big button is offering.
func press_action() -> void:
	if _action_button.visible and _action.is_valid():
		_action.call()


func action_caption() -> String:
	return _action_button.text if _action_button.visible else ""


func show_place(place: String) -> void:
	_place_label.text = place


func show_task(task: String) -> void:
	_task_label.text = task
	_task_backing.visible = task != ""


## A line of news in the middle of the screen for a few seconds.
func toast(news: String) -> void:
	_toast_label.text = news
	_toast_time = TOAST_TIME


## A call on the radio: [param caller] and what they say, with ANSWER and
## IGNORE (or, with no [param on_answer], just the message for a while).
func radio(caller: String, text: String, on_answer: Callable = Callable()) -> void:
	_radio_title.text = "RADIO  -  %s" % caller
	_radio_text.text = text
	_radio_answer = on_answer
	_radio_buttons.visible = on_answer.is_valid()
	_radio.visible = true
	if not on_answer.is_valid():
		get_tree().create_timer(9.0).timeout.connect(func() -> void:
			if _radio_title.text == "RADIO  -  %s" % caller and not _radio_buttons.visible:
				_radio.visible = false)


func close_radio() -> void:
	_radio.visible = false


func is_radio_open() -> bool:
	return _radio.visible


func is_radio_asking() -> bool:
	return _radio.visible and _radio_buttons.visible


func answer_radio() -> void:
	_radio.visible = false
	if _radio_answer.is_valid():
		_radio_answer.call()


func _build_radio(root: Control) -> void:
	_radio = PanelContainer.new()
	_radio.name = "Radio"
	_radio.add_theme_stylebox_override(&"panel", UiStyle.panel(Color(0.12, 0.1, 0.06, 0.9), 18, Color("c98a2a"), 4, 16))
	_radio.position = Vector2(30.0, 520.0)
	_radio.custom_minimum_size = Vector2(620.0, 0.0)
	_radio.visible = false
	root.add_child(_radio)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 8)
	_radio.add_child(column)
	_radio_title = Label.new()
	UiStyle.style_label(_radio_title, 22, Color("ffb35c"), 5)
	column.add_child(_radio_title)
	_radio_text = Label.new()
	UiStyle.style_label(_radio_text, 21, Color(0.95, 0.92, 0.85), 4)
	_radio_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_radio_text.custom_minimum_size = Vector2(590.0, 0.0)
	column.add_child(_radio_text)
	_radio_buttons = HBoxContainer.new()
	_radio_buttons.add_theme_constant_override(&"separation", 12)
	column.add_child(_radio_buttons)
	for caption: String in ["ANSWER", "IGNORE"]:
		var button: Button = Button.new()
		button.name = caption.capitalize() + "Button"
		button.text = caption
		button.custom_minimum_size = Vector2(200.0, 70.0)
		UiStyle.style_button(button, UiStyle.GOLD if caption == "ANSWER" else Teams.COLOR_BLUE, 24)
		button.pressed.connect(answer_radio if caption == "ANSWER" else close_radio)
		_radio_buttons.add_child(button)


## Blacks the screen out for a moment (being fished out, being fetched).
func blink() -> void:
	_fade.color.a = 1.0


func is_talking() -> bool:
	return _dialog.visible


## Opens the panel: who is speaking, what they say, and the answers. Each
## answer is {"label": String, "action": Callable, "disabled": bool}; an
## answer with no action only closes the panel.
func talk(title: String, text: String, options: Array[Dictionary]) -> void:
	_dialog_title.text = title
	_dialog_text.text = text
	for old: Node in _dialog_options.get_children():
		_dialog_options.remove_child(old)
		old.queue_free()
	for answer: Dictionary in options:
		var button: Button = Button.new()
		button.text = str(answer.get("label", "..."))
		button.custom_minimum_size = Vector2(0.0, 84.0)
		var disabled: bool = answer.get("disabled", false)
		button.disabled = disabled
		UiStyle.style_button(button, UiStyle.GOLD if answer.has("action") else Teams.COLOR_BLUE, 28)
		var action: Callable = answer.get("action", Callable())
		button.pressed.connect(_on_answer.bind(action))
		_dialog_options.add_child(button)
	_dialog.visible = true
	_action_button.visible = false


func close_talk() -> void:
	if _dialog.visible:
		_dialog.visible = false
		dialog_closed.emit()


## The answers on offer, as their buttons (for the tests).
func answers() -> Array[Button]:
	var buttons: Array[Button] = []
	for child: Node in _dialog_options.get_children():
		buttons.append(child as Button)
	return buttons


func _on_answer(action: Callable) -> void:
	# The answer may open another panel: close this one first.
	close_talk()
	if action.is_valid():
		action.call()


## Stretches a label across the screen, [param down] pixels from the top.
func _across_the_top(label: Label, down: float) -> void:
	label.anchor_left = 0.0
	label.anchor_right = 1.0
	label.offset_left = 0.0
	label.offset_right = 0.0
	label.offset_top = down
	label.offset_bottom = down + 50.0


func _label(root: Control, size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiStyle.style_label(label, size, color, 7)
	root.add_child(label)
	return label
