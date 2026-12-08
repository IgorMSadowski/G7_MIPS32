`timescale 1ns / 1ps

// Exercise the interrupt controller directly. The testbench supplies the CPU's ACK and return.
module tb_irq_soc;
    reg clk = 1'b0;
    reg rst = 1'b1;
    reg [3:0] events = 4'b0000;
    reg irq_ack = 1'b0;
    reg irq_return = 1'b0;
    reg [31:0] return_pc = 32'h0000003C;
    reg [31:0] nesting_context = "    ";
    reg [31:0] stack_return_pc = 32'b0;
    reg [31:0] k1 = 32'b0;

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
    
    task wait_clock();
        begin
            @(posedge clk);
            #1;
        end
    endtask

    initial begin
        // Reset clears the controller.
        wait_clock();
        test_irq(!irq_request && !dut.global_enable && dut.pending == 4'b0000, "reset clears request, global enable and pending");
        rst = 1'b0;

        // ENABLE at offset 0x00. Bit 4 enables delivery and bit 3 enables IRQ3.
        write_enable = 1'b1;
        write_data = 32'h00000018;
        wait_clock();
        write_enable = 1'b0;
        test_irq(dut.global_enable && dut.source_enable == 4'b1000,"ENABLE write enables IRQ3");

        // Send an IRQ3 event for one clock cycle.
        events = 4'b1000;
        wait_clock();
        events = 4'b0000;
        test_irq(dut.pending == 4'b1000 && irq_request && irq_vector == 32'h00000010,"IRQ3 becomes pending and requests vector 0x10");

        // Simulate the CPU accepting the request.
        irq_ack = 1'b1;
        wait_clock();
        irq_ack = 1'b0;
        test_irq(!irq_request && !dut.global_enable && dut.pending == 4'b0000,"ACK clears IRQ3 pending and masks IRQ delivery");

        // Simulate the ISR reading the return address supplied by the CPU.
        offset = 8'h08;
        read_enable = 1'b1;
        wait_clock();
        read_enable = 1'b0;
        test_irq(read_data == 32'h0000003C, "RETURN_PC read gives 0x3C");

        // Simulate the CPU completing the return from the ISR.
        irq_return = 1'b1;
        wait_clock();
        irq_return = 1'b0;
        test_irq(dut.global_enable && dut.source_enable == 4'b1000 && !irq_request,"return re-enables delivery and preserves the source mask");

        // Enable all four sources. IRQ3 was checked above.
        offset = 8'h00;
        write_enable = 1'b1;
        write_data = 32'h0000001F;
        wait_clock();
        write_enable = 1'b0;

        // A single pulse on IRQ0 selects the first vector.
        events = 4'b0001;
        wait_clock();
        events = 4'b0000;
        test_irq(irq_request && irq_vector == 32'h00000004, "IRQ0 requests vector 0x04");
        irq_ack = 1'b1;
        wait_clock();
        irq_ack = 1'b0;
        irq_return = 1'b1;
        wait_clock();
        irq_return = 1'b0;

        // A single pulse on IRQ1 selects the second vector.
        events = 4'b0010;
        wait_clock();
        events = 4'b0000;
        test_irq(irq_request && irq_vector == 32'h00000008, "IRQ1 requests vector 0x08");
        irq_ack = 1'b1;
        wait_clock();
        irq_ack = 1'b0;
        irq_return = 1'b1;
        wait_clock();
        irq_return = 1'b0;

        // A single pulse on IRQ2 selects the third vector.
        events = 4'b0100;
        wait_clock();
        events = 4'b0000;
        test_irq(irq_request && irq_vector == 32'h0000000C, "IRQ2 requests vector 0x0C");
        irq_ack = 1'b1;
        wait_clock();
        irq_ack = 1'b0;
        irq_return = 1'b1;
        wait_clock();
        irq_return = 1'b0;

        // IRQ1 wins when IRQ1 and IRQ3 arrive together. IRQ3 waits for return.
        events = 4'b1010;
        wait_clock();
        events = 4'b0000;
        test_irq(irq_request && irq_vector == 32'h00000008, "IRQ1 has priority over IRQ3");
        irq_ack = 1'b1;
        wait_clock();
        irq_ack = 1'b0;
        test_irq(dut.pending == 4'b1000 && !irq_request, "ACK leaves only IRQ3 pending and blocks delivery");
        irq_return = 1'b1;
        wait_clock();
        irq_return = 1'b0;
        test_irq(irq_request && irq_vector == 32'h00000010, "pending IRQ3 is delivered after return");
        irq_ack = 1'b1;
        wait_clock();
        irq_ack = 1'b0;
        irq_return = 1'b1;
        wait_clock();
        irq_return = 1'b0;

        // Leave global enable on but mask IRQ2. Its event must still be readable.
        offset = 8'h00;
        write_enable = 1'b1;
        write_data = 32'h0000001B;
        wait_clock();
        write_enable = 1'b0;
        events = 4'b0100;
        wait_clock();
        events = 4'b0000;
        test_irq(!irq_request, "a masked IRQ2 cannot request service");

        offset = 8'h04;
        read_enable = 1'b1;
        wait_clock();
        read_enable = 1'b0;
        test_irq(read_data == 32'h00000004, "PENDING records the masked IRQ2 event");

        offset = 8'h00;
        write_enable = 1'b1;
        write_data = 32'h00000004;
        wait_clock();
        write_enable = 1'b0;
        wait_clock();
        test_irq(!irq_request && dut.pending == 4'b0100, "global disable blocks the now enabled IRQ2");

        write_enable = 1'b1;
        write_data = 32'h00000014;
        wait_clock();
        write_enable = 1'b0;
        wait_clock();
        test_irq(irq_request && irq_vector == 32'h0000000C, "enabling delivery releases the pending IRQ2");

        // A second IRQ2 pulse arrives on the same rising edge as ACK.
        irq_ack = 1'b1;
        events = 4'b0100;
        wait_clock();
        irq_ack = 1'b0;
        events = 4'b0000;
        test_irq(dut.pending == 4'b0100 && !irq_request, "ACK preserves the new IRQ2 event");
        irq_return = 1'b1;
        wait_clock();
        irq_return = 1'b0;
        test_irq(irq_request && irq_vector == 32'h0000000C, "the second IRQ2 event is delivered after return");

        // The testbench models the CPU handshakes and the ISR's ENABLE writes.
        // nesting_context labels that simulated execution for the waveform.
        rst = 1'b1;
        wait_clock();
        rst = 1'b0;
        nesting_context = "MAIN";

        // Enable IRQ3 and IRQ1, then accept IRQ3 first.
        offset = 8'h00;
        write_enable = 1'b1;
        write_data = 32'h0000001A;
        wait_clock();
        write_enable = 1'b0;
        events = 4'b1000;
        wait_clock();
        events = 4'b0000;
        test_irq(irq_request && irq_vector == 32'h00000010, "nesting: IRQ3 enters first");
        irq_ack = 1'b1;
        wait_clock();
        irq_ack = 1'b0;
        return_pc = 32'h00000100;  // Model the CPU saving the resume address in main.
        nesting_context = "ISR3";
        test_irq(!dut.global_enable && dut.pending == 4'b0000, "nesting: IRQ3 ACK blocks delivery");

        // ISR3 reads RETURN_PC before it allows another interrupt.
        offset = 8'h08;
        read_enable = 1'b1;
        wait_clock();
        read_enable = 1'b0;
        test_irq(read_data == 32'h00000100, "nesting: ISR3 reads the resume address in main");
        stack_return_pc = read_data;  // ISR3 pushes the address before enabling IRQ1.

        // ISR3 keeps IRQ3 masked and re-enables delivery for IRQ1 only.
        offset = 8'h00;
        write_enable = 1'b1;
        write_data = 32'h00000012;
        wait_clock();
        write_enable = 1'b0;
        events = 4'b0010;
        wait_clock();
        events = 4'b0000;
        test_irq(irq_request && irq_vector == 32'h00000008 && !irq_return, "nesting: IRQ1 requests service before ISR3 returns");
        irq_ack = 1'b1;
        wait_clock();
        irq_ack = 1'b0;
        return_pc = 32'h00000180;  // Model the CPU saving the resume address in ISR3.
        nesting_context = "ISR1";
        test_irq(!dut.global_enable && dut.pending == 4'b0000, "nesting: IRQ1 ACK blocks delivery");

        offset = 8'h08;
        read_enable = 1'b1;
        wait_clock();
        read_enable = 1'b0;
        test_irq(read_data == 32'h00000180, "nesting: ISR1 reads the resume address in ISR3");
        k1 = read_data;  // ISR1 leaves interrupts masked and can return with JR $k1.

        // Return from ISR1. ISR3 resumes with only IRQ1 enabled.
        irq_return = 1'b1;
        wait_clock();
        irq_return = 1'b0;
        nesting_context = "ISR3";
        test_irq(dut.global_enable && dut.source_enable == 4'b0010 && !irq_request, "nesting: inner return keeps IRQ3 masked");
        test_irq(k1 == 32'h00000180 && stack_return_pc == 32'h00000100, "nesting: ISR1 returns to ISR3 and preserves its stacked PC");

        // Restore the original IRQ3 and IRQ1 mask with global delivery still off.
        offset = 8'h00;
        write_enable = 1'b1;
        write_data = 32'h0000000A;
        wait_clock();
        write_enable = 1'b0;
        test_irq(!dut.global_enable && dut.source_enable == 4'b1010, "nesting: ISR3 restores the source mask with delivery off");
        k1 = stack_return_pc;  // ISR3 pops the address that JR $k1 uses to return to MAIN.
        test_irq(k1 == 32'h00000100 && return_pc == 32'h00000180, "nesting: ISR3 restores its return target from the stack");
        irq_return = 1'b1;
        wait_clock();
        irq_return = 1'b0;
        nesting_context = "MAIN";
        test_irq(dut.global_enable && dut.source_enable == 4'b1010 && !irq_request, "nesting: outer return restores delivery");

        wait_clock();
        if (errors == 0)
            $display("PASS: %0d interrupt-controller checks", checks);
        else
            $display("FAIL: %0d errors out of %0d IRQ checks", errors, checks);
        $finish;
    end
endmodule
