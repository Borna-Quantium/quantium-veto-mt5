//+------------------------------------------------------------------+
//|                                                 QVT_RiskMath.mqh |
//|                     QUANTIUM VETO v3.0 - Prop-Firm Risk Firewall |
//|                                    Copyright 2026, Borna/Quantium|
//+------------------------------------------------------------------+
#property strict

#ifndef __QVT_RISK_MATH_MQH__
#define __QVT_RISK_MATH_MQH__

#include "QVT_Types.mqh"

//+------------------------------------------------------------------+
//| Institutional Floor-Only Risk, Margin & Open Exposure Engine     |
//+------------------------------------------------------------------+
class CQVTRiskMath
  {
public:
   static int        StepToDigits(const double step)
     {
      if(step <= QVT_EPSILON) return 2;
      int d = 0; double v = step;
      while(v < 1.0 - QVT_EPSILON && d < 8) { v *= 10.0; d++; }
      return d;
     }

   static double     FloorVolumeToStep(const double raw_lots, const double step)
     {
      if(step <= QVT_EPSILON) return 0.0;
      double floored = MathFloor((raw_lots + 1e-12) / step) * step;
      return NormalizeDouble(MathMax(0.0, floored), StepToDigits(step));
     }

   // Pure floor-only lot sizing (never rounds UP above budget)
   static bool       CalculateFloorLotsPure(const double risk_budget_usd,
                                            const double sl_distance_price,
                                            const double tick_size,
                                            const double tick_value_loss,
                                            const double vol_min,
                                            const double vol_max,
                                            const double vol_step,
                                            double &out_lots,
                                            double &out_max_risk_usd,
                                            string &out_note)
     {
      out_lots = 0.0; out_max_risk_usd = 0.0; out_note = "";
      if(risk_budget_usd <= QVT_EPSILON || sl_distance_price <= QVT_EPSILON ||
         tick_size <= QVT_EPSILON || tick_value_loss <= QVT_EPSILON ||
         vol_min <= QVT_EPSILON || vol_max <= QVT_EPSILON || vol_step <= QVT_EPSILON)
        {
         out_note = "Invalid sizing input";
         return false;
        }
      double loss_per_lot = (sl_distance_price / tick_size) * tick_value_loss;
      if(loss_per_lot <= QVT_EPSILON || !MathIsValidNumber(loss_per_lot))
        {
         out_note = "Invalid loss/lot";
         return false;
        }
      double floored = FloorVolumeToStep(risk_budget_usd / loss_per_lot, vol_step);
      if(floored < vol_min - QVT_EPSILON)
        {
         out_note = StringFormat("Below min lot (%.2f)", vol_min);
         return false;
        }
      if(floored > vol_max)
        {
         floored  = vol_max;
         out_note = "Capped at max lot";
        }
      else
         out_note = "Floor-rounded safe";

      out_lots         = NormalizeDouble(floored, StepToDigits(vol_step));
      out_max_risk_usd = out_lots * loss_per_lot;
      if(!MathIsValidNumber(out_max_risk_usd))
        {
         out_lots = 0.0; out_max_risk_usd = 0.0; out_note = "Invalid risk output";
         return false;
        }
      return true;
     }

   // Sums worst-case SL risk % across all open positions (pure math helper for SelfTest)
   static double     ComputeOpenExposurePctPure(const double &pos_risks_usd[], const int count, const double equity)
     {
      if(equity <= QVT_EPSILON || count <= 0) return 0.0;
      double total = 0.0;
      for(int i = 0; i < count; i++)
         total += MathMax(0.0, pos_risks_usd[i]);
      return (total / equity) * 100.0;
     }

   // Live account-wide open SL risk %
   static double     CalculateOpenExposurePct(const double equity)
     {
      if(equity <= QVT_EPSILON) return 0.0;
      double total_risk_usd = 0.0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t == 0 || !PositionSelectByTicket(t)) continue;
         double sl = PositionGetDouble(POSITION_SL);
         if(sl <= QVT_EPSILON) continue; // Naked trades tracked by SL-GUARD
         string sym = PositionGetString(POSITION_SYMBOL);
         double vol = PositionGetDouble(POSITION_VOLUME);
         double op  = PositionGetDouble(POSITION_PRICE_OPEN);
         long   pt  = PositionGetInteger(POSITION_TYPE);
         double ts  = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
         double tv  = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE_LOSS);
         if(tv <= QVT_EPSILON) tv = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
         if(ts <= QVT_EPSILON || tv <= QVT_EPSILON) continue;
         double dist = (pt == POSITION_TYPE_BUY) ? MathMax(0.0, op - sl) : MathMax(0.0, sl - op);
         total_risk_usd += vol * (dist / ts) * tv;
        }
      return (total_risk_usd / equity) * 100.0;
     }

   // Calculates lot sizing using the active drawdown risk-tier multiplier.
   static void       CalculateForSymbol(const string sym,
                                        const double base_risk_pct,
                                        const double tier_mult,
                                        const double sl_points,
                                        const double tp_points,
                                        QVT_RiskCalcResult &out_res)
     {
      out_res.Reset();
      out_res.effective_risk_pct = MathMax(0.0, base_risk_pct * MathMax(0.1, tier_mult));
      if(out_res.effective_risk_pct <= QVT_EPSILON || sl_points <= QVT_EPSILON)
        {
         out_res.status_note = "Set Risk% & SL > 0";
         return;
        }
      out_res.rr_ratio = (tp_points > QVT_EPSILON) ? (tp_points / sl_points) : 0.0;

      double equity    = AccountInfoDouble(ACCOUNT_EQUITY);
      if(equity <= QVT_EPSILON) equity = AccountInfoDouble(ACCOUNT_BALANCE);
      double point     = SymbolInfoDouble(sym, SYMBOL_POINT);
      double tick_size = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
      double tick_val  = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE_LOSS);
      if(tick_val <= QVT_EPSILON) tick_val = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
      double vol_min   = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
      double vol_max   = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
      double vol_step  = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
      long   spread_pt = SymbolInfoInteger(sym, SYMBOL_SPREAD);

      double risk_budget = equity * (out_res.effective_risk_pct / 100.0);
      string note = "";
      out_res.valid = CalculateFloorLotsPure(risk_budget, sl_points * point,
                                             tick_size, tick_val, vol_min, vol_max, vol_step,
                                             out_res.lots, out_res.max_risk_usd, note);
      out_res.status_note = note;

      if(out_res.valid && tick_size > QVT_EPSILON && tick_val > QVT_EPSILON)
        {
         out_res.reward_usd      = (tp_points > QVT_EPSILON)
                                   ? out_res.lots * ((tp_points * point) / tick_size) * tick_val
                                   : 0.0;
         out_res.spread_cost_usd = out_res.lots * (((double)MathMax((long)0, spread_pt) * point) / tick_size) * tick_val;
         double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
         double mrg = 0.0;
         if(ask > QVT_EPSILON && OrderCalcMargin(ORDER_TYPE_BUY, sym, out_res.lots, ask, mrg))
           {
            out_res.required_margin_usd = mrg;
            out_res.margin_ok = (mrg <= AccountInfoDouble(ACCOUNT_MARGIN_FREE) + QVT_EPSILON);
            if(!out_res.margin_ok) out_res.status_note = "Insufficient margin";
           }
        }
     }
  };

#endif // __QVT_RISK_MATH_MQH__
//+------------------------------------------------------------------+
