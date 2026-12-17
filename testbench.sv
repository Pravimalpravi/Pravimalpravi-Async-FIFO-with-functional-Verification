
`timescale 1ns/1ps

module async_fifo_tb;

    // =====================================================
    // CONFIGURATION
    // =====================================================

    localparam DATA_WIDTH = 8;
    localparam ADDR_WIDTH = 2;
    localparam DEPTH      = 1 << ADDR_WIDTH;
    localparam PTR_WIDTH  = ADDR_WIDTH + 1;

    // =====================================================
    // DUT SIGNALS
    // =====================================================

    logic wr_clk = 0;
    logic rd_clk = 1;
    logic rst_n  = 1;

    logic wr_en = 0;
    logic rd_en = 0;

    logic [DATA_WIDTH-1:0] wr_data = 0;
    logic [DATA_WIDTH-1:0] rd_data;

    logic full;
    logic empty;
    logic rd_valid;

    // =====================================================
    // REFERENCE MODEL
    // =====================================================

    logic [DATA_WIDTH-1:0] expected_q[$];

    int write_count    = 0;
    int read_count     = 0;
    int blocked_writes = 0;
    int blocked_reads  = 0;

    // =====================================================
    // CLOCK GENERATION
    // =====================================================

    always #5 wr_clk = ~wr_clk;
    always #7 rd_clk = ~rd_clk;

    // =====================================================
    // DUT INSTANTIATION
    // =====================================================

    async_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) dut (
        .wr_clk(wr_clk),
        .rd_clk(rd_clk),
        .rst_n(rst_n),

        .wr_en(wr_en),
        .wr_data(wr_data),
        .full(full),

        .rd_en(rd_en),
        .rd_data(rd_data),
        .empty(empty),
        .rd_valid(rd_valid)
    );

    // =====================================================
    // ASSERTION CHECKER
    // =====================================================

    fifo_assertions #(
        .PTR_WIDTH(PTR_WIDTH)
    ) checks (
        .wr_clk(wr_clk),
        .rd_clk(rd_clk),

        .wr_rst_n(dut.wr_rst_n),
        .rd_rst_n(dut.rd_rst_n),

        .wr_en(wr_en),
        .rd_en(rd_en),

        .full(full),
        .empty(empty),

        .wr_bin(dut.wr_bin),
        .rd_bin(dut.rd_bin),

        .wr_gray(dut.wr_gray),
        .rd_gray(dut.rd_gray),

        .rd_valid(rd_valid)
    );

    // =====================================================
    // FUNCTIONAL COVERAGE
    // =====================================================

    covergroup fifo_cg;

        cp_full: coverpoint full {
            bins not_full = {0};
            bins full     = {1};
        }

        cp_empty: coverpoint empty {
            bins not_empty = {0};
            bins empty     = {1};
        }

        cp_wr_en: coverpoint wr_en {
            bins write_request = {1};
            bins no_write      = {0};
        }

        cp_rd_en: coverpoint rd_en {
            bins read_request = {1};
            bins no_read      = {0};
        }

        status_cross: cross cp_full, cp_empty;

    endgroup

    fifo_cg coverage = new();

    // =====================================================
    // WRITE TASK
    // =====================================================

    task automatic write_fifo(
        input logic [DATA_WIDTH-1:0] data
    );

        logic [PTR_WIDTH-1:0] old_ptr;

        @(negedge wr_clk);

        if (full === 1'b1) begin

            blocked_writes++;
            coverage.sample();

            $display("[%0t] WRITE BLOCKED: FULL", $time);

        end
        else begin

            old_ptr = dut.wr_bin;

            wr_en   = 1'b1;
            wr_data = data;

            @(posedge wr_clk);

            expected_q.push_back(data);
            write_count++;

            #1;

            if (dut.wr_bin !==
                (old_ptr + PTR_WIDTH'(1)))
                $fatal(1, "WRITE POINTER ERROR");

            coverage.sample();

            $display("[%0t] WRITE SUCCESS: %h",
                     $time, data);

        end

        @(negedge wr_clk);
        wr_en = 1'b0;

    endtask

    // =====================================================
    // READ TASK + SCOREBOARD
    // =====================================================

    task automatic read_fifo;

        logic [DATA_WIDTH-1:0] expected_data;
        logic [PTR_WIDTH-1:0] old_ptr;

        @(negedge rd_clk);

        if (empty === 1'b1) begin

            blocked_reads++;
            coverage.sample();

            $display("[%0t] READ BLOCKED: EMPTY", $time);

        end
        else begin

            if (expected_q.size() == 0)
                $fatal(1, "SCOREBOARD ERROR: Queue empty");

            expected_data = expected_q[0];
            old_ptr = dut.rd_bin;

            rd_en = 1'b1;

            @(posedge rd_clk);
            #1;

            if (rd_valid !== 1'b1)
                $fatal(1, "ERROR: rd_valid not asserted");

            if (rd_data !== expected_data)
                $fatal(1,
                    "DATA MISMATCH: Expected=%h Actual=%h",
                    expected_data, rd_data);

            if (dut.rd_bin !==
                (old_ptr + PTR_WIDTH'(1)))
                $fatal(1, "READ POINTER ERROR");

            expected_q.pop_front();
            read_count++;

            coverage.sample();

            $display("[%0t] READ SUCCESS: %h",
                     $time, rd_data);

        end

        @(negedge rd_clk);
        rd_en = 1'b0;

    endtask

    // =====================================================
    // FORCE WRITE WHILE FULL
    // =====================================================

    task automatic force_write_when_full;

        logic [PTR_WIDTH-1:0] old_ptr;
        int old_queue_size;

        @(negedge wr_clk);

        if (full !== 1'b1)
            $fatal(1, "TEST ERROR: FIFO was not FULL");

        if (expected_q.size() != DEPTH)
            $fatal(1, "TEST ERROR: Reference queue not full");

        old_ptr = dut.wr_bin;
        old_queue_size = expected_q.size();

        wr_en   = 1'b1;
        wr_data = 8'h99;

        @(posedge wr_clk);
        #1;

        if (dut.wr_bin !== old_ptr)
            $fatal(1, "ERROR: Write pointer changed while FULL");

        if (expected_q.size() != old_queue_size)
            $fatal(1, "ERROR: Reference queue corrupted");

        blocked_writes++;
        coverage.sample();

        $display("[%0t] PASS: DUT rejected write while FULL",
                 $time);

        @(negedge wr_clk);
        wr_en = 1'b0;

    endtask

    // =====================================================
    // FORCE READ WHILE EMPTY
    // =====================================================

    task automatic force_read_when_empty;

        logic [PTR_WIDTH-1:0] old_ptr;
        int old_queue_size;

        @(negedge rd_clk);

        if (empty !== 1'b1)
            $fatal(1, "TEST ERROR: FIFO was not EMPTY");

        if (expected_q.size() != 0)
            $fatal(1, "TEST ERROR: Reference queue not empty");

        old_ptr = dut.rd_bin;
        old_queue_size = expected_q.size();

        rd_en = 1'b1;

        @(posedge rd_clk);
        #1;

        if (dut.rd_bin !== old_ptr)
            $fatal(1, "ERROR: Read pointer changed while EMPTY");

        if (rd_valid !== 1'b0)
            $fatal(1, "ERROR: rd_valid asserted while EMPTY");

        if (expected_q.size() != old_queue_size)
            $fatal(1, "ERROR: Reference queue corrupted");

        blocked_reads++;
        coverage.sample();

        $display("[%0t] PASS: DUT rejected read while EMPTY",
                 $time);

        @(negedge rd_clk);
        rd_en = 1'b0;

    endtask

    // =====================================================
    // RANDOMIZED TEST
    // =====================================================

    task automatic random_test;

        int operation;
        logic [DATA_WIDTH-1:0] random_data;

        $display("\n===== RANDOM TEST START =====");

        repeat (100) begin

            operation = $urandom_range(0, 1);
            random_data =
                DATA_WIDTH'($urandom_range(0, 255));

            if (operation == 1)
                write_fifo(random_data);
            else
                read_fifo();

        end

        // Drain remaining reference data

        while (expected_q.size() > 0)
            read_fifo();

        $display("===== RANDOM TEST COMPLETE =====");

    endtask

    // =====================================================
    // BOUNDED WAIT FOR FULL
    // =====================================================

    task automatic wait_for_full;

        int cycles;

        cycles = 0;

        while (full !== 1'b1 && cycles < 10) begin
            @(posedge wr_clk);
            cycles++;
        end

        #1;

        if (full !== 1'b1)
            $fatal(1, "TIMEOUT: FIFO did not become FULL");

    endtask

    // =====================================================
    // BOUNDED WAIT FOR EMPTY
    // =====================================================

    task automatic wait_for_empty;

        int cycles;

        cycles = 0;

        while (empty !== 1'b1 && cycles < 10) begin
            @(posedge rd_clk);
            cycles++;
        end

        #1;

        if (empty !== 1'b1)
            $fatal(1, "TIMEOUT: FIFO did not become EMPTY");

    endtask



    task automatic concurrent_test;

       logic [DATA_WIDTH-1:0] random_data;

        $display("\n===== CONCURRENT TEST START =====");

        fork

        // Independent write-domain driver
            begin
                repeat (40) begin
                    random_data =
                        DATA_WIDTH'($urandom_range(0, 255));

                    write_fifo(random_data);
                end
            end

        // Independent read-domain driver
            begin
                repeat (40) begin
                    read_fifo();
                end
            end

        join

    // Drain any remaining data
        while (expected_q.size() > 0)
            read_fifo();

        if (expected_q.size() != 0)
            $fatal(1, "CONCURRENT TEST: Queue not empty");

        $display("===== CONCURRENT TEST COMPLETE =====");

    endtask

    // =====================================================
    // MAIN TEST
    // =====================================================

    initial begin

        $display("\n===== ASYNC FIFO VERIFICATION START =====");

        // Definite reset assertion edge
        #1;
        rst_n = 0;

        repeat (4) @(posedge wr_clk);
        repeat (4) @(posedge rd_clk);

        rst_n = 1;

        // Wait for both reset synchronizers
        repeat (3) @(posedge wr_clk);
        repeat (3) @(posedge rd_clk);

        #1;

        if (empty !== 1'b1)
            $fatal(1, "RESET ERROR: FIFO should be EMPTY");

        if (full !== 1'b0)
            $fatal(1, "RESET ERROR: FIFO should not be FULL");

        // TEST 1: Fill FIFO
        $display("\n--- TEST 1: FILL FIFO ---");

        write_fifo(8'hA5);
        write_fifo(8'h3C);
        write_fifo(8'hF1);
        write_fifo(8'h7B);

        wait_for_full();

        $display("PASS: FIFO FULL");

        // TEST 2: Actual write while FULL
        $display("\n--- TEST 2: WRITE WHILE FULL ---");

        force_write_when_full();

        if (expected_q.size() != DEPTH)
            $fatal(1, "REFERENCE QUEUE SIZE ERROR");

        // TEST 3: Read all entries
        $display("\n--- TEST 3: READ ALL DATA ---");

        repeat (DEPTH)
            read_fifo();

        wait_for_empty();

        $display("PASS: FIFO EMPTY");

        // TEST 4: Actual read while EMPTY
        $display("\n--- TEST 4: READ WHILE EMPTY ---");

        force_read_when_empty();

        if (expected_q.size() != 0)
            $fatal(1, "REFERENCE QUEUE NOT EMPTY");

        // TEST 5: Randomized traffic
        $display("\n--- TEST 5: RANDOM TEST ---");

        random_test();

        // TEST 6: Concurrent read/write traffic
        $display("\n--- TEST 6: CONCURRENT TEST ---");

        concurrent_test();

        // FINAL CHECKS

        if (expected_q.size() != 0)
            $fatal(1, "UNREAD DATA REMAINS");

        if (write_count != read_count)
            $fatal(1, "WRITE/READ COUNT MISMATCH");

        if (full !== 1'b0)
            $fatal(1, "FINAL ERROR: FIFO unexpectedly FULL");

        if (empty !== 1'b1)
            $fatal(1, "FINAL ERROR: FIFO not EMPTY");

        $display("\n===== VERIFICATION SUMMARY =====");

        $display("Writes accepted : %0d", write_count);
        $display("Reads accepted  : %0d", read_count);
        $display("Writes blocked  : %0d", blocked_writes);
        $display("Reads blocked   : %0d", blocked_reads);
        $display("Remaining items : %0d", expected_q.size());

        $display("Functional coverage: %0.2f%%",
                 coverage.get_coverage());

        $display("\nALL TESTS COMPLETED");

        
        
        $finish;
    end

    // =====================================================
    // GLOBAL TIMEOUT
    // =====================================================

    initial begin
        #100000;
        $fatal(1, "GLOBAL TEST TIMEOUT");
    end

endmodule
