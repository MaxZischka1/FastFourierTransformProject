module formal_cell1BFU(
    input logic clk,
    input logic valid,
    input logic reset,
    input logic en,
    input logic signed [15:0] interOddRE1,
    input logic signed [15:0] interOddIM1
);
    logic validO;
    logic signed [15:0] dOutOddRE, dOutOddIM;
    Cell1BFU dut(.clk(clk), .valid(valid), .reset(reset), .en(en), .interOddRE1(interOddRE1), .interOddIM1(interOddIM1),
        .validO(validO), .dOutOddIM(dOutOddIM), .dOutOddRE(dOutOddRE));

    logic [1:0] age = '0;
    always_ff @(posedge clk) if(age != 2'd3) age <= age + 2'd1;

    logic evOddProbe;
    logic kOdd;
    logic [2:0] validCount;
    always_ff @(posedge clk) begin
        if(!reset) begin
            kOdd <= 1'b0;
            validCount <= '0;
        end
        else if(valid) begin
            kOdd <= !kOdd;
            if(validCount != 3'd7) validCount <= validCount + 3'd1;
        end
    end

    always_comb begin
        assume(en);
        if(age == '0) assume(!reset);
    end

    always @(posedge clk) begin
        if(age != '0) begin
            assert(kOdd == evOddProbe);
            if(!$past(reset)) begin
                assert(!validO);
                assert(dOutOddRE == '0 && dOutOddIM == '0);
            end
            else begin
                assert(validO == $past(valid));
                if(!$past(valid)) begin
                    assert(dOutOddRE == $past(dOutOddRE));
                    assert(dOutOddIM == $past(dOutOddIM));
                end
                else if(!$past(kOdd)) begin
                    assert(dOutOddRE == $past(interOddRE1));
                    assert(dOutOddIM == $past(interOddIM1));
                end
                else begin
                    assert(dOutOddRE == $past(interOddIM1));
`ifdef EXACTNEG
                    assert(17'(dOutOddIM) == -17'($past(interOddRE1)));
`else
                    if($past(interOddRE1) != -16'sh8000) assert(17'(dOutOddIM) == -17'($past(interOddRE1)));
                    else assert(dOutOddIM == -16'sh8000);
`endif
                end
            end
            cover($past(reset) && $past(valid) && $past(kOdd) && $past(interOddRE1) == -16'sh8000);
            cover($past(reset) && $past(valid) && $past(kOdd) && dOutOddIM != '0 && dOutOddRE != dOutOddIM);
            cover($past(reset) && $past(valid) && !$past(kOdd) && validCount >= 3'd3 && dOutOddRE != '0);
            cover($past(reset) && !$past(valid) && validO == 1'b0 && dOutOddRE != '0);
        end
    end
endmodule
