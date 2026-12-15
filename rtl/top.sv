module top #(parameter readDivCount = 2048, parameter decayDiv = 1048576, parameter N = 16, parameter xilinx = 0, parameter internalCount = 187)(
`ifdef ARTY
    input logic clk100,
    input logic boost,
    input logic hann,
`elsif VERILATOR
    input logic clk,
    input logic boost,
    input logic hann,
`endif
    input logic resetN,
    input logic startTrans,
    input logic adcData,
`ifdef ADC_RAW
    output logic uartTx,
`endif
    output logic adcCs,
    output logic adcSclk,
    output logic [7:0] colOut,
    output logic [7:0] rowOut
);

`ifdef ARTY
logic [1:0] clkDiv = '0;
always_ff @(posedge clk100) clkDiv <= clkDiv + 1'b1;

logic clk;
BUFG clkBuf(.I(clkDiv[1]), .O(clk));
`elsif VERILATOR
`else
logic boost;
assign boost = 1'b0;
logic hann;
assign hann = 1'b1;
logic clk;
SB_HFOSC #(.CLKHF_DIV("0b01")) osc(.CLKHFEN(1'b1), .CLKHFPU(1'b1), .CLKHF(clk));
`endif

logic [1:0] resetSync = '0;
logic [1:0] startSync, boostSync, hannSync;
always_ff @(posedge clk) begin
    resetSync <= {resetSync[0], resetN};
    startSync <= {startSync[0], startTrans};
    boostSync <= {boostSync[0], boost};
    hannSync <= {hannSync[0], hann};
end

logic rstN;
assign rstN = resetSync[1];

logic [11:0] sample;
logic sampleValid;

`ifdef ADC_TEST
assign adcCs = 1'b1;
assign adcSclk = 1'b0;

logic signed [15:0] cosRom [512];
initial $readmemh("twiddleRE1024.hex", cosRom);

logic [$clog2(16*internalCount)-1:0] testDiv;
logic [15:0] testCount;
logic [9:0] testPhase;

logic [9:0] testBin;
always_comb begin
    case(testCount[15:13])
        3'd0: testBin = 10'd5;
        3'd1: testBin = 10'd11;
        3'd2: testBin = 10'd22;
        3'd3: testBin = 10'd45;
        3'd4: testBin = 10'd90;
        3'd5: testBin = 10'd180;
        3'd6: testBin = 10'd300;
        default: testBin = 10'd430;
    endcase
end

logic signed [15:0] testScaled;
assign testScaled = testPhase[9] ? -(cosRom[testPhase[8:0]] >>> 5) : cosRom[testPhase[8:0]] >>> 5;

always_ff @(posedge clk) begin
    if(!rstN) begin
        testDiv <= '0;
        testCount <= '0;
        testPhase <= '0;
        sampleValid <= 1'b0;
        sample <= 12'd2048;
    end
    else begin
        testDiv <= testDiv == $bits(testDiv)'(16*internalCount - 1) ? '0 : testDiv + 1'b1;
        sampleValid <= testDiv == '0;
        if(testDiv == '0) begin
            testCount <= testCount + 1'b1;
            testPhase <= testPhase + testBin;
            sample <= 12'(testScaled + 16'sd2048);
        end
    end
end
`else
adcSpi #(.internalCount(internalCount)) spi(.startTrans(startSync[1]), .dataIn(adcData), .resetN(rstN), .clk(clk),
    .scss(adcCs), .sclk(adcSclk), .validO(sampleValid), .dataOut(sample));
`endif

`ifdef ADC_RAW
logic rawSclkPrev, rawCsPrev;
logic [15:0] rawBits;
logic [4:0] rawCount;
logic [39:0] uartShift;
logic [5:0] uartBitsLeft;
logic [4:0] uartDiv;

always_ff @(posedge clk) begin
    if(!rstN) begin
        rawSclkPrev <= 1'b0;
        rawCsPrev <= 1'b1;
        rawBits <= '0;
        rawCount <= '0;
        uartShift <= '1;
        uartBitsLeft <= '0;
        uartDiv <= '0;
    end
    else begin
        rawSclkPrev <= adcSclk;
        rawCsPrev <= adcCs;
        if(adcCs && !rawCsPrev) begin
            rawBits <= '0;
            rawCount <= '0;
        end
        else if(!adcCs && adcSclk && !rawSclkPrev && rawCount != 5'd16) begin
            rawBits <= {rawBits[14:0], adcData};
            rawCount <= rawCount + 1'b1;
        end

        if(uartBitsLeft == '0) begin
            if(adcCs && !rawCsPrev) begin
                uartShift <= {1'b1, 1'b0, rawBits[1:0], 5'd0, 1'b0, 1'b1, 1'b0, rawBits[8:2], 1'b0, 1'b1, 1'b0, rawBits[15:9], 1'b0, 1'b1, 3'b100, rawCount, 1'b0};
                uartBitsLeft <= 6'd40;
                uartDiv <= '0;
            end
        end
        else if(uartDiv == 5'd24) begin
            uartDiv <= '0;
            uartShift <= {1'b1, uartShift[39:1]};
            uartBitsLeft <= uartBitsLeft - 1'b1;
        end
        else uartDiv <= uartDiv + 1'b1;
    end
end

assign uartTx = uartShift[0];
`endif

logic [11:0] fifoOut;
logic fifoValid;

fifo #(.width(12), .depth(N)) sampleFifo(.clock(clk), .clr(!rstN), .write(sampleValid),
    .dataIn(sample), .dataOut(fifoOut), .valid(fifoValid));

// logic [3:0] winIdx;
// always_ff @(posedge clk) begin
//     if(!rstN) winIdx <= '0;
//     else if(fifoValid) winIdx <= winIdx + 1'b1;
// end

// logic [3:0] winPos;
// assign winPos = winIdx[3] ? -winIdx : winIdx;

// logic [8:0] winCoeff;
// always_comb begin
//     case(winPos)
//         4'd1: winCoeff = 9'd10;
//         4'd2: winCoeff = 9'd37;
//         4'd3: winCoeff = 9'd79;
//         4'd4: winCoeff = 9'd128;
//         4'd5: winCoeff = 9'd177;
//         4'd6: winCoeff = 9'd219;
//         4'd7: winCoeff = 9'd246;
//         4'd8: winCoeff = 9'd256;
//         default: winCoeff = 9'd0;
//     endcase
// end

// logic [8:0] winCoeffReg;
// logic signed [15:0] centered;
// logic centeredValid;
// always_ff @(posedge clk) begin
//     winCoeffReg <= winCoeff;
//     centered <= {~fifoOut[11], fifoOut[10:0], 4'd0};
//     centeredValid <= fifoValid;
// end

// logic signed [25:0] windowProduct;
// assign windowProduct = centered * $signed({1'b0, winCoeffReg});

// logic signed [15:0] windowed;
// logic windowedValid;
// always_ff @(posedge clk) begin
//     windowed <= windowProduct[23:8];
//     windowedValid <= centeredValid;
// end

logic signed [15:0] hannCos [N/2];
initial $readmemh(N <= 16 ? "twiddleRE.hex" : $sformatf("twiddleRE%0d.hex", N), hannCos);

logic [$clog2(N)-1:0] winIdx;
always_ff @(posedge clk) begin
    if(!rstN) winIdx <= '0;
    else if(fifoValid) winIdx <= winIdx + 1'b1;
end

logic signed [16:0] winCos;
assign winCos = winIdx[$clog2(N)-1] ? -(17'(hannCos[winIdx[$clog2(N)-2:0]])) : 17'(hannCos[winIdx[$clog2(N)-2:0]]);

logic signed [11:0] centered;
logic [15:0] winCoeff;
logic centeredValid;
always_ff @(posedge clk) begin
    centered <= {~fifoOut[11], fifoOut[10:0]};
    winCoeff <= hannSync[1] ? 16'((17'sd32767 - winCos) >>> 1) : 16'd32768;
end

logic signed [27:0] windowed;
logic windowedValid;
always_ff @(posedge clk) windowed <= 28'(centered) * 28'($signed({1'b0, winCoeff}));

always_ff @(posedge clk) begin
    if(!rstN) begin
        centeredValid <= 1'b0;
        windowedValid <= 1'b0;
    end
    else begin
        centeredValid <= fifoValid;
        windowedValid <= centeredValid;
    end
end

logic signed [15:0] fftOutRE, fftOutIM;
logic fftValid;

TopLevel #(.N(N), .xilinx(xilinx)) fft(.dataInRE(boostSync[1] ? 16'(windowed >>> 12) : 16'(windowed >>> 15)), .dataInIM(16'sd0), .clk(clk),
    .valid(windowedValid), .reset(rstN), .dataOutRE(fftOutRE), .dataOutIM(fftOutIM), .validOut(fftValid));

logic [7:0] mag;
logic magValid;

magToBin mag2bin(.FFTOutRE(fftOutRE), .FFTOutIM(fftOutIM), .validI(fftValid), .clk(clk),
    .reset(rstN), .MagOut(mag), .validO(magValid));

ledDriver #(.readDivCount(readDivCount), .decayDiv(decayDiv), .N(N)) leds(.clk(clk), .reset(rstN), .magIn(mag), .validI(magValid), .floorLevel(boostSync[1] ? 5'd13 : 5'd1),
    .colOut(colOut), .rowOut(rowOut));

endmodule
