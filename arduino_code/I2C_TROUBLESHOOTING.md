# 🔧 I2C NACK Error - Troubleshooting Guide

## What's Happening

You're getting **I2C NACK (Not Acknowledged)** errors, which means:
- The ESP32 is trying to talk to the sensors
- The sensors are NOT responding
- This is a **hardware/wiring issue**, not software

## 🚨 IMMEDIATE CHECKS

### 1. Power Supply (MOST COMMON ISSUE!)
```
⚠️ CRITICAL: TOF sensors MUST use 3.3V, NOT 5V!

Check your connections:
- Sensor VCC → ESP32 3.3V pin (NOT 5V!)
- Sensor GND → ESP32 GND

Using 5V will damage the sensors!
```

### 2. Wiring Verification
```
Required connections:

ESP32 Pin    →    Both Sensors
─────────────────────────────────
GPIO 21 (SDA) →   SDA on both sensors
GPIO 22 (SCL) →   SCL on both sensors
3.3V          →   VCC on both sensors
GND           →   GND on both sensors

Individual:
GPIO 25       →   XSHUT on Sensor 1 only
GPIO 26       →   XSHUT on Sensor 2 only
```

### 3. Physical Connections
```
Check:
□ All wires are firmly connected (not loose)
□ Breadboard connections are good (try different holes)
□ No broken wires
□ Sensors are properly seated in breadboard
□ No short circuits between pins
```

## 🔍 DIAGNOSIS STEPS

### Step 1: Upload I2C Scanner
```
1. Open: arduino_code/i2c_scanner_test.ino
2. Upload to ESP32
3. Open Serial Monitor (115200 baud)
4. Look at the results
```

### Step 2: Interpret Results

#### ✅ GOOD - You see devices:
```
✓ Device found at 0x29 (VL53L1X TOF sensor - default address)

Action: Your wiring is GOOD! 
        Problem is in the sensor initialization code.
```

#### ❌ BAD - No devices found:
```
✗ NO I2C devices found!

Action: Wiring problem! Follow fixes below.
```

## 🛠️ FIXES (Try in Order)

### Fix 1: Check Power (Most Common!)
```
1. Use multimeter to measure voltage at sensor VCC pins
2. Should read: 3.3V (±0.2V)
3. If reading 5V: WRONG! Change to 3.3V immediately
4. If reading 0V: No power - check connections
```

### Fix 2: Add Pull-Up Resistors
```
The I2C bus needs pull-up resistors!

Add these resistors:
- 4.7kΩ resistor between SDA (GPIO21) and 3.3V
- 4.7kΩ resistor between SCL (GPIO22) and 3.3V

Schematic:
    3.3V
     │
   ┌─┴─┐
   │4.7│ kΩ
   │kΩ │
   └─┬─┘
     │
    ─┴─── SDA line to sensors

Repeat for SCL line.

Many breadboards have weak internal pull-ups.
External resistors make it reliable!
```

### Fix 3: Simplify - Test One Sensor
```
Disconnect Sensor 2 completely.
Test with only Sensor 1:

Connections (Sensor 1 only):
- VCC → 3.3V
- GND → GND
- SDA → GPIO21
- SCL → GPIO22
- XSHUT → GPIO25

Leave GPIO26 (Sensor 2 XSHUT) disconnected.

If Sensor 1 works alone, add Sensor 2 back gradually.
```

### Fix 4: Check Wire Lengths
```
I2C is sensitive to wire length!

Current wires:
□ Keep ALL I2C wires < 15cm (6 inches)
□ Use twisted pair for SDA/SCL if longer
□ Avoid running I2C wires parallel to power wires
□ Keep away from motors, servos, or noisy devices
```

### Fix 5: Try Different GPIO Pins
```
Some ESP32 dev boards have issues with certain pins.

Try alternative pins:
// In the code, change:
#define SDA_PIN 33  // Instead of 21
#define SCL_PIN 32  // Instead of 22

Good alternative pin pairs:
- SDA=33, SCL=32
- SDA=25, SCL=26 (but then change XSHUT pins)
- SDA=18, SCL=19
```

### Fix 6: Reduce I2C Speed
```
The code already uses 100kHz (slow).
Try even slower: 50kHz

In setup(), change:
Wire.setClock(100000);  // Old
Wire.setClock(50000);   // New - slower, more reliable
```

### Fix 7: Check Sensor Boards
```
Inspect each TOF sensor board:

□ No visible damage
□ No bent pins
□ No loose components
□ Clear lens (not scratched or dirty)
□ Board not cracked

Test with different sensor if available.
```

## 📋 WIRING CHECKLIST

Print this and verify each connection:

```
Sensor 1:
□ VCC connected to ESP32 3.3V
□ GND connected to ESP32 GND
□ SDA connected to ESP32 GPIO21
□ SCL connected to ESP32 GPIO22
□ XSHUT connected to ESP32 GPIO25
□ All connections are FIRM

Sensor 2:
□ VCC connected to ESP32 3.3V
□ GND connected to ESP32 GND
□ SDA connected to ESP32 GPIO21 (same as Sensor 1)
□ SCL connected to ESP32 GPIO22 (same as Sensor 1)
□ XSHUT connected to ESP32 GPIO26
□ All connections are FIRM

Pull-up Resistors (if needed):
□ 4.7kΩ between SDA (GPIO21) and 3.3V
□ 4.7kΩ between SCL (GPIO22) and 3.3V
```

## 🔬 ADVANCED DIAGNOSTICS

### Test with Oscilloscope/Logic Analyzer
```
If you have one:

Check SDA and SCL lines:
- Should see clock pulses on SCL
- Should see data transitions on SDA
- Voltage levels: HIGH = 3.3V, LOW = 0V

If lines are always HIGH or LOW:
→ Pull-up resistor issue

If no signal at all:
→ ESP32 not sending (software issue)

If signal present but no ACK:
→ Sensors not responding (power/wiring)
```

### Swap ESP32 Board
```
If nothing else works:

Some ESP32 dev boards have:
- Bad I2C peripherals
- Damaged GPIO pins
- Poor voltage regulation

Try a different ESP32 board if available.
```

## 📊 MOST LIKELY CAUSES (In Order)

1. **Wrong voltage (5V instead of 3.3V)** - 40% of cases
2. **Loose connections** - 30% of cases
3. **Missing pull-up resistors** - 15% of cases
4. **Damaged sensor** - 10% of cases
5. **Bad ESP32 board** - 5% of cases

## ✅ SUCCESS INDICATORS

After fixing, you should see in Serial Monitor:

```
========================================
ESP32 I2C Scanner for TOF Sensors
========================================

Scanning I2C bus...
✓ Device found at 0x29 (VL53L1X TOF sensor - default address)

✓ Found 1 device(s)
```

Then upload the main code - it should work!

## 🆘 STILL NOT WORKING?

If you've tried everything:

1. **Double-check power**: Measure with multimeter
2. **Try one sensor only**: Disconnect Sensor 2 completely
3. **Add pull-up resistors**: This fixes 90% of remaining issues
4. **Check sensor with Arduino Uno**: Rule out sensor damage
5. **Post photos**: Share wiring photos for review

## 📸 GOOD WIRING EXAMPLE

```
Breadboard Top View:

Power Rails:
[+3.3V] ═══════════════════════ (red)
[ GND ] ═══════════════════════ (black)

Components:
Row 1-6:   [Sensor 1 Board]
Row 8-13:  [Sensor 2 Board]
Row 15:    [4.7kΩ Pull-up for SDA]
Row 16:    [4.7kΩ Pull-up for SCL]

ESP32:
- GPIO21 → Row 15 → Both sensor SDA pins
- GPIO22 → Row 16 → Both sensor SCL pins
- 3.3V → Power rail → Both sensor VCC pins
- GND → Ground rail → Both sensor GND pins
- GPIO25 → Sensor 1 XSHUT
- GPIO26 → Sensor 2 XSHUT
```

---

## 🎯 ACTION PLAN

1. **FIRST**: Upload `i2c_scanner_test.ino` to diagnose
2. **Check power**: Verify 3.3V with multimeter
3. **Add pull-ups**: 4.7kΩ resistors on SDA and SCL
4. **Test one sensor**: Simplify to rule out multi-sensor issues
5. **Check wiring**: Firm connections, short wires
6. **Re-upload main code**: Should work after fixes!

**Most issues are fixed by adding pull-up resistors!** 🔧
