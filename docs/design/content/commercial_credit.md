# Commercial credit

**Status:** Playable. Finance corporations offer short-term unsecured advances from a **Commercial credit** office tab. Reputation gates limits, rates, and how many advances may be open at once. Outstanding balances reduce published career profit and nett worth.

## Desk

- Corporations with `"desks": ["commercial_credit"]` in [`corporations.json`](../../../data/catalog/corporations.json) add a third office tab beside charters and Investor relations. Today that is every `practice: finance` corporation: Chettiar, Creus, Dar al-Nour, GRC, Hanseatic, House of Roth, and The Octagon.
- A corporation may list at most one extra desk. Translation solutions and commercial credit never share an office.
- Drawing and voluntary repayment require being docked at that corporation’s matching office. The daily sweep does not.

## Terms

Catalog: [`data/catalog/commercial_credit.json`](../../../data/catalog/commercial_credit.json).

| Reputation | Limit per advance | Daily rate | Max concurrent advances |
|------------|-------------------|------------|-------------------------|
| 0 | — | — | ineligible |
| 1 | d2,500 | 1.0% | 1 |
| 15 | d8,000 | 0.7% | 2 |
| 25 | d12,000 | 0.55% | 2 |
| 40 | d20,000 | 0.40% | 3 |
| 50 | d28,000 | 0.30% | 4 |
| 75 | d40,000 | 0.20% | 5 |

- Minimum draw d500. Term is **7 or 14 GST days**; the term does not change the rate.
- At most one open advance per corporation. A reputation drop does not close an advance already open; it only blocks new draws while the open count is at or above the new cap.
- Shareholder standing in that corporation discounts the quoted rate (`credit_rate_discount` on share-market tiers): Associate 5%, Partner 10%, Principal 20%. The rate locks at draw.

## Interest and collection

- Simple interest on remaining principal, rounded to the nearest credit, at least d1 while principal remains. Unpaid interest does not itself earn interest.
- The draw day does not accrue. Each later GST day accrues once. After the due day the locked rate is multiplied by `overdue_rate_factor` (2).
- Daily settlement walks skipped days (translation lumps) and, for each day: accrues, then collects oldest advance first — unpaid interest, then a **principal installment** of `ceil(amount drawn / term days)` (not the whole wallet). After the due day the remaining principal is due in full, still subject to cash on hand.
- Interest collection may cross zero **once per day-step** when credits start at zero or above. If credits are already negative, that step collects nothing. Principal never drives the overdraft. Office repayment uses `try_spend_credits` and will not overdraw.

## Reputation from profit

Charter outcomes still move reputation by ±1. Separately, realised gains fill a persisted remainder; every d1,000 grants +1 reputation.

- Commodity sales: proceeds minus released cost basis (full proceeds when no basis was recorded).
- Share sales: the same basis rule.
- Dividends and salvage cash rewards count in full.
- Charter pay and part sales do not fill this pool. Losses do not reduce the remainder.

## Career profit and nett worth

Liabilities = outstanding principal + unpaid interest + unpaid sanction fines.

- Published nett profit (career overlay, time-limit and career-end screens, hall of fame) is the cash ledger minus liabilities.
- Nett worth subtracts the same liabilities from assets.
- Drawing books revenue `advances` and a matching principal liability. Repaying principal books expense `advances`. Interest sits in liabilities until collected, then books expense `interest`.

## Code map

| Piece | Path |
|-------|------|
| Catalog | `commercial_credit.json`, `Catalog.get_commercial_credit_config` |
| Rules / settle | `scripts/gameplay/commercial_credit.gd` |
| Daily hook | `scripts/gameplay/credit_subsystem.gd` |
| UI | `scripts/ui/commercial_credit_panel.gd`, `corporate_office_panel.gd` |
| Tests | `tests/test_commercial_credit.gd` |
