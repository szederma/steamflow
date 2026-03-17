/*
 * ESP32 + Single VL53L1X TOF Sensor - ONE SENSOR TEST
 * 
 * This code tests just ONE sensor to verify it works.
 * Use this to troubleshoot if you're having issues with dual sensors.
 * 
 * Hardware:
 * - ESP32 Dev Module
 * - 1x TOF400C-VL53L1X sensor
 * - 2x 5.1kΩ pull-up resistors (one for SDA, one for SCL)
 * 
 * Wiring:
 * -------
 * Sensor:
 *   VCC   → ESP32 3V3 (3.3V pin)
 *   GND   → ESP32 GND
 *   SDA   → ESP32 GPIO21 (with 5.1kΩ pull-up to 3V3)
 *   SCL   → ESP32 GPIO22 (with 5.1kΩ pull-up to 3V3)
 *   XSHUT → Leave unconnected (or connect to GPIO25)
 *   GPIO  → Leave unconnected
 * 
 * Expected Serial Output (115200 baud):
 *   Distance: 245mm (24.5cm)
 */

#include <Wire.h>
#include <VL53L1X.h>

// Pin definitions
#define SDA_PIN 21
#define SCL_PIN 22

// Sensor object
VL53L1X sensor;

void setup() {
  Serial.begin(115200);
  delay(1000);
  
  Serial.println("\n\n========================================");
  Serial.println("ESP32 Single TOF Sensor Test");
  Serial.println("========================================\n");
  
  // Initialize I2C
  Wire.begin(SDA_PIN, SCL_PIN);
  Wire.setClock(100000); // 100kHz - good balance of speed and reliability
  Serial.println("I2C initialized at 100kHz");
  
  // Small delay for sensor to power up
  delay(200);
  
  // === Initialize Sensor ===
  Serial.print("Initializing sensor... ");
  
  sensor.setTimeout(1000);
  if (!sensor.init()) {
    Serial.println("FAILED!");
    Serial.println("\n========================================");
    Serial.println("ERROR: Sensor not detected!");
    Serial.println("========================================");
    Serial.println("Troubleshooting steps:");
    Serial.println("1. Check power: VCC to 3V3 (3.3V), GND to GND");
    Serial.println("2. Check I2C: SDA to GPIO21, SCL to GPIO22");
    Serial.println("3. Add pull-ups: 5.1k ohm on SDA and SCL to 3V3");
    Serial.println("4. Try i2c_scanner_test.ino to scan I2C bus");
    Serial.println("========================================\n");
    while (1) delay(1000);
  }
  
  // Sensor found! Configure it
  sensor.setDistanceMode(VL53L1X::Long);
  sensor.setMeasurementTimingBudget(20000); // 20ms timing budget
  sensor.startContinuous(50); // Read every 50ms
  Serial.println("OK (Default address: 0x29)");
  
  Serial.println("\n✓ Sensor initialized successfully!");
  Serial.println("✓ Starting measurements...\n");
  Serial.println("Format: Distance: XXXmm (XX.Xcm)");
  Serial.println("-----------------------------------\n");
  
  delay(500);
}

void loop() {
  // Read sensor
  uint16_t distance = sensor.read();
  
  // Check for errors
  if (sensor.timeoutOccurred()) {
    Serial.println("ERROR: Sensor timeout!");
    delay(50);
    return;
  }
  
  // Print formatted output
  Serial.print("Distance: ");
  Serial.print(distance);
  Serial.print("mm (");
  Serial.print(distance / 10.0, 1);
  Serial.print("cm)");
  
  // Show range status
  if (distance < 50) {
    Serial.print("  [TOO CLOSE]");
  } else if (distance > 4000) {
    Serial.print("  [OUT OF RANGE]");
  } else if (distance < 100) {
    Serial.print("  [Very close]");
  } else if (distance > 3000) {
    Serial.print("  [Far]");
  }
  
  Serial.println();
  
  // Update every 50ms (~20 Hz for easy reading)
  delay(50);
}
