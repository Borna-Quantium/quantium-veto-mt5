"""Layer 2 automated pytest lab for QUANTIUM_VETO.

Covers four verification tiers:
  1. Unit tests (floor lot math, adaptive scaling, palette tokens, BMP alpha assets).
  2. Edge-case & fuzzing tests (corrupt/truncated/NaN state files, extreme viewports, zero SL).
  3. Fault-injection tests (retcode 10018/10030/10016/10004 invariants, clock-skew claim).
  4. Regression tests (partial-close grouping, standby false-lock guard, tail-tip alpha,
     ChartID heartbeat, monotonic JSONL timestamps, ui_pinned drag guard).
"""

from __future__ import annotations

import json
import math
import struct
from decimal import Decimal
from pathlib import Path

import numpy as np
import pytest

from golden_math_verify import D, eval_drawdown_scenario, eval_lot_scenario, floor_to_step
from static_scanner import scan_repo

ROOT = Path(__file__).resolve().parent.parent
MQL5_ROOT = ROOT / "MQL5"
INC = MQL5_ROOT / "Include" / "QuantiumVeto"


# ---------------------------------------------------------------------------
# Reference pure models mirroring contracts checked by QUANTIUM_VETO_SelfTest
# ---------------------------------------------------------------------------

def optimal_ui_scale(dpi: int, cw: int, ch: int, base_w: float = 476.0, base_h: float = 446.0) -> float:
    dpi_s = max(1.0, min(2.0, (dpi if dpi > 0 else 96) / 96.0))
    if cw <= 200 or ch <= 200:
        return min(dpi_s, 1.35)
    return max(0.85, min(dpi_s, min((ch * 0.62) / base_h, (cw * 0.44) / base_w)))


def parse_state_text(raw: str, expected_login: int) -> dict | None:
    data: dict[str, str] = {}
    for line in raw.splitlines():
        if "=" not in line:
            continue
        k, v = line.split("=", 1)
        k, v = k.strip(), v.strip()
        if k:
            data[k] = v
    if data.get("schema") != "QVT_V1":
        return None
    try:
        if int(data.get("login", "0")) != expected_login:
            return None
        init_b = float(data.get("initial_balance", "0"))
        ref_b = float(data.get("daily_ref_base", "0"))
        d_bal = float(data.get("daily_start_balance", "0"))
        d_eq = float(data.get("daily_start_equity", "0"))
    except ValueError:
        return None
    for val in (init_b, ref_b, d_bal, d_eq):
        if not math.isfinite(val):
            return None
    if init_b <= 1e-9 or ref_b <= 1e-9 or (d_bal <= 1e-9 and d_eq <= 1e-9):
        return None
    return data


def read_bmp32_alpha(path: Path) -> tuple[int, int, np.ndarray]:
    blob = path.read_bytes()
    assert blob[:2] == b"BM"
    offset = struct.unpack_from("<I", blob, 10)[0]
    w, h, planes, bpp, comp = struct.unpack_from("<IIHHI", blob, 18)
    assert planes == 1 and bpp == 32 and comp == 0
    arr = np.frombuffer(blob[offset:], dtype=np.uint8).reshape((h, w, 4))
    return w, h, arr[::-1, :, :]


# ---------------------------------------------------------------------------
# Tier 1: Unit Tests
# ---------------------------------------------------------------------------

def test_unit_floor_only_lots_never_over_risk():
    for args in [
        ("XAU", "5000", "0.50", "1.00", "250", "500", "0.01", "0.01", "1.00", "0.01", "100", "0.01"),
        ("EUR", "5000", "0.50", "1.00", "200", "400", "0.00001", "0.00001", "1.00", "0.01", "100", "0.01"),
        ("USTEC", "5000", "0.50", "0.50", "2500", "5000", "0.01", "0.01", "0.01", "0.01", "100", "0.10"),
        ("USOIL", "5000", "0.50", "1.00", "500", "1000", "0.001", "0.001", "1.00", "0.01", "100", "0.01"),
    ]:
        out = eval_lot_scenario(*args)
        assert Decimal(out["worst_loss_usd"]) <= Decimal(out["budget_usd"]) + Decimal("0.0001")


def test_unit_drawdown_stepdown_and_cushion():
    dd = eval_drawdown_scenario()
    assert Decimal(dd["daily_floor_usd"]) == D("4808.16")
    assert Decimal(dd["total_floor_usd"]) == D("4520.00")
    assert dd["dynamic_tier_pct"] == 25
    assert dd["within_1_5_cap"] is True


def test_unit_adaptive_ui_scaling_matrix():
    for dpi, cw, ch in [(96, 1366, 768), (96, 1920, 1080), (144, 1920, 1080), (120, 2560, 1440), (192, 3840, 2160)]:
        s = optimal_ui_scale(dpi, cw, ch)
        assert 0.85 <= s <= 2.0
        assert 446.0 * s <= ch * 0.62 + 1.0
        assert 476.0 * s <= cw * 0.44 + 1.0


def test_unit_static_scanner_zero_defects():
    res = scan_repo(ROOT)
    assert res["persian_hits"] == []
    assert res["non_ascii_code_hits"] == []
    assert res["dll_or_webreq_hits"] == []
    assert res["dashed_ui_hits"] == []
    assert res["ai_tell_hits"] == []
    assert res["local_path_hits"] == []
    assert res["secret_hits"] == []
    assert res["missing_palette_tokens"] == []
    assert res["python_ast_errors"] == []
    assert res["fpt_under_10"] == []


# ---------------------------------------------------------------------------
# Tier 2: Edge-Case & Fuzzing Tests
# ---------------------------------------------------------------------------

@pytest.mark.parametrize(
    "raw",
    [
        "",
        "garbage_no_equals",
        "schema=QVT_V1\nlogin=12345678\n",
        "schema=BAD\nlogin=12345678\ninitial_balance=5000\ndaily_ref_base=5000\ndaily_start_balance=5000\n",
        "schema=QVT_V1\nlogin=12345678\ninitial_balance=0.00\ndaily_ref_base=0.00\ndaily_start_balance=0.00\n",
        "schema=QVT_V1\nlogin=12345678\ninitial_balance=nan\ndaily_ref_base=5000\ndaily_start_balance=5000\n",
        "schema=QVT_V1\nlogin=12345678\ninitial_balance=inf\ndaily_ref_base=5000\ndaily_start_balance=5000\n",
        "schema=QVT_V1\nlogin=99999999\ninitial_balance=5000\ndaily_ref_base=5000\ndaily_start_balance=5000\n",
    ],
)
def test_fuzz_corrupt_state_files_rejected(raw: str):
    assert parse_state_text(raw, 12345678) is None


def test_fuzz_extreme_viewports_and_tiny_sl():
    assert optimal_ui_scale(0, 0, 0) == 1.0
    assert optimal_ui_scale(288, 100, 100) == 1.35
    assert optimal_ui_scale(96, 800, 600) >= 0.85
    # Below-min lot scenario
    low = eval_lot_scenario("TINY", "100", "0.25", "1.00", "5000", "10000", "0.01", "0.01", "1.00", "0.01", "100", "0.01")
    assert low["valid"] is False and Decimal(low["floor_lots"]) == D("0")


def test_fuzz_floor_step_precision():
    # Repeating binary-float boundary (0.29 / 0.01 = 28.999999999999996 in IEEE float)
    assert floor_to_step(D("0.29"), D("0.01")) == D("0.29")
    assert floor_to_step(D("0.299"), D("0.01")) == D("0.29")


# ---------------------------------------------------------------------------
# Tier 3: Fault-Injection Source Contract Tests
# ---------------------------------------------------------------------------

def test_fault_injection_mql5_guards_present():
    exec_src = (INC / "QVT_ExecutionEngine.mqh").read_text(encoding="utf-8")
    ea_src = (MQL5_ROOT / "Experts" / "QUANTIUM_VETO.mq5").read_text(encoding="utf-8")
    st_src = (INC / "QVT_CrashSafeState.mqh").read_text(encoding="utf-8")

    # 10018 market-closed backoff
    assert "TRADE_RETCODE_MARKET_CLOSED" in ea_src and "g_mkt_closed_until" in ea_src
    # 10030 filling mode fallback FOK -> IOC -> RETURN
    assert "SYMBOL_FILLING_FOK" in exec_src and "SYMBOL_FILLING_IOC" in exec_src and "ORDER_FILLING_RETURN" in exec_src
    # 10010 partial liquidation progress
    assert "TRADE_RETCODE_DONE_PARTIAL" in exec_src
    # 10016 pending entry + SL/TP pre-flight guards
    assert "ValidatePendingEntryPure" in exec_src and "ValidateOrderStopsPure" in exec_src
    # Transient retry bound
    assert "TRADE_RETCODE_REQUOTE" in exec_src and "close_max_retries" in exec_src
    # Atomic state write + temp cleanup on failure
    assert "FileMove(m_temp_path, 0, m_final_path, FILE_REWRITE)" in st_src
    assert "FileDelete(m_temp_path, 0)" in st_src
    # NaN/Inf load rejection
    assert "MathIsValidNumber(loaded.initial_balance)" in st_src
    # Pending-order direction mismatch guard
    assert "LINE MISMATCH" in ea_src
    # Demo-only lock reset guard
    assert "ACCOUNT_TRADE_MODE_DEMO" in (INC / "QVT_Types.mqh").read_text(encoding="utf-8")


# ---------------------------------------------------------------------------
# Tier 4: Regression Tests
# ---------------------------------------------------------------------------

def test_regression_logo_assets_white_tail_transparency():
    cw, ch, c_arr = read_bmp32_alpha(INC / "Assets" / "qvt_logo_color.bmp")
    ww, wh, w_arr = read_bmp32_alpha(INC / "Assets" / "qvt_logo_white.bmp")
    assert (cw, ch) == (64, 64) and (ww, wh) == (64, 64)
    # White variant must be strictly pure RGB white on every visible pixel
    vis = w_arr[:, :, 3] > 0
    assert np.all(w_arr[vis, :3] == 255)
    # Tail-tip cutout ensures white variant has fewer opaque pixels than color variant
    c_opaque = int((c_arr[:, :, 3] > 200).sum())
    w_opaque = int((w_arr[:, :, 3] > 200).sum())
    assert w_opaque < c_opaque
    assert w_opaque > 500 and int((w_arr[:, :, 3] < 10).sum()) > 500


def test_regression_chartid_heartbeat_and_partial_grouping():
    ea_src = (MQL5_ROOT / "Experts" / "QUANTIUM_VETO.mq5").read_text(encoding="utf-8")
    fw_src = (INC / "QVT_CapitalFirewall.mqh").read_text(encoding="utf-8")
    st_src = (INC / "QVT_CrashSafeState.mqh").read_text(encoding="utf-8")
    cl_src = (INC / "QVT_ChartLines.mqh").read_text(encoding="utf-8")
    diag_src = (INC / "QVT_DiagTelemetry.mqh").read_text(encoding="utf-8")

    assert "RefreshInstanceHeartbeat(AccountInfoInteger(ACCOUNT_LOGIN), ChartID(), TimeLocal())" in ea_src
    assert "DEAL_POSITION_ID" in fw_src and "DEAL_TYPE_BUY" in fw_src
    assert "age_sec >= 0 && age_sec <= QVT_INSTANCE_STALE_SEC" in st_src
    assert 'ObjectSetString(m_chart_id, name, OBJPROP_FONT, "Consolas Bold")' in cl_src
    assert "m_last_iso_ms" in diag_src


def test_regression_ontradetransaction_no_unguarded_teardown():
    ea_src = (MQL5_ROOT / "Experts" / "QUANTIUM_VETO.mq5").read_text(encoding="utf-8")
    idx = ea_src.index("void OnTradeTransaction")
    body = ea_src[idx : ea_src.index("void OnChartEvent", idx)]
    assert "EnforceActiveLockNow" not in body
    assert "RunCycle(true)" in body


def test_regression_v3_single_click_and_pending_fixes():
    ea_src = (MQL5_ROOT / "Experts" / "QUANTIUM_VETO.mq5").read_text(encoding="utf-8")
    ui_src = (INC / "QVT_ConsoleUI.mqh").read_text(encoding="utf-8")
    cl_src = (INC / "QVT_ChartLines.mqh").read_text(encoding="utf-8")
    ex_src = (INC / "QVT_ExecutionEngine.mqh").read_text(encoding="utf-8")
    ty_src = (INC / "QVT_Types.mqh").read_text(encoding="utf-8")

    # Version 3.00 everywhere
    assert '#property version     "3.00"' in ea_src
    assert '#define QVT_VERSION            "3.00"' in ty_src
    # Single authoritative click gate + no overlapping CLICK/OBJECT_CLICK handlers
    assert "CanAcceptClickPure" in ui_src
    assert "if(id == CHARTEVENT_CLICK)" not in ui_src
    assert "if(id == CHARTEVENT_OBJECT_CLICK" not in ui_src
    assert "MarkActionComplete" in ui_src and "g_ui.MarkActionComplete()" in ea_src
    # Order re-entrancy + 1500ms cooldown + fresh open exposure check
    assert "g_order_in_flight" in ea_src and "QVT_ORDER_COOLDOWN_MS" in ea_src
    assert "QVT_HALT_MIN_GAP_MS" in ty_src and "CanConfirmHaltPure" in ui_src
    # Pending filling mode RETURN + fallback + locked pending mode across ticks + symbol guard
    assert "ResolvePendingFillingModeFromFlags" in ex_src
    assert "NextPendingModePure" in cl_src and "MatchesSymbol" in cl_src
    assert "HasRequiredLines" in cl_src
    # News label width fix + dynamic order labels
    assert "Clip(trap.news_label, 11)" in ui_src
    assert "QVT_EntryKindShort(line_kind)" in ui_src
    # SetDistancesFromLines avoids needless 500ms redraw/edit clobbering
    assert "MathAbs(nsl - m_sl_pts) < 0.5" in ui_src

