// Periodos enteros en cada copia del mundo y grosor en pixeles de pantalla.
float atlas_grid(vec2 uv) {
	vec2 cell = uv * vec2(72.0, 28.0);
	vec2 dist = abs(fract(cell + 0.5) - 0.5) / max(fwidth(cell), vec2(0.0001));
	return 1.0 - smoothstep(0.10, 1.05, min(dist.x, dist.y));
}
