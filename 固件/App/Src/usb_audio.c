/* usb_audio.c —— TinyUSB 初始化和 UAC2 的类请求回调（设计参考 §3.4）。
 * CubeMX 里 MX_USB_OTG_FS_PCD_Init 设成不调用（USB 交给 TinyUSB），但它生成的 HAL_PCD_MspInit 还在：
 * 选 HSI48 做 USB 时钟、配 PA11/PA12、开 USB 稳压检测和外设时钟，这里借来用。 */
#include "main.h"
#include "tusb.h"
#include "app_config.h"
#include "usb_audio.h"
#include "dsp_chain.h"

extern PCD_HandleTypeDef hpcd_USB_OTG_FS;   /* CubeMX 在 main.c 里定义，这里只借它调 MspInit */

static volatile bool s_streaming;
static bool s_mute[2];                      /* 0 = 主通道，1 = 第 1 声道 */
static int16_t s_volume[2];                 /* 1/256 dB */

/* USB 时钟是 HSI48，出厂精度不够 USB 用：CubeMX 的 SystemClock_Config 已经开了 CRS，
 * 按电脑发来的 SOF（每 1 ms 一个，OTG_FS = USB2）自动微调，这里不用再配。 */
void usb_audio_init(void)
{
  hpcd_USB_OTG_FS.Instance = USB_OTG_FS;
  HAL_PCD_MspInit(&hpcd_USB_OTG_FS);        /* 选 HSI48、配 PA11/PA12、开稳压检测和外设时钟 */
  HAL_PWREx_EnableUSBVoltageDetector();     /* H7 不调这个 USB 不工作（MspInit 里也调了，多调一次无妨） */

  /* 总线供电：不接 VBUS 检测（PA9 是串口），强制 B 设备会话有效 */
  tud_configure_dwc2_t cfg = CFG_TUD_CONFIGURE_DWC2_DEFAULT;
  cfg.vbus_sensing = false;
  tud_configure(BOARD_TUD_RHPORT, TUD_CFGID_DWC2, &cfg);

  HAL_NVIC_SetPriority(OTG_FS_IRQn, 3, 0);
  tusb_rhport_init_t init = { .role = TUSB_ROLE_DEVICE, .speed = TUSB_SPEED_AUTO };
  tusb_init(BOARD_TUD_RHPORT, &init);
}

void usb_audio_task(void)
{
  tud_task();
}

bool usb_audio_streaming(void)
{
  return s_streaming && tud_audio_mounted();
}

void usb_audio_write(const int32_t *s, uint32_t n)
{
  if (usb_audio_streaming()) tud_audio_write(s, (uint16_t)(n * sizeof(int32_t)));
}

void OTG_FS_IRQHandler(void)
{
  tusb_int_handler(BOARD_TUD_RHPORT, true);
}

uint32_t tusb_time_millis_api(void)
{
  return HAL_GetTick();
}

static void apply_host_volume(void)
{
  chain_set_host((int16_t)(s_volume[0] + s_volume[1]), s_mute[0] || s_mute[1]);
}

/* ---------------- 设备状态 ---------------- */

void tud_umount_cb(void) { s_streaming = false; }
void tud_suspend_cb(bool remote_wakeup_en) { (void)remote_wakeup_en; s_streaming = false; }

/* 电脑开始 / 停止录音：选备用设置 1 / 0 */
bool tud_audio_set_itf_cb(uint8_t rhport, tusb_control_request_t const *req)
{
  (void)rhport;
  uint8_t alt = TU_U16_LOW(req->wValue);
  if (alt != 0) tud_audio_clear_ep_in_ff();
  s_streaming = (alt != 0);
  return true;
}

bool tud_audio_set_itf_close_ep_cb(uint8_t rhport, tusb_control_request_t const *req)
{
  (void)rhport;
  (void)req;
  s_streaming = false;
  return true;
}

/* ---------------- 类请求：实体 1 = 输入端子，2 = 特性单元（静音 / 音量），4 = 时钟源 ---------------- */

bool tud_audio_set_req_entity_cb(uint8_t rhport, tusb_control_request_t const *req, uint8_t *buf)
{
  (void)rhport;
  uint8_t ch = TU_U16_LOW(req->wValue);
  uint8_t sel = TU_U16_HIGH(req->wValue);
  uint8_t entity = TU_U16_HIGH(req->wIndex);
  TU_VERIFY(req->bRequest == AUDIO20_CS_REQ_CUR);
  if (entity == 2 && ch < 2) {
    if (sel == AUDIO20_FU_CTRL_MUTE) {
      TU_VERIFY(req->wLength == sizeof(audio20_control_cur_1_t));
      s_mute[ch] = ((audio20_control_cur_1_t *)buf)->bCur != 0;
      apply_host_volume();
      return true;
    }
    if (sel == AUDIO20_FU_CTRL_VOLUME) {
      TU_VERIFY(req->wLength == sizeof(audio20_control_cur_2_t));
      int16_t v = ((audio20_control_cur_2_t *)buf)->bCur;
      if (v < HOST_VOL_MIN) v = HOST_VOL_MIN;
      if (v > HOST_VOL_MAX) v = HOST_VOL_MAX;
      s_volume[ch] = v;
      apply_host_volume();
      return true;
    }
  }
  return false;
}

bool tud_audio_get_req_entity_cb(uint8_t rhport, tusb_control_request_t const *req)
{
  uint8_t ch = TU_U16_LOW(req->wValue);
  uint8_t sel = TU_U16_HIGH(req->wValue);
  uint8_t entity = TU_U16_HIGH(req->wIndex);

  if (entity == 1 && sel == AUDIO20_TE_CTRL_CONNECTOR) {
    audio20_desc_channel_cluster_t c = { .bNrChannels = 1, .bmChannelConfig = (audio20_channel_config_t)0, .iChannelNames = 0 };
    return tud_audio_buffer_and_schedule_control_xfer(rhport, req, &c, sizeof(c));
  }

  if (entity == 2 && ch < 2) {
    if (sel == AUDIO20_FU_CTRL_MUTE) {
      uint8_t m = s_mute[ch];
      return tud_audio_buffer_and_schedule_control_xfer(rhport, req, &m, 1);
    }
    if (sel == AUDIO20_FU_CTRL_VOLUME) {
      if (req->bRequest == AUDIO20_CS_REQ_CUR) {
        int16_t v = s_volume[ch];
        return tud_audio_buffer_and_schedule_control_xfer(rhport, req, &v, sizeof(v));
      }
      if (req->bRequest == AUDIO20_CS_REQ_RANGE) {
        audio20_control_range_2_n_t(1) r = { .wNumSubRanges = 1 };
        r.subrange[0].bMin = HOST_VOL_MIN;
        r.subrange[0].bMax = HOST_VOL_MAX;
        r.subrange[0].bRes = HOST_VOL_RES;
        return tud_audio_buffer_and_schedule_control_xfer(rhport, req, &r, sizeof(r));
      }
    }
  }

  if (entity == 4) {
    if (sel == AUDIO20_CS_CTRL_SAM_FREQ) {
      if (req->bRequest == AUDIO20_CS_REQ_CUR) {
        uint32_t f = CFG_TUD_AUDIO_FUNC_1_SAMPLE_RATE;
        return tud_audio_buffer_and_schedule_control_xfer(rhport, req, &f, sizeof(f));
      }
      if (req->bRequest == AUDIO20_CS_REQ_RANGE) {
        audio20_control_range_4_n_t(1) r = { .wNumSubRanges = 1 };
        r.subrange[0].bMin = CFG_TUD_AUDIO_FUNC_1_SAMPLE_RATE;
        r.subrange[0].bMax = CFG_TUD_AUDIO_FUNC_1_SAMPLE_RATE;
        r.subrange[0].bRes = 0;
        return tud_audio_buffer_and_schedule_control_xfer(rhport, req, &r, sizeof(r));
      }
    }
    if (sel == AUDIO20_CS_CTRL_CLK_VALID) {
      uint8_t valid = 1;
      return tud_audio_buffer_and_schedule_control_xfer(rhport, req, &valid, 1);
    }
  }
  return false;
}
