## The picker's confirm dialog (decomp/spec/items.md 10 "The picker window", "Confirm";
## UI/ColoringPrism.img/ColoringPrism/ChangeCheck, 522 x 515): the look before and after the color chosen in
## [PalettePickerWindow], with "ok" sending and "BtOff" closing. Modal and centered, Esc closes.
## [br]Unlike the two result windows this art has no staticText, and the spec leaves its contents untraced, so the
## placing here is read off the art: the palette type's header in the empty bar at the top, each avatar in its
## before / after rect, the color range's name in the rounded bar under it and the three values each under their
## painted Tone / Chroma / Brightness label.
class_name PaletteConfirmWindow
extends Control

signal confirmed

const UI_NAME: String = "ColoringPrism"
const SCENE: String = "PaletteConfirmWindow"
const ROOT: String = "ColoringPrism/ChangeCheck/"
const FONT_SIZE: int = 12
## The header bar's box: the empty panel at the top of the art (24 to 68), with one line centered in it.
const HEADER_BOX := Rect2(32, 38, 458, 16)
## The color range's rounded bar and the three value cells, from the before rect's own top-left (the after side
## is the same, shifted by the gap between the two rects). A value goes under the label painted in its cell.
const RANGE_BOX := Rect2(25, 179, 163, 18)
const CELLS: Array[float] = [1.0, 70.0, 143.0]
const CELL_WIDTH: float = 69.0
const VALUE_TOP: float = 47.0
## The columns the cells hold, in order.
const VALUES: Array[String] = ["tone", "chroma", "brightness"]
const SIDES: Array[String] = ["Before", "After"]
const HEADER_COLOR := Color.WHITE
const TEXT_COLOR := Color8(0x40, 0x40, 0x40)


static func create() -> PaletteConfirmWindow:
	var window := UiSceneBuilder.instantiate(SCENE) as PaletteConfirmWindow
	if window != null:
		return window
	window = PaletteConfirmWindow.new()
	window.name = SCENE
	window.build_extras()
	return window


func build_extras() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var layout: UiLayoutData = Assets.ui_layout(UI_NAME)
	if layout == null:
		return
	var back: TextureRect = UiSceneBuilder.make_canvas(layout, ROOT + "backgrnd")
	back.name = "Back"
	add_child(back)
	size = back.size
	add_child(_make_text("Header", HEADER_BOX, HEADER_COLOR))
	for side: String in SIDES:
		var rect := Rect2(
			Vector2(layout.get_vector("%svector:%sPosLT" % [ROOT, side.to_lower()])),
			Vector2.ZERO,
		)
		rect.size = Vector2(layout.get_vector("%svector:%sPosRB" % [ROOT, side.to_lower()])) - rect.position
		var panel := Control.new()
		panel.name = side
		panel.position = rect.position
		panel.size = rect.size
		panel.clip_contents = true
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var avatar := Avatar.new()
		avatar.name = "Avatar"
		avatar.position = Vector2(rect.size.x / 2.0, rect.size.y * 0.9)
		panel.add_child(avatar)
		add_child(panel)
		add_child(_make_text(side + "Range", Rect2(rect.position + RANGE_BOX.position, RANGE_BOX.size), TEXT_COLOR))
		for index: int in VALUES.size():
			add_child(
				_make_text(
					side + VALUES[index].capitalize(),
					Rect2(
						rect.position.x + CELLS[index],
						rect.position.y + RANGE_BOX.position.y + VALUE_TOP,
						CELL_WIDTH,
						float(FONT_SIZE),
					),
					TEXT_COLOR,
				)
			)
	for button_name: String in ["ok", "BtOff"]:
		var button: TextureButton = UiSceneBuilder.make_button(layout, ROOT + "button:" + button_name)
		button.name = button_name.capitalize().replace(" ", "")
		add_child(button)


## A centered one-line text named [param text_name] filling [param box].
static func _make_text(text_name: String, box: Rect2, color: Color) -> UiText:
	var line := UiText.new()
	line.name = text_name
	line.font = Assets.ui_font(FONT_SIZE)
	line.font_size = FONT_SIZE
	line.color = color
	line.position = box.position
	line.size = box.size
	line.set_meta(&"box", box)
	return line


func _ready() -> void:
	for button_name: String in ["Ok", "BtOff"]:
		var button: TextureButton = get_node_or_null(NodePath(button_name))
		if button == null:
			continue
		button.pressed.connect(
			func() -> void:
				if button_name == "Ok":
					confirmed.emit()
				queue_free(),
		)


## Shows [param on_item_id] on [param look] with [param old_dye] before and [param new_dye] after, under
## [param header] (the palette type's).
func show_change(on_item_id: int, look: Array, old_dye: Dictionary, new_dye: Dictionary, header: String) -> void:
	_set_text("Header", header)
	for index: int in SIDES.size():
		var side: String = SIDES[index]
		var dye: Dictionary = old_dye if index == 0 else new_dye
		_set_text(side + "Range", Dye.RANGE_NAMES[clampi(int(dye.get("range", 0)), 0, Dye.RANGE_NAMES.size() - 1)])
		_set_text(side + "Tone", str(int(dye.get("tone", 0))))
		for key: String in ["chroma", "brightness"]:
			_set_text(side + key.capitalize(), str(int(dye.get(key, Dye.NEUTRAL)) - Dye.NEUTRAL))
		var avatar: Avatar = get_node_or_null(NodePath(side + "/Avatar"))
		if avatar != null:
			avatar.wear(PaletteWindow.wearing(look, on_item_id, dye))
			avatar.show_action(avatar.stand_action, true)
			# The item's own effect is dyed with it, so the before and after have to show it.
			ItemEffectLayer.build_beside(avatar)


## Puts [param text] in [param text_name], centered in the box it was built with.
func _set_text(text_name: String, text: String) -> void:
	var line: UiText = get_node_or_null(NodePath(text_name))
	if line == null:
		return
	line.text = text
	var box: Rect2 = line.get_meta(&"box", Rect2(line.position, line.size))
	line.set_meta(&"box", box)
	var width: float = 0.0
	if line.font != null:
		width = line.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	line.position = Vector2(box.position.x + floorf((box.size.x - width) / 2.0), box.position.y)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	get_viewport().set_input_as_handled()
	if not key.echo and key.keycode == KEY_ESCAPE:
		queue_free()
