//+------------------------------------------------------------------+
//|                                                QVT_ConsoleUI.mqh |
//|           QUANTIUM VETO v3.0 - Dual-Theme CCanvas Console        |
//|                                    Copyright 2026, Borna/Quantium|
//+------------------------------------------------------------------+
#property strict

#ifndef __QVT_CONSOLE_UI_MQH__
#define __QVT_CONSOLE_UI_MQH__

#include <Canvas\Canvas.mqh>
#include "QVT_Types.mqh"
#include "QVT_BrandConfig.mqh"

#define QVT_BASE_PANEL_W  476.0
#define QVT_BASE_PANEL_H  446.0

struct QVT_UIEvents
  {
   bool toggle_theme;
   bool toggle_collapse;
   bool toggle_pin;
   bool toggle_auto_be;
   bool toggle_sl_guard;
   bool toggle_partial_1r;
   bool toggle_lines;
   bool snap_market;
   bool kill_confirmed;
   bool click_buy;
   bool click_sell;
   bool calc_changed;
   bool panel_moved;
   bool circle_moved;

   void Reset()
     {
      toggle_theme = false; toggle_collapse = false; toggle_pin = false;
      toggle_auto_be = false; toggle_sl_guard = false; toggle_partial_1r = false;
      toggle_lines = false; snap_market = false;
      kill_confirmed = false; click_buy = false; click_sell = false;
      calc_changed = false; panel_moved = false; circle_moved = false;
     }
  };

enum ENUM_QVT_HIT_ID
  {
   HIT_NONE = 0,
   HIT_HEADER_DRAG,
   HIT_COLLAPSE_CIRCLE,
   HIT_BTN_PIN,
   HIT_BTN_THEME,
   HIT_BTN_COLLAPSE,
   HIT_BTN_INFO,
   HIT_TAB_VETO,
   HIT_TAB_TRADE,
   HIT_TAB_ABOUT,
   HIT_TOGGLE_AUTO_BE,
   HIT_TOGGLE_SL_GUARD,
   HIT_BTN_HALT,
   HIT_RISK_MINUS,
   HIT_RISK_PLUS,
   HIT_SL_MINUS,
   HIT_SL_PLUS,
   HIT_PRESET_025,
   HIT_PRESET_050,
   HIT_PRESET_100,
   HIT_BTN_LINES,
   HIT_BTN_MKT,
   HIT_BTN_PARTIAL,
   HIT_BTN_BUY,
   HIT_BTN_SELL,
   HIT_COPY_0,
   HIT_COPY_1,
   HIT_COPY_2,
   HIT_COPY_3,
   HIT_COPY_4,
   HIT_COPY_5,
   HIT_COUNT
  };

struct QVT_UILayout
  {
   QVT_Rect r[HIT_COUNT];
   QVT_Rect ed_risk;
   QVT_Rect ed_sl;
   QVT_Rect ed_copy;
   QVT_Rect card;
   QVT_Rect hero;

   void Reset()
     {
      for(int i = 0; i < HIT_COUNT; i++) r[i].Set(0, 0, 0, 0);
      ed_risk.Set(0, 0, 0, 0); ed_sl.Set(0, 0, 0, 0); ed_copy.Set(0, 0, 0, 0);
      card.Set(0, 0, 0, 0); hero.Set(0, 0, 0, 0);
     }
  };

//+------------------------------------------------------------------+
//| Quantium VETO v3.0 Console                                       |
//|  - Single-source MOUSE_MOVE release clicks (zero triple-fire)    |
//|  - Light: #faf1e8 | Dark: #2c3340/#1f252e (zero shadows/dashes)  |
//|  - Title-bar Pin/Unpin lock (persisted in QVT_V1)                |
//|  - Zero-DLL selectable OBJ_EDIT Copy bar in ABOUT tab            |
//|  - Adaptive Viewport + DPI Universal Scaling                     |
//+------------------------------------------------------------------+
class CQVTConsoleUI
  {
private:
   CCanvas           m_canvas;
   long              m_chart_id;
   string            m_canvas_name, m_ed_risk_name, m_ed_sl_name, m_ed_copy_name;
   ENUM_HUD_CORNER   m_corner;
   int               m_offset_x, m_offset_y;
   double            m_scale;
   int               m_origin_x, m_origin_y, m_canvas_w, m_canvas_h;
   int               m_panel_x, m_panel_y, m_circle_x, m_circle_y;
   bool              m_canvas_ready;

   uint              m_logo_c_px[]; uint m_logo_c_w, m_logo_c_h;
   uint              m_logo_w_px[]; uint m_logo_w_w, m_logo_w_h;

   ENUM_UI_THEME     m_theme;
   ENUM_UI_TAB       m_tab;
   bool              m_collapsed;
   bool              m_pinned;
   bool              m_kill_armed;
   ulong             m_kill_arm_ms;

   string            m_feedback_msg;
   bool              m_feedback_is_err;
   ulong             m_feedback_until_ms;

   // Zero-DLL ABOUT copy bar state
   bool              m_copy_bar_active;
   string            m_copy_label;
   string            m_copy_value;

   double            m_base_risk_pct, m_sl_pts, m_tp_pts;
   QVT_UILayout      m_layout;
   string            m_last_sig;
   bool              m_edits_visible;
   bool              m_copy_edit_visible;

   bool              m_lmb_down, m_dragging, m_drag_is_circle;
   int               m_drag_start_mx, m_drag_start_my, m_drag_start_ox, m_drag_start_oy;
   int               m_mouse_x, m_mouse_y;
   bool              m_saved_chart_scroll;
   ulong             m_last_click_ms;
   ENUM_QVT_HIT_ID   m_flash_hit;
   ulong             m_flash_until_ms;

   static int        Sc(const int px, const double s)  { return (int)MathRound((double)px * s); }
   int               S(const int px) const             { return Sc(px, m_scale); }
   double            SD(const double px) const         { return px * m_scale; }
   double            FPt(const double pt) const        { return MathMax(10.0, pt); }
   uint              ClrA(const color c, const uchar a = 255) const
     { return ARGB(a, (uchar)(c & 0xFF), (uchar)((c >> 8) & 0xFF), (uchar)((c >> 16) & 0xFF)); }

   uint              BlendOver(const uint dst, const uint src) const
     {
      double sa = (double)GETRGBA(src) / 255.0;
      if(sa <= 0.001) return dst;
      if(sa >= 0.999) return src;
      double da = (double)GETRGBA(dst) / 255.0;
      double oa = sa + da * (1.0 - sa);
      if(oa <= 0.001) return 0;
      uchar r = (uchar)MathMin(255, MathMax(0, (int)MathRound((GETRGBR(src) * sa + GETRGBR(dst) * da * (1.0 - sa)) / oa)));
      uchar g = (uchar)MathMin(255, MathMax(0, (int)MathRound((GETRGBG(src) * sa + GETRGBG(dst) * da * (1.0 - sa)) / oa)));
      uchar b = (uchar)MathMin(255, MathMax(0, (int)MathRound((GETRGBB(src) * sa + GETRGBB(dst) * da * (1.0 - sa)) / oa)));
      return ARGB((uchar)MathMin(255, MathMax(0, (int)MathRound(oa * 255.0))), r, g, b);
     }

   void              PutPx(const int x, const int y, const uint argb)
     {
      if(x < 0 || y < 0 || x >= m_canvas_w || y >= m_canvas_h || GETRGBA(argb) == 0) return;
      m_canvas.PixelSet(x, y, BlendOver(m_canvas.PixelGet(x, y), argb));
     }

   void              FillBox(const int x, const int y, const int w, const int h,
                             const color fill_c, const color brd_c, const int bw)
     {
      if(w <= 0 || h <= 0) return;
      int x2 = x + w - 1, y2 = y + h - 1;
      m_canvas.FillRectangle(x, y, x2, y2, ClrA(fill_c, 255));
      for(int i = 0; i < bw; i++)
         m_canvas.Rectangle(x + i, y + i, x2 - i, y2 - i, ClrA(brd_c, 255));
     }

   void              FillRectObj(const QVT_Rect &rc, const color fill_c, const color brd_c, const int bw)
     { FillBox(rc.x, rc.y, rc.w, rc.h, fill_c, brd_c, bw); }

   void              DrawCircleAA(const double cx, const double cy, const double r,
                                  const uint fill_argb, const uint rim_argb = 0, const double rw = 2.0)
     {
      bool has_r = (GETRGBA(rim_argb) > 0 && rw > 0.0);
      for(int py = MathMax(0, (int)MathFloor(cy - r - 2)); py <= MathMin(m_canvas_h - 1, (int)MathCeil(cy + r + 2)); py++)
         for(int px = MathMax(0, (int)MathFloor(cx - r - 2)); px <= MathMin(m_canvas_w - 1, (int)MathCeil(cx + r + 2)); px++)
           {
            double d = MathSqrt((px + 0.5 - cx) * (px + 0.5 - cx) + (py + 0.5 - cy) * (py + 0.5 - cy)) - r;
            if(d > 1.0) continue;
            double cov = MathMax(0.0, MathMin(1.0, 0.5 - d));
            if(cov <= 0.002) continue;
            uint c = ARGB((uchar)MathRound(GETRGBA(fill_argb) * cov),
                          GETRGBR(fill_argb), GETRGBG(fill_argb), GETRGBB(fill_argb));
            if(has_r && d > -rw - 1.0)
              {
               double bc = MathMax(0.0, MathMin(1.0, 0.5 - MathAbs(d + rw * 0.5) + rw * 0.5)) * cov;
               if(bc > 0.002)
                  c = BlendOver(c, ARGB((uchar)MathRound(GETRGBA(rim_argb) * bc),
                                        GETRGBR(rim_argb), GETRGBG(rim_argb), GETRGBB(rim_argb)));
              }
            PutPx(px, py, c);
           }
     }

   void              BlitLogo(const uint &src[], const uint sw, const uint sh,
                              const int dx, const int dy, const int dw, const int dh,
                              const bool force_white = false)
     {
      if(sw == 0 || sh == 0 || ArraySize(src) < (int)(sw * sh) || dw <= 0 || dh <= 0) return;
      for(int py = 0; py < dh; py++)
        {
         double v = ((double)py + 0.5) * (double)sh / (double)dh - 0.5;
         int y0 = (int)MathMax(0, MathMin((int)sh - 1, MathFloor(v)));
         int y1 = (int)MathMin((int)sh - 1, y0 + 1);
         double fy = MathMax(0.0, v - (double)y0);
         for(int px = 0; px < dw; px++)
           {
            double u = ((double)px + 0.5) * (double)sw / (double)dw - 0.5;
            int x0 = (int)MathMax(0, MathMin((int)sw - 1, MathFloor(u)));
            int x1 = (int)MathMin((int)sw - 1, x0 + 1);
            double fx = MathMax(0.0, u - (double)x0);
            uint c00 = src[y0 * sw + x0], c10 = src[y0 * sw + x1];
            uint c01 = src[y1 * sw + x0], c11 = src[y1 * sw + x1];
            double a = (1 - fx) * (1 - fy) * GETRGBA(c00) + fx * (1 - fy) * GETRGBA(c10)
                     + (1 - fx) * fy       * GETRGBA(c01) + fx * fy       * GETRGBA(c11);
            if(a < 2.0) continue;
            if(force_white)
              { PutPx(dx + px, dy + py, ARGB((uchar)MathMin(255, (int)MathRound(a)), 255, 255, 255)); continue; }
            double w00 = (1 - fx) * (1 - fy) * GETRGBA(c00), w10 = fx * (1 - fy) * GETRGBA(c10);
            double w01 = (1 - fx) * fy       * GETRGBA(c01), w11 = fx * fy       * GETRGBA(c11);
            double ws = w00 + w10 + w01 + w11;
            if(ws <= 0.001) continue;
            PutPx(dx + px, dy + py, ARGB((uchar)MathMin(255, (int)MathRound(a)),
                  (uchar)MathMin(255, (int)MathRound((w00 * GETRGBR(c00) + w10 * GETRGBR(c10) + w01 * GETRGBR(c01) + w11 * GETRGBR(c11)) / ws)),
                  (uchar)MathMin(255, (int)MathRound((w00 * GETRGBG(c00) + w10 * GETRGBG(c10) + w01 * GETRGBG(c01) + w11 * GETRGBG(c11)) / ws)),
                  (uchar)MathMin(255, (int)MathRound((w00 * GETRGBB(c00) + w10 * GETRGBB(c10) + w01 * GETRGBB(c01) + w11 * GETRGBB(c11)) / ws))));
           }
        }
     }

   // Crisp vector Pushpin icon (tilted outline when unpinned, upright solid #fc6614 when pinned)
   void              DrawPinIcon(const int cx, const int cy, const bool pinned, const color ink)
     {
      uint c = ClrA(pinned ? QVT_CLR_ACCENT : ink, 255);
      int t = MathMax(1, S(2));
      if(pinned)
        {
         // Upright solid pushpin
         m_canvas.FillRectangle(cx - S(4), cy - S(6), cx + S(4), cy - S(3), c);
         m_canvas.FillRectangle(cx - S(2), cy - S(3), cx + S(2), cy + S(1), c);
         m_canvas.FillRectangle(cx - S(5), cy + S(1), cx + S(5), cy + S(3), c);
         m_canvas.FillRectangle(cx - t / 2, cy + S(3), cx + t / 2, cy + S(7), c);
        }
      else
        {
         // Tilted outline pushpin
         m_canvas.LineThick(cx - S(1), cy - S(6), cx + S(5), cy - S(2), c, t, UINT_MAX, LINE_END_ROUND);
         m_canvas.LineThick(cx - S(4), cy - S(1), cx + S(1), cy + S(4), c, t, UINT_MAX, LINE_END_ROUND);
         m_canvas.LineThick(cx - S(1), cy - S(5), cx - S(3), cy - S(1), c, MathMax(1, S(1)), UINT_MAX, LINE_END_ROUND);
         m_canvas.LineThick(cx + S(4), cy - S(1), cx + S(1), cy + S(3), c, MathMax(1, S(1)), UINT_MAX, LINE_END_ROUND);
         m_canvas.LineThick(cx - S(2), cy + S(2), cx - S(6), cy + S(6), c, MathMax(1, S(1)), UINT_MAX, LINE_END_ROUND);
        }
     }

   // Crisp vector Copy icon (two overlapping squares)
   void              DrawCopyIcon(const int x, const int y, const int sz, const color ink)
     {
      uint c = ClrA(ink, 255);
      int s2 = sz * 2 / 3;
      m_canvas.Rectangle(x + sz - s2, y, x + sz - 1, y + s2 - 1, c);
      m_canvas.Rectangle(x, y + sz - s2, x + s2 - 1, y + sz - 1, c);
     }

   void              DrawRetroThemeIcon(const int cx, const int cy, const bool dark, const color ink, const color bg)
     {
      if(dark)
        {
         int csz = MathMax(2, S(3));
         m_canvas.FillRectangle(cx - csz, cy - csz, cx + csz, cy + csz, ClrA(ink, 255));
         int d1 = S(5), d2 = S(7), p = MathMax(1, S(1));
         m_canvas.FillRectangle(cx - p / 2, cy - d2, cx + p / 2, cy - d1, ClrA(ink, 255));
         m_canvas.FillRectangle(cx - p / 2, cy + d1, cx + p / 2, cy + d2, ClrA(ink, 255));
         m_canvas.FillRectangle(cx - d2, cy - p / 2, cx - d1, cy + p / 2, ClrA(ink, 255));
         m_canvas.FillRectangle(cx + d1, cy - p / 2, cx + d2, cy + p / 2, ClrA(ink, 255));
         m_canvas.PixelSet(cx - d1, cy - d1, ClrA(ink, 255)); m_canvas.PixelSet(cx + d1, cy - d1, ClrA(ink, 255));
         m_canvas.PixelSet(cx - d1, cy + d1, ClrA(ink, 255)); m_canvas.PixelSet(cx + d1, cy + d1, ClrA(ink, 255));
        }
      else
        {
         DrawCircleAA(cx, cy, SD(5.8), ClrA(ink, 255));
         DrawCircleAA(cx + SD(2.6), cy - SD(1.8), SD(4.6), ClrA(bg, 255));
        }
     }

   void              DrawRetroCheckbox(const int x, const int y, const int sz, const bool checked, const QVT_ThemePalette &pal)
     {
      FillBox(x, y, sz, sz, checked ? pal.teal : pal.raised, pal.border, pal.inner_bw > 0 ? 2 : 1);
      if(checked)
        {
         uint wc = ClrA(C'255,250,244', 255);
         int t = MathMax(2, S(2));
         m_canvas.LineThick(x + sz / 4, y + sz / 2 + 1, x + sz * 7 / 16, y + sz * 3 / 4 - 1, wc, t, UINT_MAX, LINE_END_SQUARE);
         m_canvas.LineThick(x + sz * 7 / 16, y + sz * 3 / 4 - 1, x + sz * 3 / 4, y + sz * 5 / 16, wc, t, UINT_MAX, LINE_END_SQUARE);
        }
     }

   void              DrawPixelFloppy(const int x, const int y, const int sz, const color body, const color rim)
     {
      FillBox(x, y, sz, sz, body, rim, 1);
      m_canvas.FillRectangle(x + 3, y + 1, x + sz - 4, y + sz / 3, ClrA(C'255,250,244', 255));
      m_canvas.FillRectangle(x + 3, y + sz * 2 / 3, x + sz - 4, y + sz - 2, ClrA(rim, 255));
     }

   void              DrawSegmentedBar(const int x, const int y, const int w, const int h,
                                      const double ratio, const bool dark, const QVT_ThemePalette &pal)
     {
      FillBox(x, y, w, h, dark ? pal.card_bg : pal.recessed, dark ? pal.divider : pal.border, dark ? 1 : 2);
      int segs = 22, pad = MathMax(3, S(4)), gap = MathMax(2, S(2));
      int bw = MathMax(2, (w - pad * 2 - gap * (segs - 1)) / segs);
      int filled = (int)MathRound(MathMin(1.0, MathMax(0.0, ratio)) * segs);
      color fc = (ratio >= 0.90) ? pal.led_crit : ((ratio >= 0.65) ? pal.accent : pal.led_safe);
      for(int i = 0; i < segs; i++)
        {
         int bx = x + pad + i * (bw + gap);
         m_canvas.FillRectangle(bx, y + pad, bx + bw - 1, y + h - pad - 1, ClrA((i < filled) ? fc : pal.track_bg, 255));
        }
     }

   void              DrawTextStr(const int x, const int y, const string txt, const string font,
                                 const double pt, const bool bold, const color clr, const uint align = TA_LEFT | TA_TOP)
     {
      m_canvas.FontSet(font, -(int)MathRound(FPt(pt) * 10.0), bold ? FW_BOLD : FW_NORMAL, 0);
      m_canvas.TextOut(x, y, txt, ClrA(clr, 255), align);
     }

   color             StatusColor(const ENUM_VETO_STATE st, const QVT_ThemePalette &pal) const
     {
      if(st == VETO_STATE_STANDBY)       return pal.led_standby;
      if(st == VETO_STATE_ALGO_OFF)      return pal.led_warn;
      if(st == VETO_STATE_WARNING)       return pal.led_warn;
      if(st == VETO_STATE_LOCKED_PROFIT) return pal.led_safe;
      if(st == VETO_STATE_LOCKED_TILT)   return pal.led_warn;
      if(QVT_IsLocked(st))               return pal.led_crit;
      return pal.led_safe;
     }

   color             StatusSoftBg(const ENUM_VETO_STATE st, const QVT_ThemePalette &pal) const
     {
      if(st == VETO_STATE_STANDBY)       return pal.recessed;
      if(st == VETO_STATE_ALGO_OFF)      return pal.warn_soft;
      if(st == VETO_STATE_WARNING)       return pal.warn_soft;
      if(st == VETO_STATE_LOCKED_PROFIT) return pal.safe_soft;
      if(st == VETO_STATE_LOCKED_TILT)   return pal.warn_soft;
      if(QVT_IsLocked(st))               return pal.crit_soft;
      return pal.safe_soft;
     }

   string            Clip(const string s, const int max_c) const
     { return (StringLen(s) <= max_c) ? s : (StringSubstr(s, 0, MathMax(1, max_c - 2)) + ".."); }

   void              GetContactRow(const int idx, string &lbl, string &display_val, string &copy_val) const
     {
      switch(idx)
        {
         case 0: lbl = "Website";  display_val = QVT_CONTACT_WEBSITE;  copy_val = QVT_BRAND_URL; break;
         case 1: lbl = "GitHub";   display_val = QVT_CONTACT_GITHUB;   copy_val = "https://" + QVT_CONTACT_GITHUB; break;
         case 2: lbl = "Email";    display_val = QVT_CONTACT_EMAIL;    copy_val = QVT_CONTACT_EMAIL; break;
         case 3: lbl = "Telegram"; display_val = QVT_CONTACT_TELEGRAM; copy_val = QVT_CONTACT_TELEGRAM; break;
         case 4: lbl = "Discord";  display_val = QVT_CONTACT_DISCORD;  copy_val = QVT_CONTACT_DISCORD; break;
         default:lbl = "X";        display_val = QVT_CONTACT_X;        copy_val = QVT_CONTACT_X; break;
        }
     }

   void              ClampOrigin(int &ox, int &oy, const int w, const int h) const
     {
      long cw = ChartGetInteger(m_chart_id, CHART_WIDTH_IN_PIXELS, 0);
      long ch = ChartGetInteger(m_chart_id, CHART_HEIGHT_IN_PIXELS, 0);
      if(cw <= 100) cw = 1280; if(ch <= 80) ch = 720;
      ox = (int)MathMax(4, MathMin((long)cw - w - 4, ox));
      oy = (int)MathMax(4, MathMin((long)ch - h - 4, oy));
     }

   void              ResolveOrigin(const int w, const int h)
     {
      if(m_collapsed && m_circle_x >= 0 && m_circle_y >= 0) { m_origin_x = m_circle_x; m_origin_y = m_circle_y; }
      else if(!m_collapsed && m_panel_x >= 0 && m_panel_y >= 0) { m_origin_x = m_panel_x; m_origin_y = m_panel_y; }
      else
        {
         long cw = ChartGetInteger(m_chart_id, CHART_WIDTH_IN_PIXELS, 0);
         long ch = ChartGetInteger(m_chart_id, CHART_HEIGHT_IN_PIXELS, 0);
         if(cw <= 100) cw = 1280; if(ch <= 80) ch = 720;
         int ox = S(m_offset_x), oy = S(m_offset_y);
         m_origin_x = (m_corner == HUD_TR || m_corner == HUD_BR) ? (int)(cw - w - ox) : ox;
         m_origin_y = (m_corner == HUD_BL || m_corner == HUD_BR) ? (int)(ch - h - oy) : oy;
        }
      ClampOrigin(m_origin_x, m_origin_y, w, h);
     }

   void              RepositionEditsOnly()
     {
      if(m_edits_visible)
        {
         if(ObjectFind(m_chart_id, m_ed_risk_name) >= 0) { ObjectSetInteger(m_chart_id, m_ed_risk_name, OBJPROP_XDISTANCE, m_origin_x + m_layout.ed_risk.x); ObjectSetInteger(m_chart_id, m_ed_risk_name, OBJPROP_YDISTANCE, m_origin_y + m_layout.ed_risk.y); }
         if(ObjectFind(m_chart_id, m_ed_sl_name) >= 0)   { ObjectSetInteger(m_chart_id, m_ed_sl_name, OBJPROP_XDISTANCE, m_origin_x + m_layout.ed_sl.x); ObjectSetInteger(m_chart_id, m_ed_sl_name, OBJPROP_YDISTANCE, m_origin_y + m_layout.ed_sl.y); }
        }
      if(m_copy_edit_visible && ObjectFind(m_chart_id, m_ed_copy_name) >= 0)
        { ObjectSetInteger(m_chart_id, m_ed_copy_name, OBJPROP_XDISTANCE, m_origin_x + m_layout.ed_copy.x); ObjectSetInteger(m_chart_id, m_ed_copy_name, OBJPROP_YDISTANCE, m_origin_y + m_layout.ed_copy.y); }
     }

   bool              EnsureCanvas(const int w, const int h)
     {
      ResolveOrigin(w, h);
      if(!m_canvas_ready)
        {
         if(!m_canvas.CreateBitmapLabel(m_chart_id, 0, m_canvas_name, m_origin_x, m_origin_y, w, h, COLOR_FORMAT_ARGB_NORMALIZE))
            return false;
         ObjectSetInteger(m_chart_id, m_canvas_name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(m_chart_id, m_canvas_name, OBJPROP_BACK, false);
         ObjectSetInteger(m_chart_id, m_canvas_name, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(m_chart_id, m_canvas_name, OBJPROP_HIDDEN, true);
         ObjectSetInteger(m_chart_id, m_canvas_name, OBJPROP_ZORDER, 10);
         m_canvas_w = w; m_canvas_h = h; m_canvas_ready = true;
        }
      else if(m_canvas_w != w || m_canvas_h != h)
        {
         if(!m_canvas.Resize(w, h)) return false;
         m_canvas_w = w; m_canvas_h = h;
        }
      ObjectSetInteger(m_chart_id, m_canvas_name, OBJPROP_XDISTANCE, m_origin_x);
      ObjectSetInteger(m_chart_id, m_canvas_name, OBJPROP_YDISTANCE, m_origin_y);
      return true;
     }

   void              HideTradeEdits()
     {
      if(!m_edits_visible && ObjectFind(m_chart_id, m_ed_risk_name) < 0 && ObjectFind(m_chart_id, m_ed_sl_name) < 0) return;
      if(ObjectFind(m_chart_id, m_ed_risk_name) >= 0) ObjectDelete(m_chart_id, m_ed_risk_name);
      if(ObjectFind(m_chart_id, m_ed_sl_name) >= 0)   ObjectDelete(m_chart_id, m_ed_sl_name);
      m_edits_visible = false;
     }

   void              HideCopyEdit()
     {
      if(!m_copy_edit_visible && ObjectFind(m_chart_id, m_ed_copy_name) < 0) return;
      if(ObjectFind(m_chart_id, m_ed_copy_name) >= 0) ObjectDelete(m_chart_id, m_ed_copy_name);
      m_copy_edit_visible = false;
     }

   void              SyncEdit(const string name, const QVT_Rect &rc, const string txt,
                              const int font_pt, const bool align_left, const QVT_ThemePalette &pal)
     {
      if(ObjectFind(m_chart_id, name) < 0)
        {
         ObjectCreate(m_chart_id, name, OBJ_EDIT, 0, 0, 0);
         ObjectSetInteger(m_chart_id, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(m_chart_id, name, OBJPROP_ALIGN, align_left ? ALIGN_LEFT : ALIGN_CENTER);
         ObjectSetString(m_chart_id, name, OBJPROP_FONT, "Consolas");
         ObjectSetInteger(m_chart_id, name, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(m_chart_id, name, OBJPROP_HIDDEN, true);
         ObjectSetInteger(m_chart_id, name, OBJPROP_ZORDER, 20);
         ObjectSetString(m_chart_id, name, OBJPROP_TEXT, txt);
        }
      ObjectSetInteger(m_chart_id, name, OBJPROP_FONTSIZE, font_pt);
      ObjectSetInteger(m_chart_id, name, OBJPROP_XDISTANCE, m_origin_x + rc.x);
      ObjectSetInteger(m_chart_id, name, OBJPROP_YDISTANCE, m_origin_y + rc.y);
      ObjectSetInteger(m_chart_id, name, OBJPROP_XSIZE, rc.w);
      ObjectSetInteger(m_chart_id, name, OBJPROP_YSIZE, rc.h);
      ObjectSetInteger(m_chart_id, name, OBJPROP_BGCOLOR, pal.edit_bg);
      ObjectSetInteger(m_chart_id, name, OBJPROP_COLOR, pal.ink_primary);
      ObjectSetInteger(m_chart_id, name, OBJPROP_BORDER_COLOR, (pal.inner_bw > 0) ? pal.border : pal.divider);
     }

   void              UpdateEditTexts()
     {
      if(ObjectFind(m_chart_id, m_ed_risk_name) >= 0) ObjectSetString(m_chart_id, m_ed_risk_name, OBJPROP_TEXT, DoubleToString(m_base_risk_pct, 2));
      if(ObjectFind(m_chart_id, m_ed_sl_name) >= 0)   ObjectSetString(m_chart_id, m_ed_sl_name, OBJPROP_TEXT, DoubleToString(m_sl_pts, 0));
     }

   ENUM_QVT_HIT_ID   HitTest(const int cx, const int cy) const
     {
      int lx = cx - m_origin_x, ly = cy - m_origin_y;
      if(m_collapsed) return m_layout.r[HIT_COLLAPSE_CIRCLE].Contains(lx, ly) ? HIT_COLLAPSE_CIRCLE : HIT_NONE;
      for(int i = HIT_BTN_PIN; i < HIT_COUNT; i++)
         if(m_layout.r[i].Contains(lx, ly)) return (ENUM_QVT_HIT_ID)i;
      if(m_layout.r[HIT_HEADER_DRAG].Contains(lx, ly)) return HIT_HEADER_DRAG;
      return HIT_NONE;
     }

   void              ProcessHit(const ENUM_QVT_HIT_ID hit, const ENUM_VETO_STATE eff_st, QVT_UIEvents &ev)
     {
      if(hit == HIT_NONE || hit == HIT_HEADER_DRAG) return;
      ulong now_ms = GetTickCount64();
      if(m_last_click_ms > 0 && (now_ms - m_last_click_ms) < QVT_CLICK_DEBOUNCE_MS) return;
      m_last_click_ms = now_ms; m_flash_hit = hit; m_flash_until_ms = now_ms + 130;

      if(hit >= HIT_COPY_0 && hit <= HIT_COPY_5)
        {
         int idx = (int)(hit - HIT_COPY_0);
         string lbl = "", dval = "", cval = "";
         GetContactRow(idx, lbl, dval, cval);
         m_copy_bar_active = true;
         m_copy_label      = lbl;
         m_copy_value      = cval;
         if(ObjectFind(m_chart_id, m_ed_copy_name) >= 0)
            ObjectSetString(m_chart_id, m_ed_copy_name, OBJPROP_TEXT, cval);
         PrintFormat("QUANTIUM COPY [%s]: %s", lbl, cval);
         m_last_sig = "";
         return;
        }

      switch(hit)
        {
         case HIT_COLLAPSE_CIRCLE: m_collapsed = false; ev.toggle_collapse = true; break;
         case HIT_BTN_COLLAPSE:    m_collapsed = true; m_kill_armed = false; m_copy_bar_active = false; ev.toggle_collapse = true; break;
         case HIT_BTN_PIN:         m_pinned = !m_pinned; ev.toggle_pin = true; break;
         case HIT_BTN_THEME:       m_theme = (m_theme == THEME_LIGHT) ? THEME_DARK : THEME_LIGHT; ev.toggle_theme = true; break;
         case HIT_BTN_INFO:        m_tab = (m_tab == TAB_ABOUT) ? TAB_VETO : TAB_ABOUT; m_kill_armed = false; if(m_tab != TAB_ABOUT) m_copy_bar_active = false; break;
         case HIT_TAB_VETO:        m_tab = TAB_VETO; m_copy_bar_active = false; break;
         case HIT_TAB_TRADE:       m_tab = TAB_TRADE; m_kill_armed = false; m_copy_bar_active = false; ev.calc_changed = true; break;
         case HIT_TAB_ABOUT:       m_tab = TAB_ABOUT; m_kill_armed = false; break;
         case HIT_TOGGLE_AUTO_BE:  ev.toggle_auto_be = true; break;
         case HIT_TOGGLE_SL_GUARD: ev.toggle_sl_guard = true; break;
         case HIT_BTN_PARTIAL:     ev.toggle_partial_1r = true; break;
         case HIT_BTN_LINES:       ev.toggle_lines = true; break;
         case HIT_BTN_MKT:         ev.snap_market = true; break;
         case HIT_BTN_BUY:         ev.click_buy = true; break;
         case HIT_BTN_SELL:        ev.click_sell = true; break;
         case HIT_BTN_HALT:
            if(QVT_IsLocked(eff_st)) break;
            if(!m_kill_armed) { m_kill_armed = true; m_kill_arm_ms = now_ms; }
            else if(CanConfirmHaltPure(m_kill_armed, now_ms, m_kill_arm_ms, QVT_HALT_MIN_GAP_MS))
              { m_kill_armed = false; ev.kill_confirmed = true; }
            break;
         case HIT_RISK_MINUS: m_base_risk_pct = MathMax(0.05, NormalizeDouble(m_base_risk_pct - 0.25, 2)); UpdateEditTexts(); ev.calc_changed = true; break;
         case HIT_RISK_PLUS:  m_base_risk_pct = MathMin(10.0, NormalizeDouble(m_base_risk_pct + 0.25, 2)); UpdateEditTexts(); ev.calc_changed = true; break;
         case HIT_SL_MINUS:   m_sl_pts = MathMax(10.0, MathRound(m_sl_pts - 50.0)); UpdateEditTexts(); ev.calc_changed = true; break;
         case HIT_SL_PLUS:    m_sl_pts = MathMin(100000.0, MathRound(m_sl_pts + 50.0)); UpdateEditTexts(); ev.calc_changed = true; break;
         case HIT_PRESET_025: m_base_risk_pct = 0.25; UpdateEditTexts(); ev.calc_changed = true; break;
         case HIT_PRESET_050: m_base_risk_pct = 0.50; UpdateEditTexts(); ev.calc_changed = true; break;
         case HIT_PRESET_100: m_base_risk_pct = 1.00; UpdateEditTexts(); ev.calc_changed = true; break;
         default: break;
        }
      m_last_click_ms = GetTickCount64();
      m_last_sig = "";
     }

public:
   // Single authoritative click gate: only MOUSE_MOVE release while not dragging passes.
   static bool       CanAcceptClickPure(const int event_id, const bool prev_down, const bool curr_down,
                                        const bool is_dragging, const ulong now_ms,
                                        const ulong last_click_ms, const ulong debounce_ms)
     {
      if(event_id != CHARTEVENT_MOUSE_MOVE) return false;
      if(!prev_down || curr_down || is_dragging) return false;
      if(last_click_ms > 0 && now_ms >= last_click_ms && (now_ms - last_click_ms) < debounce_ms) return false;
      return true;
     }

   // Requires a separate physical click at least min_gap_ms after arming HALT.
   static bool       CanConfirmHaltPure(const bool is_armed, const ulong now_ms,
                                        const ulong arm_ms, const ulong min_gap_ms)
     {
      return (is_armed && now_ms >= arm_ms && (now_ms - arm_ms) >= min_gap_ms);
     }

   // Refreshes debounce stamp AFTER synchronous actions (e.g. OrderSend) complete.
   void              MarkActionComplete()
     {
      m_last_click_ms = GetTickCount64();
     }
   // Pure universal viewport + DPI adaptive scaler (unit-testable in Test 16!)
   static double     ComputeOptimalUiScalePure(const int dpi, const long chart_w, const long chart_h,
                                               const double base_w = QVT_BASE_PANEL_W,
                                               const double base_h = QVT_BASE_PANEL_H)
     {
      double dpi_s = MathMax(1.0, MathMin(2.0, (double)((dpi > 0) ? dpi : 96) / 96.0));
      if(chart_w <= 200 || chart_h <= 200)
         return MathMin(dpi_s, 1.35);
      double max_h_s = ((double)chart_h * 0.62) / base_h;
      double max_w_s = ((double)chart_w * 0.44) / base_w;
      return MathMax(0.85, MathMin(dpi_s, MathMin(max_h_s, max_w_s)));
     }

   static double     ComputeOptimalUiScale(const long chart_id)
     {
      int  dpi = (int)TerminalInfoInteger(TERMINAL_SCREEN_DPI);
      long cw  = ChartGetInteger(chart_id, CHART_WIDTH_IN_PIXELS, 0);
      long ch  = ChartGetInteger(chart_id, CHART_HEIGHT_IN_PIXELS, 0);
      return ComputeOptimalUiScalePure(dpi, cw, ch);
     }

   // Pure pin-lock drag guard.
   static bool       CanStartDragPure(const ENUM_QVT_HIT_ID hit, const bool is_pinned)
     {
      if(is_pinned) return false;
      return (hit == HIT_HEADER_DRAG || hit == HIT_COLLAPSE_CIRCLE);
     }

   static void       ComputeLayoutPure(const bool collapsed, const ENUM_UI_TAB tab,
                                       const double scale, QVT_UILayout &out)
     {
      out.Reset();
      if(collapsed)
        {
         int box = Sc(68, scale);
         out.card.Set(0, 0, box, box);
         out.r[HIT_COLLAPSE_CIRCLE].Set(Sc(2, scale), Sc(2, scale), Sc(64, scale), Sc(64, scale));
         return;
        }

      int pw = Sc((int)QVT_BASE_PANEL_W, scale), ph = Sc((int)QVT_BASE_PANEL_H, scale);
      int pad = Sc(18, scale), x0 = pad, iw = pw - pad * 2, tb_h = Sc(38, scale);
      out.card.Set(0, 0, pw, ph);
      out.r[HIT_HEADER_DRAG].Set(0, 0, pw, tb_h);

      int bsz = Sc(26, scale), by_t = (tb_h - bsz) / 2, bgp = Sc(5, scale);
      int x_info = pw - Sc(8, scale) - bsz;
      int x_min  = x_info - bgp - bsz;
      int x_thm  = x_min  - bgp - bsz;
      int x_pin  = x_thm  - bgp - bsz;
      out.r[HIT_BTN_INFO].Set(x_info, by_t, bsz, bsz);
      out.r[HIT_BTN_COLLAPSE].Set(x_min, by_t, bsz, bsz);
      out.r[HIT_BTN_THEME].Set(x_thm, by_t, bsz, bsz);
      out.r[HIT_BTN_PIN].Set(x_pin, by_t, bsz, bsz);

      int tab_y = tb_h + Sc(8, scale), tab_h = Sc(30, scale), tw = Sc(86, scale);
      out.r[HIT_TAB_VETO].Set(x0, tab_y, tw, tab_h);
      out.r[HIT_TAB_TRADE].Set(x0 + tw - 1, tab_y, tw, tab_h);
      out.r[HIT_TAB_ABOUT].Set(x0 + (tw - 1) * 2, tab_y, tw, tab_h);

      int body_y = tab_y + tab_h;
      if(tab == TAB_ABOUT)
        {
         int cy = body_y + Sc(12, scale);
         int csz = Sc(24, scale);
         for(int i = 0; i < 6; i++)
            out.r[HIT_COPY_0 + i].Set(x0 + iw - Sc(14, scale) - csz, cy + Sc(88, scale) + i * Sc(30, scale), csz, csz);
         out.ed_copy.Set(x0 + Sc(14, scale), cy + Sc(296, scale), iw - Sc(28, scale), Sc(32, scale));
        }
      else if(tab == TAB_VETO)
        {
         out.hero.Set(x0, body_y + Sc(12, scale), iw, Sc(120, scale));
         int fy = ph - Sc(58, scale);
         out.r[HIT_TOGGLE_AUTO_BE].Set(x0, fy + Sc(8, scale), Sc(104, scale), Sc(34, scale));
         out.r[HIT_TOGGLE_SL_GUARD].Set(x0 + Sc(114, scale), fy + Sc(8, scale), Sc(112, scale), Sc(34, scale));
         int hw = Sc(190, scale);
         out.r[HIT_BTN_HALT].Set(x0 + iw - hw, fy + Sc(4, scale), hw, Sc(42, scale));
        }
      else
        {
         out.hero.Set(x0, body_y + Sc(12, scale), iw, Sc(100, scale));
         int r1y = body_y + Sc(126, scale), r2y = body_y + Sc(176, scale);
         int rh = Sc(40, scale), bw = Sc(40, scale), ew = Sc(126, scale);
         int pxp = x0 + iw - bw, ex = pxp - Sc(6, scale) - ew, mx = ex - Sc(6, scale) - bw;
         out.r[HIT_RISK_MINUS].Set(mx, r1y, bw, rh);
         out.ed_risk.Set(ex, r1y, ew, rh);
         out.r[HIT_RISK_PLUS].Set(pxp, r1y, bw, rh);
         out.r[HIT_SL_MINUS].Set(mx, r2y, bw, rh);
         out.ed_sl.Set(ex, r2y, ew, rh);
         out.r[HIT_SL_PLUS].Set(pxp, r2y, bw, rh);

         int ry = body_y + Sc(228, scale), phr = Sc(34, scale), gp = Sc(6, scale);
         int cx = x0, pw_p = Sc(64, scale);
         out.r[HIT_PRESET_025].Set(cx, ry, pw_p, phr); cx += pw_p + gp;
         out.r[HIT_PRESET_050].Set(cx, ry, pw_p, phr); cx += pw_p + gp;
         out.r[HIT_PRESET_100].Set(cx, ry, pw_p, phr); cx += pw_p + gp;
         int lw = Sc(74, scale);
         out.r[HIT_BTN_LINES].Set(cx, ry, lw, phr); cx += lw + gp;
         int mw = Sc(56, scale);
         out.r[HIT_BTN_MKT].Set(cx, ry, mw, phr); cx += mw + gp;
         out.r[HIT_BTN_PARTIAL].Set(cx, ry, (x0 + iw) - cx, phr);

         int fy = ph - Sc(58, scale), bgp2 = Sc(12, scale), bw2 = (iw - bgp2) / 2;
         out.r[HIT_BTN_BUY].Set(x0, fy + Sc(4, scale), bw2, Sc(42, scale));
         out.r[HIT_BTN_SELL].Set(x0 + bw2 + bgp2, fy + Sc(4, scale), bw2, Sc(42, scale));
        }
     }

                     CQVTConsoleUI()
     : m_chart_id(0), m_canvas_name(QVT_OBJ_PREFIX + "CANVAS"),
       m_ed_risk_name(QVT_OBJ_PREFIX + "ED_RISK"), m_ed_sl_name(QVT_OBJ_PREFIX + "ED_SL"),
       m_ed_copy_name(QVT_OBJ_PREFIX + "ED_COPY"),
       m_corner(HUD_TR), m_offset_x(18), m_offset_y(24), m_scale(1.0),
       m_origin_x(0), m_origin_y(0), m_canvas_w(0), m_canvas_h(0),
       m_panel_x(-1), m_panel_y(-1), m_circle_x(-1), m_circle_y(-1), m_canvas_ready(false),
       m_logo_c_w(0), m_logo_c_h(0), m_logo_w_w(0), m_logo_w_h(0),
       m_theme(THEME_LIGHT), m_tab(TAB_VETO), m_collapsed(false), m_pinned(false),
       m_kill_armed(false), m_kill_arm_ms(0),
       m_feedback_msg(""), m_feedback_is_err(false), m_feedback_until_ms(0),
       m_copy_bar_active(false), m_copy_label(""), m_copy_value(""),
       m_base_risk_pct(0.50), m_sl_pts(250.0), m_tp_pts(500.0),
       m_last_sig(""), m_edits_visible(false), m_copy_edit_visible(false),
       m_lmb_down(false), m_dragging(false), m_drag_is_circle(false),
       m_drag_start_mx(0), m_drag_start_my(0), m_drag_start_ox(0), m_drag_start_oy(0),
       m_mouse_x(0), m_mouse_y(0), m_saved_chart_scroll(true),
       m_last_click_ms(0), m_flash_hit(HIT_NONE), m_flash_until_ms(0)
     { m_layout.Reset(); }

   bool              LoadLogoResources(const string color_res, const string white_res)
     {
      bool ok_c = ResourceReadImage(color_res, m_logo_c_px, m_logo_c_w, m_logo_c_h);
      bool ok_w = ResourceReadImage(white_res, m_logo_w_px, m_logo_w_w, m_logo_w_h);
      return (ok_c && ok_w);
     }

   ENUM_UI_THEME     GetTheme() const       { return m_theme; }
   bool              IsCollapsed() const    { return m_collapsed; }
   bool              IsPinned() const       { return m_pinned; }
   double            GetBaseRiskPct() const { return m_base_risk_pct; }
   double            GetSlPts() const       { return m_sl_pts; }
   double            GetTpPts() const       { return m_tp_pts; }
   int               GetPanelX() const      { return m_panel_x; }
   int               GetPanelY() const      { return m_panel_y; }
   int               GetCircleX() const     { return m_circle_x; }
   int               GetCircleY() const     { return m_circle_y; }
   QVT_Rect          GetActiveRect() const  { QVT_Rect r; r.Set(m_origin_x, m_origin_y, m_canvas_w, m_canvas_h); return r; }

   void              SetDistancesFromLines(const double sl_pts, const double tp_pts)
     {
      double nsl = MathMax(10.0, sl_pts), ntp = MathMax(0.0, tp_pts);
      if(MathAbs(nsl - m_sl_pts) < 0.5 && MathAbs(ntp - m_tp_pts) < 0.5) return;
      m_sl_pts = nsl; m_tp_pts = ntp; UpdateEditTexts(); m_last_sig = "";
     }

   void              ShowFeedback(const string msg, const bool is_err, const ulong ttl_ms = 4000)
     { m_feedback_msg = msg; m_feedback_is_err = is_err; m_feedback_until_ms = GetTickCount64() + ttl_ms; m_last_sig = ""; }

   void              Init(const QVT_Config &cfg, const QVT_StateData &state,
                          const string color_res, const string white_res, const long chart_id = 0)
     {
      m_chart_id = chart_id; m_corner = cfg.hud_corner;
      m_offset_x = cfg.hud_offset_x; m_offset_y = cfg.hud_offset_y;
      m_theme = state.ui_theme; m_collapsed = state.ui_collapsed; m_pinned = state.ui_pinned;
      m_panel_x = state.panel_x; m_panel_y = state.panel_y;
      m_circle_x = state.circle_x; m_circle_y = state.circle_y;
      m_tab = TAB_VETO; m_kill_armed = false; m_copy_bar_active = false;
      m_scale = ComputeOptimalUiScale(m_chart_id);
      m_saved_chart_scroll = (ChartGetInteger(m_chart_id, CHART_MOUSE_SCROLL) != 0);
      ChartSetInteger(m_chart_id, CHART_EVENT_MOUSE_MOVE, true);
      LoadLogoResources(color_res, white_res);
      m_last_sig = "";
     }

   void              Destroy()
     {
      if(m_dragging) { ChartSetInteger(m_chart_id, CHART_MOUSE_SCROLL, m_saved_chart_scroll); m_dragging = false; }
      HideTradeEdits(); HideCopyEdit();
      if(m_canvas_ready) { m_canvas.Destroy(); m_canvas_ready = false; }
      ObjectsDeleteAll(m_chart_id, QVT_OBJ_PREFIX);
      ChartRedraw(m_chart_id);
     }

   void              HandleEvent(const int id, const long lparam, const double dparam,
                                 const string sparam, const ENUM_VETO_STATE eff_st, QVT_UIEvents &ev)
     {
      ev.Reset();
      if(id == CHARTEVENT_CHART_CHANGE)
        {
         m_scale = ComputeOptimalUiScale(m_chart_id);
         m_last_sig = "";
         return;
        }
      if(id == CHARTEVENT_OBJECT_ENDEDIT)
        {
         if(sparam == m_ed_risk_name) { m_base_risk_pct = MathMax(0.05, MathMin(10.0, StringToDouble(ObjectGetString(m_chart_id, m_ed_risk_name, OBJPROP_TEXT)))); UpdateEditTexts(); ev.calc_changed = true; m_last_sig = ""; }
         else if(sparam == m_ed_sl_name) { m_sl_pts = MathMax(10.0, MathMin(100000.0, StringToDouble(ObjectGetString(m_chart_id, m_ed_sl_name, OBJPROP_TEXT)))); UpdateEditTexts(); ev.calc_changed = true; m_last_sig = ""; }
         return;
        }
      if(id == CHARTEVENT_MOUSE_MOVE)
        {
         int mx = (int)lparam, my = (int)MathRound(dparam);
         m_mouse_x = mx; m_mouse_y = my;
         bool lmb = (((uint)StringToInteger(sparam)) & 1) != 0;
         if(lmb && !m_lmb_down)
           {
            ENUM_QVT_HIT_ID h = HitTest(mx, my);
            if(CanStartDragPure(h, m_pinned))
              { m_drag_is_circle = (h == HIT_COLLAPSE_CIRCLE); m_drag_start_mx = mx; m_drag_start_my = my; m_drag_start_ox = m_origin_x; m_drag_start_oy = m_origin_y; m_dragging = false; }
            else if(h >= HIT_BTN_PIN) { m_flash_hit = h; m_flash_until_ms = GetTickCount64() + 140; }
           }
         else if(lmb && m_lmb_down)
           {
            int dx = mx - m_drag_start_mx, dy = my - m_drag_start_my;
            if(!m_pinned && (m_drag_start_mx > 0 || m_drag_start_my > 0))
              {
               if(!m_dragging && (MathAbs(dx) >= QVT_DRAG_THRESHOLD_PX || MathAbs(dy) >= QVT_DRAG_THRESHOLD_PX))
                 {
                  ENUM_QVT_HIT_ID sh = HitTest(m_drag_start_mx, m_drag_start_my);
                  if(CanStartDragPure(sh, m_pinned))
                    { m_dragging = true; m_saved_chart_scroll = (ChartGetInteger(m_chart_id, CHART_MOUSE_SCROLL) != 0); ChartSetInteger(m_chart_id, CHART_MOUSE_SCROLL, false); }
                 }
               if(m_dragging)
                 {
                  int nx = m_drag_start_ox + dx, ny = m_drag_start_oy + dy;
                  ClampOrigin(nx, ny, m_canvas_w, m_canvas_h);
                  m_origin_x = nx; m_origin_y = ny;
                  ObjectSetInteger(m_chart_id, m_canvas_name, OBJPROP_XDISTANCE, m_origin_x);
                  ObjectSetInteger(m_chart_id, m_canvas_name, OBJPROP_YDISTANCE, m_origin_y);
                  RepositionEditsOnly(); ChartRedraw(m_chart_id);
                 }
              }
           }
         else if(!lmb && m_lmb_down)
           {
            if(m_dragging)
              {
               m_dragging = false; ChartSetInteger(m_chart_id, CHART_MOUSE_SCROLL, m_saved_chart_scroll);
               if(m_drag_is_circle) { m_circle_x = m_origin_x; m_circle_y = m_origin_y; ev.circle_moved = true; }
               else                 { m_panel_x  = m_origin_x; m_panel_y  = m_origin_y; ev.panel_moved  = true; }
              }
            if(CanAcceptClickPure(id, m_lmb_down, lmb, m_dragging, GetTickCount64(), m_last_click_ms, QVT_CLICK_DEBOUNCE_MS))
               ProcessHit(HitTest(mx, my), eff_st, ev);
            m_drag_start_mx = 0; m_drag_start_my = 0;
           }
         m_lmb_down = lmb;
         return;
        }
      // CHARTEVENT_CLICK and CHARTEVENT_OBJECT_CLICK are intentionally ignored for canvas buttons
      // so one physical click cannot fire duplicate events during blocking OrderSend() calls.
     }

   void              Update(const QVT_Config &cfg, const QVT_StateData &state,
                            const QVT_FirewallSnap &fw, const QVT_TrapSnap &trap,
                            const QVT_RiskCalcResult &calc, const ENUM_VETO_STATE eff_st,
                            const bool lines_on, const bool pending_mode,
                            const ENUM_ENTRY_KIND line_kind = ENTRY_BUY_MARKET)
     {
      QVT_ThemePalette pal; pal.Load(m_theme);
      bool dark = (m_theme == THEME_DARK);
      int rem_s = 0;
      if(m_kill_armed)
        {
         ulong el = GetTickCount64() - m_kill_arm_ms;
         if(el >= (ulong)QVT_KILL_CONFIRM_SEC * 1000) m_kill_armed = false;
         else rem_s = (int)MathCeil(((double)QVT_KILL_CONFIRM_SEC * 1000.0 - (double)el) / 1000.0);
        }
      bool fb_on = (StringLen(m_feedback_msg) > 0 && GetTickCount64() < m_feedback_until_ms);
      if(m_flash_hit != HIT_NONE && GetTickCount64() >= m_flash_until_ms) m_flash_hit = HIT_NONE;

      string sig = StringFormat("%.3f|%d|%d|%d|%d|%d|%d|%d|%d|%.2f|%.0f|%.2f|%.2f|%d|%d|%d|%d|%d|%s|%.2f|%.0f|%.2f|%.2f|%d|%d|%d|%d|%d|%d|%d|%s|%d|%s",
                                m_scale, (int)m_theme, (int)m_tab, (int)m_collapsed, (int)m_pinned, (int)eff_st, (int)m_kill_armed, rem_s, (int)m_flash_hit,
                                fw.daily_pnl_usd, fw.daily_buffer_usd, fw.daily_dd_pct, fw.total_dd_pct,
                                trap.spread_pts, fw.risk_tier_pct, state.veto_saved_lifetime,
                                fw.daily_trades_count, fw.consec_losses, trap.news_label,
                                m_base_risk_pct, m_sl_pts, calc.lots, fw.open_risk_pct,
                                (int)state.auto_be_enabled, (int)state.sl_guard_enabled,
                                (int)state.partial_1r_enabled, (int)lines_on, (int)pending_mode, (int)line_kind,
                                (int)fb_on, fb_on ? m_feedback_msg : "",
                                (int)m_copy_bar_active, m_copy_bar_active ? m_copy_label : "");
      if(sig == m_last_sig && m_canvas_ready) return;
      m_last_sig = sig;

      ComputeLayoutPure(m_collapsed, m_tab, m_scale, m_layout);

      //--- COLLAPSED STATE: ONLY floating orange circle + centered pure-white Fox-Q logo
      if(m_collapsed)
        {
         int box = m_layout.card.w;
         if(!EnsureCanvas(box, box)) return;
         HideTradeEdits(); HideCopyEdit();
         m_canvas.Erase(0);
         double cx = box * 0.5, cy = box * 0.5, r = SD(31.0);
         DrawCircleAA(cx, cy, r, ClrA(pal.accent, 255), ClrA(dark ? pal.border : QVT_L_BORDER, 255), dark ? 1.5 : 2.0);
         int lsz = (int)MathRound(r * 2.0 * 0.68);
         BlitLogo(m_logo_w_px, m_logo_w_w, m_logo_w_h, (int)MathRound(cx - lsz * 0.5), (int)MathRound(cy - lsz * 0.5), lsz, lsz, true);
         int dsz = MathMax(8, S(8));
         FillBox((int)MathRound(cx + r * 0.62 - dsz * 0.5), (int)MathRound(cy - r * 0.62 - dsz * 0.5), dsz, dsz,
                 StatusColor(eff_st, pal), dark ? pal.recessed : QVT_L_BORDER, dark ? 1 : 2);
         m_canvas.Update(true);
         return;
        }

      //--- EXPANDED WINDOW (Light: Retro Pixel-OS #faf1e8 | Dark: Calm Modern #2c3340/#1f252e)
      int pw = m_layout.card.w, ph = m_layout.card.h;
      int pad = S(18), x0 = pad, iw = pw - pad * 2, tb_h = S(38);
      if(!EnsureCanvas(pw, ph)) return;
      m_canvas.Erase(0);

      // Main Frame
      FillBox(0, 0, pw, ph, pal.card_bg, pal.border, pal.frame_bw);

      // Title Bar (Light: solid #fc6614 | Dark: calm #1f252e + 2px #fc6614 bottom hairline)
      if(dark)
        {
         m_canvas.FillRectangle(1, 1, pw - 2, tb_h - 1, ClrA(pal.title_bg, 255));
         m_canvas.FillRectangle(1, tb_h - 2, pw - 2, tb_h - 1, ClrA(pal.accent, 255));
        }
      else
         FillBox(0, 0, pw, tb_h, pal.title_bg, pal.border, 2);

      // Embedded color Fox-Q logo
      int lf = S(26), ly = (tb_h - lf) / 2;
      FillBox(S(8), ly, lf, lf, dark ? pal.card_bg : QVT_L_CARD, dark ? pal.divider : pal.border, dark ? 1 : 2);
      BlitLogo(m_logo_c_px, m_logo_c_w, m_logo_c_h, S(10), ly + S(2), lf - S(4), lf - S(4), false);
      DrawTextStr(S(42), tb_h / 2, "QUANTIUM_VETO", "Consolas", 12.0, true, pal.title_ink, TA_LEFT | TA_VCENTER);

      // 4 Title-Bar Controls: [Pin] [Theme] [_] [i]
      int cbw = dark ? 1 : 2;
      color cbg = dark ? pal.card_bg : pal.card_bg;
      color cbd = dark ? pal.divider : pal.border;

      QVT_Rect rp_btn = m_layout.r[HIT_BTN_PIN];
      FillRectObj(rp_btn, m_pinned ? pal.accent_soft : cbg, m_pinned ? pal.accent : cbd, cbw);
      DrawPinIcon(rp_btn.x + rp_btn.w / 2, rp_btn.y + rp_btn.h / 2, m_pinned, pal.ink_primary);

      QVT_Rect rt = m_layout.r[HIT_BTN_THEME];
      FillRectObj(rt, cbg, cbd, cbw);
      DrawRetroThemeIcon(rt.x + rt.w / 2, rt.y + rt.h / 2, dark, pal.ink_primary, cbg);

      QVT_Rect rm = m_layout.r[HIT_BTN_COLLAPSE];
      FillRectObj(rm, cbg, cbd, cbw);
      m_canvas.FillRectangle(rm.x + S(7), rm.y + rm.h - S(8), rm.x + rm.w - S(8), rm.y + rm.h - S(6), ClrA(pal.ink_primary, 255));

      QVT_Rect ri = m_layout.r[HIT_BTN_INFO];
      FillRectObj(ri, (m_tab == TAB_ABOUT) ? pal.accent : cbg, (m_tab == TAB_ABOUT) ? pal.accent_deep : cbd, cbw);
      DrawTextStr(ri.x + ri.w / 2, ri.y + ri.h / 2, "i", "Consolas", 12.0, true,
                  (m_tab == TAB_ABOUT) ? C'255,250,244' : pal.ink_primary, TA_CENTER | TA_VCENTER);

      // Browser-style Tabs: VETO | TRADE | ABOUT + DISK OK
      int tab_y = tb_h + S(8), tab_h = S(30), body_y = tab_y + tab_h;
      if(!dark) m_canvas.FillRectangle(0, body_y - 2, pw - 1, body_y - 1, ClrA(pal.border, 255));
      else      m_canvas.LineHorizontal(x0, x0 + iw, body_y - 1, ClrA(pal.divider, 255));

      string tnames[3] = {"VETO", "TRADE", "ABOUT"};
      ENUM_QVT_HIT_ID tids[3] = {HIT_TAB_VETO, HIT_TAB_TRADE, HIT_TAB_ABOUT};
      ENUM_UI_TAB tvals[3] = {TAB_VETO, TAB_TRADE, TAB_ABOUT};
      for(int i = 0; i < 3; i++)
        {
         bool act = (m_tab == tvals[i]);
         QVT_Rect tr = m_layout.r[tids[i]];
         FillBox(tr.x, tr.y, tr.w, tr.h, act ? pal.card_bg : pal.recessed, dark ? pal.divider : pal.border, dark ? 0 : 2);
         if(act && !dark) m_canvas.FillRectangle(tr.x + 2, tr.y + tr.h - 2, tr.x + tr.w - 3, tr.y + tr.h, ClrA(pal.card_bg, 255));
         if(act && dark)  m_canvas.FillRectangle(tr.x, tr.y + tr.h - 2, tr.x + tr.w - 1, tr.y + tr.h - 1, ClrA(pal.accent, 255));
         DrawTextStr(tr.x + tr.w / 2, tr.y + tr.h / 2, tnames[i], "Consolas", 10.5, true,
                     act ? pal.ink_primary : pal.ink_muted, TA_CENTER | TA_VCENTER);
        }

      int fl_sz = S(14);
      DrawPixelFloppy(x0 + iw - S(72), tab_y + (tab_h - fl_sz) / 2, fl_sz, pal.teal, dark ? pal.recessed : pal.border);
      DrawTextStr(x0 + iw - S(52), tab_y + tab_h / 2, "DISK OK", "Consolas", 10.0, true, pal.ink_muted, TA_LEFT | TA_VCENTER);

      //--- ABOUT TAB (6 links + Zero-DLL Copy Icons + Selectable Copy Bar)
      if(m_tab == TAB_ABOUT)
        {
         HideTradeEdits();
         int cy = body_y + S(12), ch = ph - body_y - S(26);
         FillBox(x0, cy, iw, ch, dark ? pal.recessed : pal.raised, pal.border, pal.inner_bw);
         int ls = S(46);
         FillBox(x0 + S(14), cy + S(14), ls, ls, pal.card_bg, dark ? pal.divider : pal.border, dark ? 1 : 2);
         BlitLogo(m_logo_c_px, m_logo_c_w, m_logo_c_h, x0 + S(16), cy + S(16), ls - S(4), ls - S(4), false);
         DrawTextStr(x0 + S(74), cy + S(29), QVT_BRAND_TITLE, "Consolas", 13.0, true, pal.ink_primary, TA_LEFT | TA_VCENTER);
         DrawTextStr(x0 + S(74), cy + S(50), QVT_BRAND_AUTHOR, "Consolas", 10.0, false, pal.accent, TA_LEFT | TA_VCENTER);
         m_canvas.LineHorizontal(x0 + S(14), x0 + iw - S(14), cy + S(74), ClrA(dark ? pal.divider : C'214,199,183', 255));

         for(int i = 0; i < 6; i++)
           {
            string lbl = "", dval = "", cval = "";
            GetContactRow(i, lbl, dval, cval);
            QVT_Rect rc_cp = m_layout.r[HIT_COPY_0 + i];
            int ry_i = rc_cp.y + rc_cp.h / 2;
            DrawTextStr(x0 + S(16), ry_i, lbl + ":", "Consolas", 10.5, true, pal.ink_muted, TA_LEFT | TA_VCENTER);
            DrawTextStr(x0 + S(100), ry_i, Clip(dval, 26), "Consolas", 10.5, true, pal.ink_primary, TA_LEFT | TA_VCENTER);
            FillRectObj(rc_cp, pal.card_bg, dark ? pal.divider : pal.border, dark ? 1 : 1);
            DrawCopyIcon(rc_cp.x + S(6), rc_cp.y + S(6), rc_cp.w - S(12), pal.ink_primary);
           }

         if(m_copy_bar_active)
           {
            DrawTextStr(x0 + S(14), cy + S(282),
                        StringFormat("READY [%s]: Click box -> Ctrl+A, Ctrl+C", m_copy_label),
                        "Consolas", 10.0, true, pal.teal, TA_LEFT | TA_VCENTER);
            SyncEdit(m_ed_copy_name, m_layout.ed_copy, m_copy_value, 10, true, pal);
            m_copy_edit_visible = true;
           }
         else
           {
            HideCopyEdit();
            DrawTextStr(x0 + iw / 2, cy + S(306), "Click any copy icon for quick link selection",
                        "Consolas", 10.0, false, pal.ink_muted, TA_CENTER | TA_VCENTER);
           }
         m_canvas.Update(true);
         return;
        }

      HideCopyEdit();

      if(m_tab == TAB_VETO)
        {
         HideTradeEdits();
         QVT_Rect hr = m_layout.hero;
         FillRectObj(hr, dark ? pal.recessed : pal.raised, pal.border, pal.inner_bw);
         string hval = (eff_st == VETO_STATE_STANDBY) ? "STANDBY" : QVT_FormatSignedMoney(fw.daily_pnl_usd, true);
         color hink = (eff_st == VETO_STATE_STANDBY) ? pal.ink_muted
                      : (fw.daily_pnl_usd < -0.01 ? pal.led_crit
                      : (fw.daily_pnl_usd > 0.01  ? pal.led_safe : pal.ink_primary));
         DrawTextStr(hr.x + S(16), hr.y + S(33), hval, "Consolas", 25.0, true, hink, TA_LEFT | TA_VCENTER);

         string pill_t = QVT_StatePillText(eff_st);
         int p_w = MathMax(S(110), StringLen(pill_t) * S(9) + S(26)), p_h = S(28);
         int p_x = hr.x + hr.w - S(14) - p_w, p_y = hr.y + S(18);
         FillBox(p_x, p_y, p_w, p_h, StatusSoftBg(eff_st, pal), pal.border, dark ? 0 : 2);
         DrawCircleAA(p_x + S(13), p_y + p_h * 0.5, SD(4.6), ClrA(StatusColor(eff_st, pal), 255), dark ? 0 : ClrA(pal.border, 255), dark ? 0.0 : 1.5);
         DrawTextStr(p_x + S(24), p_y + p_h / 2, pill_t, "Consolas", 10.0, true, pal.ink_primary, TA_LEFT | TA_VCENTER);

         DrawTextStr(hr.x + S(16), hr.y + S(66),
                     StringFormat("DAILY BUFFER %s  |  RESET %s", QVT_FormatMoney(fw.daily_buffer_usd, false), QVT_FormatHM(fw.reset_countdown_sec)),
                     "Consolas", 10.0, true, pal.ink_muted, TA_LEFT | TA_VCENTER);
         DrawSegmentedBar(hr.x + S(14), hr.y + hr.h - S(34), hr.w - S(28), S(22), fw.daily_progress, dark, pal);

         int m1y = body_y + S(144), m1h = S(58), gp = S(8);
         int w1 = (iw - gp * 2) * 37 / 100, w2 = w1, w3 = iw - gp * 2 - w1 - w2;
         FillBox(x0, m1y, w1, m1h, pal.recessed, pal.border, pal.inner_bw);
         DrawTextStr(x0 + S(10), m1y + S(16), "DAILY DD", "Consolas", 10.0, true, pal.ink_muted, TA_LEFT | TA_VCENTER);
         DrawTextStr(x0 + S(10), m1y + S(40), StringFormat("%.1f/%.1f%%", fw.daily_dd_pct, fw.effective_daily_cap_pct), "Consolas", 11.5, true, fw.daily_breached ? pal.led_crit : pal.ink_primary, TA_LEFT | TA_VCENTER);

         FillBox(x0 + w1 + gp, m1y, w2, m1h, pal.recessed, pal.border, pal.inner_bw);
         DrawTextStr(x0 + w1 + gp + S(10), m1y + S(16), "TOTAL DD", "Consolas", 10.0, true, pal.ink_muted, TA_LEFT | TA_VCENTER);
         DrawTextStr(x0 + w1 + gp + S(10), m1y + S(40), StringFormat("%.1f/%.1f%%", fw.total_dd_pct, fw.effective_total_cap_pct), "Consolas", 11.5, true, fw.total_breached ? pal.led_crit : pal.ink_primary, TA_LEFT | TA_VCENTER);

         FillBox(x0 + w1 + w2 + gp * 2, m1y, w3, m1h, trap.spread_blocked ? pal.accent_soft : pal.recessed, pal.border, pal.inner_bw);
         DrawTextStr(x0 + w1 + w2 + gp * 2 + S(10), m1y + S(16), "SPREAD", "Consolas", 10.0, true, pal.ink_muted, TA_LEFT | TA_VCENTER);
         DrawTextStr(x0 + w1 + w2 + gp * 2 + S(10), m1y + S(40), StringFormat("%d pts", trap.spread_pts), "Consolas", 11.5, true, trap.spread_blocked ? pal.led_crit : pal.ink_primary, TA_LEFT | TA_VCENTER);

         int m2y = body_y + S(212), m2h = S(52), hl = (iw - gp) / 2, hrw = iw - gp - hl;
         bool td = (fw.risk_tier_pct < 100);
         FillBox(x0, m2y, hl, m2h, td ? pal.accent_soft : pal.recessed, td ? pal.accent : pal.border, td ? (dark ? 1 : 2) : pal.inner_bw);
         DrawTextStr(x0 + S(10), m2y + S(15), "RISK TIER", "Consolas", 10.0, true, pal.ink_muted, TA_LEFT | TA_VCENTER);
         DrawTextStr(x0 + S(10), m2y + S(36), StringFormat("%d%% (%.2f%%)", fw.risk_tier_pct, m_base_risk_pct * fw.risk_tier_mult), "Consolas", 11.5, true, td ? pal.accent : pal.ink_primary, TA_LEFT | TA_VCENTER);

         FillBox(x0 + hl + gp, m2y, hrw, m2h, pal.recessed, pal.border, pal.inner_bw);
         DrawTextStr(x0 + hl + gp + S(10), m2y + S(15), "SAVED BY VETO", "Consolas", 10.0, true, pal.ink_muted, TA_LEFT | TA_VCENTER);
         DrawTextStr(x0 + hl + gp + S(10), m2y + S(36), StringFormat("%d BLOCKED", state.veto_saved_lifetime), "Consolas", 11.5, true, state.veto_saved_lifetime > 0 ? pal.teal : pal.ink_primary, TA_LEFT | TA_VCENTER);

         string mt = (cfg.max_daily_trades > 0) ? IntegerToString(cfg.max_daily_trades) : "-";
         string ms = (cfg.max_consec_losses > 0) ? IntegerToString(cfg.max_consec_losses) : "-";
         string fri = cfg.friday_flatten_enable ? StringFormat("FRI %02d:%02d", cfg.friday_flatten_hour, cfg.friday_flatten_min) : "FRI OFF";
         DrawTextStr(x0 + iw / 2, body_y + S(284),
                     StringFormat("NEWS %s | %s | TRD %d/%s | LOSS %d/%s", Clip(trap.news_label, 11), fri, fw.daily_trades_count, mt, fw.consec_losses, ms),
                     "Consolas", 10.0, true, pal.ink_muted, TA_CENTER | TA_VCENTER);

         int fy = ph - S(58);
         m_canvas.LineHorizontal(x0, x0 + iw, fy - S(4), ClrA(dark ? pal.divider : C'214,199,183', 255));

         QVT_Rect rbe = m_layout.r[HIT_TOGGLE_AUTO_BE];
         DrawRetroCheckbox(rbe.x, rbe.y + S(6), S(20), state.auto_be_enabled, pal);
         DrawTextStr(rbe.x + S(27), rbe.y + S(16), "AUTO-BE", "Consolas", 10.5, true, pal.ink_primary, TA_LEFT | TA_VCENTER);
         QVT_Rect rsl = m_layout.r[HIT_TOGGLE_SL_GUARD];
         DrawRetroCheckbox(rsl.x, rsl.y + S(6), S(20), state.sl_guard_enabled, pal);
         DrawTextStr(rsl.x + S(27), rsl.y + S(16), "SL-GUARD", "Consolas", 10.5, true, pal.ink_primary, TA_LEFT | TA_VCENTER);

         QVT_Rect rht = m_layout.r[HIT_BTN_HALT];
         if(QVT_IsLocked(eff_st))
           {
            FillRectObj(rht, pal.led_crit, pal.border, dark ? 0 : 2);
            DrawTextStr(rht.x + rht.w / 2, rht.y + rht.h / 2, QVT_StatePillText(eff_st), "Consolas", 11.0, true, C'255,250,244', TA_CENTER | TA_VCENTER);
           }
         else
           {
            color hbg = m_kill_armed ? pal.accent_deep : (m_flash_hit == HIT_BTN_HALT ? pal.accent_deep : pal.accent);
            FillRectObj(rht, hbg, dark ? pal.accent_deep : pal.border, dark ? 0 : 2);
            DrawTextStr(rht.x + rht.w / 2, rht.y + rht.h / 2,
                        m_kill_armed ? StringFormat("CONFIRM (%ds)", rem_s) : "HALT",
                        "Consolas", 12.0, true, C'255,250,244', TA_CENTER | TA_VCENTER);
           }
        }
      else
        {
         QVT_Rect hr = m_layout.hero;
         FillRectObj(hr, fb_on ? (m_feedback_is_err ? pal.crit_soft : pal.safe_soft) : (dark ? pal.recessed : pal.raised), pal.border, pal.inner_bw);
         DrawTextStr(hr.x + hr.w / 2, hr.y + S(36), calc.valid ? StringFormat("LOT %.2f", calc.lots) : "LOT N/A",
                     "Consolas", 26.0, true, calc.valid ? (calc.margin_ok ? pal.accent : pal.led_crit) : pal.ink_muted, TA_CENTER | TA_VCENTER);
         string rrs = (calc.rr_ratio > 0.01) ? StringFormat("1:%.1f", calc.rr_ratio) : "-";
         string sub = fb_on ? Clip(m_feedback_msg, 38)
                            : (!calc.valid && StringLen(calc.status_note) > 0
                               ? StringFormat("%s (Risk %.2f%%)", Clip(calc.status_note, 26), calc.effective_risk_pct)
                               : StringFormat("RISK %s (%.2f%%) | R:R %s | EXP %.1f/%.1f%%",
                                              QVT_FormatMoney(calc.max_risk_usd, false), calc.effective_risk_pct, rrs, fw.open_risk_pct, cfg.max_open_risk_pct));
         DrawTextStr(hr.x + hr.w / 2, hr.y + S(74), sub, "Consolas", 10.5, true,
                     fb_on ? (m_feedback_is_err ? pal.led_crit : pal.led_safe) : pal.ink_secondary, TA_CENTER | TA_VCENTER);

         DrawTextStr(x0, m_layout.r[HIT_RISK_MINUS].y + m_layout.r[HIT_RISK_MINUS].h / 2,
                     StringFormat("RISK %% (T%d%%)", fw.risk_tier_pct), "Consolas", 11.0, true, pal.ink_primary, TA_LEFT | TA_VCENTER);
         FillRectObj(m_layout.r[HIT_RISK_MINUS], dark ? pal.recessed : pal.raised, pal.border, pal.inner_bw);
         DrawTextStr(m_layout.r[HIT_RISK_MINUS].x + m_layout.r[HIT_RISK_MINUS].w / 2, m_layout.r[HIT_RISK_MINUS].y + m_layout.r[HIT_RISK_MINUS].h / 2, "-", "Consolas", 15.0, true, pal.ink_primary, TA_CENTER | TA_VCENTER);
         FillRectObj(m_layout.r[HIT_RISK_PLUS], dark ? pal.recessed : pal.raised, pal.border, pal.inner_bw);
         DrawTextStr(m_layout.r[HIT_RISK_PLUS].x + m_layout.r[HIT_RISK_PLUS].w / 2, m_layout.r[HIT_RISK_PLUS].y + m_layout.r[HIT_RISK_PLUS].h / 2, "+", "Consolas", 15.0, true, pal.ink_primary, TA_CENTER | TA_VCENTER);

         DrawTextStr(x0, m_layout.r[HIT_SL_MINUS].y + m_layout.r[HIT_SL_MINUS].h / 2, "SL (PTS)", "Consolas", 11.5, true, pal.ink_primary, TA_LEFT | TA_VCENTER);
         FillRectObj(m_layout.r[HIT_SL_MINUS], dark ? pal.recessed : pal.raised, pal.border, pal.inner_bw);
         DrawTextStr(m_layout.r[HIT_SL_MINUS].x + m_layout.r[HIT_SL_MINUS].w / 2, m_layout.r[HIT_SL_MINUS].y + m_layout.r[HIT_SL_MINUS].h / 2, "-", "Consolas", 15.0, true, pal.ink_primary, TA_CENTER | TA_VCENTER);
         FillRectObj(m_layout.r[HIT_SL_PLUS], dark ? pal.recessed : pal.raised, pal.border, pal.inner_bw);
         DrawTextStr(m_layout.r[HIT_SL_PLUS].x + m_layout.r[HIT_SL_PLUS].w / 2, m_layout.r[HIT_SL_PLUS].y + m_layout.r[HIT_SL_PLUS].h / 2, "+", "Consolas", 15.0, true, pal.ink_primary, TA_CENTER | TA_VCENTER);

         int ed_pt = (m_scale >= 1.25) ? 13 : 12;
         SyncEdit(m_ed_risk_name, m_layout.ed_risk, DoubleToString(m_base_risk_pct, 2), ed_pt, false, pal);
         SyncEdit(m_ed_sl_name,   m_layout.ed_sl,   DoubleToString(m_sl_pts, 0), ed_pt, false, pal);
         m_edits_visible = true;

         double pr[3] = {0.25, 0.50, 1.00};
         string pl[3] = {"0.25%", "0.50%", "1.00%"};
         ENUM_QVT_HIT_ID pid[3] = {HIT_PRESET_025, HIT_PRESET_050, HIT_PRESET_100};
         for(int i = 0; i < 3; i++)
           {
            bool act = (MathAbs(m_base_risk_pct - pr[i]) < 0.005);
            QVT_Rect rp = m_layout.r[pid[i]];
            FillRectObj(rp, act ? pal.accent : pal.recessed, pal.border, pal.inner_bw);
            DrawTextStr(rp.x + rp.w / 2, rp.y + rp.h / 2, pl[i], "Consolas", 10.5, true, act ? C'255,250,244' : pal.ink_primary, TA_CENTER | TA_VCENTER);
           }
         QVT_Rect rln = m_layout.r[HIT_BTN_LINES];
         FillRectObj(rln, lines_on ? pal.accent : (dark ? pal.recessed : pal.raised), pal.border, pal.inner_bw);
         DrawTextStr(rln.x + rln.w / 2, rln.y + rln.h / 2, "LINES", "Consolas", 10.5, true, lines_on ? C'255,250,244' : pal.ink_primary, TA_CENTER | TA_VCENTER);

         QVT_Rect rmkt = m_layout.r[HIT_BTN_MKT];
         bool mk_hi = (lines_on && !pending_mode);
         FillRectObj(rmkt, mk_hi ? (dark ? pal.accent_deep : pal.ink_primary) : (dark ? pal.recessed : pal.raised), pal.border, pal.inner_bw);
         DrawTextStr(rmkt.x + rmkt.w / 2, rmkt.y + rmkt.h / 2, "MKT", "Consolas", 10.5, true, mk_hi ? C'255,250,244' : pal.ink_primary, TA_CENTER | TA_VCENTER);

         QVT_Rect rp1 = m_layout.r[HIT_BTN_PARTIAL];
         FillRectObj(rp1, state.partial_1r_enabled ? pal.teal : (dark ? pal.recessed : pal.raised), pal.border, pal.inner_bw);
         DrawTextStr(rp1.x + rp1.w / 2, rp1.y + rp1.h / 2, "P1R", "Consolas", 10.5, true, state.partial_1r_enabled ? C'255,250,244' : pal.ink_primary, TA_CENTER | TA_VCENTER);

         int fy = ph - S(58);
         m_canvas.LineHorizontal(x0, x0 + iw, fy - S(4), ClrA(dark ? pal.divider : C'214,199,183', 255));

         bool line_is_buy = (line_kind == ENTRY_BUY_MARKET || line_kind == ENTRY_BUY_LIMIT || line_kind == ENTRY_BUY_STOP);
         bool buy_dim     = (lines_on && pending_mode && !line_is_buy);
         bool sell_dim    = (lines_on && pending_mode && line_is_buy);
         string buy_lbl   = (lines_on && line_is_buy)  ? QVT_EntryKindShort(line_kind) : "BUY";
         string sell_lbl  = (lines_on && !line_is_buy) ? QVT_EntryKindShort(line_kind) : "SELL";

         QVT_Rect rb = m_layout.r[HIT_BTN_BUY];
         color b_bg = buy_dim ? pal.recessed : (m_flash_hit == HIT_BTN_BUY ? pal.led_safe : pal.safe_soft);
         color b_bd = buy_dim ? (dark ? pal.divider : C'196,184,170') : pal.led_safe;
         color b_ik = buy_dim ? pal.ink_muted : (m_flash_hit == HIT_BTN_BUY ? C'255,250,244' : pal.ink_primary);
         FillRectObj(rb, b_bg, b_bd, dark ? 1 : 2);
         DrawTextStr(rb.x + rb.w / 2, rb.y + rb.h / 2, buy_lbl, "Consolas", 12.5, true, b_ik, TA_CENTER | TA_VCENTER);

         QVT_Rect rs = m_layout.r[HIT_BTN_SELL];
         color s_bg = sell_dim ? pal.recessed : (m_flash_hit == HIT_BTN_SELL ? pal.led_crit : pal.crit_soft);
         color s_bd = sell_dim ? (dark ? pal.divider : C'196,184,170') : pal.led_crit;
         color s_ik = sell_dim ? pal.ink_muted : (m_flash_hit == HIT_BTN_SELL ? C'255,250,244' : pal.ink_primary);
         FillRectObj(rs, s_bg, s_bd, dark ? 1 : 2);
         DrawTextStr(rs.x + rs.w / 2, rs.y + rs.h / 2, sell_lbl, "Consolas", 12.5, true, s_ik, TA_CENTER | TA_VCENTER);
        }

      m_canvas.Update(true);
     }
  };

#endif // __QVT_CONSOLE_UI_MQH__
//+------------------------------------------------------------------+
