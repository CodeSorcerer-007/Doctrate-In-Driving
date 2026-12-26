extends SceneTree

func _initialize() -> void:
	var paths := _find("res://game", "gdshader")
	var count := 0
	for path in paths:
		print("compiling ", path)
		var shader := load(path) as Shader
		if shader == null:
			printerr("FAIL load shader: ", path)
			quit(1)
			return
		shader.get_shader_uniform_list()
		count += 1
	print("Compiled %d shaders cleanly" % count)
	quit(0)

func _find(dir: String, ext: String) -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() == ext:
			found.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		if not sub.begins_with("."):
			found.append_array(_find(dir.path_join(sub), ext))
	return found
