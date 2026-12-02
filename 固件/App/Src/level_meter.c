/* level_meter.c —— 电平表：dBFS 峰值，快上慢下（每秒回落 20 dB），最高段保持 1 s（§16.4）。 */
#include <math.h>
#include "main.h"
#include "app_config.h"
#include "level_meter.h"

/* 12 段门限（dBFS）：−48 … −18 绿，−12、−9、−6 黄，−4、−2 橙，−0.5 红（削波） */
static const float k_thr[12] = { -48.f, -42.f, -36.f, -30.f, -24.f, -18.f, -12.f, -9.f, -6.f, -4.f, -2.f, -0.5f };

static float s_disp = -120.0f;     /* 显示电平 dB */
static float s_hold = -120.0f;     /* 峰值保持 dB */
static uint32_t s_hold_age;        /* 保持了多少 ms */

static uint32_t segs(float db)
{
  uint32_t n = 0;
  while (n < 12u && db >= k_thr[n]) n++;
  return n;
}

void meter_init(void)
{
  meter_write(0);
}

uint16_t meter_level_mask(float peak, bool active)
{
  if (!active) {
    s_disp = s_hold = -120.0f;
    s_hold_age = 0;
    return 0;
  }
  float db = (peak > 1e-6f) ? 20.0f * log10f(peak) : -120.0f;
  float fall = METER_RELEASE_DB_S * (float)METER_PERIOD_MS * 1e-3f;
  s_disp = (db > s_disp) ? db : fmaxf(db, s_disp - fall);
  if (db >= s_hold) {
    s_hold = db;
    s_hold_age = 0;
  } else if ((s_hold_age += METER_PERIOD_MS) >= METER_HOLD_MS) {
    s_hold = fmaxf(s_disp, s_hold - fall);
  }
  uint32_t n = segs(s_disp);
  uint32_t h = segs(s_hold);
  uint16_t mask = (uint16_t)((1u << n) - 1u);
  if (h > 0u) mask |= (uint16_t)(1u << (h - 1u));
  return mask;
}

void meter_write(uint16_t mask)
{
  mask &= 0x0FFFu;
  /* 低电平点亮：亮的段写复位位（BR），灭的段写置位位（BS） */
  GPIOE->BSRR = ((uint32_t)mask << 16) | (uint32_t)(~mask & 0x0FFFu);
}
