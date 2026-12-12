module formal_sdfCell #(parameter int size = 4)(
    input logic clk,
    input logic reset,
    input logic valid,
    input logic signed [15:0] dataInRE,
    input logic signed [15:0] dataInIM
);
    localparam int logS = $clog2(size);
    localparam int half = size / 2;
    localparam int bfuLat = (size == 4) ? 1 : 2;
    localparam int lat = half + bfuLat;
    localparam int depth = lat + half + 1;

    logic signed [15:0] dataOutRE, dataOutIM;
    logic validOut;

    SDFCell #(.size(size), .logN(4), .xilinx(0)) dut(
        .dataInRE(dataInRE), .dataInIM(dataInIM), .clk(clk), .valid(valid), .reset(reset),
        .dataOutRE(dataOutRE), .dataOutIM(dataOutIM), .validOut(validOut)
    );

    logic [logS-1:0] counterProbe;
    logic evOddProbe;
    logic [2:0] twiddleProbe;

    logic pastValid = 1'b0;
    always_ff @(posedge clk) pastValid <= 1'b1;

    always_comb if(!pastValid) assume(!reset);

    logic inValid;
    assign inValid = valid && reset;

    logic [logS-1:0] pos;
    always_ff @(posedge clk) begin
        if(!reset) pos <= '0;
        else if(valid) pos <= pos + 1'b1;
    end

    logic [depth:0][15:0] hRE, hIM;
    logic [depth:0][logS-1:0] hPos;
    logic [depth:0] hValid;
    assign hRE[0] = dataInRE;
    assign hIM[0] = dataInIM;
    assign hPos[0] = pos;
    assign hValid[0] = inValid;

    always_ff @(posedge clk) begin
        hRE[depth:1] <= hRE[depth-1:0];
        hIM[depth:1] <= hIM[depth-1:0];
        hPos[depth:1] <= hPos[depth-1:0];
        if(!reset) hValid[depth:1] <= '0;
        else hValid[depth:1] <= hValid[depth-1:0];
    end

    logic [logS-1:0] outPos;
    always_ff @(posedge clk) begin
        if(!reset) outPos <= '0;
        else if(validOut) outPos <= outPos + 1'b1;
    end

    logic firstOut, secondOut;
    assign firstOut = hValid[lat] && (32'(hPos[lat]) < half);
    assign secondOut = hValid[lat + half] && (32'(hPos[lat + half]) < half);

    logic signed [16:0] sumRE, sumIM, diffRE, diffIM;
    assign sumRE = 17'($signed(hRE[lat])) + 17'($signed(hRE[bfuLat]));
    assign sumIM = 17'($signed(hIM[lat])) + 17'($signed(hIM[bfuLat]));
    assign diffRE = 17'($signed(hRE[lat + half])) - 17'($signed(hRE[lat]));
    assign diffIM = 17'($signed(hIM[lat + half])) - 17'($signed(hIM[lat]));

    logic signed [15:0] aRE, aIM, bRE, bIM, expRE, expIM;
    assign aRE = 16'(sumRE >>> 1);
    assign aIM = 16'(sumIM >>> 1);
    assign bRE = 16'(diffRE >>> 1);
    assign bIM = 16'(diffIM >>> 1);

    logic [logS-1:0] k;
    assign k = hPos[lat + half];

    if (size == 4) begin : gen_expMinusJ
        assign expRE = k[0] ? bIM : bRE;
        assign expIM = k[0] ? -bRE : bIM;
    end else begin : gen_expTwiddle
        assign expRE = bRE;
        assign expIM = bIM ^ 16'(3'(32'(k) * (16 / size)));
    end

    logic [logS-1:0] lastPos;
    assign lastPos = logS'(size - 1);

`ifndef GAP
    always_comb begin
        if(reset && pos != '0) assume(valid);
    end

    always_comb begin
        if(pastValid) begin
            assert(validOut == (firstOut || secondOut));
            if(firstOut) assert(dataOutRE == aRE && dataOutIM == aIM);
            if(secondOut) assert(dataOutRE == expRE && dataOutIM == expIM);
            if(outPos != '0) assert(validOut);
            assert(!(firstOut && secondOut));
            assert(counterProbe == pos);
            assert(pos == ((hValid[1] && hPos[1] != lastPos) ? hPos[1] + 1'b1 : '0));
            assert(outPos == ((hValid[lat + 1] && hPos[lat + 1] != lastPos) ? hPos[lat + 1] + 1'b1 : '0));
            for (int d = 2; d <= depth; d++) begin
                if(hValid[d] && hPos[d] != lastPos) assert(hValid[d-1] && hPos[d-1] == hPos[d] + 1'b1);
            end
        end
    end

    logic [logS-1:0] bfuIdx;
    assign bfuIdx = hPos[half + 1] - logS'(half) + 1'b1;
    logic bfuMid;
    assign bfuMid = hValid[half + 1] && (32'(hPos[half + 1]) >= half);

    if (size == 4) begin : gen_evOddInv
        always_comb if(pastValid) assert(evOddProbe == (bfuMid && bfuIdx[0]));
    end else begin : gen_twiddleInv
        always_comb if(pastValid) assert(twiddleProbe == (bfuMid ? 3'(32'(bfuIdx) * (16 / size)) : 3'd0));
    end

    logic [3:0] groupsOut;
    always_ff @(posedge clk) begin
        if(!reset) groupsOut <= '0;
        else if(validOut && outPos == lastPos && groupsOut != 4'hf) groupsOut <= groupsOut + 1'b1;
    end

    logic sawGap;
    always_ff @(posedge clk) begin
        if(!reset) sawGap <= 1'b0;
        else if(groupsOut != '0 && !valid && pos == '0) sawGap <= 1'b1;
    end

    always_comb begin
        if(pastValid) begin
            cover(validOut && outPos == lastPos);
            cover(groupsOut == 4'd2 && sawGap);
            cover(groupsOut == 4'd4);
            cover(secondOut && 32'(k) == half - 1 && bRE != 16'sd0 && bIM != 16'sd0);
            if (size == 4) cover(secondOut && k[0] && bRE == -16'sd32768);
        end
    end
`else
    always_comb if(pastValid) assume(reset);

    logic [logS:0] nIn, nOut;
    logic [size-1:0][15:0] xRE, xIM, yRE, yIM;
    always_ff @(posedge clk) begin
        if(!reset) begin
            nIn <= '0;
            nOut <= '0;
        end else begin
            if(valid && 32'(nIn) < size) begin
                xRE[logS'(nIn)] <= dataInRE;
                xIM[logS'(nIn)] <= dataInIM;
                nIn <= nIn + 1'b1;
            end
            if(validOut && 32'(nOut) < size) begin
                yRE[logS'(nOut)] <= dataOutRE;
                yIM[logS'(nOut)] <= dataOutIM;
                nOut <= nOut + 1'b1;
            end
        end
    end

    logic [size-1:0][15:0] refRE, refIM;
    always_comb begin
        for (int j = 0; j < half; j++) begin
            logic signed [16:0] sRE, sIM, dRE, dIM;
            logic signed [15:0] gRE, gIM;
            sRE = 17'($signed(xRE[j])) + 17'($signed(xRE[j + half]));
            sIM = 17'($signed(xIM[j])) + 17'($signed(xIM[j + half]));
            dRE = 17'($signed(xRE[j])) - 17'($signed(xRE[j + half]));
            dIM = 17'($signed(xIM[j])) - 17'($signed(xIM[j + half]));
            gRE = 16'(dRE >>> 1);
            gIM = 16'(dIM >>> 1);
            refRE[j] = 16'(sRE >>> 1);
            refIM[j] = 16'(sIM >>> 1);
            if (size == 4) begin
                refRE[j + half] = j[0] ? gIM : gRE;
                refIM[j + half] = j[0] ? -gRE : gIM;
            end else begin
                refRE[j + half] = gRE;
                refIM[j + half] = gIM ^ 16'(3'(j * (16 / size)));
            end
        end
    end

    always_comb begin
        if(pastValid && 32'(nIn) == size && 32'(nOut) == size) begin
            cover(yRE != refRE || yIM != refIM);
            cover(yRE == refRE && yIM == refIM);
        end
    end
`endif
endmodule
