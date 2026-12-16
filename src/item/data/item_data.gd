@tool
## An item that isn't an avatar part (Item/Consume, Etc, Install, Special): its name, info and icons.
class_name ItemData
extends Resource

## Inventory tabs, by item id / 1,000,000; Classic World adds Decoration (tab 6), which holds the cash (NX)
## equipment.
enum Tab {
	EQUIP = 1,
	USE = 2,
	SETUP = 3,
	ETC = 4,
	CASH = 5,
	DECO = 6,
}

## Item info keys that keep an item out of shops' sell panes.
const SELL_BLOCKING_KEYS: Array[String] = ["quest", "notSale", "cash", "timeLimited"]
## A family shops never take, whatever its keys (npcs.md Shops 6: 223xxxx).
const UNSELLABLE_PREFIX: int = 223
## A return scroll's "moveTo" meaning the current map's return map (items.md "Return scrolls").
const NEAREST_TOWN: int = 999999999
## The map areas' continents (Map/Map/AreaCode.img).
const AREA_CODES: String = "AreaCode"

## Stack size when the item doesn't say (Classic World's default, as v83's).
const DEFAULT_SLOT_MAX: int = 100
## Morph potions' id prefix (221xxxx).
const MORPH_PREFIX: int = 221

@export var id: int = 0
## The item's name (String/<category>.img).
@export var item_name: String = ""
## Its String description ("desc"; "\n" breaks the line, "#c…#" highlights).
@export var description: String = ""
## A weather item's message template (String/Cash.img "msg", e.g. "%s's Snowy Message: %s"), else empty.
@export var message: String = ""
## The "info" properties (e.g. "slotMax", "price"), keyed by WZ name.
@export var info: Dictionary = { }
## A consumable's "spec" properties (its effect: "hp", "mp", "hpR", "mpR", "time", …).
@export var spec: Dictionary = { }
## The inventory icon, and the icon drawn on the ground ("iconRaw"; animated for mesos).
@export var icon: SpriteAnimationData
@export var icon_raw: SpriteAnimationData
## A chair's layers ("effect", "effect2") and their {"z" (−1 behind, else in front), "pos" (0 feet, 1 head)}.
@export var effects: Array[SpriteAnimationData] = []
## Chairs are Set-up items 301xxxx.
@export var effect_settings: Array[Dictionary] = []
## A house furniture's pieces (decomp/spec/housing.md 13): "states" (state name → SpriteAnimationData; "0" is the
## default), "selector" (the toggle's state names) and "sounds", "seats" (each {"pos", "moveAction", "face", …}) and
## "dist"; empty for other items.
@export var furniture: Dictionary = { }
## A summoning sack's monsters ("mob"): [mob id, prob (percent)] each (items.md "Special consumables" 2).
@export var summons: Array[Vector2i] = []


## The inventory tab item [param item_id] goes in: cash equipment (its info "cash", or [param cash]) goes in
## [constant Tab.DECO].
static func get_tab(item_id: int, cash: bool = false) -> Tab:
	@warning_ignore("integer_division", "int_as_enum_without_cast")
	var tab: Tab = clampi(item_id / 1000000, Tab.EQUIP, Tab.CASH) as Tab
	if tab == Tab.EQUIP and not cash:
		var item: ItemData = Assets.item(item_id)
		cash = item != null and int(item.info.get("cash", 0)) != 0
	return Tab.DECO if cash and tab == Tab.EQUIP else tab


## The inventory icon, falling back to "iconRaw" for items
## that only provide the raw icon.
func get_inventory_icon() -> SpriteData:
	if icon != null and not icon.frames.is_empty():
		return icon.frames[0]
	if icon_raw != null and not icon_raw.frames.is_empty():
		return icon_raw.frames[0]
	return null


## Whether it restores HP or MP (a stat-change item).
func restores_hp_or_mp() -> bool:
	return spec.has("hp") or spec.has("mp") or spec.has("hpR") or spec.has("mpR")


## Whether it can be the pet's HP ([param mp] false) or MP potion (pets.md "HP / MP pouch" 6): a Use item restoring
## that stat ("hp" or "hpR" over 0, neither negative), not a morph item. An HP + MP potion fits both.
func fits_pet_potion(mp: bool) -> bool:
	var flat: int = int(spec.get("mp" if mp else "hp", 0))
	var rate: int = int(spec.get("mpR" if mp else "hpR", 0))
	return (
		ItemData.get_tab(id) == ItemData.Tab.USE and (flat > 0 or rate > 0)
		and flat >= 0 and rate >= 0 and not ItemData.is_morph_item(self)
	)


## How many fit in one slot.
func get_slot_max() -> int:
	return int(info.get("slotMax", DEFAULT_SLOT_MAX)) if ItemData.get_tab(id) != Tab.EQUIP else 1


## Whether [param item_id] is a rechargeable (throwing stars 207xxxx, bullets 233xxxx): recharged at shops, sold
## by unit price (decomp/spec/npcs.md "Shops" 3, "Formulas").
static func is_rechargeable(item_id: int) -> bool:
	@warning_ignore("integer_division")
	return item_id / 10000 in [207, 233]


## The item's sell price per unit (WZ "price"; 0 when it has none).
func get_price() -> int:
	return int(info.get("price", 0))


## The item's price per unit of a rechargeable stack (WZ "unitPrice").
func get_unit_price() -> float:
	return float(info.get("unitPrice", 0.0))


## What selling [param quantity] fetches (npcs.md "Formulas": price + ceil(quantity × unitPrice); normal items
## have no unit price, so it is the per-unit price times the quantity).
func get_sell_price(quantity: int) -> int:
	if ItemData.is_rechargeable(id):
		return get_price() + ceili(quantity * get_unit_price())
	return get_price() * quantity


## Where return scroll [param item] used on [param map_id] leads, or why it can't go: [target map, refusal],
## the refusal "" when allowed, else "map" (SP 182: field limit bits 5 / 8, the current map, no return map) or
## "place" (SP 2119: another continent without ignoreContinent, an unknown map). Continents: [method
## get_continent].
static func get_scroll_target(item: ItemData, map_id: int, map_info: MapInfoData) -> Array:
	var move_to: int = int(item.spec.get("moveTo", 0))
	var limit: int = map_info.field_limit if map_info != null else 0
	if limit & MapInfoData.FieldLimit.NO_RETURN_SCROLL:
		return [0, "map"]
	if move_to == NEAREST_TOWN:
		var target: int = map_info.return_map if map_info != null else NEAREST_TOWN
		if target == NEAREST_TOWN or target == map_id:
			return [0, "map"]
		return [target, ""] if Assets.has_map(target) else [0, "place"]
	if limit & MapInfoData.FieldLimit.NO_TOWN_SCROLL or move_to == map_id:
		return [0, "map"]
	var continent: int = get_continent(map_id)
	var same_continent: bool = continent >= 0 and continent == get_continent(move_to)
	if (not same_continent and int(item.info.get("ignoreContinent", 0)) == 0) or not Assets.has_map(move_to):
		return [0, "place"]
	return [move_to, ""]


## [param map_id]'s continent (items.md "Return scrolls" 2): its area (id / 10,000,000) looked up in
## Map/Map/AreaCode.img; −1 for an area missing from it, area 9 and maps 200090000–200099999 (never the same).
static func get_continent(map_id: int) -> int:
	@warning_ignore("integer_division")
	var area: int = map_id / 10000000
	var codes: UiLayoutData = Assets.ui_layout(AREA_CODES)
	if area == 9 or (map_id >= 200090000 and map_id <= 200099999) or codes == null:
		return -1
	return int(codes.get_value("%02d" % area, -1))


## Whether a shop takes [param item_id] (CW's sell filter; Phase 3 audit SHP-02, M-H): not quest items, "notSale"
## (EXP coupons, meso pouches), cash or expiring ("timeLimited") ones. The NPC's own sell-limit list isn't modeled.
static func is_sellable(item_id: int) -> bool:
	var item: ItemData = Assets.item(item_id)
	@warning_ignore("integer_division")
	if item == null or item_id / 10000 == UNSELLABLE_PREFIX:
		return false
	for key: String in SELL_BLOCKING_KEYS:
		if int(item.info.get(key, 0)) != 0:
			return false
	return true


## Whether [param item_id] is one of a kind (info "only"): it can't be bought back once sold (npcs.md 6, SP 1207).
static func is_one_of_a_kind(item_id: int) -> bool:
	var item: ItemData = Assets.item(item_id)
	return item != null and int(item.info.get("only", 0)) != 0


## Whether [param item] is a morph item: 221xxxx, or info "morphItem" (items.md "Using items" 2.3).
static func is_morph_item(item: ItemData) -> bool:
	@warning_ignore("integer_division")
	return item.id / 10000 == MORPH_PREFIX or int(item.info.get("morphItem", 0)) != 0


## Whether [param item_id] is a chair (Set-up 301xxxx).
static func is_chair(item_id: int) -> bool:
	@warning_ignore("integer_division")
	return item_id / 10000 == 301
