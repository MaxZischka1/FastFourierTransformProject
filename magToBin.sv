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

function automatic logic [31:0] clampedSquare(input logic [15:0] x);
    clampedSquare = x[15:11] == {5{x[11]}} ? 32'($signed(x[11:0]) * $signed(x[11:0])) : 32'h400000;
endfunction

typedef struct packed {
    logic [6:0] root;
    logic [9:0] rem;
} sqrtState;

function automatic sqrtState sqrtStep(input sqrtState s, input logic [1:0] pair);
    logic [9:0] shifted, trial;
    logic fits;
    shifted = {s.rem[7:0], pair};
    trial = {1'b0, s.root, 2'b01};
    fits = shifted >= trial;
    sqrtStep = {s.root[5:0], fits, fits ? shifted - trial : shifted};
endfunction

sqrtState stepHi, stepLo, stepHiReg;
logic [5:0] lowPairs;
logic saturate;

always_comb begin
    stepHi = '0;
    for(int i = 6; i >= 3; i--) stepHi = sqrtStep(stepHi, magSq[8 + 2*i +: 2]);
    stepLo = stepHiReg;
    for(int i = 2; i >= 0; i--) stepLo = sqrtStep(stepLo, lowPairs[2*i +: 2]);
end

always_ff @(posedge clk) begin
    re <= FFTOutRE;
    im <= FFTOutIM;
    reSq <= clampedSquare(re);
    imSq <= clampedSquare(im);
    magSq <= reSq + imSq;
    stepHiReg <= stepHi;
    lowPairs <= magSq[13:8];
    saturate <= magSq[31:22] != '0;
    MagOut <= saturate ? 8'hFF : {1'b0, stepLo.root};
end

always_ff @(posedge clk) begin
    if(!reset) validPipe <= '0;
    else validPipe <= {validPipe[3:0], validI};
end

assign validO = validPipe[4];

endmodule
