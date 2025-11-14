# Cài thư viện MLX90640
wget https://files.waveshare.com/upload/5/57/Mlx90640_thermal_camera.zip
unzip Mlx90640_thermal_camera.zip
cd mlx90640_thermal_camera/RaspberryPi/cpp/
sudo ./install.sh

# Compile code
gcc fire_control.c -o fire_control -lwiringPi -lm -lmlx90640
sudo ./fire_control