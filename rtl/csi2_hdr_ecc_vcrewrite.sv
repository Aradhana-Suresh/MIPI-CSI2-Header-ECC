// Code your design here
module csi2_hdr_ecc_vcrewrite #( // 
  parameter logic [1:0] PORT_VC_ID = 2'd1 // Camera port number: 0, 1, 2, or 3 
)(
    input logic         clk,
    input logic         rst_n, 
    input logic         hdr_valid_i, //set to 1 - 32-bit CSI-2 Header is on `hdr_in_i`
    input logic [31:0]  hdr_in_i, // [31:24]=ECC, [23:8]=WordCount, [7:6]=VC, [5:0]=DT

    output logic        hdr_valid_o,
    output logic [31:0] hdr_out_o,
    output logic        err_1bit_corrected_o, 
    output logic        err_uncorrectable_drop_o
);

/* MIPI CSI-2 Hamming ECC Calculator - Spec sheet section 9.5 */
function automatic logic [5:0] calc_ecc(input logic [23:0] d);// takes 24 bits and gives 6 ECC bits
    logic [5:0] ecc;
    ecc[0] = d[0] ^ d[1] ^ d[2] ^ d[4] ^ d[5] ^ d[7] ^ d[10] ^ d[11] ^ d[13] ^ d[16] ^ d[20] ^ d[21] ^ d[22] ^ d[23];
    ecc[1] = d[0] ^ d[1] ^ d[3] ^ d[4] ^ d[6] ^ d[8] ^ d[10] ^ d[12] ^ d[14] ^ d[17] ^ d[20] ^ d[21] ^ d[22] ^ d[23];
    ecc[2] = d[0] ^ d[2] ^ d[3] ^ d[5] ^ d[6] ^ d[9] ^ d[11] ^ d[12] ^ d[15] ^ d[18] ^ d[20] ^ d[21] ^ d[22];
    ecc[3] = d[1] ^ d[2] ^ d[3] ^ d[7] ^ d[8] ^ d[9] ^ d[13] ^ d[14] ^ d[15] ^ d[19] ^ d[20] ^ d[21] ^ d[23];
    ecc[4] = d[4] ^ d[5] ^ d[6] ^ d[7] ^ d[8] ^ d[9] ^ d[16] ^ d[17] ^ d[18] ^ d[19] ^ d[20] ^ d[22] ^ d[23];
    ecc[5] = d[10] ^ d[11] ^ d[12] ^ d[13] ^ d[14] ^ d[15] ^ d[16] ^ d[17] ^ d[18] ^ d[19] ^ d[21] ^ d[22] ^ d[23];
    return ecc;
endfunction


// ---------------------------------------------------------------------
//  MIPI 6-Bit Syndrome Fingerprint Table (Bits 0..23)
// If syndrome == SYNDROME_TABLE[i], then data bit d[i] is flipped 
// if bit 0 is flipped, syndrome returns 0x07, if bit 5 is flipped, syndrome returns 0x15
localparam logic [5:0] SYNDROME_TABLE [0:23] = '{
6'h07, 6'h0B, 6'h0D, 6'h0E, 6'h13, 6'h15, 6'h16, 6'h19, // d[0]  .. d[7]
6'h1A, 6'h1C, 6'h23, 6'h25, 6'h26, 6'h29, 6'h2A, 6'h2C, // d[8]  .. d[15]
6'h31, 6'h32, 6'h34, 6'h38, 6'h1F, 6'h2F, 6'h37, 6'h3B  // d[16] .. d[23]
};


logic [23:0] rx_data_24b;
logic [5:0]  rx_ecc_6b; //the camera claims what the ECC checksum was when packet left the camera
logic [5:0]  expected_ecc_6b; //the ECC checksum calculated for the 24 bits that arrived
logic [5:0]  syndrome;

assign rx_data_24b     = hdr_in_i[23:0];
assign rx_ecc_6b       = hdr_in_i[29:24];
assign expected_ecc_6b = calc_ecc(rx_data_24b);
assign syndrome        = expected_ecc_6b ^ rx_ecc_6b; //comparison between expected and given ECC codes

/* repairing signal */
logic [23:0] repaired_data_24b;
logic        is_1bit_err;
logic        is_uncorr_err;

// Instructions: - here from AI 
  // 1. Start with default assignments:
  //      `repaired_data_24b = rx_data_24b;`
  //      `is_1bit_err       = 1'b0;`
  //      `is_uncorr_err     = 1'b0;`
  // 2. If `syndrome == 6'h00`:
  //      Zero errors! Leave defaults as-is.
  // 3. Else, check if `syndrome` matches any entry in `SYNDROME_TABLE[0..23]`:
  //      - Loop `for (int i = 0; i < 24; i++)`:
  //        If `syndrome == SYNDROME_TABLE[i]`, flip bit `i` of `repaired_data_24b`
  //        (`repaired_data_24b[i] = ~rx_data_24b[i]`) and set `is_1bit_err = 1'b1`.
  // 4. What if the 1-bit flip happened inside the ECC byte itself?
  //      - If `syndrome` has ONLY ONE bit set (`6'h01, 6'h02, 6'h04, 6'h08, 6'h10, 6'h20`),
  //        then `rx_data_24b` is already clean, and `is_1bit_err = 1'b1`.
  // 5. If `syndrome != 0` and did NOT match Steps 3 or 4:
  //      - Set `is_uncorr_err = 1'b1` (2+ bits flipped — uncorrectable!).

  always_comb begin
    repaired_data_24b = rx_data_24b; // copying received data to the working variable to see if any of the bits have flipped 
    is_1bit_err = 1'b0; 
    is_uncorr_err = 1'b0; 
    if (syndrome != 6'h00)begin // 0 syndrome tells us that no errors or no bits have been flipped and we  
    for (int i =0; i< 24; i++) begin
    
        if (syndrome == SYNDROME_TABLE[i])
        begin
          repaired_data_24b[i] = ~rx_data_24b[i]; 
          is_1bit_err = 1'b1; 
        end
    end
    if (syndrome == 6'h01 || syndrome== 6'h02|| syndrome== 6'h04 || syndrome== 6'h08 || syndrome== 6'h10 || syndrome== 6'h20)   
    begin
      is_1bit_err = 1'b1; 
    end
     if (syndrome != 0 && is_1bit_err == 1'b0) begin
    
      is_uncorr_err = 1'b1; // 2 bits flipped (we cannot correct it)
     end 
  end

  end
// Instructions: - here from AI
  // On every rising edge of `clk` (or reset if `!rst_n`):
  // 1. Build the new 24-bit header by keeping `repaired_data_24b[23:8]` (Word Count)
  //    and `repaired_data_24b[5:0]` (Data Type), but replacing Bits [7:6] with
  //    `PORT_VC_ID`:
  //      `new_24b = {repaired_data_24b[23:8], PORT_VC_ID, repaired_data_24b[5:0]};`
  // 2. Compute the new 6-bit ECC for `new_24b` using `calc_ecc(new_24b)`.
  // 3. Drive `hdr_out_o <= {2'b00, calc_ecc(new_24b), new_24b}`.
  // 4. Drive `hdr_valid_o <= hdr_valid_i && !is_uncorr_err` (so uncorrectable
  //    headers are automatically blocked from entering the FIFO!).
  // 5. Latch `err_1bit_corrected_o` and `err_uncorrectable_drop_o` when `hdr_valid_i` is high.

logic [23:0] new_24b; 
assign new_24b =  {repaired_data_24b[23:8], PORT_VC_ID, repaired_data_24b[5:0]};
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      hdr_valid_o              <= 1'b0;
      hdr_out_o                <= 32'h0;
      err_1bit_corrected_o     <= 1'b0;
      err_uncorrectable_drop_o <= 1'b0;
    end else begin
    hdr_out_o                <= {2'b00, calc_ecc(new_24b), new_24b};// pack 2 zero bits, 6 new ecc bits, 24 rewritten header bits
    hdr_valid_o              <= hdr_valid_i && !is_uncorr_err;
    err_1bit_corrected_o     <= hdr_valid_i && is_1bit_err;
    err_uncorrectable_drop_o <= hdr_valid_i && is_uncorr_err;
    end
  end

endmodule : csi2_hdr_ecc_vcrewrite