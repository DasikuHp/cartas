shader_type canvas_item;
// Flash de impacto: mezcla el sprite hacia un color plano (blanco por defecto)
// sin tocar su alfa. flash_amount se tweenea 1→0 al encajar un golpe.
// Fórmula estándar (cf. GODOT-VFX-LIBRARY, MIT — ver CREDITS.md).

uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	COLOR = vec4(mix(tex.rgb, flash_color.rgb, flash_amount), tex.a);
}
