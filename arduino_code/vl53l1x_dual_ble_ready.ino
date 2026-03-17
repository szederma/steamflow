/*
 * ═══════════════════════════════════════════════════════════════════════════
 * ESP32 + DUAL VL53L1X LASER SENSORS + BLE FOR STEAMFLOW APP
 * ═══════════════════════════════════════════════════════════════════════════
 * 
 * ULTRA LOW LATENCY REAL-TIME VERSION - ~100Hz update rate!
 * 
 * REQUIRED LIBRARY:
 * -----------------
 * Install via Arduino IDE: Sketch → Include Library → Manage Libraries
 * Search for: "VL53L1X" by Pololu
 * Install version 1.3.1 or newer
 * 
 * BOARD SETTINGS:
 * ---------------
 * Board: "ESP32 Dev Module"
 * Upload Speed: 921600
 * CPU Frequency: 240MHz
 * 
 * ═══════════════════════════════════════════════════════════════════════════
 * YOUR SENSOR PINS: VCC, GND, SDA, SCL, SHUT, INT
 * ═══════════════════════════════════════════════════════════════════════════
 * 
 *     VL53L1X SENSOR 1 (LEFT)          ESP32 DEV MODULE
 *     ┌─────────────────┐              ┌─────────────────┐
 *     │ VCC    ─────────┼──────────────┤ 3V3 (or VIN/5V) │
 *     │ GND    ─────────┼──────────────┤ GND             │
 *     │ SDA    ─────────┼──────────────┤ GPIO 21         │
 *     │ SCL    ─────────┼──────────────┤ GPIO 22         │
 *     │ SHUT   ─────────┼──────────────┤ GPIO 25         │
 *     │ INT    (unused) │              │                 │
 *     └─────────────────┘              │                 │
 *                                      │                 │
 *     VL53L1X SENSOR 2 (RIGHT)         │                 │
 *     ┌─────────────────┐              │                 │
 *     │ VCC    ─────────┼──────────────┤ 3V3 (or VIN/5V) │
 *     │ GND    ─────────┼──────────────┤ GND             │
 *     │ SDA    ─────────┼──────────────┤ GPIO 21         │ ← Same pin!
 *     │ SCL    ─────────┼──────────────┤ GPIO 22         │ ← Same pin!
 *     │ SHUT   ─────────┼──────────────┤ GPIO 26         │
 *     │ INT    (unused) │              │                 │
 *     └─────────────────┘              └─────────────────┘
 * 
 * ═══════════════════════════════════════════════════════════════════════════
 * POWER OPTIONS (use whichever you have):
 * ═══════════════════════════════════════════════════════════════════════════
 * 
 *   OPTION 1: Use "3V3" pin (look for this label on your ESP32!)
 *   OPTION 2: Use "VIN" or "5V" pin (if your sensor board has a regulator)
 * 
 *   Most VL53L1X breakout boards have a built-in voltage regulator,
 *   so they can safely take 5V on VCC!
 * 
 * ═══════════════════════════════════════════════════════════════════════════
 * QUICK WIRING CHECKLIST:
 * ═══════════════════════════════════════════════════════════════════════════
 * 
 * □ Sensor 1 VCC   → ESP32 3V3 (or 5V/VIN if no 3V3)
 * □ Sensor 1 GND   → ESP32 GND
 * □ Sensor 1 SDA   → ESP32 GPIO 21
 * □ Sensor 1 SCL   → ESP32 GPIO 22
 * □ Sensor 1 SHUT  → ESP32 GPIO 25
 * □ Sensor 1 INT   → (leave unconnected)
 * 
 * □ Sensor 2 VCC   → ESP32 3V3 (or 5V/VIN) - same power as sensor 1
 * □ Sensor 2 GND   → ESP32 GND
 * □ Sensor 2 SDA   → ESP32 GPIO 21 (SAME wire as sensor 1!)
 * □ Sensor 2 SCL   → ESP32 GPIO 22 (SAME wire as sensor 1!)
 * □ Sensor 2 SHUT  → ESP32 GPIO 26
 * □ Sensor 2 INT   → (leave unconnected)
 * 
 * ═══════════════════════════════════════════════════════════════════════════
 */

#include <Wire.h>
#include <VL53L1X.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>

/* ===================== PIN DEFINITIONS ===================== */
#define SDA_PIN   21    // I2C Data - shared by both sensors
#define SCL_PIN   22    // I2C Clock - shared by both sensors
#define SHUT_1    25    // SHUT pin for Sensor 1 (LEFT)
#define SHUT_2    26    // SHUT pin for Sensor 2 (RIGHT)
#define BATTERY_PIN 35  // ADC pin for battery voltage reading (input only, no pullup)

// RGB Status LED (common cathode: connect common pin to GND)
#define LED_RED_PIN   4   // Red LED pin
#define LED_GREEN_PIN 16  // Green LED pin  
#define LED_BLUE_PIN  17  // Blue LED pin
// INT pins on sensors are not used - leave unconnected

/* ===================== BATTERY MONITORING ===================== */
// Voltage divider: 100kΩ + 10kΩ
// Vout = Vin * (10k / (100k + 10k)) = Vin * 0.091
// At 8.4V: 8.4 * 0.091 = 0.76V (safe for 3.3V ADC)
const float VOLTAGE_DIVIDER_RATIO = (100.0 + 10.0) / 10.0;  // = 11.0
const float ADC_REFERENCE = 3.3;
const float ADC_RESOLUTION = 4095.0;

// 7.4V Li-ion rechargeable (everactive 550 series)
// Calibrated for actual measured voltages through voltage divider
// Check Serial Monitor output to fine-tune these values!
const float BATTERY_MIN_VOLTAGE = 6.4;   // ~3.2V/cell (safe cutoff)
const float BATTERY_MAX_VOLTAGE = 7.5;   // Adjust based on your full charge reading

// Battery reading timing (don't need to read every loop)
unsigned long lastBatteryRead = 0;
const unsigned long BATTERY_READ_INTERVAL = 5000;  // Every 5 seconds
uint8_t batteryPercent = 100;
uint8_t lastValidBattery = 50;  // Last known good reading for outlier detection
bool batteryLow = false;  // True when battery <= 15%
const uint8_t BATTERY_LOW_THRESHOLD = 15;  // Show red LED below this %

// Battery smoothing - larger buffer for stability
#define BATTERY_SMOOTH_SIZE 10
uint8_t batteryHistory[BATTERY_SMOOTH_SIZE];
uint8_t batteryHistoryIndex = 0;
bool batteryHistoryFilled = false;  // Track if we have enough samples
const uint8_t BATTERY_OUTLIER_THRESHOLD = 25;  // Reject readings that differ by more than 25%

/* ===================== BLE UUIDs (STEAMflow App) ===================== */
#define STEAMFLOW_SERVICE_UUID "12340000-1234-1234-1234-123456789abc"
#define STEAMFLOW_CHAR_UUID    "12340001-1234-1234-1234-123456789abc"
#define BATTERY_CHAR_UUID      "12340002-1234-1234-1234-123456789abc"

/* ===================== SENSOR OBJECTS ===================== */
VL53L1X sensor1;  // Left sensor
VL53L1X sensor2;  // Right sensor

// Store last valid readings
uint16_t lastDistance1 = 9999;  // Start with "nothing detected"
uint16_t lastDistance2 = 9999;

// Smoothing: keep a small rolling average to reduce noise
#define SMOOTH_SIZE 3
uint16_t history1[SMOOTH_SIZE] = {9999, 9999, 9999};
uint16_t history2[SMOOTH_SIZE] = {9999, 9999, 9999};
uint8_t historyIndex = 0;

// Timing for consistent updates
unsigned long lastSendTime = 0;
const unsigned long SEND_INTERVAL = 25;  // 40Hz - very stable

/* ===================== BLE OBJECTS ===================== */
BLECharacteristic* pCharacteristic = nullptr;
BLECharacteristic* pBatteryChar = nullptr;
BLEServer* pServer = nullptr;
bool deviceConnected = false;
bool oldDeviceConnected = false;

/* ===================== BATTERY READING FUNCTION ===================== */
uint8_t readBatteryPercent() {
  // Read ADC (average multiple samples for stability)
  uint32_t adcSum = 0;
  for (int i = 0; i < 10; i++) {
    adcSum += analogRead(BATTERY_PIN);
    delay(1);
  }
  float adcValue = adcSum / 10.0;
  
  // Debug: print raw ADC value
  Serial.printf("Battery ADC raw: %.0f / 4095\n", adcValue);
  
  // Convert to actual voltage
  float adcVoltage = (adcValue / ADC_RESOLUTION) * ADC_REFERENCE;
  float batteryVoltage = adcVoltage * VOLTAGE_DIVIDER_RATIO;
  
  // Debug: print voltages
  Serial.printf("Battery ADC voltage: %.3fV, Calculated battery: %.2fV\n", adcVoltage, batteryVoltage);
  
  // If ADC reads very low but we're running, assume USB power (no battery circuit)
  if (adcValue < 100) {
    Serial.println("Battery: Low ADC reading - assuming USB power or check wiring!");
    Serial.println("  Expected wiring: Battery+ → 100kΩ → GPIO35 → 10kΩ → GND");
    return 255;  // 255 = unknown/USB powered (app will show "USB" or "?")
  }
  
  // Calculate percentage
  float percent = (batteryVoltage - BATTERY_MIN_VOLTAGE) / (BATTERY_MAX_VOLTAGE - BATTERY_MIN_VOLTAGE) * 100.0;
  
  // Clamp to 0-100
  if (percent < 0) percent = 0;
  if (percent > 100) percent = 100;
  
  Serial.printf("Battery: %.2fV (%d%%)\n", batteryVoltage, (int)percent);
  
  return (uint8_t)percent;
}

/* ===================== BLE CALLBACKS ===================== */
class ServerCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer* pServer) override {
    deviceConnected = true;
    Serial.println("✓ App connected!");
    updateStatusLED();  // Change to green
  }
  
  void onDisconnect(BLEServer* pServer) override {
    deviceConnected = false;
    Serial.println("✗ App disconnected");
    updateStatusLED();  // Change to blue
  }
};

/* ===================== SENSOR INITIALIZATION ===================== */
bool initSensors() {
  Serial.println("\n--- Initializing VL53L1X Sensors ---\n");
  
  // Configure SHUT pins
  pinMode(SHUT_1, OUTPUT);
  pinMode(SHUT_2, OUTPUT);

  // Turn OFF both sensors first
  digitalWrite(SHUT_1, LOW);
  digitalWrite(SHUT_2, LOW);
  delay(100);

  // ===== SENSOR 1 (LEFT) =====
  Serial.print("Sensor 1 (LEFT, SHUT→GPIO25): ");
  digitalWrite(SHUT_1, HIGH);  // Turn ON sensor 1
  delay(100);

  sensor1.setTimeout(500);
  if (!sensor1.init()) {
    Serial.println("FAILED!");
    Serial.println("\n╔════════════════════════════════════════╗");
    Serial.println("║  ERROR: Sensor 1 not detected!         ║");
    Serial.println("╠════════════════════════════════════════╣");
    Serial.println("║  Check:                                ║");
    Serial.println("║  • VCC connected to 3V3 (or 5V/VIN)    ║");
    Serial.println("║  • GND connected                       ║");
    Serial.println("║  • SDA connected to GPIO 21            ║");
    Serial.println("║  • SCL connected to GPIO 22            ║");
    Serial.println("║  • SHUT connected to GPIO 25           ║");
    Serial.println("╚════════════════════════════════════════╝");
    return false;
  }
  
  // Set unique I2C address for sensor 1
  sensor1.setAddress(0x30);
  sensor1.setDistanceMode(VL53L1X::Short);     // Short range = FASTER (up to 1.3m)
  sensor1.setMeasurementTimingBudget(20000);   // 20ms for reliable readings
  sensor1.startContinuous(25);                  // Match our send interval
  Serial.println("OK! (Address: 0x30)");
  delay(50);

  // ===== SENSOR 2 (RIGHT) =====
  Serial.print("Sensor 2 (RIGHT, SHUT→GPIO26): ");
  digitalWrite(SHUT_2, HIGH);  // Turn ON sensor 2
  delay(100);

  sensor2.setTimeout(500);
  if (!sensor2.init()) {
    Serial.println("FAILED!");
    Serial.println("\n╔════════════════════════════════════════╗");
    Serial.println("║  ERROR: Sensor 2 not detected!         ║");
    Serial.println("╠════════════════════════════════════════╣");
    Serial.println("║  Check:                                ║");
    Serial.println("║  • VCC connected to 3V3 (or 5V/VIN)    ║");
    Serial.println("║  • GND connected                       ║");
    Serial.println("║  • SDA connected to GPIO 21            ║");
    Serial.println("║  • SCL connected to GPIO 22            ║");
    Serial.println("║  • SHUT connected to GPIO 26           ║");
    Serial.println("╚════════════════════════════════════════╝");
    return false;
  }
  
  // Set unique I2C address for sensor 2
  sensor2.setAddress(0x31);
  sensor2.setDistanceMode(VL53L1X::Short);     // Short range = FASTER (up to 1.3m)
  sensor2.setMeasurementTimingBudget(20000);   // 20ms for reliable readings
  sensor2.startContinuous(25);                  // Match our send interval
  Serial.println("OK! (Address: 0x31)");
  delay(50);

  Serial.println("\n✓ Both sensors initialized!");
  Serial.println("✓ Mode: SHORT RANGE (up to 1.3m / 130cm)");
  Serial.println("✓ Update rate: 40 Hz (stable)");
  Serial.println("✓ Smoothing: 3-sample average\n");
  
  return true;
}

/* ===================== BLE INITIALIZATION ===================== */
void initBLE() {
  Serial.println("--- Initializing BLE ---\n");
  
  BLEDevice::init("STEAMflow");
  pServer = BLEDevice::createServer();
  pServer->setCallbacks(new ServerCallbacks());

  BLEService* pService = pServer->createService(STEAMFLOW_SERVICE_UUID);

  // Distance characteristic (notifications)
  pCharacteristic = pService->createCharacteristic(
    STEAMFLOW_CHAR_UUID,
    BLECharacteristic::PROPERTY_NOTIFY
  );
  pCharacteristic->addDescriptor(new BLE2902());

  // Battery characteristic (notifications)
  pBatteryChar = pService->createCharacteristic(
    BATTERY_CHAR_UUID,
    BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY
  );
  pBatteryChar->addDescriptor(new BLE2902());
  
  pService->start();

  BLEAdvertising* pAdvertising = BLEDevice::getAdvertising();
  pAdvertising->addServiceUUID(STEAMFLOW_SERVICE_UUID);
  pAdvertising->setScanResponse(true);
  pAdvertising->setMinPreferred(0x06);
  pAdvertising->setMaxPreferred(0x12);
  pAdvertising->start();

  Serial.println("✓ BLE Ready!");
  Serial.println("✓ Device Name: STEAMflow");
  Serial.println("✓ Now open your STEAMflow app and connect!\n");
}

/* ===================== RGB STATUS LED ===================== */
void setStatusLED(uint8_t r, uint8_t g, uint8_t b) {
  // For common cathode RGB LED: HIGH = on
  // Use analogWrite for brightness control (0-255)
  analogWrite(LED_RED_PIN, r);
  analogWrite(LED_GREEN_PIN, g);
  analogWrite(LED_BLUE_PIN, b);
}

void updateStatusLED() {
  if (batteryLow) {
    // RED = battery low (priority)
    setStatusLED(255, 0, 0);
  } else if (deviceConnected) {
    // GREEN = connected to app
    setStatusLED(0, 255, 0);
  } else {
    // BLUE = powered on, waiting for connection
    setStatusLED(0, 0, 255);
  }
}

/* ===================== SETUP ===================== */
void setup() {
  Serial.begin(115200);
  delay(500);
  
  Serial.println("\n");
  Serial.println("╔════════════════════════════════════════════════════════╗");
  Serial.println("║     ESP32 + DUAL VL53L1X + BLE FOR STEAMFLOW APP       ║");
  Serial.println("╚════════════════════════════════════════════════════════╝");
  Serial.println();

  // Initialize RGB Status LED
  pinMode(LED_RED_PIN, OUTPUT);
  pinMode(LED_GREEN_PIN, OUTPUT);
  pinMode(LED_BLUE_PIN, OUTPUT);
  setStatusLED(0, 0, 255);  // Blue = powered on, not connected
  Serial.println("✓ RGB Status LED initialized (BLUE = ready)\n");

  // Initialize I2C - FAST MODE for real-time
  Wire.begin(SDA_PIN, SCL_PIN);
  Wire.setClock(400000);  // 400kHz I2C Fast Mode for lowest latency!
  Serial.println("✓ I2C initialized at 400kHz FAST MODE\n");

  // Initialize battery ADC
  analogReadResolution(12);  // 12-bit resolution (0-4095)
  analogSetAttenuation(ADC_11db);  // Full 0-3.3V range
  pinMode(BATTERY_PIN, INPUT);
  
  // Take initial battery reading and fill history
  batteryPercent = readBatteryPercent();
  lastValidBattery = batteryPercent;
  for (int i = 0; i < BATTERY_SMOOTH_SIZE; i++) {
    batteryHistory[i] = batteryPercent;
  }
  batteryHistoryFilled = true;
  Serial.printf("✓ Battery monitor initialized (%d%%)\n\n", batteryPercent);

  // Initialize sensors
  if (!initSensors()) {
    Serial.println("\n⚠️  SENSOR INIT FAILED - Check wiring and restart!");
    Serial.println("Opening Serial Monitor at 115200 baud for diagnostics.\n");
    while (1) {
      delay(1000);
    }
  }

  // Initialize BLE
  initBLE();

  Serial.println("════════════════════════════════════════════════════════");
  Serial.println("  READY! Waiting for STEAMflow app to connect...");
  Serial.println("════════════════════════════════════════════════════════\n");
}

/* ===================== MAIN LOOP ===================== */
void loop() {
  // Handle reconnection
  if (!deviceConnected && oldDeviceConnected) {
    delay(100);
    pServer->startAdvertising();
    Serial.println("Restarting advertising...");
    oldDeviceConnected = deviceConnected;
  }
  
  if (deviceConnected && !oldDeviceConnected) {
    oldDeviceConnected = deviceConnected;
  }

  // STABLE REAL-TIME: Send at fixed intervals
  if (deviceConnected && pCharacteristic != nullptr) {
    unsigned long now = millis();
    
    // Only send at fixed intervals for stability
    if (now - lastSendTime >= SEND_INTERVAL) {
      lastSendTime = now;
      
      // Read sensor 1
      if (sensor1.dataReady()) {
        uint16_t d1 = sensor1.read(false);
        // Accept readings > 20mm (filter noise near 0)
        if (d1 > 20) {
          if (d1 > 1200) {
            // Nothing in range - clear history and send "far" value
            for (int i = 0; i < SMOOTH_SIZE; i++) history1[i] = 9999;
            lastDistance1 = 9999;
          } else {
            // Valid close reading
            // If coming from "far", instantly fill history for immediate response!
            if (lastDistance1 > 1200) {
              for (int i = 0; i < SMOOTH_SIZE; i++) history1[i] = d1;
            } else {
              history1[historyIndex % SMOOTH_SIZE] = d1;
            }
            uint32_t sum = 0;
            for (int i = 0; i < SMOOTH_SIZE; i++) sum += history1[i];
            lastDistance1 = sum / SMOOTH_SIZE;
          }
        }
      }
      
      // Read sensor 2
      if (sensor2.dataReady()) {
        uint16_t d2 = sensor2.read(false);
        // Accept readings > 20mm (filter noise near 0)
        if (d2 > 20) {
          if (d2 > 1200) {
            // Nothing in range - clear history and send "far" value
            for (int i = 0; i < SMOOTH_SIZE; i++) history2[i] = 9999;
            lastDistance2 = 9999;
          } else {
            // Valid close reading
            // If coming from "far", instantly fill history for immediate response!
            if (lastDistance2 > 1200) {
              for (int i = 0; i < SMOOTH_SIZE; i++) history2[i] = d2;
            } else {
              history2[historyIndex % SMOOTH_SIZE] = d2;
            }
            uint32_t sum = 0;
            for (int i = 0; i < SMOOTH_SIZE; i++) sum += history2[i];
            lastDistance2 = sum / SMOOTH_SIZE;
          }
        }
      }
      
      // Advance history index
      historyIndex++;

      // ALWAYS send distances (9999 = nothing detected, app will stop tone)
      char payload[40];
      int length = snprintf(payload, sizeof(payload), "D1:%u D2:%u\n", lastDistance1, lastDistance2);

      // Send via BLE notification
      pCharacteristic->setValue((uint8_t*)payload, length);
      pCharacteristic->notify();
    }
    
    // Read and send battery level periodically
    if (now - lastBatteryRead >= BATTERY_READ_INTERVAL) {
      lastBatteryRead = now;
      
      // IMPORTANT: Pause BLE notifications briefly for clean ADC reading
      delay(10);
      
      // Read raw ADC (average 64 samples for stability)
      uint32_t adcSum = 0;
      uint16_t samples[64];
      for (int i = 0; i < 64; i++) {
        samples[i] = analogRead(BATTERY_PIN);
        adcSum += samples[i];
        delayMicroseconds(500);
      }
      
      // Sort samples to find median (most robust against noise)
      for (int i = 0; i < 63; i++) {
        for (int j = i + 1; j < 64; j++) {
          if (samples[i] > samples[j]) {
            uint16_t temp = samples[i];
            samples[i] = samples[j];
            samples[j] = temp;
          }
        }
      }
      // Use median of middle 32 samples (ignore top and bottom 16)
      uint32_t medianSum = 0;
      for (int i = 16; i < 48; i++) {
        medianSum += samples[i];
      }
      uint16_t adcRaw = medianSum / 32;
      
      // DEBUG: Print raw ADC value
      Serial.printf("ADC raw: %u (min:%u max:%u)\n", adcRaw, samples[0], samples[63]);
      
      // Calculate voltage with ESP32 ADC correction factor
      // ESP32 ADC is not perfectly linear, especially at extremes
      float adcVoltage = (adcRaw / ADC_RESOLUTION) * ADC_REFERENCE;
      
      // Apply voltage divider ratio to get actual battery voltage
      float batteryVoltage = adcVoltage * VOLTAGE_DIVIDER_RATIO;
      
      Serial.printf("Calculated: ADC=%.3fV, Battery=%.2fV\n", adcVoltage, batteryVoltage);
      
      // Calculate percentage based on voltage range
      float percent;
      if (batteryVoltage < BATTERY_MIN_VOLTAGE) {
        percent = 0;
      } else if (batteryVoltage > BATTERY_MAX_VOLTAGE) {
        percent = 100;
      } else {
        percent = (batteryVoltage - BATTERY_MIN_VOLTAGE) / (BATTERY_MAX_VOLTAGE - BATTERY_MIN_VOLTAGE) * 100.0;
      }
      
      uint8_t newReading = (uint8_t)percent;
      Serial.printf("Battery: %.2fV = %d%%\n", batteryVoltage, newReading);
      
      // RATE LIMITING: Battery can only change by max 2% per reading
      // This prevents wild jumps from noise
      const int8_t MAX_CHANGE_PER_READ = 2;
      
      int diff = (int)newReading - (int)batteryPercent;
      if (diff > MAX_CHANGE_PER_READ) {
        batteryPercent += MAX_CHANGE_PER_READ;
      } else if (diff < -MAX_CHANGE_PER_READ) {
        batteryPercent -= MAX_CHANGE_PER_READ;
      } else {
        batteryPercent = newReading;
      }
      
      // Ensure we don't get stuck at 0 if there's a valid reading
      if (batteryPercent == 0 && adcRaw > 200) {
        // ADC is reading something, recalibrate on the fly
        // This means our voltage constants might be wrong
        Serial.println("WARNING: Battery at 0% but ADC has signal - check BATTERY_MIN/MAX_VOLTAGE calibration!");
        batteryPercent = 50;  // Default to 50% rather than showing 0
      }
      
      // Check for low battery and update LED
      bool wasLow = batteryLow;
      batteryLow = (batteryPercent <= BATTERY_LOW_THRESHOLD);
      if (batteryLow != wasLow) {
        updateStatusLED();
      }
      
      // Send battery percentage
      char batPayload[16];
      int batLen = snprintf(batPayload, sizeof(batPayload), "BAT:%u\n", batteryPercent);
      pBatteryChar->setValue((uint8_t*)batPayload, batLen);
      pBatteryChar->notify();
    }
  } else {
    delay(50);
  }
}
