## A worn item's own effect on a character (`Effect/ItemEff.img/<id>`; avatar.md 33a): the state of the effect that
## matches the character's action ([ItemEffects]) loops beside the avatar, behind or in front of it by the state's
## own "z", at the head's brow point when the state has "pos" 1 and at the character's position otherwise
## (ui-windows.md "501xxxx effects": the equip effect layers are placed like the head layer).
##
## It is no part of the avatar, so it never counts towards [method Avatar.get_height], which the chat balloon and
## the quest bulb ride on. Hidden while transformed (avatar.md "Transformed characters" 1: a morph hides the equip
## effects).
@tool
class_name ItemEffectLayer
extends SpriteAnimationPlayer

## The avatar map point the head's states hang from.
const BROW: String = "brow"

## The worn item the effect belongs to.
var item_id: int = 0
## The converted set the states come from ([method Assets.item_effects]).
var effects: SpriteAnimationSetData
var avatar: Avatar
## Puts the layer among the character's layers for the shown state's "z" (set by [CharacterView]).
var place_by_z: Callable = func(_z: int) -> void:
	pass

## The "z" the layer is placed for; no state has this value, so the first state always places it.
var _placed_z: int = -0x7FFFFFFF

## Where the avatar it belongs to stands in the parent's space. Zero where the layer is a sibling of the avatar
## at the character's own origin ([CharacterView], the palette picker's figure); the windows that place an avatar
## in a panel of their own set it to that place instead ([PaletteWindow], [PaletteConfirmWindow]).
var origin := Vector2.ZERO
## The dye the frames are drawn in, taken from the avatar each time the layer follows it.
var _dye: Dictionary = { }


func _process(delta: float) -> void:
	super._process(delta)
	follow()


## Takes the state, the place and the facing the avatar's current frame calls for.
func follow() -> void:
	if avatar == null:
		return
	var shown: SpriteAnimationData = ItemEffects.get_animation(effects, item_id, avatar.action, avatar.effect_options)
	visible = shown != null and not avatar.is_morph_shown()
	if shown == null:
		return
	# A palette colors the effect as well as the item it belongs to (items.md 10: target flag 2). Only the frame
	# being drawn is recolored ([method _get_frame_texture]): a dragged slider would otherwise recolor all 18 of
	# the Tania Cloak's every time it moved.
	_dye = avatar.effect_dyes.get(item_id, { })
	# Assigning restarts the animation, so only a state change may do it.
	if animation != shown:
		animation = shown
	var relative: int = int(shown.get_property("z", 0))
	if relative != _placed_z:
		_placed_z = relative
		place_by_z.call(relative)
	# The avatar's map points are unflipped; the layer mirrors exactly as the avatar does, so the climbing poses,
	# which show the character's back, are never mirrored.
	var head := Vector2(avatar.get_anchor(BROW))
	scale.x = avatar.scale.x
	position = origin + (Vector2(head.x * avatar.scale.x, head.y) if _is_on_head(shown) else Vector2.ZERO)


## Builds a layer on [param parent] for every effect [param worn_by]'s look carries that has a state for its
## action, each placed by [param place] (its state's z, relative: below 0 behind the avatar), and returns them in
## the order worn. The caller frees the layers it had.
static func build_for(worn_by: Avatar, parent: Node, place: Callable = Callable()) -> Array[ItemEffectLayer]:
	var layers: Array[ItemEffectLayer] = []
	var set_data: SpriteAnimationSetData = Assets.item_effects()
	if set_data == null or worn_by == null:
		return layers
	for worn: int in worn_by.get_item_effect_ids():
		if ItemEffects.get_state(set_data, worn, worn_by.action).is_empty():
			continue
		var layer := ItemEffectLayer.new()
		layer.name = StringName("ItemEffect%d" % worn)
		layer.item_id = worn
		layer.effects = set_data
		layer.avatar = worn_by
		if place.is_valid():
			layer.place_by_z = func(relative: int) -> void:
				place.call(layer, relative)
		parent.add_child(layer)
		layers.append(layer)
	return layers


## Whether [param shown] hangs from the head ("pos" 1) rather than from the character's own position.
static func _is_on_head(shown: SpriteAnimationData) -> bool:
	return int(shown.get_property("pos", 0)) == ItemEffects.HEAD_POS


## The frame's texture in the item's dye ([Dye] caches the recolored copies, so a frame is recolored once per
## color and the art itself is never touched).
func _get_frame_texture(shown: SpriteData) -> Texture2D:
	return Dye.recolor(shown.texture, _dye)


## The worn items' own effects beside [param worn_by], among its parent's children: each takes the avatar's place
## ([member origin]) and draws before or after it by the state's own "z". For a window that stands a character
## somewhere of its own ([PaletteWindow], [PaletteConfirmWindow], the palette picker's preview); [CharacterView]
## places its layers itself. The avatar's own layers from an earlier look go first, leaving any other character's
## in the same parent alone: the result window stands two side by side.
static func build_beside(worn_by: Avatar) -> Array[ItemEffectLayer]:
	var parent: Node = worn_by.get_parent() if worn_by != null else null
	if parent == null:
		return []
	for child: Node in parent.get_children():
		if child is ItemEffectLayer and (child as ItemEffectLayer).avatar == worn_by:
			parent.remove_child(child)
			child.queue_free()
	var layers: Array[ItemEffectLayer] = build_for(
		worn_by,
		parent,
		func(layer: ItemEffectLayer, relative: int) -> void:
			parent.move_child(layer, maxi(worn_by.get_index() + (1 if relative >= 0 else 0), 0)),
	)
	for layer: ItemEffectLayer in layers:
		layer.origin = worn_by.position
	return layers
