## The information windows: the channel window (ChannelWindow.tscn) with a
## world's channels, Character Info (CharacterInfoWindow.tscn) for your own
## and another character, the world map on Henesys, the Crafting Journal on
## each profession and the Cash Shop stage on its first tabs (no avatar
## look, so nothing animates).
extends "res://test/fixtures/cw_test.gd"

const UiHelpers: GDScript = preload("res://test/ui/ui_helpers.gd")
const UiFixtures: GDScript = preload("res://test/ui/ui_fixtures.gd")
## The Tania Cloak, whose wings are an Effect/ItemEff effect.
const TANIA_CLOAK: int = 1107063

var _character: Dictionary


func before_all() -> void:
	super()
	UiFixtures.redirect_options()
	_character = UiFixtures.make_character()


func after_all() -> void:
	UiFixtures.restore_options()


func _pin(snapshot_name: String, window: Control, masks: Array[Rect2i] = []) -> void:
	var summary: String = "size %dx%d\n" % [window.size.x, window.size.y]
	assert_snapshot("ui/info_windows/" + snapshot_name, summary + UiHelpers.summarize(window, masks))


static func make_channels(count: int) -> Array:
	var channels: Array = []
	for index: int in count:
		channels.append({ "id": index, "name": "Scania-%d" % (index + 1), "load": index * 10 })
	return channels


func test_channel_window() -> void:
	var window: ChannelWindow = ChannelWindow.create()
	await UiFixtures.show(self, window)
	window.show_channels(0, make_channels(6), 2)
	await wait_process_frames(1)
	# A plain dialog: always centered (ui.md 177).
	assert_eq(window.position, ((UiFixtures.SCREEN - window.size) / 2.0).floor())
	assert_true(window.can_pick(0))
	_pin("channels_6", window)


func test_channel_window_grows_with_rows() -> void:
	var window: ChannelWindow = ChannelWindow.create()
	await UiFixtures.show(self, window)
	window.show_channels(0, make_channels(6), 0)
	var six: float = window.size.y
	window.show_channels(0, make_channels(20), 0)
	await wait_process_frames(1)
	assert_gt(window.size.y, six, "more rows, a taller window")
	_pin("channels_20", window)


func _info(own: bool) -> Dictionary:
	return {
		"character_id": 1 if own else 2,
		"name": "Tester" if own else "Friend",
		"level": 30,
		"job": 110,
		"fame": 7,
		"look": [],
		"items": [],
		"citizenship": "",
		"pet": { },
	}


func test_character_info_own_and_other() -> void:
	var window: CharacterInfoWindow = CharacterInfoWindow.create()
	await UiFixtures.show(self, window)
	window.show_info(_info(true), true)
	await wait_process_frames(1)
	assert_true(window.own)
	assert_true(UiHelpers.shows_text(window, "Tester"))
	_pin("character_info_own", window)
	window.show_info(_info(false), false)
	await wait_process_frames(1)
	assert_true(UiHelpers.shows_text(window, "Friend"))
	_pin("character_info_other", window)
	# The avatar animates: its stand frames step on.
	var avatar: Avatar = window.get_node(CharacterInfoWindow.AVATAR)
	var seen: Dictionary[int, bool] = { }
	for step: int in 20:
		window._process(0.1)
		seen[avatar.frame_index] = true
	assert_gt(seen.size(), 1, "the stand animation steps")


func test_world_map_on_henesys() -> void:
	var image: String = WorldMapWindow.find_image(ServerHarness.HENESYS)
	assert_false(image.is_empty(), "Henesys is on a world map")
	var window: WorldMapWindow = WorldMapWindow.create()
	await UiFixtures.show(self, window)
	window.show_map(image, ServerHarness.HENESYS)
	await wait_process_frames(1)
	assert_eq(window.image_name, image)
	# The current spot's ring and arrow animate by the clock: masked.
	_pin("world_map_henesys", window, [Rect2i(270, 340, 60, 90)])


func test_crafting_journal_per_profession() -> void:
	var window: CraftingWindow = CraftingWindow.create(0)
	window.mesos = 1234567
	await UiFixtures.show(self, window)
	# The saved tabs play the tab sound (live).
	for tab: UiTab in window.get_node(CraftingWindow.TABS).get_children():
		assert_true(tab.sound, tab.name)
	for profession: int in Crafting.PROFESSION_NAMES.size():
		window.show_profession(profession)
		await wait_process_frames(1)
		assert_eq(window.profession, profession)
		_pin("crafting_%d" % profession, window)
	# Tab and the pad's shoulders walk the professions, wrapping at either end.
	window.show_profession(Crafting.PROFESSION_NAMES.size() - 1)
	window.cycle_tab(1)
	assert_eq(window.profession, 0, "walking on from the last goes round to the first")
	window.cycle_tab(-1)
	assert_eq(window.profession, Crafting.PROFESSION_NAMES.size() - 1, "and back round the other way")


## Crate double-clicks change the look, never the row or purchase requests.
func test_cash_shop_crate_preview() -> void:
	var stage: CashShopStage = CashShopStage.create()
	stage.get_stats = func() -> CharacterStats:
		return _character["stats"]
	stage.get_inventory = func() -> Dictionary:
		return _character["inventory"]
	stage.get_look = func() -> Array:
		return AvatarLook.get_base_parts({ })
	await UiFixtures.show(self, stage)
	stage.set_locker([])
	stage.select_tab(CashShopStage.CRATE_SUB.x, CashShopStage.CRATE_SUB.y)
	var list: CashShopCrateList = stage.get_node(^"SpecialPreview/CrateList")
	var preview: Control = stage.get_node(^"preview")
	var row: Control = preview.get_node(^"TryRow")
	var buy_all: TextureButton = preview.get_node(^"button_buyall")
	var slot: ItemSlot = row.get_node(^"Slot0")
	var next_slot: ItemSlot = row.get_node(^"Slot1")
	var hat: int = 1007140 # Cute Mouse Ears.
	var other_hat: int = 1007111 # Race Ace Cap.
	var cape: int = 1107007 # Michael Wings.
	var glasses: int = 1027029 # Frameless Glasses.
	# A deterministic pool long enough to scroll one row.
	var pool: Array[int] = []
	pool.resize(CashShopCrateList.COLUMNS * CashShopCrateList.ROWS + 1)
	pool.fill(hat)
	pool[CashShopCrateList.COLUMNS] = other_hat
	list.set_items(pool)
	await wait_process_frames(1)
	watch_signals(stage)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = (list.get_node(^"Slot0") as Control).get_global_rect().position + Vector2(5, 5)
	_push_crate_mouse(list, click)
	assert_true(stage.tried.is_empty(), "a single click does not try a reward")
	click.double_click = true
	_push_crate_mouse(list, click)
	assert_true(stage.get_preview_look().has(["Cap", hat]), "the crate hat is on the preview")
	assert_eq(slot.item_id, 0, "the crate reward is absent from the row")
	assert_true(buy_all.disabled)
	buy_all.pressed.emit()
	assert_signal_not_emitted(stage, "buy_requested")
	assert_signal_not_emitted(stage, "cart_buy_requested")
	# The visible row indices are independent of hidden tries.
	stage.try_on(cape, 123456)
	stage.try_on(glasses, 0)
	assert_eq(slot.item_id, cape)
	assert_eq(next_slot.item_id, glasses, "owned items still appear in the row")
	assert_false(buy_all.disabled)
	buy_all.pressed.emit()
	assert_signal_emitted_with_parameters(stage, "buy_requested", [123456])
	assert_signal_not_emitted(stage, "cart_buy_requested")
	stage.try_on(1077000, 123458) # Black Dress Shoes.
	buy_all.pressed.emit()
	assert_signal_emitted_with_parameters(stage, "cart_buy_requested", [[123456, 123458]])
	stage.try_on(1077000, 123458)
	var remove := InputEventMouseButton.new()
	remove.button_index = MOUSE_BUTTON_LEFT
	remove.pressed = true
	remove.double_click = true
	remove.position = Vector2(5, 5)
	row.gui_input.emit(remove)
	assert_false(stage.get_preview_look().has(["Cape", cape]))
	assert_true(stage.get_preview_look().has(["Cap", hat]), "removing a row item keeps the crate hat")
	assert_eq(slot.item_id, glasses)
	assert_true(buy_all.disabled)
	# Scroll before clicking the first slot again: it now contains a different hat.
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = click.position
	_push_crate_mouse(list, wheel)
	assert_eq(list.first_row, 1)
	_push_crate_mouse(list, click)
	assert_true(stage.get_preview_look().has(["Cap", other_hat]))
	assert_false(stage.get_preview_look().has(["Cap", hat]))
	assert_eq(slot.item_id, glasses)
	_push_crate_mouse(list, click)
	assert_false(stage.get_preview_look().has(["Cap", other_hat]), "double-click again removes the reward")
	var first_at: Vector2 = click.position
	click.position = (list.get_node(^"Slot14") as Control).get_global_rect().position + Vector2(5, 5)
	_push_crate_mouse(list, click)
	assert_eq(stage.tried.size(), 1, "an empty cell is ignored")
	click.position = first_at
	# A crate reward replaces a conflicting normal commodity as well.
	stage.try_on(hat, 123457)
	assert_true(stage.get_preview_look().has(["Cap", hat]))
	_push_crate_mouse(list, click)
	assert_false(stage.get_preview_look().has(["Cap", hat]), "the crate hat replaces a normal hat")
	assert_true(stage.get_preview_look().has(["Cap", other_hat]))
	assert_true(buy_all.disabled, "the replaced commodity cannot be bought")
	# The same item toggles off regardless of its source; a new try uses that source.
	stage.try_on(other_hat, 123460)
	assert_false(stage.get_preview_look().has(["Cap", other_hat]))
	stage.try_on(other_hat, 123460)
	assert_false(buy_all.disabled)
	_push_crate_mouse(list, click)
	_push_crate_mouse(list, click)
	assert_true(stage.get_preview_look().has(["Cap", other_hat]))
	assert_true(buy_all.disabled, "trying the separately sold reward via its crate never buys it")
	(preview.get_node(^"button_default") as BaseButton).pressed.emit()
	assert_true(stage.tried.is_empty(), "Revert clears both kinds of tries")
	assert_eq(slot.item_id, 0)
	_push_crate_mouse(list, click)
	# Six visible entries still fit on one page, regardless of the hidden hat.
	var ordinary: Array[int] = [cape, glasses, 1047060, 1067030, 1077000, 1087019]
	for item_id: int in ordinary:
		stage.try_on(item_id, item_id)
	assert_eq(stage.try_page, 0)
	assert_true((preview.get_node(^"button_next") as TextureButton).disabled)
	stage.try_on(1302000, 123459)
	assert_eq(stage.try_page, 1)
	assert_eq(slot.item_id, 1302000)
	row.gui_input.emit(remove)
	assert_eq(stage.try_page, 0, "removing the last item on page two returns to page one")
	assert_eq(slot.item_id, cape)
	assert_true(stage.get_preview_look().has(["Cap", other_hat]))
	(preview.get_node(^"button_takeoff") as BaseButton).pressed.emit()
	assert_true(stage.tried.is_empty(), "Remove All clears crate previews too")
	assert_false(stage.get_preview_look().has(["Cap", other_hat]))


## Send a complete mouse-button event through the actual viewport.
func _push_crate_mouse(control: Control, event: InputEventMouseButton) -> void:
	event.global_position = event.position
	_push_notch(control, event)


func test_cash_shop_stage() -> void:
	var stage: CashShopStage = CashShopStage.create()
	assert_not_null(stage, "the Cash Shop scene exists")
	stage.get_stats = func() -> CharacterStats:
		return _character["stats"]
	stage.get_inventory = func() -> Dictionary:
		return _character["inventory"]
	await UiFixtures.show(self, stage)
	stage.set_points(12345)
	await wait_process_frames(1)
	assert_true(UiHelpers.shows_text(stage, TextFormat.group_digits(12345)), "the balance")
	_pin("cash_shop_first_tab", stage)
	stage.select_tab(1)
	await wait_process_frames(1)
	assert_eq(stage.tab, 1)
	_pin("cash_shop_tab_1", stage)


## Trying a Label Ring and a Chat Ring changes the preview, not the character's worn styles.
func test_cash_shop_ring_preview() -> void:
	var stage: CashShopStage = CashShopStage.create()
	stage.get_stats = func() -> CharacterStats:
		return _character["stats"]
	stage.get_inventory = func() -> Dictionary:
		return _character["inventory"]
	stage.get_look = func() -> Array:
		return AvatarLook.get_base_parts({ })
	stage.get_tag_style = func() -> int:
		return 1
	stage.get_balloon_style = func() -> int:
		return 1
	await UiFixtures.show(self, stage)
	stage.set_locker([])
	var preview: Control = stage.get_node(^"preview")
	var tag: NameTag = preview.get_node(^"View/NameTag")
	var avatar: Avatar = preview.get_node(^"View/Avatar")
	var box: LineEdit = preview.get_node(^"ChatInput")
	assert_eq(tag.style, 1, "worn label before try-on")
	stage.try_on(1112161, 0) # Snowy Christmas Label Ring: nameTag 19.
	assert_eq(tag.style, 19)
	stage.try_on(1112215, 0) # Kitty Chat Ring: chatBalloon 18.
	assert_eq(stage.tried.size(), 2, "label and chat rings coexist")
	assert_eq(tag.style, 19, "chat ring keeps the tried label")
	assert_true(stage.get_preview_look().has(["Ring", 1112161]))
	assert_true(stage.get_preview_look().has(["Ring", 1112215]))
	box.text = "hello"
	box.text_submitted.emit(box.text)
	assert_true(avatar.has_meta(&"balloon"), "a preview balloon is created")
	if avatar.has_meta(&"balloon"):
		var balloon: ChatBalloon = avatar.get_meta(&"balloon") as ChatBalloon
		assert_not_null(balloon)
		if balloon != null:
			var sprite: Sprite2D = balloon.get_child(0)
			var expected: Dictionary = ChatBalloon.compose(Assets.chat_balloon("18"), "hello")
			var image: Image = expected.get("image")
			assert_not_null(image)
			if image != null:
				assert_true(sprite.texture.get_image().get_data() == image.get_data(), "Kitty balloon pixels")
	# This ring is only used to check replacement; its style 30 art is not needed here.
	stage.try_on(1112277, 0)
	assert_eq(stage.tried.size(), 2, "another chat ring replaces only the earlier chat ring")
	assert_eq(stage._preview_ring_style("chatBalloon", 1), 30)
	assert_eq(tag.style, 19)
	stage.try_on(1112277, 0)
	assert_eq(stage.tried.size(), 1, "toggle removes just the chat ring")
	assert_eq(stage._preview_ring_style("chatBalloon", 1), 1)
	assert_eq(tag.style, 19)
	(preview.get_node(^"button_default") as BaseButton).pressed.emit()
	assert_eq(tag.style, 1, "Revert restores the worn label")
	assert_true(stage.tried.is_empty())
	(preview.get_node(^"button_takeoff") as BaseButton).pressed.emit()
	assert_eq(tag.style, 0, "Remove All clears the worn label")
	assert_eq(stage._preview_ring_style("chatBalloon", 18), 0, "Remove All clears the worn balloon")
	stage.try_on(1112161, 0)
	assert_eq(tag.style, 19, "a ring can be tried over the bare look")
	(preview.get_node(^"button_default") as BaseButton).pressed.emit()
	assert_eq(tag.style, 1)


## Preview chat replaces a live balloon and can speak again after it expires.
func test_cash_shop_preview_chat_lifetime() -> void:
	var stage: CashShopStage = CashShopStage.create()
	stage.get_stats = func() -> CharacterStats:
		return _character["stats"]
	stage.get_inventory = func() -> Dictionary:
		return _character["inventory"]
	await UiFixtures.show(self, stage)
	stage.set_locker([])

	var avatar: Avatar = stage.get_node(^"preview/View/Avatar")
	var box: LineEdit = stage.get_node(^"preview/ChatInput")

	box.text = "First message"
	box.text_submitted.emit(box.text)
	var first: Variant = avatar.get_meta(&"balloon", false)
	assert_true(is_instance_valid(first), "the first balloon appears")
	if not is_instance_valid(first):
		return
	var first_id: int = first.get_instance_id()

	box.text = "Second message"
	box.text_submitted.emit(box.text)
	var second: Variant = avatar.get_meta(&"balloon", false)
	assert_true(is_instance_valid(second), "the second balloon appears")
	if not is_instance_valid(second):
		return
	var second_id: int = second.get_instance_id()
	assert_ne(second_id, first_id, "a new balloon replaces the first")
	assert_true(first.is_queued_for_deletion(), "the old balloon is removed")
	await wait_process_frames(2)
	assert_false(is_instance_id_valid(first_id), "the first balloon is freed")

	# Advance the balloon through its normal expiry path.
	second._process(CashShopStage.BALLOON_MS / 1000.0)
	await wait_process_frames(2)
	assert_false(is_instance_id_valid(second_id), "the second balloon expires")

	box.text = "Third message"
	box.text_submitted.emit(box.text)
	var third: Variant = avatar.get_meta(&"balloon", false)
	assert_true(is_instance_valid(third), "chat works after the previous balloon expires")
	if is_instance_valid(third):
		assert_ne(third.get_instance_id(), second_id, "a fresh balloon appears")


## The item list's rows show their item's tooltip on hover: the row under a point gives its entry, and the tooltip
## shows the equip's own stats.
func test_character_item_list_rows_give_their_items() -> void:
	var list: CharacterItemList = CharacterItemList.create()
	var sword: Array = [1302000, 1, { "PAD": 21, "tuc": 7 }]
	list.items = [sword, 1040002, 1060002, 1072001]
	await UiFixtures.show(self, list)
	var rows: Control = list.get_node(CharacterItemList.ROWS)
	var first: Control = rows.get_child(0)
	var second: Control = rows.get_child(1)
	assert_eq(list.get_entry_at(first.position + Vector2(5, 5)), sword, "with its own stats")
	assert_eq(list.get_entry_at(second.position + Vector2(5, 5)), [1040002, 1])
	assert_eq(list.get_entry_at(Vector2(-10, -10)), [], "nothing outside the rows")
	var tips: Array[ItemToolTip] = []
	var layer: Control = add_child_autofree(UiFixtures.make_screen())
	ItemToolTip.update_hover(layer, tips, "", str(sword), sword, { }, null, false)
	assert_eq(tips.size(), 1, "the equip's tooltip")
	assert_eq(tips[0].instance, sword[2], "showing its real stats")


## The citizenship panel is part of the card: it moves with it, and it and the item list never show together (the
## user, live 2026-10-29).
func test_citizenship_panel_rides_with_the_card() -> void:
	var window: CharacterInfoWindow = CharacterInfoWindow.create()
	await UiFixtures.show(self, window)
	window.show_info(_info(true), true)
	var panel: CitizenshipInfoWindow = CitizenshipInfoWindow.create()
	panel.visible = false
	window.attach_side_panel(panel)
	var asked: Array = [0]
	window.citizenship_requested.connect(
		func() -> void:
			asked[0] += 1
			panel.visible = true,
	)
	var item_list: Control = window.get_node(^"ItemList")
	item_list.visible = true
	window.call(&"_on_button", "showCitizenship")
	assert_eq(asked[0], 1)
	assert_false(item_list.visible, "the item list makes way")
	var before: Vector2 = panel.global_position
	window.position += Vector2(40, 10)
	assert_eq(panel.global_position, before + Vector2(40, 10), "moves with the card")
	window.call(&"_on_button", "toggleItemlist")
	assert_true(item_list.visible)
	assert_false(panel.visible, "the panel makes way")
	window.call(&"_on_button", "showCitizenship")
	window.call(&"_on_button", "showCitizenship")
	assert_false(panel.visible, "the button closes it again")
	window.call(&"_on_button", "showCitizenship")
	window.visible = false
	assert_false(panel.visible, "closing the card (one Esc) closes it too")


## The HOUSE row shows the record's home name, "-" without one, in the town and grade values' font at the data's
## homeName points (characters.md "Citizenship" 6, v2.0.0).
func test_citizenship_panel_shows_the_house_name() -> void:
	var panel: CitizenshipInfoWindow = CitizenshipInfoWindow.create()
	await UiFixtures.show(self, panel)
	var records: Dictionary = {
		Citizenship.HENESYS: { "state": Citizenship.INACTIVE, "grade": 3, "contribution": 10, "home_name": "" },
		Citizenship.KERNING: { "state": Citizenship.ACTIVE, "grade": 2, "contribution": 700, "home_name": "Cozy Den" },
	}
	panel.set_records(records, 30)
	var layout: UiLayoutData = Assets.ui_layout(CitizenshipInfoWindow.UI_NAME)
	var houses: Array[String] = ["Cozy Den", "-"]
	for row: int in 2:
		var house: UiText = panel.get_node("Content/Row%d/Value3" % row)
		var town: UiText = panel.get_node("Content/Row%d/Value0" % row)
		assert_eq(house.text, houses[row], "the active town's row first")
		var at := Vector2(layout.get_vector("Citizenship/%s/vector:homeName" % ["active", "inactive"][row]))
		assert_eq(house.position, at)
		assert_eq(at, Vector2(181, [89, 177][row]))
		assert_eq(house.position.x, town.position.x, "aligned with the town value")
		assert_eq(house.font, town.font)
		assert_eq(house.font_size, town.font_size)
		assert_eq(house.color, town.color)
	_pin("citizenship_house_name", panel)


## The contribution gauge's hover text by state (characters.md "Citizenship" 8 "Gauge tooltip", v2.0.0).
func test_citizenship_gauge_tip_states() -> void:
	var record: Dictionary = { "state": Citizenship.ACTIVE, "grade": 2, "contribution": 1234 }
	var required: int = Citizenship.get_required_contribution(3)
	var level: int = Citizenship.get_required_level(3)
	assert_eq(CitizenshipInfoWindow.get_gauge_tip(record, 99), "1,234 / 3,500", "below the requirement")
	record["contribution"] = required
	assert_eq(
		CitizenshipInfoWindow.get_gauge_tip(record, level - 1),
		"Citizenship Grade can be raised by one Grade by visiting the Town Clerk at Lv. 22 or higher.",
		"the contribution met, the level short",
	)
	assert_false(Citizenship.can_promote(2, level - 1, required), "no grade-up icon with it")
	assert_eq(
		CitizenshipInfoWindow.get_gauge_tip(record, level),
		"Citizenship Grade can be raised by one Grade by visiting the Town Clerk.",
		"both met",
	)
	assert_true(Citizenship.can_promote(2, level, required), "the grade-up icon shows with it")
	record["grade"] = Citizenship.MAX_GRADE
	assert_eq(CitizenshipInfoWindow.get_gauge_tip(record, 99), "Maximum Citizen Grade reached.")
	record["grade"] = 0
	assert_eq(CitizenshipInfoWindow.get_gauge_tip(record, 99), "", "the next grade needs no contribution")
	assert_eq(CitizenshipInfoWindow.get_gauge_tip({ "state": Citizenship.NEVER, "grade": 2 }, 99), "", "never joined")


## Hovering a row's gauge shows the hover box (one line, as wide as its state's text); off the gauges it goes.
func test_citizenship_gauge_hover_shows_the_tip() -> void:
	var panel: CitizenshipInfoWindow = CitizenshipInfoWindow.create()
	await UiFixtures.show(self, panel)
	var records: Dictionary = {
		Citizenship.HENESYS: { "state": Citizenship.ACTIVE, "grade": Citizenship.MAX_GRADE, "contribution": 0 },
		Citizenship.KERNING: { "state": Citizenship.INACTIVE, "grade": 1, "contribution": 20 },
	}
	panel.set_records(records, 30)
	panel.call(&"_update_gauge_tip", Vector2(200, 77))
	var tip: TextToolTip = panel.get(&"_gauge_tip")
	assert_true(is_instance_valid(tip) and tip.visible, "the active row's gauge")
	var max_width: float = tip.size.x
	panel.call(&"_update_gauge_tip", Vector2(200, 165))
	assert_lt(tip.size.x, max_width, "the inactive row's shorter \"20 / 1,500\"")
	panel.call(&"_update_gauge_tip", Vector2(20, 20))
	assert_null(panel.get(&"_gauge_tip"), "off the gauges: no box")


## The context bar's Mesos box shows the character's mesos.
func test_cash_shop_shows_mesos() -> void:
	var stage: CashShopStage = CashShopStage.create()
	stage.get_stats = func() -> CharacterStats:
		return _character["stats"]
	stage.get_inventory = func() -> Dictionary:
		return _character["inventory"]
	await UiFixtures.show(self, stage)
	stage.set_mesos(1234567)
	assert_eq((stage.get_node(^"context/Mesos") as UiText).text, "1,234,567")
	assert_eq((stage.get_node(^"context/MesosLabel") as UiText).text, "Mesos")


## The preview's zoom magnifies the character on both axes: the avatar's own scale is its facing, so the
## magnification rides on the parent ([method CashShopStage._show_zoom]).
func test_cash_shop_zoom_magnifies_both_axes() -> void:
	var stage: CashShopStage = CashShopStage.create()
	stage.get_stats = func() -> CharacterStats:
		return _character["stats"]
	stage.get_inventory = func() -> Dictionary:
		return _character["inventory"]
	await UiFixtures.show(self, stage)
	var preview: Control = stage.get_node(^"preview")
	var magnify: Control = preview.get_node(^"Magnify")
	assert_false(magnify.visible, "the zoom starts closed")
	(preview.get_node(^"button_zoom") as BaseButton).pressed.emit()
	await wait_process_frames(2)
	assert_true(stage.zoomed)
	assert_true(magnify.visible, "the zoom frame opens")
	var copy: Avatar = magnify.get_node(^"Zoom/Avatar")
	assert_eq(absf(copy.scale.x), 1.0, "the avatar keeps its facing scale")
	var magnified: Vector2 = copy.get_global_transform().get_scale().abs()
	assert_almost_eq(magnified.x, magnified.y, 0.01, "square, not stretched on one axis")
	assert_almost_eq(magnified.x, CashShopStage.MAGNIFY_SCALE, 0.01)


## The wheel flips the catalog's pages (live), stopping at the ends.
func test_cash_shop_wheel_flips_pages() -> void:
	var stage: CashShopStage = CashShopStage.create()
	stage.get_stats = func() -> CharacterStats:
		return _character["stats"]
	stage.get_inventory = func() -> Dictionary:
		return _character["inventory"]
	await UiFixtures.show(self, stage)
	assert_gt(stage.get_page_count(), 1, "precondition: more than one page")
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	stage.call(&"_gui_input", wheel)
	assert_eq(stage.page, 1, "down: the next page")
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	stage.call(&"_gui_input", wheel)
	stage.call(&"_gui_input", wheel)
	assert_eq(stage.page, 0, "up: back, stopping at the first")


## The grade update (characters.md 5 "Grade update (71) layout"): no town line, the body from (64, 72), and each badge
## label over its bold value.
func test_grade_update_layout() -> void:
	var window: CitizenshipContractWindow = CitizenshipContractWindow.create(Citizenship.CONTRACT_GRADE_UPDATE)
	window.town = Citizenship.HENESYS
	window.grade = 3
	window.clerk_name = "Arthur"
	await UiFixtures.show(self, window)
	assert_false((window.get_node(^"Content/Town") as CanvasItem).visible)
	var values: Array[String] = []
	for index: int in 3:
		var label: UiText = window.get_node("Content/Grade/Line%d" % index)
		var value: UiText = window.get_node("Content/Grade/Value%d" % index)
		assert_eq(value.position, label.position + Vector2(0, 13))
		values.append(value.text)
	assert_eq(values, ["Henesys", "Arthur", "Helpful Stranger"])
	assert_eq((window.get_node(^"Content/Grade/Line0") as UiText).position, Vector2(155, 180))


## The renunciation's terms run past the 5 rows: the wheel anywhere over the contract and the bar's arrow scroll them.
func test_contract_terms_scroll() -> void:
	var window: CitizenshipContractWindow = CitizenshipContractWindow.create(Citizenship.CONTRACT_RENUNCIATION)
	window.town = Citizenship.HENESYS
	await UiFixtures.show(self, window)
	await wait_seconds(1.5)
	var bar: UiScrollBar = window.get_node(CitizenshipContractWindow.SCROLL)
	assert_true(bar.visible and bar.is_scrollable(), "more terms than rows")
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.position = Vector2(200, 220)
	wheel.global_position = wheel.position
	_push_notch(window, wheel)
	await wait_process_frames(1)
	assert_eq(bar.first, 1, "the wheel over the terms steps a row")
	var first_piece: UiText = window.get_node(^"Content/Terms").get_child(2)
	assert_false(first_piece.visible, "the first row scrolled out")
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	_push_notch(window, wheel)
	await wait_process_frames(1)
	assert_eq(bar.first, 0)
	assert_true(first_piece.visible)
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = bar.get_global_rect().end - Vector2(7, 3)
	click.global_position = click.position
	window.get_viewport().push_input(click)
	click = click.duplicate()
	click.pressed = false
	window.get_viewport().push_input(click)
	await wait_process_frames(1)
	assert_eq(bar.first, 1, "the next arrow steps a row")
	assert_false(first_piece.visible)


## A wheel notch as the OS sends it: the press and its release.
func _push_notch(window: Control, wheel: InputEventMouseButton) -> void:
	window.get_viewport().push_input(wheel)
	var release: InputEventMouseButton = wheel.duplicate()
	release.pressed = false
	window.get_viewport().push_input(release)


## A learned profession draws the required tools, additive and required items boxes from the window's own
## background: Notice/1 stands in for them only while no recipe is selected.
func test_a_selected_recipe_leaves_the_panel_boxes_showing() -> void:
	var window: CraftingWindow = CraftingWindow.create(0)
	window.levels = { Crafting.get_skill(0): 1 }
	await UiFixtures.show(self, window)
	var cover: CanvasItem = window.get_node(^"Notice1")
	assert_false(window.get_selected().is_empty(), "the first recipe is selected on opening")
	assert_false(cover.visible, "the boxes behind it are the ones the recipe fills")
	assert_true((window.get_node(CraftingWindow.PANEL) as CanvasItem).visible, "the panel over them")


## The count edit's rect reaches under the + button; the buttons sit above it, so the whole + takes clicks.
func test_crafting_buttons_sit_above_the_count_edit() -> void:
	var window: CraftingWindow = CraftingWindow.create(0)
	await UiFixtures.show(self, window)
	var edit_index: int = window.get_node(CraftingWindow.COUNT_EDIT).get_index()
	for button_name: String in CraftingWindow.BUTTON_NAMES:
		assert_gt(window.get_node(NodePath(button_name)).get_index(), edit_index, button_name)


## The result's count draws over its icon.
func test_crafting_result_count_draws_over_the_icon() -> void:
	var window: CraftingWindow = CraftingWindow.create(0)
	await UiFixtures.show(self, window)
	var icon_index: int = window.get_node(CraftingWindow.RESULT_ICON).get_index()
	assert_gt(window.get_node(CraftingWindow.RESULT_COUNT).get_index(), icon_index)


## The card's item tooltips check requirements against the viewer's own stats, not none.
func test_character_card_tooltips_use_the_viewer_stats() -> void:
	var window: CharacterInfoWindow = CharacterInfoWindow.create()
	var stats := CharacterStats.new()
	window.stats = stats
	await UiFixtures.show(self, window)
	var list: CharacterItemList = window.get_node(^"ItemList")
	assert_eq(list.stats, stats, "given on opening")
	var other := CharacterStats.new()
	window.stats = other
	assert_eq(list.stats, other, "and on a later change")


## The Item Inventory's Cash and Deco tabs take a click: they are drawn on a group with no size of its own, so the
## stage hit-tests them the way it hit-tests its category tabs.
func test_cash_shop_item_inventory_tabs_take_a_click() -> void:
	var stage: CashShopStage = CashShopStage.create()
	stage.get_stats = func() -> CharacterStats:
		return _character["stats"]
	stage.get_inventory = func() -> Dictionary:
		return _character["inventory"]
	await UiFixtures.show(self, stage)
	# The panel lays its tabs out when the locker arrives.
	stage.set_locker([])
	await wait_process_frames(1)
	assert_eq(stage.inventory_tab, 0, "it opens on Cash")
	for index: int in [1, 0]:
		var art: TextureRect = stage.get_node("itemInven/Tabs/Tab%d" % index)
		assert_gt(art.size.x, 0.0, "tab %d is laid out" % index)
		var click := InputEventMouseButton.new()
		click.pressed = true
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = art.get_global_rect().get_center()
		click.global_position = click.position
		stage.get_viewport().push_input(click)
		await wait_process_frames(1)
		assert_eq(stage.inventory_tab, index, "the click opens tab %d" % index)


## The palette picker's sliders are as thick as their arrows, not as the 1-px strip they tile for a track, so the
## whole row takes a click; the thumb and the track are centered across that thickness.
func test_the_palette_sliders_take_a_click_across_their_whole_height() -> void:
	var window: PalettePickerWindow = PalettePickerWindow.create()
	await UiFixtures.show(self, window)
	await wait_process_frames(1)
	var slider: UiScrollBar = window.get_node(^"Tone")
	assert_eq(slider.size, Vector2(302, 18), "as thick as the arrows")
	assert_true(slider.is_scrollable(), "the tone slider has somewhere to go")
	var before: int = slider.first
	# Halfway down the row, which the 1-px-tall bar never reached.
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = Vector2(200, 9)
	slider.call(&"_gui_input", click)
	await wait_process_frames(1)
	assert_gt(slider.first, before, "a click on the track moves it")


## The picker's preview shows the item's own effect, which is the whole point for the Weapon Effect Prism, and
## colors it with the dye being dragged. The zoom magnifies both axes: the avatar's own scale is its facing, so
## the magnification rides on the figure the effects sit beside.
func test_the_palette_preview_shows_the_items_effect() -> void:
	var window: PalettePickerWindow = PalettePickerWindow.create()
	await UiFixtures.show(self, window)
	window.open(
		Palettes.COLORING_PRISM,
		TANIA_CLOAK,
		{ },
		[["", 2000], ["", 12000], ["Face", 20000], ["Hair", 30000], ["Cape", TANIA_CLOAK]],
	)
	await wait_process_frames(2)
	var figure: Node2D = window.get_node(^"Preview/Figure")
	var layer: ItemEffectLayer = figure.get_node_or_null(NodePath("ItemEffect%d" % TANIA_CLOAK))
	assert_not_null(layer, "the cape's wings are previewed")
	assert_eq(figure.scale, Vector2.ONE, "100 %% to start")
	var plain: Array = _opaque_colors(layer.call(&"_get_frame_texture", layer.animation.frames[0]))
	window.set(&"dye", { "range": 0, "tone": 120, "chroma": 150, "brightness": 150 })
	window.call(&"_refresh_preview")
	await wait_process_frames(2)
	assert_eq(figure.get_node_or_null(NodePath("ItemEffect%d" % TANIA_CLOAK)), layer, "the same layer plays on")
	assert_ne(
		_opaque_colors(layer.call(&"_get_frame_texture", layer.animation.frames[0])),
		plain,
		"and takes the dye being dragged",
	)
	window.set(&"_zoom", 1)
	window.call(&"_refresh_preview")
	await wait_process_frames(1)
	assert_eq(figure.scale, Vector2(2, 2), "200 %% magnifies both axes")


## The opaque pixels of [param texture], in order.
func _opaque_colors(texture: Texture2D) -> Array:
	var colors: Array = []
	var image: Image = texture.get_image()
	for y: int in image.get_height():
		for x: int in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a8 > 0:
				colors.append(pixel)
	return colors


## A scroll bar whose set has no mouse-over piece keeps its normal one: the palette picker's bars are drawn in
## states 0 and 1 only, and the pointer used to take the thumb and the arrows off the screen.
func test_a_hovered_palette_slider_keeps_its_pieces() -> void:
	var window: PalettePickerWindow = PalettePickerWindow.create()
	await UiFixtures.show(self, window)
	await wait_process_frames(1)
	var slider: UiScrollBar = window.get_node(^"Tone")
	for piece: String in ["thumb", "prev", "next"]:
		var normal: Texture2D = slider.call(&"_get_texture", slider.get(&"_enabled"), piece)
		assert_not_null(normal, "%s is drawn" % piece)
		slider.set(&"_hovered", piece)
		assert_eq(slider.call(&"_get_texture", slider.get(&"_enabled"), piece), normal, "%s survives a hover" % piece)
		slider.set(&"_hovered", "")


## The color range list hangs out of its combo and over the buttons, which are built after it, so the combo draws
## last while the list is open and goes back afterwards.
func test_the_color_range_list_draws_over_the_buttons() -> void:
	var window: PalettePickerWindow = PalettePickerWindow.create()
	await UiFixtures.show(self, window)
	await wait_process_frames(1)
	var combo: Control = window.get_node(^"ColorRange")
	var confirm: Control = window.get_node(^"Confirm")
	assert_lt(combo.get_index(), confirm.get_index(), "the buttons are built after it")
	window.call(&"_open_range_list")
	await wait_process_frames(1)
	assert_not_null(combo.get_node_or_null(^"List"), "the list is open")
	assert_gt(combo.get_index(), confirm.get_index(), "and the combo draws last")
	window.call(&"_close_range_list")
	await wait_process_frames(1)
	assert_null(combo.get_node_or_null(^"List"), "the list is gone")
	assert_lt(combo.get_index(), confirm.get_index(), "and the combo is back where it was")


## The windows that show what a palette did stand the character before and after, so the item's own effect belongs
## in both: the Tania Cloak's wings are most of what its dye changes.
func test_the_palette_result_and_confirm_windows_show_the_items_effect() -> void:
	var look: Array = [["", 2000], ["", 12000], ["Face", 20000], ["Hair", 30000], ["Cape", TANIA_CLOAK]]
	var dyed: Dictionary = { "range": 0, "tone": 120, "chroma": 150, "brightness": 150 }
	var result: PaletteWindow = PaletteWindow.create(false)
	await UiFixtures.show(self, result)
	result.show_change(TANIA_CLOAK, look, { }, dyed)
	await wait_process_frames(2)
	for side: String in ["Before", "After"]:
		var avatar: Avatar = result.get_node(NodePath(side + "Avatar"))
		var layer: ItemEffectLayer = _effect_layer(result, avatar)
		assert_not_null(layer, "the %s side's wings are shown" % side.to_lower())
		assert_eq(layer.origin, avatar.position, "where that side's character stands")
	var confirm: PaletteConfirmWindow = PaletteConfirmWindow.create()
	await UiFixtures.show(self, confirm)
	confirm.show_change(TANIA_CLOAK, look, { }, dyed, "Using a Palette Pro")
	await wait_process_frames(2)
	for side: String in PaletteConfirmWindow.SIDES:
		var panel: Control = confirm.get_node(NodePath(side))
		var avatar: Avatar = panel.get_node(^"Avatar")
		var layer: ItemEffectLayer = _effect_layer(panel, avatar)
		assert_not_null(layer, "the %s panel's wings are shown" % side.to_lower())
		assert_eq(layer.origin, avatar.position, "where its character stands")


## The effect layer [param parent] holds for [param avatar]; two characters side by side each have their own.
func _effect_layer(parent: Node, avatar: Avatar) -> ItemEffectLayer:
	for child: Node in parent.get_children():
		if child is ItemEffectLayer and (child as ItemEffectLayer).avatar == avatar:
			return child
	return null
