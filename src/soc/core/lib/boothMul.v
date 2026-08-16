module boothMul (
  input wire clk,
  input wire resetn,
  input wire inEnA,      // B1: operand A capture enable
  input wire inEnB,      // B1: operand B capture enable
  input wire mulSigned,  // signed is 1, unsigned is 0
  input wire [31:0] ina,
  input wire [31:0] inb,
  output wire signed [63:0] result

);
  reg latchedSigned;
  reg [31:0] latchedA;
  reg [31:0] latchedB;
  wire signed [64:0] partialProd [16:0];
  wire signed [32:0] extIna;
  wire signed [32:0] extInb;
  wire [1:0] boothCode [16:0];
  wire partialZero [16:0];

  // Keep the operand capture boundary independent from the recoder cone.
  // The two identical enables deliberately remain separate through the A/B
  // operand banks so neither capture CE has to drive both 32-bit registers.
  always @ (posedge clk) begin
    if (!resetn) begin
      latchedSigned <= 1'b0;
      latchedA <= 32'b0;
    end
    else if (inEnA) begin
      latchedSigned <= mulSigned;
      latchedA <= ina;
    end
  end

  always @ (posedge clk) begin
    if (!resetn) begin
      latchedB <= 32'b0;
    end
    else if (inEnB) begin
      latchedB <= inb;
    end
  end

  assign extIna = {latchedSigned & latchedA[31], latchedA};
  assign extInb = {latchedSigned & latchedB[31], latchedB};

  // The recoder uses the same radix-4 code convention as the sealed V3
  // implementation, expressed as fixed three-bit windows instead of sixteen
  // hand-expanded boolean blocks.
  assign boothCode[0][0] = extIna[1] & extIna[0];
  assign boothCode[0][1] = extIna[1];
  assign partialZero[0] = ~extIna[1] & ~extIna[0];

  genvar recodeLane;
  generate
    for (recodeLane = 1; recodeLane < 16; recodeLane = recodeLane + 1) begin : gen_booth_recode
      assign boothCode[recodeLane][0] =
          (extIna[2*recodeLane-1] & extIna[2*recodeLane] & ~extIna[2*recodeLane+1])
        + (extIna[2*recodeLane-1] & ~extIna[2*recodeLane] & extIna[2*recodeLane+1])
        + (~extIna[2*recodeLane-1] & extIna[2*recodeLane] & extIna[2*recodeLane+1]);
      assign boothCode[recodeLane][1] =
          (~extIna[2*recodeLane-1] & extIna[2*recodeLane] & extIna[2*recodeLane+1])
        + (~extIna[2*recodeLane] & extIna[2*recodeLane+1]);
      assign partialZero[recodeLane] =
          (extIna[2*recodeLane-1] & extIna[2*recodeLane] & extIna[2*recodeLane+1])
        || (~extIna[2*recodeLane-1] & ~extIna[2*recodeLane] & ~extIna[2*recodeLane+1]);
    end
  endgenerate

  // The terminal sign lane is the original sign-correction lane. Its code is
  // fixed at zero; equality of the two sign bits selects zero correction.
  assign boothCode[16] = 2'b00;
  assign partialZero[16] =
      (extIna[31] & extIna[32]) || (~extIna[31] & ~extIna[32]);

  // Negative Booth digits use an inverted shifted operand. Their two's
  // complement +1 terms are carried as a separate compressor operand, avoiding
  // a separate carry-propagating negation chain while preserving exact sums.
  wire signed [64:0] extInb65 = {{32{extInb[32]}}, extInb};
  wire signed [64:0] invInb65 = ~extInb65;
  wire [64:0] boothCorrection;

  genvar correctionLane;
  generate
    for (correctionLane = 0; correctionLane < 16; correctionLane = correctionLane + 1) begin : gen_booth_correction
      assign boothCorrection[2*correctionLane] =
          (boothCode[correctionLane] == 2'b11);
      assign boothCorrection[2*correctionLane+1] =
          (boothCode[correctionLane] == 2'b10);
    end
  endgenerate
  assign boothCorrection[64:32] = 33'b0;

  function automatic signed [64:0] select_partial;
    input [1:0] code;
    input zero_guard;
    input signed [64:0] one_value;
    input signed [64:0] two_value;
    input signed [64:0] neg_two_value;
    input signed [64:0] neg_one_value;
    begin
      case (code)
        2'b00: select_partial = zero_guard ? 65'b0 : one_value;
        2'b01: select_partial = two_value;
        2'b10: select_partial = neg_two_value;
        2'b11: select_partial = neg_one_value;
        default: select_partial = 65'b0;
      endcase
    end
  endfunction

  function automatic [129:0] compress3;
    input [64:0] a;
    input [64:0] b;
    input [64:0] d;
    reg [64:0] sum;
    reg [64:0] carry_value;
    begin
      sum = a ^ b ^ d;
      carry_value = {
          (a[63:0] & b[63:0]) |
          (a[63:0] & d[63:0]) |
          (b[63:0] & d[63:0]),
          1'b0
      };
      compress3 = {carry_value, sum};
    end
  endfunction

  genvar partialLane;
  generate
    for (partialLane = 0; partialLane < 17; partialLane = partialLane + 1) begin : gen_partial_products
      localparam integer SHIFT = 2 * partialLane;
      assign partialProd[partialLane] = select_partial(
          boothCode[partialLane],
          partialZero[partialLane],
          extInb65 <<< SHIFT,
          extInb65 <<< (SHIFT + 1),
          invInb65 <<< (SHIFT + 1),
          invInb65 <<< SHIFT);
    end
  endgenerate

  // Wallace tree. The correction mask is a separate operand, so every +1
  // correction participates in the same carry-save sum rather than being ORed
  // into a negative partial product.
  wire signed [64:0] temp1S [5:0];
  wire signed [64:0] carry [13:0];
  assign {carry[ 0], temp1S[0]} = compress3(partialProd[16], partialProd[15], partialProd[14]);
  assign {carry[ 1], temp1S[1]} = compress3(partialProd[13], partialProd[12], partialProd[11]);
  assign {carry[ 2], temp1S[2]} = compress3(partialProd[10], partialProd[ 9], partialProd[ 8]);
  assign {carry[ 3], temp1S[3]} = compress3(partialProd[ 7], partialProd[ 6], partialProd[ 5]);
  assign {carry[ 4], temp1S[4]} = compress3(partialProd[ 4], partialProd[ 3], partialProd[ 2]);
  assign {carry[ 5], temp1S[5]} = compress3(partialProd[ 1], partialProd[ 0], boothCorrection);

  wire signed [64:0] temp2S [3:0];
  assign {carry[ 6], temp2S[0]} = compress3(temp1S[0], temp1S[1], temp1S[2]);
  assign {carry[ 7], temp2S[1]} = compress3(temp1S[3], temp1S[4], temp1S[5]);
  assign {carry[ 8], temp2S[2]} = compress3(carry[ 0], carry[ 1], carry[ 2]);
  assign {carry[ 9], temp2S[3]} = compress3(carry[ 3], carry[ 4], carry[ 5]);

  wire signed [64:0] temp3S [1:0];
  assign {carry[10], temp3S[0]} = compress3(temp2S[0], temp2S[1], temp2S[2]);
  assign {carry[11], temp3S[1]} = compress3(temp2S[3], carry[ 6], carry[ 7]);

  wire signed [64:0] temp4S [1:0];
  assign {carry[12], temp4S[0]} = compress3(temp3S[0], temp3S[1], carry[ 8]);
  assign {carry[13], temp4S[1]} = compress3(carry[ 9], carry[10], carry[11]);

  reg signed [64:0] stage1SumReg [1:0];
  reg signed [64:0] stage1CarryReg [1:0];

  always @ (posedge clk) begin
    if (!resetn) begin
      stage1SumReg[0] <= 65'b0;
      stage1SumReg[1] <= 65'b0;
      stage1CarryReg[0] <= 65'b0;
      stage1CarryReg[1] <= 65'b0;
    end
    else begin
      stage1SumReg[0] <= temp4S[0];
      stage1SumReg[1] <= temp4S[1];
      stage1CarryReg[0] <= carry[12];
      stage1CarryReg[1] <= carry[13];
    end
  end

  wire signed [64:0] temp5S;
  wire signed [64:0] carry2;
  assign {carry2, temp5S} = compress3(
      stage1SumReg[0], stage1SumReg[1], stage1CarryReg[0]);

  wire signed [64:0] s;
  wire signed [64:0] c;
  assign {c, s} = compress3(temp5S, stage1CarryReg[1], carry2);

  assign result = s + c;

endmodule
