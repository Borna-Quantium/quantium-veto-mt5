//+------------------------------------------------------------------+
//|                                            QVT_DiagTelemetry.mqh |
//|                     QUANTIUM VETO v3.0 - Prop-Firm Risk Firewall |
//|                                    Copyright 2026, Borna/Quantium|
//+------------------------------------------------------------------+
#property strict

#ifndef __QVT_DIAG_TELEMETRY_MQH__
#define __QVT_DIAG_TELEMETRY_MQH__

#include "QVT_Types.mqh"

//+------------------------------------------------------------------+
//| Silent Background JSONL Black-Box Logger                         |
//| Path: MQL5\Files\QuantiumVeto\diag\veto_YYYYMMDD.jsonl           |
//+------------------------------------------------------------------+
class CQVTDiagTelemetry
  {
private:
   bool              m_enabled;
   long              m_login;
   string            m_active_date;
   string            m_active_file;
   int               m_handle;
   string            m_last_throttle_key;
   ulong             m_last_throttle_ms;
   datetime          m_last_iso_sec;
   ulong             m_last_iso_ms;

   string            DateTag(const datetime dt) const
     {
      MqlDateTime mdt;
      TimeToStruct(dt, mdt);
      return StringFormat("%04d%02d%02d", mdt.year, mdt.mon, mdt.day);
     }

   string            UtcIsoMs()
     {
      datetime gmt = TimeGMT();
      ulong ms = GetTickCount64() % 1000;
      if(gmt == m_last_iso_sec && ms < m_last_iso_ms)
         ms = m_last_iso_ms;
      m_last_iso_sec = gmt;
      m_last_iso_ms  = ms;
      MqlDateTime mdt;
      TimeToStruct(gmt, mdt);
      return StringFormat("%04d-%02d-%02dT%02d:%02d:%02d.%03I64uZ",
                          mdt.year, mdt.mon, mdt.day,
                          mdt.hour, mdt.min, mdt.sec, ms);
     }

   bool              EnsureOpen(const datetime srv_time)
     {
      if(!m_enabled) return false;
      string tag = DateTag((srv_time > 0) ? srv_time : TimeTradeServer());
      if(m_handle != INVALID_HANDLE && tag == m_active_date)
         return true;
      Close();
      FolderCreate(QVT_ROOT_DIR, 0);
      FolderCreate(QVT_DIAG_DIR, 0);
      m_active_date = tag;
      m_active_file = StringFormat("%s\\veto_%s.jsonl", QVT_DIAG_DIR, tag);
      m_handle = FileOpen(m_active_file,
                          FILE_WRITE | FILE_READ | FILE_TXT | FILE_ANSI |
                          FILE_SHARE_READ | FILE_SHARE_WRITE, 0, CP_UTF8);
      if(m_handle == INVALID_HANDLE)
         return false;
      FileSeek(m_handle, 0, SEEK_END);
      return true;
     }

public:
                     CQVTDiagTelemetry()
     : m_enabled(true), m_login(0), m_active_date(""), m_active_file(""),
       m_handle(INVALID_HANDLE), m_last_throttle_key(""), m_last_throttle_ms(0),
       m_last_iso_sec(0), m_last_iso_ms(0) {}
                    ~CQVTDiagTelemetry() { Close(); }

   bool              Init(const long account_login, const bool enabled)
     {
      m_login = account_login;
      m_enabled = enabled;
      if(!m_enabled) return true;
      return EnsureOpen(TimeTradeServer());
     }

   void              Close()
     {
      if(m_handle != INVALID_HANDLE)
        {
         FileFlush(m_handle);
         FileClose(m_handle);
         m_handle = INVALID_HANDLE;
        }
     }

   bool              LogEvent(const string event_type,
                              const ENUM_VETO_STATE state,
                              const double balance,
                              const double equity,
                              const double daily_dd_pct,
                              const double total_dd_pct,
                              const uint retcode,
                              const ulong latency_ms,
                              const string details,
                              const string throttle_key = "",
                              const ulong throttle_ms = 0,
                              const datetime srv_time = 0)
     {
      ulong now_ms = GetTickCount64();
      if(throttle_ms > 0 && StringLen(throttle_key) > 0)
        {
         if(throttle_key == m_last_throttle_key && (now_ms - m_last_throttle_ms) < throttle_ms)
            return false;
         m_last_throttle_key = throttle_key;
         m_last_throttle_ms  = now_ms;
        }

      string st_str  = QVT_StateToString(state);
      string esc_ev  = QVT_EscapeJson(event_type);
      string esc_det = QVT_EscapeJson(details);

      PrintFormat("[VETO][%s][%s] Bal=%.2f Eq=%.2f DD=%.2f%%/%.2f%% rc=%u lat=%I64ums | %s",
                  esc_ev, st_str, balance, equity, daily_dd_pct, total_dd_pct,
                  retcode, latency_ms, esc_det);

      if(!m_enabled || !EnsureOpen(srv_time))
         return false;

      string json = StringFormat(
         "{\"ts_utc\":\"%s\",\"login\":%I64d,\"event\":\"%s\",\"state\":\"%s\","
         "\"bal\":%.2f,\"eq\":%.2f,\"daily_dd_pct\":%.4f,\"total_dd_pct\":%.4f,"
         "\"retcode\":%u,\"latency_ms\":%I64u,\"details\":\"%s\"}\r\n",
         UtcIsoMs(), m_login, esc_ev, st_str,
         balance, equity, daily_dd_pct, total_dd_pct,
         retcode, latency_ms, esc_det);

      FileWriteString(m_handle, json);
      FileFlush(m_handle);
      return true;
     }

   void              LogVetoThrottled(const string code,
                                      const QVT_FirewallSnap &snap,
                                      const string details)
     {
      LogEvent("VETO_BLOCK", snap.state, snap.balance, snap.equity,
               snap.daily_dd_pct, snap.total_dd_pct, 0, 0,
               code + ": " + details, code, 15000);
     }
  };

#endif // __QVT_DIAG_TELEMETRY_MQH__
//+------------------------------------------------------------------+
