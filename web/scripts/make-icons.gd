extends SceneTree

# Makes the web page's small icons from the game's web icon (application/config/icon.web).
# Godot does the resizing, so this works on any OS. From the repository root:
#   godot --headless --path . --script res://web/scripts/make-icons.gd
# Commit the results; prepare-web ships them next to index.html (WEB.md).
# - web/favicon.png (48 px): the browser tab. Godot's export links the full 512 px icon.
# - web/logo.webp (256 px): the loading screen's logo, at most 128 CSS px wide.
const ICON = "res://assets/icon.png"


func _init():
	var icon := Image.load_from_file(ProjectSettings.globalize_path(ICON))
	var favicon := icon.duplicate() as Image
	favicon.resize(48, 48, Image.INTERPOLATE_LANCZOS)
	favicon.convert(Image.FORMAT_RGB8) # The icon is opaque.
	favicon.save_png("res://web/favicon.png")
	var logo := icon.duplicate() as Image
	logo.resize(256, 256, Image.INTERPOLATE_LANCZOS)
	logo.save_webp("res://web/logo.webp", true, 0.85)
	print("web/favicon.png: %d bytes, web/logo.webp: %d bytes" % [
		FileAccess.get_file_as_bytes("res://web/favicon.png").size(),
		FileAccess.get_file_as_bytes("res://web/logo.webp").size()])
	quit()
