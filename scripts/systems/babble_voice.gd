class_name BabbleVoice
## Typing sounds for subtitles: every letter that types out makes a key click, and
## each speaker's keys sound a little different (pitch, thock, crackle, echo), so you
## can still tell who is talking by ear.
##
## Everything is synthesized here (no sound files). A line always sounds the same,
## because its clicks are picked with a random generator seeded by the line's text.
##
## plan(speaker, text) says which letters click and how each one sounds;
## syllable(speaker, semitone, vowel) builds (and caches) that click's sound
## (vowel = which of a few key variants).

const MIX_RATE := PlaceholderSounds.MIX_RATE
## Length of one key click (seconds).
const CLICK_SECONDS := 0.06
## Delay between repeats for voices with `echo` (seconds).
const ECHO_DELAY := 0.09
## How many semitones the last syllable of a sentence moves: up for "?", down for ".".
const QUESTION_RISE := 4
const STATEMENT_FALL := -2
## "!" syllables are louder, "..." syllables quieter (dB).
const EXCLAIM_DB := 4.0
const TRAIL_OFF_DB := -6.0
## Key variants: how bright the tick is and how much low "thock" each key has.
const KEY_VARIANTS := [[0.6, 0.5], [0.75, 0.35], [0.5, 0.7], [0.85, 0.25], [0.65, 0.45]]

## One voice per speaker (the names in data/dialogue/*.json). Typing clicks use pitch,
## spread, harmonics, noise, ring, echo and volume_db; `every` sets where a phrase's
## first click lands, and `seconds` only keeps voices distinct in tests/voices_test.gd. Fields:
##   pitch      base pitch in Hz
##   spread     random pitch change per syllable, +/- this many semitones
##   seconds    length of one syllable
##   every      one syllable per this many letters (bigger = slower, heavier speech)
##   harmonics  loudness of the 1st, 2nd, 3rd... harmonic: [1] = pure and soft,
##              odd ones only = hollow, many = buzzy (a soft natural buzz follows them)
##   noise      0..1 mix of breath/paper noise into the tone (1 = pure whisper)
##   ring       a faint high ring in Hz on top (the Lamplighter's lantern glass), 0 = none
##   echo       true = each syllable repeats, fading (the Somnarch, the masks)
##   volume_db  loudness of the whole voice
const VOICES := {
	"MOTE": {"pitch": 620.0, "spread": 5, "seconds": 0.06, "every": 2, "harmonics": [1.0, 0.0, 0.3],
			"noise": 0.25},
	"REN": {"pitch": 250.0, "spread": 3, "seconds": 0.08, "every": 3, "harmonics": [1.0, 0.25],
			"noise": 0.12},
	"MARA": {"pitch": 215.0, "spread": 3, "seconds": 0.09, "every": 3, "harmonics": [1.0, 0.45, 0.15]},
	"LAMPLIGHTER": {"pitch": 105.0, "spread": 2, "seconds": 0.13, "every": 4, "harmonics": [1.0, 0.0, 0.5, 0.0, 0.25],
			"ring": 1800.0},
	"EXAMINER": {"pitch": 150.0, "spread": 7, "seconds": 0.05, "every": 2,
			"harmonics": [1.0, 0.0, 0.33, 0.0, 0.2, 0.0, 0.14], "volume_db": -3.0},
	"TIDE KEEPER": {"pitch": 70.0, "spread": 4, "seconds": 0.26, "every": 5, "harmonics": [1.0, 0.3], "volume_db": 2.0},
	"SOMNARCH": {"pitch": 150.0, "spread": 3, "seconds": 0.11, "every": 3, "harmonics": [1.0, 0.25],
			"noise": 0.1, "echo": true},
	"ECHO": {"pitch": 200.0, "spread": 0, "seconds": 0.13, "every": 3, "harmonics": [1.0],
			"noise": 1.0},
	"MASK": {"pitch": 330.0, "spread": 3, "seconds": 0.08, "every": 3, "harmonics": [1.0, 0.0, 0.6, 0.0, 0.4],
			"echo": true, "volume_db": -4.0},
	"GRANDMA": {"pitch": 300.0, "spread": 3, "seconds": 0.1, "every": 3, "harmonics": [1.0, 0.3]},
	"OLD WOMAN": {"pitch": 270.0, "spread": 4, "seconds": 0.12, "every": 3, "harmonics": [1.0, 0.0, 0.3], "noise": 0.1},
	"PARENTS": {"pitch": 175.0, "spread": 2, "seconds": 0.08, "every": 3, "harmonics": [1.0, 0.5, 0.33, 0.25]},
	"CLASSMATE": {"pitch": 380.0, "spread": 4, "seconds": 0.06, "every": 2, "harmonics": [1.0, 0.0, 0.11]},
	"BAKER": {"pitch": 135.0, "spread": 3, "seconds": 0.1, "every": 3, "harmonics": [1.0, 0.6, 0.2]},
	"CHILD": {"pitch": 520.0, "spread": 5, "seconds": 0.05, "every": 2, "harmonics": [1.0, 0.15]},
}
## Anyone not in VOICES (a speaker added later) gets this one.
const DEFAULT_VOICE := {"pitch": 240.0, "spread": 3, "seconds": 0.08, "every": 3, "harmonics": [1.0, 0.3]}

## Syllables built so far ("speaker|semitone|vowel" -> AudioStreamWAV).
static var _cache: Dictionary = {}


## The voice settings for a speaker, with every field filled in.
static func voice_for(speaker: String) -> Dictionary:
	var voice := {"noise": 0.0, "ring": 0.0, "echo": false, "volume_db": 0.0}
	voice.merge(VOICES.get(speaker, DEFAULT_VOICE), true)
	return voice


## Which letters of `text` get a syllable, and how each sounds. One Dictionary per
## syllable: at (letter index), semitone, vowel (0-2), volume_db, rise (the sentence-end
## pitch change already added to semitone). Same speaker + text = same plan, every time.
static func plan(speaker: String, text: String) -> Array[Dictionary]:
	var voice := voice_for(speaker)
	var every: int = voice["every"]
	var spread: int = voice["spread"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(speaker + "|" + text)
	var syllables: Array[Dictionary] = []
	var gap := every
	var letters_since := gap  # so the first letter speaks
	var pitch := 0.0  # wanders smoothly instead of jumping, like real intonation
	for i in text.length():
		if not _is_letter(text[i]):
			if text[i] in ".!?,;:":
				letters_since = gap  # a new phrase starts on its first letter
			continue
		letters_since += 1
		if letters_since < gap:
			continue
		letters_since = 0
		gap = 1  # a typist: every letter clicks
		var ending := _phrase_end(text, i, gap)
		var rise := 0
		var volume: float = voice["volume_db"]
		match ending:
			"?": rise = QUESTION_RISE
			".": rise = STATEMENT_FALL
			"!": volume += EXCLAIM_DB
			"...": volume += TRAIL_OFF_DB
		syllables.append({
			"at": i,
			"semitone": _next_pitch(rng, spread, pitch) + rise,
			"vowel": rng.randi_range(0, KEY_VARIANTS.size() - 1),
			"volume_db": volume,
			"rise": rise,
		})
		pitch = syllables[-1]["semitone"] - rise
	return syllables


## Move partway from the last pitch toward a random one (in semitones, whole numbers).
static func _next_pitch(rng: RandomNumberGenerator, spread: int, last: float) -> int:
	return clampi(roundi(lerpf(last, rng.randi_range(-spread, spread), 0.6)), -spread, spread)


## The sound of one syllable (built once, then cached).
static func syllable(speaker: String, semitone: int, vowel: int) -> AudioStreamWAV:
	var key := "%s|%d|%d" % [speaker, semitone, vowel]
	if not _cache.has(key):
		_cache[key] = _build(voice_for(speaker), semitone, vowel, hash(key))
	return _cache[key]


static func _build(voice: Dictionary, semitone: int, vowel: int, noise_seed: int) -> AudioStreamWAV:
	var count := int(CLICK_SECONDS * MIX_RATE)
	var echo_gap := int(ECHO_DELAY * MIX_RATE) if voice["echo"] else 0
	var samples := PackedFloat32Array()
	samples.resize(count + echo_gap * 3)  # room for the echo's tail
	# Keys move only a little with intonation (a third of the planned pitch change).
	var shift := pow(2.0, semitone / 36.0)
	# Higher voices = smaller, brighter keys; lower voices = heavier, deeper ones.
	var body_hz: float = (900.0 + voice["pitch"] * 3.0) * shift
	var thock_hz: float = (110.0 + voice["pitch"] * 0.4) * shift
	var variant: Array = KEY_VARIANTS[vowel]
	# More harmonics in the voice = a brighter, clackier key.
	var bright := clampf(variant[0] + 0.04 * voice["harmonics"].size(), 0.2, 0.95)
	var thock: float = variant[1]
	var rng := RandomNumberGenerator.new()
	rng.seed = noise_seed
	var noise := 0.0
	for i in count:
		var t := float(i) / MIX_RATE
		noise = lerpf(noise, rng.randf_range(-1.0, 1.0), bright)
		var tick := noise * exp(-t / 0.003)  # the key hitting bottom
		var body := sin(TAU * body_hz * t) * exp(-t / 0.007)  # the keycap ringing
		var low := sin(TAU * thock_hz * t) * exp(-t / 0.014) * thock  # the desk thock
		# Noisy voices (whispers, paper) get a crackly, scratchy key.
		var s := lerpf(tick + 0.5 * body + low, noise * exp(-t / 0.02), voice["noise"])
		if voice["ring"] > 0.0:
			s += 0.12 * sin(TAU * voice["ring"] * t) * exp(-t / 0.03)
		samples[i] = s * smoothstep(0.0, 0.0008, t)  # no pop at the start
	# Same loudness for every click.
	var peak := 0.001
	for i in count:
		peak = maxf(peak, absf(samples[i]))
	for i in count:
		samples[i] *= 0.4 / peak
	# Echo: every sample also comes back ECHO_DELAY later, quieter (and its echo too).
	if echo_gap > 0:
		for i in range(echo_gap, samples.size()):
			samples[i] += samples[i - echo_gap] * 0.45
	return PlaceholderSounds._to_wav(samples)


static func _is_letter(c: String) -> bool:
	return c.to_upper() != c.to_lower() or c.is_valid_int()


## What ends the phrase this syllable belongs to, if it is the phrase's last syllable:
## "?", "!", ".", "..." or "" (more syllables come first, or it ends on a comma / nothing).
static func _phrase_end(text: String, from: int, every: int) -> String:
	var letters := 0
	for j in range(from + 1, text.length()):
		var c := text[j]
		if _is_letter(c):
			letters += 1
			if letters >= every:
				return ""  # another syllable comes before the phrase ends
		elif c == ".":
			return "..." if text.substr(j, 3) == "..." else "."
		elif c in "?!":
			return c
		elif c in ",;:":
			return ""
	return ""
