extends SceneTree

# Makes web/loading.webp: "Loading..." in the game's display font and cream, as the ink between
# scenes shows it (UI/fade_layer.gd). After Play, the loading page shows it until the game's
# first frame, which shows the game's own, so the word does not change when the game takes
# over. Godot's text server draws the glyphs, so this works headless. From the repository root:
#   godot --headless --path . --script res://web/scripts/make-loading.gd
# Commit the result; prepare-web ships it next to index.html (WEB.md).
# The image is 4 times the label's size (44 units), with PAD pixels round it: the page draws
# it at a quarter of its height in units (web/shell.html).
const TEXT = "Loading..."
const SIZE = 4 * 44
const PAD = 8
const OUT = "res://web/loading.webp"
# UIKit's display font and CREAM (UI/ui_kit.gd). UIKit itself needs the game's singletons,
# which a script run like this does not have.
const FONT = "res://assets/fonts/display_font.tres"
const CREAM = Color("ffe9b8")


func _init():
	var ts := TextServerManager.get_primary_interface()
	# Kept until the end: the text server's copy of the font goes with it.
	var font := load(FONT) as Font
	var shaped := ts.create_shaped_text()
	ts.shaped_text_add_string(shaped, TEXT, font.get_rids(), SIZE)
	var ascent := ts.shaped_text_get_ascent(shaped)
	var size := ts.shaped_text_get_size(shaped)
	var image := Image.create_empty(ceili(size.x) + 2 * PAD, ceili(size.y) + 2 * PAD, false, Image.FORMAT_RGBA8)
	image.fill(Color(CREAM, 0.0))
	var pen := Vector2(PAD, PAD + ascent)
	for glyph in ts.shaped_text_get_glyphs(shaped):
		for i in glyph.repeat:
			_draw_glyph(ts, image, glyph, pen + glyph.offset)
			pen.x += glyph.advance
	ts.free_rid(shaped)
	image.save_webp(OUT)
	print("%s: %d x %d px, %d bytes" % [OUT, image.get_width(), image.get_height(),
		FileAccess.get_file_as_bytes(OUT).size()])
	quit()


# Adds one glyph's coverage to the image's alpha. Every pixel is cream.
func _draw_glyph(ts: TextServer, image: Image, glyph: Dictionary, at: Vector2):
	var font: RID = glyph.font_rid
	var size := Vector2i(glyph.font_size, 0)
	var index: int = glyph.index
	ts.font_render_glyph(font, size, index)
	var texture := ts.font_get_glyph_texture_idx(font, size, index)
	if texture < 0:
		return
	var atlas := ts.font_get_texture_image(font, size, texture)
	var uv := Rect2i(ts.font_get_glyph_uv_rect(font, size, index))
	var origin := Vector2i((at + ts.font_get_glyph_offset(font, size, index)).round())
	for y in uv.size.y:
		for x in uv.size.x:
			var coverage := atlas.get_pixel(uv.position.x + x, uv.position.y + y).a
			var p := origin + Vector2i(x, y)
			if coverage <= 0.0 or p.x < 0 or p.y < 0 or p.x >= image.get_width() or p.y >= image.get_height():
				continue
			var pixel := image.get_pixelv(p)
			pixel.a = coverage + pixel.a * (1.0 - coverage)
			image.set_pixelv(p, pixel)
