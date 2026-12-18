## The Cash Shop's crate contents (login-and-channels.md "The Cash Shop window" 7, SpecialPreview; live
## 2026-10-24_18-56-36): under the crate sub-tab's single row, the selected crate's items for the viewer's gender in
## the server's order (no tiers or odds shown), 5 × 3 slots of "slot/back" (132 × 106, 137 × 109 apart) from
## slotlist_lt (5, 32): the raw icon doubled with its base at posIcon (34, 77) over Item.img's shadow (doubled, not
## smoothed, unlike the tooltip's; live), the name centered on posName (68, 80)
## (Arial 12 black, cut with "..." to 114 px). The VScr4 bar at scroll:line/lt (690, 32), 328 long, moves a row a step
## (the wheel too); a hover shows the item's tooltip. Its nodes are the slots, refilled as it scrolls; the panel's
## own art (the back, rateInfo) is the image's SpecialPreview group.
class_name CashShopCrateList
extends Control

## A double-click tries a reward on without offering it for purchase.
signal item_tried(item_id: int)

const ROOT: String = "SpecialPreview/"
const COLUMNS: int = 5
const ROWS: int = 3
const SPACING := Vector2(5, 3)
const NAME_ROOM: float = 114.0
const FONT_SIZE: int = 12
const SCROLL_WIDTH: float = 15.0

var items: Array[int] = []
var first_row: int = 0
var stats: CharacterStats
var _scroll: UiScrollBar
var _tips: Array[ItemToolTip] = []
var _tip_key: String = ""
var _hovered: int = -1


## The list's nodes from [param layout] (CashShopUI), placed at slotlist_lt of the SpecialPreview group.
static func create(layout: UiLayoutData) -> CashShopCrateList:
	var list := CashShopCrateList.new()
	list.name = "CrateList"
	list.mouse_filter = Control.MOUSE_FILTER_STOP
	var lt := Vector2(layout.get_vector(ROOT + "vector:slotlist_lt"))
	list.position = lt
	var back: SpriteData = layout.get_canvas(ROOT + "slot/back")
	var slot_size: Vector2 = back.texture.get_size() if back != null else Vector2(132, 106)
	var pitch: Vector2 = slot_size + SPACING
	list.size = Vector2(pitch.x * COLUMNS - SPACING.x, pitch.y * ROWS - SPACING.y)
	var font: Font = Assets.ui_font(FONT_SIZE)
	var item_layout: UiLayoutData = Assets.ui_layout(ItemToolTip.ITEM_UI)
	for cell: int in COLUMNS * ROWS:
		var slot := Control.new()
		slot.name = "Slot%d" % cell
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		@warning_ignore("integer_division")
		slot.position = Vector2(pitch.x * (cell % COLUMNS), pitch.y * (cell / COLUMNS))
		slot.size = slot_size
		list.add_child(slot)
		var art := TextureRect.new()
		art.name = "Back"
		art.texture = back.texture if back != null else null
		art.position = -Vector2(back.origin) if back != null else Vector2.ZERO
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(art)
		var shadow := TextureRect.new()
		shadow.name = "Shadow"
		shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shadow.stretch_mode = TextureRect.STRETCH_SCALE
		shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var shadow_art: SpriteData = item_layout.get_canvas(ItemToolTip.SHADOW) if item_layout != null else null
		if shadow_art != null:
			shadow.texture = shadow_art.texture
			shadow.size = shadow_art.texture.get_size() * ItemToolTip.ICON_SCALE
			shadow.position = (
				Vector2(layout.get_vector(ROOT + "slot/posIcon")) + ItemToolTip.SHADOW_OFFSET * ItemToolTip.ICON_SCALE
			)
		slot.add_child(shadow)
		var icon := TextureRect.new()
		icon.name = "Icon"
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		slot.add_child(icon)
		var item_name := UiText.new()
		item_name.name = "ItemName"
		item_name.font = font
		item_name.font_size = FONT_SIZE
		item_name.color = Color.BLACK
		item_name.size = Vector2(slot_size.x, FONT_SIZE + 4)
		slot.add_child(item_name)
	var bar := UiScrollBar.new()
	bar.name = "Scroll"
	bar.pieces = "VScr4"
	bar.size = Vector2(SCROLL_WIDTH, int(layout.get_value(ROOT + "scroll:line/length", 328)))
	bar.position = Vector2(layout.get_vector(ROOT + "scroll:line/lt")) - lt
	list.add_child(bar)
	return list


func _ready() -> void:
	_scroll = get_node_or_null(^"Scroll")
	if _scroll == null:
		return
	_scroll.scrolled.connect(
		func(first: int) -> void:
			first_row = first
			refresh(),
	)
	mouse_exited.connect(
		func() -> void:
			_hovered = -1
			_update_tip(),
	)
	set_items(items)


## Shows [param new_items] from the top.
func set_items(new_items: Array[int]) -> void:
	items = new_items
	first_row = 0
	if _scroll != null:
		_scroll.set_range(_get_total_rows(), ROWS, 0)
	refresh()


func refresh() -> void:
	var layout: UiLayoutData = Assets.ui_layout(CashShopStage.UI_NAME)
	if layout == null:
		return
	var icon_at := Vector2(layout.get_vector(ROOT + "slot/posIcon"))
	var name_at := Vector2(layout.get_vector(ROOT + "slot/posName"))
	for cell: int in COLUMNS * ROWS:
		var slot: Control = get_node("Slot%d" % cell)
		var index: int = first_row * COLUMNS + cell
		var item_id: int = items[index] if index < items.size() else 0
		slot.visible = item_id != 0
		if item_id == 0:
			continue
		var icon: TextureRect = slot.get_node(^"Icon")
		var item: ItemData = Assets.item(item_id)
		var raw: SpriteAnimationData = null
		if item != null:
			raw = item.icon_raw if item.icon_raw != null else item.icon
		var art: SpriteData = raw.frames[0] if raw != null and not raw.frames.is_empty() else null
		icon.texture = art.texture if art != null else null
		if art != null:
			icon.size = art.texture.get_size() * 2.0
			icon.position = icon_at - Vector2(art.origin) * 2.0
		var line: UiText = slot.get_node(^"ItemName")
		line.text = TextFormat.cut_to_width_trimmed(
			item.item_name if item != null else "",
			line.font,
			CashShopEntry.FONT_SIZE,
			NAME_ROOM,
		)
		# Centered with the width halved as an integer (live).
		var width: float = TextFormat.text_width(line.font, line.text, line.font_size)
		line.position = Vector2(name_at.x - floorf(width / 2.0), name_at.y)


func _get_total_rows() -> int:
	@warning_ignore("integer_division")
	return (items.size() + COLUMNS - 1) / COLUMNS


func _gui_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null:
		_hovered = _index_at(motion.position)
		_update_tip()
	var click := event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	if click.button_index == MOUSE_BUTTON_LEFT and click.double_click:
		var index: int = _index_at(click.position)
		if index >= 0 and index < items.size() and items[index] != 0:
			item_tried.emit(items[index])
			accept_event()
	elif _scroll != null and click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var step: int = -1 if click.button_index == MOUSE_BUTTON_WHEEL_UP else 1
		_scroll.set_range(_scroll.total, ROWS, first_row + step)
		first_row = _scroll.first
		refresh()
		accept_event()


func _index_at(at: Vector2) -> int:
	for cell: int in COLUMNS * ROWS:
		var slot: Control = get_node("Slot%d" % cell)
		if slot.visible and Rect2(slot.position, slot.size).has_point(at):
			return first_row * COLUMNS + cell
	return -1


## The hovered item's tooltip, placed in the stage.
func _update_tip() -> void:
	var host: Control = get_parent_control()
	while host != null and not host is CashShopStage:
		host = host.get_parent_control()
	if host == null:
		return
	var entry: Array = []
	if _hovered >= 0 and _hovered < items.size():
		entry = [items[_hovered], 1]
	_tip_key = ItemToolTip.update_hover(
		host,
		_tips,
		_tip_key,
		"%d:%s" % [_hovered, str(entry)],
		entry,
		{ },
		stats,
		false,
	)
