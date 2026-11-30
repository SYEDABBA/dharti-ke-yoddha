extends Node3D
# Dharti ke Yoddha (Godot 4) - first build, concept-art look. Everything is built from code, no asset files.

const HALF := 150.0
var noise := FastNoiseLite.new()
var t := 0.0
var hero: Node3D
var hero_parts := {}
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var P := {"x": 0.0, "z": 20.0, "a": PI, "hp": 100.0, "food": 100.0, "st": 100.0, "atk": 0.0, "cd": 0.0, "roll": 0.0, "kills": 0, "speed": 0.0, "guard": 0.0, "potion": 3, "back": 0.0, "dashv": 0.0, "stg": 0}
var cam_a := 0.0
var cam_p := 0.30
var enemies: Array = []
var animals: Array = []
var bolt: MeshInstance3D
var bolt_mesh := ImmediateMesh.new()
var tri_light: OmniLight3D
var hud: Control
var msg := "Adhyay 1: Purane ghar (jhopdi) tak jao, phir 5 shadow rakshas maaro."
var msg_t := 0.0
var won := false
var qual := 0
var fps_txt := "FPS --"
var fps_n := 0
var fps_t := 0.0
var joy_id := -1
var joy_c := Vector2.ZERO
var joy_v := Vector2.ZERO
var look_id := -1
var btns := {}
var hut_pos := Vector3.ZERO
var shot_mode := false
var frames := 0
var hit_flash := 0.0
var boss: Dictionary = {}
var pickups: Array = []
var dmg_mult := 1.0
var sun_e0 := 1.0
var storm_f := 0.0
var spawn_t := 2.0
var lm := {}
var shake := 0.0
var story_started := false

func river_x(z: float) -> float:
	return sin(z * 0.025) * 28.0 - 10.0

func has_glb(p: String) -> bool:
	return ResourceLoader.exists(p)

func glb_mesh(p: String) -> Mesh:
	if not has_glb(p):
		return null
	var ps: PackedScene = load(p)
	var inst := ps.instantiate()
	var found: Array = []
	_find_mesh(inst, found)
	var am := ArrayMesh.new()
	for mi_ in found:
		var xf: Transform3D = Transform3D.IDENTITY
		var nd: Node = mi_
		while nd != null and nd != inst:
			if nd is Node3D:
				xf = nd.transform * xf
			nd = nd.get_parent()
		var m: Mesh = mi_.mesh
		for si in m.get_surface_count():
			var arr: Array = m.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nv := PackedVector3Array()
			for v in vs:
				nv.append(xf * v)
			arr[Mesh.ARRAY_VERTEX] = nv
			if arr[Mesh.ARRAY_NORMAL] != null:
				var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				var nn := PackedVector3Array()
				for v in ns:
					nn.append((xf.basis * v).normalized())
				arr[Mesh.ARRAY_NORMAL] = nn
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			am.surface_set_material(am.get_surface_count() - 1, m.surface_get_material(si))
	inst.queue_free()
	return am

func _find_mesh(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_find_mesh(c, out)

func scatter(paths: Array, pts: Array, sc_lo: float, sc_hi: float, yoff := 0.0, seed_v := 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var groups := {}
	for i in pts.size():
		var p: String = paths[i % paths.size()]
		if not groups.has(p):
			groups[p] = []
		groups[p].append(pts[i])
	for p in groups:
		var mesh := glb_mesh(p)
		if mesh == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		var arr: Array = groups[p]
		mm.instance_count = arr.size()
		for i in arr.size():
			var sc := rng.randf_range(sc_lo, sc_hi)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
			mm.set_instance_transform(i, Transform3D(b, arr[i] + Vector3(0, yoff, 0)))
		var mi_ := MultiMeshInstance3D.new()
		mi_.multimesh = mm
		add_child(mi_)

func hgt(x: float, z: float) -> float:
	var h := noise.get_noise_2d(x, z) * 9.0 + 3.0
	var d: float = abs(x - river_x(z))
	if d < 14.0:
		var k: float = 1.0 - d / 14.0
		h = lerp(h, -2.5, k * k * (3.0 - 2.0 * k))
	var m: float = clamp((Vector2(x, z).length() - 110.0) / 40.0, 0.0, 1.0)
	h += m * m * 22.0
	return h

func mat(c: Color, emis := 0.0, unshaded := false, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if emis > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emis
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func mi(parent: Node, mesh: Mesh, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = m
	n.position = pos
	n.rotation = rot
	n.scale = scl
	parent.add_child(n)
	return n

func cyl(r1: float, r2: float, h: float, seg := 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r1
	c.top_radius = r2
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

func cap(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 10
	c.rings = 4
	return c

func sph(r: float, seg := 12) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = seg / 2
	return s

func _ready() -> void:
	noise.seed = 7
	noise.frequency = 0.012
	noise.fractal_octaves = 3
	shot_mode = "shot" in OS.get_cmdline_user_args()
	build_env()
	build_terrain()
	build_water()
	build_far()
	build_trees()
	build_hut()
	build_hero()
	build_wildlife()
	build_enemies()
	build_hud()
	cam = Camera3D.new()
	cam.far = 1200.0
	cam.fov = 56.0
	add_child(cam)
	cam.make_current()
	setup_story()
	if shot_mode:
		P.x = hut_pos.x + 12.0
		P.z = hut_pos.z + 16.0
		P.a = PI
		cam_a = 0.35

func build_env() -> void:
	env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.09, 0.15, 0.30)
	sm.sky_horizon_color = Color(0.92, 0.58, 0.42)
	sm.ground_horizon_color = Color(0.7, 0.5, 0.42)
	sm.ground_bottom_color = Color(0.45, 0.4, 0.35)
	sm.sun_angle_max = 25.0
	sm.sun_curve = 0.15
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.38, 0.45, 0.65)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.fog_enabled = true
	env.fog_light_color = Color(0.55, 0.58, 0.68)
	env.fog_density = 0.0075
	env.fog_sky_affect = 0.25
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.15
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.78, 0.55)
	sun.light_energy = 1.0
	sun.rotation_degrees = Vector3(-24, -35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	# soft clouds
	var cm := mat(Color(1, 0.97, 0.92, 0.8), 0.0, true)
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 26:
		var a := rng.randf() * TAU
		var d := 380.0 + rng.randf() * 200.0
		var c := mi(self, sph(1.0, 8), cm, Vector3(cos(a) * d, 130.0 + rng.randf() * 90.0, sin(a) * d), Vector3.ZERO, Vector3(70 + rng.randf() * 60, 9 + rng.randf() * 6, 30 + rng.randf() * 20))
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func build_terrain() -> void:
	var n := 100
	var cell := HALF * 2.0 / n
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for j in n + 1:
		for i in n + 1:
			var x := -HALF + i * cell
			var z := -HALF + j * cell
			pts.append(Vector3(x, hgt(x, z), z))
	var col := func(p: Vector3) -> Color:
		var h := p.y
		var sl: float = abs(hgt(p.x + 2, p.z) - hgt(p.x - 2, p.z)) * 0.25
		var c := Color(0.20, 0.42, 0.14).lerp(Color(0.32, 0.5, 0.18), clamp(h / 8.0, 0, 1))
		if h < -0.6:
			c = Color(0.55, 0.47, 0.32)
		elif h < 0.4:
			c = c.lerp(Color(0.62, 0.52, 0.34), 0.7)
		if sl > 0.35 or h > 20.0:
			c = Color(0.5, 0.46, 0.42)
		if h > 26.0:
			c = Color(0.92, 0.94, 0.97)
		return c
	for j in n:
		for i in n:
			var a: Vector3 = pts[j * (n + 1) + i]
			var b: Vector3 = pts[j * (n + 1) + i + 1]
			var c: Vector3 = pts[(j + 1) * (n + 1) + i]
			var d: Vector3 = pts[(j + 1) * (n + 1) + i + 1]
			for tri in [[a, b, c], [b, d, c]]:
				var nn: Vector3 = -(tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				for v in tri:
					st.set_normal(nn)
					st.set_color(col.call(v))
					st.add_vertex(v)
	var m := mat(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	var tm := MeshInstance3D.new()
	tm.mesh = st.commit()
	tm.material_override = m
	add_child(tm)

func build_water() -> void:
	var wm := mat(Color(0.18, 0.5, 0.62, 0.78), 0.0, false, 0.15)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.metallic = 0.3
	var pl := PlaneMesh.new()
	pl.size = Vector2(HALF * 2.0, HALF * 2.0)
	var w := mi(self, pl, wm, Vector3(0, -1.4, 0))
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# lotus pads and flowers
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var pads := MultiMeshInstance3D.new()
	var pm := MultiMesh.new()
	pm.transform_format = MultiMesh.TRANSFORM_3D
	var pc := cyl(1.0, 1.0, 0.05, 10)
	pm.mesh = pc
	var fl := MultiMeshInstance3D.new()
	var fm := MultiMesh.new()
	fm.transform_format = MultiMesh.TRANSFORM_3D
	var fc := CylinderMesh.new()
	fc.top_radius = 0.02
	fc.bottom_radius = 0.34
	fc.height = 0.45
	fc.radial_segments = 6
	fm.mesh = fc
	var lst: Array = []
	for k in 400:
		var z := -HALF + rng.randf() * HALF * 2.0
		var x := river_x(z) + (rng.randf() - 0.5) * 22.0
		if hgt(x, z) < -1.7 and abs(x) < HALF:
			lst.append(Vector3(x, -1.36, z))
			if lst.size() >= 110:
				break
	pm.instance_count = lst.size()
	fm.instance_count = lst.size()
	for i in lst.size():
		var s := 0.8 + rng.randf() * 0.9
		pm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, 1, s)), lst[i]))
		fm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s, s)), lst[i] + Vector3(0.2, 0.22, 0.1)))
	if has_glb("res://assets/nature/lily_large.glb"):
		var lm := glb_mesh("res://assets/nature/lily_large.glb")
		if lm != null:
			pm.mesh = lm
	pads.multimesh = pm
	if pm.mesh == pc:
		pads.material_override = mat(Color(0.2, 0.5, 0.2))
	fl.multimesh = fm
	fl.material_override = mat(Color(1.0, 0.45, 0.72), 0.4)
	add_child(pads)
	add_child(fl)

func build_far() -> void:
	# misty mountains ring + temple on the tall one
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var spots := [[0, -520, 300, 230], [-420, -330, 190, 150], [430, -300, 210, 160], [560, 120, 160, 140], [-560, 160, 180, 150], [-200, 540, 170, 140], [260, 520, 160, 130]]
	var idx := 0
	for s in spots:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var seg := 11
		var rings := 7
		var verts := []
		for r in rings + 1:
			var row := []
			for k in seg:
				var a := k * TAU / seg
				var f := float(r) / rings
				var rad: float = s[3] * (1.0 - f) * (1.0 + (rng.randf() - 0.5) * 0.28 * (1.0 - f))
				row.append(Vector3(cos(a) * rad, f * s[2] + (rng.randf() - 0.5) * s[2] * 0.05 * (1.0 - f), sin(a) * rad))
			verts.append(row)
		for r in rings:
			for k in seg:
				var k2 := (k + 1) % seg
				var q := [verts[r][k], verts[r][k2], verts[r + 1][k], verts[r + 1][k2]]
				for tri in [[q[0], q[2], q[1]], [q[1], q[2], q[3]]]:
					var cr: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0])
					var rad := Vector3(tri[0].x + tri[1].x + tri[2].x, 0, tri[0].z + tri[1].z + tri[2].z)
					if cr.dot(rad) > 0.0:
						tri = [tri[0], tri[2], tri[1]]
						cr = -cr
					var nn: Vector3 = -cr.normalized()
					for v in tri:
						var f2: float = v.y / s[2]
						var c := Color(0.30, 0.38, 0.5).lerp(Color(0.5, 0.5, 0.58), f2)
						if f2 > 0.66:
							c = Color(0.93, 0.95, 1.0)
						st.set_normal(nn)
						st.set_color(c)
						st.add_vertex(v)
		var m := mat(Color.WHITE)
		m.vertex_color_use_as_albedo = true
		var mm := MeshInstance3D.new()
		mm.mesh = st.commit()
		mm.material_override = m
		mm.position = Vector3(s[0], -10, s[1])
		mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mm)
		if idx == 0:
			var tp := Node3D.new()
			tp.position = Vector3(s[0], s[2] - 14, s[1] + 4)
			add_child(tp)
			mi(tp, BoxMesh.new(), mat(Color(0.96, 0.9, 0.78), 0.2), Vector3(0, 3, 0), Vector3.ZERO, Vector3(14, 6, 14))
			mi(tp, cyl(8.5, 0.1, 9, 8), mat(Color(1, 0.8, 0.25), 0.9), Vector3(0, 10.5, 0))
			mi(tp, cyl(0.25, 0.25, 7, 5), mat(Color(1, 0.9, 0.5), 1.4), Vector3(0, 18, 0))
			var ol := OmniLight3D.new()
			ol.light_color = Color(1, 0.8, 0.4)
			ol.omni_range = 60
			ol.light_energy = 2.0
			ol.position = Vector3(0, 12, 8)
			tp.add_child(ol)
		idx += 1
	# mist bands
	var mm2 := mat(Color(1, 0.95, 0.88, 0.35), 0.0, true)
	mm2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in 16:
		var a := i * TAU / 16.0
		var m := mi(self, sph(1.0, 8), mm2, Vector3(cos(a) * 330.0, 12.0 + rng.randf() * 30.0, sin(a) * 330.0), Vector3.ZERO, Vector3(120, 14, 60))
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func build_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	if has_glb("res://assets/nature/tree_pineTallA.glb"):
		var tp: Array = []
		var rp: Array = []
		var bp: Array = []
		var fp: Array = []
		for k in 3000:
			var x := -HALF + rng.randf() * HALF * 2.0
			var z := -HALF + rng.randf() * HALF * 2.0
			var h := hgt(x, z)
			var nearhut: float = Vector2(x - 17.7, z - 4.0).length()
			if h > 0.2 and h < 17.0 and Vector2(x, z).length() < 148.0 and Vector2(x - 10, z - 20).length() > 14.0 and nearhut > 16.0:
				var r := rng.randf()
				if tp.size() < 260 and r < 0.55:
					tp.append(Vector3(x, h, z))
				elif rp.size() < 90 and r < 0.7:
					rp.append(Vector3(x, h, z))
				elif bp.size() < 120 and r < 0.88:
					bp.append(Vector3(x, h, z))
				elif fp.size() < 150:
					fp.append(Vector3(x, h, z))
		scatter(["res://assets/nature/tree_pineTallA.glb", "res://assets/nature/tree_pineTallB.glb", "res://assets/nature/tree_pineTallC_detailed.glb", "res://assets/nature/tree_pineDefaultA.glb", "res://assets/nature/tree_oak.glb", "res://assets/nature/tree_fat.glb", "res://assets/nature/tree_detailed.glb"], tp, 3.0, 5.0, 0.0, 1)
		scatter(["res://assets/nature/rock_largeA.glb", "res://assets/nature/rock_largeC.glb", "res://assets/nature/rock_tallB.glb", "res://assets/nature/rock_smallA.glb", "res://assets/nature/rock_smallG.glb", "res://assets/nature/stump_old.glb", "res://assets/nature/log_large.glb"], rp, 2.5, 4.5, 0.0, 2)
		scatter(["res://assets/nature/plant_bush.glb", "res://assets/nature/plant_bushLarge.glb", "res://assets/nature/plant_bushDetailed.glb", "res://assets/nature/mushroom_redGroup.glb", "res://assets/nature/grass_large.glb"], bp, 2.5, 4.0, 0.0, 3)
		scatter(["res://assets/nature/flower_purpleA.glb", "res://assets/nature/flower_redB.glb", "res://assets/nature/flower_yellowA.glb", "res://assets/nature/grass_leafsLarge.glb"], fp, 3.0, 4.5, 0.0, 4)
		return
	var tr := MultiMesh.new()
	tr.transform_format = MultiMesh.TRANSFORM_3D
	tr.mesh = cyl(0.35, 0.5, 3.0, 6)
	var f1 := MultiMesh.new()
	f1.transform_format = MultiMesh.TRANSFORM_3D
	var cone := cyl(2.6, 0.0, 4.5, 7)
	f1.mesh = cone
	var f2 := MultiMesh.new()
	f2.transform_format = MultiMesh.TRANSFORM_3D
	f2.mesh = cyl(2.0, 0.0, 3.6, 7)
	var lst: Array = []
	for k in 900:
		var x := -HALF + rng.randf() * HALF * 2.0
		var z := -HALF + rng.randf() * HALF * 2.0
		var h := hgt(x, z)
		if h > 0.2 and h < 17.0 and Vector2(x - 10, z - 20).length() > 14.0 and Vector2(x - 17.7, z - 4.0).length() > 18.0 and Vector2(x, z).length() < 148.0:
			lst.append(Vector3(x, h, z))
			if lst.size() >= 230:
				break
	tr.instance_count = lst.size()
	f1.instance_count = lst.size()
	f2.instance_count = lst.size()
	for i in lst.size():
		var s := 0.8 + rng.randf() * 0.9
		var b := Basis().scaled(Vector3(s, s, s))
		tr.set_instance_transform(i, Transform3D(b, lst[i] + Vector3(0, 1.5 * s, 0)))
		f1.set_instance_transform(i, Transform3D(b, lst[i] + Vector3(0, 4.2 * s, 0)))
		f2.set_instance_transform(i, Transform3D(b, lst[i] + Vector3(0, 6.2 * s, 0)))
	for pair in [[tr, Color(0.33, 0.22, 0.14)], [f1, Color(0.16, 0.38, 0.2)], [f2, Color(0.22, 0.46, 0.24)]]:
		var m := MultiMeshInstance3D.new()
		m.multimesh = pair[0]
		m.material_override = mat(pair[1])
		add_child(m)

func build_hut() -> void:
	var x := river_x(-12.0) + 24.0
	var z := -12.0
	var y := hgt(x, z)
	hut_pos = Vector3(x, y, z)
	var h := Node3D.new()
	h.position = hut_pos
	h.rotation.y = -0.6
	add_child(h)
	mi(h, cyl(3.6, 3.6, 2.8, 10), mat(Color(0.5, 0.36, 0.22)), Vector3(0, 1.4, 0))
	mi(h, cyl(5.4, 0.05, 3.2, 12), mat(Color(0.78, 0.6, 0.3)), Vector3(0, 4.3, 0))
	mi(h, BoxMesh.new(), mat(Color(0.12, 0.07, 0.04)), Vector3(0, 1.0, 3.6), Vector3.ZERO, Vector3(1.4, 2.0, 0.3))
	for sx in [-2.0, 2.0]:
		mi(h, cyl(0.15, 0.15, 3.0, 5), mat(Color(0.4, 0.27, 0.15)), Vector3(sx, 1.5, 4.0))
	var wl := OmniLight3D.new()
	wl.light_color = Color(1, 0.7, 0.35)
	wl.omni_range = 9
	wl.light_energy = 1.4
	wl.position = Vector3(0, 1.8, 4.5)
	h.add_child(wl)

func build_hero() -> void:
	hero = Node3D.new()
	add_child(hero)
	var skin := mat(Color(0.78, 0.55, 0.38), 0.0, false, 0.7)
	var dhoti := mat(Color(0.93, 0.88, 0.76))
	var red := mat(Color(0.85, 0.27, 0.1), 0.15)
	var gold := mat(Color(1.0, 0.78, 0.2), 0.6, false, 0.3)
	var hair := mat(Color(0.06, 0.05, 0.08), 0.0, false, 0.6)
	var body := Node3D.new()
	hero.add_child(body)
	hero_parts["body"] = body
	# legs
	for s in [-1, 1]:
		var lp := Node3D.new()
		lp.position = Vector3(0.17 * s, 0.95, 0)
		body.add_child(lp)
		mi(lp, cap(0.16, 0.95), skin, Vector3(0, -0.45, 0))
		mi(lp, cyl(0.2, 0.26, 0.55, 8), dhoti, Vector3(0, -0.12, 0))
		mi(lp, cyl(0.15, 0.15, 0.12, 8), gold, Vector3(0, -0.85, 0))
		hero_parts["leg" + str(s)] = lp
	# dhoti skirt + waist sash
	mi(body, cyl(0.34, 0.5, 0.7, 10), dhoti, Vector3(0, 0.95, 0))
	mi(body, cyl(0.37, 0.37, 0.14, 10), red, Vector3(0, 1.28, 0))
	mi(body, BoxMesh.new(), red, Vector3(0.28, 0.85, 0.2), Vector3(0, 0, -0.12), Vector3(0.12, 0.7, 0.04))
	# torso (bare chest)
	mi(body, cap(0.3, 0.95), skin, Vector3(0, 1.72, 0), Vector3.ZERO, Vector3(1.3, 1.0, 0.8))
	# diagonal sash
	mi(body, BoxMesh.new(), red, Vector3(0.0, 1.72, 0.0), Vector3(0, 0, 0.78), Vector3(0.12, 1.15, 0.55))
	# head
	var head := Node3D.new()
	head.position = Vector3(0, 2.4, 0)
	body.add_child(head)
	mi(head, sph(0.2), skin, Vector3.ZERO, Vector3.ZERO, Vector3(1, 1.1, 1))
	mi(head, sph(0.23), hair, Vector3(0, 0.07, -0.04), Vector3.ZERO, Vector3(1, 0.9, 1.05))
	mi(head, cyl(0.2, 0.2, 0.05, 10), red, Vector3(0, 0.1, 0))
	for k in 6:
		var a := (k / 5.0 - 0.5) * 1.5
		var st := mi(head, cap(0.06, 1.1), hair, Vector3(sin(a) * 0.17, -0.5, -0.2), Vector3(0.15, 0, -a * 0.2))
		hero_parts["hair" + str(k)] = st
	for sx in [-0.07, 0.07]:
		mi(head, sph(0.025, 6), mat(Color(1, 1, 1), 1.0, true), Vector3(sx, 0.02, 0.18))
	# arms
	for s in [-1, 1]:
		var ap := Node3D.new()
		ap.position = Vector3(0.42 * s, 2.15, 0)
		body.add_child(ap)
		mi(ap, cap(0.1, 0.75), skin, Vector3(0, -0.32, 0))
		mi(ap, cyl(0.12, 0.12, 0.12, 8), gold, Vector3(0, -0.1, 0))
		mi(ap, cyl(0.11, 0.11, 0.1, 8), gold, Vector3(0, -0.62, 0))
		hero_parts["arm" + str(s)] = ap
	# trishul in right hand
	var ap: Node3D = hero_parts["arm1"]
	var tri := Node3D.new()
	tri.position = Vector3(0, -0.66, 0.1)
	tri.rotation = Vector3(0.0, 0, 0)
	ap.add_child(tri)
	hero_parts["tri"] = tri
	var gm := mat(Color(1.0, 0.8, 0.25), 1.2, false, 0.25)
	mi(tri, cyl(0.035, 0.035, 2.7, 6), gm, Vector3(0, 0.5, 0))
	mi(tri, cyl(0.07, 0.0, 0.75, 6), gm, Vector3(0, 2.25, 0))
	for s in [-1, 1]:
		mi(tri, cyl(0.05, 0.0, 0.55, 6), gm, Vector3(0.22 * s, 2.0, 0), Vector3(0, 0, -0.1 * s))
		mi(tri, cyl(0.03, 0.03, 0.3, 5), gm, Vector3(0.14 * s, 1.74, 0), Vector3(0, 0, 1.0 * s))
	mi(tri, sph(0.08, 8), mat(Color(0.5, 0.9, 1.0), 2.5, true), Vector3(0, 1.75, 0))
	mi(tri, BoxMesh.new(), red, Vector3(0.08, 1.2, 0), Vector3(0, 0.4, 0.2), Vector3(0.1, 0.55, 0.01))
	tri_light = OmniLight3D.new()
	tri_light.light_color = Color(1.0, 0.85, 0.5)
	tri_light.omni_range = 7.0
	tri_light.light_energy = 1.6
	tri_light.position = Vector3(0, 2.1, 0)
	tri.add_child(tri_light)
	bolt = MeshInstance3D.new()
	bolt.mesh = bolt_mesh
	var bm := mat(Color(0.75, 0.93, 1.0), 4.0, true)
	bolt.material_override = bm
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tri.add_child(bolt)
	# glow halo
	var hm := mat(Color(1.0, 0.85, 0.4, 0.28), 0.0, true)
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var halo := mi(tri, sph(0.55, 10), hm, Vector3(0, 2.0, 0))
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero.scale = Vector3.ONE * 1.3

func build_wildlife() -> void:
	# peacocks near hut
	for i in 3:
		var g := Node3D.new()
		var x := hut_pos.x - 6.0 + i * 3.0
		var z := hut_pos.z + 9.0 + i * 1.5
		g.position = Vector3(x, hgt(x, z), z)
		add_child(g)
		var blue := mat(Color(0.05, 0.3, 0.75), 0.5, false, 0.4)
		var green := mat(Color(0.1, 0.6, 0.4), 0.4)
		mi(g, sph(0.28, 8), blue, Vector3(0, 0.55, 0), Vector3.ZERO, Vector3(0.8, 0.8, 1.3))
		mi(g, cap(0.05, 0.5), blue, Vector3(0, 0.95, 0.25), Vector3(0.3, 0, 0))
		mi(g, sph(0.07, 6), blue, Vector3(0, 1.2, 0.33))
		mi(g, cyl(0.03, 0.0, 0.12, 4), mat(Color(1, 0.8, 0.2)), Vector3(0, 1.2, 0.45), Vector3(PI / 2, 0, 0))
		mi(g, cyl(0.02, 0.02, 0.45, 4), mat(Color(0.4, 0.3, 0.2)), Vector3(0.06, 0.2, 0.05))
		mi(g, cyl(0.02, 0.02, 0.45, 4), mat(Color(0.4, 0.3, 0.2)), Vector3(-0.06, 0.2, 0.05))
		var fan := Node3D.new()
		fan.position = Vector3(0, 0.6, -0.3)
		g.add_child(fan)
		for k in 9:
			var a := (k / 8.0 - 0.5) * 2.2
			var f := Node3D.new()
			f.rotation = Vector3(-0.9, 0, a)
			fan.add_child(f)
			mi(f, BoxMesh.new(), green, Vector3(0, 0.0, -0.6), Vector3.ZERO, Vector3(0.12, 0.02, 1.2))
			mi(f, sph(0.07, 6), mat(Color(0.1, 0.4, 1.0), 1.6, false), Vector3(0, 0.02, -1.15))
		animals.append({"n": g, "t": "mor", "ph": randf() * 6.0, "home": g.position})
	# crocodiles in the river
	for i in 4:
		var z := -40.0 + i * 28.0
		var x := river_x(z) + 3.0
		var g := Node3D.new()
		g.position = Vector3(x, -1.25, z)
		add_child(g)
		var gm := mat(Color(0.2, 0.34, 0.15), 0.0, false, 0.6)
		mi(g, BoxMesh.new(), gm, Vector3(0, 0.0, 0), Vector3.ZERO, Vector3(0.9, 0.4, 3.0))
		mi(g, BoxMesh.new(), gm, Vector3(0, 0.0, 2.1), Vector3.ZERO, Vector3(0.55, 0.28, 1.5))
		mi(g, cyl(0.3, 0.0, 2.2, 5), gm, Vector3(0, 0.0, -2.4), Vector3(-PI / 2, 0, 0))
		for sx in [-0.18, 0.18]:
			mi(g, sph(0.09, 6), mat(Color(1, 0.85, 0.1), 1.5), Vector3(sx, 0.25, 2.6))
		for k in 5:
			mi(g, cyl(0.08, 0.0, 0.2, 4), gm, Vector3(0, 0.3, -0.9 + k * 0.45))
		animals.append({"n": g, "t": "croc", "ph": randf() * 6.0, "home": g.position, "z": z})

func make_demon(pos: Vector3) -> Dictionary:
	var names := ["Skeleton_Warrior", "Skeleton_Minion", "Skeleton_Rogue", "Skeleton_Mage"]
	var pth: String = "res://assets/kk/" + names[randi() % 4] + ".glb"
	if has_glb(pth):
		var ps: PackedScene = load(pth)
		var g := Node3D.new()
		g.position = pos
		add_child(g)
		var inst: Node3D = ps.instantiate()
		inst.scale = Vector3.ONE * 1.9
		inst.rotation.y = 0.0
		g.add_child(inst)
		var ov := mat(Color(0.08, 0.0, 0.14, 0.72), 0.12, false, 0.5)
		ov.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_overlay(inst, ov)
		var ap: AnimationPlayer = _find_ap(inst)
		if ap != null:
			for an in ap.get_animation_list():
				var a: Animation = ap.get_animation(an)
				a.loop_mode = Animation.LOOP_LINEAR if an in ["Idle", "Idle_Combat", "Running_A", "2H_Melee_Idle"] else Animation.LOOP_NONE
			ap.play("Idle_Combat")
		var eye := mat(Color(1.0, 0.1, 0.1), 3.0, true)
		var ol := OmniLight3D.new()
		ol.light_color = Color(0.7, 0.2, 1.0)
		ol.omni_range = 4.0
		ol.light_energy = 0.8
		ol.position = Vector3(0, 1.4, 0.3)
		g.add_child(ol)
		return {"n": g, "body": inst, "arms": [], "ap": ap, "anim": "", "hp": 30.0, "ph": randf() * 6.0, "dead": 0.0, "cd": 0.0}
	var g := Node3D.new()
	g.position = pos
	add_child(g)
	var dk := mat(Color(0.05, 0.03, 0.09, 1.0), 0.0, false, 0.5)
	var body := Node3D.new()
	g.add_child(body)
	mi(body, cap(0.4, 1.9), dk, Vector3(0, 1.1, 0), Vector3(0.25, 0, 0), Vector3(1.1, 1, 0.8))
	mi(body, sph(0.32, 8), dk, Vector3(0, 2.1, 0.25))
	var eye := mat(Color(1.0, 0.1, 0.1), 3.0, true)
	for sx in [-0.12, 0.12]:
		mi(body, sph(0.06, 6), eye, Vector3(sx, 2.15, 0.52))
	for sx in [-0.2, 0.2]:
		mi(body, cyl(0.07, 0.0, 0.5, 5), dk, Vector3(sx, 2.5, 0.2), Vector3(0.0, 0, -sx))
	var arms := []
	for s in [-1, 1]:
		var a := Node3D.new()
		a.position = Vector3(0.5 * s, 1.7, 0.1)
		body.add_child(a)
		mi(a, cap(0.09, 1.4), dk, Vector3(0, -0.6, 0.15), Vector3(0.3, 0, 0))
		mi(a, cyl(0.1, 0.0, 0.35, 5), eye, Vector3(0, -1.35, 0.35), Vector3(PI / 2 + 0.3, 0, 0))
		arms.append(a)
	var aura := mat(Color(0.25, 0.0, 0.35, 0.13), 0.0, true)
	aura.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var au := mi(g, sph(1.2, 8), aura, Vector3(0, 1.4, 0), Vector3.ZERO, Vector3(1, 1.4, 1))
	au.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return {"n": g, "body": body, "arms": arms, "hp": 30.0, "ph": randf() * 6.0, "dead": 0.0, "cd": 0.0}

func _overlay(n: Node, m: Material) -> void:
	if n is MeshInstance3D:
		n.material_overlay = m
	for c in n.get_children():
		_overlay(c, m)

func _find_ap(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_ap(c)
		if r != null:
			return r
	return null

func demon_anim(e: Dictionary, a: String) -> void:
	if e.has("ap") and e.ap != null and e.anim != a:
		e.anim = a
		e.ap.play(a, 0.15)

func build_enemies() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	for i in 9:
		var a := rng.randf() * TAU
		var d := 28.0 + rng.randf() * 55.0
		var x := hut_pos.x + cos(a) * d
		var z := hut_pos.z + sin(a) * d
		if hgt(x, z) < -0.5:
			x += 20.0
		var e := make_demon(Vector3(x, hgt(x, z), z))
		enemies.append(e)

func build_hud() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(_hud_draw)
	cl.add_child(hud)

func vp() -> Vector2:
	return get_viewport().get_visible_rect().size

func btn_layout() -> void:
	var s := vp()
	var A := Vector2(s.x - 105, s.y - 100)
	btns = {"attack": [A, 64.0]}
	var arc := [["dash", 192.0, 118.0, 38.0], ["guard", 224.0, 128.0, 36.0], ["charged", 258.0, 126.0, 40.0], ["recede", 290.0, 124.0, 30.0], ["potion", 0.0, 0.0, 0.0]]
	for a in arc:
		if a[0] == "potion":
			btns["potion"] = [Vector2(s.x * 0.5 + 215, s.y - 30), 26.0]
		else:
			var r: float = deg_to_rad(a[1])
			btns[a[0]] = [A + Vector2(cos(r), sin(r)) * a[2], a[3]]
	btns["quality"] = [Vector2(s.x - 40, 40), 20.0]

func mm_pt(wx: float, wz: float, c: Vector2, sc: float) -> Vector2:
	var dx: float = wx - P.x
	var dz: float = wz - P.z
	var ca := cos(cam_a)
	var sa := sin(cam_a)
	var right: float = dx * ca - dz * sa
	var fwd: float = -dx * sa - dz * ca
	return c + Vector2(right, -fwd) * sc

func _hud_draw() -> void:
	if StoryManager.cutscene_active:
		return
	var s := vp()
	btn_layout()
	var f := ThemeDB.fallback_font
	# joystick
	var jc: Vector2 = joy_c if joy_id != -1 else Vector2(120, s.y - 110)
	hud.draw_circle(jc, 66, Color(1, 1, 1, 0.07))
	hud.draw_arc(jc, 66, 0, TAU, 40, Color(1, 1, 1, 0.3), 2)
	hud.draw_circle(jc + joy_v * 46, 28, Color(1, 1, 1, 0.3))
	var labels := {"attack": "ATTACK", "dash": "DASH", "guard": "DEFLECT", "charged": "CHARGED", "recede": "RECEDE", "potion": "", "quality": "Q"}
	for k in btns:
		var b: Array = btns[k]
		var c := Color(0.08, 0.09, 0.12, 0.6)
		var rc := Color(0.9, 0.9, 0.95, 0.55)
		if k == "attack":
			c = Color(0.1, 0.1, 0.14, 0.7)
			rc = Color(1, 0.8, 0.5, 0.9)
		if k == "guard" and P.guard > 0.0:
			c = Color(0.3, 0.6, 0.9, 0.7)
		if k == "potion":
			continue
		hud.draw_circle(b[0], b[1], c)
		hud.draw_arc(b[0], b[1], 0, TAU, 32, rc, 2)
		var lbl: String = labels[k]
		var fs := 16 if k == "attack" else 11
		var w := f.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		hud.draw_string(f, b[0] + Vector2(-w / 2, 5), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.95))
	# attack icon: three claw strokes
	var A: Vector2 = btns["attack"][0]
	for i in 3:
		hud.draw_line(A + Vector2(-22 + i * 14, -40), A + Vector2(-6 + i * 14, -14), Color(1, 1, 1, 0.85), 3)
	# item slot diamond (potion)
	var pc: Vector2 = btns["potion"][0]
	hud.draw_colored_polygon(PackedVector2Array([pc + Vector2(0, -28), pc + Vector2(28, 0), pc + Vector2(0, 28), pc + Vector2(-28, 0)]), Color(0.1, 0.1, 0.13, 0.75))
	hud.draw_circle(pc + Vector2(0, 2), 7, Color(0.9, 0.3, 0.3))
	hud.draw_string(f, pc + Vector2(-3, 22), str(P.potion), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	# thin bars bottom centre
	var bw := 340.0
	var bx := s.x * 0.5 - bw / 2 - 20
	var by := s.y - 36.0
	var vals := [[P.hp / 100.0, Color(0.82, 0.78, 0.76), 9.0], [P.food / 100.0, Color(0.9, 0.55, 0.15), 4.0], [P.st / 100.0, Color(0.45, 0.75, 0.85), 4.0]]
	var yy := by
	for v in vals:
		hud.draw_rect(Rect2(bx, yy, bw, v[2]), Color(0, 0, 0, 0.55))
		hud.draw_rect(Rect2(bx, yy, bw * clamp(v[0], 0, 1), v[2]), v[1])
		yy += v[2] + 2
	hud.draw_string(f, Vector2(bx, by - 4), "HP  BHOOK  STAMINA", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.6))
	# minimap top-left
	var mc := Vector2(86, 86)
	var mr := 64.0
	hud.draw_circle(mc, mr, Color(0.55, 0.62, 0.45, 0.85))
	var prev := Vector2.ZERO
	var havep := false
	for zi in range(-150, 151, 6):
		var p := mm_pt(river_x(float(zi)), float(zi), mc, 0.5)
		if p.distance_to(mc) < mr - 2.0:
			if havep and prev.distance_to(p) < 20.0:
				hud.draw_line(prev, p, Color(0.35, 0.65, 0.8), 7)
			prev = p
			havep = true
		else:
			havep = false
	var hp2 := mm_pt(hut_pos.x, hut_pos.z, mc, 0.5)
	if hp2.distance_to(mc) < mr - 4.0:
		hud.draw_rect(Rect2(hp2 - Vector2(4, 4), Vector2(8, 8)), Color(1, 0.8, 0.2))
	for e in enemies:
		if e.dead == 0.0:
			var ep := mm_pt(e.n.position.x, e.n.position.z, mc, 0.5)
			if ep.distance_to(mc) < mr - 3.0:
				hud.draw_circle(ep, 3, Color(1, 0.15, 0.15))
	hud.draw_colored_polygon(PackedVector2Array([mc + Vector2(0, -8), mc + Vector2(6, 7), mc + Vector2(-6, 7)]), Color(1, 1, 1))
	hud.draw_arc(mc, mr, 0, TAU, 40, Color(0.95, 0.85, 0.5), 3)
	# quest tracker
	draw_story_hud(s, f)
	# fps + quality
	hud.draw_string(f, Vector2(s.x - 150, 76), fps_txt + " | " + ["UCHCH", "MADHYAM", "KAM"][qual], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.7, 1, 0.7))
	if msg_t > 0.0:
		var w2 := f.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		hud.draw_string(f, Vector2(s.x * 0.5 - w2 / 2, 70), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 0.85, 0.35, clamp(msg_t, 0, 1)))
	if hit_flash > 0.0:
		hud.draw_rect(Rect2(Vector2.ZERO, s), Color(0.8, 0, 0, hit_flash * 0.3))


# ---------------- STORY (chapters, pickups, boss) ----------------
func ground(x: float, z: float) -> Vector3:
	return Vector3(x, max(hgt(x, z), -1.9), z)

func focus_pt(n: String) -> Vector3:
	if n == "hero":
		return hero.position
	if n == "boss" and not boss.is_empty():
		return boss.n.position
	if lm.has(n):
		return lm[n]
	return hero.position

func glow_pillar(p: Vector3, c: Color, h := 14.0) -> void:
	var m := mat(Color(c.r, c.g, c.b, 0.25), 2.0, true)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var b := mi(self, cyl(0.6, 0.6, h, 8), m, p + Vector3(0, h / 2, 0))
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := OmniLight3D.new()
	l.light_color = c
	l.omni_range = 12.0
	l.light_energy = 1.2
	l.position = p + Vector3(0, 2.5, 0)
	add_child(l)

func setup_story() -> void:
	sun_e0 = sun.light_energy
	lm = {"ghar": hut_pos, "nadi": ground(river_x(25.0), 25.0), "bagh": ground(45.0, -40.0), "gufa": ground(-90.0, -90.0),
		"parvat": ground(95.0, -85.0), "pret": ground(85.0, 80.0), "sarovar": ground(-75.0, 60.0)}
	StoryManager.landmarks = lm
	StoryManager.focus_resolver = Callable(self, "focus_pt")
	StoryManager.chapter_started.connect(on_chapter_started)
	StoryManager.chapter_completed.connect(on_chapter_completed)
	# Trishul shrine on Parvat
	var tp: Vector3 = lm.parvat
	var gold := mat(Color(1.0, 0.8, 0.3), 1.4, false, 0.3)
	mi(self, cyl(7.0, 2.5, 3.0, 8), mat(Color(0.35, 0.3, 0.3)), tp + Vector3(0, 1.4, 0))
	mi(self, cyl(0.25, 0.25, 9.0, 6), gold, tp + Vector3(0, 7.5, 0))
	mi(self, cyl(0.28, 0.0, 2.2, 6), gold, tp + Vector3(0, 12.6, 0))
	for sx in [-1.1, 1.1]:
		mi(self, cyl(0.2, 0.0, 1.8, 6), gold, tp + Vector3(sx, 11.9, 0))
		mi(self, cyl(0.12, 0.12, 1.6, 5), gold, tp + Vector3(sx * 0.6, 10.9, 0))
	glow_pillar(tp, Color(1.0, 0.75, 0.3), 18.0)
	# Gufa (cave mouth)
	var gp: Vector3 = lm.gufa
	mi(self, cyl(9.0, 3.0, 8.0, 8), mat(Color(0.2, 0.18, 0.18)), gp + Vector3(0, 3.0, 0))
	mi(self, cyl(2.2, 2.2, 0.4, 10), mat(Color(0.0, 0.0, 0.0), 0.0, true), gp + Vector3(0, 1.8, 7.5), Vector3(PI / 2, 0, 0))
	glow_pillar(gp, Color(0.8, 0.2, 0.2), 10.0)
	# Pret Van (green lights, dead trunks)
	var pp: Vector3 = lm.pret
	for i in 14:
		var a := i * 0.9
		var q := ground(pp.x + cos(a) * (6 + i % 5 * 3.0), pp.z + sin(a) * (6 + i % 4 * 3.5))
		mi(self, cyl(0.35, 0.15, 5.0 + i % 3, 5), mat(Color(0.12, 0.1, 0.1)), q + Vector3(0, 2.5, 0))
	glow_pillar(pp, Color(0.2, 1.0, 0.4), 9.0)
	# Kamal Sarovar (pond + lotus)
	var sp: Vector3 = lm.sarovar
	var wm := mat(Color(0.2, 0.5, 0.7, 0.8), 0.3, false, 0.1)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi(self, cyl(9.0, 9.0, 0.2, 14), wm, sp + Vector3(0, 0.15, 0))
	for i in 8:
		var a2 := i * 0.78
		mi(self, sph(0.45, 6), mat(Color(1, 0.5, 0.75), 0.6), sp + Vector3(cos(a2) * 6.0, 0.5, sin(a2) * 6.0), Vector3.ZERO, Vector3(1, 0.5, 1))
	glow_pillar(sp, Color(1.0, 0.5, 0.8), 8.0)
	# Bagh (flower grove)
	var bp: Vector3 = lm.bagh
	for i in 18:
		var a3 := i * 0.7
		var q2 := ground(bp.x + cos(a3) * (3 + i % 6 * 1.8), bp.z + sin(a3) * (3 + i % 5 * 2.0))
		mi(self, sph(0.4, 6), mat(Color.from_hsv(fmod(i * 0.13, 1.0), 0.6, 1.0), 0.5), q2 + Vector3(0, 0.5, 0))
	glow_pillar(bp, Color(1.0, 0.9, 0.5), 7.0)
	StoryManager.start_game() if (not shot_mode) else _shot_story()

func _shot_story() -> void:
	var a := OS.get_cmdline_user_args()
	if "kaal" in a:
		StoryManager.chapter = 6
		spawn_boss()
		StoryManager.play_cutscene("kaalasur")
	elif "intro" in a:
		StoryManager.play_cutscene("intro")
	elif "dlg" in a:
		StoryManager.set_language("en")
		StoryManager.play_cutscene("astra")

func on_chapter_started(id: int, resumed: bool) -> void:
	story_started = true
	if id == 1 and not resumed:
		StoryManager.play_cutscene("intro")
	if id == 3:
		for i in 5:
			var a := 0.9 + i * 1.25
			var p := ground(cos(a) * 55.0 + hut_pos.x * 0.3, sin(a) * 55.0 - 20.0)
			add_pickup(p, "shard", Color(0.4, 0.8, 1.0))
	if id == 5:
		for i in 5:
			var pp: Vector3 = lm.pret
			var a4 := i * 1.3
			var v := make_demon(ground(pp.x + cos(a4) * 14.0, pp.z + sin(a4) * 14.0))
			var gm := mat(Color(0.0, 0.25, 0.08, 0.7), 0.5, false, 0.5)
			gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_overlay(v.body, gm)
			v.hp = 45.0
			v["vetal"] = true
			enemies.append(v)
	if id == 6:
		for i in 3:
			var sp: Vector3 = lm.sarovar
			var a5 := 0.5 + i * 2.1
			add_pickup(ground(sp.x + cos(a5) * 7.5, sp.z + sin(a5) * 7.5), "kamal", Color(1.0, 0.45, 0.75))
	if id == 7 and boss.is_empty():
		spawn_boss()
		StoryManager.storm = true
	if id == 8:
		StoryManager.show_end_choice()

func on_chapter_completed(id: int) -> void:
	if id == 4:
		dmg_mult = 1.4
		StoryManager.set_flag("astra")
		StoryManager.play_cutscene("astra", func(): StoryManager.start_chapter(5))
	elif id == 6:
		spawn_boss()
		StoryManager.play_cutscene("kaalasur", func(): StoryManager.start_chapter(7))
	elif id == 7:
		StoryManager.play_cutscene("vijay", func(): StoryManager.start_chapter(8))
	elif id >= 1 and id < 8:
		StoryManager.start_chapter(id + 1)

func add_pickup(p: Vector3, kind: String, c: Color) -> void:
	var n := Node3D.new()
	n.position = p + Vector3(0, 1.2, 0)
	add_child(n)
	mi(n, sph(0.45, 8), mat(c, 3.0, true), Vector3.ZERO, Vector3.ZERO, Vector3(1, 1.4, 1))
	var l := OmniLight3D.new()
	l.light_color = c
	l.omni_range = 7.0
	n.add_child(l)
	pickups.append({"n": n, "kind": kind})

func spawn_boss() -> void:
	if not boss.is_empty():
		return
	var gp: Vector3 = lm.parvat
	var e := make_demon(ground(gp.x - 22.0, gp.z + 18.0))
	e.n.scale = Vector3.ONE * 2.4
	e.hp = 320.0
	e["boss"] = true
	e["slam"] = 5.0
	boss = e
	enemies.append(e)

func on_kill(e: Dictionary) -> void:
	P.kills += 1
	if e.has("boss"):
		say("KAALASUR GIRA!")
		StoryManager.add_progress()
	elif e.has("vetal"):
		if StoryManager.chapter == 5:
			StoryManager.add_progress()
		say("Vetal dhvast!")
	else:
		if StoryManager.chapter == 2:
			StoryManager.add_progress()
		say("Rakshas dhvast! (%d)" % P.kills)

func story_tick(dt: float) -> void:
	if not story_started or StoryManager.cutscene_active:
		return
	var pp := Vector2(P.x, P.z)
	# area discovery
	for k in lm:
		var d: float = pp.distance_to(Vector2(lm[k].x, lm[k].z))
		if d < 13.0 and not StoryManager.has_flag("d_" + k):
			StoryManager.set_flag("d_" + k)
			StoryManager.play_cutscene("disc_" + k)
			if StoryManager.chapter == 1 and k in ["ghar", "nadi", "bagh", "gufa"]:
				StoryManager.add_progress()
			return
	# trishul offering
	var dp: float = pp.distance_to(Vector2(lm.parvat.x, lm.parvat.z))
	if dp < 8.0:
		if StoryManager.chapter == 4:
			StoryManager.add_progress()
		elif StoryManager.chapter == 6 and StoryManager.counter >= 3:
			StoryManager.add_progress()
	# pickups
	for pk in pickups:
		if pk.n.visible and pk.n.position.distance_to(hero.position + Vector3(0, 1.2, 0)) < 2.6:
			var ok: bool = (pk.kind == "shard" and StoryManager.chapter == 3) or (pk.kind == "kamal" and StoryManager.chapter == 6)
			if ok:
				pk.n.visible = false
				VoiceManager.sfx("pickup")
				say("Shakti shard mila!" if pk.kind == "shard" else "Pavitra Kamal mila!")
				StoryManager.add_progress()
		pk.n.rotation.y += dt * 2.0
	# keep rakshas coming in Adhyay 2
	spawn_t -= dt
	if StoryManager.chapter == 2 and spawn_t <= 0.0:
		spawn_t = 3.0
		var alive := 0
		for e in enemies:
			if e.dead == 0.0 and not e.has("boss") and not e.has("vetal"):
				alive += 1
		if alive < 3:
			var a := randf() * TAU
			var q := ground(P.x + cos(a) * 34.0, P.z + sin(a) * 34.0)
			enemies.append(make_demon(q))
	# boss slam
	if not boss.is_empty() and boss.dead == 0.0:
		boss.slam -= dt
		var bd: float = boss.n.position.distance_to(hero.position)
		if boss.slam < 1.0 and boss.slam + dt >= 1.0:
			say("SLAM AA RAHA HAI! Dash karo!")
		if boss.slam <= 0.0:
			boss.slam = 5.0
			shake = 1.0
			VoiceManager.sfx("thunder")
			if bd < 10.0 and P.roll <= 0.0:
				P.hp -= 25.0
				hit_flash = 1.0

func draw_story_hud(s: Vector2, f: Font) -> void:
	var t1: String = StoryManager.objective_text()
	var ct: String = StoryManager.chapter_title()
	hud.draw_string(f, Vector2(20, 160), ct, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.8, 0.4))
	hud.draw_string(f, Vector2(20, 176), "> " + t1, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 0.92, 0.7))
	if not boss.is_empty() and boss.dead == 0.0 and StoryManager.chapter == 7:
		var w := 420.0
		var x := s.x * 0.5 - w / 2
		hud.draw_rect(Rect2(x, 28, w, 14), Color(0, 0, 0, 0.6))
		hud.draw_rect(Rect2(x, 28, w * clamp(boss.hp / 320.0, 0.0, 1.0), 14), Color(0.8, 0.1, 0.9))
		hud.draw_string(f, Vector2(x, 22), "KAALASUR", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.8, 1))

func say(m: String) -> void:
	msg = m
	msg_t = 6.0

func over_button(p: Vector2) -> String:
	for k in btns:
		var b: Array = btns[k]
		if p.distance_to(b[0]) < b[1] + 8:
			return k
	return ""

func press(k: String) -> void:
	if StoryManager.cutscene_active:
		return
	if k == "attack":
		do_attack(false)
	elif k == "charged":
		do_attack(true)
	elif k == "dash":
		do_roll(false)
	elif k == "recede":
		do_roll(true)
	elif k == "guard":
		if P.st >= 8.0 and P.guard <= 0.0:
			P.st -= 8.0
			P.guard = 0.55
	elif k == "potion":
		if P.potion > 0 and P.hp < 100.0:
			P.potion -= 1
			P.hp = min(100.0, P.hp + 40.0)
			say("Aushadhi li: HP +40")
	elif k == "quality":
		qual = (qual + 1) % 3
		sun.shadow_enabled = qual == 0
		env.glow_enabled = qual < 2
		get_viewport().scaling_3d_scale = 1.0 if qual < 2 else 0.7
		say("Quality: " + ["UCHCH", "MADHYAM (shadow band)", "KAM (halka)"][qual])

func _input(e: InputEvent) -> void:
	if StoryManager.cutscene_active:
		return
	if (e is InputEventScreenTouch or e is InputEventScreenDrag) and StoryManager.over_ui(e.position):
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			var k := over_button(e.position)
			if k != "":
				press(k)
			elif e.position.x < vp().x * 0.45 and joy_id == -1:
				joy_id = e.index
				joy_c = e.position
			elif look_id == -1:
				look_id = e.index
		else:
			if e.index == joy_id:
				joy_id = -1
				joy_v = Vector2.ZERO
			if e.index == look_id:
				look_id = -1
	elif e is InputEventScreenDrag:
		if e.index == joy_id:
			var d: Vector2 = e.position - joy_c
			joy_v = (d / 60.0).limit_length(1.0)
		elif e.index == look_id:
			cam_a -= e.relative.x * 0.006
			cam_p = clamp(cam_p + e.relative.y * 0.004, 0.12, 1.0)
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_SPACE:
			do_attack(false)
		elif e.keycode == KEY_SHIFT:
			do_roll(false)
		elif e.keycode == KEY_E:
			press("guard")
		elif e.keycode == KEY_Q:
			do_attack(true)

func do_attack(charged: bool) -> void:
	if P.cd > 0.0 or P.atk > 0.0:
		return
	if charged:
		if P.st < 25.0:
			return
		P.st -= 25.0
		hit_flash = 0.0
	P.atk = 0.4 if not charged else 0.6
	P.cd = 0.55 if not charged else 0.9
	P.st = max(0.0, P.st - 5.0)
	var fwd := Vector3(sin(P.a), 0, cos(P.a))
	var rng := 5.0 if not charged else 7.5
	var dmg := (15.0 if not charged else 40.0) * dmg_mult
	for e in enemies:
		if e.dead > 0.0:
			continue
		var d: Vector3 = e.n.position - Vector3(P.x, e.n.position.y, P.z)
		if d.length() < rng + (2.5 if e.has("boss") else 0.0) and (charged or d.normalized().dot(fwd) > 0.2):
			e.hp -= dmg
			e.n.position += d.normalized() * (1.2 if not charged else 3.5)
			if e.hp <= 0.0:
				e.dead = 0.001
				on_kill(e)

func do_roll(back: bool) -> void:
	if P.roll > 0.0 or P.st < 20.0:
		return
	P.st -= 20.0
	P.roll = 0.35
	P.dashv = -9.0 if back else 15.0

func _process(dt: float) -> void:
	t += dt
	frames += 1
	fps_n += 1
	fps_t += dt
	if fps_t >= 0.5:
		fps_txt = "FPS %d" % round(fps_n / fps_t)
		fps_n = 0
		fps_t = 0.0
	msg_t -= dt
	hit_flash = max(0.0, hit_flash - dt * 2.0)
	P.cd = max(0.0, P.cd - dt)
	P.guard = max(0.0, P.guard - dt)
	story_tick(dt)
	# input
	var cs: bool = StoryManager.cutscene_active
	var mv := joy_v
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		mv.y = -1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		mv.y = 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		mv.x = -1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		mv.x = 1
	if shot_mode or cs:
		mv = Vector2.ZERO
	var l := mv.length()
	if P.roll > 0.0:
		P.roll -= dt
		P.x += sin(P.a) * P.dashv * dt
		P.z += cos(P.a) * P.dashv * dt
	elif l > 0.08:
		# camera relative movement
		var cf := Vector3(-sin(cam_a), 0, -cos(cam_a))
		var cr := Vector3(cos(cam_a), 0, -sin(cam_a))
		var w := cr * mv.x + cf * -mv.y
		var sp := 7.0 * (0.4 + 0.6 * l)
		P.x += w.x * sp * dt
		P.z += w.z * sp * dt
		var ta := atan2(w.x, w.z)
		P.a = lerp_angle(P.a, ta, min(1.0, dt * 12.0))
		P.speed = sp
		P.st = min(100.0, P.st + dt * 4.0)
	else:
		P.speed = 0.0
		P.st = min(100.0, P.st + dt * 14.0)
	var rr := Vector2(P.x, P.z).length()
	if rr > 140.0:
		P.x *= 140.0 / rr
		P.z *= 140.0 / rr
	P.food = max(0.0, P.food - dt * 0.25)
	if P.food <= 0.0:
		P.hp -= dt * 1.5
	P.hp = min(100.0, P.hp + dt * 0.4) if P.food > 30.0 else P.hp
	if P.hp <= 0.0:
		P.hp = 100.0
		P.food = 70.0
		P.x = 0.0
		P.z = 20.0
		say("Tum gir gaye. Naya jeevan, wahi dharti. Phir se ladho!")
	# eat by the hut: hut area refills BHOOK
	if Vector2(P.x - hut_pos.x, P.z - hut_pos.z).length() < 8.0 and P.food < 99.0:
		P.food = min(100.0, P.food + dt * 25.0)
		if msg_t < 1.0:
			say("Jhopdi mein bhojan mila: BHOOK bhar rahi hai.")
	var gy := hgt(P.x, P.z)
	var gy2: float = max(gy, -1.9)
	hero.position = Vector3(P.x, gy2, P.z)
	hero.rotation.y = P.a
	animate_hero(dt, l)
	for e in enemies:
		if not cs:
			update_demon(e, dt)
	for an in animals:
		update_animal(an, dt)
	# camera
	var cd := 5.0 if "close" in OS.get_cmdline_user_args() else 8.5
	var cp := cos(cam_p)
	var target := hero.position + Vector3(0, 2.2, 0)
	var cpos := target + Vector3(sin(cam_a) * cd * cp, sin(cam_p) * cd, cos(cam_a) * cd * cp)
	var gh := hgt(cpos.x, cpos.z) + 1.0
	if cpos.y < gh:
		cpos.y = gh
	cam.position = cam.position.lerp(cpos, min(1.0, dt * 8.0)) if frames > 2 else cpos
	cam.look_at(target, Vector3.UP)
	if cs:
		cam.position = StoryManager.cam_pos
		cam.position.y = max(cam.position.y, hgt(cam.position.x, cam.position.z) + 2.5)
		cam.look_at(StoryManager.cam_target, Vector3.UP)
	else:
		StoryManager.gameplay_cam_pos = cam.position
		StoryManager.gameplay_cam_target = target
	if shake > 0.0:
		shake = max(0.0, shake - dt * 2.0)
		cam.position += Vector3(randf() - 0.5, randf() - 0.5, 0) * shake * 0.8
	storm_f = move_toward(storm_f, 1.0 if StoryManager.storm else 0.0, dt * 0.5)
	sun.light_energy = sun_e0 * (1.0 - 0.65 * storm_f)
	env.background_energy_multiplier = 1.0 - 0.7 * storm_f
	hud.queue_redraw()
	if shot_mode and frames == (50 if ("kaal" in OS.get_cmdline_user_args() or "dlg" in OS.get_cmdline_user_args() or "intro" in OS.get_cmdline_user_args()) else 40):
		var img := get_viewport().get_texture().get_image()
		img.save_png("res://../shot.png" if false else "/tmp/shot.png")
		get_tree().quit()

func animate_hero(dt: float, l: float) -> void:
	var sw: float = sin(t * 11.0) * 0.8 * min(1.0, l * 1.5) if P.speed > 0.1 else 0.0
	hero_parts["leg1"].rotation.x = sw
	hero_parts["leg-1"].rotation.x = -sw
	hero_parts["arm-1"].rotation.x = sw * 0.7
	var ar: Node3D = hero_parts["arm1"]
	if P.atk > 0.0:
		P.atk -= dt
		var k: float = 1.0 - P.atk / 0.4
		ar.rotation.x = -1.2 - sin(k * PI) * 0.9
		hero_parts["body"].rotation.y = sin(k * PI) * -0.3
	else:
		ar.rotation.x = -0.9 + sin(t * 2.0) * 0.04 - sw * 0.2
		hero_parts["body"].rotation.y = 0.0
	hero_parts["body"].position.y = abs(sin(t * 11.0)) * 0.05 if P.speed > 0.1 else sin(t * 2.0) * 0.012
	hero_parts["tri"].rotation.x = 0.1
	for k in 6:
		var h: Node3D = hero_parts["hair" + str(k)]
		h.rotation.x = 0.15 + sin(t * 3.0 + k) * 0.06 + P.speed * 0.03
	# lightning around the trishul head
	bolt_mesh.clear_surfaces()
	var nb := 3 if qual < 2 else 1
	if int(t * 18.0) % 2 == 0 or P.atk > 0.0:
		bolt_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		for b in nb:
			var a := randf() * TAU
			var p := Vector3(cos(a) * 0.08, 1.7 + randf() * 0.3, sin(a) * 0.08)
			for i in 7:
				var q := p + Vector3((randf() - 0.5) * 0.4, 0.12 + randf() * 0.12, (randf() - 0.5) * 0.4)
				bolt_mesh.surface_add_vertex(p)
				bolt_mesh.surface_add_vertex(q)
				p = q
		bolt_mesh.surface_end()
	tri_light.light_energy = 1.2 + randf() * 1.2

func update_demon(e: Dictionary, dt: float) -> void:
	var n: Node3D = e.n
	if e.dead > 0.0:
		if e.dead < 0.01:
			demon_anim(e, "Death_A")
		e.dead += dt
		n.position.y -= dt * 0.8
		n.scale = n.scale.lerp(Vector3.ZERO, dt * 1.5)
		if e.dead > 2.0:
			n.visible = false
		return
	var d := Vector3(P.x, n.position.y, P.z) - n.position
	var dist := d.length()
	e.cd = max(0.0, e.cd - dt)
	var arms: Array = e.arms
	var chase: bool = dist < 32.0 and dist > 1.8
	if e.has("ap"):
		demon_anim(e, "Running_A" if chase else ("1H_Melee_Attack_Slice_Diagonal" if dist <= 2.4 else "Idle_Combat"))
	if chase:
		var dir := d.normalized()
		n.position += dir * 4.2 * dt
		n.rotation.y = atan2(dir.x, dir.z)
		for i in arms.size():
			arms[i].rotation.x = -0.9 + sin(t * 8.0 + i * 3.1) * 0.4
	else:
		for i in arms.size():
			arms[i].rotation.x = -0.2 + sin(t * 2.0 + e.ph) * 0.1
	if dist <= 2.2 and e.cd <= 0.0 and P.roll <= 0.0:
		e.cd = 1.1
		if P.guard > 0.0:
			e.hp -= 20.0
			n.position += d.normalized() * -3.0
			say("DEFLECT!")
		else:
			P.hp -= 9.0
			hit_flash = 1.0
	var gy: float = max(hgt(n.position.x, n.position.z), -1.9)
	n.position.y = gy + sin(t * 3.0 + e.ph) * 0.12
	if not e.has("ap"):
		e.body.position.y = abs(sin(t * 6.0 + e.ph)) * 0.08

func update_animal(a: Dictionary, dt: float) -> void:
	var n: Node3D = a.n
	if a.t == "mor":
		n.rotation.y = sin(t * 0.3 + a.ph) * 1.2
		n.position = a.home + Vector3(sin(t * 0.2 + a.ph) * 1.5, 0, cos(t * 0.17 + a.ph) * 1.5)
		n.position.y = hgt(n.position.x, n.position.z)
	else:
		var z: float = a.z + sin(t * 0.25 + a.ph) * 9.0
		n.position.z = z
		n.position.x = river_x(z) + 3.0 + sin(t * 0.4 + a.ph) * 2.0
		n.rotation.y = cos(t * 0.25 + a.ph) * 0.2 + (0.0 if cos(t * 0.25 + a.ph) > 0 else PI)
		var d := Vector2(n.position.x - P.x, n.position.z - P.z).length()
		if d < 3.0 and P.roll <= 0.0 and P.guard <= 0.0 and fmod(t, 1.2) < dt:
			P.hp -= 7.0
			hit_flash = 1.0
