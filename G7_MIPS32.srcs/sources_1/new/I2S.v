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

    // Sample input
    input  wire [31:0] i_sample,      // Left [31:16], right [15:0]
    input  wire        i_sample_valid, // Submit when o_sample_ready is high

    // Sample handshake
    output wire        o_sample_ready, // A frame can be queued

    // I2S serial interface
    output reg         o_bck,
    output reg         o_lrck,        // 0 = left, 1 = right
    output reg         o_din
);

  
endmodule
