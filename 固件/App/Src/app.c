/* app.c —— 主流程。没有 RTOS：
 *   DFSDM 的 DMA 中断每 1 ms 标记一块数据 → 主循环取出来跑处理链 → 写进 TinyUSB 的 FIFO；
 *   主循环里同时跑 tud_task()，每 10 ms 轮询一次操作件，每 20 ms 刷新一次电平表。 */
#include "main.h"
#include "app.h"
#include "app_config.h"
#include "audio_in.h"
#include "cal_mode.h"
#include "cal_store.h"
#include "controls.h"
#include "dsp_chain.h"
#include "level_meter.h"
#include "usb_audio.h"

static uint32_t s_t_ctrl, s_t_meter;
static uint32_t s_mode_show_until;
static bool s_audio_ok;
static cal_values_t s_cal;

/* 调试用：接上调试器在 CubeIDE 的 Live Expressions 里看 g_app_debug。
 * proc_cycles 是处理一块（1 ms）花的 CPU 周期，399 360 周期 = 100 %。 */
typedef struct {
  uint32_t blocks;            /* 处理了多少块 */
  uint32_t overruns;          /* 主循环来不及、被 DMA 覆盖的块 */
  uint32_t proc_cycles_last;
  uint32_t proc_cycles_max;
  bool cal_valid;             /* Flash 里有没有校准值 */
} app_debug_t;
volatile app_debug_t g_app_debug;

static void cycle_counter_init(void)
{
  CoreDebug->DEMCR |= CoreDebug_DEMCR_TRCENA_Msk;
  DWT->LAR = 0xC5ACCE55u;     /* Cortex-M7 要先解锁 DWT */
  DWT->CYCCNT = 0;
  DWT->CTRL |= DWT_CTRL_CYCCNTENA_Msk;
}

void app_early_init(void)
{
  /* D2 SRAM 开头 32 KB 放 DMA 缓冲区（链接脚本里的 .dma_buffer），设成不可缓存，
   * 这样打开 D-cache 以后 CPU 读到的就是 DMA 刚写进去的数据，不用每次手动作废缓存（§3.5）。
   * 用 1 号区域：如果 CubeMX 生成了 MPU_Config，它用的是 0 号。 */
  MPU_Region_InitTypeDef r = {0};
  HAL_MPU_Disable();
  r.Enable = MPU_REGION_ENABLE;
  r.Number = MPU_REGION_NUMBER1;
  r.BaseAddress = 0x30000000u;
  r.Size = MPU_REGION_SIZE_32KB;
  r.SubRegionDisable = 0x00;
  r.TypeExtField = MPU_TEX_LEVEL1;
  r.AccessPermission = MPU_REGION_FULL_ACCESS;
  r.DisableExec = MPU_INSTRUCTION_ACCESS_DISABLE;
  r.IsShareable = MPU_ACCESS_SHAREABLE;
  r.IsCacheable = MPU_ACCESS_NOT_CACHEABLE;
  r.IsBufferable = MPU_ACCESS_NOT_BUFFERABLE;
  HAL_MPU_ConfigRegion(&r);
  HAL_MPU_Enable(MPU_PRIVILEGED_DEFAULT);

  SCB_EnableICache();
  SCB_EnableDCache();
}

void app_init(void)
{
  meter_init();                       /* 电平表全灭 */

  cycle_counter_init();
  cal_store_load(&s_cal);             /* 没校准过就是 0 dB、0 us */
  g_app_debug.cal_valid = s_cal.valid;
  cal_mode_init();

  /* 上电先读开关和旋钮，再开始送音频（§17.3、§18.5） */
  controls_init();
  chain_init(controls_mode(), controls_gain_db(), s_cal.gain_db, s_cal.dt_us);

  /* 先让电脑尽快认到设备，再起音频（§11.3） */
  usb_audio_init();

  s_audio_ok = audio_in_init() && audio_in_start();
  if (!s_audio_ok) meter_write(0x0800);   /* DFSDM / DMA 初始化失败：红色段常亮 */

  s_t_ctrl = s_t_meter = HAL_GetTick();
}

void app_loop(void)
{
  static int32_t out[AUDIO_BLOCK_OUT];
  const int32_t *a, *b;

  usb_audio_task();

  if (audio_in_fetch(&a, &b)) {
    uint32_t c0 = DWT->CYCCNT;
    chain_process(a, b, out);
    uint32_t c = DWT->CYCCNT - c0;
    usb_audio_write(out, AUDIO_BLOCK_OUT);
    g_app_debug.blocks++;
    g_app_debug.proc_cycles_last = c;
    if (c > g_app_debug.proc_cycles_max) g_app_debug.proc_cycles_max = c;
    g_app_debug.overruns = audio_in_overruns();
  }

  uint32_t now = HAL_GetTick();
  if (now - s_t_ctrl >= CTRL_PERIOD_MS) {
    s_t_ctrl += CTRL_PERIOD_MS;
    controls_tick();
    cal_mode_tick();
    if (controls_mode_changed()) s_mode_show_until = now + MODE_SHOW_MS;
  }

  if (now - s_t_meter >= METER_PERIOD_MS) {
    s_t_meter += METER_PERIOD_MS;
    float peak = chain_take_peak();
    uint16_t mask = meter_level_mask(peak, chain_running());
    if (cal_mode_active()) {
      mask = cal_mode_meter();
    } else if ((int32_t)(s_mode_show_until - now) > 0) {
      /* 拨了指向开关：亮 1 / 2 / 3 段 0.5 s，分别表示全指向 / 心形 / 超心形 */
      static const uint16_t k_show[4] = { 0, 0x003, 0x007, 0x001 };
      mask = k_show[controls_mode() & 3u];
    }
    if (!s_audio_ok) mask = 0x0800;
    meter_write(mask);
  }
}
