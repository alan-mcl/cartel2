shader_type spatial;
render_mode cull_back, unshaded;

uniform vec4 planet_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D night_lights : filter_linear_mipmap, repeat_enable;
uniform float use_albedo_map = 0.0;
uniform float use_night_lights = 0.0;
uniform vec3 sun_direction = vec3(0.85, 0.25, 0.45);
uniform vec3 sun_color : source_color = vec3(1.0, 0.98, 0.94);
uniform float sun_intensity = 1.0;
uniform float display_exposure = 2.5;
uniform float night_emission_strength = 1.6;
uniform float atmosphere_strength = 0.0;
uniform vec3 atmosphere_color : source_color = vec3(0.42, 0.62, 0.98);
uniform float use_irregular = 0.0;
uniform float shape_seed = 0.0;
uniform float irregular_amplitude = 0.08;

varying vec3 v_sample_dir;

float planet_night_irradiance(float irradiance) {
	return min(0.02, 0.4 * max(irradiance, 0.0));
}

vec3 planet_tonemap_reinhard_chroma(vec3 rgb) {
	float luma = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
	if (luma <= 1e-8) {
		return rgb;
	}
	float mapped = luma / (1.0 + luma);
	return rgb * (mapped / luma);
}

float procedural_land(vec2 uv) {
	float a = sin(uv.x * TAU * 3.0 + sin(uv.y * TAU * 2.0) * 1.7) * 0.5 + 0.5;
	float b = cos(uv.y * TAU * 4.0 + cos(uv.x * TAU * 2.5) * 1.3) * 0.5 + 0.5;
	return smoothstep(0.38, 0.62, a * 0.55 + b * 0.45);
}

float irregular_hash31(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7)) + shape_seed * 17.0) * 43758.5453);
}

float irregular_value_noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = irregular_hash31(i);
	float n100 = irregular_hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = irregular_hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = irregular_hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = irregular_hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = irregular_hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = irregular_hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = irregular_hash31(i + vec3(1.0, 1.0, 1.0));
	float n00 = mix(n000, n100, u.x);
	float n10 = mix(n010, n110, u.x);
	float n01 = mix(n001, n101, u.x);
	float n11 = mix(n011, n111, u.x);
	float n0 = mix(n00, n10, u.y);
	float n1 = mix(n01, n11, u.y);
	return mix(n0, n1, u.z);
}

float irregular_fbm3(vec3 p) {
	float value = 0.0;
	float amplitude = 0.5;
	vec3 shift = vec3(shape_seed * 0.031, shape_seed * 0.017, shape_seed * 0.023);
	vec3 q = p * 1.35 + shift;
	for (int i = 0; i < 4; i++) {
		value += amplitude * irregular_value_noise3(q);
		q *= 1.85;
		amplitude *= 0.5;
	}
	return value;
}

float irregular_height(vec3 dir_n) {
	return (irregular_fbm3(dir_n) - 0.5) * 2.0;
}

vec3 irregular_displaced_position(vec3 dir_n, float radius) {
	float h = irregular_height(dir_n);
	return dir_n * (radius + h * irregular_amplitude);
}

vec2 planet_equirect_uv(vec3 dir_n) {
	vec3 d = normalize(dir_n);
	return vec2(atan(d.z, d.x) / TAU + 0.5, asin(clamp(d.y, -1.0, 1.0)) / PI + 0.5);
}

vec3 irregular_surface_normal(vec3 dir_n, float radius) {
	float eps = 0.018;
	vec3 ref = abs(dir_n.y) < 0.92 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 tangent = normalize(cross(ref, dir_n));
	vec3 bitangent = cross(dir_n, tangent);
	vec3 p0 = irregular_displaced_position(dir_n, radius);
	vec3 p_t = irregular_displaced_position(normalize(dir_n + tangent * eps), radius);
	vec3 p_b = irregular_displaced_position(normalize(dir_n + bitangent * eps), radius);
	return normalize(cross(p_t - p0, p_b - p0));
}

void vertex() {
	vec3 dir_n = normalize(VERTEX);
	v_sample_dir = dir_n;
	if (use_irregular > 0.5) {
		float radius = length(VERTEX);
		VERTEX = irregular_displaced_position(dir_n, radius);
		NORMAL = irregular_surface_normal(dir_n, radius);
	}
}

void fragment() {
	vec3 normal = normalize(NORMAL);
	vec3 sun_dir = normalize(sun_direction);
	vec3 view_dir = normalize(VIEW);
	float ndotl = dot(normal, sun_dir);

	vec2 map_uv = use_irregular > 0.5 ? planet_equirect_uv(v_sample_dir) : UV;

	vec3 base_color;
	if (use_albedo_map > 0.5) {
		base_color = texture(albedo_map, map_uv).rgb;
	} else {
		float land = procedural_land(map_uv);
		vec3 ocean = vec3(0.07, 0.14, 0.34);
		vec3 land_color = vec3(0.16, 0.30, 0.20);
		base_color = mix(ocean, land_color, land);
		base_color *= planet_tint.rgb;
	}

	float day = smoothstep(0.06, 0.50, ndotl);
	float night = 1.0 - day;
	float stellar_irr = max(sun_intensity, 0.0);
	float night_side = planet_night_irradiance(stellar_irr);
	float illum = night_side + stellar_irr * day;
	vec3 day_tint = mix(vec3(1.0), sun_color, 0.35);
	vec3 radiance = base_color * day_tint * illum;

	float fresnel = pow(1.0 - clamp(abs(dot(normal, view_dir)), 0.0, 1.0), 2.8);
	vec3 atmo_tint = mix(atmosphere_color, sun_color, 0.45);
	radiance += atmo_tint * fresnel * atmosphere_strength * mix(0.22, 1.0, day) * max(illum, night_side);

	vec3 display_rgb = planet_tonemap_reinhard_chroma(radiance * display_exposure);

	vec3 night_glow = vec3(0.0);
	if (use_night_lights > 0.5) {
		// Match the same night factor as the surface; ramp through the terminator band.
		float city_night = smoothstep(0.6, 0.75, night);
		night_glow = texture(night_lights, map_uv).rgb * night_emission_strength * city_night;
	}

	ALBEDO = display_rgb + night_glow;
}
