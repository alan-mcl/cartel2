# Balance

This is how Cartel's content is balanced and measured. Each section has two parts:

- **Today** states what the code and catalog do now.
- **Target** states what a balance change should aim for.

Targets are proposals until a change meets them. The latest measured values are in the most recent report under `docs/reports/`, currently [balance_pass_2026-12.md](../../reports/balance_pass_2026-12.md). Open work is in [backlog.md](../architecture/backlog.md).

Test-only content, such as the Tester background and its kit, is outside every target here.

## Goals

- **Profit is the score.** The leaderboard should reward earning skill: route choice, planning, and managing risk. It should not reward accounting quirks.
- **No dominant money-maker.** Trade, passenger and freight charters, scans, and bounties should each be a good choice for the hull built for them.
- **Price is the main lever for power.** Stronger ships and gear cost more, along a curve a player can learn. Nothing is strictly worse than a cheaper alternative without a stated reason.
- **Running costs make choices matter.** Fuel, repairs, and rearming turn speed, toughness, and firepower into trade-offs rather than free upgrades.
- **Backgrounds differ in kind, not in value.** Each start has its own edge and constraint, and every start is worth about the same.
- **It is a sandbox.** Nothing is level-gated. Progress is bought with money, and reputation opens better-paid work.

## Yardstick

Every income source and cost is compared in the same units, for the same reference hulls.

- **Credits per hop** is the primary unit. A hop is one gate translation to an adjacent sector, plus the in-system flying at each end.
- **Credits per GST hour** is the secondary unit. It uses the charter deadline model: each translation's entry and exit lumps (`friction × 240` GST seconds each way on public 4-space routes), plus `deadline_orbit_hours_per_hop` (2 hours) per hop.
- **Credits per real minute** is the player's experience. Realspace and menus run one GST second per real second, while translations are lumps that take only the unspace flight's real time ([gst.md](gst.md)). So GST hours per hop are mostly translation, and real minutes per hop are mostly in-system flight and docking. Real minutes per hop have not been measured yet. Measure them in playtests and record them here; until then, compare activities per hop.
- **Reference hulls** are the starting kits (Pegasus P101, Pegasus P103 for White Collar, Krypton K2, Krypton K3 for the Gambler, Krypton K5 for Old Money, Juno 1088 for the Speculator and trade-ratio sampling, Flare-ON SS, Silhouette Mk8 for the Soldier, Wolff Warrior, and Lancer 2SD for the Researcher) plus the Pegasus P105, the 20 t hauler the Broker starts in and the Entrepreneur buys.
- **Statistics:** use the median over a 30-day market window and several board seeds, and the 10th percentile when the downside matters.

## Money flow

| Flow | Today | Target |
| --- | --- | --- |
| Commodity trade | Listing quantity is the book at the posted price. Trades move that price and recover over GST days. | A book-limited hold earns 1.5 to 3 times the best charter hop for the same hull. |
| Share dealing | Buy at mid quote; sell at mid less dealing spread. Weekly dividends are modest (catalog yield band). Median 20-share nominal about d26,000; same-day round trip loses the dealing spread; median weekly dividend on 20 shares about d100. | Principal (20 shares) costs roughly one starting kit (read as median stake inside d20,000 to d32,000); same-day round trip is a loss; weekly dividend under a quarter of the median 1-hop passenger charter. Rate bonus and Principal fares are the main income path, not dividend farming. Principal fare pay stays inside the ~2× risk premium over ungated terminal work. |
| Commercial credit | Reputation-gated advances at finance desks. Interest settles daily; draws are nett-worth neutral. | Interest on one maximum advance held to term stays under one median 1-hop passenger charter. Day-one credit capacity is reported and is not part of start wealth. |
| Passenger charters | Terminal and bar boards. Pay scales by role, comfort tier, and route. Median 1-hop terminal about d905. | The benchmark for a 1-hop run. |
| Freight charters | Terminal board. Lots reserve tonnes; several can stack to one destination when the hold fits. Stacked P101/P105 pay about d397 per GST hour. | At least half of passenger pay per GST hour on a stacked 1-hop run (P101/P105). |
| Scan contracts | Low, narrow pay band for an active scan at a volatile site or planet. Volatile-site pay scales **×1 … ×3.5** for translation N 4–9; 7–9 roll more often at high-population habitats. | Below charters per hop at 4-space, unless the site carries combat risk or a deeper layer. |
| Bounties | Pay scales with the target's hull, best weapon, and escorts (`BountyCharters.target_pay_strength`), then with volatile translation N (**×1 … ×3.5** for 4–9; population-weighted roll). Board median about d3,263. | Median near d2,200 at 4-space. Keeps at least 60% of the paid bounty after rearm and a 25% hull repair. Re-check after N scaling. |
| Part sales | 60% of list price. Counted as revenue. | Stay revenue. Nett worth books the module at 50% until it is sold. |
| Salvage | Wired into the session and career stats. No catalog content. | Small extra income from exploration. |
| Ship and part purchases | Expenses. | Stay expenses. Profit counts the full spend. |
| Fuel | Refuelling at local `FuelEconomy` quotes. | See [Running costs](#running-costs). |
| Fines and penalties | d500 for unlawful fire, d2,500 for a destroyed ship, and charter cancellation fees. | Unchanged. Piracy is not an income source. |
| Repairs | Paid at the shipyard and the docking-bay terminal beside refuel and rearm. Damage is stored on each ship. | d30 per hull point at index 1.0 (see [Running costs](#running-costs)). |
| Rearming | Shipyard and terminal rearm to a chosen fill percent (default full) for fired types. | Priced per round bought times the local Industrial Components index. |

### Leaderboard metric

**Today:** the hall of fame ranks by `CareerStats.nett_profit()`, which is revenue minus expenses. Part sales count as revenue and purchases as expenses, so selling modules from a free kit scores, and buying a hull scores as spending. Buying a hull and stripping it still loses money, because the chassis is not sold and the parts come back for less than the used price.

Nett worth is a second column. It is credits, plus each owned ship at the used-price rule on its current fit (chassis at list, each fitted module at 50%), plus spare parts at that same 50%, plus cargo at the local sell quote, minus unpaid fines. Unplugging a module does not move it. Selling the module lifts it only by the gap between the 60% cash and the 50% book value. The column is absolute wealth, so a richer start can lead it while trailing on profit. Rows saved before the column existed have no figure and sort below measured rows until that career is saved again.

**Target:** keep this split. Profit stays the default rank. Nett worth stays the secondary column, on the definition above.

### Risk premium

An activity that ties up capital, or risks the hull, may pay more per hop than a safe one, but not by more than about two times on the hull built for it. Beyond that, the riskier activity simply dominates.

A typical career should draw income from at least two sources, and no single source should be required to compete on the leaderboard.

## Economy

**Today:**

- Commodity quotes come from `CommodityEconomy` ([commodity_economy.md](../architecture/commodity_economy.md)). Price is the base price times a demand-over-supply ratio, a noise term, and a tier modifier:
  - The ratio is clamped to `MIN_PRICE_RATIO` 0.8 and `MAX_PRICE_RATIO` 1.55.
  - The noise term is ±`NOISE_SPAN` 8%.
  - The tier modifier is 0.97 for core sectors, 1.0 for mid, and 1.12 for outer.
- The sell price is 97% of the buy price.
- The listing quantity is the volume available at the posted price. Buying raises the buy price and selling lowers it, by up to 25% when the book is emptied. Outstanding units halve each GST day. The pressure is saved. The base board is still derived from the day.
- A trade larger than the posted quantity is refused.
- Hold flags (`refrigerated`, `biohazard`, `secure_cargo`, `military_grade`, `compute_integrated`) gate goods to suitable holds. Compute cores require `compute_integrated`.
- On a fresh-day board, with the lot capped by the book, trade per hop is about d1,418 on 4 t hulls (Flare-ON SS, Juno 1088, Krypton K3), d2,545 on 10 t hulls (Pegasus P101, P103, Krypton K2), and d2,665 on the Pegasus P105. Against the median 1-hop passenger charter (d905) that is about **1.6× / 2.8× / 2.9×**. Unflagged picks rotate by hold size (`advanced_raw_materials` on 4 t, `energy` on 10 t, `industrial_components` on the P105). Compute cores lead per tonne behind `compute_integrated` at about five times the best unflagged good. The Silhouette Mk8 and the Wolff Warrior have no cargo hold.

**Target:**

- **Margin bands.** Book-limited holds sit in the **1.5 to 3×** band against the median 1-hop passenger charter (4 t / 10 t / P105 measured about 1.6× / 2.8× / 2.9× after D-14). Keep them there when retuning books or base prices. Goods that need a special hold may earn up to about 1.5 times the unflagged best per tonne, so the special hold pays back. Compute cores still earn about five times the best unflagged good per tonne.
- **No dominant good.** Unflagged 1-hop winners rotate across days and hull sizes (D-15). Value-dense goods carry a hold flag or enough mass per unit to keep them in their band.
- **Charter benchmarks.** Measure passenger and freight pay per hop and per GST hour for the reference hulls at reputation 0. Freight earns at least half of passenger pay per GST hour. Reputation-gated work (from reputation 15) pays its multipliers on top.
- **Bounty and scan pay.** Bounty pay scales with the target's scaled hull, its best weapon, and its escorts, then with volatile translation N (×1 … ×3.5 for 4–9; deeper N weighted by habitat population). Scan pay uses the same N multipliers on volatile sites; planet surveys are unchanged. Scan pay stays below charter pay per hop at 4-space unless the site carries combat risk or a deeper layer.
- **Early finish.** On-time passenger, freight, scan, and bounty completion in the first half of the accept-to-deadline window pays **+25%** on top of the posted reward (`CharterResolution`).

## Gear pricing

**Today:**

- Every module has a list price in `data/catalog/modules/`.
- No manufacturer-tier modifier exists in code. Brand differences are data.
- The balance tool measures each category against its main metric and flags strictly dominated modules. The headless suite (`TestModuleDominance`) fails when any signature-counted dominated pair remains. The verification gate builds only the weapon slice of `BalanceMetrics` context for that check (and related mount-band and template power checks) so the full trade and charter sampling does not run three extra times; `balance_report.gd` still builds the full context.
- A module is strictly dominated when another module for the same mounts is at least as good on every metric, including cost and signature, has every capability flag it has, and is strictly better on at least one metric. After D-11, no module is strictly dominated with signature counted.
- **Life support list prices (D-11).** Representative four- and six-berth habitats after the pass: `gi_ls_1` d320; `te_handy_air` d500; `eg_leaf_recycle` d2,295; `gi_ls_4` d2,300; `gc_canopy_recycle` d2,285; `mns_continuance_4` d2,220; `frz_shirakawa_type_3_air` d2,260; `gi_type_6_industrial` d2,850; `gi_utility_recycle_6` d3,050; `te_lot_6_special` d3,120; `prv_habitat_series_4` d2,920; `atl_loadmaster_habitat` d2,800. Premium two-berth luxury cabins that beat the Mizuki cabin on signature include the Helios cabin, Longbreath, VitaCore L, Tokonoma, and Mall Cabin at their catalog list prices. After D-19 the Quiet Cabin and Mall Cabin sit at d4,050 and the Mizuki and Longbreath at d4,020 on the stated luxury premium (priced under peers they would otherwise lose to on mass or draw); the Helios Lounge stays d5,200.
- **Price-curve premiums (D-19).** `BalanceMetrics` fits the life-support and cargo spines on unflagged SKUs, then multiplies by stated flag premiums. Residuals after that product sit in 0.7–1.4. Fuel tanks curve by `fuel_type` (same split as dominance). Stated multipliers: `ls_habitat` 2.2, `ls_comfort` 1.5, `ls_luxury` 4.5 (stack as a product; luxury cabins carry habitat+luxury); `secure_cargo` 2.0, `military_grade` 3.0, `compute_integrated` 4.0, `refrigerated` 1.8, `biohazard` 2.4, `life_support_integrated` 2.4.

**Target:**

| Category | Main metric | Curve group |
| --- | --- | --- |
| Propulsion | Thrust | Engine type |
| Power | Generation | Plant type |
| Computer | Compute capacity | Core type |
| Life support | Seats | One group; comfort, habitat, and luxury flags are stated premiums |
| Cargo | Capacity | One group; hold flags are stated premiums |
| Armour | Hits | One group |
| Shield | Capacity | Shield type |
| Point defence | Intercept chance | One group |
| Sensor | Range | One group |
| Navigation | Nav rating | One group |
| Fuel tank | Capacity | Fuel type |
| Weapon | Hull damage per second on an unprotected hull (balance tool Hull DPS column) | Mount |

- **Price curve.** Within a curve group, cost follows a power law in the main metric. An exponent of 1 or more rewards progression; below 0.8 makes the top end a bargain. Every SKU sits within 0.7 to 1.4 of its fitted cost after stated flag premiums (life support and cargo) or fuel-type grouping. Price each flag as a stated premium on the curve; stack as a product when a SKU carries more than one.
- **Manufacturer lines.** Budget lines may sit at 0.7 to 0.9 of the curve, and premium lines at 1.1 to 1.4. A budget SKU must pay for its price in another metric, such as mass, volume, signature, or power demand, so that it never dominates.
- **No strictly dominated SKUs**, with signature counted, unless the catalog records why. Fix a dominated pair by moving the dominated SKU's price under its rival's, or by giving it a metric the rival lacks.
- **Mount tiers.** Target bare hull damage per second (one trigger pull through combat resolution, scatter counted with every pellet hitting; armour column is informational only):

  | Mount | Target |
  | --- | --- |
  | Light | 10 to 14 |
  | Medium | 15 to 20 |
  | Heavy | 22 to 30 |

  Price rises with tier. Within a mount, cost per hull damage per second rises with damage. Range, guidance, point-defence immunity, and alpha damage are paid for, but one full trigger pull must stay below the smallest unarmoured template hull (16 hits on the Juno 1030 today). Shared ammunition is retuned once, then each launcher's rate of fire lands in its mount band. Cyber weapons stay at zero hull damage. Attack drones report nested-gun hull DPS for bounty metrics but are excluded from mount-tier medians and mount-band gates (the bay mount is not the nested gun's band).
- **Hyperdrives** price the spool spike (`power_demand`, `compute_demand`) and mass. Cheaper coils draw more plant and core; premium coils cost more list credits for lower draw. Dragon Post can spool on the YardFit 24 while coasting; Dragon Gold can spool under main-engine thrust on the AP-56.

## Running costs

**Today:**

- **Propulsion fuel.** Refuelling is priced by `ShipAssembly.refuel_quote` at the local `FuelEconomy` quote. Docking Bay and shipyard UI use a fill-percent slider (1–100%); the bill tops up to that share of tank capacity only. Bands per unit:

  | Fuel | Band per unit |
  | --- | --- |
  | Chemical | d2 to d6 |
  | Hydrogen | d4 to d10 |
  | Reaction mass | d8 to d18 |
  | Fusion | d20 to d50 |
  | Antimatter | d200 to d800 |

- **Antimatter.** The price band stays d200 to d800. Orion Vault containment tanks hold 2, 4, or 6 units natively; the engine bunker holds 3. The four drives burn 0.009 to 0.013 a second. At the midpoint that is d4.50 to d6.50 a thrust-second, against d3.50 to d4.20 on the fusion templates. A mid-price refill is 7.7% of used price on the Mantis XF5700 and 17.6% on the Krypton K3. Every template's mid-price refill is within 20% of its used price.
- **Reactor fuel.** Fission and fusion plants burn `fission` or `fusion` fuel in flight at roughly one tenth of the catalog burn rate of a co-fitted drive in the same chemistry family. Refuel quotes sum every required chemistry. Fusion drives and fusion plants share one `fusion` pool.
- **Repairs.** The shipyard and the docking-bay terminal repair hull, power, and compute damage through `ShipAssembly.repair_quote` and `repair_ship`, with the same fill-percent slider as refuel and rearm (default full). The bill is each damaged unit times the fill ratio times d30 per hull point, d3.53 per lost generation, and d3.93 per lost compute, then times the local Industrial Components index (`ShipAssembly.repair_price_index`), ceiled once. Partial repair restores the same fraction of hull, power, and compute damage; shield charges clear only on a full repair. Sandbox repair is free. A paid repair is a `repairs` career expense. Damage lives on each `OwnedShip` and persists in saves. Docking and unspace arrival do not heal. Shields are not billed; they regenerate in flight.
- **Ammunition.** The shipyard and the docking-bay terminal rearm a docked ship to a chosen fill percent (default full) for every round a fitted weapon fires. The bill is the ammunition `cost` per round bought times the local Industrial Components index, ceiled once. Sandbox rearm is free. A paid rearm is an `ammunition` career expense. Seeding fills only those fired types; a magazine that also lists an unfired round leaves that type empty. Rounds already aboard are left in place; partial rearm never strips magazines.
- **Freight pay.** `freight_missions.json` uses `base_pay` 200 and `friction_pay` 13. The balance tool's freight row measures stacked 1-hop lots on the Pegasus P101 and P105 (same destination, greedy fill). Stacked pay is about d397 per GST hour against about d240 for terminal passengers. Leftover hold trade to that destination is noted beside the stack and is not part of the target.
- **Bounty pay.** `bounty_missions.json` uses `base_pay` 2100, multiplied by desk, objective, jitter, and `target_pay_strength` (scaled hull, best hull-damage weapon over reference 17.5 hull DPS, and `1 + escort_count`), then by volatile translation N (×1 / ×1.5 / ×2 for 4 / 5 / 6). Threat cards no longer apply a separate pay multiplier for escorts. Board median pay is about d3,263. Armed hunters that complete keep at least 60% after rearm and a 25% hull repair. Attack drone bays credit their nested `attack_weapon_id` for hull DPS and pay strength (D-17); the Wolff Mothership's Hornet bay completes with about 81% kept at 25% hull damage.
- **Weapon tiers.** Ammunition alpha is capped under the smallest unarmoured hull (16 hits on the Juno 1030). Mount medians land near 13 / 15.3 / 22.2 bare hull DPS for light, medium, and heavy mounts. Bounty strength uses reference hull DPS 17.5.

**Target:**

- **Hull repairs.** Each hull point costs a base rate times the local Industrial Components index (the local buy quote over the base price). The rate is d30 per point at index 1.0.
  - The rate is the same for every hull. A tougher hull already paid for its toughness in its purchase price, and armour and shields pay back through smaller bills.
  - Power and compute damage cost the same share of module value per unit: about d3.53 per unit of generation and d3.93 per compute unit at index 1.0.
- **Breach.** A breach costs one to two typical runs of income for the median hull. That is a band of d48 to d96 per hull point at the median yard.
- **Bounties after costs.** At the median yard, every armed hull keeps at least 60% of the bounty it was paid after rearming and repairing a quarter of its hull. With `base_pay` 2100 and strength scaling, sampled median pay is about d3,560. The Wolff Bastion and Gladius both keep about 80% at 25% hull repair after rearm at the median index.
- **Ammunition weapons** must justify their running cost through range, alpha damage, or point-defence-proof delivery. Measure that as cost per kill against a laser of similar price.
- **Retune with the band.** Retune the repair rate with the balance tool whenever the commodity price band changes, because the index moves with it.

## Ships

**Today:**

- **Prices.** A template's build cost is its chassis plus every module at list price. The used price, which the shipyard charges, is the chassis plus 50% of module list prices. Stripped modules sell for 60% of list price.
- **No hull sales.** Hulls cannot be sold.
- **No-strip-profit invariant.** For every template, the parts sell for less than the used price, so buying a ship to strip it never pays. `tests/test_balance_metrics.gd` checks this.
- **Mass.** Fitting compares a full load with `mass_limit`: dry mass, a full tank of the engine's fuel, every magazine at its listed capacity, and a full hold. Undock compares the fuel, ammunition, and cargo actually aboard. A partial hold can leave. A fit that cannot fly full cannot be installed. Fuel, ammunition, and cargo still reduce acceleration.
- **Payload sets the role.** Every template's full load is within its limit, so hold, armour, ammunition, and fuel compete for it. The largest purpose-built hold that fits is the Pegasus P105 at 20 t. The largest cargo refit is 24 t (Pegasus P107, P103a, P109, P115), about 1.2 times that hold.

**Target:**

- **Chassis price model.** Chassis cost tracks hull points, mass limit, volume, and mounts. The Mantis chassis is d750 per hull point (d12,000 for 16 hits), near the median near d573.
- **Resale.** The yard's used price counts modules at 50% of list, and part sales pay 60%. Profit books the purchase and the sale in full. Nett worth books a fitted module and a spare at the same 50%, so moving a part between the ship and the pile does not change it, and selling the part lifts nett worth only by the gap over that book value. The no-strip-profit invariant must keep holding.
- **Power.** Every catalog template has a non-negative power margin with the engine on and while its best weapon fires, and no category is starved while firing. `TestTemplatePower` walks `BalanceMetrics` template probes and fails on a negative margin or a non-empty starved list.
- **Payback.** A new hull or a major upgrade pays for itself in about 10 to 30 hops of the activity it serves.

## Backgrounds

**Today:** starting nett worth is credits, plus the kit at the used-price rule on its current fit, plus spare parts at 50%, plus corporate shares at current sell prices, minus liabilities (unpaid fines and any commercial credit). Every player start, including the Tester fleet, loads the catalog template. None of them carries a private module list. The Tester kit is outside the wealth band. Share purchases and sales book through career expense/revenue `shares`; dividends book as revenue `dividends`. Commercial advances book revenue/expense `advances`; collected interest books expense `interest`. Published nett profit is the cash ledger minus outstanding principal, unpaid interest, and unpaid sanction fines.

- Every other background except the Entrepreneur starts between about d20,000 and d26,000 (test ceiling d27,000). After D-16 the Outlaw is d25,989 and the Researcher is d25,979.
- The Entrepreneur starts at d32,000 with no ship, about a fifth above the top of that band.
- Liquid credits run from d40, after the Outlaw pays the d500 fine, to the Entrepreneur's d32,000. The Outlaw starts with d540. The Researcher starts with d550. The Mall Rat starts with d1,500. The Soldier starts with d2,500. The White Collar starts with d3,800. The Gambler, Old Money, and Influencer start with d4,000. The Broker starts with d4,500. The Trader starts with d5,220. The Hotshot starts with d9,000. The Speculator starts with d10,000.
- The Wolff Warrior is the Outlaw's ship (used price d25,949). With d540 cash and the d500 fine, start value is d25,989.
- The Lancer 2SD is the Researcher's ship (used price d25,429). With d550 cash the start is d25,979.
- The Mall Rat flies the same Pegasus P101 as the Trader (used price d20,015) from Horizon Habitat. With d1,500 cash the start is d21,515. The Trader starts at Proxima with d5,220 for d25,235.
- The Soldier flies a Silhouette Mk8 (used price d21,042) from Tokirev Habitat. With d2,500 cash the start is d23,542.
- The Gambler flies a Krypton K3 (used price d21,190) from Pelagos Habitat. With d4,000 cash the start is d25,190. A mid-price antimatter refill is about 16.5% of used price.
- The Broker flies a Pegasus P105 (used price d19,670) from New Carthage Habitat. With d4,500 cash the start is d24,170.
- The Speculator flies a Juno 1088 (used price d14,584) from Fennet Habitat. With d10,000 cash the start is d24,584.
- Old Money flies a Krypton K5 limousine (used price d18,425) from Proxima Habitat. With d4,000 cash the start is d22,425.
- The Influencer flies a Krypton K2 (used price d16,369) from Horizon Habitat. With d4,000 cash the start is d20,369.
- The Hotshot flies a Flare-ON SS (used price d13,465) from La Bella Vista. With d9,000 cash the start is d22,465.
- White Collar flies a Pegasus P103 (used price d20,575) from Irasia Habitat. With d3,800 cash the start is d24,375.
- Reputation stays Outlaw 5, Old Money 8, Influencer 25, and 0 for everyone else. Day-one commercial credit capacity is d2,500 for the Outlaw and Old Money, and d24,000 for the Influencer; everyone else is ineligible. That capacity is liquidity and is not part of start value. Gates start at 15, then 25, 30, 40, 50, and 75. Five and eight still unlock nothing on day one.
- Each on-time delivery adds 1 reputation, and each late or cancelled charter removes 1 ([missions.md](missions.md)). Realised profit from trade, share sales, dividends, and salvage also grants reputation at **d1,000 per point** ([commercial_credit.md](commercial_credit.md)); starting Value(R) still prices kit reputation only.

A start at reputation R is R successful charters ahead of a start at 0. For each gate G that lead is `min(R, G)` deliveries on which the higher start can take work that opens at G. Let P(g) be the median, over sampled boards where the hull can fly at least one 1-hop offer, of the best charter pay per deadline hour at reputation g, and let D(G) be `max(0, P(G) - P(previous))`, with P(0) the ungated board. Then

`Value(R) = sum over gates G of min(R, G) * D(G)`

Measured with the balance tool's charter sample (6 days, three run seeds) on the Pegasus P111 (VitaCore luxury cabin plus a four-seat civic block: capacity 6, five passengers). Boards with no feasible offer stay out of the median. P sits near **76.7 to 78.0** credits per GST hour across reputations 0 through 75. D(15), D(25), and D(30) are 0: gated comfort work does not beat the best ungated offer on the days the hull can fly. Later steps are small (D(40) about 0.2, D(75) about 1.2):

- Value(5) is d7.
- Value(8) is d11.
- Value(25) is d33.

The band compares liquid credits, plus the kit at the used-price rule, plus Value(R). After D-16 those Value figures leave every start except the Entrepreneur inside d20,000 to d26,000 (Outlaw start plus Value(5) is about d25,996).

**Target:**

- **Start value band.** Keep the d20,000 to d26,000 band for every background except the Entrepreneur and the Tester. The comparison is liquid credits, plus the kit at the used-price rule, plus Value(R) above. Keep the Entrepreneur about a fifth above the top of the band (d30,000 to d32,000). That premium is for having to buy a hull, and it is smaller than the hull's price, because choosing the ship is already their edge.
- **Reputation time-value.** Price a starting reputation with Value(R), not by whether it reaches a gate. The current starts are 5, 8, and 25. Do not change those figures to chase the band. If a measured Value(R) is large enough to push a start out of the band, take it out of that background's credits.
- **Day-one income.** Every background can earn on day one with its kit through at least one activity: trade, a charter, or a bounty.
- **Earning power.** Compare backgrounds by start value and by first-run income from the start habitat. Revisit the Entrepreneur's premium after market depth, if that cash then dominates a career.

## Process and guard rails

Run the balance tool after any of these:

- A price change
- A new or retired SKU, template, or background
- A change to an economy or fuel constant
- A change to charter or bounty pay rules
- A change to share-market or commercial-credit catalog terms

```bash
$GODOT --headless --path . --script res://scripts/tools/balance_report.gd -- --out /tmp/balance_tables.md
```

The run takes about 2 minutes and prints each context phase as it finishes. Without `--out` it prints the tables, and `--title` sets the heading. For a full balance pass, write the tables to `docs/reports/balance_pass_<yyyy-mm>_tables.md`, put a dated report beside them, and update the targets here if they change.

| Target | Table in the tool's output |
| --- | --- |
| A full-hold trade hop earns 1.5 to 3 times the best charter hop | Template earning power (charter columns omit boards with no feasible offer, same rule as Value(R)) |
| Freight earns at least half of passenger pay per GST hour | Charter pay |
| Principal stake roughly one starting kit; dividends under a quarter of a passenger hop | Share dealing and shareholder income |
| Interest on one max advance to term under one passenger hop | Commercial credit |
| Value(R) from the P111 charter sample | Reputation time-value |
| No strictly dominated SKU without a recorded reason | Strictly dominated modules |
| Every SKU within 0.7 to 1.4 of fitted×premium (LS/cargo) or fuel-type curve | Module price curves, price-curve outliers |
| Weapon damage per second within its mount band | Weapons, weapon mount tiers |
| Mid-price refill at most 20% of used price | Fuel running cost by template |
| Loaded mass within the mass limit | Template mass and power |
| Refit hold within about 1.5 times the haulers' | Hold after a cargo refit |
| No negative power margin with the engine on | Template mass and power |
| Breach costs one to two typical runs | Hull repair bills by template |
| Armed hulls keep at least 60% of a bounty after costs | Bounty pay after rearming and repairs |
| Start value within d20,000 to d26,000, Entrepreneur about a fifth above | Backgrounds |

**Guard rails as tests.**

- `tests/test_balance_metrics.gd` asserts the no-strip-profit invariant, the tool's structure, life-support/cargo/fuel-type residual ratios inside 0.7–1.4 after stated premiums, and that template charter medians omit empty boards (hauler 1-hop > 0; no-charter combat hull stays 0).
- `tests/test_career.gd` asserts the starting nett-worth bands, and that profit stays the ranking column.
- `tests/test_assembler.gd` asserts that every template's full load is within its mass limit, that seeding skips rounds no fitted weapon fires, and that rearm bills the ammunition cost times the local index.
- `tests/test_fuel.gd` asserts that an antimatter tank stores the bunker plus 5% of its rated capacity, and that every template's mid-price refill stays within 20% of its used price.
- When the catalog meets another target, add it as an invariant test in the same change, so it cannot regress. Candidates:
  - No strictly dominated modules
  - No negative power margin
- Assert floors and invariants, never exact catalog counts.
