"""Independent first-principles Decimal verification for QUANTIUM_VETO ($5,000 ECN Demo).

Does not import or copy MQL5 source formulas; computes floor-only lots, worst-case SL risk,
R:R, cushioned prop floors, drawdown %, dynamic step-down risk %, and open exposure %
directly via Python decimal.Decimal with ROUND_FLOOR.
"""

from __future__ import annotations

import json
import sys
from decimal import ROUND_FLOOR, Decimal, getcontext

getcontext().prec = 28

D = lambda x: Decimal(str(x))


def floor_to_step(raw: Decimal, step: Decimal) -> Decimal:
    return (raw / step).to_integral_value(rounding=ROUND_FLOOR) * step


def eval_lot_scenario(
    name: str,
    equity: str,
    base_risk_pct: str,
    tier_mult: str,
    sl_points: str,
    tp_points: str,
    point: str,
    tick_size: str,
    tick_value_loss: str,
    vol_min: str,
    vol_max: str,
    vol_step: str,
) -> dict:
    eq = D(equity)
    eff_risk_pct = D(base_risk_pct) * D(tier_mult)
    budget = eq * (eff_risk_pct / D("100"))
    sl_dist = D(sl_points) * D(point)
    tp_dist = D(tp_points) * D(point)
    loss_per_lot = (sl_dist / D(tick_size)) * D(tick_value_loss)
    raw_lots = budget / loss_per_lot
    floored = floor_to_step(raw_lots, D(vol_step))
    valid = floored >= D(vol_min)
    lots = min(floored, D(vol_max)) if valid else D("0")
    worst_loss = (lots * loss_per_lot).quantize(D("0.01"))
    reward = (lots * (tp_dist / D(tick_size)) * D(tick_value_loss)).quantize(D("0.01"))
    rr = (D(tp_points) / D(sl_points)).quantize(D("0.01")) if D(sl_points) > 0 else D("0")
    assert worst_loss <= budget + D("0.0001"), f"{name}: floor lot over-risked budget"
    return {
        "scenario": name,
        "equity_usd": str(eq),
        "eff_risk_pct": str(eff_risk_pct.normalize()),
        "budget_usd": str(budget.quantize(D("0.01"))),
        "loss_per_lot_usd": str(loss_per_lot.quantize(D("0.01"))),
        "raw_lots": str(raw_lots.quantize(D("0.0001"))),
        "floor_lots": str(lots),
        "worst_loss_usd": str(worst_loss),
        "reward_usd": str(reward),
        "rr": str(rr),
        "valid": valid,
        "over_risk_check": "PASS",
    }


def eval_drawdown_scenario() -> dict:
    init_bal = D("5000.00")
    daily_start_bal = D("5000.00")
    daily_start_eq = D("5040.00")  # floating gain at rollover -> higher-of-bal-eq applies
    cur_eq = D("4885.00")
    firm_daily = D("5.0")
    firm_total = D("10.0")
    cushion = D("0.40")
    eff_daily_cap = firm_daily - cushion  # 4.60%
    eff_total_cap = firm_total - cushion  # 9.60%

    daily_base = max(daily_start_bal, daily_start_eq)
    daily_dd_pct = ((daily_base - cur_eq) / daily_base) * D("100")
    daily_floor = daily_base * (D("1") - eff_daily_cap / D("100"))
    daily_buffer = cur_eq - daily_floor

    total_dd_pct = ((init_bal - cur_eq) / init_bal) * D("100")
    total_floor = init_bal * (D("1") - eff_total_cap / D("100"))
    total_buffer = cur_eq - total_floor

    worst_dd = max(daily_dd_pct, total_dd_pct)
    if worst_dd >= D("3.0"):
        tier_pct = 25
    elif worst_dd >= D("1.5"):
        tier_pct = 50
    else:
        tier_pct = 100

    # Two open positions: $24.50 and $38.00 risk against $4,885 equity
    open_risk_usd = D("24.50") + D("38.00")
    open_risk_pct = (open_risk_usd / cur_eq) * D("100")

    return {
        "scenario": "5k_ECN_Drawdown_Cushion_StepDown_Exposure",
        "daily_base_usd": str(daily_base.quantize(D("0.01"))),
        "cur_eq_usd": str(cur_eq.quantize(D("0.01"))),
        "eff_daily_cap_pct": str(eff_daily_cap),
        "eff_total_cap_pct": str(eff_total_cap),
        "daily_dd_pct": str(daily_dd_pct.quantize(D("0.0001"))),
        "daily_floor_usd": str(daily_floor.quantize(D("0.01"))),
        "daily_buffer_usd": str(daily_buffer.quantize(D("0.01"))),
        "total_dd_pct": str(total_dd_pct.quantize(D("0.0001"))),
        "total_floor_usd": str(total_floor.quantize(D("0.01"))),
        "total_buffer_usd": str(total_buffer.quantize(D("0.01"))),
        "worst_dd_pct": str(worst_dd.quantize(D("0.0001"))),
        "dynamic_tier_pct": tier_pct,
        "open_risk_usd": str(open_risk_usd.quantize(D("0.01"))),
        "open_risk_pct": str(open_risk_pct.quantize(D("0.0001"))),
        "within_1_5_cap": open_risk_pct <= D("1.50"),
    }


def run_all() -> dict:
    # Live MT5 broker specs queried for XAUUSD_o and EURUSD_o; standard CFD specs for USTEC and USOIL.
    s1 = eval_lot_scenario(
        "XAUUSD_o_5k_ECN_Tier100", "5000.00", "0.50", "1.00",
        "250", "500", "0.01", "0.01", "1.00", "0.01", "100.00", "0.01",
    )
    s2 = eval_lot_scenario(
        "EURUSD_o_5k_ECN_Tier100", "5000.00", "0.50", "1.00",
        "200", "400", "0.00001", "0.00001", "1.00", "0.01", "100.00", "0.01",
    )
    s3 = eval_lot_scenario(
        "USTEC_5k_ECN_Tier50", "5000.00", "0.50", "0.50",
        "2500", "5000", "0.01", "0.01", "0.01", "0.01", "100.00", "0.10",
    )
    s4 = eval_lot_scenario(
        "USOIL_5k_ECN_Tier100", "5000.00", "0.50", "1.00",
        "500", "1000", "0.001", "0.001", "1.00", "0.01", "100.00", "0.01",
    )
    s5 = eval_drawdown_scenario()

    # Exact assertions reconciling against MQL5 engine behavior
    assert Decimal(s1["floor_lots"]) == D("0.10") and Decimal(s1["worst_loss_usd"]) == D("25.00")
    assert Decimal(s2["floor_lots"]) == D("0.12") and Decimal(s2["worst_loss_usd"]) == D("24.00")
    assert Decimal(s3["floor_lots"]) == D("0.50") and Decimal(s3["worst_loss_usd"]) == D("12.50")
    assert Decimal(s4["floor_lots"]) == D("0.05") and Decimal(s4["worst_loss_usd"]) == D("25.00")
    assert s5["dynamic_tier_pct"] == 25
    assert Decimal(s5["daily_floor_usd"]) == D("4808.16")
    assert Decimal(s5["total_floor_usd"]) == D("4520.00")

    return {"lot_scenarios": [s1, s2, s3, s4], "drawdown_scenario": s5, "status": "PASS"}


def main() -> int:
    print(json.dumps(run_all(), indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
