`timescale 1ns / 1ps
///////////////////////////////////////////////////////////////////////////////////////////
//
// Designer: Nameer Iqbal Ansari
//
// Design Name: Nonlinear State Engine
// Module Name: nl_state_engine
//
// Description: Closed loop deterministic state machine built from bit_permuter.
// The N-bit state is permuted by the engine, a small nonlinear stage is mixed in,
// and the result becomes the next state. One step is one completed permutation,
// not one clock.
//
//     S' = PERM(S) xor NL(S)
//
// NL touches three bit positions only:
//     S'[0]  ^= (S[5] & S[11]) ^ CUBIC ^ 1      CUBIC = S[2] & S[9] & S[17]
//     S'[7]  ^= (S[13] & S[21])
//     S'[19] ^= (S[3] & S[28])
//
// NL_DEGREE selects the algebraic degree of the feedback. At 3 the cubic term
// is present, at 2 it is dropped and everything else is unchanged.
//
// The constant 1 in the first term removes the all zero fixed point that an
// AND only feedback would otherwise create.
//
// Dependencies: bit_permuter.sv, Block_RAM.sv
//
/////////////////////////////////////////////////////////////////////////////////////////////
module nl_state_engine #(
    parameter N               = 34,
    parameter CFG_WIDTH       = 64,
    parameter NUM_IDC_PER_CFG = 6,
    parameter PGM_DEPTH       = 2,
    parameter NL_DEGREE       = 3     // 3 keeps the cubic term, 2 drops it
)(
    input  logic                 clk_i,
    input  logic                 rst_n_i,
    // permutation table programming, passed straight to the engine
    input  logic [CFG_WIDTH-1:0] cfg_data_i,
    input  logic                 cfg_valid_i,
    output logic                 cfg_ready_o,
    // state control
    input  logic [N-1:0]         seed_i,
    input  logic                 load_i,
    input  logic                 run_i,
    output logic [N-1:0]         state_o,
    output logic                 step_valid_o
);

logic [N-1:0] perm_data;
logic         perm_valid;
logic         issue;
logic         busy_q;
logic [N-1:0] next_state;

//////////////////////////////////////////////////////////////////////
// PERMUTATION ENGINE
//////////////////////////////////////////////////////////////////////

bit_permuter #(
    .N               (N              ),
    .CFG_WIDTH       (CFG_WIDTH      ),
    .NUM_IDC_PER_CFG (NUM_IDC_PER_CFG),
    .PGM_DEPTH       (PGM_DEPTH      )
) u_bit_permuter (
    .clk_i            (clk_i     ),
    .rst_n_i          (rst_n_i   ),
    .cfg_data_i       (cfg_data_i),
    .cfg_valid_i      (cfg_valid_i),
    .cfg_ready_o      (cfg_ready_o),
    .data_in_i        (state_o   ),
    .data_in_valid_i  (issue     ),
    .data_out_o       (perm_data ),
    .data_out_valid_o (perm_valid)
);

//////////////////////////////////////////////////////////////////////
// STEP SEQUENCING
//////////////////////////////////////////////////////////////////////

// a request raised while the previous output is still valid is dropped by
// the engine, so hold off issuing until the output stage has cleared
assign issue = run_i && !busy_q && !perm_valid && !load_i;

always_ff @(posedge clk_i) begin
    if (!rst_n_i)        busy_q <= 1'b0;
    else if (issue)      busy_q <= 1'b1;
    else if (perm_valid) busy_q <= 1'b0;
end

//////////////////////////////////////////////////////////////////////
// NONLINEAR STAGE
//////////////////////////////////////////////////////////////////////

logic cubic;
assign cubic = (NL_DEGREE >= 3) ? (state_o[2] & state_o[9] & state_o[17]) : 1'b0;

always_comb begin
    next_state      = perm_data;
    next_state[0]   = perm_data[0]  ^ (state_o[5]  & state_o[11]) ^ cubic ^ 1'b1;
    next_state[7]   = perm_data[7]  ^ (state_o[13] & state_o[21]);
    next_state[19]  = perm_data[19] ^ (state_o[3]  & state_o[28]);
end

//////////////////////////////////////////////////////////////////////
// STATE REGISTER
//////////////////////////////////////////////////////////////////////

always_ff @(posedge clk_i) begin
    if (!rst_n_i) begin
        state_o      <= '0;
        step_valid_o <= 1'b0;
    end else begin
        step_valid_o <= 1'b0;
        if (load_i) begin
            state_o      <= seed_i;
        end else if (perm_valid) begin
            state_o      <= next_state;
            step_valid_o <= 1'b1;
        end
    end
end

endmodule
