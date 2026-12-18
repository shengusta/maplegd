## The Cash Shop stage (login-and-channels.md "The Cash Shop window"; UI/CashShopUI.img, 1366 × 768; live
## 2026-10-24_18-55-25): the whole image built as nodes (its scene res://ui/<client>/CashShopUI.tscn), shown at
## [constant STAGE_OFFSET] (live: every piece sits 6 px right and 1 down of its origin; x matches the screen center
## minus cameraPos 677), with [method build_extras] adding the dynamic parts:
## - the category tabs (tab:category): 82 px apart from lt.x 459, ending at rb.y 119 (the selected one taller); the
##   Cart (tab 7) right-aligned to rb.x 1167 (live);
## - the category bar (categoryBar/<tab>) with its sub-tabs "A | B | C" (Arial 12 black, the current one bold);
## - the search box at layer:searchBackgrnd, the "No results found." cover;
## - the grid: 15 [CashShopEntry] (3 across, 5 down) from entry_lt (458, 181), 238 × 90 apart (the entry and 3 px;
##   live); 1 row on the crate sub-tab, with the selected crate's contents ([CashShopCrateList] in the image's
##   SpecialPreview group, at the context's back + wndOffset (14, 250)) under it;
## - the pager "1 | 2" (Arial 14 white, the current page bold, M) centered between page_lt.x and page_rb.x at
##   entry_lt.y + 90 × rows − 3 (login-and-channels.md 7); the bold sub-tab text is antialiased (live);
## - a single click selects only on the Cart (its buy checks, up to 5: SP 6007) and on the beauty / crate sub-tabs (the
##   cyan frame, one at a time); elsewhere it does nothing; the Cart's "Total %d" (Arial 12 white, the checked ones)
##   at (923, 644) and their sum (Arial 14 white) right-aligned to (1094, 643);
## - the Maple Points balance (the clone's only currency: CW's Leaf Points row) at leafPointValue;
## - the Cash Inventory (the account's locker; 2 rows, sorted Newest / NameDesc / NameAsc, searched by name) and the
##   Item Inventory (the Cash and Deco tabs, 3 rows, in slot order) as [CashShopItemGrid]s at their list_lt, with
##   moveToInven / destroy (asking SP 540) / moveToLocker, disabled while nothing is selected; a double-click moves the
##   item to the other panel, with no confirmation and no dragging (live 2026-10-25; the image's askMove art
##   is unused); the locker shows a count only above 1, the inventory every stackable's (live 2026-10-25_20-47-52);
## - the preview: the job (#1368B8) and name (black) centered on jobName / charName (Arial 12), the character
##   standing with its feet at (319, 244) and its pet by it at (399, 241) under its kind's name (live; M).
##   Double-clicking an entry tries the item on (again: off; a wrong gender: SP 6005 in
##   chat); the same body part is replaced (an overall clears the top and bottom, a two-handed weapon the shield,
##   a top or bottom the overall), a package tries every item, a pet replaces the pet. The try-on row (tryInfo_lt
##   (192, 330)) shows the tried items 38 px apart, 6 a page (prev / next); a double-click takes one off. default
##   brings back your own look and pet, takeoff leaves only the hair and face (no pet), buyall buys the tried
##   commodities (more than 5: SP 6007 and the first 5; one: its Buy; more: the cart's check-out).
##   The pet (your summoned one, or a tried pet) shows with petOn (a click hides it and shows petOff; no pet: petOff
##   disabled); a pet picked to try says "Hello!" (SP 3009) once, over itself (your own pet on entering doesn't).
##   preview_back opens the picker (layer:preview_back
##   and its 5 buttons; a pick shows layer:preview_backN, index 0 each visit); zoom (while the picker is closed)
##   opens layer:zoom_frame with zoomIn / zoomOut, a 2× magnify of the head (head point − magOffset (0, 26)). The
##   chat box (chatinput, Enter or "chat") puts a balloon over the character for 5 s in its own style, local only.
##   playAction loops the worn weapon's actions in its file order (not walk1 / walk2 / stand1 / stand2 / alert /
##   proneStab / prone / fly / jump / sit / ladder / rope) as one-time actions at normal speed, no gap, no sound, the
##   facing kept, until stopAction (shown meanwhile) or a look change stops it; it starts only standing on the floor
##   with no action playing (login-and-channels.md Preview pane "Play / Stop"). The character and its pet animate. The pane is a small field (UI/CashShopPreview.img, converted to
##   map/cash_shop_preview.tres: a foothold x 184–436 at y 250, a ladder at x 370): the character starts at its "sp"
##   portal and walks, climbs and jumps with the movement keys and swings its weapon with the attack key (a bow or
##   crossbow shoots, no arrow; a held key swings again once a swing ends; not while playing, typing, acting or
##   climbing), with its sound; the pet follows it as in the field ([PetMovementController], [PetView]).
## The dialogs and templates of the image (saleEntry, checkOut, sendGift, …) stay hidden; their own scripts use them.
class_name CashShopStage
extends Control

signal leave_requested
signal buy_requested(sn: int)
signal cart_buy_requested(sns: Array[int])
signal detail_requested(sn: int)
signal balance_requested
signal guide_requested
## The selected items to move or delete, in their shown order (the client sends them one at a time).
signal to_inventory_requested(serials: Array[int])
signal to_locker_requested(slots: Array[Vector2i])
signal delete_requested(serials: Array[int])

const UI_NAME: String = "CashShopUI"
const TEMPLATES: Array[String] = [
	"saleEntry",
	"checkOut",
	"slotEntity",
	"sendGift",
	"receiveGift",
	"packageDetail",
	"tooltipPackage",
	"BeautyPreview",
	"CashShopGuide",
	"SpecialPreview",
	"cameraPos",
	"cashLocker/combo_sort",
	"itemInven/combo_sort",
	"itemInven/tab_inven",
	"preview/sprite_magnify",
]
const STAGE_OFFSET := Vector2(6, 1)
const STAGE_SIZE := Vector2(1366, 768)
const TAB_STEP: float = 82.0
const CART_TAB: int = 7
const GRID_STEP := Vector2(238, 90)
const COLUMNS: int = 3
const ROWS: int = 5
const PER_PAGE: int = COLUMNS * ROWS
const PAGER_SIZE: int = 14
const TOTAL_SIZE: int = 14
const CART_TOO_MANY: String = "You can only purchase up to %d items at a time."
const CART_FULL: String = "You can store up to %d types of items in your cart."
const CART_MAX: int = 15
const CHECK_MAX: int = 5
const TOTAL_FORMAT: String = "Total %d"
## The beauty and crate sub-tabs (category, sub), where a click selects (login-and-channels.md 7).
const SELECTING_SUBS: Array[Vector2i] = [Vector2i(2, 0), Vector2i(4, 0), Vector2i(4, 1)]
## The crate sub-tab: 1 row, the crate list under it.
const CRATE_SUB := Vector2i(2, 0)
const CRATE_ROWS: int = 1
## The Beauty Hairstyles / Faces sub-tabs: 2 rows, the beauty preview under them.
const BEAUTY_SUBS: Array[Vector2i] = [Vector2i(4, 0), Vector2i(4, 1)]
const BEAUTY_ROWS: int = 2
const BEAUTY_SCRIPT: String = "res://ui/cash_shop_beauty_preview.gd"
const SUB_SEPARATOR: String = " | "
const PAGE_SEPARATOR: String = " | "
const FONT_SIZE: int = 12
const NO_RESULTS: String = "No results found."
const SEARCH_LIMIT: int = 20
const CONTEXT: NodePath = ^"context"
const LOCKER_SORTS: Array[String] = ["Newest", "NameDesc", "NameAsc"]
const INVENTORY_SORTS: Array[String] = ["Default", "NameDesc", "NameAsc"]
const INVENTORY_TABS: Array[int] = [ItemData.Tab.CASH, ItemData.Tab.DECO]
const JOB_COLOR := Color8(0x13, 0x68, 0xB8)
## The panels' empty text (live 2026-10-24_18-55-50; the color is M).
const NO_ITEMS: String = "No items found."
const NO_ITEMS_COLOR := Color8(0x31, 0x55, 0x73)
const AVATAR_AT := Vector2(319, 244)
const PET_AT := Vector2(399, 241)
## SP 540 (live 2026-10-25_20-46-32).
const DELETE_QUESTION: String = "The selected item will be deleted.\r\nAre you sure you want to delete this item?"
## SP 694: a noRemove item is in the selection (the delete batch stops before asking).
const CANNOT_DELETE: String = "This item cannot be deleted."
## The try-on row: 6 icons 38 px apart; SP 6005.
const TRY_PER_PAGE: int = 6
const TRY_STEP: float = 38.0
const WRONG_GENDER: String = "You cannot try on that item because the character's gender does not match."
const OVERALL_CATEGORY: String = "Longcoat"
const TOP_CATEGORY: String = "Coat"
const BOTTOM_CATEGORY: String = "Pants"
const SHIELD_CATEGORY: String = "Shield"
const WEAPON_CATEGORY: String = "Weapon"
const BACKGROUNDS: int = 5
const PET_HELLO: String = "Hello!"
const BALLOON_MS: float = 5000.0
const PET_BALLOON_STYLE: String = "pet/0"
const PET_BALLOON_GAP: int = 5
const MAGNIFY_SCALE: float = 2.0
const CHAT_LIMIT: int = 70
## Where the character starts without the preview field's "sp" portal ([method Assets.cash_shop_preview_map]).
const SPAWN_FALLBACK := Vector2i(243, 262)
const SPAWN_SEARCH_RISE: int = 60
## The body actions playAction skips (by prefix).
## playAction's tooltip.
const PLAY_TIP: String = "View an equipped item's graphic by attacking."
const SKIPPED_ACTIONS: Array[String] = [
	"walk1",
	"walk2",
	"stand1",
	"stand2",
	"alert",
	"proneStab",
	"prone",
	"fly",
	"jump",
	"sit",
	"ladder",
	"rope",
]

var catalog: CashShopData
var tab: int = 0
var sub: int = 0
var page: int = 0
var search: String = ""
var points: int = 0
## The cart's commodity SNs (up to 15 kinds), and the ones checked for buying (up to 5).
var cart: Array[int] = []
var cart_checked: Array[int] = []
## The entry with the selection frame (0 for none).
var selected_sn: int = 0
## The account's locker records ([method ServerCashShop.make_record]'s fields).
var locker: Array = []
var locker_sort: int = 0
## The item inventory panel's sort: 0 Default (slot order), 1 NameDesc, 2 NameAsc.
var inventory_sort: int = 0
## The crates' contents for the viewer's gender (crate item id → item ids; the server's stage).
var crates: Dictionary = { }
## The Beauty coupons' style pools (the server's stage): coupon id → {"male": [ids], "female": [ids]}.
var style_pools: Dictionary = { }
var inventory_tab: int = 0
## The field's inventory, the character's look and stats (set by the client).
var get_inventory: Callable = func() -> Dictionary:
	return { }
## How many more of an SN the account may buy (−1: no limit; the client).
## When commodity sn can be bought again (Unix seconds; 0: now): the package tooltip's "Available Again" line.
var get_available_at: Callable = func(_sn: int) -> int:
	return 0
var get_buy_left: Callable = func(_sn: int) -> int:
	return -1
var get_look: Callable = func() -> Array:
	return []
var get_stats: Callable = func() -> CharacterStats:
	return null
var get_pet: Callable = func() -> int:
	return 0
## The character's name tag and chat balloon styles (its rings: 0 for the plain ones).
var get_tag_style: Callable = func() -> int:
	return 0
var get_balloon_style: Callable = func() -> int:
	return 0
## The tried items in order: {"item_id", "sn"} (sn 0 for a locker / inventory item or crate reward).
## A crate reward also has "preview_only": true, so it affects the look but not the try-on row.
var tried: Array[Dictionary] = []
var try_page: int = 0
## takeoff: the base look is the bare one (hair and face) and no pet.
var bare: bool = false
## A style the beauty preview tried on: category ("Hair" / "Face") → its id (mixed ids too).
var tried_styles: Dictionary = { }
## The coupon the beauty preview shows (0 for none).
var _beauty_coupon: int = 0
## The pet shown: −1 your own, 0 none, else a tried pet item.
var preview_pet: int = -1
## A pet was just picked to try: the next shown pet says "Hello!".
var _pet_greeting: bool = false
## The pet hidden with petOn; the picked background; the zoom frame open.
var pet_hidden: bool = false
var background: int = 0
var zoomed: bool = false
## The preview field's physics and the character's movement in it (stage coordinates).
var _walker: PlayerMovementController
var _walk_ms: float = 0.0
## The pet following the preview's character (its kind shown; 0 for none) and its view.
var _wanted_pet_id: int = 0
var _pet_controller: PetMovementController
var _pet_view: PetView
## playAction's queue (the body's actions still to play); empty when idle.
## playAction's looping list (empty while stopped) and the next one in it.
var _play_list: Array[StringName] = []
var _play_index: int = 0
## The swung weapon's afterimage (null when it has none) and the swing sound waiting on its trail ("" when none),
## as a character in a field keeps them ([method CharacterView.start_swing_sound]).
var _swing_afterimage: AfterimageData
var _swing_sfx: String = ""
## The look and pet last shown: a change stops playAction.
var _shown_look: Array = []
var _locker_shown: Array[Dictionary] = []
var _inventory_shown: Array[Dictionary] = []


static func create() -> CashShopStage:
	return UiSceneBuilder.instantiate(UI_NAME) as CashShopStage


## Adds the dynamic nodes (saved with the scene) over the built image.
func build_extras() -> void:
	var layout: UiLayoutData = Assets.ui_layout(UI_NAME)
	for template: String in TEMPLATES:
		var node: CanvasItem = get_node_or_null(template)
		if node != null:
			node.visible = false
	var context: Control = get_node(CONTEXT)
	# The image's own tab and bar art become the dynamic ones below.
	for piece: String in ["tab_category", "categoryBar"]:
		(context.get_node(piece) as CanvasItem).visible = false
	# The bar is painted first and the tabs over it: the selected tab (47 px tall, no black bottom row) covers the
	# bar's top line (login-and-channels.md 7 "Category tab drawing").
	var bar := TextureRect.new()
	bar.name = "Bar"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	context.add_child(bar)
	var tabs := Control.new()
	tabs.name = "Tabs"
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	context.add_child(tabs)
	for index: int in CART_TAB + 1:
		var tab_art := TextureRect.new()
		tab_art.name = "Tab%d" % index
		tab_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tabs.add_child(tab_art)
	var subs := Control.new()
	subs.name = "Subs"
	subs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subs.position = Vector2(layout.get_vector("context/vector:subcategory_lt"))
	context.add_child(subs)
	var search_box: LineEdit = RoomChatLog.make_plain_input(SEARCH_LIMIT)
	search_box.name = "Search"
	search_box.keep_editing_on_text_submit = false
	var search_lt := Vector2(layout.get_vector("context/edit:searchEntity/lt"))
	var search_rb := Vector2(layout.get_vector("context/edit:searchEntity/rb"))
	search_box.position = search_lt
	search_box.size = search_rb - search_lt
	context.add_child(search_box)
	var grid := Control.new()
	grid.name = "Grid"
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	context.add_child(grid)
	var grid_lt := Vector2(layout.get_vector("context/vector:entry_lt"))
	for index: int in PER_PAGE:
		var entry: CashShopEntry = CashShopEntry.create()
		entry.name = "Entry%d" % index
		@warning_ignore("integer_division")
		entry.position = grid_lt + Vector2(GRID_STEP.x * (index % COLUMNS), GRID_STEP.y * (index / COLUMNS))
		grid.add_child(entry)
	var no_result := UiText.new()
	no_result.name = "NoResultText"
	no_result.font = Assets.ui_font(FONT_SIZE)
	no_result.font_size = FONT_SIZE
	no_result.color = Color.WHITE
	no_result.text = NO_RESULTS
	no_result.size = Vector2(200, FONT_SIZE + 4)
	context.add_child(no_result)
	var pager := Control.new()
	pager.name = "Pager"
	pager.mouse_filter = Control.MOUSE_FILTER_IGNORE
	context.add_child(pager)
	var balance := UiText.new()
	balance.name = "Points"
	balance.font = Assets.ui_font(FONT_SIZE)
	balance.font_size = FONT_SIZE
	balance.color = Color.BLACK
	balance.align_right = true
	balance.size = Vector2(160, FONT_SIZE + 4)
	var value_at := Vector2(layout.get_vector("context/vector:leafPointValue"))
	balance.position = value_at - Vector2(balance.size.x, 0)
	context.add_child(balance)
	var label := UiText.new()
	label.name = "PointsLabel"
	label.font = Assets.ui_font(FONT_SIZE)
	label.font_size = FONT_SIZE
	label.color = Color8(0x13, 0x68, 0xB8)
	label.text = "Maple Points"
	label.size = Vector2(160, FONT_SIZE + 4)
	label.position = Vector2(layout.get_vector("context/vector:leafPointLabel"))
	context.add_child(label)
	var count_text := UiText.new()
	count_text.name = "CartCount"
	count_text.font = Assets.ui_font(FONT_SIZE)
	count_text.font_size = FONT_SIZE
	count_text.color = Color.WHITE
	count_text.size = Vector2(120, FONT_SIZE + 4)
	count_text.position = Vector2(layout.get_vector("context/vector:cartSelectedCount"))
	context.add_child(count_text)
	var sum_text := UiText.new()
	sum_text.name = "CartSum"
	sum_text.font = Assets.ui_font(TOTAL_SIZE)
	sum_text.font_size = TOTAL_SIZE
	sum_text.color = Color.WHITE
	sum_text.align_right = true
	sum_text.size = Vector2(160, TOTAL_SIZE + 4)
	sum_text.position = Vector2(layout.get_vector("context/vector:cartSelectedPrice")) - Vector2(sum_text.size.x, 0)
	context.add_child(sum_text)
	for link: String in ["button_chargeCash", "button_probability"]:
		(context.get_node(link) as TextureButton).disabled = true
	_build_panels(layout)
	_build_preview(layout)
	_build_crate_list(layout)
	# The beauty preview: the image's BeautyPreview group with its own script.
	var beauty: Control = get_node(^"BeautyPreview")
	beauty.set_script(load(BEAUTY_SCRIPT))
	beauty.call(&"build_extras", layout)


## The crate sub-tab's contents panel: the image's SpecialPreview group at the context's back + wndOffset, its slot
## template hidden; rateInfo (a web link, enabled live) does nothing.
func _build_crate_list(layout: UiLayoutData) -> void:
	var panel: Control = get_node(^"SpecialPreview")
	var back: Control = get_node(CONTEXT).get_node(^"backgrnd")
	panel.position = back.position + Vector2(layout.get_vector("SpecialPreview/wndOffset"))
	(panel.get_node(^"slot") as CanvasItem).visible = false
	panel.add_child(CashShopCrateList.create(layout))


## The locker and inventory grids, their search boxes, combos and tabs.
func _build_panels(layout: UiLayoutData) -> void:
	for panel: String in ["cashLocker", "itemInven"]:
		var group: Control = get_node(panel)
		for piece: String in [
			"canvas_askMoveBack",
			"canvas_askMoveIcon",
			"button_askMoveConfirm",
			"button_askMoveCancel",
			"canvas_noResult",
		]:
			(group.get_node(piece) as CanvasItem).visible = false
		var rows: int = 2 if panel == "cashLocker" else 3
		var list_lt := Vector2(layout.get_vector(panel + "/vector:list_lt"))
		var scroll_lt := Vector2(layout.get_vector(panel + "/scroll:scrEntity/lt"))
		var grid: CashShopItemGrid = CashShopItemGrid.create(
			rows,
			scroll_lt - list_lt,
			int(layout.get_value(panel + "/scroll:scrEntity/length", 72)),
		)
		grid.name = "Grid"
		grid.position = list_lt
		group.add_child(grid)
		var search_box: LineEdit = RoomChatLog.make_plain_input(SEARCH_LIMIT)
		search_box.name = "Search"
		search_box.keep_editing_on_text_submit = false
		var search_lt := Vector2(layout.get_vector(panel + "/edit:editSearch/lt"))
		search_box.position = search_lt
		search_box.size = Vector2(layout.get_vector(panel + "/edit:editSearch/rb")) - search_lt
		group.add_child(search_box)
		var combo: CashShopCombo = CashShopCombo.create(
			layout,
			panel + "/combo:sort",
			LOCKER_SORTS if panel == "cashLocker" else INVENTORY_SORTS,
		)
		combo.name = "Sort"
		group.add_child(combo)
		var no_result := UiText.new()
		no_result.name = "NoResultText"
		no_result.font = Assets.ui_font(FONT_SIZE)
		no_result.font_size = FONT_SIZE
		no_result.color = NO_ITEMS_COLOR
		no_result.text = NO_ITEMS
		no_result.size = Vector2(160, FONT_SIZE + 4)
		no_result.position = Vector2(layout.get_vector(panel + "/vector:noResultText"))
		no_result.visible = false
		group.add_child(no_result)
	var tabs := Control.new()
	tabs.name = "Tabs"
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_node(^"itemInven").add_child(tabs)
	for index: int in INVENTORY_TABS.size():
		var tab_art := TextureRect.new()
		tab_art.name = "Tab%d" % index
		tab_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tabs.add_child(tab_art)


## The preview's job / name row, the character and its pet.
func _build_preview(layout: UiLayoutData) -> void:
	var preview: Control = get_node(^"preview")
	for piece: String in [
		"button_petOff",
		"button_stopAction",
		"layer_preview_back",
		"layer_zoom_frame",
		"button_zoomIn",
		"button_zoomOut",
		"button_preview_back0",
		"button_preview_back1",
		"button_preview_back2",
		"button_preview_back3",
		"button_preview_back4",
		"layer_preview_back1",
		"layer_preview_back2",
		"layer_preview_back3",
		"layer_preview_back4",
		"sprite_magnify",
	]:
		var node: CanvasItem = preview.get_node_or_null(piece)
		if node != null:
			node.visible = false
	for row: String in ["jobName", "charName"]:
		var line := UiText.new()
		line.name = row.capitalize().replace(" ", "")
		line.font = Assets.ui_font(FONT_SIZE)
		line.font_size = FONT_SIZE
		line.color = JOB_COLOR if row == "jobName" else Color.BLACK
		line.size = Vector2(120, FONT_SIZE + 4)
		line.position = Vector2(layout.get_vector("preview/vector:" + row))
		preview.add_child(line)
	var view := Control.new()
	view.name = "View"
	view.clip_contents = true
	var back: SpriteData = layout.get_canvas("preview/layer:preview_back0")
	view.position = -Vector2(back.origin)
	view.size = back.texture.get_size()
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(view)
	# Over every background layer (preview_back0..4); the buttons and the picker's layers draw over it.
	preview.move_child(view, preview.get_node(^"layer_preview_back4").get_index() + 1)
	for child: Node in preview.get_children():
		if child.name.begins_with("button_") or child.name in [&"layer_preview_back", &"layer_zoom_frame"]:
			preview.move_child(child, -1)
	var avatar := Avatar.new()
	avatar.name = "Avatar"
	avatar.position = AVATAR_AT - view.position
	view.add_child(avatar)
	var tag := NameTag.new()
	tag.name = "NameTag"
	tag.position = AVATAR_AT - view.position
	view.add_child(tag)
	var pet := SpriteAnimationPlayer.new()
	pet.name = "Pet"
	pet.position = PET_AT - view.position
	view.add_child(pet)
	var pet_tag := NameTag.new()
	pet_tag.name = "PetTag"
	pet_tag.position = PET_AT - view.position
	view.add_child(pet_tag)
	# The chat box (chatinput lt–rb) and the zoom's 2× head (a magnified copy of the character in the frame).
	var chat_box: LineEdit = RoomChatLog.make_plain_input(CHAT_LIMIT)
	chat_box.name = "ChatInput"
	chat_box.keep_editing_on_text_submit = true
	var chat_lt := Vector2(layout.get_vector("preview/edit:chatinput/lt"))
	chat_box.position = chat_lt
	chat_box.size = Vector2(layout.get_vector("preview/edit:chatinput/rb")) - chat_lt
	preview.add_child(chat_box)
	# The zoom: sprite:magnify's zoomed scene over the view, the character 2× on it (its head − magOffset at the
	# view's center).
	var magnify_art: SpriteData = layout.get_canvas("preview/sprite:magnify/0/0")
	var magnify := Control.new()
	magnify.name = "Magnify"
	magnify.visible = false
	magnify.clip_contents = true
	magnify.mouse_filter = Control.MOUSE_FILTER_IGNORE
	magnify.position = view.position
	magnify.size = view.size
	var magnify_back := TextureRect.new()
	magnify_back.name = "Back"
	magnify_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if magnify_art != null:
		magnify_back.texture = magnify_art.texture
		magnify_back.position = -Vector2(magnify_art.origin) - view.position
	magnify.add_child(magnify_back)
	# Doubled by a parent: the avatar's own scale is its facing.
	var zoom := Node2D.new()
	zoom.name = "Zoom"
	zoom.scale = Vector2(MAGNIFY_SCALE, MAGNIFY_SCALE)
	zoom.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	magnify.add_child(zoom)
	var copy := Avatar.new()
	copy.name = "Avatar"
	zoom.add_child(copy)
	preview.add_child(magnify)
	preview.move_child(magnify, view.get_index() + 1)
	var row := Control.new()
	row.name = "TryRow"
	var row_lt := Vector2(layout.get_vector("preview/vector:tryInfo_lt"))
	row.position = row_lt
	row.size = Vector2(layout.get_vector("preview/vector:tryInfo_rb")) - row_lt
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	preview.add_child(row)
	for index: int in TRY_PER_PAGE:
		var slot := ItemSlot.new()
		slot.name = "Slot%d" % index
		slot.show_count = false
		# Centered in its 35 × 35 cell (M).
		slot.position = Vector2(TRY_STEP * index + 1, 1)
		row.add_child(slot)


func _ready() -> void:
	if not has_node(CONTEXT):
		return
	# The tabs, sub-tabs and page numbers are hit-tested in _gui_input, and the stage covers the field: it takes the
	# clicks its children leave (the built scene saves its root mouse-transparent).
	mouse_filter = Control.MOUSE_FILTER_STOP
	catalog = CashShopData.get_catalog()
	var context: Control = get_node(CONTEXT)
	var exit: TextureButton = context.get_node(^"button_exit")
	exit.pressed.connect(
		func() -> void:
			leave_requested.emit(),
	)
	var help: TextureButton = context.get_node(^"button_help")
	help.pressed.connect(
		func() -> void:
			guide_requested.emit(),
	)
	var check: TextureButton = context.get_node(^"button_checkCash")
	check.pressed.connect(
		func() -> void:
			balance_requested.emit(),
	)
	# CW's Coupon button is disabled; Charge and the rates open web pages (out of scope).
	(context.get_node(^"button_coupon") as TextureButton).disabled = true
	var search_box: LineEdit = context.get_node(^"Search")
	TextFilter.guard(search_box)
	search_box.text_changed.connect(
		func(typed: String) -> void:
			search = typed.strip_edges()
			page = 0
			refresh(),
	)
	_connect_panels(context)
	for entry: Node in context.get_node(^"Grid").get_children():
		var cell: CashShopEntry = entry
		cell.buy_pressed.connect(
			func(sn: int) -> void:
				buy_requested.emit(sn),
		)
		cell.detail_pressed.connect(
			func(sn: int) -> void:
				detail_requested.emit(sn),
		)
		cell.cart_toggled.connect(_toggle_cart)
		cell.selected.connect(_on_entry_clicked)
		cell.tried.connect(
			func(sn: int) -> void:
				try_on(int((catalog.commodities.get(sn, { }) as Dictionary).get("ItemId", 0)), sn),
		)
	_connect_preview()
	var beauty: CashShopBeautyPreview = get_node_or_null(^"BeautyPreview") as CashShopBeautyPreview
	if beauty != null:
		beauty.style_tried.connect(_try_style)
	var crate_list: CashShopCrateList = get_node_or_null(^"SpecialPreview/CrateList") as CashShopCrateList
	if crate_list != null:
		crate_list.item_tried.connect(try_on.bind(0, true))
	refresh()


func _connect_panels(context: Control) -> void:
	var locker_group: Control = get_node(^"cashLocker")
	var inventory_group: Control = get_node(^"itemInven")
	var locker_grid: CashShopItemGrid = locker_group.get_node(^"Grid")
	var inventory_grid: CashShopItemGrid = inventory_group.get_node(^"Grid")
	# A double-click moves the item to the other panel (live; no confirmation).
	locker_grid.activated.connect(
		func(index: int) -> void:
			if index >= 0 and index < _locker_shown.size():
				to_inventory_requested.emit([int(_locker_shown[index].get("serial", 0))] as Array[int]),
	)
	inventory_grid.activated.connect(
		func(index: int) -> void:
			if index >= 0 and index < _inventory_shown.size():
				to_locker_requested.emit(
					[Vector2i(int(_inventory_shown[index]["tab"]), int(_inventory_shown[index]["slot"]))]
					as Array[Vector2i]
				),
	)
	locker_grid.hide_single_count = true
	locker_grid.selected.connect(
		func(_index: int) -> void:
			_update_move_buttons(),
	)
	inventory_grid.selected.connect(
		func(_index: int) -> void:
			_update_move_buttons(),
	)
	var to_inventory: TextureButton = locker_group.get_node(^"button_moveToInven")
	to_inventory.pressed.connect(
		func() -> void:
			var serials: Array[int] = []
			for record: Dictionary in locker_grid.get_selected_entries():
				serials.append(int(record.get("serial", 0)))
			if not serials.is_empty():
				to_inventory_requested.emit(serials),
	)
	var destroy: TextureButton = locker_group.get_node(^"button_destroy")
	destroy.pressed.connect(_ask_delete)
	var to_locker: TextureButton = inventory_group.get_node(^"button_moveToLocker")
	to_locker.pressed.connect(
		func() -> void:
			var slots: Array[Vector2i] = []
			for entry: Dictionary in inventory_grid.get_selected_entries():
				slots.append(Vector2i(int(entry["tab"]), int(entry["slot"])))
			if not slots.is_empty():
				to_locker_requested.emit(slots),
	)
	TextFilter.guard(locker_group.get_node(^"Search"))
	TextFilter.guard(inventory_group.get_node(^"Search"))
	(locker_group.get_node(^"Search") as LineEdit).text_changed.connect(
		func(_typed: String) -> void:
			_show_locker(),
	)
	(inventory_group.get_node(^"Search") as LineEdit).text_changed.connect(
		func(_typed: String) -> void:
			_show_inventory(),
	)
	(locker_group.get_node(^"Sort") as CashShopCombo).chosen.connect(
		func(index: int) -> void:
			locker_sort = index
			_show_locker(),
	)
	(inventory_group.get_node(^"Sort") as CashShopCombo).chosen.connect(
		func(index: int) -> void:
			inventory_sort = index
			_show_inventory(),
	)
	var cart_buy: TextureButton = context.get_node(^"button_cartBuy")
	cart_buy.pressed.connect(
		func() -> void:
			if not cart_checked.is_empty():
				cart_buy_requested.emit(cart_checked.duplicate()),
	)
	var cart_delete: TextureButton = context.get_node(^"button_cartDelete")
	cart_delete.pressed.connect(
		func() -> void:
			for sn: int in cart_checked:
				cart.erase(sn)
			cart_checked.clear()
			refresh(),
	)


func _find_hud() -> Hud:
	var node: Node = get_parent()
	while node != null and not node is Hud:
		node = node.get_parent()
	return node as Hud


## The locker's records to show ([param records]) and the inventory and preview again.
func set_locker(records: Array) -> void:
	locker = records
	if has_node(CONTEXT):
		_show_locker()
		_show_inventory()
		_show_preview()
		_show_try_row()


func _show_locker() -> void:
	var group: Control = get_node(^"cashLocker")
	var query: String = (group.get_node(^"Search") as LineEdit).text.strip_edges().to_lower()
	var shown: Array[Dictionary] = []
	for record: Variant in locker:
		var item: ItemData = Assets.item(int((record as Dictionary).get("item_id", 0)))
		if query.is_empty() or (item != null and item.item_name.to_lower().contains(query)):
			# The tooltip reads the end from the data, as an inventory entry carries it.
			var shown_record: Dictionary = (record as Dictionary).duplicate(true)
			var data: Dictionary = shown_record.get("data", { })
			if int(shown_record.get("expire", 0)) > 0 and not Pets.is_pet(int(shown_record.get("item_id", 0))):
				data[CashShopRules.EXPIRE_KEY] = int(shown_record["expire"])
			shown_record["data"] = data
			shown.append(shown_record)
	match locker_sort:
		0:
			shown.reverse()
		1, 2:
			shown.sort_custom(
				func(a: Dictionary, b: Dictionary) -> bool:
					var name_a: String = _item_name(int(a.get("item_id", 0)))
					var name_b: String = _item_name(int(b.get("item_id", 0)))
					return name_a > name_b if locker_sort == 1 else name_a < name_b,
			)
	_locker_shown = shown
	var grid: CashShopItemGrid = group.get_node(^"Grid")
	grid.stats = get_stats.call()
	grid.set_entries(shown)
	_show_no_result(group, shown.is_empty())
	_update_move_buttons()


func _show_inventory() -> void:
	var group: Control = get_node(^"itemInven")
	var layout: UiLayoutData = Assets.ui_layout(UI_NAME)
	var lt := Vector2(layout.get_vector("itemInven/tab:inven/lt"))
	var x: float = lt.x
	for index: int in INVENTORY_TABS.size():
		var art: TextureRect = group.get_node("Tabs/Tab%d" % index)
		var sprite: SpriteData = layout.get_canvas(
			"itemInven/tab:inven/%s/%d" % ["selected" if index == inventory_tab else "normal", index]
		)
		art.texture = sprite.texture if sprite != null else null
		if sprite != null:
			art.size = sprite.texture.get_size()
			art.position = Vector2(x, Vector2(layout.get_vector("itemInven/tab:inven/rb")).y - art.size.y)
			x += art.size.x
	var tab_id: int = INVENTORY_TABS[inventory_tab]
	var slots: Dictionary = (get_inventory.call() as Dictionary).get(tab_id, { })
	var query: String = (group.get_node(^"Search") as LineEdit).text.strip_edges().to_lower()
	var ordered: Array = slots.keys().filter(
		func(slot: Variant) -> bool:
			return int(slot) > 0,
	)
	ordered.sort()
	var shown: Array[Dictionary] = []
	for slot: Variant in ordered:
		var entry: Array = slots[slot]
		if not query.is_empty() and not _item_name(int(entry[0])).to_lower().contains(query):
			continue
		shown.append(
			{
				"item_id": int(entry[0]),
				"count": int(entry[1]),
				"data": entry[2] if entry.size() > 2 else { },
				"tab": tab_id,
				"slot": int(slot),
			}
		)
	if inventory_sort != 0:
		shown.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				var name_a: String = _item_name(int(a["item_id"]))
				var name_b: String = _item_name(int(b["item_id"]))
				return name_a > name_b if inventory_sort == 1 else name_a < name_b,
		)
	_inventory_shown = shown
	var grid: CashShopItemGrid = group.get_node(^"Grid")
	grid.stats = get_stats.call()
	grid.set_entries(shown)
	_show_no_result(group, shown.is_empty())
	_update_move_buttons()


## The panel's "No items found." cover (the icon and its text at noResultText), the slot art hidden: only for a
## search that matches nothing. An empty panel still shows its slots (live).
func _show_no_result(group: Control, empty: bool) -> void:
	var filter: LineEdit = group.get_node_or_null(^"Search") as LineEdit
	empty = empty and filter != null and not filter.text.strip_edges().is_empty()
	(group.get_node(^"canvas_itemSlot") as CanvasItem).visible = not empty
	(group.get_node(^"canvas_noResult") as CanvasItem).visible = empty
	(group.get_node(^"NoResultText") as CanvasItem).visible = empty


## The move / delete buttons, disabled while their panel has nothing selected (live).
func _update_move_buttons() -> void:
	var locker_grid: CashShopItemGrid = get_node(^"cashLocker/Grid")
	var inventory_grid: CashShopItemGrid = get_node(^"itemInven/Grid")
	var in_locker: bool = not locker_grid.get_selected_entries().is_empty()
	(get_node(^"cashLocker/button_moveToInven") as TextureButton).disabled = not in_locker
	(get_node(^"cashLocker/button_destroy") as TextureButton).disabled = not in_locker
	(get_node(^"itemInven/button_moveToLocker") as TextureButton).disabled = inventory_grid \
			.get_selected_entries() \
			.is_empty()


## destroy (login-and-channels.md 7): a noRemove item in the selection stops it (SP 694); else SP 540 asks, and
## Yes deletes every selected item.
func _ask_delete() -> void:
	var serials: Array[int] = []
	var hud: Hud = _find_hud()
	for record: Dictionary in (get_node(^"cashLocker/Grid") as CashShopItemGrid).get_selected_entries():
		var item: ItemData = Assets.item(int(record.get("item_id", 0)))
		if item != null and int(item.info.get("noRemove", 0)) != 0:
			if hud != null:
				hud.show_notice(CANNOT_DELETE)
			return
		serials.append(int(record.get("serial", 0)))
	if serials.is_empty():
		return
	if hud != null:
		hud.ask_yes_no(
			DELETE_QUESTION,
			func() -> void:
				delete_requested.emit(serials),
		)
	else:
		delete_requested.emit(serials)


## The preview's character (its look and name tag), job / name row and pet.
func _show_preview() -> void:
	var preview: Control = get_node(^"preview")
	var stats: CharacterStats = get_stats.call()
	var layout: UiLayoutData = Assets.ui_layout(UI_NAME)
	if stats != null:
		var job: UiText = preview.get_node(^"JobName")
		job.text = str(CharacterStats.JOB_NAMES.get(stats.job, ""))
		job.position.x = float(layout.get_vector("preview/vector:jobName").x) - floorf(_width(job.font, job.text) / 2.0)
		var char_name: UiText = preview.get_node(^"CharName")
		char_name.text = stats.character_name
		char_name.position.x = float(layout.get_vector("preview/vector:charName").x) - floorf(
			_width(char_name.font, char_name.text) / 2.0
		)
		var tag: NameTag = preview.get_node(^"View/NameTag")
		tag.lines = NameTag.character_lines(stats.character_name)
		tag.style = _preview_ring_style("nameTag", int(get_tag_style.call()))
	var avatar: Avatar = preview.get_node(^"View/Avatar")
	var look: Array = get_preview_look()
	var pet_id: int = get_pet.call() if preview_pet < 0 else preview_pet
	var has_pet: bool = pet_id != 0
	if pet_hidden:
		pet_id = 0
	# A look change (a try-on, a removal, Reset, Remove All, pet on / off) stops playAction.
	if [look, pet_id] != _shown_look:
		_shown_look = [look, pet_id]
		_play_list.clear()
		avatar.wear(look)
		avatar.show_action(avatar.stand_action, true)
	var data: PetData = Assets.pet(pet_id) if pet_id != 0 else null
	var pet: SpriteAnimationPlayer = preview.get_node(^"View/Pet")
	pet.animation = data.animations.get(&"stand0") if data != null else null
	var pet_tag: NameTag = preview.get_node(^"View/PetTag")
	pet_tag.lines = [[data.pet_name, NameTag.CHARACTER_NAME_STYLE]] if data != null else []
	_wanted_pet_id = pet_id
	var pet_on: TextureButton = preview.get_node(^"button_petOn")
	var pet_off: TextureButton = preview.get_node(^"button_petOff")
	pet_on.visible = has_pet and not pet_hidden
	pet_off.visible = not pet_on.visible
	pet_off.disabled = not has_pet
	# A picked pet greets (the following one once the field runs).
	var static_pet: bool = _walker == null and Assets.cash_shop_preview_map() == null
	if _pet_greeting and pet_id != 0 and static_pet:
		_pet_greeting = false
		_say(
			pet,
			PET_HELLO,
			PET_BALLOON_STYLE,
			(-(pet.get_current_frame().origin.y + PET_BALLOON_GAP)
				if pet.get_current_frame() != null
				else -40),
		)
	pet.visible = static_pet
	(preview.get_node(^"View/PetTag") as CanvasItem).visible = static_pet
	_show_background(preview)
	_show_zoom(preview)


## The tried ring's style takes precedence over the worn style, independently for labels and balloons.
func _preview_ring_style(key: String, worn_style: int) -> int:
	var style: int = 0 if bare else worn_style
	for entry: Dictionary in tried:
		var item_id: int = int(entry["item_id"])
		if EquipSlots.get_slot(item_id) != EquipSlots.RING:
			continue
		var item: ItemData = Assets.item(item_id)
		if item != null and item.info.has(key):
			style = int(item.info[key])
	return style


## A ring with exactly one of the two styles can be tried alongside a ring of the other kind.
static func _ring_style_key(item_id: int) -> String:
	if EquipSlots.get_slot(item_id) != EquipSlots.RING:
		return ""
	var item: ItemData = Assets.item(item_id)
	if item == null or item.info.has("nameTag") == item.info.has("chatBalloon"):
		return ""
	return "nameTag" if item.info.has("nameTag") else "chatBalloon"


static func _rings_can_coexist(first_id: int, second_id: int) -> bool:
	var first: String = _ring_style_key(first_id)
	var second: String = _ring_style_key(second_id)
	return not first.is_empty() and not second.is_empty() and first != second


## The preview's look: yours (or only the body, hair and face after takeoff) with the tried items on.
func get_preview_look() -> Array:
	var look: Array = (get_look.call() as Array).duplicate(true)
	if bare:
		look = look.filter(
			func(entry: Array) -> bool:
				return EquipSlots.get_slot(int(entry[1])) == 0,
		)
	for entry: Dictionary in tried:
		var item_id: int = int(entry["item_id"])
		if EquipSlots.get_slot(item_id) == 0:
			continue
		var category: String = EquipSlots.get_category(item_id)
		var cleared: Array[String] = [category]
		if category == OVERALL_CATEGORY:
			cleared.append_array([TOP_CATEGORY, BOTTOM_CATEGORY])
		elif category == TOP_CATEGORY or category == BOTTOM_CATEGORY:
			cleared.append(OVERALL_CATEGORY)
		elif category == WEAPON_CATEGORY and EquipSlots.is_two_handed(item_id):
			cleared.append(SHIELD_CATEGORY)
		elif category == SHIELD_CATEGORY:
			look = look.filter(
				func(worn: Array) -> bool:
					return not (worn[0] == WEAPON_CATEGORY and EquipSlots.is_two_handed(int(worn[1]))),
			)
		# A cash weapon goes over the worn weapon and only replaces another cash weapon ([CashWeaponSkin]).
		var skin: bool = CashWeaponSkin.is_skin(item_id)
		look = look.filter(
			func(worn: Array) -> bool:
				return (
					not str(worn[0]) in cleared
					or (skin and not CashWeaponSkin.is_skin(int(worn[1])))
					or _rings_can_coexist(item_id, int(worn[1]))
				),
		)
		look.append([category, item_id])
	for category: Variant in tried_styles:
		look = look.filter(
			func(worn: Array) -> bool:
				return str(worn[0]) != str(category),
		)
		look.append([str(category), int(tried_styles[category])])
	return look


## Tries item [param item_id] (commodity [param sn], 0 for an owned item) on, or takes it off when it's on: a
## package tries each of its items; a pet replaces the shown pet; a wrong gender is refused (SP 6005).
## Crate rewards are preview-only: they change the look without entering the purchase row.
func try_on(item_id: int, sn: int, preview_only: bool = false) -> void:
	if item_id == 0:
		return
	if not preview_only and catalog != null and catalog.is_package(item_id):
		for package_sn: Variant in catalog.packages.get(item_id, []):
			var commodity: Dictionary = catalog.commodities.get(int(package_sn), { })
			_try_one(int(commodity.get("ItemId", 0)), int(package_sn))
	else:
		_try_one(item_id, sn, preview_only)
	_show_preview()
	_show_try_row()


func _try_one(item_id: int, sn: int, preview_only: bool = false) -> void:
	for index: int in tried.size():
		if int(tried[index]["item_id"]) == item_id:
			tried.remove_at(index)
			if preview_pet == item_id:
				preview_pet = -1
			return
	var stats: CharacterStats = get_stats.call()
	if EquipSlots.get_slot(item_id) != 0 and stats != null and not stats.fits_gender(item_id):
		var hud: Hud = _find_hud()
		if hud != null:
			hud.chat_log.add_line(WRONG_GENDER, ChatType.SYSTEM)
		return
	if Pets.is_pet(item_id):
		tried = tried.filter(
			func(entry: Dictionary) -> bool:
				return not Pets.is_pet(int(entry["item_id"])),
		)
		preview_pet = item_id
		_pet_greeting = true
	elif EquipSlots.get_slot(item_id) == 0:
		return
	else:
		# The same body part's earlier try goes, and what it can't be worn with.
		var clashes: Array[String] = _get_clashes(item_id)
		tried = tried.filter(
			func(entry: Dictionary) -> bool:
				var other: int = int(entry["item_id"])
				if _rings_can_coexist(item_id, other):
					return true
				return not (
					EquipSlots.get_category(other) in clashes
					or (
						EquipSlots.get_category(other) == WEAPON_CATEGORY
						and WEAPON_CATEGORY + "2" in clashes and EquipSlots.is_two_handed(other)
					)
				),
		)
	var record: Dictionary = { "item_id": item_id, "sn": 0 if preview_only else sn }
	if preview_only:
		record["preview_only"] = true
	tried.append(record)
	if not preview_only:
		@warning_ignore("integer_division")
		try_page = maxi((_try_row_entries().size() - 1) / TRY_PER_PAGE, 0)


## The body parts [param item_id] replaces: its own, an overall's top and bottom (and theirs the overall), a
## two-handed weapon's shield; a shield's two-handed weapon ("Weapon2").
func _get_clashes(item_id: int) -> Array[String]:
	var category: String = EquipSlots.get_category(item_id)
	var clashes: Array[String] = [category]
	if category == OVERALL_CATEGORY:
		clashes.append_array([TOP_CATEGORY, BOTTOM_CATEGORY])
	elif category == TOP_CATEGORY or category == BOTTOM_CATEGORY:
		clashes.append(OVERALL_CATEGORY)
	elif category == WEAPON_CATEGORY and EquipSlots.is_two_handed(item_id):
		clashes.append(SHIELD_CATEGORY)
	elif category == SHIELD_CATEGORY:
		clashes.append(WEAPON_CATEGORY + "2")
	return clashes


## Tried items shown in the row, excluding crate rewards (owned items remain visible).
func _try_row_entries() -> Array[Dictionary]:
	return tried.filter(
		func(entry: Dictionary) -> bool:
			return not bool(entry.get("preview_only", false)),
	)


## The try-on row's icons (6 a page) and its prev / next.
func _show_try_row() -> void:
	var preview: Control = get_node_or_null(^"preview")
	if preview == null:
		return
	var entries: Array[Dictionary] = _try_row_entries()
	@warning_ignore("integer_division")
	var pages: int = maxi((entries.size() + TRY_PER_PAGE - 1) / TRY_PER_PAGE, 1)
	try_page = clampi(try_page, 0, pages - 1)
	for index: int in TRY_PER_PAGE:
		var slot: ItemSlot = preview.get_node("TryRow/Slot%d" % index)
		var at: int = try_page * TRY_PER_PAGE + index
		slot.item_id = int(entries[at]["item_id"]) if at < entries.size() else 0
		slot.show_count = false
	(preview.get_node(^"button_prev") as TextureButton).disabled = try_page == 0
	(preview.get_node(^"button_next") as TextureButton).disabled = try_page >= pages - 1
	(preview.get_node(^"button_buyall") as TextureButton).disabled = not entries.any(
		func(entry: Dictionary) -> bool:
			return int(entry["sn"]) != 0,
	)


func _connect_preview() -> void:
	var preview: Control = get_node(^"preview")
	# The avatar is the built scene's own node, so its frames are listened for here rather than where it is made.
	var avatar: Avatar = preview.get_node_or_null(^"View/Avatar") as Avatar
	if avatar != null:
		avatar.once_frame_reached.connect(_on_swing_frame.bind(avatar))
	var row: Control = preview.get_node(^"TryRow")
	row.gui_input.connect(
		func(event: InputEvent) -> void:
			var click := event as InputEventMouseButton
			if click == null or not click.pressed or not click.double_click or click.button_index != MOUSE_BUTTON_LEFT:
				return
			if click.position.x < 0.0 or click.position.x >= TRY_STEP * TRY_PER_PAGE:
				return
			var index: int = try_page * TRY_PER_PAGE + int(click.position.x / TRY_STEP)
			var entries: Array[Dictionary] = _try_row_entries()
			if index >= 0 and index < entries.size():
				var removed: Dictionary = entries[index]
				tried.erase(removed)
				if preview_pet == int(removed["item_id"]):
					preview_pet = -1
				_show_preview()
				_show_try_row(),
	)
	var buttons: Dictionary[String, Callable] = {
		"button_default": func() -> void:
			tried.clear()
			tried_styles.clear()
			bare = false
			preview_pet = -1,
		"button_takeoff": func() -> void:
			tried.clear()
			tried_styles.clear()
			bare = true
			preview_pet = 0,
		"button_prev": func() -> void:
			try_page -= 1,
		"button_next": func() -> void:
			try_page += 1,
		"button_buyall": _buy_tried,
		"button_petOn": func() -> void:
			pet_hidden = true,
		"button_petOff": func() -> void:
			pet_hidden = false,
		"button_preview_back": func() -> void:
			preview.set_meta(&"picking", not bool(preview.get_meta(&"picking", false))),
		"button_zoom": func() -> void:
			zoomed = not zoomed,
		"button_zoomIn": func() -> void:
			zoomed = true,
		"button_zoomOut": func() -> void:
			zoomed = false,
		"button_chat": _send_chat,
		"button_playAction": _start_playing,
		"button_stopAction": func() -> void:
			_play_list.clear(),
	}
	for index: int in BACKGROUNDS:
		buttons["button_preview_back%d" % index] = func() -> void:
			background = index
			preview.set_meta(&"picking", false)
	var box: LineEdit = preview.get_node(^"ChatInput")
	TextFilter.guard(box)
	box.text_submitted.connect(
		func(_line: String) -> void:
			_send_chat(),
	)
	var tip := TextToolTip.new()
	tip.name = "PlayTip"
	preview.add_child(tip)
	var play: TextureButton = preview.get_node(^"button_playAction")
	play.mouse_entered.connect(
		func() -> void:
			tip.show_text(PLAY_TIP, play.get_global_mouse_position()),
	)
	play.mouse_exited.connect(
		func() -> void:
			tip.visible = false,
	)
	for button_name: String in buttons:
		var button: TextureButton = preview.get_node(button_name)
		button.pressed.connect(
			func() -> void:
				buttons[button_name].call()
				_show_preview()
				_show_try_row(),
		)


## A balloon over [param speaker] in the preview's view, [param style], [param height] above it, for 5 s.
func _say(speaker: Node2D, text: String, style: String, height: float) -> void:
	if not Assets.has_chat_balloon(style) or text.is_empty():
		return
	var old: Variant = speaker.get_meta(&"balloon") if speaker.has_meta(&"balloon") else null
	if is_instance_valid(old) and old is Node:
		(old as Node).queue_free()
	var balloon: ChatBalloon = ChatBalloon.show_over(
		get_node(^"preview/View"),
		Assets.chat_balloon(style),
		text,
		speaker,
		Vector2i(0, int(height)),
		BALLOON_MS,
	)
	speaker.set_meta(&"balloon", balloon)


## playAction: the worn weapon's actions in order, skipping the moving / resting ones, looped. Only standing on the
## floor with no action playing; otherwise it just stops.
func _start_playing() -> void:
	var avatar: Avatar = get_node(^"preview/View/Avatar")
	_play_list.clear()
	_play_index = 0
	var weapon: AvatarPartData = _get_weapon(avatar)
	if weapon == null or avatar.is_playing_once():
		return
	if _walker != null:
		var still: bool = MoveAction.get_action(_walker.move_action) in [MoveAction.STAND, MoveAction.ALERT]
		if _walker.foothold == null or _walker.input_x != 0 or not still:
			return
	for action_name: Variant in weapon.actions:
		if str(action_name) not in SKIPPED_ACTIONS:
			_play_list.append(StringName(action_name))


static func _get_weapon(avatar: Avatar) -> AvatarPartData:
	var weapon: AvatarPartData = null
	for part: AvatarPartData in avatar.parts:
		if EquipSlots.is_weapon(part.id) and not CashWeaponSkin.is_skin(part.id):
			weapon = part
	return weapon


## The preview field (its footholds and ladder) with the character at its "sp" portal.
func _start_walker() -> void:
	var data: MapData = Assets.cash_shop_preview_map()
	if data == null:
		return
	var space := PhysicalSpace.new(data, Assets.physics_constants())
	_walker = PlayerMovementController.new(space)
	var spawn := Vector2i(SPAWN_FALLBACK)
	var portal: PortalData = data.find_portal("sp")
	if portal != null:
		spawn = Vector2i(portal.x, portal.y)
	# The portal sits 12 px under the foothold: the floor is looked for from above it (M).
	var below: Array = space.find_foothold_below(spawn.x, spawn.y - SPAWN_SEARCH_RISE)
	_walker.place(spawn.x, below[1] if below[0] != null else spawn.y, 0.0, 0.0, 0, below[0])


## One frame of the preview's character: its input (none while typing or acting), physics, action and place.
func _walk(avatar: Avatar, elapsed_ms: int) -> void:
	var typing: bool = (get_node(^"preview/ChatInput") as LineEdit).has_focus()
	if typing or avatar.is_playing_once() or not _play_list.is_empty():
		_walker.set_input(0, 0)
	else:
		_walker.set_input(
			int(Input.is_action_pressed(&"move_right")) - int(Input.is_action_pressed(&"move_left")),
			int(Input.is_action_pressed(&"move_down")) - int(Input.is_action_pressed(&"move_up")),
		)
		if Input.is_action_just_pressed(&"jump"):
			_walker.press_jump(false)
		elif Input.is_action_pressed(&"attack") and _walker.foothold != null:
			_swing(avatar)
	_walker.work(elapsed_ms)
	if not avatar.is_playing_once() and _play_list.is_empty():
		avatar.show_move_action(_walker.move_action)
	var view: Control = get_node(^"preview/View")
	var at := Vector2(roundf(_walker.x), roundf(_walker.y)) - view.position
	avatar.position = at
	(view.get_node(^"NameTag") as Node2D).position = at


## The following pet: made again when the shown pet changes (its "Hello!"), then moved and played each frame.
func _walk_pet(elapsed_ms: int) -> void:
	var current: int = _pet_view.pet_id if is_instance_valid(_pet_view) else 0
	if current != _wanted_pet_id:
		if is_instance_valid(_pet_view):
			_pet_view.queue_free()
		_pet_view = null
		var view: Control = get_node(^"preview/View")
		(view.get_node(^"Pet") as CanvasItem).visible = false
		(view.get_node(^"PetTag") as CanvasItem).visible = false
		if _wanted_pet_id != 0:
			var world: Node2D = view.get_node_or_null(^"PetWorld")
			if world == null:
				world = Node2D.new()
				world.name = "PetWorld"
				world.position = -view.position
				view.add_child(world)
				view.move_child(world, view.get_node(^"Avatar").get_index())
			_pet_controller = PetMovementController.new(_walker.space, _walker)
			_pet_controller.place_by_owner()
			var data: PetData = Assets.pet(_wanted_pet_id)
			_pet_view = PetView.create(_wanted_pet_id, data.pet_name if data != null else "", 0, _pet_controller)
			world.add_child(_pet_view)
	if is_instance_valid(_pet_view):
		if _pet_greeting:
			_pet_greeting = false
			_say(_pet_view, PET_HELLO, PET_BALLOON_STYLE, -_pet_view.get_balloon_height())
		_pet_controller.work(elapsed_ms)
		_pet_view.tick(elapsed_ms)


## The attack key: a swing of the weapon (no targets in the preview): a bow or crossbow shoots (no arrow), any
## other weapon (a claw too) swings a random melee action, proneStab when prone, with the weapon's sound.
func _swing(avatar: Avatar) -> void:
	var weapon: AvatarPartData = _get_weapon(avatar)
	if weapon == null:
		return
	var type: WeaponAttack.WeaponType = WeaponAttack.get_weapon_type(weapon.id)
	var prone: bool = MoveAction.get_action(_walker.move_action) == MoveAction.PRONE
	var action: int = (
		WeaponAttack.choose_shoot_action(weapon, randi())
		if type in [WeaponAttack.WeaponType.BOW, WeaponAttack.WeaponType.CROSSBOW]
		else WeaponAttack.choose_action(weapon, prone, randi())
	)
	if action < 0:
		return
	# The weapon's trail and its sound follow the field's rule (animation-and-effects.md 9, audio.md 12): the
	# sound waits for the trail that carries it, and only a weapon without one is heard the moment it swings.
	_swing_afterimage = Assets.afterimage(str(weapon.info.get("afterImage", "")))
	var sfx: String = str(weapon.info.get("sfx", ""))
	_swing_sfx = "Weapon/%s/Attack" % sfx if not sfx.is_empty() else ""
	avatar.play_once(WeaponAttack.get_action_name(action), MoveAction.is_facing_left(_walker.move_action))
	if _swing_afterimage == null and not _swing_sfx.is_empty():
		Sfx.play(self, _swing_sfx)
		_swing_sfx = ""


## A frame of the swing: the weapon's trail for it, drawn on the preview's character and mirrored with it, with
## the sound that was waiting on it. playAction draws no trail and makes no sound, so it is passed over.
func _on_swing_frame(once_action: StringName, index: int, avatar: Avatar) -> void:
	if _swing_afterimage == null or not _play_list.is_empty():
		return
	var trail: SpriteAnimationData = _swing_afterimage.get_trail(0, once_action, index)
	if trail == null:
		return
	# Beside the avatar rather than under it: the mirror a character is drawn with lives in the avatar's own
	# scale, and a trail parented to it would be turned twice. It stands still while a swing plays, so the
	# place it is put at is the place it belongs for as long as it lasts.
	OneShotEffect.play(avatar.get_parent(), trail, avatar.position, avatar.scale.x < 0.0)
	if not _swing_sfx.is_empty():
		Sfx.play(self, _swing_sfx)
		_swing_sfx = ""


func _process(delta: float) -> void:
	var avatar: Avatar = get_node_or_null(^"preview/View/Avatar")
	if avatar == null:
		return
	if _walker == null:
		_start_walker()
	var playing: bool = not _play_list.is_empty()
	if playing and not avatar.is_playing_once():
		# The character's own facing, never turned.
		var facing_left: bool = MoveAction.is_facing_left(_walker.move_action) if _walker != null else true
		avatar.play_once(_play_list[_play_index % _play_list.size()], facing_left)
		_play_index += 1
	_walk_ms += delta * 1000.0
	var elapsed: int = int(_walk_ms)
	_walk_ms -= elapsed
	if _walker != null:
		_walk(avatar, elapsed)
		_walk_pet(elapsed)
	elif not playing and not avatar.is_playing_once() and avatar.action != avatar.stand_action:
		avatar.show_action(avatar.stand_action, true)
	avatar.advance(elapsed, _walker != null and _walker.input_y != 0)
	var preview: Control = get_node(^"preview")
	(preview.get_node(^"button_playAction") as CanvasItem).visible = _play_list.is_empty()
	(preview.get_node(^"button_stopAction") as CanvasItem).visible = not (
		preview.get_node(^"button_playAction") as CanvasItem
	).visible


## The chat box's line: a balloon over the character (local only).
func _send_chat() -> void:
	var box: LineEdit = get_node(^"preview/ChatInput")
	var line: String = box.text.strip_edges()
	box.text = ""
	if line.is_empty():
		return
	var avatar: Avatar = get_node(^"preview/View/Avatar")
	var style: int = _preview_ring_style("chatBalloon", int(get_balloon_style.call()))
	_say(avatar, line, str(style), -avatar.get_height())


## The picked background (layer:preview_backN) and the picker (layer:preview_back with its buttons).
func _show_background(preview: Control) -> void:
	for index: int in BACKGROUNDS:
		(preview.get_node("layer_preview_back%d" % index) as CanvasItem).visible = index == background
	var picking: bool = bool(preview.get_meta(&"picking", false))
	(preview.get_node(^"layer_preview_back") as CanvasItem).visible = picking
	for index: int in BACKGROUNDS:
		(preview.get_node("button_preview_back%d" % index) as CanvasItem).visible = picking
	(preview.get_node(^"button_zoom") as TextureButton).disabled = picking


## The zoom frame with its buttons and the 2× head.
func _show_zoom(preview: Control) -> void:
	for piece: String in ["layer_zoom_frame", "button_zoomIn", "button_zoomOut", "Magnify"]:
		(preview.get_node(piece) as CanvasItem).visible = zoomed
	if not zoomed:
		return
	var magnify: Control = preview.get_node(^"Magnify")
	var copy: Avatar = magnify.get_node(^"Zoom/Avatar")
	copy.wear(get_preview_look())
	copy.show_action(copy.stand_action, true)
	var layout: UiLayoutData = Assets.ui_layout(UI_NAME)
	# The point centered: the brow anchor + magOffset (0, 26) (the spec's "head point − magOffset" read so the
	# head and body fill the view; M).
	var head: Vector2 = Vector2(copy.get_anchor("brow")) + Vector2(
		layout.get_vector("preview/sprite:magnify/magOffset")
	)
	# In the zoom's own space, so the head lands in the middle of the view once the parent has doubled it.
	copy.position = (magnify.size / 2.0 / MAGNIFY_SCALE - head).floor()


## buyall: the tried commodities; more than 5 → SP 6007 and the first 5; one → its Buy, more → the check-out.
func _buy_tried() -> void:
	var sns: Array[int] = []
	for entry: Dictionary in _try_row_entries():
		if int(entry["sn"]) != 0 and not sns.has(int(entry["sn"])):
			sns.append(int(entry["sn"]))
	if sns.is_empty():
		return
	if sns.size() > CHECK_MAX:
		var hud: Hud = _find_hud()
		if hud != null:
			hud.show_notice(CART_TOO_MANY % CHECK_MAX)
		sns = sns.slice(0, CHECK_MAX)
	if sns.size() == 1:
		buy_requested.emit(sns[0])
	else:
		cart_buy_requested.emit(sns)


static func _item_name(item_id: int) -> String:
	var item: ItemData = Assets.item(item_id)
	return item.item_name if item != null else ""


## The stage's crate lists ([method ServerCashShop.get_crate_lists]), kept for the viewer's gender.
func set_crates(lists: Dictionary) -> void:
	crates.clear()
	var stats: CharacterStats = get_stats.call()
	var key: String = "female" if stats != null and stats.gender == 1 else "male"
	for crate_id: Variant in lists:
		var items: Array[int] = []
		items.assign((lists[crate_id] as Dictionary).get(key, []))
		crates[int(crate_id)] = items
	refresh()


## The grid's rows: 1 on the crate sub-tab, 2 on the Beauty Hairstyles / Faces ones (the beauty preview under them),
## else 5.
func get_rows() -> int:
	if tab == CART_TAB:
		return ROWS
	if Vector2i(tab, sub) == CRATE_SUB:
		return CRATE_ROWS
	return BEAUTY_ROWS if Vector2i(tab, sub) in BEAUTY_SUBS else ROWS


## Shows the balance.
func set_points(new_points: int) -> void:
	points = new_points
	if has_node(CONTEXT):
		(get_node(CONTEXT).get_node(^"Points") as UiText).text = TextFormat.group_digits(points)


## Shows the character's mesos in the context bar's "Mesos" box.
func set_mesos(mesos: int) -> void:
	var shown := get_node_or_null(^"context/Mesos") as UiText
	if shown != null:
		shown.text = TextFormat.group_digits(mesos)


## Opens tab [param new_tab] (sub-tab 0, page 0).
func select_tab(new_tab: int, new_sub: int = 0) -> void:
	tab = clampi(new_tab, 0, CART_TAB)
	sub = new_sub
	page = 0
	selected_sn = 0
	refresh()


## The commodities the current tab / sub-tab shows, filtered by the search (the item name containing it, any case).
func get_entries() -> Array[int]:
	var listed: Array[int] = []
	if catalog == null:
		return listed
	if tab == CART_TAB:
		listed = cart.duplicate()
	elif tab < catalog.categories.size():
		var subs: Array = catalog.categories[tab]["subs"]
		if sub < subs.size():
			listed = catalog.get_sub_entries(subs[sub])
	if search.is_empty() or tab == CART_TAB:
		return listed
	return listed.filter(
		func(sn: int) -> bool:
			var item: ItemData = Assets.item(int((catalog.commodities[sn] as Dictionary).get("ItemId", 0)))
			return item != null and item.item_name.to_lower().contains(search.to_lower()),
	)


func get_page_count() -> int:
	var per_page: int = COLUMNS * get_rows()
	@warning_ignore("integer_division")
	return maxi((get_entries().size() + per_page - 1) / per_page, 1)


func refresh() -> void:
	if not has_node(CONTEXT) or catalog == null:
		return
	var layout: UiLayoutData = Assets.ui_layout(UI_NAME)
	var context: Control = get_node(CONTEXT)
	_show_tabs(layout, context)
	_show_subs(layout, context)
	var entries: Array[int] = get_entries()
	page = clampi(page, 0, get_page_count() - 1)
	var per_page: int = COLUMNS * get_rows()
	var on_page: Array[int] = entries.slice(page * per_page, (page + 1) * per_page)
	# The selecting sub-tabs are a radio: the page's first entry until another is chosen.
	if Vector2i(tab, sub) in SELECTING_SUBS and tab != CART_TAB and not on_page.has(selected_sn):
		selected_sn = on_page[0] if not on_page.is_empty() else 0
	var grid: Control = context.get_node(^"Grid")
	# An empty list (the cart, a search) shows only the "No results found." cover, no cells (live 2026-10-29).
	var empty: bool = entries.is_empty()
	for index: int in PER_PAGE:
		var cell: CashShopEntry = grid.get_child(index)
		cell.visible = index < per_page and not empty
		var sn: int = on_page[index] if index < on_page.size() else 0
		cell.in_cart = cart.has(sn)
		var commodity: Dictionary = catalog.commodities.get(sn, { })
		var item_id: int = int(commodity.get("ItemId", 0))
		cell.is_selected = sn != 0 and (cart_checked.has(sn) if tab == CART_TAB else sn == selected_sn)
		cell.buy_left = get_buy_left.call(sn) if sn != 0 else -1
		cell.show_commodity(sn, commodity, catalog.is_package(item_id) or _is_coupon(item_id), tab == CART_TAB)
	(context.get_node(^"layer_noResultsFound") as CanvasItem).visible = empty
	var no_result: UiText = context.get_node(^"NoResultText")
	no_result.visible = empty
	var center := Vector2(layout.get_vector("context/vector:noResultText"))
	no_result.position = Vector2(floorf(center.x - _width(no_result.font, NO_RESULTS) / 2.0), center.y)
	(context.get_node(^"Search") as CanvasItem).visible = tab != CART_TAB
	(context.get_node(^"layer_searchBackgrnd") as CanvasItem).visible = tab != CART_TAB
	for piece: String in ["canvas_cartCheckOut", "button_cartDelete", "button_cartBuy", "CartCount", "CartSum"]:
		(context.get_node(piece) as CanvasItem).visible = tab == CART_TAB
	var sum: int = 0
	for sn: int in cart_checked:
		sum += int((catalog.commodities.get(sn, { }) as Dictionary).get("Price", 0))
	(context.get_node(^"CartCount") as UiText).text = TOTAL_FORMAT % cart_checked.size()
	(context.get_node(^"CartSum") as UiText).text = CashShopEntry.PRICE_FORMAT % TextFormat.group_digits(sum)
	_show_pager(layout, context)
	_show_crate_list()
	_show_beauty_preview()


## The Beauty Hairstyles / Faces panel with the selected coupon's styles.
func _show_beauty_preview() -> void:
	var panel: CashShopBeautyPreview = get_node_or_null(^"BeautyPreview") as CashShopBeautyPreview
	if panel == null:
		return
	var shown: bool = tab != CART_TAB and Vector2i(tab, sub) in BEAUTY_SUBS and selected_sn != 0
	panel.visible = shown
	if not shown:
		_beauty_coupon = 0
		return
	var coupon_id: int = int((catalog.commodities.get(selected_sn, { }) as Dictionary).get("ItemId", 0))
	if coupon_id == _beauty_coupon:
		return
	_beauty_coupon = coupon_id
	var kind: String = Beauty.get_kind(coupon_id)
	var category: String = CashShopBeautyPreview.HAIR if kind == Beauty.HAIR else CashShopBeautyPreview.FACE
	var stats: CharacterStats = get_stats.call()
	var gender: int = stats.gender if stats != null else 0
	var pools: Dictionary = style_pools.get(coupon_id, style_pools.get(str(coupon_id), { }))
	var pool: Array[int] = []
	pool.assign(pools.get("female" if gender == 1 else "male", []))
	panel.show_coupon(coupon_id, category, pool, get_preview_look(), gender)


## A style double-clicked in the beauty preview: on the preview character (again: back to yours).
func _try_style(category: String, style_id: int) -> void:
	if int(tried_styles.get(category, 0)) == style_id:
		tried_styles.erase(category)
	else:
		tried_styles[category] = style_id
	_show_preview()


## The crate sub-tab's panel with the selected crate's contents.
func _show_crate_list() -> void:
	var panel: Control = get_node_or_null(^"SpecialPreview")
	if panel == null:
		return
	var shown: bool = tab != CART_TAB and Vector2i(tab, sub) == CRATE_SUB
	panel.visible = shown
	var list: CashShopCrateList = panel.get_node_or_null(^"CrateList")
	if list == null or not shown:
		return
	var crate_id: int = int((catalog.commodities.get(selected_sn, { }) as Dictionary).get("ItemId", 0))
	var items: Array[int] = []
	items.assign(crates.get(crate_id, []))
	list.stats = get_stats.call()
	if items != list.items:
		list.set_items(items)


func _show_tabs(layout: UiLayoutData, context: Control) -> void:
	var tabs: Control = context.get_node(^"Tabs")
	for index: int in CART_TAB + 1:
		var art: TextureRect = tabs.get_node("Tab%d" % index)
		var chosen: bool = index == tab
		var sprite: SpriteData = layout.get_canvas(
			"context/tab:category/%s/%d" % ["selected" if chosen else "normal", index]
		)
		art.texture = sprite.texture if sprite != null else null
		if sprite == null:
			continue
		art.size = sprite.texture.get_size()
		var lt := Vector2(layout.get_vector("context/tab:category/lt"))
		var rb := Vector2(layout.get_vector("context/tab:category/rb"))
		var left: float = rb.x - art.size.x if index == CART_TAB else lt.x + TAB_STEP * index
		art.position = Vector2(left, rb.y - art.size.y)
	# The selected tab draws over its neighbors.
	tabs.move_child(tabs.get_node("Tab%d" % tab), -1)
	var bar: TextureRect = context.get_node(^"Bar")
	var bar_art: SpriteData = layout.get_canvas("context/categoryBar/%d" % tab)
	bar.texture = bar_art.texture if bar_art != null else null
	if bar_art != null:
		bar.position = -Vector2(bar_art.origin)
		bar.size = bar_art.texture.get_size()


## The sub-tab names "A | B | C" (the current one bold); none on the Cart.
func _show_subs(_layout: UiLayoutData, context: Control) -> void:
	var holder: Control = context.get_node(^"Subs")
	for child: Node in holder.get_children():
		child.queue_free()
	if tab >= catalog.categories.size():
		return
	var x: float = 0.0
	var subs: Array = catalog.categories[tab]["subs"]
	for index: int in subs.size():
		if index > 0:
			x += _add_text(holder, SUB_SEPARATOR, x, false)
		x += _add_text(holder, str(subs[index]["name"]), x, index == sub)


## The bounded pager, with first/previous/next/last controls and the current page bold.
func _show_pager(layout: UiLayoutData, context: Control) -> void:
	var holder: Control = context.get_node(^"Pager")
	for child: Node in holder.get_children():
		holder.remove_child(child)
		child.queue_free()
	# No results: no page number at all (live 18-56-11; audit CASH-11).
	if get_entries().is_empty():
		return
	var pages: int = get_page_count()
	var x: float = 0.0
	var parts: Array[UiText] = []
	# Keep the pager bounded even for a large local catalog.
	var first: int = clampi(page - 3, 0, maxi(pages - 7, 0))
	var last: int = mini(first + 6, pages - 1)
	var labels: Array[String] = []
	if pages > 1:
		labels.append("<<")
		labels.append("<")
	if first > 0:
		labels.append("1")
		if first > 1:
			labels.append("...")
	for index: int in range(first, last + 1):
		labels.append(str(index + 1))
	if last < pages - 1:
		if last < pages - 2:
			labels.append("...")
		labels.append(str(pages))
	if pages > 1:
		labels.append(">")
		labels.append(">>")
	for index: int in labels.size():
		if index > 0:
			parts.append(_make_line(PAGE_SEPARATOR, false, Color.WHITE, PAGER_SIZE))
		var label: String = labels[index]
		var disabled: bool = (
			(page == 0 and label in ["<<", "<"])
			or (page == pages - 1 and label in [">", ">>"])
		)
		var color: Color = Color(1.0, 1.0, 1.0, 0.4) if disabled else Color.WHITE
		parts.append(_make_line(label, label == str(page + 1), color, PAGER_SIZE))
	var total: float = 0.0
	for part: UiText in parts:
		total += _width(part.font, part.text, PAGER_SIZE)
	var center: float = (
		(layout.get_vector("context/vector:page_lt").x + layout.get_vector("context/vector:page_rb").x) / 2.0
	)
	var top: float = float(layout.get_vector("context/vector:entry_lt").y) + GRID_STEP.y * get_rows() - 3.0
	x = floorf(center - total / 2.0)
	for part: UiText in parts:
		part.position = Vector2(x - holder.position.x, top)
		holder.add_child(part)
		x += _width(part.font, part.text, PAGER_SIZE)


func _add_text(holder: Control, text: String, x: float, bold: bool) -> float:
	var line: UiText = _make_line(text, bold, Color.BLACK)
	line.position = Vector2(x, 0)
	holder.add_child(line)
	return _width(line.font, text)


func _make_line(text: String, bold: bool, color: Color, font_size: int = FONT_SIZE) -> UiText:
	var line := UiText.new()
	line.font = Assets.ui_font(font_size, bold, "arial", bold and font_size == FONT_SIZE)
	line.font_size = font_size
	line.color = color
	line.text = text
	line.size = Vector2(_width(line.font, text, font_size) + 2, font_size + 4)
	return line


func _toggle_cart(sn: int) -> void:
	if cart.has(sn):
		cart.erase(sn)
		cart_checked.erase(sn)
	elif cart.size() >= CART_MAX:
		var hud: Hud = _find_hud()
		if hud != null:
			hud.show_notice(CART_FULL % CART_MAX)
		return
	else:
		cart.append(sn)
	refresh()


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		# The wheel flips the catalog's pages, without a sound (live); the locker and inventory
		# lists take their own wheel first.
		var step: int = 1 if click.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
		var flipped: int = clampi(page + step, 0, get_page_count() - 1)
		if flipped != page:
			page = flipped
			refresh()
		accept_event()
		return
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var at: Vector2 = click.position
	var layout: UiLayoutData = Assets.ui_layout(UI_NAME)
	var tab_lt := Vector2(layout.get_vector("context/tab:category/lt"))
	var tab_rb := Vector2(layout.get_vector("context/tab:category/rb"))
	# A tab: its column, or the Cart. Switching to another one plays the tab sound (audio.md 11).
	if at.y >= tab_lt.y and at.y < tab_rb.y:
		var clicked: int = -1
		if at.x >= tab_rb.x - TAB_STEP and at.x < tab_rb.x:
			clicked = CART_TAB
		elif at.x >= tab_lt.x and at.x < tab_lt.x + TAB_STEP * CART_TAB:
			clicked = int((at.x - tab_lt.x) / TAB_STEP)
		if clicked >= 0:
			if clicked != tab:
				Sfx.play(self, UiTab.SOUND)
			select_tab(clicked)
		return
	# The Item Inventory's own Cash / Deco tabs, which sit on a group with no size to take a click of its own.
	if _click_inventory_tab(at):
		return
	var context: Control = get_node(CONTEXT)
	# A sub-tab name.
	var holder: Control = context.get_node(^"Subs")
	var index: int = 0
	for child: Node in holder.get_children():
		var line: UiText = child
		if line.text == SUB_SEPARATOR:
			continue
		if Rect2(holder.position + line.position, line.size).has_point(at):
			select_tab(tab, index)
			return
		index += 1
	# A page number or navigation control.
	var pager: Control = context.get_node(^"Pager")
	for child: Node in pager.get_children():
		var part: UiText = child
		var arrow: bool = part.text in ["<<", "<", ">", ">>"]
		if not arrow and not part.text.is_valid_int():
			continue
		var hit := Rect2(pager.position + part.position, part.size)
		if arrow:
			# Borrow a little of the adjacent separator space for touch/trackpad clicks.
			hit = hit.grow_individual(3.0, 0.0, 3.0, 0.0)
		if not hit.has_point(at):
			continue
		var final_page: int = get_page_count() - 1
		var target: int = page
		match part.text:
			"<<":
				target = 0
			"<":
				target = page - 1
			">":
				target = page + 1
			">>":
				target = final_page
			_:
				target = int(part.text) - 1
		target = clampi(target, 0, final_page)
		if target != page:
			page = target
			refresh()
		accept_event()
		return


## A click at [param at] on the Item Inventory's Cash / Deco tabs: it opens that tab, with the tab sound for a
## move. True when a tab took the click, so nothing below it reads the same one.
func _click_inventory_tab(at: Vector2) -> bool:
	var group: Control = get_node(^"itemInven")
	if not group.visible:
		return false
	for index: int in INVENTORY_TABS.size():
		var art: TextureRect = group.get_node("Tabs/Tab%d" % index)
		if not art.visible or not Rect2(group.position + art.position, art.size).has_point(at):
			continue
		if index != inventory_tab:
			Sfx.play(self, UiTab.SOUND)
			inventory_tab = index
			(group.get_node(^"Grid") as CashShopItemGrid).clear_selection()
			_show_inventory()
		return true
	return false


static func _width(font: Font, text: String, font_size: int = FONT_SIZE) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x if font != null else 0.0


## A click on an entry: on the Cart it checks / unchecks it for buying (5 at most); on a beauty or crate sub-tab it
## selects it; elsewhere nothing.
func _on_entry_clicked(sn: int) -> void:
	if tab == CART_TAB:
		if cart_checked.has(sn):
			cart_checked.erase(sn)
		elif cart_checked.size() >= CHECK_MAX:
			var hud: Hud = _find_hud()
			if hud != null:
				hud.show_notice(CART_TOO_MANY % CHECK_MAX)
			return
		else:
			cart_checked.append(sn)
		refresh()
	elif Vector2i(tab, sub) in SELECTING_SUBS:
		selected_sn = sn
		refresh()


## Whether [param item_id] is a beauty coupon with a detail dialog (eye color, hair color, skin).
static func _is_coupon(item_id: int) -> bool:
	return Beauty.get_kind(item_id) in [Beauty.HAIR_COLOR, Beauty.EYE_COLOR, Beauty.SKIN]
