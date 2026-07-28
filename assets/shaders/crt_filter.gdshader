shader_type canvas_item;
// Filtro CRT global (overlay a pantalla completa). Defaults suaves para que
// el texto de las cartas siga siendo legible.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float curvature : hint_range(0.0, 0.25) = 0.04;
uniform float scanline_opacity : hint_range(0.0, 1.0) = 0.08;
uniform float scanline_count : hint_range(50.0, 1200.0) = 360.0;
uniform float aberration : hint_range(0.0, 4.0) = 1.0;
uniform float vignette : hint_range(0.0, 1.0) = 0.18;

vec2 curve_uv(vec2 uv) {
	vec2 c = uv * 2.0 - 1.0;
	c *= 1.0 + curvature * dot(c, c);
	return c * 0.5 + 0.5;
}

void fragment() {
	vec2 uv = curve_uv(SCREEN_UV);
	vec2 centered = uv * 2.0 - 1.0;
	float dist2 = dot(centered, centered);

	// Aberración cromática: nula en el centro, crece hacia los bordes.
	vec2 shift = centered * dist2 * aberration * SCREEN_PIXEL_SIZE;
	vec3 col = vec3(
		texture(screen_tex, uv + shift).r,
		texture(screen_tex, uv).g,
		texture(screen_tex, uv - shift).b);

	col *= 1.0 - scanline_opacity * (0.5 + 0.5 * sin(uv.y * scanline_count * 6.2831853));
	col *= 1.0 - vignette * dist2 * 0.5;

	// Fuera de la pantalla curvada: negro (esquinas redondeadas del tubo).
	vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	COLOR = vec4(col * inside.x * inside.y, 1.0);
}
