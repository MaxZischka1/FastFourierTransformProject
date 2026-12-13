module ledTest(
    input logic clk100,
    output logic adcCs,
    output logic adcSclk,
    output logic [7:0] colOut,
    output logic [7:0] rowOut
);

assign adcCs = 1'b1;
assign adcSclk = 1'b0;

logic [29:0] count = '0;
always_ff @(posedge clk100) count <= count + 1'b1;

logic [6:0] seq;
assign seq = count[29:23];

logic [2:0] scanRow;
assign scanRow = count[16:14];

logic blank;
assign blank = &count[13:11];

always_ff @(posedge clk100) begin
    if(!seq[6]) begin
        rowOut <= 8'd1 << seq[5:3];
        colOut <= 8'd1 << seq[2:0];
    end
    else if(blank) begin
        rowOut <= 8'd0;
        colOut <= 8'd0;
    end
    else begin
        rowOut <= 8'd1 << scanRow;
        for(int c = 0; c < 8; c++) colOut[c] <= seq[5] ? 4'(c) >= 4'(scanRow) : 1'b1;
    end
end

endmodule
