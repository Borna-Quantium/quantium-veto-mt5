//+------------------------------------------------------------------+
//|                                                QUANTIUM_VETO.mq5 |
//|           QUANTIUM VETO v3.0 - Prop-Firm Risk Firewall & Manager |
//|                                   Copyright 2026, Borna/Quantium |
//+------------------------------------------------------------------+
#property copyright   "Quantium | Borna"
#property link        "https://borna-quantium.github.io"
#property version     "3.00"
#property description "QUANTIUM VETO v3.0 - Prop-firm risk firewall, single-fire execution, dynamic pending 3-line overlay, and crash-safe state."
#property strict

#resource "\\Include\\QuantiumVeto\\Assets\\qvt_logo_color.bmp"
#resource "\\Include\\QuantiumVeto\\Assets\\qvt_logo_white.bmp"

#define QVT_RES_LOGO_COLOR "::Include\\QuantiumVeto\\Assets\\qvt_logo_color.bmp"
#define QVT_RES_LOGO_WHITE "::Include\\QuantiumVeto\\Assets\\qvt_logo_white.bmp"

#include <QuantiumVeto\QVT_BrandConfig.mqh>
#include <QuantiumVeto\QVT_Types.mqh>
#include <QuantiumVeto\QVT_DiagTelemetry.mqh>
#include <QuantiumVeto\QVT_CrashSafeState.mqh>
#include <QuantiumVeto\QVT_CapitalFirewall.mqh>
#include <QuantiumVeto\QVT_AntiTrapLayer.mqh>
#include <QuantiumVeto\QVT_RiskMath.mqh>
#include <QuantiumVeto\QVT_ExecutionEngine.mqh>
#include <QuantiumVeto\QVT_AlertEngine.mqh>
#include <QuantiumVeto\QVT_ChartLines.mqh>
#include <QuantiumVeto\QVT_ConsoleUI.mqh>

//+------------------------------------------------------------------+
//| Locked Safety Parameters                                         |
//+------------------------------------------------------------------+
input group "=== Prop Firm Preset & Safety Cushion ==="
input ENUM_PROP_PRESET   InpPropPreset          = PROP_5_10_STATIC;            // Prop Firm Preset
input double             InpSafetyCushionPct    = 0.40;                        // Safety Cushion Below Limit (%)
input ENUM_DD_MODE       InpDailyDDMode         = DD_HIGHER_OF_BAL_EQ;         // Custom Daily DD Mode
input ENUM_TOTAL_DD_MODE InpTotalDDMode         = TOTAL_STATIC_INITIAL_BALANCE;// Custom Total DD Mode
input double             InpInitialBalance      = 0.0;                         // Initial Balance (0 = Auto-Capture)
input bool               InpLockTrailingAtInit  = true;                        // Lock Trailing Floor at Initial Balance
input double             InpDailyDDLimitPct     = 5.0;                         // Custom Daily DD Limit (%)
input double             InpTotalDDLimitPct     = 10.0;                        // Custom Total DD Limit (%)
input double             InpSoftWarnRatioPct    = 75.0;                        // Soft Warning Threshold (% of Cap)

input group "=== Dynamic Risk Step-Down ==="
input bool               InpEnableDynamicRisk   = true;                        // Enable Drawdown Risk Step-Down
input double             InpTier2DDPct          = 1.5;                         // Tier 2 (50% Risk) DD Threshold (%)
input double             InpTier3DDPct          = 3.0;                         // Tier 3 (25% Risk) DD Threshold (%)

input group "=== Payout, Consistency & Behavioral Shields ==="
input double             InpDailyProfitLockPct  = 2.0;                         // Daily Profit Lock % (0 = Off)
input bool               InpProfitHardLock      = true;                        // Flatten & Lock on Profit Cap
input bool               InpFridayFlattenEnable = true;                        // Enable Friday Weekend Flatten
input int                InpFridayFlattenHour   = 20;                          // Friday Flatten Hour (0..23)
input int                InpFridayFlattenMin    = 45;                          // Friday Flatten Minute (0..59)
input int                InpMaxConsecLosses     = 3;                           // Max Consecutive Losses (0 = Off)
input int                InpTiltCooldownMin     = 120;                         // Tilt Cooldown (min, 0 = Until Reset)
input int                InpMaxDailyTrades      = 5;                           // Max Daily Closed Trades (0 = Off)
input double             InpMaxOpenRiskPct      = 1.50;                        // Max Account Open SL Risk % (0 = Off)

input group "=== Auto-Trade Management (Panel Toggleable Defaults) ==="
input bool               InpDefaultAutoBE       = false;                       // Default AUTO-BE Toggle
input int                InpAutoBETriggerPts    = 200;                         // Auto-BE Trigger (points)
input int                InpAutoBEPlusPts       = 10;                          // Auto-BE Lock-In Offset (points)
input bool               InpDefaultPartial1R    = false;                       // Default P1R Toggle
input double             InpPartialClosePct     = 50.0;                        // Partial Close % at +1.0R
input bool               InpDefaultSLGuard      = false;                       // Default SL-GUARD Toggle
input double             InpAutoSLRiskPct       = 0.50;                        // Emergency SL Risk % of Equity
input int                InpFallbackSLPoints    = 250;                         // Emergency SL Fallback (points)

input group "=== Live Market Shield (Spread, News, Rollover) ==="
input int                InpMaxSpreadPoints     = 50;                          // Max Allowed Spread (pts, 0 = Off)
input bool               InpEnableNewsFilter    = true;                        // Enable Native Calendar News Shield
input ENUM_NEWS_IMPACT   InpNewsImpact          = NEWS_IMPACT_HIGH_ONLY;       // News Impact Level
input string             InpNewsCurrencies      = "USD,EUR,GBP";               // News Currencies CSV
input int                InpNewsBeforeMin       = 5;                           // Pre-News Buffer (min)
input int                InpNewsAfterMin        = 5;                           // Post-News Buffer (min)
input bool               InpBlockRolloverWindow = true;                        // Block Rollover Thin-Book Window
input int                InpRolloverStartHM     = 2155;                        // Rollover Start (HHMM)
input int                InpRolloverEndHM       = 2215;                        // Rollover End (HHMM)

input group "=== Reset, Scope & Enforcement ==="
input ENUM_RESET_TZ      InpResetTimezone       = RESET_BROKER_SERVER;         // Clock Source
input int                InpResetUtcOffsetHrs   = 0;                           // UTC Offset Hours (if UTC mode)
input int                InpResetHour           = 0;                           // Daily Reset Hour (0..23)
input int                InpResetMinute         = 0;                           // Daily Reset Minute (0..59)
input ENUM_VETO_SCOPE    InpEnforceScope        = SCOPE_ACCOUNT_WIDE;          // Protection Scope
input long               InpFilterMagic         = 0;                           // Magic Number (if Magic scope)
input ENUM_BREACH_ACTION InpBreachAction        = ACTION_FLATTEN_AND_LOCK;     // Action on Hard Breach
input bool               InpEnforceActiveLock   = true;                        // Close Trades Opened While Locked
input bool               InpResetDemoLock       = false;                       // Demo-Only: Reset Saved Lock on Init
input int                InpCloseDeviationPts   = 30;                          // Deviation (points)
input int                InpCloseMaxRetries     = 5;                           // Bounded Teardown Retries

input group "=== Alerts, Telemetry & UI ==="
input bool               InpEnableSoundAlerts   = false;                       // 1-Shot Edge Sound Alerts (Off Default)
input bool               InpEnableDiagLog       = true;                        // Silent Background JSONL diag/ Log
input ENUM_UI_THEME      InpDefaultTheme        = THEME_LIGHT;                 // Default Theme (Light Default)
input ENUM_HUD_CORNER    InpHudCorner           = HUD_TR;                      // Initial Anchor Corner (Top-Right)
input int                InpHudOffsetX          = 18;                          // Initial Offset X (px)
input int                InpHudOffsetY          = 24;                          // Initial Offset Y (px)

//+------------------------------------------------------------------+
//| Module Instances                                                 |
//+------------------------------------------------------------------+
QVT_Config          g_cfg;
CQVTDiagTelemetry   g_diag;
CQVTCrashSafeState  g_state;
CQVTCapitalFirewall g_fw;
CQVTAntiTrapLayer   g_trap;
CQVTExecutionEngine g_exec;
CQVTAlertEngine     g_alert;
CQVTChartLines      g_lines;
CQVTConsoleUI       g_ui;

QVT_FirewallSnap    g_fw_snap;
QVT_TrapSnap        g_trap_snap;
QVT_RiskCalcResult  g_calc_res;
ENUM_ENTRY_KIND     g_line_kind = ENTRY_BUY_MARKET;
bool                g_busy = false;
bool                g_order_in_flight = false;
ulong               g_last_order_done_ms = 0;
datetime            g_sl_guard_backoff_until = 0;
bool                g_owns_instance = false;
datetime            g_last_hist_sync = 0;
datetime            g_mkt_closed_until = 0;
int                 g_last_tier_pct  = 100;

void LoadConfig()
  {
   g_cfg.ResetDefaults();
   g_cfg.prop_preset              = InpPropPreset;
   g_cfg.safety_cushion_pct       = MathMax(0.0, MathMin(5.0, InpSafetyCushionPct));
   g_cfg.daily_mode               = InpDailyDDMode;
   g_cfg.total_mode               = InpTotalDDMode;
   g_cfg.initial_balance          = MathMax(0.0, InpInitialBalance);
   g_cfg.lock_trailing_at_initial = InpLockTrailingAtInit;
   g_cfg.daily_dd_limit_pct       = MathMax(0.1, InpDailyDDLimitPct);
   g_cfg.total_dd_limit_pct       = MathMax(0.1, InpTotalDDLimitPct);
   g_cfg.soft_warn_ratio_pct      = MathMax(10.0, MathMin(99.0, InpSoftWarnRatioPct));
   g_cfg.enable_dynamic_risk      = InpEnableDynamicRisk;
   g_cfg.tier2_dd_pct             = MathMax(0.1, InpTier2DDPct);
   g_cfg.tier3_dd_pct             = MathMax(g_cfg.tier2_dd_pct, InpTier3DDPct);
   g_cfg.daily_profit_lock_pct    = MathMax(0.0, InpDailyProfitLockPct);
   g_cfg.profit_hard_lock         = InpProfitHardLock;
   g_cfg.friday_flatten_enable    = InpFridayFlattenEnable;
   g_cfg.friday_flatten_hour      = MathMax(0, MathMin(23, InpFridayFlattenHour));
   g_cfg.friday_flatten_min       = MathMax(0, MathMin(59, InpFridayFlattenMin));
   g_cfg.max_consec_losses        = MathMax(0, InpMaxConsecLosses);
   g_cfg.tilt_cooldown_min        = MathMax(0, InpTiltCooldownMin);
   g_cfg.max_daily_trades         = MathMax(0, InpMaxDailyTrades);
   g_cfg.max_open_risk_pct        = MathMax(0.0, InpMaxOpenRiskPct);
   g_cfg.reset_tz_mode            = InpResetTimezone;
   g_cfg.reset_utc_offset_hrs     = InpResetUtcOffsetHrs;
   g_cfg.reset_hour               = MathMax(0, MathMin(23, InpResetHour));
   g_cfg.reset_minute             = MathMax(0, MathMin(59, InpResetMinute));
   g_cfg.enforce_scope            = InpEnforceScope;
   g_cfg.filter_magic             = InpFilterMagic;
   g_cfg.breach_action            = InpBreachAction;
   g_cfg.enforce_active_lock      = InpEnforceActiveLock;
   g_cfg.reset_demo_lock          = InpResetDemoLock;
   g_cfg.auto_be_trigger_pts      = MathMax(0, InpAutoBETriggerPts);
   g_cfg.auto_be_plus_pts         = MathMax(0, InpAutoBEPlusPts);
   g_cfg.partial_close_pct        = MathMax(0.0, MathMin(95.0, InpPartialClosePct));
   g_cfg.auto_sl_risk_pct         = MathMax(0.0, InpAutoSLRiskPct);
   g_cfg.fallback_sl_pts          = MathMax(10, InpFallbackSLPoints);
   g_cfg.default_auto_be          = InpDefaultAutoBE;
   g_cfg.default_sl_guard         = InpDefaultSLGuard;
   g_cfg.default_partial_1r       = InpDefaultPartial1R;
   g_cfg.max_spread_points        = MathMax(0, InpMaxSpreadPoints);
   g_cfg.enable_news_filter       = InpEnableNewsFilter;
   g_cfg.news_impact              = InpNewsImpact;
   g_cfg.news_currencies_csv      = InpNewsCurrencies;
   g_cfg.news_before_min          = MathMax(0, InpNewsBeforeMin);
   g_cfg.news_after_min           = MathMax(0, InpNewsAfterMin);
   g_cfg.block_rollover_window    = InpBlockRolloverWindow;
   g_cfg.rollover_start_hm        = InpRolloverStartHM;
   g_cfg.rollover_end_hm          = InpRolloverEndHM;
   g_cfg.close_deviation_pts      = MathMax(0, InpCloseDeviationPts);
   g_cfg.close_max_retries        = MathMax(1, InpCloseMaxRetries);
   g_cfg.enable_sound_alerts      = InpEnableSoundAlerts;
   g_cfg.enable_diag_log          = InpEnableDiagLog;
   g_cfg.default_theme            = InpDefaultTheme;
   g_cfg.hud_corner               = InpHudCorner;
   g_cfg.hud_offset_x             = InpHudOffsetX;
   g_cfg.hud_offset_y             = InpHudOffsetY;
  }

ENUM_VETO_STATE EffectiveDisplayState()
  {
   if(g_fw_snap.state == VETO_STATE_STANDBY) return VETO_STATE_STANDBY;
   if(QVT_IsLocked(g_state.GetLockState()))  return g_state.GetLockState();
   if(!CQVTExecutionEngine::IsAlgoTradingAllowed()) return VETO_STATE_ALGO_OFF;
   return g_fw_snap.state;
  }

void RefreshRiskCalcAndTags()
  {
   if(g_lines.IsVisible())
     {
      if(!g_lines.MatchesSymbol(_Symbol) || !g_lines.HasRequiredLines())
        {
         g_lines.Hide();
         g_line_kind = ENTRY_BUY_MARKET;
         g_ui.ShowFeedback("LINES RESET: Removed or symbol changed", true, 3000);
        }
      else
        {
         double ep = 0, sp = 0, tp = 0, sl_p = 0, tp_p = 0;
         bool tp_bad = false;
         if(g_lines.ReadSetup(_Symbol, ep, sp, tp, sl_p, tp_p, g_line_kind, tp_bad))
            g_ui.SetDistancesFromLines(sl_p, tp_p);
        }
     }
   CQVTRiskMath::CalculateForSymbol(_Symbol, g_ui.GetBaseRiskPct(),
                                    g_fw_snap.risk_tier_mult,
                                    g_ui.GetSlPts(), g_ui.GetTpPts(), g_calc_res);
   if(g_lines.IsVisible())
      g_lines.UpdateEdgeTags(_Symbol, g_calc_res, AccountInfoDouble(ACCOUNT_EQUITY),
                             g_ui.GetTheme(), g_ui.GetActiveRect());
  }

void EngageLock(const ENUM_VETO_STATE st, const string ev_type, const string reason,
                const bool force_flat, const datetime tilt_unlock_dt = 0)
  {
   datetime now = TimeTradeServer();
   if(now <= 0) now = TimeCurrent();
   g_state.SetLock(st, reason, now, tilt_unlock_dt);

   QVT_KillReport rep; rep.Reset();
   if((force_flat || g_cfg.breach_action == ACTION_FLATTEN_AND_LOCK) &&
      CQVTExecutionEngine::IsAlgoTradingAllowed())
     {
      g_exec.ExecuteTeardown(rep);
      g_state.RecordEnforcement(rep.orders_cancelled + rep.positions_closed, rep.last_retcode, rep.latency_ms);
     }
   g_fw_snap.state = st;
   g_diag.LogEvent(ev_type, st, g_fw_snap.balance, g_fw_snap.equity,
                   g_fw_snap.daily_dd_pct, g_fw_snap.total_dd_pct,
                   rep.last_retcode, rep.latency_ms,
                   StringFormat("%s | ord=%d/%d pos=%d/%d %s",
                                reason, rep.orders_cancelled, rep.orders_found,
                                rep.positions_closed, rep.positions_found, rep.ticket_log));
   if(st == VETO_STATE_LOCKED_MANUAL) g_alert.NotifyKillExecuted(reason);
   else                               g_alert.UpdateState(st, reason);
  }

void EnforceActiveLockNow(const double bal, const double eq, const int month_key)
  {
   if(!g_cfg.enforce_active_lock || !QVT_IsLocked(g_state.GetLockState())) return;
   if(g_cfg.breach_action != ACTION_FLATTEN_AND_LOCK || !CQVTExecutionEngine::IsAlgoTradingAllowed()) return;
   if(g_mkt_closed_until > 0 && TimeCurrent() < g_mkt_closed_until) return;
   if(g_exec.CountScopedExposure() <= 0) return;

   QVT_KillReport rep;
   g_exec.ExecuteTeardown(rep);
   if(rep.last_retcode == TRADE_RETCODE_MARKET_CLOSED || rep.last_retcode == TRADE_RETCODE_TRADE_DISABLED)
     {
      g_mkt_closed_until = TimeCurrent() + 60; // Back off 60s to prevent infinite close loop on halted markets
      g_diag.LogVetoThrottled("LOCK_MKT_CLOSED", g_fw_snap, StringFormat("rc=%u backoff 60s", rep.last_retcode));
      return;
     }
   int acted = rep.orders_cancelled + rep.positions_closed;
   if(acted > 0)
     {
      g_state.RecordEnforcement(acted, rep.last_retcode, rep.latency_ms);
      g_state.IncrementVetoSaved("LOCK_ENFORCE", 2000, month_key);
      g_diag.LogEvent("LOCK_ENFORCED", g_state.GetLockState(), bal, eq,
                      g_fw_snap.daily_dd_pct, g_fw_snap.total_dd_pct,
                      rep.last_retcode, rep.latency_ms,
                      StringFormat("Closed unauthorized exposure: ord=%d pos=%d", rep.orders_cancelled, rep.positions_closed));
     }
  }

// Evaluates risk gates and dispatches market or pending orders with single-fire protection.
void ExecuteGatedTrade(const bool is_buy)
  {
   if(g_order_in_flight) return;
   ulong now_ms = GetTickCount64();
   if(g_last_order_done_ms > 0 && now_ms >= g_last_order_done_ms &&
      (now_ms - g_last_order_done_ms) < QVT_ORDER_COOLDOWN_MS)
     {
      g_ui.ShowFeedback("COOLDOWN: Wait 1.5s before next order", true, 2500);
      g_ui.MarkActionComplete();
      return;
     }

   g_order_in_flight = true;
   datetime srv_now = TimeTradeServer();
   if(srv_now <= 0) srv_now = TimeCurrent();
   int mk = QVT_MonthKey(srv_now);
   ENUM_VETO_STATE eff = EffectiveDisplayState();

   // Recompute live open SL exposure right before order dispatch (never rely on cached timer snapshot).
   double live_eq = AccountInfoDouble(ACCOUNT_EQUITY);
   g_fw_snap.open_risk_pct = CQVTRiskMath::CalculateOpenExposurePct(live_eq);
   RefreshRiskCalcAndTags();

   string veto_reason = "";
   if(eff == VETO_STATE_ALGO_OFF)       veto_reason = "ALGO OFF: Enable Algo Trading in MT5";
   else if(eff == VETO_STATE_STANDBY)   veto_reason = "STANDBY: Waiting for live account";
   else if(QVT_IsLocked(eff))           veto_reason = "VETOED: Account locked (" + QVT_StatePillText(eff) + ")";
   else if(g_trap_snap.spread_blocked)  veto_reason = "VETOED: " + g_trap_snap.block_note;
   else if(g_trap_snap.news_active)     veto_reason = "VETOED: " + g_trap_snap.block_note;
   else if(g_trap_snap.rollover_active) veto_reason = "VETOED: Rollover thin-book window";
   else if(g_fw_snap.max_trades_hit)    veto_reason = StringFormat("VETOED: Max trades (%d) hit", g_cfg.max_daily_trades);
   else if(g_fw_snap.tilt_triggered)    veto_reason = "VETOED: Tilt streak limit hit";
   else if(!g_calc_res.valid)           veto_reason = "VETOED: " + g_calc_res.status_note;
   else if(!g_calc_res.margin_ok)       veto_reason = "VETOED: Insufficient margin";
   else if(g_cfg.max_open_risk_pct > QVT_EPSILON &&
           (g_fw_snap.open_risk_pct + g_calc_res.effective_risk_pct) > g_cfg.max_open_risk_pct + QVT_EPSILON)
     {
      veto_reason = StringFormat("VETOED: Exp %.1f%% > %.1f%%",
                                 g_fw_snap.open_risk_pct + g_calc_res.effective_risk_pct,
                                 g_cfg.max_open_risk_pct);
     }

   if(StringLen(veto_reason) > 0)
     {
      if(eff != VETO_STATE_STANDBY && eff != VETO_STATE_ALGO_OFF)
         g_state.IncrementVetoSaved("CLICK_" + veto_reason, 1500, mk);
      g_diag.LogEvent("TRADE_VETOED", eff, g_fw_snap.balance, g_fw_snap.equity,
                      g_fw_snap.daily_dd_pct, g_fw_snap.total_dd_pct, 0, 0, veto_reason);
      g_ui.ShowFeedback(veto_reason, true, 4000);
      g_order_in_flight = false;
      g_ui.MarkActionComplete();
      return;
     }

   uint rc = 0; ulong lat = 0; string note = ""; bool ok = false;

   if(g_lines.IsVisible())
     {
      if(!g_lines.MatchesSymbol(_Symbol) || !g_lines.HasRequiredLines())
        {
         g_lines.Hide();
         g_ui.ShowFeedback("LINES RESET: Line removed", true, 3000);
         g_order_in_flight = false;
         g_ui.MarkActionComplete();
         return;
        }
      double ep = 0, sp = 0, tp = 0, sl_pts = 0, tp_pts = 0;
      ENUM_ENTRY_KIND kind = ENTRY_BUY_MARKET;
      bool tp_bad = false;
      if(g_lines.ReadSetup(_Symbol, ep, sp, tp, sl_pts, tp_pts, kind, tp_bad))
        {
         double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
         double min_d = (double)(MathMax((long)0, MathMax(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL),
                                                          SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL))) + 2) * pt;
         string v_err = "";
         bool line_buy = (kind == ENTRY_BUY_MARKET || kind == ENTRY_BUY_LIMIT || kind == ENTRY_BUY_STOP);
         if(g_lines.IsPendingMode() && (is_buy != line_buy))
           {
            string msg = is_buy ? "LINE MISMATCH: Drag SL below ENTRY" : "LINE MISMATCH: Drag SL above ENTRY";
            g_diag.LogEvent("TRADE_VETOED", eff, g_fw_snap.balance, g_fw_snap.equity,
                            g_fw_snap.daily_dd_pct, g_fw_snap.total_dd_pct, 0, 0, msg);
            g_ui.ShowFeedback(msg, true, 4000);
            g_order_in_flight = false;
            g_ui.MarkActionComplete();
            return;
           }
         if(tp_bad || !CQVTExecutionEngine::ValidateOrderStopsPure(line_buy, ep, sp, tp, min_d, v_err))
           {
            string msg = tp_bad ? "INVALID SL/TP: Check TP side" : v_err;
            g_diag.LogEvent("TRADE_VETOED", eff, g_fw_snap.balance, g_fw_snap.equity,
                            g_fw_snap.daily_dd_pct, g_fw_snap.total_dd_pct, 0, 0, msg);
            g_ui.ShowFeedback(msg, true, 4000);
            g_order_in_flight = false;
            g_ui.MarkActionComplete();
            return;
           }
         if(g_lines.IsPendingMode())
           {
            ok = g_exec.SendPendingOrder(_Symbol, kind, g_calc_res.lots, ep, sp, tp, rc, lat, note);
            g_diag.LogEvent(ok ? "PENDING_PLACED" : "PENDING_FAILED", eff,
                            g_fw_snap.balance, g_fw_snap.equity,
                            g_fw_snap.daily_dd_pct, g_fw_snap.total_dd_pct, rc, lat, note);
            g_ui.ShowFeedback(note, !ok, 4000);
            g_last_order_done_ms = GetTickCount64();
            g_order_in_flight = false;
            g_ui.MarkActionComplete();
            return;
           }
        }
     }

   ok = g_exec.SendMarketOrder(_Symbol, is_buy, g_calc_res.lots,
                               g_ui.GetSlPts(), g_ui.GetTpPts(), rc, lat, note);
   g_diag.LogEvent(ok ? "ONECLICK_FILLED" : "ONECLICK_FAILED", eff,
                   g_fw_snap.balance, g_fw_snap.equity,
                   g_fw_snap.daily_dd_pct, g_fw_snap.total_dd_pct, rc, lat, note);
   g_ui.ShowFeedback(note, !ok, 4000);
   g_last_order_done_ms = GetTickCount64();
   g_order_in_flight = false;
   g_ui.MarkActionComplete();
  }

void RunCycle(const bool force_hist = false)
  {
   if(g_busy) return;
   g_busy = true;

   datetime srv_now = TimeTradeServer();
   if(srv_now <= 0) srv_now = TimeCurrent();
   int mk = QVT_MonthKey(srv_now);

   if(g_owns_instance)
      CQVTCrashSafeState::RefreshInstanceHeartbeat(AccountInfoInteger(ACCOUNT_LOGIN), ChartID(), TimeLocal());

   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   bool connected = (MQLInfoInteger(MQL_TESTER) != 0) || (TerminalInfoInteger(TERMINAL_CONNECTED) != 0);

   if(!connected || bal <= QVT_EPSILON || eq <= QVT_EPSILON)
     {
      g_fw_snap.Reset(); g_fw_snap.balance = bal; g_fw_snap.equity = eq;
      g_fw_snap.state = VETO_STATE_STANDBY;
      g_trap.Evaluate(_Symbol, srv_now, g_trap_snap);
      RefreshRiskCalcAndTags();
      g_ui.Update(g_cfg, g_state.GetData(), g_fw_snap, g_trap_snap, g_calc_res,
                  VETO_STATE_STANDBY, g_lines.IsVisible(), g_lines.IsPendingMode(), g_line_kind);
      g_busy = false;
      return;
     }

   datetime day_key = g_fw.ComputeDayKey(srv_now);
   g_state.EnsurePositiveBaseline(g_cfg, bal, eq, day_key, mk);

   QVT_StateData sd = g_state.GetData();
   if(day_key > sd.day_reset_key && sd.day_reset_key > 0)
     {
      ENUM_VETO_STATE prev = sd.lock_state;
      g_state.ApplyDailyRollover(day_key, mk, bal, eq);
      g_diag.LogEvent("DAILY_ROLLOVER", g_state.GetLockState(), bal, eq, 0.0, 0.0, 0, 0,
                      "Reset from " + QVT_StateToString(prev));
     }

   if(g_state.GetLockState() == VETO_STATE_LOCKED_TILT)
     {
      g_state.ClearTiltLockIfExpired(srv_now);
      if(g_state.GetLockState() == VETO_STATE_ARMED)
         g_diag.LogEvent("TILT_UNLOCKED", VETO_STATE_ARMED, bal, eq, 0.0, 0.0, 0, 0, "Cooldown complete");
     }

   if(force_hist || g_last_hist_sync == 0 || (srv_now - g_last_hist_sync) >= 2)
     {
      g_last_hist_sync = srv_now;
      int dt = 0, cl = 0;
      g_fw.EvaluateHistoryTiltStats(g_fw.ComputeDailyStartTime(srv_now), dt, cl);
      g_state.SetTiltStats(dt, cl);
     }

   g_state.UpdateHWMs(bal, eq, srv_now);
   sd = g_state.GetData();
   g_fw.Evaluate(sd, srv_now, bal, eq, g_fw_snap);
   g_fw_snap.open_risk_pct = CQVTRiskMath::CalculateOpenExposurePct(eq);
   g_state.SetDailyRefBase(g_fw_snap.daily_base);

   if(g_fw_snap.risk_tier_pct != g_last_tier_pct)
     {
      g_last_tier_pct = g_fw_snap.risk_tier_pct;
      g_diag.LogEvent("RISK_TIER_SHIFT", g_fw_snap.state, bal, eq,
                      g_fw_snap.daily_dd_pct, g_fw_snap.total_dd_pct, 0, 0,
                      StringFormat("Dynamic risk scaled to %d%%", g_last_tier_pct));
     }

   g_trap.Evaluate(_Symbol, srv_now, g_trap_snap);
   if(g_trap_snap.spread_blocked)       g_diag.LogVetoThrottled("SPREAD_GATE", g_fw_snap, g_trap_snap.block_note);
   else if(g_trap_snap.news_active)     g_diag.LogVetoThrottled("NEWS_SHIELD", g_fw_snap, g_trap_snap.block_note);
   else if(g_trap_snap.rollover_active) g_diag.LogVetoThrottled("ROLLOVER", g_fw_snap, g_trap_snap.block_note);

   ENUM_VETO_STATE cur_lock = g_state.GetLockState();
   if(cur_lock != VETO_STATE_LOCKED_TOTAL && g_fw_snap.total_breached)
      EngageLock(VETO_STATE_LOCKED_TOTAL, "TOTAL_DD_BREACH",
                 StringFormat("Equity %s <= %s", QVT_FormatMoney(eq), QVT_FormatMoney(g_fw_snap.total_floor_eq)), false);
   else if(!QVT_IsLocked(cur_lock))
     {
      if(g_fw_snap.daily_breached)
         EngageLock(VETO_STATE_LOCKED_DAILY, "DAILY_DD_BREACH",
                    StringFormat("Daily DD %.2f%% >= %.2f%%", g_fw_snap.daily_dd_pct, g_fw_snap.effective_daily_cap_pct), false);
      else if(g_fw_snap.friday_flatten_hit)
         EngageLock(VETO_STATE_LOCKED_FRIDAY, "FRIDAY_FLATTEN", "Weekend gap shield flatten", true);
      else if(g_fw_snap.profit_lock_hit && g_cfg.profit_hard_lock)
         EngageLock(VETO_STATE_LOCKED_PROFIT, "PROFIT_CONSISTENCY_LOCK",
                    StringFormat("Daily gain %.2f%% >= %.2f%%", g_fw_snap.daily_profit_pct, g_cfg.daily_profit_lock_pct), false);
      else if(g_fw_snap.tilt_triggered)
         EngageLock(VETO_STATE_LOCKED_TILT, "TILT_SHIELD",
                    StringFormat("%d consecutive losses", g_fw_snap.consec_losses), false,
                    (g_cfg.tilt_cooldown_min > 0) ? (datetime)((long)srv_now + (long)g_cfg.tilt_cooldown_min * 60) : 0);
      else if(g_fw_snap.max_trades_hit)
         EngageLock(VETO_STATE_LOCKED_TILT, "MAX_DAILY_TRADES",
                    StringFormat("%d daily trades reached", g_fw_snap.daily_trades_count), false, 0);
      else
         g_alert.UpdateState(g_fw_snap.state, "State -> " + QVT_StateToString(g_fw_snap.state));
     }

   EnforceActiveLockNow(bal, eq, mk);
   if(!QVT_IsLocked(g_state.GetLockState()) && CQVTExecutionEngine::IsAlgoTradingAllowed())
     {
      string lg = "";
      if(g_state.IsSLGuardEnabled() && (g_sl_guard_backoff_until == 0 || TimeCurrent() >= g_sl_guard_backoff_until))
        {
         int a = g_exec.ApplyEmergencySL(eq, lg);
         if(a > 0)
           {
            g_state.IncrementVetoSaved("SL_GUARD", 2000, mk);
            g_diag.LogEvent("EMERGENCY_SL", g_fw_snap.state, bal, eq, g_fw_snap.daily_dd_pct, g_fw_snap.total_dd_pct, 0, 0, lg);
            g_sl_guard_backoff_until = TimeCurrent() + 5;
           }
         else if(StringFind(lg, "FAIL(") >= 0)
           {
            g_diag.LogVetoThrottled("SL_GUARD_RETRY", g_fw_snap, lg);
            g_sl_guard_backoff_until = TimeCurrent() + 10;
           }
        }
      if(g_state.IsAutoBEEnabled())
        {
         int m = g_exec.ApplyAutoBreakeven(lg);
         if(m > 0) g_diag.LogEvent("AUTO_BE", g_fw_snap.state, bal, eq, g_fw_snap.daily_dd_pct, g_fw_snap.total_dd_pct, 0, 0, lg);
        }
      if(g_state.IsPartial1REnabled())
        {
         int p = g_exec.ApplyPartial1R(g_trap_snap.news_active, lg);
         if(p > 0) g_diag.LogEvent("PARTIAL_1R", g_fw_snap.state, bal, eq, g_fw_snap.daily_dd_pct, g_fw_snap.total_dd_pct, 0, 0, lg);
         else if(lg == "DEFERRED_NEWS")
            g_diag.LogVetoThrottled("PARTIAL_1R_DEFERRED", g_fw_snap, "Deferred during active high-impact news window");
        }
     }

   RefreshRiskCalcAndTags();
   g_ui.Update(g_cfg, g_state.GetData(), g_fw_snap, g_trap_snap, g_calc_res,
               EffectiveDisplayState(), g_lines.IsVisible(), g_lines.IsPendingMode(), g_line_kind);
   g_busy = false;
  }

//+------------------------------------------------------------------+
//| Expert Lifecycle                                                 |
//+------------------------------------------------------------------+
int OnInit()
  {
   LoadConfig();
   long login = AccountInfoInteger(ACCOUNT_LOGIN);

   // Single-instance account guard.
   if(MQLInfoInteger(MQL_TESTER) == 0 && !CQVTCrashSafeState::CheckAndClaimInstance(login, ChartID(), TimeLocal()))
     {
      Print("QUANTIUM_VETO is already protecting this account on another chart. Removing duplicate instance.");
      ExpertRemove();
      return INIT_FAILED;
     }
   g_owns_instance = true;
   CQVTExecutionEngine::CleanupStalePartialTags();

   datetime now = TimeTradeServer();
   if(now <= 0) now = TimeCurrent();
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);

   g_diag.Init(login, g_cfg.enable_diag_log);
   g_fw.Init(g_cfg);
   g_trap.Init(g_cfg);
   g_exec.Init(g_cfg);
   g_lines.Init(0);

   bool restored = false;
   g_state.Init(login, g_cfg, bal, eq, g_fw.ComputeDayKey(now), QVT_MonthKey(now), restored);

   // Demo-only lock reset guard.
   long trade_mode = AccountInfoInteger(ACCOUNT_TRADE_MODE);
   if(g_cfg.reset_demo_lock)
     {
      if(QVT_CanApplyDemoReset(true, trade_mode))
        {
         g_state.ClearLockForDemoReset(bal, eq, g_fw.ComputeDayKey(now), QVT_MonthKey(now));
         g_diag.LogEvent("DEMO_LOCK_RESET", g_state.GetLockState(), bal, eq, 0.0, 0.0, 0, 0, "Cleared saved lock on DEMO account");
        }
      else
        {
         g_diag.LogEvent("REAL_RESET_BLOCKED", g_state.GetLockState(), bal, eq, 0.0, 0.0, 0, 0,
                         "InpResetDemoLock IGNORED on non-demo account");
        }
     }

   g_alert.Init(g_cfg.enable_sound_alerts, g_state.GetLockState(), false);
   g_ui.Init(g_cfg, g_state.GetData(), QVT_RES_LOGO_COLOR, QVT_RES_LOGO_WHITE, 0);

   if(!EventSetMillisecondTimer(500))
      return INIT_FAILED;

   g_diag.LogEvent(restored ? "STARTUP_RESTORED" : "STARTUP_FRESH", g_state.GetLockState(), bal, eq, 0.0, 0.0, 0, 0,
                   StringFormat("v%s Preset=%s Eff=%.2f%%/%.2f%%",
                                QVT_VERSION, QVT_PropPresetShort(g_cfg.prop_preset),
                                g_fw.GetEffectiveDailyCapPct(), g_fw.GetEffectiveTotalCapPct()));
   RunCycle(true);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(g_owns_instance)
     {
      CQVTCrashSafeState::ReleaseInstance(AccountInfoInteger(ACCOUNT_LOGIN), ChartID());
      g_owns_instance = false;
     }
   g_state.FlushIfDirty();
   g_lines.Hide();
   g_ui.Destroy();
   g_diag.LogEvent("SHUTDOWN", g_state.GetLockState(), AccountInfoDouble(ACCOUNT_BALANCE),
                   AccountInfoDouble(ACCOUNT_EQUITY), g_fw_snap.daily_dd_pct, g_fw_snap.total_dd_pct,
                   0, 0, StringFormat("reason=%d", reason));
   g_diag.Close();
  }

void OnTimer() { RunCycle(false); }

void OnTick()
  {
   if(MQLInfoInteger(MQL_TESTER) == 0 && TerminalInfoInteger(TERMINAL_CONNECTED) == 0) return;
   double bal = AccountInfoDouble(ACCOUNT_BALANCE), eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(bal <= QVT_EPSILON || eq <= QVT_EPSILON) return;

   if(g_lines.IsVisible())
      RefreshRiskCalcAndTags();

   QVT_FirewallSnap fast; fast.Reset();
   g_fw.EvaluateDrawdownMath(g_state.GetData(), bal, eq, fast);
   if(fast.state == VETO_STATE_STANDBY) return;
   if(fast.total_breached || fast.daily_breached ||
      (QVT_IsLocked(g_state.GetLockState()) && g_cfg.enforce_active_lock && g_exec.CountScopedExposure() > 0) ||
      g_state.IsAutoBEEnabled() || g_state.IsPartial1REnabled())
      RunCycle(false);
  }

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
  {
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD || trans.type == TRADE_TRANSACTION_ORDER_ADD)
      RunCycle(true);
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(g_lines.IsDragEvent(id, sparam))
     {
      g_lines.OnLineDragged(sparam, _Symbol);
      double ep = 0, sp = 0, tp = 0, sl_p = 0, tp_p = 0;
      ENUM_ENTRY_KIND kind = ENTRY_BUY_MARKET;
      bool tp_bad = false;
      if(g_lines.ReadSetup(_Symbol, ep, sp, tp, sl_p, tp_p, kind, tp_bad))
         g_ui.SetDistancesFromLines(sl_p, tp_p);
      RefreshRiskCalcAndTags();
      g_ui.Update(g_cfg, g_state.GetData(), g_fw_snap, g_trap_snap, g_calc_res,
                  EffectiveDisplayState(), g_lines.IsVisible(), g_lines.IsPendingMode(), g_line_kind);
      return;
     }

   QVT_UIEvents ev;
   g_ui.HandleEvent(id, lparam, dparam, sparam, EffectiveDisplayState(), ev);

   if(ev.toggle_theme)      g_state.SetTheme(g_ui.GetTheme());
   if(ev.toggle_collapse)   g_state.SetCollapsed(g_ui.IsCollapsed());
   if(ev.toggle_pin)        g_state.SetPinned(g_ui.IsPinned());
   if(ev.toggle_auto_be)    g_state.SetAutoBE(!g_state.IsAutoBEEnabled());
   if(ev.toggle_sl_guard)   g_state.SetSLGuard(!g_state.IsSLGuardEnabled());
   if(ev.toggle_partial_1r) g_state.SetPartial1R(!g_state.IsPartial1REnabled());
   if(ev.toggle_lines)      g_lines.Toggle(_Symbol, g_ui.GetSlPts(), g_ui.GetTpPts(), g_ui.GetTheme());
   if(ev.snap_market)       g_lines.SnapEntryToMarket(_Symbol);
   if(ev.panel_moved)       g_state.SetPanelPos(g_ui.GetPanelX(), g_ui.GetPanelY());
   if(ev.circle_moved)      g_state.SetCirclePos(g_ui.GetCircleX(), g_ui.GetCircleY());
   if(ev.kill_confirmed)    EngageLock(VETO_STATE_LOCKED_MANUAL, "KILL_EXECUTED", "Manual HALT executed", true);
   if(ev.click_buy)         ExecuteGatedTrade(true);
   if(ev.click_sell)        ExecuteGatedTrade(false);

   if(ev.toggle_theme || ev.toggle_collapse || ev.toggle_pin || ev.toggle_auto_be ||
      ev.toggle_sl_guard || ev.toggle_partial_1r || ev.toggle_lines || ev.snap_market ||
      ev.kill_confirmed || ev.click_buy || ev.click_sell || ev.calc_changed ||
      id == CHARTEVENT_CHART_CHANGE)
     {
      RefreshRiskCalcAndTags();
      g_ui.Update(g_cfg, g_state.GetData(), g_fw_snap, g_trap_snap, g_calc_res,
                  EffectiveDisplayState(), g_lines.IsVisible(), g_lines.IsPendingMode(), g_line_kind);
     }
  }
//+------------------------------------------------------------------+
