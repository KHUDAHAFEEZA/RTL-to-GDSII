`timescale 1ns/1ps

module tb_fp_full_system;

    reg clk_alpha;
    reg clk_beta;
    reg rst;
    reg instr_v;
    reg [31:0] instr;

    wire FP_DONE;
    wire FP_BUSY;
    wire [31:0] fpu_result;
    wire fpu_overflow;
    wire fpu_inexact;

    wire fpr_write_en;
    wire [3:0] fpr_wr_addr;
    wire [31:0] fpr_wr_data;
    wire [7:0] fpsr_flags;

    wire clk_en_global_out;
    wire fpu_clk_en_out;
    wire alpha_gated_out;
    wire beta_gated_out;
    wire sleep_ff_out;

    //----------------------------------------------------------------------
    // DUT
    //----------------------------------------------------------------------
    fp_top_all_clocks_from_clocklogic dut (
        .alpha_in(clk_alpha),
        .beta_in(clk_beta),
        .rst(rst),
        .instr_v(instr_v),
        .instr(instr),

        .FP_DONE(FP_DONE),
        .FP_BUSY(FP_BUSY),
        .fpu_result(fpu_result),
        .fpu_overflow(fpu_overflow),
        .fpu_inexact(fpu_inexact),

        .fpr_write_en(fpr_write_en),
        .fpr_wr_addr(fpr_wr_addr),
        .fpr_wr_data(fpr_wr_data),
        .fpsr_flags(fpsr_flags),

        .clk_en_global_out(clk_en_global_out),
        .fpu_clk_en_out(fpu_clk_en_out),
        .alpha_gated_out(alpha_gated_out),
        .beta_gated_out(beta_gated_out),
        .sleep_ff_out(sleep_ff_out)
    );

    //----------------------------------------------------------------------
    // Clocks
    //----------------------------------------------------------------------
    initial begin
        clk_alpha = 0;
        forever #5 clk_alpha = ~clk_alpha;      // 100MHz
    end

    initial begin
        clk_beta = 0;
        forever #7 clk_beta = ~clk_beta;        // ~71MHz
    end

    //----------------------------------------------------------------------
    // Send instruction
    //----------------------------------------------------------------------
    task send_instr(input [31:0] INSTR);
    begin
        @(posedge clk_alpha);
        instr <= INSTR;
        instr_v <= 1;
        @(posedge clk_alpha);
        instr_v <= 0;
    end
    endtask

    //----------------------------------------------------------------------
    // Wait until FPU finishes
    //----------------------------------------------------------------------
    task wait_done;
    begin
        wait(FP_DONE == 1);
        @(posedge clk_alpha);
    end
    endtask

    //----------------------------------------------------------------------
    // Main test
    //----------------------------------------------------------------------
    initial begin
        rst = 1;
        instr_v = 0;
        instr = 0;
        #50;
        rst = 0;

        $display("\n===== START SEQUENCE: RESET ? ADD ? MUL ? SUB ? SLEEP ? DIV =====\n");

        //------------------------------------------------------------------
        // Preload FPR values manually
        //------------------------------------------------------------------
        force dut.u_fpr.regfile[1] = 32'h3FC00000;   // R1 = 1.5
        force dut.u_fpr.regfile[2] = 32'h40200000;   // R2 = 2.5
        force dut.u_fpr.regfile[3] = 32'h40A00000;   // R3 = 5.0
        force dut.u_fpr.regfile[4] = 32'h3F800000;   // R4 = 1.0
        force dut.u_fpr.regfile[5] = 32'h40400000;   // R5 = 3.0
        force dut.u_fpr.regfile[6] = 32'h40800000;   // R6 = 4.0
        force dut.u_fpr.regfile[7] = 32'h41000000;   // R7 = 8.0
        force dut.u_fpr.regfile[8] = 32'h40000000;   // R8 = 2.0

        #20;

        //------------------------------------------------------------------
        // 1. FPADD  (60H, ra=1, rb=2)
        //------------------------------------------------------------------
        $display("1) FPADD  R1, R2");
        send_instr(32'h00001260);   // NEXT_BYTE = 0x12
        wait_done;
        $display("Result = %h\n", fpr_wr_data);

        //------------------------------------------------------------------
        // 2. FPMUL (62H, ra=5, rb=6)
        //------------------------------------------------------------------
        $display("2) FPMUL  R5, R6");
        send_instr(32'h00005662);   // NEXT_BYTE = 0x56
        wait_done;
        $display("Result = %h\n", fpr_wr_data);

        //------------------------------------------------------------------
        // 3. FPSUB (61H, ra=3, rb=4)
        //------------------------------------------------------------------
        $display("3) FPSUB  R3, R4");
        send_instr(32'h00003461);   // NEXT_BYTE = 0x34
        wait_done;
        $display("Result = %h\n", fpr_wr_data);

        //------------------------------------------------------------------
        // 4. SLEEP instruction (opcode 50H)
        //------------------------------------------------------------------
        $display("4) SLEEP Instruction");
        send_instr(32'h00000050);   // SLEEP opcode from CONTROL_UNIT
        #50;
        $display("Sleep_ff = %b (1 means sleep ON)\n", sleep_ff_out);

        //------------------------------------------------------------------
        // 5. FPDIV (63H, ra=7, rb=8)
        // NOTE: Your FPU has no divide logic ? expect zero
        //------------------------------------------------------------------
        $display("5) FPDIV  R7, R8");
        send_instr(32'h00007863);   // NEXT_BYTE = 0x78
        wait_done;
        $display("FPDIV Output = %h (likely zero)\n", fpr_wr_data);


        $display("\n===== END OF TEST =====\n");

        #100;
        $stop;
    end

endmodule