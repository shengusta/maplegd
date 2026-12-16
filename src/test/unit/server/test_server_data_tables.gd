## The server's data tables (server/data): the CW drop, shop and EXP tables (.tres), the script item
## table and the JSON lists (crafting, crates, beauty, recurring quests). Shapes, counts and some
## known rows are pinned so a reconversion or an edit shows up.
extends "res://test/fixtures/cw_test.gd"

const DROP_TABLE: String = "res://server/data/drop_table_cw.tres"
const SHOP_TABLE: String = "res://server/data/shop_table_cw.tres"
const EXP_TABLE: String = "res://server/data/exp_table_cw.tres"
const MUSHMOM_ID: int = 700000
const JSON_FILES: Array[String] = [
	"res://server/data/craft_recipes.json",
	"res://server/data/crates.json",
	"res://server/data/beauty_lists.json",
	"res://server/data/recurring_quest_groups.json",
]


func describe_drops(drops: MobDropsData) -> Dictionary:
	var items: Array = []
	for entry: DropEntryData in drops.items:
		items.append([entry.item_id, entry.chance, entry.min_count, entry.max_count, entry.is_confirmed()])
	return {
		"mob_id": drops.mob_id,
		"meso": [drops.meso_chance, drops.meso_min, drops.meso_max, drops.meso_source],
		"min_items": drops.min_items,
		"items": items,
	}


func test_drop_table_shape() -> void:
	var table := load(DROP_TABLE) as DropTableData
	assert_not_null(table)
	if table == null:
		return
	assert_false(table.source.is_empty(), "the table says where it comes from")
	var entries: int = 0
	for mob_id: int in table.mobs:
		var drops: MobDropsData = table.get_drops(mob_id)
		assert_eq(drops.mob_id, mob_id, "keyed by its own id")
		entries += drops.items.size()
		for entry: DropEntryData in drops.items:
			assert_between(entry.chance, 0.0, 1.0, "chance of %d on %d" % [entry.item_id, mob_id])
			assert_true(entry.min_count >= 1 and entry.max_count >= entry.min_count)
	for reactor_id: int in table.reactors:
		entries += table.get_reactor_drops(reactor_id).items.size()
	assert_null(table.get_drops(123456789))
	assert_null(table.get_reactor_drops(123456789))
	var mob_ids: Array = table.mobs.keys()
	mob_ids.sort()
	var reactor_ids: Array = table.reactors.keys()
	reactor_ids.sort()
	assert_snapshot("server/drop_table_shape", { "mobs": mob_ids, "reactors": reactor_ids, "entries": entries })


func test_known_drops() -> void:
	var table := load(DROP_TABLE) as DropTableData
	var tutorial: MobDropsData = table.get_drops(1)
	assert_not_null(tutorial)
	if tutorial != null:
		assert_eq(tutorial.items[0].item_id, 4000000)
		assert_eq(tutorial.items[0].chance, 1.0)
	var rows: Dictionary = { }
	for mob_id: int in [1, 2, 3, MUSHMOM_ID]:
		var drops: MobDropsData = table.get_drops(mob_id)
		rows[mob_id] = describe_drops(drops) if drops != null else { }
	assert_snapshot("server/drop_table_known_mobs", rows)


## The Circulation Desk's chain (10219-10221) asks for 20 of a book each, and the quests name the monsters that
## carry them. A quest item drops only while a quest wants it, so a row that goes missing takes the whole chain
## with it and nothing in the window says why.
func test_the_circulation_desk_books_are_on_the_monsters_their_quests_name() -> void:
	var table := load(DROP_TABLE) as DropTableData
	# quest -> its book, and the two monsters its own text points at.
	var chain: Dictionary = {
		10219: [4031152, [35, 23]],
		10220: [4031153, [32, 31]],
		10221: [4031154, [30, 29]],
	}
	for quest_id: int in chain:
		var item_id: int = int((chain[quest_id] as Array)[0])
		var quest: QuestData = Assets.quest(quest_id)
		assert_not_null(quest, "quest %d" % quest_id)
		var wanted: int = 0
		for entry: Dictionary in QuestData.get_entries(quest.complete_check, "item"):
			if int(entry.get("id", 0)) == item_id:
				wanted = int(entry.get("count", 0))
		assert_gt(wanted, 0, "quest %d asks for item %d" % [quest_id, item_id])
		for mob_id: int in ((chain[quest_id] as Array)[1] as Array):
			var drops: MobDropsData = table.get_drops(mob_id)
			assert_not_null(drops, "mob %d has a drop row" % mob_id)
			var carries: bool = false
			for entry: DropEntryData in (drops.items if drops != null else [] as Array[DropEntryData]):
				carries = carries or (entry.item_id == item_id and entry.chance > 0.0)
			assert_true(carries, "mob %d carries item %d" % [mob_id, item_id])


func test_shop_table_shape() -> void:
	var table := load(SHOP_TABLE) as ShopTableData
	assert_not_null(table)
	if table == null:
		return
	assert_false(table.source.is_empty())
	var summary: Dictionary = { }
	var npc_ids: Array = table.shops.keys()
	npc_ids.sort()
	for npc_id: int in npc_ids:
		assert_true(table.has_shop(npc_id))
		var rows: Array = []
		for row: ShopItemData in table.get_goods(npc_id):
			assert_gt(row.item_id, 0)
			assert_true(row.price >= 0, "price of %d at %d" % [row.item_id, npc_id])
			rows.append([row.item_id, row.price, row.citizen_grade])
		summary[npc_id] = rows
	assert_false(table.has_shop(123456789))
	assert_eq(table.get_goods(123456789), [])
	assert_eq(summary[16][0], [1040001, 50, 0], "shop 16's first row")
	assert_snapshot("server/shop_table", summary)


func test_shop_table_is_what_server_shops_loads() -> void:
	assert_eq(ShopTableData.PATH, SHOP_TABLE)
	assert_eq(GameServer.DROP_TABLE_PATH, DROP_TABLE)
	assert_eq(ExpTableData.PATH, EXP_TABLE)


func test_exp_table() -> void:
	var table := load(EXP_TABLE) as ExpTableData
	assert_not_null(table)
	if table == null:
		return
	assert_eq(table.get_exp_to_next(1), 15)
	assert_eq(table.get_exp_to_next(2), 34)
	assert_eq(table.get_exp_to_next(10), 1716)
	assert_eq(table.get_exp_to_next(0), -1)
	assert_eq(table.get_exp_to_next(table.get_max_level()), -1, "the cap has none")
	assert_eq(table.get_max_level(), table.exp_to_next.size() + 1)
	for level: int in range(1, table.get_max_level()):
		assert_gt(table.get_exp_to_next(level), 0)
	assert_snapshot("server/exp_table", Array(table.exp_to_next))


func test_script_item_table() -> void:
	var kinds: Dictionary = { }
	for item_id: int in ScriptItemTable.ITEMS:
		var kind: String = str(ScriptItemTable.ITEMS[item_id].get("kind", ""))
		assert_true(
			kind in ["give", "choose", "points", "fame", "firework", "storage", "slots", "random", "read", "journal"],
			"kind of %d" % item_id,
		)
		kinds[kind] = int(kinds.get(kind, 0)) + 1
	assert_eq(ScriptItemTable.DEFAULT_NPC, 9010000)
	assert_eq(ScriptItemTable.ITEMS[5680017], { "kind": "give", "items": [[5130000, 1, 0]] })
	assert_eq(ScriptItemTable.ITEMS[2430000]["kind"], "random")
	assert_eq(ScriptItemTable.ITEMS.size(), 93)
	assert_eq(kinds["give"], 61)
	assert_snapshot("server/script_item_kinds", kinds)
	assert_snapshot("server/script_item_table", ScriptItemTable.ITEMS)


func test_json_lists_parse() -> void:
	var shapes: Dictionary = { }
	for path: String in JSON_FILES:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		assert_true(data is Dictionary, "%s parses" % path)
		if not data is Dictionary:
			continue
		var shape: Dictionary = { }
		for key: String in data:
			var value: Variant = data[key]
			if value is Array:
				shape[key] = (value as Array).size()
			elif value is Dictionary:
				shape[key] = (value as Dictionary).size()
			else:
				shape[key] = type_string(typeof(value))
		shapes[path.get_file()] = shape
	assert_eq(shapes["craft_recipes.json"]["recipes"], 380)
	# Each crate holds its configurations, oldest first; only the plain crate is restocked, every two weeks.
	assert_eq(shapes["crates.json"].keys(), ["5222000", "5222001", "5222002", "5222003", "5222004", "5222100"])
	assert_eq(shapes["crates.json"]["5222000"], 4)
	assert_eq(shapes["crates.json"]["5222100"], 1)
	assert_snapshot("server/json_list_shapes", shapes)


## A non-boss mob's meso drop (MeowDB's estimate): floor((floor(2.1 × level) + 3) × 90-110 / 100).
func test_mob_meso_drop_follows_the_level() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var seen: Dictionary[int, bool] = { }
	for roll: int in 400:
		seen[ServerField.get_meso_drop(20, random)] = true
	var amounts: Array = seen.keys()
	amounts.sort()
	# Level 20: base 45, so 40 (45 × 90 / 100) to 49 (45 × 110 / 100).
	assert_eq(amounts.front(), 40)
	assert_eq(amounts.back(), 49)
	assert_between(ServerField.get_meso_drop(1, random), 4, 5, "level 1: base 5")
