# Corporate shares

**Status:** Playable. Every `corporate_office` hosts Investor relations. Quotes, dividends, shareholder desk charters, settlement rate bonuses, Principal fares, and market encounters are live.

## Desk

- Visit a corporation's office and open the **Investor relations** tab.
- Buy and sell that corporation's shares only while docked at a matching office.
- The mid quote is deterministic from the career `run_seed`, corporation, and GST day. Sell price is the mid quote less the catalog dealing spread.
- The office ticker can print a quote line (price, day move, next dividend date).

## Pricing and dividends

Catalog: [`data/catalog/share_market.json`](../../../data/catalog/share_market.json).

- Each corporation has a **nominal** price. Live quotes drift within a band, with weekly noise and light daily jitter, then clamp to a floor/ceiling fraction of nominal.
- Random encounters can apply temporary **price shifts** (half-life decay), **special dividends**, or **dividend scale** windows.
- Ordinary dividends settle on GST week boundaries (days 1, 8, 15, 22, 29 of each month). Yield is randomised in the catalog range and paid per share held. Multi-day translation jumps catch up in closed form so skipped `on_day` ticks do not drop weeks.
- New careers stamp `share_dividend_week` to the current week so the first settlement does not back-pay.

## Shareholder ladder

Tiers are catalog strings (`id`, `name`, `min_shares`, `desk_offers`, `charter_rate_bonus`, `principal_fares`). Default ladder:

| Tier | Shares | Desk charters | Charter rate | Credit rate | Principal fares |
|------|--------|---------------|--------------|-------------|-----------------|
| Shareholder | 1 | 2 | — | — | no |
| Associate | 5 | 3 | +5% | −5% | no |
| Partner | 10 | 4 | +10% | −10% | no |
| Principal | 20 | 4 | +15% | −20% | yes |

- Corporate desks post their ordinary roll plus a shareholder slice. Slice offers carry `min_shares` and are visible to everyone; Accept is gated.
- On-time charter settlement adds a separate rate-bonus line for the charter's `corporation_id`, based on shares held when paid (same pattern as the early-finish bonus).
- Commercial credit desks discount the quoted daily rate by `credit_rate_discount` for shares held in that corporation when the advance is drawn ([commercial_credit.md](commercial_credit.md)).
- `PlayerAffiliation.is_affiliated` is Principal standing (20 shares) for that corporation, unlocking Corporate principal passenger fares.

## Encounters

Effect kind `share_event` on hub/branch encounters can pick `local` or `any` corporation, then apply price or dividend shocks once when the plan becomes active. Catalog entries: share rally, slump, special dividend, dividend suspension. Rules: [encounters.md](encounters.md).

## Money flow and nett worth

- Share purchases are career expenses (`shares`); sales and dividends are revenue (`shares` / `dividends`).
- Hall-of-fame **nett worth** includes the portfolio valued at current sell prices (`ShareMarket.portfolio_value`), alongside credits, ships, spares, cargo, minus liabilities (unpaid fines and commercial credit).

## Code map

| Piece | Path |
|-------|------|
| Catalog | `share_market.json`, `Catalog.get_share_market_config` |
| Quotes / trade / dividends | `scripts/gameplay/share_market.gd` |
| Tiers / gates | `scripts/gameplay/shareholder_standing.gd` |
| Daily settle | `scripts/gameplay/share_market_subsystem.gd` |
| UI | `scripts/ui/investor_relations_panel.gd`, `corporate_office_panel.gd` |
| Tests | `tests/test_share_market.gd` |
