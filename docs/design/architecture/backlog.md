# Backlog

Open work only. Nothing here is approved until it is picked up. Status stays **Discuss** until then. When an item is picked up, set **Status** to `In progress`, then remove it in the same change as the work. Run `./scripts/ci/check.sh` before that.

What the code does today: [architecture.md](architecture.md). What is explicitly not built: [architecture.md](architecture.md#not-yet-implemented).

Implemented N-space transit, hazards, and per-N backdrops are documented in [n-space.md](../content/n-space.md) (flux, folds, shards, ascidian scan/sting/shed/fold/terrain flow). Do not edit frozen setting files for backlog items unless the request explicitly asks for setting-doc changes.

## Bugs

| ID | Area | Sev | Desc |
|----|------|-----|------|
|B3|art|med|orbital remove background. move to mostly the habitat styles|

## Features

| ID | Area | Sev | Desc |
|----|------|-----|------|
|F3|gameplay|low|Plotlines: authored arc content in `plotlines.json` now that desk wiring is landed|
|F6|ui|low|Achievements (e.g. buy a round in every bar)|
|F5|ui|med|remove remaining placeholder art (orbital SVG fillers, volatile props, retrieval kit)|

## Balance

From [balance_pass_2026-12.md](../../reports/balance_pass_2026-12.md). Targets in [balance.md](../content/balance.md). Suggested order: D-14 with D-15, then D-16–D-18, then D-19, then D-20.

| ID | Area | Sev | Desc |
|----|------|-----|------|
|D14|balance|high|Pegasus P105 book-limited trade about 4.6× the median 1-hop passenger charter (d4,150 vs d905); 4 t hulls near 1.0×. Bring P105 into 1.5–3× without pushing 4 t holds under 1.5×|
|D15|balance|med|`advanced_raw_materials` is the usual unflagged trade pick (86.7% of days on its best route). Diversify unflagged 1-hop margins so the best good rotates|
|D16|balance|med|Outlaw (d26,689) and Researcher (d26,729) start value above the d26,000 design target. Trim credits or kit used value|
|D17|balance|med|Wolff Mothership bounty completion 0% (`merc_lark_survey`, 0 hull DPS). Give it a hull-damage weapon, or stop rolling it as a bounty target/hunter|
|D18|balance|med|Lancer 2SV / 2ST / 25S trade payback above 30 hops (31–35). Soften used price or lift book-limited trade income into the 10–30 band|
|D19|balance|med|Module price-curve outliers outside 0.7–1.4 (life support, cargo, fuel). Split curve groups by flag, or price flags as stated premiums|
|D20|balance|low|Template earning-power 1-hop charter column reads 0 for most hulls while Charter pay median 1-hop is d905. Tighten feasibility / board aggregation in `BalanceMetrics`|

## Addenda

### Unused celebrity pilot and ship names

Cuno - Doomed Commercial Venture
The Accountant
Public Enemy
Xenocyte
Marty - Easy Street
Sledge
Lunchbox
Zenith
Synergy

Ladbroke Grove
Long On Gravitas
Paper Tiger
Any Given Sunday
No Future
Unfinished Business
Kodak Moment
Glory to Arstotzka
Tannhäuser Gate
Nothing Personal
Terms and Conditions
Unscheduled Maintenance
No Fixed Solution
End All Wars
A Distant Memory
No Quarter
Second Chance
Bad Habit
One More Time
Critical Path
Zero Defects
Southern Cross
Floating Capital
Cash Position


