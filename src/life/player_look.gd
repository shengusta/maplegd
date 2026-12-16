## The local character's look and totals ([Player]): the avatar built from [member Player.look], the worn weapon and
## shield, the stat totals, the shoe (movement attributes and walk pace) and the transformation.
class_name PlayerLook
extends RefCounted

## Walking frames never last longer than at this speed (Classic World, speed stat + 20).
const WALK_DELAY_MIN_SPEED: int = 70

var _player: Player
## Everything the avatar wears (the totals' stand-in without an inventory, [method compute_stats]).
var _equipment: Array[AvatarPartData] = []
## Whether the transformation state was seen once (the first one, on map entry, shows without the puff or fade).
var _morph_known: bool = false


func _init(player: Player) -> void:
	_player = player


## Takes [param appearance] ({"skin", "face", "hair"}) over the look's body, head, face and hair; the equipment
## stays.
func set_appearance(appearance: Dictionary) -> void:
	var parts: Array = AvatarLook.get_base_parts(appearance)
	_player.look = parts + _player.look.filter(
		func(entry: Array) -> bool:
			return EquipSlots.get_slot(int(entry[1])) != 0,
	)
	if _player.avatar != null:
		dress()


## Builds the avatar from [member Player.look] (and the parts it implies, [method Avatar.implicit_parts]) and works
## out the totals with it.
func dress() -> void:
	var look: Array = _player.look
	var avatar_parts: Array[AvatarPartData] = []
	_player.barehanded = look.all(
		func(entry: Array) -> bool:
			return entry[0] != "Weapon" or CashWeaponSkin.is_skin(int(entry[1])),
	)
	_player.weapon = null
	_player.shield = null
	_player.afterimage = null
	var found_mixes: Dictionary = { }
	for entry: Array in look + Avatar.implicit_parts(look):
		var part: AvatarPartData = Avatar.resolve_part(entry[0], int(entry[1]), found_mixes)
		if part != null:
			avatar_parts.append(part)
			# A cash weapon is only drawn ([CashWeaponSkin]); the weapon under it is the one held.
			if entry[0] == "Weapon" and not CashWeaponSkin.is_skin(part.id):
				_player.weapon = part
				_player.afterimage = Assets.afterimage(str(part.info.get("afterImage", "")))
			elif entry[0] == "Shield":
				_player.shield = part
	_equipment = avatar_parts
	compute_stats()
	update_shoe()
	var avatar: Avatar = _player.avatar
	avatar.set_dyes(look)
	avatar.mixes = found_mixes
	avatar.effect_options = _player.effect_options
	avatar.set_parts(avatar_parts, Assets.avatar_layers())


## Works out the totals from the worn Equip-tab items, as the server does ([method CharacterStats.compute_worn]):
## a normal item under a cash cover still counts. Without an Equip tab (debug harnesses that set [member Player.look]
## directly, or before the server has sent the inventory) the look's parts stand in.
func compute_stats() -> void:
	if not _player.inventory.has(ItemData.Tab.EQUIP):
		_player.stats.compute(_equipment, _player.weapon, _player.shield)
	else:
		_player.stats.compute_worn(_player.inventory)


## The worn equipment changed (the inventory's negative Equip / Deco positions): the look keeps the body, head,
## face and hair and takes the worn items, a cash item hiding the normal one of its slot; the totals count every
## worn normal item, hidden or not ([method compute_stats]).
func refresh_equipment() -> void:
	var new_look: Array = _player.look.filter(
		func(entry: Array) -> bool:
			return EquipSlots.get_slot(int(entry[1])) == 0,
	)
	new_look.append_array(AvatarLook.get_worn_parts(_player.inventory))
	_player.look = new_look
	if _player.avatar != null:
		dress()
		_player.avatar.show_move_action(_player.controller.move_action)


## Applies a stat change from the server (STAT_CHANGED, stat name → value) and works out the totals again; a
## level gained shows the level-up effect, a new job the JobChanged one.
func apply_stat_change(changed: Dictionary) -> void:
	var stats: CharacterStats = _player.stats
	var old_level: int = stats.level
	var old_job: int = stats.job
	for key: String in changed:
		stats.set(key, changed[key])
	compute_stats()
	update_shoe()
	if stats.level > old_level:
		var effects: SpriteAnimationSetData = Assets.basic_effects()
		if effects != null:
			OneShotEffect.play(
				_player.get_top_anchor(),
				effects.get_animation(CharacterView.LEVEL_UP_EFFECT),
				Vector2.ZERO,
			)
		Sfx.play(_player, "Game/LevelUp")
	if stats.job != old_job:
		_player.play_job_change_effect()


## Gives the character the shoe its speed and jump make in this map, and paces the walk animation (Classic World:
## walking frames last 100 × delay / max(speed + 20, 70); on maps that ignore the stats the pace follows the shoe,
## assumed).
func update_shoe() -> void:
	var controller: PlayerMovementController = _player.controller
	var stats: CharacterStats = _player.stats
	var avatar: Avatar = _player.avatar
	var field_level: int = controller.space.speed_jump_limit
	controller.attributes = MovementAttributes.for_character(
		stats.total_speed,
		stats.total_jump,
		field_level,
		stats.speed_penalty,
	)
	# A transformation's "fs" sets the walk acceleration and drag (near-instant starts and stops at 10); a
	# limitSpeedAndJump map's fixed attributes win (Phase 3 audit FLD-06).
	if avatar != null and avatar.morph != null and field_level == 0:
		var force: float = float(avatar.morph.get_info("fs", 0.0))
		if force > 0.0:
			controller.attributes.walk_acceleration = force
			controller.attributes.walk_drag = force
	var pace: int = (
		stats.get_shown_speed() + MovementAttributes.SPEED_BONUS
		if field_level == 0
		else roundi(controller.attributes.walk_speed * 100.0)
	)
	avatar.walk_delay_speed = maxi(pace, WALK_DELAY_MIN_SPEED)


## Shows the Morph stat's transformation (or the character again): on a change the character stands up, fades in
## and plays the transformation puff (no sound); not on map entry (avatar.md "Transformed characters").
func update_morph() -> void:
	var temporary: TemporaryStats = _player.stats.temporary
	var avatar: Avatar = _player.avatar
	var shown: MorphData = Assets.morph(temporary.get_n(TemporaryStats.MORPH)) if _player.is_morphed() else null
	if shown == avatar.morph:
		_morph_known = true
		return
	var entering: bool = not _morph_known
	_morph_known = true
	avatar.set_morph(shown, not entering)
	update_shoe()
	if entering:
		return
	if _player.seat.sitting:
		_player.seat.stand_up()
	_player.play_transform_puff(_player.controller.ladder_rope != null)
