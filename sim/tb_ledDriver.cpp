#include <algorithm>
#include <bitset>
#include <deque>
#include <iostream>
#include <vector>
#include "verilatorTB.h"
#include <verilated.h>
#include <verilated_vcd_c.h>
#include <VledDriver.h>

bool tb_called = false;
int decayDiv = 40;
int floorLevel = 3;

std::vector<uint8_t> magStim = {
    0x00, 0x80, 0x40, 0x20, 0x10, 0x08, 0x04, 0x02,
    0x01, 0xFF, 0x7E, 0x3C, 0x00, 0x09, 0x05, 0x33
};

std::vector<uint8_t> magStim2 = {
    0x00, 0x08, 0x40, 0x03, 0x01, 0x30, 0x02, 0x01,
    0x00, 0xFF, 0x05, 0x3C, 0x00, 0x01, 0x20, 0x01
};

std::vector<int> reset, valid;
std::vector<uint8_t> stim;
uint16_t main_cycles = 0;
int frameCycles = 64;   //8 display positions at the readDivCount of 8 the Makefile sets
int checkStart = 2 + frameCycles;
int frame2Start = checkStart + frameCycles + 20;

void formatCtrl(){
    for(int i = 0; i < 2; i++){
        reset.push_back(0);
        valid.push_back(0);
    }
    for(size_t i = 0; i < magStim.size(); i++){
        reset.push_back(1);
        valid.push_back(1);
    }
    while((int)reset.size() < frame2Start){
        reset.push_back(1);
        valid.push_back(0);
    }
    for(size_t i = 0; i < magStim2.size(); i++){
        reset.push_back(1);
        valid.push_back(1);
    }
    while((int)reset.size() < frame2Start + 3500){
        reset.push_back(1);
        valid.push_back(0);
    }
    main_cycles = reset.size();
};

class LDTxIn{
    public:
        uint8_t magIn;
        bool validI, reset;
        int tick;
};

class LDTxOut{
    public:
        uint8_t colOut, rowOut;
        int tick;
};

int ledsOf(int level){
    return level <= floorLevel ? 0 : std::min(8, (level - floorLevel + 1) / 2);
}

uint8_t model(uint8_t mag){
    return (uint8_t)(0xFF >> (8 - ledsOf(mag)));
}


std::deque<LDTxIn*> TxLDGen(){
    std::deque<LDTxIn*> seq;
    int dataIndx = 0;
    for(int i = 0; i < main_cycles; i++){
        LDTxIn *tx = new LDTxIn();
        if(valid[i]){
            tx->magIn = dataIndx < (int)magStim.size() ? magStim[dataIndx] : magStim2[dataIndx - magStim.size()];
            dataIndx++;
        } else {
            tx->magIn = 0x00;
        }
        tx->validI = valid[i];
        tx->reset = reset[i];
        tx->tick = i;
        seq.push_back(tx);
    }
    return seq;
};

class LDDrive{
    private:
        VledDriver *dut;
    public:
        LDDrive(VledDriver *dut){
            this->dut = dut;
        }
        void drive(LDTxIn *tx){
            dut->magIn = tx->magIn;
            dut->validI = tx->validI;
            dut->reset = tx->reset;
            dut->floorLevel = floorLevel;
            delete tx;
        }
};


std::string bin(uint8_t v){
    return std::bitset<8>(v).to_string();
}

std::vector<int> bitRevIndex = {8, 4, 12, 2, 10, 6, 14, 1}; //just index 1 to 8 of a 4 bit number

class LDScb{
    private:
        std::vector<uint8_t> mags;
    public:
        int check_index = 0;

        void writeIn(LDTxIn *tx){
            if(tx->validI && tx->reset && mags.size() < magStim.size()) mags.push_back(tx->magIn);
            delete tx;
        }

        void writeOut(LDTxOut *tx){
            if(check_index >= (int)bitRevIndex.size()){
                delete tx;
                return;
            }
            if(mags.size() != magStim.size()){
                std::cout << "captured " << mags.size() << " of " << magStim.size() << " writes *ERROR*" << std::endl;
                error_count++;
                delete tx;
                return;
            }
            uint8_t expRow = (uint8_t)(1 << check_index);
            uint8_t expCol = 0;
            for(size_t c = 0; c < bitRevIndex.size(); c++){
                if(model(mags[bitRevIndex[c]]) & expRow) expCol |= 1 << c;
            }

            if(tx->colOut != expCol || tx->rowOut != expRow){
                std::cout << "Row " << check_index << " failed at tick " << tx->tick << std::endl;
                std::cout << "colOut DUT: " << bin(tx->colOut) << "  colOut TB: " << bin(expCol) << std::endl;
                std::cout << "rowOut DUT: " << bin(tx->rowOut) << "  rowOut TB: " << bin(expRow) << std::endl;
                error_count++;
            } else {
                std::cout << "Row " << check_index << " success" << std::endl;
                std::cout << "colOut: " << bin(tx->colOut) << "  rowOut: " << bin(tx->rowOut) << std::endl;
            }
            check_index++;
            delete tx;
        }
};


class LDDynModel{
    private:
        int target[8] = {}, shown[8] = {};
        int peak[8] = {};
        int sampleIndex = 0, clocks = 0, lastChange = 0, rowsChecked = 0, decayStepsSeen = 0, bigStepsSeen = 0;
        int led(int c){ return ledsOf(shown[c]); }
    public:
        void step(LDTxIn *tx){
            int t = tx->tick;
            if(!tx->reset){ *this = LDDynModel(); return; }
            int prevShown[8];
            std::copy(shown, shown + 8, prevShown);
            bool decayTick = clocks % decayDiv == decayDiv - 1;
            clocks++;
            bool frameEnd = false;
            if(tx->validI){
                int slot = sampleIndex;
                sampleIndex = (sampleIndex + 1) % (int)magStim.size();
                frameEnd = slot == (int)magStim.size() - 1;
                for(size_t c = 0; c < bitRevIndex.size(); c++){
                    if(slot == bitRevIndex[c]) peak[c] = std::max(peak[c], (int)tx->magIn);
                }
            }
            for(int c = 0; c < 8; c++){
                int newShown = shown[c];
                if(decayTick && shown[c] > target[c]) newShown = std::max(target[c], shown[c] - 1 - shown[c]/4);
                if(frameEnd){
                    target[c] = peak[c];
                    newShown = std::max(shown[c], target[c]);
                }
                if(newShown < shown[c]) decayStepsSeen++;
                if(newShown < shown[c] - 1) bigStepsSeen++;
                shown[c] = newShown;
            }
            if(frameEnd) std::fill(peak, peak + 8, 0);
            if(!std::equal(shown, shown + 8, prevShown)) lastChange = t;
        }

        void checkRow(LDTxOut *tx){
            if(tx->tick - lastChange <= 3) return;
            int r = 0;
            while(!(tx->rowOut >> r & 1)) r++;
            uint8_t expCol = 0;
            for(int c = 0; c < 8; c++){
                if(led(c) > r) expCol |= 1 << c;
            }
            rowsChecked++;
            if(tx->colOut != expCol){
                std::cout << "Dynamic row " << r << " failed at tick " << tx->tick << std::endl;
                std::cout << "colOut DUT: " << bin(tx->colOut) << "  colOut TB: " << bin(expCol) << std::endl;
                error_count++;
            }
        }

        void report(){
            std::cout << "dynamic rows checked " << rowsChecked << ", decay steps " << decayStepsSeen << ", multi-level steps " << bigStepsSeen << std::endl;
            if(rowsChecked < 200 || decayStepsSeen == 0 || bigStepsSeen == 0){
                std::cout << "dynamic check did not exercise the level-dependent decay *ERROR*" << std::endl;
                error_count++;
            }
        }
};

class LDmonIn{
    private:
        VledDriver *dut;
        LDScb *scb;
        LDDynModel *model;
        int tick_count = 0;
    public:
        LDmonIn(VledDriver *dut, LDScb *scb, LDDynModel *model){
            this->dut = dut;
            this->scb = scb;
            this->model = model;
        }
        void monitor(){
            LDTxIn *tx = new LDTxIn();
            tx->magIn = dut->magIn;
            tx->validI = dut->validI;
            tx->reset = dut->reset;
            tx->tick = tick_count++;
            model->step(tx);
            scb->writeIn(tx);
        }
};

class LDmonOut{
    private:
        VledDriver *dut;
        LDScb *scb;
        LDDynModel *model;
        int tick_count = 0;
        uint8_t prevRow = 0;
    public:
        LDmonOut(VledDriver *dut, LDScb *scb, LDDynModel *model){
            this->dut = dut;
            this->scb = scb;
            this->model = model;
        }
        void monitor(){
            int t = tick_count++;
            if(dut->rowOut != 0 && dut->rowOut != prevRow && t >= checkStart){
                LDTxOut *tx = new LDTxOut();
                tb_called = true;
                tx->colOut = dut->colOut;
                tx->rowOut = dut->rowOut;
                tx->tick = t;
                if(t >= frame2Start) model->checkRow(tx);
                scb->writeOut(tx);
            }
            prevRow = dut->rowOut;
        }
};

int main(int argc, char** argv){
    VledDriver *tb = new VledDriver;
    VerilatedVcdC *tfp = new VerilatedVcdC;
    setup(tb, tfp, argc, argv, "waveform_ledDriver.vcd");
    formatCtrl();
    LDTxIn *tx;
    std::deque<LDTxIn*> in = TxLDGen();
    LDDrive *drv = new LDDrive(tb);
    LDScb *scb = new LDScb();

    LDDynModel *model = new LDDynModel();
    LDmonIn *monIn = new LDmonIn(tb, scb, model);
    LDmonOut *monOut = new LDmonOut(tb, scb, model);

    for(int i = 0; i < main_cycles; i++){
        if(in.empty()){ std::cout << "Error inputs Empty" << std::endl; exit(1);}
        tx = in.front();
        in.pop_front();
        drv->drive(tx);
        tick(tb,tfp);
        monIn->monitor();
        monOut->monitor();
    }
    if(!tb_called) std::cout << "rowOut never asserted *ERROR*" << std::endl;
    if(scb->check_index != (int)bitRevIndex.size()){
        std::cout << "checked " << scb->check_index << " of " << bitRevIndex.size() << " rows *ERROR*" << std::endl;
        error_count++;
    }
    model->report();
    delete model;
    delete monIn;
    delete monOut;
    delete scb;
    delete drv;
    return finish(tb,tfp);
};
