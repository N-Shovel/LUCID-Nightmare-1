extends Node
## AudioManager: plays music and one-shot sounds, and controls volume per bus.
##
## Buses are defined in res://default_bus_layout.tres: Master, Music, SFX, Voice.

const MUSIC_FADE_TIME := 1.5
## How far (metres) a world sound carries before it is silent. Pass a bigger
## radius to play_sound_at for loud events (boss crashes).
const DEFAULT_SOUND_RADIUS := 25.0

var _music_player: AudioStreamPlayer


func _ready() -> void:
	# Keep playing music while the game is paused (pause menu, debug menu).
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Music"
	add_child(_music_player)


## Fade out whatever is playing, then start the new track.
func play_music(stream: AudioStream) -> void:
	if _music_player.stream == stream and _music_player.playing:
		return
	var tween := create_tween()
	if _music_player.playing:
		tween.tween_property(_music_player, "volume_db", -40.0, MUSIC_FADE_TIME)
	tween.tween_callback(func():
		_music_player.stream = stream
		_music_player.volume_db = 0.0
		_music_player.play())


func stop_music() -> void:
	var tween := create_tween()
	tween.tween_property(_music_player, "volume_db", -40.0, MUSIC_FADE_TIME)
	tween.tween_callback(_music_player.stop)


## Named sounds used by game systems. When a real file is added to assets/, put its
## path here. Until then (or if the file is missing) a synthesized placeholder plays.
const SOUND_FILES := {
	"chime": "res://assets/audio/sfx/chime.ogg",
	"bend": "res://assets/audio/sfx/bend.ogg",
	"fail": "res://assets/audio/sfx/fail.ogg",
	"pulse": "res://assets/audio/sfx/pulse.ogg",
	"memory_pickup": "res://assets/audio/sfx/memory_pickup.wav",
	"pickup": "res://assets/audio/sfx/pickup.ogg",
	"portal_enter": "res://assets/audio/sfx/portal_enter.wav",
	"checkpoint": "res://assets/audio/sfx/checkpoint.ogg",
	"bubble": "res://assets/audio/sfx/bubble.ogg",
	"tick": "res://assets/audio/sfx/wake_tick.wav",
	"tock": "res://assets/audio/sfx/wake_tock.wav",
	"wake_blink": "res://assets/audio/sfx/wake_blink.wav",
	"tower_bell": "res://assets/audio/sfx/tower_bell.wav",
	"bench_rise": "res://assets/audio/sfx/bench_rise.wav",
	"yawn": "res://assets/audio/sfx/yawn.ogg",
	"blow_out": "res://assets/audio/sfx/blow_out.ogg",
	"lights_out": "res://assets/audio/sfx/lights_out.wav",
	"whoosh": "res://assets/audio/sfx/whoosh.ogg",
	"gear": "res://assets/audio/sfx/gear_reverse.wav",
	"unfold": "res://assets/audio/sfx/unfold.wav",
	"clock_turn": "res://assets/audio/sfx/clock_turn.wav",
	"clock_hour": "res://assets/audio/sfx/clock_hour.wav",
	"clock_unlock": "res://assets/audio/sfx/clock_unlock.wav",
	"snap": "res://assets/audio/sfx/clock_snap.wav",
	"door": "res://assets/audio/sfx/door.ogg",
	"lens": "res://assets/audio/sfx/lens_focus.wav",
	"lantern_out": "res://assets/audio/sfx/lantern_out.wav",
	"shield_fracture": "res://assets/audio/sfx/shield_fracture.wav",
	"dawnbreak": "res://assets/audio/sfx/dawnbreak.ogg",
	"ember": "res://assets/audio/sfx/ember.ogg",
	"ember_throw": "res://assets/audio/sfx/ember_throw.wav",
	"ember_out": "res://assets/audio/sfx/ember_out.wav",
	"hurt": "res://assets/audio/sfx/hurt.ogg",
	"boss_hit": "res://assets/audio/sfx/boss_hit.ogg",
	"clink": "res://assets/audio/sfx/clink.ogg",
	"snuff": "res://assets/audio/sfx/snuff.ogg",
	"swing": "res://assets/audio/sfx/swing.ogg",
	"crack": "res://assets/audio/sfx/crack.ogg",
	"base_crack": "res://assets/audio/sfx/base_crack.wav",
	"dusk_shatter": "res://assets/audio/sfx/dusk_shatter.wav",
	"shatter": "res://assets/audio/sfx/shatter.ogg",
	"alarm": "res://assets/audio/sfx/alarm.ogg",
	"rumble": "res://assets/audio/sfx/rumble.ogg",
	"bell": "res://assets/audio/sfx/bell.ogg",
	"thud": "res://assets/audio/sfx/thud.ogg",
	"hum": "res://assets/audio/sfx/hum.ogg",
	"locker": "res://assets/audio/sfx/locker.ogg",
	"locked": "res://assets/audio/sfx/locked.ogg",
	"door_creak": "res://assets/audio/sfx/door_creak.ogg",
	"slam": "res://assets/audio/sfx/slam.ogg",
	"flicker": "res://assets/audio/sfx/flicker.ogg",
	"whisper": "res://assets/audio/sfx/whisper.ogg",
	"crumble": "res://assets/audio/sfx/crumble.ogg",
	"rise": "res://assets/audio/sfx/rise.ogg",
	"echo_call": "res://assets/audio/sfx/echo_call.ogg",
	"echo_return": "res://assets/audio/sfx/echo_return.ogg",
	"examiner": "res://assets/audio/sfx/examiner.ogg",
	"question": "res://assets/audio/sfx/question.ogg",
	"splat": "res://assets/audio/sfx/splat.ogg",
	"paper": "res://assets/audio/sfx/paper.ogg",
	"collapse": "res://assets/audio/sfx/collapse.ogg",
	"buzz": "res://assets/audio/sfx/buzz.ogg",
	"water": "res://assets/audio/sfx/water.ogg",
	"heal": "res://assets/audio/sfx/heal.ogg",
	"lullaby": "res://assets/audio/sfx/lullaby.ogg",
	"lullaby_minor": "res://assets/audio/sfx/lullaby_minor.ogg",
	"memory": "res://assets/audio/sfx/memory.ogg",
	"memory_end": "res://assets/audio/sfx/memory_end.ogg",
	"cold": "res://assets/audio/sfx/cold.ogg",
	"sob": "res://assets/audio/sfx/sob.ogg",
	"soak": "res://assets/audio/sfx/soak.ogg",
	"drain": "res://assets/audio/sfx/drain.ogg",
	"current": "res://assets/audio/sfx/current.ogg",
	"whale": "res://assets/audio/sfx/whale.ogg",
	"rain_up": "res://assets/audio/sfx/rain_up.ogg",
	"unlock": "res://assets/audio/sfx/unlock.ogg",
	"dusk_orb": "res://assets/audio/sfx/dusk_orb.ogg",
	"real_voice": "res://assets/audio/sfx/real_voice.ogg",
	"fake_voice": "res://assets/audio/sfx/fake_voice.ogg",
	"heartbeat": "res://assets/audio/sfx/heartbeat.ogg",
	"key_jingle": "res://assets/audio/sfx/key_jingle.ogg",
	"phone_ring": "res://assets/audio/sfx/phone_ring.ogg",
	"typing": "res://assets/audio/sfx/typing.ogg",
	"shield_break": "res://assets/audio/sfx/shield_break.wav",
	"boss_scream": "res://assets/audio/sfx/boss_scream.ogg",
}


## Placeholder sounds already generated this session (name -> AudioStream).
var _placeholder_cache: Dictionary = {}


## Play a sound by name, e.g. AudioManager.play_sound("chime").
func play_sound(sound_name: String) -> void:
	var stream := _get_sound(sound_name)
	if stream:
		play_sfx(stream)


## The real file for a sound name if it exists, otherwise its placeholder beep.
func _get_sound(sound_name: String) -> AudioStream:
	var path: String = SOUND_FILES.get(sound_name, "")
	if not path.is_empty() and ResourceLoader.exists(path):
		return load(path)
	if not _placeholder_cache.has(sound_name):
		_placeholder_cache[sound_name] = PlaceholderSounds.create(sound_name)
	var stream: AudioStream = _placeholder_cache[sound_name]
	if stream == null:
		push_warning("AudioManager: no sound named '%s'" % sound_name)
	return stream


## Play a non-positional sound (UI clicks, the Lucidity chime).
## The player node deletes itself when the sound ends.
func play_sfx(stream: AudioStream, bus: String = "SFX", pitch_scale: float = 1.0) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	player.pitch_scale = pitch_scale
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


## Play a named sound from a point in the world, so it gets louder as you get
## closer and comes from the right direction (pendulum whooshes, Drowser yawns).
## Fades to silence at `radius` metres; past that the player hears nothing.
func play_sound_at(sound_name: String, position: Vector3, volume_db: float = 0.0, radius: float = DEFAULT_SOUND_RADIUS) -> void:
	var stream := _get_sound(sound_name)
	if stream == null:
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = "SFX"
	player.volume_db = volume_db
	player.unit_size = 4.0
	player.max_distance = radius
	# The autoload isn't in the 3D world, so add the player to the current scene.
	get_tree().current_scene.add_child(player)
	player.global_position = position
	player.finished.connect(player.queue_free)
	player.play()


## volume is linear: 0.0 = silent, 1.0 = full. (The settings screen uses this.)
func set_bus_volume(bus: String, volume: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index == -1:
		push_error("AudioManager: no bus named '%s'" % bus)
		return
	AudioServer.set_bus_volume_db(index, linear_to_db(clampf(volume, 0.0, 1.0)))


func get_bus_volume(bus: String) -> float:
	var index := AudioServer.get_bus_index(bus)
	if index == -1:
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(index))
