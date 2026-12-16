extends StaticBody3D
## The sign starts scrambled and reshuffles whenever you look away.
## "Look away" = the sign leaves the screen, detected by VisibleOnScreenNotifier3D.
## Once noticed (through the Dream Lens) it goes back to normal: correct words, no
## more scrambling.

@export var text := "TOWN SQUARE"

@onready var label: Label3D = $Board/Label3D
@onready var notifier: VisibleOnScreenNotifier3D = $VisibleOnScreenNotifier3D


func _ready() -> void:
	_scramble()
	notifier.screen_exited.connect(_scramble)


## Called by DreamError when it's noticed.
func restore_normal() -> void:
	notifier.screen_exited.disconnect(_scramble)
	label.text = text


func _scramble() -> void:
	var letters := Array(text.replace(" ", "").split(""))
	letters.shuffle()
	# Rotate a matching shuffle so it can't repeat or give away the answer.
	for i in letters.size():
		var scrambled := _fill_like(text, letters)
		if scrambled != label.text and scrambled != text:
			label.text = scrambled
			return
		letters.push_back(letters.pop_front())


## Put the shuffled letters back into the same word shape (spaces stay in place).
func _fill_like(template: String, letters: Array) -> String:
	var result := ""
	var i := 0
	for character in template:
		if character == " ":
			result += " "
		else:
			result += letters[i]
			i += 1
	return result
