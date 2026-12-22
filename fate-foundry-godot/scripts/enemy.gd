extends CharacterBody2D
## 적/보스: CharacterBody2D 물리 이동 + 패턴별 움직임 + AnimatedSprite2D 상태
var game: Node = null
var target: Node2D = null
var kind := 0            # ENEMIES 인덱스, 보스는 100+boss_idx
var is_boss := false
var is_elite := false
var is_nemesis := false
var display_name := ""
var max_hp := 10.0
var hp := 10.0
var atk := 5.0
var base_speed := 60.0
var xp_val := 1
var fate := 0            # 운명 문양 0~7 (약점/도둑질)
var move_kind := "strafe"
var sprite: AnimatedSprite2D
var hp_bar_bg: ColorRect
var hp_bar: ColorRect
var fate_label: Label
var slow_until := 0.0
var poison_until := 0.0
var poison_dps := 0.0
var dead := false
var t := 0.0
var phase := 0.0
var touch_cd := 0.0
var patterns: Array = []
var pattern_idx := 0
var pattern_timer := 3.2
var state := "chase"     # chase / telegraph / charge / cast
var state_t := 0.0
var charge_dir := Vector2.ZERO
var enraged := false
var knock := Vector2.ZERO
var hurt_t := 0.0
var attack_anim_t := 0.0
var base_scale := 1.0
var seed_off := 0.0

func setup(p_game: Node, p_target: Node2D, p_sprite: AnimatedSprite2D) -> void:
	game = p_game
	target = p_target
	sprite = p_sprite
	add_child(sprite)
	seed_off = randf() * TAU
	# 그림자
	var sh := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(Vector2(cos(a) * 26, sin(a) * 9))
	sh.polygon = pts
	sh.color = Color(0, 0, 0, 0.35)
	sh.position = Vector2(0, 30)
	sh.z_index = -1
	add_child(sh)
	# 충돌
	var col := CollisionShape2D.new()
	var circ := CircleShape2D.new()
	circ.radius = 22.0 if not is_boss else 44.0
	col.shape = circ
	col.position = Vector2(0, 12)
	add_child(col)
	collision_layer = 2
	collision_mask = 1 | 4  # 플레이어/벽과 충돌, 적끼리는 통과(무리 뭉침 방지)
	# 체력바 (작은 단계 글자와 함께)
	hp_bar_bg = ColorRect.new()
	hp_bar_bg.color = Color(0, 0, 0, 0.55)
	hp_bar_bg.size = Vector2(52, 6)
	hp_bar_bg.position = Vector2(-26, -64)
	add_child(hp_bar_bg)
	hp_bar = ColorRect.new()
	hp_bar.color = Color(1.0, 0.28, 0.35)
	hp_bar.size = Vector2(52, 6)
	hp_bar.position = Vector2(-26, -64)
	add_child(hp_bar)
	fate_label = Label.new()
	fate_label.add_theme_font_size_override("font_size", 14)
	fate_label.add_theme_color_override("font_color", FateData.ELEMS[fate].color)
	fate_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	fate_label.add_theme_constant_override("shadow_offset_x", 1)
	fate_label.add_theme_constant_override("shadow_offset_y", 1)
	fate_label.text = FateData.ELEMS[fate].name
	fate_label.position = Vector2(-18, -86)
	fate_label.size = Vector2(36, 18)
	fate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(fate_label)
	if is_boss:
		hp_bar_bg.size = Vector2(110, 9); hp_bar_bg.position = Vector2(-55, -118)
		hp_bar.size = Vector2(110, 9); hp_bar.position = Vector2(-55, -118)
		fate_label.position = Vector2(-30, -146); fate_label.size = Vector2(60, 20)
	sprite.play("idle")

func _physics_process(delta: float) -> void:
	if dead or target == null or game == null:
		return
	if game.paused_game:
		return
	t += delta
	touch_cd = maxf(0.0, touch_cd - delta)
	hurt_t = maxf(0.0, hurt_t - delta)
	attack_anim_t = maxf(0.0, attack_anim_t - delta)
	# 중독
	if t < poison_until:
		hp -= poison_dps * delta
		if hp <= 0.0:
			game.kill_enemy(self)
			return
	_update_hp_bar()
	var to_target := target.global_position - global_position
	var dist := to_target.length()
	var dir := to_target.normalized() if dist > 1.0 else Vector2.ZERO
	var slow := 0.45 if t < slow_until else 1.0
	if is_boss and t < slow_until:
		slow = 0.5
	if game.has_relic(6) and dist < 170.0:
		slow = minf(slow, 0.6)
	var spd := base_speed * slow
	if enraged:
		spd *= 1.5
	var vel := Vector2.ZERO
	match state:
		"telegraph":
			state_t -= delta
			vel = Vector2.ZERO
			sprite.modulate = Color(1.6, 0.7, 0.7)
			if state_t <= 0.0:
				sprite.modulate = Color.WHITE
				_begin_pattern()
		"charge":
			state_t -= delta
			vel = charge_dir * 520.0
			if state_t <= 0.0:
				state = "chase"
		"cast":
			state_t -= delta
			vel = Vector2.ZERO
			if state_t <= 0.0:
				state = "chase"
		_:
			vel = _move_velocity(dir, dist, spd, delta)
	velocity = vel + knock
	knock = knock.move_toward(Vector2.ZERO, 900.0 * delta)
	move_and_slide()
	# 접촉 공격
	if dist < (58.0 if is_boss else 40.0) and touch_cd <= 0.0:
		touch_cd = 0.9
		attack_anim_t = 0.35
		game.hurt_player(atk, self)
	# 보스 패턴 타이머
	if is_boss and state == "chase":
		if not enraged and hp <= max_hp * 0.3:
			enraged = true
			game.on_boss_enrage(self)
		pattern_timer -= delta
		if pattern_timer <= 0.0:
			pattern_timer = 2.2 if enraged else 3.2
			state = "telegraph"
			state_t = 0.45
			game.on_boss_telegraph(self, patterns[pattern_idx % patterns.size()])
	_update_anim(dir, vel)

func _move_velocity(dir: Vector2, dist: float, spd: float, delta: float) -> Vector2:
	phase += delta
	match move_kind:
		"hop":  # 슬라임: 통통 튀며 접근 (스쿼시는 시트 걷기 프레임 + 스케일)
			var hop := 0.35 + 0.95 * absf(sin(phase * 5.0 + seed_off))
			sprite.scale = Vector2.ONE * base_scale * Vector2(1.0 + 0.12 * sin(phase * 10.0), 1.0 - 0.12 * sin(phase * 10.0))
			return dir * spd * hop
		"dash":  # 임프/기사: 파고들다 멈칫
			var cyc := fmod(phase + seed_off, 1.4)
			return dir * spd * (1.7 if cyc < 0.55 else 0.25)
		"stomp":  # 브루트/골렘: 무겁게 눌리며 전진
			sprite.scale = Vector2.ONE * base_scale * Vector2(1.0, 1.0 + 0.05 * sin(phase * 4.0))
			return dir * spd * (0.8 + 0.35 * sin(phase * 4.0 + seed_off))
		"zigzag":
			var perp := Vector2(-dir.y, dir.x)
			return (dir + perp * sin(phase * 6.0 + seed_off) * 0.8).normalized() * spd
		_:  # strafe: 살짝 비껴 접근
			var perp2 := Vector2(-dir.y, dir.x)
			return (dir + perp2 * sin(phase * 2.2 + seed_off) * 0.35).normalized() * spd

func _begin_pattern() -> void:
	var pat: String = patterns[pattern_idx % patterns.size()]
	pattern_idx += 1
	attack_anim_t = 0.5
	match pat:
		"charge":
			state = "charge"
			state_t = 0.55
			charge_dir = (target.global_position - global_position).normalized()
			game.play_sfx("boss")
		"radial":
			state = "cast"; state_t = 0.4
			game.boss_radial(self)
		"summon":
			state = "cast"; state_t = 0.4
			game.boss_summon(self)
		"wave":
			state = "cast"; state_t = 0.4
			game.boss_wave(self)

func _update_anim(dir: Vector2, vel: Vector2) -> void:
	if hurt_t > 0.0:
		if sprite.animation != "hurt":
			sprite.play("hurt")
	elif attack_anim_t > 0.0:
		if sprite.animation != "attack":
			sprite.play("attack")
	elif vel.length() > 8.0:
		if sprite.animation != "walk":
			sprite.play("walk")
	else:
		if sprite.animation != "idle":
			sprite.play("idle")
	if absf(dir.x) > 0.1:
		sprite.flip_h = dir.x > 0.0  # 몬스터 시트는 좌향 기준

func take_hit(dmg: float, from_dir: Vector2) -> void:
	if dead:
		return
	hp -= dmg
	hurt_t = 0.18
	knock += from_dir * (60.0 if is_boss else 190.0)
	sprite.modulate = Color(2.2, 2.2, 2.2)
	var tw := create_tween()
	tw.tween_property(sprite, "modulate", Color.WHITE, 0.12)
	_update_hp_bar()
	if hp <= 0.0:
		game.kill_enemy(self)

func die_visual() -> void:
	dead = true
	collision_layer = 0
	collision_mask = 0
	hp_bar.visible = false
	hp_bar_bg.visible = false
	fate_label.visible = false
	sprite.play("death")
	var tw := create_tween()
	tw.tween_property(sprite, "modulate:a", 0.0, 0.45)
	tw.tween_callback(queue_free)

func _update_hp_bar() -> void:
	var ratio := clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	var w := 110.0 if is_boss else 52.0
	hp_bar.size.x = w * ratio
	hp_bar.visible = ratio < 1.0 or is_boss
	hp_bar_bg.visible = hp_bar.visible
