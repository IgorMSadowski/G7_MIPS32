`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// University of Minho 
// Engineer: Igor Sadowski
// 
// Module Name: I2S Transmitter Module
// Description: I2S transmitter module for audio output. It takes 32-bit samples (left and right channels) and serializes them according to the I2S protocol.
//////////////////////////////////////////////////////////////////////////////////

module I2S #(
    // Clock and reset
    input  wire        i_clk,
    input  wire        i_rst,

    // I2S serial interface
    output reg         o_bck,
    output reg         o_lrck,        // 0 = left, 1 = right
    output reg         o_din
);

  
endmodule
