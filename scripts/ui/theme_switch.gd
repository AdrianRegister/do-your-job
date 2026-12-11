class_name ThemeSwitch
extends Button

signal switched
## One button that switches between the light and the dark look (remembered between sessions).


func _init() -> void:
	theme_type_variation = &"ButtonNav"
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	pressed.connect(func() -> void:
		UiTheme.toggle()
		_sync()
		switched.emit())
	_sync()


func _sync() -> void:
	text = "Switch to light mode" if UiTheme.is_dark() else "Switch to dark mode"
