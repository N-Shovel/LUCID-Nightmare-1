class_name EffekseerFx
## Plays Effekseer effects (assets/effects) in the 3D world. The Effekseer classes are only
## named as text here: the Web build leaves the plugin out, and code that named them directly
## wouldn't compile there. Without the plugin play() returns null and nothing is shown, so
## every effect must sit on top of one that Godot draws itself.

const EFFECTS := {
	"hit": "res://assets/effects/02_Tktk03/ToonHit.efkefc",
	"shield_break": "res://assets/effects/01_Pierre02/Benediction.efkefc",
	"teleport": "res://assets/effects/01_NextSoft01/MagicDark.efkefc",
	"ice_dome": "res://assets/effects/00_Version16/Barrior01.efkefc",
	"light_pillar": "res://assets/effects/02_Tktk03/Light.efkefc",
}

static var _loaded := {}


static func available() -> bool:
	# Headless runs (the tests) never draw, so an effect there would never finish.
	return ClassDB.class_exists("EffekseerEmitter3D") and DisplayServer.get_name() != "headless"


## Load every effect now, so the first one played doesn't cause a hitch.
static func preload_all() -> void:
	if available():
		for effect in EFFECTS:
			_loaded[effect] = load(EFFECTS[effect])


## Play `effect` once at a world position, under `parent`. It frees itself when done;
## call stop() on the returned node (null without the plugin) to end it early.
static func play(effect: String, parent: Node, at: Vector3, size: float = 1.0, tint: Color = Color.WHITE) -> Node3D:
	if not available():
		return null
	if not _loaded.has(effect):
		_loaded[effect] = load(EFFECTS[effect])
	var emitter: Node3D = ClassDB.instantiate("EffekseerEmitter3D")
	emitter.set("effect", _loaded[effect])
	emitter.set("autofree", true)
	emitter.set("color", tint)
	parent.add_child(emitter)
	emitter.global_position = at
	emitter.scale = Vector3.ONE * size
	emitter.call("play")
	return emitter
