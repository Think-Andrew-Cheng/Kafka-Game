extends SceneTree

var game: Node
var failures := 0
var output_dir := ""

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, description: String) -> void:
	if condition: print("PASS: ", description)
	else: failures += 1; push_error("FAIL: " + description)

func settle() -> void:
	for i in 8: await process_frame

func shot(label: String) -> void:
	await settle()
	if DisplayServer.get_name() == "headless" or output_dir.is_empty(): return
	await RenderingServer.frame_post_draw
	var err := root.get_texture().get_image().save_png(output_dir.path_join(label + ".png"))
	check(err == OK, "screenshot " + label)

func _run() -> void:
	if not Array(OS.get_cmdline_user_args()).any(func(arg): return arg.begins_with("--prefs=")):
		push_error("Pass --prefs=PATH to a dedicated test preferences file."); quit(2); return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--review-dir="): output_dir = arg.substr(13)
	print("CHECK: initializing presentation systems")
	# Exercise the actual UI, audio, graphics and preferences without rebuilding the valley.
	game = load("res://scripts/game.gd").new(); print("CHECK: game controller loaded")
	game.atmos = Atmos.new(); root.add_child(game.atmos); print("CHECK: atmosphere loaded")
	game.audio = GameAudio.new(); root.add_child(game.audio); print("CHECK: audio loaded")
	game.ui = GameUI.new(); root.add_child(game.ui); print("CHECK: UI loaded")
	game.ui.title_ready()
	game.ui.preference_changed.connect(game._change_preference)
	game.ui.resume_pressed.connect(func(): game.ui.pause.visible = false)
	game.preferences = game.PREF_DEFAULTS.duplicate(); game._apply_preferences()
	await settle()
	var ui: GameUI = game.ui
	check(not ui.enter_btn.disabled, "title becomes ready")
	await shot("01-title")
	ui.open_menu("settings")
	check(ui.modal.visible and ui.settings_controls.size() == 7, "settings opens all seven controls")
	await shot("02-settings")
	ui.settings_controls.large_text.pressed.emit()
	check(game.preferences.large_text == 1 and ui.dlg_line.get_theme_font_size("font_size") == 28, "text preference reaches dialogue")
	ui.settings_controls.steady_camera.pressed.emit()
	check(game.steady_camera, "steady camera preference reaches controller")
	ui.settings_controls.sound.pressed.emit()
	check(not game.audio.sound_on and AudioServer.is_bus_mute(0), "sound setting controls audio bus")
	ui.settings_controls.voice.pressed.emit()
	check(not game.audio.voice_on, "spoken dialogue setting reaches audio")
	ui.settings_controls.sensitivity.pressed.emit()
	check(is_equal_approx(game.mouse_sensitivity, 0.0034), "sensitivity setting reaches controller")
	ui.settings_controls.quality.pressed.emit()
	check(game.atmos.quality == 2, "graphics control changes the active preset")
	var cfg := ConfigFile.new()
	check(cfg.load(game._preferences_path()) == OK, "preferences are written")
	check(int(cfg.get_value("player", "large_text", -1)) == 1, "large text persists")
	game.preferences = game.PREF_DEFAULTS.duplicate(); game._load_preferences(); game._apply_preferences()
	check(game.steady_camera and int(game.preferences.large_text) == 1, "preferences restore after reload")
	ui.pause.visible = true
	var escape := InputEventKey.new(); escape.physical_keycode = KEY_ESCAPE; escape.keycode = KEY_ESCAPE; escape.pressed = true
	Input.parse_input_event(escape); await settle()
	check(not ui.modal.visible and ui.pause.visible, "Escape closes settings without resuming gameplay")
	Input.parse_input_event(escape); await settle()
	check(not ui.pause.visible, "Escape resumes from the menu")
	ui.close_menu(); check(not ui.modal.visible, "settings closes")
	ui.open_menu("guide"); await shot("03-guide"); ui.close_menu()
	ui.open_menu("credits"); await shot("04-credits"); ui.close_menu()
	ui.title.visible = false; game.started = true; game._show_hud(true); ui.set_objective("Walk down into the valley.")
	ui.pause.visible = true
	check(ui.any_sheet_open(), "menu blocks gameplay interaction")
	var stage_before: String = game.S.stage
	game.interact(); check(game.S.stage == stage_before, "interaction cannot pass through menu")
	await shot("05-menu")
	ui.resume_pressed.emit(); check(not ui.pause.visible, "resume closes menu")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ui.dlg_show("officer", "The Officer")
	ui.dlg_text("It is a remarkable piece of apparatus. You will forgive me. I explain it to so few, these days, that I have learned to begin before I am asked.")
	ui.dlg_set_choices(["Let him explain the machine.", "Ask about the condemned man.", "Say nothing. Keep looking."])
	await shot("06-dialogue")
	# Smallest supported window must retain every title action and all dialogue choices.
	if DisplayServer.get_name() == "headless": root.size = Vector2i(960, 600)
	else: DisplayServer.window_set_size(Vector2i(960, 600))
	await settle()
	ui.dlg_hide(); ui.title.visible = true; game._show_hud(false)
	await shot("07-title-compact")
	check(ui.title_stack.get_global_rect().end.y < ui.title_footer.position.y, "compact title clears footer")
	ui.open_menu("settings"); await shot("08-settings-compact")
	check(ui.modal_card.get_global_rect().end.y <= root.get_visible_rect().size.y, "compact settings stay on screen")
	ui.close_menu(); ui.title.visible = false; ui.dlg.visible = true
	await shot("09-dialogue-compact")
	print("CHECK: dialogue line min=", ui.dlg_line.custom_minimum_size, " panel=", ui.dlg.size)
	check(ui.dlg.position.y >= 0 and ui.dlg.get_global_rect().end.x <= root.get_visible_rect().size.x, "large dialogue fits compact window; rect=" + str(ui.dlg.get_global_rect()) + " viewport=" + str(root.get_visible_rect()))
	ui.pause.visible = true; ui.open_menu("settings")
	ui.show_end("Ending", "The Machine Falls Apart", "The valley falls quiet.", [], "", true)
	check(ui.end.visible and not ui.pause.visible and not ui.modal.visible, "ending closes in-game menus")
	print("PRESENTATION REVIEW COMPLETE; failures=", failures)
	game.audio.set_sound(true)
	game.free()
	quit(1 if failures else 0)
