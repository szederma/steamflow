# 🔌 Wiring Diagram - ESP32 + Dual TOF Sensors

## Complete Connection Diagram

```
┌─────────────────────────────────────────────────────────────────┐
│                         ESP32 Dev Module                         │
│                                                                  │
│  ┌────────┐  ┌────────┐  ┌────────┐  ┌────────┐  ┌──────────┐  │
│  │  3.3V  │  │  GND   │  │ GPIO21 │  │ GPIO22 │  │ GPIO 25  │  │
│  │        │  │        │  │  (SDA) │  │  (SCL) │  │ (XSHUT1) │  │
│  └───┬────┘  └───┬────┘  └───┬────┘  └───┬────┘  └────┬─────┘  │
│      │           │           │           │            │         │
│  ┌──────────┐                                    ┌──────────┐   │
│  │ GPIO 26  │                                    │   USB    │   │
│  │ (XSHUT2) │                                    │   Port   │   │
│  └────┬─────┘                                    └────┬─────┘   │
│       │                                                │         │
└───────┼────────────────────────────────────────────────┼─────────┘
        │                                                │
        │                                         To Computer
        │
        ├──────────────────┬──────────────────┐
        │                  │                  │
        │                  │                  │
        ▼                  ▼                  ▼
┌───────────────┐  ┌───────────────┐  ┌───────────────┐
│   TOF Sensor  │  │   TOF Sensor  │  │               │
│       #1      │  │       #2      │  │  Shared Bus   │
│    (LEFT)     │  │    (RIGHT)    │  │               │
├───────────────┤  ├───────────────┤  └───────────────┘
│ VCC ◄─────────┼──┼───────────────┼─── 3.3V
│ GND ◄─────────┼──┼───────────────┼─── GND
│ SDA ◄─────────┼──┼───────────────┼─── GPIO 21
│ SCL ◄─────────┼──┼───────────────┼─── GPIO 22
│ XSHUT ◄───────┼──┼───────────────┼─── GPIO 25
│ GPIO          │  │ XSHUT ◄───────┼─── GPIO 26
│               │  │ GPIO          │
└───────────────┘  └───────────────┘
```

## Pin Mapping Table

| ESP32 Pin | Signal | Sensor 1 | Sensor 2 | Notes |
|-----------|--------|----------|----------|-------|
| **3.3V** | Power | VCC | VCC | ⚠️ Use 3.3V ONLY! Not 5V! |
| **GND** | Ground | GND | GND | Common ground |
| **GPIO 21** | I2C SDA | SDA | SDA | Shared data line |
| **GPIO 22** | I2C SCL | SCL | SCL | Shared clock line |
| **GPIO 25** | XSHUT | XSHUT | - | Enable/disable Sensor 1 |
| **GPIO 26** | XSHUT | - | XSHUT | Enable/disable Sensor 2 |

## Breadboard Layout

```
Breadboard View (Top Down):

     ┌────────────────────────────────────────┐
     │ ─ Power Rail (+)  [3.3V]              │
     │ ─ Ground Rail (-) [GND]               │
     └────────────────────────────────────────┘

Row  Components
─────────────────────────────────────────────────
  1  [Sensor 1 - VCC]  ─┐
  2  [Sensor 1 - GND]  ─┤
  3  [Sensor 1 - SDA]  ─┤          ┌─[ESP32]─┐
  4  [Sensor 1 - SCL]  ─┤          │ GPIO21 ─┼─ SDA Bus ─┐
  5  [Sensor 1 - XSHUT]─┼──────────│ GPIO22 ─┼─ SCL Bus ─┤
  6                      │          │ GPIO25 ─┼────────┐  │
  7  [Sensor 2 - VCC]  ─┤          │ GPIO26 ─┼─────┐  │  │
  8  [Sensor 2 - GND]  ─┤          │  3.3V ─┼─┐   │  │  │
  9  [Sensor 2 - SDA]  ─┤          │   GND ─┼─┤   │  │  │
 10  [Sensor 2 - SCL]  ─┤          └─────────┘  │   │  │  │
 11  [Sensor 2 - XSHUT]─┼──────────────────────┘   │  │  │
     ────────────────────                          │  │  │
                                                   │  │  │
     Power Rails:                                  │  │  │
     [+3.3V] ◄────────────────────────────────────┘  │  │
     [ GND ] ◄───────────────────────────────────────┘  │
     [SDA Bus] ◄────────────────────────────────────────┘
     [SCL Bus] ◄─────────────────────────────────────────┘
```

## Step-by-Step Wiring Instructions

### Step 1: Power Rails
```
1. Connect ESP32 3.3V → Breadboard + rail (RED)
2. Connect ESP32 GND → Breadboard - rail (BLUE/BLACK)
```

### Step 2: Sensor 1 (Left)
```
1. Insert Sensor 1 into breadboard
2. Connect Sensor 1 VCC → + rail (3.3V)
3. Connect Sensor 1 GND → - rail (GND)
4. Connect Sensor 1 SDA → ESP32 GPIO 21
5. Connect Sensor 1 SCL → ESP32 GPIO 22
6. Connect Sensor 1 XSHUT → ESP32 GPIO 25
```

### Step 3: Sensor 2 (Right)
```
1. Insert Sensor 2 into breadboard (separate area)
2. Connect Sensor 2 VCC → + rail (3.3V)
3. Connect Sensor 2 GND → - rail (GND)
4. Connect Sensor 2 SDA → ESP32 GPIO 21 (SAME as Sensor 1)
5. Connect Sensor 2 SCL → ESP32 GPIO 22 (SAME as Sensor 1)
6. Connect Sensor 2 XSHUT → ESP32 GPIO 26
```

### Step 4: Optional Pull-ups (if needed)
```
If experiencing I2C issues, add pull-up resistors:

SDA Line: 4.7kΩ resistor between GPIO 21 and 3.3V
SCL Line: 4.7kΩ resistor between GPIO 22 and 3.3V

        3.3V
         │
       ┌─┴─┐
       │4.7│ kΩ
       │kΩ │
       └─┬─┘
         │
    ─────┴───── SDA/SCL Line
```

## Color Code Reference

Recommended wire colors:

| Signal | Wire Color | Notes |
|--------|------------|-------|
| **3.3V** | Red | Power positive |
| **GND** | Black | Ground |
| **SDA** | Yellow or Blue | I2C Data |
| **SCL** | Green or White | I2C Clock |
| **XSHUT** | Orange or Purple | Sensor enable |

## Physical Layout Tips

### ✅ DO:
- Use short wires (<15cm) for I2C connections
- Keep sensors away from metal objects
- Mount sensors securely to prevent movement
- Use breadboard for prototyping
- Keep sensors level and parallel

### ❌ DON'T:
- Don't use 5V on VCC (will damage sensors!)
- Don't cross I2C wires over each other
- Don't use long jumper wires (>30cm)
- Don't place sensors too close to each other
- Don't obstruct sensor lens openings

## Sensor Orientation

```
Front View of TOF Sensor:

  ┌─────────────────┐
  │   TOF400C       │
  │   VL53L1X       │
  │                 │
  │  ┌───────────┐  │
  │  │           │  │ ← Lens (clear window)
  │  │   LENS    │  │    Point this at target
  │  │           │  │
  │  └───────────┘  │
  │                 │
  │  [VCC GND SDA]  │ ← Pins
  │  [SCL XSHUT GPIO] │
  └─────────────────┘
```

**Mounting:**
- Lens should face target object
- Keep sensors parallel for consistent readings
- Typical mounting distance between sensors: 5-20cm

## I2C Address Assignment

The code automatically assigns different addresses:

```
Initial State (both sensors):
  Default Address: 0x29

After initialization:
  Sensor 1 Address: 0x30
  Sensor 2 Address: 0x31

This is done using XSHUT pins to enable sensors one at a time.
```

## Testing Individual Connections

### Test 1: Power
```
Multimeter Test:
- Set to DC voltage mode
- Red probe → Sensor VCC
- Black probe → Sensor GND
- Should read: 3.3V (±0.1V)
```

### Test 2: I2C Communication
```
Upload I2C Scanner code (see TESTING.md)
Expected:
- Before init: One device at 0x29
- After init: Two devices at 0x30 and 0x31
```

### Test 3: XSHUT Control
```
- Both sensors off: No I2C devices found
- Only GPIO 25 HIGH: One device at 0x29
- Only GPIO 26 HIGH: One device at 0x29
- Both HIGH: Two devices (after address change)
```

## Alternative Pin Configurations

If you need different pins:

```cpp
// Change these in the Arduino code:
#define SDA_PIN 21   // Can use: 21, 33, 32
#define SCL_PIN 22   // Can use: 22, 25, 26
#define XSHUT_1 25   // Any GPIO pin
#define XSHUT_2 26   // Any GPIO pin
```

**Popular alternatives:**
- SDA: GPIO 21 (default), GPIO 33, GPIO 32
- SCL: GPIO 22 (default), GPIO 25, GPIO 26
- XSHUT: Any available GPIO (4, 5, 12, 13, 14, 15, 16, 17, 18, 19, 23, 25, 26, 27, 32, 33)

## Permanent Installation

For production use:

```
Instead of breadboard:
1. Use PCB prototype board
2. Solder all connections
3. Add 4.7kΩ pull-ups on SDA/SCL
4. Use twisted pair for long I2C lines
5. Add 0.1µF decoupling capacitors near each sensor VCC
6. Use JST connectors for easy sensor swap
```

## Common Wiring Mistakes

| Symptom | Likely Cause | Fix |
|---------|--------------|-----|
| No sensors detected | Wrong power connection | Check 3.3V on VCC |
| One sensor works | Bad XSHUT connection | Check GPIO 25/26 |
| Intermittent readings | Loose wires | Secure all connections |
| Sensor error on init | Using 5V instead of 3.3V | **Use 3.3V only!** |
| Both sensors same address | XSHUT not connected | Verify GPIO 25 & 26 |

## Safety Checklist

Before powering on:
- [ ] All VCC pins connected to 3.3V (NOT 5V)
- [ ] All GND pins connected to ground
- [ ] SDA connected to GPIO 21 on both sensors
- [ ] SCL connected to GPIO 22 on both sensors
- [ ] XSHUT on Sensor 1 connected to GPIO 25
- [ ] XSHUT on Sensor 2 connected to GPIO 26
- [ ] No short circuits visible
- [ ] Sensors oriented correctly (lens facing out)

## Quick Reference

```
Minimum Required Connections:
═══════════════════════════
ESP32 → Both Sensors:
  3.3V  → VCC
  GND   → GND
  GPIO21 → SDA
  GPIO22 → SCL

ESP32 → Individual:
  GPIO25 → Sensor1 XSHUT
  GPIO26 → Sensor2 XSHUT
```

Ready to wire? Follow the steps above, then upload the Arduino code! 🔌
