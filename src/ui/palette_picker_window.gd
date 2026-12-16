## The palette picker (decomp/spec/items.md 10 "The picker window"; UI/ColoringPrism.img/ColoringPrism, 466 x 721):
## where the Premium Coloring Prism (type 1), the Premium Palette (type 3) and the Weapon Effect Prism (type 4)
## have their color chosen. Each type shows its own background, whose title, slider labels and frames are painted
## into the art: the window itself only carries the preview, the three sliders and their value boxes, the color
## range combo, the motion combo, the preview tabs and the buttons, since the art holds no staticText at all.
## [br]The sliders are the value: tone = the thumb's position (0..359), chroma and brightness = position + 1
## (1..199). The value boxes hold the signed offset, the tone plainly and the other two as value − 100 with a "+"
## above it. Changing the range asks SP 1159 and resets the color to that range's (0, 100, 100). Reset asks SP 1158
## and puts back the dye the window opened with; it is enabled only while something differs. BtOff / back toggle
## between the item alone and the whole look, min / max between 100 % and 200 % zoom.
## [br]Confirm refuses with SP 6192 while nothing changed, then opens [PaletteConfirmWindow]; its Yes sends the
## color and the mode, and the server writes the dye pair ([method Dye.apply_mode]).
class_name PalettePickerWindow
extends Control

## The chosen color was confirmed: it is sent with [param mode] ([method Dye.apply_mode]).
signal picked(dye: Dictionary, mode: int)

const UI_NAME: String = "ColoringPrism"
const SCENE: String = "PalettePickerWindow"
const ROOT: String = "ColoringPrism/"
## The background each palette type is drawn on, and its node name.
const BACKGROUNDS: Dictionary[int, String] = { 1: "backgrnd", 3: "backgrnd_all", 4: "backgrnd_effect" }
## The ChangeCheck dialog's header per type (SID_UI_COLORING_PRISM_INFO1 / _INFO1_ALL; _INFO1_EFFECT is missing
## from this build's StringTable, so type 4 has none).
const HEADERS: Dictionary[int, String] = { 1: "Using a Palette", 3: "Using a Palette Pro", 4: "" }
## The modes a use can run in (items.md 10 "Mode"): 2 for types 1 and 3, 3 for type 4, and 1 / 4 when an already
## weapon-effect-dyed item is re-dyed by another type and the player keeps or drops that dye.
const MODE_ITEM: int = 2
const MODE_EFFECT: int = 3
const MODE_KEEP_EFFECT: int = 1
const MODE_REDYE: int = 4

## The preview hole in the art (measured: the background is transparent there), and the avatar's feet in it (the
## forest backdrop's ground line, centered).
const PREVIEW_AT := Vector2(33, 83)
const PREVIEW_SIZE := Vector2(400, 360)
const FEET_AT := Vector2(200, 288)
## The jump motion is drawn 30 px higher (items.md 10 "Tabs and preview").
const JUMP_LIFT: float = 30.0
const ZOOMS: Array[float] = [1.0, 2.0]
## The preview backdrop tabs: the child window's place and size, its three 14 x 14 images laid out in it.
const TABS_AT := Vector2(371, 54)
const TAB_SIZE := Vector2(14, 14)
const TAB_PITCH: float = 19.0
const TAB_TOP: float = 2.0
const BACKDROPS: int = 3

## The motion combo's place (its entry art's origin) and the actions its four entries play.
const ACTION_AT := Vector2(24, 58)
const ACTION_ENTRIES: Array[String] = ["Stand", "Jump", "Attack", "Walk"]
const ATTACK_ACTION: StringName = &"swingO1"

## [slider name, y, the positions it has]. The thumb's position is the value (chroma and brightness + 1).
const SLIDERS: Array = [["Tone", 503.0, 360], ["Chroma", 533.0, 199], ["Brightness", 563.0, 199]]
const SLIDER_AT_X: float = 86.0
const SLIDER_WIDTH: float = 302.0
const SLIDER_HEIGHT: float = 18.0
const SLIDER_PAGE: int = 10
## The value boxes, by slider name (edit:h / :s / :v).
const EDITS: Dictionary[String, String] = { "Tone": "edit:h", "Chroma": "edit:s", "Brightness": "edit:v" }
## What a value box takes: the tone 0..359, the other two as an offset (items.md 10 "Value boxes").
const OFFSET_LIMIT: int = 99

const FONT_SIZE: int = 12
## The color range combo's colors, from the art's own entries (fontColor / focused / focusedBack) and the combo's
## fTypeColor. Its fType 30012 is outside the client's font table, so Arial 12 is assumed.
const RANGE_TEXT := Color8(0xDD, 0xDD, 0xDD)
const RANGE_ROW_TEXT := Color8(0x6E, 0x6E, 0x6E)
const RANGE_ROW_FOCUSED := Color.WHITE
const RANGE_ROW_BACK := Color8(0x2E, 0xA7, 0xED)
const RANGE_LIST_BACK := Color8(0x2B, 0x2B, 0x2B)
const RANGE_ROW_HEIGHT: float = 18.0

## SP 1158 (Reset) and SP 1159 (the range), SP 6192 (nothing changed) and
## SID_GAMEMSG_COLORING_WEAPON_EFFECT_PRISM_ALREADY_USE.
const ASK_RESET: String = (
	"The selected color value will be reset.\r\nAre you sure you want to revert it back?"
)
const ASK_RANGE: String = (
	"The selected color value will be reset.\r\nAre you sure you want to change the applied range?"
)
const SAME_COLOR: String = "The color is the same as the current applied color."
const ASK_KEEP_EFFECT: String = (
	"The item has been dyed by a\r\nWeapon Effect Palette.\r\nDo you want to keep the effect dye?\r\n"
	+ "(If you select No,\r\nthe effect will be re-dyed.)"
)

## The item being dyed and the look it is previewed on.
var item_id: int = 0
var look: Array = []
var palette_type: int = 1
var mode: int = MODE_ITEM
## The color the sliders are on, and the one the window opened with (Reset puts it back).
var dye: Dictionary = { "range": 0, "tone": 0, "chroma": Dye.NEUTRAL, "brightness": Dye.NEUTRAL }
var opening_dye: Dictionary = { "range": 0, "tone": 0, "chroma": Dye.NEUTRAL, "brightness": Dye.NEUTRAL }
## The HUD hooks: asking Yes / No, showing a notice and showing the ChangeCheck dialog. The field sets them;
## without them (a test) the window asks nothing and acts straight away.
var ask_handler: Callable = Callable()
var notice_handler: Callable = Callable()
var modal_handler: Callable = Callable()
var _item_only: bool = false
var _zoom: int = 0
var _backdrop: int = 0
## Where the color range combo sits among the window's children, so its open list can draw over the buttons and
## go back afterwards.
var _range_combo_place: int = 0
## The preview's item effect layers ([method _show_preview_effects]).
var _preview_effects: Array[ItemEffectLayer] = []
var _action: int = 0
## Set while code moves a slider or fills a box, so its own change doesn't come back around.
var _refreshing: bool = false


static func create() -> PalettePickerWindow:
	var window := UiSceneBuilder.instantiate(SCENE) as PalettePickerWindow
	if window != null:
		return window
	window = PalettePickerWindow.new()
	window.name = SCENE
	window.build_extras()
	return window


## The color a dye starts the window on: its own, or the neutral (0, 100, 100) of the All range when there is none.
static func starting_dye(stored: Dictionary) -> Dictionary:
	if stored.is_empty():
		return { "range": 0, "tone": 0, "chroma": Dye.NEUTRAL, "brightness": Dye.NEUTRAL }
	return {
		"range": int(stored.get("range", 0)),
		"tone": int(stored.get("tone", 0)),
		"chroma": int(stored.get("chroma", Dye.NEUTRAL)),
		"brightness": int(stored.get("brightness", Dye.NEUTRAL)),
	}


func build_extras() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var layout: UiLayoutData = Assets.ui_layout(UI_NAME)
	if layout == null:
		return
	_build_preview(layout)
	for type: int in BACKGROUNDS:
		var back: TextureRect = UiSceneBuilder.make_canvas(layout, ROOT + BACKGROUNDS[type])
		back.name = _background_name(type)
		add_child(back)
		size = back.size
	_build_tabs(layout)
	_build_action_combo(layout)
	_build_range_combo(layout)
	_build_sliders(layout)
	for button_name: String in ["Reset", "BtOff", "back", "confirm", "close", "max", "min"]:
		var button: TextureButton = UiSceneBuilder.make_button(layout, ROOT + "button:" + button_name)
		button.name = button_name.capitalize()
		add_child(button)


## The preview: the chosen backdrop and the avatar on it, under the background's transparent hole.
func _build_preview(layout: UiLayoutData) -> void:
	var preview := Control.new()
	preview.name = "Preview"
	preview.position = PREVIEW_AT
	preview.size = PREVIEW_SIZE
	preview.clip_contents = true
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var backdrop: TextureRect = UiSceneBuilder.make_canvas(layout, ROOT + "Preview/0")
	backdrop.name = "Backdrop"
	preview.add_child(backdrop)
	# The figure carries the place and the zoom, so the avatar keeps its scale for facing and its item effects,
	# which sit beside it, share its origin.
	var figure := Node2D.new()
	figure.name = "Figure"
	figure.position = FEET_AT
	preview.add_child(figure)
	var avatar := Avatar.new()
	avatar.name = "Avatar"
	figure.add_child(avatar)
	add_child(preview)


func _build_tabs(layout: UiLayoutData) -> void:
	var tabs := Control.new()
	tabs.name = "Tabs"
	tabs.position = TABS_AT
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index: int in BACKDROPS:
		var tab: TextureRect = UiSceneBuilder.make_canvas(layout, "%sTab/enabled/%d" % [ROOT, index])
		tab.name = "Tab%d" % index
		tab.position = Vector2(TAB_PITCH * index, TAB_TOP)
		tab.size = TAB_SIZE
		tab.mouse_filter = Control.MOUSE_FILTER_STOP
		tabs.add_child(tab)
	add_child(tabs)


## The motion combo: the chosen entry's button art, with the four stacked under it while the list is open.
func _build_action_combo(layout: UiLayoutData) -> void:
	var combo := Control.new()
	combo.name = "Action"
	combo.position = ACTION_AT
	for index: int in ACTION_ENTRIES.size():
		var entry: TextureRect = UiSceneBuilder.make_canvas(
			layout, "%sActionComboBox/%s/Bt/normal/0" % [ROOT, ACTION_ENTRIES[index]]
		)
		entry.name = ACTION_ENTRIES[index]
		entry.mouse_filter = Control.MOUSE_FILTER_STOP
		combo.add_child(entry)
		if index == 0:
			combo.size = entry.size
	add_child(combo)


## The color range combo: the three skin pieces, the chosen name over them and a list built when it opens.
func _build_range_combo(layout: UiLayoutData) -> void:
	var combo := Control.new()
	combo.name = "ColorRange"
	var lt := Vector2(layout.get_vector(ROOT + "combo:ColorRange/lt"))
	combo.position = lt
	combo.size = Vector2(layout.get_vector(ROOT + "combo:ColorRange/rb")) - lt
	var left: TextureRect = UiSceneBuilder.make_canvas(layout, ROOT + "ColorRangeComboBox/normal/0")
	left.name = "Left"
	combo.add_child(left)
	var middle: TiledTextureRect = UiSceneBuilder.make_tiled_canvas(layout, ROOT + "ColorRangeComboBox/normal/1")
	middle.name = "Middle"
	middle.position = Vector2(left.size.x, 0.0)
	var right: TextureRect = UiSceneBuilder.make_canvas(layout, ROOT + "ColorRangeComboBox/normal/2")
	right.name = "Right"
	right.position = Vector2(combo.size.x - right.size.x, 0.0)
	middle.size = Vector2(right.position.x - middle.position.x, middle.size.y)
	combo.add_child(middle)
	combo.add_child(right)
	var text := UiText.new()
	text.name = "Text"
	text.font = Assets.ui_font(FONT_SIZE)
	text.font_size = FONT_SIZE
	text.color = RANGE_TEXT
	text.position = Vector2(
		float(layout.get_value(ROOT + "combo:ColorRange/textLeft", 0)),
		float(layout.get_value(ROOT + "combo:ColorRange/textTop", 0)),
	)
	combo.add_child(text)
	add_child(combo)


func _build_sliders(layout: UiLayoutData) -> void:
	for slider_row: Variant in SLIDERS:
		var row: Array = slider_row
		var slider := UiScrollBar.new()
		slider.name = str(row[0])
		slider.horizontal = true
		slider.pieces_ui = UI_NAME
		slider.pieces = ROOT + "scrollBar"
		slider.set_pieces(layout, slider.pieces)
		slider.position = Vector2(SLIDER_AT_X, float(row[1]))
		slider.size = Vector2(SLIDER_WIDTH, SLIDER_HEIGHT)
		# A click on the track jumps the scroll bar's page (items.md 10 "Sliders").
		slider.page_step = SLIDER_PAGE
		add_child(slider)
		var path: String = ROOT + EDITS[str(row[0])]
		var edit := LineEdit.new()
		edit.name = str(row[0]) + "Edit"
		edit.max_length = int(layout.get_value(path + "/maxlen", 4))
		edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		edit.keep_editing_on_text_submit = true
		edit.context_menu_enabled = false
		UiTheme.apply(edit, UiTheme.PALE_EDIT)
		var lt := Vector2(layout.get_vector(path + "/lt"))
		edit.position = lt
		edit.size = Vector2(layout.get_vector(path + "/rb")) - lt
		add_child(edit)


static func _background_name(type: int) -> String:
	return "Backgrnd" + BACKGROUNDS[type].trim_prefix("backgrnd").capitalize()


func _ready() -> void:
	for slider_row: Variant in SLIDERS:
		var slider: UiScrollBar = get_node_or_null(NodePath(str((slider_row as Array)[0])))
		if slider != null:
			slider.scrolled.connect(func(_first: int) -> void: _on_slider_moved())
		var edit: LineEdit = get_node_or_null(NodePath(str((slider_row as Array)[0]) + "Edit"))
		if edit != null:
			edit.text_submitted.connect(func(_text: String) -> void: _commit_edits())
			edit.focus_exited.connect(_commit_edits)
	for index: int in BACKDROPS:
		var tab: Control = get_node_or_null(NodePath("Tabs/Tab%d" % index))
		if tab != null:
			tab.gui_input.connect(func(event: InputEvent) -> void: _on_tab_input(event, index))
	for index: int in ACTION_ENTRIES.size():
		var entry: Control = get_node_or_null(NodePath("Action/" + ACTION_ENTRIES[index]))
		if entry != null:
			entry.gui_input.connect(func(event: InputEvent) -> void: _on_action_input(event, index))
	var combo: Control = get_node_or_null(^"ColorRange")
	if combo != null:
		combo.gui_input.connect(_on_range_input)
		_range_combo_place = combo.get_index()
	for button_name: String in ["Reset", "BtOff", "Back", "Confirm", "Close", "Max", "Min"]:
		var button: TextureButton = get_node_or_null(NodePath(button_name))
		if button != null:
			button.pressed.connect(func() -> void: _on_button(button_name))
	set_process(true)
	_refresh()


## Opens the picker for [param palette_id] on [param on_item_id], whose entry data is [param data], previewed on
## [param on_look]. A weapon-effect dye on an item another type is dyeing asks whether to keep it
## ([param ask_yes_no] takes the question, a Yes and a No), which picks mode 1 or 4.
func open(
	palette_id: int,
	on_item_id: int,
	data: Dictionary,
	on_look: Array,
	ask_yes_no: Callable = Callable(),
) -> void:
	item_id = on_item_id
	look = on_look
	palette_type = Palettes.get_type(palette_id)
	var effect: Dictionary = Dye.effect_of(data)
	mode = MODE_EFFECT if palette_type == 4 else MODE_ITEM
	opening_dye = starting_dye(effect if mode == MODE_EFFECT else Dye.of(data))
	dye = opening_dye.duplicate()
	_show_background()
	_refresh()
	if palette_type != 4 and Dye.is_weapon_effect(effect) and ask_yes_no.is_valid():
		ask_yes_no.call(
			ASK_KEEP_EFFECT,
			func() -> void: mode = MODE_KEEP_EFFECT,
			func() -> void: mode = MODE_REDYE,
		)


func _show_background() -> void:
	for type: int in BACKGROUNDS:
		var back: Control = get_node_or_null(NodePath(_background_name(type)))
		if back != null:
			back.visible = type == palette_type


func _process(delta: float) -> void:
	var avatar: Avatar = get_node_or_null(^"Preview/Avatar")
	if avatar != null:
		avatar.advance(delta * 1000.0)


func _on_slider_moved() -> void:
	if _refreshing:
		return
	for slider_row: Variant in SLIDERS:
		var row: Array = slider_row
		var slider: UiScrollBar = get_node_or_null(NodePath(str(row[0])))
		if slider != null:
			dye[_key_of(str(row[0]))] = slider.first + (0 if str(row[0]) == "Tone" else 1)
	_refresh()


## Takes what the three value boxes hold: the tone plainly, the other two as an offset from 100.
func _commit_edits() -> void:
	if _refreshing:
		return
	for slider_row: Variant in SLIDERS:
		var name_of: String = str((slider_row as Array)[0])
		var edit: LineEdit = get_node_or_null(NodePath(name_of + "Edit"))
		if edit == null:
			continue
		var typed: int = int(edit.text.strip_edges())
		if name_of == "Tone":
			dye["tone"] = clampi(typed, 0, int((slider_row as Array)[2]) - 1)
		else:
			dye[_key_of(name_of)] = Dye.NEUTRAL + clampi(typed, -OFFSET_LIMIT, OFFSET_LIMIT)
	_refresh()


static func _key_of(slider_name: String) -> String:
	return slider_name.to_lower()


## Puts the window back in step with [member dye]: the sliders, the boxes, the range name, the preview and which
## buttons are enabled.
func _refresh() -> void:
	_refreshing = true
	for slider_row: Variant in SLIDERS:
		var row: Array = slider_row
		var name_of: String = str(row[0])
		var value: int = int(dye.get(_key_of(name_of), 0))
		var position_of: int = value if name_of == "Tone" else value - 1
		var slider: UiScrollBar = get_node_or_null(NodePath(name_of))
		if slider != null:
			slider.set_range(int(row[2]) - 1 + SLIDER_PAGE, SLIDER_PAGE, position_of)
		var edit: LineEdit = get_node_or_null(NodePath(name_of + "Edit"))
		if edit != null:
			edit.text = str(value) if name_of == "Tone" else _offset_text(value)
	var text: UiText = get_node_or_null(^"ColorRange/Text")
	if text != null:
		text.text = Dye.RANGE_NAMES[clampi(int(dye.get("range", 0)), 0, Dye.RANGE_NAMES.size() - 1)]
	var reset: TextureButton = get_node_or_null(^"Reset")
	if reset != null:
		reset.disabled = dye == opening_dye
	# BtOff / back and min / max share a place and take turns, so only the one that does something is shown.
	for pair: Array in [["BtOff", not _item_only], ["Back", _item_only], ["Max", _zoom == 0], ["Min", _zoom == 1]]:
		var button: TextureButton = get_node_or_null(NodePath(str(pair[0])))
		if button != null:
			button.visible = bool(pair[1])
	_refresh_preview()
	_refreshing = false


## Chroma and brightness are shown as value − 100, with a "+" above 100 (as the two result windows show them).
static func _offset_text(value: int) -> String:
	var offset: int = value - Dye.NEUTRAL
	return "+%d" % offset if offset > 0 else str(offset)


func _refresh_preview() -> void:
	var backdrop: TextureRect = get_node_or_null(^"Preview/Backdrop")
	var layout: UiLayoutData = Assets.ui_layout(UI_NAME)
	if backdrop != null and layout != null:
		var canvas: SpriteData = layout.get_canvas("%sPreview/%d" % [ROOT, _backdrop])
		if canvas != null:
			backdrop.texture = canvas.texture
	for index: int in BACKDROPS:
		var tab: TextureRect = get_node_or_null(NodePath("Tabs/Tab%d" % index))
		if tab != null and layout != null:
			var state: String = "selected" if index == _backdrop else "enabled"
			var canvas: SpriteData = layout.get_canvas("%sTab/%s/%d" % [ROOT, state, index])
			if canvas != null:
				tab.texture = canvas.texture
	for index: int in ACTION_ENTRIES.size():
		var entry: Control = get_node_or_null(NodePath("Action/" + ACTION_ENTRIES[index]))
		if entry != null:
			entry.visible = index == _action
	var figure: Node2D = get_node_or_null(^"Preview/Figure")
	var avatar: Avatar = get_node_or_null(^"Preview/Figure/Avatar")
	if figure == null or avatar == null:
		return
	figure.scale = Vector2.ONE * ZOOMS[_zoom]
	avatar.wear(_preview_look())
	var jumping: bool = ACTION_ENTRIES[_action] == "Jump"
	figure.position = FEET_AT - Vector2(0.0, JUMP_LIFT if jumping else 0.0)
	avatar.show_action(_preview_action(avatar), true)
	_show_preview_effects(avatar)


## The worn items' own effects on the preview ([ItemEffectLayer]), which the picker needs as much as the parts: a
## Weapon Effect Prism colors nothing else. Rebuilt only when the look brings other effects, so dragging a slider
## doesn't restart them; the color follows the avatar's own effect dyes every frame.
func _show_preview_effects(avatar: Avatar) -> void:
	var shown: Array[int] = []
	for layer: ItemEffectLayer in _preview_effects:
		if is_instance_valid(layer):
			shown.append(layer.item_id)
	var wanted: Array[int] = []
	var effects: SpriteAnimationSetData = Assets.item_effects()
	for worn: int in avatar.get_item_effect_ids():
		if effects != null and not ItemEffects.get_state(effects, worn, avatar.action).is_empty():
			wanted.append(worn)
	if shown == wanted:
		return
	_preview_effects = ItemEffectLayer.build_beside(avatar)


## The look the preview wears: the whole look with the item dyed, or (BtOff) the item alone.
func _preview_look() -> Array:
	var worn: Array = PaletteWindow.wearing(look, item_id, dye)
	if not _item_only:
		return worn
	return worn.filter(func(entry: Array) -> bool: return int(entry[1]) == item_id)


func _preview_action(avatar: Avatar) -> StringName:
	match ACTION_ENTRIES[_action]:
		"Jump":
			return Avatar.JUMP_ACTION
		"Attack":
			return ATTACK_ACTION
		"Walk":
			return avatar.walk_action
		_:
			return avatar.stand_action


func _on_tab_input(event: InputEvent, index: int) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	_backdrop = index
	_refresh()


func _on_action_input(event: InputEvent, index: int) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var list: Control = get_node_or_null(^"Action/List")
	if list == null:
		_open_action_list()
		return
	_action = index
	list.queue_free()
	_refresh()


## The four motions stacked under the combo while it is open; a pick closes it.
func _open_action_list() -> void:
	var combo: Control = get_node_or_null(^"Action")
	var layout: UiLayoutData = Assets.ui_layout(UI_NAME)
	if combo == null or layout == null:
		return
	var list := Control.new()
	list.name = "List"
	list.position = Vector2(0.0, combo.size.y)
	for index: int in ACTION_ENTRIES.size():
		var entry: TextureRect = UiSceneBuilder.make_canvas(
			layout, "%sActionComboBox/%s/Bt/normal/0" % [ROOT, ACTION_ENTRIES[index]]
		)
		entry.position = Vector2(0.0, combo.size.y * index)
		entry.mouse_filter = Control.MOUSE_FILTER_STOP
		entry.gui_input.connect(
			func(event: InputEvent) -> void:
				var click := event as InputEventMouseButton
				if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
					return
				_action = index
				list.queue_free()
				_refresh(),
		)
		list.add_child(entry)
	combo.add_child(list)


func _on_range_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var list: Control = get_node_or_null(^"ColorRange/List")
	if list != null:
		_close_range_list()
		return
	_open_range_list()


func _open_range_list() -> void:
	var combo: Control = get_node_or_null(^"ColorRange")
	if combo == null:
		return
	# The list hangs out of the combo's own rect, over the buttons, which are built after it: while it is open the
	# combo draws last.
	move_child(combo, -1)
	var text_left: float = (get_node(^"ColorRange/Text") as Control).position.x
	var list := ColorRect.new()
	list.name = "List"
	list.color = RANGE_LIST_BACK
	list.position = Vector2(0.0, combo.size.y)
	list.size = Vector2(combo.size.x, RANGE_ROW_HEIGHT * Dye.RANGE_NAMES.size())
	for index: int in Dye.RANGE_NAMES.size():
		var row := ColorRect.new()
		row.color = RANGE_ROW_BACK if index == int(dye.get("range", 0)) else RANGE_LIST_BACK
		row.position = Vector2(0.0, RANGE_ROW_HEIGHT * index)
		row.size = Vector2(list.size.x, RANGE_ROW_HEIGHT)
		var text := UiText.new()
		text.font = Assets.ui_font(FONT_SIZE)
		text.font_size = FONT_SIZE
		text.color = RANGE_ROW_FOCUSED if index == int(dye.get("range", 0)) else RANGE_ROW_TEXT
		text.position = Vector2(text_left, 2.0)
		text.text = Dye.RANGE_NAMES[index]
		row.add_child(text)
		row.gui_input.connect(
			func(event: InputEvent) -> void:
				var click := event as InputEventMouseButton
				if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
					return
				_close_range_list()
				choose_range(index),
		)
		list.add_child(row)
	combo.add_child(list)


## Closes the color range list and puts the combo back among the window's children, before the buttons.
func _close_range_list() -> void:
	var list: Control = get_node_or_null(^"ColorRange/List")
	if list != null:
		list.queue_free()
	var combo: Control = get_node_or_null(^"ColorRange")
	if combo != null:
		move_child(combo, _range_combo_place)


## Picks color range [param index]: the window asks SP 1159 first and, on Yes, resets the color to that range's
## (0, 100, 100). Picking the range already chosen changes nothing.
func choose_range(index: int) -> void:
	if index == int(dye.get("range", 0)):
		return
	var change: Callable = func() -> void:
		dye = { "range": index, "tone": 0, "chroma": Dye.NEUTRAL, "brightness": Dye.NEUTRAL }
		_refresh()
	if _ask(ASK_RANGE, change):
		return
	change.call()


func _on_button(button_name: String) -> void:
	match button_name:
		"Reset":
			var restore: Callable = func() -> void:
				dye = opening_dye.duplicate()
				_refresh()
			if not _ask(ASK_RESET, restore):
				restore.call()
		"BtOff", "Back":
			_item_only = button_name == "BtOff"
			_refresh()
		"Max", "Min":
			_zoom = 1 if button_name == "Max" else 0
			_refresh()
		"Confirm":
			confirm()
		"Close":
			queue_free()


## Confirms the color: refused with SP 6192 while it is the one the item already carries, else the ChangeCheck
## dialog, whose Yes emits [signal picked].
func confirm() -> void:
	if dye == opening_dye:
		_notify(SAME_COLOR)
		return
	var window: PaletteConfirmWindow = PaletteConfirmWindow.create()
	window.show_change(item_id, look, opening_dye, dye, str(HEADERS.get(palette_type, "")))
	window.confirmed.connect(
		func() -> void:
			picked.emit(dye.duplicate(), mode)
			queue_free(),
	)
	_show_modal(window)



## Asks [param question] and runs [param yes] on Yes. Returns whether it could ask at all.
func _ask(question: String, yes: Callable) -> bool:
	if not ask_handler.is_valid():
		return false
	ask_handler.call(question, yes)
	return true


func _notify(text: String) -> void:
	if notice_handler.is_valid():
		notice_handler.call(text)


func _show_modal(window: Control) -> void:
	if modal_handler.is_valid():
		modal_handler.call(window)
	else:
		add_child(window)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	get_viewport().set_input_as_handled()
	if not key.echo and key.keycode == KEY_ESCAPE:
		queue_free()
