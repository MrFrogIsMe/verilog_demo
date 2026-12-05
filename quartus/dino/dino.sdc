create_clock -name clk50 -period 20.000 [get_ports MAX10_CLK1_50]
# OV7670 的像素時脈（25 MHz），和板子的 50 MHz 不同步：兩邊只靠雙時脈 RAM 和兩級同步交接
create_clock -name cam_pclk -period 40.000 [get_ports CAM_PCLK]
set_clock_groups -asynchronous -group [get_clocks clk50] -group [get_clocks cam_pclk]
derive_clock_uncertainty
