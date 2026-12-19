extends Node
## Looks up art and audio by manifest id (autoload "Assets").
## The manifest, core/asset_manifest.json, lists every file by id, path, and size,
## so art and audio drop in under those paths without code changes.
## A missing file returns null, and callers show or play a placeholder instead.

const MANIFEST_PATH := "res://core/asset_manifest.json"

## Asset id -> {path, size, ...}, merged from every section of the manifest.
var entries: Dictionary = {}


func _ready() -> void:
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	for section in manifest:
		if section.begins_with("_"):
			continue
		for id in manifest[section]:
			entries[id] = manifest[section][id]


func path(id: String) -> String:
	return entries.get(id, {}).get("path", "")


## True when the manifest lists the id and its file exists in the build.
func exists(id: String) -> bool:
	var p := path(id)
	return not p.is_empty() and ResourceLoader.exists(p)


## An entry with "frames": N is a horizontal strip of N frames, each "size" wide,
## and comes back as a texture that loops them at "fps" (default 6), or plays
## them once and holds the last frame when "loop" is false.
func texture(id: String) -> Texture2D:
	if not exists(id):
		return null
	var tex: Texture2D = load(path(id))
	var frames := int(entries[id].get("frames", 1))
	if frames <= 1:
		return tex
	var anim := AnimatedTexture.new()
	anim.frames = frames
	anim.speed_scale = float(entries[id].get("fps", 6))
	# "loop": false plays the strip once and holds its last frame.
	anim.one_shot = not bool(entries[id].get("loop", true))
	# AnimatedTexture ignores an AtlasTexture's region, so each frame is its own image.
	var strip := tex.get_image()
	var w := strip.get_width() / frames
	for i in frames:
		var frame := ImageTexture.create_from_image(strip.get_region(Rect2i(i * w, 0, w, strip.get_height())))
		anim.set_frame_texture(i, frame)
		anim.set_frame_duration(i, 1.0)
	return anim


func sound(id: String) -> AudioStream:
	return load(path(id)) if exists(id) else null


## Expected [width, height] in pixels for an art id, or [0, 0].
func size(id: String) -> Vector2i:
	var s: Array = entries.get(id, {}).get("size", [0, 0])
	return Vector2i(int(s[0]), int(s[1]))
