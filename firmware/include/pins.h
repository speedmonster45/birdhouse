#pragma once
#include <driver/gpio.h>

// ============================================================================
// 1. VERIFIED SEEED STUDIO XIAO ESP32-S3 SENSE CAMERA PINS (RESERVED)
// ============================================================================
#define PWDN_GPIO_NUM  -1
#define RESET_GPIO_NUM -1
#define XCLK_GPIO_NUM  10
#define SIOD_GPIO_NUM  40
#define SIOC_GPIO_NUM  39
#define Y9_GPIO_NUM    48
#define Y8_GPIO_NUM    11
#define Y7_GPIO_NUM    12
#define Y6_GPIO_NUM    14
#define Y5_GPIO_NUM    16
#define Y4_GPIO_NUM    18
#define Y3_GPIO_NUM    17
#define Y2_GPIO_NUM    15
#define VSYNC_GPIO_NUM 38
#define HREF_GPIO_NUM  47
#define PCLK_GPIO_NUM  13

// ============================================================================
// 2. EXTERNAL SENSOR, POWER & PROVISIONING PINS (ZERO STRAPPING CONFLICTS)
// ============================================================================
#define PIN_PIR_WAKE     GPIO_NUM_1   // D0 - AM312 PIR OUT (EXT1 Wake HIGH)
#define PIN_REED_PAIR    GPIO_NUM_2   // D1 - Magnetic Reed Switch to GND (EXT0 Wake LOW)
#define PIN_SENS_PWR_EN  GPIO_NUM_3   // D2 - TPS22860 Load Switch ON (+100k pull-down)
#define PIN_VBAT_ADC     GPIO_NUM_4   // D3 - 100k/100k Battery Divider (gated)
#define PIN_I2C_SDA      GPIO_NUM_5   // D4 - VL53L1X / VL53L0X SDA (pull-up to V_SENS_3V3)
#define PIN_I2C_SCL      GPIO_NUM_6   // D5 - VL53L1X / VL53L0X SCL (pull-up to V_SENS_3V3)

// ============================================================================
// 3. WIRED USB SERIAL ROUTED VIA XIAO HEADER PINS (HARDWARE UART0 / Serial0)
// ============================================================================
#define PIN_UART_TX      GPIO_NUM_43  // D6 - U0TXD -> External USB-UART adapter RXD
#define PIN_UART_RX      GPIO_NUM_44  // D7 - U0RXD -> External USB-UART adapter TXD

// D8-D10 (GPIO7,8,9) kept free for Sense onboard MicroSD SPI ring buffer.
