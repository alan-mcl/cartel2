shader_type canvas_item;
render_mode blend_mix, unshaded;

// Camera / view
uniform vec2 camera_world = vec2(0.0);
uniform vec2 viewport_size = vec2(1920.0, 1080.0);
uniform float camera_zoom = 0.72;
uniform float sky_zoom = 1.0;
uniform float field_seed = 1.0;
uniform float unspace_mode = 0.0;

// Layer mute/solo masks (1 = draw). Diagnostics.
uniform float layer_haze_on = 1.0;
uniform float layer_faint_on = 1.0;
uniform float layer_mid_on = 1.0;
uniform float layer_bright_on = 1.0;
uniform float layer_highlight_on = 1.0;
uniform float layer_band_on = 1.0;
uniform float layer_debug_grid = 0.0;

uniform sampler2D density_noise : filter_linear, repeat_enable, source_color;

// Global
uniform float exposure = 1.15;
uniform float background = 0.012;
uniform float cool_bias = 0.55;
uniform float colour_saturation = 0.35;

// Per-layer (scroll, cell, occupancy, sigma, mag_power, flux)
uniform float haze_scroll = 0.0075;
uniform float haze_cell_world = 12.0;
uniform float haze_occupancy = 0.28;
uniform float haze_sigma_px = 0.5;
uniform float haze_mag_power = 2.8;
uniform float haze_flux = 0.22;

uniform float faint_scroll = 0.025;
uniform float faint_cell_world = 18.0;
uniform float faint_occupancy = 0.32;
uniform float faint_sigma_px = 0.55;
uniform float faint_mag_power = 2.6;
uniform float faint_flux = 0.55;

uniform float mid_scroll = 0.05;
uniform float mid_cell_world = 32.0;
uniform float mid_occupancy = 0.3;
uniform float mid_sigma_px = 0.6;
uniform float mid_mag_power = 2.4;
uniform float mid_flux = 0.95;

uniform float bright_scroll = 0.1;
uniform float bright_cell_world = 100.0;
uniform float bright_occupancy = 0.3;
uniform float bright_sigma_px = 0.65;
uniform float bright_mag_power = 2.2;
uniform float bright_flux = 1.8;
uniform float bright_halo = 0.55;

uniform float highlight_scroll = 0.2;
uniform float highlight_cell_world = 450.0;
uniform float highlight_occupancy = 0.3;
uniform float highlight_sigma_px = 0.7;
uniform float highlight_mag_power = 1.8;
uniform float highlight_flux = 3.2;
uniform float highlight_halo = 1.0;
uniform float spike_strength = 0.55;
uniform float spike_length_px = 18.0;
uniform float spike_angle_deg = 0.0;

uniform float halo_radius_px = 10.0;
uniform float halo_beta = 1.6;

// Deep field
uniform float band_intensity = 0.55;
uniform float band_width = 0.22;
uniform float band_clump = 0.65;
uniform float dust_intensity = 0.7;
uniform float dust_scale = 1.0;
uniform float nebula_intensity = 0.35;
uniform float nebula_scale = 1.0;

uniform float cluster_frequency = 0.08;
uniform float cluster_strength = 0.7;
uniform float cluster_cell_world = 900.0;
uniform float globular_chance = 0.12;

uniform float galaxy_frequency = 0.04;
uniform float galaxy_strength = 0.25;
uniform float galaxy_cell_world = 1400.0;

uniform float unspace_dim = 0.28;
uniform float unspace_hue = 0.55;

// -------- Hash (PCG-style, integer) --------

uint pcg(uint v) {
	uint state = v * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return (word >> 22u) ^ word;
}

uint hash_cell(ivec2 cell, uint salt) {
	uint x = uint(cell.x) * 1664525u + 1013904223u;
	uint y = uint(cell.y) * 22695477u + 1u;
	return pcg(x ^ (y * 1597334677u) ^ salt ^ uint(field_seed));
}

float hash01(ivec2 cell, uint salt) {
	return float(hash_cell(cell, salt)) * (1.0 / 4294967295.0);
}

vec2 hash02(ivec2 cell, uint salt) {
	return vec2(hash01(cell, salt), hash01(cell, salt + 17u));
}

// -------- Colour --------

vec3 temperature_colour(float t01) {
	// Approximate black-body, t01 in [0,1] → ~3000K–12000K.
	float temp = mix(30.0, 120.0, clamp(t01, 0.0, 1.0));
	float red = 1.0;
	float green = 0.0;
	float blue = 0.0;
	if (temp <= 66.0) {
		green = clamp(0.39 * log(max(temp, 1.0)) - 0.63, 0.0, 1.0);
	} else {
		green = clamp(1.29 * pow(temp - 60.0, -0.133), 0.0, 1.0);
	}
	if (temp >= 66.0) {
		blue = 1.0;
	} else if (temp <= 19.0) {
		blue = 0.0;
	} else {
		blue = clamp(0.39 * log(temp - 10.0) - 0.63, 0.0, 1.0);
	}
	vec3 rgb = vec3(red, green, blue);
	float l = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
	return mix(vec3(l), rgb, colour_saturation);
}

vec3 star_colour_from_hash(float h) {
	float cool = mix(h, 1.0 - h * 0.35, cool_bias);
	return temperature_colour(cool);
}

// -------- Layer frame --------

vec2 rotate2(vec2 p, float ang) {
	float c = cos(ang);
	float s = sin(ang);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

vec2 layer_sample(vec2 screen_offset_px, float scroll) {
	float scale = max(camera_zoom * sky_zoom, 0.0001);
	return camera_world * scroll + screen_offset_px / scale;
}

// -------- PSF --------

float gaussian_core(float dist_px, float sigma_px) {
	float s = max(sigma_px, 0.25);
	float g = exp(-(dist_px * dist_px) / (2.0 * s * s));
	// Soft pixel integration: keep sub-pixel stars visible.
	float floor_w = exp(-0.5 / (s * s));
	return max(g, step(dist_px, 0.75) * floor_w * 0.85);
}

float moffat_halo(float dist_px, float radius_px, float beta) {
	float r = max(radius_px, 0.5);
	float b = max(beta, 0.8);
	return pow(1.0 + (dist_px * dist_px) / (r * r), -b);
}

float spike_term(vec2 d_px, float len_px, float angle_rad, float strength) {
	if (strength < 0.001 || len_px < 0.5) {
		return 0.0;
	}
	vec2 r = rotate2(d_px, -angle_rad);
	float ax = abs(r.x);
	float ay = abs(r.y);
	float thin = 0.55;
	float len = max(len_px, 1.0);
	float cross = 0.0;
	if (ay < thin && ax < len) {
		cross += (1.0 - ax / len) * (1.0 - ay / thin);
	}
	if (ax < thin && ay < len) {
		cross += (1.0 - ay / len) * (1.0 - ax / thin);
	}
	// Six-point contribution (60°).
	vec2 r2 = rotate2(d_px, -angle_rad - 1.04719755);
	ax = abs(r2.x);
	ay = abs(r2.y);
	if (ay < thin * 0.85 && ax < len * 0.75) {
		cross += (1.0 - ax / (len * 0.75)) * 0.55;
	}
	return cross * strength;
}

// -------- Star layer (3×3 cells, attributes from cell only) --------

vec3 star_layer(
	vec2 sample_p,
	float cell_world,
	float occupancy,
	float sigma_px,
	float mag_power,
	float flux,
	float halo_strength,
	bool do_spikes,
	uint salt,
	float rot_ang,
	float density_mod
) {
	if (occupancy < 0.0001 || flux < 0.0001) {
		return vec3(0.0);
	}
	vec2 rotated = rotate2(sample_p, rot_ang);
	float cell = max(cell_world, 0.5);
	vec2 inv_cell = vec2(1.0 / cell);
	vec2 scaled = rotated * inv_cell;
	ivec2 base = ivec2(floor(scaled));
	vec3 acc = vec3(0.0);
	float world_per_px = 1.0 / max(camera_zoom * sky_zoom, 0.0001);
	float thresh = clamp(occupancy * density_mod, 0.0, 0.35);

	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			ivec2 cell_id = base + ivec2(i, j);
			float h = hash01(cell_id, salt);
			if (h > thresh) {
				continue;
			}
			vec2 jitter = hash02(cell_id, salt + 3u);
			vec2 star_cell = vec2(cell_id) + jitter;
			vec2 star_rot = star_cell * cell;
			vec2 star_world = rotate2(star_rot, -rot_ang);
			vec2 d_world = sample_p - star_world;
			float dist_px = length(d_world) / world_per_px;

			float bright_norm = 1.0 - h / max(thresh, 0.001);
			float lum = pow(clamp(bright_norm, 0.0, 1.0), mag_power) * flux;
			vec3 col = star_colour_from_hash(hash01(cell_id, salt + 9u));

			float core = gaussian_core(dist_px, sigma_px);
			float contrib = core;
			if (halo_strength > 0.001) {
				contrib += moffat_halo(dist_px, halo_radius_px, halo_beta) * halo_strength * 0.22;
			}
			if (do_spikes && bright_norm > 0.55) {
				float ang = radians(spike_angle_deg);
				contrib += spike_term(d_world / world_per_px, spike_length_px, ang, spike_strength);
			}
			acc += col * lum * contrib;
		}
	}
	return acc;
}

// -------- Deep field --------

float noise2(vec2 p) {
	return texture(density_noise, p).r;
}

float band_profile(vec2 sample_p, out float dust, out float clump) {
	// Derive band angle / offset from field_seed.
	float ang = fract(field_seed * 0.00000173) * 6.2831853;
	float offset = (fract(field_seed * 0.00000291) - 0.5) * 8000.0;
	vec2 q = rotate2(sample_p, -ang);
	float lateral = (q.y - offset) / max(band_width * 14000.0, 100.0);
	float envelope = exp(-lateral * lateral);

	vec2 nuv = rotate2(sample_p, ang * 0.37) * (0.000035 * dust_scale);
	nuv += vec2(field_seed * 0.0000001);
	float n1 = noise2(nuv);
	float n2 = noise2(nuv * 2.17 + vec2(17.1, 3.3));
	float ridged = 1.0 - abs(n1 * 2.0 - 1.0);
	dust = pow(ridged, 1.6) * n2;
	clump = noise2(nuv * 0.55 + vec2(8.2, 1.7));
	return envelope;
}

vec3 deep_field(vec2 sample_p) {
	if (layer_band_on < 0.5 || unspace_mode > 0.5) {
		return vec3(0.0);
	}
	float dust = 0.0;
	float clump = 0.0;
	float envelope = band_profile(sample_p, dust, clump);
	float dust_mask = mix(1.0, 1.0 - dust * dust_intensity, envelope);
	float clump_term = mix(0.55, 1.0, clump) * band_clump + (1.0 - band_clump);

	vec3 band_col = vec3(0.55, 0.62, 0.85) * 0.045;
	vec3 warm_dust = vec3(0.55, 0.42, 0.32) * 0.02;
	vec3 glow = (band_col * clump_term + warm_dust * dust) * envelope * band_intensity;

	// Nebulae near the band.
	vec2 nuv = sample_p * (0.000028 * nebula_scale) + vec2(field_seed * 0.00000013);
	float n_a = noise2(nuv + vec2(0.2, 0.7));
	float n_b = noise2(nuv * 1.7 + vec2(4.1, 2.2));
	float neb_mask = smoothstep(0.62, 0.88, n_a) * envelope;
	float pick = fract(field_seed * 0.00000417);
	vec3 neb_a = vec3(0.35, 0.45, 0.85);
	vec3 neb_b = vec3(0.75, 0.35, 0.55);
	vec3 neb_c = vec3(0.45, 0.7, 0.55);
	vec3 neb_col = mix(neb_a, mix(neb_b, neb_c, step(0.66, pick)), step(0.33, pick));
	glow += neb_col * neb_mask * n_b * nebula_intensity * 0.08;

	return glow * dust_mask;
}

vec3 galaxy_layer(vec2 sample_p) {
	if (galaxy_strength < 0.001 || galaxy_frequency < 0.001 || unspace_mode > 0.5) {
		return vec3(0.0);
	}
	float cell = max(galaxy_cell_world, 100.0);
	ivec2 cell_id = ivec2(floor(sample_p / cell));
	float h = hash01(cell_id, 701u);
	if (h > galaxy_frequency) {
		return vec3(0.0);
	}
	vec2 jitter = hash02(cell_id, 707u);
	vec2 centre = (vec2(cell_id) + jitter) * cell;
	vec2 d = sample_p - centre;
	float ang = hash01(cell_id, 711u) * 6.2831853;
	vec2 r = rotate2(d, ang);
	float aspect = 0.35 + hash01(cell_id, 719u) * 0.5;
	float rad = 40.0 + hash01(cell_id, 727u) * 90.0;
	float dist = length(vec2(r.x, r.y / aspect)) / rad;
	float body = exp(-dist * dist * 2.2);
	vec3 col = mix(vec3(0.55, 0.6, 0.75), vec3(0.75, 0.55, 0.4), hash01(cell_id, 733u));
	return col * body * galaxy_strength * 0.12;
}

vec3 cluster_bonus(vec2 sample_p) {
	if (cluster_strength < 0.001 || cluster_frequency < 0.001 || layer_mid_on < 0.5) {
		return vec3(0.0);
	}
	float cell = max(cluster_cell_world, 100.0);
	ivec2 cell_id = ivec2(floor(sample_p / cell));
	float h = hash01(cell_id, 501u);
	if (h > cluster_frequency) {
		return vec3(0.0);
	}
	bool globular = hash01(cell_id, 509u) < globular_chance;
	vec2 jitter = hash02(cell_id, 513u);
	vec2 centre = (vec2(cell_id) + jitter) * cell;
	vec2 d = sample_p - centre;
	float world_per_px = 1.0 / max(camera_zoom * sky_zoom, 0.0001);
	vec3 acc = vec3(0.0);
	int count = globular ? 7 : 5;
	for (int i = 0; i < 7; i++) {
		if (i >= count) {
			break;
		}
		float fi = float(i);
		vec2 off = hash02(cell_id, 520u + uint(i) * 3u) - 0.5;
		float spread = globular ? 55.0 : 140.0;
		vec2 star_pos = centre + off * spread;
		float dist_px = length(sample_p - star_pos) / world_per_px;
		float lum = (globular ? 0.55 : 0.35) * cluster_strength * (1.0 - fi * 0.08);
		vec3 col = globular ? temperature_colour(0.25) : temperature_colour(0.75);
		acc += col * lum * gaussian_core(dist_px, globular ? 0.7 : 0.55);
	}
	if (globular) {
		float core_px = length(d) / world_per_px;
		acc += temperature_colour(0.2) * cluster_strength * 0.15 * moffat_halo(core_px, 14.0, 1.4);
	}
	return acc;
}

float haze_density_mod(vec2 sample_p) {
	if (unspace_mode > 0.5) {
		return 0.55;
	}
	float dust = 0.0;
	float clump = 0.0;
	float envelope = band_profile(sample_p, dust, clump);
	float dust_mask = mix(1.0, 1.0 - dust * dust_intensity * 0.85, envelope);
	return mix(0.55, 1.35, envelope * clump) * dust_mask;
}

// -------- Main --------

void fragment() {
	vec2 screen_px = UV * viewport_size;
	vec2 screen_offset = screen_px - viewport_size * 0.5;

	vec3 col = vec3(background);
	if (unspace_mode > 0.5) {
		col = mix(col, vec3(0.04, 0.035, 0.07), unspace_hue * 0.65);
	}

	vec2 deep_p = layer_sample(screen_offset, haze_scroll);
	col += deep_field(deep_p);
	col += galaxy_layer(deep_p);

	float haze_mod = haze_density_mod(deep_p);
	if (layer_haze_on > 0.5) {
		col += star_layer(
			deep_p, haze_cell_world, haze_occupancy, haze_sigma_px, haze_mag_power, haze_flux,
			0.0, false, 11u, 0.17, haze_mod
		);
	}
	if (layer_faint_on > 0.5) {
		vec2 p = layer_sample(screen_offset, faint_scroll);
		col += star_layer(
			p, faint_cell_world, faint_occupancy, faint_sigma_px, faint_mag_power, faint_flux,
			0.0, false, 23u, 0.41, 1.0
		);
	}
	if (layer_mid_on > 0.5) {
		vec2 p = layer_sample(screen_offset, mid_scroll);
		col += star_layer(
			p, mid_cell_world, mid_occupancy, mid_sigma_px, mid_mag_power, mid_flux,
			0.0, false, 37u, 0.73, 1.0
		);
		col += cluster_bonus(p);
	}
	if (layer_bright_on > 0.5) {
		vec2 p = layer_sample(screen_offset, bright_scroll);
		col += star_layer(
			p, bright_cell_world, bright_occupancy, bright_sigma_px, bright_mag_power, bright_flux,
			bright_halo, false, 53u, 1.11, 1.0
		);
	}
	if (layer_highlight_on > 0.5) {
		vec2 p = layer_sample(screen_offset, highlight_scroll);
		col += star_layer(
			p, highlight_cell_world, highlight_occupancy, highlight_sigma_px, highlight_mag_power,
			highlight_flux, highlight_halo, true, 71u, 1.57, 1.0
		);
	}

	if (unspace_mode > 0.5) {
		col *= unspace_dim;
	}

	// Tone map
	col = vec3(1.0) - exp(-col * exposure);

	// Ordered dither to break banding in dark gradients.
	float dither = fract(sin(dot(screen_px, vec2(12.9898, 78.233))) * 43758.5453);
	col += (dither - 0.5) / 255.0;

	if (layer_debug_grid > 0.5) {
		vec2 p = layer_sample(screen_offset, mid_scroll);
		vec2 g = abs(fract(p / mid_cell_world) - 0.5);
		float line = step(0.47, max(g.x, g.y));
		col = mix(col, vec3(0.2, 0.8, 0.3), line * 0.35);
	}

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
