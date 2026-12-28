#include "xparameters.h"
#include "xil_types.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xuartlite_l.h"

/* Dia chi nen lay tu xparameters.h (du phong dung theo Address Editor) */
#if defined(XPAR_REACTION_IP_0_S_AXI_BASEADDR)
  #define REACTION_BASE  XPAR_REACTION_IP_0_S_AXI_BASEADDR
#elif defined(XPAR_REACTION_IP_0_BASEADDR)
  #define REACTION_BASE  XPAR_REACTION_IP_0_BASEADDR
#else
  #define REACTION_BASE  0x44A00000U
#endif

#if defined(XPAR_AXI_UARTLITE_0_BASEADDR)
  #define UART_BASE      XPAR_AXI_UARTLITE_0_BASEADDR
#else
  #define UART_BASE      0x40600000U
#endif

/* Ban do thanh ghi cua reaction_ip */
#define REG_CTRL         0x00U
#define REG_WAIT_CFG     0x04U
#define REG_STATUS       0x08U
#define REG_TIME_US      0x0CU

/* Cac bit dieu khien (CTRL) */
#define CTRL_START       (1U << 0)
#define CTRL_CLEAR       (1U << 1)
#define CTRL_RAND_EN     (1U << 2)

/* Cac bit trang thai (STATUS) */
#define STAT_DONE        (1U << 3)
#define STAT_FALSE       (1U << 4)
#define STAT_TIMEOUT     (1U << 6)

/* Thoi gian cho toi thieu truoc khi bat LED: 1.000.000 us = 1 giay */
#define MIN_WAIT_US      1000000U

static void delay_short(u32 loops)
{
    volatile u32 i;
    for (i = 0; i < loops; i++) {
        /* Cho don gian cho RX FIFO nhan du ky tu CR/LF */
    }
}

static void uart_flush_rx(void)
{
    while (!XUartLite_IsReceiveEmpty(UART_BASE)) {
        (void)XUartLite_RecvByte(UART_BASE);
    }
}

static void reaction_clear(void)
{
    Xil_Out32(REACTION_BASE + REG_CTRL, CTRL_CLEAR);
    Xil_Out32(REACTION_BASE + REG_CTRL, 0U);
}

static void print_banner(void)
{
    xil_printf("\r\n==============================================\r\n");
    xil_printf("  DO THOI GIAN PHAN XA - REACTION IP (us)\r\n");
    xil_printf("  LED: LD4 (H5) | Nut nhan: BTN0 (D9)\r\n");
    xil_printf("  REACTION_BASE = 0x%08x\r\n", (unsigned int)REACTION_BASE);
    xil_printf("  Gui phim bat ky de choi | Gui 'r' de reset\r\n");
    xil_printf("==============================================\r\n");
}

int main(void)
{
    u32 round = 0;
    u32 valid_cnt = 0;
    u32 min_us = 0xFFFFFFFFU;
    u32 max_us = 0;
    u32 sum_us = 0;

    reaction_clear();
    delay_short(2000000U);   /* Cho duong truyen UART on dinh sau khi nap bitstream */
    uart_flush_rx();
    xil_printf("\r\n");
    print_banner();

    while (1) {
        xil_printf("\r\n[Luot %d] Gui phim bat ky (hoac 'r' de xoa thong ke): ",
                   (int)(round + 1U));

        /* Cho 1 ky tu tu Terminal, sau do xa bo \r\n con sot trong RX FIFO */
        u8 cmd = XUartLite_RecvByte(UART_BASE);
        delay_short(300000U);
        uart_flush_rx();

        if (cmd == 'r' || cmd == 'R') {
            round = 0;
            valid_cnt = 0;
            min_us = 0xFFFFFFFFU;
            max_us = 0;
            sum_us = 0;
            xil_printf("\r\n  [INFO] Da xoa lich su thong ke.\r\n");
            continue;
        }

        round++;
        xil_printf("\r\n  -> CHUAN BI! Cho LD4 sang roi bam BTN0 ngay...\r\n");

        /* Reset IP, cau hinh tre 1s + ngau nhien LFSR (0..4.19s) va bat dau */
        reaction_clear();
        Xil_Out32(REACTION_BASE + REG_WAIT_CFG, MIN_WAIT_US);
        Xil_Out32(REACTION_BASE + REG_CTRL, CTRL_START | CTRL_RAND_EN);

        /* Cho phan cung bao hoan thanh hoac bam som */
        u32 status;
        do {
            status = Xil_In32(REACTION_BASE + REG_STATUS);
        } while ((status & (STAT_DONE | STAT_FALSE)) == 0U);

        if (status & STAT_FALSE) {
            xil_printf("  [LOI] BAM SOM! Ban da nhan BTN0 truoc khi LD4 sang.\r\n");
        } else if (status & STAT_TIMEOUT) {
            xil_printf("  [TIMEOUT] Qua 10 giay chua nhan nut.\r\n");
        } else {
            u32 t_us = Xil_In32(REACTION_BASE + REG_TIME_US);
            u32 ms_int = t_us / 1000U;
            u32 ms_frac = t_us % 1000U;

            valid_cnt++;
            sum_us += t_us;
            if (t_us < min_us) min_us = t_us;
            if (t_us > max_us) max_us = t_us;
            u32 avg_us = sum_us / valid_cnt;

            xil_printf("  [KQ] Thoi gian phan xa: %d us (%d.%03d ms)\r\n",
                       (int)t_us, (int)ms_int, (int)ms_frac);
            xil_printf("  [Thong ke %d luot] Min: %d us | Max: %d us | TB: %d us\r\n",
                       (int)valid_cnt, (int)min_us, (int)max_us, (int)avg_us);
        }

        reaction_clear();
    }

    return 0;
}
