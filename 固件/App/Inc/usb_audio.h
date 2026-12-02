/* usb_audio.h —— USB 音频（TinyUSB UAC2 麦克风）。 */
#ifndef USB_AUDIO_H
#define USB_AUDIO_H

#include <stdbool.h>
#include <stdint.h>

void usb_audio_init(void);                          /* 引脚、外设时钟、TinyUSB（HSI48 + CRS 在 SystemClock_Config 里） */
void usb_audio_task(void);                          /* 主循环里一直调 */
void usb_audio_write(const int32_t *s, uint32_t n); /* n 个 24 位样本（左对齐在 32 位里）；电脑没在录音时直接丢掉 */
bool usb_audio_streaming(void);

#endif
