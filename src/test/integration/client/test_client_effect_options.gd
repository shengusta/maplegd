## Effects Settings on the client-side Field (field/effect_options_client.gd;
## avatar.md 33a, ui-windows.md 13a): the Equipment window's EFFECTS button
## opens the window left of it; OK sends changed flags through the exclusive
## gate (refused with a chat line while dead or during another request); the
## server's answer sets the character's flags and ends the request; other
## characters' flags arrive with their look and with the broadcast.
extends "res://test/fixtures/cw_test.gd"

const PeopleFixture := preload("res://test/integration/client/people_helpers.gd")
## The Tania Cloak, whose wings are its own Effect/ItemEff effect.
const TANIA_CLOAK: int = 1107063
const HudHelpers := preload("res://test/integration/client/hud_helpers.gd")

var client: PeopleFixture
var _saved_clock: Callable
var _now_ms: int = 100000


func before_each() -> void:
	client = PeopleFixture.new(self)
	_saved_clock = ExclusiveGate.clock
	_now_ms = 100000
	ExclusiveGate.clock = func() -> int:
		return _now_ms


func after_each() -> void:
	ExclusiveGate.clock = _saved_clock
	client.free_field()


func _options(off: Array) -> int:
	var options: int = EffectOptions.ALL_ON
	for flag: EffectOptions.Flag in off:
		options = EffectOptions.with_flag(options, flag, false)
	return options


## Opens the Equipment window on its Deco tab and presses EFFECTS.
func _open_window() -> EffectSettingsWindow:
	var hud: Hud = client.field.hud
	if not hud.equipment_window.visible:
		hud.windows.toggle_equipment_window()
	hud.equipment_window.select_tab(EquipmentWindow.DECO_TAB)
	(hud.equipment_window.get_node(EquipmentWindow.EFFECTS_BUTTON) as TextureButton).pressed.emit()
	return client.field.effect_options_client.get_window()


func _press(window: EffectSettingsWindow, button: NodePath) -> void:
	(window.get_node(button) as TextureButton).pressed.emit()


func test_effects_button_shows_on_the_deco_tab_only() -> void:
	await client.start("Hero", ServerHarness.HENESYS)
	var equipment: EquipmentWindow = client.field.hud.equipment_window
	client.field.hud.windows.toggle_equipment_window()
	var button: TextureButton = equipment.get_node(EquipmentWindow.EFFECTS_BUTTON)
	assert_eq(button.position, Vector2(6, 286))
	assert_true(EquipmentWindow.EFFECTS_BUTTON_HIDDEN_OFF_DECO, "the reading in use: hidden, not disabled")
	for tab: int in EquipmentWindow.TAB_NAMES.size():
		equipment.select_tab(tab)
		assert_eq(button.visible, tab == EquipmentWindow.DECO_TAB, "tab %d" % tab)
		assert_eq(button.disabled, tab != EquipmentWindow.DECO_TAB, "tab %d" % tab)


func test_window_opens_left_of_the_equipment_window_and_closes_with_it() -> void:
	await client.start("Hero", ServerHarness.HENESYS)
	var hud: Hud = client.field.hud
	var window: EffectSettingsWindow = _open_window()
	assert_not_null(window)
	if window == null:
		return
	assert_eq(window.get_parent(), hud.equipment_window, "part of the Equipment window")
	assert_eq(window.size, Vector2(229, 255))
	assert_eq(window.position, Vector2(-227, 0), "its right edge 2 px over the Equipment window's left")
	assert_true(hud.equipment_window.position.x >= 227.0, "moved right until the window fits on screen")
	assert_eq(window.options, EffectOptions.ALL_ON, "the character's flags")
	assert_same(_open_window(), window, "EFFECTS again keeps the open window")
	# Esc closes it first, the Equipment window stays.
	assert_same(hud.escape_stack.get_top(), window)
	hud.escape_stack.close_top()
	assert_null(client.field.effect_options_client.get_window())
	assert_true(hud.equipment_window.visible)
	await wait_process_frames(1)
	# Closing the Equipment window closes it too.
	window = _open_window()
	hud.windows.toggle_equipment_window()
	assert_null(client.field.effect_options_client.get_window(), "closed with the Equipment window")
	assert_eq(client.sent_with_op(Packet.EFFECT_OPTIONS_CHANGE), [] as Array[Dictionary], "closing sends nothing")
	await wait_process_frames(1)


func test_window_overflowing_the_left_edge_moves_the_equipment_window() -> void:
	await client.start("Hero", ServerHarness.HENESYS)
	var hud: Hud = client.field.hud
	hud.windows.toggle_equipment_window()
	hud.equipment_window.position = Vector2(100, 40)
	_open_window()
	assert_eq(hud.equipment_window.position, Vector2(227, 40), "right by the overflow: the dialog sits at x 0")
	client.field.effect_options_client.close()
	await wait_process_frames(1)
	hud.equipment_window.position = Vector2(300, 40)
	_open_window()
	assert_eq(hud.equipment_window.position, Vector2(300, 40), "room enough: it stays")


func test_ok_sends_changed_flags_and_the_answer_applies_them() -> void:
	await client.start("Hero", ServerHarness.HENESYS)
	var gate: ExclusiveGate = client.field.hud.exclusive_gate
	gate.clear()
	_now_ms += 1000
	var window: EffectSettingsWindow = _open_window()
	window.toggle(EffectOptions.Flag.WP_JUMP)
	window.toggle(EffectOptions.Flag.CAP)
	assert_eq(client.field.player.effect_options, EffectOptions.ALL_ON, "the check boxes only edit a copy")
	_press(window, EffectSettingsWindow.OK)
	assert_null(client.field.effect_options_client.get_window(), "OK closes the window")
	assert_eq(
		client.sent_with_op(Packet.EFFECT_OPTIONS_CHANGE),
		[UserPackets.effect_options_change([1, 0, 1, 1, 0])] as Array[Dictionary],
	)
	assert_true(gate.pending, "an exclusive request")
	assert_eq(client.field.player.effect_options, EffectOptions.ALL_ON, "nothing changes before the answer")
	client.step(3)
	var changed: int = _options([EffectOptions.Flag.WP_JUMP, EffectOptions.Flag.CAP])
	assert_false(gate.pending, "the answer ends the request")
	assert_eq(client.field.player.effect_options, changed)
	assert_eq(client.field.player.avatar.effect_options, changed)
	assert_eq(client.own_session().character.get_effect_options(), changed)
	assert_eq(
		EffectOptions.from_record(str(client.field.quests.records.ex.get(EffectOptions.RECORD, ""))),
		changed,
		"the client's copy of QuestEx 90013",
	)
	# The next window starts from the new flags.
	_now_ms += 1000
	window = _open_window()
	assert_eq(window.options, changed)
	assert_false(window.is_checked(EffectOptions.Flag.WP_JUMP))
	assert_true(window.is_checked(EffectOptions.Flag.WP_NORMAL))
	await wait_process_frames(1)


func test_ok_without_a_change_and_cancel_send_nothing() -> void:
	await client.start("Hero", ServerHarness.HENESYS)
	client.field.hud.exclusive_gate.clear()
	_now_ms += 1000
	var window: EffectSettingsWindow = _open_window()
	window.toggle(EffectOptions.Flag.CAPE)
	window.toggle(EffectOptions.Flag.CAPE)
	_press(window, EffectSettingsWindow.OK)
	assert_null(client.field.effect_options_client.get_window())
	await wait_process_frames(1)
	window = _open_window()
	window.toggle(EffectOptions.Flag.CAPE)
	_press(window, EffectSettingsWindow.CANCEL)
	assert_null(client.field.effect_options_client.get_window())
	await wait_process_frames(1)
	window = _open_window()
	window.toggle(EffectOptions.Flag.CAPE)
	_press(window, EffectSettingsWindow.CLOSE)
	assert_null(client.field.effect_options_client.get_window())
	client.step(3)
	assert_eq(client.sent_with_op(Packet.EFFECT_OPTIONS_CHANGE), [] as Array[Dictionary])
	assert_false(client.field.hud.exclusive_gate.pending)
	assert_eq(client.field.player.effect_options, EffectOptions.ALL_ON)
	await wait_process_frames(1)


func test_refused_requests_leave_a_chat_line() -> void:
	await client.start("Hero", ServerHarness.HENESYS)
	var gate: ExclusiveGate = client.field.hud.exclusive_gate
	gate.clear()
	# Under 500 ms since the last exclusive answer.
	_now_ms += 499
	var lines: int = HudHelpers.chat_texts(client).size()
	var window: EffectSettingsWindow = _open_window()
	window.toggle(EffectOptions.Flag.WP_NORMAL)
	_press(window, EffectSettingsWindow.OK)
	assert_null(client.field.effect_options_client.get_window(), "the window closes either way")
	assert_eq(HudHelpers.chat_texts(client, lines), PackedStringArray([EffectOptionsClient.TRY_AGAIN]))
	await wait_process_frames(1)
	# Dead.
	_now_ms += 1000
	client.field.player_stats.hp = 0
	lines = HudHelpers.chat_texts(client).size()
	window = _open_window()
	window.toggle(EffectOptions.Flag.WP_NORMAL)
	_press(window, EffectSettingsWindow.OK)
	assert_eq(HudHelpers.chat_texts(client, lines), PackedStringArray([EffectOptionsClient.DEAD]))
	assert_eq(client.sent_with_op(Packet.EFFECT_OPTIONS_CHANGE), [] as Array[Dictionary])
	assert_false(gate.pending)
	await wait_process_frames(1)


func test_other_characters_flags_come_with_their_look_and_the_broadcast() -> void:
	await client.start("Hero", ServerHarness.HENESYS)
	var bob: ClientSession = client.join_beside("Bob", ServerHarness.HENESYS)
	client.step(3)
	await wait_process_frames(1)
	var remote: RemoteCharacter = client.field.remote_characters.get(bob.character.id)
	assert_not_null(remote)
	if remote == null:
		return
	assert_eq(remote.avatar.effect_options, EffectOptions.ALL_ON)
	bob.send_to_server(UserPackets.effect_options_change([0, 1, 1, 1, 1]))
	client.step(3)
	var changed: int = _options([EffectOptions.Flag.WP_NORMAL])
	assert_eq(remote.avatar.effect_options, changed, "the broadcast reaches the remote's avatar")
	assert_eq(EffectOptions.get_from_look(remote.look), changed, "and its look")
	assert_eq(client.field.player.effect_options, EffectOptions.ALL_ON, "nobody else's flags change")
	# A character that enters with flags off shows them at once.
	var eve: ClientSession = client.harness.server.connect_client(
		ServerHarness.make_stats("Eve"),
		[] as Array[int],
		{ } as Dictionary[int, int],
	)
	eve.local = true
	eve.character.quests.ex[EffectOptions.RECORD] = EffectOptions.to_record(
		_options([EffectOptions.Flag.WP_JUMP, EffectOptions.Flag.CAPE])
	)
	eve.send_to_server(TransferPackets.enter_field(ServerHarness.HENESYS, client.player_spot()))
	client.step(3)
	await wait_process_frames(1)
	var late: RemoteCharacter = client.field.remote_characters.get(eve.character.id)
	assert_not_null(late)
	if late != null:
		assert_eq(late.avatar.effect_options, _options([EffectOptions.Flag.WP_JUMP, EffectOptions.Flag.CAPE]))
	# Back to all on.
	bob.send_to_server(UserPackets.effect_options_change([1, 1, 1, 1, 1]))
	client.step(3)
	assert_eq(remote.avatar.effect_options, EffectOptions.ALL_ON)
	assert_false(remote.look.any(EffectOptions.is_look_entry))


## A palette's dye reaches the worn item's own effect: the look carries the effect's dye beside the item's, the
## character takes both, and its effect layer draws in the effect's. The character dresses itself rather than
## going through Avatar.wear, which is where the effect's dye used to be dropped.
func test_a_dyed_item_dyes_its_effect_on_the_worn_character() -> void:
	await client.start("Dyer", ServerHarness.HENESYS)
	client.step(5)
	var session: ClientSession = client.own_session()
	var slot: int = -EquipSlots.get_slot(TANIA_CLOAK)
	var dye: Dictionary = { "range": 0, "tone": 238, "chroma": 80, "brightness": 48, Dye.FLAGS_KEY: Dye.FLAG_ITEM }
	var effect: Dictionary = dye.duplicate()
	effect[Dye.FLAGS_KEY] = Dye.FLAG_ITEM_EFFECT
	var worn: Array = [TANIA_CLOAK, 1, { Dye.DATA_KEY: dye, Dye.EFFECT_KEY: effect }]
	session.character.inventory.tabs[ItemData.Tab.DECO][slot] = worn
	session.send_to_client(InventoryPackets.inventory_operation(ItemData.Tab.DECO, { slot: worn }, true))
	client.step(5)
	await wait_process_frames(2)
	var player: Player = client.field.player
	assert_eq(player.avatar.dyes.get(TANIA_CLOAK), dye, "the cape takes its own dye")
	assert_eq(player.avatar.effect_dyes.get(TANIA_CLOAK), effect, "and its effect takes the effect's")
	var layer: ItemEffectLayer = null
	for child: Node in player.get_children():
		if child is ItemEffectLayer and (child as ItemEffectLayer).item_id == TANIA_CLOAK:
			layer = child
	assert_not_null(layer, "the wings are drawn")
	assert_eq(layer.get(&"_dye"), effect, "in the effect's color")
