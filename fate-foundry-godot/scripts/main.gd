extends Node2D
## 운명의 주조장 — Godot 4.8 메인
## 엔진 물리(CharacterBody2D/StaticBody2D/Area2D), TileMapLayer 맵, Camera2D 추적,
## AnimatedSprite2D 애니메이션, GPUParticles2D, PointLight2D+CanvasModulate 빛/그림자.
const EnemyScript := preload("res://scripts/enemy.gd")
const ProjectileScript := preload("res://scripts/projectile.gd")
const BG := Color(0.043, 0.039, 0.07)
const ACCENT := Color(1.0, 0.82, 0.40)
const WARN := Color(1.0, 0.28, 0.35)
const TEXT := Color(0.96, 0.95, 0.92)
const MUTED := Color(0.72, 0.72, 0.78)
const PANEL := Color(0.09, 0.085, 0.14, 0.94)
const FONT_L := 34
const FONT_M := 20
const FONT_S := 14
const ARENA := Rect2(-600, -800, 1200, 1600)
const SAVE_PATH := "user://fate_foundry_godot.json"

var save: Dictionary = {}
var rng := RandomNumberGenerator.new()
var state := "title"  # title hub battle result
var paused_game := false
var overlay_open := false
# 월드 노드
var world: Node2D
var tile_layer: TileMapLayer
var obstacle_root: Node2D
var enemy_root: Node2D
var proj_root: Node2D
var fx_root: Node2D
var player: CharacterBody2D
var player_sprite: AnimatedSprite2D
var camera: Camera2D
var canvas_mod: CanvasModulate
var player_light: PointLight2D
var bg_sprite: Sprite2D
var summons: Array = []
var orbs: Array = []
# UI
var ui: CanvasLayer
var screen_root: Control
var hud: Control
var hud_hp: ColorRect
var hud_hp_text: Label
var hud_top: Label
var hud_gauge: ColorRect
var hud_gauge_text: Label
var hud_weapon: Label
var forge_btn: Button
var dash_btn: Button
var joy_base: Control
var joy_vec := Vector2.ZERO
var joy_touch_id := -1
var notify_panel: PanelContainer
var notify_label: Label
var notify_queue: Array = []
var notify_t := 0.0
var overlay: Control
# 오디오
var bgm_player: AudioStreamPlayer
var sfx_players: Array = []
var sfx_streams := {}
# 런 상태
var run := {}
var enemies: Array = []
var spawn_queue: Array = []
var spawn_t := 0.0
var attack_t := 0.0
var dash_cd := 0.0
var dash_t := 0.0
var invuln_t := 0.0
var combo_t := 0.0
var shake := 0.0
var hitstop_t := 0.0
var meteor_t := 6.0
var dragon_t := 7.0
var summon_t := 0.9
var poison_t := 0.0
var stand_t := 0.0
var drum_buff_t := 0.0
var wave_clearing := false
var bonus_wave := false
var pending_levelups := 0
var shot_mode := ""
var shot_path := ""
var time_alive := 0.0
var ui_font: Font = preload("res://assets/fonts/NotoSansKR-Regular.ttf")

func _ready() -> void:
	ThemeDB.fallback_font = ui_font
	DisplayServer.screen_set_orientation(DisplayServer.SCREEN_PORTRAIT)
	print("UI_FONT ", ui_font, " has 운=", ui_font.has_char(0xC6B4) if ui_font else false)
	rng.randomize()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot_mode = a.trim_prefix("--shot=")
		if a.begins_with("--shotpath="):
			shot_path = a.trim_prefix("--shotpath=")
	_load_save()
	_build_audio()
	_build_world()
	_build_ui()
	_check_daily_missions()
	_show_title()
	if shot_mode != "":
		_setup_shot()

# ---------------------------------------------------------------- 저장
func _default_save() -> Dictionary:
	return {"version":1,"souls":0,"ore":0,"gems":0,"cls":0,"depth":1,"max_depth":1,
		"meta":{},"codex_w":{},"codex_e":{},"codex_r":{},"lore":[],"ach":{},
		"runs":0,"wins":0,"kills":0,"boss_kills":0,"best_wave":0,"best_combo":0,"best_grade":0,
		"ore_total":0,"soul_total":0,"revives":0,"stolen":0,"jackpots":0,"forges":0,"events":0,
		"daily_date":"","daily_streak":0,"nemesis":{},"snd":1,"bgm":1,"vib":1,
		"gear":{},"skills":{},"chest_pity":0,"reel_eng":[0,0,0],"last_seen":0,
		"mission_date":"","mission_prog":{},"mission_claimed":{},"seen_tut":0}

func _load_save() -> void:
	save = _default_save()
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				for k in parsed:
					save[k] = parsed[k]

func persist() -> void:
	save["last_seen"] = int(Time.get_unix_time_from_system())
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(save))

func today_str() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [d.year, d.month, d.day]

func _check_daily_missions() -> void:
	if save["mission_date"] != today_str():
		save["mission_date"] = today_str()
		save["mission_prog"] = {}
		save["mission_claimed"] = {}
		persist()

func mission_indices() -> Array:
	var d := Time.get_date_dict_from_system()
	var out := []
	for i in 3:
		out.append((d.day + i * 2) % 6)
	return out

func mission_add(key: String, amount: int, is_max := false) -> void:
	_check_daily_missions()
	var prog: Dictionary = save["mission_prog"]
	if is_max:
		prog[key] = maxi(int(prog.get(key, 0)), amount)
	else:
		prog[key] = int(prog.get(key, 0)) + amount
	save["mission_prog"] = prog

# ---------------------------------------------------------------- 오디오
func _build_audio() -> void:
	for n in ["hit","pickup","jackpot","boss","victory","dash","hurt","forge","stop","shoot"]:
		var p := "res://assets/audio/sfx_%s.wav" % n
		if ResourceLoader.exists(p):
			sfx_streams[n] = load(p)
	for i in 10:
		var pl := AudioStreamPlayer.new()
		pl.bus = "Master"
		add_child(pl)
		sfx_players.append(pl)
	bgm_player = AudioStreamPlayer.new()
	var bgm: AudioStreamWAV = load("res://assets/audio/bgm_forge.wav")
	if bgm:
		bgm.loop_mode = AudioStreamWAV.LOOP_FORWARD
		bgm.loop_begin = 0
		bgm.loop_end = int(bgm.get_length() * bgm.mix_rate)
		bgm_player.stream = bgm
		bgm_player.volume_db = -14.0
	add_child(bgm_player)
	if int(save["bgm"]) == 1:
		bgm_player.play()

func play_sfx(n: String, vol := 0.0) -> void:
	if int(save["snd"]) != 1 or not sfx_streams.has(n):
		return
	for pl in sfx_players:
		if not pl.playing:
			pl.stream = sfx_streams[n]
			pl.volume_db = vol
			pl.pitch_scale = rng.randf_range(0.94, 1.06)
			pl.play()
			return

func vibrate(ms: int) -> void:
	if int(save["vib"]) == 1:
		Input.vibrate_handheld(ms)

# ---------------------------------------------------------------- 월드
func _sheet_frames(path: String) -> SpriteFrames:
	var tex: Texture2D = load(path)
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	var names := ["idle","walk","attack","hurt","death"]
	var speeds := [4.0, 8.0, 10.0, 10.0, 6.0]
	for i in 5:
		frames.add_animation(names[i])
		frames.set_animation_speed(names[i], speeds[i])
		frames.set_animation_loop(names[i], i < 2)
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(i * 256, 0, 256, 256)
		frames.add_frame(names[i], at)
		# 걷기/대기는 2프레임 왕복으로 움직임 부여
		if i < 2:
			var at2 := AtlasTexture.new()
			at2.atlas = tex
			at2.region = Rect2(0, 0, 256, 256)
			frames.add_frame(names[i], at2)
	return frames

func _build_world() -> void:
	world = Node2D.new()
	add_child(world)
	canvas_mod = CanvasModulate.new()
	canvas_mod.color = Color(0.82, 0.82, 0.9)
	world.add_child(canvas_mod)
	# 배경 그림 (어둡게, 아레나 밖 분위기)
	bg_sprite = Sprite2D.new()
	bg_sprite.texture = load("res://assets/backgrounds/forge_bg_tile.png")
	bg_sprite.modulate = Color(0.30, 0.30, 0.36)
	bg_sprite.scale = Vector2(2.4, 2.8)
	bg_sprite.z_index = -10
	world.add_child(bg_sprite)
	tile_layer = TileMapLayer.new()
	tile_layer.z_index = -5
	tile_layer.modulate = Color(0.42, 0.42, 0.48)
	world.add_child(tile_layer)
	obstacle_root = Node2D.new()
	world.add_child(obstacle_root)
	enemy_root = Node2D.new()
	world.add_child(enemy_root)
	proj_root = Node2D.new()
	world.add_child(proj_root)
	fx_root = Node2D.new()
	fx_root.z_index = 50
	world.add_child(fx_root)
	# 플레이어
	player = CharacterBody2D.new()
	player.add_to_group("player")
	player.collision_layer = 1
	player.collision_mask = 4
	var pcol := CollisionShape2D.new()
	var pc := CircleShape2D.new()
	pc.radius = 20.0
	pcol.shape = pc
	pcol.position = Vector2(0, 14)
	player.add_child(pcol)
	var shadow := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(Vector2(cos(a) * 26, sin(a) * 9))
	shadow.polygon = pts
	shadow.color = Color(0, 0, 0, 0.4)
	shadow.position = Vector2(0, 34)
	shadow.z_index = -1
	player.add_child(shadow)
	player_sprite = AnimatedSprite2D.new()
	player_sprite.sprite_frames = _sheet_frames("res://assets/sprites/hero_sheet.png")
	player_sprite.scale = Vector2.ONE * 0.58
	player_sprite.position = Vector2(0, -18)
	player.add_child(player_sprite)
	player_sprite.play("idle")
	player_light = PointLight2D.new()
	player_light.texture = load("res://assets/tiles/light.png")
	player_light.color = Color(1.0, 0.75, 0.45)
	player_light.energy = 0.85
	player_light.texture_scale = 2.6
	player.add_child(player_light)
	camera = Camera2D.new()
	camera.zoom = Vector2(1.35, 1.35)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 6.0
	camera.limit_left = int(ARENA.position.x)
	camera.limit_right = int(ARENA.position.x + ARENA.size.x)
	camera.limit_top = int(ARENA.position.y)
	camera.limit_bottom = int(ARENA.position.y + ARENA.size.y)
	player.add_child(camera)
	world.add_child(player)
	camera.make_current()
	player.visible = false
	_build_arena(0)

func _build_arena(theme_idx: int) -> void:
	var theme: Dictionary = FateData.THEMES[theme_idx]
	canvas_mod.color = theme["modulate"] * Color(0.85, 0.85, 0.92)
	# TileMapLayer 타일 조립
	var ts := TileSet.new()
	ts.tile_size = Vector2i(128, 128)
	var src := TileSetAtlasSource.new()
	src.texture = load("res://assets/tiles/tile_%s.png" % theme["id"])
	src.texture_region_size = Vector2i(128, 128)
	for i in 4:
		src.create_tile(Vector2i(i, 0))
	ts.add_source(src, 0)
	tile_layer.tile_set = ts
	tile_layer.clear()
	tile_layer.scale = Vector2.ONE * 0.75
	var trng := RandomNumberGenerator.new()
	trng.seed = 1234 + theme_idx * 77 + int(save["depth"]) * 13
	for x in range(-10, 10):
		for y in range(-13, 13):
			tile_layer.set_cell(Vector2i(x, y), 0, Vector2i(trng.randi_range(0, 3), 0))
	# 장애물 + 외벽 (StaticBody2D 충돌)
	for c in obstacle_root.get_children():
		c.queue_free()
	var wall_mat := func(pos: Vector2, size: Vector2) -> void:
		var body := StaticBody2D.new()
		body.add_to_group("wall")
		body.collision_layer = 4
		body.collision_mask = 0
		body.position = pos
		var col := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = size
		col.shape = rect
		body.add_child(col)
		obstacle_root.add_child(body)
	wall_mat.call(Vector2(0, ARENA.position.y - 20), Vector2(ARENA.size.x + 80, 40))
	wall_mat.call(Vector2(0, ARENA.position.y + ARENA.size.y + 20), Vector2(ARENA.size.x + 80, 40))
	wall_mat.call(Vector2(ARENA.position.x - 20, 0), Vector2(40, ARENA.size.y + 80))
	wall_mat.call(Vector2(ARENA.position.x + ARENA.size.x + 20, 0), Vector2(40, ARENA.size.y + 80))
	# 외벽 시각
	for spec in [[Vector2(0, ARENA.position.y), Vector2(ARENA.size.x, 14)],
			[Vector2(0, ARENA.position.y + ARENA.size.y), Vector2(ARENA.size.x, 14)],
			[Vector2(ARENA.position.x, 0), Vector2(14, ARENA.size.y)],
			[Vector2(ARENA.position.x + ARENA.size.x, 0), Vector2(14, ARENA.size.y)]]:
		var bar := ColorRect.new()
		bar.color = theme["glow"]
		bar.size = spec[1]
		bar.position = spec[0] - spec[1] / 2.0
		bar.modulate.a = 0.55
		obstacle_root.add_child(bar)
	# 장애물 기둥 8개 (결정적 배치, 중앙 비움)
	var spots := [Vector2(-240,-340),Vector2(240,-340),Vector2(-240,340),Vector2(240,340),
		Vector2(-280,0),Vector2(280,0),Vector2(0,-460),Vector2(0,460)]
	for pos in spots:
		var body := StaticBody2D.new()
		body.add_to_group("wall")
		body.collision_layer = 4
		body.collision_mask = 0
		body.position = pos
		var col := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(110, 110)
		col.shape = rect
		col.position = Vector2(0, 10)
		body.add_child(col)
		var spr := Sprite2D.new()
		spr.texture = load("res://assets/tiles/obstacle_%s.png" % theme["id"])
		spr.scale = Vector2.ONE * 1.25
		body.add_child(spr)
		var light := PointLight2D.new()
		light.texture = load("res://assets/tiles/light.png")
		light.color = theme["glow"]
		light.energy = 0.55
		light.texture_scale = 1.7
		light.position = Vector2(0, -30)
		body.add_child(light)
		obstacle_root.add_child(body)

# ---------------------------------------------------------------- UI 헬퍼 (글자 3단계, 색 3종, 여백)
func _label(text: String, size := FONT_M, color := TEXT, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", ui_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _btn(text: String, primary := false, small := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 52 if primary else (40 if small else 48))
	b.add_theme_font_override("font", ui_font)
	b.add_theme_font_size_override("font_size", FONT_M if not small else FONT_S)
	var sb := StyleBoxFlat.new()
	sb.bg_color = ACCENT if primary else Color(0.16, 0.15, 0.24)
	sb.corner_radius_top_left = 14; sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14; sb.corner_radius_bottom_right = 14
	sb.border_color = ACCENT if not primary else Color(1, 0.92, 0.65)
	sb.set_border_width_all(2)
	sb.content_margin_top = 8; sb.content_margin_bottom = 8
	sb.content_margin_left = 12; sb.content_margin_right = 12
	b.add_theme_stylebox_override("normal", sb)
	var sb2 := sb.duplicate()
	sb2.bg_color = (ACCENT * 0.85) if primary else Color(0.24, 0.22, 0.36)
	b.add_theme_stylebox_override("hover", sb2)
	b.add_theme_stylebox_override("pressed", sb2)
	var sb3 := sb.duplicate()
	sb3.bg_color = Color(0.12, 0.12, 0.16)
	b.add_theme_stylebox_override("disabled", sb3)
	b.add_theme_color_override("font_color", Color(0.12, 0.09, 0.02) if primary else TEXT)
	b.add_theme_color_override("font_hover_color", Color(0.12, 0.09, 0.02) if primary else TEXT)
	b.add_theme_color_override("font_disabled_color", MUTED)
	return b

func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.corner_radius_top_left = 18; sb.corner_radius_top_right = 18
	sb.corner_radius_bottom_left = 18; sb.corner_radius_bottom_right = 18
	sb.border_color = Color(ACCENT, 0.5)
	sb.set_border_width_all(2)
	sb.content_margin_left = 20; sb.content_margin_right = 20
	sb.content_margin_top = 18; sb.content_margin_bottom = 18
	p.add_theme_stylebox_override("panel", sb)
	return p

func _vbox(sep := 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

func _hbox(sep := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(1, h)
	return c

func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	screen_root = Control.new()
	screen_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(screen_root)
	_build_hud()
	# 알림 큐 (하나씩만)
	notify_panel = _panel()
	notify_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	notify_panel.position = Vector2(-150, 172)
	notify_panel.size = Vector2(300, 56)
	notify_panel.visible = false
	notify_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notify_label = _label("", FONT_M, ACCENT)
	notify_panel.add_child(notify_label)
	ui.add_child(notify_panel)
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	ui.add_child(overlay)

func notify(text: String, priority := false) -> void:
	if priority:
		notify_queue.push_front(text)
	else:
		notify_queue.append(text)

func _process_notify(delta: float) -> void:
	if overlay_open:
		notify_panel.visible = false
		return
	if notify_t > 0.0:
		notify_t -= delta
		if notify_t <= 0.0:
			notify_panel.visible = false
	elif notify_queue.size() > 0:
		notify_panel.position.y = 172.0 if state == "battle" else 752.0
		notify_label.text = notify_queue.pop_front()
		notify_panel.visible = true
		notify_t = 1.7

func _clear_screen() -> void:
	for c in screen_root.get_children():
		c.queue_free()
	screen_root.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _screen_bg(with_keyart := false) -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_root.add_child(bg)
	if with_keyart:
		var img := TextureRect.new()
		img.texture = load("res://assets/sprites/hero.png")
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.set_anchors_preset(Control.PRESET_FULL_RECT)
		img.offset_top = 130
		img.offset_bottom = -330
		img.offset_left = 45
		img.offset_right = -45
		img.modulate = Color(1, 1, 1, 0.92)
		screen_root.add_child(img)
	screen_root.mouse_filter = Control.MOUSE_FILTER_STOP

func _margin_box() -> MarginContainer:
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 28)
	m.add_theme_constant_override("margin_right", 28)
	m.add_theme_constant_override("margin_top", 36)
	m.add_theme_constant_override("margin_bottom", 36)
	screen_root.add_child(m)
	return m

# ---------------------------------------------------------------- 타이틀
func _show_title() -> void:
	state = "title"
	player.visible = false
	hud.visible = false
	_clear_screen()
	_screen_bg(true)
	var m := _margin_box()
	var v := _vbox(14)
	m.add_child(v)
	v.add_child(_label("운명의 주조장", FONT_L, ACCENT))
	v.add_child(_label("운명을 훔쳐, 슬롯을 멈춰, 무기를 벼려라", FONT_S, MUTED))
	v.add_child(_spacer(300))
	var start := _btn("대장간으로 가기", true)
	start.pressed.connect(_show_hub)
	v.add_child(start)
	var how := _btn("노는 법", false, true)
	how.pressed.connect(func() -> void: _show_choice("노는 법",
		"왼쪽 조이스틱으로 움직이고 공격은 자동이다.\n적을 잡으면 운명을 훔치고 게이지가 찬다.\n게이지가 차면 주조: 릴이 목표 칸에 올 때 멈춰라.\nPERFECT 3개면 잭팟. 죽으면 최종 무기가 숙적이 되어 돌아온다.",
		["알겠다"], func(_i: int) -> void: pass))
	v.add_child(how)
	v.add_child(_label("한 판 1~3분 · 오프라인 · 자동 저장", FONT_S, MUTED))
	_check_achievements()

# ---------------------------------------------------------------- 허브
var hub_tab := "go"
var codex_tab := 0

func _show_hub() -> void:
	state = "hub"
	player.visible = false
	hud.visible = false
	overlay.visible = false
	overlay_open = false
	paused_game = false
	_clear_screen()
	_screen_bg(false)
	var m := _margin_box()
	var v := _vbox(10)
	m.add_child(v)
	v.add_child(_label("운명의 주조장", FONT_L, ACCENT))
	v.add_child(_label("영혼 %d   광석 %d   보석 %d" % [int(save["souls"]), int(save["ore"]), int(save["gems"])], FONT_M, TEXT))
	var tabs := _hbox(8)
	for spec in [["go","출정"],["up","강화"],["codex","도감"],["rec","기록"]]:
		var b := _btn(spec[1], hub_tab == spec[0], true)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key: String = spec[0]
		b.pressed.connect(func() -> void: hub_tab = key; _show_hub())
		tabs.add_child(b)
	v.add_child(tabs)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var content := _vbox(10)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	match hub_tab:
		"go": _hub_go(content)
		"up": _hub_up(content)
		"codex": _hub_codex(content)
		"rec": _hub_rec(content)

func _hub_go(v: VBoxContainer) -> void:
	v.add_child(_label("직업 고르기", FONT_M, ACCENT, HORIZONTAL_ALIGNMENT_LEFT))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for i in FateData.CLASSES.size():
		var c: Dictionary = FateData.CLASSES[i]
		var b := _btn("%s\n체력 %d 공격 %d" % [c["name"], int(c["hp"]), int(c["atk"])], int(save["cls"]) == i, true)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: save["cls"] = i; persist(); _show_hub())
		grid.add_child(b)
	v.add_child(grid)
	var cls: Dictionary = FateData.CLASSES[int(save["cls"])]
	v.add_child(_label(cls["desc"], FONT_S, MUTED))
	# 깊이
	var drow := _hbox(8)
	var minus := _btn("-", false, true)
	minus.pressed.connect(func() -> void:
		save["depth"] = maxi(1, int(save["depth"]) - 1); persist(); _show_hub())
	var plus := _btn("+", false, true)
	plus.pressed.connect(func() -> void:
		save["depth"] = mini(int(save["max_depth"]), int(save["depth"]) + 1); persist(); _show_hub())
	var theme: Dictionary = FateData.THEMES[(int(save["depth"]) - 1) % 3]
	var dl := _label("심연 깊이 %d · %s" % [int(save["depth"]), theme["name"]], FONT_M)
	dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drow.add_child(minus); drow.add_child(dl); drow.add_child(plus)
	v.add_child(drow)
	if not (save["nemesis"] as Dictionary).is_empty():
		v.add_child(_label("숙적 대기 중: %s (5웨이브)" % save["nemesis"]["name"], FONT_S, WARN))
	# 일일 보상 / 오프라인 / 임무
	var daily_btn := _btn("일일 보상 받기" if save["daily_date"] != today_str() else "일일 보상 받음", false, true)
	daily_btn.disabled = save["daily_date"] == today_str()
	daily_btn.pressed.connect(_claim_daily)
	v.add_child(daily_btn)
	var offline := _offline_ore()
	if offline >= 10:
		var ob := _btn("오프라인 광석 %d 받기" % offline, false, true)
		ob.pressed.connect(func() -> void:
			save["ore"] = int(save["ore"]) + offline
			save["ore_total"] = int(save["ore_total"]) + offline
			persist(); notify("광석 +%d" % offline); _show_hub())
		v.add_child(ob)
	v.add_child(_label("오늘의 임무", FONT_M, ACCENT, HORIZONTAL_ALIGNMENT_LEFT))
	var prog: Dictionary = save["mission_prog"]
	var claimed: Dictionary = save["mission_claimed"]
	for idx in mission_indices():
		var mis: Dictionary = FateData.MISSIONS[idx]
		var cur := int(prog.get(mis["key"], 0))
		var done := cur >= int(mis["goal"])
		var row := _hbox(8)
		var l := _label("%s  %d/%d" % [mis["name"], mini(cur, int(mis["goal"])), int(mis["goal"])], FONT_S, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		if done and not claimed.has(str(idx)):
			var cb := _btn("받기", true, true)
			cb.pressed.connect(func() -> void:
				claimed[str(idx)] = 1
				save["mission_claimed"] = claimed
				save["souls"] = int(save["souls"]) + 30
				save["ore"] = int(save["ore"]) + 50
				persist(); notify("임무 보상 영혼 +30 광석 +50"); _show_hub())
			row.add_child(cb)
		elif claimed.has(str(idx)):
			row.add_child(_label("완료", FONT_S, MUTED))
		v.add_child(row)
	v.add_child(_spacer(6))
	var go := _btn("출정하기", true)
	go.pressed.connect(func() -> void: start_run())
	v.add_child(go)

func _offline_ore() -> int:
	var last := int(save["last_seen"])
	if last <= 0:
		return 0
	var mins := int((Time.get_unix_time_from_system() - last) / 60.0)
	return clampi(mins * 2, 0, 300)

func _claim_daily() -> void:
	if save["daily_date"] == today_str():
		return
	save["daily_date"] = today_str()
	save["daily_streak"] = int(save["daily_streak"]) + 1
	var souls := 30 + int(save["daily_streak"]) * 10
	save["souls"] = int(save["souls"]) + souls
	save["ore"] = int(save["ore"]) + 40
	save["soul_total"] = int(save["soul_total"]) + souls
	save["ore_total"] = int(save["ore_total"]) + 40
	persist()
	play_sfx("pickup")
	notify("일일 보상 영혼 +%d 광석 +40" % souls)
	_show_hub()

func _hub_up(v: VBoxContainer) -> void:
	v.add_child(_label("영구 강화 (영혼)", FONT_M, ACCENT, HORIZONTAL_ALIGNMENT_LEFT))
	var meta: Dictionary = save["meta"]
	for i in FateData.META.size():
		var md: Dictionary = FateData.META[i]
		var lv := int(meta.get(str(i), 0))
		var cost := int(floor(float(md["cost"]) * pow(1.55, lv)))
		var row := _hbox(8)
		var l := _label("%s Lv%d\n%s" % [md["name"], lv, md["desc"]], FONT_S, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var b := _btn("영혼 %d" % cost, false, true)
		b.disabled = int(save["souls"]) < cost
		b.pressed.connect(func() -> void:
			save["souls"] = int(save["souls"]) - cost
			meta[str(i)] = lv + 1
			save["meta"] = meta
			persist(); play_sfx("forge"); _show_hub())
		row.add_child(b)
		v.add_child(row)
	v.add_child(_label("릴 각인 (PERFECT 구간 확대)", FONT_M, ACCENT, HORIZONTAL_ALIGNMENT_LEFT))
	var eng: Array = save["reel_eng"]
	for i in 3:
		var lv2 := int(eng[i])
		var cost2 := 60 + lv2 * 60
		var row2 := _hbox(8)
		var l2 := _label("%s 릴 각인 Lv%d/5" % [["모양","속성","운명"][i], lv2], FONT_S, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row2.add_child(l2)
		var b2 := _btn("영혼 %d" % cost2, false, true)
		b2.disabled = lv2 >= 5 or int(save["souls"]) < cost2
		b2.pressed.connect(func() -> void:
			save["souls"] = int(save["souls"]) - cost2
			eng[i] = lv2 + 1
			save["reel_eng"] = eng
			persist(); play_sfx("forge"); _show_hub())
		row2.add_child(b2)
		v.add_child(row2)
	var chest := _btn("유물 상자 열기 (광석 100)", false, true)
	chest.disabled = int(save["ore"]) < 100
	chest.pressed.connect(_open_chest)
	v.add_child(chest)
	v.add_child(_label("상자 천장 %d/50 · 영혼 보상 상자" % int(save["chest_pity"]), FONT_S, MUTED))

func _open_chest() -> void:
	if int(save["ore"]) < 100:
		return
	save["ore"] = int(save["ore"]) - 100
	save["chest_pity"] = int(save["chest_pity"]) + 1
	var reward: int = [60, 90, 140, 220, 400, 900][rng.randi_range(0, 5)]
	if int(save["chest_pity"]) >= 50:
		reward = 800
		save["chest_pity"] = 0
	save["souls"] = int(save["souls"]) + reward
	save["soul_total"] = int(save["soul_total"]) + reward
	if rng.randf() < 0.3:
		_gain_gear()
	persist()
	play_sfx("jackpot")
	notify("상자에서 영혼 +%d" % reward, true)
	_show_hub()

func _hub_codex(v: VBoxContainer) -> void:
	var names := ["무기 %d/64" % (save["codex_w"] as Dictionary).size(),
		"몬스터 %d/16" % (save["codex_e"] as Dictionary).size(),
		"유물 %d/36" % (save["codex_r"] as Dictionary).size(),
		"이야기 %d/20" % (save["lore"] as Array).size()]
	var row := _hbox(6)
	for i in 4:
		var b := _btn(names[i], codex_tab == i, true)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: codex_tab = i; _show_hub())
		row.add_child(b)
	v.add_child(row)
	var lines: Array = []
	match codex_tab:
		0:
			for s in 8:
				var cells: Array = []
				for e in 8:
					var key := "%d_%d" % [s, e]
					if (save["codex_w"] as Dictionary).has(key):
						var g := int(save["codex_w"][key])
						cells.append(FateData.GRADES[g]["name"])
					else:
						cells.append("·")
				lines.append("%s: %s" % [FateData.SHAPES[s]["name"], " ".join(cells)])
			lines.append("열 순서: 화염 빙결 번개 독 신성 암흑 바람 대지")
		1:
			for i in FateData.ENEMIES.size():
				lines.append(("%s" % FateData.ENEMIES[i]["name"]) if (save["codex_e"] as Dictionary).has(str(i)) else "아직 만나지 못한 몬스터")
			for i in FateData.BOSSES.size():
				lines.append(("%s (보스)" % FateData.BOSSES[i]["name"]) if (save["codex_e"] as Dictionary).has(str(100 + i)) else "아직 만나지 못한 보스")
		2:
			for i in FateData.RELICS.size():
				if (save["codex_r"] as Dictionary).has(str(i)):
					lines.append("%s — %s" % [FateData.RELICS[i]["name"], FateData.RELICS[i]["desc"]])
				else:
					lines.append("아직 얻지 못한 유물")
		3:
			for i in FateData.LORE.size():
				lines.append(FateData.LORE[i] if (save["lore"] as Array).has(i) else "기록되지 않은 이야기")
	for line in lines:
		v.add_child(_label(line, FONT_S, TEXT, HORIZONTAL_ALIGNMENT_LEFT))

func _hub_rec(v: VBoxContainer) -> void:
	var gear: Dictionary = save["gear"]
	var gear_atk := 0
	var gear_hp := 0
	for slot in gear:
		if slot == "0":
			gear_atk += int(gear[slot])
		else:
			gear_hp += int(gear[slot])
	var lines := [
		"런 %d회 · 정복 %d회 · 최고 웨이브 %d" % [int(save["runs"]), int(save["wins"]), int(save["best_wave"])],
		"누적 처치 %d · 보스 처치 %d · 최고 콤보 %d" % [int(save["kills"]), int(save["boss_kills"]), int(save["best_combo"])],
		"주조 %d회 · 잭팟 %d회 · 훔친 운명 %d" % [int(save["forges"]), int(save["jackpots"]), int(save["stolen"])],
		"장비 보너스 공격 +%d 체력 +%d (칸 %d/8)" % [gear_atk, gear_hp, gear.size()],
		"스킬서 종류 %d종" % (save["skills"] as Dictionary).size(),
	]
	for line in lines:
		v.add_child(_label(line, FONT_S, TEXT, HORIZONTAL_ALIGNMENT_LEFT))
	v.add_child(_label("업적", FONT_M, ACCENT, HORIZONTAL_ALIGNMENT_LEFT))
	for i in FateData.ACH.size():
		var got := (save["ach"] as Dictionary).has(str(i))
		v.add_child(_label("%s %s — %s" % ["달성" if got else "미달성", FateData.ACH[i]["name"], FateData.ACH[i]["desc"]],
			FONT_S, ACCENT if got else MUTED, HORIZONTAL_ALIGNMENT_LEFT))
	var row := _hbox(8)
	var bgm_b := _btn("BGM %s" % ("켜짐" if int(save["bgm"]) == 1 else "꺼짐"), false, true)
	bgm_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bgm_b.pressed.connect(func() -> void:
		save["bgm"] = 1 - int(save["bgm"]); persist()
		if int(save["bgm"]) == 1: bgm_player.play()
		else: bgm_player.stop()
		_show_hub())
	var sfx_b := _btn("효과음 %s" % ("켜짐" if int(save["snd"]) == 1 else "꺼짐"), false, true)
	sfx_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfx_b.pressed.connect(func() -> void: save["snd"] = 1 - int(save["snd"]); persist(); _show_hub())
	var vib_b := _btn("진동 %s" % ("켜짐" if int(save["vib"]) == 1 else "꺼짐"), false, true)
	vib_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vib_b.pressed.connect(func() -> void: save["vib"] = 1 - int(save["vib"]); persist(); _show_hub())
	row.add_child(bgm_b); row.add_child(sfx_b); row.add_child(vib_b)
	v.add_child(row)

func _gain_gear() -> void:
	var slot := rng.randi_range(0, 7)
	var r := rng.randf()
	var grade := 0
	if r < 0.005: grade = 5
	elif r < 0.03: grade = 4
	elif r < 0.10: grade = 3
	elif r < 0.25: grade = 2
	elif r < 0.50: grade = 1
	var power := int((grade + 1) * rng.randi_range(4, 9))
	var gear: Dictionary = save["gear"]
	if power > int(gear.get(str(slot), 0)):
		gear[str(slot)] = power
		save["gear"] = gear
		notify("장비 획득 %s 위력 %d" % [FateData.GRADES[grade]["name"], power])
	else:
		save["ore"] = int(save["ore"]) + 8
		notify("장비 분해 광석 +8")
	persist()

# ---------------------------------------------------------------- HUD / 조작
func _build_hud() -> void:
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.visible = false
	ui.add_child(hud)
	var top := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.09, 0.82)
	sb.content_margin_left = 14; sb.content_margin_right = 14
	sb.content_margin_top = 10; sb.content_margin_bottom = 10
	top.add_theme_stylebox_override("panel", sb)
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(top)
	var v := _vbox(4)
	top.add_child(v)
	hud_top = _label("", FONT_M, TEXT)
	v.add_child(hud_top)
	var hp_bg := ColorRect.new()
	hp_bg.color = Color(0, 0, 0, 0.6)
	hp_bg.custom_minimum_size = Vector2(0, 18)
	v.add_child(hp_bg)
	hud_hp = ColorRect.new()
	hud_hp.color = Color(0.35, 0.95, 0.5)
	hud_hp.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_bg.add_child(hud_hp)
	hud_hp_text = _label("", FONT_S, TEXT)
	hud_hp_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_bg.add_child(hud_hp_text)
	var g_bg := ColorRect.new()
	g_bg.color = Color(0, 0, 0, 0.6)
	g_bg.custom_minimum_size = Vector2(0, 18)
	v.add_child(g_bg)
	hud_gauge = ColorRect.new()
	hud_gauge.color = ACCENT
	hud_gauge.set_anchors_preset(Control.PRESET_FULL_RECT)
	g_bg.add_child(hud_gauge)
	hud_gauge_text = _label("", FONT_S, Color(0.15, 0.1, 0.02))
	hud_gauge_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	g_bg.add_child(hud_gauge_text)
	hud_weapon = _label("", FONT_S, MUTED)
	v.add_child(hud_weapon)
	# 일시정지 (보조)
	var pause_b := _btn("쉼", false, true)
	pause_b.position = Vector2(330, 118)
	pause_b.size = Vector2(48, 40)
	pause_b.pressed.connect(func() -> void:
		if state == "battle" and not overlay_open:
			paused_game = true
			_show_choice("일시정지", "대장간의 불은 꺼지지 않는다.", ["계속 싸우기", "포기하고 돌아가기"],
				func(i: int) -> void:
					if i == 0:
						paused_game = false
					else:
						_end_run(false, true)))
	hud.add_child(pause_b)
	# 조이스틱 (왼쪽 아래)
	joy_base = Control.new()
	joy_base.position = Vector2(18, 650)
	joy_base.size = Vector2(150, 150)
	joy_base.mouse_filter = Control.MOUSE_FILTER_STOP
	joy_base.gui_input.connect(_joy_input)
	joy_base.draw.connect(_joy_draw)
	hud.add_child(joy_base)
	# 버튼 2개: 주조(크게) + 대시
	forge_btn = _btn("주조", true)
	forge_btn.position = Vector2(258, 648)
	forge_btn.size = Vector2(114, 84)
	forge_btn.pressed.connect(_try_forge)
	hud.add_child(forge_btn)
	dash_btn = _btn("대시", false, true)
	dash_btn.position = Vector2(278, 744)
	dash_btn.size = Vector2(94, 56)
	dash_btn.pressed.connect(_try_dash)
	hud.add_child(dash_btn)

func _joy_draw() -> void:
	var c := Vector2(75, 75)
	joy_base.draw_circle(c, 68, Color(1, 1, 1, 0.08))
	joy_base.draw_arc(c, 68, 0, TAU, 48, Color(ACCENT, 0.55), 3.0)
	joy_base.draw_circle(c + joy_vec * 44.0, 30, Color(ACCENT, 0.75))

func _joy_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed:
			joy_touch_id = 0
			_joy_update(event.position)
		else:
			joy_touch_id = -1
			joy_vec = Vector2.ZERO
			joy_base.queue_redraw()
	elif event is InputEventMouseMotion and joy_touch_id == 0:
		_joy_update(event.position)
	elif event is InputEventScreenTouch:
		if event.pressed:
			joy_touch_id = event.index
			_joy_update(event.position)
		elif event.index == joy_touch_id:
			joy_touch_id = -1
			joy_vec = Vector2.ZERO
			joy_base.queue_redraw()
	elif event is InputEventScreenDrag and event.index == joy_touch_id:
		_joy_update(event.position)

func _joy_update(pos: Vector2) -> void:
	var c := Vector2(75, 75)
	var d := pos - c
	joy_vec = d / 52.0
	if joy_vec.length() > 1.0:
		joy_vec = joy_vec.normalized()
	if joy_vec.length() < 0.14:
		joy_vec = Vector2.ZERO
	joy_base.queue_redraw()

func _update_hud() -> void:
	if state != "battle" or run.is_empty():
		return
	hud_top.text = "웨이브 %d/10   영혼 %d   광석 %d   콤보 %d" % [int(run["wave"]), int(run["souls"]), int(run["ore"]), int(run["combo"])]
	var hp_ratio := clampf(float(run["hp"]) / float(run["max_hp"]), 0.0, 1.0)
	hud_hp.anchor_right = hp_ratio
	hud_hp.color = WARN if hp_ratio < 0.3 else Color(0.35, 0.95, 0.5)
	hud_hp_text.text = "체력 %d / %d   레벨 %d" % [int(ceil(float(run["hp"]))), int(run["max_hp"]), int(run["level"])]
	var g := clampf(float(run["gauge"]) / 100.0, 0.0, 1.0)
	hud_gauge.anchor_right = g
	hud_gauge_text.text = "운명 게이지 %d%%   온도 %d도" % [int(run["gauge"]), int(run["temp"])]
	var w: Dictionary = run["weapon"]
	if w.is_empty():
		hud_weapon.text = "무기 없음 — 게이지를 채워 주조하라"
	else:
		hud_weapon.text = "%s %s · %s · 합성 Lv%d%s" % [FateData.GRADES[int(w["grade"])]["name"],
			FateData.weapon_name(int(w["shape"]), int(w["elem"])), FateData.FATES[int(w["fate"])]["name"],
			int(w["synth"]), " · 각성" if bool(w["awakened"]) else ""]
	forge_btn.disabled = float(run["gauge"]) < 100.0 or overlay_open
	forge_btn.text = "주조!" if float(run["gauge"]) >= 100.0 else "주조 %d%%" % int(run["gauge"])
	dash_btn.disabled = dash_cd > 0.0
	dash_btn.text = "대시" if dash_cd <= 0.0 else "대시 %.1f" % dash_cd

# ---------------------------------------------------------------- 런
func meta_lv(i: int) -> int:
	return int((save["meta"] as Dictionary).get(str(i), 0))

func has_relic(i: int) -> bool:
	if run.is_empty():
		return false
	return (run["relics"] as Array).has(i)

func start_run() -> void:
	_clear_screen()
	overlay.visible = false
	overlay_open = false
	paused_game = false
	state = "battle"
	var cls: Dictionary = FateData.CLASSES[int(save["cls"])]
	var depth := int(save["depth"])
	var gear: Dictionary = save["gear"]
	var gear_atk := int(gear.get("0", 0))
	var gear_hp := 0
	for slot in gear:
		if slot != "0":
			gear_hp += int(gear[slot])
	var skills: Dictionary = save["skills"]
	run = {
		"wave":0,"depth":depth,"dm":1.0 + (depth - 1) * 0.16,
		"max_hp":float(cls["hp"]) + meta_lv(0) * 10 + gear_hp + int(skills.get("6", 0)) * 20,
		"atk":float(cls["atk"]) * (1.0 + meta_lv(1) * 0.05) + gear_atk,
		"speed":float(cls["speed"]) * (1.0 + meta_lv(2) * 0.03),
		"defense":meta_lv(3) * 0.03 + int(skills.get("2", 0)) * 0.06,
		"gauge":50.0,"temp":20.0,"combo":0,"best_combo_run":0,"rerolls":1,
		"crit":0.08 + int(skills.get("4", 0)) * 0.06,"lifesteal":0.0 + int(skills.get("1", 0)) * 0.015,
		"atkspd":1.0 + int(skills.get("3", 0)) * 0.08,"proj":1 + int(skills.get("8", 0)),
		"fate_gain":(1.0 + meta_lv(4) * 0.08) * (1.0 + int(skills.get("0", 0)) * 0.15),
		"ore_gain":(1.0 + meta_lv(5) * 0.10) * (1.0 + int(skills.get("5", 0)) * 0.20),
		"soul_gain":1.0 + meta_lv(6) * 0.10,
		"xp_gain":1.0,"regen":0.35,"combo_keep":3.0,"dash_cd_max":2.2,"heat_gain":1.0,
		"weak_mult":1.6,"curse":0,"weapon":{},"weapons":{},"relics":[],
		"souls":0,"ore":0,"kills":0,"level":1,"xp":0,"xp_next":8,
		"last_fate":-1,"stolen_run":0,"summons":0,"revived":false,"last_breath_used":false,
		"next_buff":1.0,"time":0.0,"forges_run":0,"boss_kills_run":0,
	}
	run["hp"] = run["max_hp"]
	match cls["id"]:
		"sword": run["crit"] = float(run["crit"]) + 0.15
		"guard": run["defense"] = float(run["defense"]) + 0.25
		"reaper": run["lifesteal"] = float(run["lifesteal"]) + 0.06
		"mech": run["summons"] = 1
		"spirit": run["dash_cd_max"] = 1.1
	save["runs"] = int(save["runs"]) + 1
	persist()
	# 월드 초기화
	for e in enemies:
		if is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	for c in proj_root.get_children():
		c.queue_free()
	for o in orbs:
		if is_instance_valid(o["node"]):
			o["node"].queue_free()
	orbs.clear()
	_build_arena((depth - 1) % 3)
	player.visible = true
	player.global_position = Vector2.ZERO
	player.velocity = Vector2.ZERO
	player_sprite.modulate = Color.WHITE
	player_sprite.play("idle")
	camera.reset_smoothing()
	hud.visible = true
	attack_t = 0.3
	dash_cd = 0.0
	invuln_t = 0.0
	combo_t = 0.0
	meteor_t = 6.0
	dragon_t = 7.0
	pending_levelups = 0
	bonus_wave = false
	_refresh_summons()
	var theme: Dictionary = FateData.THEMES[(depth - 1) % 3]
	notify("%s · 깊이 %d" % [theme["name"], depth], true)
	if int(save["seen_tut"]) == 0:
		save["seen_tut"] = 1
		persist()
		notify("조이스틱으로 움직여라. 공격은 자동이다")
	_start_wave(1)
	_update_hud()

func _refresh_summons() -> void:
	for s in summons:
		if is_instance_valid(s):
			s.queue_free()
	summons.clear()
	var n := int(run.get("summons", 0))
	for i in n:
		var spr := AnimatedSprite2D.new()
		spr.sprite_frames = _sheet_frames("res://assets/sprites/monster_imp_sheet.png")
		spr.scale = Vector2.ONE * 0.42
		spr.modulate = Color(0.75, 0.9, 1.15)
		spr.play("walk")
		world.add_child(spr)
		summons.append(spr)

func _start_wave(n: int) -> void:
	run["wave"] = n
	wave_clearing = false
	save["best_wave"] = maxi(int(save["best_wave"]), n)
	mission_add("wave", n, true)
	persist()
	if (n == 4 or n == 8) and not bonus_wave:
		paused_game = true
		var opts: Array = FateData.JOBS2A if n == 4 else FateData.JOBS2B
		_show_choice("전직 — 웨이브 %d" % n, "되돌릴 수 없다. 하나를 골라라.", opts,
			func(i: int) -> void:
				_apply_job(n, i)
				paused_game = false
				_spawn_wave(n))
	else:
		_spawn_wave(n)
	_update_hud()

func _apply_job(wave: int, i: int) -> void:
	if wave == 4:
		match i:
			0: run["atk"] = float(run["atk"]) * 1.25
			1: run["atkspd"] = float(run["atkspd"]) * 1.30
			2:
				run["proj"] = int(run["proj"]) + 1
				run["weak_mult"] = float(run["weak_mult"]) * 1.3
			3:
				run["summons"] = int(run["summons"]) + 2
				_refresh_summons()
	else:
		match i:
			0:
				run["atk"] = float(run["atk"]) * 1.15
				run["max_hp"] = float(run["max_hp"]) * 1.15
				run["hp"] = float(run["hp"]) * 1.15
				run["speed"] = float(run["speed"]) * 1.15
			1:
				run["lifesteal"] = float(run["lifesteal"]) + 0.05
				run["crit"] = float(run["crit"]) + 0.15
			2: run["fate_gain"] = float(run["fate_gain"]) * 1.6
			3:
				run["defense"] = float(run["defense"]) + 0.20
				run["regen"] = float(run["regen"]) + 1.0
	notify("전직 완료")
	play_sfx("forge")

func _spawn_wave(n: int) -> void:
	spawn_queue.clear()
	var count := 8 + n * 3
	var pool := mini(12, 4 + n)
	for i in count:
		var kind := rng.randi_range(0, pool - 1)
		if n >= 3 and rng.randf() < 0.06:
			kind = 11
		spawn_queue.append(kind)
	spawn_t = 0.2
	notify("웨이브 %d" % n)
	if n == 5 or n == 10:
		_spawn_boss(n)

func _spawn_pos() -> Vector2:
	for tries in 12:
		var a := rng.randf() * TAU
		var d := rng.randf_range(380.0, 510.0)
		var p := player.global_position + Vector2(cos(a), sin(a)) * d
		p.x = clampf(p.x, ARENA.position.x + 50, ARENA.position.x + ARENA.size.x - 50)
		p.y = clampf(p.y, ARENA.position.y + 50, ARENA.position.y + ARENA.size.y - 50)
		if p.distance_to(player.global_position) > 300.0:
			return p
	return player.global_position + Vector2(0, -460)

func _make_sprite(sheet: String, scl: float, tint: Color) -> AnimatedSprite2D:
	var spr := AnimatedSprite2D.new()
	spr.sprite_frames = _sheet_frames(sheet)
	spr.scale = Vector2.ONE * scl
	spr.modulate = tint
	spr.position = Vector2(0, -16)
	return spr

func spawn_enemy(kind: int, pos: Vector2, elite := false) -> Node:
	var d: Dictionary = FateData.ENEMIES[kind]
	var e = EnemyScript.new()
	var wave := int(run["wave"])
	var dm := float(run["dm"])
	e.kind = kind
	e.is_elite = elite
	e.display_name = d["name"]
	e.max_hp = float(d["hp"]) * (1.0 + wave * 0.17) * dm * (6.0 if elite else 1.0)
	e.hp = e.max_hp
	e.atk = float(d["atk"]) * (1.0 + wave * 0.085) * dm * (1.8 if elite else 1.0)
	e.base_speed = float(d["speed"]) * 1.5
	e.xp_val = int(d["xp"]) * (4 if elite else 1)
	e.fate = rng.randi_range(0, 7)
	e.move_kind = d["move"]
	e.base_scale = 0.55 * float(d["scale"]) * (1.7 if elite else 1.0)
	e.global_position = pos
	e.add_to_group("enemy")
	enemy_root.add_child(e)
	var sheets := ["monster_slime_sheet.png", "monster_imp_sheet.png", "monster_beetle_sheet.png"]
	var tint: Color = d["tint"]
	if elite:
		tint = tint * Color(1.25, 1.1, 0.7)
	e.setup(self, player, _make_sprite("res://assets/sprites/" + sheets[int(d["sprite"])], e.base_scale, tint))
	enemies.append(e)
	save["codex_e"][str(kind)] = 1
	return e

func _spawn_boss(wave: int) -> void:
	var depth := int(run["depth"])
	var idx := (depth - 1) % 4 if wave == 5 else (depth + 1) % 4
	var nemesis: Dictionary = save["nemesis"]
	var is_nem := wave == 5 and not nemesis.is_empty()
	var d: Dictionary = FateData.BOSSES[idx]
	var e = EnemyScript.new()
	e.kind = 100 + idx
	e.is_boss = true
	e.is_nemesis = is_nem
	e.display_name = ("숙적 · " + str(nemesis["name"])) if is_nem else d["name"]
	var grade_bonus := 1.0
	if is_nem:
		grade_bonus = 1.0 + int(nemesis.get("grade", 0)) * 0.18
	e.max_hp = float(d["hp"]) * 0.70 * float(run["dm"]) * (1.0 + wave * 0.08) * grade_bonus
	e.hp = e.max_hp
	e.atk = float(d["atk"]) * float(run["dm"]) * grade_bonus
	e.base_speed = float(d["speed"]) * 1.5
	e.xp_val = 20
	e.fate = rng.randi_range(0, 7)
	e.move_kind = "stomp"
	e.patterns = d["patterns"]
	e.base_scale = 1.25
	e.global_position = _spawn_pos()
	e.add_to_group("enemy")
	enemy_root.add_child(e)
	var tint: Color = d["tint"]
	if is_nem:
		tint = Color(1.3, 0.75, 0.85)
	e.setup(self, player, _make_sprite("res://assets/sprites/boss_sheet.png", e.base_scale, tint))
	enemies.append(e)
	save["codex_e"][str(100 + idx)] = 1
	persist()
	play_sfx("boss")
	vibrate(120)
	shake = maxf(shake, 10.0)
	notify("%s 등장 · 약점 %s" % [e.display_name, FateData.ELEMS[e.fate]["name"]], true)

# ---------------------------------------------------------------- 전투 루프
func _physics_process(delta: float) -> void:
	_process_notify(delta)
	if hitstop_t > 0.0:
		hitstop_t -= delta / maxf(Engine.time_scale, 0.001)
		if hitstop_t <= 0.0:
			Engine.time_scale = 1.0
	if state != "battle" or paused_game or overlay_open:
		return
	var dt := delta
	run["time"] = float(run["time"]) + dt
	# 이동 입력
	var input_vec := joy_vec
	var kb := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): kb.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): kb.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): kb.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): kb.y += 1
	if kb.length() > 0.0:
		input_vec = kb.normalized()
	dash_cd = maxf(0.0, dash_cd - dt)
	dash_t = maxf(0.0, dash_t - dt)
	invuln_t = maxf(0.0, invuln_t - dt)
	var spd := float(run["speed"]) * (1.18 if has_relic(11) else 1.0) * (1.10 if has_relic(35) else 1.0)
	if dash_t > 0.0:
		spd *= 3.2 * (1.5 if has_relic(31) else 1.0)
	player.velocity = input_vec * spd
	player.move_and_slide()
	if input_vec.length() > 0.05:
		stand_t = 0.0
		if player_sprite.animation != "walk" and invuln_t < 0.8:
			player_sprite.play("walk")
		if absf(input_vec.x) > 0.1:
			player_sprite.flip_h = input_vec.x < 0.0
	else:
		stand_t += dt
		if player_sprite.animation == "walk":
			player_sprite.play("idle")
	player_sprite.modulate = Color(1, 1, 1, 0.55) if invuln_t > 0.0 and int(Time.get_ticks_msec() / 90) % 2 == 0 else Color.WHITE
	# 카메라 흔들림
	if shake > 0.1:
		camera.offset = Vector2(rng.randf_range(-shake, shake), rng.randf_range(-shake, shake))
		shake = move_toward(shake, 0.0, 60.0 * dt)
	else:
		camera.offset = Vector2.ZERO
	# 스폰
	if spawn_queue.size() > 0:
		spawn_t -= dt
		if spawn_t <= 0.0:
			var wave := int(run["wave"])
			spawn_t = maxf(0.25, 0.80 - wave * 0.05)
			var elite_chance := 0.07 + wave * 0.008
			spawn_enemy(int(spawn_queue.pop_front()), _spawn_pos(), rng.randf() < elite_chance)
			if wave >= 4 and spawn_queue.size() > 0 and rng.randf() < 0.4:
				spawn_enemy(int(spawn_queue.pop_front()), _spawn_pos(), rng.randf() < elite_chance)
	# 공격
	attack_t -= dt
	drum_buff_t = maxf(0.0, drum_buff_t - dt)
	if attack_t <= 0.0:
		_do_attack()
	# 콤보/온도
	if int(run["combo"]) > 0:
		combo_t -= dt
		if combo_t <= 0.0:
			_reset_combo(true)
	run["temp"] = clampf(float(run["temp"]) - 2.2 * dt, 0.0, 100.0)
	# 재생
	run["hp"] = minf(float(run["max_hp"]), float(run["hp"]) + float(run["regen"]) * dt)
	# 유물 타이머
	if has_relic(13):
		meteor_t -= dt
		if meteor_t <= 0.0:
			meteor_t = 6.0
			var t := _nearest_enemy(9999.0)
			if t:
				_aoe_damage(t.global_position, 120.0, float(run["atk"]) * 2.2, Color(1.0, 0.6, 0.3))
	if has_relic(24):
		dragon_t -= dt
		if dragon_t <= 0.0:
			dragon_t = 7.0
			var t2 := _nearest_enemy(9999.0)
			if t2:
				_aoe_damage(t2.global_position, 100.0, float(run["atk"]) * 1.8, Color(1.0, 0.45, 0.2))
	if has_relic(7):
		poison_t -= dt
		if poison_t <= 0.0:
			poison_t = 0.5
			_aoe_damage(player.global_position, 110.0, float(run["atk"]) * 0.35, Color(0.45, 0.95, 0.4), true)
	# 소환수
	if summons.size() > 0:
		var tt := Time.get_ticks_msec() / 1000.0
		for i in summons.size():
			var a := tt * 1.6 + TAU * i / summons.size()
			summons[i].global_position = player.global_position + Vector2(cos(a), sin(a)) * 78.0
			summons[i].flip_h = cos(a) < 0.0
		summon_t -= dt
		if summon_t <= 0.0:
			summon_t = 0.9
			var t3 := _nearest_enemy(320.0)
			if t3:
				hit_enemy(t3, float(run["atk"]) * 0.7, -1, (t3.global_position - player.global_position).normalized())
	_update_orbs(dt)
	# 웨이브 클리어 판정
	enemies = enemies.filter(func(e): return is_instance_valid(e) and not e.dead)
	if spawn_queue.is_empty() and enemies.is_empty() and not wave_clearing and state == "battle":
		wave_clearing = true
		_wave_cleared()
	_update_hud()

func _unhandled_input(event: InputEvent) -> void:
	if state != "battle":
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE or event.keycode == KEY_SHIFT:
			_try_dash()
		elif event.keycode == KEY_F:
			_try_forge()

func _try_dash() -> void:
	if state != "battle" or paused_game or overlay_open or dash_cd > 0.0:
		return
	var cd := float(run["dash_cd_max"])
	if has_relic(3):
		cd *= 0.6
	var w: Dictionary = run["weapon"]
	if not w.is_empty() and int(w["fate"]) == 7:
		cd *= 0.7
	dash_cd = cd
	dash_t = 0.22
	invuln_t = maxf(invuln_t, 0.3)
	play_sfx("dash", -4.0)
	_burst(player.global_position, ACCENT, 14, 160.0)
	if str(FateData.CLASSES[int(save["cls"])]["id"]) == "guard":
		_aoe_damage(player.global_position, 120.0, float(run["atk"]) * 1.2, ACCENT, true)

func _nearest_enemy(max_dist: float) -> Node:
	var best: Node = null
	var best_d := max_dist
	for e in enemies:
		if not is_instance_valid(e) or e.dead:
			continue
		var d := player.global_position.distance_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best

func _weapon_stats() -> Dictionary:
	var w: Dictionary = run["weapon"]
	if w.is_empty():
		return {"shape":0,"elem":-1,"fate":-1,"grade":0,"dmg":float(run["atk"]),"ranged":false}
	var dmg := FateData.weapon_dps(float(run["atk"]), int(w["shape"]), int(w["elem"]), int(w["fate"]),
		int(w["grade"]), int(w["synth"]), bool(w["awakened"]))
	return {"shape":int(w["shape"]),"elem":int(w["elem"]),"fate":int(w["fate"]),"grade":int(w["grade"]),
		"dmg":dmg,"ranged":bool(FateData.SHAPES[int(w["shape"])]["ranged"])}

func _do_attack() -> void:
	var ws := _weapon_stats()
	var shape: Dictionary = FateData.SHAPES[int(ws["shape"])]
	var spd_mult := float(run["atkspd"]) * (1.5 if drum_buff_t > 0.0 else 1.0)
	attack_t = 0.45 / (float(shape["spd"]) * spd_mult)
	var target := _nearest_enemy(380.0 if bool(ws["ranged"]) else 200.0)
	if target == null:
		attack_t = 0.12
		return
	player_sprite.play("attack")
	player_sprite.flip_h = target.global_position.x < player.global_position.x
	var dir: Vector2 = (target.global_position - player.global_position).normalized()
	if bool(ws["ranged"]):
		var count := int(run["proj"])
		if int(ws["fate"]) == 6:
			count += 1
		var sorted := enemies.filter(func(e): return is_instance_valid(e) and not e.dead)
		sorted.sort_custom(func(a, b): return player.global_position.distance_to(a.global_position) < player.global_position.distance_to(b.global_position))
		for i in count:
			var tgt: Node = sorted[mini(i, sorted.size() - 1)] if sorted.size() > 0 else target
			var d2: Vector2 = (tgt.global_position - player.global_position).normalized()
			if count > 1 and i >= sorted.size():
				d2 = d2.rotated((i - sorted.size() + 1) * 0.18)
			_spawn_projectile(player.global_position + Vector2(0, -20), d2 * 560.0, float(ws["dmg"]),
				int(ws["elem"]), bool(shape.get("pierce", false)) or int(ws["elem"]) == 6, true,
				FateData.ELEMS[int(ws["elem"])]["color"] if int(ws["elem"]) >= 0 else ACCENT)
		play_sfx("shoot", -8.0)
	else:
		# 근접 부채꼴 베기
		_slash_fx(dir, int(ws["elem"]))
		var hit_any := false
		for e in enemies.duplicate():
			if not is_instance_valid(e) or e.dead:
				continue
			var to_e: Vector2 = e.global_position - player.global_position
			if to_e.length() <= 185.0 and absf(dir.angle_to(to_e.normalized())) <= 1.15:
				hit_enemy(e, float(ws["dmg"]), int(ws["elem"]), to_e.normalized())
				hit_any = true
		if hit_any:
			play_sfx("hit", -2.0)

func _spawn_projectile(pos: Vector2, vel: Vector2, dmg: float, elem: int, pierce: bool, friendly: bool, color: Color) -> void:
	var p = ProjectileScript.new()
	p.global_position = pos
	proj_root.add_child(p)
	p.setup(self, vel, dmg, elem, pierce, friendly, color)

func hit_enemy(e: Node, base_dmg: float, elem: int, from_dir: Vector2) -> void:
	if not is_instance_valid(e) or e.dead or state != "battle":
		return
	var buff := float(run["next_buff"]) if int(run["wave"]) <= int(run.get("buff_until_wave", 0)) else 1.0
	var dmg := base_dmg * rng.randf_range(0.85, 1.15) * buff
	var ws := _weapon_stats()
	if has_relic(2) and float(run["hp"]) <= float(run["max_hp"]) * 0.3:
		dmg *= 1.6
	if has_relic(32):
		dmg *= 1.0 + minf(stand_t, 3.0) * 0.1
	if has_relic(33):
		dmg *= 1.0 + minf(int(run["combo"]), 100) * 0.002
	if has_relic(35):
		dmg *= 1.10
	# 약점
	var weak: bool = elem >= 0 and elem == e.fate
	if weak:
		dmg *= float(run["weak_mult"]) * (1.4 if has_relic(23) else 1.0)
	# 저주 무기
	if int(ws["fate"]) == 4:
		if has_relic(18):
			dmg *= 2.0
		if str(FateData.CLASSES[int(save["cls"])]["id"]) == "reaper":
			dmg *= 1.3
	var crit := rng.randf() < float(run["crit"])
	if crit:
		dmg *= 2.8 if has_relic(21) else 2.0
	e.take_hit(dmg, from_dir)
	# 타격 연출 동시: 흔들림+히트스톱+파티클+타격음+데미지 숫자
	shake = maxf(shake, 5.0 if crit else 2.5)
	if crit or e.is_boss:
		_hitstop(0.045)
	var col: Color = FateData.ELEMS[elem]["color"] if elem >= 0 else ACCENT
	_burst(e.global_position + Vector2(0, -20), col, 16 if crit else 9, 220.0)
	_damage_number(e.global_position + Vector2(rng.randf_range(-14, 14), -70), dmg, crit, weak)
	play_sfx("hit", -6.0 if not crit else 0.0)
	# 흡혈 (암흑 속성 포함)
	var ls := float(run["lifesteal"]) + (0.03 if has_relic(4) else 0.0) + (0.02 if elem == 5 else 0.0)
	if ls > 0.0:
		run["hp"] = minf(float(run["max_hp"]), float(run["hp"]) + dmg * ls * 0.12)
	# 속성 효과
	if elem >= 0 and is_instance_valid(e) and not e.dead:
		match elem:
			0:
				if rng.randf() < 0.30:
					_aoe_damage(e.global_position, 80.0, dmg * 0.4, col, true, e)
			1:
				e.slow_until = e.t + 1.6
			2:
				if rng.randf() < 0.45:
					_chain_lightning(e, dmg * 0.5, 3)
			3:
				e.poison_until = e.t + 3.0
				e.poison_dps = e.max_hp * 0.012
			4:
				if rng.randf() < 0.12:
					run["hp"] = minf(float(run["max_hp"]), float(run["hp"]) + 2.0)
			7:
				if rng.randf() < 0.25:
					_aoe_damage(e.global_position, 90.0, dmg * 0.5, col, true, e)
	if has_relic(5) and rng.randf() < 0.20 and is_instance_valid(e):
		_chain_lightning(e, dmg * 0.4, 2)

func _chain_lightning(from_e: Node, dmg: float, hops: int) -> void:
	var cur := from_e
	var visited := {cur.get_instance_id(): true}
	for h in hops:
		var best: Node = null
		var best_d := 190.0
		for e in enemies:
			if not is_instance_valid(e) or e.dead or visited.has(e.get_instance_id()):
				continue
			var d: float = cur.global_position.distance_to(e.global_position)
			if d < best_d:
				best_d = d
				best = e
		if best == null:
			return
		_line_fx(cur.global_position + Vector2(0, -24), best.global_position + Vector2(0, -24), Color(1, 0.85, 0.3))
		visited[best.get_instance_id()] = true
		best.take_hit(dmg, (best.global_position - cur.global_position).normalized())
		_damage_number(best.global_position + Vector2(0, -70), dmg, false, false)
		cur = best

func _aoe_damage(center: Vector2, radius: float, dmg: float, color: Color, silent := false, exclude: Node = null) -> void:
	_ring_fx(center, radius, color)
	for e in enemies.duplicate():
		if not is_instance_valid(e) or e.dead or e == exclude:
			continue
		if center.distance_to(e.global_position) <= radius:
			e.take_hit(dmg, (e.global_position - center).normalized())
			if not silent:
				_damage_number(e.global_position + Vector2(0, -70), dmg, false, false)

func kill_enemy(e: Node) -> void:
	if e.dead:
		return
	e.dead = true
	var pos: Vector2 = e.global_position
	_burst(pos + Vector2(0, -20), FateData.ELEMS[e.fate]["color"], 26 if e.is_boss else 14, 300.0)
	_ring_fx(pos, 60.0 if e.is_boss else 38.0, FateData.ELEMS[e.fate]["color"])
	# 운명 도둑질
	run["last_fate"] = e.fate
	run["stolen_run"] = int(run["stolen_run"]) + 1
	save["stolen"] = int(save["stolen"]) + 1
	save["kills"] = int(save["kills"]) + 1
	run["kills"] = int(run["kills"]) + 1
	mission_add("kills", 1)
	# 게이지/콤보/온도
	var gain := 60.0 if e.is_boss else (22.0 if e.is_elite else 5.5)
	run["gauge"] = minf(100.0, float(run["gauge"]) + gain * float(run["fate_gain"]))
	run["combo"] = int(run["combo"]) + 1
	run["best_combo_run"] = maxi(int(run["best_combo_run"]), int(run["combo"]))
	save["best_combo"] = maxi(int(save["best_combo"]), int(run["combo"]))
	mission_add("combo", int(run["combo"]), true)
	combo_t = float(run["combo_keep"]) * (0.5 if has_relic(33) else 1.0)
	if int(run["combo"]) % 25 == 0:
		notify("%d 콤보" % int(run["combo"]))
	if has_relic(27) and int(run["combo"]) % 30 == 0:
		drum_buff_t = 3.0
		notify("전쟁 북 — 공속 폭발")
	run["temp"] = clampf(float(run["temp"]) + 2.4 * float(run["heat_gain"]), 0.0, 100.0)
	# 드롭
	var ore_gain := 80 if e.is_boss else (22 if e.is_elite else (45 if e.kind == 11 else rng.randi_range(1, 4)))
	ore_gain = int(round(ore_gain * float(run["ore_gain"]) * (1.5 if has_relic(1) else 1.0)))
	_spawn_orb(pos, "ore", ore_gain)
	_spawn_orb(pos + Vector2(14, 6), "xp", e.xp_val)
	if e.is_elite or rng.randf() < 0.05:
		_spawn_orb(pos + Vector2(-14, 6), "heal", 14)
	if e.is_elite or e.is_boss:
		_gain_gear()
		if rng.randf() < (0.5 if e.is_boss else 0.25):
			_gain_skill()
	if e.kind == 10:  # 폭탄 임프 폭발
		_aoe_damage(pos, 110.0, 30.0, Color(1, 0.5, 0.25), true, e)
		if pos.distance_to(player.global_position) < 110.0:
			hurt_player(16.0, null)
	if has_relic(16):
		_aoe_damage(pos, 85.0, float(run["atk"]) * 0.8, Color(1, 0.6, 0.3), true, e)
	if has_relic(12) and int(run["kills"]) % 50 == 0:
		run["hp"] = minf(float(run["max_hp"]), float(run["hp"]) + 25.0)
		notify("피의 제단석 회복 +25")
	if e.is_boss:
		run["boss_kills_run"] = int(run["boss_kills_run"]) + 1
		save["boss_kills"] = int(save["boss_kills"]) + 1
		mission_add("boss", 1)
		var souls := int(round(40.0 * float(run["dm"]) * float(run["soul_gain"]) * (1.4 if has_relic(28) else 1.0)))
		run["souls"] = int(run["souls"]) + souls
		notify("보스 처치 영혼 +%d" % souls, true)
		_gain_relic()
		if e.is_nemesis:
			save["nemesis"] = {}
			notify("숙적을 쓰러뜨렸다", true)
		shake = maxf(shake, 12.0)
		_hitstop(0.09)
	persist()
	e.die_visual()
	enemies.erase(e)
	_update_hud()

func _gain_skill() -> void:
	var idx := rng.randi_range(0, 8)
	var skills: Dictionary = save["skills"]
	skills[str(idx)] = int(skills.get(str(idx), 0)) + 1
	save["skills"] = skills
	var names := ["운명 가속","흡혈 본능","철벽 태세","연속 베기","치명 감각","황금 손","거인 체력","질풍","복제 탄환"]
	notify("스킬서 %s Lv%d" % [names[idx], int(skills[str(idx)])])
	persist()

func _reset_combo(expired: bool) -> void:
	if int(run["combo"]) > 0 and expired:
		run["temp"] = clampf(float(run["temp"]) - 30.0, 0.0, 100.0)
	run["combo"] = 0
	combo_t = 0.0

func hurt_player(raw: float, from_e: Node) -> void:
	if state != "battle" or invuln_t > 0.0 or dash_t > 0.0 or paused_game or overlay_open:
		return
	var dmg := raw * (1.0 - clampf(float(run["defense"]) + (0.15 if has_relic(10) else 0.0), 0.0, 0.7))
	dmg *= (1.0 + int(run["curse"]) * 0.1)
	run["hp"] = float(run["hp"]) - dmg
	invuln_t = 1.3 if has_relic(30) else 0.95
	player_sprite.play("hurt")
	shake = maxf(shake, 7.0)
	play_sfx("hurt")
	vibrate(60)
	_burst(player.global_position + Vector2(0, -24), WARN, 12, 220.0)
	_damage_number(player.global_position + Vector2(0, -84), dmg, false, false, WARN)
	if str(FateData.CLASSES[int(save["cls"])]["id"]) != "sword":
		_reset_combo(false)
	run["temp"] = clampf(float(run["temp"]) - 25.0, 0.0, 100.0)
	if has_relic(15) and from_e != null and is_instance_valid(from_e):
		from_e.take_hit(dmg * 1.5, (from_e.global_position - player.global_position).normalized())
	if float(run["hp"]) <= 0.0:
		if has_relic(34) and not bool(run["last_breath_used"]):
			run["last_breath_used"] = true
			run["hp"] = 1.0
			invuln_t = 3.0
			notify("최후의 숨결", true)
		elif has_relic(0) and not bool(run["revived"]):
			run["revived"] = true
			run["hp"] = float(run["max_hp"]) * 0.4
			invuln_t = 2.0
			save["revives"] = int(save["revives"]) + 1
			persist()
			notify("불사조의 깃털로 부활", true)
			play_sfx("victory")
			_burst(player.global_position, ACCENT, 40, 340.0)
		else:
			_end_run(false, false)
	_update_hud()

# ---------------------------------------------------------------- 연출
func _hitstop(sec: float) -> void:
	Engine.time_scale = 0.05
	hitstop_t = sec

func _burst(pos: Vector2, color: Color, amount: int, speed: float) -> void:
	var p := GPUParticles2D.new()
	p.amount = amount
	p.lifetime = 0.45
	p.one_shot = true
	p.explosiveness = 0.92
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, -1, 0)
	mat.spread = 180.0
	mat.initial_velocity_min = speed * 0.4
	mat.initial_velocity_max = speed
	mat.gravity = Vector3(0, 520, 0)
	mat.scale_min = 2.5
	mat.scale_max = 5.0
	mat.color = color
	p.process_material = mat
	p.global_position = pos
	p.z_index = 60
	fx_root.add_child(p)
	p.emitting = true
	var tw := create_tween()
	tw.tween_interval(0.7)
	tw.tween_callback(p.queue_free)

func _ring_fx(pos: Vector2, radius: float, color: Color) -> void:
	var ring := Line2D.new()
	var pts := PackedVector2Array()
	for i in 33:
		var a := TAU * i / 32.0
		pts.append(Vector2(cos(a), sin(a)) * radius)
	ring.points = pts
	ring.width = 4.0
	ring.default_color = color
	ring.global_position = pos
	ring.z_index = 55
	fx_root.add_child(ring)
	ring.scale = Vector2.ONE * 0.25
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector2.ONE, 0.28)
	tw.tween_property(ring, "modulate:a", 0.0, 0.28)
	tw.chain().tween_callback(ring.queue_free)

func _line_fx(a: Vector2, b: Vector2, color: Color) -> void:
	var line := Line2D.new()
	var mid := (a + b) / 2.0 + Vector2(rng.randf_range(-24, 24), rng.randf_range(-24, 24))
	line.points = PackedVector2Array([a, mid, b])
	line.width = 3.5
	line.default_color = color
	line.z_index = 56
	fx_root.add_child(line)
	var tw := create_tween()
	tw.tween_property(line, "modulate:a", 0.0, 0.18)
	tw.tween_callback(line.queue_free)

func _slash_fx(dir: Vector2, elem: int) -> void:
	var arc := Polygon2D.new()
	var pts := PackedVector2Array([Vector2.ZERO])
	for i in 13:
		var a := dir.angle() - 1.15 + 2.3 * i / 12.0
		pts.append(Vector2(cos(a), sin(a)) * 175.0)
	arc.polygon = pts
	arc.color = Color(FateData.ELEMS[elem]["color"] if elem >= 0 else ACCENT, 0.34)
	arc.global_position = player.global_position + Vector2(0, -18)
	arc.z_index = 54
	fx_root.add_child(arc)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(arc, "modulate:a", 0.0, 0.16)
	tw.tween_property(arc, "scale", Vector2.ONE * 1.12, 0.16)
	tw.chain().tween_callback(arc.queue_free)

func _damage_number(pos: Vector2, dmg: float, crit: bool, weak: bool, color := Color.WHITE) -> void:
	var l := Label.new()
	l.text = str(int(round(dmg))) + (" 약점" if weak else "")
	l.add_theme_font_size_override("font_size", FONT_M if crit else FONT_S)
	l.add_theme_color_override("font_color", ACCENT if crit else color)
	l.add_theme_color_override("font_shadow_color", Color.BLACK)
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.global_position = pos
	l.z_index = 70
	fx_root.add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position:y", pos.y - 52.0, 0.65)
	tw.tween_property(l, "modulate:a", 0.0, 0.65)
	tw.chain().tween_callback(l.queue_free)

# ---------------------------------------------------------------- 오브
func _spawn_orb(pos: Vector2, kind: String, value: int) -> void:
	var node := Polygon2D.new()
	var pts := PackedVector2Array()
	var r := 9.0 if kind != "heal" else 11.0
	for i in 10:
		var a := TAU * i / 10.0
		pts.append(Vector2(cos(a), sin(a)) * r)
	node.polygon = pts
	node.color = {"xp":Color(0.45, 0.9, 1.0), "ore":ACCENT, "heal":Color(0.4, 1.0, 0.55)}[kind]
	node.global_position = pos
	node.z_index = 30
	world.add_child(node)
	orbs.append({"node":node,"kind":kind,"value":value,"t":0.0})

func _update_orbs(dt: float) -> void:
	for o in orbs.duplicate():
		var node: Node2D = o["node"]
		if not is_instance_valid(node):
			orbs.erase(o)
			continue
		o["t"] = float(o["t"]) + dt
		var d := player.global_position.distance_to(node.global_position)
		if d < 170.0:
			node.global_position = node.global_position.move_toward(player.global_position + Vector2(0, -16), 520.0 * dt)
		if d < 34.0:
			_collect_orb(o)
			node.queue_free()
			orbs.erase(o)
		elif float(o["t"]) > 12.0:
			node.queue_free()
			orbs.erase(o)

func _collect_orb(o: Dictionary) -> void:
	match o["kind"]:
		"ore":
			run["ore"] = int(run["ore"]) + int(o["value"])
			mission_add("ore", int(o["value"]))
		"xp":
			_gain_xp(int(o["value"]))
		"heal":
			run["hp"] = minf(float(run["max_hp"]), float(run["hp"]) + float(o["value"]))
	play_sfx("pickup", -10.0)

func _gain_xp(v: int) -> void:
	run["xp"] = int(run["xp"]) + int(round(v * float(run["xp_gain"]) * (1.4 if has_relic(22) else 1.0)))
	while int(run["xp"]) >= int(run["xp_next"]):
		run["xp"] = int(run["xp"]) - int(run["xp_next"])
		run["level"] = int(run["level"]) + 1
		run["xp_next"] = int(floor(int(run["xp_next"]) * 1.45 + 4))
		pending_levelups += 1
	if pending_levelups > 0 and not overlay_open and state == "battle":
		_show_levelup()

func _show_levelup() -> void:
	if pending_levelups <= 0:
		return
	pending_levelups -= 1
	paused_game = true
	var picks: Array = []
	while picks.size() < 3:
		var i := rng.randi_range(0, 15)
		if not picks.has(i):
			picks.append(i)
	var opts: Array = []
	for i in picks:
		opts.append(FateData.PASSIVES[i])
	_show_choice("레벨 %d" % int(run["level"]), "강화 하나를 골라라.", opts,
		func(sel: int) -> void:
			_apply_passive(int(picks[sel]))
			paused_game = false
			if pending_levelups > 0:
				_show_levelup())

func _apply_passive(i: int) -> void:
	match i:
		0: run["atk"] = float(run["atk"]) * 1.12
		1:
			run["max_hp"] = float(run["max_hp"]) + 25
			run["hp"] = float(run["hp"]) + 25
		2: run["speed"] = float(run["speed"]) * 1.10
		3: run["atkspd"] = float(run["atkspd"]) * 1.12
		4: run["crit"] = float(run["crit"]) + 0.10
		5: run["lifesteal"] = float(run["lifesteal"]) + 0.02
		6: run["fate_gain"] = float(run["fate_gain"]) * 1.30
		7: run["proj"] = int(run["proj"]) + 1
		8: run["defense"] = float(run["defense"]) + 0.10
		9: run["xp_gain"] = float(run["xp_gain"]) * 1.25
		10: run["ore_gain"] = float(run["ore_gain"]) * 1.40
		11: run["dash_cd_max"] = float(run["dash_cd_max"]) * 0.75
		12: run["combo_keep"] = float(run["combo_keep"]) + 2.0
		13: run["regen"] = float(run["regen"]) + 0.6
		14: run["weak_mult"] = float(run["weak_mult"]) * 1.25
		15: run["heat_gain"] = float(run["heat_gain"]) * 1.20
	notify(FateData.PASSIVES[i])
	play_sfx("forge")

# ---------------------------------------------------------------- 보스 패턴
func on_boss_telegraph(e: Node, pat: String) -> void:
	var names := {"charge":"돌진 예고","radial":"탄막 예고","summon":"소환 예고","wave":"격노 파동 예고"}
	notify("%s — %s" % [e.display_name, names.get(pat, pat)], true)
	_ring_fx(e.global_position, 90.0, WARN)
	play_sfx("boss", -6.0)

func on_boss_enrage(e: Node) -> void:
	notify("%s 광폭화" % e.display_name, true)
	_burst(e.global_position, WARN, 40, 380.0)
	shake = maxf(shake, 10.0)
	play_sfx("boss")

func boss_radial(e: Node) -> void:
	var count := 18 if e.enraged else 14
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.05, 0.05)
		_spawn_projectile(e.global_position + Vector2(0, -30), Vector2(cos(a), sin(a)) * 230.0,
			14.0 * float(run["dm"]), -1, false, false, WARN)

func boss_summon(e: Node) -> void:
	for i in 4:
		var a := TAU * i / 4.0
		spawn_enemy(rng.randi_range(0, 5), e.global_position + Vector2(cos(a), sin(a)) * 130.0)

func boss_wave(e: Node) -> void:
	_ring_fx(e.global_position, 200.0, WARN)
	_burst(e.global_position, WARN, 30, 320.0)
	shake = maxf(shake, 9.0)
	if e.global_position.distance_to(player.global_position) <= 200.0:
		hurt_player(e.atk * 0.8, e)

# ---------------------------------------------------------------- 웨이브 종료/이벤트
func _wave_cleared() -> void:
	var wave := int(run["wave"])
	if bonus_wave:
		bonus_wave = false
		notify("보너스 웨이브 완료")
		_next_wave()
		return
	var souls := int(round((6 + wave * 2) * float(run["dm"]) * float(run["soul_gain"]) * (1.4 if has_relic(28) else 1.0)))
	run["souls"] = int(run["souls"]) + souls
	var heal := 8.0
	if str(FateData.CLASSES[int(save["cls"])]["id"]) == "priest":
		heal += 8.0
	if has_relic(17):
		heal += 15.0
	run["hp"] = minf(float(run["max_hp"]), float(run["hp"]) + heal)
	notify("웨이브 %d 클리어 영혼 +%d" % [wave, souls])
	play_sfx("victory", -4.0)
	if wave >= 10:
		_end_run(true, false)
		return
	if wave % 2 == 0:
		_show_event()
	else:
		_next_wave()

func _next_wave() -> void:
	_start_wave(int(run["wave"]) + 1)

func _gain_relic() -> void:
	var owned: Array = run["relics"]
	var pool: Array = []
	for i in FateData.RELICS.size():
		if not owned.has(i):
			pool.append(i)
	if pool.is_empty():
		run["ore"] = int(run["ore"]) + 50
		notify("유물 대신 광석 +50")
		return
	var idx: int = pool[rng.randi_range(0, pool.size() - 1)]
	owned.append(idx)
	run["relics"] = owned
	save["codex_r"][str(idx)] = 1
	persist()
	match idx:
		9: run["rerolls"] = int(run["rerolls"]) + 2
		14:
			run["summons"] = int(run["summons"]) + 1
			_refresh_summons()
		19: run["proj"] = int(run["proj"]) + 1
		20:
			run["max_hp"] = float(run["max_hp"]) + 40
			run["hp"] = float(run["hp"]) + 40
		35:
			run["max_hp"] = float(run["max_hp"]) * 1.10
			run["hp"] = float(run["hp"]) * 1.10
	notify("유물 획득 %s" % FateData.RELICS[idx]["name"], true)
	play_sfx("jackpot", -4.0)

func _show_event() -> void:
	paused_game = true
	save["events"] = int(save["events"]) + 1
	persist()
	var idx := rng.randi_range(0, FateData.EVENTS.size() - 1)
	if has_relic(29) and rng.randf() < 0.35:
		idx = 5
	var ev: Dictionary = FateData.EVENTS[idx]
	var opts: Array = ev["opts"].duplicate()
	_show_choice(ev["name"], ev["desc"], opts, func(sel: int) -> void:
		_apply_event(idx, sel)
		paused_game = false
		if not bonus_wave and state == "battle":
			_next_wave())

func _apply_event(idx: int, sel: int) -> void:
	var price_mult := 0.7 if has_relic(26) else 1.0
	match idx:
		0:
			if sel == 0 and int(run["ore"]) >= int(30 * price_mult):
				run["ore"] = int(run["ore"]) - int(30 * price_mult)
				_gain_relic()
			elif sel == 1 and int(run["ore"]) >= int(15 * price_mult):
				run["ore"] = int(run["ore"]) - int(15 * price_mult)
				run["hp"] = minf(float(run["max_hp"]), float(run["hp"]) + 40)
		1:
			if sel == 0:
				run["hp"] = maxf(1.0, float(run["hp"]) * 0.75)
				run["atk"] = float(run["atk"]) * 1.20
			elif sel == 1 and int(run["souls"]) >= 20:
				run["souls"] = int(run["souls"]) - 20
				_gain_relic()
		2:
			if sel == 0:
				if rng.randf() < 0.6:
					run["atk"] = float(run["atk"]) * 1.15
					notify("공격 +15%")
				else:
					run["curse"] = int(run["curse"]) + 1
					notify("저주 +1")
			elif sel == 1:
				var lore: Array = save["lore"]
				var pool: Array = []
				for i in FateData.LORE.size():
					if not lore.has(i):
						pool.append(i)
				if pool.size() > 0:
					var li: int = pool[rng.randi_range(0, pool.size() - 1)]
					lore.append(li)
					save["lore"] = lore
					persist()
					notify("이야기 기록: %s" % FateData.LORE[li])
		3:
			if sel == rng.randi_range(0, 2) or (has_relic(25) and rng.randf() < 0.5):
				_gain_relic()
			else:
				run["curse"] = int(run["curse"]) + 1
				notify("틀렸다. 저주 +1")
		4:
			if sel == 0:
				run["hp"] = run["max_hp"]
			else:
				run["next_buff"] = 1.30
				run["buff_until_wave"] = int(run["wave"]) + 1
				notify("다음 웨이브 공격 +30%")
		5:
			if sel == 0:
				run["ore"] = int(run["ore"]) + 30
				bonus_wave = true
				spawn_queue.clear()
				for i in 8:
					spawn_queue.append(11)
				spawn_t = 0.3
				wave_clearing = false
				notify("황금 슬라임 무리", true)
		6:
			if sel == 0:
				if rng.randf() < 0.5:
					_gain_relic()
				else:
					run["curse"] = int(run["curse"]) + 1
					notify("저주 +1")
			else:
				run["ore"] = int(run["ore"]) + 25
		7:
			if sel == 0 and int(run["ore"]) >= int(20 * price_mult):
				var w: Dictionary = run["weapon"]
				if not w.is_empty() and int(w["grade"]) < 5:
					run["ore"] = int(run["ore"]) - int(20 * price_mult)
					w["grade"] = int(w["grade"]) + 1
					run["weapon"] = w
					notify("무기 등급 상승 %s" % FateData.GRADES[int(w["grade"])]["name"], true)
			elif sel == 1 and int(run["ore"]) >= int(10 * price_mult):
				run["ore"] = int(run["ore"]) - int(10 * price_mult)
				run["rerolls"] = int(run["rerolls"]) + 2
		8:
			if sel == 0:
				var r := rng.randf()
				if r < 0.30: _gain_relic()
				elif r < 0.55:
					run["ore"] = int(run["ore"]) + 60
					notify("광석 +60")
				elif r < 0.75:
					run["gauge"] = 100.0
					notify("게이지 충전")
				elif r < 0.90:
					run["hp"] = minf(float(run["max_hp"]), float(run["hp"]) + 50)
				else:
					run["curse"] = int(run["curse"]) + 1
					notify("저주 +1")
		9:
			if sel == 0:
				run["gauge"] = 100.0
				notify("게이지 충전")
			else:
				run["ore"] = int(run["ore"]) + 35
	_update_hud()

# ---------------------------------------------------------------- 선택 오버레이 (하나씩)
func _show_choice(title: String, desc: String, opts: Array, cb: Callable) -> void:
	for c in overlay.get_children():
		c.queue_free()
	overlay.visible = true
	overlay_open = true
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.05, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel := _panel()
	panel.custom_minimum_size = Vector2(330, 0)
	center.add_child(panel)
	var v := _vbox(12)
	panel.add_child(v)
	v.add_child(_label(title, FONT_L, ACCENT))
	v.add_child(_label(desc, FONT_S, MUTED))
	for i in opts.size():
		var b := _btn(str(opts[i]), i == 0)
		b.pressed.connect(func() -> void:
			overlay.visible = false
			overlay_open = false
			play_sfx("stop", -6.0)
			cb.call(i))
		v.add_child(b)

# ---------------------------------------------------------------- 슬롯 주조 (진짜 타이밍 판정)
var forge := {}
var forge_labels: Array = []
var forge_target_labels: Array = []
var forge_result_label: Label
var forge_stop_btn: Button
var forge_reroll_btn: Button
var forge_done_btn: Button
var forge_info_label: Label

func _try_forge() -> void:
	if state != "battle" or overlay_open or float(run["gauge"]) < 100.0:
		return
	run["gauge"] = 0.0
	run["forges_run"] = int(run["forges_run"]) + 1
	save["forges"] = int(save["forges"]) + 1
	mission_add("forges", 1)
	persist()
	paused_game = true
	var targets := [rng.randi_range(0, 7), rng.randi_range(0, 7), rng.randi_range(0, 7)]
	if str(FateData.CLASSES[int(save["cls"])]["id"]) == "priest":
		targets[1] = 4
	forge = {"idx":[rng.randi_range(0, 7), rng.randi_range(0, 7), rng.randi_range(0, 7)],
		"targets":targets,"stopped":[false, false, false],"perfect":[false, false, false],
		"timers":[0.0, 0.0, 0.0],"intervals":[0.095, 0.117, 0.139],"done":false,"stolen_applied":false}
	_build_forge_ui()
	_update_forge_ui()
	play_sfx("forge")

func _build_forge_ui() -> void:
	for c in overlay.get_children():
		c.queue_free()
	overlay.visible = true
	overlay_open = true
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.05, 0.86)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel := _panel()
	panel.custom_minimum_size = Vector2(342, 0)
	center.add_child(panel)
	var v := _vbox(12)
	panel.add_child(v)
	v.add_child(_label("운명 주조", FONT_L, ACCENT))
	forge_info_label = _label("", FONT_S, MUTED)
	v.add_child(forge_info_label)
	var row := _hbox(8)
	forge_labels.clear()
	forge_target_labels.clear()
	var reel_names := ["모양", "속성", "운명"]
	for i in 3:
		var col := _vbox(6)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(_label(reel_names[i], FONT_S, MUTED))
		var cell := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.14, 0.13, 0.22)
		sb.corner_radius_top_left = 14; sb.corner_radius_top_right = 14
		sb.corner_radius_bottom_left = 14; sb.corner_radius_bottom_right = 14
		sb.border_color = ACCENT
		sb.set_border_width_all(3)
		sb.content_margin_top = 16; sb.content_margin_bottom = 16
		cell.add_theme_stylebox_override("panel", sb)
		var l := _label("-", FONT_M, TEXT)
		cell.add_child(l)
		col.add_child(cell)
		var tl := _label("", FONT_S, ACCENT)
		col.add_child(tl)
		forge_labels.append(l)
		forge_target_labels.append(tl)
		row.add_child(col)
	v.add_child(row)
	forge_result_label = _label("목표 칸에 올 때 멈춰라", FONT_M, TEXT)
	v.add_child(forge_result_label)
	forge_stop_btn = _btn("멈추기", true)
	forge_stop_btn.pressed.connect(_forge_stop)
	v.add_child(forge_stop_btn)
	forge_reroll_btn = _btn("다시 돌리기", false, true)
	forge_reroll_btn.pressed.connect(_forge_reroll)
	v.add_child(forge_reroll_btn)
	forge_done_btn = _btn("이 무기로 싸우기", true)
	forge_done_btn.visible = false
	forge_done_btn.pressed.connect(func() -> void:
		overlay.visible = false
		overlay_open = false
		paused_game = false
		_update_hud())
	v.add_child(forge_done_btn)

func _reel_name(reel: int, idx: int) -> String:
	match reel:
		0: return FateData.SHAPES[idx]["name"]
		1: return FateData.ELEMS[idx]["name"]
		_: return FateData.FATES[idx]["name"]

func _update_forge_ui() -> void:
	if forge.is_empty():
		return
	for i in 3:
		var l: Label = forge_labels[i]
		l.text = _reel_name(i, int(forge["idx"][i]))
		if bool(forge["stopped"][i]):
			l.add_theme_color_override("font_color", ACCENT if bool(forge["perfect"][i]) else TEXT)
			forge_target_labels[i].text = "PERFECT" if bool(forge["perfect"][i]) else "고정됨"
		else:
			l.add_theme_color_override("font_color", TEXT)
			forge_target_labels[i].text = "목표 %s" % _reel_name(i, int(forge["targets"][i]))
	forge_info_label.text = "온도 %d도 · 다시 돌리기 %d회%s" % [int(run["temp"]), int(run["rerolls"]),
		" · 훔친 운명 %s" % FateData.FATES[int(run["last_fate"])]["name"] if int(run["last_fate"]) >= 0 else ""]
	forge_reroll_btn.disabled = int(run["rerolls"]) <= 0 or bool(forge["done"]) or not (bool(forge["stopped"][0]) or bool(forge["stopped"][1]))

func _forge_process(delta: float) -> void:
	if not overlay_open or forge.is_empty() or bool(forge.get("done", true)):
		return
	var changed := false
	for i in 3:
		if bool(forge["stopped"][i]):
			continue
		forge["timers"][i] = float(forge["timers"][i]) + delta
		while float(forge["timers"][i]) >= float(forge["intervals"][i]):
			forge["timers"][i] = float(forge["timers"][i]) - float(forge["intervals"][i])
			forge["idx"][i] = (int(forge["idx"][i]) + 1) % 8
			changed = true
	if changed:
		_update_forge_ui()

func _forge_stop() -> void:
	if forge.is_empty() or bool(forge["done"]):
		return
	for i in 3:
		if not bool(forge["stopped"][i]):
			forge["stopped"][i] = true
			# 진짜 타이밍 판정: 목표 칸 정확히 = PERFECT.
			# 온도 70 이상 또는 황금 망치 또는 릴 각인 3 이상이면 옆 칸도 PERFECT.
			var dist := absi(int(forge["idx"][i]) - int(forge["targets"][i]))
			dist = mini(dist, 8 - dist)
			var wide := float(run["temp"]) >= 70.0 or has_relic(8) or int(save["reel_eng"][i]) >= 3
			forge["perfect"][i] = dist == 0 or (dist == 1 and wide)
			play_sfx("stop")
			vibrate(30)
			# 운명 도둑질: 50% 확률로 훔친 운명이 운명 릴에 깃든다
			if i == 2 and int(run["last_fate"]) >= 0 and rng.randf() < 0.5:
				forge["idx"][i] = int(run["last_fate"])
				forge["stolen_applied"] = true
			_update_forge_ui()
			if i == 2:
				_forge_resolve()
			return

func _forge_reroll() -> void:
	if forge.is_empty() or bool(forge["done"]) or int(run["rerolls"]) <= 0:
		return
	run["rerolls"] = int(run["rerolls"]) - 1
	forge["stopped"] = [false, false, false]
	forge["perfect"] = [false, false, false]
	forge["idx"] = [rng.randi_range(0, 7), rng.randi_range(0, 7), rng.randi_range(0, 7)]
	forge_result_label.text = "다시 돌린다"
	_update_forge_ui()
	play_sfx("forge")

func _forge_resolve() -> void:
	forge["done"] = true
	var shape := int(forge["idx"][0])
	var elem := int(forge["idx"][1])
	var fate := int(forge["idx"][2])
	var perfects := 0
	for p in forge["perfect"]:
		if p:
			perfects += 1
	var bonus_chance := 0.25 + float(run["temp"]) / 100.0 * 0.30 + meta_lv(7) * 0.04
	var grade := perfects + (1 if rng.randf() < bonus_chance else 0)
	var jackpot := perfects == 3
	if jackpot:
		grade = maxi(grade, 4)
		run["ore"] = int(run["ore"]) + 60
		save["jackpots"] = int(save["jackpots"]) + 1
	if has_relic(8) and rng.randf() < 0.25:
		grade += 1
	if fate == 5:
		grade += 1
	grade = clampi(grade, 0, 5)
	save["best_grade"] = maxi(int(save["best_grade"]), grade)
	# 도감
	var key := "%d_%d" % [shape, elem]
	var codex_w: Dictionary = save["codex_w"]
	codex_w[key] = maxi(int(codex_w.get(key, -1)), grade)
	save["codex_w"] = codex_w
	# 합성/교체/신규
	var weapons: Dictionary = run["weapons"]
	var result_text := ""
	var weapon: Dictionary
	if weapons.has(key):
		var old: Dictionary = weapons[key]
		if int(old["grade"]) >= grade:
			old["synth"] = int(old["synth"]) + 1
			if int(old["synth"]) >= 3:
				old["awakened"] = true
			weapon = old
			result_text = "합성 Lv%d%s" % [int(old["synth"]), " · 각성" if bool(old["awakened"]) else ""]
		else:
			weapon = {"shape":shape,"elem":elem,"fate":fate,"grade":grade,
				"synth":int(old["synth"]),"awakened":int(old["synth"]) >= 3}
			result_text = "등급 교체 · 합성 승계"
	else:
		weapon = {"shape":shape,"elem":elem,"fate":fate,"grade":grade,"synth":0,"awakened":false}
		result_text = "새 무기"
	weapons[key] = weapon
	run["weapons"] = weapons
	run["weapon"] = weapon
	# 운명 부가 효과
	match fate:
		2: run["hp"] = minf(float(run["max_hp"]), float(run["hp"]) + 30)
		3: run["ore"] = int(run["ore"]) + 40
		4:
			run["curse"] = int(run["curse"]) + 1
			result_text += " · 저주 +1"
	var stolen_note := " · 훔친 운명이 깃들었다" if bool(forge["stolen_applied"]) else ""
	forge_result_label.text = "%s %s\n%s · %s%s" % [FateData.GRADES[grade]["name"],
		FateData.weapon_name(shape, elem), FateData.FATES[fate]["name"], result_text, stolen_note]
	forge_result_label.add_theme_color_override("font_color", FateData.GRADES[grade]["color"])
	forge_stop_btn.visible = false
	forge_reroll_btn.visible = false
	forge_done_btn.visible = true
	_update_forge_ui()
	persist()
	if jackpot:
		notify("잭팟 광석 +60", true)
		play_sfx("jackpot")
		vibrate(160)
		_burst(player.global_position + Vector2(0, -40), ACCENT, 60, 420.0)
	elif grade >= 4:
		notify("%s 등급 상승" % FateData.GRADES[grade]["name"], true)
		play_sfx("victory")
	else:
		play_sfx("forge")
	_check_achievements()
	_update_hud()

# ---------------------------------------------------------------- 런 종료/결과
func _end_run(won: bool, gave_up: bool) -> void:
	if state != "battle":
		return
	state = "result"
	paused_game = false
	overlay.visible = false
	overlay_open = false
	Engine.time_scale = 1.0
	var w: Dictionary = run["weapon"]
	if won:
		save["wins"] = int(save["wins"]) + 1
		save["nemesis"] = {}
		if int(save["depth"]) >= int(save["max_depth"]) and int(save["max_depth"]) < 10:
			save["max_depth"] = int(save["max_depth"]) + 1
		play_sfx("victory")
	elif not gave_up and not w.is_empty():
		save["nemesis"] = {"name":"%s %s" % [FateData.GRADES[int(w["grade"])]["name"],
			FateData.weapon_name(int(w["shape"]), int(w["elem"]))], "grade":int(w["grade"])}
	save["souls"] = int(save["souls"]) + int(run["souls"])
	save["ore"] = int(save["ore"]) + int(run["ore"])
	save["soul_total"] = int(save["soul_total"]) + int(run["souls"])
	save["ore_total"] = int(save["ore_total"]) + int(run["ore"])
	persist()
	_check_achievements()
	hud.visible = false
	player.visible = false
	for e in enemies:
		if is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	_clear_screen()
	_screen_bg(false)
	var m := _margin_box()
	var v := _vbox(14)
	m.add_child(v)
	v.add_child(_spacer(170))
	v.add_child(_label("정복" if won else ("귀환" if gave_up else "사망"), FONT_L, ACCENT if won else WARN))
	v.add_child(_label("웨이브 %d · 처치 %d · 최고 콤보 %d" % [int(run["wave"]), int(run["kills"]), int(run["best_combo_run"])], FONT_M))
	v.add_child(_label("주조 %d회 · 훔친 운명 %d · 시간 %d초" % [int(run["forges_run"]), int(run["stolen_run"]), int(run["time"])], FONT_M))
	v.add_child(_label("영혼 +%d   광석 +%d" % [int(run["souls"]), int(run["ore"])], FONT_M, ACCENT))
	if not won and not gave_up and not w.is_empty():
		v.add_child(_label("최종 무기가 숙적이 되어\n다음 런 5웨이브에 돌아온다", FONT_S, WARN))
	if won:
		v.add_child(_label("다음 심연 깊이가 열렸다", FONT_S, MUTED))
	v.add_child(_spacer(40))
	var again := _btn("다시 출정하기", true)
	again.pressed.connect(func() -> void: start_run())
	v.add_child(again)
	var hub := _btn("대장간으로", false, true)
	hub.pressed.connect(_show_hub)
	v.add_child(hub)

func _check_achievements() -> void:
	var conds := [
		int(save["runs"]) >= 1, int(save["best_wave"]) >= 5, int(save["boss_kills"]) >= 1,
		int(save["kills"]) >= 500, int(save["best_grade"]) >= 4, int(save["best_grade"]) >= 5,
		int(save["best_combo"]) >= 100, (save["codex_w"] as Dictionary).size() >= 20,
		int(save["ore_total"]) >= 1000, int(save["revives"]) >= 1, int(save["wins"]) >= 1,
		int(save["stolen"]) >= 100, int(save["jackpots"]) >= 5, int(save["forges"]) >= 50,
		int(save["events"]) >= 20, int(save["soul_total"]) >= 500]
	var ach: Dictionary = save["ach"]
	for i in conds.size():
		if conds[i] and not ach.has(str(i)):
			ach[str(i)] = 1
			save["gems"] = int(save["gems"]) + 5
			notify("업적 달성 %s 보석 +5" % FateData.ACH[i]["name"], true)
	save["ach"] = ach
	persist()

# ---------------------------------------------------------------- 스크린샷 모드
func _setup_shot() -> void:
	if shot_mode == "autotest":
		_autotest()
		return
	# 검증용 결정적 상태 구성 후 캡처
	match shot_mode:
		"title":
			pass
		"hub":
			_show_hub()
		"battle", "forge", "result":
			start_run()
			# 전투 장면: 무기 지급 + 적 배치
			run["weapon"] = {"shape":2,"elem":0,"fate":1,"grade":3,"synth":1,"awakened":false}
			run["gauge"] = 100.0
			run["combo"] = 17
			combo_t = 3.0
			run["best_combo_run"] = 17
			run["temp"] = 64.0
			for i in 7:
				var a := TAU * i / 7.0
				spawn_enemy(i % 6, player.global_position + Vector2(cos(a), sin(a)) * rng.randf_range(190.0, 300.0), i == 0)
			_update_hud()
			if shot_mode == "forge":
				_try_forge()
			elif shot_mode == "result":
				run["wave"] = 10
				run["kills"] = 148
				run["souls"] = 212
				run["ore"] = 340
				_end_run(true, false)
	_take_shot()

func _take_shot() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(0.6).timeout
	var img := get_viewport().get_texture().get_image()
	var path := shot_path if shot_path != "" else "user://shot_%s.png" % shot_mode
	img.save_png(path)
	print("SHOT_SAVED ", path, " ", img.get_size())
	get_tree().quit()

func _process(delta: float) -> void:
	_forge_process(delta)

# ---------------------------------------------------------------- 자동 플레이 검증
func _autotest() -> void:
	start_run()
	var frames := 0
	var forges_done := 0
	Engine.time_scale = 2.0
	var boss_shot := false
	while frames < 60 * 300 and state == "battle":
		await get_tree().physics_frame
		frames += 1
		if overlay_open:
			if not forge.is_empty() and not bool(forge.get("done", true)):
				# 목표 칸에 정확히 멈추는 숙련 플레이 흉내
				for i in 3:
					if not bool(forge["stopped"][i]):
						forge["idx"][i] = forge["targets"][i]
						_forge_stop()
				forges_done += 1
				forge_done_btn.emit_signal("pressed")
			else:
				# 선택 오버레이: 첫 버튼 선택
				var btns: Array = []
				_collect_buttons(overlay, btns)
				if btns.size() > 0:
					btns[0].emit_signal("pressed")
			continue
		if float(run["gauge"]) >= 100.0:
			_try_forge()
			continue
		var t := _nearest_enemy(9999.0)
		if t:
			var d: Vector2 = t.global_position - player.global_position
			if d.length() > 170.0:
				joy_vec = d.normalized()
			elif d.length() < 110.0:
				joy_vec = -d.normalized()
			else:
				joy_vec = Vector2(-d.normalized().y, d.normalized().x)
		else:
			joy_vec = Vector2.ZERO
		if dash_cd <= 0.0 and frames % 300 == 0:
			_try_dash()
		if not boss_shot and int(run["wave"]) >= 5:
			boss_shot = true
			await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(OS.get_environment("HOME") + "/workspace/your_files/fate-engine/screenshots-v3/boss-play.png")
			print("BOSS_SHOT wave=", run["wave"], " kills=", run["kills"])
		if frames % 600 == 0:
			print("AUTOTEST_PROGRESS t=%.0f wave=%d kills=%d hp=%.0f enemies=%d queue=%d gauge=%.0f" % [float(run["time"]), int(run["wave"]), int(run["kills"]), float(run["hp"]), enemies.size(), spawn_queue.size(), float(run["gauge"])])
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(OS.get_environment("HOME") + "/workspace/your_files/fate-engine/screenshots-v3/play-end.png")
	print("AUTOTEST state=%s wave=%d kills=%d hp=%.0f/%.0f gauge=%.0f forges=%d weapon=%s time=%.1f combo_best=%d relics=%d" % [
		state, int(run["wave"]), int(run["kills"]), float(run["hp"]), float(run["max_hp"]),
		float(run["gauge"]), forges_done, str(run["weapon"]), float(run["time"]),
		int(run["best_combo_run"]), (run["relics"] as Array).size()])
	get_tree().quit()

func _collect_buttons(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c is Button and c.visible:
			out.append(c)
		_collect_buttons(c, out)
