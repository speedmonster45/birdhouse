# Hardware Wiring, Power Tree & GPIO Pinout Specification

## 1. Power & Signal Wiring Diagram (Low-Iq Solar Architecture)

> **Why we replaced a 5V boost solar manager:** Continuously running a 5V/3A boost converter (such as Waveshare Solar Power Manager D's 5V output) burns **6–12 mA 24/7** (~200 mAh/day). Feeding `BQ24074 LOAD OUT` into an ultra-low-Iq **XC6220 3.3V / 1A LDO (`8 µA` Iq)** drops deep-sleep overhead by >20×.

```text
[ 6V 5W ETFE Solar Panel ] (Mounted on 12mm PLA-CF air-gap standoffs above white PLA roof)
         │  (+)   (-)  (25mm downward drip loop -> rear bottom TPU grommet)
         ▼     ▼
┌─────────────────────────────────────────────────────────────────────────┐
│  Adafruit BQ24074 Universal USB / DC / Solar Charger (4.4V Input Reg)   │
│   • THERM pin ──[ 10kΩ NTC (B=3950) Kapton-taped to 18650 cells ]── GND │
│   • BATT (+/-) ──► 2× Protected Samsung 35E 18650 in Parallel (7000mAh) │
│   • LOAD OUT (3.0V–4.4V Dynamic Power Path)                             │
└──────────────────────────┬──────────────────────────────────────────────┘
                           │
        ┌──────────────────┴──────────────────────────────────────┐
        ▼                                                         ▼
┌──────────────────────────────────┐        BATT+ ──[ 100kΩ 1% ]──┬──► XIAO D3 (GPIO4 / ADC)
│  XC6220B331MR 3.3V / 1A LDO      │                              │
│  (8 µA Iq, 150 mV dropout)       │                        [ 100kΩ 1% ] + [ 0.1µF Ceramic ]
│  + 470 µF 6.3V Low-ESR Cap       │                              │
│  + 0.1 µF Ceramic Decoupling Cap │                         [ N-MOSFET 2N7002 / AO3400 ]
└──────────────┬───────────────────┘                         Gate ◄── D2 (GPIO3 / SENS_PWR_EN)
               │ +3.3V_MAIN                                       │
       ┌───────┼────────────────────────────────────────┐        GND
       ▼       ▼                                        ▼
┌─────────────┐┌────────────────────────────────┐ ┌───────────────────────────────┐
│ AM312 PIR   ││ Seeed Studio XIAO ESP32-S3     │ │ TI TPS22860 High-Side Switch  │
│ (15 µA Iq)  ││ Sense (OV2640/OV3660 + u.FL)   │ │ IN  ◄── +3.3V_MAIN            │
│ VCC ◄─ 3V3  ││                                │ │ ON  ◄── D2 (GPIO3) + 100k PD  │
│ GND ◄─ GND  ││ [3V3] ◄── +3.3V_MAIN           │ │ OUT ──► +V_SENS_3V3 (0nA off) │
│ OUT ──► D0  ││ [GND] ◄── Common GND           │ └───────────────┬───────────────┘
└─────────────┘│                                │                 │
               │ [D0 / GPIO1]  ◄── AM312 OUT    │         ┌───────┴────────────┐
               │ [D1 / GPIO2]  ◄── Reed ──► GND │         ▼                    ▼
               │   (+ 100kΩ pull-up to 3V3)     │   [ VL53L1X / L0X ]   [ 4.7kΩ ×2 ]
               │ [D2 / GPIO3]  ──► SENS_PWR_EN  │   VIN ◄── V_SENS_3V3  I2C Pull-Ups
               │ [D3 / GPIO4]  ◄── VBAT Divider │   GND ◄── GND         to V_SENS_3V3
               │ [D4 / GPIO5]  ◄─► ToF SDA      │   SDA ◄─► D4 (GPIO5)
               │ [D5 / GPIO6]  ──► ToF SCL      │   SCL ◄── D5 (GPIO6)
               └────────────────────────────────┘
```

### Legacy / Breadboard Compatibility Note
If you already own the **Waveshare Solar Power Manager (D)** and **GY-530 VL53L0X** for Phase 1 bench prototyping:
- Firmware `include/config.h` includes a `#define USE_LEGACY_VL53L0X` toggle and `PIN_TOF_XSHUT` option so you can test on your existing bench modules immediately before migrating to the low-Iq BQ24074 + VL53L1X outdoor power tree.

---

## 2. XIAO ESP32-S3 Sense GPIO Assignment & Strapping Audit

### Reserved Internal Sense Expansion Board Pins (DO NOT CONNECT EXTERNALLY)
| Function | Reserved ESP32-S3 GPIOs |
|---|---|
| Camera DVP (`OV2640` / `OV3660` / `OV5640`) | `GPIO10` (XCLK), `GPIO11–18` (Y8–Y2/PCLK), `GPIO38` (VSYNC), `GPIO39` (SIOC), `GPIO40` (SIOD), `GPIO47` (HREF), `GPIO48` (Y9) |
| PDM Microphone | `GPIO41` (DATA), `GPIO42` (CLK) |
| User LED / MicroSD CS | `GPIO21` |

### External Header Pinout
| XIAO Header | ESP32-S3 GPIO | Signal Name | I/O | RTC / Deep Sleep Role | Strapping & Safety Notes |
|---|---|---|---|---|---|
| **D0** | `GPIO1` | `PIN_PIR_WAKE` | Input | **EXT1 Wake (`ANY_HIGH`)** | Non-strapping. AM312 drives push-pull 0V / 3.3V cleanly. |
| **D1** | `GPIO2` | `PIN_REED_PAIR` | Input | **EXT0 Wake (`LOW`)** | Non-strapping. External `100 kΩ` pull-up to `3V3`. Magnet swipe wakes ESP32 from deep sleep immediately! |
| **D2** | `GPIO3` | `PIN_SENS_PWR_EN` | Output | **RTC GPIO (`gpio_hold_en`)** | JTAG strapping pin (ignored when default eFuse `STRAP_JTAG_SEL=0`). External `100 kΩ` pull-down keeps load switch OFF during boot & sleep. |
| **D3** | `GPIO4` | `PIN_VBAT_ADC` | Analog In | `ADC1_CH3` | Non-strapping. Never exceeds `2.15 V` (4.3V / 2), safely inside ESP32-S3 ADC linear range (`11 dB` atten). |
| **D4** | `GPIO5` | `PIN_I2C_SDA` | Bidir | Open-Drain | Non-strapping. Pull-ups MUST go to switched `+V_SENS_3V3` so I2C pins don't back-power the VL53L1X when off. |
| **D5** | `GPIO6` | `PIN_I2C_SCL` | Output | Open-Drain | Non-strapping. Same switched pull-up rule. |
| **D6** | `GPIO43` | `UART0_TX` | Reserved | Non-RTC | Emits ROM boot logs at 115200 baud — intentionally left unused for sensors/switches. |
| **D7** | `GPIO44` | `UART0_RX` | Reserved | Non-RTC | Reserved for serial debug / future `VL53L1X INT`. |
| **D8–D10** | `GPIO7, 8, 9` | `SD_SPI` | Reserved | SPI SCK/MISO/MOSI | Kept free so the onboard Sense microSD slot can buffer photos if home Wi-Fi drops. |

---

## 3. RF Antenna & ESD Assembly Rules
1. **Keep u.FL Antenna Off PLA-CF:** Carbon fiber filaments attenuate 2.4 GHz RF. Route the coaxial pigtail through the rear bay cable slot and adhere the flat antenna element directly onto the **Matte White PLA** inner sidewall (minimum 15 mm away from the 18650 steel cans and PLA-CF sled).
2. **Conformal Coating:** After Phase 1 bench verification passes, brush **MG Chemicals 422C** silicone conformal coating onto all solder joints and bare PCB traces, masking the camera lens, VL53L1X optical window, AM312 Fresnel dome, USB-C port, and JST connector pins.
