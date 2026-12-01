extends SceneTree
var failed := 0
func _initialize() -> void: run.call_deferred()
func settle() -> void:
	for i in 6: await process_frame
func check(ok: bool, note: String) -> void:
	print("PASS: " if ok else "FAIL: ", note)
	if not ok: failed += 1
func run() -> void:
	var ui := GameUI.new(); root.add_child(ui); ui.title_ready()
	for viewport_size in [Vector2i(1600, 900), Vector2i(1280, 800), Vector2i(960, 600)]:
		root.size = viewport_size; await settle()
		check(ui.title_stack.get_global_rect().end.y < ui.title_footer.position.y, "title clears footer " + str(viewport_size))
		check(ui.title_stack.get_global_rect().end.x <= viewport_size.x, "title fits width " + str(viewport_size))
		for section in ["settings", "guide", "credits"]:
			ui.open_menu(section); await settle()
			check(ui.modal_card.get_global_rect().position.y >= 0 and ui.modal_card.get_global_rect().end.y <= viewport_size.y, section + " fits height " + str(viewport_size) + " rect=" + str(ui.modal_card.get_global_rect()))
			check(ui.modal_card.get_global_rect().end.x <= viewport_size.x, section + " fits width " + str(viewport_size))
			ui.close_menu()
		ui.sync_preferences({"large_text": 1})
		ui.dlg_show("officer", "The Officer")
		ui.dlg_text("It is a remarkable piece of apparatus. You will forgive me. I explain it to so few, these days, that I have learned to begin before I am asked.")
		ui.dlg_set_choices(["Let him explain the machine.", "Ask about the condemned man.", "Say nothing. Keep looking."])
		await settle()
		check(ui.dlg.position.y >= 0, "large dialogue fits height " + str(viewport_size))
		check(ui.dlg.get_global_rect().end.x <= viewport_size.x, "large dialogue fits width " + str(viewport_size))
		ui.dlg_hide()
		ui.show_end("The canonical ending", "The Machine Falls Apart", "The Officer lies on the Bed. The Harrow does not write; it stabs. Cogs roll across the sand.", ["You inspected all three parts of the machine.", "You looked closely at the drawings.", "You read the old Commandant’s stone."], "Complicity 8", true)
		await settle()
		check(ui.end_scroll.get_global_rect().position.y >= 0 and ui.end_scroll.get_global_rect().end.y <= viewport_size.y, "ending fits height " + str(viewport_size))
		ui.end.visible = false
	print("LAYOUT CHECK COMPLETE; failures=", failed)
	quit(1 if failed else 0)
