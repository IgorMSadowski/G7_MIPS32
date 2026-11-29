`timescale 1ns / 1ps

// Exercise the interrupt controller directly. The testbench supplies the CPU's ACK and return.
module tb_irq_soc;
    reg clk = 1'b0;
    reg rst = 1'b1;
    reg [3:0] events = 4'b0000;
    reg irq_ack = 1'b0;
    reg irq_return = 1'b0;
    reg [31:0] return_pc = 32'h0000003C;

    reg [7:0] offset = 8'h00;
    reg read_enable = 1'b0;
    reg write_enable = 1'b0;
    reg [31:0] write_data = 32'b0;
    wire [31:0] read_data;

    wire irq_request;
    wire [31:0] irq_vector;

    integer checks = 0;
    integer errors = 0;

    // 50 MHz SoC clock.
    always #10 clk = ~clk;

    interrupt_controller dut (
        .i_clk(clk),
        .i_rst(rst),
        .i_events(events),
        .i_irq_ack(irq_ack),
        .i_irq_return(irq_return),
        .i_return_pc(return_pc),
        .i_offset(offset),
        .i_re(read_enable),
        .i_we(write_enable),
        .i_wdata(write_data),
        .o_irq_request(irq_request),
        .o_irq_vector(irq_vector),
        .o_rdata(read_data)
    );

    task test_irq(input condition, input [511:0] description);
        begin
            checks = checks + 1;
            if (condition !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL: %0s", description);
            end
        end
    endtask

    initial begin
        // Reset clears the controller.
        @(posedge clk);
        #1;
        test_irq(!irq_request && !dut.global_enable && dut.pending == 4'b0000,
                 "reset clears request, global enable and pending");
        rst = 1'b0;

        // ENABLE at offset 0x00. Bit 4 enables delivery and bit 3 enables IRQ3.
        write_enable = 1'b1;
        write_data = 32'h00000018;
        @(posedge clk);
        #1;
        write_enable = 1'b0;
        test_irq(dut.global_enable && dut.source_enable == 4'b1000,
                 "ENABLE write enables IRQ3");

        // Send an IRQ3 event for one clock cycle.
        events = 4'b1000;
        @(posedge clk);
        #1;
        events = 4'b0000;
        test_irq(dut.pending == 4'b1000 && irq_request && irq_vector == 32'h00000010,
                 "IRQ3 becomes pending and requests vector 0x10");

        // Simulate the CPU accepting the request.
        irq_ack = 1'b1;
        @(posedge clk);
        #1;
        irq_ack = 1'b0;
        test_irq(!irq_request && !dut.global_enable && dut.pending == 4'b0000,
                 "ACK clears IRQ3 pending and masks IRQ delivery");

        // Simulate the ISR reading the return address supplied by the CPU.
        offset = 8'h08;
        read_enable = 1'b1;
        @(posedge clk);
        #1;
        read_enable = 1'b0;
        test_irq(read_data == 32'h0000003C, "RETURN_PC read gives 0x3C");

        // Simulate the CPU completing the return from the ISR.
        irq_return = 1'b1;
        @(posedge clk);
        #1;
        irq_return = 1'b0;
        test_irq(dut.global_enable && dut.source_enable == 4'b1000 && !irq_request,
                 "return re-enables delivery and preserves the source mask");

        @(posedge clk);
        #1;
        if (errors == 0)
            $display("PASS: %0d interrupt-controller checks", checks);
        else
            $display("FAIL: %0d errors out of %0d IRQ checks", errors, checks);
        $finish;
    end
endmodule
