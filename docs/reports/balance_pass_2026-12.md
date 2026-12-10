# Balance pass, December 2026

This is a point-in-time review of the catalog in `data/catalog/`, measured against the targets in [balance.md](../design/content/balance.md). Every number here comes from `scripts/tools/balance_report.gd`, which runs the real game code. The full tables are in [balance_pass_2026-12_tables.md](balance_pass_2026-12_tables.md). The previous measurement is [balance_pass_2026-10.md](balance_pass_2026-10.md). December balance backlog items D-13 through D-20 are done.

| Item | Value |
| --- | --- |
| Generated against | Catalog after D-20 template charter aggregation, 10 December 2026 |
| Follow-on | D-20 omits empty boards from template charter medians (same rule as Value(R)). Tables regenerated. |
| Excluded | The Tester background and its kit. They are test-only content and get no recommendations. |
| Scope | D-13–D-20 recorded as applied; no open December balance findings. |

## Summary

October's critical bugs are largely gone. Trade no longer multiplies charters by tens, mass limits bind, ammunition restocks, antimatter refills sit under 20% of used price, and paid repairs ship at d30 per hull point. The December pass closes the P105 trade overshoot and the unflagged monopoly.

1. **D-14 done.** Book-limited trade sits in the 1.5–3× band: about **1.6× / 2.8× / 2.9×** on 4 t / 10 t / P105 against the median 1-hop passenger charter (d905).
2. **D-15 done.** Unflagged picks rotate by hold (`advanced_raw_materials`, `energy`, `industrial_components`). Cross-day unflagged winners share the board instead of one SKU owning every hauler row.
3. **Commercial credit and share dealing land inside the clarified targets** once the tool measures them. Principal stakes, dividends, dealing spread, loan interest, and Principal fares all pass. Day-one credit capacity is reported and stays out of start wealth.
4. **D-17 done.** Attack-drone nested weapons now count for hull DPS; the Mothership Hornet bay completes bounties (**100%**, about **81%** kept at 25% hull damage) and ships a Helios light laser as airframe fallback.
5. **D-13 done.** The P111 now carries a four-seat civic block beside the VitaCore luxury cabin (capacity 6). P is about 76.7–78.0; Value(5/8/25) are d7 / d11 / d33. Gated comfort work still does not beat the ungated median (D(15)–D(30) = 0), as in October.
6. **D-18 done as collateral.** Lancer 2SV / 2ST / 25S trade payback fell into the 10–30 hop band when book-limited income rose with the D-14/D-15 retune.
7. **D-16 done.** Outlaw and Researcher start values are d25,989 and d25,979 after modest Wolff / Lancer chassis list cuts (Outlaw + Value(5) ≈ d25,996).
8. **D-19 done.** Life-support and cargo residuals sit in 0.7–1.4 after stated flag premiums; fuel curves split by `fuel_type`.
9. **D-20 done.** Template Best 1-hop charter omits boards with no feasible offer; haulers show conditional pay instead of collapsing to 0.

| # | Finding | Severity | Fix | Backlog |
| --- | --- | --- | --- | --- |
| - | Template 1-hop charter aggregation | Pass | Skip empty boards (D-20) | — |
| - | Price-curve residuals in 0.7–1.4 after premiums | Pass | Stated LS/cargo premiums + fuel|type (D-19) | — |
| - | Mothership bounty completion / keep | Pass | Nested attack DPS + Helios laser (D-17) | — |
| - | Outlaw / Researcher start ≤ d26,000 | Pass | Chassis list cuts (D-16) | — |
| - | P105 trade band / unflagged diversification | Pass | Thin books + competing base prices (D-14 / D-15) | — |
| - | Lancer trade payback 10–30 hops | Pass | Collateral of D-14 / D-15 (was D-18) | — |
| - | P111 seats / Value(R) sample | Pass | Civic block on P111 (D-13) | — |
| - | Shares, credit interest, freight ≥ half passenger, weapons, fuel, mass, power, bounty keep | Pass | — | — |

## Method

`BalanceMetrics` builds every table through the game's own functions, as in October, plus:

- `ShareMarket` quotes, dealing spread, and `last_dividend_per_share` over the trade window and charter run seeds
- Principal terminal fares and `min_shares` desk counts from the sampled boards
- `CommercialCredit.draw` / `settle_to_day` at the Creus Proxima desk for each reputation band
- `Value(R)` on the Pegasus P111 from sampled boards, counting only habitat-days where the hull can fly at least one 1-hop offer

```bash
GODOT=~/opt/Godot_v4.7.2-stable_linux.x86_64 $GODOT --headless --path . \
  --script res://scripts/tools/balance_report.gd \
  -- --out docs/reports/balance_pass_2026-12_tables.md \
  --title "Balance pass 2026-12: tables"
```

Read the numbers with these limits:

- **Credits per hop** remains the yardstick. Real minutes per hop are still unmeasured.
- **Trade** is book-capped on a fresh-day board; credits are unlimited.
- **Charter columns on templates** median the best single feasible offer per board at reputation 0, omitting boards with no feasible work (same rule as Value(R) after D-20). A zero means the hull never flies that class of work in the sample. The Charter pay table remains the pooled posted-reward benchmark (d905).
- **Value(R)** skips boards with no feasible offer. After D-13 the P111 has five passenger seats; gated D(G) steps stay small because premium roles rarely beat the ungated median.
- **Credit overdue** with a full wallet clears principal installments before the overdue day, so the “7d +1 overdue” column matches the on-time 7-day interest when the advance is serviced.

## Findings

### 1. P105 trade band restored (D-14 done)

Against the median 1-hop passenger charter (d905):

| Hull | Trade per hop | Ratio to d905 |
| --- | ---: | ---: |
| Flare-ON SS / Juno 1088 / Krypton K3 (4 t) | 1,418 | 1.6× |
| Pegasus P101 / P103 / Krypton K2 (10 t) | 2,545 | 2.8× |
| Pegasus P105 (20 t) | 2,665 | 2.9× |

Thinning unflagged books (especially `advanced_raw_materials`, `consumer_goods`, `energy`, and `industrial_components`) binds the 20 t hold before the 4 t floor. Raising competing unflagged base prices lifts the small holds above 1.5×. Special-hold premiums stay in band: luxury about 1.5× the best unflagged per tonne; compute cores about five times.

### 2. Unflagged best good rotates (D-15 done)

Template trade picks now rotate by hold size: `advanced_raw_materials` on 4 t, `energy` on 10 t, `industrial_components` on the P105. Cross-day unflagged margin winners share the sample window across consumer goods, advanced raw materials, and industrial components instead of one SKU owning every hauler row.

### 3. Reputation time-value on the P111 (D-13 done)

| Item | Before D-13 | After D-13 |
| --- | ---: | ---: |
| P(0) … P(75) | 21.3 … 21.6 | 76.7 … 78.0 |
| Value(5) | 2 | 7 |
| Value(8) | 3 | 11 |
| Value(25) | 8 | 33 |

The P111 now fits `gi_standard_civic_air` beside `prv_vitacore_l` (capacity 6, five passengers, luxury and habitat retained). Used price is d24,650. Influencer start value plus Value(25) stays inside the band. Gated comfort work still does not raise the median above ungated (D(15)–D(30) = 0); only D(40) and D(75) add small steps.

### 4. Start values in band (D-16 done)

| Background | Start value | Day-one credit | Notes |
| --- | ---: | --- | --- |
| Influencer | 20,369 | d24,000 | Inside band; large credit liquidity |
| Mall Rat | 21,515 | ineligible | Same P101 kit as Trader, less cash |
| Hotshot | 22,465 | ineligible | |
| Old Money | 22,425 | d2,500 | No hold; bounty-capable limousine |
| Soldier | 23,542 | ineligible | No hold; bounty-capable Mk8 |
| White Collar | 24,375 | ineligible | New start; Pegasus P103 |
| Broker | 24,170 | ineligible | P105 |
| Speculator | 24,584 | ineligible | Juno 1088 |
| Trader | 25,235 | ineligible | |
| Gambler | 25,190 | ineligible | |
| Outlaw | 25,989 | d2,500 | In band; + Value(5) ≈ d25,996 |
| Researcher | 25,979 | ineligible | In band after Lancer chassis trim |
| Entrepreneur | 32,000 | ineligible | On the premium target |

D-16 cut `wolff_chassis` to d17,300 and `lancer_chassis` to d22,250. Outlaw cash and the d500 fine are unchanged. Day-one credit stays excluded from start value.

### 5. Wolff Mothership bounty completion (D-17 done)

The 0% hunter row was a probe gap: bay hosts launch without firing nested `attack_weapon_id` guns. Crediting that nested DPS makes `go_hornet_bay` the Mothership's best weapon (**22.2** hull DPS). Hunter completion is **100%** with about **81%** kept after rearm and a 25% hull repair. The light hardpoint now carries `hw_helios_light_laser` as airframe fallback; convoy screen, vial sample (retrieval + sensor), and Hornet still cover every drone capability. Median bounty pay on the board is about **d3,358**.

### 6. Lancer payback (D-18 done)

Trade payback on book-limited hops after the D-14/D-15 income lift:

| Template | Payback hops | Notes |
| --- | ---: | --- |
| Ave One / Ave X | ~6 | Pass; unarmed starter hulls |
| Lancer 2SD | 18.5 | Inside 10–30 |
| Lancer 2SV / 2ST / 25S | 20–23 | Inside 10–30 (was 31–35) |
| Blackbird line | — | No hold; typical run is bounty pay |
| Wolff Logistico | 9.62 | Pass; mid-price refill still under 20% of used price |
| Juno 1095-JSF | — | Combat scout; antimatter refill under 20% |

Every template's full load sits inside its mass limit. Power margins stay non-negative with the engine on and while firing. No module is strictly dominated with signature counted. Weapon mount medians stay in the design bands.

### 7. Price-curve residuals (Pass — D-19)

Life support and cargo now fit an unflagged spine and multiply by stated flag premiums (`ls_habitat` 2.2, `ls_comfort` 1.5, `ls_luxury` 4.5; hold flags `secure_cargo` 2.0, `military_grade` 3.0, `compute_integrated` 4.0, `refrigerated` 1.8, `biohazard` 2.4, `life_support_integrated` 2.4). Fuel tanks curve by chemistry. Residual ratios for those groups sit inside 0.7–1.4; the outlier gate matches the design band. A few comfort and bonded-hold list prices were nudged so unexplained residuals cleared without compressing Helios luxury cabin prices.

### 8. Template 1-hop charter column (Pass — D-20)

Template Best 1-hop charter now omits habitat-days with no feasible offer, matching Value(R). Haulers report conditional pay in the same ballpark as before the inclusive-zero collapse; combat and no-hold hulls that never take charters stay at 0. Charter pay still reports the pooled posted median (**d905**) and freight stacked pay (**d397 per GST hour**, above half of passenger **d240**).

## Systems that pass

### Share dealing

- Median 20-share nominal cost **d18,500 / d26,000 / d35,000** (cheap / median / dear). Median sits inside one starting kit (d20,000–d32,000); the dearest Principal stake is a little above.
- Same-day round trip on 20 shares: **−d500** (dealing spread).
- Median weekly dividend on 20 shares: **d100**, under a quarter of the d905 passenger hop.
- Principal fares: median **d1,286**, **d288 per GST hour** against ungated **d240** (~1.2×, inside the ~2× risk premium).
- Principal charter rate bonus remains the catalog **+15%**.

### Commercial credit

Interest on one maximum advance held to term stays under one median passenger hop at every band (worst 14-day figure **d630** at reputation 50). Full-book 14-day interest reaches **d3,000** at reputation 75 (five desks × d40,000). Draws stay nett-worth neutral. Outlaw, Old Money, and Influencer can draw on day one; everyone else is ineligible.

### Freight, bounty keep, fuel, repairs

- Freight stacked pay **d397 / GST hour** ≥ half of passenger **d240 / GST hour**.
- Every armed hunter that completes keeps **≥60%** after rearm and 25% hull repair (Mothership included after D-17).
- Mid-price refill ≤20% of used price on every template that burns fuel.
- Repair rate **d30** per hull point at index 1.0; median yard about **d45** per point.

## Order of work

1. ~~**D-13**~~ — Done: P111 civic life-support fit; Value(R) re-measured.
2. ~~**D-14** / **D-15**~~ — Done: P105 trade ratio in 1.5–3×; unflagged best good rotates. Lancer payback (was **D-18**) fell into band with the same retune.
3. ~~**D-16**~~ — Done: Outlaw and Researcher start ≤ d26,000 via Wolff / Lancer chassis list cuts.
4. ~~**D-17**~~ — Done: credit attack-drone nested DPS; Mothership Helios laser + Hornet hunter row passes keep.
5. ~~**D-19**~~ — Done: stated LS/cargo premiums, fuel|type curves, residual band clean.
6. ~~**D-20**~~ — Done: template charter medians omit empty boards.
