## A playable map: shows a map's scene ([MapScene]), builds its collision space from the scene's rules and ticks
## everything on it. It is the client's side of the game: the server ([GameServer], in-process for now) spawns
## the mobs and drops and keeps the character's stats and items, telling the field through [Packet] messages.
## Portals lead to other maps: the screen fades to black (the field frozen), the next map loads around the
## character and fades back in (v83: CField::Close 0x63988A fades out, CField::Init 0x529269 fades in).
##
## Draw order: the map scene (backgrounds, layers 0-7 each with the characters/mobs/NPCs standing in it, the
## visible portals, foregrounds), then chat balloons and damage numbers.
class_name Field
extends Node2D

## Map [param id] has loaded and the character stands in it (also after a channel change).
signal map_loaded(id: int)
## The character's stats [param keys] changed (all of them when the server sends the whole character).
signal stats_changed(keys: Array)

## The Truth Booth's field type (field.md "Field types": no moving, jumping, attacking, skills, portals or pickups).
const TRUTH_BOOTH_FIELD_TYPE: int = 218
## A map change fades out to black over this long with the field frozen. After a migration (a channel change, the
## Cash Shop) the fade-in's 300 ms ramp shows what is left of it after the load (map-rendering.md 21, RE 2026-10-28).
const FADE_OUT_MS: float = 300.0
const FADE_IN_MS: float = 300.0
## The first map after the login screen fades in faster (login-screens.md "Entering the game": ~150 ms), and so does the
## map after a same-channel change, from black over about 150 ms (a live recording, 2026-10-29: about 10 % at 0 ms, full
## by about 140 ms; RE read it as already over).
const LOGIN_FADE_IN_MS: float = 150.0
const MAP_FADE_IN_MS: float = 150.0
## The fade-in waits for the server's FIELD_READY (the map's mobs and drops are in by then), at most this long.
const FIELD_READY_WAIT_MS: float = 1000.0
## The Up key does nothing this long after entering a map, nor within [constant EXCLUSIVE_GAP_MS] of the last
## exclusive request (a transfer); a reserved transfer goes out at the movement flush only
## [constant RESERVED_TRANSFER_GAP_MS] after the last one (field.md Entering 6, Portals 2 and 4).
const ENTER_GRACE_MS: int = 750
const EXCLUSIVE_GAP_MS: int = 500
const RESERVED_TRANSFER_GAP_MS: int = 200
## After an Up-key teleport within the map, a held Up uses no portal for this long, so a two-way portal doesn't send the
## character straight back (live: there is a wait; assumed to be the client's key repeat delay,
## [constant KeyRouter.REPEAT_DELAY_MS]: the client's own teleport lock is only 120 ms).
const IN_MAP_PORTAL_GAP_MS: int = KeyRouter.REPEAT_DELAY_MS
## Transfer refusals (field.md "Portals and map transfer" 10).
const PORTAL_CLOSED: String = "The portal is closed for now."
const CANNOT_GO_THERE: String = "You cannot go to that place."
const CANNOT_TELEPORT: String = "You cannot teleport from here."
## The general battle lock's line ([method is_battle_locked]; login-and-channels.md "Channel change" 3, 5), with
## the seconds left. Assumed until traced: it goes to the chat log as a system line.
const IN_BATTLE: String = "You can't do that during battle. Please try again in %d sec."
## The channel lock's line, which the same notice shows without a countdown: the client's channel-change gate
## tests the channel lock and a server stat, and the stat is a modern one no Classic World skill or item sets, so
## this is the only battle refusal a channel change can give (login-and-channels.md "Channel change" 3, 5).
const CHANNEL_IN_BATTLE: String = "You can't do that during battle. Please try again later."
## The character arrives this far above its portal and drops onto the ground below (CUserLocal 0x949513).
const SPAWN_RAISE: int = 10
## The client asks the server about expired buffs at most this often, for stats this close to their end
## (decomp/spec/buffs.md 12).
const BUFF_EXPIRED_GAP_MS: int = 200
const BUFF_EXPIRED_MARGIN_MS: int = 100

## Folder the converted assets load from (empty keeps the current one), and which client's rules apply (where
## the clients differ); both are set on ready.
@export_dir var asset_root: String = ""
@export var client_rules: ClientRules.Client = ClientRules.Client.CLASSIC_WORLD
## Map to load on ready (0 to load manually with [method load_map]).
@export var map_id: int = 0
## Name of the portal the player appears at.
@export var spawn_portal: String = "sp"
## The first spawn's portal by id (the saved spawn point from character select; -1: [member spawn_portal] by name).
var spawn_portal_id: int = -1
@export var show_debug: bool = true
## The first map fades in from black (entering from the login screen).
@export var fade_in_on_start: bool = false
## Weapon the player holds (0 for none).
@export var player_weapon: int = 0
## Debug: a full stack of these arrows or throwing stars starts in the Use tab (an item id; 0 for none). Shots take
## their ammunition from the Use tab like any other.
@export var player_bullet: int = 0
## Debug: skills bound to keys (key → skill id) on top of the character's key map, the first time it arrives.
@export var player_skill_keys: Dictionary[Key, int] = { }
## The player's level, job and ability points (a new beginner when not set), kept across map changes.
@export var player_stats: CharacterStats
## The character's items as the server last reported them (tab → slot → [item id, count]), kept from map to map.
var inventory: Dictionary[int, Dictionary] = { }
## The character's quests: records, the NPCs' quest lists and icons.
var quests := ClientQuests.new()
## The map's background music, kept playing across maps that use the same track (crossfades; audio.md "BGM").
var bgm := Bgm.new()
## The local character's name tag.
var player_tag: NameTag
## Runs the client-local quest dialogs.
var quest_dialogs := QuestDialogs.new()
## Skills on their server cooldown (skill id → [end (Time.get_ticks_msec), length ms]), kept from map to map.
var skill_cooldowns: Dictionary[int, Array] = { }
## When the last "a buff has expired" request went out (field ms).
var _buff_expired_asked_ms: int = -BUFF_EXPIRED_GAP_MS
## The HP / MP regeneration requests' timers (a new map starts them over).
var regen := RegenRequests.new()
## The tombstone on the dead character.
var tombstone: Tombstone
## The map's hidden portals (pt 10 / 11), revealed near the character.
var _hidden_portals: Array[MapPortal] = []
## The map's objects that hurt on contact.
var _obstacles: Array[MapObject] = []
## Mobs the server spawns next to the player when the map loads, for testing.
@export var extra_mobs: Array[int] = []

## The map shown, and its rules.
var map: MapScene
var data: MapData
var space: PhysicalSpace
var player: Player
var mobs: Array[Mob] = []
## The drops on the map, by id, in the order they appeared.
var drops: Dictionary[int, DropView] = { }
## The map's reactors by object id.
var reactors: Dictionary[int, ReactorView] = { }
## The connection to the server (in this process unless [member server_address] names one).
var connection: ServerConnection
## Messages received before this Field took the connection (the login stage's, after character select), handled
## before the connection's own.
var held_messages: Array[Dictionary] = []
## Hands each server message to its handlers ([method _register_handlers]).
var router := MessageRouter.new()
## The field's parts in message order; their lifecycle hooks run in this order.
var _clients: Array[FieldClient] = []
## The field's own components (made before the first map loads); registered after the clients.
var _components: Array[FieldClient] = []
## The other players in the map, their balloons, clicks and the party view ([RemoteCharacters]).
var remotes: RemoteCharacters
## The map's reactors and the hits on them ([FieldReactors]).
var field_reactors: FieldReactors
## The map's drops and the character's pickups ([FieldDrops]).
var field_drops: FieldDrops
## The map's mobs as the server sends them ([FieldMobs]).
var field_mobs: FieldMobs
## Channel changes, logout and quitting ([ChannelClient]).
var channel_client: ChannelClient
## The local character's state messages and requests ([CharacterClient]).
var character_client: CharacterClient
## The map's NPCs: lines, talking, script dialogs, shops and storage ([NpcClient]).
var npc_client: NpcClient
## The character's quests on the field ([QuestClient]).
var quest_client: QuestClient
## Using items from the inventory window ([ItemUseClient]).
var item_use: ItemUseClient
## Map, group and megaphone chat, the chat input and slash commands ([ChatClient]).
var chat_client: ChatClient
## The map's clouds, ship and clock, field effects, the field timer and weather.
var field_effects: FieldEffectsClient
## A server to join over the network ("host:port"; empty: the in-process server). Set before the first map loads.
static var server_address: String = ""
## The world the character plays in, its channels as the login's world list said (the channel window shows only
## these) and the channel it's on (0-based).
var world_id: int = 0
var world_name: String = ""
var world_channels: Array = []
var channel: int = 0
## The status bar and side messages, kept across map changes.
var hud: Hud = Hud.create()
## Time of the current tick, in ms since the field started.
var time_ms: int = 0
var npcs: Array[Npc] = []
## The character's party: its data, requests, results, invites and party chat.
var party_client: PartyClient
## The character's whispers: the partner, the history, sending and receiving.
var whisper_client: WhisperClient
## The character's buddy list and blacklist.
var buddy_client: BuddyClient
var guild_client: GuildClient
## MapleChat: the room, its window and invites.
var maple_chat_client: MapleChatClient
## Trade: the room, its window and invites.
var trade_client: TradeClient
var report_client: ReportClient
## The admin dev tools (Ctrl+Shift+D; [DevToolsClient]).
var dev_tools: DevToolsClient
## The Mailbox's mail and window.
var mail_client: MailClient
## Crafting (the Crafting Journal and the craft in progress).
var crafting_client: CraftingClient
## The Beauty Album.
var beauty_album_client: BeautyAlbumClient
## Effects Settings (the window, every character's effect flags).
var effect_options_client: EffectOptionsClient
## Housing (the house you're in, its furniture, Visit Neighbors, edit mode).
var housing_client: HousingClient
var pet_client: PetClient
var cash_shop_client: CashShopClient
## Omok and Match Cards rooms.
var mini_room_client: MiniRoomClient
## Player shops.
var player_shop_client: PlayerShopClient
## The other players in the map, by character id ([member RemoteCharacters.characters]).
var remote_characters: Dictionary[int, RemoteCharacter]:
	get:
		return remotes.characters
var camera: FieldCamera
## Chat balloons show above the map (Gr2D z 0xC00613DC), damage numbers above everything else.
var chat_balloon_layer: Node2D
var damage_number_layer: Node2D
## Effects with no owner, at absolute z 398500 (map-rendering.md 13b).
var free_effect_layer: Node2D
## The map's portals.
var portals: PortalList

## Everything built for the current map, replaced on a map change.
var content: Node2D
var _screen_fade := ScreenFade.new()
## True when the fade lives in the window's UI layers (over the HUD) rather than in the field's view.
var _fade_in_window: bool = false
## A map change in progress: where it leads, and how far the fade out / in has come (negative when not
## fading).
var _transfer_map_id: int = 0
var _transfer_portal_name: String = ""
## A position the next map's character appears at instead of its portal (a channel change's chase x / y), or null.
var _transfer_chase: Variant = null
var _fade_out_ms: float = -1.0
## Set while a map change loads the next map: the messages still waiting are handled, not dropped.
var _changed_map: bool = false
var _fade_in_ms: float = -1.0
## How long the fade-in has waited for FIELD_READY (−1 when it isn't waiting).
var _ready_wait_ms: float = -1.0
## Runs at black instead of a map change when the fade-out isn't a transfer ([method fade_through]).
var _fade_action: Callable
## How long the running fade-in lasts.
var _fade_in_length_ms: float = FADE_IN_MS
## Where the next fade-in's ramp starts ([constant FADE_IN_MS] for a same-channel change: no fade-in).
var _fade_in_from_ms: float = 0.0
## The running map change is a migration (a channel change).
var _migration: bool = false
## When the current map was entered.
var _entered_ms: int = 0
## When the Up key last teleported the character within the map (field time, ms).
var _in_map_teleport_ms: int = -IN_MAP_PORTAL_GAP_MS
## A portal the Up key reserved: its transfer goes out at the next movement flush if the character still stands
## on it.
var _reserved_portal: PortalData
## The character's look, kept across map changes.
var _player_look: Array = []
## Whether the left button went down on the field itself: a press a window took never reaches here, so its
## release is not a click on the field either.
var _left_press_was_ours: bool = false


func _ready() -> void:
	if not asset_root.is_empty():
		Assets.root = asset_root
	ClientRules.client = client_rules
	_make_components()
	quests.quest_completable.connect(quest_client.on_quest_completable)
	bgm.name = "Bgm"
	add_child(bgm)
	var options := GameOptions.get_options()
	options.applied.connect(bgm.refresh_volume)
	# The saved display options (a resolution saved from the Options window wins over the project settings; the
	# UI Size) take effect; CW only: the v83 comparisons keep their 800x600.
	if Assets.get_client_name(Assets.root) == "cw":
		options.apply_display.call_deferred()
	# Distance volume is measured from the local character (audio.md 9).
	Sfx.get_listener = func() -> Variant:
		if is_instance_valid(player):
			return player.position
		return null
	quest_client.set_up_dialogs()
	var scaler: ScreenScalerNode = ScreenScalerNode.of(self)
	# The fade covers the whole window, the UI included (above the HUD, below the cursor).
	_fade_in_window = scaler != null and scaler.add_ui(_screen_fade)
	if not _fade_in_window:
		add_child(_screen_fade)
	if scaler != null:
		scaler.resolution_changed.connect(_on_resolution_changed)
	if map_id != 0:
		load_map(map_id)
		# From the login screen the first map fades in from black, like a map change; Game/GameIn (audio.md 6) has
		# played already, when the server accepted the character. A debug scene that starts in a map plays it here.
		if not fade_in_on_start:
			Sfx.play(self, "Game/GameIn")
		else:
			_screen_fade.set_brightness(0)
			_ready_wait_ms = 0.0
			_fade_in_length_ms = LOGIN_FADE_IN_MS
	GameClock.ticked.connect(_on_tick)
	_add_hud()
	var presence: DiscordPresenceNode = DiscordPresenceNode.of(self)
	if presence != null:
		presence.watch_field(self)


## Makes the field's components (before the first map loads: they own parts of each map).
func _make_components() -> void:
	field_effects = FieldEffectsClient.new(self)
	chat_client = ChatClient.new(self)
	item_use = ItemUseClient.new(self)
	quest_client = QuestClient.new(self)
	npc_client = NpcClient.new(self)
	character_client = CharacterClient.new(self)
	channel_client = ChannelClient.new(self)
	field_mobs = FieldMobs.new(self)
	field_drops = FieldDrops.new(self)
	field_reactors = FieldReactors.new(self)
	remotes = RemoteCharacters.new(self)
	_components = [
		field_effects,
		chat_client,
		item_use,
		quest_client,
		npc_client,
		character_client,
		channel_client,
		field_mobs,
		field_drops,
		field_reactors,
		remotes,
	]


## Cleans up when the field is deleted, not when it leaves the tree: the ScreenScaler moves the main scene into its
## world view, which would otherwise free the HUD it already holds and drop the connection.
func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE:
		return
	GameCursor.world_hover = func(_at: Vector2) -> bool:
		return false
	# The distance volume stops following this field's character.
	Sfx.get_listener = Callable()
	if is_instance_valid(hud) and hud.get_parent() != self:
		hud.queue_free()
	if is_instance_valid(_screen_fade) and _screen_fade.get_parent() != self:
		_screen_fade.queue_free()
	if connection != null:
		connection.close()
		connection = null


func _process(delta: float) -> void:
	if mini_room_client != null:
		mini_room_client.tick()
	if dev_tools != null:
		dev_tools.process(int(delta * 1000.0))
	if _fade_out_ms >= 0.0:
		_fade_out_ms += delta * 1000.0
		# The client recomputes the brightness from the elapsed time before each frame it draws.
		var left_ms: float = FADE_OUT_MS - minf(_fade_out_ms, FADE_OUT_MS)
		_screen_fade.set_brightness(int(ScreenFade.MAX_BRIGHTNESS * left_ms / FADE_OUT_MS))
		if _fade_out_ms >= FADE_OUT_MS:
			_fade_out_ms = -1.0
			_screen_fade.set_brightness(0)
			if _fade_action.is_valid():
				var action: Callable = _fade_action
				_fade_action = Callable()
				content.process_mode = Node.PROCESS_MODE_INHERIT
				var started_us: int = Time.get_ticks_usec()
				action.call()
				_screen_fade.unfreeze()
				# A migration: the ramp left after the stage's load shows (map-rendering.md 21).
				_fade_in_ms = minf((Time.get_ticks_usec() - started_us) / 1000.0, FADE_IN_MS)
				_show_fade_in()
			else:
				_change_map()
	elif _ready_wait_ms >= 0.0:
		_ready_wait_ms += delta * 1000.0
		if _ready_wait_ms >= FIELD_READY_WAIT_MS:
			start_fade_in()
	elif _fade_in_ms >= 0.0:
		_fade_in_ms += delta * 1000.0
		_show_fade_in()


func _unhandled_input(event: InputEvent) -> void:
	# The admin dev tools' own keys ([method DevToolsClient.handle_key]), and with them the pickup's clicks.
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and dev_tools != null and dev_tools.handle_key(key):
		get_viewport().set_input_as_handled()
		return
	if dev_tools != null and event is InputEventMouse:
		# The cursor in map coordinates (the field's own: the viewport's scaling taken out).
		dev_tools.cursor = (make_input_local(event) as InputEventMouse).position
		if event is InputEventMouseButton and dev_tools.handle_input(event):
			get_viewport().set_input_as_handled()
			return
	# The house edit mode takes the map's mouse and keys (housing.md 15-17).
	if (
		housing_client != null and housing_client.editor != null and housing_client.editor.active
		and (event is InputEventMouse or event is InputEventKey)
	):
		var local: InputEvent = make_input_local(event)
		var map_at: Vector2 = (local as InputEventMouse).position if local is InputEventMouse else Vector2.ZERO
		if housing_client.editor.handle_input(event, map_at):
			get_viewport().set_input_as_handled()
			return
	var click := event as InputEventMouseButton
	# A left release on an NPC talks (the press doesn't count). The event is in the world view's pixels already
	# (not the window's): it only needs the camera undone.
	# An open shop or storage locks the field's clicks (ui-drawing.md "Shop behavior").
	if click != null and hud.is_trade_window_open():
		return
	if (
		click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and connection != null
		and remotes.click_room_balloon((make_input_local(click) as InputEventMouseButton).position)
	):
		get_viewport().set_input_as_handled()
		return
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		# The field acts on the release, so it has to know the press was its own: a press taken by a window - a
		# dropdown's option, a button - never reaches here, and its release must not count as a click on
		# whatever stands under that window.
		_left_press_was_ours = true
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and connection != null:
		remotes.check_double_click((make_input_local(click) as InputEventMouseButton).position)
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT and connection != null:
		remotes.open_user_menu((make_input_local(click) as InputEventMouseButton).position)
	if click != null and not click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		if not _left_press_was_ours:
			return
		_left_press_was_ours = false
		var at: Vector2 = (make_input_local(click) as InputEventMouseButton).position
		# The head bulb opens its quest menu (quests.md 14a).
		if player != null and player.get_quest_bulb_rect().has_point(at) and not hud.is_npc_dialog_open():
			quest_dialogs.talk_self()
			return
		if housing_client != null and housing_client.click(at):
			return
		var npc: Npc = npc_client.npc_at(at)
		if npc != null:
			npc_client.click_npc(npc)
	# The debug overlay key only works in debug builds and only while no key binding uses it (F3 is a face key
	# by default), like ScreenScaler's resolution key.
	if OS.is_debug_build() and event.is_action_pressed(&"toggle_debug") and not _is_key_bound(event):
		set_physics_overlay(not show_debug)


## Whether the HUD's key bindings use [param event]'s key.
func _is_key_bound(event: InputEvent) -> bool:
	return event is InputEventKey and hud != null and hud.key_router.is_key_bound(event as InputEventKey)


## Shows or hides the physics debug overlay (hitboxes, footholds, ladders; the debug key and the dev tools).
func set_physics_overlay(on: bool) -> void:
	show_debug = on
	var overlay: Node = content.get_node_or_null(^"PhysicsDebugOverlay") if content != null else null
	if overlay != null:
		overlay.visible = show_debug


## Loads map [param id], spawns the player at [member spawn_portal] and enters the map on the server (which then
## sends its mobs and drops).
func load_map(id: int) -> void:
	# A map change ends Picture Mode and the old map's weather, and takes the keyboard from the chat box.
	hud.set_picture_mode(false)
	hud.clear_weather()
	if hud.status_bar != null and hud.status_bar.chat_input != null:
		hud.status_bar.chat_input.close()
	# A map change frees the client's pending exclusive request and restarts the regen timers (decomp: SetField).
	hud.exclusive_gate.clear()
	regen = RegenRequests.new()
	# The new field's assets count as its own; what only the old one used is dropped at the end (HLT-02).
	Assets.begin_field()
	map = Assets.instantiate_map(id)
	if map == null:
		push_error("Map %d has not been converted." % id)
		return
	map_id = id
	_entered_ms = time_ms
	_play_bgm(map.info.bgm if map.info != null else "")
	_reserved_portal = null
	data = map.to_data()
	space = PhysicalSpace.new(data, Assets.physics_constants())
	portals = PortalList.new(data.portals)
	content = Node2D.new()
	content.name = &"Content"
	add_child(content)
	map.name = &"Map"
	content.add_child(map)
	# The objects that hurt on contact (field.md "Obstacles"), in placement order.
	_obstacles.clear()
	for object: MapObject in map.find_children("*", "MapObject", true, false):
		if object.is_obstacle():
			_obstacles.append(object)
	_hidden_portals.clear()
	for portal: MapPortal in map.find_children("*", "MapPortal", true, false):
		if MapPortal.HIDDEN_SETS.has(portal.type):
			_hidden_portals.append(portal)
	refresh_portal_gates()
	chat_balloon_layer = Node2D.new()
	chat_balloon_layer.name = &"ChatBalloons"
	# Over every page but under the portals (and the front backs): live draws the balloons below the portals (the
	# user, 2026-10-28; map-rendering.md 13 reads them at 398400, over the portals' 270200).
	var map_portals: Node = map.get_node_or_null(^"Portals")
	if map_portals != null:
		map.add_child(chat_balloon_layer)
		map.move_child(chat_balloon_layer, map_portals.get_index())
	else:
		content.add_child(chat_balloon_layer)
	# Free effects (map-rendering.md 13b, z 398500): above the balloons, under the damage numbers.
	free_effect_layer = Node2D.new()
	free_effect_layer.name = &"FreeEffects"
	content.add_child(free_effect_layer)
	damage_number_layer = Node2D.new()
	damage_number_layer.name = &"DamageNumbers"
	content.add_child(damage_number_layer)
	# A map change ends the field timer; a map with a clock area shows its time-of-day clock.
	hud.remove_field_timer()
	reactors.clear()
	field_effects.add_map_effects()
	_spawn_life()
	_spawn_player()
	quest_client.refresh()
	if hud.minimap != null:
		hud.minimap.set_map(data)
	hud.refresh_world_map()
	_apply_entry_limits()
	_enter_server()
	field_effects.request_ship()
	_spawn_extra_mobs()
	camera = FieldCamera.new()
	camera.setup(self)
	content.add_child(camera)
	# Made for every map (hidden while debug is off) so the debug key can show it on any of them.
	var overlay := PhysicsDebugOverlay.new()
	overlay.name = &"PhysicsDebugOverlay"
	overlay.space = space
	overlay.player = player
	overlay.field = self
	overlay.visible = show_debug
	content.add_child(overlay)
	Assets.evict_unused()
	for client: FieldClient in _clients:
		client.on_map_entered()
	map_loaded.emit(id)


## Asks the server to transfer the character through [param portal] (field.md "Portals and map transfer" 3-4,
## 9): the client is locked until the server sends it on (SET_FIELD) or refuses (TRANSFER_IGNORED).
## [param with_sound] false: a reserved transfer, whose sound played as Up was pressed.
func request_transfer(portal: PortalData, with_sound: bool = true) -> void:
	if not _send_exclusive(
		TransferPackets.transfer_field(portal.portal_name, int(player.controller.x), int(player.controller.y))
	):
		return
	if with_sound:
		_play_portal_sound(portal)


## The "Portal" sound, except for changeable portals (field.md Portals 8; Phase 3 audit FLD-01).
func _play_portal_sound(portal: PortalData) -> void:
	if portal.type not in PortalList.NO_LOCAL_TELEPORT_TYPES and portal.type != PortalList.Type.SCRIPT_NEXT_STAGE:
		Sfx.play(self, "Game/Portal")


## Asks the server to run [param portal]'s script (field.md "Portals and map transfer" 3), locked like a transfer.
func request_script_portal(portal: PortalData) -> void:
	_send_exclusive(
		TransferPackets.script_portal(portal.portal_name, int(player.controller.x), int(player.controller.y))
	)


## Sends an exclusive request unless one is pending: the client waits for the answer before sending another.
func _send_exclusive(message: Dictionary) -> bool:
	if connection == null or player == null or not hud.exclusive_gate.begin(player.stats.hp > 0, 0):
		return false
	connection.send(message)
	return true


## Fades out and moves to map [param target_map], arriving at [param portal_name] (the spawn point when the map has
## no such portal).
## [param migration]: a channel change, whose fade-in shows the ramp left after the load.
func transfer_to(target_map: int, portal_name: String, chase: Variant = null, migration: bool = false) -> void:
	if _fade_out_ms >= 0.0 or not Assets.has_map(target_map):
		return
	_migration = migration
	_transfer_chase = chase
	_transfer_map_id = target_map
	_transfer_portal_name = portal_name
	_fade_out_ms = 0.0
	_fade_in_ms = -1.0
	# The client only redraws the last frame while fading out: nothing on the map moves or animates.
	var headless: bool = DisplayServer.get_name() == "headless"
	var shown: Viewport = get_tree().root if _fade_in_window else get_viewport()
	_screen_fade.freeze(null if headless else shown.get_texture().get_image())
	content.process_mode = Node.PROCESS_MODE_DISABLED


## Fades the frozen frame to black like a map change ([constant FADE_OUT_MS]), runs [param at_black] there, and
## fades back in ([constant FADE_IN_MS]): entering the Cash Shop (live 2026-10-27). Nothing when a fade runs.
func fade_through(at_black: Callable) -> void:
	if _fade_out_ms >= 0.0 or _fade_in_ms >= 0.0 or _ready_wait_ms >= 0.0:
		at_black.call()
		return
	_fade_action = at_black
	_fade_out_ms = 0.0
	var headless: bool = DisplayServer.get_name() == "headless"
	var shown: Viewport = get_tree().root if _fade_in_window else get_viewport()
	_screen_fade.freeze(null if headless else shown.get_texture().get_image())
	content.process_mode = Node.PROCESS_MODE_DISABLED


## Starts ticking [param mob] (already spawned in a life container).
func add_mob(mob: Mob) -> void:
	follow_layer(mob, mob.playback)
	mob.died.connect(field_mobs.on_mob_died.bind(mob))
	mob.damage_shown.connect(show_damage)
	mobs.append(mob)
	LifeDrawOrder.sort(mob.get_parent())


func _on_resolution_changed() -> void:
	if camera != null:
		camera.refresh_view()


func show_damage(
	value: int,
	style: DamageNumber.Style,
	at: Vector2i,
	critical: bool,
	guard: bool = false,
	delay_ms: int = 0,
	styled: bool = true,
) -> void:
	DamageNumber.show_at(
		damage_number_layer,
		Assets.damage_numbers(),
		value,
		style,
		at,
		critical,
		guard,
		delay_ms,
		styled,
	)


## Uses [param portal] (field.md "Portals and map transfer" 2-6): script portals leading nowhere ask the server
## to run their script; changeable portals (pt 4 / 5) always ask for a transfer, even to this map; other portals
## to this map (or a hidden / touch portal leading nowhere) teleport within it; a touched portal to another map
## transfers at once and one pressed with up is reserved until the next movement flush. Pressing up does nothing
## within [constant ENTER_GRACE_MS] of entering the map or [constant EXCLUSIVE_GAP_MS] of the last exclusive
## request.
func _on_portal_entered(portal: PortalData, touched: bool) -> void:
	if (
		not touched
		and (
			time_ms - _entered_ms < ENTER_GRACE_MS or time_ms - _in_map_teleport_ms < IN_MAP_PORTAL_GAP_MS
			or not hud.exclusive_gate.can_send(player.stats.hp > 0, EXCLUSIVE_GAP_MS)
		)
	):
		return
	# Using a portal ends Picture Mode.
	hud.set_picture_mode(false)
	if portal.target_map == PortalList.NO_MAP:
		if portal.type in PortalList.SCRIPT_TYPES:
			request_script_portal(portal)
		elif portal.type in [PortalList.Type.HIDDEN_ANIMATED, PortalList.Type.TOUCH]:
			_teleport_within(portal, touched)
	elif portal.type in PortalList.NO_LOCAL_TELEPORT_TYPES:
		request_transfer(portal)
	elif portal.target_map == Assets.get_map_template(map_id):
		# An instanced map's portals name its template: in-map in every copy (field.md "Field effects and KPQ" 4).
		_teleport_within(portal, touched)
	elif touched:
		request_transfer(portal)
	else:
		# Checked on the next update (field.md Portals 4), so a character walking through with Up held is still on
		# the portal (live CW enters it; the 510 ms flush alone would miss it: accuracy.md P3-07). The sound plays now,
		# as Up is pressed, not when the request goes out (live).
		if _reserved_portal != portal:
			_play_portal_sound(portal)
		_reserved_portal = portal


## Teleports the character to [param portal]'s target portal in this map, when it has one.
## [param collision]: a touched (pt 3) portal; reported with the teleport.
func _teleport_within(portal: PortalData, collision: bool) -> void:
	var target: PortalData = portals.find_named(portal.target_portal_name)
	if target != null and player.teleport_to(target):
		if not collision:
			_in_map_teleport_ms = time_ms
		# An in-map teleport plays the Portal sound too (RE, 2026-10-23) and is reported (field.md Portals 6).
		Sfx.play(self, "Game/Portal")
		play_teleport_effect()
		send(TransferPackets.teleport_report(portal, target, collision))


## The movement sender's check on every update (field.md Portals 4): a reserved transfer is ready when the
## character still stands on its portal and [constant RESERVED_TRANSFER_GAP_MS] passed since the last exclusive
## request, forcing the flush now; otherwise it waits, checked again each update until the flush.
func _is_reserved_transfer_ready() -> bool:
	if _reserved_portal == null or player == null:
		return false
	var under: PortalData = portals.find_key_portal(int(player.controller.x), int(player.controller.y))
	var on_portal: bool = under == _reserved_portal
	return hud.exclusive_gate.can_send(player.stats.hp > 0, RESERVED_TRANSFER_GAP_MS) and on_portal


## After the movement flush: the position report, then the reserved transfer if it is ready; a flush that finds it
## not ready drops it.
func _on_move_path_sent() -> void:
	# The path since the last flush: the server keeps where the character is and relays it to the others.
	if connection != null and player != null and player.controller.path != null:
		var path: MovePath = player.controller.path
		var sent: Array = []
		for element: MovePath.Element in path.elements:
			sent.append(element.to_array())
		path.elements.clear()
		path.time_ms = 0
		if not sent.is_empty():
			connection.send(UserPackets.user_move(sent))
		# The pet's path goes with the character's.
		if pet_client != null:
			pet_client.flush_path()
	var transfer_ready: bool = _is_reserved_transfer_ready()
	var reserved: PortalData = _reserved_portal
	_reserved_portal = null
	if transfer_ready:
		request_transfer(reserved, false)


## Replaces the current map with the transfer's target, the character arriving at the target portal (or the
## map's spawn point), and fades the screen back in.
func _change_map() -> void:
	_player_look = player.look.duplicate() if player != null else []
	remove_child(content)
	content.queue_free()
	content = null
	map = null
	mobs.clear()
	drops.clear()
	npcs.clear()
	remote_characters.clear()
	# The parts let go of the map (reports forget who left, the server ends a craft, the house and the pets go;
	# the mobs, drops and other players' lists empty).
	for client: FieldClient in _clients:
		client.on_map_left()
	player = null
	camera = null
	extra_mobs = []
	var next: MapData = Assets.map(_transfer_map_id)
	spawn_portal = _transfer_portal_name if next.find_portal(_transfer_portal_name) != null else "sp"
	_changed_map = true
	var started_us: int = Time.get_ticks_usec()
	load_map(_transfer_map_id)
	var load_ms: float = (Time.get_ticks_usec() - started_us) / 1000.0
	if _migration:
		_fade_in_from_ms = minf(load_ms, FADE_IN_MS)
	else:
		_fade_in_from_ms = 0.0
		_fade_in_length_ms = MAP_FADE_IN_MS
	_migration = false
	# Black (not the frozen frame) until the map's contents are in, then the fade-in.
	_screen_fade.unfreeze()
	_screen_fade.set_brightness(0)
	_ready_wait_ms = 0.0


## The map's contents are in (FIELD_READY, or the wait ran out): the fade-in starts.
func start_fade_in() -> void:
	if _ready_wait_ms < 0.0:
		return
	_ready_wait_ms = -1.0
	_fade_in_ms = _fade_in_from_ms
	_fade_in_from_ms = 0.0
	_show_fade_in()


## The fade-in's brightness at [member _fade_in_ms]; ends it once the ramp is over.
func _show_fade_in() -> void:
	_screen_fade.set_brightness(
		int(ScreenFade.MAX_BRIGHTNESS * minf(_fade_in_ms, _fade_in_length_ms) / _fade_in_length_ms)
	)
	if _fade_in_ms >= _fade_in_length_ms:
		_fade_in_ms = -1.0
		_fade_in_length_ms = FADE_IN_MS


## Returns the node that holds objects standing in [param layer].
func get_life_container(layer: int) -> Node2D:
	return map.get_layer(layer).life


func _on_tick() -> void:
	# The client draws the fade out without updating anything; the server (another process in CW) keeps going, and
	# what it says still arrives (an inventory change or pickup result must not be lost: accuracy.md DRP-05).
	if _fade_out_ms >= 0.0 or data == null:
		if connection != null:
			if data != null:
				for message: Dictionary in _receive():
					router.dispatch(message)
			connection.tick(GameClock.TICK_MS)
		return
	var elapsed_ms: int = GameClock.TICK_MS
	time_ms += elapsed_ms
	quest_client.flush_if_due()
	# Automatically added helper quests expire on their own clock, not only when records change (Phase 3 audit QST-08).
	if hud.quest_helper != null and not hud.quest_helper.added_ms.is_empty():
		hud.quest_helper.expire(Time.get_ticks_msec())
	if connection != null:
		for message: Dictionary in _receive():
			router.dispatch(message)
	if player != null:
		player.keys_blocked = (
			hud.status_bar != null and hud.status_bar.is_capturing_keys()
			or player.stats.hp <= 0
			or hud.is_npc_dialog_open()
			or hud.is_trade_window_open()
			or hud.is_modal_open()
			or dev_tools != null and dev_tools.is_open()
			or hud.is_text_input_focused()
			or crafting_client != null and crafting_client.is_crafting()
			or housing_client != null and housing_client.editor != null and housing_client.editor.active
			# The hidden field's character takes no keys: holding attack in the Cash Shop would swing it unseen.
			or cash_shop_client != null and cash_shop_client.is_open()
		)
		player.tick(elapsed_ms, time_ms, mobs)
		if housing_client != null:
			housing_client.tick()
		if crafting_client != null:
			crafting_client.tick(time_ms)
		if pet_client != null:
			pet_client.tick(elapsed_ms, time_ms)
		player.check_mob_touch(mobs)
		player.check_obstacles(_obstacles)
		_reveal_hidden_portals()
		for view: ReactorView in reactors.values().duplicate():
			if is_instance_valid(view):
				view.tick(time_ms)
		if hud.minimap != null:
			hud.minimap.tick()
		_follow_death()
		if connection != null:
			for request: Dictionary in regen.tick(time_ms, player):
				connection.send(request)
		_ask_buff_expired()
	field_mobs.release_summons()
	FriendlyMobs.update(mobs, time_ms, player)
	for mob: Mob in mobs.duplicate():
		mob.tick(elapsed_ms, time_ms, player)
	for npc: Npc in npcs:
		npc.tick(elapsed_ms)
	remotes.tick(elapsed_ms)
	for drop: DropView in drops.values():
		if is_instance_valid(drop):
			drop.tick(elapsed_ms)
	for index: int in range(field_drops.leaving.size() - 1, -1, -1):
		if is_instance_valid(field_drops.leaving[index]):
			field_drops.leaving[index].tick(elapsed_ms)
		else:
			field_drops.leaving.remove_at(index)
	# Movers change foothold groups and layers: keep each layer's life in the client's z order.
	for index: int in MapScene.LAYER_COUNT:
		LifeDrawOrder.sort(get_life_container(index))
	if connection != null:
		connection.tick(elapsed_ms)


## World canvas coordinates to the HUD's window pixels: the camera, then the world view's scale over the window and
## the letterbox bar it sits behind (ui.md 13), so overlays land on the world wherever the window's shape puts it.
func get_world_transform() -> Transform2D:
	var world: Viewport = get_viewport()
	var window_size: Vector2 = hud.get_viewport().get_visible_rect().size
	var world_size: Vector2 = world.get_visible_rect().size
	var view_scale: float = window_size.y / maxf(world_size.y, 1.0)
	var to_window: Transform2D = Transform2D.IDENTITY.scaled(Vector2(view_scale, view_scale))
	to_window.origin = ((window_size - world_size * view_scale) / 2.0).floor().max(Vector2.ZERO)
	return to_window * world.canvas_transform


## Puts the HUD over the field: in the window when the screen scaler draws the world in its own view, else here.
## The status bar reads the character's stats and the client's EXP table (the same values the server uses).
func _add_hud() -> void:
	dev_tools = DevToolsClient.new(self)
	if not Hud.ticker_text.is_empty():
		hud.show_ticker(Hud.ticker_text)
	hud.add_status_bar()
	hud.status_bar.stats = player_stats
	hud.status_bar.exp_table = load(ExpTableData.PATH) as ExpTableData
	_make_clients()
	_add_windows()
	_clients = [
		dev_tools,
		cash_shop_client,
		party_client,
		whisper_client,
		maple_chat_client,
		trade_client,
		report_client,
		crafting_client,
		beauty_album_client,
		effect_options_client,
		housing_client,
		pet_client,
		mail_client,
		mini_room_client,
		player_shop_client,
		buddy_client,
		guild_client,
	]
	_clients.append_array(_components)
	# Each part connects to the HUD's windows (all made by now), in message order.
	for client: FieldClient in _clients:
		client.bind_hud()
	_register_handlers()
	var scaler: ScreenScalerNode = ScreenScalerNode.of(self)
	if scaler == null or not scaler.add_ui(hud):
		add_child(hud)


## Makes the field's clients (parties, whispers, buddies, the rooms, the Cash Shop…), in this order.
func _make_clients() -> void:
	party_client = PartyClient.new(self)
	whisper_client = WhisperClient.new(self)
	buddy_client = BuddyClient.new(self)
	guild_client = GuildClient.new(self)
	maple_chat_client = MapleChatClient.new(self)
	trade_client = TradeClient.new(self)
	mail_client = MailClient.new(self)
	crafting_client = CraftingClient.new(self)
	beauty_album_client = BeautyAlbumClient.new(self)
	effect_options_client = EffectOptionsClient.new(self)
	housing_client = HousingClient.new(self)
	pet_client = PetClient.new(self)
	cash_shop_client = CashShopClient.new(self)
	mini_room_client = MiniRoomClient.new(self)
	player_shop_client = PlayerShopClient.new(self)
	report_client = ReportClient.new(self)


## Makes the HUD's windows and connects the field's own parts of them (the keys, the minimap, the skills); the
## clients and components connect theirs afterwards ([method FieldClient.bind_hud]).
func _add_windows() -> void:
	hud.get_map_name = func() -> String:
		return data.map_name if data != null else ""
	hud.get_character_id = get_own_character_id
	hud.add_item_window(inventory, player_stats)
	hud.add_equipment_window(inventory)
	# An item megaphone row's item (its tooltip compares with what the character wears).
	hud.inventory_view = inventory
	hud.equipment_window.notice_wanted.connect(hud.show_notice)
	hud.look_source = get_look
	hud.add_stat_window(player_stats, hud.status_bar.exp_table)
	hud.add_skill_window(player_stats)
	hud.add_quest_window(quests)
	hud.add_minimap()
	hud.get_map_id = func() -> int:
		return map_id
	hud.minimap.world_map_requested.connect(hud.toggle_world_map)
	# An NPC hidden in the map's scene (unreleased ones are hidden in the editor) has no minimap marker.
	hud.minimap.is_npc_hidden = func(template_id: int) -> bool:
		var found: bool = false
		for npc: Npc in npcs:
			if is_instance_valid(npc) and npc.template_id == template_id:
				if npc.visible:
					return false
				found = true
		return found
	hud.get_world_transform = get_world_transform
	hud.add_quest_helper(quests)
	# The first map connects before the HUD exists: the helper's saved list loads here then.
	if connection != null:
		hud.quest_helper.restore(0, connection.character_id)
	hud.minimap.quests = quests
	hud.minimap.get_user_position = func() -> Vector2i:
		return Vector2i(int(player.controller.x), int(player.controller.y)) if player != null else Vector2i.ZERO
	# The first map loads before the HUD exists.
	if data != null:
		hud.minimap.set_map(data)
	hud.add_key_binding_window(inventory, player_stats)
	hud.add_quick_slot(inventory, player_stats, skill_cooldowns)
	hud.skill_window.use_requested.connect(
		func(skill_id: int) -> void:
			if player != null and not player.keys_blocked:
				player.try_skill(skill_id, time_ms, mobs),
	)
	hud.key_router.blocked = func() -> bool:
		return player == null or player.keys_blocked
	hud.key_router.menus_blocked = func() -> bool:
		return (
			hud.status_bar.is_capturing_keys() or hud.is_npc_dialog_open() or hud.is_trade_window_open()
			or hud.is_modal_open() or dev_tools != null and dev_tools.is_open()
			or cash_shop_client != null and cash_shop_client.is_open()
		)
	hud.key_router.item_handler = hud.item_window.use_item_id
	hud.key_router.action_handler = _on_action_key
	hud.key_router.typing = hud.status_bar.is_capturing_keys
	hud.status_bar.chat_input.arrow_closed.connect(
		func(keycode: Key) -> void:
			if player != null:
				player.hold_off(&"move_left" if keycode == KEY_LEFT else &"move_right"),
	)
	hud.key_router.face_handler = func(expression: int) -> void:
		if player != null and not player.refuse_while_morphed():
			player.avatar.set_expression(expression, -1)
			# The others see it too (remote-players.md 15).
			send(UserPackets.emotion(expression, -1))
	hud.key_router.message_handler = func(text: String) -> void:
		hud.chat_log.add_line(text, ChatType.SYSTEM)
	hud.key_router.sit_handler = func() -> void:
		if player != null and not player.keys_blocked:
			player.press_sit()


## The connection to make: over the network to [member server_address], else the in-process server.
func _make_connection() -> ServerConnection:
	if server_address.is_empty():
		return LocalConnection.new()
	return NetworkConnection.new(server_address)


## Connects to the server (once) and enters this map on it. What a new connection was told on joining is dropped
## (the server sends the character's stats again on entering); after a login, what is pending is kept for the first
## tick (the buddy list, the mail…); after a map change, what is left is still handled (the last map's objects are
## gone, so only the character's own changes apply).
func _enter_server() -> void:
	var joined: bool = false
	if connection != null and _changed_map:
		for message: Dictionary in _receive():
			router.dispatch(message)
	elif connection == null:
		joined = true
		var worn: Array[int] = []
		for entry: Array in player.look:
			if EquipSlots.get_slot(int(entry[1])) != 0:
				worn.append(int(entry[1]))
		var items: Dictionary[int, int] = { }
		var ammo: ItemData = Assets.item(player_bullet) if player_bullet > 0 else null
		if ammo != null:
			items[player_bullet] = ammo.get_slot_max()
		connection = _make_connection()
		connection.join(player_stats, worn, items)
	if joined and not _changed_map:
		connection.receive()
	elif not _changed_map:
		held_messages.append_array(connection.receive())
	_changed_map = false
	player.send_message = connection.send
	Mob.local_character_id = connection.character_id
	# The quest helper's saved list, once per login (the first field; world 0).
	if hud.quest_helper != null:
		hud.quest_helper.restore(0, connection.character_id)
	# Buffs carry over the map change (buffs.md 16): the new character takes the kept set.
	player.apply_temporary_change()
	# Where the character appears, for the others in the map.
	connection.send(
		TransferPackets.enter_field(
			map_id,
			{
				"x": int(player.controller.x),
				"y": int(player.controller.y),
				"action": player.controller.move_action,
				"foothold": player.controller.get_path_foothold(),
			},
		)
	)


## Registers the message handlers in the order the field has always handed messages on: the clients (the Cash
## Shop sees SET_FIELD before the field moves), the buddies, the components, then the field's own table. Every
## op has one handler except SET_FIELD.
func _register_handlers() -> void:
	dev_tools.register(router)
	cash_shop_client.register(router)
	party_client.register(router)
	whisper_client.register(router)
	maple_chat_client.register(router)
	trade_client.register(router)
	report_client.register(router)
	crafting_client.register(router)
	beauty_album_client.register(router)
	effect_options_client.register(router)
	housing_client.register(router)
	pet_client.register(router)
	mail_client.register(router)
	mini_room_client.register(router)
	player_shop_client.register(router)
	buddy_client.register(router)
	guild_client.register(router)
	for component: FieldClient in _components:
		component.register(router)
	var handlers: Dictionary[int, Callable] = {
		Packet.AUTO_SCREENSHOT: _on_auto_screenshot,
		Packet.TRANSFER_IGNORED: _on_transfer_ignored,
		Packet.SET_FIELD: _on_set_field,
	}
	for op: int in handlers:
		router.on(op, handlers[op])


func _on_auto_screenshot(message: Dictionary) -> void:
	hud.screenshots.take_auto(int(message.get("delay_ms", 0)))


func _on_transfer_ignored(message: Dictionary) -> void:
	hud.exclusive_gate.clear()
	_show_transfer_refusal(int(message["reason"]), str(message.get("text", "")))


func _on_set_field(message: Dictionary) -> void:
	hud.close_revive()
	hud.close_trade_window()
	hud.close_npc_dialog()
	# A portal picked by id (/goto's random spawn point) wins over the name.
	if message.has("portal_id"):
		spawn_portal_id = int(message["portal_id"])
	# A spot of the map (the dev tools' map viewer) wins over the portal.
	var spot: Variant = null
	if message.has("x"):
		spot = Vector2i(int(message["x"]), int(message["y"]))
	transfer_to(int(message["map_id"]), String(message["portal_name"]), spot)


## Closes the portals the character can't see or use now: a house portal without the account's house in its town,
## a journal portal outside its quest (live). Again on a house or quest change.
func refresh_portal_gates() -> void:
	if portals == null or map == null:
		return
	portals.closed.clear()
	for portal: PortalData in portals.portals:
		if not _is_portal_open(portal):
			portals.closed[portal.id] = true
	for node: MapPortal in map.find_children("*", "MapPortal", true, false):
		node.closed = portals.closed.has(node.id)


func _is_portal_open(portal: PortalData) -> bool:
	var town: int = Housing.get_portal_town(portal)
	if town != 0 and (housing_client == null or housing_client.home_town != town):
		return false
	var quest_id: int = PortalList.get_gate_quest(portal)
	# A journal portal shows once its mark is read (its quest completed) until its find is taken (quest-ex "1").
	return (
		quest_id == 0
		or quests.records.get_state(quest_id) == QuestRecords.State.COMPLETED
		and str(quests.records.ex.get(quest_id, "")) != "1"
	)


## Shows the hidden portals the character is near (field.md Portals 7).
func _reveal_hidden_portals() -> void:
	if _hidden_portals.is_empty():
		return
	# Only the portal the finder returns shows: the first in range, in placement order (M; Phase 3 check VER-05).
	var at := Vector2i(int(player.controller.x), int(player.controller.y))
	var found: MapPortal = null
	for portal: MapPortal in _hidden_portals:
		if is_instance_valid(portal) and found == null and not portal.closed and portal.is_near(at):
			found = portal
	for portal: MapPortal in _hidden_portals:
		if is_instance_valid(portal):
			portal.set_revealed(portal == found)


## Asks the server about expired buffs (buffs.md 12): while a stat (not a toggle) is within
## [constant BUFF_EXPIRED_MARGIN_MS] of its end, at most every [constant BUFF_EXPIRED_GAP_MS].
func _ask_buff_expired() -> void:
	if connection == null or time_ms - _buff_expired_asked_ms < BUFF_EXPIRED_GAP_MS:
		return
	if player_stats.temporary.get_expired(time_ms, BUFF_EXPIRED_MARGIN_MS).is_empty():
		return
	_buff_expired_asked_ms = time_ms
	connection.send(SkillPackets.buff_expired())


## The jump, attack or pick-up key [param id] was pressed or repeated (each repeat acts again).
func _on_action_key(id: int, _repeat: bool) -> void:
	if player == null:
		return
	match id:
		KeyMapData.ACTION_JUMP:
			player.press_jump()
		KeyMapData.ACTION_ATTACK:
			player.request_attack()
		KeyMapData.ACTION_PICK_UP:
			# Dead, the key does nothing: SP 4794 sits behind HP > 0 in CW's per-drop path (live).
			if (
				not player.controller.dead and not player.keys_blocked
				and not player.is_stunned() and not player.frozen_field
			):
				field_drops.try_pick_up()


## Drops the tombstone when the character turns dead and takes it away when it revives (a character already dead
## when the map loads gets a landed one).
func _follow_death() -> void:
	var dead: bool = player.controller.dead
	if dead and not is_instance_valid(tombstone):
		var already: bool = time_ms - _entered_ms < GameClock.TICK_MS * 2
		tombstone = Tombstone.drop(space, int(player.controller.x), int(player.controller.y), already)
		# Only a fresh death plays the sound; one already lying there on entry is silent (Phase 3 audit AUD-06).
		if not already:
			Sfx.play(self, "Game/Tombstone")
		tombstone.set_meta(LifeDrawOrder.OWNER_META, player)
		tombstone.set_meta(LifeDrawOrder.SIDE_META, -1)
		var container: Node = player.get_parent()
		container.add_child(tombstone)
		LifeDrawOrder.sort(container)
	elif not dead and is_instance_valid(tombstone):
		tombstone.queue_free()
		tombstone = null


## Shows why a transfer was refused (field.md "Portals and map transfer" 10): reason 4 in a dialog, the others
## in the chat log.
func _show_transfer_refusal(reason: int, text: String) -> void:
	match reason:
		TransferPackets.CLOSED:
			text = PORTAL_CLOSED
		TransferPackets.CANNOT_GO:
			text = CANNOT_GO_THERE
		TransferPackets.CANNOT_TELEPORT:
			hud.show_notice(CANNOT_TELEPORT)
			return
		TransferPackets.TEXT, TransferPackets.TEXT_2:
			pass
		_:
			return
	if not text.is_empty():
		hud.chat_log.add_line(text, ChatType.SYSTEM)


## Whether the general battle lock holds (a recent attack or hit; not for GMs), telling the player how long
## ("You can't do that during battle…"): it keeps shops and the Cash Shop closed.
func is_battle_locked() -> bool:
	if player == null or player_stats.is_gm():
		return false
	var locked_ms: int = player.battle_lock_until_ms - Time.get_ticks_msec()
	if locked_ms <= 0:
		return false
	hud.chat_log.add_line(IN_BATTLE % ceili(locked_ms / 1000.0), ChatType.SYSTEM)
	return true


func get_own_character_id() -> int:
	return connection.character_id if connection != null else 0


## Tells the listeners which of the character's stats changed ([signal stats_changed]).
func announce_stats_changed(keys: Array) -> void:
	stats_changed.emit(keys)


## The local character's look (empty before it spawns).
func get_look() -> Array:
	return player.look if player != null else []


## Sends [param message] to the server (nothing without a connection).
func send(message: Dictionary) -> void:
	if connection != null:
		connection.send(message)


## Whether [param character_id] is the local character's (false without a connection).
func is_own(character_id: int) -> bool:
	return connection != null and character_id == connection.character_id


## The local character when [param character_id] is its id, else the other player with that id in the map (null
## when there is none).
func get_character(character_id: int) -> CharacterView:
	return remotes.get_character(character_id)


## The other player in the map named [param character_name] (any case), or null.
func find_remote_by_name(character_name: String) -> RemoteCharacter:
	return remotes.find_by_name(character_name)


## The current map's field limit flags ([member MapInfoData.field_limit]; 0 before a map loads or without info).
func get_field_limit() -> int:
	return data.info.field_limit if data != null and data.info != null else 0


## Plays the map's BGM, looping; the same track goes on uninterrupted (assumed; BGM switching isn't specced,
## re-gaps.md A3).
func _play_bgm(bgm_name: String) -> void:
	bgm.play(bgm_name)


## The field limits that act on entering: close every window, open the minimap in full.
func _apply_entry_limits() -> void:
	var limit: int = get_field_limit()
	if limit & MapInfoData.FieldLimit.CLOSE_WINDOWS:
		hud.close_all_windows()
	if limit & MapInfoData.FieldLimit.EXPAND_MINIMAP and hud.minimap != null:
		hud.minimap.set_state(MinimapWindow.State.MAX)


## Starts the NPCs placed in the map, in placement order, in the layer of their foothold (hidden ones are left
## out). The placed mobs are the server's spawn points: it spawns them.
func _spawn_life() -> void:
	for placed: Node2D in map.get_placed_life():
		var spawn: LifeData = placed.call(&"to_life_data")
		if spawn.hidden or placed is Mob:
			placed.queue_free()
			continue
		var foothold: Foothold = space.get_foothold(spawn.foothold_id)
		var container: Node2D = get_life_container(foothold.layer if foothold != null else 0)
		if placed.get_parent() != container:
			placed.reparent(container, false)
		var npc: Npc = placed
		npc.spawn(space)
		follow_layer(npc, npc.playback)
		npc.spoke.connect(npc_client.on_npc_spoke.bind(npc))
		npc.get_citizen_line = npc_client.get_citizen_line
		npcs.append(npc)
	for index: int in MapScene.LAYER_COUNT:
		LifeDrawOrder.sort(get_life_container(index))


## Starts NPC [param npc_id] standing at [param at] (a house's storage / crafting furniture; housing.md 13), on
## the foothold below it, and returns it; null without its data.
func add_npc(npc_id: int, at: Vector2i) -> Npc:
	var path: String = NpcSceneBuilder.get_scene_path(Assets.root, npc_id)
	var npc: Npc = load(path).instantiate() as Npc if ResourceLoader.exists(path) else null
	if npc == null:
		var npc_data: NpcData = Assets.npc(npc_id)
		if npc_data == null:
			return null
		npc = NpcSceneBuilder.build(npc_data)
	var foothold: Foothold = space.find_foothold_below(at.x, at.y - 1)[0]
	npc.position = Vector2(at)
	npc.foothold_id = foothold.id if foothold != null else 0
	npc.range_left = at.x
	npc.range_right = at.x
	var container: Node2D = get_life_container(foothold.layer if foothold != null else 0)
	container.add_child(npc)
	npc.spawn(space)
	follow_layer(npc, npc.playback)
	npc.spoke.connect(npc_client.on_npc_spoke.bind(npc))
	npcs.append(npc)
	LifeDrawOrder.sort(container)
	return npc


## Removes [param npc] added by [method add_npc].
func remove_npc(npc: Npc) -> void:
	npcs.erase(npc)
	if is_instance_valid(npc):
		npc.queue_free()


func _spawn_player() -> void:
	var portal: PortalData = data.find_portal(spawn_portal)
	if spawn_portal_id >= 0:
		for candidate: PortalData in data.portals:
			if candidate.id == spawn_portal_id:
				portal = candidate
		spawn_portal_id = -1
	var spawn_position := Vector2i(portal.x, portal.y - SPAWN_RAISE) if portal != null else Vector2i.ZERO
	if _transfer_chase != null:
		spawn_position = _transfer_chase
		_transfer_chase = null
	player = Player.new()
	player.name = &"Player"
	player.inventory = inventory
	if player_stats == null:
		player_stats = CharacterStats.new()
	player.stats = player_stats
	# Each map's new character keeps its Effects Settings, read from their QuestEx record (avatar.md 33a).
	player.effect_options = EffectOptions.from_record(str(quests.records.ex.get(EffectOptions.RECORD, "")))
	hud.character_stats = player_stats
	var options := GameOptions.get_options()
	if options.character_name != player_stats.character_name:
		options.load_social(player_stats.character_name)
		hud.apply_character_options()
	hud.key_router.skill_handler = func(skill: int) -> void:
		if player != null:
			player.request_skill(skill)
	player.skill_cooldowns = skill_cooldowns
	player.show_message = func(text: String) -> void:
		hud.chat_log.add_line(text, ChatType.SYSTEM)
	player.show_notice = hud.show_notice
	# Each map's new character: its party skills and Heal reach the party members.
	player.get_party_mask = remotes.get_party_mask
	hud.buff_tray.temporary = player_stats.temporary
	hud.buff_tray.get_now = func() -> int:
		return time_ms
	if not _player_look.is_empty():
		player.look = _player_look
	elif player_weapon != 0:
		player.look = player.look + [["Weapon", player_weapon]]
	get_life_container(0).add_child(player)
	player.spawn(space, spawn_position.x, spawn_position.y)
	# The tag (relative z 2) goes in first, so z-3 art restored below draws over it (map-rendering.md 14).
	player_tag = NameTag.for_character(player_stats.character_name)
	player_tag.style = player.get_ring_value("nameTag")
	player.add_child(player_tag)
	# A map change builds the tag afresh from the name alone, so the guild writes its own line back under it
	# (guild.md 9). The first map of a session has no client yet; its record arrives later and draws it then.
	if guild_client != null:
		guild_client.show_own_tag()
	# Diseases carry over a map change: their art comes back on the new character (Phase 3 audit LIF-05).
	for stat: int in TemporaryStats.DISEASES.values() + [TemporaryStats.SLOW]:
		if player_stats.temporary.regular.has(stat):
			player.set_disease_art(player_stats.temporary.get_reason(stat), true)
	player.portals = portals
	player.map_info = data.info
	player.damage_shown.connect(show_damage)
	# Controller mode re-picks the NPCs' quest icons (their pad variants; M: CW picks them at the next refresh).
	if not hud.controller.mode_changed.is_connected(quest_client.on_controller_mode):
		hud.controller.mode_changed.connect(quest_client.on_controller_mode)
	# The pouches react to a hit before the HP falls, and watch after a skill's cost (pets.md "HP / MP pouch" 6).
	player.damage_taken.connect(
		func(hp_damage: int, mp_damage: int, line: int, line_count: int) -> void:
			if pet_client != null:
				pet_client.on_hit(time_ms, hp_damage, mp_damage, line, line_count),
	)
	player.cost_paid.connect(
		func(hp_cost: int, mp_cost: int) -> void:
			if pet_client != null:
				pet_client.on_cost_paid(hp_cost, mp_cost),
	)
	player.top_layer = hud.world_overlay
	player.is_dialog_open = func() -> bool:
		return hud.is_npc_dialog_open() or hud.is_trade_window_open() or hud.is_modal_open()
	player.frozen_field = data.info != null and int(data.info.properties.get("fieldType", 0)) == TRUTH_BOOTH_FIELD_TYPE
	player.portal_entered.connect(_on_portal_entered)
	player.swung.connect(field_reactors.on_swung)
	player.seats = data.seats
	player.sit_requested.connect(
		func(seat: int, chair: int) -> void:
			send(CharacterPackets.sit(seat, chair)),
	)
	# House furniture seats (housing.md 14).
	player.furniture_sit = func() -> bool:
		return housing_client != null and housing_client.try_sit()
	player.furniture_stood.connect(
		func() -> void:
			if housing_client != null:
				housing_client.on_stood(),
	)
	# The character records its movement; each flush sends the path for the others to play back.
	player.controller.path = MovePath.new()
	player.controller.path.short_flush = true
	player.controller.path.begin(int(player.controller.x), int(player.controller.y), 0, 0)
	player.controller.move_path_sent.connect(_on_move_path_sent)
	player.controller.force_flush_check = _is_reserved_transfer_ready
	follow_layer(player, player.controller)
	player.reparent(get_life_container(player.controller.layer), false)


## Has the server spawn [member extra_mobs] on the ground near the player, alternating sides, 120 px apart.
func _spawn_extra_mobs() -> void:
	if connection == null:
		return
	for index: int in extra_mobs.size():
		@warning_ignore("integer_division")
		var offset: int = (index / 2 + 1) * 120 * (1 if index % 2 == 0 else -1)
		var x: int = int(player.controller.x) + offset
		var below: Array = space.find_foothold_below(x, int(player.controller.y) - 60)
		if below[0] != null:
			connection.send(MobPackets.debug_spawn_mob(extra_mobs[index], x, int(below[1]), (below[0] as Foothold).id))


## Hides the map and stops it (the Cash Shop shows instead), or shows it again.
func set_world_hidden(world_hidden: bool) -> void:
	if content != null:
		content.visible = not world_hidden
		content.process_mode = Node.PROCESS_MODE_DISABLED if world_hidden else Node.PROCESS_MODE_INHERIT


## Whether the local character (or its pet) may try for [param drop] ([method FieldDrops.may_pick_up]).
func may_pick_up(drop: DropView) -> bool:
	return field_drops.may_pick_up(drop)


## Moves [param node] to the life container of its controller's layer whenever that layer changes. The handler
## must not capture [param controller]: its own signal holding it would keep it (and the map's space) alive.
func follow_layer(node: Node2D, controller: MovementController) -> void:
	controller.layer_changed.connect(
		func(layer: int) -> void:
			_move_to_layer.call_deferred(node, get_life_container(layer)),
	)


func _move_to_layer(node: Node2D, container: Node2D) -> void:
	node.reparent(container, false)
	LifeDrawOrder.sort(container)


## The held messages, then the connection's.
func _receive() -> Array[Dictionary]:
	var messages: Array[Dictionary] = held_messages
	held_messages = []
	messages.append_array(connection.receive())
	return messages


## A portal teleport's BasicEff Teleport flash on the character, as a free effect: above the portals and the
## character, following it to the landing spot (a live recording; map-rendering.md 13b).
func play_teleport_effect() -> void:
	var effects: SpriteAnimationSetData = Assets.basic_effects()
	if effects != null:
		play_on_player(effects.get_animation(PlayerMobility.TELEPORT_EFFECT))


## Plays [param shown] as a free effect (z 398500: above balloons, under damage numbers) on the character, following
## it (map-rendering.md 13b). Returns the effect, or null.
func play_on_player(shown: SpriteAnimationData) -> OneShotEffect:
	if player == null or shown == null:
		return null
	var effect: OneShotEffect = OneShotEffect.play(free_effect_layer, shown, Vector2(player.shown_position))
	if effect == null:
		return null
	var follow := RemoteTransform2D.new()
	follow.update_rotation = false
	follow.update_scale = false
	player.add_child(follow)
	follow.remote_path = follow.get_path_to(effect)
	effect.tree_exiting.connect(follow.queue_free)
	return effect
