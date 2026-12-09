# Cartel 2

![Cartel 2 logo](assets/logo/logo_banner.png)

**Cartel** is a 2D near-orbit spaceship game for [Godot 4.7+](https://godotengine.org/) (GL Compatibility). Fly with inertia, dock at habitats, trade commodities, outfit ships at the yard, and jump between sectors through Unspace gates.

**Status:** early development - in-game version **DEV**. Gameplay and content are incomplete; see [Project status](#project-status) below.

## Project status

The playable loop is flight, docking, commodity trade, ship fitting, passenger and freight charters, and scan and bounty work. Scan and bounty charters can grant a private volatile translation. Public routes include n=5 and n=6 translations on the same 4-space presentation. Fitted hyperdrives open the jump route database from deep orbit (H in flight) without pausing, plus compute-any-destination solution work (15s–3min GST). There is no separate 5-space or 6-space layout and no combat game-over screen.

What is not built: [docs/design/architecture/architecture.md](docs/design/architecture/architecture.md#not-yet-implemented). Open follow-ons: [docs/design/architecture/backlog.md](docs/design/architecture/backlog.md).

## Features

- Newtonian flight, boost, sensors, and orbital navigation
- Habitat hubs: terminal, exchange, shipyard, and building interactions
- Modular ship assembly with catalog-driven parts and engineering budgets
- Commodity trading at habitat Exchanges
- Passenger, freight, scan, and bounty charters
- Save/load to three slots under `user://saves/`

## Requirements

- Godot **4.7.2** or newer (4.7 feature tag, GL Compatibility renderer)
- **Python 3** - optional; used by art/catalog tooling under `scripts/tools/`

Set `GODOT` to your Godot binary if it is not on `PATH`. The CI script defaults to `$HOME/opt/Godot_v4.7.2-stable_linux.x86_64` when `GODOT` is unset.

## Quick start

```bash
git clone <repository-url>
cd cartel2
```

**Editor:** open `project.godot` in Godot and press **F5**.

**CLI:**

```bash
GODOT=/path/to/Godot --path . --editor   # or omit --editor and press F5 in the GUI
```

On **New Game**, choose callsign, portrait, and starting background. The default **Trader** kit begins docked at **Proxima Habitat** with a Pegasus P101.


## Repository layout

| Path | Purpose |
|------|---------|
| `scripts/gameplay/` | Rules and session state (`RefCounted`; no scene tree) |
| `scripts/presentation/` | World loading, ship motion, Godot integration |
| `scripts/ui/` | Menus, HUD, habitat and shipyard screens |
| `data/catalog/` | JSON content (ships, commodities, economies, worlds) |
| `assets/` | Art, fonts, logos |
| `docs/` | Architecture, data model, setting bible, and dated reports |
| `tests/` | Headless unit tests (custom `TestRunner`, not GUT) |
| `scenes/dev/` | Sandboxes for theme, combat, stealth, and rendering |

Layering and conventions: [docs/design/architecture/architecture.md](docs/design/architecture/architecture.md) and [AGENTS.md](AGENTS.md).

## Development

After changing GDScript or files under `data/catalog/`, run the full verification gate:

```bash
GODOT=/path/to/Godot ./scripts/ci/check.sh
```

[`scripts/ci/check.sh`](scripts/ci/check.sh) runs validators, import, parse sweep, headless tests ([`tests/run.gd`](tests/run.gd)), and scene smokes. Use `./scripts/ci/check.sh --fast` for a quicker loop (validators + tests only). Run a single suite with `./scripts/ci/check.sh --suite TestCombat` (repeat the flag for more than one). Optional: `CARTEL_GDLINT=1` runs advisory `gdlint` during the parse sweep.

Linux and Web trial exports (local only, not CI): `GODOT=/path/to/Godot ./scripts/ci/export.sh`, then `./scripts/ci/serve_web.sh` for the browser build. See [release](docs/design/architecture/release.md).

**Useful commands** (from repo root, with `GODOT` set):

```bash
# Reimport assets after adding art
$GODOT --path . --headless --import --quit

# Create missing placeholder art (never replaces an existing file)
python3 scripts/tools/generate_placeholder_art.py

# Rebuild UI theme after token changes
$GODOT --headless --path . --script res://scripts/tools/build_cartel_theme.gd

# Balance tables from the real game code (about 40 s); see docs/design/content/balance.md
$GODOT --headless --path . --script res://scripts/tools/balance_report.gd -- --out /tmp/balance_tables.md
```

**Dev sandboxes** — open a scene under `scenes/dev/` in the editor and press **F6**, or from repo root:

```bash
./scripts/dev/mission_harness.sh
./scripts/dev/system_sandbox.sh
./scripts/dev/combat_sandbox.sh
# … see docs/design/architecture/dev_sandboxes.md for the full list
```

Override Godot with `GODOT=/path/to/Godot ./scripts/dev/combat_sandbox.sh`. Details: [docs/design/architecture/dev_sandboxes.md](docs/design/architecture/dev_sandboxes.md).

Player portraits: **120×160** PNG (3:4) as `p1.png`, `p2.png`, … in `assets/ui/portraits/` (matches habitat banner height); reimport.

## Documentation

`docs/setting/` is frozen lore: [overview](docs/setting/overview.md) (premise and glossary), [planets](docs/setting/planets.md), [corporations](docs/setting/corporations.md), and the [calendar](docs/setting/date_time.md). Edit those only when a change request names a setting doc. [Star rendering](docs/design/architecture/star_rendering.md) documents in-flight local and companion stars (what the build draws today).

`docs/design/` is what this repository implements today. Update the doc that states a behaviour in the same change as the code or catalog.

**Architecture** (code layout, schemas, systems, tooling):

- [architecture](docs/design/architecture/architecture.md) - layering, loops, not-yet-implemented list
- [data model](docs/design/architecture/data_model.md) - catalog schemas and runtime types
- [catalog schema](docs/design/architecture/catalog_schema.md) - generated field tables
- [commodity economy](docs/design/architecture/commodity_economy.md) - daily quote equations
- [UI theme](docs/design/architecture/ui_theme.md)
- [sprite sizes](docs/design/architecture/sprite_sizes.md)
- [asteroid renderer](docs/design/architecture/asteroid_renderer.md) — procedural debris harness (sprites not wired yet)
- [dev sandboxes](docs/design/architecture/dev_sandboxes.md)
- [audio](docs/design/architecture/audio.md) - buses, logical ids, settings, sandbox
- [asset backlog](docs/design/architecture/asset_backlog.md) - art and audio still to supply
- [backlog](docs/design/architecture/backlog.md) - open work
- [release](docs/design/architecture/release.md) - source-tag GA process and gate

**Content** (playable rules and rosters):

- [ships](docs/design/content/ships.md), [equipment](docs/design/content/equipment.md), [manufacturers](docs/design/content/manufacturers.txt)
- [commodities](docs/design/content/commodities.md), [trade network](docs/design/content/trade_network.md)
- [translations](docs/design/content/translations.md), [n-space / Unspace transit](docs/design/content/n-space.md), [missions](docs/design/content/missions.md)
- [corporate shares](docs/design/content/shares.md), [commercial credit](docs/design/content/commercial_credit.md), [encounters](docs/design/content/encounters.md)
- [field conditions](docs/design/content/field_conditions.md), [GST in play](docs/design/content/gst.md)
- [balance](docs/design/content/balance.md) - pricing approach, targets, and how to measure them

**Reports** (point-in-time reviews, not kept current):

- [balance pass, October 2026](docs/reports/balance_pass_2026-10.md), with its [generated tables](docs/reports/balance_pass_2026-10_tables.md)

Setting prose is the lore target. Catalog JSON is the current playable subset. Do not invent lore in JSON to fill a gap the frozen setting files do not cover.

## License

Cartel is licensed under the [GNU Affero General Public License v3.0](LICENSE).

IBM Plex Sans and IBM Plex Mono in `assets/ui/fonts/` are under the [SIL Open Font License 1.1](assets/ui/fonts/LICENSE.txt).

