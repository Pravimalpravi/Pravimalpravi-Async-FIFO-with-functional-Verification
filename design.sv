
`timescale 1ns/1ps

// ============================================================
// RESET SYNCHRONIZER
// Asynchronous assertion, synchronous deassertion
// ============================================================

module reset_sync (
    input  logic clk,
    input  logic arst_n,
    output logic srst_n
);

    (* ASYNC_REG = "TRUE" *) logic [1:0] reset_ff;

    always_ff @(posedge clk or negedge arst_n) begin
        if (!arst_n)
            reset_ff <= 2'b00;
        else
            reset_ff <= {reset_ff[0], 1'b1};
    end

    assign srst_n = reset_ff[1];

endmodule


// ============================================================
// PARAMETERIZED ASYNCHRONOUS FIFO
// ============================================================

module async_fifo #(
    parameter int DATA_WIDTH = 8,
    parameter int ADDR_WIDTH = 2
)(
    input  logic                  wr_clk,
    input  logic                  rd_clk,
    input  logic                  rst_n,

    input  logic                  wr_en,
    input  logic [DATA_WIDTH-1:0] wr_data,
    output logic                  full,

    input  logic                  rd_en,
    output logic [DATA_WIDTH-1:0] rd_data,
    output logic                  empty,
    output logic                  rd_valid
);

    localparam int DEPTH     = 1 << ADDR_WIDTH;
    localparam int PTR_WIDTH = ADDR_WIDTH + 1;

    // --------------------------------------------------------
    // Parameter validation
    // --------------------------------------------------------

    initial begin
        if (ADDR_WIDTH < 2)
            $fatal(1, "ADDR_WIDTH must be >= 2");

        if (DATA_WIDTH < 1)
            $fatal(1, "DATA_WIDTH must be >= 1");

        $display("FIFO: DATA_WIDTH=%0d DEPTH=%0d",
                 DATA_WIDTH, DEPTH);
    end

    // --------------------------------------------------------
    // Reset synchronization
    // --------------------------------------------------------

    logic wr_rst_n;
    logic rd_rst_n;

    reset_sync wr_reset (
        .clk(wr_clk),
        .arst_n(rst_n),
        .srst_n(wr_rst_n)
    );

    reset_sync rd_reset (
        .clk(rd_clk),
        .arst_n(rst_n),
        .srst_n(rd_rst_n)
    );

    // --------------------------------------------------------
    // Memory
    // --------------------------------------------------------

    logic [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    logic [ADDR_WIDTH-1:0] wr_addr;
    logic [ADDR_WIDTH-1:0] rd_addr;

    // --------------------------------------------------------
    // Binary and Gray pointers
    // --------------------------------------------------------

    logic [PTR_WIDTH-1:0] wr_bin, rd_bin;
    logic [PTR_WIDTH-1:0] wr_gray, rd_gray;

    logic [PTR_WIDTH-1:0] wr_bin_next, rd_bin_next;
    logic [PTR_WIDTH-1:0] wr_gray_next, rd_gray_next;

    // --------------------------------------------------------
    // CDC synchronizers
    // --------------------------------------------------------

    (* ASYNC_REG = "TRUE" *)
    logic [PTR_WIDTH-1:0] rd_gray_sync1, rd_gray_sync2;

    (* ASYNC_REG = "TRUE" *)
    logic [PTR_WIDTH-1:0] wr_gray_sync1, wr_gray_sync2;

    logic full_next;
    logic empty_next;

    // --------------------------------------------------------
    // Memory addresses
    // --------------------------------------------------------

    assign wr_addr = wr_bin[ADDR_WIDTH-1:0];
    assign rd_addr = rd_bin[ADDR_WIDTH-1:0];

    // --------------------------------------------------------
    // Pointer calculations and Gray conversion
    // --------------------------------------------------------

    always_comb begin

        wr_bin_next = wr_bin +
                      PTR_WIDTH'(wr_en && !full);

        rd_bin_next = rd_bin +
                      PTR_WIDTH'(rd_en && !empty);

        wr_gray_next = (wr_bin_next >> 1) ^ wr_bin_next;
        rd_gray_next = (rd_bin_next >> 1) ^ rd_bin_next;

        // FULL:
        // Next write Gray pointer equals synchronized read
        // Gray pointer with its two MSBs inverted.

        full_next =
            (wr_gray_next ==
            {~rd_gray_sync2[PTR_WIDTH-1:PTR_WIDTH-2],
              rd_gray_sync2[PTR_WIDTH-3:0]});

        // EMPTY:
        // Next read pointer equals synchronized write pointer.

        empty_next = (rd_gray_next == wr_gray_sync2);

    end

    // --------------------------------------------------------
    // Write pointer and FULL flag
    // --------------------------------------------------------

    always_ff @(posedge wr_clk or negedge wr_rst_n) begin

        if (!wr_rst_n) begin
            wr_bin  <= '0;
            wr_gray <= '0;
            full    <= 1'b0;
        end
        else begin
            wr_bin  <= wr_bin_next;
            wr_gray <= wr_gray_next;
            full    <= full_next;
        end

    end

    // --------------------------------------------------------
    // Read pointer and EMPTY flag
    // --------------------------------------------------------

    always_ff @(posedge rd_clk or negedge rd_rst_n) begin

        if (!rd_rst_n) begin
            rd_bin  <= '0;
            rd_gray <= '0;
            empty   <= 1'b1;
        end
        else begin
            rd_bin  <= rd_bin_next;
            rd_gray <= rd_gray_next;
            empty   <= empty_next;
        end

    end

    // --------------------------------------------------------
    // Read pointer crossing into write domain
    // --------------------------------------------------------

    always_ff @(posedge wr_clk or negedge wr_rst_n) begin

        if (!wr_rst_n) begin
            rd_gray_sync1 <= '0;
            rd_gray_sync2 <= '0;
        end
        else begin
            rd_gray_sync1 <= rd_gray;
            rd_gray_sync2 <= rd_gray_sync1;
        end

    end

    // --------------------------------------------------------
    // Write pointer crossing into read domain
    // --------------------------------------------------------

    always_ff @(posedge rd_clk or negedge rd_rst_n) begin

        if (!rd_rst_n) begin
            wr_gray_sync1 <= '0;
            wr_gray_sync2 <= '0;
        end
        else begin
            wr_gray_sync1 <= wr_gray;
            wr_gray_sync2 <= wr_gray_sync1;
        end

    end

    // --------------------------------------------------------
    // Memory write
    // Gate writes during local reset.
    // Memory itself is intentionally not reset.
    // --------------------------------------------------------

    always_ff @(posedge wr_clk) begin

        if (wr_rst_n && wr_en && !full)
            mem[wr_addr] <= wr_data;

    end

    // --------------------------------------------------------
    // Synchronous memory read
    // --------------------------------------------------------

    always_ff @(posedge rd_clk or negedge rd_rst_n) begin

        if (!rd_rst_n) begin
            rd_data  <= '0;
            rd_valid <= 1'b0;
        end
        else begin

            rd_valid <= 1'b0;

            if (rd_en && !empty) begin
                rd_data  <= mem[rd_addr];
                rd_valid <= 1'b1;
            end

        end

    end

endmodule
