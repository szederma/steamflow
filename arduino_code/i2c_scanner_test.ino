/*
 * I2C Scanner for ESP32 - Use this FIRST to diagnose sensor connection issues
 * 
 * This will scan the I2C bus and show which devices are detected.
 * Upload this code BEFORE the main sensor code to verify your wiring.
 * 
 * Expected results:
 * - With both sensors powered but XSHUT pins not controlled: Should see 0x29 (one or both sensors)
 * - After proper initialization: Should see 0x30 and 0x31
 * - If you see nothing: Wiring problem (check connections, power, pull-ups)
 */

#include <Wire.h>

#define SDA_PIN 21
#define SCL_PIN 22
#define XSHUT_1 25
#define XSHUT_2 26

void setup() {
  Serial.begin(115200);
  delay(1000);
  
  Serial.println("\n\n========================================");
  Serial.println("ESP32 I2C Scanner for TOF Sensors");
  Serial.println("========================================\n");
  
  // Try with sensors enabled
  pinMode(XSHUT_1, OUTPUT);
  pinMode(XSHUT_2, OUTPUT);
  digitalWrite(XSHUT_1, HIGH);
  digitalWrite(XSHUT_2, HIGH);
  delay(200);
  
  Wire.begin(SDA_PIN, SCL_PIN);
  
  // Try different I2C speeds
  Serial.println("Testing different I2C speeds...\n");
  
  // Test 1: 100kHz (standard, most compatible)
  Serial.println("--- Testing at 100 kHz (standard) ---");
  Wire.setClock(100000);
  scanI2C();
  delay(2000);
  
  // Test 2: 50kHz (very slow, maximum compatibility)
  Serial.println("\n--- Testing at 50 kHz (slow, max compatibility) ---");
  Wire.setClock(50000);
  scanI2C();
  delay(2000);
  
  // Test 3: 400kHz (fast mode)
  Serial.println("\n--- Testing at 400 kHz (fast mode) ---");
  Wire.setClock(400000);
  scanI2C();
  
  Serial.println("\n========================================");
  Serial.println("Diagnosis:");
  Serial.println("========================================");
  Serial.println("If you see devices:");
  Serial.println("  - 0x29: TOF sensor(s) at default address (GOOD!)");
  Serial.println("  - Other addresses: Check your connections");
  Serial.println("");
  Serial.println("If you see NO devices:");
  Serial.println("  1. Check power: Sensors need 3.3V (NOT 5V!)");
  Serial.println("  2. Check wiring: SDA to GPIO21, SCL to GPIO22");
  Serial.println("  3. Add pull-up resistors: 4.7k ohm on SDA and SCL");
  Serial.println("  4. Check sensor boards are not damaged");
  Serial.println("  5. Try one sensor at a time");
  Serial.println("========================================\n");
}

void scanI2C() {
  byte error, address;
  int deviceCount = 0;

  Serial.println("Scanning I2C bus...");

  for (address = 1; address < 127; address++) {
    Wire.beginTransmission(address);
    error = Wire.endTransmission();

    if (error == 0) {
      Serial.print("✓ Device found at 0x");
      if (address < 16) Serial.print("0");
      Serial.print(address, HEX);
      
      if (address == 0x29) {
        Serial.print(" (VL53L1X TOF sensor - default address)");
      } else if (address == 0x30) {
        Serial.print(" (Sensor 1 - custom address)");
      } else if (address == 0x31) {
        Serial.print(" (Sensor 2 - custom address)");
      }
      Serial.println();
      deviceCount++;
    }
  }

  if (deviceCount == 0) {
    Serial.println("✗ NO I2C devices found!");
    Serial.println("  → Check your wiring and power!");
  } else {
    Serial.print("\n✓ Found ");
    Serial.print(deviceCount);
    Serial.println(" device(s)");
  }
}

void loop() {
  // Do nothing - we only scan once
  delay(5000);
}
