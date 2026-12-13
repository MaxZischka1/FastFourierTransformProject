//Scans the 8 displayed FFT bins onto the 8x8 LED matrix as bar heights.
module ledDriver #(parameter readDivCount = 2048, parameter N = 16, parameter decayDiv = 131072, parameter peakDiv = 2097152, parameter peakHold = 8)(
    input logic clk,
    input logic reset,
    input logic [7:0] magIn,
    input logic validI, //output from BinMag
    output logic [7:0] colOut,
    output logic [7:0] rowOut
);

localparam int logN = $clog2(N);
logic [logN-1:0] writeCounter;

logic [logN-1:0] bin;
always_comb for(int i = 0; i < logN; i++) bin[i] = writeCounter[logN-1-i];

function automatic int lowEdge(input int column);
    if(N < 512) lowEdge = column*N/16 + 1;
    else case(column)
        0: lowEdge = N/256;
        1: lowEdge = N/128;
        2: lowEdge = N/64;
        3: lowEdge = N/32;
        4: lowEdge = N/16;
        5: lowEdge = N/8;
        6: lowEdge = N/4;
        7: lowEdge = N*45/128;
        default: lowEdge = N/2;
    endcase
endfunction

logic [3:0] column;
always_comb begin
    column = 4'd8;
    for(int c = 0; c < 8; c++) if(int'(bin) >= lowEdge(c) && int'(bin) < lowEdge(c + 1)) column = 4'(c);
end

function automatic logic [4:0] fineLevelOf(input logic [logN+13:0] energy);
    int fine;
    fineLevelOf = '0;
    for(int k = 0; k < $bits(energy); k++) begin
        fine = 2*k + (k > 0 ? int'(energy[k > 0 ? k - 1 : 0]) : 0) + 1;
        if(energy[k]) fineLevelOf = fine > 31 ? 5'd31 : 5'(fine);
    end
endfunction

logic [logN+13:0] energy [8];
logic [4:0] target [8];
logic [4:0] shown [8];
logic [3:0] led [8];
logic [3:0] peak [8];
logic [3:0] peakTimer [8];

localparam int decayWidth = $clog2(decayDiv);
logic [decayWidth-1:0] decayCounter;
logic decayTick;
assign decayTick = decayCounter == decayWidth'(decayDiv - 1);

localparam int peakWidth = $clog2(peakDiv);
logic [peakWidth-1:0] peakCounter;
logic peakTick;
assign peakTick = peakCounter == peakWidth'(peakDiv - 1);

always_comb for(int i = 0; i < 8; i++) led[i] = 4'((9'(shown[i]) + 9'd3) >> 2);

always_ff @(posedge clk) begin
    if(!reset) begin
        decayCounter <= '0;
        peakCounter <= '0;
    end
    else begin
        decayCounter <= decayTick ? '0 : decayCounter + 1'b1;
        peakCounter <= peakTick ? '0 : peakCounter + 1'b1;
    end
end

always_ff @(posedge clk) begin
    if(!reset) begin
        writeCounter <= '0;
        for(int i = 0; i < 8; i++) begin
            energy[i] <= '0;
            target[i] <= '0;
            shown[i] <= '0;
            peak[i] <= '0;
            peakTimer[i] <= '0;
        end
    end
    else begin
        for(int i = 0; i < 8; i++) begin
            if(decayTick && shown[i] > target[i]) shown[i] <= shown[i] - 1'b1;
            if(led[i] > peak[i]) begin
                peak[i] <= led[i];
                peakTimer[i] <= 4'(peakHold);
            end
            else if(peakTick) begin
                if(peakTimer[i] != '0) peakTimer[i] <= peakTimer[i] - 1'b1;
                else if(peak[i] > led[i]) peak[i] <= peak[i] - 1'b1;
            end
        end
        if(validI) begin
            writeCounter <= writeCounter + 1'b1;
            if(writeCounter == $bits(writeCounter)'(N - 1)) begin
                for(int i = 0; i < 8; i++) begin
                    target[i] <= fineLevelOf(energy[i]);
                    if(fineLevelOf(energy[i]) > shown[i]) shown[i] <= fineLevelOf(energy[i]);
                    energy[i] <= '0;
                end
            end
            else if(column != 4'd8) energy[column[2:0]] <= energy[column[2:0]] + $bits(energy[0])'(magIn * magIn);
        end
    end
end

localparam int divCountWidth = $clog2(readDivCount);
logic [divCountWidth-1 : 0] divCounter;
logic [2:0] readCounter;

always_ff @(posedge clk) begin
    if(!reset) begin
        divCounter <= '0;
        readCounter <= '0;
        colOut <= 8'd0;
        rowOut <= 8'd0;
    end
    else begin
        if(divCounter == divCountWidth'(readDivCount - 1)) begin
            divCounter <= '0;
            readCounter <= readCounter + 1'b1;
        end
        else divCounter <= divCounter + 1'b1;

        if(divCounter < divCountWidth'(readDivCount/16 + 1)) begin
            colOut <= 8'd0;
            rowOut <= 8'd0;
        end
        else begin
            for(int c = 0; c < 8; c++) colOut[c] <= led[c] > 4'(readCounter) || peak[c] == 4'(readCounter) + 4'd1; //driving grounding outputs through 3904 selecting which column.
            rowOut <= 8'd1 << readCounter;
        end
    end
end

endmodule
