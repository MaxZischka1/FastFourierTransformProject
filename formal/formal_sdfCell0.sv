module formal_sdfCell0(
    input logic clk,
    input logic reset,
    input logic valid,
    input logic signed [15:0] dataInRE,
    input logic signed [15:0] dataInIM
);
    logic signed [15:0] dataOutRE, dataOutIM;
    logic validOut;

    SDFCell0 #(.size(2)) dut(
        .dataInRE(dataInRE), .dataInIM(dataInIM), .clk(clk), .valid(valid), .reset(reset),
        .dataOutRE(dataOutRE), .dataOutIM(dataOutIM), .validOut(validOut)
    );

    logic evOddProbe;

    logic pastValid = 1'b0;
    always_ff @(posedge clk) pastValid <= 1'b1;

    always_comb if(!pastValid) assume(!reset);

    logic pos;
    always_ff @(posedge clk) begin
        if(!reset) pos <= 1'b0;
        else if(valid) pos <= !pos;
    end

    logic [2:0][15:0] hRE, hIM;
    logic [2:0] hPos, hValid;
    assign hRE[0] = dataInRE;
    assign hIM[0] = dataInIM;
    assign hPos[0] = pos;
    assign hValid[0] = valid && reset;

    always_ff @(posedge clk) begin
        hRE[2:1] <= hRE[1:0];
        hIM[2:1] <= hIM[1:0];
        hPos[2:1] <= hPos[1:0];
        if(!reset) hValid[2:1] <= '0;
        else hValid[2:1] <= hValid[1:0];
    end

    logic outPos;
    always_ff @(posedge clk) begin
        if(!reset) outPos <= 1'b0;
        else if(validOut) outPos <= !outPos;
    end

    logic sumOut, diffOut;
    assign sumOut = hValid[1] && !hPos[1];
    assign diffOut = hValid[2] && !hPos[2];

    logic signed [16:0] sumRE, sumIM, diffRE, diffIM;
    assign sumRE = 17'($signed(hRE[1])) + 17'($signed(hRE[0]));
    assign sumIM = 17'($signed(hIM[1])) + 17'($signed(hIM[0]));
    assign diffRE = 17'($signed(hRE[2])) - 17'($signed(hRE[1]));
    assign diffIM = 17'($signed(hIM[2])) - 17'($signed(hIM[1]));

`ifndef GAP
    always_comb begin
        if(reset && pos) assume(valid);
    end

    always_comb begin
        if(pastValid) begin
            assert(validOut == (sumOut || diffOut));
            if(sumOut) assert(dataOutRE == 16'(sumRE >>> 1) && dataOutIM == 16'(sumIM >>> 1));
            if(diffOut) assert(dataOutRE == 16'(diffRE >>> 1) && dataOutIM == 16'(diffIM >>> 1));
            if(outPos) assert(validOut);
            assert(!(sumOut && diffOut));
            assert(evOddProbe == pos);
            assert(pos == (hValid[1] && !hPos[1]));
            assert(outPos == (hValid[2] && !hPos[2]));
            if(hValid[2] && !hPos[2]) assert(hValid[1] && hPos[1]);
        end
    end

    logic [3:0] pairsOut;
    always_ff @(posedge clk) begin
        if(!reset) pairsOut <= '0;
        else if(validOut && outPos && pairsOut != 4'hf) pairsOut <= pairsOut + 1'b1;
    end

    logic sawGap;
    always_ff @(posedge clk) begin
        if(!reset) sawGap <= 1'b0;
        else if(pairsOut != '0 && !valid) sawGap <= 1'b1;
    end

    always_comb begin
        if(pastValid) begin
            cover(diffOut && dataOutRE != 16'sd0 && dataOutIM != 16'sd0);
            cover(pairsOut == 4'd3 && sawGap);
            cover(pairsOut == 4'd8);
        end
    end
`else
    always_comb if(pastValid) assume(reset);

    logic [1:0] nIn, nOut;
    logic [1:0][15:0] xRE, xIM, yRE, yIM;
    always_ff @(posedge clk) begin
        if(!reset) begin
            nIn <= '0;
            nOut <= '0;
        end else begin
            if(valid && nIn != 2'd2) begin
                xRE[nIn[0]] <= dataInRE;
                xIM[nIn[0]] <= dataInIM;
                nIn <= nIn + 1'b1;
            end
            if(validOut && nOut != 2'd2) begin
                yRE[nOut[0]] <= dataOutRE;
                yIM[nOut[0]] <= dataOutIM;
                nOut <= nOut + 1'b1;
            end
        end
    end

    logic signed [16:0] refSumRE, refSumIM, refDiffRE, refDiffIM;
    assign refSumRE = 17'($signed(xRE[0])) + 17'($signed(xRE[1]));
    assign refSumIM = 17'($signed(xIM[0])) + 17'($signed(xIM[1]));
    assign refDiffRE = 17'($signed(xRE[0])) - 17'($signed(xRE[1]));
    assign refDiffIM = 17'($signed(xIM[0])) - 17'($signed(xIM[1]));

    logic match;
    assign match = yRE[0] == 16'(refSumRE >>> 1) && yIM[0] == 16'(refSumIM >>> 1)
                && yRE[1] == 16'(refDiffRE >>> 1) && yIM[1] == 16'(refDiffIM >>> 1);

    always_comb begin
        if(pastValid && nIn == 2'd2 && nOut == 2'd2) begin
            cover(!match);
            cover(match);
        end
    end
`endif
endmodule
