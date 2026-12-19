extends Node
## Prueba de las micro-IAs (--vida): peatones, identidades, identificación y armas.


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func run(main: Node, dir: String) -> void:
	var player: PlayerOfficer = main.player
	var peds := get_tree().get_first_node_in_group("npc_manager") as NPCManager
	var social := get_tree().get_first_node_in_group("social") as SocialDirectorAI
	player.global_position = Vector3(-99.5, 0.3, 30.0)
	await _wait(12.0)
	var names := {}
	for n in peds.pool:
		names[n.get_meta("person").name] = true
	print("WORLD vida peatones=%d visibles=%d nombres_unicos=%d" % [peds.pool.size(), peds.pool.filter(func(n): return n.visible).size(), names.size()])
	var t0 := Time.get_ticks_usec()
	for i in 100:
		peds._move(0.016)
	print("WORLD vida coste_movimiento_ms=%.3f" % ((Time.get_ticks_usec() - t0) / 100000.0))
	var target: CharacterModel = null
	var bd := 1e9
	for n: CharacterModel in peds.pool:
		var d := n.global_position.distance_to(player.global_position)
		if n.visible and d < bd:
			bd = d
			target = n
	if target == null:
		print("WORLD vida ERROR sin peatones")
		get_tree().quit()
		return
	target.set_meta("state", "idle")
	var person: Dictionary = target.get_meta("person")
	player.global_position = target.global_position + Vector3(0, 0.05, 1.8)
	player.yaw = 0.0
	player.pitch = -0.1
	await _wait(0.6)
	main._shot(dir + "/v1_peaton.png")
	await _wait(0.3)
	social.greet(person)
	main.stops.open_ped_menu(person, target, {"ped": true})
	await _wait(1.0)
	await main._shot(dir + "/v2_identificar.png")
	main.stops._release()
	await _wait(0.5)
	print("WORLD vida tras_soltar sigue_en_reserva=%s" % (is_instance_valid(target) and peds.pool.has(target)))
	# armas
	player.global_position = target.global_position + Vector3(0, 0.05, 4.0)
	player.weapons.draw(0)
	player.weapons.aiming = true
	await _wait(1.0)
	await main._shot(dir + "/v3_apuntando.png")
	print("WORLD vida encañonado estado=%s" % target.get_meta("state"))
	var ok := player.weapons.fire(target.global_position + Vector3(0, 1.1, 0))
	await _wait(0.4)
	print("WORLD vida disparo=%s municion=%s estado=%s" % [ok, player.weapons.ammo["pistol"], target.get_meta("state")])
	player.weapons.reload()
	await _wait(2.2)
	print("WORLD vida recarga municion=%s" % [player.weapons.ammo["pistol"]])
	var states := {}
	for n in peds.pool:
		states[n.get_meta("state")] = int(states.get(n.get_meta("state"), 0)) + 1
	print("WORLD vida estados_tras_disparo=%s" % states)
	await main._shot(dir + "/v4_panico.png")
	print("WORLD vida FPS=%d" % Engine.get_frames_per_second())
	get_tree().quit()
