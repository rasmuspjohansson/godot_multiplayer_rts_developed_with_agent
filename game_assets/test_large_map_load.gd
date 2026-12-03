extends SceneTree
## Headless: a dedicated server skips terrain meshes, and a streaming client
## finishes the near chunks inside the 15s match-start barrier.
## Run with --map=New2 or --map=Wide (4x the Valleys area).

const READY_LIMIT_MS := 12000.0

func _init() -> void:
	call_deferred("_begin")

func _begin() -> void:
	var map_name := str(root.get_node("MapConfig").map_size)
	if map_name != "New2" and map_name != "Wide":
		print("TEST_LARGE_MAP_LOAD_SKIP: map=%s" % map_name)
		quit(0)
		return

	var server_ms := _load_world(true)
	var server: Node = root.get_node("ServerWorld")
	if server._terrain_heights.is_empty() or server._walkability == null:
		print("TEST_LARGE_MAP_LOAD_FAIL: server missing sim grid")
		quit(1)
		return
	if server.ground_chunk_meshes().size() != 0:
		print("TEST_LARGE_MAP_LOAD_FAIL: server built %d terrain chunks" % server.ground_chunk_meshes().size())
		quit(1)
		return
	if server_ms > READY_LIMIT_MS:
		print("TEST_LARGE_MAP_LOAD_FAIL: server load %.0f ms" % server_ms)
		quit(1)
		return
	server.queue_free()

	var client_ms := _load_world(false)
	var client: Node = root.get_node("ClientWorld")
	var built: int = client._chunks.built_count() if client._chunks != null else 0
	var total: int = client._chunks.total_count() if client._chunks != null else 0
	if built < 1 or built >= total:
		print("TEST_LARGE_MAP_LOAD_FAIL: client chunks built=%d total=%d" % [built, total])
		quit(1)
		return
	if client.ground_chunk_meshes().is_empty():
		print("TEST_LARGE_MAP_LOAD_FAIL: client chunks have no mesh")
		quit(1)
		return
	if not client.water_from_cache:
		print("TEST_LARGE_MAP_LOAD_FAIL: client did not reuse the lake file")
		quit(1)
		return
	if client_ms > READY_LIMIT_MS:
		print("TEST_LARGE_MAP_LOAD_FAIL: client load %.0f ms" % client_ms)
		quit(1)
		return
	print(
		"TEST_LARGE_MAP_LOAD_OK: map=%s server_ms=%.0f client_ms=%.0f chunks=%d/%d"
		% [map_name, server_ms, client_ms, built, total]
	)
	quit(0)

func _load_world(dedicated: bool) -> float:
	var started := Time.get_ticks_usec()
	var world = load("res://World.tscn").instantiate()
	world.name = "ServerWorld" if dedicated else "ClientWorld"
	world.force_dedicated_visuals = dedicated
	world.force_stream_terrain = not dedicated
	root.add_child(world)
	return float(Time.get_ticks_usec() - started) / 1000.0
