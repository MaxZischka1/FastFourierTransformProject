module DelayLine #(parameter depth=4, size=4)
(
    input logic valid,
    input logic clk,
    input logic en,
    input logic reset,
    input logic [size-1:0] dataIn,
    output logic validOut,
    output logic [size-1:0] dataOut
);

    logic [size-1:0] stage [depth];
    logic [depth-1:0] pipeReg;

    always_ff @(posedge clk) begin
        if (en) begin
            stage[0] <= dataIn;
            for (int i = 1; i < depth; i++)
                stage[i] <= stage[i-1];
        end
    end

    always_ff @(posedge clk) begin
        if (!reset) pipeReg <= '0;
        else if (en) pipeReg <= depth'({pipeReg, valid});
    end

    assign validOut = pipeReg[depth-1];
    assign dataOut  = stage[depth-1];

endmodule