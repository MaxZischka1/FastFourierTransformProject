module formal_magToBin(
    input logic clk,
    input logic [15:0] FFTOutRE,
    input logic [15:0] FFTOutIM
);
    logic [7:0] MagOut;
    magToBin dut(.FFTOutRE(FFTOutRE), .FFTOutIM(FFTOutIM), .validI(1'b1), .clk(clk), .reset(1'b1),
        .MagOut(MagOut), .validO());

    logic [31:0] magSqTap;
    logic [1:0][31:0] magSqHist;
    logic [1:0] filled = '0;
    always_ff @(posedge clk) begin
        magSqHist <= {magSqHist[0], magSqTap};
        if(filled != 2'd2) filled <= filled + 1'b1;
    end

    logic [31:0] lo, hi;
    assign lo = 32'(MagOut) * 32'(MagOut) * 32'd256;
    assign hi = (32'(MagOut) + 32'd1) * (32'(MagOut) + 32'd1) * 32'd256;

    always_comb begin
        if(filled == 2'd2) begin
            if(magSqHist[1] >= 32'd4194304) assert(MagOut == 8'hFF);
            else assert(lo <= magSqHist[1] && magSqHist[1] < hi);
        end
    end
endmodule
