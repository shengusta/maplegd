## What the local character ([Player]) and other players ([RemoteCharacter]) share on screen: the avatar drawn
## through a group, the effects owned by the character (map-rendering.md 13b), the chair layers and the user effects
## both kinds show (scroll results, quest clear, job change, a skill's use sound).
class_name CharacterView
extends FieldObject

## The character took a hit: show [param value] (0 for a miss; [param guard] for a shield block) in [param style]
## at [param at] (field coordinates), [param delay_ms] late.
signal damage_shown(value: int, style: DamageNumber.Style, at: Vector2i, critical: bool, guard: bool, delay_ms: int)

## Dark Sight draws the character at this alpha (buffs.md "Using a buff"; another player is never hidden either,
## remote-players.md 16).
const DARK_SIGHT_ALPHA: float = 128.0 / 255.0
## The puff on every transformation change, on a rope or ladder the other one (items.md "Special consumables" 1).
const TRANSFORM_EFFECT: String = "Transform"
const TRANSFORM_ON_LADDER_EFFECT: String = "TransformOnLadder"
const TRANSFORM_SOUND: String = "Game/Transform"
## The numbers of a multi-hit attack on the character stack this far apart and show this much later each.
const DAMAGE_LINE_SPACING: int = 20
const DAMAGE_STAGGER_MS: int = 200
## Effect shown on the character when it gains a level (Effect/BasicEff.img).
const LEVEL_UP_EFFECT: String = "LevelUp"
## Owned effects' default z relative to the character (map-rendering.md 13b), and the name tag's.
const SKILL_EFFECT_Z: int = 3
const JOB_CHANGED_Z: int = -1
## A basic effect drawn in front of the character (over the avatar, under the name tag).
const FRONT_EFFECT_Z: int = 1
const NAME_TAG_Z: int = 2
const JOB_CHANGED_EFFECT: String = "JobChanged"
const QUEST_CLEAR_EFFECT: String = "QuestClear"
## The scroll result effects (Effect/BasicEff.img).
const SCROLL_SUCCESS_EFFECT: String = "Enchant/Success"
const SCROLL_FAILURE_EFFECT: String = "Enchant/Failure"
## A chair layer at z −1 draws behind the character, others in front.
const CHAIR_BEHIND_Z: int = -1
## Metadata on disease art: whether it sits on the head's brow point (else the feet).
const HEAD_ANCHORED_META: StringName = &"disease_on_head"
## Curse's art hangs from the character's position (its frames are drawn high), the others' from the brow.
const CURSE_SKILL: int = 124

var avatar: Avatar
## The chair the character sits on (0 for none).
var chair_id: int = 0
## A dead character's ghost drifts in a circle around the point where it died, while the tombstone stays on that
## point (field.md "Death and revive" 1, "The ghost drifts in a circle": radius 10 px, one turn in about 2.4 s,
## counter-clockwise on screen, measured from a live capture rather than read in code). It is a drawing offset,
## not a position change, so each client animates its own dead characters and nothing is relayed. The ghost starts
## at the top of the circle, so it lifts off the spot as it dies. The name tag drifts along with it (live CW), so
## only the character's own position, and the tombstone on it, stay put.
const DEAD_ACTION: StringName = &"dead"
const DEAD_DRIFT_RADIUS: float = 10.0
const DEAD_DRIFT_MS: float = 2400.0
## A character that dies is invisible while its tombstone falls, then fades in: alpha 0 for the tomb's 880 ms fall
## (field.md "Death and revive" 1), then 0 to 1 over a second. Measured off the same 50 fps capture as the drift:
## a free linear ramp fits best from 780 ms after death over 1,210 ms, and tying the start to the tomb's landing
## costs almost nothing (rms 0.08 against 0.07, on an alpha scale of 1). The name tag doesn't fade with it.
##
## Only a character seen dying fades. One that is already dead when it comes into view draws solid, like the
## landed, silent tombstone it gets (remote-players.md 17).
const DEAD_FADE_DELAY_MS: float = 880.0
const DEAD_FADE_MS: float = 1000.0

## The avatar draws through a group, so Dark Sight's alpha and the hit flash apply to the composed character.
var _avatar_group := CanvasGroup.new()
var _chair_layers: Array[Node] = []
## The effect item (501xxxx) shown on the character (0 for none) and its layer.
var effect_item_id: int = 0
var _effect_layer: EffectItemLayer
## The worn items' own effects ([ItemEffectLayer]), one per worn item that has one.
var _item_effect_layers: Array[ItemEffectLayer] = []
## How far into its circle a dead ghost has drifted, −1 while the character is alive.
var _dead_drift_ms: float = -1.0
## Whether the character has been seen alive: a character that comes into view dead never fades in.
var _seen_alive: bool = false
## The avatar's tint without the death fade, and the fade itself; [method tint_avatar] multiplies the two.
var _avatar_tint := Color.WHITE
var _death_fade: float = 1.0
## The worn weapon's afterimage (trails and ranges), or null.
var afterimage: AfterimageData
## The afterimage set the trail draws from: the weapon mastery (animation-and-effects.md 9). The player sets it from
## its stats ([method _get_afterimage_set]), a remote character from its attack message.
var afterimage_set: int = 0
## The swing sound waiting for its afterimage ("" when none).
var _swing_sfx: String = ""


func _process(delta: float) -> void:
	super._process(delta)
	_drift_dead(delta)


## Drifts a dead character's ghost and its name tag around the point it died on, fading the ghost in as it dies,
## and puts both back on the character's feet once it revives. The character's effects and the tombstone keep to
## its own position.
func _drift_dead(delta: float) -> void:
	if avatar == null or avatar.action != DEAD_ACTION:
		_seen_alive = true
		if _dead_drift_ms >= 0.0:
			_dead_drift_ms = -1.0
			_offset_ghost(Vector2.ZERO)
			_set_death_fade(1.0)
		return
	# Read before the clock starts: a character already dead on its first frame was not seen dying.
	var dying: bool = _seen_alive
	_dead_drift_ms = maxf(_dead_drift_ms, 0.0) + delta * 1000.0
	var turn: float = TAU * _dead_drift_ms / DEAD_DRIFT_MS
	# Centered on the death point, from the top of the circle and counter-clockwise (screen y grows downward).
	_offset_ghost(Vector2(-sin(turn), -cos(turn)) * DEAD_DRIFT_RADIUS)
	if dying:
		_set_death_fade(clampf((_dead_drift_ms - DEAD_FADE_DELAY_MS) / DEAD_FADE_MS, 0.0, 1.0))


## Draws the avatar and the name tag [param drift] from the character's position.
func _offset_ghost(drift: Vector2) -> void:
	_avatar_group.position = drift
	for child: Node in get_children():
		if child is NameTag:
			(child as NameTag).position = drift


func _set_death_fade(fade: float) -> void:
	if is_equal_approx(fade, _death_fade):
		return
	_death_fade = fade
	tint_avatar(_avatar_tint)


## Whether the character faces left (overridden by each kind).
func is_facing_left() -> bool:
	return false


## Where the character's own sounds play from: null for full volume (the local character), else a point heard by
## distance (another player's).
func _sound_at() -> Variant:
	return null


## Where the character's damage numbers show: above the top of its current frame (0x92EC50).
func get_damage_number_point() -> Vector2i:
	return shown_position - Vector2i(0, avatar.get_height())


## Shows a violet number for damage the character took ([param value] 0: "Miss", or "guard" for a shield block when
## [param guard]); line [param line] of a multi-hit attack stands [constant DAMAGE_LINE_SPACING] px × line higher
## and shows [constant DAMAGE_STAGGER_MS] × line late (animation-and-effects.md 16-17).
func show_damage_taken(value: int, guard: bool, line: int = 0) -> void:
	damage_shown.emit(
		value,
		DamageNumber.Style.TAKEN,
		get_damage_number_point() - Vector2i(0, DAMAGE_LINE_SPACING * line),
		false,
		guard,
		DAMAGE_STAGGER_MS * line,
	)


## Picks the swing sound of [param weapon] (its info/sfx; barehands without a weapon) and plays it now when the
## weapon has no afterimage; otherwise it waits for the trail (audio.md 12; Phase 3 audit AUD-03).
func start_swing_sound(weapon: AvatarPartData) -> void:
	var sfx: String = str(weapon.info.get("sfx", "")) if weapon != null else "barehands"
	_swing_sfx = "Weapon/%s/Attack" % sfx if not sfx.is_empty() else ""
	if afterimage == null and not _swing_sfx.is_empty():
		Sfx.play(self, _swing_sfx, 0, _sound_at())
		_swing_sfx = ""


## Plays the weapon's trail for [param once_action] when it reaches body frame [param index], on the
## character and mirrored with it (from [member afterimage_set], set 0 when that set has no trail), with the waiting
## swing sound.
func _on_attack_frame(once_action: StringName, index: int) -> void:
	if afterimage == null:
		return
	var bucket: int = _get_afterimage_set()
	var trail: SpriteAnimationData = afterimage.get_trail(bucket, once_action, index)
	if trail == null and bucket != 0:
		trail = afterimage.get_trail(0, once_action, index)
	if trail != null:
		OneShotEffect.play(self, trail, Vector2.ZERO, avatar.scale.x < 0.0)
		if not _swing_sfx.is_empty():
			Sfx.play(self, _swing_sfx, 0, _sound_at())
			_swing_sfx = ""


func _get_afterimage_set() -> int:
	return afterimage_set


## The sound an attack skill plays on each mob it hits: its "Hit" when the client has one, else "" (the mob's
## Damage plays instead).
static func get_skill_hit_sound(skill_id: int) -> String:
	var skill_hit: String = "Skill/%07d/Hit" % skill_id
	if Assets.sound(skill_hit) != null or Assets.sound(skill_hit + "/0") != null:
		return skill_hit
	return ""


## The transformation puff (BasicEff's Transform, TransformOnLadder on a rope or ladder: [param on_ladder]), on
## the character and flipped with it, with Game.img/Transform (live, changing back too; the
## spec has morph items silent).
func play_transform_puff(on_ladder: bool) -> void:
	Sfx.play(self, TRANSFORM_SOUND, 0, _sound_at())
	var effects: SpriteAnimationSetData = Assets.basic_effects()
	if effects != null:
		var effect: String = TRANSFORM_ON_LADDER_EFFECT if on_ladder else TRANSFORM_EFFECT
		OneShotEffect.play(self, effects.get_animation(effect), Vector2.ZERO, not is_facing_left())


## Makes [param node] (outside the character) follow the character's position, and leave with it.
func _attach_follower(node: Node2D) -> void:
	var follow := RemoteTransform2D.new()
	follow.update_rotation = false
	follow.update_scale = false
	add_child(follow)
	follow.remote_path = follow.get_path_to(node)
	node.tree_exiting.connect(follow.queue_free)
	tree_exiting.connect(node.queue_free)


## Tints the composed avatar with [param color] (the hit flash, Dark Sight's alpha).
func tint_avatar(color: Color) -> void:
	_avatar_tint = color
	# self_modulate: a CanvasGroup's modulate also reaches its children, so it would apply twice (0x80 → ¼).
	_avatar_group.self_modulate = Color(color.r, color.g, color.b, color.a * _death_fade)


## Puts [param shown] in the avatar group (once, at spawn).
func _add_avatar(shown: Avatar) -> void:
	avatar = shown
	_avatar_group.name = &"AvatarGroup"
	add_child(_avatar_group)
	_avatar_group.add_child(avatar)
	# The worn items' effects follow the look and the Effects Settings, both of which it reports.
	avatar.look_changed.connect(show_item_effects)


## Rebuilds the worn items' own effect layers (avatar.md 33a; [ItemEffectLayer]): one per worn item that has an
## Effect/ItemEff.img effect, in the order worn. Each layer picks its state and its place by the character's
## action on its own, so only a look or Effects Settings change comes through here.
func show_item_effects() -> void:
	for layer: ItemEffectLayer in _item_effect_layers:
		layer.queue_free()
	_item_effect_layers.clear()
	_item_effect_layers = ItemEffectLayer.build_for(avatar, self, _place_item_effect)


## Puts item effect [param layer] among the character's layers for its state's [param relative] z: behind the
## avatar below 0, else in front of it (an ItemEff z stays within the character's own layers, −3 to 2 live, so it
## never reaches the field's life layer the way an owned effect's does).
func _place_item_effect(layer: ItemEffectLayer, relative: int) -> void:
	# The index the avatar group has without the layer, which is where move_child counts from.
	var group: int = _avatar_group.get_index()
	if layer.get_index() < group:
		group -= 1
	move_child(layer, group if relative < 0 else group + 1)


## The chair's layers ("effect", "effect2"): behind (z −1) or in front, at the feet or (pos 1) the head, flipped with
## the character. The head point is the sit pose's "brow" map point (matched to a live chair).
func show_chair() -> void:
	for layer: Node in _chair_layers:
		layer.queue_free()
	_chair_layers.clear()
	var item: ItemData = Assets.item(chair_id) if chair_id != 0 else null
	if item == null:
		return
	var facing_left: bool = is_facing_left()
	for index: int in item.effects.size():
		var setting: Dictionary = item.effect_settings[index] if index < item.effect_settings.size() else { }
		var layer := SpriteAnimationPlayer.new()
		layer.animation = item.effects[index]
		if int(setting.get("pos", 0)) == 1:
			# The sit pose's head point: the "brow" map point (matches a live chair; M).
			avatar.show_action(&"sit", facing_left)
			var head := Vector2(avatar.get_anchor("brow"))
			layer.position = Vector2(head.x if facing_left else -head.x, head.y)
		layer.scale.x = 1.0 if facing_left else -1.0
		add_child(layer)
		# Behind (z −1): right before the avatar among the character's layers; in front: after it.
		if int(setting.get("z", 0)) == CHAIR_BEHIND_Z:
			move_child(layer, _avatar_group.get_index())
		_chair_layers.append(layer)


## Shows effect item [param item_id] on the character (0 takes it off; ui-windows.md item keys, 501): its
## "effect/default" loops behind the body (z −1) at the head ([EffectItemLayer]).
func set_effect_item(item_id: int) -> void:
	effect_item_id = item_id
	if is_instance_valid(_effect_layer):
		_effect_layer.queue_free()
	_effect_layer = null
	var item: ItemData = Assets.item(item_id) if item_id != 0 else null
	if item == null or item.effects.is_empty() or avatar == null:
		return
	_effect_layer = EffectItemLayer.new()
	_effect_layer.name = &"EffectItem"
	_effect_layer.animation = item.effects[0]
	_effect_layer.avatar = avatar
	_effect_layer.is_facing_left = is_facing_left
	add_child(_effect_layer)
	# Behind the body: right before the avatar among the character's layers.
	move_child(_effect_layer, _avatar_group.get_index())


## A scroll result on this character (items.md "Scrolling" 4): BasicEff's Enchant/Success (else Enchant/Failure)
## once in front of the body (z 3), flipped with it; the local character also hears EnchantSuccess / EnchantFailure.
func play_scroll_result(succeeded: bool, local: bool) -> void:
	var effects: SpriteAnimationSetData = Assets.basic_effects()
	var shown: String = SCROLL_SUCCESS_EFFECT if succeeded else SCROLL_FAILURE_EFFECT
	if effects != null and effects.animations.has(shown):
		_play_owned_effect(effects.get_animation(shown), not is_facing_left(), SKILL_EFFECT_Z)
	if local:
		Sfx.play(self, "Game/EnchantSuccess" if succeeded else "Game/EnchantFailure")


## BasicEff's [param effect_name] with [param sound]: just behind the character (the citizenship effects), or in
## front of it with [param in_front] (the crafting ones; live), unless its art sets its own z.
func play_basic_effect(effect_name: String, sound: String, in_front: bool = false) -> void:
	Sfx.play(self, sound)
	var effects: SpriteAnimationSetData = Assets.basic_effects()
	if effects != null and effects.animations.has(effect_name):
		_play_owned_effect(effects.get_animation(effect_name), false, FRONT_EFFECT_Z if in_front else JOB_CHANGED_Z)


## The quest-clear user effect: the QuestClear sound, and BasicEff's "QuestClear" just behind the character (z −1,
## map-rendering.md 13b) when the client has it (CW's BasicEff.img has no such node: the art is with the RE).
func play_quest_clear() -> void:
	Sfx.play(self, "Game/QuestClear")
	var effects: SpriteAnimationSetData = Assets.basic_effects()
	if effects != null and effects.animations.has(QUEST_CLEAR_EFFECT):
		_play_owned_effect(effects.get_animation(QUEST_CLEAR_EFFECT), false, JOB_CHANGED_Z)


## The job-change effect: the JobChanged sound and BasicEff's "JobChanged" just behind the character.
func play_job_change_effect() -> void:
	Sfx.play(self, "Game/JobChanged")
	var effects: SpriteAnimationSetData = Assets.basic_effects()
	if effects == null:
		return
	_play_owned_effect(effects.get_animation(JOB_CHANGED_EFFECT), false, JOB_CHANGED_Z)


## A party buff or Heal reached this character (buffs.md, user effect type 4): the skill's "affected" once, owned by
## the character at z 3, flipped with it.
func play_affected(skill_id: int) -> void:
	var skill: SkillData = Assets.skill(skill_id)
	if skill != null and skill.affected != null:
		play_skill_effect(skill.affected, not is_facing_left())


## A skill's "Use" sound at its level ("skillLevel/<n>/Use"), else its own (audio.md 13), at full volume, or by
## distance from [param at] (another player's).
func play_skill_use_sound(skill_id: int, skill_level: int, at: Variant = null) -> void:
	var leveled: String = "Skill/%07d/skillLevel/%d/Use" % [skill_id, skill_level]
	var shown: String = leveled if Assets.has_exact_sound(leveled) else "Skill/%07d/Use" % skill_id
	if Assets.has_exact_sound(shown):
		Sfx.play(self, shown, 0, at)


## FinalAttack (CTS 101) was set to [param skill_id], on this character or another (remote-players.md 16): the skill's
## "Use2" at level 1 (else its own) and its effect1 play on the character (audio.md 13); the local character can then
## cast the skill by hand while the stat lasts. Another player shows only the effect ([param local] false; the RE
## names no sound for it).
func play_final_attack_ready(skill_id: int, local: bool = true) -> void:
	var leveled: String = "Skill/%07d/skillLevel/1/Use2" % skill_id
	var shown: String = leveled if Assets.has_exact_sound(leveled) else "Skill/%07d/Use2" % skill_id
	if local and Assets.has_exact_sound(shown):
		Sfx.play(self, shown)
	var skill: SkillData = Assets.skill(skill_id)
	# The proc plays the skill's effect1, not its cast effect (skills.md 41, corrected 2026-10-24).
	if skill != null and skill.effect1 != null:
		play_skill_effect(skill.effect1, not is_facing_left())


## Shows or removes the looping art of the disease mob skill [param reason] (id | level << 16; buffs.md 9): in
## front of the character, at the brow point (pos 1) or, for Curse (124), its position.
func set_disease_art(reason: int, shown: bool) -> void:
	var key: StringName = StringName("Disease%d" % reason)
	var old: Node = get_node_or_null(NodePath(key))
	if not shown:
		if old != null:
			old.queue_free()
		return
	if old != null:
		return
	var skill: MobSkillData = Assets.mob_skill(reason & 0xFFFF, reason >> 16)
	if skill == null or skill.affected == null:
		return
	var art := SpriteAnimationPlayer.new()
	art.name = key
	art.animation = skill.affected
	# Curse sits at the feet; the others on the head's brow point (pos 1).
	art.set_meta(HEAD_ANCHORED_META, reason & 0xFFFF != CURSE_SKILL)
	add_child(art)
	_place_disease_art()


## Keeps the disease art on the head and flipped with facing as the character turns and its frames change
## (buffs.md 9; Phase 3 audit LIF-05).
func _place_disease_art() -> void:
	var facing_left: bool = is_facing_left()
	var head := Vector2(avatar.get_anchor("brow"))
	for child: Node in get_children():
		if not child.has_meta(HEAD_ANCHORED_META):
			continue
		var art := child as SpriteAnimationPlayer
		var on_head: bool = bool(child.get_meta(HEAD_ANCHORED_META))
		art.position = Vector2(head.x if facing_left else -head.x, head.y) if on_head else Vector2.ZERO
		art.scale.x = 1.0 if facing_left else -1.0


## Plays skill art [param shown] owned by the character at the skill opacity (mine for the local character).
func play_skill_effect(shown: SpriteAnimationData, mirrored: bool) -> OneShotEffect:
	var effect: OneShotEffect = _play_owned_effect(shown, mirrored, SKILL_EFFECT_Z)
	if effect != null:
		effect.modulate.a = GameOptions.get_skill_alpha(self is Player)
	return effect


## Plays what a cast of [param skill] shows. The cast fills two independent effect slots in one pass, slot 1 from
## the skill's "effect" and slot 2 from its "effect0" (skills.md 51): nothing picks between them, both start in the
## same frame and then run their own frames, and a skill without an "effect0" just leaves slot 2 empty. Both are
## mirrored with the caster's facing and take their z from their own node, so Steal's effect0 (z -1) draws behind
## the body while its effect draws in front (skills.md 52).
func play_skill_cast_effect(skill: SkillData, mirrored: bool) -> void:
	play_skill_effect(skill.effect, mirrored)
	play_skill_effect(skill.effect0, mirrored)


## Plays [param shown] as an effect owned by the character (map-rendering.md 13b): at the character's z + the
## effect node's own "z", else [param default_z]. Below 0 it draws behind the avatar; below the name tag's 2 between
## them; from 2 up it leaves the character for its life layer, sorted at the character's key + z (so +3 skill
## effects cover same-group drops), following the character.
func _play_owned_effect(shown: SpriteAnimationData, mirrored: bool, default_z: int) -> OneShotEffect:
	if shown == null:
		return null
	var relative: int = int(shown.properties.get("z", default_z))
	var container: Node = get_parent()
	if relative < NAME_TAG_Z or container == null:
		var effect: OneShotEffect = OneShotEffect.play(self, shown, Vector2.ZERO, mirrored)
		if effect != null:
			move_child(effect, _avatar_group.get_index() + (0 if relative < 0 else 1))
		return effect
	var owned: OneShotEffect = OneShotEffect.play(container, shown, position, mirrored)
	if owned == null:
		return null
	owned.set_meta(LifeDrawOrder.OWNER_META, self)
	owned.set_meta(LifeDrawOrder.RELATIVE_Z_META, relative)
	_attach_follower(owned)
	LifeDrawOrder.sort(container)
	return owned
