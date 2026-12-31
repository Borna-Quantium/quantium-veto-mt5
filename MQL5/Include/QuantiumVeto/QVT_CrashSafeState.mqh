//+------------------------------------------------------------------+
//|                                           QVT_CrashSafeState.mqh |
//|                     QUANTIUM VETO v3.0 - Prop-Firm Risk Firewall |
//|                                    Copyright 2026, Borna/Quantium|
//+------------------------------------------------------------------+
#property strict

#ifndef __QVT_CRASH_SAFE_STATE_MQH__
#define __QVT_CRASH_SAFE_STATE_MQH__

#include "QVT_Types.mqh"

//+------------------------------------------------------------------+
//| Atomic Disk Persistence + GlobalVariable Mirror                  |
//| Path: MQL5\Files\QuantiumVeto\state_<AccountLogin>.dat           |
//+------------------------------------------------------------------+
class CQVTCrashSafeState
  {
private:
   QVT_StateData     m_data;
   string            m_final_path;
   string            m_temp_path;
   string            m_gv_prefix;
   bool              m_disk_ok;
   bool              m_dirty;
   datetime          m_last_hwm_flush;
   string            m_last_veto_dedup;
   ulong             m_last_veto_ms;

   bool              ParseKV(const string line, string &k, string &v) const
     {
      int idx = StringFind(line, "=");
      if(idx <= 0) return false;
      k = QVT_Trim(StringSubstr(line, 0, idx));
      v = QVT_Trim(StringSubstr(line, idx + 1));
      return (StringLen(k) > 0);
     }

   void              MirrorGlobalVars() const
     {
      if(StringLen(m_gv_prefix) == 0) return;
      GlobalVariableSet(m_gv_prefix + "LOCK",   (double)m_data.lock_state);
      GlobalVariableSet(m_gv_prefix + "DBASE",  m_data.daily_ref_base);
      GlobalVariableSet(m_gv_prefix + "EHWM",   m_data.all_time_equity_hwm);
      GlobalVariableSet(m_gv_prefix + "SAVED",  (double)m_data.veto_saved_lifetime);
      GlobalVariableSet(m_gv_prefix + "THEME",  (double)m_data.ui_theme);
      GlobalVariableSet(m_gv_prefix + "COLL",   m_data.ui_collapsed ? 1.0 : 0.0);
      GlobalVariableSet(m_gv_prefix + "PIN",    m_data.ui_pinned ? 1.0 : 0.0);
      GlobalVariableSet(m_gv_prefix + "AUTOBE", m_data.auto_be_enabled ? 1.0 : 0.0);
      GlobalVariableSet(m_gv_prefix + "SLGRD",  m_data.sl_guard_enabled ? 1.0 : 0.0);
      GlobalVariableSet(m_gv_prefix + "PART1R", m_data.partial_1r_enabled ? 1.0 : 0.0);
     }

public:
                     CQVTCrashSafeState()
     : m_final_path(""), m_temp_path(""), m_gv_prefix(""),
       m_disk_ok(false), m_dirty(false), m_last_hwm_flush(0),
       m_last_veto_dedup(""), m_last_veto_ms(0)
     {
      m_data.Reset();
     }

   QVT_StateData     GetData() const { return m_data; }
   ENUM_VETO_STATE   GetLockState() const { return m_data.lock_state; }
   ENUM_UI_THEME     GetTheme() const { return m_data.ui_theme; }
   bool              IsCollapsed() const { return m_data.ui_collapsed; }
   bool              IsPinned() const    { return m_data.ui_pinned; }
   bool              IsAutoBEEnabled() const { return m_data.auto_be_enabled; }
   bool              IsSLGuardEnabled() const { return m_data.sl_guard_enabled; }
   bool              IsPartial1REnabled() const { return m_data.partial_1r_enabled; }
   int               GetVetoSavedLifetime() const { return m_data.veto_saved_lifetime; }
   int               GetVetoSavedMonth() const { return m_data.veto_saved_month; }

   bool              Init(const long account_login,
                          const QVT_Config &cfg,
                          const double balance,
                          const double equity,
                          const datetime day_key,
                          const int month_key,
                          bool &out_restored,
                          const string custom_tag = "")
     {
      out_restored = false;
      FolderCreate(QVT_ROOT_DIR, 0);
      string suffix = (StringLen(custom_tag) > 0)
                      ? StringFormat("state_%I64d_%s", account_login, custom_tag)
                      : StringFormat("state_%I64d", account_login);

      m_final_path = StringFormat("%s\\%s.dat", QVT_ROOT_DIR, suffix);
      m_temp_path  = StringFormat("%s\\%s.tmp", QVT_ROOT_DIR, suffix);
      m_gv_prefix  = (StringLen(custom_tag) > 0)
                     ? StringFormat("QVT_%I64d_%s_", account_login, custom_tag)
                     : StringFormat("QVT_%I64d_", account_login);

      m_data.Reset();
      if(Load(account_login))
        {
         out_restored = true;
         if(cfg.initial_balance > QVT_EPSILON)
            m_data.initial_balance = cfg.initial_balance;
         else if(m_data.initial_balance <= QVT_EPSILON)
            m_data.initial_balance = MathMax(balance, equity);
         if(m_data.daily_start_balance <= QVT_EPSILON && balance > QVT_EPSILON) m_data.daily_start_balance = balance;
         if(m_data.daily_start_equity  <= QVT_EPSILON && equity  > QVT_EPSILON) m_data.daily_start_equity  = equity;
         if(m_data.intraday_equity_hwm < equity)   m_data.intraday_equity_hwm  = equity;
         if(m_data.all_time_equity_hwm < equity)   m_data.all_time_equity_hwm  = equity;
         if(m_data.all_time_balance_hwm < balance) m_data.all_time_balance_hwm = balance;
         if(month_key > m_data.month_key && m_data.month_key > 0)
           {
            m_data.month_key        = month_key;
            m_data.veto_saved_month = 0;
           }
         m_disk_ok = Save();
         return m_disk_ok;
        }

      // Offline / $0.00 guard: NEVER write zero baselines or lock to disk
      if(balance <= QVT_EPSILON || equity <= QVT_EPSILON)
        {
         m_data.account_login      = account_login;
         m_data.ui_theme           = cfg.default_theme;
         m_data.auto_be_enabled    = cfg.default_auto_be;
         m_data.sl_guard_enabled   = cfg.default_sl_guard;
         m_data.partial_1r_enabled = cfg.default_partial_1r;
         m_data.month_key          = month_key;
         m_disk_ok = true;
         return true;
        }

      m_data.account_login        = account_login;
      m_data.initial_balance      = (cfg.initial_balance > QVT_EPSILON) ? cfg.initial_balance : MathMax(balance, equity);
      m_data.daily_start_balance  = balance;
      m_data.daily_start_equity   = equity;
      m_data.daily_ref_base       = MathMax(balance, equity);
      m_data.intraday_equity_hwm  = MathMax(balance, equity);
      m_data.all_time_equity_hwm  = MathMax(m_data.initial_balance, equity);
      m_data.all_time_balance_hwm = MathMax(m_data.initial_balance, balance);
      m_data.day_reset_key        = day_key;
      m_data.month_key            = month_key;
      m_data.lock_state           = VETO_STATE_ARMED;
      m_data.ui_theme             = cfg.default_theme;
      m_data.ui_collapsed         = false;
      m_data.auto_be_enabled      = cfg.default_auto_be;
      m_data.sl_guard_enabled     = cfg.default_sl_guard;
      m_data.partial_1r_enabled   = cfg.default_partial_1r;

      m_disk_ok = Save();
      return m_disk_ok;
     }

   void              EnsurePositiveBaseline(const QVT_Config &cfg,
                                            const double balance,
                                            const double equity,
                                            const datetime day_key,
                                            const int month_key)
     {
      if(balance <= QVT_EPSILON || equity <= QVT_EPSILON) return;
      if(m_data.initial_balance > QVT_EPSILON && m_data.daily_ref_base > QVT_EPSILON) return;
      m_data.initial_balance      = (cfg.initial_balance > QVT_EPSILON) ? cfg.initial_balance : MathMax(balance, equity);
      m_data.daily_start_balance  = balance;
      m_data.daily_start_equity   = equity;
      m_data.daily_ref_base       = MathMax(balance, equity);
      m_data.intraday_equity_hwm  = MathMax(balance, equity);
      m_data.all_time_equity_hwm  = MathMax(m_data.initial_balance, equity);
      m_data.all_time_balance_hwm = MathMax(m_data.initial_balance, balance);
      m_data.day_reset_key        = day_key;
      m_data.month_key            = month_key;
      m_data.lock_state           = VETO_STATE_ARMED;
      m_data.lock_time            = 0;
      m_data.tilt_unlock_time     = 0;
      m_data.lock_reason          = "NONE";
      m_disk_ok = Save();
      m_dirty   = false;
     }

   void              SetDailyRefBase(const double ref_base)
     {
      if(ref_base > QVT_EPSILON) m_data.daily_ref_base = ref_base;
     }

   void              SetTiltStats(const int daily_trades, const int consec_losses)
     {
      if(m_data.daily_trades_count != daily_trades || m_data.consec_losses != consec_losses)
        {
         m_data.daily_trades_count = daily_trades;
         m_data.consec_losses      = consec_losses;
         m_dirty = true;
        }
     }

   void              IncrementVetoSaved(const string dedup_key = "", const ulong dedup_ms = 0, const int month_key = 0)
     {
      ulong now_ms = GetTickCount64();
      if(dedup_ms > 0 && StringLen(dedup_key) > 0)
        {
         if(dedup_key == m_last_veto_dedup && (now_ms - m_last_veto_ms) < dedup_ms)
            return;
         m_last_veto_dedup = dedup_key;
         m_last_veto_ms    = now_ms;
        }
      if(month_key > 0 && m_data.month_key > 0 && month_key > m_data.month_key)
        {
         m_data.month_key        = month_key;
         m_data.veto_saved_month = 0;
        }
      m_data.veto_saved_lifetime++;
      m_data.veto_saved_month++;
      m_disk_ok = Save();
     }

   void              UpdateHWMs(const double balance, const double equity, const datetime now_dt)
     {
      bool chg = false;
      if(equity > m_data.intraday_equity_hwm + QVT_EPSILON)  { m_data.intraday_equity_hwm  = equity;  chg = true; }
      if(equity > m_data.all_time_equity_hwm + QVT_EPSILON)  { m_data.all_time_equity_hwm  = equity;  chg = true; }
      if(balance > m_data.all_time_balance_hwm + QVT_EPSILON){ m_data.all_time_balance_hwm = balance; chg = true; }
      if(chg) m_dirty = true;
      if(m_dirty && (now_dt - m_last_hwm_flush) >= 15)
        {
         m_disk_ok = Save();
         m_last_hwm_flush = now_dt;
         m_dirty = false;
        }
     }

   void              ApplyDailyRollover(const datetime new_day_key, const int month_key,
                                        const double balance, const double equity)
     {
      m_data.day_reset_key       = new_day_key;
      m_data.daily_start_balance = balance;
      m_data.daily_start_equity  = equity;
      m_data.intraday_equity_hwm = MathMax(balance, equity);
      m_data.daily_ref_base      = MathMax(balance, equity);
      m_data.consec_losses       = 0;
      m_data.daily_trades_count  = 0;
      m_data.tilt_unlock_time    = 0;
      if(month_key > m_data.month_key && m_data.month_key > 0)
        {
         m_data.month_key        = month_key;
         m_data.veto_saved_month = 0;
        }
      // LOCKED_TOTAL and LOCKED_MANUAL NEVER auto-unlock.
      if(m_data.lock_state == VETO_STATE_LOCKED_DAILY  ||
         m_data.lock_state == VETO_STATE_LOCKED_PROFIT ||
         m_data.lock_state == VETO_STATE_LOCKED_TILT   ||
         m_data.lock_state == VETO_STATE_LOCKED_FRIDAY)
        {
         m_data.lock_state  = VETO_STATE_ARMED;
         m_data.lock_time   = 0;
         m_data.lock_reason = "DAILY_RESET";
        }
      m_disk_ok = Save();
      m_dirty   = false;
     }

   void              SetLock(const ENUM_VETO_STATE st, const string reason,
                             const datetime now_dt, const datetime tilt_unlock_dt = 0)
     {
      // NEVER persist a lock when baselines are invalid/zero
      if(QVT_IsLocked(st) && (m_data.daily_ref_base <= QVT_EPSILON || m_data.initial_balance <= QVT_EPSILON))
         return;
      m_data.lock_state       = st;
      m_data.lock_reason      = QVT_EscapeJson(reason);
      m_data.tilt_unlock_time = (st == VETO_STATE_LOCKED_TILT) ? tilt_unlock_dt : 0;
      if(QVT_IsLocked(st) && m_data.lock_time == 0)
         m_data.lock_time = now_dt;
      else if(!QVT_IsLocked(st))
         m_data.lock_time = 0;
      m_disk_ok = Save();
      m_dirty   = false;
     }

   void              ClearTiltLockIfExpired(const datetime now_dt)
     {
      if(m_data.lock_state == VETO_STATE_LOCKED_TILT &&
         m_data.tilt_unlock_time > 0 && now_dt >= m_data.tilt_unlock_time)
        {
         m_data.lock_state       = VETO_STATE_ARMED;
         m_data.lock_time        = 0;
         m_data.tilt_unlock_time = 0;
         m_data.lock_reason      = "TILT_COOLDOWN_EXPIRED";
         m_disk_ok = Save();
         m_dirty   = false;
        }
     }

   void              ClearLockForDemoReset(const double balance, const double equity,
                                           const datetime day_key, const int month_key)
     {
      m_data.lock_state       = VETO_STATE_ARMED;
      m_data.lock_time        = 0;
      m_data.tilt_unlock_time = 0;
      m_data.lock_reason      = "NONE";
      if(balance > QVT_EPSILON && equity > QVT_EPSILON)
        {
         m_data.initial_balance      = MathMax(balance, equity);
         m_data.daily_start_balance  = balance;
         m_data.daily_start_equity   = equity;
         m_data.daily_ref_base       = MathMax(balance, equity);
         m_data.intraday_equity_hwm  = MathMax(balance, equity);
         m_data.all_time_equity_hwm  = MathMax(balance, equity);
         m_data.all_time_balance_hwm = MathMax(balance, equity);
         m_data.day_reset_key        = day_key;
         m_data.month_key            = month_key;
        }
      m_disk_ok = Save();
      m_dirty   = false;
     }

   void              RecordEnforcement(const int count_add, const uint rc, const ulong latency_ms)
     {
      m_data.blocked_enforcements += MathMax(0, count_add);
      m_data.last_retcode          = rc;
      m_data.last_latency_ms       = latency_ms;
      m_disk_ok = Save();
     }

   void              SetTheme(const ENUM_UI_THEME t)   { m_data.ui_theme = t; m_disk_ok = Save(); }
   void              SetCollapsed(const bool c)        { m_data.ui_collapsed = c; m_disk_ok = Save(); }
   void              SetPinned(const bool p)           { m_data.ui_pinned = p; m_disk_ok = Save(); }
   void              SetAutoBE(const bool e)           { m_data.auto_be_enabled = e; m_disk_ok = Save(); }
   void              SetSLGuard(const bool e)          { m_data.sl_guard_enabled = e; m_disk_ok = Save(); }
   void              SetPartial1R(const bool e)        { m_data.partial_1r_enabled = e; m_disk_ok = Save(); }
   void              SetPanelPos(const int x, const int y)  { m_data.panel_x = x; m_data.panel_y = y; m_disk_ok = Save(); }
   void              SetCirclePos(const int x, const int y) { m_data.circle_x = x; m_data.circle_y = y; m_disk_ok = Save(); }
   void              FlushIfDirty()                    { if(m_dirty) { m_disk_ok = Save(); m_dirty = false; } }

   // Single-instance account guard (heartbeat in GlobalVariable keyed by login)
   static bool       CheckAndClaimInstance(const long login, const long chart_id, const datetime now_dt)
     {
      string gv_id = StringFormat("QVT_INST_%I64d_CID", login);
      string gv_ts = StringFormat("QVT_INST_%I64d_TS",  login);
      if(GlobalVariableCheck(gv_id) && GlobalVariableCheck(gv_ts))
        {
         long owner_cid = (long)GlobalVariableGet(gv_id);
         long owner_ts  = (long)GlobalVariableGet(gv_ts);
         long age_sec   = (long)now_dt - owner_ts;
         if(owner_cid != chart_id && age_sec >= 0 && age_sec <= QVT_INSTANCE_STALE_SEC)
            return false;
        }
      GlobalVariableSet(gv_id, (double)chart_id);
      GlobalVariableSet(gv_ts, (double)now_dt);
      return true;
     }

   static void       RefreshInstanceHeartbeat(const long login, const long chart_id, const datetime now_dt)
     {
      string gv_id = StringFormat("QVT_INST_%I64d_CID", login);
      string gv_ts = StringFormat("QVT_INST_%I64d_TS",  login);
      if(!GlobalVariableCheck(gv_id) || (long)GlobalVariableGet(gv_id) == chart_id)
        {
         GlobalVariableSet(gv_id, (double)chart_id);
         GlobalVariableSet(gv_ts, (double)now_dt);
        }
     }

   static void       ReleaseInstance(const long login, const long chart_id)
     {
      string gv_id = StringFormat("QVT_INST_%I64d_CID", login);
      string gv_ts = StringFormat("QVT_INST_%I64d_TS",  login);
      if(GlobalVariableCheck(gv_id) && (long)GlobalVariableGet(gv_id) == chart_id)
        {
         GlobalVariableDel(gv_id);
         GlobalVariableDel(gv_ts);
        }
     }

   bool              Save()
     {
      if(StringLen(m_final_path) == 0) return false;
      FolderCreate(QVT_ROOT_DIR, 0);
      int fh = FileOpen(m_temp_path, FILE_WRITE | FILE_TXT | FILE_ANSI, 0, CP_UTF8);
      if(fh == INVALID_HANDLE) return false;

      string buf = "";
      buf += StringFormat("schema=%s\r\n", QVT_STATE_SCHEMA);
      buf += StringFormat("login=%I64d\r\n", m_data.account_login);
      buf += StringFormat("initial_balance=%.2f\r\n", m_data.initial_balance);
      buf += StringFormat("daily_start_balance=%.2f\r\n", m_data.daily_start_balance);
      buf += StringFormat("daily_start_equity=%.2f\r\n", m_data.daily_start_equity);
      buf += StringFormat("daily_ref_base=%.2f\r\n", m_data.daily_ref_base);
      buf += StringFormat("intraday_equity_hwm=%.2f\r\n", m_data.intraday_equity_hwm);
      buf += StringFormat("all_time_equity_hwm=%.2f\r\n", m_data.all_time_equity_hwm);
      buf += StringFormat("all_time_balance_hwm=%.2f\r\n", m_data.all_time_balance_hwm);
      buf += StringFormat("day_reset_key=%I64d\r\n", (long)m_data.day_reset_key);
      buf += StringFormat("month_key=%d\r\n", m_data.month_key);
      buf += StringFormat("lock_state=%s\r\n", QVT_StateToString(m_data.lock_state));
      buf += StringFormat("lock_time=%I64d\r\n", (long)m_data.lock_time);
      buf += StringFormat("tilt_unlock_time=%I64d\r\n", (long)m_data.tilt_unlock_time);
      buf += StringFormat("lock_reason=%s\r\n", m_data.lock_reason);
      buf += StringFormat("consec_losses=%d\r\n", m_data.consec_losses);
      buf += StringFormat("daily_trades_count=%d\r\n", m_data.daily_trades_count);
      buf += StringFormat("veto_saved_lifetime=%d\r\n", m_data.veto_saved_lifetime);
      buf += StringFormat("veto_saved_month=%d\r\n", m_data.veto_saved_month);
      buf += StringFormat("ui_theme=%d\r\n", (int)m_data.ui_theme);
      buf += StringFormat("ui_collapsed=%d\r\n", m_data.ui_collapsed ? 1 : 0);
      buf += StringFormat("ui_pinned=%d\r\n", m_data.ui_pinned ? 1 : 0);
      buf += StringFormat("auto_be_enabled=%d\r\n", m_data.auto_be_enabled ? 1 : 0);
      buf += StringFormat("sl_guard_enabled=%d\r\n", m_data.sl_guard_enabled ? 1 : 0);
      buf += StringFormat("partial_1r_enabled=%d\r\n", m_data.partial_1r_enabled ? 1 : 0);
      buf += StringFormat("panel_x=%d\r\n", m_data.panel_x);
      buf += StringFormat("panel_y=%d\r\n", m_data.panel_y);
      buf += StringFormat("circle_x=%d\r\n", m_data.circle_x);
      buf += StringFormat("circle_y=%d\r\n", m_data.circle_y);
      buf += StringFormat("blocked_enforcements=%d\r\n", m_data.blocked_enforcements);
      buf += StringFormat("last_retcode=%u\r\n", m_data.last_retcode);
      buf += StringFormat("last_latency_ms=%I64u\r\n", m_data.last_latency_ms);

      uint written = FileWriteString(fh, buf);
      FileFlush(fh);
      FileClose(fh);
      if(written == 0)
        {
         if(FileIsExist(m_temp_path, 0)) FileDelete(m_temp_path, 0);
         return false;
        }

      bool moved = FileMove(m_temp_path, 0, m_final_path, FILE_REWRITE);
      if(!moved && FileIsExist(m_temp_path, 0))
         FileDelete(m_temp_path, 0);
      if(moved) MirrorGlobalVars();
      return moved;
     }

   bool              Load(const long expected_login)
     {
      if(!FileIsExist(m_final_path, 0)) return false;
      int fh = FileOpen(m_final_path, FILE_READ | FILE_TXT | FILE_ANSI | FILE_SHARE_READ, 0, CP_UTF8);
      if(fh == INVALID_HANDLE) return false;

      QVT_StateData loaded;
      loaded.Reset();
      string schema = "";

      while(!FileIsEnding(fh))
        {
         string line = FileReadString(fh);
         StringReplace(line, "\r", "");
         string k = "", v = "";
         if(!ParseKV(line, k, v)) continue;

         if(k == "schema")                    schema                      = v;
         else if(k == "login")                loaded.account_login        = StringToInteger(v);
         else if(k == "initial_balance")      loaded.initial_balance      = StringToDouble(v);
         else if(k == "daily_start_balance")  loaded.daily_start_balance  = StringToDouble(v);
         else if(k == "daily_start_equity")   loaded.daily_start_equity   = StringToDouble(v);
         else if(k == "daily_ref_base")       loaded.daily_ref_base       = StringToDouble(v);
         else if(k == "intraday_equity_hwm")  loaded.intraday_equity_hwm  = StringToDouble(v);
         else if(k == "all_time_equity_hwm")  loaded.all_time_equity_hwm  = StringToDouble(v);
         else if(k == "all_time_balance_hwm") loaded.all_time_balance_hwm = StringToDouble(v);
         else if(k == "day_reset_key")        loaded.day_reset_key        = (datetime)StringToInteger(v);
         else if(k == "month_key")            loaded.month_key            = (int)StringToInteger(v);
         else if(k == "lock_state")           loaded.lock_state           = QVT_StringToState(v);
         else if(k == "lock_time")            loaded.lock_time            = (datetime)StringToInteger(v);
         else if(k == "tilt_unlock_time")     loaded.tilt_unlock_time     = (datetime)StringToInteger(v);
         else if(k == "lock_reason")          loaded.lock_reason          = v;
         else if(k == "consec_losses")        loaded.consec_losses        = (int)StringToInteger(v);
         else if(k == "daily_trades_count")   loaded.daily_trades_count   = (int)StringToInteger(v);
         else if(k == "veto_saved_lifetime")  loaded.veto_saved_lifetime  = (int)StringToInteger(v);
         else if(k == "veto_saved_month")     loaded.veto_saved_month     = (int)StringToInteger(v);
         else if(k == "ui_theme")             loaded.ui_theme             = (StringToInteger(v) == 1) ? THEME_DARK : THEME_LIGHT;
         else if(k == "ui_collapsed")         loaded.ui_collapsed         = (StringToInteger(v) != 0);
         else if(k == "ui_pinned")            loaded.ui_pinned            = (StringToInteger(v) != 0);
         else if(k == "auto_be_enabled")      loaded.auto_be_enabled      = (StringToInteger(v) != 0);
         else if(k == "sl_guard_enabled")     loaded.sl_guard_enabled     = (StringToInteger(v) != 0);
         else if(k == "partial_1r_enabled")   loaded.partial_1r_enabled   = (StringToInteger(v) != 0);
         else if(k == "panel_x")              loaded.panel_x              = (int)StringToInteger(v);
         else if(k == "panel_y")              loaded.panel_y              = (int)StringToInteger(v);
         else if(k == "circle_x")             loaded.circle_x             = (int)StringToInteger(v);
         else if(k == "circle_y")             loaded.circle_y             = (int)StringToInteger(v);
         else if(k == "blocked_enforcements") loaded.blocked_enforcements = (int)StringToInteger(v);
         else if(k == "last_retcode")         loaded.last_retcode         = (uint)StringToInteger(v);
         else if(k == "last_latency_ms")      loaded.last_latency_ms      = (ulong)StringToInteger(v);
        }
      FileClose(fh);

      if(schema != QVT_STATE_SCHEMA || loaded.account_login != expected_login)
         return false;

      if(!MathIsValidNumber(loaded.initial_balance) ||
         !MathIsValidNumber(loaded.daily_start_balance) ||
         !MathIsValidNumber(loaded.daily_start_equity) ||
         !MathIsValidNumber(loaded.daily_ref_base) ||
         !MathIsValidNumber(loaded.intraday_equity_hwm) ||
         !MathIsValidNumber(loaded.all_time_equity_hwm) ||
         !MathIsValidNumber(loaded.all_time_balance_hwm) ||
         loaded.initial_balance <= QVT_EPSILON || loaded.daily_ref_base <= QVT_EPSILON ||
         (loaded.daily_start_balance <= QVT_EPSILON && loaded.daily_start_equity <= QVT_EPSILON))
        {
         PrintFormat("[VETO][State] Invalid zero-baseline state in %s; self-healing.", m_final_path);
         FileDelete(m_final_path, 0);
         return false;
        }
      m_data = loaded;
      return true;
     }

   void              DeleteStateFilesForTest() const
     {
      if(StringLen(m_final_path) > 0 && FileIsExist(m_final_path, 0)) FileDelete(m_final_path, 0);
      if(StringLen(m_temp_path) > 0 && FileIsExist(m_temp_path, 0))   FileDelete(m_temp_path, 0);
     }
  };

#endif // __QVT_CRASH_SAFE_STATE_MQH__
//+------------------------------------------------------------------+
