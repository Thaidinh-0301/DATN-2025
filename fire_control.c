/*
 * fire_control.c
 * Raspberry Pi: Đọc MLX90640 -> Tính góc -> gửi lệnh UART -> Bật van bơm nước
 * 
*/

#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <wiringPi.h>
#include <wiringPiI2C.h>
#include <wiringSerial.h>
#include "mlx90640_api.h"

// --- ĐỊNH NGHĨA PIN --- //
#define MLX_I2C_ADDR    0x33
#define RELAY_PUMP      0 // GPIO 17
#define RELAY_VALUE     2 // GPIO 27
#define BUZZER          3 // GPIO 22
#define SMOKE_PIN       7 // GPIO 4

// --- HẰNG SỐ --- //
#define FIRE_TEMP       200.0
#define STEPS_PER_REV   200
#define UART_DEVICE     "/dev/serial0"

// --- BIẾN TOÀN CỰC --- //
int i2c_fd, serial_fd;
paramsMLX90640 params;
uint16_t frameData[834];
float frame[768];

// --- KHỞI TẠO MLX90640 --- //
void init_mlx() {
    i2c_fd = wiringPiI2CSetup(MLX_I2C_ADDR);
    if (i2c_fd == -1) { printf("I2C failed!\n"); exit(1); }

    MLX90640_DumpEE(MLX_I2C_ADDR, eeData);
    MLX90640_ExtractParameters(eeData, &params);
    MLX90640_SetRefreshRate(MLX_I2C_ADDR, 0x04); // 8Hz
}

// --- KHỞI TẠO UART --- //
void init_uart() {
    serial_fd = serialOpen(UART_DEVICE, 9600);
    if (serial_fd < 0) { printf("UART failed!\n"); exit(1); }
}

// --- GỬI LỆNH ĐẾN FPGA QUA UART --- //
void send_command(int pan_steps, int tilt_steps, int dir_pan, int dir_tilt) {
    char cmd[32];
    sprintf(cmd, "P%dT%dD%dE%d\n", pan_steps, tilt_steps, dir_pan, dir_tilt);
    serialPuts(serial_fd, cmd);
    printf("Sent: %s", cmd);
}

// --- CHƯƠNG TRÌNH CHÍNH --- //
int main() {
    if (wiringPiSetup() == -1) { printf("wiringPi failed!\n"); return 1; }
    init_mlx();
    init_uart();

    pinMode(RELAY_PUMP, OUTPUT);
    pinMode(RELAY_VALVE, OUTPUT);
    pinMode(BUZZER, OUTPUT);
    pinMode(SMOKE_PIN, INPUT);

    digitalWrite(RELAY_PUMP, LOW);
    digitalWrite(RELAY_VALVE, LOW);
    digitalWrite(BUZZER, LOW);

    while (1) {
        // 1. Đọc frame nhiệt
        MLX90640_GetFrameData(MLX_I2C_ADDR, frameData);
        float Ta = MLX90640_GetTa(frameData, &params);
        MLX90640_CalculateTo(frameData, &params, 0.95, Ta, frame);

        // 2. Tìm điểm nóng nhất
        float max_temp = -100;
        int max_idx = 0;
        for (int i = 0; i < 768; i++) {
            if (frame[i] > max_temp) {
                max_temp = frame[i];
                max_idx = i;
            }
        }

        // 3. Phát hiện lửa
        int fire_detected = (max_temp > FIRE_TEMP) || (digitalRead(SMOKE_PIN) == LOW);

        if (fire_detected) {
            int row = max_idx / 32;
            int col = max_idx % 32;

            int pan_angle = (col * 360) / 32;
            int tilt_angle = (row * 90) / 24;

            int steps_pan = (pan_angle * STEPS_PER_REV) / 360;
            int steps_tilt = (tilt_angle * STEPS_PER_REV) / 360;

            int dir_pan = (col > 16) ? 1 : 0;  // Phải / Trái
            int dir_tilt = (row > 12) ? 1 : 0; // Xuống / Lên

            // 4. Gửi lệnh đến FPGA
            send_command(steps_pan, steps_tilt, dir_pan, dir_tilt);

            // 5. Bật bơm + báo động
            digitalWrite(BUZZER, HIGH);
            digitalWrite(RELAY_VALVE, HIGH);
            digitalWrite(RELAY_PUMP, HIGH);
            delay(5000);  // Phun 5 giây
            digitalWrite(RELAY_PUMP, LOW);
            digitalWrite(RELAY_VALVE, LOW);
            digitalWrite(BUZZER, LOW);

            delay(2000);  // Nghỉ trước khi quét lại
        }

        delay(500);  // Quét mỗi 0.5s
    }

    serialClose(serial_fd);
    return 0;
}
