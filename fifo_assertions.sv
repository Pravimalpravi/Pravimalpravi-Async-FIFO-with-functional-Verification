
module fifo_assertions #(
    parameter int PTR_WIDTH = 3
)(
    input logic wr_clk,
    input logic rd_clk,

    input logic wr_rst_n,
    input logic rd_rst_n,

    input logic wr_en,
    input logic rd_en,

    input logic full,
    input logic empty,

    input logic [PTR_WIDTH-1:0] wr_bin,
    input logic [PTR_WIDTH-1:0] rd_bin,

    input logic [PTR_WIDTH-1:0] wr_gray,
    input logic [PTR_WIDTH-1:0] rd_gray,

    input logic rd_valid
);

    // =====================================================
    // HISTORY VALID FLAGS
    // =====================================================

    logic wr_history_valid = 1'b0;
    logic rd_history_valid = 1'b0;

    always_ff @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n)
            wr_history_valid <= 1'b0;
        else
            wr_history_valid <= 1'b1;
    end

    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n)
            rd_history_valid <= 1'b0;
        else
            rd_history_valid <= 1'b1;
    end

    // =====================================================
    // 1. WRITE POINTER ASSERTION
    // =====================================================

    property p_write_pointer;
        @(posedge wr_clk)
        disable iff (!wr_rst_n)

        wr_history_valid |->
        (wr_bin ==
         ($past(wr_bin) +
          PTR_WIDTH'($past(wr_en && !full))));
    endproperty

    assert property (p_write_pointer)
        else $error("WRITE POINTER ASSERTION FAILED");


    // =====================================================
    // 2. READ POINTER ASSERTION
    // =====================================================

    property p_read_pointer;
        @(posedge rd_clk)
        disable iff (!rd_rst_n)

        rd_history_valid |->
        (rd_bin ==
         ($past(rd_bin) +
          PTR_WIDTH'($past(rd_en && !empty))));
    endproperty

    assert property (p_read_pointer)
        else $error("READ POINTER ASSERTION FAILED");


    // =====================================================
    // 3. READ VALID ASSERTION
    // =====================================================

    property p_read_valid;
        @(posedge rd_clk)
        disable iff (!rd_rst_n)

        rd_history_valid |->
        (rd_valid == $past(rd_en && !empty));
    endproperty

    assert property (p_read_valid)
        else $error("READ VALID ASSERTION FAILED");


    // =====================================================
    // 4. WRITE GRAY POINTER ASSERTION
    // =====================================================

    property p_write_gray;
        @(posedge wr_clk)
        disable iff (!wr_rst_n)

        wr_history_valid |->
        $onehot0(wr_gray ^ $past(wr_gray));
    endproperty

    assert property (p_write_gray)
        else $error("WRITE GRAY ASSERTION FAILED");


    // =====================================================
    // 5. READ GRAY POINTER ASSERTION
    // =====================================================

    property p_read_gray;
        @(posedge rd_clk)
        disable iff (!rd_rst_n)

        rd_history_valid |->
        $onehot0(rd_gray ^ $past(rd_gray));
    endproperty

    assert property (p_read_gray)
        else $error("READ GRAY ASSERTION FAILED");


    // =====================================================
    // 6. COVER ACCEPTED OPERATIONS
    // =====================================================

    cover property (
        @(posedge wr_clk)
        disable iff (!wr_rst_n)
        wr_en && !full
    );

    cover property (
        @(posedge rd_clk)
        disable iff (!rd_rst_n)
        rd_en && !empty
    );

endmodule
