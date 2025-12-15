// 32-bit unsigned multiplier using radix-4 Booth encoding and Wallace tree reduction.
// Two-stage pipeline intended for high-frequency operation (e.g., 1.5GHz target).

module uint32_booth_wallace_mul (
    input  logic         clk,
    input  logic         rst_n,
    input  logic         valid_in,
    input  logic [31:0]  a,
    input  logic [31:0]  b,
    output logic         valid_out,
    output logic [63:0]  result
);
    localparam int NUM_GROUPS = 16; // radix-4 groups for 32-bit operand

    // Carry-save adder helper
    function automatic void csa(
        input  logic [63:0] x,
        input  logic [63:0] y,
        input  logic [63:0] z,
        output logic [63:0] sum,
        output logic [63:0] carry
    );
    begin
        sum   = x ^ y ^ z;
        carry = ( (x & y) | (x & z) | (y & z) ) << 1;
    end
    endfunction

    // Booth recoder returning signed 34-bit partial product prior to shifting
    function automatic logic signed [33:0] booth_partial(
        input logic [31:0] multiplicand,
        input logic [2:0]  booth_bits
    );
    begin
        case (booth_bits)
            3'b000, 3'b111: booth_partial = 34'sd0;
            3'b001, 3'b010: booth_partial = $signed({2'b00, multiplicand});          // +1 * A
            3'b011:         booth_partial = $signed({1'b0, multiplicand, 1'b0});     // +2 * A
            3'b100:         booth_partial = -$signed({1'b0, multiplicand, 1'b0});    // -2 * A
            3'b101, 3'b110: booth_partial = -$signed({2'b00, multiplicand});         // -1 * A
            default:        booth_partial = 34'sd0;
        endcase
    end
    endfunction

    logic [NUM_GROUPS-1:0][63:0] partials;
    integer i;

    always_comb begin
        partials = '0;
        for (i = 0; i < NUM_GROUPS; i++) begin
            logic [2:0] bits;
            logic signed [33:0] raw_pp;
            bits[0] = (i == 0) ? 1'b0 : b[2*i-1];
            bits[1] = b[2*i];
            bits[2] = (2*i+1 < 32) ? b[2*i+1] : 1'b0;
            raw_pp  = booth_partial(a, bits);
            partials[i] = $signed(raw_pp) <<< (2*i);
        end
    end

    // Wallace tree reduction (carry-save structure)
    logic [63:0] s1 [0:4], c1 [0:4];
    logic [63:0] s2 [0:2], c2 [0:2];
    logic [63:0] s3 [0:1], c3 [0:1];
    logic [63:0] s4, c4;
    logic [63:0] s5, c5;
    logic [63:0] s6, c6;
    logic [63:0] s7, c7;

    always_comb begin
        // Level 1: 16 inputs -> 5 CSAs + 1 pass-through
        csa(partials[0],  partials[1],  partials[2],  s1[0], c1[0]);
        csa(partials[3],  partials[4],  partials[5],  s1[1], c1[1]);
        csa(partials[6],  partials[7],  partials[8],  s1[2], c1[2]);
        csa(partials[9],  partials[10], partials[11], s1[3], c1[3]);
        csa(partials[12], partials[13], partials[14], s1[4], c1[4]);

        // Level 2: 11 inputs -> 3 CSAs + 2 pass-through
        csa(s1[0], c1[0], s1[1], s2[0], c2[0]);
        csa(c1[1], s1[2], c1[2], s2[1], c2[1]);
        csa(s1[3], c1[3], s1[4], s2[2], c2[2]);

        // Level 3: 8 inputs -> 2 CSAs + 2 pass-through
        csa(s2[0], c2[0], s2[1], s3[0], c3[0]);
        csa(c2[1], s2[2], c2[2], s3[1], c3[1]);

        // Level 4: 6 inputs -> 1 CSA + 3 pass-through
        csa(s3[0], c3[0], s3[1], s4, c4);

        // Level 5: 5 inputs -> 1 CSA + 2 pass-through
        csa(c4, c3[1], c1[4], s5, c5);

        // Level 6: 4 inputs -> 1 CSA + 1 pass-through
        csa(s4, partials[15], s5, s6, c6);

        // Level 7: 3 inputs -> 1 CSA
        csa(s6, c6, c5, s7, c7);
    end

    // Pipeline register (stage 1 -> stage 2)
    logic [63:0] sum_stage1, carry_stage1;
    logic        valid_stage1;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sum_stage1   <= 64'd0;
            carry_stage1 <= 64'd0;
            valid_stage1 <= 1'b0;
        end else begin
            sum_stage1   <= s7;
            carry_stage1 <= c7;
            valid_stage1 <= valid_in;
        end
    end

    // Final stage: carry-propagate add
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            result    <= 64'd0;
            valid_out <= 1'b0;
        end else begin
            result    <= sum_stage1 + carry_stage1;
            valid_out <= valid_stage1;
        end
    end
endmodule
