## Classic World's dialog rich text (decomp/spec/npcs.md "Dialog text codes", ui-drawing.md "Rich-text layout"):
## [method tokenize] splits a script string into plain runs, line breaks and "#" codes; [method layout] turns them into
## [Piece]s placed inside a box [code]width[/code] wide: text starts at (margin, margin), a run that fits
## ([code]x + runWidth ≤ width − margin[/code], x from margin) is placed whole, a longer one is split at
## [code]width − margin − x − 10[/code] px, back to just after its last space, else its last '.', else moved whole to
## the next line (at a line start it breaks mid-word). A line is as tall as its tallest piece + 2 (an empty line the
## font height + 2); a piece more than 5 px shorter than its line is centered on it, others sit on its bottom, and
## every menu piece sits 10 px lower (the line aligner). Colors and bold follow the style codes; [code]#L<n>#…#l[/code]
## makes a menu item.
## The quest window's detail panel draws its text through here too (one table, RichText__Layout_q), so quest data
## exercises codes no NPC script uses: a quest's name ("#y"), where it stands ("#u") and its mob count ("#a").
## Assumed: a lone LF breaks like CR (the clone's own scripts use it); an image piece is as big as its texture.
## With "npc_layout" in the context (the NPC dialog; ui-drawing.md "Rich-text layout", RichText__AlignLine_q) the
## rules are the RE's exact ones: text cells are 15 px tall, a line is max(tallest, 16); a segment is centered only
## when the line is more than 5 px taller AND it is in a #L row (or after "#w"), else bottom-aligned; a word stays
## on the line only when it and its following space fit, and a wrapped run's leading spaces are trimmed.
class_name DialogText
extends RefCounted

enum Kind {
	TEXT,
	IMAGE,
	BULLET,
}


## One placed piece of laid-out text.
class Piece:
	var kind: Kind = Kind.TEXT
	var text: String = ""
	var color := Color.BLACK
	var bold: bool = false
	var texture: Texture2D
	var rect := Rect2i()
	## The menu item it belongs to, −1 for none.
	var menu: int = -1
	## A "#f" / "#F" picture (a list header such as "QUEST AVAILABLE").
	var header: bool = false
	## After a "#w": shown at once, not typed out.
	var instant: bool = false
	## An item ("#i" / "#v" / "#z") or skill ("#s") the piece shows, for its hover box; 0 for none.
	var item_id: int = 0
	var skill_id: int = 0
	## The full item tooltip on hover (a ':' in the code, or "#z"), else the name-only box.
	var full_tip: bool = false


## The text colors by index (font = bold + 2 × color, read from RichText__Layout_q). A style code is matched whole,
## so "#y" is gray while "#y<quest>" is that quest's name and leaves the color alone.
const COLORS: Array[Color] = [
	Color8(0x55, 0x55, 0x55),
	Color8(0xFF, 0, 0),
	Color8(0, 0xFF, 0),
	Color8(0, 0, 0xFF),
	Color8(0xFF, 0xFF, 0xFF),
	Color8(0x51, 0x37, 0x8C),
	Color8(0xAA, 0xAA, 0xAA),
	Color8(0xFF, 0xFF, 0),
	Color8(0xFF, 0xAA, 0),
	Color8(0, 0x99, 0xCC),
]
const DEFAULT_COLOR: int = 0
const COLOR_CODES: Dictionary[String, int] = { "#k": 0, "#r": 1, "#g": 2, "#b": 3, "#d": 5, "#y": 6 }
const NAMED_COLORS: Dictionary[String, int] = {
	"red": 1,
	"green": 2,
	"blue": 3,
	"violet": 5,
	"gray": 6,
	"yellow": 7,
	"orange": 8,
	"oceanblue": 9,
}
## Codes running to the next '#', CR or '\' (a closing '#' is consumed).
const RUN_CODES: String = "BCFLMZ_acfhimopqstuvxyz"
## Codes running up to and including the next '#'.
const CLOSED_CODES: String = "DHQRWj"
## A quest's state, as "#u" says it (SP 2731-2733), by [enum QuestRecords.State].
const QUEST_STATE_TEXTS: Array[String] = ["Not Started", "In Progress", "Complete"]
## What "#y" shows for a quest id no data has (the client's own single character).
const UNKNOWN_QUEST_NAME: String = "."
## Codes that draw nothing in the NPC dialog.
const SILENT_CODES: PackedStringArray = ["#E", "#I", "#S", "#K", "#w", "#W", "#j", "#Q", "#D"]
const BREAK: String = "\n"
const FONT_SIZE: int = 12
## Arial 12's height in the client's metric (the 18-px pitch less the 2-px gap; M).
const FONT_HEIGHT: int = 16
const LINE_GAP: int = 2
## How much narrower a split line is than a whole run may be.
const SPLIT_SLACK: int = 10
## A piece this much shorter than its line or less sits on the line's bottom; a shorter one is centered.
const CENTER_SLACK: int = 5
## Menu pieces sit this much lower than their line.
const MENU_DROP: int = 10
## The "#L" marker's width (its bullet is drawn inside).
const MARKER_WIDTH: int = 18
## The NPC layout's text cell height and minimum line height.
const NPC_TEXT_HEIGHT: int = 15
const NPC_MIN_LINE: int = 16


## [param text] as tokens: plain runs, [constant BREAK] and "#" codes (a run-to-'#' code without its closing '#').
## [param lone_lf_breaks]: a lone LF breaks like CR (the clone's own scripts); the quest window's text skips it (live).
## [param split_literal_crlf]: a literal "\r\n" is two breaks (the quest window, live), not one.
static func tokenize(text: String, lone_lf_breaks: bool = true, split_literal_crlf: bool = false) -> PackedStringArray:
	var tokens := PackedStringArray()
	var plain: String = ""
	var index: int = 0
	var length: int = text.length()
	while index < length:
		var character: String = text[index]
		if character == "\n" and not lone_lf_breaks:
			index += 1
			continue
		if (
			character == "\r" or character == "\n"
			or (character == "\\" and index + 1 < length and text[index + 1] != "#")
		):
			if not plain.is_empty():
				tokens.append(plain)
				plain = ""
			tokens.append(BREAK)
			if character == "\r" and index + 1 < length and text[index + 1] == "\n":
				index += 2
			elif character == "\\":
				# A literal "\r\n" is one break, like a real CR LF.
				index += 4 if text.substr(index, 4) == "\\r\\n" and not split_literal_crlf else 2
			else:
				index += 1
			continue
		if character != "#" or index + 1 >= length:
			plain += character
			index += 1
			continue
		if not plain.is_empty():
			tokens.append(plain)
			plain = ""
		var code: String = text[index + 1]
		var end: int = index + 2
		if RUN_CODES.contains(code):
			while end < length and not text[end] in ["#", "\r", "\\"]:
				end += 1
			tokens.append(text.substr(index, end - index))
			index = end + 1 if end < length and text[end] == "#" else end
		elif CLOSED_CODES.contains(code):
			end = text.find("#", index + 2)
			end = length - 1 if end < 0 else end
			tokens.append(text.substr(index, end + 1 - index))
			index = end + 1
		else:
			tokens.append(text.substr(index, 2))
			index += 2
	if not plain.is_empty():
		tokens.append(plain)
	return tokens


## Lays [param text] out [param width] px wide with [param margin] around it, in [param default_color] (an index of
## [constant COLORS]). [param context]: "name" (the character's name), "count" (Callable(item_id) -> int),
## "quest_progress" (Callable(quest_id, entry) -> String), "quest_state" (Callable(quest_id) -> int, one of
## [enum QuestRecords.State]); for other windows' text also "font_size" and
## "line_height" (Arial 12 and [constant FONT_HEIGHT] by default), "colors" (replacing [constant COLORS]) and
## "w_image" (Callable(name) -> Texture2D, the picture a "#W<name>#" code shows).
## Returns {"pieces": Array[Piece], "height": int}.
static func layout(text: String, width: int, margin: int, default_color: int, context: Dictionary = { }) -> Dictionary:
	var state := _Layout.new(
		width,
		margin,
		int(context.get("font_size", FONT_SIZE)),
		int(context.get("line_height", FONT_HEIGHT)),
	)
	if context.has("empty_line_height"):
		state.empty_height = int(context["empty_line_height"])
	state.strict = bool(context.get("npc_layout", false))
	if state.strict:
		# The NPC dialog's "#e" bold is antialiased (live 09-43-38 matches the antialiased bake pixel for pixel).
		state.use_antialiased_bold()
	var colors: Array = context.get("colors", COLORS)
	var w_image: Callable = context.get("w_image", Callable())
	var color: int = default_color
	var bold: bool = false
	for token: String in tokenize(
		text,
		bool(context.get("lone_lf_breaks", true)),
		bool(context.get("split_literal_crlf", false)),
	):
		if token == BREAK:
			state.end_line(true)
			continue
		if not token.begins_with("#") or token.length() < 2:
			state.add_text(token, colors[color], bold)
			continue
		if COLOR_CODES.has(token):
			color = COLOR_CODES[token]
		elif token.begins_with("#C") and NAMED_COLORS.has(token.substr(2)):
			color = NAMED_COLORS[token.substr(2)]
		elif token == "#e" or token == "#n":
			bold = token == "#e"
		elif token == "#l":
			state.menu = -1
		elif token.begins_with("#L"):
			state.menu = token.substr(2).to_int()
			state.add_bullet()
		elif token == "#w":
			state.instant = true
		elif token.begins_with("#W") and w_image.is_valid():
			state.add_image(w_image.call(token.substr(2).trim_suffix("#")))
		elif token in SILENT_CODES or token.begins_with("#questorder"):
			pass
		elif token[1] in "iv":
			var item: ItemData = Assets.item(_id_of(token))
			var icon: SpriteData = item.get_inventory_icon() if item != null else null
			if icon != null:
				state.add_image(icon.texture)
				state.pieces[-1].item_id = item.id
				state.pieces[-1].full_tip = token.contains(":")
		elif token[1] == "s":
			var skill: SkillData = Assets.skill(_id_of(token))
			if skill != null and skill.icon != null:
				state.add_image(skill.icon.texture)
				state.pieces[-1].skill_id = skill.id
		elif token[1] in "fF":
			var image: Texture2D = get_ui_image(token.substr(2))
			if image != null:
				state.add_image(image)
				state.pieces[-1].header = true
		else:
			var shown: Variant = _substitute(token, context)
			if shown != null:
				var before: int = state.pieces.size()
				state.add_text(str(shown), colors[color], bold)
				# "#z" names an item whose hover shows its full tooltip.
				if token[1] == "z":
					for piece: Piece in state.pieces.slice(before):
						piece.item_id = _id_of(token)
						piece.full_tip = true
	state.end_line(false)
	return { "pieces": state.pieces, "height": state.y + margin }


## The text a substitution code shows, or null for codes that show nothing (an unknown pair shows itself).
static func _substitute(token: String, context: Dictionary) -> Variant:
	var id: int = _id_of(token)
	match token[1]:
		"h":
			return context.get("name", "")
		"p":
			var npc: NpcData = Assets.npc(id)
			return npc.npc_name if npc != null else ""
		"m":
			return Assets.map(id).map_name if Assets.has_map(id) else ""
		"o":
			var mob: MobData = Assets.mob(id)
			return mob.mob_name if mob != null else ""
		"t", "z":
			var item: ItemData = Assets.item(id)
			return item.item_name if item != null else ""
		"q":
			var skill: SkillData = Assets.skill(id)
			return skill.skill_name if skill != null else ""
		"c":
			var count: Callable = context.get("count", Callable())
			return count.call(id) if count.is_valid() else 0
		"a":
			# A quest's mob count: "#a<quest id × 10 + entry>" → "count / need". The entry is counted from 1, and an
			# entry of 0 names none, so it shows nothing.
			var progress: Callable = context.get("quest_progress", Callable())
			if id % 10 == 0 or not progress.is_valid():
				return null
			# The id holds both numbers, so the division is meant to drop the entry it carries.
			@warning_ignore("integer_division")
			return progress.call(id / 10, id % 10 - 1)
		"y":
			# A quest's name, and a lone "." for an id no quest has.
			var named: QuestData = Assets.quest(id)
			return named.quest_name if named != null else UNKNOWN_QUEST_NAME
		"u":
			# Where a quest stands: started first, so a repeatable one in progress reads that way.
			var quest_state: Callable = context.get("quest_state", Callable())
			if not quest_state.is_valid():
				return null
			return QUEST_STATE_TEXTS[clampi(int(quest_state.call(id)), 0, QUEST_STATE_TEXTS.size() - 1)]
		"f", "F", "B", "R", "H", "M", "x", "Z", "_":
			# Records and the other codes: not in the clone yet.
			return null
		"#":
			return "#"
	return token


## The picture a "#f" code names: "UI/<image>.img/<path>" in a converted UI image (a canvas, or an animation's
## first frame), or null.
static func get_ui_image(path: String) -> Texture2D:
	var parts: PackedStringArray = path.split("/", false)
	if parts.size() < 3 or parts[0] != "UI" or not parts[1].ends_with(".img"):
		return null
	var image_layout: UiLayoutData = Assets.ui_layout(parts[1].get_basename())
	if image_layout == null:
		return null
	var inner: String = "/".join(parts.slice(2))
	var canvas: SpriteData = image_layout.get_canvas(inner)
	if canvas != null:
		return canvas.texture
	var animation: SpriteAnimationData = image_layout.get_animation(inner)
	return animation.frames[0].texture if animation != null and not animation.frames.is_empty() else null


## The number in a code like "#t2000000" or "#t2000000:" (the part after ':' is a link flag).
static func _id_of(token: String) -> int:
	return token.substr(2).get_slice(":", 0).to_int()


## The layout's pen and lines.
class _Layout:
	var pieces: Array[Piece] = []
	var width: int
	var margin: int
	var x: int
	var y: int
	var menu: int = -1
	## An empty line's height before the gap (the font height unless the context says "empty_line_height").
	var empty_height: int = 0
	## Set by "#w": the pieces from here on show at once.
	var instant: bool = false
	## The NPC dialog's exact rules (see the class notes).
	var strict: bool = false
	var _line: Array[Piece] = []
	var _line_height: int = 0
	var _font: Font
	var _bold_font: Font
	var _font_size: int
	var _font_height: int


	func _init(layout_width: int, layout_margin: int, font_size: int, font_height: int) -> void:
		width = layout_width
		margin = layout_margin
		x = margin
		y = margin
		_font_size = font_size
		_font_height = font_height
		empty_height = font_height
		_font = Assets.ui_font(font_size)
		_bold_font = Assets.ui_font(font_size, true)


	## Switches the bold font to the antialiased Arial bake.
	func use_antialiased_bold() -> void:
		_bold_font = Assets.ui_font(_font_size, true, "arial", true)


	func measure(text: String, bold: bool) -> int:
		var font: Font = _bold_font if bold else _font
		return roundi(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x) if font != null else 0


	func add_text(text: String, color: Color, bold: bool) -> void:
		var rest: String = text
		while not rest.is_empty():
			if x + measure(rest, bold) <= width - margin:
				_place_text(rest, color, bold)
				return
			if strict and _carry_word(rest, bold):
				continue
			var cut: int = _split(rest, bold, width - margin - x - SPLIT_SLACK)
			if cut == 0:
				end_line(true)
				if strict:
					rest = rest.lstrip(" ")
				continue
			_place_text(rest.left(cut), color, bold)
			rest = rest.substr(cut)
			end_line(true)
			if strict:
				rest = rest.lstrip(" ")


	## A run continuing the line's last word (a colored name, then "..." or ","): when the word's rest doesn't fit, the
	## start of the word goes to the next line with it, so the whole word breaks (by choice, over CW's break
	## at the run's start or its last '.'). False when there's nothing to carry (the word started the
	## line, or the run starts a new word).
	func _carry_word(rest: String, bold: bool) -> bool:
		if rest.begins_with(" ") or _line.is_empty():
			return false
		var last: Piece = _line[-1]
		if last.kind != Kind.TEXT or last.text.ends_with(" "):
			return false
		var space: int = rest.find(" ")
		# The room the split uses (its slack), with the space after the word as the NPC dialog wants it.
		var glued: String = rest if space < 0 else rest.left(space + 1)
		if measure(glued, bold) <= width - margin - x - SPLIT_SLACK:
			return false
		var cut: int = last.text.rfind(" ") + 1
		if cut == 0 and _line.size() == 1:
			return false
		var tail: String = last.text.substr(cut)
		if cut == 0:
			_line.pop_back()
			pieces.pop_back()
			x -= last.rect.size.x
		else:
			var kept: int = measure(last.text.left(cut), last.bold)
			x -= last.rect.size.x - kept
			last.text = last.text.left(cut)
			last.rect.size.x = kept
		end_line(true)
		var moved := Piece.new()
		moved.text = tail
		moved.color = last.color
		moved.bold = last.bold
		moved.item_id = last.item_id
		moved.full_tip = last.full_tip
		_place(moved, measure(tail, last.bold), last.rect.size.y)
		return true


	## Where [param text] splits to fit [param room] px: after its last space, else its last '.', else nothing (0)
	## off a line start, else as many characters as fit (at least one).
	func _split(text: String, bold: bool, room: int) -> int:
		var fitting: int = 0
		while fitting < text.length() and measure(text.left(fitting + 1), bold) <= room:
			fitting += 1
		# A word ending right at the edge stays when a space follows it (live world map tooltip, 2026-10-23); the NPC
		# dialog needs the space to fit too.
		if not strict and fitting < text.length() and text[fitting] == " ":
			return fitting + 1
		var head: String = text.left(fitting)
		var space: int = head.rfind(" ")
		if space >= 0:
			return space + 1
		var dot: int = head.rfind(".")
		if dot >= 0:
			return dot + 1
		if x > margin:
			return 0
		return maxi(fitting, 1)


	func _place_text(text: String, color: Color, bold: bool) -> void:
		var piece := Piece.new()
		piece.text = text
		piece.color = color
		piece.bold = bold
		_place(piece, measure(text, bold), NPC_TEXT_HEIGHT if strict else _font_height)


	func add_image(texture: Texture2D) -> void:
		if texture == null:
			return
		var size: Vector2i = Vector2i(texture.get_size())
		if x > margin and x + size.x > width - margin:
			end_line(true)
		var piece := Piece.new()
		piece.kind = Kind.IMAGE
		piece.texture = texture
		_place(piece, size.x, size.y)


	## The "#L" marker (its bullet drawn by the view): 18 px wide.
	func add_bullet() -> void:
		var piece := Piece.new()
		piece.kind = Kind.BULLET
		_place(piece, MARKER_WIDTH, NPC_TEXT_HEIGHT if strict else _font_height)


	func _place(piece: Piece, piece_width: int, piece_height: int) -> void:
		piece.menu = menu
		piece.instant = instant
		piece.rect = Rect2i(x, 0, piece_width, piece_height)
		x += piece_width
		_line_height = maxi(_line_height, piece_height)
		_line.append(piece)
		pieces.append(piece)


	## Ends the line ([param forced] by a break: an empty line still takes the font height).
	func end_line(forced: bool) -> void:
		if _line.is_empty() and not forced:
			return
		var height: int = _line_height if not _line.is_empty() else empty_height
		if strict and not _line.is_empty():
			height = maxi(height, NPC_MIN_LINE)
		for piece: Piece in _line:
			var room: int = height - piece.rect.size.y
			var centered: bool = room > CENTER_SLACK and (not strict or piece.menu >= 0 or piece.instant)
			@warning_ignore("integer_division")
			piece.rect.position.y = y + (room / 2 if centered else room)
			if piece.menu >= 0:
				piece.rect.position.y += MENU_DROP
		y += height + LINE_GAP
		x = margin
		_line.clear()
		_line_height = 0
