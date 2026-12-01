extends CanvasLayer

@onready var status_label: Label = $Status
@onready var crosshair: Label = $Crosshair


func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var controls := (
		"WASD move | Shift sprint | Space jump/release | Q wall crawl"
		+ " | RMB aim, LMB fire | Wheel reel | E quick hook | C change hero | Esc release mouse"
	)
	var status := ""
	if player is PlayerController:
		status = (
			"HERO: %s | MODEL: %s"
			% [player.character_asset_status.to_upper(), player.active_character_label]
		)
		if player.grapple.is_active:
			status += " | HOOKED"
		elif player.grapple.is_aiming:
			status += " | AIMING"
		crosshair.add_theme_color_override(
			"font_color",
			Color(0.95, 0.76, 0.31) if player.grapple.is_aiming else Color(0.08, 0.11, 0.15)
		)
		status_label.add_theme_color_override(
			"font_color",
			Color(1.0, 0.45, 0.35) if player.character_asset_status == "fallback" else Color.WHITE
		)
	status_label.text = controls + ("\n" + status if not status.is_empty() else "")
