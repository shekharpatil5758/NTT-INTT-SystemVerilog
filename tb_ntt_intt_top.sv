`timescale 1ns/1ps

interface ntt_if(input logic clk);
    logic rst_n, start, in_valid;
    logic [4:0] in_data;
    logic busy, out_valid;
    logic [4:0] out_data;
    logic done;

    modport DUT(input clk,rst_n,start,in_valid,in_data,
                output busy,out_valid,out_data,done);
    modport TB(input clk,busy,out_valid,out_data,done,
               output rst_n,start,in_valid,in_data);

    property p_reset_behavior;
        @(posedge clk) !rst_n |-> (!busy && !out_valid && !done && out_data==0);
    endproperty
    a_reset_behavior: assert property(p_reset_behavior)
        else $error("Reset outputs are not at their reset values");

    property p_no_start_when_busy;
        @(posedge clk) disable iff(!rst_n) start |-> !busy;
    endproperty
    a_no_start_when_busy: assert property(p_no_start_when_busy)
        else $error("start asserted while busy");

    property p_data_valid_duration;
        @(posedge clk) disable iff(!rst_n)
        $rose(in_valid) |-> in_valid[*8] ##1 !in_valid;
    endproperty
    a_data_valid_duration: assert property(p_data_valid_duration)
        else $error("in_valid burst was not exactly eight cycles");

    property p_output_range;
        @(posedge clk) disable iff(!rst_n)
        out_valid |-> (out_data<=5'd16);
    endproperty
    a_output_range: assert property(p_output_range)
        else $error("Output is outside Z17");
endinterface

class ntt_transaction;
    rand bit [4:0] payload[0:7];
    constraint c_range { foreach(payload[i]) payload[i] inside {[0:16]}; }
endclass

class ntt_generator;
    mailbox #(ntt_transaction) gen2drv;
    event drv_done;
    int count;
    function new(mailbox #(ntt_transaction) m,event e);
        gen2drv=m; drv_done=e;
    endfunction
    task run(int num_tests);
        count=num_tests;
        for(int t=0;t<num_tests;t++) begin
            ntt_transaction tr=new();
            if(!tr.randomize()) $fatal("Randomization failed");
            case(t)
                0: foreach(tr.payload[i]) tr.payload[i]=0;
                1: foreach(tr.payload[i]) tr.payload[i]=1;
                2: foreach(tr.payload[i]) tr.payload[i]=i+1;
                3: foreach(tr.payload[i]) tr.payload[i]=(i%2)?16:0;
                4: begin foreach(tr.payload[i]) tr.payload[i]=0; tr.payload[0]=1; end
                default: ;
            endcase
            $display("[GEN] Test %0d: %p",t+1,tr.payload);
            gen2drv.put(tr);
            @drv_done;
        end
    endtask
endclass

class ntt_driver;
    virtual ntt_if vif;
    mailbox #(ntt_transaction) gen2drv;
    event drv_done;
    function new(virtual ntt_if v,mailbox #(ntt_transaction) m,event e);
        vif=v; gen2drv=m; drv_done=e;
    endfunction
    task reset();
        vif.rst_n<=0; vif.start<=0; vif.in_valid<=0; vif.in_data<=0;
        repeat(3) @(posedge vif.clk);
        @(negedge vif.clk); vif.rst_n<=1;
    endtask
    task run();
        forever begin
            ntt_transaction tr;
            gen2drv.get(tr);
            wait(vif.busy==0);
            @(negedge vif.clk); vif.start<=1;
            @(negedge vif.clk); vif.start<=0;
            for(int i=0;i<8;i++) begin
                vif.in_valid<=1; vif.in_data<=tr.payload[i];
                @(negedge vif.clk);
            end
            vif.in_valid<=0; vif.in_data<=0;
            ->drv_done;
        end
    endtask
endclass

class ntt_monitor;
    virtual ntt_if vif;
    mailbox #(ntt_transaction) mon2scb;
    function new(virtual ntt_if v,mailbox #(ntt_transaction) m);
        vif=v; mon2scb=m;
    endfunction
    task run();
        forever begin
            ntt_transaction tr=new();
            @(posedge vif.clk iff(vif.start));
            for(int i=0;i<8;i++) begin
                @(posedge vif.clk iff(vif.in_valid));
                tr.payload[i]=vif.in_data;
            end
            mon2scb.put(tr);
        end
    endtask
endclass

class ntt_scoreboard;
    virtual ntt_if vif;
    mailbox #(ntt_transaction) mon2scb;
    int pass_count=0,fail_count=0,test_count=0;
    function new(virtual ntt_if v,mailbox #(ntt_transaction) m);
        vif=v; mon2scb=m;
    endfunction
    task run();
        forever begin
            ntt_transaction tr;
            mon2scb.get(tr);
            test_count++;
            // NTT followed by its inverse and multiplication by 8^-1 mod 17
            // must reconstruct the original eight coefficients.
            for(int i=0;i<8;i++) begin
                @(negedge vif.clk iff(vif.out_valid));
                if(vif.out_data===tr.payload[i]) begin
                    pass_count++;
                    $display("[SCB] PASS test=%0d sample=%0d expected=%0d actual=%0d",
                             test_count,i,tr.payload[i],vif.out_data);
                end else begin
                    fail_count++;
                    $error("[SCB] FAIL test=%0d sample=%0d expected=%0d actual=%0d",
                           test_count,i,tr.payload[i],vif.out_data);
                end
            end
        end
    endtask
endclass

class ntt_env;
    virtual ntt_if vif;
    mailbox #(ntt_transaction) gen2drv,mon2scb;
    event drv_done;
    ntt_generator gen;
    ntt_driver drv;
    ntt_monitor mon;
    ntt_scoreboard scb;

    covergroup cg_ntt_intt @(posedge vif.clk);
        option.per_instance=1;
        cp_input: coverpoint vif.in_data iff(vif.in_valid) {
            bins zero={0}; bins maximum={16}; bins middle[]={[1:15]};
            illegal_bins out_of_range={[17:31]};
        }
        cp_output: coverpoint vif.out_data iff(vif.out_valid) {
            bins zero={0}; bins maximum={16}; bins middle[]={[1:15]};
        }
    endgroup

    function new(virtual ntt_if v);
        vif=v; gen2drv=new(); mon2scb=new();
        gen=new(gen2drv,drv_done); drv=new(vif,gen2drv,drv_done);
        mon=new(vif,mon2scb); scb=new(vif,mon2scb);
        cg_ntt_intt=new();
    endfunction

    task test(int n);
        drv.reset();
        fork
            gen.run(n);
            drv.run();
            mon.run();
            scb.run();
        join_none
        wait((scb.pass_count+scb.fail_count)==(n*8));
        repeat(2) @(posedge vif.clk);
        $display("\n========== FINAL SUMMARY ==========");
        $display("Transactions: %0d",scb.test_count);
        $display("Samples passed: %0d",scb.pass_count);
        $display("Samples failed: %0d",scb.fail_count);
        $display("===================================");
        if(scb.fail_count!=0) $fatal("Testbench FAILED");
    endtask
endclass

module tb_ntt_intt_top;
    logic clk=0;
    always #5 clk=~clk;
    ntt_if intf(clk);

    ntt_top #(.WIDTH(5),.MODULUS(17)) dut (
        .clk(intf.clk),.rst_n(intf.rst_n),.start(intf.start),
        .in_valid(intf.in_valid),.in_data(intf.in_data),
        .busy(intf.busy),.out_valid(intf.out_valid),
        .out_data(intf.out_data),.done(intf.done)
    );

    ntt_env env;
    initial begin
        env=new(intf);
        $display("Starting 8-point NTT/INTT layered testbench");
        env.test(20); // 5 directed + 15 constrained-random tests
        $display("TESTBENCH COMPLETED");
        $finish;
    end
    initial begin
        #200000;
        $fatal("Simulation timeout");
    end
endmodule
