module SBM16 #(parameter int logN = 3, logSize = 3)(
    input logic clk,
    input logic valid,
    input logic en,
    input logic reset,
    input logic signed [15:0] interOddRE1,
    input logic signed [15:0] interOddIM1,
    output logic validO,
    output logic signed [15:0] dOutOddIM,
    output logic signed [15:0] dOutOddRE
);
    logic [logN-2:0] counter;
    logic [1:0] validOpipe;
    logic signed [15:0] stage1RE, stage1IM, stage2RE, stage2IM;

    always_ff @(posedge clk) begin
        if(!reset) begin
            counter <= '0;
            validOpipe <= '0;
        end else if(en) begin
            if(valid) counter <= counter + (logN-1)'(1 << (logN - logSize));
            validOpipe <= {validOpipe[0], valid};
        end
    end

    always_ff @(posedge clk) begin
        if(en) begin
            stage1RE <= interOddRE1;
            stage1IM <= interOddIM1 ^ 16'(counter);
            stage2RE <= stage1RE;
            stage2IM <= stage1IM;
        end
    end

    assign dOutOddRE = stage2RE;
    assign dOutOddIM = stage2IM;
    assign validO = validOpipe[1];
endmodule
