/* USER CODE BEGIN Header */
/**
  ******************************************************************************
  * @file           : main.h
  * @brief          : Header for main.c file.
  *                   This file contains the common defines of the application.
  ******************************************************************************
  * @attention
  *
  * Copyright (c) 2026 STMicroelectronics.
  * All rights reserved.
  *
  * This software is licensed under terms that can be found in the LICENSE file
  * in the root directory of this software component.
  * If no LICENSE file comes with this software, it is provided AS-IS.
  *
  ******************************************************************************
  */
/* USER CODE END Header */

/* Define to prevent recursive inclusion -------------------------------------*/
#ifndef __MAIN_H
#define __MAIN_H

#ifdef __cplusplus
extern "C" {
#endif

/* Includes ------------------------------------------------------------------*/
#include "stm32h7xx_hal.h"

/* Private includes ----------------------------------------------------------*/
/* USER CODE BEGIN Includes */

/* USER CODE END Includes */

/* Exported types ------------------------------------------------------------*/
/* USER CODE BEGIN ET */

/* USER CODE END ET */

/* Exported constants --------------------------------------------------------*/
/* USER CODE BEGIN EC */

/* USER CODE END EC */

/* Exported macro ------------------------------------------------------------*/
/* USER CODE BEGIN EM */

/* USER CODE END EM */

/* Exported functions prototypes ---------------------------------------------*/
void Error_Handler(void);

/* USER CODE BEGIN EFP */

/* USER CODE END EFP */

/* Private defines -----------------------------------------------------------*/
#define LVL3_Pin GPIO_PIN_2
#define LVL3_GPIO_Port GPIOE
#define LVL4_Pin GPIO_PIN_3
#define LVL4_GPIO_Port GPIOE
#define LVL5_Pin GPIO_PIN_4
#define LVL5_GPIO_Port GPIOE
#define LVL6_Pin GPIO_PIN_5
#define LVL6_GPIO_Port GPIOE
#define LVL7_Pin GPIO_PIN_6
#define LVL7_GPIO_Port GPIOE
#define NR_BTN_Pin GPIO_PIN_13
#define NR_BTN_GPIO_Port GPIOC
#define GAIN_POT_Pin GPIO_PIN_6
#define GAIN_POT_GPIO_Port GPIOA
#define LVL8_Pin GPIO_PIN_7
#define LVL8_GPIO_Port GPIOE
#define LVL9_Pin GPIO_PIN_8
#define LVL9_GPIO_Port GPIOE
#define LVL10_Pin GPIO_PIN_9
#define LVL10_GPIO_Port GPIOE
#define LVL11_Pin GPIO_PIN_10
#define LVL11_GPIO_Port GPIOE
#define LVL12_Pin GPIO_PIN_11
#define LVL12_GPIO_Port GPIOE
#define MODE_A_Pin GPIO_PIN_12
#define MODE_A_GPIO_Port GPIOB
#define MODE_B_Pin GPIO_PIN_13
#define MODE_B_GPIO_Port GPIOB
#define NR_LED_Pin GPIO_PIN_8
#define NR_LED_GPIO_Port GPIOB
#define MIC_ON_Pin GPIO_PIN_9
#define MIC_ON_GPIO_Port GPIOB
#define LVL1_Pin GPIO_PIN_0
#define LVL1_GPIO_Port GPIOE
#define LVL2_Pin GPIO_PIN_1
#define LVL2_GPIO_Port GPIOE

/* USER CODE BEGIN Private defines */

/* USER CODE END Private defines */

#ifdef __cplusplus
}
#endif

#endif /* __MAIN_H */
