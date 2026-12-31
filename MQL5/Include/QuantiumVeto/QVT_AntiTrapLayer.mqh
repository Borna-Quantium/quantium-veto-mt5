//+------------------------------------------------------------------+
//|                                            QVT_AntiTrapLayer.mqh |
//|                     QUANTIUM VETO v3.0 - Prop-Firm Risk Firewall |
//|                                    Copyright 2026, Borna/Quantium|
//+------------------------------------------------------------------+
#property strict

#ifndef __QVT_ANTI_TRAP_LAYER_MQH__
#define __QVT_ANTI_TRAP_LAYER_MQH__

#include "QVT_Types.mqh"

struct QVT_NewsItem
  {
   datetime time;
   string   currency;
   string   title;
  };

//+------------------------------------------------------------------+
//| Live Market Shield: Spread + Prop News Window + Rollover Guard   |
//+------------------------------------------------------------------+
class CQVTAntiTrapLayer
  {
private:
   QVT_Config        m_cfg;
   string            m_currencies[];
   bool              m_is_tester;
   QVT_NewsItem      m_news[];
   datetime          m_last_news_refresh;

   datetime          EffectiveClock(const datetime server_time) const
     {
      if(m_cfg.reset_tz_mode == RESET_UTC_OFFSET)
         return (datetime)((long)TimeGMT() + (long)m_cfg.reset_utc_offset_hrs * 3600);
      return server_time;
     }

   bool              IsInRollover(const datetime server_now) const
     {
      if(!m_cfg.block_rollover_window) return false;
      MqlDateTime mdt;
      TimeToStruct(EffectiveClock(server_now), mdt);
      int cur = mdt.hour * 100 + mdt.min;
      int s   = m_cfg.rollover_start_hm;
      int e   = m_cfg.rollover_end_hm;
      if(s <= e) return (cur >= s && cur <= e);
      return (cur >= s || cur <= e);
     }

   void              RefreshCalendar(const datetime server_now)
     {
      if(m_is_tester || !m_cfg.enable_news_filter) return;
      if(m_last_news_refresh > 0 && MathAbs((long)server_now - (long)m_last_news_refresh) < 60) return;

      m_last_news_refresh = server_now;
      ArrayResize(m_news, 0);
      int n_cur = ArraySize(m_currencies);
      if(n_cur == 0) return;

      datetime from_dt = server_now - (datetime)((long)m_cfg.news_after_min * 60 + 60);
      datetime to_dt   = server_now + 86400;
      int saved = 0;

      for(int c = 0; c < n_cur; c++)
        {
         MqlCalendarValue vals[];
         int cnt = CalendarValueHistory(vals, from_dt, to_dt, NULL, m_currencies[c]);
         if(cnt <= 0) continue;
         for(int i = 0; i < cnt; i++)
           {
            MqlCalendarEvent ev; ZeroMemory(ev);
            if(!CalendarEventById(vals[i].event_id, ev)) continue;
            bool ok = (ev.importance == CALENDAR_IMPORTANCE_HIGH) ||
                      (m_cfg.news_impact == NEWS_IMPACT_HIGH_MEDIUM &&
                       ev.importance == CALENDAR_IMPORTANCE_MODERATE);
            if(!ok) continue;

            MqlCalendarCountry ctry; ZeroMemory(ctry);
            string cur_lbl = m_currencies[c];
            if(CalendarCountryById(ev.country_id, ctry) && StringLen(ctry.currency) > 0)
               cur_lbl = ctry.currency;

            ArrayResize(m_news, saved + 1);
            m_news[saved].time     = vals[i].time;
            m_news[saved].currency = cur_lbl;
            m_news[saved].title    = ev.name;
            saved++;
           }
        }
     }

   string            FormatShort(const long sec_in) const
     {
      long s = MathMax((long)0, sec_in);
      long h = s / 3600, m = (s % 3600) / 60;
      if(h > 0) return StringFormat("%I64dh%02I64dm", h, m);
      return StringFormat("%I64dm", MathMax((long)1, m));
     }

public:
                     CQVTAntiTrapLayer() : m_is_tester(false), m_last_news_refresh(0)
     {
      m_cfg.ResetDefaults();
     }

   void              Init(const QVT_Config &cfg)
     {
      m_cfg = cfg;
      m_is_tester = (MQLInfoInteger(MQL_TESTER) != 0 || MQLInfoInteger(MQL_OPTIMIZATION) != 0);
      m_last_news_refresh = 0;
      QVT_SplitCsv(cfg.news_currencies_csv, m_currencies, true);
     }

   void              Evaluate(const string sym, const datetime server_now, QVT_TrapSnap &snap)
     {
      snap.Reset();
      snap.news_tester_mode = m_is_tester;

      long sp = SymbolInfoInteger(sym, SYMBOL_SPREAD);
      snap.spread_pts     = (sp >= 0) ? (int)sp : 0;
      snap.spread_blocked = (m_cfg.max_spread_points > 0 && snap.spread_pts > m_cfg.max_spread_points);
      snap.rollover_active = IsInRollover(server_now);

      if(!m_cfg.enable_news_filter)
         snap.news_label = "OFF";
      else if(m_is_tester)
         snap.news_label = "SIM";
      else
        {
         RefreshCalendar(server_now);
         long b_sec = (long)MathMax(0, m_cfg.news_before_min) * 60;
         long a_sec = (long)MathMax(0, m_cfg.news_after_min) * 60;
         long best_d = -1;
         string best_c = "";
         int n = ArraySize(m_news);
         for(int i = 0; i < n; i++)
           {
            long d = (long)m_news[i].time - (long)server_now;
            if(d >= -a_sec && d <= b_sec)
              {
               snap.news_active = true;
               snap.news_label  = "LIVE " + m_news[i].currency;
               break;
              }
            if(d > b_sec && (best_d < 0 || d < best_d)) { best_d = d; best_c = m_news[i].currency; }
           }
         if(!snap.news_active)
            snap.news_label = (best_d > 0) ? StringFormat("%s %s", best_c, FormatShort(best_d)) : "CLEAR";
        }

      if(snap.spread_blocked)
         snap.block_note = StringFormat("Spread %d > %d pts", snap.spread_pts, m_cfg.max_spread_points);
      else if(snap.news_active)
         snap.block_note = "News window (" + snap.news_label + ")";
      else if(snap.rollover_active)
         snap.block_note = "Rollover thin-book window";
     }
  };

#endif // __QVT_ANTI_TRAP_LAYER_MQH__
//+------------------------------------------------------------------+
