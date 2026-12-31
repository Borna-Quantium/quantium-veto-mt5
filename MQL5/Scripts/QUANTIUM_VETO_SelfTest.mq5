//+------------------------------------------------------------------+
//|                                       QUANTIUM_VETO_SelfTest.mq5 |
//|                     QUANTIUM VETO v3.0 - 20-Group QA Suite       |
//|                                    Copyright 2026, Borna/Quantium|
//+------------------------------------------------------------------+
#property copyright   "Quantium | Borna"
#property link        "https://borna-quantium.github.io"
#property version     "3.00"
#property description "Automated 20-group verification suite for QUANTIUM VETO v3.0."
#property strict

#resource "\\Include\\QuantiumVeto\\Assets\\qvt_logo_color.bmp"
#resource "\\Include\\QuantiumVeto\\Assets\\qvt_logo_white.bmp"

#define QVT_RES_LOGO_COLOR "::Include\\QuantiumVeto\\Assets\\qvt_logo_color.bmp"
#define QVT_RES_LOGO_WHITE "::Include\\QuantiumVeto\\Assets\\qvt_logo_white.bmp"

#include <QuantiumVeto\QVT_Types.mqh>
#include <QuantiumVeto\QVT_RiskMath.mqh>
#include <QuantiumVeto\QVT_CapitalFirewall.mqh>
#include <QuantiumVeto\QVT_CrashSafeState.mqh>
#include <QuantiumVeto\QVT_AlertEngine.mqh>
#include <QuantiumVeto\QVT_ExecutionEngine.mqh>
#include <QuantiumVeto\QVT_ChartLines.mqh>
#include <QuantiumVeto\QVT_ConsoleUI.mqh>

int g_pass = 0;
int g_fail = 0;

void AssertTrue(const bool cond, const string msg)
  {
   if(cond) { g_pass++; PrintFormat("[SELFTEST][PASS] %s", msg); }
   else     { g_fail++; PrintFormat("[SELFTEST][FAIL] %s", msg); }
  }

void OnStart()
  {
   g_pass = 0; g_fail = 0;
   Print("================================================================");
   Print(" QUANTIUM VETO v3.0 - 20-GROUP AUTOMATED SELF-TEST SUITE");
   Print("================================================================");

   // --- TEST 1: Floor-Only Lot Sizing ---
   double lots = 0.0, max_r = 0.0; string note = "";
   AssertTrue(CQVTRiskMath::CalculateFloorLotsPure(1000.0, 12.50, 0.01, 1.00, 0.01, 50.0, 0.01, lots, max_r, note) &&
              MathAbs(lots - 0.80) < 1e-6 && max_r <= 1000.0 + 1e-6, "T1a: Exact step XAUUSD = 0.80 lots");
   AssertTrue(CQVTRiskMath::CalculateFloorLotsPure(1000.0, 85.00, 0.01, 0.01, 0.01, 100.0, 0.10, lots, max_r, note) &&
              MathAbs(lots - 11.70) < 1e-6 && max_r <= 1000.0 + 1e-6, "T1b: Floor-only USTEC step=0.10 -> 11.70");
   AssertTrue(!CQVTRiskMath::CalculateFloorLotsPure(5.0, 50.00, 0.01, 1.00, 0.01, 50.0, 0.01, lots, max_r, note) && lots == 0.0,
              "T1c: Below min volume rejected cleanly");

   // --- TEST 2: Dynamic Risk Step-Down Tiers ---
   int tp = 0;
   AssertTrue(MathAbs(CQVTCapitalFirewall::ComputeDynamicRiskTier(true, 0.8, 1.5, 3.0, tp) - 1.00) < 1e-6 && tp == 100, "T2a: DD 0.8% -> Tier 100%");
   AssertTrue(MathAbs(CQVTCapitalFirewall::ComputeDynamicRiskTier(true, 1.5, 1.5, 3.0, tp) - 0.50) < 1e-6 && tp == 50,  "T2b: DD 1.5% -> Tier 50%");
   AssertTrue(MathAbs(CQVTCapitalFirewall::ComputeDynamicRiskTier(true, 3.2, 1.5, 3.0, tp) - 0.25) < 1e-6 && tp == 25,  "T2c: DD 3.2% -> Tier 25%");

   // --- TEST 3: Universal Prop Presets + Safety Cushion ---
   QVT_Config cfg; cfg.ResetDefaults(); cfg.safety_cushion_pct = 0.40;
   ENUM_DD_MODE dm; ENUM_TOTAL_DD_MODE tm; double fd=0, ft=0, ed=0, et=0;
   cfg.prop_preset = PROP_5_10_STATIC;   CQVTCapitalFirewall::ResolvePropPreset(cfg, dm, tm, fd, ft, ed, et);
   AssertTrue(MathAbs(ed - 4.6) < 1e-6 && MathAbs(et - 9.6) < 1e-6, "T3a: 5/10 STATIC + cushion -> 4.6% / 9.6%");
   cfg.prop_preset = PROP_6_12_STATIC;   CQVTCapitalFirewall::ResolvePropPreset(cfg, dm, tm, fd, ft, ed, et);
   AssertTrue(MathAbs(ed - 5.6) < 1e-6 && MathAbs(et - 11.6) < 1e-6, "T3b: 6/12 STATIC + cushion -> 5.6% / 11.6%");
   cfg.prop_preset = PROP_4_8_STATIC;    CQVTCapitalFirewall::ResolvePropPreset(cfg, dm, tm, fd, ft, ed, et);
   AssertTrue(MathAbs(ed - 3.6) < 1e-6 && MathAbs(et - 7.6) < 1e-6, "T3c: 4/8 STATIC + cushion -> 3.6% / 7.6%");
   cfg.prop_preset = PROP_5_10_TRAILING; CQVTCapitalFirewall::ResolvePropPreset(cfg, dm, tm, fd, ft, ed, et);
   AssertTrue(tm == TOTAL_TRAILING_EQUITY_HWM, "T3d: 5/10 TRAILING resolves equity HWM");

   // --- TEST 4: Zero-Balance / Offline Standby Guard ---
   CQVTCapitalFirewall fw; cfg.prop_preset = PROP_5_10_STATIC; fw.Init(cfg);
   QVT_StateData zsd; zsd.Reset(); QVT_FirewallSnap zsn; zsn.Reset();
   fw.EvaluateDrawdownMath(zsd, 0.0, 0.0, zsn);
   AssertTrue(zsn.state == VETO_STATE_STANDBY && !zsn.daily_breached && !zsn.total_breached, "T4a: $0 stays STANDBY");
   CQVTCrashSafeState stz; bool zr = false;
   stz.Init(999111222, cfg, 0.0, 0.0, (datetime)1700000000, 202612, zr, "ZTEST");
   stz.SetLock(VETO_STATE_LOCKED_TOTAL, "FALSE", (datetime)1700000100);
   AssertTrue(stz.GetLockState() == VETO_STATE_ARMED, "T4b: Refuses lock on zero baseline");
   stz.DeleteStateFilesForTest();

   // --- TEST 5: Consistency Lock, Partial-Close Tilt Grouping & Open Exposure ---
   QVT_StateData sd; sd.Reset();
   sd.initial_balance = 100000.0; sd.daily_start_balance = 100000.0;
   sd.daily_start_equity = 100000.0; sd.all_time_equity_hwm = 100000.0;
   cfg.daily_profit_lock_pct = 2.0; fw.Init(cfg);
   QVT_FirewallSnap sn; sn.Reset();
   fw.EvaluateDrawdownMath(sd, 100000.0, 102100.0, sn);
   AssertTrue(sn.profit_lock_hit, "T5a: Profit consistency lock triggered at +2.1%");
   long ids[4] = {201, 201, 201, 202};
   datetime tm_arr[4] = {(datetime)1700001000, (datetime)1700001100, (datetime)1700001200, (datetime)1700002000};
   double pnls[4] = {150.0, -30.0, -20.0, -80.0}; int dt = 0, cl = 0;
   CQVTCapitalFirewall::ComputeTiltStatsFromDeals(ids, tm_arr, pnls, 4, dt, cl);
   AssertTrue(dt == 2 && cl == 1, "T5b: Partial closes grouped by DEAL_POSITION_ID");
   double risks[2] = {500.0, 750.0};
   AssertTrue(MathAbs(CQVTRiskMath::ComputeOpenExposurePctPure(risks, 2, 100000.0) - 1.25) < 1e-6, "T5c: Exposure cap = 1.25%");

   // --- TEST 6: Crash-Safe Persistence (incl. dragged panel & circle coords) ---
   CQVTCrashSafeState s1; bool r1 = false;
   s1.Init(888777666, cfg, 100000.0, 100800.0, (datetime)1700000000, 202612, r1, "RT");
   s1.SetLock(VETO_STATE_LOCKED_DAILY, "TEST", (datetime)1700000500);
   s1.IncrementVetoSaved("K1", 0, 202612); s1.IncrementVetoSaved("K2", 0, 202612);
   s1.SetTheme(THEME_DARK); s1.SetCollapsed(true);
   s1.SetPanelPos(240, 120); s1.SetCirclePos(55, 300);
   s1.SetAutoBE(true); s1.SetSLGuard(true); s1.SetPartial1R(true);
   CQVTCrashSafeState s2; bool r2 = false;
   s2.Init(888777666, cfg, 90000.0, 90000.0, (datetime)1700000000, 202612, r2, "RT");
   AssertTrue(r2 && s2.GetLockState() == VETO_STATE_LOCKED_DAILY && s2.GetVetoSavedLifetime() == 2 &&
              s2.GetData().panel_x == 240 && s2.GetData().circle_y == 300 && s2.IsPartial1REnabled(),
              "T6: Crash-safe round-trip restores lock, savedCount, drag coords & toggles");
   s2.DeleteStateFilesForTest();

   // --- TEST 7: Edge-Triggered Alert Latching ---
   CQVTAlertEngine ae; ae.Init(false, VETO_STATE_ARMED, true);
   for(int i = 0; i < 100; i++) ae.UpdateState(VETO_STATE_WARNING, "spam");
   AssertTrue(ae.GetFireCount() == 1, "T7: 100 consecutive WARNING calls emit 1 alert");

   // --- TEST 8: Dynamic Filling Mode & Auto-BE Stops Buffer ---
   AssertTrue(CQVTExecutionEngine::ResolveFillingModeFromFlags(SYMBOL_FILLING_FOK) == ORDER_FILLING_FOK &&
              CQVTExecutionEngine::ResolveFillingModeFromFlags(SYMBOL_FILLING_IOC) == ORDER_FILLING_IOC &&
              CQVTExecutionEngine::ResolveFillingModeFromFlags(0) == ORDER_FILLING_RETURN,
              "T8a: Filling resolver handles FOK, IOC & RETURN");
   double be_sl = 0.0;
   AssertTrue(CQVTExecutionEngine::ComputeAutoBETarget(true, 1.10000, 1.09800, 1.10250, 1.10260, 0.00001, 200, 10, 0.00020, be_sl) &&
              !CQVTExecutionEngine::ComputeAutoBETarget(true, 1.10000, 1.09800, 1.10200, 1.10210, 0.00001, 200, 10, 0.00250, be_sl),
              "T8b: Auto-BE obeys STOPS/FREEZE buffer");

   // --- TEST 9: Unified Retro Pixel-OS QVT_Rect Hit-Testing (100/125/150% DPI) ---
   double scales[3] = {1.0, 1.25, 1.50};
   bool ui_ok = true;
   for(int i = 0; i < 3; i++)
     {
      QVT_UILayout lt; CQVTConsoleUI::ComputeLayoutPure(false, TAB_TRADE, scales[i], lt);
      int bx = lt.r[HIT_BTN_BUY].x + lt.r[HIT_BTN_BUY].w / 2, by = lt.r[HIT_BTN_BUY].y + lt.r[HIT_BTN_BUY].h / 2;
      int sx = lt.r[HIT_BTN_SELL].x + lt.r[HIT_BTN_SELL].w / 2, sy = lt.r[HIT_BTN_SELL].y + lt.r[HIT_BTN_SELL].h / 2;
      if(!lt.r[HIT_BTN_BUY].Contains(bx, by) || lt.r[HIT_BTN_SELL].Contains(bx, by) ||
         !lt.r[HIT_BTN_SELL].Contains(sx, sy) || lt.r[HIT_BTN_LINES].w <= 0 || lt.r[HIT_BTN_MKT].w <= 0 ||
         lt.r[HIT_TAB_ABOUT].w <= 0)
         ui_ok = false;
     }
   AssertTrue(ui_ok, "T9: Unified QVT_Rect BUY/SELL/LINES/MKT/ABOUT hit-tests clean at 100/125/150% DPI");

   // --- TEST 10: 3-Line Visual Order-Type Detection ---
   AssertTrue(CQVTChartLines::ResolveOrderKind(true,  2645.20, 2642.70, 2645.00, 2645.20, 0.01, 15) == ENTRY_BUY_MARKET &&
              CQVTChartLines::ResolveOrderKind(false, 2640.00, 2637.50, 2645.00, 2645.20, 0.01, 15) == ENTRY_BUY_LIMIT &&
              CQVTChartLines::ResolveOrderKind(false, 2650.00, 2647.50, 2645.00, 2645.20, 0.01, 15) == ENTRY_BUY_STOP &&
              CQVTChartLines::ResolveOrderKind(false, 2650.00, 2652.50, 2645.00, 2645.20, 0.01, 15) == ENTRY_SELL_LIMIT &&
              CQVTChartLines::ResolveOrderKind(false, 2640.00, 2642.50, 2645.00, 2645.20, 0.01, 15) == ENTRY_SELL_STOP,
              "T10: 3-Line order resolver detects BUY_MKT/BUY_LIMIT/BUY_STOP/SELL_LIMIT/SELL_STOP");

   // --- TEST 11: Single-Instance Guard & Demo-Only Lock Reset ---
   long inst_login = 777666555;
   bool c1 = CQVTCrashSafeState::CheckAndClaimInstance(inst_login, 1001, (datetime)1700001000);
   bool c2 = CQVTCrashSafeState::CheckAndClaimInstance(inst_login, 1002, (datetime)1700001002);
   CQVTCrashSafeState::ReleaseInstance(inst_login, 1001);
   bool c3 = CQVTCrashSafeState::CheckAndClaimInstance(inst_login, 1002, (datetime)1700001003);
   CQVTCrashSafeState::ReleaseInstance(inst_login, 1002);
   AssertTrue(c1 && !c2 && c3, "T11a: Single-instance guard blocks duplicate & allows takeover");
   AssertTrue(QVT_CanApplyDemoReset(true, ACCOUNT_TRADE_MODE_DEMO) &&
              !QVT_CanApplyDemoReset(true, ACCOUNT_TRADE_MODE_REAL),
              "T11b: InpResetDemoLock allowed on DEMO, strictly BLOCKED on REAL");

   // --- TEST 12: News-Safe PARTIAL 1R Deferral ---
   AssertTrue(!CQVTExecutionEngine::CanExecutePartial1R(true, true) &&
               CQVTExecutionEngine::CanExecutePartial1R(false, true),
              "T12: PARTIAL 1R deferred during high-impact news window");

   // --- TEST 13: Boxless MT5-Mobile Labels Above Lines + Pre-Flight Stops Guard ---
   int ly[3] = {200, 206, 203}; bool act[3] = {true, true, true}; int out_y[];
   CQVTChartLines::ResolveMobileLabelsPure(ly, act, 720, 1.0, out_y);
   bool gap_ok = (MathAbs(out_y[0] - out_y[1]) >= 22 && MathAbs(out_y[1] - out_y[2]) >= 22 && MathAbs(out_y[0] - out_y[2]) >= 22);
   int ly_sep[3] = {150, 300, 450}; int out_sep[];
   CQVTChartLines::ResolveMobileLabelsPure(ly_sep, act, 720, 1.0, out_sep);
   bool above_ok = (out_sep[0] == 146 && out_sep[1] == 296 && out_sep[2] == 446);
   CQVTChartLines cl_tmp; cl_tmp.Init(0);
   AssertTrue(gap_ok && above_ok && cl_tmp.CountLineTagBoxes() == 0,
              "T13a: MT5-Mobile labels sit 4px ABOVE lines, >=22px gap, ZERO rectangle boxes");

   string verr = "";
   AssertTrue(CQVTExecutionEngine::ValidateOrderStopsPure(true, 2645.0, 2642.0, 2650.0, 0.50, verr) &&
              !CQVTExecutionEngine::ValidateOrderStopsPure(true, 2645.0, 2642.0, 2643.0, 0.50, verr) &&
              !CQVTExecutionEngine::ValidateOrderStopsPure(true, 2645.0, 2644.8, 2650.0, 0.50, verr),
              "T13b: Pre-flight validator blocks wrong-side/tight SL/TP");

   // --- TEST 14: Embedded Fox-Q Logo Resources & Pure-White Alpha Verification ---
   uint lc[], lw[]; uint cw = 0, ch = 0, ww = 0, wh = 0;
   bool ok_lc = ResourceReadImage(QVT_RES_LOGO_COLOR, lc, cw, ch);
   bool ok_lw = ResourceReadImage(QVT_RES_LOGO_WHITE, lw, ww, wh);
   int alpha_opaque = 0, alpha_trans = 0;
   if(ok_lw && ArraySize(lw) > 0)
     {
      for(int i = 0; i < ArraySize(lw); i++)
        {
         uint a = (lw[i] >> 24) & 0xFF;
         if(a > 200) alpha_opaque++;
         else if(a < 10) alpha_trans++;
        }
     }
   AssertTrue(ok_lc && ok_lw && cw == 64 && ch == 64 && ww == 64 && wh == 64 &&
              alpha_opaque > 500 && alpha_trans > 500,
              StringFormat("T14: Embedded BMP logos loaded (color %ux%u, white %ux%u, opaque=%d trans=%d)",
                           cw, ch, ww, wh, alpha_opaque, alpha_trans));

   // --- TEST 15: Pin/Unpin Persistence & Drag Blocking ---
   CQVTCrashSafeState sp1; bool pr1 = false;
   sp1.Init(555444333, cfg, 100000.0, 100000.0, (datetime)1700000000, 202612, pr1, "PIN");
   sp1.SetPinned(true);
   CQVTCrashSafeState sp2; bool pr2 = false;
   sp2.Init(555444333, cfg, 100000.0, 100000.0, (datetime)1700000000, 202612, pr2, "PIN");
   bool pin_ok = (pr2 && sp2.IsPinned() &&
                  !CQVTConsoleUI::CanStartDragPure(HIT_HEADER_DRAG, true) &&
                  !CQVTConsoleUI::CanStartDragPure(HIT_COLLAPSE_CIRCLE, true) &&
                   CQVTConsoleUI::CanStartDragPure(HIT_HEADER_DRAG, false) &&
                   CQVTConsoleUI::CanStartDragPure(HIT_COLLAPSE_CIRCLE, false));
   AssertTrue(pin_ok, "T15: ui_pinned persists in QVT_V1 & strictly blocks header/circle drag");
   sp2.DeleteStateFilesForTest();

   // --- TEST 16: Universal Viewport+DPI Adaptive Scaling & Exact Palette Tokens ---
   int    dpis[5] = {96,   96,   144,  120,  168};
   long   cws[5]  = {1366, 1920, 1920, 2560, 3840};
   long   chs[5]  = {768,  1080, 1080, 1440, 2160};
   bool sc_ok = true;
   for(int i = 0; i < 5; i++)
     {
      double s = CQVTConsoleUI::ComputeOptimalUiScalePure(dpis[i], cws[i], chs[i]);
      double pw = QVT_BASE_PANEL_W * s, ph = QVT_BASE_PANEL_H * s;
      if(s < 0.85 - 1e-6 || ph > (double)chs[i] * 0.62 + 1.0 || pw > (double)cws[i] * 0.44 + 1.0)
         sc_ok = false;
     }
   bool pal_ok = (QVT_D_CARD      == C'44,51,64'   &&  // #2c3340
                  QVT_D_RECESSED  == C'31,37,46'   &&  // #1f252e
                  QVT_D_INK_PRIMARY== C'233,239,243'&& // #e9eff3
                  QVT_CLR_ACCENT  == C'252,102,20' &&  // #fc6614
                  QVT_CLR_ACCENT_DEEP == C'213,81,37'&& // #d55125
                  QVT_L_CARD      == C'250,241,232'&&  // #faf1e8
                  QVT_LED_SAFE    == C'74,184,102' &&  // #4ab866
                  QVT_LED_CRIT    == C'217,79,79');    // #d94f4f
   AssertTrue(sc_ok && pal_ok, "T16: Adaptive scaling fits all 5 viewports & all 8 locked hex tokens match");

   // --- TEST 17: Pending-Entry Distance Guard & Clock-Skew Lockout Fix ---
   string perr = "";
   bool p_ok = (CQVTExecutionEngine::ValidatePendingEntryPure(ENTRY_BUY_LIMIT, 3550.00, 3552.69, 3552.91, 0.20, perr) &&
               !CQVTExecutionEngine::ValidatePendingEntryPure(ENTRY_BUY_LIMIT, 3552.85, 3552.69, 3552.91, 0.20, perr) &&
                CQVTExecutionEngine::ValidatePendingEntryPure(ENTRY_BUY_STOP,  3554.00, 3552.69, 3552.91, 0.20, perr) &&
               !CQVTExecutionEngine::ValidatePendingEntryPure(ENTRY_SELL_LIMIT,3552.75, 3552.69, 3552.91, 0.20, perr) &&
                CQVTExecutionEngine::ValidatePendingEntryPure(ENTRY_SELL_STOP, 3551.00, 3552.69, 3552.91, 0.20, perr));
   bool skew_ok = CQVTCrashSafeState::CheckAndClaimInstance(444333222, 1001, (datetime)1700001000) &&
                  CQVTCrashSafeState::CheckAndClaimInstance(444333222, 1002, (datetime)1700000900);
   CQVTCrashSafeState::ReleaseInstance(444333222, 1002);
   AssertTrue(p_ok && skew_ok, "T17: Pending entry distance guard & backward clock-skew safe instance claim");

   // --- TEST 18: Single-Click Authoritative Gate & HALT 300ms 2-Click Guard ---
   bool clk_ok = ( CQVTConsoleUI::CanAcceptClickPure(CHARTEVENT_MOUSE_MOVE, true, false, false, 2000, 1000, 200) &&
                  !CQVTConsoleUI::CanAcceptClickPure(CHARTEVENT_CLICK,      true, false, false, 2000, 1000, 200) &&
                  !CQVTConsoleUI::CanAcceptClickPure(CHARTEVENT_OBJECT_CLICK, true, false, false, 2000, 1000, 200) &&
                  !CQVTConsoleUI::CanAcceptClickPure(CHARTEVENT_MOUSE_MOVE, true, false, true,  2000, 1000, 200) &&
                  !CQVTConsoleUI::CanAcceptClickPure(CHARTEVENT_MOUSE_MOVE, true, false, false, 1150, 1000, 200));
   bool halt_ok = (!CQVTConsoleUI::CanConfirmHaltPure(false, 2000, 1000, 300) &&
                   !CQVTConsoleUI::CanConfirmHaltPure(true,  1200, 1000, 300) &&
                    CQVTConsoleUI::CanConfirmHaltPure(true,  1350, 1000, 300));
   AssertTrue(clk_ok && halt_ok, "T18: Single-source MOUSE_MOVE click gate & HALT 300ms 2-click guard");

   // --- TEST 19: ENTRY Pending-Mode Lock & Symbol Guard ---
   bool pend_lock_ok = ( CQVTChartLines::NextPendingModePure(false, true,  3545.00, 3550.00, 3550.20, 0.01, 15) &&
                         CQVTChartLines::NextPendingModePure(true,  false, 3550.10, 3550.00, 3550.20, 0.01, 15) &&
                         CQVTChartLines::NextPendingModePure(true,  true,  3550.10, 3550.00, 3550.20, 0.01, 15) &&
                        !CQVTChartLines::NextPendingModePure(false, false, 3545.00, 3550.00, 3550.20, 0.01, 15));
   AssertTrue(pend_lock_ok, "T19: ENTRY drag locks pending mode & stays locked across ticks until MKT reset");

   // --- TEST 20: Pending Filling Mode & Auto-BE Idempotency ---
   bool pfill_ok = (CQVTExecutionEngine::ResolvePendingFillingModeFromFlags(SYMBOL_FILLING_FOK, SYMBOL_TRADE_EXECUTION_MARKET) == ORDER_FILLING_RETURN &&
                    CQVTExecutionEngine::ResolvePendingFillingModeFromFlags(SYMBOL_FILLING_FOK, SYMBOL_TRADE_EXECUTION_EXCHANGE) == ORDER_FILLING_RETURN &&
                    CQVTExecutionEngine::ResolvePendingFillingModeFromFlags(SYMBOL_FILLING_IOC, SYMBOL_TRADE_EXECUTION_INSTANT) == ORDER_FILLING_IOC);
   double be_sl2 = 0.0;
   bool be_idem = (!CQVTExecutionEngine::ComputeAutoBETarget(true,  1.10000, 1.10010, 1.10250, 1.10260, 0.00001, 200, 10, 0.00020, be_sl2) &&
                   !CQVTExecutionEngine::ComputeAutoBETarget(false, 1.10000, 1.09990, 1.09740, 1.09750, 0.00001, 200, 10, 0.00020, be_sl2));
   AssertTrue(pfill_ok && be_idem, "T20: ECN pending filling resolves RETURN & Auto-BE suppresses 10025 spam");

   Print("================================================================");
   PrintFormat(" SELF-TEST SUMMARY: %d PASSED, %d FAILED", g_pass, g_fail);
   Print("================================================================");
  }
//+------------------------------------------------------------------+
