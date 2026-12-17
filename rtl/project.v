
`timescale 1ns/1ps

module fp_top_all_clocks_from_clocklogic(
    input  wire        alpha_in,      // base alpha clock (raw)
    input  wire        beta_in,       // base beta clock (raw)
    input  wire        rst,           // active-high reset
    input  wire        instr_v,
    input  wire [31:0] instr,

    // observability outputs
    output wire        FP_DONE,
    output wire        FP_BUSY,
    output wire [31:0] fpu_result,
    output wire        fpu_overflow,
    output wire        fpu_inexact,

    // writeback info
    output wire        fpr_write_en,
    output wire [3:0]  fpr_wr_addr,
    output wire [31:0] fpr_wr_data,
    output wire [7:0]  fpsr_flags,

    // expose clock-control outputs for debug/observation
    output wire        clk_en_global_out,
    output wire        fpu_clk_en_out,
    output wire        alpha_gated_out,
    output wire        beta_gated_out,
    output wire        sleep_ff_out
);

    // ------------------------------------------------------------------
    // Internal nets (decoder interface updated)
    // ------------------------------------------------------------------
    wire       c14;            // FP enable
    wire [1:0] c16_15;        // FP op from new decoder
    wire       c17;            // FP start pulse
    wire [1:0] c23_22;        // PC increment control (not used here)
    wire [3:0] ra;            // source A
    wire [3:0] rb;            // source B

    // datapath nets
    wire [3:0] addr_A;
    wire [3:0] addr_B;
    wire [31:0] rdata1;
    wire [31:0] rdata2;

    wire HOLD;
    wire [31:0] fpu_op_A;
    wire [31:0] fpu_op_B;
    wire [1:0]  fpu_opcode;
    wire        fpu_start_internal;

    // control nets
    wire SLEEP_from_control;
    wire C21_from_control;

    // outputs from Clock_Unit_Logic
    wire clocklogic_sleep_ff;
    wire clocklogic_clk_en_global;
    wire clocklogic_fpu_clk_en;
    wire clocklogic_alpha_gated;
    wire clocklogic_beta_gated;

    // ----------------------------------------------------------------------------
    // CONTROL_UNIT: decodes SLEEP/C21 from instr[7:0]
    // ----------------------------------------------------------------------------
    CONTROL_UNIT cu (
        .opcode (instr[7:0]),
        .SLEEP  (SLEEP_from_control),
        .C21    (C21_from_control)
    );

    // ----------------------------------------------------------------------------
    // CLK_GATE_AB (combinational gate) - kept for visibility only (not fed into clock logic)
    // ----------------------------------------------------------------------------
    wire clk_gate_ab_alpha;
    wire clk_gate_ab_beta;
    CLK_GATE_AB clk_gate_ab_inst (
        .ALPHA_IN   (alpha_in),
        .BETA_IN    (beta_in),
        .SLEEP      (SLEEP_from_control),
        .C21        (C21_from_control),
        .ALPHA_GATED(clk_gate_ab_alpha),
        .BETA_GATED (clk_gate_ab_beta)
    );

    // ----------------------------------------------------------------------------
    // Clock Unit Logic (robust: raw clocks in)
    // ----------------------------------------------------------------------------
    Clock_Unit_Logic clock_unit_logic_inst (
        .alpha_in      (clk_gate_ab_alpha),
        .beta_in       (clk_gate_ab_beta),
        .rst           (rst),
        .c21           (C21_from_control),
        .fp_busy       (FP_BUSY),
        .sleep_ff      (clocklogic_sleep_ff),
        .clk_en_global (clocklogic_clk_en_global),
        .fpu_clk_en    (clocklogic_fpu_clk_en),
        .alpha_gated   (clocklogic_alpha_gated),
        .beta_gated    (clocklogic_beta_gated)
    );

    // ----------------------------------------------------------------------------
    // New decoder instantiation (your provided module)
    // Feed IR = instr[7:0], NEXT_BYTE = instr[15:8]
    // ----------------------------------------------------------------------------
    fp_instruction_decoder u_fp_decoder (
        .clk       (clocklogic_alpha_gated),   // decoder clock (gated alpha)
        .IR        (instr[7:0]),
        .NEXT_BYTE (instr[15:8]),
        .c14       (c14),
        .c16_15    (c16_15),
        .c17       (c17),
        .ra        (ra),
        .rb        (rb),
        .c23_22    (c23_22)
    );

    // ------------------------------------------------------------------------
    // ROUTE Clock_Unit_Logic outputs to all sequential modules' clocks:
    // decoder, FPR, controller FSM, FPU core => clocked by clocklogic_alpha_gated
    // ------------------------------------------------------------------------

    // FloatingPointReg (clocked by alpha_gated)
    FloatingPointReg u_fpr (
        .clk    (clocklogic_alpha_gated),
        .rst    (rst),
        .en     (fpr_write_en),
        .waddr  (fpr_wr_addr),
        .wdata  (fpr_wr_data),
        .raddr1 (addr_A),
        .rdata1 (rdata1),
        .raddr2 (addr_B),
        .rdata2 (rdata2)
    );

    // fpu_core (clocked by alpha_gated)
    fpu_core u_fpu (
        .clk     (clocklogic_alpha_gated),
        .rst     (rst),
        .FP_START(fpu_start_internal),
        .FP_OP   (fpu_opcode),
        .A       (fpu_op_A),
        .B       (fpu_op_B),
        .Y       (fpu_result),
        .FP_BUSY (FP_BUSY),
        .FP_DONE (FP_DONE),
        .overflow(fpu_overflow),
        .inexact (fpu_inexact)
    );

    // fp_controller_fsm (clocked by alpha_gated)
    fp_controller_fsm u_fp_ctrl (
        .clk           (clocklogic_alpha_gated),
        .reset         (rst),
        .FP_START      (c17),            // from new decoder
        .FP_DONE       (FP_DONE),
        .FP_BUSY       (FP_BUSY),
        .FP_OP         (c16_15),         // from new decoder
        .addr_A        (addr_A),
        .addr_B        (addr_B),
        .fpr_data_A    (rdata1),
        .fpr_data_B    (rdata2),
        .fpu_result    (fpu_result),
        .fpu_overflow  (fpu_overflow),
        .fpu_inexact   (fpu_inexact),

        .HOLD          (HOLD),
        .fpu_start     (fpu_start_internal),
        .fpu_op_A      (fpu_op_A),
        .fpu_op_B      (fpu_op_B),
        .fpu_opcode    (fpu_opcode),
        .fpr_write_en  (fpr_write_en),
        .fpr_wr_addr   (fpr_wr_addr),
        .fpr_wr_data   (fpr_wr_data),
        .fpsr_update   (),
        .fpsr_flags    (fpsr_flags)
    );

    // address truncation: use ra/rb (4-bit each) from new decoder
    assign addr_A = ra;
    assign addr_B = rb;

    // expose clocklogic outputs on top
    assign clk_en_global_out = clocklogic_clk_en_global;
    assign fpu_clk_en_out    = clocklogic_fpu_clk_en;
    assign alpha_gated_out   = clocklogic_alpha_gated;
    assign beta_gated_out    = clocklogic_beta_gated;
    assign sleep_ff_out      = clocklogic_sleep_ff;

    // FP_DONE, FP_BUSY, fpu_result, fpu_overflow, fpu_inexact are driven by u_fpu
    // and are output ports; no additional assigns needed.

endmodule


// -----------------------------------------------------------------------------
// New decoder module (as provided) - fp_instruction_decoder
// -----------------------------------------------------------------------------
module fp_instruction_decoder(
    input        clk,
    input  [7:0] IR,          // Floating point opcode
    input  [7:0] NEXT_BYTE,   // Contains Ra,Rb for FP instructions

    output reg       c14,     // FP_EN
    output reg [1:0] c16_15,  // FP_OP
    output reg       c17,     // FP_START pulse

    output reg [3:0] ra,      // Source register A
    output reg [3:0] rb,      // Source register B

    output reg [1:0] c23_22   // PC increment control
);

// -------------------------------------------------------------
// Combinational Instruction Decode Logic
// -------------------------------------------------------------
always @(*) begin

    // Default inactive values
    c14     = 0;
    c16_15  = 2'b00;
    c17     = 0;
    ra      = 4'd0;
    rb      = 4'd0;
    c23_22  = 2'b00;   // Default = increment by 1

    // =========================================================
    // FLOATING POINT OPCODE RANGE 60H-69H
    // =========================================================
    if (IR >= 8'h60 && IR <= 8'h69) begin

        c14 = 1;        // FP enabled
        c17 = 1;        // FP start pulse (one cycle)
        ra  = NEXT_BYTE[7:4];
        rb  = NEXT_BYTE[3:0];

        // Default FP instructions = 2 bytes
        c23_22 = 2'b01;   // increment PC by 2 bytes

        case(IR)

            // -----------------------------
            // FP Arithmetic Instructions
            // -----------------------------
            8'h60: c16_15 = 2'b00;  // FPADD
            8'h61: c16_15 = 2'b01;  // FPSUB
            8'h62: c16_15 = 2'b10;  // FPMUL
            8'h63: c16_15 = 2'b11;  // FPDIV

            // -----------------------------
            // MOV, CMP, CONV, CLR
            // -----------------------------
            8'h64: c16_15 = 2'b00;  // FPMOV
            8'h65: c16_15 = 2'b01;  // FPCMP
            8'h68: c16_15 = 2'b00;  // FPCONV
            8'h69: c16_15 = 2'b00;  // FPCLR

            // -----------------------------
            // LOAD / STORE (3-byte instructions)
            // -----------------------------
            8'h66,
            8'h67: begin
                      c23_22 = 2'b10;   // increment PC by 3 bytes
                   end
        endcase
    end
end

endmodule

module FloatingPointReg(
    input clk,
    input rst,
    input en,
    input [3:0] waddr,
    input [31:0] wdata,
    input [3:0] raddr1,
    output [31:0] rdata1,
    input [3:0] raddr2,
    output [31:0] rdata2
    );
    reg [31:0] regfile [0:15];
    integer i;
    always @(posedge clk or posedge rst)
    begin
        if(rst) begin
            for(i = 0;i < 16;i = i + 1)
                regfile[i] <= 32'b0;
        end else if(en) begin
            regfile[waddr] <= wdata;
        end
    end
    assign rdata1 = regfile[raddr1];
    assign rdata2 = regfile[raddr2];
endmodule


module fpu_add(
    input  wire        clk,
    input  wire        rst,
    input  wire [31:0] a,
    input  wire [31:0] b,
    output reg  [31:0] out,
    output reg         overflow,
    output reg         inexact
);
    wire sign_a = a[31];
    wire sign_b = b[31];
    wire [7:0] exp_a = a[30:23];
    wire [7:0] exp_b = b[30:23];
    wire [22:0] mant_a = a[22:0];
    wire [22:0] mant_b = b[22:0];

    wire [23:0] Ma = (exp_a == 8'd0) ? {1'b0, mant_a} : {1'b1, mant_a};
    wire [23:0] Mb = (exp_b == 8'd0) ? {1'b0, mant_b} : {1'b1, mant_b};

    reg [23:0] A_aligned_b;
    reg [23:0] B_aligned_b;
    reg [7:0]  exp_res_b;
    reg        sign_res_b;
    reg [24:0] sum_b;
    reg [23:0] norm_mant_b;
    reg [7:0]  norm_exp_b;

    reg [23:0] tmp_m;
    reg [7:0]  tmp_e;
    integer i;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            out <= 32'd0;
            overflow <= 1'b0;
            inexact <= 1'b0;
        end else begin
            if (exp_a > exp_b) begin
                exp_res_b = exp_a;
                A_aligned_b = Ma;
                if ((exp_a - exp_b) >= 24) B_aligned_b = 24'd0;
                else B_aligned_b = Mb >> (exp_a - exp_b);
            end else begin
                exp_res_b = exp_b;
                B_aligned_b = Mb;
                if ((exp_b - exp_a) >= 24) A_aligned_b = 24'd0;
                else A_aligned_b = Ma >> (exp_b - exp_a);
            end

            if (sign_a == sign_b) begin
                sum_b = {1'b0, A_aligned_b} + {1'b0, B_aligned_b};
                sign_res_b = sign_a;
            end else begin
                if (A_aligned_b >= B_aligned_b) begin
                    sum_b = {1'b0, A_aligned_b} - {1'b0, B_aligned_b};
                    sign_res_b = sign_a;
                end else begin
                    sum_b = {1'b0, B_aligned_b} - {1'b0, A_aligned_b};
                    sign_res_b = sign_b;
                end
            end

            if (sum_b == 25'd0) begin
                norm_mant_b = 24'd0;
                norm_exp_b = 8'd0;
            end else if (sum_b[24] == 1'b1) begin
                norm_mant_b = sum_b[24:1];
                norm_exp_b = exp_res_b + 1;
            end else begin
                tmp_m = sum_b[23:0];
                tmp_e = exp_res_b;
                for (i = 0; i < 24; i = i + 1) begin
                    if (tmp_m[23] == 1'b1) begin
                    end else begin
                        tmp_m = tmp_m << 1;
                        if (tmp_e > 0) tmp_e = tmp_e - 1;
                    end
                end
                norm_mant_b = tmp_m;
                norm_exp_b = tmp_e;
            end

            out <= {sign_res_b, norm_exp_b, norm_mant_b[22:0]};
            overflow <= (norm_exp_b == 8'hFF);
            inexact <= 1'b0;
        end
    end
endmodule


// -----------------------------------------------------------------------------
// fpu_sub (negate and add)
// -----------------------------------------------------------------------------
module fpu_sub(
    input  wire        clk,
    input  wire        rst,
    input  wire [31:0] a,
    input  wire [31:0] b,
    output wire [31:0] out,
    output wire        overflow,
    output wire        inexact
);
    wire [31:0] b_neg = {~b[31], b[30:0]};

    fpu_add add_inst (
        .clk(clk),
        .rst(rst),
        .a(a),
        .b(b_neg),
        .out(out),
        .overflow(overflow),
        .inexact(inexact)
    );
endmodule


// -----------------------------------------------------------------------------
// UT24 (24x24 multiply helper)
// -----------------------------------------------------------------------------
module UT24(input [23:0] a, input [23:0] b, output [47:0] p);
    assign p = a * b;
endmodule


module fpu_multiplier(
    input  [31:0] a_operand,
    input  [31:0] b_operand,
    output        Exception,
    output        Overflow,
    output        Underflow,
    output [31:0] result
);
    wire sign = a_operand[31] ^ b_operand[31];
    wire [7:0] exp_a = a_operand[30:23];
    wire [7:0] exp_b = b_operand[30:23];
    wire [22:0] mant_a = a_operand[22:0];
    wire [22:0] mant_b = b_operand[22:0];

    wire a_zero = (exp_a == 8'd0 && mant_a == 23'd0);
    wire b_zero = (exp_b == 8'd0 && mant_b == 23'd0);

    wire [23:0] A = (exp_a == 8'd0) ? {1'b0, mant_a} : {1'b1, mant_a};
    wire [23:0] B = (exp_b == 8'd0) ? {1'b0, mant_b} : {1'b1, mant_b};

    wire [47:0] P;
    UT24 mul_inst(.a(A), .b(B), .p(P));

    wire leading = P[47];
    wire [22:0] mant_res = leading ? P[46:24] : P[45:23];

    wire [9:0] exp_sum = (exp_a == 8'd0 ? 10'd0 + exp_b : exp_a + exp_b);
    wire [9:0] exp_res10 = exp_sum - 10'd127 + (leading ? 10'd1 : 10'd0);

    assign Exception = 1'b0;
    assign Overflow = (exp_res10 >= 10'd255);
    assign Underflow = (exp_res10 == 10'd0);

    assign result =
        (a_zero || b_zero) ? 32'h00000000 :
        (Overflow ? {sign, 8'hFF, 23'h0} :
        (Underflow ? {sign, 31'h0} :
        {sign, exp_res10[7:0], mant_res}));
endmodule


// -----------------------------------------------------------------------------
// fpu_core (Y = RESULT port)
// -----------------------------------------------------------------------------
module fpu_core(
    input  wire        clk,
    input  wire        rst,
    input  wire        FP_START,
    input  wire [1:0]  FP_OP,
    input  wire [31:0] A,
    input  wire [31:0] B,
    output reg  [31:0] Y,
    output reg         FP_BUSY,
    output reg         FP_DONE,
    output reg         overflow,
    output reg         inexact
);
    reg [31:0] a_reg, b_reg;
    reg [1:0]  op_reg;

    wire [31:0] add_res;
    wire        add_overflow;
    wire        add_inexact;

    wire [31:0] sub_res;
    wire        sub_overflow;
    wire        sub_inexact;

    wire [31:0] mul_res;
    wire        mul_overflow;
    wire        mul_underflow;

    fpu_add adder (
        .clk(clk),
        .rst(rst),
        .a(a_reg),
        .b(b_reg),
        .out(add_res),
        .overflow(add_overflow),
        .inexact(add_inexact)
    );

    fpu_sub subtractor (
        .clk(clk),
        .rst(rst),
        .a(a_reg),
        .b(b_reg),
        .out(sub_res),
        .overflow(sub_overflow),
        .inexact(sub_inexact)
    );

    fpu_multiplier multiplier (
        .a_operand(a_reg),
        .b_operand(b_reg),
        .Exception(),
        .Overflow(mul_overflow),
        .Underflow(mul_underflow),
        .result(mul_res)
    );

    localparam IDLE = 2'd0, LOAD = 2'd1, EXEC = 2'd2, DONE = 2'd3;
    reg [1:0] state;
    reg [1:0] latency_cnt;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state <= IDLE;
            FP_BUSY <= 1'b0;
            FP_DONE <= 1'b0;
            Y <= 32'd0;
            overflow <= 1'b0;
            inexact <= 1'b0;
            a_reg <= 32'd0;
            b_reg <= 32'd0;
            op_reg <= 2'd0;
            latency_cnt <= 2'd0;
        end else begin
            FP_DONE <= 1'b0;
            case (state)
                IDLE: begin
                    FP_BUSY <= 1'b0;
                    if (FP_START) begin
                        op_reg <= FP_OP;
                        state <= LOAD;
                    end
                end
                LOAD: begin
                    a_reg <= A;
                    b_reg <= B;
                    FP_BUSY <= 1'b1;
                    latency_cnt <= 2'd1;
                    state <= EXEC;
                end
                EXEC: begin
                    if (latency_cnt == 2'd0) begin
                        case (op_reg)
                            2'b00: begin
                                Y <= add_res;
                                overflow <= add_overflow;
                                inexact <= add_inexact;
                            end
                            2'b01: begin
                                Y <= sub_res;
                                overflow <= sub_overflow;
                                inexact <= sub_inexact;
                            end
                            2'b10: begin
                                Y <= mul_res;
                                overflow <= mul_overflow;
                                inexact <= 1'b0;
                            end
                            default: begin
                                Y <= 32'h00000000;
                                overflow <= 1'b0;
                                inexact <= 1'b0;
                            end
                        endcase
                        state <= DONE;
                    end else begin
                        latency_cnt <= latency_cnt - 1;
                    end
                end
                DONE: begin
                    FP_DONE <= 1'b1;
                    FP_BUSY <= 1'b0;
                    state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule


// -----------------------------------------------------------------------------
// fp_controller_fsm
// -----------------------------------------------------------------------------
module fp_controller_fsm (
    input wire clk,
    input wire reset,
    input wire FP_START,
    input wire FP_DONE,
    input wire FP_BUSY,
    input wire [1:0] FP_OP,
    input wire [3:0] addr_A,
    input wire [3:0] addr_B,
    input wire [31:0] fpr_data_A,
    input wire [31:0] fpr_data_B,
    input wire [31:0] fpu_result,
    input wire fpu_overflow,
    input wire fpu_inexact,

    output reg HOLD,
    output reg fpu_start,
    output reg [31:0] fpu_op_A,
    output reg [31:0] fpu_op_B,
    output reg [1:0] fpu_opcode,
    output reg fpr_write_en,
    output reg [3:0] fpr_wr_addr,
    output reg [31:0] fpr_wr_data,
    output reg fpsr_update,
    output reg [7:0] fpsr_flags
);
    localparam IDLE       = 3'b000;
    localparam LOAD_OPS   = 3'b001;
    localparam START_FPU  = 3'b010;
    localparam WAIT       = 3'b011;
    localparam WRITEBACK  = 3'b100;

    reg [2:0] state, next_state;
    reg [3:0] saved_addr_A;

    always @(posedge clk or posedge reset) begin
        if (reset) state <= IDLE;
        else state <= next_state;
    end

    always @(*) begin
        next_state = state;
        case (state)
            IDLE: if (FP_START) next_state = LOAD_OPS;
            LOAD_OPS: next_state = START_FPU;
            START_FPU: next_state = WAIT;
            WAIT: if (FP_DONE) next_state = WRITEBACK;
            WRITEBACK: next_state = IDLE;
            default: next_state = IDLE;
        endcase
    end

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            HOLD <= 1'b0;
            fpu_start <= 1'b0;
            fpu_op_A <= 32'b0;
            fpu_op_B <= 32'b0;
            fpu_opcode <= 2'b00;
            fpr_write_en <= 1'b0;
            fpr_wr_addr <= 4'b0;
            fpr_wr_data <= 32'b0;
            fpsr_update <= 1'b0;
            fpsr_flags <= 8'b0;
            saved_addr_A <= 4'b0;
        end else begin
            fpu_start <= 1'b0;
            fpr_write_en <= 1'b0;
            fpsr_update <= 1'b0;
            case (state)
                IDLE: HOLD <= 1'b0;
                LOAD_OPS: begin
                    HOLD <= 1'b1;
                    fpu_op_A <= fpr_data_A;
                    fpu_op_B <= fpr_data_B;
                    fpu_opcode <= FP_OP;
                    saved_addr_A <= addr_A;
                end
                START_FPU: begin
                    HOLD <= 1'b1;
                    fpu_start <= 1'b1;
                end
                WAIT: HOLD <= 1'b1;
                WRITEBACK: begin
                    HOLD <= 1'b1;
                    fpr_write_en <= 1'b1;
                    fpr_wr_addr <= saved_addr_A;
                    fpr_wr_data <= fpu_result;
                    fpsr_update <= 1'b1;
                    fpsr_flags[7] <= fpu_overflow;
                    fpsr_flags[6] <= fpu_inexact;
                    fpsr_flags[5:0] <= 6'b0;
                end
                default: HOLD <= 1'b0;
            endcase
        end
    end
endmodule


// -----------------------------------------------------------------------------
// Clock_Unit_Logic - robust: sample enables on negedge, init on reset
// -----------------------------------------------------------------------------
module Clock_Unit_Logic (
    input wire alpha_in,
    input wire beta_in,
    input wire rst,
    input wire c21,
    input wire fp_busy,

    output reg sleep_ff,
    output wire clk_en_global,
    output wire fpu_clk_en,
    output wire alpha_gated,
    output wire beta_gated
);

    // internal latches for gating enables
    reg alpha_en_latch;
    reg beta_en_latch;

    // sample sleep on posedge alpha_in (enter sleep only when !fp_busy)
    always @(posedge alpha_in or posedge rst) begin
        if (rst) begin
            sleep_ff <= 1'b0;
        end else begin
            if (c21 && !fp_busy)
                sleep_ff <= 1'b1;
        end
    end

    // enables derived from sleep_ff
    assign clk_en_global = ~sleep_ff;
    assign fpu_clk_en    = ~sleep_ff;

    // sample enable when clock is low (negedge sampling)
    always @(negedge alpha_in or posedge rst) begin
        if (rst) alpha_en_latch <= 1'b1;
        else alpha_en_latch <= clk_en_global;
    end

    always @(negedge beta_in or posedge rst) begin
        if (rst) beta_en_latch <= 1'b1;
        else beta_en_latch <= clk_en_global;
    end

    assign alpha_gated = alpha_in & alpha_en_latch;
    assign beta_gated  = beta_in  & beta_en_latch;

endmodule


module CLK_GATE_AB(
    input  ALPHA_IN,
    input  BETA_IN,
    input  SLEEP,
    input  C21,
    output ALPHA_GATED,
    output BETA_GATED
);
    wire enable;
    assign enable = ~(SLEEP & C21);      // 0 = stop clock, 1 = allow clock
    assign ALPHA_GATED = ALPHA_IN & enable;
    assign BETA_GATED  = BETA_IN  & enable;
endmodule



module CONTROL_UNIT(
    input  wire [7:0] opcode,
    output reg  SLEEP,
    output reg  C21
);
    always @(*) begin
        case (opcode)
            8'h50: begin    // Sleep instruction
                SLEEP = 1'b1;
                C21   = 1'b1;
            end
            default: begin
                SLEEP = 1'b0;
                C21   = 1'b0;
            end
        endcase
    end
endmodule



