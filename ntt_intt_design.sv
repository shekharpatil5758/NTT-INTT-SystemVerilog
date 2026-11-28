`timescale 1ns/1ps

// 8-point NTT -> INTT -> multiplication by 8^-1 (mod 17).
// Fixed configuration: N=8, WIDTH=5, MODULUS=17.

module ntt_top #(parameter WIDTH=5, MODULUS=17) (
    input wire clk, rst_n, start, in_valid,
    input wire [WIDTH-1:0] in_data,
    output wire busy, out_valid,
    output wire [WIDTH-1:0] out_data,
    output wire done
);
    ntt_intt_core #(.WIDTH(WIDTH), .MODULUS(MODULUS)) u_core (.*);
endmodule

module ntt_intt_core #(parameter WIDTH=5, MODULUS=17) (
    input wire clk, rst_n, start, in_valid,
    input wire [WIDTH-1:0] in_data,
    output reg busy, out_valid,
    output reg [WIDTH-1:0] out_data,
    output reg done
);
    localparam IDLE=3'd0, LOAD=3'd1, COMPUTE_NTT=3'd2,
               COMPUTE_INTT=3'd3, SCALE=3'd4, OUTPUT=3'd5;

    reg [2:0] state, load_count, output_count;
    reg [1:0] stage_count, butterfly_count;
    reg [WIDTH-1:0] coeff_mem [0:7];
    reg [2:0] addr_a, addr_b;
    wire [WIDTH-1:0] coeff_a=coeff_mem[addr_a];
    wire [WIDTH-1:0] coeff_b=coeff_mem[addr_b];
    wire [WIDTH-1:0] twiddle, ntt_y0, ntt_y1, intt_y0, intt_y1, scale_data;
    wire inverse_mode = (state == COMPUTE_INTT);
    integer i;

    ntt_twiddle_rom #(.WIDTH(WIDTH)) u_rom (
        .inverse(inverse_mode), .stage(stage_count),
        .butterfly_index(butterfly_count), .twiddle(twiddle)
    );
    ntt_butterfly #(.WIDTH(WIDTH),.MODULUS(MODULUS)) u_ntt (
        .a(coeff_a), .b(coeff_b), .twiddle(twiddle), .y0(ntt_y0), .y1(ntt_y1)
    );
    intt_butterfly #(.WIDTH(WIDTH),.MODULUS(MODULUS)) u_intt (
        .a(coeff_a), .b(coeff_b), .inv_twiddle(twiddle), .y0(intt_y0), .y1(intt_y1)
    );
    mod_mult #(.WIDTH(WIDTH),.MODULUS(MODULUS)) u_scale (
        .a(coeff_mem[output_count]), .b(5'd15), .result(scale_data)
    );

    // Address schedule: three stages, four butterflies per stage.
    always_comb begin
        addr_a=0; addr_b=0;
        if (state==COMPUTE_NTT) begin
            case ({stage_count,butterfly_count})
                4'b0000:{addr_a,addr_b}={3'd0,3'd1};
                4'b0001:{addr_a,addr_b}={3'd2,3'd3};
                4'b0010:{addr_a,addr_b}={3'd4,3'd5};
                4'b0011:{addr_a,addr_b}={3'd6,3'd7};
                4'b0100:{addr_a,addr_b}={3'd0,3'd2};
                4'b0101:{addr_a,addr_b}={3'd1,3'd3};
                4'b0110:{addr_a,addr_b}={3'd4,3'd6};
                4'b0111:{addr_a,addr_b}={3'd5,3'd7};
                4'b1000:{addr_a,addr_b}={3'd0,3'd4};
                4'b1001:{addr_a,addr_b}={3'd1,3'd5};
                4'b1010:{addr_a,addr_b}={3'd2,3'd6};
                4'b1011:{addr_a,addr_b}={3'd3,3'd7};
                default: begin addr_a=0; addr_b=0; end
            endcase
        end else if (state==COMPUTE_INTT) begin
            case ({stage_count,butterfly_count})
                4'b0000:{addr_a,addr_b}={3'd0,3'd4};
                4'b0001:{addr_a,addr_b}={3'd1,3'd5};
                4'b0010:{addr_a,addr_b}={3'd2,3'd6};
                4'b0011:{addr_a,addr_b}={3'd3,3'd7};
                4'b0100:{addr_a,addr_b}={3'd0,3'd2};
                4'b0101:{addr_a,addr_b}={3'd1,3'd3};
                4'b0110:{addr_a,addr_b}={3'd4,3'd6};
                4'b0111:{addr_a,addr_b}={3'd5,3'd7};
                4'b1000:{addr_a,addr_b}={3'd0,3'd1};
                4'b1001:{addr_a,addr_b}={3'd2,3'd3};
                4'b1010:{addr_a,addr_b}={3'd4,3'd5};
                4'b1011:{addr_a,addr_b}={3'd6,3'd7};
                default: begin addr_a=0; addr_b=0; end
            endcase
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state<=IDLE; load_count<=0; stage_count<=0;
            butterfly_count<=0; output_count<=0;
            busy<=0; out_valid<=0; out_data<=0; done<=0;
            for (i=0;i<8;i=i+1) coeff_mem[i]<=0;
        end else begin
            out_valid<=0; done<=0;
            case (state)
                IDLE: begin
                    busy<=0;
                    if (start) begin
                        busy<=1; load_count<=0; state<=LOAD;
                    end
                end
                LOAD: if (in_valid) begin
                    coeff_mem[load_count]<=in_data;
                    if (load_count==7) begin
                        stage_count<=0; butterfly_count<=0; state<=COMPUTE_NTT;
                    end else load_count<=load_count+1'b1;
                end
                COMPUTE_NTT: begin
                    coeff_mem[addr_a]<=ntt_y0; coeff_mem[addr_b]<=ntt_y1;
                    if (butterfly_count==3) begin
                        butterfly_count<=0;
                        if (stage_count==2) begin
                            stage_count<=0; state<=COMPUTE_INTT;
                        end else stage_count<=stage_count+1'b1;
                    end else butterfly_count<=butterfly_count+1'b1;
                end
                COMPUTE_INTT: begin
                    coeff_mem[addr_a]<=intt_y0; coeff_mem[addr_b]<=intt_y1;
                    if (butterfly_count==3) begin
                        butterfly_count<=0;
                        if (stage_count==2) begin
                            output_count<=0; state<=SCALE;
                        end else stage_count<=stage_count+1'b1;
                    end else butterfly_count<=butterfly_count+1'b1;
                end
                SCALE: begin
                    coeff_mem[output_count]<=scale_data;
                    if (output_count==7) begin output_count<=0; state<=OUTPUT; end
                    else output_count<=output_count+1'b1;
                end
                OUTPUT: begin
                    out_valid<=1; out_data<=coeff_mem[output_count];
                    if (output_count==7) begin
                        done<=1; busy<=0; output_count<=0; state<=IDLE;
                    end else output_count<=output_count+1'b1;
                end
                default: state<=IDLE;
            endcase
        end
    end
endmodule

module ntt_twiddle_rom #(parameter WIDTH=5) (
    input wire inverse, input wire [1:0] stage,
    input wire [1:0] butterfly_index, output reg [WIDTH-1:0] twiddle
);
    always_comb begin
        twiddle=1;
        if (!inverse) begin
            case ({stage,butterfly_index})
                4'b0000,4'b0001,4'b0010,4'b0011,
                4'b0100,4'b0110,4'b1000: twiddle=1;
                4'b0101,4'b0111: twiddle=13;
                4'b1001: twiddle=9;
                4'b1010: twiddle=13;
                4'b1011: twiddle=15;
                default: twiddle=1;
            endcase
        end else begin
            case ({stage,butterfly_index})
                4'b0000,4'b0100,4'b0110,4'b1000,
                4'b1001,4'b1010,4'b1011: twiddle=1;
                4'b0001: twiddle=2;
                4'b0010: twiddle=4;
                4'b0011: twiddle=8;
                4'b0101,4'b0111: twiddle=4;
                default: twiddle=1;
            endcase
        end
    end
endmodule

module ntt_butterfly #(parameter WIDTH=5, MODULUS=17) (
    input wire [WIDTH-1:0] a,b,twiddle,
    output wire [WIDTH-1:0] y0,y1
);
    wire [WIDTH-1:0] product;
    mod_mult #(.WIDTH(WIDTH),.MODULUS(MODULUS)) m(.a(b),.b(twiddle),.result(product));
    mod_add  #(.WIDTH(WIDTH),.MODULUS(MODULUS)) ad(.a(a),.b(product),.result(y0));
    mod_sub  #(.WIDTH(WIDTH),.MODULUS(MODULUS)) su(.a(a),.b(product),.result(y1));
endmodule

module intt_butterfly #(parameter WIDTH=5, MODULUS=17) (
    input wire [WIDTH-1:0] a,b,inv_twiddle,
    output wire [WIDTH-1:0] y0,y1
);
    wire [WIDTH-1:0] difference;
    mod_add  #(.WIDTH(WIDTH),.MODULUS(MODULUS)) ad(.a(a),.b(b),.result(y0));
    mod_sub  #(.WIDTH(WIDTH),.MODULUS(MODULUS)) su(.a(a),.b(b),.result(difference));
    mod_mult #(.WIDTH(WIDTH),.MODULUS(MODULUS)) m(.a(difference),.b(inv_twiddle),.result(y1));
endmodule

module mod_add #(parameter WIDTH=5, MODULUS=17) (
    input wire [WIDTH-1:0] a,b, output reg [WIDTH-1:0] result
);
    reg [WIDTH:0] sum_ext;
    always_comb begin
        sum_ext={1'b0,a}+{1'b0,b};
        result=(sum_ext>=MODULUS) ? sum_ext-MODULUS : sum_ext[WIDTH-1:0];
    end
endmodule

module mod_sub #(parameter WIDTH=5, MODULUS=17) (
    input wire [WIDTH-1:0] a,b, output wire [WIDTH-1:0] result
);
    assign result=(a>=b) ? (a-b) : (a+MODULUS-b);
endmodule

module mod_mult #(parameter WIDTH=5, MODULUS=17) (
    input wire [WIDTH-1:0] a,b, output wire [WIDTH-1:0] result
);
    wire [(2*WIDTH)-1:0] product;
    assign product=a*b;
    assign result=product%MODULUS;
endmodule
