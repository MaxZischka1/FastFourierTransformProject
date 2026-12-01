module magToBin(
input logic [15:0] FFTOutRE,
input logic [15:0] FFTOutIM,
input logic validI,
input logic clk,
input logic reset,
output logic [7:0] MagOut,
output logic validO
);

logic [15:0] re, im;
logic [31:0] reSq, imSq, magSq;
logic [4:0] validPipe;

function automatic logic [16:0] sqrtStep(input logic [6:0] root, input logic [9:0] rem, input logic [1:0] pair);
    logic [9:0] shifted;
    shifted = {rem[7:0], pair};
    if(shifted >= {1'b0, root, 2'b01}) sqrtStep = {root[5:0], 1'b1, 10'(shifted - {1'b0, root, 2'b01})};
    else sqrtStep = {root[5:0], 1'b0, shifted};
endfunction

logic [16:0] stepHi, stepLo, stepHiReg;
logic [5:0] lowPairs;
logic saturate;

always_comb begin
    stepHi = '0;
    for(int i = 6; i >= 3; i--) stepHi = sqrtStep(stepHi[16:10], stepHi[9:0], magSq[8 + 2*i +: 2]);
    stepLo = stepHiReg;
    for(int i = 2; i >= 0; i--) stepLo = sqrtStep(stepLo[16:10], stepLo[9:0], lowPairs[2*i +: 2]);
end

always_ff @(posedge clk) begin
    re <= FFTOutRE;
    im <= FFTOutIM;
    reSq <= re[15:11] == {5{re[11]}} ? 32'($signed(re[11:0]) * $signed(re[11:0])) : 32'h400000;
    imSq <= im[15:11] == {5{im[11]}} ? 32'($signed(im[11:0]) * $signed(im[11:0])) : 32'h400000;
    magSq <= reSq + imSq;
    stepHiReg <= stepHi;
    lowPairs <= magSq[13:8];
    saturate <= magSq[31:22] != '0;
    MagOut <= saturate ? 8'hFF : {1'b0, stepLo[16:10]};
end

always_ff @(posedge clk) begin
    if(!reset) validPipe <= '0;
    else validPipe <= {validPipe[3:0], validI};
end

assign validO = validPipe[4];

endmodule
