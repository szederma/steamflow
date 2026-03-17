/*
 * ESP32 + Dual VL53L1X TOF Sensors - SIMPLE TEST (No BLE)
 * 
 * This code just reads both sensors and prints to Serial Monitor.
 * Use this to verify your sensors work BEFORE adding BLE.
 * 
 * Hardware:
 * - ESP32 Dev Module
 * - 2x TOF400C-VL53L1X sensors
 * - 2x 5.1kΩ pull-up resistors (one for SDA, one for SCL)
 * 
 * Wiring:
 * -------
 * Both Sensors:
 *   VCC   → ESP32 3V3 (3.3V pin)
 *   GND   → ESP32 GND
 *   SDA   → ESP32 GPIO21 (with 5.1kΩ pull-up to 3V3)
 *   SCL   → ESP32 GPIO22 (with 5.1kΩ pull-up to 3V3)
 * 
 * Sensor 1 only:
 *   XSHUT → ESP32 GPIO25
 * 
 * Sensor 2 only:
 *   XSHUT → ESP32 GPIO26
 * 
 * Expected Serial Output (115200 baud):
 *   Sensor1: 245mm (24.5cm)  |  Sensor2: 312mm (31.2cm)
 */

#include <Wire.h>
#include <VL53L1X.h>

// Pin definitions
#define SDA_PIN 21
#define SCL_PIN 22
#define XSHUT_1 25
#define XSHUT_2 26

// Sensor objects
VL53L1X sensor1;
VL53L1X sensor2;

void setup() {
  Serial.begin(115200);
  delay(1000);
  
  Serial.println("\n\n========================================");
  Serial.println("ESP32 Dual TOF Sensor Test (No BLE)");
  Serial.println("========================================\n");
  
  // Initialize I2C
  Wire.begin(SDA_PIN, SCL_PIN);
  Wire.setClock(100000); // 100kHz - good balance of speed and reliability
  Serial.println("I2C initialized at 100kHz");
  
  // Configure XSHUT pins
  pinMode(XSHUT_1, OUTPUT);
  pinMode(XSHUT_2, OUTPUT);
  
  // Disable both sensors initially
  digitalWrite(XSHUT_1, LOW);
  digitalWrite(XSHUT_2, LOW);
  delay(200);
  
  // === Initialize Sensor 1 ===
  Serial.print("Initializing Sensor 1... ");
  digitalWrite(XSHUT_1, HIGH);
  delay(200);
  
  sensor1.setTimeout(1000);
  if (!sensor1.init()) {
    Serial.println("FAILED!");
    Serial.println("ERROR: Sensor 1 not detected!");
    Serial.println("Check wiring and pull-up resistors!");
    while (1) delay(1000);
  }
  
  sensor1.setAddress(0x30);
  sensor1.setDistanceMode(VL53L1X::Long);
  sensor1.setMeasurementTimingBudget(20000);
  sensor1.startContinuous(50); // Read every 50ms
  Serial.println("OK (Address: 0x30)");
  
  // === Initialize Sensor 2 ===
  Serial.print("Initializing Sensor 2... ");
  digitalWrite(XSHUT_2, HIGH);
  delay(200);
  
  sensor2.setTimeout(1000);
  if (!sensor2.init()) {
    Serial.println("FAILED!");
    Serial.println("ERROR: Sensor 2 not detected!");
    Serial.println("Check wiring and pull-up resistors!");
    while (1) delay(1000);
  }
  
  sensor2.setAddress(0x31);
  sensor2.setDistanceMode(VL53L1X::Long);
  sensor2.setMeasurementTimingBudget(20000);
  sensor2.startContinuous(50); // Read every 50ms
  Serial.println("OK (Address: 0x31)");
  
  Serial.println("\n✓ Both sensors initialized!");
  Serial.println("✓ Starting measurements...\n");
  Serial.println("Format: Sensor1: XXXmm (XX.Xcm)  |  Sensor2: XXXmm (XX.Xcm)");
  Serial.println("--------------------------------------------------------\n");
  
  delay(500);
}

void loop() {
  // Read both sensors
  uint16_t distance1 = sensor1.read();
  uint16_t distance2 = sensor2.read();
  
  // Check for errors
  if (sensor1.timeoutOccurred()) {
    distance1 = 0;
  }
  if (sensor2.timeoutOccurred()) {
    distance2 = 0;
  }
  
  // Print formatted output
  Serial.print("Sensor1: ");
  if (distance1 == 0) {
    Serial.print("ERROR  ");
  } else {
    Serial.print(distance1);
    Serial.print("mm (");
    Serial.print(distance1 / 10.0, 1);
    Serial.print("cm)");
  }
  
  Serial.print("  |  Sensor2: ");
  if (distance2 == 0) {
    Serial.print("ERROR  ");
  } else {
    Serial.print(distance2);
    Serial.print("mm (");
    Serial.print(distance2 / 10.0, 1);
    Serial.print("cm)");
  }
  
  Serial.println();
  
  // Update every 50ms (~20 Hz for easy reading)
  delay(50);
}
