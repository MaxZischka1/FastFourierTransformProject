module formal_delayLine #(parameter depth=4, size=16)(
    input logic clk,
    input logic valid,
    input logic reset,
    input logic en,
    input logic [size-1:0] dataIn
);
    logic validOut;
    logic [size-1:0] dataOut;
    DelayLine #(.depth(depth), .size(size)) dut(.valid(valid), .clk(clk), .en(en), .reset(reset),
        .dataIn(dataIn), .validOut(validOut), .dataOut(dataOut));

    logic [4:0] age = '0;
    always_ff @(posedge clk) if(age != 5'h1f) age <= age + 5'd1;

    logic [4:0] sinceReset;
    always_ff @(posedge clk) begin
        if(!reset) sinceReset <= '0;
        else if(sinceReset != 5'(depth)) sinceReset <= sinceReset + 5'd1;
    end

    always_comb begin
        assume(en);
        if(age == '0) assume(!reset);
    end

    logic sawReset = 1'b0;
    always_ff @(posedge clk) if(age != '0 && !reset) sawReset <= 1'b1;

    always @(posedge clk) begin
        if(age != '0) begin
            if(sinceReset < 5'(depth)) assert(!validOut);
            else assert(validOut == $past(valid, depth));
            assert(sinceReset <= 5'(depth));
        end
        if(age >= 5'(depth)) assert(dataOut == $past(dataIn, depth));
        if(age != '0) begin
            cover(sinceReset == 5'(depth) && validOut);
            cover(sawReset && sinceReset == 5'(depth) && !validOut && $past(validOut));
            cover(age > 5'(depth) && dataOut != '0 && dataOut != $past(dataIn, depth + 1));
        end
    end
endmodule
