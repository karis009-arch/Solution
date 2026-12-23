class_name TextureCache
extends RefCounted
## Lazily loads and caches optional external textures from res://assets/textures/,
## checking common formats (.png, .webp, .jpg) when an extension is omitted or missing.

static var _cache: Dictionary = {}


static func get_texture(res_path: String) -> Texture2D:
	if _cache.has(res_path):
		return _cache[res_path]

	var tex: Texture2D = _try_load(res_path)
	if tex == null:
		var base := res_path.get_basename()
		for ext in ["png", "webp", "jpg", "jpeg"]:
			var candidate := "%s.%s" % [base, ext]
			if candidate != res_path:
				tex = _try_load(candidate)
				if tex != null:
					break

	_cache[res_path] = tex
	return tex


static func _try_load(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path)
		if loaded is Texture2D:
			return loaded
	return null


static func clear() -> void:
	_cache.clear()
