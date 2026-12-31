//+------------------------------------------------------------------+
//|                                                    QVT_Types.mqh |
//|                     QUANTIUM VETO v3.0 - Prop-Firm Risk Firewall |
//|                                    Copyright 2026, Borna/Quantium|
//+------------------------------------------------------------------+
#property strict

#ifndef __QVT_TYPES_MQH__
#define __QVT_TYPES_MQH__

//+------------------------------------------------------------------+
//| Constants                                                        |
//+------------------------------------------------------------------+
#define QVT_VERSION            "3.00"
#define QVT_STATE_SCHEMA       "QVT_V1"
#define QVT_OBJ_PREFIX         "QVT_"
#define QVT_ROOT_DIR           "QuantiumVeto"
#define QVT_DIAG_DIR           "QuantiumVeto\\diag"
#define QVT_EPSILON            1e-9
#define QVT_KILL_CONFIRM_SEC   5
#define QVT_HALT_MIN_GAP_MS    300
#define QVT_CLICK_DEBOUNCE_MS  200
#define QVT_ORDER_COOLDOWN_MS  1500
#define QVT_ALERT_COOLDOWN_MS  5000
#define QVT_PENDING_THRESH_PTS 15
#define QVT_DRAG_THRESHOLD_PX  6
#define QVT_INSTANCE_STALE_SEC 10

//+------------------------------------------------------------------+
//| Locked v3.0 Brand Palette Tokens (Exact Hex Specifications)      |
//+------------------------------------------------------------------+
#define QVT_CLR_ACCENT         C'252,102,20'   // #fc6614 Primary Accent
#define QVT_CLR_ACCENT_DEEP    C'213,81,37'    // #d55125 Deep Accent / Active
#define QVT_CLR_ACCENT_SOFT    C'255,219,198'  // Soft accent tint (Light)
#define QVT_CLR_TEAL           C'78,184,170'   // #4eb8aa Checkboxes & Disk OK

// Light Mode (default, warm cream #faf1e8)
#define QVT_L_CARD             C'250,241,232'  // #faf1e8 Main Window Surface
#define QVT_L_RECESSED         C'241,228,214'  // #f1e4d6 Recessed Metric Well
#define QVT_L_RAISED           C'255,250,244'  // #fffaf4 Raised Screen / Buttons
#define QVT_L_BORDER           C'31,37,46'     // #1f252e Crisp 2px Outlines
#define QVT_L_INK_PRIMARY      C'31,37,46'     // #1f252e Primary Ink
#define QVT_L_INK_SECONDARY    C'85,96,110'    // #55606e Muted Label Ink
#define QVT_L_INK_MUTED        C'85,96,110'    // #55606e Muted Label Ink

// Dark Mode (tonal contrast, 1px outer frame and dividers)
#define QVT_D_CARD             C'44,51,64'     // #2c3340 Main Panel Surface
#define QVT_D_RECESSED         C'31,37,46'     // #1f252e Recessed Wells / Header / Inputs
#define QVT_D_RAISED           C'52,60,75'     // Subtle elevated control fill
#define QVT_D_BORDER           C'66,76,92'     // Understated 1px outer frame border
#define QVT_D_DIVIDER          C'56,66,82'     // Subtle 1px tonal divider
#define QVT_D_INK_PRIMARY      C'233,239,243'  // #e9eff3 Primary Ink & Values
#define QVT_D_INK_SECONDARY    C'154,168,184'  // #9aa8b8 Muted Secondary Ink
#define QVT_D_INK_MUTED        C'154,168,184'  // #9aa8b8 Muted Secondary Ink

// Semantic Status & Line Colors (Exact Both Themes)
#define QVT_LED_SAFE           C'74,184,102'   // #4ab866 Safe / Armed / TP
#define QVT_LED_WARN           C'240,185,75'   // #f0b94b Warning Amber
#define QVT_LED_CRIT           C'217,79,79'    // #d94f4f Locked / Breach / SL
#define QVT_LED_STANDBY        C'138,152,168'  // Neutral Slate

//+------------------------------------------------------------------+
//| Unified Geometry Rect (Single Source of Truth: Draw == HitTest)  |
//+------------------------------------------------------------------+
struct QVT_Rect
  {
   int x;
   int y;
   int w;
   int h;

   void Set(const int _x, const int _y, const int _w, const int _h)
     {
      x = _x; y = _y; w = _w; h = _h;
     }

   bool Contains(const int px, const int py) const
     {
      return (w > 0 && h > 0 && px >= x && px <= (x + w) && py >= y && py <= (y + h));
     }
  };

//+------------------------------------------------------------------+
//| Enumerations                                                     |
//+------------------------------------------------------------------+
enum ENUM_VETO_STATE
  {
   VETO_STATE_ARMED         = 0,
   VETO_STATE_WARNING       = 1,
   VETO_STATE_LOCKED_DAILY  = 2,
   VETO_STATE_LOCKED_TOTAL  = 3,
   VETO_STATE_LOCKED_MANUAL = 4,
   VETO_STATE_STANDBY       = 5,
   VETO_STATE_LOCKED_PROFIT = 6,
   VETO_STATE_LOCKED_TILT   = 7,
   VETO_STATE_LOCKED_FRIDAY = 8,
   VETO_STATE_ALGO_OFF      = 9
  };

enum ENUM_ENTRY_KIND
  {
   ENTRY_BUY_MARKET  = 0,
   ENTRY_SELL_MARKET = 1,
   ENTRY_BUY_LIMIT   = 2,
   ENTRY_BUY_STOP    = 3,
   ENTRY_SELL_LIMIT  = 4,
   ENTRY_SELL_STOP   = 5
  };

enum ENUM_PROP_PRESET
  {
   PROP_CUSTOM        = 0,
   PROP_5_10_STATIC   = 1,
   PROP_6_12_STATIC   = 2,
   PROP_4_8_STATIC    = 3,
   PROP_5_10_TRAILING = 4
  };

enum ENUM_DD_MODE
  {
   DD_HIGHER_OF_BAL_EQ      = 0,
   DD_EQUITY_ONLY           = 1,
   DD_BALANCE_ONLY          = 2,
   DD_TRAILING_INTRADAY_HWM = 3
  };

enum ENUM_TOTAL_DD_MODE
  {
   TOTAL_STATIC_INITIAL_BALANCE = 0,
   TOTAL_TRAILING_EQUITY_HWM    = 1,
   TOTAL_TRAILING_BALANCE_HWM   = 2
  };

enum ENUM_RESET_TZ
  {
   RESET_BROKER_SERVER = 0,
   RESET_UTC_OFFSET    = 1
  };

enum ENUM_VETO_SCOPE
  {
   SCOPE_ACCOUNT_WIDE  = 0,
   SCOPE_MAGIC_FILTER  = 1,
   SCOPE_SYMBOL_FILTER = 2
  };

enum ENUM_BREACH_ACTION
  {
   ACTION_FLATTEN_AND_LOCK = 0,
   ACTION_ALERT_AND_LOG    = 1
  };

enum ENUM_NEWS_IMPACT
  {
   NEWS_IMPACT_HIGH_ONLY   = 0,
   NEWS_IMPACT_HIGH_MEDIUM = 1
  };

enum ENUM_UI_THEME
  {
   THEME_LIGHT = 0,
   THEME_DARK  = 1
  };

enum ENUM_UI_TAB
  {
   TAB_VETO  = 0,
   TAB_TRADE = 1,
   TAB_ABOUT = 2
  };

enum ENUM_HUD_CORNER
  {
   HUD_TL = 0,
   HUD_TR = 1,
   HUD_BL = 2,
   HUD_BR = 3
  };

//+------------------------------------------------------------------+
//| Theme Palette Struct                                             |
//+------------------------------------------------------------------+
struct QVT_ThemePalette
  {
   color card_bg;
   color recessed;
   color raised;
   color border;
   color divider;
   color title_bg;
   color title_ink;
   color ink_primary;
   color ink_secondary;
   color ink_muted;
   color accent;
   color accent_deep;
   color accent_soft;
   color teal;
   color led_safe;
   color safe_soft;
   color led_warn;
   color warn_soft;
   color led_crit;
   color crit_soft;
   color led_standby;
   color track_bg;
   color edit_bg;
   int   frame_bw;
   int   inner_bw;

   void Load(const ENUM_UI_THEME theme)
     {
      accent      = QVT_CLR_ACCENT;
      accent_deep = QVT_CLR_ACCENT_DEEP;
      teal        = QVT_CLR_TEAL;
      led_safe    = QVT_LED_SAFE;
      led_warn    = QVT_LED_WARN;
      led_crit    = QVT_LED_CRIT;
      led_standby = QVT_LED_STANDBY;
      if(theme == THEME_LIGHT)
        {
         card_bg       = QVT_L_CARD;       // #faf1e8
         recessed      = QVT_L_RECESSED;   // #f1e4d6
         raised        = QVT_L_RAISED;     // #fffaf4
         border        = QVT_L_BORDER;     // #1f252e
         divider       = QVT_L_BORDER;
         title_bg      = QVT_CLR_ACCENT;   // #fc6614
         title_ink     = QVT_L_RAISED;     // #fffaf4
         ink_primary   = QVT_L_INK_PRIMARY;
         ink_secondary = QVT_L_INK_SECONDARY;
         ink_muted     = QVT_L_INK_MUTED;
         accent_soft   = QVT_CLR_ACCENT_SOFT;
         safe_soft     = C'222,244,228';
         warn_soft     = C'255,243,210';
         crit_soft     = C'252,226,226';
         track_bg      = C'229,214,196';
         edit_bg       = QVT_L_RAISED;
         frame_bw      = 2;
         inner_bw      = 2;
        }
      else
        {
         card_bg       = QVT_D_CARD;       // #2c3340
         recessed      = QVT_D_RECESSED;   // #1f252e
         raised        = QVT_D_RAISED;     // calm subtle elevation
         border        = QVT_D_BORDER;     // C'66,76,92' 1px outer frame
         divider       = QVT_D_DIVIDER;    // C'56,66,82' subtle 1px divider
         title_bg      = QVT_D_RECESSED;   // #1f252e calm header + 2px orange bottom line
         title_ink     = QVT_D_INK_PRIMARY;// #e9eff3
         ink_primary   = QVT_D_INK_PRIMARY;// #e9eff3
         ink_secondary = QVT_D_INK_SECONDARY;
         ink_muted     = QVT_D_INK_MUTED;  // #9aa8b8
         accent_soft   = C'66,42,32';
         safe_soft     = C'34,54,44';
         warn_soft     = C'62,52,32';
         crit_soft     = C'64,38,40';
         track_bg      = C'44,51,64';
         edit_bg       = QVT_D_RECESSED;
         frame_bw      = 1;
         inner_bw      = 0;                // Tonal separation without inner borders
        }
     }
  };

//+------------------------------------------------------------------+
//| Configuration Struct                                             |
//+------------------------------------------------------------------+
struct QVT_Config
  {
   ENUM_PROP_PRESET   prop_preset;
   double             safety_cushion_pct;
   ENUM_DD_MODE       daily_mode;
   ENUM_TOTAL_DD_MODE total_mode;
   double             initial_balance;
   bool               lock_trailing_at_initial;
   double             daily_dd_limit_pct;
   double             total_dd_limit_pct;
   double             soft_warn_ratio_pct;
   bool               enable_dynamic_risk;
   double             tier2_dd_pct;
   double             tier3_dd_pct;
   double             daily_profit_lock_pct;
   bool               profit_hard_lock;
   bool               friday_flatten_enable;
   int                friday_flatten_hour;
   int                friday_flatten_min;
   int                max_consec_losses;
   int                tilt_cooldown_min;
   int                max_daily_trades;
   double             max_open_risk_pct;
   ENUM_RESET_TZ      reset_tz_mode;
   int                reset_utc_offset_hrs;
   int                reset_hour;
   int                reset_minute;
   ENUM_VETO_SCOPE    enforce_scope;
   long               filter_magic;
   ENUM_BREACH_ACTION breach_action;
   bool               enforce_active_lock;
   bool               reset_demo_lock;
   int                auto_be_trigger_pts;
   int                auto_be_plus_pts;
   double             partial_close_pct;
   double             auto_sl_risk_pct;
   int                fallback_sl_pts;
   bool               default_auto_be;
   bool               default_sl_guard;
   bool               default_partial_1r;
   int                max_spread_points;
   bool               enable_news_filter;
   ENUM_NEWS_IMPACT   news_impact;
   string             news_currencies_csv;
   int                news_before_min;
   int                news_after_min;
   bool               block_rollover_window;
   int                rollover_start_hm;
   int                rollover_end_hm;
   int                close_deviation_pts;
   int                close_max_retries;
   bool               enable_sound_alerts;
   bool               enable_diag_log;
   ENUM_UI_THEME      default_theme;
   ENUM_HUD_CORNER    hud_corner;
   int                hud_offset_x;
   int                hud_offset_y;

   void ResetDefaults()
     {
      prop_preset              = PROP_5_10_STATIC;
      safety_cushion_pct       = 0.40;
      daily_mode               = DD_HIGHER_OF_BAL_EQ;
      total_mode               = TOTAL_STATIC_INITIAL_BALANCE;
      initial_balance          = 0.0;
      lock_trailing_at_initial = true;
      daily_dd_limit_pct       = 5.0;
      total_dd_limit_pct       = 10.0;
      soft_warn_ratio_pct      = 75.0;
      enable_dynamic_risk      = true;
      tier2_dd_pct             = 1.5;
      tier3_dd_pct             = 3.0;
      daily_profit_lock_pct    = 2.0;
      profit_hard_lock         = true;
      friday_flatten_enable    = true;
      friday_flatten_hour      = 20;
      friday_flatten_min       = 45;
      max_consec_losses        = 3;
      tilt_cooldown_min        = 120;
      max_daily_trades         = 5;
      max_open_risk_pct        = 1.50;
      reset_tz_mode            = RESET_BROKER_SERVER;
      reset_utc_offset_hrs     = 0;
      reset_hour               = 0;
      reset_minute             = 0;
      enforce_scope            = SCOPE_ACCOUNT_WIDE;
      filter_magic             = 0;
      breach_action            = ACTION_FLATTEN_AND_LOCK;
      enforce_active_lock      = true;
      reset_demo_lock          = false;
      auto_be_trigger_pts      = 200;
      auto_be_plus_pts         = 10;
      partial_close_pct        = 50.0;
      auto_sl_risk_pct         = 0.50;
      fallback_sl_pts          = 250;
      default_auto_be          = false;
      default_sl_guard         = false;
      default_partial_1r       = false;
      max_spread_points        = 50;
      enable_news_filter       = true;
      news_impact              = NEWS_IMPACT_HIGH_ONLY;
      news_currencies_csv      = "USD,EUR,GBP";
      news_before_min          = 5;
      news_after_min           = 5;
      block_rollover_window    = true;
      rollover_start_hm        = 2155;
      rollover_end_hm          = 2215;
      close_deviation_pts      = 30;
      close_max_retries        = 5;
      enable_sound_alerts      = false;
      enable_diag_log          = true;
      default_theme            = THEME_LIGHT;
      hud_corner               = HUD_TR;
      hud_offset_x             = 18;
      hud_offset_y             = 24;
     }
  };

//+------------------------------------------------------------------+
//| Persisted State Struct                                           |
//+------------------------------------------------------------------+
struct QVT_StateData
  {
   long             account_login;
   double           initial_balance;
   double           daily_start_balance;
   double           daily_start_equity;
   double           daily_ref_base;
   double           intraday_equity_hwm;
   double           all_time_equity_hwm;
   double           all_time_balance_hwm;
   datetime         day_reset_key;
   int              month_key;
   ENUM_VETO_STATE  lock_state;
   datetime         lock_time;
   datetime         tilt_unlock_time;
   string           lock_reason;
   int              consec_losses;
   int              daily_trades_count;
   int              veto_saved_lifetime;
   int              veto_saved_month;
   ENUM_UI_THEME    ui_theme;
   bool             ui_collapsed;
   bool             ui_pinned;
   bool             auto_be_enabled;
   bool             sl_guard_enabled;
   bool             partial_1r_enabled;
   int              panel_x;
   int              panel_y;
   int              circle_x;
   int              circle_y;
   int              blocked_enforcements;
   uint             last_retcode;
   ulong            last_latency_ms;

   void Reset()
     {
      account_login        = 0;
      initial_balance      = 0.0;
      daily_start_balance  = 0.0;
      daily_start_equity   = 0.0;
      daily_ref_base       = 0.0;
      intraday_equity_hwm  = 0.0;
      all_time_equity_hwm  = 0.0;
      all_time_balance_hwm = 0.0;
      day_reset_key        = 0;
      month_key            = 0;
      lock_state           = VETO_STATE_ARMED;
      lock_time            = 0;
      tilt_unlock_time     = 0;
      lock_reason          = "NONE";
      consec_losses        = 0;
      daily_trades_count   = 0;
      veto_saved_lifetime  = 0;
      veto_saved_month     = 0;
      ui_theme             = THEME_LIGHT;
      ui_collapsed         = false;
      ui_pinned            = false;
      auto_be_enabled      = false;
      sl_guard_enabled     = false;
      partial_1r_enabled   = false;
      panel_x              = -1;
      panel_y              = -1;
      circle_x             = -1;
      circle_y             = -1;
      blocked_enforcements = 0;
      last_retcode         = 0;
      last_latency_ms      = 0;
     }
  };

//+------------------------------------------------------------------+
//| Firewall Snapshot Struct                                         |
//+------------------------------------------------------------------+
struct QVT_FirewallSnap
  {
   ENUM_VETO_STATE state;
   double          balance;
   double          equity;
   double          daily_base;
   double          daily_pnl_usd;
   double          daily_dd_pct;
   double          daily_buffer_usd;
   double          daily_progress;
   double          daily_profit_pct;
   double          firm_daily_cap_pct;
   double          effective_daily_cap_pct;
   double          total_base;
   double          total_floor_eq;
   double          total_dd_pct;
   double          total_buffer_usd;
   double          total_progress;
   double          firm_total_cap_pct;
   double          effective_total_cap_pct;
   double          risk_tier_mult;
   int             risk_tier_pct;
   int             reset_countdown_sec;
   int             daily_trades_count;
   int             consec_losses;
   double          open_risk_pct;
   bool            daily_breached;
   bool            total_breached;
   bool            profit_lock_hit;
   bool            friday_flatten_hit;
   bool            tilt_triggered;
   bool            max_trades_hit;
   bool            soft_warning;
   int             open_positions;
   int             pending_orders;

   void Reset()
     {
      state                   = VETO_STATE_ARMED;
      balance                 = 0.0;
      equity                  = 0.0;
      daily_base              = 0.0;
      daily_pnl_usd           = 0.0;
      daily_dd_pct            = 0.0;
      daily_buffer_usd        = 0.0;
      daily_progress          = 0.0;
      daily_profit_pct        = 0.0;
      firm_daily_cap_pct      = 5.0;
      effective_daily_cap_pct = 4.6;
      total_base              = 0.0;
      total_floor_eq          = 0.0;
      total_dd_pct            = 0.0;
      total_buffer_usd        = 0.0;
      total_progress          = 0.0;
      firm_total_cap_pct      = 10.0;
      effective_total_cap_pct = 9.6;
      risk_tier_mult          = 1.0;
      risk_tier_pct           = 100;
      reset_countdown_sec     = 0;
      daily_trades_count      = 0;
      consec_losses           = 0;
      open_risk_pct           = 0.0;
      daily_breached          = false;
      total_breached          = false;
      profit_lock_hit         = false;
      friday_flatten_hit      = false;
      tilt_triggered          = false;
      max_trades_hit          = false;
      soft_warning            = false;
      open_positions          = 0;
      pending_orders          = 0;
     }
  };

//+------------------------------------------------------------------+
//| Anti-Trap Snapshot                                               |
//+------------------------------------------------------------------+
struct QVT_TrapSnap
  {
   int    spread_pts;
   bool   spread_blocked;
   bool   news_active;
   bool   news_tester_mode;
   string news_label;
   bool   rollover_active;
   string block_note;

   void Reset()
     {
      spread_pts       = 0;
      spread_blocked   = false;
      news_active      = false;
      news_tester_mode = false;
      news_label       = "CLEAR";
      rollover_active  = false;
      block_note       = "";
     }
  };

//+------------------------------------------------------------------+
//| Atomic Kill Switch Report                                        |
//+------------------------------------------------------------------+
struct QVT_KillReport
  {
   int    orders_found;
   int    orders_cancelled;
   int    orders_failed;
   int    positions_found;
   int    positions_closed;
   int    positions_failed;
   int    attempts;
   ulong  latency_ms;
   uint   last_retcode;
   string ticket_log;

   void Reset()
     {
      orders_found     = 0;
      orders_cancelled = 0;
      orders_failed    = 0;
      positions_found  = 0;
      positions_closed = 0;
      positions_failed = 0;
      attempts         = 0;
      latency_ms       = 0;
      last_retcode     = 0;
      ticket_log       = "";
     }
  };

//+------------------------------------------------------------------+
//| Risk Calculator Result Struct                                    |
//+------------------------------------------------------------------+
struct QVT_RiskCalcResult
  {
   bool   valid;
   double effective_risk_pct;
   double lots;
   double max_risk_usd;
   double reward_usd;
   double required_margin_usd;
   double spread_cost_usd;
   double rr_ratio;
   bool   margin_ok;
   string status_note;

   void Reset()
     {
      valid               = false;
      effective_risk_pct  = 0.0;
      lots                = 0.0;
      max_risk_usd        = 0.0;
      reward_usd          = 0.0;
      required_margin_usd = 0.0;
      spread_cost_usd     = 0.0;
      rr_ratio            = 0.0;
      margin_ok           = true;
      status_note         = "";
     }
  };

//+------------------------------------------------------------------+
//| Pure Formatting & State Helpers                                  |
//+------------------------------------------------------------------+
string QVT_StateToString(const ENUM_VETO_STATE st)
  {
   switch(st)
     {
      case VETO_STATE_ARMED:         return "ARMED";
      case VETO_STATE_WARNING:       return "WARNING";
      case VETO_STATE_LOCKED_DAILY:  return "LOCKED_DAILY";
      case VETO_STATE_LOCKED_TOTAL:  return "LOCKED_TOTAL";
      case VETO_STATE_LOCKED_MANUAL: return "LOCKED_MANUAL";
      case VETO_STATE_LOCKED_PROFIT: return "LOCKED_PROFIT";
      case VETO_STATE_LOCKED_TILT:   return "LOCKED_TILT";
      case VETO_STATE_LOCKED_FRIDAY: return "LOCKED_FRIDAY";
      case VETO_STATE_ALGO_OFF:      return "ALGO_OFF";
      default:                       return "STANDBY";
     }
  }

string QVT_StatePillText(const ENUM_VETO_STATE st)
  {
   switch(st)
     {
      case VETO_STATE_ARMED:         return "ARMED";
      case VETO_STATE_WARNING:       return "WARNING";
      case VETO_STATE_LOCKED_DAILY:  return "DAILY LOCK";
      case VETO_STATE_LOCKED_TOTAL:  return "HARD LOCK";
      case VETO_STATE_LOCKED_MANUAL: return "HALTED";
      case VETO_STATE_LOCKED_PROFIT: return "PROFIT LOCK";
      case VETO_STATE_LOCKED_TILT:   return "TILT LOCK";
      case VETO_STATE_LOCKED_FRIDAY: return "WEEKEND LOCK";
      case VETO_STATE_ALGO_OFF:      return "ALGO OFF";
      default:                       return "STANDBY";
     }
  }

string QVT_EntryKindShort(const ENUM_ENTRY_KIND k)
  {
   switch(k)
     {
      case ENTRY_BUY_MARKET:  return "BUY MKT";
      case ENTRY_SELL_MARKET: return "SELL MKT";
      case ENTRY_BUY_LIMIT:   return "BUY LIMIT";
      case ENTRY_BUY_STOP:    return "BUY STOP";
      case ENTRY_SELL_LIMIT:  return "SELL LIMIT";
      case ENTRY_SELL_STOP:   return "SELL STOP";
      default:                return "BUY MKT";
     }
  }

ENUM_VETO_STATE QVT_StringToState(const string raw)
  {
   if(raw == "WARNING")       return VETO_STATE_WARNING;
   if(raw == "LOCKED_DAILY")  return VETO_STATE_LOCKED_DAILY;
   if(raw == "LOCKED_TOTAL")  return VETO_STATE_LOCKED_TOTAL;
   if(raw == "LOCKED_MANUAL") return VETO_STATE_LOCKED_MANUAL;
   if(raw == "LOCKED_PROFIT") return VETO_STATE_LOCKED_PROFIT;
   if(raw == "LOCKED_TILT")   return VETO_STATE_LOCKED_TILT;
   if(raw == "LOCKED_FRIDAY") return VETO_STATE_LOCKED_FRIDAY;
   if(raw == "ALGO_OFF")      return VETO_STATE_ALGO_OFF;
   if(raw == "STANDBY")       return VETO_STATE_STANDBY;
   return VETO_STATE_ARMED;
  }

bool QVT_IsLocked(const ENUM_VETO_STATE st)
  {
   return (st == VETO_STATE_LOCKED_DAILY  ||
           st == VETO_STATE_LOCKED_TOTAL  ||
           st == VETO_STATE_LOCKED_MANUAL ||
           st == VETO_STATE_LOCKED_PROFIT ||
           st == VETO_STATE_LOCKED_TILT   ||
           st == VETO_STATE_LOCKED_FRIDAY);
  }

string QVT_PropPresetShort(const ENUM_PROP_PRESET p)
  {
   switch(p)
     {
      case PROP_5_10_STATIC:   return "5/10 STATIC";
      case PROP_6_12_STATIC:   return "6/12 STATIC";
      case PROP_4_8_STATIC:    return "4/8 STATIC";
      case PROP_5_10_TRAILING: return "5/10 TRAIL";
      default:                 return "CUSTOM";
     }
  }

// Pure Demo-Only Lock Reset guard (unit-testable)
bool QVT_CanApplyDemoReset(const bool reset_requested, const long account_trade_mode)
  {
   return (reset_requested && account_trade_mode == ACCOUNT_TRADE_MODE_DEMO);
  }

string QVT_FormatHM(const int total_seconds)
  {
   int s = MathMax(0, total_seconds);
   return StringFormat("%02d:%02d", s / 3600, (s % 3600) / 60);
  }

string QVT_FormatMoney(const double val, const bool with_cents = true)
  {
   string sign = (val < 0.0) ? "-" : "";
   string raw = DoubleToString(MathAbs(val), with_cents ? 2 : 0);
   int dot = StringFind(raw, ".");
   string int_p = (dot >= 0) ? StringSubstr(raw, 0, dot) : raw;
   string frac_p = (dot >= 0) ? StringSubstr(raw, dot) : "";
   int len = StringLen(int_p);
   string out = "";
   for(int i = 0; i < len; i++)
     {
      out += StringSubstr(int_p, i, 1);
      int rem = len - 1 - i;
      if(rem > 0 && (rem % 3) == 0) out += ",";
     }
   return sign + "$" + out + frac_p;
  }

string QVT_FormatSignedMoney(const double val, const bool with_cents = true)
  {
   if(val > 0.004)  return "+" + QVT_FormatMoney(val, with_cents);
   if(val < -0.004) return QVT_FormatMoney(val, with_cents);
   return QVT_FormatMoney(0.0, with_cents);
  }

string QVT_EscapeJson(const string src)
  {
   string out = src;
   StringReplace(out, "\\", "\\\\");
   StringReplace(out, "\"", "\\\"");
   StringReplace(out, "\r", " ");
   StringReplace(out, "\n", " ");
   StringReplace(out, "\t", " ");
   return out;
  }

string QVT_Trim(const string src)
  {
   string out = src;
   StringTrimLeft(out);
   StringTrimRight(out);
   return out;
  }

int QVT_SplitCsv(const string csv, string &out_arr[], const bool to_upper)
  {
   ArrayResize(out_arr, 0);
   if(StringLen(csv) == 0) return 0;
   string raw[];
   int cnt = StringSplit(csv, ',', raw);
   int kept = 0;
   for(int i = 0; i < cnt; i++)
     {
      string item = QVT_Trim(raw[i]);
      if(to_upper) StringToUpper(item);
      if(StringLen(item) > 0)
        {
         ArrayResize(out_arr, kept + 1);
         out_arr[kept] = item;
         kept++;
        }
     }
   return kept;
  }

int QVT_MonthKey(const datetime dt)
  {
   MqlDateTime mdt;
   TimeToStruct((dt > 0) ? dt : TimeCurrent(), mdt);
   return mdt.year * 100 + mdt.mon;
  }

#endif // __QVT_TYPES_MQH__
//+------------------------------------------------------------------+
