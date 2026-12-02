/* app.h —— 应用层入口。CubeMX 生成的 main.c 只在三个 USER CODE 段里调这三个函数，其余都在 App/ 里。 */
#ifndef APP_H
#define APP_H

void app_early_init(void);   /* USER CODE BEGIN Init：MPU（DMA 缓冲区不可缓存）、打开 I/D-cache */
void app_init(void);         /* USER CODE BEGIN 2：各模块初始化，开始采集 */
void app_loop(void);         /* USER CODE BEGIN 3：主循环里一直调 */

#endif
