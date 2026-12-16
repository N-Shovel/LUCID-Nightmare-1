extends StaticBody3D
## A Memory Fragment pickup. Tap E to collect. The text shown comes from
## data/fragments.json, so only `fragment_id` needs setting per copy.
## Each memory appears as a shard of glowing glass.

@export_range(1, 7) var fragment_id := 1
## Off = just the shard, no stand (e.g. above a classroom desk).
@export var show_stand := true
## Optional: a conversation that plays when it's picked up, without stopping the
## player (the broken alarm clock memory plays Ren's voice).
@export var pickup_conversation := ""

@onready var interactable: Interactable = $Interactable
@onready var label: Label3D = $Label3D
@onready var shard: Node3D = $Shard
@onready var light: OmniLight3D = $Light

var _shard_y := 0.0


func _ready() -> void:
	# Already collected (e.g. after loading a save): don't show it again.
	if fragment_id in GameState.fragments_collected:
		queue_free()
		return
	$Stand.visible = show_stand
	_shard_y = shard.position.y
	$Shimmer.play()
	var fragment := GameState.get_fragment(fragment_id)
	label.text = "Memory Fragment #%d\n%s" % [fragment_id, fragment.get("title", "?")]
	interactable.interacted.connect(_on_interacted)


## The shard turns slowly and bobs; its light breathes with it.
func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	shard.position.y = _shard_y + sin(t * 1.6) * 0.05
	shard.rotation.y += delta * 0.6
	light.light_energy = 0.55 + 0.25 * sin(t * 1.6)


func _on_interacted(_player: Node) -> void:
	GameState.collect_fragment(fragment_id)
	AudioManager.play_sound("memory_pickup")
	if not pickup_conversation.is_empty():
		DialogueManager.start(pickup_conversation, false)
	queue_free()
