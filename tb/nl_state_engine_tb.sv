`timescale 1ns/1ps
// Checks nl_state_engine against the golden C model.
//
//   gcc -O3 -o nl_state_model model/nl_state_model.c
//   ./nl_state_model 0 2000 3 > exp_d3_s0.hex
//   ./nl_state_model 3FACE0001 2000 3 > exp_d3_sA.hex
//   ./nl_state_model 0 2000 2 > exp_d2_s0.hex
//   ./nl_state_model 3FACE0001 2000 2 > exp_d2_sA.hex
//   iverilog -g2012 -Pnl_state_engine_tb.NLDEG=3 -o nl.vvp -s nl_state_engine_tb \
//            tb/nl_state_engine_tb.sv src/nl_state_engine.sv src/bit_permuter.sv \
//            src/Block_RAM.sv
//   vvp nl.vvp
module nl_state_engine_tb;

  localparam N     = 34;
  localparam CW    = 64;
  localparam NIPC  = 6;
  localparam PGMD  = 2;
  localparam IDXW  = 6;
  localparam NIPP  = 3;            // cfg words per page
  localparam BPP   = NIPP*NIPC;    // 18 slots per page
  localparam STEPS = 2000;
  parameter  NLDEG = 3;            // 3 or 2

  // PERM[i] = PERM_FLAT[i*IDXW +: IDXW], output bit i takes input bit PERM[i]
  localparam [N*IDXW-1:0] PERM_FLAT = {
    6'd3, 6'd30, 6'd29, 6'd14, 6'd28, 6'd32, 6'd23, 6'd17, 6'd24, 6'd11, 6'd15, 6'd12,
    6'd10, 6'd31, 6'd13, 6'd21, 6'd6, 6'd19, 6'd2, 6'd18, 6'd20, 6'd4, 6'd9, 6'd5, 6'd16,
    6'd7, 6'd27, 6'd1, 6'd0, 6'd8, 6'd26, 6'd33, 6'd25, 6'd22
  };


  logic clk = 0, rst_n;
  logic [CW-1:0] cfg_data;
  logic cfg_valid, cfg_ready;
  logic [N-1:0] seed;
  logic load, run;
  logic [N-1:0] state;
  logic step_valid;

  always #5 clk = ~clk;

  nl_state_engine #(.N(N), .CFG_WIDTH(CW), .NUM_IDC_PER_CFG(NIPC), .PGM_DEPTH(PGMD),
                    .NL_DEGREE(NLDEG)) dut (
    .clk_i(clk), .rst_n_i(rst_n),
    .cfg_data_i(cfg_data), .cfg_valid_i(cfg_valid), .cfg_ready_o(cfg_ready),
    .seed_i(seed), .load_i(load), .run_i(run),
    .state_o(state), .step_valid_o(step_valid));

  reg [N-1:0] expect_mem [0:STEPS-1];
  integer errors, p, c, s, slot, i, seed_idx;
  reg [CW-1:0] word;

  task automatic program_perm;
    begin
      for (p = 0; p < PGMD; p = p + 1)
        for (c = 0; c < NIPP; c = c + 1) begin
          word = 0;
          for (s = 0; s < NIPC; s = s + 1) begin
            slot = p*BPP + c*NIPC + s;
            word[s*IDXW +: IDXW] = (slot < N) ? PERM_FLAT[slot*IDXW +: IDXW] : 0;
          end
          @(negedge clk);
          cfg_data  = word;
          cfg_valid = 1'b1;
          @(posedge clk);
          while (cfg_ready !== 1'b1) @(posedge clk);
          @(negedge clk);
          cfg_valid = 1'b0;
        end
      repeat (20) @(posedge clk);
    end
  endtask

  initial begin
    errors = 0;

    rst_n = 0; cfg_data = 0; cfg_valid = 0; seed = 0; load = 0; run = 0;
    repeat (6) @(posedge clk);
    rst_n = 1;
    repeat (3) @(posedge clk);

    program_perm();

    for (seed_idx = 0; seed_idx < 2; seed_idx = seed_idx + 1) begin
      if (seed_idx == 0) begin
        if (NLDEG == 3) $readmemh("exp_d3_s0.hex", expect_mem);
        else            $readmemh("exp_d2_s0.hex", expect_mem);
        @(negedge clk); seed = 34'h0;
      end else begin
        if (NLDEG == 3) $readmemh("exp_d3_sA.hex", expect_mem);
        else            $readmemh("exp_d2_sA.hex", expect_mem);
        @(negedge clk); seed = 34'h3FACE0001;
      end
      load = 1'b1;
      @(negedge clk); load = 1'b0;

      @(negedge clk); run = 1'b1;

      for (i = 0; i < STEPS; i = i + 1) begin
        @(posedge step_valid);
        #1;
        if (state !== expect_mem[i]) begin
          errors = errors + 1;
          if (errors < 6)
            $display("SEED%0d STEP %0d MISMATCH rtl=%h model=%h", seed_idx, i, state, expect_mem[i]);
        end
      end
      @(negedge clk); run = 1'b0;
      repeat (4) @(posedge clk);
    end

    $display("--------------------------------------------");
    $display("NL_DEGREE      : %0d", NLDEG);
    $display("steps compared : %0d over 2 seeds", 2*STEPS);
    $display("mismatches     : %0d", errors);
    if (errors == 0) $display("RESULT: RTL MATCHES MODEL");
    else             $display("RESULT: FAIL");
    $display("--------------------------------------------");
    $finish;
  end

  initial begin
    #20000000;
    $display("RESULT: TIMEOUT");
    $finish;
  end
endmodule
