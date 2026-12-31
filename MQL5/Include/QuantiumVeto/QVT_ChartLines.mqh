//+------------------------------------------------------------------+
//|                                               QVT_ChartLines.mqh |
//|           QUANTIUM VETO v3.0 - Boxless 3-Line Execution Overlay    |
//|                                   Copyright 2026, Borna/Quantium |
//+------------------------------------------------------------------+
#property strict

#ifndef __QVT_CHART_LINES_MQH__
#define __QVT_CHART_LINES_MQH__

#include "QVT_Types.mqh"

//+------------------------------------------------------------------+
//| Draggable ENTRY / SL / TP lines with boxless bold labels.        |
//|   TP    = #4ab866   SL = #d94f4f   ENTRY = blue                  |
//+------------------------------------------------------------------+
class CQVTChartLines
  {
private:
   long              m_chart_id;
   string            m_symbol;
   string            m_entry_name;
   string            m_sl_name;
   string            m_tp_name;
   string            m_lbl_e;
   string            m_lbl_s;
   string            m_lbl_t;
   bool              m_visible;
   bool              m_pending_mode;

   void              CreateHLine(const string name, const double price, const color clr,
                                 const ENUM_LINE_STYLE style, const int width, const string tip)
     {
      if(ObjectFind(m_chart_id, name) < 0)
         ObjectCreate(m_chart_id, name, OBJ_HLINE, 0, 0, price);
      ObjectSetDouble(m_chart_id, name, OBJPROP_PRICE, price);
      ObjectSetInteger(m_chart_id, name, OBJPROP_COLOR, clr);
      ObjectSetInteger(m_chart_id, name, OBJPROP_STYLE, style);
      ObjectSetInteger(m_chart_id, name, OBJPROP_WIDTH, width);
      ObjectSetInteger(m_chart_id, name, OBJPROP_SELECTABLE, true);
      ObjectSetInteger(m_chart_id, name, OBJPROP_SELECTED, true);
      ObjectSetInteger(m_chart_id, name, OBJPROP_BACK, false);
      ObjectSetString(m_chart_id, name, OBJPROP_TOOLTIP, tip);
     }

   void              DeleteLabel(const string name)
     {
      if(ObjectFind(m_chart_id, name) >= 0) ObjectDelete(m_chart_id, name);
     }

   int               PriceToY(const double price, const long chart_h) const
     {
      int x = 0, y = 0;
      datetime t0 = iTime(_Symbol, PERIOD_CURRENT, 0);
      if(t0 <= 0) t0 = TimeCurrent();
      if(ChartTimePriceToXY(m_chart_id, 0, t0, price, x, y) && y >= -50 && y <= chart_h + 50)
         return y;

      double pmin = ChartGetDouble(m_chart_id, CHART_PRICE_MIN, 0);
      double pmax = ChartGetDouble(m_chart_id, CHART_PRICE_MAX, 0);
      if(pmax > pmin + QVT_EPSILON && chart_h > 40)
        {
         double ratio = (pmax - price) / (pmax - pmin);
         return (int)MathRound(ratio * (double)chart_h);
        }
      return -1000;
     }

   // Boxless OBJ_LABEL positioned directly above the horizontal line.
   void              DrawMobileLabel(const string name, const int x, const int y_bottom,
                                     const string text, const color txt_clr, const int font_pt)
     {
      if(ObjectFind(m_chart_id, name) < 0)
        {
         ObjectCreate(m_chart_id, name, OBJ_LABEL, 0, 0, 0);
         ObjectSetInteger(m_chart_id, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(m_chart_id, name, OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
         ObjectSetString(m_chart_id, name, OBJPROP_FONT, "Consolas Bold");
         ObjectSetInteger(m_chart_id, name, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(m_chart_id, name, OBJPROP_HIDDEN, true);
         ObjectSetInteger(m_chart_id, name, OBJPROP_BACK, false);
         ObjectSetInteger(m_chart_id, name, OBJPROP_ZORDER, 6);
        }
      ObjectSetInteger(m_chart_id, name, OBJPROP_FONTSIZE, font_pt);
      ObjectSetInteger(m_chart_id, name, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(m_chart_id, name, OBJPROP_YDISTANCE, y_bottom);
      ObjectSetInteger(m_chart_id, name, OBJPROP_COLOR, txt_clr);
      ObjectSetString(m_chart_id, name, OBJPROP_TEXT, text);
     }

public:
                     CQVTChartLines()
     : m_chart_id(0), m_symbol(""),
       m_entry_name(QVT_OBJ_PREFIX + "LINE_ENTRY"),
       m_sl_name(QVT_OBJ_PREFIX + "LINE_SL"),
       m_tp_name(QVT_OBJ_PREFIX + "LINE_TP"),
       m_lbl_e(QVT_OBJ_PREFIX + "LBL_E"),
       m_lbl_s(QVT_OBJ_PREFIX + "LBL_S"),
       m_lbl_t(QVT_OBJ_PREFIX + "LBL_T"),
       m_visible(false), m_pending_mode(false) {}

   void              Init(const long chart_id = 0)
     {
      m_chart_id = chart_id; m_symbol = _Symbol; m_visible = false; m_pending_mode = false;
     }

   bool              IsVisible() const     { return m_visible; }
   bool              IsPendingMode() const { return m_pending_mode; }
   bool              HasRequiredLines() const
     {
      return (m_visible &&
              ObjectFind(m_chart_id, m_entry_name) >= 0 &&
              ObjectFind(m_chart_id, m_sl_name) >= 0);
     }
   bool              MatchesSymbol(const string sym) const
     {
      return (StringLen(m_symbol) == 0 || m_symbol == sym);
     }

   static color      TPColor(const ENUM_UI_THEME th)    { return C'74,184,102'; }                                // #4ab866
   static color      SLColor(const ENUM_UI_THEME th)    { return C'217,79,79';  }                                // #d94f4f
   static color      EntryColor(const ENUM_UI_THEME th) { return (th == THEME_DARK) ? C'96,170,245' : C'42,130,218'; }

   // Pure order-type resolver (unit-testable)
   static ENUM_ENTRY_KIND ResolveOrderKind(const bool is_market, const double entry_px, const double sl_px,
                                           const double bid, const double ask, const double pt,
                                           const int pending_thresh_pts)
     {
      double mid = (bid + ask) * 0.5;
      bool is_buy = (sl_px < entry_px);
      if(is_market || pt <= QVT_EPSILON || MathAbs(entry_px - mid) <= (double)pending_thresh_pts * pt)
         return is_buy ? ENTRY_BUY_MARKET : ENTRY_SELL_MARKET;
      if(is_buy) return (entry_px < ask) ? ENTRY_BUY_LIMIT : ENTRY_BUY_STOP;
      return (entry_px > bid) ? ENTRY_SELL_LIMIT : ENTRY_SELL_STOP;
     }

   // Pure boxless label placement solver: sits 4px ABOVE each line, nudges ONLY if colliding
   static void       ResolveMobileLabelsPure(const int &line_y[], const bool &active[],
                                             const int chart_h, const double dpi_scale,
                                             int &out_y_bottom[])
     {
      int n = 3;
      ArrayResize(out_y_bottom, n);
      int above_px = (int)MathRound(4.0 * dpi_scale);
      int min_gap  = (int)MathRound(22.0 * dpi_scale);
      int y_min    = (int)MathRound(20.0 * dpi_scale);
      int y_max    = MathMax(y_min, chart_h - 6);

      int ord[3] = {0, 1, 2};
      for(int i = 0; i < n; i++)
         out_y_bottom[i] = active[i] ? (int)MathMax(y_min, MathMin(y_max, line_y[i] - above_px)) : -1000;

      for(int i = 0; i < n - 1; i++)
         for(int j = i + 1; j < n; j++)
            if(active[ord[i]] && active[ord[j]] && out_y_bottom[ord[j]] < out_y_bottom[ord[i]])
              { int tmp = ord[i]; ord[i] = ord[j]; ord[j] = tmp; }

      int prev = -1;
      for(int k = 0; k < n; k++)
        {
         int idx = ord[k];
         if(!active[idx]) continue;
         if(prev >= 0 && (out_y_bottom[idx] - out_y_bottom[prev]) < min_gap)
            out_y_bottom[idx] = out_y_bottom[prev] + min_gap;
         prev = idx;
        }

      int nxt = -1;
      for(int k = n - 1; k >= 0; k--)
        {
         int idx = ord[k];
         if(!active[idx]) continue;
         if(out_y_bottom[idx] > y_max) out_y_bottom[idx] = y_max;
         if(nxt >= 0 && (out_y_bottom[nxt] - out_y_bottom[idx]) < min_gap)
            out_y_bottom[idx] = MathMax(y_min, out_y_bottom[nxt] - min_gap);
         nxt = idx;
        }
     }

   // Pure box-free check helper (confirms ZERO OBJ_RECTANGLE_LABEL boxes exist for lines)
   int               CountLineTagBoxes() const
     {
      int cnt = 0;
      for(int i = ObjectsTotal(m_chart_id, 0, OBJ_RECTANGLE_LABEL) - 1; i >= 0; i--)
        {
         string nm = ObjectName(m_chart_id, i, 0, OBJ_RECTANGLE_LABEL);
         if(StringFind(nm, QVT_OBJ_PREFIX + "TAG_") == 0) cnt++;
        }
      return cnt;
     }

   void              Toggle(const string sym, const double default_sl_pts, const double default_tp_pts,
                            const ENUM_UI_THEME theme)
     {
      if(m_visible) { Hide(); return; }
      double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
      double pt  = SymbolInfoDouble(sym, SYMBOL_POINT);
      int digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
      if(ask <= QVT_EPSILON || pt <= QVT_EPSILON) return;

      double sl_d = MathMax(50.0, default_sl_pts) * pt;
      double tp_d = MathMax(100.0, default_tp_pts) * pt;

      CreateHLine(m_entry_name, NormalizeDouble(ask, digits), EntryColor(theme), STYLE_DOT, 1,
                  "VETO ENTRY (tracks Market; drag away for Pending order)");
      CreateHLine(m_sl_name, NormalizeDouble(ask - sl_d, digits), SLColor(theme), STYLE_DASH, 1,
                  "VETO SL (drag to set stop & Floor-Only lot)");
      CreateHLine(m_tp_name, NormalizeDouble(ask + tp_d, digits), TPColor(theme), STYLE_DASH, 1,
                  "VETO TP (drag to set target & R:R)");
      m_symbol = sym;
      m_visible = true; m_pending_mode = false;
      ChartRedraw(m_chart_id);
     }

   void              SnapEntryToMarket(const string sym)
     {
      if(!m_visible || ObjectFind(m_chart_id, m_entry_name) < 0) return;
      double sl_px = ObjectGetDouble(m_chart_id, m_sl_name, OBJPROP_PRICE);
      double cur_e = ObjectGetDouble(m_chart_id, m_entry_name, OBJPROP_PRICE);
      double bid = SymbolInfoDouble(sym, SYMBOL_BID), ask = SymbolInfoDouble(sym, SYMBOL_ASK);
      int digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
      if(bid <= QVT_EPSILON || ask <= QVT_EPSILON) return;
      ObjectSetDouble(m_chart_id, m_entry_name, OBJPROP_PRICE, NormalizeDouble((sl_px <= cur_e) ? ask : bid, digits));
      m_pending_mode = false;
      ChartRedraw(m_chart_id);
     }

   void              Hide()
     {
      if(ObjectFind(m_chart_id, m_entry_name) >= 0) ObjectDelete(m_chart_id, m_entry_name);
      if(ObjectFind(m_chart_id, m_sl_name) >= 0)    ObjectDelete(m_chart_id, m_sl_name);
      if(ObjectFind(m_chart_id, m_tp_name) >= 0)    ObjectDelete(m_chart_id, m_tp_name);
      DeleteLabel(m_lbl_e); DeleteLabel(m_lbl_s); DeleteLabel(m_lbl_t);
      m_visible = false; m_pending_mode = false;
      ChartRedraw(m_chart_id);
     }

   // Keeps pending mode locked once the user manually drags ENTRY away from live price.
   void              OnLineDragged(const string sparam, const string sym)
     {
      if(sparam != m_entry_name) return;
      if(!MatchesSymbol(sym)) { Hide(); return; }
      double e_px = ObjectGetDouble(m_chart_id, m_entry_name, OBJPROP_PRICE);
      double bid = SymbolInfoDouble(sym, SYMBOL_BID), ask = SymbolInfoDouble(sym, SYMBOL_ASK);
      double pt  = SymbolInfoDouble(sym, SYMBOL_POINT);
      if(pt <= QVT_EPSILON || bid <= QVT_EPSILON || ask <= QVT_EPSILON) return;
      if(MathAbs(e_px - (bid + ask) * 0.5) > (double)QVT_PENDING_THRESH_PTS * pt)
         m_pending_mode = true;
     }

   // Pure pending-lock transition rule (remains locked across ticks until MKT reset).
   static bool       NextPendingModePure(const bool was_pending, const bool user_dragged_entry,
                                         const double entry_px, const double bid, const double ask,
                                         const double pt, const int thresh_pts)
     {
      if(!user_dragged_entry) return was_pending;
      if(pt <= QVT_EPSILON) return was_pending;
      if(MathAbs(entry_px - (bid + ask) * 0.5) > (double)thresh_pts * pt) return true;
      return was_pending;
     }

   bool              IsDragEvent(const int id, const string sparam) const
     {
      return (id == CHARTEVENT_OBJECT_DRAG &&
              (sparam == m_entry_name || sparam == m_sl_name || sparam == m_tp_name));
     }

   bool              ReadSetup(const string sym, double &out_entry_px, double &out_sl_px,
                               double &out_tp_px, double &out_sl_pts, double &out_tp_pts,
                               ENUM_ENTRY_KIND &out_kind, bool &out_tp_wrong_side) const
     {
      out_tp_wrong_side = false;
      if(!MatchesSymbol(sym) || !HasRequiredLines())
         return false;
      double bid = SymbolInfoDouble(sym, SYMBOL_BID), ask = SymbolInfoDouble(sym, SYMBOL_ASK);
      double pt  = SymbolInfoDouble(sym, SYMBOL_POINT);
      int digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
      if(bid <= QVT_EPSILON || ask <= QVT_EPSILON || pt <= QVT_EPSILON) return false;

      out_sl_px = NormalizeDouble(ObjectGetDouble(m_chart_id, m_sl_name, OBJPROP_PRICE), digits);
      double e_px = ObjectGetDouble(m_chart_id, m_entry_name, OBJPROP_PRICE);
      if(!m_pending_mode)
        {
         e_px = NormalizeDouble((out_sl_px <= e_px) ? ask : bid, digits);
         ObjectSetDouble(m_chart_id, m_entry_name, OBJPROP_PRICE, e_px);
        }
      out_entry_px = NormalizeDouble(e_px, digits);
      out_kind     = ResolveOrderKind(!m_pending_mode, out_entry_px, out_sl_px, bid, ask, pt, QVT_PENDING_THRESH_PTS);
      out_sl_pts   = MathMax(10.0, MathRound(MathAbs(out_entry_px - out_sl_px) / pt));
      out_tp_px    = 0.0; out_tp_pts = 0.0;

      if(ObjectFind(m_chart_id, m_tp_name) >= 0)
        {
         double t_px = NormalizeDouble(ObjectGetDouble(m_chart_id, m_tp_name, OBJPROP_PRICE), digits);
         bool is_buy = (out_sl_px < out_entry_px);
         if((is_buy && t_px > out_entry_px) || (!is_buy && t_px < out_entry_px))
           {
            out_tp_px  = t_px;
            out_tp_pts = MathMax(10.0, MathRound(MathAbs(t_px - out_entry_px) / pt));
           }
         else { out_tp_px = t_px; out_tp_wrong_side = true; }
        }
      return true;
     }

   // Updates exact MT5 Mobile style boxless text labels directly ABOVE each line
   void              UpdateEdgeTags(const string sym, const QVT_RiskCalcResult &calc,
                                    const double equity, const ENUM_UI_THEME theme,
                                    const QVT_Rect &panel_rect)
     {
      if(!m_visible) return;
      if(!MatchesSymbol(sym) || !HasRequiredLines()) { Hide(); return; }
      double e_px = 0, s_px = 0, t_px = 0, sl_pts = 0, tp_pts = 0;
      ENUM_ENTRY_KIND kind = ENTRY_BUY_MARKET; bool tp_bad = false;
      if(!ReadSetup(sym, e_px, s_px, t_px, sl_pts, tp_pts, kind, tp_bad)) return;

      long ch = ChartGetInteger(m_chart_id, CHART_HEIGHT_IN_PIXELS, 0);
      if(ch <= 80) ch = 720;
      int dpi = (int)TerminalInfoInteger(TERMINAL_SCREEN_DPI);
      if(dpi <= 0) dpi = 96;
      double sc = MathMax(1.0, MathMin(2.0, (double)dpi / 96.0));
      int digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);

      color c_e = EntryColor(theme), c_s = SLColor(theme), c_t = tp_bad ? QVT_LED_CRIT : TPColor(theme);
      ObjectSetInteger(m_chart_id, m_entry_name, OBJPROP_COLOR, c_e);
      ObjectSetInteger(m_chart_id, m_sl_name,    OBJPROP_COLOR, c_s);
      if(ObjectFind(m_chart_id, m_tp_name) >= 0)
         ObjectSetInteger(m_chart_id, m_tp_name, OBJPROP_COLOR, c_t);

      double risk_pct = (equity > QVT_EPSILON) ? (calc.max_risk_usd / equity) * 100.0 : calc.effective_risk_pct;
      double rew_pct  = (equity > QVT_EPSILON) ? (calc.reward_usd / equity) * 100.0 : 0.0;

      string e_txt = StringFormat("ENTRY  %s  |  %s  |  %.2f LOT",
                                  DoubleToString(e_px, digits), QVT_EntryKindShort(kind), calc.lots);
      string s_txt = StringFormat("SL  %s  |  -%.0f pts  |  -%s (-%.2f%%)",
                                  DoubleToString(s_px, digits), sl_pts,
                                  QVT_FormatMoney(calc.max_risk_usd, false), risk_pct);
      string t_txt = tp_bad
                     ? "TP  INVALID SIDE  (drag across ENTRY)"
                     : ((t_px > QVT_EPSILON)
                        ? StringFormat("TP  %s  |  +%.0f pts  |  +%s (+%.2f%% | 1:%.1fR)",
                                       DoubleToString(t_px, digits), tp_pts,
                                       QVT_FormatMoney(calc.reward_usd, false), rew_pct, calc.rr_ratio)
                        : "");

      int  raw_y[3]  = { PriceToY(e_px, ch), PriceToY(s_px, ch), (StringLen(t_txt) > 0) ? PriceToY(t_px, ch) : -1000 };
      bool active[3] = { raw_y[0] > -200, raw_y[1] > -200, (StringLen(t_txt) > 0 && raw_y[2] > -200) };
      int  out_y[];
      ResolveMobileLabelsPure(raw_y, active, (int)ch, sc, out_y);

      int left_x = (int)MathRound(12.0 * sc);
      int dodge_pad = (int)MathRound(10.0 * sc);
      int lbl_x[3] = {left_x, left_x, left_x};
      for(int i = 0; i < 3; i++)
        {
         if(!active[i] || panel_rect.w <= 0) continue;
         bool y_hit = (out_y[i] > panel_rect.y && (out_y[i] - (int)MathRound(20.0 * sc)) < panel_rect.y + panel_rect.h);
         if(y_hit && panel_rect.x < left_x + (int)MathRound(340.0 * sc))
            lbl_x[i] = panel_rect.x + panel_rect.w + dodge_pad;
        }

      int lbl_pt = (sc >= 1.25) ? 12 : 11;
      if(active[0]) DrawMobileLabel(m_lbl_e, lbl_x[0], out_y[0], e_txt, c_e, lbl_pt); else DeleteLabel(m_lbl_e);
      if(active[1]) DrawMobileLabel(m_lbl_s, lbl_x[1], out_y[1], s_txt, c_s, lbl_pt); else DeleteLabel(m_lbl_s);
      if(active[2]) DrawMobileLabel(m_lbl_t, lbl_x[2], out_y[2], t_txt, c_t, lbl_pt); else DeleteLabel(m_lbl_t);
     }
  };

#endif // __QVT_CHART_LINES_MQH__
//+------------------------------------------------------------------+
