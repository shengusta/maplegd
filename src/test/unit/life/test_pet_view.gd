## PetView (life/pet_view.gd): the action its movement picks, and the hungry look (pets.md "Hunger" 2a: a hungry pet
## standing still plays "hungry" instead of stand0; moving it walks as usual) and the ride on a climbing owner's back.
extends "res://test/fixtures/cw_test.gd"

const Helpers: GDScript = preload("res://test/unit/physics/physics_helpers.gd")
const BLACK_KITTY: int = 5000004
const TURKEY: int = 5000018
## A pet equip every classic pet wears.
const RED_RIBBON: int = 1802000
## The Turkey's own equip, and the only one whose art is shorter than the pet it is worn by.
const TURKEY_CARRIAGE: int = 1802010


func _make(movement: MovementController) -> PetView:
	var view: PetView = PetView.create(BLACK_KITTY, "Teto", 0, movement)
	add_child_autofree(view)
	return view


func _shown(view: PetView) -> SpriteAnimationData:
	return (view.get_node(^"Body").get_child(0) as SpriteAnimationPlayer).animation


func test_a_hungry_pet_standing_plays_hungry() -> void:
	var movement := MovementController.new(Helpers.space_of(Helpers.HENESYS))
	movement.move_action = MoveAction.make(MoveAction.STAND, true)
	var view: PetView = _make(movement)
	view.tick(30)
	assert_eq(_shown(view), view.data.animations[PetView.DEFAULT_ACTION], "fed: stand0")
	view.hungry = true
	view.tick(30)
	assert_eq(_shown(view), view.data.animations[PetView.HUNGRY_ACTION], "hungry while standing")
	movement.move_action = MoveAction.make(MoveAction.WALK, true)
	view.tick(30)
	assert_eq(_shown(view), view.data.animations[&"move"], "walking looks normal")


## RE 2026-10-28 (pets.md "Drawing" 1): while the owner climbs, the pet draws 3 in front of them without its name tag,
## hidden for its first 120 ms; off the ladder it's back on its own.
func test_the_pet_rides_on_a_climbing_owners_back() -> void:
	var space: PhysicalSpace = Helpers.space_of(Helpers.HENESYS)
	var view: PetView = _make(MovementController.new(space))
	var climber := MovementController.new(space)
	view.owner_movement = climber
	view.tick(30)
	assert_false(view.is_on_back())
	climber.ladder_rope = LadderRopeData.new()
	view.tick(30)
	assert_true(view.is_on_back())
	assert_eq(view.get_meta(LifeDrawOrder.RELATIVE_Z_META), PetView.BACK_RELATIVE_Z, "in front of the owner")
	assert_false(view.name_tag.visible, "no name tag")
	assert_false(view.get_node(^"Body").visible, "hidden while the warp plays")
	for tick: int in 4:
		view.tick(30)
	assert_true(view.get_node(^"Body").visible, "shown after 120 ms")
	climber.ladder_rope = null
	view.tick(30)
	assert_false(view.is_on_back())
	assert_false(view.has_meta(LifeDrawOrder.RELATIVE_Z_META))
	assert_true(view.name_tag.visible)


## The equip layer is drawn on the body's own frame rather than played on a clock of its own (pets.md 0a): the
## client copies each body frame's delay into the equip frame beside it, and no converted equip frame carries a
## delay of its own, so an equip left to play alone ticks at the 180 ms default while the Black Kitty still holds
## the first frame of stand0 for 1200 ms.
func test_the_equip_draws_the_bodys_own_frame() -> void:
	var movement := MovementController.new(Helpers.space_of(Helpers.HENESYS))
	movement.move_action = MoveAction.make(MoveAction.STAND, true)
	var view: PetView = PetView.create(BLACK_KITTY, "Teto", RED_RIBBON, movement)
	add_child_autofree(view)
	view.tick(30)
	var body: SpriteAnimationPlayer = view.get_node(^"Body").get_child(0)
	var equip: SpriteAnimationPlayer = view.get_node(^"Body").get_child(1)
	assert_false(equip.autoplay, "the equip runs no clock of its own")
	assert_eq(body.animation.frames[0].delay, 1200, "the body holds its first frame")
	assert_eq(equip.animation.frames[0].delay, 180, "where the equip frame has only the default")
	for index: int in body.animation.frames.size():
		body.frame_index = index
		view.tick(30)
		assert_true(equip.visible, "the equip is drawn on body frame %d" % index)
		assert_eq(equip.frame_index, index, "on the body's own frame %d" % index)


## An equip drawn from fewer pictures than it has frames still has one frame per body frame, so following the
## body's index stays in range: the Baby Turkey Carriage's stand0 is four frames over three pictures, the
## last one turning back on the second.
func test_a_short_equip_follows_the_body_through_its_repeats() -> void:
	var movement := MovementController.new(Helpers.space_of(Helpers.HENESYS))
	movement.move_action = MoveAction.make(MoveAction.STAND, true)
	var view: PetView = PetView.create(TURKEY, "Gobble", TURKEY_CARRIAGE, movement)
	add_child_autofree(view)
	view.tick(30)
	var body: SpriteAnimationPlayer = view.get_node(^"Body").get_child(0)
	var equip: SpriteAnimationPlayer = view.get_node(^"Body").get_child(1)
	assert_eq(equip.animation.frames.size(), body.animation.frames.size(), "a picture for every body frame")
	for index: int in body.animation.frames.size():
		body.frame_index = index
		view.tick(30)
		assert_eq(equip.frame_index, index, "the carriage stands on body frame %d" % index)
	assert_eq(
		equip.animation.frames[3].texture,
		equip.animation.frames[1].texture,
		"the last frame turns back on the second picture",
	)
