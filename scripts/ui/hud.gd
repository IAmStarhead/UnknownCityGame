extends CanvasLayer

@onready var status_label: Label = $Status


func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var message := "WASD move   Shift sprint   Space jump   E / RMB grapple   Esc release mouse"
	if player is PlayerController and player.grapple.is_active:
		message += "   |   HOOKED"
	status_label.text = message
