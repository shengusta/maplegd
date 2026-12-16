## A worn item's own effect (avatar/item_effects.gd, life/item_effect_layer.gd;
## avatar.md 33a): the state picked by the character's action, the Effects
## Settings flag each slot's effect obeys, where and in what order the layer
## draws, and that it never counts towards the avatar's height.
extends "res://test/fixtures/cw_test.gd"

## The three live Classic World items with an Effect/ItemEff.img effect.
const CLOUDS_CAPE: int = 1107010
const TANIA_CLOAK: int = 1107063
const FIREFLY_EARRINGS: int = 1032024
## The first item effect with a state for every attack action (CW v3.0).
const ICY_SWEET_PENGUIN: int = 1107028
const BASE_LOOK: Array = [["", 2000], ["", 12000], ["Face", 20000], ["Hair", 30000]]


func _options(off: Array) -> int:
	var options: int = EffectOptions.ALL_ON
	for flag: EffectOptions.Flag in off:
		options = EffectOptions.with_flag(options, flag, false)
	return options


## A character view wearing [param worn], with its effect layers built.
func _dress(worn: Array, options: int = EffectOptions.ALL_ON) -> CharacterView:
	var character: CharacterView = add_child_autofree(CharacterView.new())
	character.call(&"_add_avatar", Avatar.new())
	character.avatar.wear(EffectOptions.put_in_look(BASE_LOOK + worn, options))
	return character


## The item ids of the effect layers [param character] shows now, in draw order.
func _layer_ids(character: CharacterView) -> Array:
	var ids: Array = []
	for child: Node in character.get_children():
		if child is ItemEffectLayer and not child.is_queued_for_deletion():
			ids.append((child as ItemEffectLayer).item_id)
	return ids


## Where the avatar group sits among the character's layers.
func _group_index(character: CharacterView) -> int:
	return character.get_node(^"AvatarGroup").get_index()


func _layer_of(character: CharacterView, item_id: int) -> ItemEffectLayer:
	for child: Node in character.get_children():
		if child is ItemEffectLayer and (child as ItemEffectLayer).item_id == item_id:
			return child as ItemEffectLayer
	return null


## Shows [param action] and lets the layers follow it.
func _act(character: CharacterView, action: StringName, facing_left: bool = true) -> void:
	character.avatar.show_action(action, facing_left)
	for child: Node in character.get_children():
		if child is ItemEffectLayer:
			(child as ItemEffectLayer).follow()


func test_the_set_holds_the_live_items() -> void:
	var effects: SpriteAnimationSetData = Assets.item_effects()
	assert_not_null(effects)
	var keys: Array = effects.animations.keys()
	keys.sort()
	assert_eq(
		keys,
		[
			"1032024/backDefault",
			"1032024/default",
			"1107010/default",
			"1107010/ladder",
			"1107010/ladder2",
			"1107010/prone",
			"1107010/proneStab",
			"1107010/rope",
			"1107010/rope2",
			"1107028/alert",
			"1107028/default",
			"1107028/jump",
			"1107028/prone",
			"1107028/proneStab",
			"1107028/shoot1",
			"1107028/shoot2",
			"1107028/shootF",
			"1107028/stabO1",
			"1107028/stabO2",
			"1107028/stabOF",
			"1107028/stabT1",
			"1107028/stabT2",
			"1107028/stabTF",
			"1107028/swingO1",
			"1107028/swingO2",
			"1107028/swingO3",
			"1107028/swingOF",
			"1107028/swingP1",
			"1107028/swingP2",
			"1107028/swingPF",
			"1107028/swingT1",
			"1107028/swingT2",
			"1107028/swingT3",
			"1107028/swingTF",
			"1107028/walk1",
			"1107028/walk2",
			"1107063/default",
			"1107063/ladder",
			"1107063/rope",
		],
	)


## An effect with the full action set follows the character's attacks, not just its standing poses.
func test_an_attack_effect_follows_every_swing() -> void:
	var effects: SpriteAnimationSetData = Assets.item_effects()
	for action: StringName in [&"swingO1", &"swingT3", &"stabOF", &"shoot1", &"shootF", &"prone", &"walk2"]:
		assert_eq(ItemEffects.get_state(effects, ICY_SWEET_PENGUIN, action), action, "penguin: %s" % action)
	# The capes have no attack state of their own: the standing one stands in.
	assert_eq(ItemEffects.get_state(effects, CLOUDS_CAPE, &"swingO1"), &"default")


func test_the_state_follows_the_action_and_falls_back() -> void:
	var effects: SpriteAnimationSetData = Assets.item_effects()
	# The action's own state when the effect has it.
	for action: StringName in [&"prone", &"proneStab", &"ladder", &"ladder2", &"rope", &"rope2"]:
		assert_eq(ItemEffects.get_state(effects, CLOUDS_CAPE, action), action, "clouds cape: %s" % action)
	for action: StringName in [&"stand1", &"walk1", &"jump", &"alert", &"sit", &"dead", &"swingO1"]:
		assert_eq(ItemEffects.get_state(effects, CLOUDS_CAPE, action), &"default", "clouds cape: %s" % action)
	# The Tania Cloak has no prone state: default. Its climbing states are its own.
	assert_eq(ItemEffects.get_state(effects, TANIA_CLOAK, &"prone"), &"default")
	assert_eq(ItemEffects.get_state(effects, TANIA_CLOAK, &"ladder"), &"ladder")
	assert_eq(ItemEffects.get_state(effects, TANIA_CLOAK, &"rope"), &"rope")
	assert_eq(ItemEffects.get_state(effects, TANIA_CLOAK, &"rope2"), &"default", "no rope2: default")
	# Only the earring has backDefault: every pose seen from behind takes it, the others default.
	for action: StringName in Avatar.BACK_VIEW_ACTIONS:
		assert_eq(ItemEffects.get_state(effects, FIREFLY_EARRINGS, action), &"backDefault", "earrings: %s" % action)
	assert_eq(ItemEffects.get_state(effects, FIREFLY_EARRINGS, &"stand1"), &"default")
	assert_eq(ItemEffects.get_state(effects, FIREFLY_EARRINGS, &"prone"), &"default")
	# An item without an effect has no state at all.
	assert_eq(ItemEffects.get_state(effects, 1102040, &"stand1"), &"")


func test_frames_keep_their_delays() -> void:
	var effects: SpriteAnimationSetData = Assets.item_effects()
	# animation-and-effects.md 192: 120 ms where the data has no delay; the Tania Cloak's own 90 ms where it has.
	var clouds: SpriteAnimationData = effects.get_animation("1107010/default")
	assert_eq((clouds.frames[0] as SpriteData).delay, 120)
	var tania: SpriteAnimationData = effects.get_animation("1107063/default")
	assert_eq(tania.frames.size(), 18)
	for frame: SpriteData in tania.frames:
		assert_eq(frame.delay, 90)


func test_each_slots_effect_obeys_its_own_flag() -> void:
	var effects: SpriteAnimationSetData = Assets.item_effects()
	var cape: SpriteAnimationData = effects.get_animation("1107063/default")
	var earrings: SpriteAnimationData = effects.get_animation("1032024/default")
	# Cape (slot 9) by Cape, cap (1) by Hat, weapon (11) by Default Effects.
	assert_eq(ItemEffects.TOGGLE_BY_SLOT[EquipSlots.CAPE], EffectOptions.Flag.CAPE)
	assert_eq(ItemEffects.TOGGLE_BY_SLOT[EquipSlots.CAP], EffectOptions.Flag.CAP)
	assert_eq(ItemEffects.TOGGLE_BY_SLOT[EquipSlots.WEAPON], EffectOptions.Flag.WP_NORMAL)
	assert_false(ItemEffects.is_shown(TANIA_CLOAK, _options([EffectOptions.Flag.CAPE]), cape))
	assert_true(ItemEffects.is_shown(TANIA_CLOAK, _options([EffectOptions.Flag.CAP]), cape))
	assert_true(ItemEffects.is_shown(TANIA_CLOAK, _options([EffectOptions.Flag.WP_NORMAL]), cape))
	# The earring's slot has no flag: nothing hides it.
	for flag: EffectOptions.Flag in EffectOptions.Flag.values():
		assert_true(ItemEffects.is_shown(FIREFLY_EARRINGS, _options([flag]), earrings), "earrings, flag %d" % flag)


func test_ignore_effect_option_keeps_the_effect_on() -> void:
	# No live item has the key, so this is only a guard (avatar.md 33a).
	var kept := SpriteAnimationData.new()
	kept.properties = { ItemEffects.IGNORE_OPTION: 1 }
	assert_true(ItemEffects.is_shown(TANIA_CLOAK, _options([EffectOptions.Flag.CAPE]), kept))


func test_the_worn_items_effects_are_drawn_for_the_cash_weapon() -> void:
	var avatar: Avatar = add_child_autofree(Avatar.new())
	avatar.wear(BASE_LOOK + [["Cape", TANIA_CLOAK], ["Accessory", FIREFLY_EARRINGS]])
	var ids: Array[int] = avatar.get_item_effect_ids()
	assert_true(TANIA_CLOAK in ids, "the cape")
	assert_true(FIREFLY_EARRINGS in ids, "the never-drawn earring: its effect is all it has")
	# Under a cash weapon the skin's id is used, not the weapon's.
	avatar.wear(BASE_LOOK + [["Weapon", 1302000], ["Weapon", 1702030]])
	ids = avatar.get_item_effect_ids()
	assert_true(1702030 in ids)
	assert_false(1302000 in ids)


func test_the_layer_shows_the_state_of_the_current_action() -> void:
	var character: CharacterView = _dress([["Cape", TANIA_CLOAK]])
	assert_eq(_layer_ids(character), [TANIA_CLOAK])
	var layer: ItemEffectLayer = _layer_of(character, TANIA_CLOAK)
	var effects: SpriteAnimationSetData = Assets.item_effects()
	_act(character, &"stand1")
	assert_true(layer.visible)
	assert_same(layer.animation, effects.get_animation("1107063/default"))
	assert_true(layer.get_index() < _group_index(character), "z −2: behind the avatar")
	_act(character, &"rope")
	assert_same(layer.animation, effects.get_animation("1107063/rope"))
	assert_true(layer.get_index() > _group_index(character), "z 2 on a rope: in front")
	_act(character, &"stand1")
	assert_true(layer.get_index() < _group_index(character), "behind the avatar again")
	_act(character, &"prone")
	assert_same(layer.animation, effects.get_animation("1107063/default"), "no prone state")


func test_the_cape_flag_hides_the_layer() -> void:
	var character: CharacterView = _dress([["Cape", TANIA_CLOAK]])
	var layer: ItemEffectLayer = _layer_of(character, TANIA_CLOAK)
	_act(character, &"stand1")
	assert_true(layer.visible, "Cape on")
	character.avatar.set_effect_options(_options([EffectOptions.Flag.CAPE]))
	# The look change rebuilds the layers: the cape has nothing to show.
	layer = _layer_of(character, TANIA_CLOAK)
	if layer != null:
		layer.follow()
		assert_false(layer.visible, "Cape off")
	# The other flags leave it alone.
	character.avatar.set_effect_options(_options([EffectOptions.Flag.CAP, EffectOptions.Flag.WP_NORMAL]))
	_act(character, &"stand1")
	layer = _layer_of(character, TANIA_CLOAK)
	assert_not_null(layer)
	assert_true(layer != null and layer.visible, "Hat and Default Effects off: the cape still shows")


func test_the_layer_hangs_from_the_head_only_with_pos_1() -> void:
	var character: CharacterView = _dress([["Cape", CLOUDS_CAPE], ["Cape", TANIA_CLOAK]])
	_act(character, &"stand1", true)
	var head := Vector2(character.avatar.get_anchor("brow"))
	assert_ne(head, Vector2.ZERO, "the stance has a brow point")
	# The clouds cape's states carry pos 1, the Tania Cloak's none.
	assert_eq(_layer_of(character, CLOUDS_CAPE).position, head)
	assert_eq(_layer_of(character, TANIA_CLOAK).position, Vector2.ZERO)
	# Facing right mirrors the layer and the unflipped map point with it.
	_act(character, &"stand1", false)
	assert_eq(_layer_of(character, CLOUDS_CAPE).scale.x, -1.0)
	assert_eq(_layer_of(character, CLOUDS_CAPE).position, Vector2(-head.x, head.y))
	# A climbing pose shows the back and is never mirrored.
	_act(character, &"ladder", false)
	assert_eq(_layer_of(character, TANIA_CLOAK).scale.x, 1.0)


func test_the_effect_does_not_change_the_avatars_height() -> void:
	var plain: CharacterView = _dress([])
	var caped: CharacterView = _dress([["Cape", TANIA_CLOAK]])
	for action: StringName in [&"stand1", &"walk1", &"prone", &"ladder", &"rope", &"jump"]:
		_act(plain, action)
		_act(caped, action)
		assert_eq(
			caped.avatar.get_height(),
			plain.avatar.get_height(),
			"%s: the effect is no part of the avatar" % action,
		)
	# The layer is a sibling of the avatar group, not a part of the avatar.
	var layer: ItemEffectLayer = _layer_of(caped, TANIA_CLOAK)
	assert_eq(layer.get_parent(), caped)
	assert_eq(caped.avatar.get_child_count(), plain.avatar.get_child_count())


func test_a_transformed_character_hides_its_item_effects() -> void:
	var character: CharacterView = _dress([["Cape", TANIA_CLOAK]])
	_act(character, &"stand1")
	var layer: ItemEffectLayer = _layer_of(character, TANIA_CLOAK)
	assert_true(layer.visible)
	character.avatar.set_morph(Assets.morph(1), false)
	layer.follow()
	assert_false(layer.visible, "a morph hides the equip effects")
	character.avatar.set_morph(null, false)
	layer.follow()
	assert_true(layer.visible)


## A palette colors a worn item's own effect, not just the item (items.md 10: the dye's target flag 2). The Tania
## Cloak's wings are drawn black and red, so a dyed one has to come out some other color.
func test_a_palette_colors_the_items_own_effect() -> void:
	var dye: Dictionary = { "range": 0, "tone": 120, "chroma": 150, "brightness": 150 }
	var character: CharacterView = _dress([["Cape", TANIA_CLOAK, { }, dye]])
	var layer: ItemEffectLayer = _layer_of(character, TANIA_CLOAK)
	assert_not_null(layer, "the cape's effect is drawn")
	_act(character, &"stand1")
	var plain: CharacterView = _dress([["Cape", TANIA_CLOAK]])
	_act(plain, &"stand1")
	var plain_layer: ItemEffectLayer = _layer_of(plain, TANIA_CLOAK)
	assert_eq(layer.animation.frames.size(), plain_layer.animation.frames.size(), "the same frames")
	# The layer plays the art itself and recolors the frame it draws, so the dye shows in the drawn texture.
	var dyed_pixels: Array = _opaque_colors(layer.call(&"_get_frame_texture", layer.animation.frames[0]))
	var plain_pixels: Array = _opaque_colors(plain_layer.call(&"_get_frame_texture", plain_layer.animation.frames[0]))
	assert_gt(plain_pixels.size(), 100, "the undyed wing has pixels to compare")
	assert_eq(dyed_pixels.size(), plain_pixels.size(), "the dye keeps every pixel it had")
	assert_ne(dyed_pixels, plain_pixels, "and draws them in another color")
	# The frames are shared art, and this character was dressed after the dyed one: a dye that had recolored the
	# art itself rather than a copy would have reached these pixels too, and the comparison above would pass by
	# matching rather than by differing.
	assert_eq(
		layer.animation,
		ItemEffects.get_animation(Assets.item_effects(), TANIA_CLOAK, &"stand1", EffectOptions.ALL_ON),
		"a dyed layer plays the art itself, recolored only as it draws",
	)


## The opaque pixels of [param texture], in order.
func _opaque_colors(texture: Texture2D) -> Array:
	var colors: Array = []
	var image: Image = texture.get_image()
	for y: int in image.get_height():
		for x: int in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a8 > 0:
				colors.append(pixel)
	return colors
