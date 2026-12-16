## A vertical scroll bar from a "VScr" set of UI/Basic.img (e.g. "VScr4"), or with [member horizontal] an "HScr" one
## (the Cash Shop beauty preview's ratio slider): the prev and next arrows at its ends, the base tiled between them
## and the thumb over it. While everything fits it shows the disabled pieces and no thumb.
## Piece states: 0 normal, 1 pressed, 2 mouse over. Arrows step one row; a click on the track moves
## [code]max(rows / 16, 2)[/code] rows (ui.md "Scroll bars": `CCtrlScrollBar__StepPage_q`), a sixteenth of the whole
## range rather than a visible page, which is what makes a long list feel the way it does. Two windows seek instead
## of paging, both player-shop item lists ([member seeks_on_track_click]). The thumb's proportional travel and the
## disabled look are still assumptions.
class_name UiScrollBar
extends NodeCanvasControl

signal scrolled(first: int)

## The image and set its pieces come from (e.g. "Basic", "VScr4"), used when the bar is loaded from a scene.
@export var pieces_ui: String = "Basic"
@export var pieces: String = ""
## Lies along x (an "HScr" set).
@export var horizontal: bool = false

const ENABLED: String = "enabled"
const DISABLED: String = "disabled"
## The thumb's button sounds: over on hover, click on press and release (audio.md 10).
const OVER_SOUND: String = "UI/BtMouseOver"
const CLICK_SOUND: String = "UI/BtMouseClick"
## A track click moves the range over this, at least [constant TRACK_STEP_MIN] rows.
const TRACK_STEP_DIVISOR: int = 16
const TRACK_STEP_MIN: int = 2

## A track click's jump in rows (0: [constant TRACK_STEP_DIVISOR] of the range, as the client does), and the hold
## repeat of the arrows and the track (0 ms: none).
var page_step: int = 0
## The track click jumps to where it was clicked instead of paging: the player shop's sold-items list and the
## personal shop's listing do this and nothing else does (`+0x7E`, set in those two constructors; new in v2.0.0,
## which is patch note 34's "clicking a shop's scroll bar jumped to the middle").
var seeks_on_track_click: bool = false
var repeat_ms: int = 0
var _repeat_left_ms: float = 0.0

## The rows there are, how many show at once and the first one shown.
var total: int = 0
var page: int = 1
var first: int = 0

var _enabled: Dictionary = { }
var _disabled: Dictionary = { }
## The piece under the mouse ("prev", "next", "thumb") and the one held down.
var _hovered: String = ""
var _held: String = ""
var _drag_from_y: float = 0.0
var _drag_from_first: int = 0


func _ready() -> void:
	if _enabled.is_empty() and not pieces.is_empty():
		var layout: UiLayoutData = Assets.ui_layout(pieces_ui)
		if layout != null:
			set_pieces(layout, pieces)


## Uses the pieces of [param path] (e.g. "VScr4") in [param layout].
func set_pieces(layout: UiLayoutData, path: String) -> void:
	pieces = path
	_enabled = layout.get_set("%s/%s" % [path, ENABLED])
	_disabled = layout.get_set("%s/%s" % [path, DISABLED])
	var thickness: float = _get_thickness()
	if thickness > 0.0:
		if horizontal:
			size.y = thickness
		else:
			size.x = thickness
	queue_repaint()


## [param texture]'s length along the bar.
func _along(texture: Texture2D) -> float:
	return texture.get_width() if horizontal else texture.get_height()


## [param texture]'s measure across the bar.
func _across(texture: Texture2D) -> float:
	return texture.get_height() if horizontal else texture.get_width()


func _length() -> float:
	return size.x if horizontal else size.y


## How thick the bar is: its widest piece across. The sets whose pieces are all of one thickness (Basic's VScr and
## HScr) come out as that one; the palette picker's is a 1-px base under a 14-px thumb between 18-px arrows, so the
## bar is as thick as the arrows and the rest is centered on it.
func _get_thickness() -> float:
	var thickness: float = 0.0
	for piece: Variant in _enabled.values():
		var sprite: SpriteData = piece
		if sprite != null and sprite.texture != null:
			thickness = maxf(thickness, _across(sprite.texture))
	return thickness


## The point [param at] px along the bar, for a piece [param across] px thick: pieces thinner than the bar are
## centered across it.
func _at(at: float, across: float = 0.0) -> Vector2:
	var offset: float = floorf(maxf(_across_size() - across, 0.0) * 0.5)
	return Vector2(at, offset) if horizontal else Vector2(offset, at)


func _across_size() -> float:
	return size.y if horizontal else size.x


## Shows [param new_total] rows, [param new_page] at a time, from [param new_first].
func set_range(new_total: int, new_page: int, new_first: int) -> void:
	total = new_total
	page = maxi(new_page, 1)
	first = clampi(new_first, 0, get_last_first())
	queue_repaint()


## The first row shown when scrolled to the end.
func get_last_first() -> int:
	return maxi(total - page, 0)


func is_scrollable() -> bool:
	return total > page


## The look as nodes on the internal canvas (made again after a change).
func _repaint() -> void:
	UiNodeCanvas.clear(_canvas)
	var look: Dictionary = _enabled if is_scrollable() else _disabled
	var prev: Texture2D = _get_texture(look, "prev")
	var next: Texture2D = _get_texture(look, "next")
	var base: Texture2D = _get_texture(look, "base")
	if prev == null or next == null or base == null:
		return
	var y: float = _along(prev)
	var bottom: float = _length() - _along(next)
	while y < bottom:
		var length: float = minf(_along(base), bottom - y)
		var piece := Vector2(length, base.get_height()) if horizontal else Vector2(base.get_width(), length)
		UiNodeCanvas.region(_canvas, base, Rect2(_at(y, _across(base)), piece), Rect2(Vector2.ZERO, piece))
		y += length
	UiNodeCanvas.texture(_canvas, prev, _at(0.0, _across(prev)))
	UiNodeCanvas.texture(_canvas, next, _at(bottom, _across(next)))
	if is_scrollable():
		var thumb: Texture2D = _get_texture(look, "thumb")
		if thumb != null:
			UiNodeCanvas.texture(_canvas, thumb, _at(_get_thumb_top(thumb), _across(thumb)))


## Piece [param piece] in its current state ("prev0", "thumb2" …; the disabled set has stateless pieces). A set
## that doesn't draw the state falls back to its normal piece rather than nothing: Basic's bars have all three,
## the palette picker's only 0 and 1, and a missing mouse-over piece used to take the thumb or an arrow off the
## screen for as long as the pointer was on it.
func _get_texture(look: Dictionary, piece: String) -> Texture2D:
	var sprite: SpriteData = look.get(piece)
	if sprite == null:
		var state: int = 1 if _held == piece else (2 if _hovered == piece else 0)
		sprite = look.get("%s%d" % [piece, state])
		if sprite == null:
			sprite = look.get("%s0" % piece)
	return sprite.texture if sprite != null else null


func _get_track() -> Vector2:
	var prev: Texture2D = _get_texture(_enabled, "prev")
	var next: Texture2D = _get_texture(_enabled, "next")
	if prev == null or next == null:
		return Vector2.ZERO
	return Vector2(_along(prev), _length() - _along(next))


func _get_thumb_top(thumb: Texture2D) -> float:
	var track: Vector2 = _get_track()
	var travel: float = maxf(track.y - track.x - _along(thumb), 0.0)
	var last: int = get_last_first()
	return track.x + (floorf(travel * first / last) if last > 0 else 0.0)


func _get_piece_at(y: float) -> String:
	var track: Vector2 = _get_track()
	if y < track.x:
		return "prev"
	if y >= track.y:
		return "next"
	var thumb: Texture2D = _get_texture(_enabled, "thumb")
	if thumb != null and is_scrollable():
		var top: float = _get_thumb_top(thumb)
		if y >= top and y < top + _along(thumb):
			return "thumb"
		return "above" if y < top else "below"
	return ""


## Over a bar that can scroll the cursor shows the up / down arrows (state 7; left / right, 8, on a horizontal bar),
## over the whole control (CCtrlScrollBar, live 2026-10-25_16-36-08).
func get_cursor_state(_point: Vector2) -> int:
	if not is_scrollable():
		return GameCursor.NORMAL
	return GameCursor.SLIDER if horizontal else GameCursor.RESIZE_BAND


func _gui_input(event: InputEvent) -> void:
	if not is_scrollable():
		return
	var motion := event as InputEventMouseMotion
	if motion != null:
		var along: float = motion.position.x if horizontal else motion.position.y
		if _held == "thumb":
			_drag(along)
		else:
			_set_hovered(_get_piece_at(along))
		return
	var button := event as InputEventMouseButton
	# A wheel notch steps one line (the right stick's wheel mode sends these too).
	if button != null and button.pressed and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_scroll_to(first + (1 if button.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1))
		accept_event()
		return
	if button == null or button.button_index != MOUSE_BUTTON_LEFT:
		return
	if not button.pressed:
		if _held == "thumb":
			Sfx.play(self, CLICK_SOUND)
		_held = ""
		queue_repaint()
		return
	var piece: String = _get_piece_at(button.position.x if horizontal else button.position.y)
	match piece:
		"prev":
			_scroll_to(first - 1)
		"next":
			_scroll_to(first + 1)
		"above", "below":
			if seeks_on_track_click:
				_seek_to(button.position.x if horizontal else button.position.y)
			else:
				_step_held(piece)
		"thumb":
			_drag_from_y = button.position.x if horizontal else button.position.y
			_drag_from_first = first
			Sfx.play(self, CLICK_SOUND)
	_held = piece
	_repeat_left_ms = repeat_ms
	set_process(repeat_ms > 0)
	queue_repaint()
	accept_event()


## The rows a track click or hold moves: a sixteenth of the range, at least two, unless a caller sets its own.
func get_page_step() -> int:
	if page_step > 0:
		return page_step
	@warning_ignore("integer_division")
	return maxi((get_last_first() + 1) / TRACK_STEP_DIVISOR, TRACK_STEP_MIN)


## One step of held piece [param piece]: an arrow a row, the track a jump.
func _step_held(piece: String) -> void:
	var jump: int = get_page_step()
	match piece:
		"prev":
			_scroll_to(first - 1)
		"next":
			_scroll_to(first + 1)
		"above":
			_scroll_to(first - jump)
		"below":
			_scroll_to(first + jump)


func _process(delta: float) -> void:
	if repeat_ms <= 0 or _held.is_empty() or _held == "thumb":
		set_process(false)
		return
	_repeat_left_ms -= delta * 1000.0
	if _repeat_left_ms <= 0.0:
		_repeat_left_ms += repeat_ms
		_step_held(_held)


func _drag(y: float) -> void:
	var thumb: Texture2D = _get_texture(_enabled, "thumb")
	var track: Vector2 = _get_track()
	var travel: float = track.y - track.x - (_along(thumb) if thumb != null else 0.0)
	if travel <= 0.0:
		return
	_scroll_to(_drag_from_first + roundi((y - _drag_from_y) / travel * get_last_first()))


## A track click on a seeking bar goes straight to where it was clicked: the clicked point's share of the track,
## taken over the range (0x1415A3B33). The point is measured from the track's start, as the client measures it.
func _seek_to(along: float) -> void:
	var track: Vector2 = _get_track()
	var length: float = track.y - track.x
	if length <= 0.0:
		return
	_scroll_to(int((along - track.x) * (get_last_first() + 1) / length))


func _scroll_to(row: int) -> void:
	var clamped: int = clampi(row, 0, get_last_first())
	if clamped == first:
		return
	first = clamped
	queue_repaint()
	scrolled.emit(first)


func _set_hovered(piece: String) -> void:
	if piece != _hovered:
		# The thumb sounds like a button: over on entering it (audio.md 10; Phase 3 audit AUD-04).
		if piece == "thumb":
			Sfx.play(self, OVER_SOUND)
		_hovered = piece
		queue_repaint()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_set_hovered("")
