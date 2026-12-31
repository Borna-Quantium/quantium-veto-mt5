# QUANTIUM VETO v3.0 — System Architecture

## 1. Modular Dependency Diagram

```mermaid
flowchart TD
    EA["QUANTIUM_VETO.mq5\n(OnTimer 500ms + Fast OnTick + OnTradeTransaction)"]

    subgraph Assets["Include/QuantiumVeto/Assets/ (#resource)"]
        LC["qvt_logo_color.bmp (64x64 BGRA)"]
        LW["qvt_logo_white.bmp (64x64 BGRA)"]
    end

    subgraph Core["Include/QuantiumVeto/"]
        BC["QVT_BrandConfig.mqh\nOfficial Links & Metadata"]
        TY["QVT_Types.mqh\nRetro Pixel-OS Palette, Enums, Structs"]
        FW["QVT_CapitalFirewall.mqh\nPresets, Cushion, Dynamic Risk, Tilt, Friday"]
        AT["QVT_AntiTrapLayer.mqh\nSpread Gate, Native Calendar, Rollover"]
        RM["QVT_RiskMath.mqh\nFloor-Only Lots & Open Exposure %"]
        EX["QVT_ExecutionEngine.mqh\nKill Switch, Gated Orders, BE, P1R, SL-Guard"]
        CL["QVT_ChartLines.mqh\nBoxless MT5-Mobile ENTRY/SL/TP Lines"]
        ST["QVT_CrashSafeState.mqh\nAtomic .dat (QVT_V1) + Single-Instance GV"]
        AL["QVT_AlertEngine.mqh\nEdge-Triggered Latch (Zero Spam)"]
        DG["QVT_DiagTelemetry.mqh\nSilent Background JSONL Logger"]
        UI["QVT_ConsoleUI.mqh\nCCanvas (#faf1e8 Light / Calm #2c3340 Dark, Zero Shadow)"]
    end

    EA --> FW & AT & RM & EX & CL & ST & AL & DG & UI
    EA --> LC & LW
    UI --> BC
    EX --> RM
    ST -->|"state_<login>.dat"| DISK["MQL5/Files/QuantiumVeto/"]
    DG -->|"veto_YYYYMMDD.jsonl"| DISK
```

## 2. Dual-Theme Console (`QVT_ConsoleUI.mqh`)

- **Light Mode (Default):** Flat `2px` solid `#1f252e` outlines, **zero black drop shadows**, **zero left stripe**, warm cream `#faf1e8` body, `#f1e4d6` recessed wells, `#fffaf4` raised screens/buttons, `#fc6614` title bar.
- **Dark Mode (Calmer Redesign):** `#2c3340` main surface, `#1f252e` recessed wells/header/inputs (`2px` `#fc6614` bottom hairline), `#e9eff3` primary ink, `#9aa8b8` muted ink, understated `1px` outer border (`C'66,76,92'`) and tonal dividers (`C'56,66,82'`), `inner_bw = 0` (no noisy bright inner outlines).
- **Title Bar (`38px` base):** Framed `26×26` embedded `qvt_logo_color.bmp` + `QUANTIUM_VETO` + 4 vector square controls: **`[Pin]`** (locks dragging on both expanded panel & collapsed circle), **`[Theme]`**, **`[_]`**, **`[i]`**.
- **Tabs & Zero-DLL Copy Bar:** Browser-style `VETO | TRADE | ABOUT` + teal `#4eb8aa` `DISK OK` pixel-floppy indicator. `ABOUT` renders 6 vector Copy icons that reveal a selectable `OBJ_EDIT` copy bar (`QVT_ED_COPY`) with zero DLLs, strictly deleted when leaving `ABOUT`, collapsing, or on `OnDeinit`.
- **Single-Fire Event Gate:** Canvas button clicks execute strictly from `CHARTEVENT_MOUSE_MOVE` button-release transitions (`!lmb && prev_down && !dragging`). `CHARTEVENT_CLICK` and `CHARTEVENT_OBJECT_CLICK` are ignored, `MarkActionComplete()` refreshes the `200ms` debounce AFTER synchronous actions return, `g_order_in_flight` + `1500ms` cooldown prevent duplicate order placement, and `HALT` enforces a `>= 300ms` gap between arm and confirm clicks.
- **Pending `ENTRY` Lock & ECN Filling:** Dragging `ENTRY` beyond `15 pts` locks `m_pending_mode = true` across ticks until `MKT` reset; pending orders default to `ORDER_FILLING_RETURN` with bounded `IOC -> FOK` fallback on `10030`. Stale lines are cleared automatically on symbol mismatch or manual line deletion.
- **Collapsed Badge:** Single draggable `64×64` (scaled) `#fc6614` circle with `2px` solid border, **ONLY the centered pure-white Fox-Q logo (`qvt_logo_white.bmp`)**, and a square perimeter status dot. Respects `ui_pinned` while keeping tap-to-expand active.
- **MT5-Mobile Lines (`QVT_ChartLines.mqh`):** Zero `OBJ_RECTANGLE_LABEL` tag boxes. Color-coded `TP` (`#4ab866`), `SL` (`#d94f4f`), `ENTRY` (MT5 Blue `C'42,130,218'` Light / `C'96,170,245'` Dark) with thick **`11pt–12pt` `Consolas Bold`** `OBJ_LABEL` anchored `ANCHOR_LEFT_LOWER` `4px` directly ABOVE each line.

## 3. Disk Persistence Schema (`state_<AccountLogin>.dat`)

Atomic write (`state_<login>.tmp` → `FileFlush` → `FileClose` → `FileMove(..., FILE_REWRITE)`) + `GlobalVariable` mirror (`QVT_<login>_*`). Zero-baseline files self-heal on load.

```text
schema=QVT_V1
login=12345678
initial_balance=100000.00
daily_start_balance=100000.00
daily_start_equity=100000.00
daily_ref_base=100000.00
intraday_equity_hwm=101240.50
all_time_equity_hwm=104800.00
all_time_balance_hwm=103500.00
day_reset_key=1767052800
month_key=202612
lock_state=ARMED
lock_time=0
tilt_unlock_time=0
lock_reason=NONE
consec_losses=0
daily_trades_count=0
veto_saved_lifetime=7
veto_saved_month=7
ui_theme=0
ui_collapsed=0
ui_pinned=0
auto_be_enabled=0
sl_guard_enabled=0
partial_1r_enabled=0
panel_x=-1
panel_y=-1
circle_x=-1
circle_y=-1
blocked_enforcements=0
last_retcode=0
last_latency_ms=0
```
