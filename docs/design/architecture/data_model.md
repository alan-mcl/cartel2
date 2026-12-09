# Data model

JSON catalog schemas and runtime types for this game. For setting intent beyond what is catalogued today, see [overview.md](../../setting/overview.md).

Machine-readable schema files live under `data/catalog/schema/`; generated field tables are in [catalog_schema.md](catalog_schema.md). Regenerate typed records and validators with `python3 scripts/tools/generate_catalog_records.py`.

Full assembly design: [ship_assembly.txt](ship_assembly.txt).

## Catalog files

All catalog arrays are indexed by string `id` at load time. Duplicate ids log errors.

| File | Format | Purpose |
|------|--------|---------|
| `chassis.json` | array | Hull frames with mount envelopes |
| `modules/*.json` | array per category | All installable equipment split by `category` under `data/catalog/modules/` |
| `ammunition.json` | array | Ammunition type definitions (mass, cost) |
| `ships.json` | array | Manufacturer templates (recommended module loadouts) |
| `player.json` | object | New-game template: starting sector, credits, owned ship instances |
| `backgrounds.json` | object | New-game kits: starting habitat, ships, reputation, sanctions; optional `developer_only` hides a kit when export feature `release` is active |
| `portraits.json` | object | Ordered `res://` paths for New Game portrait pickers (required for Web; kept in sync with `assets/ui/portraits/` by `validate_catalog_refs.py`) |
| `habitats.json` | array | Orbital habitats and building lists |
| `buildings.json` | array | Visit locations within habitats |
| `sectors.json` | array | Sector identity, bounds, spawn (mappings synthesized from `routes.json`) |
| `routes.json` | array | Public Unspace trade network (undirected edges, friction, `translations[]` per edge) |
| `economies.json` | array | Per-sector production/consumption profiles and network tier |
| `unspaces.json` | array | N-space transit layouts (depth, spawn, world link) |
| `worlds.json` | object keyed by sector/unspace id | Orbital and 4-space entity layouts |
| `interactables.json` | array | Interaction definitions |
| `commodities.json` | array | Trade goods (mass, base_price) |
| `fuels.json` | array | Fuel chemistries (propulsion and reactor) and daily price bounds |
| `traffic.json` | object | In-system NPC traffic tuning (LOD, roles, cruise fraction) |
| `corporations.json` | array | Megacorporation identity (`id`, `name`, `callsign_prefix`, `ad_voice`, `trade`, `brands`, `description`) |
| `corporate_office_ticker.json` | object | Shared SKU/brand/job/recruitment templates keyed by `ad_voice` |
| `corporate_presence.json` | object | Per-sector corporate share percents (sum 100; all corps > 0) |
| `passenger_missions.json` | object | Passenger charter roles, descriptions, and pay tuning |
| `freight_missions.json` | object | Freight charter cargos, descriptions, and pay tuning |
| `scan_missions.json` | object | Scan charter types, pay, and desk tuning |
| `bounty_missions.json` | object | Bounty charter tuning and target templates |
| `retrieval_missions.json` | object | Retrieval charter specimen types, pay, and desk copy |
| `volatile_sites.json` | object | Off-network sites granted by scan, bounty, and retrieval charters (`sites`) |
| `sanctions.json` | object | Infraction definitions referenced by backgrounds |
| `stars.json` | object | Background star names for volatile sites and ticker tokens |
| `message_emitters.json` | array | Weighted flavour pools for headline and gossip tickers |
| `plotlines.json` | array | Background arc state machines (states, transitions, optional ticker lines and desk gigs) |
| `celebrity_pilots.json` | array | Celebrity pilots for tickers and hub encounters (signature ships, livery) |
| `encounters.json` | object | Random encounter definitions (`chance`, `encounters[]` effects by location class) |
| `share_market.json` | object | Share dealing spread, drift clamp, dividend yield, shareholder tiers (including `credit_rate_discount`), and per-corporation nominal prices |
| `commercial_credit.json` | object | Reputation bands, min draw, term days, overdue rate factor, and reputation-from-profit threshold for commercial advances |
| `tutorial_tips.json` | array | First-encounter tutorial cards (triggers, optional UI anchors, title/body copy) |

Loader: `scripts/gameplay/catalog.gd` - `Catalog.load_default()`. Modules merge from `data/catalog/modules/*.json` into `ModuleDef` records; `AssembledShip.installed_modules[].data` is `ModuleDef`. `chassis.json` materialises as `ChassisDef`; `AssembledShip.chassis_def` is the single chassis source after assembly (gameplay reads the record; dictionary `to_dict()` is for UI boundaries only). `commodities.json` and `economies.json` materialise as `CommodityDef` / `EconomyDef`; `economies.json` `produce`/`consume` object keys are schema-validated against commodity ids. `fuels.json` materialises as `FuelDef`. `unspaces.json` materialises as `UnspaceDef` (nested `spawn`, `gst`, and `field` blocks stay dictionaries; completeness validated in `validate_catalog_refs.py`). Typed getters (`get_module_def`, `get_chassis_def`, `list_module_defs`, `get_unspace_def`, `get_fuel_def`, …) are preferred in assembly/combat/sensors; dictionary getters still return `to_dict()` for presentation UI. `worlds.json`, `buildings.json`, `traffic.json`, and `interactables.json` stay open for hand-edited fields and records; CI must not fail solely because a new key or an unwired id appears there. `backgrounds.json`, `scan_missions.json`, `bounty_missions.json`, `retrieval_missions.json`, `volatile_sites.json`, `sanctions.json`, and `stars.json` load as indexed dictionaries. `stars.json`, `message_emitters.json`, `plotlines.json`, `celebrity_pilots.json`, and `tutorial_tips.json` stay dictionaries; `validate_catalog_refs.py` checks their shape, ids, and ticker placeholders (plotline transition and gig shape when entries exist; tutorial tips also check `{key:action}` tokens against `project.godot` input actions). File order in `tutorial_tips.json` is preserved for presentation when several tips queue together.

## ID conventions

- Lowercase snake_case: `proxima_habitat`, `hw_sundancer_compact`, `flare_on_ss_1`.
- Habitat ids match dock `location_id` on owned ships when parked.
- Sector ids in `worlds.json` keys must match `sectors.json` ids.
- World entity ids are unique within a sector layout; interactable ids reference `interactables.json`.

## Ship construction model

```
Chassis (envelope + mounts)
  └── installed modules (slot → module_id)
        └── aggregated capacities + derived flight stats
              └── operating state (power, fuel, compute - in flight)
```

**Static fitting** validates mount compatibility, mass limit, and volume. **Operating overload** (e.g. weapons drawing more power than the plant generates while firing) is allowed at install time; `ShipOperations.tick` resolves power/fuel/compute during flight.

### `chassis.json`

| Field | Type | Description |
|-------|------|-------------|
| `id` | string | |
| `name` | string | |
| `maker` | string | Corporation name |
| `mass` | number | Hull structural mass (tonnes) |
| `hits` | number | Base structural integrity |
| `mass_limit` | number | Maximum configured ship mass (tonnes) |
| `volume` | number | Internal volume envelope (m³) |
| `maneuver` | string | `low` \| `medium` \| `high` → rotation and damp |
| `mounts` | object | Mount category → count (e.g. `main_engine: 1`, `system: 5`) |
| `hull_color` | string | HTML colour kept as identity metadata (livery). Hull sprites render at `Color.WHITE`; this field does not tint the sprite |
| `sprite` | string | `res://` path to hull art |

### `modules/*.json`

Common fields (omit zero-valued properties):

| Field | Type | Description |
|-------|------|-------------|
| `id` | string | |
| `name` | string | |
| `maker` | string | |
| `category` | string | See categories below |
| `mount` | string | Single required mount category |
| `mounts` | string[] | Optional; when present, module may install in any listed mount (tried in order for auto-assignment) |
| `mass` | number | Tonnes |
| `volume` | number | m³ |
| `cost` | number | Yard purchase price |
| `description` | string | |
| `capabilities` | string[] | Optional feature tags aggregated onto `AssembledShip` (e.g. `basic_hud`, `local_sensor`; cargo bays: `refrigerated`, `biohazard`, `compute_integrated`, `secure_cargo`, `military_grade`, `life_support_integrated`) |

Commodity records (`commodities.json`) may include optional `requires_capabilities` (same cargo flags; AND semantics on the ship). Exchange buys enforce them; sells do not.

Category-specific fields include `thrust`, `max_speed`, `boost_multiplier`, `fuel_consumption`, `power_generation`, `power_demand`, `engine_type` (propulsion: `chemical` | `hydro_thermal` | `electric_plasma` | `direct_fusion` | `antimatter` | `gravitic` | `integrated_sail`), `compute_capacity`, `compute_demand`, `core_type` (computer: `silicon` | `photon` | `quantum`), `plant_type` (power), `life_support_capacity`, `cargo_capacity`, `fuel_capacity`, `hits` (armour), weapon stats, `ammunition_capacity` (object keyed by ammo type), etc. Hyperdrive modules use `power_demand` and `compute_demand` as the one-shot spool spike checked by [`Hyperdrive`](../../../scripts/gameplay/hyperdrive.gd); they do not draw power or compute during normal flight.

**Categories in current JSON:** `propulsion`, `power`, `computer`, `life_support`, `sensor`, `navigation`, `hyperdrive`, `weapon`, `armour`, `cargo`, `fuel`, `ammunition`, `shield`, `point_defence`, `cyber_defence`, `transponder`. Each category is a file under `data/catalog/modules/`.

Use `"mount": "system"` (or another single mount) for modules with one home. Use `"mounts": ["other", "light_weapon", …]` when a part can fit multiple slot types. Omit both for Other-only modules (`ShipAssembler.module_mounts()` defaults to `["other"]`).

### `ships.json` (template)

| Field | Type | Description |
|-------|------|-------------|
| `id` | string | Template id |
| `name` | string | |
| `maker` | string | |
| `chassis` | string | Chassis id |
| `modules` | string[] | Recommended module ids (assigned to slots at new game) |

### Slot naming

Mounted modules use `{mount_category}_{n}` (e.g. `main_engine_1`, `system_3`, `light_weapon_1`).

**Other** slots (`other_{n}`) hold volume-only modules (cargo, fuel, armour, magazines). Chassis `utility` counts are merged into `system` in the current catalog.

### `player.json`

```json
{
  "starting_sector": "proxima",
  "credits": 3000,
  "gst": {
    "year": 2646,
    "month": 1,
    "day": 1,
    "hour": 8,
    "minute": 0,
    "second": 0
  },
  "ships": [ /* owned instances */ ]
}
```

New Game reads this template once; runtime progress is stored in save slots under `user://saves/`.

### Owned ship instance

| Field | Type | Description |
|-------|------|-------------|
| `id` | string | Unique instance id |
| `name` | string | Optional given ship name (distinct from pilot callsign) |
| `registration` | string | Vessel registration number (`VR-{PREFIX}-{NNNN}`) |
| `template_id` | string | Reference to `ships.json` |
| `chassis_id` | string | Fixed chassis |
| `modules` | array | `{ slot, module_id }` installed configuration |
| `fuels` | object | Map of fuel chemistry id → stored units (every chemistry required by the fitted drive and/or reactor) |
| `ammunition` | object | `{ ammo_type_id: qty }` |
| `cargo` | object | `{ commodity_id: qty }` per-ship hold |
| `cargo_cost_basis` | object | `{ commodity_id: total_credits_paid }` for average cost display; missing on legacy loads |
| `location` | string | `"aboard"` or habitat id |

Save v1 ships with `engine_id` / `armour_id` are migrated on load to `main_engine_1` / `other_1`. Legacy `internal_*` and `utility_*` slot names migrate to `other_*` / next free `system_*`.

- **aboard** - ship the player flies in orbit.
- **habitat id** - parked at that habitat; persists across sector jumps.

## Runtime ship types

| Type | File | Role |
|------|------|------|
| `OwnedShip` | `owned_ship.gd` | Persistent configuration + inventories |
| `AssembledShip` | `assembled_ship.gd` | Resolved modules, capacities, capabilities, envelope, derived stats |
| `ShipOperatingState` | `ship_operating_state.gd` | Transient power/fuel/compute state |
| `ShipAssembler` | `ship_assembler.gd` | Assemble, validate install, derive stats |
| `ShipOperations` | `ship_operations.gd` | In-flight operating tick |
| `ShipAssembly` | `ship_assembly.gd` | Fitting gameplay (buy/sell/install/remove/refuel) |
| `TrafficDirector` | `traffic_director.gd` | Spawns/ticks ephemeral NPC fleet in 3-space |
| `TrafficActor` | `traffic_actor.gd` | Single NPC ship AI + operating state |

### Capabilities (flight UI)

`ShipAssembler` unions each installed module's `capabilities[]` onto `AssembledShip.capabilities`. Presentation code calls `AssembledShip.has_capability(id)` to gate HUD features:

| Capability | Typical grantor | Unlocks |
|------------|-----------------|---------|
| `basic_hud` | any computer module (temporary gate) | Speed/heading, fuel/power, GST clock |
| `local_sensor` | `hg_hermes_n6` (nav packages) | North-up local-space radar panel |
| `local_system_waypoints` | `hg_hermes_n6` | Edge arrows toward habitat, jump gate, or exit portal |
| `sensor_read_beacons` | `hg_hermes_n6` | HUD transponder labels for NPC ships and named landmarks |
| `4_space_topology` | `hg_hermes_n6` | Unspace exit portal radar dot, edge arrow, and label (4-space only) |

Life support modules include cabin volume in `volume` (seats or bunks, not a recycler rack). Optional flags: `ls_habitat` (live-aboard bunks; **absence means transport seating**), plus `ls_comfort` / `ls_luxury` for future hospitality gameplay. Do not add `ls_transport`. A5 bar is reserved for later. Crew capacity is 1–6.

Capability gating is install-based; compute overload degradation is deferred.

### Transponder (Article 19)

In-system ships require an installed `vessel_registration_beacon` (`category: transponder`). When powered in flight, the beacon broadcasts hull registration and pilot callsign; optional ship name and (NPC-only) corporate affiliation may be included. Reader capability `sensor_read_beacons` replaces always-on world labels with HUD overlay text.

### Derived flight stats

`ShipAssembler.derive_stats` uses **loaded mass** = dry module mass + fuel mass + cargo mass + ammunition mass:

- `forward_thrust` = engine thrust / loaded_mass × scale
- Maneuver rotation/damp from chassis tier
- Boost speed capped at 980 km/s

### Operating state (in flight)

`ShipOperations.tick` each physics frame:

- Allocates power by priority (life support + propulsion critical; sensors/computer high; weapons normal)
- Consumes propulsion fuel from `owned.fuels` while thrusting; fission and fusion plants consume their chemistry in flight at roughly one tenth of a typical drive burn rate. Direct-fusion drives and fusion plants share the `fusion` pool. A dry reactor contributes no megawatts.
- Sets `thrust_factor` when propulsion fuel is empty or power deficit; sail and gravitic hulls still need reactor fuel when a fission or fusion plant is fitted

Fuel lives on the owned ship. Heat/signature simulation is deferred beyond the current build.

## `player.json` and session

`GameSession` (`scripts/gameplay/game_session.gd`):

| Field | Description |
|-------|-------------|
| `owned_ships` | `OwnedShip[]` - each carries its own `cargo` |
| `spare_parts` | `{ module_id: qty }` uninstalled modules in player inventory |
| `hull` / `max_hull` | Hull stress during 4-space (from chassis + armour hits) |
| `gst_seconds` | Elapsed GST since 1 January Q1, year 0 (float; persisted in saves) |
| `run_seed` | Per-save int mixed into daily procedural rolls (e.g. passenger charter boards); set on new game |
| `share_holdings` / `share_cost_basis` | On `PlayerState`: corporation id → share count / total credits paid for the lot |
| `commercial_advances` / `next_advance_id` / `reputation_profit_remainder` | On `PlayerState`: open credit advances, id counter, and remainder toward the next reputation point from realised profit |
| `share_events` / `share_dividend_week` | On `WorldPresence`: active market event records; last GST week dividends were settled |

Cargo is **per ship**, not session-wide. Exchange buy/sell targets the selected docked ship (defaults to `current_ship_id`). Corporate share rules: [shares.md](../content/shares.md).

### Galactic Standard Time

| Type | File | Role |
|------|------|------|
| `GalacticCalendar` | `galactic_calendar.gd` | 364-day GSC math, timestamp formatting |
| `Simulation` | `simulation.gd` | Central tick owner: GST advance plus subsystem registry |
| `SimClock` | `sim_clock.gd` | Real-time and unspace GST advance (no subsystem dispatch) |
| `SimSubsystem` | `sim_subsystem.gd` | Base contract: `on_tick`, `on_hour`, `on_day`, `on_event`, save hooks |
| `EconomySubsystem` | `economy_subsystem.gd` | Reposts market quotes on day rollover |
| `ShareMarketSubsystem` | `share_market_subsystem.gd` | Settles weekly corporate dividends on day rollover |
| `ShareMarket` / `ShareholderStanding` | `share_market.gd` / `shareholder_standing.gd` | Quotes, dealing, dividends, events; tier gates |
| `CreditSubsystem` / `CommercialCredit` | `credit_subsystem.gd` / `commercial_credit.gd` | Daily interest and collection; draw/repay; published profit liabilities |
| `GameClock` | `game_clock.gd` | Facade over `Simulation` for tests and legacy callers |

`Simulation.step` runs from `main.gd` when the game is active and GST is not frozen (menus, game menu / pause overlay, settings overlay, save/load overlay, jump picker, tutorial cards). Habitat UI keeps GST running at 1:1 while docked unless the game menu or a tutorial card is open.

**Sector mapping time fields** (on each object in `sectors.json` → `mappings[]`):

| Field | Type | Description |
|-------|------|-------------|
| `entry_seconds` | number | GST consumed when translating into unspace on this route |
| `exit_seconds` | number | GST consumed when emerging at the destination |
| `time_jitter` | number | ± fraction applied to each lump (e.g. `0.08` → ±8%) |

**Unspace GST** (required on each `unspaces.json` entry under `gst`): `pulse_min`, `pulse_max`, `stretch_min`, `stretch_max`, `slip_chance`, `slip_min`, `slip_max` - control irregular time flow while flying in N-space. Deeper layers tune these per entry in catalog data; `SimClock` does not scale GST by route `n`.

### `unspaces.json`

One entry per implemented N-space depth (`n` unique, `n >= 4`). `Catalog.get_unspace_for_n(n)` resolves the layout used when a route selects that depth.

| Field | Type | Description |
|-------|------|-------------|
| `id` | string | Stable id; must match a key in `worlds.json` |
| `n` | int | N-space depth (4 = shallowest implemented layer) |
| `name` | string | Display name |
| `orbit_name` | string | HUD location label while in transit |
| `play_bounds` | number | Radial play disk (same role as sector `play_bounds`) |
| `spawn` | object | `{ x, y }` entry position hint |
| `gst` | object | Irregular GST pulse tuning (see above) |
| `field` | object | Procedural mesh and inhabitants (below) |

**`field` blocks:**

| Block | Purpose |
|-------|---------|
| `palette` | Colour keys for topo fill and portal (`peak`, `trough`, `portal_*`, …) |
| `topo` | Scatter/Delaunay mesh: `seed_salt`, `fov_vertex_count`, `scatter_margin`, `quad_merge_chance`, `height_scale`, `vertex_count_min`, `vertex_count_max` (raised per N so density stays consistent with the enlarged rim guard scatter disc), `min_dist_factor`, `default_zoom` |
| `portal` | Exit interactable: `interactable`, `interact_radius`, placement fractions (`origin_min_fraction`, `origin_max_fraction`, `spawn_separation_fraction`, `score_spawn_weight`) |
| `inhabitants` | Optional Ascidian spawn tuning (`count_min`/`max`, speed/radius ranges, wander fraction, …) |

### Ship assembly (`ShipAssembly`)

- `buy_part` / `sell_part` - yard stock ↔ credits ↔ `spare_parts`
- `install_module` / `remove_module` - any compatible slot; validates mass/volume/mount
- `refuel_ship` / `rearm_ship` / `repair_ship` - top up fuel, ammunition, or repair damage toward a fill ratio (default 1.0 = full) for credits; quotes accept the same optional ratio
- `preview_stats` / `get_engineering_block` - configuration + engineering readout for shipyard UI

Chassis is **fixed**; undock is allowed even with incomplete fits (no thrust without engine/fuel).

## Save files

Three slots at `user://saves/slot_1.json` … `slot_3.json`. `SaveStore.SAVE_VERSION` = **3**.

```json
{
  "version": 3,
  "game_version": "DEV",
  "saved_at": "2026-09-01T12:00:00Z",
  "player": { "name": "Jane Doe", "callsign": "Vixen" },
  "session": { /* GameSession.to_dict() - includes spare_parts */ },
  "ships": [ /* OwnedShip.to_dict() - modules, cargo, fuel, ammunition */ ],
  "flight": { "x": 0, "y": 0, "vx": 0, "vy": 0, "facing": -1.57 },
  "subsystems": {
    "economy": { "version": 1, "data": {} },
    "missions": { "version": 8, "data": {} }
  }
}
```

Each `subsystems` entry is subsystem id → `{ "version": <subsystem save_version>, "data": <subsystem.to_dict()> }`. [`Simulation.apply_save`](../../../scripts/gameplay/simulation.gd) migrates when the stored version is older than the code, loads as-is when equal, and discards the payload when the stored version is newer than the code (fail closed).

Versions **1** and **2** saves are still accepted; version 2 introduced per-ship fuel pools; version 3 adds the `subsystems` envelope. Legacy `session.cargo` migrates onto `current_ship_id` on load.

**Not saved:** catalog data, derived `AssembledShip` / `ShipStats` (recomputed on load), or ephemeral Unspace flux, folds, shards, or ascidian hazards.

## In-system NPC traffic (3-space)

Ephemeral civilian ships in sector orbit only (not Unspace). Implemented by `TrafficDirector` + `TrafficActor` in `scripts/gameplay/`, presented by `NpcShip` in `scripts/presentation/`.

- Density scales with `population_billions` on each sector (see `planets.md` lore). Proxima ≈ 100 ships at population max (`near_count_max + far_count_max`); full simulation capped by `sim_slot_max`.
- Initial spawn places trip roles (`transit`, `shuttle`, `dock_cycle`) 15–85% along origin→destination with lateral offset; `loiter` / `runabout` scatter near the jump gate and orbitals (not habitat). Cycle replacements still spawn at origin waypoints.
- Each actor uses a real `OwnedShip` assembled from manufacturer templates (`pegasus_p101`, `flare_on_ss`) and ticks `ShipOperations` + `ShipWeapons` (fuel, power, ammo).
- Roles: `transit`, `shuttle`, `loiter`, `runabout`, `dock_cycle` - tuned in `traffic.json`. Trip roles share one lifecycle: origin → destination (habitat, gate, or unnamed orbital) → despawn → fresh origin.
- Completing a route (habitat, gate, or orbital), running dry, or leaving bounds **retires** the sprite; the director spawns a fresh replacement so fleet density stays constant.
- Provoked combat only: NPCs engage or flee. Player and NPC shots apply hull damage through `GameSession.apply_combat_hit`. At 0 Hits, thrust and weapons cut off. Docking repairs hull and system integrity.
- Sensor HUD: undetected NPCs are hidden (no sprite, no radar blip). Detected ships, and landmarks, orbitals, and debris, show on the local radar. See the sensor section in [architecture.md](architecture.md).

### `traffic.json`

| Field | Type | Description |
|-------|------|-------------|
| `near_lod_radius` | number | Legacy distance hint; presentation and full sim follow `sim_slot_max` |
| `sim_slot_max` | number | Max ships with full systems tick + `NpcShip` physics (default ~20) |
| `sim_slot_hysteresis` | number | Distance grace (m) to keep a slot when a ship was previously slotted |
| `sensor_contact_radius` | number | Minimap blip range for NPC ships (typically ~gate radius) |
| `cruise_speed_fraction` | number | Peaceful cruise cap as fraction of assembled hull `max_speed` (e.g. 0.33) |
| `cruise_speed_jitter` | number | Per-ship multiplier spread around cruise fraction (e.g. 0.2 → ~26–40% of max) |
| `waypoint_weight_habitat` / `jump_gate` / `orbital_each` | number | Weighted pick for trip origin/destination and loiter/runabout anchor bias |
| `route_lateral_offset_min` / `route_lateral_offset_max` | number | Perpendicular scatter for mid-route arrival spawn |
| `local_scatter_radius_min` / `local_scatter_radius_max` | number | Ring offset for loiter/runabout arrival spawn near gate/orbitals |
| `near_count_min` / `max` | number | Near-LOD fleet size range (log-scaled by population) |
| `far_count_min` / `max` | number | Far-LOD fleet size range |
| `role_weights_default` | object | Role spawn weights |
| `sector_overrides` | object | Per-sector role weight overrides |
| `role_ship_templates` | object | Template id(s) per role |
| `callsign_prefixes` | object | Hull template id → registration prefix (`VR-{prefix}-{NNNN}`) |
| `independent_weight` | number | Fraction of NPC traffic assigned `Independent Operator` (default 0.30) |
| `affiliations` | array | Independent operator only (`kind: independent`). Corporate identity lives in `corporations.json`. |
| `independent_callsigns` | array | Full personal pilot callsigns for independents and New Game defaults |
| `independent_callsign_prefixes` / `independent_callsign_roots` | array | Optional combinatoric parts (`{Prefix} {Root}`) when both are non-empty |
| `vanity_ship_names` | array | Hull given names; always assigned to independent operators, never to corporate |

**NPC identity:** corporate ships broadcast `{TICKER}-{NNN}` callsigns (e.g. `HW-447`) and affiliation only - no hull name. Corporate affiliation is weighted by `corporate_presence.json` for the current sector (`CorporatePresence.pick_corporation`). Independent ships always receive a name from `vanity_ship_names` and a personal callsign from the independent lists. Player callsign at New Game is pre-filled from `independent_callsigns` but remains editable.

### `corporations.json` and `corporate_presence.json`

| Field | File | Description |
|-------|------|-------------|
| `id` | corporations | Lowercase snake_case corporation id |
| `name` | corporations | Display name (transponder affiliation) |
| `callsign_prefix` | corporations | Stock ticker for `{TICKER}-{NNN}` callsigns |
| `ad_voice` | corporations | Office ticker tone: `polished`, `blunt`, `cheerful`, `severe`, `slick`, or `courtly` |
| `trade` | corporations | One-sentence trade advertising line for corporate office ticker |
| `brands` | corporations | Three to five non-SKU advertising labels (services, franchises, desks); must not duplicate catalogue module or ship `name` or `brand` |
| `description` | corporations | Player-facing corporate write-up (sourced from setting prose; shown in habitat libraries) |
| `desks` | corporations | Optional extra office desks beyond the shared charter board. At most one entry. `translation_solutions` sells private translations; `commercial_credit` offers unsecured advances |
| `translation_max_n` | corporations | Deepest N that desk lists before the Proxima-scale 9-space bump. Required when `desks` includes `translation_solutions`; integer 4–8 |
| *(sector id)* | corporate_presence | Key matching `sectors.json` |
| *(corp id)* | corporate_presence | Percent share of **corporate** traffic on that world (not including independents) |

After adding a corporation, run `python3 scripts/tools/generate_corporate_presence.py` to insert a presence row for any **new** sector id only; hand-tune weights in `corporate_presence.json`. The script does not rewrite existing sector rows.

**Translation solutions** (`TranslationMarket`, save key `translation_market`, version 1) are a daily offer list per building (`offers_by_building`, `generated_day`). Bars may store an empty list when the day rolled no stall. Purchases append to `PlayerState.translation_library` and drop the offer. Rules and the vendor list are in [translations.md](../content/translations.md).

### Passenger charters (`passenger_missions.json`, `MissionSubsystem`)

Daily offers are generated per habitat (terminal board; bar board where a `bar` building exists). Each role and description lists which `boards` it applies to (`terminal` vs `bar`); bar fares stay one hop. Terminal boards may roll multi-hop destinations on `routes.json` (BFS up to `max_hops`); pay and deadlines use **summed path friction** from that suggested path only—`via_label` and `path_sectors` do not gate completion. Docking the **destination habitat** on the contracted ship settles the charter on time (direct translation or hyperdrive included). Offers store `hops`, `deadline_hours`, and `deadline_gst` on accept. Multi-hop passengers require `ls_habitat`. Late completion withholds pay and charges `cancel_penalty_fraction` via `GameSession.assess_penalty_credits` (may overdraw); only penalties may leave credits negative.

| Field | Description |
|-------|-------------|
| `roles[]` | Party profile: affiliation, life_support tier, quantity range, pay multiplier, optional affiliation gate |
| `descriptions[]` | Flavor text templates with `{quantity}`, `{destination}`, `{corporation}` |
| `cancel_penalty_fraction` | Share of reward charged on origin cancel or missed deadline |
| `max_hops`, `deadline_slack_hours`, `deadline_orbit_hours_per_hop`, `hop_offer_weights` | Multi-hop generation and deadline tuning (deadlines count entry+exit GST per edge) |

Accepted charters persist under `Simulation` save key `missions` (`accepted`, `offers_by_habitat`, `generated_day`). Completion fires on `SimEvent.DOCKED` at the destination habitat with the contracted ship active. `PlayerAffiliation.is_affiliated(session, corporation_id, catalog)` is Principal shareholder standing (20 shares) for that corporation; see [shares.md](../content/shares.md).

### Celebrity pilots (`celebrity_pilots.json`)

Each pilot: `id`, display `name`, unique HTML `livery`, and `ships[]`. Each ship has `id`, display `name`, `chassis`, and `modules[]` (same fit rules as `ships.json` but not listed in dealer stock). Signature `modules` are bespoke top-tier fits, not copies of catalog `ships.json` templates. Hub encounter `celebrity_arrival` picks a living pilot, one signature ship, and materialises it with pilot callsign and ship name. Career save tracks `dead_pilots` on the `encounters` subsystem; dead pilots are excluded from hub rolls and `{celebrity-pilot}` sampling during play (main-menu ticker may still name anyone).

### Message emitters (`message_emitters.json`, `MessageSubsystem`)

Each record: `id`, `weight`, and `templates[]` with `channel` (`headlines` | `gossip`), `text` (optional `{token}` placeholders), and optional `tone` (`info`, `warning`, `positive`, `negative`). Emitter ids include `corporate_politics`, `sports`, `commodities`, `setting_flavour`, `unspace`, `celebrity_pilot`, `corporate_news`, and `charters` (gossip only). The `charters` emitter quotes live passenger and freight offers from `MissionSubsystem` at the current `habitat_id` (`bar` or `terminal` desk). Tokens are filled at sample time from sector data (`{planet}` from the current sector’s world label and `{planet2}` from the main world (`planet_name` of the highest-population planetary sector) in a different `star_system`; `{city-mall}` and `{city-mall2}` from `sectors.json` `city_malls`; `{local-star-system-location}` from another world in the same `star_system`; `{jump-destination}` from public `routes.json` edges), `celebrity_pilots.json` (`{celebrity-pilot}` and alias `{celebrity}` on every pool emitter and office tape line that uses shared bindings), corporate presence, habitats, commodity names (all emitters), and live `{price}` / `{move}` on the commodities emitter only. Templates with unfilled placeholders are skipped. Not persisted in save yet except via any future caller of `MessageSubsystem.push`.

### Tutorial tips (`tutorial_tips.json`)

First-encounter overlay cards. Each record: `id` (snake_case), `triggers` (non-empty array of `namespace.name` ids), `title` (≤48 chars), `text` (≤320 chars; optional `{key:action}` tokens resolved from `InputMap`), optional `anchor` (`namespace.name` UI control id). File order is the presentation order when several tips become pending together. Seen tip ids are **profile-wide** in `user://settings/settings.json` under `tutorial.seen` (not in career saves). Runtime vocabulary: [`TutorialTriggers`](../../../scripts/gameplay/tutorial_triggers.gd) and [`TutorialAnchors.KNOWN`](../../../scripts/ui/tutorial_anchors.gd). Bus events map to `event.<SimEvent.type>` (including `charter_accepted`). Dev preview: [`tutorial_preview.tscn`](../../../scenes/dev/tutorial_preview.tscn).

### Freight charters (`freight_missions.json`, `MissionSubsystem`)

Terminal and bar freight boards (`freight_offers_by_habitat` maps habitat → desk key → offers, `freight_accepted`). Desk key `terminal` is the terminal freight tab; each bar building id holds that bar’s freight slice. Offers reference a cargo profile (`cargos[]`) and a formatted blurb from `descriptions[]`. Commodity-linked cargos inherit mass from `commodities.json` and take `requires_capabilities` as the union of the commodity’s flags and any extra flags on the cargo row (for example refrigerated on a biohazard commodity). They must not set extra seat/compute/power rates. Special cargos supply `mass_per_unit`, hold flags, and optional `life_support_per_unit`, `compute_per_unit`, or `power_per_unit`. Accepting reserves tonnes (and budgets) without writing `OwnedShip.cargo`. Multi-hop destinations and GST deadlines mirror passenger terminal rules (no habitat LS gate on freight). `MissionSubsystem.save_version` is **8**. Saves include `bar_rounds_by_building` (building id → last GST day a bar round was purchased). Migration from v7 adds an empty map. Migration from v6 clears saved offer maps (accepted contracts stay) and adds retrieval book state; v5 clears offer maps for per-desk totals; earlier steps add freight, scan, and bounty state. Retrieval boards use `retrieval_offers_by_habitat`, `retrieval_accepted`, and `next_retrieval_charter_id`.

### `sectors.json` (addition)

| Field | Type | Description |
|-------|------|-------------|
| `population_billions` | number | Sector census total; drives traffic density, charter boards, and dealer lot sizing (log-scaled) |
| `surface_population_billions` | number | Share of the sector total living on the world (`city_malls`, surface camps). Orbital share is on habitats and stations |

For every sector, `population_billions` must equal `surface_population_billions` plus the sum of `population_billions` on `habitats.json` rows with that `sector_id` (±0.001 bn). `validate_catalog_refs.py` enforces the rule. Classified E-worlds keep ~96% on the surface and ~4% orbital (75% of orbital on the principal `habitat`, remainder split across `type: station` rows). Most outlying worlds set surface to 0. Named settlement and extraction camps list **1–6** `city_malls` entries when surface population is non-zero, scaled to significance (major grounds such as **New Ceres** and **Byrsa** carry the longest lists). The eleven classified E-worlds are unchanged.

## Sectors, worlds, interactables, habitats

3-space world rows in `worlds.json` may include optional **`planet`**, **`parent_body`**, and **`companion_stars`**. **`planet`** and **`parent_body`** share two render paths: **`textured`** (equirectangular **`PlanetBackdrop`**) and **`procedural`** (**`SkyParentBody`** disc and optional rings). Slot semantics are fixed — the local **`planet`** sits at the origin (`z_index -50`); **`parent_body`** sits on a visit-random sky bearing (`z_index -60`). Only the primary **`star`** block drives lighting. Companions reference `stars.json` by name and optional **`distance_au`**; disc size uses **`StarAppearance`**.

**`planet.renderer`** — `textured` (default), `irregular`, or `procedural`. Textured rows use `diameter`, optional `albedo` / `night_lights`, and `modulate` on the fallback. Optional **`atmosphere_strength`** (0–2, default **0**) scales the fresnel limb haze on **`PlanetBackdrop`**; E-world hubs set **0.42** explicitly in catalog. **`irregular`** keeps the same **`PlanetBackdrop`** SubViewport, albedo maps, lighting, and inspection spin as textured globes but displaces a shared subdivision-4 icosphere with low-frequency noise seeded from the sector id (displacement amplitude **0.08–0.25** per sector from the same id hash; catalogued comets and selected icy KBOs only). Procedural rows require the same inline **`appearance`** and **`rings`** objects as **`parent_body`** (albedo paths ignored).

**`parent_body`** — `name`, body **`type`**, `angular_diameter_deg_min` / `max`, and **`renderer`**: `procedural` (default) or `textured`. Procedural parents require **`appearance`** and **`rings`**. Textured parents require **`texture_sector`** (another `worlds.json` id whose **`planet.albedo`** is reused); they omit procedural appearance/rings.

**`debris_field`** (optional) — ambient belt rocks, not mission contacts. **`count`** sets how many debris entities to roll per visit. Optional **`radius`** (world units) sets the scatter disc; when omitted, the sector **`play_bounds`** from `sectors.json` is used (typically **8000**, matching the old dust-ring scale). Positions are uniform in **x/y** inside that disc. Optional **`speed_min`** / **`speed_max`** (px/s, defaults **8** and **32**) set drift. Rolled rocks are spawned as `kind: debris` with synthetic ids; they are not listed in **`entities`**. Omit **`debris_field`** when the sector has no belt clutter.

**`appearance`** (procedural planet or parent) — legacy compact **`banded`** rows (`band_colour_1`, `band_colour_2`, `turbulence`, optional polar/meridian angles) or nested **`gas_giant`** / **`banded`** / **`uniform`** / **`mottled`** / **`gradient`** with `orientation`, `atmosphere` (palette of 1–6 `#RRGGBB` colours for **`uniform`**, 2–6 otherwise; **`band_edge_softness`** 0–1; band count/contrast/turbulence for **`banded`**; turbulence for **`mottled`**), optional `lighting`, and optional `preset` on **`banded`**. **`gas_giant`** renders like **`banded`**. **Rings** — legacy `type` `none` / `small` / `broad`, or `enabled` with `bands[]`, optional `gaps[]`, and `outer_radius`. Invalid rings never block the planetary disc.

Each sector in `sectors.json` has an empty `mappings[]` in JSON; at load time `Catalog` synthesizes bidirectional mappings from `routes.json`. Each mapping includes `target`, `solution`, `n`, `label`, `friction`, `entry_seconds`, `exit_seconds`, and `time_jitter`. GST lumps use `friction × 240` seconds.

`habitats.json` entries include `sector_id` for market quote lookup and optional `population_billions` (orbital share of the parent sector census). Exchange buildings use `type: market`. **`habitats.name`** is the canonical display name for that dock (`type: station` corporate orbitals use an `… HQ` suffix). Dock interactables (`kind: dock`) omit `title`; `InteractableDef.resolve_title` reads the linked habitat. Jump gates, translation beacons, and the unspace exit portal keep interactable `title`. `worlds.json` orbital rows, jump gates, and translation beacons do not carry a separate `label` — navigation and scan copy use interactable titles (docks derived as above).

Each of the eleven E-world hubs lists exactly one `chassis_dealer` and one `ship_dealer`. Those buildings set `stock_source: "daily"` and omit `stock`. [`DealerStock`](../../../scripts/gameplay/dealer_stock.gd) samples a deterministic lot each GST day from the full chassis or ship catalog: count `round(fraction × pool size)` clamped to `[1, pool]`, where `fraction = 0.20 + 0.55 × (population_billions − 3.5) / (60 − 3.5)` using the habitat sector’s `population_billions` (Tycho → 20%, Proxima → 75%). Seeding matches charter boards (`run_seed`, day, habitat id, building id). Legacy static `stock` arrays on dealers are disallowed when `stock_source` is `daily`.

Each E-world principal habitat also lists one `library` building (`type: library`, `kind: archive`) with a locally distinct name. Libraries do not post mission desks; browsing uses [`LibraryIndex`](../../../scripts/gameplay/library_index.gd) in the habitat UI.

Daily commodity quotes are computed at runtime by `CommodityEconomy` from `economies.json`, `routes.json`, and `commodities.json`. Session stores `market_quotes` and `market_quotes_day` (recomputed on load from `gst_seconds`). Full algorithm: [commodity_economy.md](commodity_economy.md).

**Sector completeness:** `scripts/tools/validate_sector_completeness.py` (wired into `validate_catalog_refs.py`) checks every `sectors.json` id has a matching world, economy, exactly one habitat (`sector_id`), resolvable buildings, dock/translate interactables linked from the world layout, and at least one route edge. Legacy ids may differ from `{id}_habitat` templates (e.g. `bela_orbital_habitat`, `concordia_habitat` on sector `pelagos`); validation is structural, not string-prefix rules.

**Adding a sector:** Hand-edit `data/catalog/` for day-to-day changes. For a **new** sector id only, `scripts/tools/generate_sector_bundle.py` can insert matching rows across `sectors.json`, `worlds.json`, `economies.json`, `habitats.json`, `buildings.json`, `interactables.json`, `routes.json`, and `corporate_presence.json` from a compact spec (`scripts/tools/sector_spec.example.json`). If the sector id already exists, edit the JSON directly; the bundle tool refuses to replace existing records. New sectors use canonical ids `{id}_habitat`, `{id}_jump_gate`, `{id}_habitat_terminal`, `{id}_exchange`.

`presence_anchors` is a map of corporation id to extra weight. The bundle fills every other corporation from the same floor and jitter as `generate_corporate_presence.py`, then normalises the row so the shares sum to 100. Omit the map for an even floor.

`peacekeeping` is the peaceforce display name. When it is set, the bundle adds `{id}_peaceforce` and the liaison offices `ScanCharters` will post: `2 + (String.hash(sector id) % 4)` corporations, highest share first. A civic habitat that lists `{sector_id}_peaceforce` is a scan habitat; there is no separate habitat table. Leave `peacekeeping` unset for a belt or station sector that should not have those desks.

Corporate headquarters are not part of the bundle. `scripts/tools/sync_corporate_hqs.py` inserts missing HQ buildings, stations, and interactables from its spec; it does not retitle or relabel records that already exist. `scripts/tools/sync_scan_buildings.gd` only adds missing peacekeeping and liaison building records (and habitat building lists) where a peaceforce is already listed; it saves only when something was added.

Habitats of type `habitat` that list no `corporate_office` receive population-scaled liaison desks from `scripts/tools/place_minor_habitat_offices.py` (about one office at 0.01 bn population, four near 1 bn), picking corporations by local presence share while balancing galaxy-wide desk counts; shared art is `office_placeholder.png`.

Other sector/world/interactable/habitat schemas unchanged - see setting docs.

## How to extend

### Add a module

1. Add the entry to `data/catalog/modules/<category>.json` with `category`, optional `mount`, mass/volume, and category stats.
2. Reference it in a `ships.json` template if it belongs in a default loadout.
3. Set `cost` for shipyard purchase.
4. New fields belong in `data/catalog/schema/modules.schema.json`, then `python3 scripts/tools/generate_catalog_records.py`. CI rejects a schema and generated records that disagree.

### Add a ship template

1. Ensure chassis exists with appropriate `mounts`.
2. Add `ships.json` record with `modules[]` list.
3. Add owned instance to `player.json` with explicit slot assignments, or rely on auto-assignment from template.

## Implemented subset vs setting

| Area | In the game today | Still outstanding |
|------|------------------|-------------------|
| Ship model | Chassis, modules, and mass, volume, power, compute, and fuel budgets. Hull damage and dock repair | Fitting depth in the setting that the catalogued mounts do not cover |
| Modules | Every file under `data/catalog/modules/`: propulsion (including gravitic and integrated sail), power, computer, life support, sensors, navigation, weapons, armour, shields, point defence, cyber defence, cargo, fuel, ammunition, transponder, hyperdrive SKUs | Player hyperdrive spool and translation from deep orbit are implemented; fitted NPC loiter and celebrity traffic use the same spool-distance and power/compute gate via `NpcHyperdrive`. Reactor fuel for power plants |
| Weapons | Lasers, mass drivers, rockets, mines, and guided weapons (homing while a target lock is held). Point defence, shields, and cyber defence run in `ShipCombat`. Debris is destructible. Provoked NPC combat. Player hull takes damage | Combat game-over screen |
| Operating sim | Power, fuel, and compute in flight; weapon power draw while firing; live signature. NPCs share `ShipSimCore` at a lower cadence than the player | No separate heat budget |

Playable rules: [ships.md](../content/ships.md), [equipment.md](../content/equipment.md).
