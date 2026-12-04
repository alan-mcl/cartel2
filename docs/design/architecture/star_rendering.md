# Star rendering

This document records **what Cartel draws today** for stars and skies during near-orbit flight. It is the working baseline for further star work. Lore about individual systems stays in [planets.md](../../setting/planets.md); code paths and load order are summarised in [architecture.md](architecture.md).

## Scope

Cartel flight is **2D top-down** with a layered backdrop. Stars appear in three distinct roles:

| Role | Purpose | Tied to catalog? |
|------|---------|------------------|
| **Starfield** | Infinite procedural parallax wallpaper behind the play space | Per **star system** seed (not per sector; not from `stars.json`) |
| **Local star** | The sector’s sun: bright disc, corona, and driver for planet day/night | Yes — `sectors.json`, `stars.json`, `worlds.json` |
| **Companion stars** | Extra suns on the same sky ring (binaries, bright neighbours, story objects) | Partly — catalog stars or presentation-only overrides |
| **Parent body** | Distant gas giant or similar for moon sectors | Yes — `worlds.json` `parent_body`; not a star shader |

**Unspace** transit uses a dimmed starfield tint and does not spawn a local star. Volatile survey sites may spawn zero or one local star from grant-time data.

Positions for the local star (and backdrop layout that depends on it) are **visit-random** and are **not saved** between sessions.

**Physical distance** (`star_distance_au`) and **sky position** (annulus 7000–12000) are independent: AU drives apparent size and irradiance; screen position is layout only.

## Background starfield

The main scene mounts a **Starfield** `CanvasLayer` (`starfield.gd`, shader `shaders/starfield.gdshader`) behind the world canvas:

- One full-screen procedural pass: haze / faint / mid / bright / highlight star populations, a Milky Way-style band with dust lanes and faint nebulae, occasional clusters, and distant galaxy smudges.
- **Scroll** is the fraction of world motion a layer moves on screen (`0` = screen-locked, `1` = world-locked). Starting Rich values: haze `0.0075`, faint `0.025`, mid `0.05`, bright `0.10`, highlight `0.20`. Stars are hashed in layer space so a region reproduces when the camera returns.
- Stars are sized in **screen pixels** (Gaussian core ≈ 0.5–0.7 px) and calibrated at flight zoom `0.72`. Brightness uses a power-law magnitude curve; colour uses a cool-biased black-body tint.
- **Presets** live in [`data/starfield/presets.json`](../../../data/starfield/presets.json) (`clean`, **`rich`** flight default, `expansive`). Schema, ranges, and occupancy / footprint rules are in `starfield_params.gd`. Projection maths and FNV system seeds are in `starfield_projection.gd`.
- **Per system:** `WorldController` sets the sky key from the sector’s `star_system` (volatile sites use their source system, else `deep_space`). The seed is derived, not saved.
- **Unspace:** `set_unspace_mode` dims the field, shifts hue toward blue-violet, and suppresses the band / nebulae so the topo backdrop owns the view.

The starfield does **not** list named stars from `stars.json`. PNG tiles under `assets/space/` remain only as a harness A/B reference (`legacy_tiled_starfield.gd`).

## Physical size and brightness

Resolution lives in **`StarAppearance`** (`star_appearance.gd`); **`LocalStar`** applies the result to the shader.

### Apparent diameter

Small-angle form (degrees):

`angular_diameter_deg = 0.533 × radius_solar / distance_au`

World disc radius (presentation scale):

`physical_disc_radius = star_size_scale × radius_solar / distance_au`

Default **`star_size_scale`** is **24** (Sun at 1 AU → disc radius 24 world units). Luminosity and temperature do **not** change physical disc size.

Optional **`disc_radius`** on a world or presentation-only companion overrides the **displayed** disc only; **`physical_disc_radius`** is still computed for reference.

### Irradiance and on-screen brightness

Physical irradiance (also used for the planet):

`irradiance = luminosity / distance_au²`

The visible star uses a compressed tone map on that value:

`apparent_brightness = 1 − exp(−clamp(brightness_scale × irradiance^brightness_exponent, min, max) × exposure)`

Planet **`PlanetBackdrop.set_sun`** passes **raw irradiance** and temperature colour from **`LocalStar.get_illumination()`** into the globe shader (`sun_intensity`), not the tone-mapped star-disc brightness. Shaders compute physical day/night contrast from that value, then **`PlanetExposure`** applies a separate **display exposure** (`2.5 / irradiance^0.75`, clamped) and chroma-preserving Reinhard tone map so close orbits do not clip white and distant orbits stay readable without matching 1 AU noon brightness. A Sol–Pluto dayside (~900× less light) lands in a dusk band against 1 AU midday; near-orbit worlds still hit the minimum exposure clamp. City night lights on the system planet are added after tone mapping. **Debris asteroids** (`AsteroidView`) use the same irradiance contract with slightly stronger night fill, **`asteroid_display_exposure`** (extra boost when irradiance **&lt; 0.05**), and a small post-tonemap lift in the shader for outer-belt sprites.

Missing **`radius_solar`**, **`luminosity`**, or **`temperature_k`** fall back to 1.0, 1.0, and 5800 K. **`spectral_class`** does not invent those numbers; it selects visual presets only.

## Local star (primary sun)

Each loaded 3-space sector (and volatile sites that grant a star) spawns one **LocalStar** node (`local_star.gd`, shader `shaders/local_star.gdshader`).

### Shader layers

Additive **canvas_item** shader on a white quad scaled to **`2 × disc_radius × corona_radius_multiplier`** world units:

1. **Disc** — temperature colour, saturation, limb darkening, subtle procedural surface variation (fades on small discs). Drawn with **`blend_mix`** and **alpha 1** across the photosphere so the starfield does not show through. Limb darkening tints rgb only. The corona uses the same mix blend outside the disc (additive glow cannot cover the background).
2. **Inner glow** — concentrated halo just outside the disc (weaker than the disc edge so the body reads solid).
3. **Outer corona** — radial falloff; brightness follows **`apparent_brightness`** so high-luminosity stars stay visible when the physical disc is tiny.
4. **Optional activity** — restrained **flares** for emission-type spectral classes (e.g. `…Ve`); **diffraction spikes** off unless explicitly enabled on the star data.

**`spectral_class`** (and optional world **`preset`**) pick default corona multiplier, limb strength, and activity flags. Giants (luminosity class I–III in the class string, or **`radius_solar ≥ 5`**) use a broader corona preset on top of the spectral letter.

Draw order: **`z_index -40`** (in front of the planet backdrop at `-50` so the sun reads clearly at the rim of the sky).

### Placement

On each sector load, `WorldLoader` picks a position on an annulus:

- Radius **7000–12000** world units from the origin (planet at centre).
- At least **800** units from the jump gate.
- Prefer directions where the star is **not** almost behind the planet as seen from the dock reference (habitat on the orbital ring); up to 48 random tries, then best-effort scoring.

### Data merge

| Source | Fields used for rendering |
|--------|---------------------------|
| `sectors.json` | `star` (catalog name, if set), `star_system`, **`star_distance_au`** |
| `stars.json` | **`luminosity`**, **`temperature_k`**, **`radius_solar`**, **`spectral_class`** |
| `worlds.json` → **`star`** | Optional **`disc_radius`**, **`preset`**, **`flares_enabled`**, **`spikes_enabled`**; temperature/luminosity hints until merged from catalog |

`WorldLoader._presentation_star_block` overwrites world **`luminosity`**, **`temperature_k`**, and **`spectral_class`** from `stars.json` when the primary catalog star resolves.

### Planet lighting

Only the **primary** local star feeds **`PlanetBackdrop.set_sun`** today. **`get_illumination()`** returns world position, raw irradiance, colour, distance, and luminosity for future multi-star lighting.

Companion stars and the parent body do **not** alter the planet terminator.

## Companion stars

Optional **`companion_stars`** on a `worlds.json` row spawn additional **LocalStar** nodes using the same renderer:

- **Sky position**: same annulus distance as the primary, bearing **primary angle + `separation_deg`**.
- **Catalog entry**: `{ "star": "<stars.json name>", "separation_deg": … }` — full catalog facts; disc size from **`radius_solar / distance_au`** (companion **`distance_au`** optional on the entry, else the sector primary distance).
- **Presentation-only**: `{ "name", "temperature_k", "luminosity", "disc_radius", "separation_deg" }` (e.g. **The Widow** at Tycho).

Companions are target-lockable **stars**; they are not second light sources for the globe.

## Parent body (non-star backdrop)

Moon sectors may define **`parent_body`**. Default **`renderer` `procedural`**: **SkyParentBody** at **`z_index -60`**. **`renderer` `textured`** with **`texture_sector`** draws **PlanetBackdrop** at the same bearing using another sector’s albedo/night maps (distant globe only; no City-Mall labels). Local **`planet`** may use **`renderer` `procedural`** at the origin (`z_index -50`) for gas-giant sectors such as Vulcan Research Station. Disc shading uses the same **`sun_irradiance`**, **`display_exposure`**, and tone-map path as textured globes (`PlanetExposure`), with **`PlanetBackdrop.sun_direction_canvas_from_star`** on the primary star’s visit-random position. Procedural slots call **`set_sun`** after **`LocalStar`** spawns so the terminator tracks the visit-random bearing.

## Volatile translation sites

Grant-time star setup may enforce a minimum **`disc_radius`** for visibility; otherwise the same **`StarAppearance`** path applies.

## Draw order (back → front)

1. Starfield `CanvasLayer` (layer `-100`) → parent body (`-60`) → planet (`-50`) → local star and companions (`-40`) → gameplay entities.

## Out of scope (today)

- Named constellations or catalog stars drawn into the wallpaper.
- **Multi-star** planet illumination (interface prepared via **`get_illumination()`**).
- Ephemeris or time-varying binary separation.
- Motion streaks, twinkling, or per-world JSON sky overrides.

## Inspection and tuning

- **Starfield harness** — `./scripts/dev/starfield_harness.sh` (presets, live sliders, virtual flight/cruise, **B** blink to legacy tiles, layer solo; **F6** on `starfield_harness.tscn`)
- **Capture / parallax probe** — `./scripts/dev/starfield_capture.sh` (writes PNGs under `user://starfield_captures/`; not part of CI)
- **System sandbox** — **F9** opens the same tuning panel over a live sector
- **Star rendering harness** — `./scripts/dev/star_rendering_harness.sh` (pick any catalog star, AU distance, companions; **F6** on `star_rendering_harness.tscn`)
- **System render tester** — `./scripts/dev/system_render_tester.sh`
- **Parent body harness** — `./scripts/dev/parent_body_harness.sh`

Implementation: `starfield.gd`, `starfield_params.gd`, `starfield_projection.gd`, `shaders/starfield.gdshader`, `star_appearance.gd`, `planet_exposure.gd`, `local_star.gd`, `world_loader.gd`, `planet_backdrop.gd`, `sky_parent_body.gd`, `tests/test_starfield.gd`, `tests/test_star_appearance.gd`, `tests/test_sky_backdrop.gd`.
