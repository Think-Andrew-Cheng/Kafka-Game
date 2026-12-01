class_name Paint
## Small 2D drawings rendered once into textures (dial faces, signs, inscriptions, papers), the way the browser
## build painted canvases. Each drawing is a SubViewport with a Node2D whose draw signal calls your function.

static var _host: Node = null
static var fonts := {}

static func host(n: Node) -> void:
	_host = n

static func texture(size: Vector2i, fn: Callable, transparent := false) -> ViewportTexture:
	var vp := SubViewport.new()
	vp.size = size
	vp.transparent_bg = transparent
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.disable_3d = true
	vp.msaa_2d = Viewport.MSAA_4X
	var n := Node2D.new()
	n.draw.connect(func(): fn.call(n))
	vp.add_child(n)
	_host.add_child(vp)
	return vp.get_texture()

## fonts from the operating system, so there is nothing to download: Georgia for the serif, Menlo for the mono
static func font(kind: String) -> Font:
	if fonts.has(kind): return fonts[kind]
	var f := SystemFont.new()
	match kind:
		"serif": f.font_names = PackedStringArray(["Georgia", "Baskerville", "Times New Roman", "serif"])
		"serif_bold":
			f.font_names = PackedStringArray(["Georgia", "Baskerville", "Times New Roman", "serif"]); f.font_weight = 700
		"serif_italic":
			f.font_names = PackedStringArray(["Georgia", "Baskerville", "Times New Roman", "serif"]); f.font_italic = true
		"display":
			f.font_names = PackedStringArray(["Baskerville", "Didot", "Georgia", "serif"]); f.font_weight = 600
		"display_italic":
			f.font_names = PackedStringArray(["Baskerville", "Didot", "Georgia", "serif"]); f.font_italic = true; f.font_weight = 600
		"mono": f.font_names = PackedStringArray(["Menlo", "SF Mono", "Monaco", "Courier New", "monospace"])
		"mono_bold":
			f.font_names = PackedStringArray(["Menlo", "SF Mono", "Monaco", "Courier New", "monospace"]); f.font_weight = 700
		_: f.font_names = PackedStringArray(["Georgia", "serif"])
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	fonts[kind] = f
	return f

## a filled ring segment from angle a0 to a1 between radii r0 and r1
static func arc_band(n: CanvasItem, c: Vector2, r0: float, r1: float, a0: float, a1: float, col: Color, seg := 32) -> void:
	var pts := PackedVector2Array()
	for i in seg + 1: pts.append(c + Vector2(cos(lerpf(a0, a1, float(i) / seg)), sin(lerpf(a0, a1, float(i) / seg))) * r1)
	for i in seg + 1: pts.append(c + Vector2(cos(lerpf(a1, a0, float(i) / seg)), sin(lerpf(a1, a0, float(i) / seg))) * r0)
	n.draw_colored_polygon(pts, col)
