## The palette windows (decomp/spec/items.md 10 "Palettes", "The two windows"; UI/ColoringPrism.img): the Mystery
## Palette's result (ColoringPrismRandom/ChangeCheck, "ok" closes) and the Palette Cleanser's question
## (PrismColorRestorer/ChangeCheck, "ok" sends the request, "BtOff" closes). Modal and centered; Esc closes, Enter
## does nothing. Each staticText sits in its lt–rb box (alignHorizontal 0 left, 1 right, 2 centered: a live result
## window, Screenshot_2026-10-21_182822, shows the values right-aligned and the titles centered; at the top), in
## Arial 12: fType 0 white, 1 white bold, 3 #404040, 14 #006699, 16 #CC0066, 21 #BBBBBB, 111 black bold. ItemName is
## "[part] name" (SP 1150), the values plain "%d" (tone 0..359, chroma and brightness − 100; a never-dyed item's raw
## zeros show 0 / −100 / −100, live), the ranges SP 3316–3322;
## the character stands facing left with its feet on Before / AfterAvatarPos, wearing the item with the old dye and
## the new one. The scene (res://ui/<client>/PaletteResultWindow.tscn / PaletteRestoreWindow.tscn, made by
## [method build_extras] from the scene's name) holds every text and both avatars.
class_name PaletteWindow
extends Control

signal confirmed

const UI_NAME: String = "ColoringPrism"
const RESULT_SCENE: String = "PaletteResultWindow"
const RESTORE_SCENE: String = "PaletteRestoreWindow"
const RESULT_ROOT: String = "ColoringPrismRandom/ChangeCheck/"
const RESTORE_ROOT: String = "PrismColorRestorer/ChangeCheck/"
const FONT_SIZE: int = 12
## fTypes drawn bold here though their style isn't (111, live).
const BOLD_TYPES: Array[int] = [111]
## The StringTable texts (SID_UI_COLORING_PRISM_*).
const STRINGS: Dictionary[String, String] = {
	"SID_UI_COLORING_PRISM_BEFORE": "Before",
	"SID_UI_COLORING_PRISM_AFTER": "After",
	"SID_UI_COLORING_PRISM_TONE": "Tone",
	"SID_UI_COLORING_PRISM_CHROMA": "Chroma",
	"SID_UI_COLORING_PRISM_BRIGHTNESS": "Brightness",
	"SID_UI_COLORING_PRISM_RANDOM_RESULT_MSG": "Mystery Palette has been used.",
	"SID_UI_COLORING_PRISM_RESULT_MSG": "The item color has changed as shown above.",
	"SID_UI_COLORING_PRISM_RESULT_CHECK_IT_OUT": "Please equip the item to check it out.",
	"SID_UI_COLORING_PRISM_RESTORE_MSG": "The item color will revert to its original color.",
	"SID_UI_COLORING_PRISM_RESTORE_ASK": "Do you wish to proceed?",
}
const PARTS: Array[String] = ["BeforePart", "AfterPart"]
const TEXTS: Array[String] = [
	"Title",
	"Tone",
	"Chroma",
	"Brightness",
	"ToneValue",
	"ChromaValue",
	"BrightnessValue",
	"ColorRange",
]
const SHARED_TEXTS: Array[String] = ["ItemName", "Message", "Message2", "CheckItOut"]
## SP 1150.
const ITEM_NAME: String = "[%s] %s"


static func create(restore: bool) -> PaletteWindow:
	var window := UiSceneBuilder.instantiate(RESTORE_SCENE if restore else RESULT_SCENE) as PaletteWindow
	if window != null:
		return window
	window = PaletteWindow.new()
	window.name = RESTORE_SCENE if restore else RESULT_SCENE
	window.build_extras()
	return window


func _get_root() -> String:
	return RESTORE_ROOT if String(name) == RESTORE_SCENE else RESULT_ROOT


func build_extras() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var layout: UiLayoutData = Assets.ui_layout(UI_NAME)
	if layout == null:
		return
	var root: String = _get_root()
	var back: TextureRect = UiSceneBuilder.make_canvas(layout, root + "backgrnd")
	back.name = "Back"
	add_child(back)
	size = back.size
	for text_name: String in SHARED_TEXTS:
		_add_text(layout, root + "staticText:" + text_name, text_name)
	for part: String in PARTS:
		var prefix: String = part.trim_suffix("Part")
		for text_name: String in TEXTS:
			_add_text(layout, "%s%s/staticText:%s%s" % [root, part, prefix, text_name], prefix + text_name)
		var avatar := Avatar.new()
		avatar.name = prefix + "Avatar"
		avatar.position = Vector2(layout.get_vector("%s%s/vector:%sAvatarPos" % [root, part, prefix]))
		add_child(avatar)
	for button_name: String in ["ok", "BtOff"]:
		var path: String = root + "button:" + button_name
		if layout.get_button(path).is_empty():
			continue
		var button: TextureButton = UiSceneBuilder.make_button(layout, path)
		button.name = button_name.capitalize().replace(" ", "")
		add_child(button)


## A staticText at [param path] as a [UiText] named [param text_name] (none when the layout lacks it).
func _add_text(layout: UiLayoutData, path: String, text_name: String) -> void:
	if layout.get_value(path + "/fType") == null:
		return
	var font_type: int = int(layout.get_value(path + "/fType", 0))
	var line := UiText.new()
	line.name = text_name
	line.font = Assets.ui_font(FONT_SIZE, UiFontTypes.is_bold(font_type) or font_type in BOLD_TYPES)
	line.font_size = FONT_SIZE
	line.color = UiFontTypes.get_color(font_type)
	var lt := Vector2(layout.get_vector(path + "/lt"))
	line.position = lt
	line.size = Vector2(layout.get_vector(path + "/rb")) - lt
	line.text = STRINGS.get(str(layout.get_value(path + "/SID", "")), "")
	line.set_meta(&"align", int(layout.get_value(path + "/alignHorizontal", 0)))
	add_child(line)
	_align(line)


func _ready() -> void:
	for button_name: String in ["Ok", "BtOff"]:
		var button: TextureButton = get_node_or_null(button_name)
		if button == null:
			continue
		button.pressed.connect(
			func() -> void:
				if button_name == "Ok" and String(name) == RESTORE_SCENE:
					confirmed.emit()
				queue_free(),
		)


## Shows [param item_id] on [param look] (the character's) with [param old_dye] before and [param new_dye] after.
func show_change(item_id: int, look: Array, old_dye: Dictionary, new_dye: Dictionary) -> void:
	var item: ItemData = Assets.item(item_id)
	_set_text("ItemName", ITEM_NAME % [get_part_name(item_id), item.item_name if item != null else ""])
	for index: int in PARTS.size():
		var prefix: String = PARTS[index].trim_suffix("Part")
		var dye: Dictionary = old_dye if index == 0 else new_dye
		# No dye is the raw zero dword (live: "0 / -100 / -100").
		_set_text(prefix + "ToneValue", str(int(dye.get("tone", 0))))
		_set_text(prefix + "ChromaValue", str(int(dye.get("chroma", 0)) - Dye.NEUTRAL))
		_set_text(prefix + "BrightnessValue", str(int(dye.get("brightness", 0)) - Dye.NEUTRAL))
		_set_text(
			prefix + "ColorRange",
			Dye.RANGE_NAMES[clampi(int(dye.get("range", 0)), 0, Dye.RANGE_NAMES.size() - 1)],
		)
		var avatar: Avatar = get_node_or_null(prefix + "Avatar")
		if avatar != null:
			avatar.wear(wearing(look, item_id, dye))
			avatar.show_action(avatar.stand_action, true)
			# The item's own effect is dyed with it, so the before and after have to show it.
			ItemEffectLayer.build_beside(avatar)


## [param look] with [param item_id] in its slot, dyed [param dye]. A cash weapon and the weapon under it are both in
## the look ([CashWeaponSkin]): each only replaces its own kind.
static func wearing(look: Array, item_id: int, dye: Dictionary) -> Array:
	var category: String = EquipSlots.get_category(item_id)
	var skin: bool = CashWeaponSkin.is_skin(item_id)
	var worn: Array = look.filter(
		func(entry: Array) -> bool:
			return entry[0] != category or CashWeaponSkin.is_skin(int(entry[1])) != skin,
	)
	worn.append([category, item_id, dye.duplicate()] if Dye.is_dyed(dye) else [category, item_id])
	return worn


## The body-part type name SP 1150 shows ("Hat", "Top"; "Weapon" for weapons).
static func get_part_name(item_id: int) -> String:
	if EquipSlots.is_weapon(item_id):
		return "Weapon"
	return str(ItemToolTip.CATEGORIES.get(EquipSlots.get_family(item_id), ""))


func _set_text(text_name: String, text: String) -> void:
	var line: UiText = get_node_or_null(text_name)
	if line != null:
		line.text = text
		_align(line)


## Places the text's run in its box by its alignHorizontal (the node keeps its box; the run moves).
func _align(line: UiText) -> void:
	var align: int = int(line.get_meta(&"align", 0))
	if align == 0 or line.font == null:
		return
	var box_left: float = line.get_meta(&"box_left", line.position.x)
	var box_width: float = line.get_meta(&"box_width", line.size.x)
	line.set_meta(&"box_left", box_left)
	line.set_meta(&"box_width", box_width)
	var width: float = line.font.get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	line.position.x = box_left + (box_width - width if align == 1 else floorf((box_width - width) / 2.0))


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	get_viewport().set_input_as_handled()
	if not key.echo and key.keycode == KEY_ESCAPE:
		queue_free()
