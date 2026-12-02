/* cal_mode.c —— 两次法校准的状态机。endfire_cal 每 1 ms 喂一块原始 A、B（float、满量程 ±1）。 */
#include "main.h"
#include "app_config.h"
#include "cal_mode.h"
#include "cal_store.h"
#include "dsp_chain.h"
#include "endfire_cal.h"
#include "endfire_cal_combine.h"
#include "endfire_cal_initialize.h"

typedef enum { CAL_IDLE, CAL_ENTER, CAL_MEAS1, CAL_TURN, CAL_MEAS2, CAL_SAVE, CAL_OK, CAL_FAIL } cal_state_t;

static volatile cal_state_t s_state = CAL_IDLE;
static uint32_t s_t0;                  /* 当前状态开始的时刻（ms） */
static uint32_t s_blocks;              /* 当前测量已经喂了多少块（1 块 = 1 ms） */
static bool s_reset_pending;
static float s_g[2], s_tau[2];
static float s_gain, s_dt, s_m;
static uint8_t s_code;

static void go(cal_state_t st)
{
  s_state = st;
  s_t0 = HAL_GetTick();
  s_blocks = 0;
  s_reset_pending = (st == CAL_MEAS1 || st == CAL_MEAS2);
}

static void fail(uint8_t code)
{
  s_code = code;
  go(CAL_FAIL);
}

void cal_mode_init(void)
{
  endfire_cal_initialize();
  s_state = CAL_IDLE;
}

bool cal_mode_active(void) { return s_state != CAL_IDLE; }

void cal_mode_start(void)
{
  if (s_state == CAL_IDLE) go(CAL_ENTER);
}

void cal_mode_button(void)
{
  if (s_state == CAL_TURN) go(CAL_MEAS2);
  else if (s_state == CAL_OK || s_state == CAL_FAIL) go(CAL_IDLE);
}

void cal_mode_feed(const float *a, const float *b, bool mic_running)
{
  cal_state_t st = s_state;
  if (st != CAL_MEAS1 && st != CAL_MEAS2) return;
  if (!mic_running) { fail(6); return; }

  bool done = false;
  float g = 0.0f, tau = 0.0f, info[4];
  unsigned char status = 255;
  if (s_reset_pending) {                 /* 每次测量第一次调用先清零 */
    endfire_cal(a, b, true, &done, &g, &tau, &status, info);
    s_reset_pending = false;
  }
  endfire_cal(a, b, false, &done, &g, &tau, &status, info);
  s_blocks++;
  if (!done) return;

  if (status != 0) { fail(status); return; }
  int k = (st == CAL_MEAS1) ? 0 : 1;
  s_g[k] = g;
  s_tau[k] = tau;
  if (st == CAL_MEAS1) {
    go(CAL_TURN);
    return;
  }
  unsigned char cst = 255;
  endfire_cal_combine(s_g[0], s_tau[0], s_g[1], s_tau[1], &s_gain, &s_dt, &s_m, &cst);
  if (cst != 0) { fail(cst); return; }
  go(CAL_SAVE);                          /* 写 Flash 放到 cal_mode_tick 里做，不在处理音频的这一步里 */
}

void cal_mode_tick(void)
{
  uint32_t dt = HAL_GetTick() - s_t0;
  switch (s_state) {
    case CAL_ENTER:
      if (dt >= 300u) go(CAL_MEAS1);
      break;
    case CAL_TURN:
      if (dt >= CAL_TURN_TIMEOUT_MS) fail(7);
      break;
    case CAL_SAVE:
      if (cal_store_save(s_gain, s_dt, s_m)) {
        chain_set_cal(s_gain, s_dt);
        go(CAL_OK);
      } else {
        fail(8);
      }
      break;
    case CAL_OK:
      if (dt >= 1800u) go(CAL_IDLE);     /* 绿色段闪 3 下：亮 300 ms、灭 300 ms */
      break;
    case CAL_FAIL:
      if (dt >= 3000u) go(CAL_IDLE);
      break;
    default:
      break;
  }
}

uint16_t cal_mode_meter(void)
{
  uint32_t dt = HAL_GetTick() - s_t0;
  bool blink = ((dt / 250u) & 1u) == 0u;
  switch (s_state) {
    case CAL_ENTER:
      return 0x0FFF;                                       /* 全亮一下，表示进入校准 */
    case CAL_MEAS1:
    case CAL_MEAS2: {
      uint32_t n = (s_blocks * 12u) / CAL_MEAS_MS + 1u;    /* 进度条 */
      if (n > 12u) n = 12u;
      return (uint16_t)((1u << n) - 1u);
    }
    case CAL_TURN:
      return blink ? 0x0FFF : 0x0000;                      /* 整条闪：请转 180° 再短按降噪键 */
    case CAL_SAVE:
      return 0x0FFF;
    case CAL_OK:
      return (((dt / 300u) & 1u) == 0u) ? 0x003F : 0x0000; /* 绿色 1–6 段闪 */
    case CAL_FAIL: {
      uint16_t code = (uint16_t)((1u << (s_code > 11u ? 11u : s_code)) - 1u);
      return blink ? (uint16_t)(0x0800u | code) : 0x0800u; /* 红色第 12 段常亮，前面几段闪表示代码 */
    }
    default:
      return 0;
  }
}
