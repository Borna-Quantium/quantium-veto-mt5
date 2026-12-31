//+------------------------------------------------------------------+
//|                                          QVT_ExecutionEngine.mqh |
//|                     QUANTIUM VETO v3.0 - Prop-Firm Risk Firewall |
//|                                    Copyright 2026, Borna/Quantium|
//+------------------------------------------------------------------+
#property strict

#ifndef __QVT_EXECUTION_ENGINE_MQH__
#define __QVT_EXECUTION_ENGINE_MQH__

#include "QVT_Types.mqh"
#include "QVT_RiskMath.mqh"

//+------------------------------------------------------------------+
//| Atomic Kill Switch, Gated 1-Click Router & Trade Manager         |
//|  - Dynamic SYMBOL_FILLING_MODE (FOK -> IOC -> RETURN)            |
//|  - Strict _Digits + STOPS_LEVEL / FREEZE_LEVEL compliance        |
//|  - AUTO-BE, PARTIAL-1R (tagged once per pos), SL-GUARD           |
//+------------------------------------------------------------------+
class CQVTExecutionEngine
  {
private:
   QVT_Config        m_cfg;

   bool              IsTransient(const uint rc) const
     {
      return (rc == TRADE_RETCODE_REQUOTE || rc == TRADE_RETCODE_REJECT ||
              rc == TRADE_RETCODE_TIMEOUT || rc == TRADE_RETCODE_PRICE_CHANGED ||
              rc == TRADE_RETCODE_PRICE_OFF || rc == TRADE_RETCODE_TOO_MANY_REQUESTS ||
              rc == TRADE_RETCODE_CONNECTION || rc == TRADE_RETCODE_LOCKED);
     }

   bool              MatchesScope(const string sym, const long magic) const
     {
      if(m_cfg.enforce_scope == SCOPE_ACCOUNT_WIDE)  return true;
      if(m_cfg.enforce_scope == SCOPE_MAGIC_FILTER)  return (magic == m_cfg.filter_magic);
      if(m_cfg.enforce_scope == SCOPE_SYMBOL_FILTER) return (sym == _Symbol);
      return true;
     }

   double            MinStopBufferPrice(const string sym) const
     {
      double pt = SymbolInfoDouble(sym, SYMBOL_POINT);
      long lv   = MathMax(SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL),
                          SymbolInfoInteger(sym, SYMBOL_TRADE_FREEZE_LEVEL));
      return (double)(MathMax((long)0, lv) + 2) * pt;
     }

   string            PartialTagKey(const long pos_id) const
     {
      return StringFormat("QVT_P1R_%I64d", pos_id);
     }

   bool              CancelOrderTicket(const ulong ticket, uint &out_rc) const
     {
      out_rc = 0;
      if(!OrderSelect(ticket)) { out_rc = TRADE_RETCODE_DONE; return true; }
      MqlTradeRequest req; MqlTradeResult res;
      ZeroMemory(req); ZeroMemory(res);
      req.action  = TRADE_ACTION_REMOVE;
      req.order   = ticket;
      req.symbol  = OrderGetString(ORDER_SYMBOL);
      req.comment = "QVT_CANCEL";
      bool sent = OrderSend(req, res);
      out_rc = res.retcode;
      return (sent && (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_PLACED)) || !OrderSelect(ticket);
     }

   bool              ClosePositionVolume(const ulong ticket, const double vol_close, const string cmt, uint &out_rc) const
     {
      out_rc = 0;
      if(!PositionSelectByTicket(ticket)) { out_rc = TRADE_RETCODE_POSITION_CLOSED; return true; }
      string sym = PositionGetString(POSITION_SYMBOL);
      int digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
      long ptype = PositionGetInteger(POSITION_TYPE);
      MqlTick tick; ZeroMemory(tick);
      if(!SymbolInfoTick(sym, tick)) { out_rc = TRADE_RETCODE_PRICE_OFF; return false; }
      double px = NormalizeDouble((ptype == POSITION_TYPE_BUY) ? tick.bid : tick.ask, digits);
      if(px <= QVT_EPSILON) { out_rc = TRADE_RETCODE_INVALID_PRICE; return false; }

      double vmax  = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
      double vsend = (vmax > QVT_EPSILON && vol_close > vmax) ? vmax : vol_close;

      MqlTradeRequest req; MqlTradeResult res;
      ZeroMemory(req); ZeroMemory(res);
      req.action       = TRADE_ACTION_DEAL;
      req.position     = ticket;
      req.symbol       = sym;
      req.volume       = vsend;
      req.type         = (ptype == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
      req.price        = px;
      req.deviation    = (ulong)MathMax(0, m_cfg.close_deviation_pts);
      req.type_filling = DetectFillingMode(sym);
      req.type_time    = ORDER_TIME_GTC;
      req.comment      = cmt;

      bool sent = OrderSend(req, res);
      out_rc = res.retcode;
      return (sent && (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_DONE_PARTIAL ||
                       res.retcode == TRADE_RETCODE_PLACED || res.retcode == TRADE_RETCODE_POSITION_CLOSED));
     }

   bool              ModifyPositionSL(const ulong ticket, const string sym,
                                      const double new_sl, const double cur_tp, uint &out_rc) const
     {
      out_rc = 0;
      int digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
      double nsl = NormalizeDouble(new_sl, digits);
      double ntp = (cur_tp > QVT_EPSILON) ? NormalizeDouble(cur_tp, digits) : 0.0;
      if(nsl <= QVT_EPSILON) { out_rc = TRADE_RETCODE_INVALID_STOPS; return false; }

      MqlTradeRequest req; MqlTradeResult res;
      ZeroMemory(req); ZeroMemory(res);
      req.action   = TRADE_ACTION_SLTP;
      req.position = ticket;
      req.symbol   = sym;
      req.sl       = nsl;
      req.tp       = ntp;
      bool sent = OrderSend(req, res);
      out_rc = res.retcode;
      return (sent && (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_NO_CHANGES));
     }

public:
                     CQVTExecutionEngine() { m_cfg.ResetDefaults(); }
   void              Init(const QVT_Config &cfg) { m_cfg = cfg; }

   static bool       IsAlgoTradingAllowed()
     {
      if(MQLInfoInteger(MQL_TESTER) != 0) return true;
      return (TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) != 0 &&
              MQLInfoInteger(MQL_TRADE_ALLOWED) != 0);
     }

   static ENUM_ORDER_TYPE_FILLING ResolveFillingModeFromFlags(const long fill_flags)
     {
      if((fill_flags & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK) return ORDER_FILLING_FOK;
      if((fill_flags & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC) return ORDER_FILLING_IOC;
      return ORDER_FILLING_RETURN;
     }

   // Pending orders on most ECN/Exchange brokers require ORDER_FILLING_RETURN.
   static ENUM_ORDER_TYPE_FILLING ResolvePendingFillingModeFromFlags(const long fill_flags, const long exe_mode)
     {
      if(exe_mode == SYMBOL_TRADE_EXECUTION_EXCHANGE || exe_mode == SYMBOL_TRADE_EXECUTION_MARKET)
         return ORDER_FILLING_RETURN;
      if((fill_flags & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC) return ORDER_FILLING_IOC;
      if((fill_flags & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK) return ORDER_FILLING_FOK;
      return ORDER_FILLING_RETURN;
     }

   ENUM_ORDER_TYPE_FILLING DetectFillingMode(const string sym) const
     {
      return ResolveFillingModeFromFlags(SymbolInfoInteger(sym, SYMBOL_FILLING_MODE));
     }

   ENUM_ORDER_TYPE_FILLING DetectPendingFillingMode(const string sym) const
     {
      return ResolvePendingFillingModeFromFlags(SymbolInfoInteger(sym, SYMBOL_FILLING_MODE),
                                                SymbolInfoInteger(sym, SYMBOL_TRADE_EXEMODE));
     }

   // Pure BE target check (unit-testable)
   static bool       ComputeAutoBETarget(const bool is_buy, const double open_px, const double cur_sl,
                                         const double bid, const double ask, const double pt,
                                         const int trig_pts, const int plus_pts, const double min_stop,
                                         double &out_sl)
     {
      out_sl = 0.0;
      if(trig_pts <= 0 || pt <= QVT_EPSILON) return false;
      double td = (double)trig_pts * pt;
      double pd = (double)MathMax(0, plus_pts) * pt;
      if(is_buy)
        {
         if((bid - open_px) < td - QVT_EPSILON) return false;
         double tgt = open_px + pd;
         if(cur_sl > QVT_EPSILON && cur_sl >= tgt - pt * 0.5) return false;
         if((bid - tgt) <= min_stop) return false;
         out_sl = tgt; return true;
        }
      else
        {
         if((open_px - ask) < td - QVT_EPSILON) return false;
         double tgt = open_px - pd;
         if(cur_sl > QVT_EPSILON && cur_sl <= tgt + pt * 0.5) return false;
         if((tgt - ask) <= min_stop) return false;
         out_sl = tgt; return true;
        }
     }

   int               CountScopedExposure() const
     {
      int cnt = 0;
      for(int i = OrdersTotal() - 1; i >= 0; i--)
        {
         ulong t = OrderGetTicket(i);
         if(t == 0 || !OrderSelect(t)) continue;
         if(MatchesScope(OrderGetString(ORDER_SYMBOL), OrderGetInteger(ORDER_MAGIC))) cnt++;
        }
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t == 0 || !PositionSelectByTicket(t)) continue;
         if(MatchesScope(PositionGetString(POSITION_SYMBOL), PositionGetInteger(POSITION_MAGIC))) cnt++;
        }
      return cnt;
     }

   // Atomic Kill Switch: Pending orders first, then open positions backwards
   bool              ExecuteTeardown(QVT_KillReport &rep) const
     {
      rep.Reset();
      if(!IsAlgoTradingAllowed()) return false;
      ulong t0 = GetTickCount64();

      for(int i = OrdersTotal() - 1; i >= 0; i--)
        {
         ulong t = OrderGetTicket(i);
         if(t != 0 && OrderSelect(t) && MatchesScope(OrderGetString(ORDER_SYMBOL), OrderGetInteger(ORDER_MAGIC)))
            rep.orders_found++;
        }
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t != 0 && PositionSelectByTicket(t) && MatchesScope(PositionGetString(POSITION_SYMBOL), PositionGetInteger(POSITION_MAGIC)))
            rep.positions_found++;
        }
      if(rep.orders_found == 0 && rep.positions_found == 0)
        {
         rep.latency_ms = GetTickCount64() - t0;
         return true;
        }

      bool is_tester = (MQLInfoInteger(MQL_TESTER) != 0);
      int max_tries = MathMax(1, m_cfg.close_max_retries);

      for(int attempt = 1; attempt <= max_tries; attempt++)
        {
         rep.attempts = attempt;
         int rem_o = 0, rem_p = 0;
         bool transient = false;

         for(int i = OrdersTotal() - 1; i >= 0; i--)
           {
            ulong t = OrderGetTicket(i);
            if(t == 0 || !OrderSelect(t) || !MatchesScope(OrderGetString(ORDER_SYMBOL), OrderGetInteger(ORDER_MAGIC))) continue;
            uint rc = 0;
            bool ok = CancelOrderTicket(t, rc);
            rep.last_retcode = rc;
            if(ok) rep.orders_cancelled++; else { rem_o++; if(IsTransient(rc)) transient = true; }
            if(StringLen(rep.ticket_log) < 200) rep.ticket_log += StringFormat("O#%I64u:%u ", t, rc);
           }
         for(int i = PositionsTotal() - 1; i >= 0; i--)
           {
            ulong t = PositionGetTicket(i);
            if(t == 0 || !PositionSelectByTicket(t) || !MatchesScope(PositionGetString(POSITION_SYMBOL), PositionGetInteger(POSITION_MAGIC))) continue;
            double vol = PositionGetDouble(POSITION_VOLUME);
            uint rc = 0;
            bool ok = ClosePositionVolume(t, vol, "QVT_KILL", rc);
            rep.last_retcode = rc;
            if(ok && !PositionSelectByTicket(t)) rep.positions_closed++;
            else { rem_p++; if(IsTransient(rc)) transient = true; }
            if(StringLen(rep.ticket_log) < 200) rep.ticket_log += StringFormat("P#%I64u:%u ", t, rc);
           }

         rep.orders_failed = rem_o; rep.positions_failed = rem_p;
         if(rem_o == 0 && rem_p == 0) break;
         if(attempt < max_tries && !is_tester) Sleep(transient ? (100 * attempt) : 50);
        }

      rep.latency_ms = GetTickCount64() - t0;
      return (rep.orders_failed == 0 && rep.positions_failed == 0);
     }

   // Gated 1-Click Market Order Execution (BUY or SELL)
   bool              SendMarketOrder(const string sym, const bool is_buy, const double lots,
                                     const double sl_points, const double tp_points,
                                     uint &out_rc, ulong &out_latency_ms, string &out_note) const
     {
      out_rc = 0; out_latency_ms = 0; out_note = "";
      if(!IsAlgoTradingAllowed()) { out_note = "Algo Trading is OFF"; return false; }

      MqlTick tick; ZeroMemory(tick);
      if(!SymbolInfoTick(sym, tick) || tick.ask <= QVT_EPSILON || tick.bid <= QVT_EPSILON)
        { out_note = "No live quote"; return false; }

      int digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
      double pt  = SymbolInfoDouble(sym, SYMBOL_POINT);
      double px  = NormalizeDouble(is_buy ? tick.ask : tick.bid, digits);
      double min_d = MinStopBufferPrice(sym);
      double sl_d  = MathMax(sl_points * pt, min_d);
      double sl_px = NormalizeDouble(is_buy ? (px - sl_d) : (px + sl_d), digits);
      double tp_px = 0.0;
      if(tp_points > QVT_EPSILON)
        {
         double tp_d = MathMax(tp_points * pt, min_d);
         tp_px = NormalizeDouble(is_buy ? (px + tp_d) : (px - tp_d), digits);
        }

      ulong t0 = GetTickCount64();
      MqlTradeRequest req; MqlTradeResult res;
      ZeroMemory(req); ZeroMemory(res);
      req.action       = TRADE_ACTION_DEAL;
      req.symbol       = sym;
      req.volume       = lots;
      req.type         = is_buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      req.price        = px;
      req.sl           = sl_px;
      req.tp           = tp_px;
      req.deviation    = (ulong)MathMax(0, m_cfg.close_deviation_pts);
      req.type_filling = DetectFillingMode(sym);
      req.type_time    = ORDER_TIME_GTC;
      req.comment      = "QVT_1CLICK";

      bool sent = OrderSend(req, res);
      out_latency_ms = GetTickCount64() - t0;
      out_rc = res.retcode;
      if(sent && (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_PLACED))
        {
         out_note = StringFormat("FILLED: %s %.2f @ %s", is_buy ? "BUY" : "SELL",
                                 lots, DoubleToString(res.price > 0 ? res.price : px, digits));
         return true;
        }
      out_note = StringFormat("Rejected rc=%u", res.retcode);
      return false;
     }

   // Gated Pending Order Execution (BUY_LIMIT, BUY_STOP, SELL_LIMIT, SELL_STOP)
   bool              SendPendingOrder(const string sym, const ENUM_ENTRY_KIND kind,
                                      const double lots, const double entry_px,
                                      const double sl_px, const double tp_px,
                                      uint &out_rc, ulong &out_latency_ms, string &out_note) const
     {
      out_rc = 0; out_latency_ms = 0; out_note = "";
      if(!IsAlgoTradingAllowed()) { out_note = "ALGO OFF: Enable Algo Trading"; return false; }

      ENUM_ORDER_TYPE otype = ORDER_TYPE_BUY_LIMIT;
      switch(kind)
        {
         case ENTRY_BUY_LIMIT:  otype = ORDER_TYPE_BUY_LIMIT;  break;
         case ENTRY_BUY_STOP:   otype = ORDER_TYPE_BUY_STOP;   break;
         case ENTRY_SELL_LIMIT: otype = ORDER_TYPE_SELL_LIMIT; break;
         case ENTRY_SELL_STOP:  otype = ORDER_TYPE_SELL_STOP;  break;
         default: out_note = "Invalid pending order type"; return false;
        }

      int digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
      double ep = NormalizeDouble(entry_px, digits);
      double sp = (sl_px > QVT_EPSILON) ? NormalizeDouble(sl_px, digits) : 0.0;
      double tp = (tp_px > QVT_EPSILON) ? NormalizeDouble(tp_px, digits) : 0.0;

      MqlTick tick; ZeroMemory(tick);
      if(!SymbolInfoTick(sym, tick)) { out_note = "No live quote"; return false; }
      double min_d = MinStopBufferPrice(sym);
      bool is_buy = (otype == ORDER_TYPE_BUY_LIMIT || otype == ORDER_TYPE_BUY_STOP);
      string v_err = "";
      if(!ValidatePendingEntryPure(kind, ep, tick.bid, tick.ask, min_d, v_err))
        { out_note = v_err; return false; }
      if(!ValidateOrderStopsPure(is_buy, ep, sp, tp, min_d, v_err))
        { out_note = v_err; return false; }

      ulong t0 = GetTickCount64();
      MqlTradeRequest req; MqlTradeResult res;
      ZeroMemory(req); ZeroMemory(res);
      req.action       = TRADE_ACTION_PENDING;
      req.symbol       = sym;
      req.volume       = lots;
      req.type         = otype;
      req.price        = ep;
      req.sl           = sp;
      req.tp           = tp;
      req.type_filling = DetectPendingFillingMode(sym);
      req.type_time    = ORDER_TIME_GTC;
      req.comment      = "QVT_PENDING";

      bool sent = OrderSend(req, res);
      if((!sent || res.retcode == TRADE_RETCODE_INVALID_FILL) && req.type_filling != ORDER_FILLING_IOC)
        {
         req.type_filling = ORDER_FILLING_IOC;
         ZeroMemory(res);
         sent = OrderSend(req, res);
        }
      if((!sent || res.retcode == TRADE_RETCODE_INVALID_FILL) && req.type_filling != ORDER_FILLING_FOK)
        {
         req.type_filling = ORDER_FILLING_FOK;
         ZeroMemory(res);
         sent = OrderSend(req, res);
        }
      out_latency_ms = GetTickCount64() - t0;
      out_rc = res.retcode;
      if(sent && (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_PLACED))
        {
         out_note = StringFormat("PLACED: %s %.2f @ %s", QVT_EntryKindShort(kind), lots, DoubleToString(ep, digits));
         return true;
        }
      out_note = StringFormat("Rejected rc=%u", res.retcode);
      return false;
     }

   // Removes QVT_P1R_ markers for positions that are no longer open.
   static void       CleanupStalePartialTags()
     {
      int total = GlobalVariablesTotal();
      for(int i = total - 1; i >= 0; i--)
        {
         string nm = GlobalVariableName(i);
         if(StringFind(nm, "QVT_P1R_") != 0) continue;
         long pid = StringToInteger(StringSubstr(nm, 8));
         bool open = false;
         for(int p = PositionsTotal() - 1; p >= 0; p--)
           {
            ulong tk = PositionGetTicket(p);
            if(tk != 0 && PositionSelectByTicket(tk) && PositionGetInteger(POSITION_IDENTIFIER) == pid)
              { open = true; break; }
           }
         if(!open) GlobalVariableDel(nm);
        }
     }

   // Validates pending entry price against current bid/ask and broker stops distance.
   static bool       ValidatePendingEntryPure(const ENUM_ENTRY_KIND kind,
                                              const double entry_px,
                                              const double bid,
                                              const double ask,
                                              const double min_stop_dist,
                                              string &out_err)
     {
      out_err = "";
      if(entry_px <= QVT_EPSILON || bid <= QVT_EPSILON || ask <= QVT_EPSILON)
        { out_err = "INVALID ENTRY: Missing quote"; return false; }
      double md = MathMax(0.0, min_stop_dist);
      if(kind == ENTRY_BUY_LIMIT && entry_px > ask - md + QVT_EPSILON)
        { out_err = "INVALID BUY LIMIT: Too close/above Ask"; return false; }
      if(kind == ENTRY_BUY_STOP && entry_px < ask + md - QVT_EPSILON)
        { out_err = "INVALID BUY STOP: Too close/below Ask"; return false; }
      if(kind == ENTRY_SELL_LIMIT && entry_px < bid + md - QVT_EPSILON)
        { out_err = "INVALID SELL LIMIT: Too close/below Bid"; return false; }
      if(kind == ENTRY_SELL_STOP && entry_px > bid - md + QVT_EPSILON)
        { out_err = "INVALID SELL STOP: Too close/above Bid"; return false; }
      return true;
     }

   // Validates pending order stops and entry distance before sending to broker.
   static bool       ValidateOrderStopsPure(const bool is_buy,
                                            const double entry_px,
                                            const double sl_px,
                                            const double tp_px,
                                            const double min_stop_dist,
                                            string &out_err)
     {
      out_err = "";
      if(entry_px <= QVT_EPSILON || sl_px <= QVT_EPSILON)
        {
         out_err = "INVALID SL/TP: Missing price";
         return false;
        }
      if(is_buy)
        {
         if(sl_px >= entry_px - QVT_EPSILON)
           { out_err = "INVALID SL/TP: SL must be below ENTRY"; return false; }
         if((entry_px - sl_px) < min_stop_dist - QVT_EPSILON)
           { out_err = "INVALID SL/TP: SL inside stops level"; return false; }
         if(tp_px > QVT_EPSILON)
           {
            if(tp_px <= entry_px + QVT_EPSILON)
              { out_err = "INVALID SL/TP: TP must be above ENTRY"; return false; }
            if((tp_px - entry_px) < min_stop_dist - QVT_EPSILON)
              { out_err = "INVALID SL/TP: TP inside stops level"; return false; }
           }
        }
      else
        {
         if(sl_px <= entry_px + QVT_EPSILON)
           { out_err = "INVALID SL/TP: SL must be above ENTRY"; return false; }
         if((sl_px - entry_px) < min_stop_dist - QVT_EPSILON)
           { out_err = "INVALID SL/TP: SL inside stops level"; return false; }
         if(tp_px > QVT_EPSILON)
           {
            if(tp_px >= entry_px - QVT_EPSILON)
              { out_err = "INVALID SL/TP: TP must be below ENTRY"; return false; }
            if((entry_px - tp_px) < min_stop_dist - QVT_EPSILON)
              { out_err = "INVALID SL/TP: TP inside stops level"; return false; }
           }
        }
      return true;
     }

   // Pure news-safe partial check (unit-testable)
   static bool       CanExecutePartial1R(const bool news_active, const bool algo_allowed)
     {
      return (algo_allowed && !news_active);
     }

   // Toggleable Auto-Breakeven
   int               ApplyAutoBreakeven(string &out_log) const
     {
      out_log = "";
      if(!IsAlgoTradingAllowed() || m_cfg.auto_be_trigger_pts <= 0) return 0;
      int mod = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t == 0 || !PositionSelectByTicket(t)) continue;
         string sym = PositionGetString(POSITION_SYMBOL);
         if(!MatchesScope(sym, PositionGetInteger(POSITION_MAGIC))) continue;
         MqlTick tick; ZeroMemory(tick);
         if(!SymbolInfoTick(sym, tick)) continue;
         double new_sl = 0.0;
         if(!ComputeAutoBETarget(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY,
                                 PositionGetDouble(POSITION_PRICE_OPEN),
                                 PositionGetDouble(POSITION_SL),
                                 tick.bid, tick.ask, SymbolInfoDouble(sym, SYMBOL_POINT),
                                 m_cfg.auto_be_trigger_pts, m_cfg.auto_be_plus_pts,
                                 MinStopBufferPrice(sym), new_sl)) continue;
         uint rc = 0;
         if(ModifyPositionSL(t, sym, new_sl, PositionGetDouble(POSITION_TP), rc))
           {
            mod++;
            if(StringLen(out_log) < 180) out_log += StringFormat("#%I64u->BE(rc=%u) ", t, rc);
           }
        }
      return mod;
     }

   // Closes configured percentage at +1.0R once per position ID; defers while news is active.
   int               ApplyPartial1R(const bool news_active, string &out_log) const
     {
      out_log = "";
      if(!CanExecutePartial1R(news_active, IsAlgoTradingAllowed()))
        {
         if(news_active) out_log = "DEFERRED_NEWS";
         return 0;
        }
      if(m_cfg.partial_close_pct <= QVT_EPSILON) return 0;
      int did = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t == 0 || !PositionSelectByTicket(t)) continue;
         string sym = PositionGetString(POSITION_SYMBOL);
         if(!MatchesScope(sym, PositionGetInteger(POSITION_MAGIC))) continue;
         long pos_id = PositionGetInteger(POSITION_IDENTIFIER);
         if(pos_id <= 0 || GlobalVariableCheck(PartialTagKey(pos_id))) continue;

         double sl = PositionGetDouble(POSITION_SL);
         if(sl <= QVT_EPSILON) continue;
         double op = PositionGetDouble(POSITION_PRICE_OPEN);
         bool is_buy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
         double r_dist = is_buy ? (op - sl) : (sl - op);
         if(r_dist <= QVT_EPSILON) continue; // Already moved past entry (BE+)

         MqlTick tick; ZeroMemory(tick);
         if(!SymbolInfoTick(sym, tick)) continue;
         double gain = is_buy ? (tick.bid - op) : (op - tick.ask);
         if(gain < r_dist - QVT_EPSILON) continue;

         double vol  = PositionGetDouble(POSITION_VOLUME);
         double step = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
         double vmin = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
         double pvol = CQVTRiskMath::FloorVolumeToStep(vol * (MathMin(95.0, m_cfg.partial_close_pct) / 100.0), step);
         if(pvol < vmin - QVT_EPSILON || (vol - pvol) < vmin - QVT_EPSILON) continue;

         uint rc = 0;
         if(ClosePositionVolume(t, pvol, "QVT_P1R", rc))
           {
            GlobalVariableSet(PartialTagKey(pos_id), 1.0);
            did++;
            if(StringLen(out_log) < 180) out_log += StringFormat("#%I64u:%.2f(rc=%u) ", t, pvol, rc);
           }
        }
      return did;
     }

   // Toggleable Mandatory Emergency SL Guard
   int               ApplyEmergencySL(const double equity, string &out_log) const
     {
      out_log = "";
      if(!IsAlgoTradingAllowed()) return 0;
      int cnt = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t == 0 || !PositionSelectByTicket(t)) continue;
         string sym = PositionGetString(POSITION_SYMBOL);
         if(!MatchesScope(sym, PositionGetInteger(POSITION_MAGIC))) continue;
         if(PositionGetDouble(POSITION_SL) > QVT_EPSILON) continue;

         MqlTick tick; ZeroMemory(tick);
         if(!SymbolInfoTick(sym, tick)) continue;
         double pt = SymbolInfoDouble(sym, SYMBOL_POINT);
         double ts = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
         double tv = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE_LOSS);
         if(tv <= QVT_EPSILON) tv = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
         double vol = PositionGetDouble(POSITION_VOLUME);

         double dist = (double)MathMax(10, m_cfg.fallback_sl_pts) * pt;
         if(m_cfg.auto_sl_risk_pct > QVT_EPSILON && equity > QVT_EPSILON &&
            vol > QVT_EPSILON && ts > QVT_EPSILON && tv > QVT_EPSILON)
           {
            double calc_d = ((equity * (m_cfg.auto_sl_risk_pct / 100.0)) / (vol * tv)) * ts;
            if(calc_d > QVT_EPSILON && MathIsValidNumber(calc_d)) dist = calc_d;
           }
         dist = MathMax(dist, MinStopBufferPrice(sym));
         double new_sl = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? (tick.bid - dist) : (tick.ask + dist);
         uint rc = 0;
         if(ModifyPositionSL(t, sym, new_sl, PositionGetDouble(POSITION_TP), rc))
           {
            cnt++;
            if(StringLen(out_log) < 180) out_log += StringFormat("#%I64u:SL(rc=%u) ", t, rc);
           }
         else if(StringLen(out_log) < 180)
           out_log += StringFormat("#%I64u:FAIL(rc=%u) ", t, rc);
        }
      return cnt;
     }
  };

#endif // __QVT_EXECUTION_ENGINE_MQH__
//+------------------------------------------------------------------+
