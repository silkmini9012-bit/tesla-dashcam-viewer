extends Area2D
## 투사체: Area2D 충돌 판정 (플레이어/보스 공용)
var game: Node = null
var vel := Vector2.ZERO
var dmg := 10.0
var elem := -1
var pierce := false
var friendly := true
var life := 0.85
var hit_set := {}

func setup(p_game: Node, p_vel: Vector2, p_dmg: float, p_elem: int, p_pierce: bool, p_friendly: bool, color: Color) -> void:
	game = p_game
	vel = p_vel
	dmg = p_dmg
	elem = p_elem
	pierce = p_pierce
	friendly = p_friendly
	var col := CollisionShape2D.new()
	var circ := CircleShape2D.new()
	circ.radius = 12.0
	col.shape = circ
	add_child(col)
	if friendly:
		collision_layer = 8
		collision_mask = 2 | 4
	else:
		collision_layer = 16
		collision_mask = 1 | 4
	var vis := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 14:
		var a := TAU * i / 14.0
		pts.append(Vector2(cos(a) * 11, sin(a) * 6))
	vis.polygon = pts
	vis.color = color
	vis.rotation = vel.angle()
	add_child(vis)
	var core := Polygon2D.new()
	var pts2 := PackedVector2Array()
	for i in 12:
		var a := TAU * i / 12.0
		pts2.append(Vector2(cos(a) * 5, sin(a) * 3))
	core.polygon = pts2
	core.color = Color.WHITE
	core.rotation = vel.angle()
	add_child(core)
	body_entered.connect(_on_body)

func _physics_process(delta: float) -> void:
	if game != null and game.paused_game:
		return
	global_position += vel * delta
	life -= delta
	if life <= 0.0:
		queue_free()

func _on_body(body: Node2D) -> void:
	if game == null:
		return
	if friendly:
		if body.is_in_group("enemy"):
			if hit_set.has(body.get_instance_id()):
				return
			hit_set[body.get_instance_id()] = true
			game.hit_enemy(body, dmg, elem, vel.normalized())
			if not pierce:
				queue_free()
		elif body.is_in_group("wall"):
			queue_free()
	else:
		if body.is_in_group("player"):
			game.hurt_player(dmg, null)
			queue_free()
		elif body.is_in_group("wall"):
			queue_free()
