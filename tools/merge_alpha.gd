extends SceneTree
## One-off asset tool: bakes <id>_alpha_1k.jpg into <id>_diff_1k.png and points
## the glTF at the PNG, so foliage gets a real alpha channel.
## Run: godot --headless -s res://tools/merge_alpha.gd

func _init() -> void:
	var dir := DirAccess.open("res://assets/models")
	for id in dir.get_directories():
		var base := "res://assets/models/%s/textures/%s" % [id, id]
		if not FileAccess.file_exists(base + "_alpha_1k.jpg"):
			continue
		var diff := Image.load_from_file(ProjectSettings.globalize_path(base + "_diff_1k.jpg"))
		var alpha := Image.load_from_file(ProjectSettings.globalize_path(base + "_alpha_1k.jpg"))
		diff.convert(Image.FORMAT_RGBA8)
		for y in diff.get_height():
			for x in diff.get_width():
				var c := diff.get_pixel(x, y)
				c.a = alpha.get_pixel(x, y).r
				diff.set_pixel(x, y, c)
		diff.save_png(ProjectSettings.globalize_path(base + "_diff_1k.png"))
		var gpath := ProjectSettings.globalize_path("res://assets/models/%s/%s.gltf" % [id, id])
		var text := FileAccess.get_file_as_string(gpath)
		text = text.replace("textures/%s_diff_1k.jpg" % id, "textures/%s_diff_1k.png" % id)
		var json = JSON.parse_string(text)
		for img in json["images"]:
			if str(img["uri"]).ends_with(".png"):
				img["mimeType"] = "image/png"
		var f := FileAccess.open(gpath, FileAccess.WRITE)
		f.store_string(JSON.stringify(json, "  "))
		f.close()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(base + "_diff_1k.jpg"))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(base + "_alpha_1k.jpg"))
		print("merged ", id)
	quit()
