module DSP48Mult #(parameter int logN = 3, logSize = 3)(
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
    localparam int stride = 1 << (logN - logSize);
    logic [logN-2:0] counter;
    logic [1:0] validOpipe;

    logic [15:0] twiddleRE [1 << (logN-1)];
    logic [15:0] twiddleIM [1 << (logN-1)];

    initial begin
        $readmemh(logN <= 4 ? "twiddleRE.hex" : $sformatf("twiddleRE%0d.hex", 1 << logN), twiddleRE);
        $readmemh(logN <= 4 ? "twiddleIM.hex" : $sformatf("twiddleIM%0d.hex", 1 << logN), twiddleIM);
    end
    logic signed [15:0] WInRE, WInIM;
    assign WInRE = twiddleRE[counter];
    assign WInIM = twiddleIM[counter];

    logic [1:0][47:0] partial;
    logic [1:0][47:0] result;

    for (genvar k = 0; k < 2; k++) begin : gen_part
        DSP48E1 #(
            .AREG(0), .ACASCREG(0), .BREG(0), .BCASCREG(0),
            .MREG(0), .PREG(1), .CREG(0), .DREG(0), .ADREG(0),
            .INMODEREG(0), .OPMODEREG(0), .ALUMODEREG(0),
            .CARRYINREG(0), .CARRYINSELREG(0),
            .USE_MULT("MULTIPLY"), .USE_DPORT("FALSE"), .USE_SIMD("ONE48")
        ) first (
            .CLK(clk),
            .A(30'(interOddRE1)),
            .B(18'(k == 0 ? WInRE : WInIM)),
            .C(48'd0), .D(25'd0), .ACIN(30'd0), .BCIN(18'd0), .PCIN(48'd0),
            .OPMODE(7'b0000101), .ALUMODE(4'b0000), .INMODE(5'b00000),
            .CARRYIN(1'b0), .CARRYINSEL(3'b000), .CARRYCASCIN(1'b0), .MULTSIGNIN(1'b0),
            .CEA1(1'b0), .CEA2(1'b0), .CEB1(1'b0), .CEB2(1'b0), .CEC(1'b0), .CED(1'b0),
            .CEAD(1'b0), .CEM(1'b0), .CEP(en), .CECTRL(1'b0), .CEINMODE(1'b0),
            .CEALUMODE(1'b0), .CECARRYIN(1'b0),
            .RSTA(1'b0), .RSTB(1'b0), .RSTC(1'b0), .RSTD(1'b0), .RSTM(1'b0), .RSTP(1'b0),
            .RSTCTRL(1'b0), .RSTINMODE(1'b0), .RSTALUMODE(1'b0), .RSTALLCARRYIN(1'b0),
            .PCOUT(partial[k]),
            .P(), .ACOUT(), .BCOUT(), .CARRYOUT(), .CARRYCASCOUT(), .MULTSIGNOUT(),
            .OVERFLOW(), .UNDERFLOW(), .PATTERNDETECT(), .PATTERNBDETECT()
        );

        DSP48E1 #(
            .AREG(1), .ACASCREG(1), .BREG(1), .BCASCREG(1),
            .MREG(0), .PREG(1), .CREG(0), .DREG(0), .ADREG(0),
            .INMODEREG(0), .OPMODEREG(0), .ALUMODEREG(0),
            .CARRYINREG(0), .CARRYINSELREG(0),
            .USE_MULT("MULTIPLY"), .USE_DPORT("FALSE"), .USE_SIMD("ONE48")
        ) second (
            .CLK(clk),
            .A(30'(interOddIM1)),
            .B(18'(k == 0 ? WInIM : WInRE)),
            .C(48'd0), .D(25'd0), .ACIN(30'd0), .BCIN(18'd0), .PCIN(partial[k]),
            .OPMODE(7'b0010101), .ALUMODE(k == 0 ? 4'b0011 : 4'b0000), .INMODE(5'b00000),
            .CARRYIN(1'b0), .CARRYINSEL(3'b000), .CARRYCASCIN(1'b0), .MULTSIGNIN(1'b0),
            .CEA1(1'b0), .CEA2(en), .CEB1(1'b0), .CEB2(en), .CEC(1'b0), .CED(1'b0),
            .CEAD(1'b0), .CEM(1'b0), .CEP(en), .CECTRL(1'b0), .CEINMODE(1'b0),
            .CEALUMODE(1'b0), .CECARRYIN(1'b0),
            .RSTA(1'b0), .RSTB(1'b0), .RSTC(1'b0), .RSTD(1'b0), .RSTM(1'b0), .RSTP(1'b0),
            .RSTCTRL(1'b0), .RSTINMODE(1'b0), .RSTALUMODE(1'b0), .RSTALLCARRYIN(1'b0),
            .P(result[k]),
            .PCOUT(), .ACOUT(), .BCOUT(), .CARRYOUT(), .CARRYCASCOUT(), .MULTSIGNOUT(),
            .OVERFLOW(), .UNDERFLOW(), .PATTERNDETECT(), .PATTERNBDETECT()
        );
    end

    always_ff @(posedge clk) begin
        if(!reset) begin
            counter <= '0;
            validOpipe <= '0;
        end else if(en) begin
            if(valid) counter <= counter + (logN-1)'(stride);
            validOpipe <= {validOpipe[0], valid};
        end
    end

    assign dOutOddRE = result[0][30:15];
    assign dOutOddIM = result[1][30:15];
    assign validO = validOpipe[1];
endmodule
