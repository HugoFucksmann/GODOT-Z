class_name Sfx
extends Node
## Sonido procedural completo + ambiente día/noche y carga opcional de audios en res://assets/audio/.

const RATE := 22050
const _MIN_CD_MS := {
	"shot": 45, "shotgun": 70, "rifle": 55, "turret": 60, "bow": 60,
	"silenced": 45, "melee": 75, "hit": 110, "trap": 120, "blip": 120,
	"click": 40, "dodge": 120, "groan": 800,
}
const _PRIORITY_KINDS := {
	"boss": 4, "wave": 4, "death": 4, "break": 3, "recruit": 3,
	"upgrade": 2, "craft": 2, "trade": 2, "build": 2, "heal": 2, "loot": 2,
	"blip": 2, "click": 2,
	"shotgun": 1, "rifle": 1, "turret": 1, "shot": 1, "bow": 1, "silenced": 1,
	"melee": 1, "dodge": 1, "trap": 1, "hit": 0, "groan": 0,
}

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _player_prio := PackedInt32Array()
var _player_ts := PackedInt32Array()
var _last_play_ms := {}
var _amb_day_p: AudioStreamPlayer
var _amb_night_p: AudioStreamPlayer
var _amb_mix := 0.0
var _world: World
var _view: WorldView
var _groan_t := 3.0
var _rng := RandomNumberGenerator.new()
var muted := false


func setup(w: World, v: WorldView) -> void:
	_world = w
	_view = v
	_rng.randomize()
	_player_prio.resize(14)
	_player_prio.fill(0)
	_player_ts.resize(14)
	_player_ts.fill(0)
	for _i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_amb_day_p = AudioStreamPlayer.new()
	add_child(_amb_day_p)
	_amb_night_p = AudioStreamPlayer.new()
	add_child(_amb_night_p)
	_build_streams()
	apply_settings()
	w.shot_kind.connect(func(a, _b, kind):
		var map_k := {"pistol": "shot", "shotgun": "shotgun", "rifle": "rifle", "turret": "turret", "bow": "bow", "silenced": "silenced", "melee": "melee"}
		_play_at(a, map_k.get(kind, "shot"), -8.0 if kind in ["shotgun", "rifle", "turret"] else (-11.0 if kind in ["bow", "silenced"] else -7.0)))
	w.zombie_hit.connect(func(pos, _amt): _play_at(pos, "hit", -14.5))
	w.trap_triggered.connect(func(pos): _play_at(pos, "trap", -11.0))
	w.sfx.connect(func(kind): play(kind, -4.0))
	w.wave_started.connect(func(_n, _cnt):
		for i in range(w.swarm.count - 1, -1, -1):
			if w.swarm.is_boss(i):
				play("boss", -2.0)
				break)
	w.alert.connect(func(_t, level):
		if level >= 2:
			play("blip", -8.0, 1.18)
		elif level == 1:
			play("blip", -12.0))
	_update_ambient(0.0, true)


func apply_settings() -> void:
	GameSettings.ensure_loaded()
	muted = GameSettings.muted
	_update_ambient(0.0, true)


func _sfx_gain_db() -> float:
	GameSettings.ensure_loaded()
	var g := GameSettings.master_vol * GameSettings.sfx_vol
	if g <= 0.001:
		return -80.0
	return linear_to_db(g)


func can_play_kind(kind: String, now_ms: int) -> bool:
	var cd := int(_MIN_CD_MS.get(kind, 0))
	if cd <= 0:
		return true
	var prev := int(_last_play_ms.get(kind, -999999))
	return now_ms - prev >= cd


func _play_at(tile_pos: Vector2, kind: String, base_db: float) -> void:
	if _view == null:
		play(kind, base_db)
		return
	var dist := _view.camera_center().distance_to(tile_pos)
	if dist > 48.0:
		return
	var atten := clampf(maxf(dist - 12.0, 0.0) * 0.55, 0.0, 22.0)
	play(kind, base_db - atten)


func play(kind: String, vol_db: float = -6.0, pitch: float = 1.0) -> void:
	if muted or not _streams.has(kind):
		return
	var gain_db := _sfx_gain_db()
	if gain_db <= -75.0:
		return
	var now_ms := Time.get_ticks_msec()
	if not can_play_kind(kind, now_ms):
		return
	var prio := int(_PRIORITY_KINDS.get(kind, 1))
	var chosen_idx := -1
	for i in _players.size():
		if not _players[i].playing:
			chosen_idx = i
			break
	if chosen_idx < 0:
		var best_prio := prio
		var oldest_ts := 0x7fffffff
		for i in _players.size():
			var p_prio := _player_prio[i]
			var p_ts := _player_ts[i]
			if p_prio < best_prio or (p_prio == prio and p_ts < oldest_ts and prio >= 2):
				best_prio = p_prio
				oldest_ts = p_ts
				chosen_idx = i
	if chosen_idx < 0:
		return
	_last_play_ms[kind] = now_ms
	_player_prio[chosen_idx] = prio
	_player_ts[chosen_idx] = now_ms
	var p := _players[chosen_idx]
	p.stream = _streams[kind]
	p.volume_db = vol_db + gain_db
	p.pitch_scale = pitch * _rng.randf_range(0.94, 1.06)
	p.play()


func _update_ambient(delta: float, force: bool = false) -> void:
	if _amb_day_p == null or _amb_night_p == null or _world == null:
		return
	GameSettings.ensure_loaded()
	var amb_gain := GameSettings.master_vol * GameSettings.ambient_vol
	if muted or amb_gain <= 0.01:
		if _amb_day_p.playing:
			_amb_day_p.stop()
		if _amb_night_p.playing:
			_amb_night_p.stop()
		return
	var target := 1.0 if _world.is_night() else 0.0
	_amb_mix = target if force else move_toward(_amb_mix, target, delta * 0.45)
	var base_db := linear_to_db(maxf(amb_gain, 0.001)) - 18.0
	var day_w := clampf(1.0 - _amb_mix, 0.0, 1.0)
	var night_w := clampf(_amb_mix, 0.0, 1.0)
	_sync_amb_channel(_amb_day_p, "amb_day", day_w, base_db)
	_sync_amb_channel(_amb_night_p, "amb_night", night_w, base_db)


func _sync_amb_channel(player: AudioStreamPlayer, key: String, weight: float, base_db: float) -> void:
	if weight <= 0.01 or not _streams.has(key):
		if player.playing:
			player.stop()
		return
	if player.stream != _streams[key]:
		player.stream = _streams[key]
	player.volume_db = base_db + linear_to_db(weight)
	if not player.playing:
		player.play()


func _process(delta: float) -> void:
	if _world == null or _world.is_over:
		return
	_update_ambient(delta, false)
	if _view != null and _view.sim_paused:
		return
	_groan_t -= delta
	if _groan_t > 0.0:
		return
	_groan_t = _rng.randf_range(2.5, 5.5)
	var view := _view.camera_view_rect()
	var n := 0
	var sw := _world.swarm
	var vis_arr: PackedByteArray = _world.visible
	var gw: int = _world.grid.width
	var gh: int = _world.grid.height
	if sw._sp_w > 0 and sw._sp_h > 0:
		var x0 := clampi(int(floor(view.position.x)), 0, sw._sp_w - 1)
		var x1 := clampi(int(floor(view.end.x)), 0, sw._sp_w - 1)
		var y0 := clampi(int(floor(view.position.y)), 0, sw._sp_h - 1)
		var y1 := clampi(int(floor(view.end.y)), 0, sw._sp_h - 1)
		for cy in range(y0, y1 + 1):
			var row := cy * sw._sp_w
			for cx in range(x0, x1 + 1):
				if cx < gw and cy < gh and vis_arr[cy * gw + cx] == 0:
					continue
				var zi := sw._cell_head[row + cx]
				while zi >= 0:
					if view.has_point(sw.pos[zi]):
						n += 1
						if n >= 10:
							break
					zi = sw._znext[zi]
				if n >= 10:
					break
			if n >= 10:
				break
	else:
		for i in sw.count:
			if view.has_point(sw.pos[i]) and _world.cell_visible(_world.cell_of(sw.pos[i])):
				n += 1
				if n >= 10:
					break
	if n > 0:
		play("groan", -16.0 + minf(n, 10) * 0.8, _rng.randf_range(0.8, 1.15))

# ------------------------------------------------------------ síntesis

func _wav(duration: float, f: Callable, loop: bool = false) -> AudioStreamWAV:
	var n := int(duration * RATE)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		var sample: float = float(f.call(t, duration))
		var v: float = clampf(sample, -1.0, 1.0)
		bytes.encode_s16(i * 2, int(v * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = n
	s.data = bytes
	return s

func _noise() -> float:
	return _rng.randf() * 2.0 - 1.0

func _try_load_audio(kind: String) -> AudioStream:
	for ext in ["ogg", "wav", "mp3"]:
		var path := "res://assets/audio/%s.%s" % [kind, ext]
		if ResourceLoader.exists(path):
			var res := ResourceLoader.load(path)
			if res is AudioStream:
				return res
	return null

func _build_streams() -> void:
	_streams["shot"] = _wav(0.22, func(t, _d): return _noise() * exp(-t * 26.0) * 0.7 + sin(TAU * 150.0 * t) * exp(-t * 18.0) * 0.5)
	_streams["shotgun"] = _wav(0.32, func(t, _d): return _noise() * exp(-t * 15.0) * 0.85 + sin(TAU * 95.0 * t) * exp(-t * 12.0) * 0.65)
	_streams["rifle"] = _wav(0.24, func(t, _d): return _noise() * exp(-t * 22.0) * 0.75 + sin(TAU * 220.0 * t) * exp(-t * 24.0) * 0.55)
	_streams["turret"] = _wav(0.18, func(t, _d): return _noise() * exp(-t * 28.0) * 0.6 + sin(TAU * 310.0 * t) * exp(-t * 22.0) * 0.45)
	_streams["bow"] = _wav(0.16, func(t, _d): return sin(TAU * (320.0 - 150.0 * t) * t) * exp(-t * 20.0) * 0.4 + _noise() * exp(-t * 35.0) * 0.15)
	_streams["silenced"] = _wav(0.11, func(t, _d): return _noise() * exp(-t * 48.0) * 0.35 + sin(TAU * 240.0 * t) * exp(-t * 42.0) * 0.25)
	_streams["melee"] = _wav(0.14, func(t, _d): return (_noise() * 0.5 + sin(TAU * 90.0 * t) * 0.6) * exp(-t * 30.0))
	_streams["hit"] = _wav(0.08, func(t, _d): return (_noise() * 0.35 + sin(TAU * 115.0 * t) * 0.55) * exp(-t * 44.0))
	_streams["trap"] = _wav(0.15, func(t, _d): return (_noise() * 0.35 + sin(TAU * 620.0 * t) * 0.45) * exp(-t * 26.0))
	_streams["loot"] = _wav(0.25, func(t, _d): return sin(TAU * (520.0 if t < 0.1 else 780.0) * t) * 0.3 * exp(-fmod(t, 0.1) * 18.0))
	_streams["build"] = _wav(0.3, func(t, _d): return (sin(TAU * 210.0 * t) * 0.5 + _noise() * 0.3) * exp(-fmod(t, 0.15) * 40.0))
	_streams["upgrade"] = _wav(0.38, func(t, _d): return sin(TAU * (340.0 + 280.0 * t) * t) * 0.32 * exp(-t * 8.0) + _noise() * exp(-t * 30.0) * 0.25)
	_streams["craft"] = _wav(0.34, func(t, _d): return (sin(TAU * 680.0 * t) * 0.3 + sin(TAU * 920.0 * t) * 0.25 + _noise() * 0.25) * exp(-fmod(t, 0.17) * 24.0))
	_streams["trade"] = _wav(0.32, func(t, _d): return sin(TAU * (660.0 if t < 0.14 else 880.0) * t) * 0.26 * exp(-fmod(t, 0.14) * 14.0))
	_streams["boss"] = _wav(1.8, func(t, d): return (sin(TAU * (65.0 + 18.0 * sin(t * 4.0)) * t) * 0.55 + sin(TAU * 130.0 * t) * 0.25 + _noise() * 0.15) * sin(PI * t / d))
	_streams["heal"] = _wav(0.34, func(t, _d): return (sin(TAU * 440.0 * t) + sin(TAU * 660.0 * t) * 0.5) * 0.24 * exp(-t * 7.5))
	_streams["death"] = _wav(0.7, func(t, d): return sin(TAU * (260.0 - 180.0 * t / d) * t) * 0.45 * (1.0 - t / d))
	_streams["wave"] = _wav(1.5, func(t, d): return (sin(TAU * 110.0 * t) + sin(TAU * 165.0 * t) * 0.6 + sin(TAU * 220.0 * t) * 0.3) * 0.25 * minf(t * 8.0, 1.0) * (1.0 - t / d))
	var recruit_notes: Array[float] = [392.0, 494.0, 587.0]
	_streams["recruit"] = _wav(0.5, func(t, _d): return sin(TAU * recruit_notes[mini(int(t / 0.16), 2)] * t) * 0.28 * exp(-fmod(t, 0.16) * 7.0))
	_streams["blip"] = _wav(0.12, func(t, _d): return sin(TAU * 700.0 * t) * 0.3 * exp(-t * 25.0))
	_streams["click"] = _wav(0.06, func(t, _d): return (_noise() * 0.4 + sin(TAU * 1250.0 * t) * 0.5) * exp(-t * 55.0))
	_streams["dodge"] = _wav(0.18, func(t, d): return _noise() * 0.42 * sin(PI * t / d) + sin(TAU * (180.0 - 90.0 * t / d) * t) * 0.25 * (1.0 - t / d))
	_streams["break"] = _wav(0.35, func(t, d): return (_noise() * 0.7 + sin(TAU * (120.0 - 70.0 * t / d) * t) * 0.5) * exp(-t * 11.0))
	_streams["groan"] = _wav(0.9, func(t, d): return (sin(TAU * (70.0 + 25.0 * sin(t * 6.0)) * t) * 0.5 + _noise() * 0.12 * sin(t * 9.0)) * sin(PI * t / d))
	_streams["amb_day"] = _wav(4.0, func(t, d):
		var env := sin(TAU * t / d)
		return (_noise() * (0.09 + 0.05 * env) + sin(TAU * 55.0 * t) * 0.14 + sin(TAU * 82.5 * t) * 0.08), true)
	_streams["amb_night"] = _wav(4.0, func(t, d):
		var pulse := 0.5 + 0.5 * sin(TAU * 2.0 * t / d)
		return (_noise() * 0.07 + sin(TAU * 46.0 * t) * 0.18 + sin(TAU * 69.0 * t) * 0.1 * pulse), true)
	for k in _streams.keys():
		var custom := _try_load_audio(k)
		if custom != null:
			_streams[k] = custom
