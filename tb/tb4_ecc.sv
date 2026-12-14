// Purpose: Verification of MIPI CSI Header ECC
`timescale 1ns / 1ps

module tb4_ecc;
  logic        clk   = 1'b0;
  logic        rst_n = 1'b0;
  always #5 clk = ~clk; // 100 MHz sim clock

  logic        hdr_valid_i = 1'b0;
  logic [31:0] hdr_in_i    = 32'h0;
  logic        hdr_valid_o;
  logic [31:0] hdr_out_o;
  logic        err_1bit_corrected_o;
  logic        err_uncorrectable_drop_o;

  // Instantiate Task 4 configured for Camera #1 (`PORT_VC_ID = 2'd1`)
  csi2_hdr_ecc_vcrewrite #(
    .PORT_VC_ID (2'd1)
  ) dut (
    .clk                      (clk),
    .rst_n                    (rst_n),
    .hdr_valid_i              (hdr_valid_i),
    .hdr_in_i                 (hdr_in_i),
    .hdr_valid_o              (hdr_valid_o),
    .hdr_out_o                (hdr_out_o),
    .err_1bit_corrected_o     (err_1bit_corrected_o),
    .err_uncorrectable_drop_o (err_uncorrectable_drop_o)
  );

  // Golden camera header: ECC=0x1D, WordCount=0x0640 (1600B), VC=0, DT=0x2B (RAW10)
  localparam logic [31:0] GOLDEN_CAM0_HDR   = 32'h3B_0640_2B;
  // Expected output after rewriting VC=0 -> VC=1 (0x2B -> 0x6B) and new ECC=0x1B:
  localparam logic [31:0] EXPECTED_CAM1_HDR = 32'h2D_0640_6B;

  initial begin
    #20 rst_n = 1'b1;
    @(posedge clk);

    // --- TEST 1: Clean Header (Should rewrite VC0 -> VC1 & update ECC) ---
    hdr_valid_i <= 1'b1;
    hdr_in_i    <= GOLDEN_CAM0_HDR;
    @(posedge clk);
    hdr_valid_i <= 1'b0;
    @(posedge clk);
    $display("ECC CHECK received=%02h calculated=%02h syndrome=%02h",
         dut.rx_ecc_6b, dut.expected_ecc_6b, dut.syndrome);
    $display("[TEST 1 - Clean] Out=0x%08x (Expected 0x%08x) | Valid=%0b | 1BitFix=%0b | Drop=%0b",
             hdr_out_o, EXPECTED_CAM1_HDR, hdr_valid_o, err_1bit_corrected_o, err_uncorrectable_drop_o);

    // --- TEST 2: Flip Bit 14 in WordCount (0x0640 -> 0x4640)
    hdr_valid_i <= 1'b1;
    hdr_in_i    <= GOLDEN_CAM0_HDR ^ (32'h1 << 14); // Inject 1-bit error
    @(posedge clk);
    hdr_valid_i <= 1'b0;
    @(posedge clk);
   	$display("TEST 2 DEBUG syndrome=%02h table14=%02h repaired=%06h corrected=%b uncorrectable=%b",
         dut.syndrome, dut.SYNDROME_TABLE[14], dut.repaired_data_24b,
         dut.is_1bit_err, dut.is_uncorr_err);
    $display("[TEST 2 - 1Bit ] Out=0x%08x (Expected 0x%08x) | Valid=%0b | 1BitFix=%0b | Drop=%0b",
             hdr_out_o, EXPECTED_CAM1_HDR, hdr_valid_o, err_1bit_corrected_o, err_uncorrectable_drop_o);

    // --- TEST 3: Flip 2 Bits (Bit 14 AND Bit 15) -> Must Drop
    hdr_valid_i <= 1'b1;
    hdr_in_i    <= GOLDEN_CAM0_HDR ^ (32'h3 << 14); // Inject 2-bit error
    @(posedge clk);
    hdr_valid_i <= 1'b0;
    @(posedge clk);
    $display("[TEST 3 - 2Bit ] Valid=%0b (Expected 0) | 1BitFix=%0b | Drop=%0b (Expected 1)",
             hdr_valid_o, err_1bit_corrected_o, err_uncorrectable_drop_o);

  // --TEST 4: Flip Bit for ECC
  hdr_valid_i <= 1'b1;
  hdr_in_i    <= GOLDEN_CAM0_HDR ^ (32'h1 << 24); // Inject 1-bit error in ECC
  @(posedge clk);
  hdr_valid_i <= 1'b0;
  @(posedge clk);
  $display("TEST 4  ECC-bit error: Out = 0x%08x (Expected 0x%08x) | Valid=%0b | 1BitFix=%0b | Drop=%0b",
           hdr_out_o, EXPECTED_CAM1_HDR, hdr_valid_o, err_1bit_corrected_o, err_uncorrectable_drop_o);
    #20 $finish;
    

  end
  
  initial begin
    $dumpfile("dump.vcd");
    $dumpvars(0, tb4_ecc);
end
endmodule