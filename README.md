# Thiết kế IP đo thời gian phản xạ (Reaction IP) giao tiếp AXI4-Lite trên hệ thống MicroBlaze

> **Đề tài:** *Thiết kế IP đo thời gian phản xạ (Reaction IP) giao tiếp AXI4-Lite trên hệ thống MicroBlaze (bật LED ngẫu nhiên, đo thời gian đến lúc nhấn nút theo đơn vị µs)*
>
> - **Học phần:** Thiết kế hệ thống nhúng — Học viện Kỹ thuật Mật mã (Khoa Điện tử Vi mạch, Bộ môn Điện tử Máy tính)
> - **Sinh viên thực hiện:** Đặng Đình Dũng (`DT070113` – `DT7A`)
> - **Giảng viên hướng dẫn:** ThS. Nguyễn Thanh Ngọc
> - **Báo cáo đầy đủ (PDF):** [Bao_Cao_Thiet_Ke_He_Thong_Nhung_Reaction_IP.pdf](Bao_Cao_Thiet_Ke_He_Thong_Nhung_Reaction_IP.pdf)

---

## 1. Giới thiệu

Hệ thống đo thời gian phản xạ được xây dựng theo mô hình **đồng thiết kế phần cứng – phần mềm (HW/SW Co-design)** trên bo mạch FPGA **Digilent Arty A7-35T** (`xc7a35ticsg324-1L`):

- **Phần mềm (MicroBlaze `microblaze_0`):** Điều khiển luồng trò chơi, giao tiếp người dùng qua cổng USB-UART (`axi_uartlite_0` tại `0x4060_0000`, `9600 bps, 8N1`), cấu hình ngoại vi qua bus AXI4-Lite và tính toán thống kê cộng dồn (`Min / Max / TB`).
- **Phần cứng (Custom IP `reaction_ip_0`):** Kết nối qua bus AXI4-Lite 32-bit (địa chỉ nền `0x44A0_0000`), đảm nhiệm toàn bộ các tác vụ thời gian thực chính xác đến từng micro-giây (`µs`) trên miền xung nhịp đồng bộ `100 MHz`: tạo trễ ngẫu nhiên bằng LFSR 32-bit, điều khiển LED kích thích `LD4 (H5)`, đồng bộ nút nhấn `BTN0 (D9)`, phát hiện bấm sớm (`FALSE_START`) và tự động ngắt khi quá hạn (`TIMEOUT` 10 giây).

![Sơ đồ tổng quan hệ thống đo thời gian phản xạ](docs/images/fig1_1_system_overview.jpg)

---

## 2. Công cụ và thiết bị

| Hạng mục | Thông số chi tiết |
| :--- | :--- |
| **Bo mạch FPGA** | Digilent Arty A7-35T (`xc7a35ticsg324-1L`, Board Part `digilentinc.com:arty-a7-35:part0:1.1`) |
| **Công cụ phát triển** | Xilinx Vivado 2022.2 & Vitis IDE 2022.2 |
| **Ngôn ngữ thiết kế** | VHDL (Custom IP & Unit Testbench), SystemVerilog (AXI VIP Testbench), C (Firmware MicroBlaze) |
| **Giao tiếp hệ thống** | AXI4-Lite 32-bit (Base `0x44A0_0000`, phạm vi `64 KB`), USB-UART (`COM8`, `9600 bps, 8N1`) |
| **Xung nhịp & Bộ nhớ** | `100 MHz` (`clk_wiz_1`), `64 KB` LMB BRAM (`16 × RAMB36E1`) |

---

## 3. Các chức năng chính

- **Tạo thời gian chờ ngẫu nhiên bằng LFSR 32-bit:** Khởi tạo seed `0xACE1BEEF` chạy tự do ở `100 MHz` (`x^32 + x^22 + x^2 + x + 1`), cộng thêm `0..4,194 s` (`lfsr[21:0]` khi chạy thực tế) vào mức chờ tối thiểu `1 s` (`1.000.000 µs`), giúp tổng độ trễ trước khi bật đèn nằm trong khoảng `1,000 s .. 5,194 s`.
- **Đo thời gian phản xạ chính xác theo đơn vị `µs`:** Xung nhịp hệ thống `100 MHz`, bộ chia `us_div` đếm `0..99` tạo nhịp chuẩn `1 µs`.
- **Đồng bộ hóa nút nhấn chống metastability:** Tín hiệu nút nhấn bất đồng bộ `BTN_IN` đi qua 2 tầng Flip-Flop (`btn_sync1`, `btn_sync2`) đồng bộ hoàn toàn theo sườn lên xung nhịp `100 MHz`.
- **Xử lý đầy đủ các tình huống ngoại lệ & thống kê:**
  - Phát hiện bấm sớm trước khi đèn `LD4` sáng (`FALSE_START`).
  - Tự động tắt LED và ngắt lượt đo khi quá hạn `10 giây` (`TIMEOUT = 10.000.000 µs`).
  - Hiển thị kết quả theo cả hai đơn vị `µs` và `ms`, cập nhật thống kê `Min / Max / TB` sau mỗi lượt hợp lệ và xóa lịch sử bằng phím `'r'` hoặc `'R'`.

| Máy trạng thái hữu hạn (FSM) lõi `u_reaction_core` | Lưu đồ thuật toán phần mềm `main.c` |
| :---: | :---: |
| ![FSM lõi u_reaction_core](docs/images/fig3_1_fsm_core.jpg) | ![Lưu đồ thuật toán main.c](docs/images/fig3_2_flowchart_main.jpg) |

---

## 4. Cấu trúc mã nguồn

```text
Reaction-IP-AXI4Lite-MicroBlaze-FPGA/
├── README.md                                         # Tài liệu giới thiệu, hướng dẫn vận hành & kết quả kiểm chứng
├── .gitignore                                        # Bộ lọc tệp sinh tự động Vivado/Vitis/LaTeX/Windows
├── Bao_Cao_Thiet_Ke_He_Thong_Nhung_Reaction_IP.pdf   # Báo cáo môn Thiết kế hệ thống nhúng (đề tài reaction_ip)
├── hdl/
│   ├── reaction_core.vhd                             # Lõi chức năng FSM 5 trạng thái, LFSR 32-bit, bộ đếm 1 µs
│   ├── reaction_ip_v1_0_S_AXI.vhd                    # Giao diện AXI4-Lite Slave 32-bit (4 thanh ghi)
│   └── reaction_ip_v1_0.vhd                          # Top wrapper của Custom IP reaction_ip (v1.0)
├── sim/
│   ├── tb_reaction_core.vhd                          # Unit Testbench VHDL (4 kịch bản gồm TIMEOUT)
│   └── reaction_ip_tb.sv                             # Testbench SystemVerilog dùng AXI VIP (3 kịch bản, 0 ERROR)
├── constraints/
│   └── reaction.xdc                                  # Ràng buộc chân vật lý LED_OUT_0 (H5) và BTN_IN_0 (D9)
├── sw/
│   ├── main.c                                        # Firmware điều khiển MicroBlaze trên Vitis 2022.2
│   └── driver_Makefile                               # Makefile driver đã sửa lỗi wildcard cho Vitis 2022.2 trên Windows
└── docs/
    ├── log_kit_moi.txt                               # Bản ghi nguyên bản 8 lượt đo thực tế trên Vitis Serial Terminal
    └── images/
        ├── fig1_1_system_overview.jpg                # Sơ đồ tổng quan hệ thống (COM8)
        ├── fig3_1_fsm_core.jpg                       # Sơ đồ FSM 5 trạng thái lõi u_reaction_core
        ├── fig3_2_flowchart_main.jpg                 # Lưu đồ thuật toán main.c
        ├── fig3_4_block_design.jpg                   # Sơ đồ khối Block Design MicroBlaze (design_1)
        ├── fig3_10_sim_axi_vip.jpg                   # Sóng mô phỏng AXI VIP (3 PASS, 0 ERROR)
        └── fig3_17_terminal_8_turns.jpg              # Nhật ký thực nghiệm 8 lượt đo trên COM8
```

> **Lưu ý về `sw/driver_Makefile`:** Tệp được trích từ `ip_repo/reaction_ip_1_0/drivers/reaction_ip_v1_0/src/Makefile`, đã thay danh sách wildcard mặc định (`*.c`, `*.o`) gây lỗi build BSP của Vivado/Vitis 2022.2 trên Windows bằng danh sách tường minh `LIBSOURCES=reaction_ip.c reaction_ip_selftest.c` và `OUTS=reaction_ip.o reaction_ip_selftest.o`.

---

## 5. Gán chân & Điều khiển / Vận hành

### 5.1. Gán chân phần cứng trên Digilent Arty A7-35T

| Cổng External | Chiều | Chân (Pin) | Chuẩn I/O | Nguồn ràng buộc | Chức năng trên kit Arty A7-35T |
| :--- | :---: | :---: | :---: | :--- | :--- |
| `LED_OUT_0` | OUTPUT | `H5` | `LVCMOS33` | `constraints/reaction.xdc` | Đèn LED đơn xanh lá `LD4` (kích thích phản xạ) |
| `BTN_IN_0` | INPUT | `D9` | `LVCMOS33` | `constraints/reaction.xdc` | Nút nhấn `BTN0` (Active-HIGH, nút phản xạ) |
| `reset` | INPUT | `C2` | `LVCMOS33` | Board Flow | Nút Reset đỏ `CK_RST` (Active-LOW) |
| `sys_clock` | INPUT | `E3` | `LVCMOS33` | Board Flow | Dao động thạch anh `100 MHz` |
| `usb_uart_rxd` / `usb_uart_txd` | IN / OUT | `A9` / `D10` | `LVCMOS33` | Board Flow | Cổng nối tiếp USB-UART (`9600 bps, 8N1`) |

![Sơ đồ khối Block Design trên Vivado 2022.2](docs/images/fig3_4_block_design.jpg)

### 5.2. Bản đồ 4 thanh ghi AXI4-Lite (`BASEADDR = 0x44A0_0000`)

| Offset | Tên thanh ghi | Quyền | Trường bit & Chức năng |
| :---: | :--- | :---: | :--- |
| `0x00` | `REG_CTRL` | R/W | `[0] START` (kích cạnh lên), `[1] CLEAR` (xóa đồng bộ theo mức `'1'`), `[2] RAND_EN` (bật trễ LFSR), `[3] SIM_FAST` (`'1'`: lấy `lfsr[4:0]` cho mô phỏng; `'0'`: lấy `lfsr[21:0]` thực tế) |
| `0x04` | `REG_WAIT_CFG` | R/W | `[31:0] WAIT_BASE_US` — Thời gian chờ tối thiểu trước khi bật LED theo đơn vị `µs` (firmware cấu hình `1.000.000 µs` = `1 s`) |
| `0x08` | `REG_STATUS` | RO | `[2:0] STATE_CODE` (`0`: IDLE, `1`: WAIT_RAND, `2`: MEASURE, `3`: DONE, `4`: FALSE_START), `[3] DONE`, `[4] FALSE_START`, `[5] LED_STATE`, `[6] TIMEOUT` |
| `0x0C` | `REG_TIME_US` | RO | `[31:0] TIME_US` — Thời gian phản xạ đo được theo `µs` (`0` khi `FALSE_START`, `10.000.000` khi `TIMEOUT`) |

### 5.3. Hướng dẫn vận hành trên Serial Terminal

1. Mở Vitis Serial Terminal (hoặc Tera Term / PuTTY), kết nối cổng USB-UART của kit (`COM8`) với cấu hình **`9600 bps, 8N1`**.
2. Nạp Bitstream và chạy ứng dụng `reaction_app.elf` để hiển thị banner khởi động.
3. Gửi **phím bất kỳ** trên Terminal để bắt đầu lượt đo mới.
4. Chờ đèn **`LD4 (H5)`** bật sáng (sau khoảng ngẫu nhiên `1 – 5,19 s`) và nhấn ngay nút **`BTN0 (D9)`**:
   - Nhấn trước khi `LD4` sáng: báo `[LOI] BAM SOM!`.
   - Không nhấn sau `10 giây`: đèn tự tắt và báo `[TIMEOUT]`.
   - Nhấn hợp lệ: hiển thị thời gian phản xạ (`µs` / `ms`) và thống kê `Min / Max / TB`.
5. Gửi phím **`'r'`** hoặc **`'R'`** để xóa lịch sử thống kê và đưa bộ đếm lượt về `[Luot 1]`.

---

## 6. Kết quả kiểm chứng (Mô phỏng, Tài nguyên & Thực nghiệm trên kit)

### 6.1. Kiểm chứng mô phỏng (Vivado xsim 2022.2)

- **Unit Test lõi phần cứng (`sim/tb_reaction_core.vhd`):** Đạt **`4/4 PASS, 0 FAIL, 0 ERROR`**, kiểm tra đủ 4 kịch bản:
  1. Đo bình thường (`wait = 10 µs`, trễ bấm `25 µs` → `time_us = 25 µs`, `DONE = 1`).
  2. Bấm sớm `FALSE_START` (bấm tại `5 µs` khi đèn tắt → `FALSE = 1`, `time_us = 0`).
  3. Chế độ ngẫu nhiên LFSR 2 lượt liên tiếp (`wait1 = 32,015 µs ≠ wait2 = 13,015 µs`).
  4. Quá hạn `TIMEOUT` với generic `C_TIMEOUT_US = 100` (scale `1:100.000` → `TIMEOUT = 1`, `DONE = 1`, `led = 0`, `time_us = 100 µs`).
- **Mô phỏng giao tiếp bus AXI VIP (`sim/reaction_ip_tb.sv`):** Đạt **`3/3 PASS, 0 FAIL, 0 ERROR`** (reset `200 ns` ≥ 16 chu kỳ theo UG1037, mọi giao dịch ghi/đọc AXI4-Lite đều phản hồi `XIL_AXI_RESP_OKAY`).

![Sóng mô phỏng AXI VIP và kết quả 3 PASS, 0 ERROR](docs/images/fig3_10_sim_axi_vip.jpg)

### 6.2. Tài nguyên phần cứng, Định thời và Công suất (sau Implementation – Routed)

| Thành phần / Chỉ tiêu | Slice LUTs | Slice Registers (FF) | BRAM (`RAMB36`) | DSP48E1 | Công suất |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Toàn hệ thống (`design_1_wrapper`)** | **1.541** (`7,41%`) | **1.562\*** (`3,75%`) | **16** (`32,0%`) | **0** (`0%`) | **0,187 W** |
| **Riêng Custom IP (`reaction_ip_0`)** | **164** (`0,79%`) | **255** (`0,61%`) | **0** (`0%`) | **0** (`0%`) | **0,002 W** |
| ↳ `u_reaction_core` (lõi chức năng) | 150 | 149 | 0 | 0 | — |
| ↳ `reaction_ip_v1_0_S_AXI_inst` | 14 | 106 | 0 | 0 | — |

*\*Ghi chú: 1.562 Slice Registers toàn hệ thống gồm 1.561 Flip-Flop thuần và 1 phần tử Register as AND/OR (`AND2B1L`), 0 Latch.*

- **Định thời (Timing @ `100 MHz`):** Đạt 100%, `0` đường vi phạm trên toàn bộ `5.192` endpoints:
  - **`WNS = +2,077 ns`** (`TNS = 0,000 ns`, tần số ước tính `Fmax ≈ 126,2 MHz`)
  - **`WHS = +0,044 ns`** (`THS = 0,000 ns`)
  - **`WPWS = +3,000 ns`** (`TPWS = 0,000 ns`)
- **Công suất & Nhiệt độ:** Tổng công suất `0,187 W` (Dynamic `0,125 W`, Static `0,062 W`), nhiệt độ tiếp giáp `Tj = 25,9 °C`.
- **Firmware MicroBlaze (`reaction_app.elf`):** Kích thước `10.648 byte` (`text = 7.272 B`, `data = 268 B`, `bss = 3.108 B`, chiếm ~16,2% trong 64 KB BRAM), biên dịch sạch `0 errors, 0 warnings`.

### 6.3. Kết quả thực nghiệm 8 lượt đo trên kit Digilent Arty A7-35T (`COM8`, `9600 bps, 8N1`)

Toàn bộ nhật ký gốc được lưu tại [docs/log_kit_moi.txt](docs/log_kit_moi.txt). Hệ thống vượt qua đầy đủ 4 kịch bản cốt lõi trong 8 lượt liên tiếp:

- **5 lượt đo hợp lệ (Lượt 1 – Lượt 5):** Dao động từ **`492.882 µs`** đến **`1.115.972 µs`**, trung bình **`TB = 779.974 µs`** (khớp chính xác `3.899.871 / 5 = 779.974`):
  - Lượt 1: `1.115.972 µs` (`1115,972 ms`)
  - Lượt 2: `732.108 µs` (`732,108 ms`)
  - Lượt 3: `914.605 µs` (`914,605 ms`)
  - Lượt 4: `644.304 µs` (`644,304 ms`)
  - Lượt 5: `492.882 µs` (`492,882 ms`)
- **Lượt 6 – Bấm sớm (`FALSE_START`):** Nhấn `BTN0` trước khi `LD4` sáng → báo `[LOI] BAM SOM!`, không làm sai lệch thống kê 5 lượt hợp lệ.
- **Lượt 7 – Quá hạn (`TIMEOUT`):** Không nhấn nút sau khi `LD4` sáng → đúng sau 10 giây đèn `LD4` tự tắt và báo `[TIMEOUT] Qua 10 giay chua nhan nut.`.
- **Lượt 8 – Xóa lịch sử (`'r'`):** Gửi phím `'r'` → báo `[INFO] Da xoa lich su thong ke.` và đặt lại về `[Luot 1]`.

![Log thực nghiệm 8 lượt đo trên Vitis Serial Terminal COM8](docs/images/fig3_17_terminal_8_turns.jpg)

---

## 7. Video kết quả thực nghiệm

Video ghi hình toàn bộ quá trình chạy demo thực tế hệ thống đo thời gian phản xạ `reaction_ip` trên kit Digilent Arty A7-35T (đầy đủ 4 kịch bản: đo hợp lệ, bấm sớm `FALSE_START`, quá hạn `TIMEOUT` 10 giây và reset thống kê `'r'`):

- **Google Drive:** [https://drive.google.com/drive/folders/1W-VBDDQMrky-tSKKip2W_q5Vz0MDrmoc](https://drive.google.com/drive/folders/1W-VBDDQMrky-tSKKip2W_q5Vz0MDrmoc)
