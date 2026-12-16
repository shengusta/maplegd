## ItemData helpers on real CW items: tabs (Decoration for cash equips),
## stack sizes, prices and sell prices, rechargeables, chairs, potions,
## pet potions, morph items, sellable / one-of-a-kind, return scrolls,
## inventory icons.
extends "res://test/fixtures/cw_test.gd"

const RED_POTION: int = 2000000
const BLUE_POTION: int = 2000003
const SUBI: int = 2070000
const NEAREST_TOWN_SCROLL: int = 2030000
const LITH_SCROLL: int = 2030001
const RELAXER: int = 3010000
const SHELLPIECE: int = 4000000
const SNAIL_SHELL: int = 2210000
const HAIR_COUPON: int = 5150000
const CASH_HAT: int = 1007002
## A cash weapon the client draws from a raw icon alone: its data carries no "icon" of its own.
const GUITAR: int = 1702060
const HENESYS: int = 10001000
const HUNTING_GROUND: int = 10001010
const LITH_HARBOR: int = 10000000
const AMHERST_FIELD: int = 1000


func test_tabs() -> void:
	assert_eq(ItemData.get_tab(1302000), ItemData.Tab.EQUIP)
	assert_eq(ItemData.get_tab(CASH_HAT), ItemData.Tab.DECO, "cash equips go to Decoration")
	assert_eq(ItemData.get_tab(1302000, true), ItemData.Tab.DECO)
	assert_eq(ItemData.get_tab(RED_POTION), ItemData.Tab.USE)
	assert_eq(ItemData.get_tab(RELAXER), ItemData.Tab.SETUP)
	assert_eq(ItemData.get_tab(SHELLPIECE), ItemData.Tab.ETC)
	assert_eq(ItemData.get_tab(HAIR_COUPON), ItemData.Tab.CASH)
	assert_eq(ItemData.get_tab(HAIR_COUPON, true), ItemData.Tab.CASH, "only equips move")
	assert_eq(ItemData.get_tab(9100000), ItemData.Tab.CASH, "clamped")


func test_slot_max() -> void:
	assert_eq(Assets.item(RED_POTION).get_slot_max(), ItemData.DEFAULT_SLOT_MAX)
	assert_eq(Assets.item(SUBI).get_slot_max(), 500)
	assert_eq(Assets.item(SHELLPIECE).get_slot_max(), 200)
	assert_eq(Assets.item(1302000).get_slot_max(), 1, "equips never stack")


func test_prices_and_sell_prices() -> void:
	var potion: ItemData = Assets.item(RED_POTION)
	assert_eq(potion.get_price(), 5)
	assert_eq(potion.get_sell_price(30), 150)
	var subi: ItemData = Assets.item(SUBI)
	assert_true(ItemData.is_rechargeable(SUBI))
	assert_false(ItemData.is_rechargeable(RED_POTION))
	assert_true(ItemData.is_rechargeable(2330000))
	assert_almost_eq(subi.get_unit_price(), 0.5, 0.000001)
	# price + ceil(quantity x unitPrice)
	assert_eq(subi.get_sell_price(500), 250 + 250)
	assert_eq(subi.get_sell_price(7), 250 + 4)


func test_chairs() -> void:
	assert_true(ItemData.is_chair(RELAXER))
	assert_false(ItemData.is_chair(3020000))
	assert_false(ItemData.is_chair(RED_POTION))


func test_restores_hp_or_mp() -> void:
	assert_true(Assets.item(RED_POTION).restores_hp_or_mp())
	assert_true(Assets.item(BLUE_POTION).restores_hp_or_mp())
	assert_false(Assets.item(SUBI).restores_hp_or_mp())
	var rate := ItemData.new()
	rate.spec = { "hpR": 50 }
	assert_true(rate.restores_hp_or_mp())


func test_pet_potions() -> void:
	assert_true(Assets.item(RED_POTION).fits_pet_potion(false))
	assert_false(Assets.item(RED_POTION).fits_pet_potion(true))
	assert_true(Assets.item(BLUE_POTION).fits_pet_potion(true))
	assert_false(Assets.item(SNAIL_SHELL).fits_pet_potion(false), "morph items never")
	var mixed := ItemData.new()
	mixed.id = 2000099
	mixed.spec = { "hp": 100, "mpR": -5 }
	assert_true(mixed.fits_pet_potion(false))
	assert_false(mixed.fits_pet_potion(true), "a negative restore never")


func test_morph_items() -> void:
	assert_true(ItemData.is_morph_item(Assets.item(SNAIL_SHELL)), "221xxxx")
	assert_false(ItemData.is_morph_item(Assets.item(RED_POTION)))
	var flagged := ItemData.new()
	flagged.id = 2022999
	flagged.info = { "morphItem": 1 }
	assert_true(ItemData.is_morph_item(flagged))


func test_sellable_and_one_of_a_kind() -> void:
	assert_true(ItemData.is_sellable(RED_POTION))
	assert_false(ItemData.is_sellable(SHELLPIECE), "quest item")
	assert_false(ItemData.is_sellable(RELAXER), "notSale")
	assert_false(ItemData.is_sellable(HAIR_COUPON), "cash")
	assert_true(ItemData.is_one_of_a_kind(1002180))
	assert_false(ItemData.is_one_of_a_kind(RED_POTION))


func test_continents() -> void:
	assert_eq(ItemData.get_continent(HENESYS), 1)
	assert_eq(ItemData.get_continent(AMHERST_FIELD), 0)
	assert_eq(ItemData.get_continent(90000000), -1, "area 9")
	assert_eq(ItemData.get_continent(200090000), -1, "ships")


func test_return_scrolls() -> void:
	var nearest: ItemData = Assets.item(NEAREST_TOWN_SCROLL)
	var lith: ItemData = Assets.item(LITH_SCROLL)
	var henesys: MapInfoData = Assets.map(HENESYS).info
	var hunting: MapInfoData = Assets.map(HUNTING_GROUND).info
	var amherst: MapInfoData = Assets.map(AMHERST_FIELD).info
	assert_eq(ItemData.get_scroll_target(nearest, HUNTING_GROUND, hunting), [HENESYS, ""])
	assert_eq(ItemData.get_scroll_target(nearest, HENESYS, henesys), [0, "map"], "already there")
	assert_eq(ItemData.get_scroll_target(lith, HENESYS, henesys), [LITH_HARBOR, ""])
	assert_eq(ItemData.get_scroll_target(lith, LITH_HARBOR, Assets.map(LITH_HARBOR).info), [0, "map"])
	assert_eq(ItemData.get_scroll_target(lith, AMHERST_FIELD, amherst), [0, "place"], "other continent")


func test_return_scrolls_obey_field_limits() -> void:
	var blocked := MapInfoData.new()
	blocked.field_limit = MapInfoData.FieldLimit.NO_RETURN_SCROLL
	blocked.return_map = HENESYS
	var nearest: ItemData = Assets.item(NEAREST_TOWN_SCROLL)
	var lith: ItemData = Assets.item(LITH_SCROLL)
	assert_eq(ItemData.get_scroll_target(nearest, HUNTING_GROUND, blocked), [0, "map"])
	var no_town := MapInfoData.new()
	no_town.field_limit = MapInfoData.FieldLimit.NO_TOWN_SCROLL
	no_town.return_map = HENESYS
	assert_eq(ItemData.get_scroll_target(nearest, HUNTING_GROUND, no_town), [HENESYS, ""])
	assert_eq(ItemData.get_scroll_target(lith, HUNTING_GROUND, no_town), [0, "map"])


func test_inventory_icon_prefers_regular_icon() -> void:
	var item := ItemData.new()
	var regular := SpriteData.new()
	var raw := SpriteData.new()
	item.icon = SpriteAnimationData.new()
	item.icon.frames.append(regular)
	item.icon_raw = SpriteAnimationData.new()
	item.icon_raw.frames.append(raw)
	assert_eq(item.get_inventory_icon(), regular)


func test_inventory_icon_falls_back_to_raw() -> void:
	var item := ItemData.new()
	var raw := SpriteData.new()
	item.icon_raw = SpriteAnimationData.new()
	item.icon_raw.frames.append(raw)
	assert_eq(item.get_inventory_icon(), raw)


func test_inventory_icon_falls_back_when_regular_is_empty() -> void:
	var item := ItemData.new()
	var raw := SpriteData.new()
	item.icon = SpriteAnimationData.new()
	item.icon_raw = SpriteAnimationData.new()
	item.icon_raw.frames.append(raw)
	assert_eq(item.get_inventory_icon(), raw)


func test_inventory_icon_without_frames_returns_null() -> void:
	var item := ItemData.new()
	assert_null(item.get_inventory_icon())
	item.icon = SpriteAnimationData.new()
	item.icon_raw = SpriteAnimationData.new()
	assert_null(item.get_inventory_icon())


func test_inventory_icon_stands_in_for_a_cash_weapon() -> void:
	var guitar: ItemData = Assets.item(GUITAR)
	assert_null(guitar.icon, "a cash weapon carries no icon of its own")
	assert_eq(guitar.get_inventory_icon(), guitar.icon_raw.frames[0], "so the inventory takes its raw one")
	var potion: ItemData = Assets.item(RED_POTION)
	assert_eq(potion.get_inventory_icon(), potion.icon.frames[0], "an item with both keeps its own")
