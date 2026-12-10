# Balance pass, December 2026

This is a point-in-time review of the catalog in `data/catalog/`, measured against the targets in [balance.md](../design/content/balance.md). Every number here comes from `scripts/tools/balance_report.gd`, which runs the real game code. The full tables are in [balance_pass_2026-12_tables.md](balance_pass_2026-12_tables.md). The previous measurement is [balance_pass_2026-10.md](balance_pass_2026-10.md). Open findings are backlog items D-14 to D-20 in [backlog.md](../design/architecture/backlog.md). D-13 (P111 seats / Value(R)) is done.

| Item | Value |
| --- | --- |
| Generated against | Catalog after D-13 (P111 civic life-support fit), 10 December 2026 |
| Follow-on | D-13 adds `gi_standard_civic_air` to the Pegasus P111. Tables regenerated. |
| Excluded | The Tester background and its kit. They are test-only content and get no recommendations. |
| Scope | Recommendations for open items; D-13 applied as a catalog fit change. |

## Summary

October's critical bugs are largely gone. Trade no longer multiplies charters by tens, mass limits bind, ammunition restocks, antimatter refills sit under 20% of used price, and paid repairs ship at d30 per hull point. The new systems and hulls bring a shorter list of open misses.

1. **The Pegasus P105 still overshoots the trade band.** Book-limited trade on that 20 t hold is about **4.6×** the median 1-hop passenger charter (d4,150 against d905). Four-tonne hulls sit near **1.0×**, so clamping the P105 into 1.5–3× without dropping the small holds under 1.5× remains the open trade problem.
2. **`advanced_raw_materials` dominates unflagged trade.** It is the trade pick on every measured hauler. Compute cores stay the densest good (d1,283 per tonne) but need `compute_integrated`.
3. **Commercial credit and share dealing land inside the clarified targets** once the tool measures them. Principal stakes, dividends, dealing spread, loan interest, and Principal fares all pass. Day-one credit capacity is reported and stays out of start wealth.
4. **The Wolff Mothership cannot complete bounties** with its survey-drone fit (0% completion in the hunter table). Several new Lancer trades sit above the 30-hop payback ceiling.
5. **D-13 done.** The P111 now carries a four-seat civic block beside the VitaCore luxury cabin (capacity 6). P is about 76.7–78.0; Value(5/8/25) are d7 / d11 / d33. Gated comfort work still does not beat the ungated median (D(15)–D(30) = 0), as in October.

| # | Finding | Severity | Fix | Backlog |
| --- | --- | --- | --- | --- |
| 1 | P105 trade about 4.6× charter; 4 t hulls near 1.0× | High | Data (margins / book), without breaking the 4 t floor | D-14 |
| 2 | `advanced_raw_materials` is the usual unflagged best | Medium | Data (commodity margins or mass) | D-15 |
| 3 | Outlaw and Researcher start value above d26,000 | Medium | Data (credits or kit cuts) | D-16 |
| 4 | Wolff Mothership bounty completion 0% | Medium | Data (weapon fit) or exclude from bounty roster | D-17 |
| 5 | Lancer trade payback above 30 hops | Medium | Data (used price or trade income) | D-18 |
| 6 | Price-curve outliers outside 0.7–1.4 remain | Medium | Data (flags priced, or curve groups split) | D-19 |
| 7 | Template charter 1-hop column reads 0 for most hulls | Low | Tool (feasibility / board aggregation) | D-20 |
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
- **Charter columns on templates** still median the best single feasible offer per board at reputation 0. Many hulls show a zero 1-hop charter median while the global passenger board does not; treat the Charter pay table as the charter benchmark.
- **Value(R)** skips boards with no feasible offer. After D-13 the P111 has five passenger seats; gated D(G) steps stay small because premium roles rarely beat the ungated median.
- **Credit overdue** with a full wallet clears principal installments before the overdue day, so the “7d +1 overdue” column matches the on-time 7-day interest when the advance is serviced.

## Findings

### 1. P105 trade still above the 1.5–3× band (High)

Against the median 1-hop passenger charter (d905):

| Hull | Trade per hop | Ratio to d905 |
| --- | ---: | ---: |
| Flare-ON SS / Juno 1088 / Krypton K3 (4 t) | 908 | 1.0× |
| Pegasus P101 / P103 / Krypton K2 (10 t) | 1,992 | 2.2× |
| Pegasus P105 (20 t) | 4,150 | 4.6× |

The standing target wants 1.5–3× on a book-limited hold. The P105 remains high. Pulling it down with the same clamps that keep the 4 t hulls above 1.5× is still the open lever from October's trade work.

**Recommendation.** Revisit book depth or unflagged margins so the P105 falls toward 3× without pushing the 4 t hulls under 1.5×. Special-hold premiums may stay higher.

### 2. One unflagged commodity dominates (Medium)

`advanced_raw_materials` is the trade pick on every measured template with a hold. It wins on **86.7%** of days on its usual best route. Compute cores lead per tonne (d1,283) behind `compute_integrated`. Luxury goods and pharmaceuticals lead the flagged list.

**Recommendation.** Flatten or diversify unflagged 1-hop margins so the best route rotates across days and hulls.

### 3. Reputation time-value on the P111 (D-13 done)

| Item | Before D-13 | After D-13 |
| --- | ---: | ---: |
| P(0) … P(75) | 21.3 … 21.6 | 76.7 … 78.0 |
| Value(5) | 2 | 7 |
| Value(8) | 3 | 11 |
| Value(25) | 8 | 33 |

The P111 now fits `gi_standard_civic_air` beside `prv_vitacore_l` (capacity 6, five passengers, luxury and habitat retained). Used price is d24,650. Influencer start value plus Value(25) stays inside the band. Gated comfort work still does not raise the median above ungated (D(15)–D(30) = 0); only D(40) and D(75) add small steps.

### 4. Start values: Outlaw and Researcher above d26,000 (Medium)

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
| Outlaw | 26,689 | d2,500 | Over d26,000 target; under test ceiling d27,000 |
| Researcher | 26,729 | ineligible | Lancer 2SD; same |
| Entrepreneur | 32,000 | ineligible | On the premium target |

White Collar sits comfortably in band. Day-one credit is correctly excluded from start value. Old Money and the Soldier show no first-run trade (empty holds); both keep day-one income through bounty-capable kits.

**Recommendation.** Trim Outlaw and Researcher credits or kit used value until start value (plus the tiny measured Value(R)) sits at or under d26,000.

### 5. Wolff Mothership bounty completion (Medium)

The Mothership's best weapon in the probe is `merc_lark_survey` (0 hull DPS). Hunter completion is **0%**. Other new combat hulls (Juno 1095-JSF, Silhouette Warden, Pegasus P103a, Lancer 2SX, Blackbird line) complete and keep well above 60% after rearm and a 25% hull repair. Median bounty pay on the board is **d3,263**.

**Recommendation.** Give the Mothership a hull-damage weapon for bounty work, or stop rolling it as a bounty target/hunter.

### 6. Lancer payback and other new hulls (Medium)

Trade payback on book-limited hops:

| Template | Payback hops | Notes |
| --- | ---: | --- |
| Ave One / Ave X | ~10 | Pass; unarmed starter hulls |
| Lancer 2SD | 28.8 | Inside 10–30 |
| Lancer 2SV / 2ST / 25S | 31–35 | Above 30 |
| Blackbird line | — | No hold; typical run is bounty pay |
| Wolff Logistico | 12.3 | Pass; mid-price refill 19.1% of used price |
| Juno 1095-JSF | — | Combat scout; antimatter refill 13.4% |

Every template's full load sits inside its mass limit. Power margins stay non-negative with the engine on and while firing. No module is strictly dominated with signature counted. Weapon mount medians are **13.0 / 15.3 / 22.2** hull DPS (targets 10–14 / 15–20 / 22–30).

**Recommendation.** Soften Lancer used prices or lift their book-limited trade income so payback returns to 10–30 hops. Leave sail Blackbirds' zero refill row as a sail quirk, not a miss.

### 7. Price-curve outliers (Medium)

Life support, cargo, and fuel still show ratios outside 0.7–1.4 once capability flags are ignored by the plain curve fit. Luxury cabins (Helios Lounge 5.27×) and flagged holds (secure compute, military) sit high by design; bare dry holds and yard tanks sit low. The dominance gate is clean; the curve band is not.

**Recommendation.** Split curve groups by flag, or price flags as stated premiums so the residual ratio lands in band.

### 8. Template 1-hop charter column (Low)

Most template rows show **0** best 1-hop charter while Charter pay reports a median 1-hop passenger reward of **d905** and freight stacked pay of **d397 per GST hour** (above half of passenger d240 per GST hour). The template walk's board median is sparse for many fits. Prefer the Charter pay table until the template aggregation is tightened.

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
- Every armed hunter that completes keeps **≥60%** after rearm and 25% hull repair (Mothership excepted; see finding 5).
- Mid-price refill ≤20% of used price on every template that burns fuel.
- Repair rate **d30** per hull point at index 1.0; median yard about **d45** per point.

## Order of work

1. ~~**D-13**~~ — Done: P111 civic life-support fit; Value(R) re-measured.
2. **D-14** then **D-15** — Bring the P105 trade ratio into 1.5–3× without collapsing the 4 t floor; diversify the unflagged best good.
3. **D-16**, **D-17**, **D-18** — Trim Outlaw and Researcher start value; retune the Mothership bounty fit; pull Lancer payback under 30 hops.
4. **D-19** — Clean price-curve outliers where flags do not already explain them.
5. **D-20** — Optionally tighten the template 1-hop charter aggregation in the balance tool.
