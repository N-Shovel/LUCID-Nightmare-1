class_name PlaceholderSounds
## Generates simple synthesized beeps so every system has audible feedback before
## real sound files exist. AudioManager uses these only when the real file for a
## sound name is missing, so dropping in real files needs no code changes.
## (AudioManager keeps the generated sounds, so each is only built once.)

const MIX_RATE := 22050


## Returns a new generated sound, or null if there's no placeholder with that name.
static func create(sound_name: String) -> AudioStream:
	var stream: AudioStream
	match sound_name:
		"chime":      stream = _tones([880.0, 1318.5], 0.9)       # noticing a dream error
		"bend":       stream = _sweep(260.0, 820.0, 0.45)          # a Bend completes
		"fail":       stream = _tones([164.0, 174.0], 0.25)        # can't afford / not allowed
		"pulse":      stream = _noise_burst(0.28)                  # Pulse whoosh
		"pickup":     stream = _tones([659.3, 987.8, 1318.5], 0.8) # memory fragment
		"checkpoint": stream = _tones([523.3, 784.0], 0.7)
		"bubble":     stream = _sweep(500.0, 1300.0, 0.18)         # air bubble popped
		"tick":       stream = _tones([2200.0], 0.05)              # clock tick
		"yawn":       stream = _sweep(330.0, 150.0, 0.9)           # a Drowser yawns
		"blow_out":   stream = _noise_burst(0.7)                   # lanterns blown out
		"whoosh":     stream = _noise_burst(0.45)                  # a pendulum swings past
		"gear":       stream = _tones([98.0, 103.0], 0.35)         # gears clunk into reverse
		"unfold":     stream = _sweep(700.0, 1500.0, 0.35)         # Mote unfolds
		"snap":       stream = _tones([1400.0], 0.08)              # clock hands click to an hour
		"door":       stream = _sweep(120.0, 60.0, 1.2)            # something heavy opens
		"lens":       stream = _sweep(900.0, 1200.0, 0.12)         # the Dream Lens is raised
		"dawnbreak":  stream = _tones([523.3, 659.3, 784.0, 1046.5], 1.2) # Dawnbreak light burst
		"ember":      stream = _sweep(200.0, 420.0, 0.3)           # the Lamplighter throws a wisp
		"hurt":       stream = _tones([140.0, 147.0], 0.35)        # hit by a wisp or a swing
		"boss_hit":   stream = _sweep(600.0, 180.0, 0.4)           # the boss takes a hit
		"clink":      stream = _tones([1800.0, 2400.0], 0.15)      # a hit that does nothing
		"snuff":      stream = _noise_burst(0.5)                   # a big lantern goes out
		"swing":      stream = _noise_burst(1.0)                   # 1 s warning before a swing
		"crack":      stream = _sweep(1200.0, 300.0, 0.25)         # glass or stone cracking
		"shatter":    stream = _noise_burst(1.1)                   # a lantern shatters
		"alarm":      stream = _tones([1318.5, 1567.98], 0.5)      # the alarm clock rings
		"rumble":     stream = _tones([55.0, 58.0, 61.0], 2.0)     # the tower starts to crack
		"bell":       stream = _tones([880.0, 1108.7, 1320.0], 2.5) # a school bell rings
		"thud":       stream = _tones([70.0, 82.0], 0.4)           # Ren lands hard on the floor
		"hum":        stream = _tones([120.0, 240.0], 0.9)         # something humming inside a locker
		"locker":     stream = _sweep(500.0, 260.0, 0.3)           # a locker door swings open
		"locked":     stream = _tones([300.0, 310.0], 0.15)        # a locked door rattles
		"door_creak": stream = _sweep(260.0, 420.0, 0.6)           # a classroom door creaks open
		"slam":       stream = _noise_burst(0.4)                   # a door slams shut
		"flicker":    stream = _tones([60.0, 120.0], 0.5)          # the lights buzz and flicker
		"whisper":    stream = _noise_burst(0.8)                   # an Echo whispers
		"crumble":    stream = _noise_burst(0.7)                   # a grade step crumbles
		"rise":       stream = _sweep(300.0, 900.0, 0.5)           # a grade step shoots up
		"echo_call":  stream = _sweep(520.0, 780.0, 0.6)           # Ren calls out (Echo Call)
		"echo_return": stream = _sweep(780.0, 520.0, 0.5)          # an echo answers from far away
		"examiner":   stream = _tones([73.4, 110.0, 146.8], 1.4)   # the Examiner's booming voice
		"question":   stream = _sweep(400.0, 700.0, 0.35)          # a question mark is thrown
		"splat":      stream = _noise_burst(0.5)                   # red ink slams onto the floor
		"paper":      stream = _noise_burst(0.25)                  # an answer sheet flutters / hits
		"collapse":   stream = _tones([49.0, 55.0, 65.4], 2.5)     # the Examiner falls apart
		"buzz":       stream = _tones([180.0, 185.0], 0.5)         # a phone vibrating
		"water":      stream = _noise_burst(2.0)                   # water pouring in
		"heal":       stream = _sweep(200.0, 500.0, 0.8)           # the Examiner grows stronger
		# Ch. 3: a music-box lullaby (C major), and the same tune in a minor key.
		"lullaby":    stream = _melody([523.3, 659.3, 784.0, 659.3, 587.3, 523.3, 587.3, 392.0], 0.42)
		"lullaby_minor": stream = _melody([523.3, 622.3, 784.0, 622.3, 587.3, 523.3, 587.3, 392.0], 0.5)
		"memory":     stream = _tones([392.0, 493.9, 587.3], 1.6)  # a memory begins (soft chord)
		"memory_end": stream = _sweep(587.3, 392.0, 1.0)           # a memory fades out
		"cold":       stream = _tones([82.4, 87.3], 2.0)           # the room goes cold
		"sob":        stream = _sweep(420.0, 300.0, 0.9)           # someone crying quietly
		"soak":       stream = _noise_burst(0.6)                   # wet paper going soft
		"drain":      stream = _sweep(300.0, 80.0, 1.6)            # water gurgling down a drain
		"current":    stream = _sweep(110.0, 160.0, 1.2)           # a warm current swelling
		"whale":      stream = _sweep(90.0, 60.0, 2.2)             # the Tide Keeper's low, gentle call
		"rain_up":    stream = _noise_burst(2.5)                   # soft rain (falling upward)
		"unlock":     stream = _tones([660.0, 990.0], 0.4)         # a key turning, a seal breaking
		# Ch. 4: the Somnarch and the endings.
		"dusk_orb":   stream = _sweep(160.0, 90.0, 0.8)            # the Somnarch throws a dusk orb
		"real_voice": stream = _melody([659.3, 523.3, 659.3], 0.3) # the real copy's voice echoes back
		"fake_voice": stream = _tones([233.1, 246.9], 0.4)         # a copy's hollow, flat answer
		"heartbeat":  stream = _melody([55.0, 0.0, 55.0, 0.0, 0.0, 0.0], 0.16) # thump... thump...
		"key_jingle": stream = _tones([1760.0, 2093.0, 2637.0], 0.5) # keys jingling
		"phone_ring": stream = _melody([880.0, 0.0, 880.0, 0.0], 0.25) # a call ringing out
		"typing":     stream = _noise_burst(0.08)                  # one tap on a phone keyboard
		"shield_break": stream = _shatter(1.3)                     # the Lamplighter's shield bursts
		"boss_scream": stream = _scream(1.6)                       # the Lamplighter screams in pain
		_:
			return null
	return stream


# A few sine tones at once, fading out (a soft bell).
static func _tones(frequencies: Array, seconds: float) -> AudioStreamWAV:
	var count := int(seconds * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / MIX_RATE
		var fade := exp(-4.0 * t / seconds)
		var s := 0.0
		for f in frequencies:
			s += sin(TAU * f * t)
		samples[i] = s / frequencies.size() * fade * 0.5
	return _to_wav(samples)


# A short tune: one soft music-box note after another.
static func _melody(frequencies: Array, note_seconds: float) -> AudioStreamWAV:
	var per_note := int(note_seconds * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(per_note * frequencies.size())
	for n in frequencies.size():
		var f: float = frequencies[n]
		for i in per_note:
			var t := float(i) / MIX_RATE
			# Plucked: a quick fade, plus a quiet octave on top for the "tine".
			var fade := exp(-5.0 * t / note_seconds)
			samples[n * per_note + i] = (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t)) * fade * 0.35
	return _to_wav(samples)


# One tone sliding from one pitch to another.
static func _sweep(from_hz: float, to_hz: float, seconds: float) -> AudioStreamWAV:
	var count := int(seconds * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	for i in count:
		var progress := float(i) / count
		phase += TAU * lerpf(from_hz, to_hz, progress) / MIX_RATE
		samples[i] = sin(phase) * (1.0 - progress) * 0.4
	return _to_wav(samples)


# Filtered noise that fades out (a whoosh).
static func _noise_burst(seconds: float) -> AudioStreamWAV:
	var count := int(seconds * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var smoothed := 0.0
	for i in count:
		var progress := float(i) / count
		smoothed = lerpf(smoothed, randf_range(-1.0, 1.0), 0.15)
		samples[i] = smoothed * sin(PI * progress) * 0.9
	return _to_wav(samples)


# Glass bursting: a sharp noise crack, then a shower of bright tinkling tones.
static func _shatter(seconds: float) -> AudioStreamWAV:
	var count := int(seconds * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var tinkles := []
	for n in 26:
		tinkles.append([rng.randf_range(0.0, seconds * 0.7), rng.randf_range(2200.0, 6500.0)])
	for i in count:
		var t := float(i) / MIX_RATE
		var s := rng.randf_range(-1.0, 1.0) * exp(-18.0 * t) * 0.9  # the crack
		for tk in tinkles:
			var dt: float = t - tk[0]
			if dt >= 0.0 and dt < 0.25:
				s += sin(TAU * tk[1] * dt) * exp(-22.0 * dt) * 0.18
		samples[i] = s
	return _to_wav(samples)


# A pained scream: a voice-like buzzy tone that leaps up, wavers and falls away,
# with breath noise on top.
static func _scream(seconds: float) -> AudioStreamWAV:
	var count := int(seconds * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	var breath := 0.0
	for i in count:
		var t := float(i) / MIX_RATE
		var p := t / seconds
		# Pitch: shoots up fast, holds with a shaky vibrato, then drops.
		var pitch := lerpf(180.0, 520.0, minf(p * 6.0, 1.0)) * lerpf(1.0, 0.55, maxf(0.0, p - 0.45) / 0.55)
		pitch *= 1.0 + 0.06 * sin(TAU * 7.0 * t) + 0.02 * sin(TAU * 23.0 * t)
		phase += TAU * pitch / MIX_RATE
		var voice := 0.0
		for h in [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]:
			voice += sin(phase * h) / h
		breath = lerpf(breath, randf_range(-1.0, 1.0), 0.5)
		var env := minf(p * 25.0, 1.0) * pow(1.0 - p, 1.3)
		samples[i] = clampf((voice * 0.5 + breath * 0.25) * env, -1.0, 1.0) * 0.8
	return _to_wav(samples)


static func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = bytes
	return wav
