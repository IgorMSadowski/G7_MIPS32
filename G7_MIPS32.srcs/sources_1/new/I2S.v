`timescale 1ns / 1ps  // In simulation, #1 is 1 ns and the time resolution is 1 ps.
// University of Minho
// Engineer: Igor Sadowski
//
// I2S transmitter. Each 32-bit stereo frame carries the left sample in [31:16]
// and the right sample in [15:0]. Each channel is sent MSB first.

module I2S (
    input  wire        i_clk,     // SoC clock from the Clock Wizard, about 49.156 MHz.
    input  wire        i_rst,     // Active-high reset, checked on the rising SoC clock edge.

    input  wire [7:0]  i_offset,  // Byte offset within the I2S page at 0x10000300.
    input  wire        i_re,      // Read enable from the data bus.
    input  wire        i_we,      // Write enable from the data bus.
    input  wire [31:0] i_wdata,   // Stereo frame or control value written by the CPU.
    output reg  [31:0] o_rdata,   // Read reply held for the CPU's LW write-back.

    output reg         o_bck,     // Serial bit clock. One full period per bit.
    output reg         o_lrck,    // 0 announces left, 1 announces right, one bit ahead.
    output reg         o_din      // Serial data going to the DAC's DIN pin.
);

    reg        playback_enable;  // CONTROL bit 0 starts or stops playback.
    reg        sample_pending;   // 1 means the next frame is waiting in pending_sample.
    reg [31:0] pending_sample;    // Next frame, kept separate from the frame being sent.
    reg [31:0] shift_register;    // Current frame. Bit 31 is the next bit to send.
    reg [3:0]  bck_counter;       // Counts 0 to 15 for each half of a BCK period.
    reg [4:0]  bit_index;         // Counts transmitted positions: 0-15 left, 16-31 right.

    // Toggle BCK every 16 SoC clocks. A full BCK period takes 32 SoC clocks.
    wire bck_tick = bck_counter == 4'd15;
    // If BCK is high when it is time to toggle, this SoC edge will drive BCK low.
    wire falling_bck = playback_enable && bck_tick && o_bck;
    // The right channel's LSB is the last bit of the current frame.
    wire frame_boundary = falling_bck && (bit_index == 5'd31);
    // TX_DATA is at 0x10000300. The bus already selected the I2S page.
    wire write_sample = i_we && (i_offset == 8'h00);

    // CPU register access and the buffer for the next stereo frame.
    always @(posedge i_clk) begin
        if (i_rst) begin
            playback_enable <= 1'b0;  // Start with playback off.
            sample_pending <= 1'b0;   // The waiting buffer is empty.
            pending_sample <= 32'b0;  // Clear the stored sample.
            o_rdata <= 32'b0;         // Clear the previous read reply.
        end else begin
            // CONTROL at 0x10000308 uses only bit 0.
            if (i_we && (i_offset == 8'h08))
                playback_enable <= i_wdata[0];

            // Accept a write when the buffer is empty or the old frame is being taken.
            // Both always blocks read the old register values on the same edge.
            // The serializer can take the old sample while this block queues the new one.
            if (write_sample && (!sample_pending || frame_boundary)) begin
                pending_sample <= i_wdata;
                sample_pending <= 1'b1;  // Mark the new frame as waiting.
            end else if (frame_boundary) begin
                sample_pending <= 1'b0;  // The slot is free after the frame is taken.
            end

            // These registers return one status bit in bit 0 of a 32-bit CPU word.
            // With i_re low, o_rdata keeps its last reply for LW write-back.
            if (i_re) begin
                case (i_offset)
                    8'h04:   o_rdata <= {31'b0, !sample_pending};  // STATUS: ready when empty.
                    8'h08:   o_rdata <= {31'b0, playback_enable};  // CONTROL: playback state.
                    default: o_rdata <= 32'b0;                     // TX_DATA and unused offsets.
                endcase
            end
        end
    end

    // BCK and the serial outputs are all updated by the SoC clock.
    always @(posedge i_clk) begin
        if (i_rst || !playback_enable) begin
            bck_counter <= 4'd0;       // Restart the divider from zero.
            bit_index <= 5'd31;       // Start at the boundary so the first frame can load.
            shift_register <= 32'b0;  // The bit sent at that first boundary is zero.
            o_bck <= 1'b0;            // Hold the serial clock low while stopped.
            o_lrck <= 1'b1;           // The first falling BCK edge will announce left.
            o_din <= 1'b0;            // Hold the data line low while stopped.
        end else begin
            bck_counter <= bck_counter + 4'd1;  // Wraps from 15 to 0.
            if (bck_tick)
                o_bck <= ~o_bck;  // Invert BCK once per half-period.

            if (falling_bck) begin
                o_din <= shift_register[31];     // The DAC reads this bit on rising BCK.
                bit_index <= bit_index + 5'd1;   // Wraps from 31 to 0 for the next frame.

                // LRCK changes while the old channel's LSB is still being sent.
                // The next falling BCK edge sends the new channel's MSB.
                if (frame_boundary) begin
                    o_lrck <= 1'b0;  // Announce left while sending the old right LSB.
                    shift_register <= sample_pending ? pending_sample : 32'b0;  // Silence if empty.
                end else begin
                    shift_register <= {shift_register[30:0], 1'b0};  // Move the next bit to bit 31.
                    if (bit_index == 5'd15)
                        o_lrck <= 1'b1;  // Announce right while sending the left LSB.
                end
            end
        end
    end

endmodule
