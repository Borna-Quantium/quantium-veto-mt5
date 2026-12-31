<div align="center">

<img src="docs/images/Quantium_logo69.png" alt="Quantium Fox-Q Logo" width="96" />

# QUANTIUM VETO v3.0

**Zero-DLL MetaTrader 5 Prop-Firm Risk Firewall & Visual Execution Manager**

[![Platform](https://img.shields.io/badge/Platform-MetaTrader%205%20(MQL5)-1f252e?style=flat-square)](https://www.metatrader5.com/)
[![Version](https://img.shields.io/badge/Version-3.00-fc6614?style=flat-square)](docs/ARCHITECTURE.md)
[![Build](https://img.shields.io/badge/MetaEditor64-0%20Errors%20%7C%200%20Warnings-4ab866?style=flat-square)](TEST/)
[![Dependencies](https://img.shields.io/badge/DLL%20%2F%20WebRequest-Zero-2c3340?style=flat-square)](docs/ARCHITECTURE.md)
[![License](https://img.shields.io/badge/License-MIT-4eb8aa?style=flat-square)](LICENSE)

*Deterministic drawdown enforcement, dynamic risk step-down, anti-tilt lockout, and boxless 3-line execution — compiled strictly in native MQL5.*

<br/>

<img src="docs/images/veto-dark-dashboard.png" alt="QUANTIUM VETO v3.0 Dark Mode Dashboard" width="490" />

</div>

## The Mathematical Reality of Prop-Firm Failure

Most funded-account failures do not come from losing strategies. A strategy with a positive expected value still breaches a 5% daily or 10% total drawdown limit when execution variance compounds unchecked:

- **Fixed risk during drawdowns:** Losing 5 consecutive `1.0%` trades leaves `-4.9%`, breaching a `5.0%` daily limit after slippage. Stepping down automatically turns the same streak into a survivable drawdown with enough runway to recover.
- **Rounding over-risk:** Sizing calculators that round lots up (`0.125 -> 0.13`) silently push worst-case stop-loss risk past your intended cap on every trade.
- **Partial-close miscounting:** Counting each `DEAL_ENTRY_OUT` leg separately turns 3 partial closes from one winning trade into fake trade counts or false loss streaks.
- **Broker protocol traps:** Hardcoded `ORDER_FILLING_FOK` rejects orders on ECN/Raw brokers (`10030`), missing bid/ask distance checks cause `10016`, halted markets trigger infinite close loops (`10018`), and terminal restarts wipe in-memory daily locks.
- **Unpriced execution friction:** Spread spikes, rollover thin-book hours (`21:55-22:15`), high-impact news releases, and weekend gaps bypass discretionary discipline.

## How QUANTIUM VETO Raises Survival & Pass Probability

Every module targets a specific mathematical or behavioral failure mode — removing human error before the order reaches the broker:

| Module | What It Enforces | Concrete Edge |
| --- | --- | --- |
| **Cushioned Drawdown Firewall** | `5/10`, `6/12`, `4/8`, `5/10 Trailing`, or `CUSTOM` minus `InpSafetyCushionPct` (`0.40%`) | Triggers flatten + lock inside the firm's hard breach line so slippage never ends an account. |
| **Dynamic Risk Step-Down** | `100%` (DD `< 1.5%`) → `50%` (DD `>= 1.5%`) → `25%` (DD `>= 3.0%`) | Automatically extends drawdown runway during losing streaks and feeds the reduced `%` directly into lot sizing. |
| **Floor-Only Risk Engine** | Strictly `MathFloor` to `SYMBOL_VOLUME_STEP` using `SYMBOL_TRADE_TICK_VALUE_LOSS` | Worst-case SL loss never exceeds your dollar risk budget by even `$0.01`. |
| **Anti-Tilt & Consistency Shields** | Consecutive-loss cooldown (`3 -> 120m`), daily trade cap (`5`), daily profit lock (`2.0%`), Friday flatten (`20:45`) | Stops revenge trading, overtrading, and payout consistency violations. Groups partial closes by `DEAL_POSITION_ID` and ignores balance/credit deals. |
| **Total Open Exposure Cap** | Live sum of worst-case SL risk across all open positions (`1.50%` cap) | Recomputed fresh immediately before every order click so stacked risk never slips through. |
| **Single-Fire Execution Engine** | One authoritative `MOUSE_MOVE` release click gate + `g_order_in_flight` + `1500ms` cooldown | Prevents MT5 duplicate event queues from firing multiple orders on a single click during blocking ECN `OrderSend()` latency. |
| **Boxless 3-Line Chart Execution** | Draggable `ENTRY` / `SL` / `TP` lines with `Consolas Bold` labels directly above each line | Market & all 4 Pending order types (`BUY LIMIT`, `BUY STOP`, `SELL LIMIT`, `SELL STOP`). Pending mode stays locked across ticks until `MKT` reset. |
| **Live Market Anti-Trap Shield** | Spread spike cap, native MT5 Economic Calendar (`5m / 5m`), rollover thin-book filter, news-deferred `P1R` | Blocks toxic fills without external APIs or `WebRequest`. Degrades cleanly to `SIM` inside Strategy Tester. |
| **Crash-Safe State + `JSONL` Black-Box** | Atomic temp-file write + `FileMove(..., FILE_REWRITE)` + `GlobalVariable` mirror + `diag/*.jsonl` | Survives timeframe switches, restarts, and VPS reboots without losing an active lock. Self-heals `$0.00` offline feeds to `STANDBY`. |

## Visual Walkthrough

Dual-theme `CCanvas` console with zero drop shadows, zero dashed borders, adaptive viewport + DPI scaling (`>= 10.0pt` minimum font floor), title-bar **Pin/Unpin** drag lock, and a **Zero-DLL Copy Bar** on the `ABOUT` tab.

| Light Mode (`#faf1e8`) — `VETO` Firewall | Light Mode (`#faf1e8`) — `TRADE` Console |
| :---: | :---: |
| <img src="docs/images/veto-light-dashboard.png" alt="Light Mode VETO Tab" width="400" /> | <img src="docs/images/veto-light-trade.png" alt="Light Mode TRADE Tab" width="400" /> |

| Dark Mode (`#2c3340`) — `VETO` Firewall | Dark Mode (`#2c3340`) — `TRADE` Console |
| :---: | :---: |
| <img src="docs/images/veto-dark-dashboard.png" alt="Dark Mode VETO Tab" width="400" /> | <img src="docs/images/veto-dark-trade.png" alt="Dark Mode TRADE Tab" width="400" /> |

**Boxless 3-Line Chart Execution (Dynamic Pending Mode — `BUY STOP`):**

<p align="center">
  <img src="docs/images/veto-chart-lines.png" alt="Boxless MT5-Mobile 3-Line Execution Overlay" width="760" />
</p>

<p align="center">
  <sub>Captured on a live $5,000 ECN Demo account (<code>XAUUSD_o</code>). Note: <code>veto-chart-lines.png</code> and <code>veto-dark-trade.png</code> show <code>LOT N/A</code> / <code>0.00 LOT</code> because risk was set to <code>0.05%</code> (<code>$2.50</code>) with an <code>814-906 pt</code> stop (below the broker's <code>0.01</code> minimum lot) — proving floor-only over-risk rejection in real time.</sub>
</p>

**Collapsed Floating Badge (`64x64` scaled orange circle with pure-white Fox-Q logo & live status dot):**

<p align="center">
  <img src="docs/images/veto-collapsed-badge.png" alt="Collapsed Floating Fox-Q Badge" width="96" />
</p>

## Objective Feature Comparison

| Capability | Manual Trading | Standard Lot Sizers | **QUANTIUM VETO v3.0** |
| --- | :---: | :---: | :---: |
| Cushioned prop presets (`5/10`, `6/12`, `4/8`, Trailing) | Manual | No | **Built-in** |
| Dynamic DD risk step-down (`100% -> 50% -> 25%`) | Manual | No | **Built-in** |
| Strict floor-only lot sizing (`0%` over-risk) | Error-prone | Usually | **Built-in** |
| Partial-close-safe Tilt (`DEAL_POSITION_ID`) & Profit Lock | No | No | **Built-in** |
| News-deferred `PARTIAL 1R` + Native MT5 Calendar | No | No | **Built-in** |
| Single-fire execution gate + `1500ms` order cooldown | N/A | Rare | **Built-in** |
| Boxless 3-line Market + 4 Pending types w/ live `$` & R:R | No | Line-based | **Built-in** |
| ECN filling fallback (`RETURN/IOC/FOK`) + `10018` backoff | N/A | Partial | **Built-in** |
| Crash-safe atomic disk state + `JSONL` telemetry | No | Basic | **Built-in** |
| Zero DLL / Zero `WebRequest` / Zero Signal Generation | N/A | Varies | **100% Native MQL5** |
| Automated MQL5 SelfTest + Python `TEST/` Lab | No | No | **20 MQL5 + 19 pytest** |

## Architecture & Verification Proof

See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) for the full module dependency diagram, state machine, and `QVT_V1` persistence schema.

- **Strict Compilation (`MetaEditor64 5.0.0.6410`, `#property strict`):**
  - `MQL5/Experts/QUANTIUM_VETO.mq5` — **`0 errors, 0 warnings`** (`208,752` B `.ex5`)
  - `MQL5/Scripts/QUANTIUM_VETO_SelfTest.mq5` — **`0 errors, 0 warnings`** (`66,636` B `.ex5`)
- **Isolated Clean-Room Build:** **`0 errors, 0 warnings`** (zero hidden local dependencies)
- **Automated Verification Lab (`TEST/`):**
  - `TEST/static_scanner.py` — **`passed: true`** (`0` Persian/non-ASCII code, `0` DLL/`WebRequest`, `0` dashed UI calls, `0` secrets, `12/12` locked palette tokens, `0` `<10pt` fonts)
  - `TEST/golden_math_verify.py` — Independent `decimal.Decimal` verification across `$5,000` ECN Demo scenarios (`XAUUSD_o`, `EURUSD_o`, `USTEC`, `USOIL`, DD/cushion/step-down) — **`PASS`** to `$0.01`
  - `pytest TEST/test_quantium_veto.py` — **`19/19 passed`** (Unit, Fuzz/Edge, Fault-Injection, Regression)
- **Embedded Assets:** `docs/images/Quantium_logo69.png` is compiled reproducibly via [`tools/build_logo_assets.py`](tools/build_logo_assets.py) into optical-centered 32-bit BGRA BMPs embedded directly inside the `.ex5` via `#resource`.

## Quick Installation

- **Pre-compiled binaries (fastest):** Download `QUANTIUM_VETO.ex5` and `QUANTIUM_VETO_SelfTest.ex5` directly from [Release v3.0.0](https://github.com/Borna-Quantium/quantium-veto-mt5/releases/tag/v3.0.0), then drop them into `MQL5/Experts/` and `MQL5/Scripts/`.

**Or build from source:**

1. Copy `MQL5/Experts/QUANTIUM_VETO.mq5`, `MQL5/Include/QuantiumVeto/*` (including `Assets/*.bmp`), and `MQL5/Scripts/QUANTIUM_VETO_SelfTest.mq5` into your MT5 Data Folder (`File -> Open Data Folder -> MQL5/`).
2. Compile in MetaEditor (`F7`) — requires only standard `<Canvas\Canvas.mqh>` included with MT5 (`0 errors, 0 warnings`).
3. Attach `QUANTIUM_VETO` to any chart, enable **Algo Trading**, pick your prop preset and `InpSafetyCushionPct`.
4. Optional verification: run `Scripts/QUANTIUM_VETO_SelfTest` on a demo chart to verify all **20 test groups** (`T1-T20`) in the Experts log.

## Key Input Parameters

| Parameter | Default | Purpose |
| --- | :---: | --- |
| `InpPropPreset` | `PROP_5_10_STATIC` | Universal firm preset (`5/10`, `6/12`, `4/8`, `5/10 Trail`, `CUSTOM`) |
| `InpSafetyCushionPct` | `0.40` | Buffer subtracted from Daily & Total breach caps |
| `InpEnableDynamicRisk` | `true` | Steps risk down `100% -> 50%` (at `1.5%` DD) `-> 25%` (at `3.0%` DD) |
| `InpDailyProfitLockPct` | `2.0` | Locks day once consistency-safe gain cap is reached (`0 = Off`) |
| `InpMaxConsecLosses` / `InpTiltCooldownMin` | `3` / `120` | Cooldown lockout after consecutive losing positions |
| `InpMaxDailyTrades` | `5` | Daily closed-position cap (`DEAL_POSITION_ID` grouped) |
| `InpMaxOpenRiskPct` | `1.50` | Maximum concurrent open SL exposure across account |
| `InpFridayFlattenEnable` | `true` | Closes exposure at `20:45` Friday before weekend gap |
| `InpMaxSpreadPoints` | `50` | Spread spike execution gate (`0 = Off`) |
| `InpEnableNewsFilter` | `true` | Native MT5 Calendar filter (`5m` before / `5m` after) |
| `InpResetDemoLock` | `false` | Clears saved lock **strictly on DEMO accounts** (ignored on Real) |
| `InpDefaultTheme` | `THEME_LIGHT` | Default UI theme (`#faf1e8` Light / `#2c3340` Dark) |

## Compliance & Disclaimer

`QUANTIUM VETO` is strictly risk-monitoring, sizing, and execution-safety infrastructure. It does **not** generate trading signals, does **not** use external DLLs or `WebRequest`, and does **not** execute high-frequency or latency-arbitrage logic. Software firewalls cannot eliminate market gaps, extreme slippage, broker outages, or discretionary trading losses. Validate all parameters on a demo account before live deployment.

## Custom Quantitative Engineering & Contact

Available for custom MT5/MQL5 execution systems, institutional risk firewalls, Python backtest/drift auditing, and automated trading infrastructure:

- **Website:** https://borna-quantium.github.io
- **GitHub:** https://github.com/Borna-Quantium
- **Email:** bornaquantium@gmail.com
- **Telegram:** [@Borna_Quantium](https://t.me/Borna_Quantium)
- **Discord:** `borna_quantium`
- **X:** [@Borna_Quantium](https://x.com/Borna_Quantium)

Released under the [MIT License](LICENSE) — © 2027 Borna — Quantium.
