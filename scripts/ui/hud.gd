extends CanvasLayer

@onready var status_label: Label = $Status


func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var message := "WASD move   Shift sprint   Space jump   E / RMB grapple   Esc release mouse"
	if player is PlayerController:
		message += "   |   HERO: " + player.character_asset_status.to_upper()
		if player.grapple.is_active:
			message += "   |   HOOKED"
		status_label.add_theme_color_override(
			"font_color",
			Color(1.0, 0.45, 0.35) if player.character_asset_status == "fallback" else Color.WHITE
		)
	status_label.text = message
