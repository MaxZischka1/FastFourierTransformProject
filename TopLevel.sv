//Chain SDF Cells
module TopLevel #(parameter N = 16, xilinx = 0)(
    input logic signed [15:0] dataInRE,
    input logic signed [15:0] dataInIM,
    input logic clk,
    input logic valid,
    input logic reset,
    output logic signed [15:0] dataOutRE,
    output logic signed [15:0] dataOutIM,
    output logic validOut
);
    localparam int logN = $clog2(N);
    logic [logN-1:0][15:0] dataInREInt, dataInIMInt;
    logic [logN-1:0] validInt;

    assign dataInREInt[0] = dataInRE;
    assign dataInIMInt[0] = dataInIM;
    assign validInt[0] = valid;

    for (genvar i = 0; i < logN - 1; i++) begin : gen_sdf
        SDFCell#(.size(N >> i), .logN(logN), .xilinx(xilinx)) sdfCell(.dataInRE(dataInREInt[i]), .dataInIM(dataInIMInt[i]), .clk(clk), .valid(validInt[i]), .reset(reset),
        .dataOutRE(dataInREInt[i+1]), .dataOutIM(dataInIMInt[i+1]), .validOut(validInt[i+1]));
    end

    SDFCell0#(.size(2)) sdfCell1(.dataInRE(dataInREInt[logN-1]), .dataInIM(dataInIMInt[logN-1]), .clk(clk), .valid(validInt[logN-1]), .reset(reset),
    .dataOutRE(dataOutRE), .dataOutIM(dataOutIM), .validOut(validOut));

endmodule
