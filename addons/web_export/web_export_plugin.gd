@tool
extends EditorExportPlugin

## Web exports swap the heaviest assets for the lean copies in assets/web/ (WEB.md):
## 1K instead of 4K floor and wall textures, ~100 kbps Ogg Vorbis instead of 256 kbps MP3 music.
## Desktop and Android exports are unchanged. The "Web" preset in export_presets.cfg includes
## assets/web/; this plugin leaves the originals out, since no exported scene uses them any more.
const WEB_SWAPS := {
	"res://TilesCeramicSquareLarge001/TilesCeramicSquareLarge001_GLOSS_4K.jpg": "res://assets/web/TilesCeramicSquareLarge001_GLOSS_1K.jpg",
	"res://TilesCeramicSquareLarge001/TilesCeramicSquareLarge001_NRM_4K.jpg": "res://assets/web/TilesCeramicSquareLarge001_NRM_1K.jpg",
	"res://TilesCeramicSquareLarge001/TilesCeramicSquareLarge001_REFL_4K.jpg": "res://assets/web/TilesCeramicSquareLarge001_REFL_1K.jpg",
	"res://assets/music/metal-dark-matter-111451.mp3": "res://assets/web/metal-dark-matter-111451.ogg",
	"res://assets/music/brostep-metal-fusion-with-polyrhythmic-elements-225089.mp3": "res://assets/web/brostep-metal-fusion-with-polyrhythmic-elements-225089.ogg",
}


var _web := false


func _get_name() -> String:
	return "MolotovWebAssets"


func _export_begin(features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	_web = features.has("web")


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if _web and WEB_SWAPS.has(path):
		skip()


func _begin_customize_resources(_platform: EditorExportPlatform, features: PackedStringArray) -> bool:
	return features.has("web")


func _get_customization_configuration_hash() -> int:
	return hash(WEB_SWAPS)


## Called for every resource that an exported scene or resource uses, including the textures
## inside built-in materials. Returning a resource replaces the original in the exported file.
func _customize_resource(resource: Resource, _path: String) -> Resource:
	var lean_path: String = WEB_SWAPS.get(resource.resource_path, "")
	if lean_path.is_empty():
		return null
	var lean := load(lean_path)
	if lean == null:
		push_error("Web export: cannot load %s (run the editor once to import it)" % lean_path)
		return null
	return lean
