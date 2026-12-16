## The HUD's hosted rooms and menus: the NPC shop or storage window, the Cash Shop stage and its dialogs, the
## right-click menus (the Menus layer) and the admin dev tools.
class_name RoomHost
extends RefCounted

## A shop or storage window opened: a dragged item is let go.
signal holds_released

## The open NPC shop or storage window, if any (one unique dialog at a time).
var trade_window: Control
## The Cash Shop stage while it shows ([method show_cash_shop]).
var cash_shop_stage: CashShopStage
## The Cash Shop stage's own view (it draws at a whole multiple there; [method place_cash_shop]).
var _cash_shop_view: SubViewportContainer
## The field windows the Cash Shop hid.
var _cash_shop_hidden: Array[CanvasItem] = []
## The HUD (its layers' items, dialogs and Esc's stack), the Windows and Menus layers, the Popups layer (a shop's
## tooltips) and the HUD's root (the screen size).
var _hud: Hud
var _layer: Control
var _menus: Control
var _popups: Control
var _root: Control


func _init(hud: Hud, window_layer: Control, menus: Control, popups: Control, root: Control) -> void:
	_hud = hud
	_layer = window_layer
	_menus = menus
	_popups = popups
	_root = root


## Shows an NPC shop or storage window centered, in front of the other windows (not modal: the other windows still
## work, while the field locks the character's keys and clicks; ui-drawing.md "Shop behavior"), letting go of a
## dragged item; its prompts go to the number and yes / no dialogs, its notices to a notice dialog.
func show_trade_window(window: Control) -> void:
	close_trade_window()
	trade_window = window
	window.set(&"tool_tip_layer", _popups)
	window.connect(&"notice_wanted", _hud.dialogs.show_notice)
	window.connect(&"number_wanted", _hud.dialogs.ask_number)
	window.connect(
		&"confirm_wanted",
		func(text: String, on_yes: Callable) -> void:
			_hud.dialogs.ask_yes_no(text, on_yes),
	)
	holds_released.emit()
	_layer.add_child(window)
	WindowPlacement.register(window)
	window.position = (_root.size / 2.0).floor() - (window.size / 2.0).floor()


func is_trade_window_open() -> bool:
	return is_instance_valid(trade_window) and not trade_window.is_queued_for_deletion()


## Whether an item dialog is open: the NPC shop or storage, a trade or a player shop (items.md 5 Portable Storage 2).
func is_item_dialog_open() -> bool:
	if is_trade_window_open():
		return true
	for room: Node in _hud.escape_stack.windows:
		if (room is TradeWindow or room is PlayerShopWindow) and not room.is_queued_for_deletion():
			return true
	return false


## Closes the shop or storage window (its Exit, Esc or a map change).
func close_trade_window() -> void:
	if is_instance_valid(trade_window):
		trade_window.queue_free()
	trade_window = null


## Shows the Cash Shop [param stage] centered over everything the field shows (the field's windows hide until
## [method close_cash_shop]).
func show_cash_shop(stage: CashShopStage) -> void:
	close_cash_shop()
	_cash_shop_hidden.clear()
	for item: CanvasItem in _hud.get_layer_items():
		if item.visible:
			_cash_shop_hidden.append(item)
			item.visible = false
	cash_shop_stage = stage
	# The stage draws into its own view at a whole multiple of its pixels (point-sampled), and that view is stretched
	# over the window like CW's frame: CW draws 2732x1536 on a 4K screen and stretches it (live).
	_cash_shop_view = SubViewportContainer.new()
	_cash_shop_view.name = "CashShopView"
	var viewport := SubViewport.new()
	viewport.name = "Viewport"
	viewport.transparent_bg = true
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.handle_input_locally = true
	_cash_shop_view.add_child(viewport)
	viewport.add_child(stage)
	_layer.add_child(_cash_shop_view)
	place_cash_shop()


## Takes the Cash Shop away and shows the field's windows again.
func close_cash_shop() -> void:
	if is_instance_valid(_cash_shop_view):
		_cash_shop_view.queue_free()
	elif is_instance_valid(cash_shop_stage):
		cash_shop_stage.queue_free()
	_cash_shop_view = null
	cash_shop_stage = null
	for item: CanvasItem in _cash_shop_hidden:
		if is_instance_valid(item):
			item.visible = true
	_cash_shop_hidden.clear()


## Shows Cash Shop dialog [param dialog] centered over the stage, closing with Esc. It is drawn in the stage's own
## view, at the stage's whole multiple, so it scales as smoothly as the stage.
func show_cash_shop_dialog(dialog: Control) -> void:
	if is_instance_valid(_cash_shop_view) and is_instance_valid(cash_shop_stage):
		var viewport: SubViewport = _cash_shop_view.get_node(^"Viewport")
		viewport.add_child(dialog)
		dialog.scale = cash_shop_stage.scale
		dialog.position = ((Vector2(viewport.size) - dialog.size * dialog.scale) / 2.0).floor()
	else:
		_layer.add_child(dialog)
		dialog.scale = get_cash_shop_scale()
		dialog.position = ((_root.size - dialog.size * dialog.scale) / 2.0).floor()
	_hud.escape_stack.push(dialog, dialog.queue_free, false)


## Centers the Cash Shop stage on the screen (after a resolution change too), filling it: the 1366x768 stage
## stretches over the window like the world view, whatever the UI size, smoothly at a
## fractional scale.
func place_cash_shop() -> void:
	if not is_instance_valid(cash_shop_stage) or not is_instance_valid(_cash_shop_view):
		return
	var stage_scale: Vector2 = get_cash_shop_scale()
	var window_scale: float = stage_scale.x * _hud.scale.x
	# The view's pixels per stage pixel: the whole multiple at or above the window's scale, so the view only ever
	# shrinks a little (3x shrunk to 2.81x at 4K).
	var drawn: int = maxi(ceili(window_scale - 0.0001), 1)
	var viewport: SubViewport = _cash_shop_view.get_node(^"Viewport")
	viewport.size = Vector2i(CashShopStage.STAGE_SIZE) * drawn
	_cash_shop_view.size = Vector2(viewport.size)
	cash_shop_stage.scale = Vector2(drawn, drawn)
	cash_shop_stage.position = Vector2.ZERO
	_cash_shop_view.scale = stage_scale / drawn
	var whole: bool = is_equal_approx(window_scale, float(drawn))
	_cash_shop_view.texture_filter = (CanvasItem.TEXTURE_FILTER_NEAREST if whole else CanvasItem.TEXTURE_FILTER_LINEAR)
	_cash_shop_view.position = (
		((_root.size - CashShopStage.STAGE_SIZE * stage_scale) / 2.0).floor() + CashShopStage.STAGE_OFFSET * stage_scale
	)
	# On short screens, crop the decorative top rather than the bottom controls.
	var bottom_aligned_y: float = _root.size.y - CashShopStage.STAGE_SIZE.y * stage_scale.y
	if bottom_aligned_y < 0.0:
		_cash_shop_view.position.y = floorf(bottom_aligned_y)


## The Cash Shop stage's scale within the HUD: what fits the 1366x768 stage to the window, over the HUD's own scale
## (never below 1: a smaller window shows it at the HUD's scale).
func get_cash_shop_scale() -> Vector2:
	var window_size: Vector2 = _root.get_viewport_rect().size
	var fill: float = minf(window_size.x / CashShopStage.STAGE_SIZE.x, window_size.y / CashShopStage.STAGE_SIZE.y)
	var hud_scale: float = maxf(_hud.scale.x, 0.0001)
	var stage_scale: float = maxf(fill / hud_scale, 1.0)
	return Vector2(stage_scale, stage_scale)


## Opens a right-click menu of [param items] ([art name, Callable] each) at [param at] (the window's pixels, as a
## mouse event gives them).
func show_context_menu(items: Array[Array], at: Vector2) -> void:
	var menu := UiContextMenu.open(items, _root.get_global_transform_with_canvas().affine_inverse() * at)
	_menus.add_child(menu)


## Opens the user menu (a right-click on another character; ui.md 30) of [param items] at [param at] (the HUD
## window's pixels).
func show_user_menu(items: Array[Array], at: Vector2) -> void:
	var menu := UiContextMenu.open_user(
		items,
		_root.get_global_transform_with_canvas().affine_inverse() * at,
		_root.size,
	)
	_menus.add_child(menu)


## Adds the admin dev tools [param window] (hidden; Esc closes it through [param close]).
func add_dev_tools_window(window: Control, close: Callable) -> void:
	window.visible = false
	_layer.add_child(window)
	window.position = ((_root.size - window.size) / 2.0).floor()
	_hud.escape_stack.track(window, close)


## Adds [param overlay] over the HUD's windows (the dev tools' debug readout), passing the mouse through.
func add_overlay(overlay: Control) -> void:
	_layer.add_child(overlay)
