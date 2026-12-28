`timescale 1ns/1ps
// Width sweep: identity mapping + a programmed random permutation, any N.
// iverilog -g2012 -Pbit_permuter_param_tb.N=34 -Pbit_permuter_param_tb.PGMD=2 \
//   -o sw.vvp -s bit_permuter_param_tb tb/bit_permuter_param_tb.sv src/bit_permuter.sv src/Block_RAM.sv
module bit_permuter_param_tb;

  parameter N    = 34;
  parameter NIPC = 6;
  parameter PGMD = 2;
  parameter CW   = 64;

  localparam IDXW  = $clog2(N);
  localparam CFGD  = N/NIPC + (N%NIPC != 0);
  localparam NIPP  = CFGD/PGMD + (CFGD%PGMD != 0);
  localparam BPP   = NIPP*NIPC;
  localparam SLOTS = PGMD*BPP;

  logic clk = 0, rst_n;
  logic [CW-1:0] cfg_data;
  logic cfg_valid, cfg_ready;
  logic [N-1:0] data_in;
  logic data_in_valid;
  logic [N-1:0] data_out;
  logic data_out_valid;

  always #5 clk = ~clk;

  bit_permuter #(.N(N), .CFG_WIDTH(CW), .NUM_IDC_PER_CFG(NIPC), .PGM_DEPTH(PGMD)) dut (
    .clk_i(clk), .rst_n_i(rst_n),
    .cfg_data_i(cfg_data), .cfg_valid_i(cfg_valid), .cfg_ready_o(cfg_ready),
    .data_in_i(data_in), .data_in_valid_i(data_in_valid),
    .data_out_o(data_out), .data_out_valid_o(data_out_valid));

  integer perm [0:SLOTS-1];
  integer errors, i, j, t, p, c, s, k, tmp, idx, w;
  reg [CW-1:0] word;
  reg [N-1:0] vec, exp_v;

  task automatic apply(input [N-1:0] din);
    begin
      wait (data_out_valid !== 1'b1);
      @(negedge clk);
      data_in = din; data_in_valid = 1'b1;
      @(negedge clk);
      data_in_valid = 1'b0;
      wait (data_out_valid === 1'b1);
      #1;
    end
  endtask

  initial begin
    errors = 0;
    rst_n = 0; cfg_data = 0; cfg_valid = 0; data_in = 0; data_in_valid = 0;
    if (SLOTS < N) begin
      $display("N=%0d CONFIG ERROR: SLOTS(%0d) < N", N, SLOTS);
      $finish;
    end
    repeat (6) @(posedge clk);
    rst_n = 1;
    repeat (3) @(posedge clk);

    for (t = 0; t < 3; t = t + 1) begin
      for (w = 0; w < (N+31)/32; w = w + 1) vec[w*32 +: 32] = $urandom();
      apply(vec);
      if (data_out !== vec) begin
        errors = errors + 1;
        $display("N=%0d IDENTITY MISMATCH in=%h out=%h", N, vec, data_out);
      end
    end

    for (i = 0; i < SLOTS; i = i + 1) perm[i] = i % N;
    for (i = SLOTS-1; i > 0; i = i - 1) begin
      j = $urandom_range(0, i);
      tmp = perm[i]; perm[i] = perm[j]; perm[j] = tmp;
    end

    idx = 0;
    for (p = 0; p < PGMD; p = p + 1)
      for (c = 0; c < NIPP; c = c + 1) begin
        word = 0;
        for (s = 0; s < NIPC; s = s + 1) begin
          word[s*IDXW +: IDXW] = perm[idx][IDXW-1:0];
          idx = idx + 1;
        end
        @(negedge clk);
        cfg_data = word; cfg_valid = 1'b1;
        @(posedge clk);
        while (cfg_ready !== 1'b1) @(posedge clk);
        @(negedge clk);
        cfg_valid = 1'b0;
      end
    repeat (20) @(posedge clk);

    for (t = 0; t < 4; t = t + 1) begin
      for (w = 0; w < (N+31)/32; w = w + 1) vec[w*32 +: 32] = $urandom();
      apply(vec);
      for (k = 0; k < N; k = k + 1) exp_v[k] = vec[perm[k]];
      if (data_out !== exp_v) begin
        errors = errors + 1;
        $display("N=%0d PERM MISMATCH in=%h out=%h exp=%h", N, vec, data_out, exp_v);
      end
    end

    $display("N=%4d PGM_DEPTH=%0d IDX_W=%0d NUM_WORDS=%0d BITS_PER_PGM=%0d  ->  %s",
             N, PGMD, IDXW, (N+31)/32, BPP, (errors == 0) ? "PASS" : "FAIL");
    $finish;
  end

  initial begin
    #5000000;
    $display("N=%0d RESULT: TIMEOUT", N);
    $finish;
  end
endmodule
