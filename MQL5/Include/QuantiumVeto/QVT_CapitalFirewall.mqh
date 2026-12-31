//+------------------------------------------------------------------+
//|                                          QVT_CapitalFirewall.mqh |
//|                     QUANTIUM VETO v3.0 - Prop-Firm Risk Firewall |
//|                                    Copyright 2026, Borna/Quantium|
//+------------------------------------------------------------------+
#property strict

#ifndef __QVT_CAPITAL_FIREWALL_MQH__
#define __QVT_CAPITAL_FIREWALL_MQH__

#include "QVT_Types.mqh"

//+------------------------------------------------------------------+
//| Position-ID Aggregator (prevents partial-close double counting)  |
//+------------------------------------------------------------------+
struct QVT_PosAgg
  {
   long     pos_id;
   datetime last_time;
   double   net_pnl;
  };

//+------------------------------------------------------------------+
//| Prop-Firm Firewall, Dynamic Risk Step-Down, Consistency & Tilt   |
//+------------------------------------------------------------------+
class CQVTCapitalFirewall
  {
private:
   QVT_Config          m_cfg;
   ENUM_DD_MODE        m_eff_daily_mode;
   ENUM_TOTAL_DD_MODE  m_eff_total_mode;
   double              m_firm_daily_cap;
   double              m_firm_total_cap;
   double              m_eff_daily_cap;
   double              m_eff_total_cap;

   datetime            EffectiveClock(const datetime server_time) const
     {
      if(m_cfg.reset_tz_mode == RESET_UTC_OFFSET)
         return (datetime)((long)TimeGMT() + (long)m_cfg.reset_utc_offset_hrs * 3600);
      return server_time;
     }

   static bool         IsPositionStillOpen(const long pos_id)
     {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t == 0 || !PositionSelectByTicket(t)) continue;
         if(PositionGetInteger(POSITION_IDENTIFIER) == pos_id) return true;
        }
      return false;
     }

public:
                       CQVTCapitalFirewall()
     : m_eff_daily_mode(DD_HIGHER_OF_BAL_EQ), m_eff_total_mode(TOTAL_STATIC_INITIAL_BALANCE),
       m_firm_daily_cap(5.0), m_firm_total_cap(10.0), m_eff_daily_cap(4.6), m_eff_total_cap(9.6)
     {
      m_cfg.ResetDefaults();
     }

   // Pure preset + safety-cushion resolver (unit-testable)
   static void         ResolvePropPreset(const QVT_Config &cfg,
                                         ENUM_DD_MODE &out_d_mode,
                                         ENUM_TOTAL_DD_MODE &out_t_mode,
                                         double &out_firm_d,
                                         double &out_firm_t,
                                         double &out_eff_d,
                                         double &out_eff_t)
     {
      switch(cfg.prop_preset)
        {
         case PROP_5_10_STATIC:
            out_d_mode = DD_HIGHER_OF_BAL_EQ; out_t_mode = TOTAL_STATIC_INITIAL_BALANCE;
            out_firm_d = 5.0; out_firm_t = 10.0; break;
         case PROP_6_12_STATIC:
            out_d_mode = DD_HIGHER_OF_BAL_EQ; out_t_mode = TOTAL_STATIC_INITIAL_BALANCE;
            out_firm_d = 6.0; out_firm_t = 12.0; break;
         case PROP_4_8_STATIC:
            out_d_mode = DD_HIGHER_OF_BAL_EQ; out_t_mode = TOTAL_STATIC_INITIAL_BALANCE;
            out_firm_d = 4.0; out_firm_t = 8.0; break;
         case PROP_5_10_TRAILING:
            out_d_mode = DD_HIGHER_OF_BAL_EQ; out_t_mode = TOTAL_TRAILING_EQUITY_HWM;
            out_firm_d = 5.0; out_firm_t = 10.0; break;
         default:
            out_d_mode = cfg.daily_mode; out_t_mode = cfg.total_mode;
            out_firm_d = MathMax(0.1, cfg.daily_dd_limit_pct);
            out_firm_t = MathMax(0.1, cfg.total_dd_limit_pct); break;
        }
      double c = MathMax(0.0, cfg.safety_cushion_pct);
      out_eff_d = MathMax(0.1, out_firm_d - c);
      out_eff_t = MathMax(0.1, out_firm_t - c);
     }

   // Pure Dynamic Risk Step-Down resolver (100% -> 50% -> 25%)
   static double       ComputeDynamicRiskTier(const bool enabled,
                                              const double worst_dd_pct,
                                              const double tier2_dd_pct,
                                              const double tier3_dd_pct,
                                              int &out_tier_pct)
     {
      out_tier_pct = 100;
      if(!enabled) return 1.00;
      if(tier3_dd_pct > QVT_EPSILON && worst_dd_pct >= tier3_dd_pct - QVT_EPSILON)
        {
         out_tier_pct = 25;
         return 0.25;
        }
      if(tier2_dd_pct > QVT_EPSILON && worst_dd_pct >= tier2_dd_pct - QVT_EPSILON)
        {
         out_tier_pct = 50;
         return 0.50;
        }
      return 1.00;
     }

   // Pure chronological loss-streak counter
   static void         ComputeTiltStatsFromPnls(const double &pnls[], const int count,
                                                int &out_daily_trades, int &out_consec_losses)
     {
      out_daily_trades  = MathMax(0, count);
      out_consec_losses = 0;
      for(int i = count - 1; i >= 0; i--)
        {
         if(pnls[i] < -QVT_EPSILON) out_consec_losses++;
         else if(pnls[i] > QVT_EPSILON) break;
        }
     }

   // Pure DEAL_POSITION_ID grouper (no partial-close double counting)
   static void         ComputeTiltStatsFromDeals(const long &pos_ids[],
                                                 const datetime &exit_times[],
                                                 const double &pnls[],
                                                 const int count,
                                                 int &out_daily_trades,
                                                 int &out_consec_losses)
     {
      out_daily_trades  = 0;
      out_consec_losses = 0;
      if(count <= 0) return;

      QVT_PosAgg groups[];
      int g_cnt = 0;
      for(int i = 0; i < count; i++)
        {
         int found = -1;
         for(int g = 0; g < g_cnt; g++)
           {
            if(groups[g].pos_id == pos_ids[i]) { found = g; break; }
           }
         if(found >= 0)
           {
            groups[found].net_pnl += pnls[i];
            if(exit_times[i] > groups[found].last_time)
               groups[found].last_time = exit_times[i];
           }
         else
           {
            ArrayResize(groups, g_cnt + 1);
            groups[g_cnt].pos_id    = pos_ids[i];
            groups[g_cnt].last_time = exit_times[i];
            groups[g_cnt].net_pnl   = pnls[i];
            g_cnt++;
           }
        }

      for(int i = 1; i < g_cnt; i++)
        {
         QVT_PosAgg key = groups[i];
         int j = i - 1;
         while(j >= 0 && groups[j].last_time > key.last_time)
           {
            groups[j + 1] = groups[j];
            j--;
           }
         groups[j + 1] = key;
        }

      double grouped_pnls[];
      ArrayResize(grouped_pnls, g_cnt);
      for(int g = 0; g < g_cnt; g++) grouped_pnls[g] = groups[g].net_pnl;
      ComputeTiltStatsFromPnls(grouped_pnls, g_cnt, out_daily_trades, out_consec_losses);
     }

   void                Init(const QVT_Config &cfg)
     {
      m_cfg = cfg;
      ResolvePropPreset(m_cfg, m_eff_daily_mode, m_eff_total_mode,
                        m_firm_daily_cap, m_firm_total_cap, m_eff_daily_cap, m_eff_total_cap);
     }

   double              GetEffectiveDailyCapPct() const { return m_eff_daily_cap; }
   double              GetEffectiveTotalCapPct() const { return m_eff_total_cap; }

   datetime            ComputeDayKey(const datetime server_time) const
     {
      datetime clk = EffectiveClock(server_time);
      long shift = (long)MathMax(0, MathMin(23, m_cfg.reset_hour)) * 3600 +
                   (long)MathMax(0, MathMin(59, m_cfg.reset_minute)) * 60;
      long shifted = (long)clk - shift;
      if(shifted < 0) shifted = 0;
      return (datetime)(shifted - (shifted % 86400));
     }

   datetime            ComputeDailyStartTime(const datetime server_time) const
     {
      datetime clk = EffectiveClock(server_time);
      long shift = (long)MathMax(0, MathMin(23, m_cfg.reset_hour)) * 3600 +
                   (long)MathMax(0, MathMin(59, m_cfg.reset_minute)) * 60;
      long shifted = (long)clk - shift;
      if(shifted < 0) return server_time;
      long start_clk = (shifted - (shifted % 86400)) + shift;
      return (datetime)((long)server_time + (start_clk - (long)clk));
     }

   int                 SecondsToNextReset(const datetime server_time) const
     {
      datetime clk = EffectiveClock(server_time);
      long shift = (long)MathMax(0, MathMin(23, m_cfg.reset_hour)) * 3600 +
                   (long)MathMax(0, MathMin(59, m_cfg.reset_minute)) * 60;
      long shifted = (long)clk - shift;
      if(shifted < 0) return 0;
      return (int)(86400 - (shifted % 86400));
     }

   bool                IsFridayFlattenDue(const datetime server_time) const
     {
      if(!m_cfg.friday_flatten_enable) return false;
      datetime clk = EffectiveClock(server_time);
      MqlDateTime mdt;
      TimeToStruct(clk, mdt);
      if(mdt.day_of_week != 5) return false; // Friday only
      int cur_min = mdt.hour * 60 + mdt.min;
      int tgt_min = MathMax(0, MathMin(23, m_cfg.friday_flatten_hour)) * 60 +
                    MathMax(0, MathMin(59, m_cfg.friday_flatten_min));
      return (cur_min >= tgt_min);
     }

   bool                MatchesScope(const string sym, const long magic) const
     {
      if(m_cfg.enforce_scope == SCOPE_ACCOUNT_WIDE)  return true;
      if(m_cfg.enforce_scope == SCOPE_MAGIC_FILTER)  return (magic == m_cfg.filter_magic);
      if(m_cfg.enforce_scope == SCOPE_SYMBOL_FILTER) return (sym == _Symbol);
      return true;
     }

   void                EvaluateHistoryTiltStats(const datetime since_time,
                                                int &out_daily_trades,
                                                int &out_consec_losses) const
     {
      out_daily_trades  = 0;
      out_consec_losses = 0;
      datetime now_t = MathMax(TimeCurrent(), TimeTradeServer());
      if(since_time <= 0 || since_time > now_t) return;
      if(!HistorySelect(since_time, now_t)) return;

      long pos_ids[]; datetime exit_times[]; double pnls[];
      int kept = 0, total = HistoryDealsTotal();
      for(int i = 0; i < total; i++)
        {
         ulong ticket = HistoryDealGetTicket(i);
         if(ticket == 0) continue;
         long entry = HistoryDealGetInteger(ticket, DEAL_ENTRY);
         if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY && entry != DEAL_ENTRY_INOUT) continue;
         long dtype = HistoryDealGetInteger(ticket, DEAL_TYPE);
         if(dtype != DEAL_TYPE_BUY && dtype != DEAL_TYPE_SELL) continue; // Skip balance/credit ops
         if(!MatchesScope(HistoryDealGetString(ticket, DEAL_SYMBOL),
                          HistoryDealGetInteger(ticket, DEAL_MAGIC))) continue;
         long pos_id = HistoryDealGetInteger(ticket, DEAL_POSITION_ID);
         if(pos_id <= 0 || IsPositionStillOpen(pos_id)) continue;

         double net = HistoryDealGetDouble(ticket, DEAL_PROFIT) +
                      HistoryDealGetDouble(ticket, DEAL_COMMISSION) +
                      HistoryDealGetDouble(ticket, DEAL_SWAP) +
                      HistoryDealGetDouble(ticket, DEAL_FEE);
         ArrayResize(pos_ids, kept + 1);
         ArrayResize(exit_times, kept + 1);
         ArrayResize(pnls, kept + 1);
         pos_ids[kept]    = pos_id;
         exit_times[kept] = (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
         pnls[kept]       = net;
         kept++;
        }
      ComputeTiltStatsFromDeals(pos_ids, exit_times, pnls, kept, out_daily_trades, out_consec_losses);
     }

   // Pure drawdown evaluation (unit-testable)
   void                EvaluateDrawdownMath(const QVT_StateData &state,
                                            const double balance,
                                            const double equity,
                                            QVT_FirewallSnap &snap) const
     {
      snap.balance                 = balance;
      snap.equity                  = equity;
      snap.firm_daily_cap_pct      = m_firm_daily_cap;
      snap.effective_daily_cap_pct = m_eff_daily_cap;
      snap.firm_total_cap_pct      = m_firm_total_cap;
      snap.effective_total_cap_pct = m_eff_total_cap;

      if(!MathIsValidNumber(balance) || !MathIsValidNumber(equity) ||
         balance <= QVT_EPSILON || equity <= QVT_EPSILON ||
         state.initial_balance <= QVT_EPSILON ||
         (state.daily_start_balance <= QVT_EPSILON && state.daily_start_equity <= QVT_EPSILON))
        {
         snap.state             = VETO_STATE_STANDBY;
         snap.daily_breached    = false;
         snap.total_breached    = false;
         snap.profit_lock_hit   = false;
         snap.tilt_triggered    = false;
         snap.max_trades_hit    = false;
         snap.soft_warning      = false;
         snap.risk_tier_mult    = 1.0;
         snap.risk_tier_pct     = 100;
         return;
        }

      switch(m_eff_daily_mode)
        {
         case DD_HIGHER_OF_BAL_EQ:      snap.daily_base = MathMax(state.daily_start_balance, state.daily_start_equity); break;
         case DD_EQUITY_ONLY:           snap.daily_base = state.daily_start_equity; break;
         case DD_BALANCE_ONLY:          snap.daily_base = state.daily_start_balance; break;
         case DD_TRAILING_INTRADAY_HWM: snap.daily_base = MathMax(state.intraday_equity_hwm, equity); break;
         default:                       snap.daily_base = MathMax(state.daily_start_balance, state.daily_start_equity); break;
        }

      if(state.daily_start_balance > QVT_EPSILON)
        {
         snap.daily_pnl_usd    = equity - state.daily_start_balance;
         snap.daily_profit_pct = (snap.daily_pnl_usd / state.daily_start_balance) * 100.0;
        }

      if(snap.daily_base > QVT_EPSILON)
        {
         double dd_usd         = MathMax(0.0, snap.daily_base - equity);
         snap.daily_dd_pct     = (dd_usd / snap.daily_base) * 100.0;
         double d_floor        = snap.daily_base * (1.0 - m_eff_daily_cap / 100.0);
         snap.daily_buffer_usd = MathMax(0.0, equity - d_floor);
         snap.daily_progress   = (m_eff_daily_cap > QVT_EPSILON)
                                 ? MathMin(1.0, MathMax(0.0, snap.daily_dd_pct / m_eff_daily_cap)) : 0.0;
        }

      double init_bal = (state.initial_balance > QVT_EPSILON) ? state.initial_balance : balance;
      if(m_eff_total_mode == TOTAL_STATIC_INITIAL_BALANCE)
        {
         snap.total_base       = init_bal;
         snap.total_floor_eq   = init_bal * (1.0 - m_eff_total_cap / 100.0);
         double t_dd_usd       = MathMax(0.0, snap.total_base - equity);
         snap.total_dd_pct     = (t_dd_usd / snap.total_base) * 100.0;
         snap.total_buffer_usd = MathMax(0.0, equity - snap.total_floor_eq);
         snap.total_progress   = (m_eff_total_cap > QVT_EPSILON)
                                 ? MathMin(1.0, MathMax(0.0, snap.total_dd_pct / m_eff_total_cap)) : 0.0;
        }
      else
        {
         double hwm = (m_eff_total_mode == TOTAL_TRAILING_EQUITY_HWM)
                      ? MathMax(state.all_time_equity_hwm, MathMax(init_bal, equity))
                      : MathMax(state.all_time_balance_hwm, MathMax(init_bal, balance));
         double raw_floor      = hwm * (1.0 - m_eff_total_cap / 100.0);
         snap.total_base       = hwm;
         snap.total_floor_eq   = (m_cfg.lock_trailing_at_initial && raw_floor > init_bal) ? init_bal : raw_floor;
         snap.total_dd_pct     = (MathMax(0.0, hwm - equity) / hwm) * 100.0;
         snap.total_buffer_usd = MathMax(0.0, equity - snap.total_floor_eq);
         double band = hwm - snap.total_floor_eq;
         snap.total_progress   = (band > QVT_EPSILON)
                                 ? MathMin(1.0, MathMax(0.0, (hwm - equity) / band))
                                 : ((equity <= snap.total_floor_eq) ? 1.0 : 0.0);
        }

      // Dynamic Risk Step-Down evaluated against worst of Daily DD or Total DD
      double worst_dd = MathMax(snap.daily_dd_pct, snap.total_dd_pct);
      snap.risk_tier_mult = ComputeDynamicRiskTier(m_cfg.enable_dynamic_risk, worst_dd,
                                                   m_cfg.tier2_dd_pct, m_cfg.tier3_dd_pct,
                                                   snap.risk_tier_pct);

      snap.daily_breached     = (m_eff_daily_cap > QVT_EPSILON && snap.daily_dd_pct >= m_eff_daily_cap - QVT_EPSILON);
      snap.total_breached     = (m_eff_total_cap > QVT_EPSILON && equity <= snap.total_floor_eq + QVT_EPSILON);
      snap.profit_lock_hit    = (m_cfg.daily_profit_lock_pct > QVT_EPSILON && snap.daily_profit_pct >= m_cfg.daily_profit_lock_pct - QVT_EPSILON);
      snap.daily_trades_count = state.daily_trades_count;
      snap.consec_losses      = state.consec_losses;
      snap.tilt_triggered     = (m_cfg.max_consec_losses > 0 && state.consec_losses >= m_cfg.max_consec_losses);
      snap.max_trades_hit     = (m_cfg.max_daily_trades > 0 && state.daily_trades_count >= m_cfg.max_daily_trades);

      double warn_r = MathMax(0.1, MathMin(0.99, m_cfg.soft_warn_ratio_pct / 100.0));
      snap.soft_warning = (snap.daily_progress >= warn_r || snap.total_progress >= warn_r || snap.risk_tier_pct < 100);

      if(QVT_IsLocked(state.lock_state)) snap.state = state.lock_state;
      else if(snap.soft_warning)         snap.state = VETO_STATE_WARNING;
      else                               snap.state = VETO_STATE_ARMED;
     }

   void                Evaluate(const QVT_StateData &state,
                                const datetime server_time,
                                const double balance,
                                const double equity,
                                QVT_FirewallSnap &snap) const
     {
      snap.Reset();
      EvaluateDrawdownMath(state, balance, equity, snap);
      snap.reset_countdown_sec = SecondsToNextReset(server_time);
      snap.friday_flatten_hit  = IsFridayFlattenDue(server_time);

      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t == 0 || !PositionSelectByTicket(t)) continue;
         if(MatchesScope(PositionGetString(POSITION_SYMBOL), PositionGetInteger(POSITION_MAGIC)))
            snap.open_positions++;
        }
      for(int i = OrdersTotal() - 1; i >= 0; i--)
        {
         ulong t = OrderGetTicket(i);
         if(t == 0 || !OrderSelect(t)) continue;
         if(MatchesScope(OrderGetString(ORDER_SYMBOL), OrderGetInteger(ORDER_MAGIC)))
            snap.pending_orders++;
        }
     }
  };

#endif // __QVT_CAPITAL_FIREWALL_MQH__
//+------------------------------------------------------------------+
