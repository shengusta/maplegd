## Draws a character from its body, head, face, hair and equipment parts.
##
## Parts are aligned through their WZ "map" points: the body's origin is the character's feet, and every
## other sprite is placed so that its first map point already known (navel, neck, hand, brow, ...) lands
## on the same point of the parts placed before it. Draw order follows the zmap layer order. Sprites face
## left; the node is mirrored when facing right.
##
## A body frame can stand for a frame of another action (its "action" and "frame"; Classic World builds 25
## skill actions such as alert2, savage and rushO this way): every part then draws that frame, for the
## redirecting frame's delay, moved by its "move" and turned by its "rotate" (degrees) about the feet.
class_name Avatar
extends Node2D

## A one-time action (an attack) reached [param index] of [param once_action] (0 when it starts).
signal once_frame_reached(once_action: StringName, index: int)

## The worn parts or the Effects Settings changed, so the layers drawn beside the avatar (the worn items' own
## effects, [ItemEffects]) need rebuilding.
signal look_changed

## Move-action to body-action names. Standing and walking take the weapon's own ([method set_parts]).
const ACTION_NAMES: Dictionary = {
	MoveAction.WALK: &"walk1",
	MoveAction.STAND: &"stand1",
	MoveAction.JUMP: &"jump",
	MoveAction.ALERT: &"alert",
	MoveAction.PRONE: &"prone",
	MoveAction.FLY: &"fly",
	MoveAction.LADDER: &"ladder",
	MoveAction.ROPE: &"rope",
	MoveAction.DEAD: &"dead",
}
## Avatar actions to a transformation's actions (avatar.md "Transformed characters" 1): sitting and alert show
## stand (live morphs never use their "sit"), swimming and flying fly; "stand" when the morph lacks one. Dead asks
## for "dead", which no live morph has, so the normal avatar shows.
const MORPH_ACTIONS: Dictionary[StringName, StringName] = {
	&"stand1": &"stand",
	&"stand2": &"stand",
	&"alert": &"stand",
	&"walk1": &"walk",
	&"walk2": &"walk",
	&"jump": &"jump",
	&"prone": &"prone",
	&"proneStab": &"prone",
	&"ladder": &"ladder",
	&"rope": &"rope",
	&"fly": &"fly",
	&"sit": &"stand",
	&"dead": &"dead",
}
## A transformation change fades the character in from alpha 0 over this long.
const MORPH_FADE_S: float = 0.5
## Climbing actions: their frames only advance while moving and they are never mirrored.
const CLIMBING_ACTIONS: Array[StringName] = [&"ladder", &"rope"]
## Actions drawn from behind, never mirrored: climbing, and a buff cast while climbing ("ladder2" / "rope2").
const BACK_VIEW_ACTIONS: Array[StringName] = [&"ladder", &"rope", &"ladder2", &"rope2"]
## Actions that play back and forth (0, 1, 2, 1, 0, ...) instead of looping: flagged "zigzag" in the client's
## action table (animation-and-effects.md 2; v83 also had ghoststand).
const PINGPONG_ACTIONS: Array[StringName] = [&"stand1", &"stand2", &"alert"]
## Items the client never draws (avatar.md 5).
const NEVER_DRAWN: Array[int] = [1002186, 1032024, 1022079, 1072153, 1082102, 1102039, 1092067, 1342069]
## Hair drawn only under a cap, and the slot codes a capless head pre-blocks (avatar.md 3, 11).
const BELOW_CAP_LAYER: StringName = &"backHairBelowCap"
const CAPLESS_BLOCKED: Array[String] = ["H4", "H5"]
## Caps are items 100xxxx; the look slots equipment loads in, by item category (id / 10000; weapons are 130 and up).
const CAP_CATEGORY: int = 100
const LOAD_SLOTS: Dictionary = {
	100: 1,
	101: 2,
	102: 3,
	103: 4,
	104: 5,
	105: 5,
	106: 6,
	107: 7,
	108: 8,
	110: 9,
	109: 10,
}
const WEAPON_LOAD_SLOT: int = 11
## Ear sprites of newer clients' heads, one per ear shape (human, elf, Mercedes, Flora); older heads draw the
## ear as part of the head. Only the avatar's [member ear] is drawn.
const EAR_SPRITES: Array[StringName] = [&"humanEar", &"ear", &"lefEar", &"highlefEar"]
## The dead look (avatar.md "dead look"): over the body's ghost only the head, face, hair, cap, face and eye
## accessories and earrings stay (item categories below), drawn with their jump frames (none has "dead"), the head on
## the ghost's neck and the face with its current expression.
const DEAD_ACTION: StringName = &"dead"
const DEAD_LOOK_ACTION: StringName = &"jump"
const DEAD_LOOK_CATEGORIES: Array[int] = [100, 101, 102, 103]
## Item categories (id / 10000) of coats, overalls and pants, and the underwear worn without them (male).
const COAT_CATEGORY: int = 104
const OVERALL_CATEGORY: int = 105
const PANTS_CATEGORY: int = 106
const DEFAULT_COAT: int = 1040000
const DEFAULT_PANTS: int = 1060000
## With the weapon slot empty the character holds this pseudo-weapon: barehands, type 39, stabbing with stabO1 /
## stabO2 (avatar.md 32; combat.md 1.6).
const BAREHANDS: int = 1392000
## The action whose cash weapon effect pieces the Jump Effects setting switches (action 29; avatar.md 33a).
const JUMP_ACTION: StringName = &"jump"

## Body first, then head; face, hair and equipment in any order.
var parts: Array[AvatarPartData] = []
## Item id → its palette dye ([Dye]): those parts draw recolored.
var dyes: Dictionary = { }
## Item id → the dye its own effect draws in ([ItemEffectLayer]), which a palette keeps apart from the item's.
var effect_dyes: Dictionary = { }
## A mixed hair / face's base part id → [the mix variant's part, the mix's ratio] ([ColorMix]).
var mixes: Dictionary = { }
var layers: AvatarLayerData
var action: StringName = &"stand1"
## The body frame shown, and the face's expression (animated on its own).
var frame_index: int = 0
var face_expression := FaceExpression.new()
## Which of [constant EAR_SPRITES] the head shows (classic characters only have human ears).
var ear: StringName = &"humanEar"
## The standing and walking actions: "stand<n>" and "walk<n>" by the weapon's "stand" and "walk" info (2 for
## most two-handed weapons), else stand1 and walk1.
var stand_action: StringName = &"stand1"
var walk_action: StringName = &"walk1"

## The last composed frame's map points ([method get_anchor]).
var _anchors: Dictionary = { }
## Position in the action's frame order (back and forth for [constant PINGPONG_ACTIONS]).
var _step: int = 0
var _elapsed_ms: float = 0.0
## The face part, or null.
var _face: AvatarPartData
## The worn cash weapon ([CashWeaponSkin]; drawn instead of the weapon, by the weapon's type), or null.
var _weapon_skin: AvatarPartData
## The type code of the weapon under [member _weapon_skin] (0 without a weapon).
var _skinned_weapon_type: int = 0
## The character's Effects Settings ([EffectOptions] bits; avatar.md 33a): what they turn off isn't drawn. Of the
## listed effects a cash weapon's effect pieces and the worn items' own effects ([ItemEffects]) are drawn, so the
## Special Effects flag is the only one carried without hiding anything (no live weapon has a particle effect);
## the info/effect trails aren't drawn yet.
var effect_options: int = EffectOptions.ALL_ON
## True while a one-time action (an attack) plays; move actions don't replace it until it ends.
var _playing_once: bool = false
## Walking frames last 100 × delay / this (Classic World: the speed stat + 20, at least 70; 100 leaves them
## as they are).
var walk_delay_speed: int = 100
## Frame delays of the current action are scaled by this (attack speed).
var _delay_scale: float = 1.0
## Sprites of the current frame as [code][priority, texture, top_left, load index, part, sprite, visible][/code],
## sorted back to front.
var _draw_list: Array = []
## The current body frame's "move" offset and "rotate" angle (degrees), applied to the whole character.
var _frame_move := Vector2i.ZERO
var _frame_rotate: float = 0.0
## The transformation drawn instead of the parts (null when not transformed).
var morph: MorphData
## The shown transformation frame's body box (its "lt" / "rb", unflipped), and the height of its action's first
## frame (its origin y).
var _morph_box := Rect2i()
var _morph_height: int = 0


func _draw() -> void:
	draw_set_transform(Vector2(_frame_move), deg_to_rad(_frame_rotate))
	for entry: Array in _draw_list:
		draw_texture(entry[1], entry[2])


## How far the current frame reaches above the character's feet (the composed image's origin height, as the
## client measures it for damage numbers, 0x4519AA).
func get_height() -> int:
	# Transformed: the origin y of the action's first frame (avatar.md "Transformed characters" 3).
	if is_morph_shown():
		return _morph_height
	var top: float = 0.0
	for entry: Array in _draw_list:
		top = minf(top, (entry[2] as Vector2).y)
	return int(-top)


## Puts on [param look] ([category, item id] pairs) with the parts it implies ([method implicit_parts], as [Player]
## dresses) and takes the Effects Settings it carries ([method EffectOptions.get_from_look]).
func wear(look: Array) -> void:
	var worn: Array = look + implicit_parts(look)
	var worn_parts: Array[AvatarPartData] = []
	mixes = { }
	effect_options = EffectOptions.get_from_look(look)
	for entry: Array in worn:
		if EffectOptions.is_look_entry(entry):
			continue
		var part: AvatarPartData = resolve_part(entry[0], int(entry[1]), mixes)
		if part != null:
			worn_parts.append(part)
	set_dyes(look)
	set_parts(worn_parts, Assets.avatar_layers())


## The parts [param look] ([category, item id] pairs) implies: the underwear a character without a coat or pants
## wears (avatar.md 4: [constant DEFAULT_COAT] without a coat or overall, [constant DEFAULT_PANTS] without pants or an
## overall; there are no genders yet, so the male items are used), and [constant BAREHANDS] without a weapon.
static func implicit_parts(look: Array) -> Array:
	var categories: Array[int] = []
	for entry: Array in look:
		@warning_ignore("integer_division")
		categories.append(int(entry[1]) / 10000)
	var implied: Array = []
	if not (COAT_CATEGORY in categories or OVERALL_CATEGORY in categories):
		implied.append(["Coat", DEFAULT_COAT])
	if not (PANTS_CATEGORY in categories or OVERALL_CATEGORY in categories):
		implied.append(["Pants", DEFAULT_PANTS])
	if not look.any(
		func(entry: Array) -> bool:
			return entry[0] == "Weapon" and not CashWeaponSkin.is_skin(int(entry[1])),
	):
		implied.append(["Weapon", BAREHANDS])
	return implied


## The part of look entry [param category] / [param id]: a mixed hair or face id ([ColorMix]) gives its base part,
## its mix variant and ratio going into [param found_mixes].
static func resolve_part(category: String, id: int, found_mixes: Dictionary) -> AvatarPartData:
	if not ColorMix.is_mixed(id):
		return Assets.avatar_part(category, id)
	var part: AvatarPartData = Assets.avatar_part(category, ColorMix.get_base(id))
	var mix: AvatarPartData = Assets.avatar_part(category, ColorMix.get_mix_id(id))
	if part != null and mix != null:
		found_mixes[part.id] = [mix, ColorMix.get_ratio(id)]
	return part


## Takes the dyes [param look] carries: its parts' and its effects'. [method wear] does this itself; a caller that
## composes the parts on its own ([PlayerLook.dress]) calls it, so the two can't drift apart and leave an effect
## drawn in the color it was made in.
func set_dyes(look: Array) -> void:
	dyes = get_look_dyes(look)
	effect_dyes = get_look_effect_dyes(look)


## The dyes [param look]'s entries carry (a third element: [Dye]'s dictionary), by item id.
static func get_look_dyes(look: Array) -> Dictionary:
	return _get_look_dyes(look, 2)


## The dyes [param look]'s entries draw their own effects in, by item id: the effect's own dye (a fourth element),
## else the item's when that carries no target flags, which is the legacy form that colors an item and its effect
## together (items.md 10 "Storage").
static func get_look_effect_dyes(look: Array) -> Dictionary:
	var found: Dictionary = _get_look_dyes(look, 3)
	for entry: Array in look:
		var item_id: int = int(entry[1])
		if found.has(item_id) or entry.size() < 3 or not entry[2] is Dictionary or not Dye.is_dyed(entry[2]):
			continue
		if int((entry[2] as Dictionary).get(Dye.FLAGS_KEY, 0)) == 0:
			found[item_id] = entry[2]
	return found


static func _get_look_dyes(look: Array, at: int) -> Dictionary:
	var found: Dictionary = { }
	for entry: Array in look:
		if entry.size() > at and entry[at] is Dictionary and Dye.is_dyed(entry[at]):
			found[int(entry[1])] = entry[at]
	return found


## Sets the parts to draw and rebuilds the current frame. A weapon picks the standing and walking actions
## ([member stand_action], [member walk_action]) when the body has them; a cash weapon is drawn in its place
## ([CashWeaponSkin]) and picks nothing.
func set_parts(new_parts: Array[AvatarPartData], new_layers: AvatarLayerData) -> void:
	parts = new_parts
	layers = new_layers
	_face = null
	_weapon_skin = null
	_skinned_weapon_type = 0
	stand_action = &"stand1"
	walk_action = &"walk1"
	for part: AvatarPartData in parts:
		if _is_face(part):
			_face = part
		elif CashWeaponSkin.is_skin(part.id):
			_weapon_skin = part
		elif _is_weapon(part):
			_skinned_weapon_type = CashWeaponSkin.get_weapon_type(part.id)
			stand_action = _body_action("stand%d" % int(part.info.get("stand", 1)), stand_action)
			walk_action = _body_action("walk%d" % int(part.info.get("walk", 1)), walk_action)
	_rebuild()
	look_changed.emit()


## The worn items whose own effects ([ItemEffects]) are drawn beside the avatar, in the order worn. Never-drawn items
## count: the earring 1032024 has no sprite at all, only its effect. Under a cash weapon (170xxxx) the skin's id is
## the one used, not the weapon's (avatar.md 33a).
func get_item_effect_ids() -> Array[int]:
	var ids: Array[int] = []
	for part: AvatarPartData in parts:
		if _weapon_skin != null and part != _weapon_skin and _is_weapon(part):
			continue
		ids.append(part.id)
	return ids


## Takes the character's Effects Settings [param options] ([EffectOptions] bits) and redraws when they changed.
func set_effect_options(options: int) -> void:
	if options != effect_options:
		effect_options = options
		_rebuild()
		look_changed.emit()


## Draws [param new_morph] instead of the parts (null to show the character again), fading in when [param fade].
func set_morph(new_morph: MorphData, fade: bool = true) -> void:
	if new_morph == morph:
		return
	morph = new_morph
	frame_index = 0
	_step = 0
	_elapsed_ms = 0.0
	_rebuild()
	if fade:
		modulate.a = 0.0
		create_tween().tween_property(self, ^"modulate:a", 1.0, MORPH_FADE_S)


## Whether the transformation is drawn now (dead shows the normal avatar: no live morph has "dead").
func is_morph_shown() -> bool:
	return morph != null and _get_morph_animation() != null


## The shown transformation frame's body box (unflipped), or an empty rect when none is drawn.
func get_morph_box() -> Rect2i:
	return _morph_box if is_morph_shown() else Rect2i()


## The transformation's animation for the current action ("stand" when it lacks one, none for dead).
func _get_morph_animation() -> SpriteAnimationData:
	var wanted: StringName = MORPH_ACTIONS.get(action, &"stand")
	var shown: SpriteAnimationData = morph.get_animation(wanted)
	if shown != null and not shown.frames.is_empty():
		return shown
	return null if wanted == DEAD_ACTION else morph.get_animation(&"stand")


## Shows expression [param expression] (a [FaceExpression] number, e.g. [constant FaceExpression.HIT]) for
## [param duration_ms] (0x451CF6).
func set_expression(expression: int, duration_ms: int) -> void:
	# Vomit is refused while prone or stabbing prone (avatar.md 24).
	if expression == FaceExpression.VOMIT and action in [&"prone", &"proneStab"]:
		return
	face_expression.set_expression(expression, duration_ms, _face)
	_rebuild()


## Switches to [param new_action] (restarting it when it changes) and mirrors for [param facing_left].
## Climbing poses show the back and are never mirrored, like in the client.
func show_action(new_action: StringName, facing_left: bool) -> void:
	scale.x = 1.0 if facing_left or new_action in BACK_VIEW_ACTIONS else -1.0
	if new_action == action:
		return
	action = new_action
	frame_index = 0
	_step = 0
	_elapsed_ms = 0.0
	_rebuild()


## Shows the avatar action that matches a packed move-action code, unless a one-time action is playing.
func show_move_action(move_action: int) -> void:
	if _playing_once:
		return
	var move: int = MoveAction.get_action(move_action)
	var shown: StringName = ACTION_NAMES.get(move, stand_action)
	if move == MoveAction.STAND:
		shown = stand_action
	elif move == MoveAction.WALK:
		shown = walk_action
	show_action(shown, MoveAction.is_facing_left(move_action))


## Plays [param once_action] once from its first frame, facing [param facing_left], with every frame delay
## scaled by [param delay_scale] (attack speed); move actions take over again after its last frame.
func play_once(once_action: StringName, facing_left: bool, delay_scale: float = 1.0) -> void:
	action = &""
	show_action(once_action, facing_left)
	_playing_once = true
	_delay_scale = delay_scale
	once_frame_reached.emit(once_action, 0)


## Returns true while a one-time action plays.
func is_playing_once() -> bool:
	return _playing_once


## Returns how long the frames of [param of_action] last at [param delay_scale], in ms.
func get_action_duration(of_action: StringName, delay_scale: float = 1.0) -> int:
	var total: int = 0
	for frame: AvatarFrameData in _action_frames(of_action):
		total += _scaled_delay(frame, delay_scale)
	return total


## The frames that time [param of_action]: the worn body's, else the action table's ([method
## Assets.avatar_action_table]), which holds every action whatever skin is worn (animation-and-effects.md 1, 3).
func _action_frames(of_action: StringName) -> Array:
	var frames: Array = parts[0].get_frames(of_action) if not parts.is_empty() else []
	if not frames.is_empty():
		return frames
	var table: AvatarPartData = Assets.avatar_action_table()
	return table.get_frames(of_action) if table != null else []


## Frame [param index] of [param of_action] in [method _action_frames], or null when there is none.
func _action_frame(of_action: StringName, index: int) -> AvatarFrameData:
	var frames: Array = _action_frames(of_action)
	if index < 0 or index >= frames.size():
		return null
	return frames[index] as AvatarFrameData


## Advances the body and face animations by [param milliseconds]; [param moving] gates climbing animations.
func advance(milliseconds: float, moving: bool = true) -> void:
	var face_changed: bool = face_expression.advance(int(milliseconds), _face)
	if _advance_body(milliseconds, moving) or face_changed:
		_rebuild()


## Steps the body frames; returns true when the shown frame changed. A one-time action ends after its last
## frame (the move action takes over on the next [method show_move_action]).
func _advance_body(milliseconds: float, moving: bool) -> bool:
	if action in CLIMBING_ACTIONS and not moving:
		return false
	var frames: Array = _body_frames()
	if frames.is_empty():
		# An action with no frames at all ends right away, so a one-time action never holds the character
		# (animation-and-effects.md 5: it ends after its last frame and the stance action takes over).
		_end_once()
		return false
	if frames.size() < 2 and not _playing_once:
		return false
	var steps: int = get_step_count(action, frames.size())
	_elapsed_ms += milliseconds
	var changed: bool = false
	while not frames.is_empty() and _elapsed_ms >= _frame_delay(frames[frame_index]):
		_elapsed_ms -= _frame_delay(frames[frame_index])
		if _playing_once and _step == steps - 1:
			_end_once()
			return false
		_step = (_step + 1) % steps
		frame_index = get_step_frame(_step, frames.size())
		changed = true
		if _playing_once:
			once_frame_reached.emit(action, frame_index)
	return changed


## Ends the one-time action, so move actions take over again.
func _end_once() -> void:
	if not _playing_once:
		return
	_playing_once = false
	_delay_scale = 1.0
	_elapsed_ms = 0.0


## How many frames [param of_action] steps through per cycle when it has [param frame_count] frames: back and
## forth (without repeating the ends) for [constant PINGPONG_ACTIONS].
static func get_step_count(of_action: StringName, frame_count: int) -> int:
	return 2 * frame_count - 2 if of_action in PINGPONG_ACTIONS and frame_count > 2 else frame_count


## The frame shown at [param step] of a cycle over [param frame_count] frames (steps past the last frame
## come back down).
static func get_step_frame(step: int, frame_count: int) -> int:
	return step if step < frame_count else 2 * frame_count - 2 - step


## How long [param frame] of the current action lasts: walking frames by [member walk_delay_speed], others by
## the attack speed's scale.
func _frame_delay(frame: Resource) -> int:
	if frame is SpriteData:
		# A morph frame without a delay advances every tick.
		var delay: int = (frame as SpriteData).delay
		return delay if delay > 0 else GameClock.TICK_MS
	if action == walk_action and not _playing_once and walk_delay_speed != 100:
		@warning_ignore("integer_division")
		return maxi(100 * absi(frame.delay) / walk_delay_speed, 1)
	return _scaled_delay(frame as AvatarFrameData, _delay_scale)


## A frame's delay at [param delay_scale]. Pieced actions' frames have negative delays: they play for the
## magnitude, and the sum of the negative ones is the action's hit time (animation-and-effects.md 3-4; not
## ported, SKL-15).
static func _scaled_delay(frame: AvatarFrameData, delay_scale: float) -> int:
	return maxi(int(absi(frame.delay) * delay_scale), 1)


func _body_frames() -> Array:
	if is_morph_shown():
		var shown: SpriteAnimationData = _get_morph_animation()
		return shown.frames if shown != null else []
	return _action_frames(action)


## The current frame's map points (navel, neck, brow, hand…) relative to the feet, unflipped.
func get_anchor(point: String) -> Vector2i:
	return _anchors.get(point, Vector2i.ZERO)


func _rebuild() -> void:
	_draw_list.clear()
	var anchors: Dictionary = { }
	_anchors = anchors
	if is_morph_shown():
		_rebuild_morph()
		return
	var show_face: bool = true
	var shown_action: StringName = action
	var shown_index: int = frame_index
	var body_frame: AvatarFrameData = _action_frame(action, frame_index)
	_frame_move = Vector2i.ZERO
	_frame_rotate = 0.0
	if body_frame != null:
		_frame_move = body_frame.get_property("move", Vector2i.ZERO)
		_frame_rotate = float(body_frame.get_property("rotate", 0))
		if body_frame.properties.has("action"):
			shown_action = StringName(body_frame.get_property("action"))
			shown_index = int(body_frame.get_property("frame", 0))
			body_frame = _action_frame(shown_action, shown_index)
	# Every part is placed from the body's map points (avatar.md 1), so an action the body cannot draw would leave
	# the parts unanchored: the stance action is drawn instead.
	if parts.is_empty() or parts[0].get_frames(shown_action).is_empty():
		shown_action = stand_action
		shown_index = 0
	if body_frame != null:
		show_face = int(body_frame.get_property("face", 1)) != 0
	# A face accessory with "invisibleFace" hides the face (avatar.md 21).
	if parts.any(
		func(part: AvatarPartData) -> bool:
			return int(part.info.get("invisibleFace", 0)) != 0,
	):
		show_face = false
	var cap: AvatarPartData = _find_cap()
	var hide_ears: bool = cap != null and int(cap.info.get("removeEar", 0)) != 0
	var dead_look: bool = shown_action == DEAD_ACTION
	for part: AvatarPartData in _in_load_order():
		var frame: AvatarFrameData = _frame_of(part, shown_action, shown_index)
		if dead_look and part != parts[0]:
			frame = _frame_of(part, DEAD_LOOK_ACTION, 0) if _stays_when_dead(part) else null
		if frame == null:
			continue
		if (_is_face(part) or _is_face_accessory(part)) and not show_face:
			continue
		# The body sprite defines the character's anchor points, so it must be placed first; the others keep the
		# frame's (WZ child) order, which breaks ties between equal z (avatar.md 9).
		var sprites: Array[AvatarSpriteData] = []
		for sprite: AvatarSpriteData in frame.sprites:
			if sprite.part_name == &"body":
				sprites.append(sprite)
		for sprite: AvatarSpriteData in frame.sprites:
			if sprite.part_name != &"body":
				sprites.append(sprite)
		# A mixed color: each sprite blended with the mix variant's same sprite.
		var mix_sprites: Dictionary = { }
		if mixes.has(part.id):
			var mix_frame: AvatarFrameData = _frame_of(mixes[part.id][0], shown_action, shown_index)
			for mix_sprite: AvatarSpriteData in (mix_frame.sprites if mix_frame != null else []):
				mix_sprites[[mix_sprite.part_name, mix_sprite.layer]] = mix_sprite
		# A cash weapon's effect pieces follow the Effects Settings; a frame is a jump frame when the action is jump
		# or its pieces come from the jump action (avatar.md 33a).
		var hide_effect_pieces: bool = (
			part == _weapon_skin
			and not CashWeaponSkin.shows_effect_pieces(
				effect_options,
				action == JUMP_ACTION or shown_action == JUMP_ACTION,
			)
		)
		for sprite: AvatarSpriteData in sprites:
			if sprite.part_name in EAR_SPRITES and (sprite.part_name != ear or hide_ears):
				continue
			if hide_effect_pieces and CashWeaponSkin.is_effect_piece(sprite.part_name):
				continue
			if sprite.layer == BELOW_CAP_LAYER and cap == null:
				continue
			var mix_sprite: AvatarSpriteData = mix_sprites.get([sprite.part_name, sprite.layer])
			var blended: Texture2D = (
				ColorMix.blend(sprite.texture, mix_sprite.texture, int(mixes[part.id][1]))
				if mix_sprite != null
				else null
			)
			_place(sprite, anchors, part, blended)
	# Back to front; a sprite loaded later draws over one on the same layer.
	_draw_list.sort_custom(
		func(a: Array, b: Array) -> bool:
			return a[0] < b[0] or (a[0] == b[0] and a[3] < b[3]),
	)
	_cover(cap != null)
	queue_redraw()


## The transformation's current frame, placed at the feet by its origin (its z ignored); its "head" point is the
## brow anchor and its lt / rb the body box.
func _rebuild_morph() -> void:
	_frame_move = Vector2i.ZERO
	_frame_rotate = 0.0
	var frames: Array = _body_frames()
	if not frames.is_empty():
		var sprite: SpriteData = frames[mini(frame_index, frames.size() - 1)]
		_draw_list.append([0, sprite.texture, -Vector2(sprite.origin), 0])
		_anchors["brow"] = sprite.get_property("head", Vector2i.ZERO)
		var top_left: Vector2i = sprite.get_property("lt", Vector2i.ZERO)
		_morph_box = Rect2i(top_left, sprite.get_property("rb", Vector2i.ZERO) - top_left)
		_morph_height = (frames[0] as SpriteData).origin.y
	queue_redraw()


## The coverage pass (avatar.md 10-14): back to front, each sprite claims the slot codes its part covers on its
## layer (the part's "vslot" ∩ the layer's smap); a code already held by a sprite of higher priority (the highest
## zmap value of its part's "islot") hides it, a lower one is hidden in its favor. Without a cap, H4 and H5 are
## blocked from the start. The face isn't in the pass.
func _cover(cap_worn: bool) -> void:
	if layers == null:
		return
	var owners: Dictionary = { }
	if not cap_worn:
		for code: String in CAPLESS_BLOCKED:
			owners[code] = null
	for entry: Array in _draw_list:
		var part: AvatarPartData = entry[4]
		var sprite: AvatarSpriteData = entry[5]
		if part == null or _is_face(part):
			continue
		var priority: int = _get_part_priority(part)
		for code: String in _get_effective_slots(part, sprite.layer):
			if not owners.has(code):
				owners[code] = entry
				continue
			var part_owner: Variant = owners[code]
			if part_owner == null or _get_part_priority(part_owner[4]) > priority:
				entry[6] = false
				break
			if _get_part_priority(part_owner[4]) < priority:
				part_owner[6] = false
				owners[code] = entry
	_draw_list = _draw_list.filter(
		func(entry: Array) -> bool:
			return entry[6],
	)


## The highest zmap priority among [param part]'s "islot" codes.
func _get_part_priority(part: AvatarPartData) -> int:
	var priority: int = -1
	for code: String in _split_codes(str(part.info.get("islot", ""))):
		priority = maxi(priority, layers.get_priority(code))
	return priority


## The slot codes [param part] covers on [param layer]: its "vslot" codes that the layer's smap lists.
func _get_effective_slots(part: AvatarPartData, layer: StringName) -> Array[String]:
	var layer_slots: Array[String] = _split_codes(str(layers.slots.get(layer, "")))
	var effective: Array[String] = []
	for code: String in _split_codes(str(part.info.get("vslot", ""))):
		if code in layer_slots:
			effective.append(code)
	return effective


static func _split_codes(codes: String) -> Array[String]:
	var split: Array[String] = []
	for index: int in range(0, codes.length() - 1, 2):
		split.append(codes.substr(index, 2))
	return split


## The worn cap, or null.
func _find_cap() -> AvatarPartData:
	for part: AvatarPartData in parts:
		@warning_ignore("integer_division")
		if part.id / 10000 == CAP_CATEGORY:
			return part
	return null


## The parts in the client's load order (avatar.md 2): body, head, then the look slots (hair, cap, face and eye
## accessories, earrings, coat, pants, shoes, gloves, cape, shield, weapon); never-drawn items are left out.
func _in_load_order() -> Array[AvatarPartData]:
	var ordered: Array[AvatarPartData] = []
	for part: AvatarPartData in parts:
		if part.id not in NEVER_DRAWN:
			ordered.append(part)
	# Stable: parts in the same slot keep their order in [member parts].
	var index_of: Dictionary[AvatarPartData, int] = { }
	for index: int in ordered.size():
		index_of[ordered[index]] = index
	ordered.sort_custom(
		func(a: AvatarPartData, b: AvatarPartData) -> bool:
			var slot_a: int = _get_load_slot(a)
			var slot_b: int = _get_load_slot(b)
			return slot_a < slot_b or (slot_a == slot_b and index_of[a] < index_of[b]),
	)
	return ordered


## Where [param part] loads: body −2, head −1, hair and face 0, then the equipment's look slot.
static func _get_load_slot(part: AvatarPartData) -> int:
	@warning_ignore("integer_division")
	var category: int = part.id / 10000
	if part.id < 10000:
		return -2
	if part.id < 20000:
		return -1
	if category < CAP_CATEGORY:
		return 0
	return WEAPON_LOAD_SLOT if category >= 130 else int(LOAD_SLOTS.get(category, WEAPON_LOAD_SLOT + 1))


## The frame [param part] draws for frame [param index] of [param of_action] (the body's, redirects resolved).
func _frame_of(part: AvatarPartData, of_action: StringName, index: int) -> AvatarFrameData:
	# A face accessory follows the face's expression unless it has the body's action (1027096, 1027097).
	if _is_face(part) or _is_face_accessory(part) and part.get_frames(of_action).is_empty():
		var face_frame: AvatarFrameData = part.get_frame(face_expression.get_action_name(), face_expression.frame_index)
		return face_frame if face_frame != null else part.get_frame(FaceExpression.FALLBACK_NAME, 0)
	var frames: Array = part.get_frames(of_action)
	# Under a cash weapon the weapon isn't drawn, whether or not the cash weapon has frames for its type
	# (avatar.md 33).
	if part == _weapon_skin:
		frames = CashWeaponSkin.get_frames(part, _skinned_weapon_type, of_action, Assets.cash_weapon_links())
	elif _weapon_skin != null and _is_weapon(part):
		return null
	if frames.is_empty():
		return null
	return frames[mini(index, frames.size() - 1)] as AvatarFrameData


## Whether [param part] stays in the dead look: the head, face, hair and [constant DEAD_LOOK_CATEGORIES].
static func _stays_when_dead(part: AvatarPartData) -> bool:
	@warning_ignore("integer_division")
	return part.id < CAP_CATEGORY * 10000 or part.id / 10000 in DEAD_LOOK_CATEGORIES


func _is_face(part: AvatarPartData) -> bool:
	return part.id >= 20000 and part.id < 30000


## Face accessories (101xxxx) mostly keep their frames by face expression, as faces do (e.g. the Battle Scar 1017000).
func _is_face_accessory(part: AvatarPartData) -> bool:
	@warning_ignore("integer_division")
	return part.id / 10000 == 101


## Weapons are items 130xxxx to 17xxxxx (one- and two-handed, ranged, and the rest).
func _is_weapon(part: AvatarPartData) -> bool:
	return part.id >= 1300000 and part.id < 1800000


## [param wanted] when the body has that action, else [param fallback].
func _body_action(wanted: String, fallback: StringName) -> StringName:
	if not parts.is_empty() and not parts[0].get_frames(StringName(wanted)).is_empty():
		return StringName(wanted)
	return fallback


func _place(
	sprite: AvatarSpriteData,
	anchors: Dictionary,
	part: AvatarPartData = null,
	texture_override: Texture2D = null,
) -> void:
	var origin_position := Vector2i.ZERO
	if not anchors.is_empty():
		for point: String in sprite.map_points:
			if anchors.has(point):
				origin_position = anchors[point] - sprite.map_points[point]
				break
	for point: String in sprite.map_points:
		if not anchors.has(point):
			anchors[point] = origin_position + sprite.map_points[point]
	var priority: int = layers.get_priority(sprite.layer) if layers != null else 0
	var texture: Texture2D = texture_override if texture_override != null else sprite.texture
	if part != null and dyes.has(part.id):
		texture = Dye.recolor(texture, dyes[part.id])
	# [priority, texture, position, load index, part, sprite, visible]
	_draw_list.append(
		[priority, texture, Vector2(origin_position - sprite.origin), _draw_list.size(), part, sprite, true]
	)
