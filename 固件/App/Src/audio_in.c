/* audio_in.c —— DFSDM1 两路 PDM 采集 + DMA 循环双缓冲（设计参考 §3.2）。
 * CubeMX 只配了 DFSDM 的引脚和输出时钟，MX_DFSDM1_Init 设成不调用；通道、滤波器、DMA 都在这里配。
 * 通道初始化会调到 CubeMX 生成的 HAL_DFSDM_ChannelMspInit（开 DFSDM 时钟、配引脚、选音频时钟 PLL3P）。 */
#include "main.h"
#include "app_config.h"
#include "audio_in.h"

#define BUF_LEN (2u * AUDIO_BLOCK_IN)

/* DMA 缓冲区放在 D2 SRAM 开头（链接脚本里的 .dma_buffer 段），MPU 把这 32 KB 设成不可缓存 */
static int32_t s_buf_a[BUF_LEN] __attribute__((section(".dma_buffer"), aligned(32)));
static int32_t s_buf_b[BUF_LEN] __attribute__((section(".dma_buffer"), aligned(32)));

static DFSDM_Channel_HandleTypeDef s_ch_a;
static DFSDM_Channel_HandleTypeDef s_ch_b;
static DFSDM_Filter_HandleTypeDef s_flt_a;
static DFSDM_Filter_HandleTypeDef s_flt_b;
static DMA_HandleTypeDef s_dma_a;
static DMA_HandleTypeDef s_dma_b;

static volatile uint8_t s_pending;      /* 1 = 有一块待处理 */
static volatile uint8_t s_half;         /* 0 = 前半块，1 = 后半块 */
static volatile uint32_t s_overruns;

static bool channel_init(DFSDM_Channel_HandleTypeDef *h, DFSDM_Channel_TypeDef *inst)
{
  h->Instance = inst;
  h->Init.OutputClock.Activation = ENABLE;
  h->Init.OutputClock.Selection = DFSDM_CHANNEL_OUTPUT_CLOCK_AUDIO;   /* 音频时钟 = SAI1 内核时钟 = PLL3P */
  h->Init.OutputClock.Divider = 16;                                  /* 49.152 MHz ÷ 16 = 3.072 MHz */
  h->Init.Input.Multiplexer = DFSDM_CHANNEL_EXTERNAL_INPUTS;
  h->Init.Input.DataPacking = DFSDM_CHANNEL_STANDARD_MODE;
  h->Init.Input.Pins = DFSDM_CHANNEL_SAME_CHANNEL_PINS;               /* 各取自己引脚的数据 */
  h->Init.SerialInterface.Type = MIC_SPI_EDGE;
  h->Init.SerialInterface.SpiClock = DFSDM_CHANNEL_SPI_CLOCK_INTERNAL;
  h->Init.Awd.FilterOrder = DFSDM_CHANNEL_FASTSINC_ORDER;
  h->Init.Awd.Oversampling = 1;
  h->Init.Offset = 0;
  h->Init.RightBitShift = 0;   /* Sinc4、FOSR 32 满量程 ±2^20，24 位数据寄存器放得下，不用右移 */
  return HAL_DFSDM_ChannelInit(h) == HAL_OK;
}

static bool filter_init(DFSDM_Filter_HandleTypeDef *h, DFSDM_Filter_TypeDef *inst, uint32_t trigger)
{
  h->Instance = inst;
  h->Init.RegularParam.Trigger = trigger;
  h->Init.RegularParam.FastMode = ENABLE;
  h->Init.RegularParam.DmaMode = ENABLE;
  h->Init.InjectedParam.Trigger = DFSDM_FILTER_SW_TRIGGER;
  h->Init.InjectedParam.ScanMode = DISABLE;
  h->Init.InjectedParam.DmaMode = DISABLE;
  h->Init.InjectedParam.ExtTrigger = DFSDM_FILTER_EXT_TRIG_TIM1_TRGO;
  h->Init.InjectedParam.ExtTriggerEdge = DFSDM_FILTER_EXT_TRIG_RISING_EDGE;
  h->Init.FilterParam.SincOrder = DFSDM_FILTER_SINC4_ORDER;
  h->Init.FilterParam.Oversampling = DFSDM_FOSR;
  h->Init.FilterParam.IntOversampling = 1;
  return HAL_DFSDM_FilterInit(h) == HAL_OK;
}

static bool dma_init(DMA_HandleTypeDef *h, DMA_Stream_TypeDef *stream, uint32_t request)
{
  h->Instance = stream;
  h->Init.Request = request;
  h->Init.Direction = DMA_PERIPH_TO_MEMORY;
  h->Init.PeriphInc = DMA_PINC_DISABLE;
  h->Init.MemInc = DMA_MINC_ENABLE;
  h->Init.PeriphDataAlignment = DMA_PDATAALIGN_WORD;
  h->Init.MemDataAlignment = DMA_MDATAALIGN_WORD;
  h->Init.Mode = DMA_CIRCULAR;
  h->Init.Priority = DMA_PRIORITY_HIGH;
  h->Init.FIFOMode = DMA_FIFOMODE_DISABLE;
  return HAL_DMA_Init(h) == HAL_OK;
}

bool audio_in_init(void)
{
  __HAL_RCC_DMA1_CLK_ENABLE();
  /* D2 SRAM 的时钟复位后是关的，DMA 缓冲区在这里 */
  __HAL_RCC_D2SRAM1_CLK_ENABLE();
  __HAL_RCC_D2SRAM2_CLK_ENABLE();
  __HAL_RCC_D2SRAM3_CLK_ENABLE();

  if (!channel_init(&s_ch_a, DFSDM1_Channel1)) return false;
  if (!channel_init(&s_ch_b, DFSDM1_Channel2)) return false;

  if (!dma_init(&s_dma_a, DMA1_Stream0, DMA_REQUEST_DFSDM1_FLT0)) return false;
  if (!dma_init(&s_dma_b, DMA1_Stream1, DMA_REQUEST_DFSDM1_FLT1)) return false;

  if (!filter_init(&s_flt_a, DFSDM1_Filter0, DFSDM_FILTER_SW_TRIGGER)) return false;
  if (!filter_init(&s_flt_b, DFSDM1_Filter1, DFSDM_FILTER_SYNC_TRIGGER)) return false;   /* RSYNC */
  __HAL_LINKDMA(&s_flt_a, hdmaReg, s_dma_a);
  __HAL_LINKDMA(&s_flt_b, hdmaReg, s_dma_b);

  if (HAL_DFSDM_FilterConfigRegChannel(&s_flt_a, DFSDM_CHANNEL_1, DFSDM_CONTINUOUS_CONV_ON) != HAL_OK) return false;
  if (HAL_DFSDM_FilterConfigRegChannel(&s_flt_b, DFSDM_CHANNEL_2, DFSDM_CONTINUOUS_CONV_ON) != HAL_OK) return false;

  /* DMA 中断比 USB（3）高一级；只用 FLT0 的回调驱动处理，FLT1 同步转换、同时写完 */
  HAL_NVIC_SetPriority(DMA1_Stream0_IRQn, 1, 0);
  HAL_NVIC_EnableIRQ(DMA1_Stream0_IRQn);
  HAL_NVIC_SetPriority(DMA1_Stream1_IRQn, 1, 0);
  HAL_NVIC_EnableIRQ(DMA1_Stream1_IRQn);
  return true;
}

bool audio_in_start(void)
{
  s_pending = 0;
  /* 先启动跟随的 FLT1（等 FLT0 的启动信号），再启动 FLT0 */
  if (HAL_DFSDM_FilterRegularStart_DMA(&s_flt_b, s_buf_b, BUF_LEN) != HAL_OK) return false;
  if (HAL_DFSDM_FilterRegularStart_DMA(&s_flt_a, s_buf_a, BUF_LEN) != HAL_OK) return false;
  return true;
}

static void mark_ready(uint8_t half)
{
  if (s_pending) s_overruns++;
  s_half = half;
  s_pending = 1;
}

void HAL_DFSDM_FilterRegConvHalfCpltCallback(DFSDM_Filter_HandleTypeDef *h)
{
  if (h == &s_flt_a) mark_ready(0);
}

void HAL_DFSDM_FilterRegConvCpltCallback(DFSDM_Filter_HandleTypeDef *h)
{
  if (h == &s_flt_a) mark_ready(1);
}

bool audio_in_fetch(const int32_t **a, const int32_t **b)
{
  if (!s_pending) return false;
  __disable_irq();
  uint32_t off = s_half ? AUDIO_BLOCK_IN : 0u;
  s_pending = 0;
  __enable_irq();
  *a = &s_buf_a[off];
  *b = &s_buf_b[off];
  return true;
}

uint32_t audio_in_overruns(void)
{
  return s_overruns;
}

void DMA1_Stream0_IRQHandler(void)
{
  HAL_DMA_IRQHandler(&s_dma_a);
}

void DMA1_Stream1_IRQHandler(void)
{
  HAL_DMA_IRQHandler(&s_dma_b);
}
