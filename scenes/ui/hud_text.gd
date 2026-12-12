class_name HudText
extends RefCounted
## Text drawn over the arena rather than over a menu's own background. The floor beneath it is
## green felt one moment and a white block the next, so every piece of it carries the same drop
## shadow: without one, a label is legible over half the table and gone over the other half.

const SHADOW := Color(0.0, 0.0, 0.0, 0.8)
## The smallest a number fitted to its label is set, see [method fit_to_width].
const FIT_SMALLEST := 16


## Gives [param label] the shadow and hands it back, so it can be built and shadowed in one go.
## Small text takes the one-pixel offset; anything bigger needs the two.
static func shadowed(label: Label, offset: int = 2) -> Label:
	label.add_theme_color_override("font_shadow_color", SHADOW)
	label.add_theme_constant_override("shadow_offset_x", offset)
	label.add_theme_constant_override("shadow_offset_y", offset)
	return label


## Sets [param label] at [param full] size, or smaller as far as it takes to fit the label rather
## than be clipped by it, [constant FIT_SMALLEST] at the least: a banked score of five figures and
## more in a player's corner, GAME.md 8.3. The engine works the size out again whenever the text or
## the label's size changes, see [member Label.resize_font_to_fit].
static func fit_to_width(label: Label, full: int) -> void:
	label.add_theme_font_size_override(&"font_size", full)
	label.minimum_font_size = FIT_SMALLEST
	label.maximum_font_size = full
	label.resize_font_to_fit = true
