/* usb_descriptors.c —— USB 描述符：一个 UAC2 单声道麦克风（TinyUSB 自带的 TUD_AUDIO20_MIC_ONE_CH 模板）。
 * 序列号用芯片的 96 位唯一 ID：同一个麦克风每次插上 Windows 都认成同一个设备，音量设置不会丢；
 * 五个麦克风的序列号各不相同（§11.3）。 */
#include <string.h>
#include "main.h"
#include "tusb.h"
#include "app_config.h"

/* VID 0xCAFE 是 TinyUSB 示例用的测试 VID，自己用没问题，不能拿去卖 */
#define USB_VID   0xCAFE
#define USB_PID   0x4D31     /* "M1" */
#define USB_BCD   0x0100

static tusb_desc_device_t const desc_device = {
  .bLength = sizeof(tusb_desc_device_t),
  .bDescriptorType = TUSB_DESC_DEVICE,
  .bcdUSB = 0x0200,
  .bDeviceClass = TUSB_CLASS_MISC,            /* 音频用接口关联描述符（IAD） */
  .bDeviceSubClass = MISC_SUBCLASS_COMMON,
  .bDeviceProtocol = MISC_PROTOCOL_IAD,
  .bMaxPacketSize0 = CFG_TUD_ENDPOINT0_SIZE,
  .idVendor = USB_VID,
  .idProduct = USB_PID,
  .bcdDevice = USB_BCD,
  .iManufacturer = 0x01,
  .iProduct = 0x02,
  .iSerialNumber = 0x03,
  .bNumConfigurations = 0x01,
};

uint8_t const *tud_descriptor_device_cb(void)
{
  return (uint8_t const *)&desc_device;
}

enum { ITF_NUM_AUDIO_CONTROL = 0, ITF_NUM_AUDIO_STREAMING, ITF_NUM_TOTAL };

#define EPNUM_AUDIO_IN    0x81
#define CONFIG_TOTAL_LEN  (TUD_CONFIG_DESC_LEN + TUD_AUDIO20_MIC_ONE_CH_DESC_LEN)

static uint8_t const desc_configuration[] = {
  /* 总线供电，最大 250 mA（H743 跑 400 MHz 加灯板，留余量） */
  TUD_CONFIG_DESCRIPTOR(1, ITF_NUM_TOTAL, 0, CONFIG_TOTAL_LEN, 0x00, 250),
  TUD_AUDIO20_MIC_ONE_CH_DESCRIPTOR(ITF_NUM_AUDIO_CONTROL, 4,
                                    CFG_TUD_AUDIO_FUNC_1_N_BYTES_PER_SAMPLE_TX,
                                    CFG_TUD_AUDIO_FUNC_1_RESOLUTION_TX,
                                    EPNUM_AUDIO_IN, CFG_TUD_AUDIO_EP_SZ_IN),
};

uint8_t const *tud_descriptor_configuration_cb(uint8_t index)
{
  (void)index;
  return desc_configuration;
}

/* 产品名在 app_config.h 的 USB_PRODUCT_NAME 里改 */
static char const *const string_desc_arr[] = {
  (const char[]){ 0x09, 0x04 },   /* 0：英语 */
  "DIY",                          /* 1：厂商 */
  USB_PRODUCT_NAME,               /* 2：产品名（设备管理器里 USB 复合设备的属性里能看到） */
  NULL,                           /* 3：序列号，用芯片唯一 ID */
  USB_PRODUCT_NAME,               /* 4：音频控制接口名。Windows 用它给录音设备起名，显示成“麦克风 (USB Gaming Mic)”。
                                   *    Windows 会记住第一次插上时的名字，改了以后要在设备管理器里卸载一次才更新（2026-11-27 实测） */
};

static uint16_t s_desc_str[32 + 1];

uint16_t const *tud_descriptor_string_cb(uint8_t index, uint16_t langid)
{
  (void)langid;
  size_t n = 0;
  if (index == 0) {
    memcpy(&s_desc_str[1], string_desc_arr[0], 2);
    n = 1;
  } else if (index == 3) {
    uint32_t uid[3] = { HAL_GetUIDw0(), HAL_GetUIDw1(), HAL_GetUIDw2() };
    static const char hex[] = "0123456789ABCDEF";
    for (int w = 0; w < 3; w++) {
      for (int k = 7; k >= 0; k--) s_desc_str[1 + n++] = (uint16_t)hex[(uid[w] >> (k * 4)) & 0xFu];
    }
  } else {
    if (index >= sizeof(string_desc_arr) / sizeof(string_desc_arr[0])) return NULL;
    const char *s = string_desc_arr[index];
    n = strlen(s);
    if (n > 32) n = 32;
    for (size_t i = 0; i < n; i++) s_desc_str[1 + i] = (uint16_t)s[i];
  }
  s_desc_str[0] = (uint16_t)((TUSB_DESC_STRING << 8) | (2 * n + 2));
  return s_desc_str;
}
