# Freenove Complete Starter Kit (FNK0066)

What is in the box, how each part talks to the Pi, and what PinoutKit can do with it. From Freenove's [parts list, tutorial and code](https://github.com/Freenove/Freenove_Complete_Starter_Kit_for_Raspberry_Pi).

**Works** means that PinoutKit has everything the part needs. It does not mean that the part was tested.

## I²C

All of them share GPIO2 (SDA) and GPIO3 (SCL).

| Part | Chip | Address | Power | PinoutKit |
| --- | --- | --- | --- | --- |
| Accelerometer module | MPU6050 | `0x68` | 3.3 V in our example, 5 V in the tutorial | Works, `tilt` |
| Barometric pressure sensor | BMP180 | `0x77` | 3.3 V only | Works, `tilt` |
| ADC module, 8 bits | ADS7830 or PCF8591 | `0x4B` or `0x48` | 3.3 V | Works |
| LCD module, 2 x 16 letters | PCF8574 | `0x27` or `0x3F` | **5 V** | Works, `tilt` |

The ADC module reads the parts with a changing voltage: joystick, 3 potentiometers, photoresistor and thermistor.

## SPI

| Part | Chip | Pins | Power | PinoutKit |
| --- | --- | --- | --- | --- |
| RFID module, card and key fob | RC522 | SPI0, CE0, reset | 3.3 V only | Works, `card` |
| 3 serial to parallel chips | 74HC595 | 3 outputs, or SPI | 3.3 V | Works |

The 74HC595 chips drive the LED bar graph, the 7-segment displays and the 8 x 8 LED matrix.

## On and off

| Part | Notes | PinoutKit |
| --- | --- | --- |
| 50 LEDs in 5 colors, LED bar graph | 220 Ω each | Works, `simon` |
| 6 small and 4 big buttons, caps in 4 colors | `pull: .up`, other side to ground | Works, `simon` |
| 2 slide switches, vibration switch | Like a button | Works |
| Keypad, 4 x 4 | 8 pins | Works |
| Rotary encoder | Power it with 3.3 V, not with 5 V as in the tutorial | Works |
| Touch, U-shaped photoelectric, Hall, obstacle and microphone sensor | Power them with 3.3 V. The pin order differs between versions | Works |
| Infrared motion sensor, HC-SR501 | 5 V power, 3.3 V signal | Works |
| 2 active buzzers, relay | Through an NPN transistor | Works |
| Stepping motor with ULN2003 driver | 4 outputs, own power | Works |

## PWM and exact times

| Part | Notes | PinoutKit |
| --- | --- | --- |
| Servo, passive buzzer | GPIO 12, 13, 18 or 19 | Works, `PWM` |
| RGB LED | One of these pins for each color | Works, `PWM` |
| Motor with L293D | Own power. Speed from `PWM`, direction from two outputs | Works |
| Ultrasonic module | `changes(timeout:)` tells how long the echo lasts. The echo has 5 V and needs the three 1 kΩ resistors from the tutorial | Works, `Input` |
| DHT11 temperature and humidity | Its pulses differ by only a few 10 µs | Unclear |
| Ring with 8 RGB LEDs | Needs a signal without gaps | Not yet |

## Not on the header

| Part | Notes |
| --- | --- |
| Camera, marked Rev 1.3 | Camera port. Pectin works with Camera Module 2 so far |
| PAM8403 amplifier, 2 speakers, audio cable | For a headphone jack, which the Pi 5 does not have. Never power it from the Pi |

The rest: breadboard, GPIO board with 40-pin cable, power module, battery holder and cable, 80 resistors (220 Ω, 1 kΩ, 10 kΩ), capacitors, diodes, transistors, 3 solder boards, pin headers and 145 wires.
