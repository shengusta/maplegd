## The Cash Shop (server/server_cash_shop.gd, server/server_crates.gd;
## login-and-channels.md "Cash Shop"): entering and leaving, Maple Points,
## buying (refusals, packages, per-account limits, cooldowns), the locker and
## the inventory, deleting, expiry over ticks, and Mystery Fashion Crates.
## Only commodities without a sale window are used (the others end by date).
extends "res://test/fixtures/cw_test.gd"

const Social = preload("res://test/integration/social/social_helpers.gd")
const Harness = preload("res://test/fixtures/server_harness.gd")
const EVENT: int = Packet.CASH_SHOP_EVENT
## A weather effect (5120001): 300 points, permanent.
const WEATHER_SN: int = 130300000
const WEATHER_ID: int = 5120001
## A Safety Charm for 90 days: 800 points.
const CHARM_SN: int = 130000003
## Brown Kitty: 3500 points.
const PET_SN: int = 160000000
## A package of 5 (Limit 3, LimitMax 1). CW v2.0.0 took it off sale; [method before_each] puts it back.
const PACKAGE_SN: int = 170000000
## A package of 5 limited per world (Limit 4, LimitMax 1, counted in QuestEx 510013).
const WORLD_PACKAGE_SN: int = 170000024
const WORLD_PACKAGE_RECORD: int = 510013
## A package with a 720-hour cooldown kept in QuestEx 510005.
const COOLDOWN_SN: int = 170000012
const CRATE: int = 5222000
## The plain crate's pieces are swapped every two weeks, so the draws are held to one list.
const CRATE_DATE: String = "2026-10-21"
const CASH: int = ItemData.Tab.CASH
const DECO: int = ItemData.Tab.DECO

var harness: Harness
var shopper: ClientSession
var other: ClientSession


func before_each() -> void:
	CashShopData.get_catalog().commodities[PACKAGE_SN]["OnSale"] = 1
	harness = Harness.new()
	var joined: Array[ClientSession] = Social.join_all(harness, ["Shopper", "Other"])
	shopper = joined[0]
	other = joined[1]


func after_each() -> void:
	CashShopData.get_catalog().commodities[PACKAGE_SN]["OnSale"] = 0
	# The crate draws use the global generator.
	randomize()
	# Back to the newest crate lists, the default a server starts with.
	Crates.set_date("")


func act(action: int, extra: Dictionary = { }) -> Array[Dictionary]:
	harness.send(shopper, CashShopPackets.cash_shop(action, extra))
	return harness.step(shopper)


func enter(points: int = 0) -> Array[Dictionary]:
	ServerCashShop.set_points(harness.server, shopper, points)
	return act(CashShopRules.Action.ENTER)


func buy(sn: int) -> Array[Dictionary]:
	return act(CashShopRules.Action.BUY, { "sn": sn })


func shop_events(messages: Array[Dictionary], action: int) -> Array[Dictionary]:
	return Social.events(messages, EVENT, action)


func failure(messages: Array[Dictionary]) -> int:
	return int(Social.event(messages, EVENT, CashShopRules.Event.BUY_FAILED).get("reason", -1))


func locker() -> Array:
	return ServerCashShop.get_locker(shopper)


func test_entering_leaves_the_field_and_sends_the_stage() -> void:
	var replies: Array[Dictionary] = enter(1000)
	assert_true(shopper.in_cash_shop)
	assert_false(shopper in harness.server.get_field(Harness.HENESYS).sessions)
	var stage: Dictionary = shop_events(replies, CashShopRules.Event.STAGE)[0]
	assert_eq(stage["stats"], shopper.character.stats.to_data())
	assert_eq(stage["crates"], ServerCashShop.get_crate_lists())
	assert_eq(stage["style_pools"], ServerCashShop.get_style_pools())
	assert_eq(
		shop_events(replies, CashShopRules.Event.BALANCE),
		[CashShopPackets.cash_shop_event(CashShopRules.Event.BALANCE, { "points": 1000 })],
	)
	assert_eq(
		shop_events(replies, CashShopRules.Event.LOCKER),
		[CashShopPackets.cash_shop_event(CashShopRules.Event.LOCKER, { "records": [] })],
	)
	assert_eq(Harness.with_op(Harness.take(other), Packet.USER_LEAVE), [UserPackets.user_leave(shopper.character.id)])


func test_entering_is_refused_with_unspent_ap_dead_or_inside() -> void:
	var refused: Array[Dictionary] = [CashShopPackets.cash_shop_event(CashShopRules.Event.REFUSED, { "reason": 2 })]
	shopper.character.stats.ap = 1
	assert_eq(act(CashShopRules.Action.ENTER), refused, "unspent AP")
	shopper.character.stats.ap = 0
	shopper.character.stats.hp = 0
	assert_eq(act(CashShopRules.Action.ENTER), refused, "dead")
	shopper.character.stats.hp = 50
	act(CashShopRules.Action.ENTER)
	assert_eq(act(CashShopRules.Action.ENTER), refused, "already inside")


func test_entering_ends_a_trade() -> void:
	harness.send(other, TradePackets.trade(TradePackets.INVITE, { "character_id": shopper.character.id }))
	harness.tick()
	harness.send(shopper, TradePackets.trade(TradePackets.ACCEPT, { "trade_id": 1 }))
	Social.drain(harness, [shopper, other])
	enter()
	assert_false(harness.server.trades.is_trading(shopper))
	var to_other: Dictionary = Social.event(Harness.take(other), Packet.TRADE_EVENT, TradePackets.EVENT_RESULT)
	assert_eq(int(to_other["result"]), TradePackets.RESULT_MOVED)


func test_leaving_sends_the_character_back_to_its_map() -> void:
	enter()
	var replies: Array[Dictionary] = act(CashShopRules.Action.LEAVE)
	assert_false(shopper.in_cash_shop)
	var spawn: PortalData = ServerField.find_nearest_spawn(
		Assets.map(Harness.HENESYS),
		Vector2i(shopper.character.x, shopper.character.y),
	)
	assert_not_null(spawn, "Henesys has spawn points")
	assert_eq(replies, [TransferPackets.set_field(Harness.HENESYS, "", spawn.id)])
	assert_eq(act(CashShopRules.Action.LEAVE), [] as Array[Dictionary], "only from inside")
	# Back in the map, no welcome line: that is a login's.
	shopper.send_to_server(TransferPackets.enter_field(Harness.HENESYS))
	harness.tick()
	assert_eq(Harness.with_op(Harness.take(shopper), Packet.CHAT_LINE), [] as Array[Dictionary], "no welcome line")


## The way back lands on the spawn point nearest to where the character stood, not the map's first one.
func test_leaving_lands_on_the_nearest_spawn_point() -> void:
	var spawns: Array[PortalData] = []
	for portal: PortalData in Assets.map(Harness.HENESYS).portals:
		if portal.type == PortalList.Type.SPAWN:
			spawns.append(portal)
	assert_gt(spawns.size(), 1, "precondition: Henesys has more than one spawn point")
	var far: PortalData = spawns[-1]
	shopper.character.x = far.x + 5
	shopper.character.y = far.y
	enter()
	var reply: Dictionary = act(CashShopRules.Action.LEAVE)[0]
	assert_eq(int(reply["portal_id"]), far.id, "the one it stood by")
	assert_ne(far.id, spawns[0].id, "and not the map's first")


func test_points_never_go_negative() -> void:
	ServerCashShop.set_points(harness.server, shopper, -50)
	assert_eq(ServerCashShop.get_points(shopper), 0)
	assert_eq(
		act(CashShopRules.Action.BALANCE),
		[CashShopPackets.cash_shop_event(CashShopRules.Event.BALANCE, { "points": 0 })],
	)


func test_buying_takes_the_price_and_fills_the_locker() -> void:
	enter(1000)
	var replies: Array[Dictionary] = buy(WEATHER_SN)
	assert_eq(ServerCashShop.get_points(shopper), 700)
	var bought: Dictionary = shop_events(replies, CashShopRules.Event.BOUGHT)[0]
	assert_eq(int(bought["sn"]), WEATHER_SN)
	var record: Dictionary = bought["records"][0]
	assert_eq(int(record["item_id"]), WEATHER_ID)
	assert_eq(int(record["count"]), 1)
	assert_eq(int(record["expire"]), 0)
	assert_eq(record["data"], { })
	assert_eq(locker().size(), 1)
	assert_eq(shop_events(replies, CashShopRules.Event.BALANCE)[0]["points"], 700)


func test_a_period_sets_the_expiry_in_days() -> void:
	enter(1000)
	var before: int = int(Time.get_unix_time_from_system() * 1000.0)
	var record: Dictionary = shop_events(buy(CHARM_SN), CashShopRules.Event.BOUGHT)[0]["records"][0]
	var days: int = 90
	assert_between(
		int(record["expire"]) - before,
		days * ServerCashShop.DAY_MS - 5000,
		days * ServerCashShop.DAY_MS + 5000,
	)


func test_a_bought_pet_comes_with_its_record() -> void:
	enter(5000)
	var record: Dictionary = shop_events(buy(PET_SN), CashShopRules.Event.BOUGHT)[0]["records"][0]
	assert_eq(str(record["data"]["name"]), "Brown Kitty")
	assert_eq(int(record["data"]["level"]), 1)


func test_buy_refusals_keep_the_points() -> void:
	enter(100)
	assert_eq(failure(buy(WEATHER_SN)), ServerCashShop.NOT_ENOUGH)
	assert_eq(failure(buy(123)), ServerCashShop.NOT_SOLD)
	# Off sale (package contents are sold only in their package).
	assert_eq(failure(buy(170000001)), ServerCashShop.NOT_SOLD)
	assert_eq(ServerCashShop.get_points(shopper), 100)
	act(CashShopRules.Action.LEAVE)
	assert_eq(failure(buy(WEATHER_SN)), ServerCashShop.NOT_SOLD, "outside the shop")


func test_a_full_locker_refuses() -> void:
	enter(1000)
	for index: int in ServerCashShop.LOCKER_SIZE:
		locker().append({ "serial": index + 1, "item_id": WEATHER_ID, "sn": 0, "count": 1, "expire": 0, "data": { } })
	assert_eq(failure(buy(WEATHER_SN)), ServerCashShop.LOCKER_FULL)


func test_a_package_fills_the_locker_once_per_account() -> void:
	enter(30000)
	var replies: Array[Dictionary] = buy(PACKAGE_SN)
	assert_eq((shop_events(replies, CashShopRules.Event.BOUGHT)[0]["records"] as Array).size(), 5)
	assert_eq(locker().size(), 5)
	assert_eq(ServerCashShop.get_points(shopper), 30000 - 9900)
	assert_eq(failure(buy(PACKAGE_SN)), ServerCashShop.LIMIT_EXCEEDED)
	assert_eq(
		act(CashShopRules.Action.BOUGHT_COUNT, { "sn": PACKAGE_SN }),
		[CashShopPackets.cash_shop_event(CashShopRules.Event.BOUGHT_COUNT, { "sn": PACKAGE_SN, "bought": 1 })],
	)


## A Limit 4 package counts in its world record (QuestEx 510013), which the account keeps for its other characters.
func test_a_world_limited_package_counts_in_its_record() -> void:
	enter(30000)
	var replies: Array[Dictionary] = buy(WORLD_PACKAGE_SN)
	assert_eq((shop_events(replies, CashShopRules.Event.BOUGHT)[0]["records"] as Array).size(), 5)
	assert_eq(shopper.character.quests.ex.get(WORLD_PACKAGE_RECORD), "count=1")
	assert_eq(Harness.first_op(replies, Packet.QUEST_EX)["value"], "count=1")
	assert_eq(shopper.account_data[ServerCashShop.WORLD_RECORDS_KEY], { str(WORLD_PACKAGE_RECORD): "count=1" })
	assert_eq(failure(buy(WORLD_PACKAGE_SN)), ServerCashShop.LIMIT_EXCEEDED)
	var commodity: Dictionary = CashShopData.get_catalog().commodities[WORLD_PACKAGE_SN]
	assert_eq(CashShopRules.get_limit_kind(commodity), CashShopRules.LimitKind.WORLD)
	assert_eq(CashShopRules.get_record_left(shopper.character.quests.ex, commodity), 0)
	assert_eq(CashShopRules.get_record_left({ }, commodity), 1)


func test_an_unlimited_commodity_has_no_count() -> void:
	assert_eq(
		act(CashShopRules.Action.BOUGHT_COUNT, { "sn": WEATHER_SN }),
		[CashShopPackets.cash_shop_event(CashShopRules.Event.BOUGHT_COUNT, { "sn": WEATHER_SN, "bought": 0 })],
	)


func test_a_cooldown_commodity_waits_its_hours() -> void:
	enter(30000)
	var replies: Array[Dictionary] = buy(COOLDOWN_SN)
	var record: Dictionary = Harness.first_op(replies, Packet.QUEST_EX)
	assert_eq(int(record["quest_id"]), 510005)
	assert_true(str(record["value"]).begins_with("lastBuy="))
	assert_eq(failure(buy(COOLDOWN_SN)), ServerCashShop.NOT_NOW)


func test_cooldown_hours_are_compared_in_seconds() -> void:
	var commodity: Dictionary = { "cooldown": 2, "cooldownQuestID": 9 }
	var ex: Dictionary = { 9: "lastBuy=1000" }
	assert_true(CashShopRules.is_cooling_down(ex, commodity, 1000 + 7199))
	assert_false(CashShopRules.is_cooling_down(ex, commodity, 1000 + 7200))
	assert_false(CashShopRules.is_cooling_down({ }, commodity, 0))
	assert_false(CashShopRules.is_cooling_down(ex, { }, 0))


func test_a_locker_record_moves_to_a_free_inventory_slot() -> void:
	enter(1000)
	buy(WEATHER_SN)
	var serial: int = int(locker()[0]["serial"])
	var replies: Array[Dictionary] = act(CashShopRules.Action.TO_INVENTORY, { "serial": serial, "slot": 3 })
	assert_eq(shopper.character.inventory.tabs[CASH][3], [WEATHER_ID, 1])
	assert_eq(locker(), [])
	assert_eq(
		shop_events(replies, CashShopRules.Event.TO_INVENTORY),
		[
			CashShopPackets.cash_shop_event(
				CashShopRules.Event.TO_INVENTORY,
				{ "serial": serial, "tab": CASH, "slot": 3 },
			)
		],
	)


func test_moving_to_a_taken_slot_or_outside_fails() -> void:
	enter(1000)
	buy(WEATHER_SN)
	var serial: int = int(locker()[0]["serial"])
	Social.give(shopper, WEATHER_ID)
	var failed: Array[Dictionary] = [CashShopPackets.cash_shop_event(CashShopRules.Event.MOVE_FAILED, { })]
	assert_eq(act(CashShopRules.Action.TO_INVENTORY, { "serial": serial, "slot": 1 }), failed)
	assert_eq(act(CashShopRules.Action.TO_INVENTORY, { "serial": serial, "slot": 0 }), failed)
	assert_eq(act(CashShopRules.Action.TO_INVENTORY, { "serial": 1, "slot": 2 }), failed, "unknown serial")
	assert_eq(locker().size(), 1)


func test_an_expiring_record_carries_its_expiry_into_the_inventory() -> void:
	enter(1000)
	buy(CHARM_SN)
	var record: Dictionary = locker()[0]
	act(CashShopRules.Action.TO_INVENTORY, { "serial": int(record["serial"]), "slot": 1 })
	var entry: Array = shopper.character.inventory.tabs[CASH][1]
	assert_eq(entry[2], { "expire": int(record["expire"]) })


func test_cash_items_go_back_to_the_locker() -> void:
	var slot: int = Social.give(shopper, WEATHER_ID, 2)
	enter()
	var replies: Array[Dictionary] = act(CashShopRules.Action.TO_LOCKER, { "tab": CASH, "slot": slot })
	assert_false(shopper.character.inventory.has(WEATHER_ID))
	var record: Dictionary = shop_events(replies, CashShopRules.Event.TO_LOCKER)[0]["record"]
	assert_eq(int(record["item_id"]), WEATHER_ID)
	assert_eq(int(record["count"]), 2)
	assert_eq(int(record["sn"]), 0)
	assert_eq(locker().size(), 1)


func test_only_cash_and_deco_items_go_to_the_locker() -> void:
	var slot: int = Social.give(shopper, Social.SNAIL_SHELL)
	enter()
	assert_eq(
		act(CashShopRules.Action.TO_LOCKER, { "tab": ItemData.Tab.ETC, "slot": slot }),
		[CashShopPackets.cash_shop_event(CashShopRules.Event.MOVE_FAILED, { })],
	)


func test_the_summoned_pet_stays_out_of_the_locker() -> void:
	var slot: int = Social.give(shopper, 5000000)
	shopper.character.pet_slot = slot
	enter()
	assert_eq(
		act(CashShopRules.Action.TO_LOCKER, { "tab": CASH, "slot": slot }),
		[CashShopPackets.cash_shop_event(CashShopRules.Event.MOVE_FAILED, { })],
	)


func test_deleting_a_record() -> void:
	enter(1000)
	buy(WEATHER_SN)
	var serial: int = int(locker()[0]["serial"])
	assert_eq(
		act(CashShopRules.Action.DELETE, { "serial": serial }),
		[CashShopPackets.cash_shop_event(CashShopRules.Event.DELETED, { "serial": serial })],
	)
	assert_eq(locker(), [])
	assert_eq(ServerCashShop.get_points(shopper), 700, "no refund")


func test_expired_inventory_items_are_deleted_on_a_tick() -> void:
	shopper.character.inventory.tabs[CASH][4] = [WEATHER_ID, 1, { "expire": 1 }]
	harness.tick(ServerCashShop.EXPIRY_CHECK_MS)
	var replies: Array[Dictionary] = Harness.take(shopper)
	assert_false(shopper.character.inventory.tabs[CASH].has(4))
	assert_eq(
		shop_events(replies, CashShopRules.Event.EXPIRED),
		[CashShopPackets.cash_shop_event(CashShopRules.Event.EXPIRED, { "item_id": WEATHER_ID, "in_shop": false })],
	)


func test_expired_locker_records_are_deleted_but_pets_stay() -> void:
	locker().append({ "serial": 7, "item_id": WEATHER_ID, "sn": 0, "count": 1, "expire": 1, "data": { } })
	locker().append({ "serial": 8, "item_id": 5000000, "sn": 0, "count": 1, "expire": 1, "data": { } })
	harness.tick(ServerCashShop.EXPIRY_CHECK_MS)
	assert_eq(locker().size(), 1)
	assert_eq(int(locker()[0]["serial"]), 8)


func test_crate_lists_and_picks() -> void:
	Crates.set_date(CRATE_DATE)
	var lists: Dictionary = ServerCashShop.get_crate_lists()
	assert_eq(
		lists.keys(),
		[5222000, 5222001, 5222002, 5222003, 5222004, 5222100],
		"the plain, Founder's, Halloween, Black Friday, Holiday and Aurora crates",
	)
	assert_eq((lists[CRATE]["male"] as Array).size(), 50)
	assert_true(Crates.is_crate(CRATE))
	assert_false(Crates.is_crate(WEATHER_ID))
	var random := RandomNumberGenerator.new()
	random.seed = 99
	var picks: Array = []
	for draw: int in 20:
		var pick: Dictionary = ServerCrates.pick_item(CRATE, 0, random)
		assert_true(int(pick["item_id"]) in lists[CRATE]["male"])
		picks.append(pick)
	assert_snapshot("social/crate_picks_seed_99", picks)


## The plain crate is restocked every two weeks and every list is kept, so a server can be held to a date; with
## none, each crate is stocked with its newest list. The crates that never rotate ignore the date.
func test_the_crates_are_stocked_for_a_date() -> void:
	var dates: Array[String] = ["2026-10-21", "2026-11-04", "2026-11-18", "2026-12-02"]
	var first: Array[int] = []
	for date: String in dates:
		Crates.set_date(date)
		first.append(int((Crates.get_crates()[CRATE] as Array)[0]["item_id"]))
		assert_eq((Crates.get_crates()[Crates.AURORA_CRATE] as Array).size(), 26, "the Aurora crate never rotates")
	assert_eq(first.size(), first.duplicate().size(), "a list for every date")
	for item_id: int in first:
		assert_eq(first.count(item_id), 1, "each date has its own list")
	Crates.set_date("2026-10-28")
	assert_eq(int((Crates.get_crates()[CRATE] as Array)[0]["item_id"]), first[0], "the list on sale that day")
	Crates.set_date("2020-01-01")
	assert_eq(int((Crates.get_crates()[CRATE] as Array)[0]["item_id"]), first[0], "before them all, the oldest")
	Crates.set_date("")
	assert_eq(int((Crates.get_crates()[CRATE] as Array)[0]["item_id"]), first[-1], "no date, the newest")


func test_the_lowest_rate_items_are_the_advanced_tier() -> void:
	# The crate's lowest rate is 1.0.
	Crates.set_date(CRATE_DATE)
	var entries: Array = Crates.get_crates()[CRATE]
	var counts: Dictionary = { 0: 0, 1: 0 }
	var random := RandomNumberGenerator.new()
	random.seed = 5
	for draw: int in 200:
		var pick: Dictionary = ServerCrates.pick_item(CRATE, 1, random)
		counts[int(pick["tier"])] += 1
		var rate: float = 0.0
		for entry: Dictionary in entries:
			if int(entry["item_id"]) == int(pick["item_id"]):
				rate = float(entry["rate"])
		assert_eq(int(pick["tier"]), 1 if rate <= 1.0 else 0)
	assert_gt(counts[0], 0)
	assert_gt(counts[1], 0)


func test_opening_crates_in_the_field_gives_exchangeable_deco_items() -> void:
	seed(4321)
	var slot: int = Social.give(shopper, CRATE, 3)
	var replies: Array[Dictionary] = act(CashShopRules.Action.OPEN_CRATE, { "slot": slot, "count": 2 })
	assert_eq(shopper.character.inventory.count_item(CRATE), 1)
	var result: Dictionary = shop_events(replies, CashShopRules.Event.CRATE_RESULT)[0]
	assert_eq(int(result["crate_id"]), CRATE)
	assert_eq(int(result["left"]), 1)
	assert_eq((result["items"] as Array).size(), 2)
	var deco: Array = shopper.character.inventory.tabs[DECO].values()
	assert_eq(deco.size(), 2)
	for entry: Array in deco:
		assert_true(bool(entry[2][Crates.EXCHANGEABLE_KEY]))


## Only the Aurora crate's prizes carry the Aurora badge; the other crates' (dyeable too) don't.
func test_only_aurora_crate_prizes_show_the_aurora_badge() -> void:
	seed(4321)
	var plain: int = Social.give(shopper, CRATE, 1)
	act(CashShopRules.Action.OPEN_CRATE, { "slot": plain, "count": 1 })
	var aurora: int = Social.give(shopper, Crates.AURORA_CRATE, 1)
	act(CashShopRules.Action.OPEN_CRATE, { "slot": aurora, "count": 1 })
	var badges: Array = shopper.character.inventory.tabs[DECO].keys().map(
		func(slot: Variant) -> bool:
			var entry: Array = shopper.character.inventory.tabs[DECO][slot]
			return ItemSlot.has_aurora_badge(int(entry[0]), entry[2]),
	)
	badges.sort()
	assert_eq(badges, [false, true], "the plain crate's prize has none, the Aurora crate's has it")


func test_draw_all_is_capped_at_five() -> void:
	seed(4321)
	var slot: int = Social.give(shopper, CRATE, 9)
	var replies: Array[Dictionary] = act(CashShopRules.Action.OPEN_CRATE, { "slot": slot, "count": 9 })
	assert_eq((shop_events(replies, CashShopRules.Event.CRATE_RESULT)[0]["items"] as Array).size(), 5)
	assert_eq(shopper.character.inventory.count_item(CRATE), 4)


func test_crate_refusals() -> void:
	var slot: int = Social.give(shopper, CRATE, 1)
	var not_crate: Array[Dictionary] = [
		CashShopPackets.cash_shop_event(CashShopRules.Event.CRATE_FAILED, { "reason": Crates.NOT_A_CRATE }),
	]
	assert_eq(act(CashShopRules.Action.OPEN_CRATE, { "slot": slot, "count": 2 }), not_crate, "only one")
	assert_eq(act(CashShopRules.Action.OPEN_CRATE, { "slot": slot + 1, "count": 1 }), not_crate, "empty slot")
	Social.fill_tab(shopper, DECO, 1002000)
	assert_eq(
		act(CashShopRules.Action.OPEN_CRATE, { "slot": slot, "count": 1 }),
		[CashShopPackets.cash_shop_event(CashShopRules.Event.CRATE_FAILED, { "reason": Crates.NO_ROOM, "count": 1 })],
	)
	assert_eq(shopper.character.inventory.count_item(CRATE), 1)


func test_crates_open_in_the_locker_inside_the_shop() -> void:
	seed(4321)
	enter()
	locker().append({ "serial": 11, "item_id": CRATE, "sn": 0, "count": 2, "expire": 0, "data": { } })
	var replies: Array[Dictionary] = act(CashShopRules.Action.OPEN_CRATE, { "serial": 11, "count": 1 })
	var result: Dictionary = shop_events(replies, CashShopRules.Event.CRATE_RESULT)[0]
	assert_eq(int(result["left"]), 1)
	assert_eq(locker().size(), 2)
	assert_true(bool(locker()[1]["data"][Crates.EXCHANGEABLE_KEY]))
	# A field slot doesn't open inside the shop.
	var slot: int = Social.give(shopper, CRATE, 1)
	var failed: Dictionary = { "reason": Crates.NOT_A_CRATE }
	assert_eq(
		act(CashShopRules.Action.OPEN_CRATE, { "slot": slot, "count": 1 }),
		[CashShopPackets.cash_shop_event(CashShopRules.Event.CRATE_FAILED, failed)],
	)
