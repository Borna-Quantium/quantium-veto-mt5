//+------------------------------------------------------------------+
//|                                              QVT_AlertEngine.mqh |
//|                     QUANTIUM VETO v3.0 - Prop-Firm Risk Firewall |
//|                                    Copyright 2026, Borna/Quantium|
//+------------------------------------------------------------------+
#property strict

#ifndef __QVT_ALERT_ENGINE_MQH__
#define __QVT_ALERT_ENGINE_MQH__

#include "QVT_Types.mqh"

//+------------------------------------------------------------------+
//| Zero-Spam Edge-Triggered State-Transition Alert Engine           |
//+------------------------------------------------------------------+
class CQVTAlertEngine
  {
private:
   bool              m_sound_enabled;
   bool              m_dry_run_mode;
   bool              m_initialized;
   ENUM_VETO_STATE   m_latched_state;
   ulong             m_last_fire_ms;
   int               m_fire_count;

   bool              IsAlertable(const ENUM_VETO_STATE st) const
     {
      return (st == VETO_STATE_WARNING || QVT_IsLocked(st));
     }

   void              EmitOnce(const ENUM_VETO_STATE new_state, const string message)
     {
      m_fire_count++;
      if(m_dry_run_mode) return;
      PrintFormat("[VETO][ALERT-ONCE][%s] %s", QVT_StateToString(new_state), message);
      if(m_sound_enabled && MQLInfoInteger(MQL_TESTER) == 0)
         PlaySound((new_state == VETO_STATE_WARNING) ? "ok.wav" : "timeout.wav");
     }

public:
                     CQVTAlertEngine()
     : m_sound_enabled(false), m_dry_run_mode(false), m_initialized(false),
       m_latched_state(VETO_STATE_ARMED), m_last_fire_ms(0), m_fire_count(0) {}

   void              Init(const bool sound_enabled,
                          const ENUM_VETO_STATE initial_state,
                          const bool dry_run_mode = false)
     {
      m_sound_enabled = sound_enabled;
      m_dry_run_mode  = dry_run_mode;
      m_latched_state = initial_state;
      m_initialized   = true;
      m_last_fire_ms  = 0;
      m_fire_count    = 0;
     }

   int               GetFireCount() const { return m_fire_count; }

   bool              UpdateState(const ENUM_VETO_STATE new_state, const string message = "")
     {
      if(!m_initialized)
        {
         m_latched_state = new_state;
         m_initialized   = true;
         return false;
        }
      if(new_state == m_latched_state)
         return false;
      m_latched_state = new_state;
      if(!IsAlertable(new_state))
         return false;

      ulong now_ms = GetTickCount64();
      if(m_last_fire_ms > 0 && (now_ms - m_last_fire_ms) < QVT_ALERT_COOLDOWN_MS && !m_dry_run_mode)
         return false;
      m_last_fire_ms = now_ms;
      EmitOnce(new_state, (StringLen(message) > 0) ? message : QVT_StateToString(new_state));
      return true;
     }

   void              NotifyKillExecuted(const string summary)
     {
      m_latched_state = VETO_STATE_LOCKED_MANUAL;
      m_last_fire_ms  = GetTickCount64();
      EmitOnce(VETO_STATE_LOCKED_MANUAL, summary);
     }
  };

#endif // __QVT_ALERT_ENGINE_MQH__
//+------------------------------------------------------------------+
