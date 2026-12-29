extends SceneTree
## Every drill target must be visible from the firing bay. Run: Godot --headless --path game -s tests/sightlines.gd

func _initialize() -> void: _go.call_deferred()

func _go() -> void:
	var r := FiringRange.new(); root.add_child(r)
	await physics_frame; await physics_frame
	var space := r.get_world_3d().direct_space_state
	var bad := 0
	for s: Vector3 in FiringRange.SPOTS:
		var hidden := []
		for z in [2.2, 0.8, -0.6]:
			for x in [-2.0, -1.3, -0.6, 0.0, 0.6]:
				var eye := Vector3(x, 1.66, z)
				var seen := 0
				for p in [Vector3(0, 1.2, 0), Vector3(-0.18, 1.2, 0), Vector3(0.18, 1.2, 0), Vector3(0, 1.62, 0)]:
					if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, s + p, 1 | 4)).is_empty(): seen += 1
				if seen < 4: hidden.append("(%.1f, %.1f) sees %d/4" % [x, z, seen])
		if hidden: bad += 1
		print(("ok    " if hidden.is_empty() else "FAIL  ") + str(s) + ("" if hidden.is_empty() else "  from %d of 15 places: %s" % [hidden.size(), ", ".join(hidden.slice(0, 5))]))
	print("FAILED %d" % bad if bad else "ALL PASSED"); quit(1 if bad else 0)
