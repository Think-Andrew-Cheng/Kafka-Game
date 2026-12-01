extends SceneTree
func _init():
	Character.load_library()
	for n in Character.LIB.get_animation_list():
		var a = Character.LIB.get_animation(n)
		print(n, " len=", a.length, " tracks=", a.get_track_count())
	quit()
