extends SceneTree
## 밸런스 시뮬레이션: design-spec 공식 기반 확률 모델 (실제 전투의 근사)
## 실행: godot --headless --path . -s res://scripts/sim.gd
var rng := RandomNumberGenerator.new()

func _init() -> void:
	rng.seed = 20261222
	print("=== 운명의 주조장 밸런스 시뮬레이션 (조건당 1000판) ===")
	print("모델: 웨이브 적 체력합/플레이어 DPS + 스폰 하한, 주조 등급은 타이밍 성공률 기반, 피격은 접촉률 근사")
	_run_condition(1, 0, 0.45)
	_run_condition(1, 3, 0.45)
	_run_condition(3, 3, 0.45)
	_run_condition(5, 6, 0.45)
	_run_condition(1, 0, 0.25)
	_run_condition(1, 0, 0.70)
	_forge_distribution()
	quit()

func _forge_grade(temp: float, perfect_p: float) -> int:
	var perfects := 0
	for i in 3:
		if rng.randf() < perfect_p:
			perfects += 1
	var grade := perfects + (1 if rng.randf() < 0.25 + temp / 100.0 * 0.30 else 0)
	if perfects == 3:
		grade = maxi(grade, 4)
	return clampi(grade, 0, 5)

func _run_condition(depth: int, meta: int, skill: float) -> void:
	var wins := 0
	var times: Array = []
	var death_waves := {}
	var grades: Array = []
	var first_forge_times: Array = []
	for run_i in 1000:
		var dm := 1.0 + (depth - 1) * 0.16
		var max_hp := 115.0 + meta * 10.0
		var hp := max_hp
		var atk := 16.0 * (1.0 + meta * 0.05)
		var weapon_mult := 1.0
		var best_grade := 0
		var gauge := 50.0
		var temp := 20.0
		var total_time := 0.0
		var alive := true
		var synth := 0
		for wave in range(1, 11):
			var count := 8 + wave * 3
			var pool := mini(12, 4 + wave)
			var total_hp := 0.0
			var avg_atk := 0.0
			for i in count:
				var e: Dictionary = FateData.ENEMIES[rng.randi_range(0, pool - 1)]
				var elite := rng.randf() < 0.07 + wave * 0.008
				total_hp += float(e["hp"]) * (1.0 + wave * 0.17) * dm * (6.0 if elite else 1.0)
				avg_atk += float(e["atk"]) * (1.0 + wave * 0.085) * dm
			avg_atk /= count
			if wave == 5 or wave == 10:
				var boss: Dictionary = FateData.BOSSES[(depth - 1) % 4 if wave == 5 else (depth + 1) % 4]
				total_hp += float(boss["hp"]) * 0.70 * dm * (1.0 + wave * 0.08)
			# DPS: 무기 배율 + 약점/치명 기대값 + 레벨업 성장 근사
			var dps := atk * weapon_mult * 1.18 * (1.0 + wave * 0.045) / 0.45 * 1.35  # 공격주기 0.45초 + 부채꼴/관통 다중타격
			var kill_time := total_hp / dps
			var spawn_time := count * maxf(0.25, 0.80 - wave * 0.05) * 0.8
			var wave_time := maxf(kill_time, spawn_time) + 1.5
			total_time += wave_time
			# 피격: 동시 적 수와 회피 실패율 근사 (보스 웨이브 가중)
			var contact := 0.042 + wave * 0.005 + (0.05 if wave == 5 or wave == 10 else 0.0)
			var dmg := avg_atk * contact * wave_time * rng.randf_range(0.6, 1.5)
			dmg *= (1.0 - meta * 0.03)
			hp -= dmg
			# 처치 보상: 게이지/온도/주조
			gauge += count * 5.5
			temp = clampf(temp + count * 1.2 - wave_time * 1.4, 0.0, 100.0)
			if wave == 1:
				first_forge_times.append(wave_time * 10.0 / count)  # 시작 50 + 10처치로 첫 주조
			while gauge >= 100.0:
				gauge -= 100.0
				var grade := _forge_grade(temp, skill)
				best_grade = maxi(best_grade, grade)
				var shape: Dictionary = FateData.SHAPES[rng.randi_range(0, 7)]
				var fate: Dictionary = FateData.FATES[rng.randi_range(0, 7)]
				if rng.randf() < 0.35:
					synth += 1
				var new_mult: float = float(shape["dmg"]) * float(FateData.GRADES[grade]["mult"]) * float(fate["mult"]) * (1.0 + synth * 0.35)
				weapon_mult = maxf(weapon_mult, new_mult)
			hp = minf(max_hp, hp + 8.0 + wave_time * 0.35)
			if hp <= 0.0:
				alive = false
				death_waves[wave] = int(death_waves.get(wave, 0)) + 1
				break
		grades.append(best_grade)
		if alive:
			wins += 1
			times.append(total_time)
	var avg_time := 0.0
	for t in times:
		avg_time += t
	if times.size() > 0:
		avg_time /= times.size()
	var avg_grade := 0.0
	for g in grades:
		avg_grade += g
	avg_grade /= grades.size()
	var avg_ff := 0.0
	for t in first_forge_times:
		avg_ff += t
	if first_forge_times.size() > 0:
		avg_ff /= first_forge_times.size()
	print("깊이%d 메타%d 타이밍성공%.0f%%: 정복률 %.1f%% 정복평균 %.0f초 평균최고등급 %.2f 첫주조평균 %.1f초 사망웨이브 %s" % [
		depth, meta, skill * 100, wins / 10.0, avg_time, avg_grade, avg_ff, str(death_waves)])

func _forge_distribution() -> void:
	for temp in [0.0, 50.0, 100.0]:
		var counts := [0, 0, 0, 0, 0, 0]
		var jackpots := 0
		for i in 10000:
			var perfects := 0
			for r in 3:
				if rng.randf() < 0.45:
					perfects += 1
			if perfects == 3:
				jackpots += 1
			var grade := perfects + (1 if rng.randf() < 0.25 + temp / 100.0 * 0.30 else 0)
			if perfects == 3:
				grade = maxi(grade, 4)
			if rng.randi_range(0, 7) == 5:
				grade += 1  # 각성 운명
			counts[clampi(grade, 0, 5)] += 1
		print("주조 등급 분포 온도%d (타이밍성공 45%%, 10000회): 일반%d 고급%d 희귀%d 영웅%d 전설%d 신화%d 잭팟 %.1f%%" % [
			int(temp), counts[0], counts[1], counts[2], counts[3], counts[4], counts[5], jackpots / 100.0])
