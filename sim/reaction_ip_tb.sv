`timescale 1ns / 1ps

import axi_vip_pkg::*;
import design_1_axi_vip_0_0_pkg::*;

module reaction_ip_tb();
    bit aclk = 0;
    bit aresetn = 0;
    bit btn_in = 0;
    wire led_out;

    localparam xil_axi_ulong BASE_ADDR  = 32'hC000_0000;
    localparam xil_axi_ulong REG_CTRL   = BASE_ADDR + 32'h00;
    localparam xil_axi_ulong REG_WAIT   = BASE_ADDR + 32'h04;
    localparam xil_axi_ulong REG_STATUS = BASE_ADDR + 32'h08;
    localparam xil_axi_ulong REG_TIME   = BASE_ADDR + 32'h0C;

    xil_axi_prot_t prot = 0;
    xil_axi_resp_t resp;
    bit [31:0] rd_status, rd_time;
    int pass_cnt = 0;
    int fail_cnt = 0;

    // Clock 100 MHz (chu ky 10 ns)
    always #5ns aclk = ~aclk;

    design_1_wrapper DUT (
        .aclk_0    (aclk),
        .aresetn_0 (aresetn),
        .BTN_IN_0  (btn_in),
        .LED_OUT_0 (led_out)
    );

    design_1_axi_vip_0_0_mst_t master_agent;

    initial begin
        master_agent = new("master vip agent", DUT.design_1_i.axi_vip_0.inst.IF);
        master_agent.set_agent_tag("Master VIP");
        master_agent.set_verbosity(0);
        master_agent.start_master();

        #200ns aresetn = 1;
        #50ns;

        // ==========================================================
        // TEST 1: Do hop le (tre co dinh 10 us, phan xa dung 25 us)
        // ==========================================================
        master_agent.AXI4LITE_WRITE_BURST(REG_WAIT, prot, 32'd10, resp);
        master_agent.AXI4LITE_WRITE_BURST(REG_CTRL, prot, 32'h0000_0001, resp); // START=1, RAND_EN=0

        wait (led_out == 1'b1);
        #25000ns; // 25 us
        btn_in = 1'b1;
        #200ns;
        btn_in = 1'b0;
        #100ns;

        master_agent.AXI4LITE_READ_BURST(REG_STATUS, prot, rd_status, resp);
        master_agent.AXI4LITE_READ_BURST(REG_TIME,   prot, rd_time,   resp);

        if (rd_status[3] == 1'b1 && rd_status[4] == 1'b0 &&
            rd_time >= 32'd24 && rd_time <= 32'd26) begin
            $display("[TEST 1] PASS - Valid reaction time = %0d us (expected ~25 us)", rd_time);
            pass_cnt++;
        end else begin
            $display("[TEST 1] FAIL - status=0x%08h, time=%0d us", rd_status, rd_time);
            fail_cnt++;
        end

        // Clear ve IDLE
        master_agent.AXI4LITE_WRITE_BURST(REG_CTRL, prot, 32'h0000_0002, resp);
        master_agent.AXI4LITE_WRITE_BURST(REG_CTRL, prot, 32'h0000_0000, resp);
        #100ns;

        // ==========================================================
        // TEST 2: Phat hien bam som (FALSE_START)
        // ==========================================================
        master_agent.AXI4LITE_WRITE_BURST(REG_WAIT, prot, 32'd50, resp);
        master_agent.AXI4LITE_WRITE_BURST(REG_CTRL, prot, 32'h0000_0001, resp);

        #5000ns; // Moi qua 5 us, LED chua sang -> nhan nut som
        btn_in = 1'b1;
        #200ns;
        btn_in = 1'b0;
        #100ns;

        master_agent.AXI4LITE_READ_BURST(REG_STATUS, prot, rd_status, resp);
        master_agent.AXI4LITE_READ_BURST(REG_TIME,   prot, rd_time,   resp);

        if (rd_status[4] == 1'b1 && led_out == 1'b0 && rd_time == 32'd0) begin
            $display("[TEST 2] PASS - False start detected (status=0x%08h)", rd_status);
            pass_cnt++;
        end else begin
            $display("[TEST 2] FAIL - status=0x%08h, led=%0b, time=%0d", rd_status, led_out, rd_time);
            fail_cnt++;
        end

        master_agent.AXI4LITE_WRITE_BURST(REG_CTRL, prot, 32'h0000_0002, resp);
        master_agent.AXI4LITE_WRITE_BURST(REG_CTRL, prot, 32'h0000_0000, resp);
        #100ns;

        // ==========================================================
        // TEST 3: Che do LFSR ngau nhien (SIM_FAST_RAND=1, phan xa 40 us)
        // ==========================================================
        master_agent.AXI4LITE_WRITE_BURST(REG_WAIT, prot, 32'd5, resp);
        master_agent.AXI4LITE_WRITE_BURST(REG_CTRL, prot, 32'h0000_000D, resp); // START|RAND_EN|SIM_FAST

        wait (led_out == 1'b1);
        #40000ns; // 40 us
        btn_in = 1'b1;
        #200ns;
        btn_in = 1'b0;
        #100ns;

        master_agent.AXI4LITE_READ_BURST(REG_STATUS, prot, rd_status, resp);
        master_agent.AXI4LITE_READ_BURST(REG_TIME,   prot, rd_time,   resp);

        if (rd_status[3] == 1'b1 && rd_time >= 32'd39 && rd_time <= 32'd41) begin
            $display("[TEST 3] PASS - LFSR random mode, reaction time = %0d us", rd_time);
            pass_cnt++;
        end else begin
            $display("[TEST 3] FAIL - status=0x%08h, time=%0d us", rd_status, rd_time);
            fail_cnt++;
        end

        $display("==========================================");
        $display("SUMMARY: %0d PASS, %0d FAIL", pass_cnt, fail_cnt);
        $display("==========================================");
        #50ns $finish;
    end
endmodule