## Discord Rich Presence (autoload "DiscordPresence"): shows what the player is doing on their Discord profile. A
## clone-only extra, not in the client (docs/known-differences.md).
##
## The login stage calls [method set_login] as its steps change; a [Field] registers itself with [method watch_field]
## and its signals (map_loaded, stats_changed, the party's changed) mark the presence stale. The activity is
## rebuilt from the current state when it is sent: at most once per [constant MIN_SEND_INTERVAL_S] (Discord allows
## about 5 updates per 20 s), after a short settle so a burst of changes (entering a map resends every stat) goes
## out as one update.
##
## The images are the Developer Portal application's art assets ([DiscordAssets]), made by
## importer/export_discord_assets.gd. The connection itself is the vendored addons/discord_rich_presence.
class_name DiscordPresenceNode
extends Node

## The Discord application id presence is reported to (Developer Portal → the app → General Information): the
## project's own, whose art the players see. A server that wants its own name and art registers an
## application, uploads the art (importer/export_discord_assets.gd) and names its id as `[discord] app_id=` in
## client.cfg, which wins over this; an empty value there turns presence off for that client.
## source default: 1563494125100339200
const DEFAULT_APP_ID: String = "1582960441502736487"
## The player's choice: the Options Social tab's "Discord" check ([constant GameOptions.DISCORD_PRESENCE]), off by
## default (a clone addition); a change turns presence on or off at once. Off until the options are loaded.
const OPTION_KEY: StringName = GameOptions.DISCORD_PRESENCE
const MIN_SEND_INTERVAL_S: float = 4.0
const SETTLE_S: float = 0.5
const PARTY_MAX: int = 6

const LOGIN_DETAILS: String = "In the login screen"
const LOGIN_TEXT: String = "Login screen"
const CASH_SHOP_TEXT: String = "Cash Shop"
const IN_PARTY: String = "In a party"
## "Axis • Lv. 33 Fighter"
const CHARACTER_LINE: String = "%s • Lv. %d %s"
## "Windia • Channel 3"
const WORLD_LINE: String = "%s • Channel %d"
const CHANNEL_LINE: String = "Channel %d"
## The minimap's bar form: "Victoria Road : Henesys".
const MAP_LINE: String = "%s : %s"

enum Mode {
	NONE,
	LOGIN,
	FIELD,
}

## The application id in use: [constant DEFAULT_APP_ID], or the one client.cfg names.
var _app_id: String = ""
var _client: DiscordRichPresence
var _mode: Mode = Mode.NONE
## When the current mode began (Unix seconds): Discord shows the time elapsed since.
var _mode_start: int = 0
var _field: Field
var _in_cash_shop: bool = false
## The login's text and the world / channel chosen there (-1: none yet).
var _login_state: String = ""
var _login_world_id: int = -1
var _login_world_name: String = ""
var _login_channel: int = -1
var _dirty: bool = false
var _dirty_since_s: float = 0.0
var _last_sent_s: float = -INF
## The options whose Discord check is followed (null before they are loaded).
var _options: GameOptions


## The autoload, or null where it isn't loaded.
static func of(node: Node) -> DiscordPresenceNode:
	return node.get_node_or_null(^"/root/DiscordPresence") as DiscordPresenceNode


func _ready() -> void:
	_app_id = ClientConfig.get_discord_app_id(DEFAULT_APP_ID)
	if _app_id.is_empty():
		set_process(false)
		return
	GameOptions.events.instance_set.connect(_watch_options)
	_watch_options(GameOptions.get_loaded())


func _process(_delta: float) -> void:
	if not _dirty or _client == null:
		return
	var now: float = _now_s()
	if now - _dirty_since_s < SETTLE_S or now - _last_sent_s < MIN_SEND_INTERVAL_S:
		return
	_dirty = false
	_last_sent_s = now
	_client.set_activity(_build_activity())


## The login stage shows [param state] (the step). [param world_id], [param world_name] and [param channel]
## (0-based) are the world and channel chosen, -1 / "" before one is.
func set_login(state: String, world_id: int = -1, world_name: String = "", channel: int = -1) -> void:
	_set_mode(Mode.LOGIN)
	_field = null
	_in_cash_shop = false
	_login_state = state
	_login_world_id = world_id
	_login_world_name = world_name
	_login_channel = channel
	_mark_dirty()


## Shows [param field]'s map, character, world and party until it is freed.
func watch_field(field: Field) -> void:
	if _field == field:
		return
	_set_mode(Mode.FIELD)
	_field = field
	_in_cash_shop = false
	field.map_loaded.connect(_mark_dirty.unbind(1))
	field.stats_changed.connect(_mark_dirty.unbind(1))
	field.party_client.changed.connect(_mark_dirty)
	field.tree_exiting.connect(
		func() -> void:
			if _field == field:
				_field = null,
	)
	_mark_dirty()


## The character entered ([param open] true) or left the Cash Shop.
func set_cash_shop(open: bool) -> void:
	_in_cash_shop = open
	_mark_dirty()


func _set_mode(mode: Mode) -> void:
	if _mode != mode:
		_mode = mode
		_mode_start = int(Time.get_unix_time_from_system())


func _mark_dirty() -> void:
	if not _dirty:
		_dirty = true
		_dirty_since_s = _now_s()


func _build_activity() -> Dictionary:
	match _mode:
		Mode.LOGIN:
			return _login_activity()
		Mode.FIELD:
			if is_instance_valid(_field):
				return _field_activity(_field)
	return { }


func _login_activity() -> Dictionary:
	var activity: Dictionary = { "details": LOGIN_DETAILS, "timestamps": { "start": _mode_start } }
	if not _login_state.is_empty():
		activity["state"] = _login_state
	var assets: Dictionary = { "large_image": DiscordAssets.LOGIN, "large_text": LOGIN_TEXT }
	if _login_world_id >= 0:
		assets["small_image"] = DiscordAssets.world_image(_login_world_id)
		assets["small_text"] = _world_line(_login_world_name, _login_channel)
	activity["assets"] = assets
	return activity


func _field_activity(field: Field) -> Dictionary:
	var stats: CharacterStats = field.player_stats
	var activity: Dictionary = { "timestamps": { "start": _mode_start } }
	if stats != null and not stats.character_name.is_empty():
		activity["details"] = (
			CHARACTER_LINE % [stats.character_name, stats.level, str(CharacterStats.JOB_NAMES.get(stats.job, ""))]
		).strip_edges()
	var assets: Dictionary = {
		"small_image": DiscordAssets.world_image(field.world_id),
		"small_text": _world_line(field.world_name, field.channel),
	}
	if _in_cash_shop:
		assets["large_image"] = DiscordAssets.CASH_SHOP
		assets["large_text"] = CASH_SHOP_TEXT
	else:
		assets["large_image"] = DiscordAssets.map_image(field.data)
		var map_line: String = _map_line(field.data)
		if not map_line.is_empty():
			assets["large_text"] = map_line
	activity["assets"] = assets
	# Discord shows the party size after the state: "In a party (3 of 6)".
	if field.party_client != null and field.party_client.is_in_party():
		activity["state"] = IN_PARTY
		activity["party"] = {
			"id": "party-%d" % int(field.party_client.party.get("party_id", 0)),
			"size": [field.party_client.get_members().size(), PARTY_MAX],
		}
	return activity


static func _map_line(data: MapData) -> String:
	if data == null:
		return ""
	if data.street_name.is_empty() or data.map_name.is_empty():
		return data.street_name + data.map_name
	return MAP_LINE % [data.street_name, data.map_name]


static func _world_line(world_name: String, channel: int) -> String:
	if channel < 0:
		return world_name
	if world_name.is_empty():
		return CHANNEL_LINE % (channel + 1)
	return WORLD_LINE % [world_name, channel + 1]


static func _now_s() -> float:
	return Time.get_ticks_msec() / 1000.0


## Follows [param options]' Discord check (null: not loaded yet, so presence stays off).
func _watch_options(options: GameOptions) -> void:
	if _options != null:
		_options.changed.disconnect(_on_option_changed)
		_options.applied.disconnect(_follow_option)
	_options = options
	if options != null:
		options.changed.connect(_on_option_changed)
		options.applied.connect(_follow_option)
	_follow_option()


func _on_option_changed(key: String) -> void:
	if key == OPTION_KEY:
		_follow_option()


func _follow_option() -> void:
	_apply_enabled(_options != null and _options.is_on(OPTION_KEY))


## Connects (sending the current activity soon) or disconnects as the option says.
func _apply_enabled(enabled: bool) -> void:
	if enabled and _client == null:
		_client = DiscordRichPresence.new()
		_client.name = &"Client"
		_client.app_id = _app_id
		add_child(_client)
		_mark_dirty()
	elif not enabled and _client != null:
		_client.clear_activity()
		_client.queue_free()
		_client = null
