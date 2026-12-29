extends SceneTree
## Bullets must stop where things are drawn, and nowhere else. Fires grids of rays at the drawn models and at what can be hit.
## Run: Godot --headless --fixed-fps 60 --path game -s tests/hits.gd

const DRAWN := 1 << 10
var fails := 0
var space: PhysicsDirectSpaceState3D

func _initialize() -> void: _go.call_deferred()

func check(what: String, ok: bool, got = "") -> void:
	if not ok: fails += 1
	print(("ok    " if ok else "FAIL  ") + what + "   " + str(got))

func drawn(faces: PackedVector3Array, at := Transform3D()) -> StaticBody3D:
	var b := StaticBody3D.new(); var c := CollisionShape3D.new(); var s := ConcavePolygonShape3D.new()
	s.backface_collision = true; s.set_faces(faces); c.shape = s; b.add_child(c); b.transform = at; b.collision_layer = DRAWN; root.add_child(b)
	return b

func ray(a: Vector3, b: Vector3, mask: int) -> Dictionary: return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, mask))

## Rays from the front and the side. Returns percentages of all that met anything: stopped by air, went through, and stopped more than 6 cm off.
func grid(mid: Vector3, r: Vector3, mask: int) -> Array:
	var air := 0; var through := 0; var off := 0; var all := 0
	for ax in 2:
		for i in 60: for j in 60:
			var u := -1.0 + (i + 0.5) / 30.0; var v := -1.0 + (j + 0.5) / 30.0
			var o := mid + (Vector3(u * r.x, v * r.y, r.z + 1.0) if ax == 0 else Vector3(r.x + 1.0, v * r.y, u * r.z))
			var to := o - (Vector3(0, 0, r.z * 2 + 2.0) if ax == 0 else Vector3(r.x * 2 + 2.0, 0, 0))
			var d := ray(o, to, DRAWN); var h := ray(o, to, mask)
			if d or h: all += 1
			if h and not d: air += 1
			elif d and not h: through += 1
			elif d and d.position.distance_to(h.position) > 0.06: off += 1
	return [air, through, off].map(func(n): return snappedf(100.0 * n / maxi(all, 1), 0.1))

func skin(view: FoeView) -> PackedVector3Array:
	var out := PackedVector3Array()
	for mi: MeshInstance3D in view.find_children("soldier", "MeshInstance3D", true, false):
		var sk: Skeleton3D = mi.get_node(mi.skeleton); var mats := []; var names := []
		for b in mi.skin.get_bind_count():
			var bone := mi.skin.get_bind_bone(b)
			if bone < 0: bone = sk.find_bone(mi.skin.get_bind_name(b))
			mats.append(sk.global_transform * sk.get_bone_global_pose(bone) * mi.skin.get_bind_pose(b)); names.append(sk.get_bone_name(bone))
		var a := mi.mesh.surface_get_arrays(0); var v: PackedVector3Array = a[0]; var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]; var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]; var per := bo.size() / v.size()
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for t in ix.size() / 3:
			var i := ix[t * 3]
			if names[bo[i * per]] == "gun" or names[bo[i * per]] == "chest" and v[i].y > 1.6: continue  # rifle and aerial
			for q in 3:
				i = ix[t * 3 + q]; var p := Vector3.ZERO
				for k in per: p += (mats[bo[i * per + k]] * v[i]) * w[i * per + k]
				out.append(p)
	return out

func _go() -> void:
	root.add_child(Camera3D.new())
	space = root.get_world_3d().direct_space_state
	var d := District.new(); root.add_child(d); d.build(4); Fitted.fit(d)
	await physics_frame; await physics_frame
	# --- The town: each piece against its own drawn model, where nothing else is in the way
	var worst := {}
	for p in d.pieces:
		if p.kind in ["none", "tree"]: continue
		var m := Fitted.pose(p, Fitted._faces); var mesh: Mesh = Fitted._faces[m[0]]
		var own := drawn(mesh.get_faces(), Transform3D(m[1], p.at))
		var twin := StaticBody3D.new(); var c := CollisionShape3D.new(); c.shape = Fitted.shape(m[0]); twin.add_child(c); twin.collision_layer = 1 << 11; twin.transform = own.transform; root.add_child(twin)
		await physics_frame
		var box: AABB = own.transform * mesh.get_aabb(); var g := grid(box.get_center(), box.size / 2 + Vector3.ONE * 0.05, 1 << 11)
		if not worst.has(p.kind) or g.max() > worst[p.kind].max(): worst[p.kind] = g
		# The fitted shape really stands there
		var top := ray(box.get_center() + Vector3.UP * 3.0, box.get_center() + Vector3.DOWN * 3.0, DRAWN)
		if top and box.end.y < 2.6 and not d.houses.any(func(h): return absf(h.at.x - p.at.x) < 5.6 and absf(h.at.z - p.at.z) < 5.8):
			var got := ray(top.position + Vector3.UP * 0.5, top.position + Vector3.DOWN * 0.1, Yard.SHOTS)
			if not got or absf(got.position.y - top.position.y) > 0.08: check("%s at %s can be hit where it stands" % [p.kind, p.at], false, got)
		own.free(); twin.free()
	for k in worst: check("%s: %% stopped by air, let through, over 6 cm off" % k, worst[k].max() <= 6.0, worst[k])
	# --- Soldiers, in every pose
	var sq := Squad.new(d); root.add_child(sq)
	var sounds := Sfx.new(); root.add_child(sounds)
	var view := FoeView.new(sounds); root.add_child(view)
	for pose in [["standing", 0, 0.0, 0.0], ["aiming", 1, 0.0, 0.0], ["walking", 0, 1.5, 0.0], ["running", 0, 4.2, 0.0], ["hiding", 0, 0.0, 1.0]]:
		var f := Foe.new(sq, 0, Vector3(300, 0, 0)); f.yaw = 0.0
		view.wear(f); f.aiming = pose[1] == 1; f.speed = pose[2]; f.low = pose[3]
		if f.low: f.mode = Foe.COVER
		view._stride = -99.0
		for i in 50: view.update(DT)
		f.body.position = f.pos
		var own := drawn(skin(view))
		await physics_frame; await physics_frame
		var g := grid(f.pos + Vector3(0, 0.98, 0), Vector3(0.8, 1.0, 0.8), 4)
		check("%s soldier: %% stopped by air, let through" % pose[0], g[0] <= 22.0 and g[1] <= 9.0, g.slice(0, 2))
		var head: Vector3 = view.global_transform * view._sk.get_bone_global_pose(view._b.head[0]) * (view._b.head[1].inverse() * Vector3(0, 0.16, 0))
		var h := ray(head + Vector3(0, 0, -2), head, 4)
		check("%s soldier: a shot at the head counts as one" % pose[0], h and f._zones[h.shape] == 0, h.get("shape"))
		own.free(); f.body.free()
	# --- Drone and sentry
	var s := Scout.new(sq, Vector3(320, 4, 0)); s.body.position = s.pos
	var n: Node3D = load("res://content/drone/drone.glb").instantiate()
	var o1 := drawn(n.find_child("body").mesh.get_faces(), Transform3D(Basis(), s.pos)); var blades := []
	n.free()
	var disc := CylinderMesh.new(); disc.top_radius = 0.14; disc.bottom_radius = 0.14; disc.height = 0.02  # what turning blades look like
	for r in Scout.ROTORS: blades.append(drawn(disc.get_faces(), Transform3D(Basis(), s.pos + r + Vector3(0, 0.02, 0))))
	await physics_frame; await physics_frame
	var g := grid(s.pos, Vector3(0.5, 0.25, 0.5), 4); check("drone: % stopped by air, let through", g[0] <= 45.0 and g[1] <= 12.0, g.slice(0, 2))
	var gun := Sentry.new(sq, Vector3(340, 0, 0), 0.7, 0); var gv := SentryView.new(sounds); root.add_child(gv); gv.wear(gun); gv.update(DT)
	var o2 := drawn(gv.find_child("base", true, false).mesh.get_faces(), Transform3D(Basis(), gun.pos)); var o3 := drawn(gv._head.find_child("head", true, false).mesh.get_faces(), gv._head.global_transform)
	await physics_frame; await physics_frame
	g = grid(gun.pos + Vector3(0, 0.75, 0), Vector3(0.9, 0.8, 0.9), 4); check("sentry: % stopped by air, let through, off", g.max() <= 3.0, g)
	var lens: Vector3 = gv._head.global_transform * Vector3(0, 0.085, -0.3); var from: Vector3 = gv._head.global_transform * Vector3(0, 0.085, -3)
	var e := ray(from, lens, 4); check("sentry: its eye is the weak spot", e and e.shape == 1 and e.collider.has_meta("sentry"), e.get("shape"))
	check("a sentry can see past its own gun", ray(gun.eye(), gun.eye() + (gun.eye() - gun.pos - Vector3.UP * 1.13) * 20.0, Yard.SHOTS).is_empty())
	print("FAILED %d" % fails if fails else "ALL PASSED"); quit(1 if fails else 0)

const DT := 1.0 / 60.0
