// SPDX-License-Identifier: Apache-2.0
//
// Measure the interval between sequential I-cache hits with no downstream stalls.
// End timing at the last request, then check the remaining queue output.

`timescale 1ns/1ps

module rv32_ooo_fetch_stream_tb;

  import rv32_ooo_pkg::*;

  parameter logic [31:0] RESET_PC = 32'h0000_0000;

  logic clk;
  logic rst;

  logic redirect_valid;
  logic [31:0] redirect_pc;

  logic icache_req_valid;
  logic icache_req_ready;
  logic [31:0] icache_req_addr;
  logic icache_resp_valid;
  logic [31:0] icache_resp_data;
  logic icache_resp_error;

  logic fetch_valid;
  logic fetch_ready;
  fetch_entry_t fetch_entry;

  logic mem_req_valid;
  logic mem_req_ready;
  logic [31:0] mem_req_addr;
  logic mem_resp_valid;
  logic [31:0] mem_resp_data;
  logic mem_resp_error;

  rv32_ooo_frontend #(
    .RESET_PC(RESET_PC)
  ) frontend (
    .clk_i(clk),
    .rst_i(rst),
    .halt_i(1'b0),

    .redirect_valid_i(redirect_valid),
    .redirect_pc_i(redirect_pc),

    .icache_req_valid_o(icache_req_valid),
    .icache_req_ready_i(icache_req_ready),
    .icache_req_addr_o(icache_req_addr),
    .icache_resp_valid_i(icache_resp_valid),
    .icache_resp_data_i(icache_resp_data),
    .icache_resp_error_i(icache_resp_error),

    .fetch_valid_o(fetch_valid),
    .fetch_ready_i(fetch_ready),
    .fetch_entry_o(fetch_entry)
  );

  rv32_icache icache (
    .clk_i(clk),
    .rst_i(rst),

    .cpu_req_valid_i(icache_req_valid),
    .cpu_req_ready_o(icache_req_ready),
    .cpu_req_addr_i(icache_req_addr),
    .cpu_resp_valid_o(icache_resp_valid),
    .cpu_resp_data_o(icache_resp_data),
    .cpu_resp_error_o(icache_resp_error),

    .mem_req_valid_o(mem_req_valid),
    .mem_req_ready_i(mem_req_ready),
    .mem_req_addr_o(mem_req_addr),
    .mem_resp_valid_i(mem_resp_valid),
    .mem_resp_data_i(mem_resp_data),
    .mem_resp_error_i(mem_resp_error)
  );

  rv32_simple_memory memory (
    .clk_i(clk),
    .rst_i(rst),

    .imem_req_valid_i(mem_req_valid),
    .imem_req_ready_o(mem_req_ready),
    .imem_req_addr_i(mem_req_addr),
    .imem_resp_valid_o(mem_resp_valid),
    .imem_resp_data_o(mem_resp_data),
    .imem_resp_error_o(mem_resp_error),

    .dmem_req_valid_i(1'b0),
    .dmem_req_ready_o(),
    .dmem_req_addr_i(32'b0),
    .dmem_req_write_i(1'b0),
    .dmem_req_wdata_i(32'b0),
    .dmem_req_wstrb_i(4'b0),
    .dmem_resp_valid_o(),
    .dmem_resp_rdata_o(),
    .dmem_resp_error_o()
  );

  initial clk = 1'b0;
  always #5 clk = ~clk;

  task automatic initialize;
    begin
      rst = 1'b1;
      redirect_valid = 1'b0;
      redirect_pc = RESET_PC;
      fetch_ready = 1'b1;

      memory.clear_memory();

      for (int i = 0; i < 256; i++) begin
        memory.write_word(RESET_PC + 4*i, RESET_PC + 4*i);
      end

      repeat (4) @(posedge clk);
      @(negedge clk);
      rst = 1'b0;
    end
  endtask

  task automatic warm_up;
    int count;
    int cycles;
    logic [31:0] expected_pc;
    begin
      count = 0;
      cycles = 0;

      while (count < 256) begin
        @(posedge clk);
        cycles++;
        if (fetch_valid && fetch_ready) begin
          expected_pc = RESET_PC + 4 * count;

          if (fetch_entry.pc !== expected_pc ||
              fetch_entry.instr !== expected_pc ||
              fetch_entry.access_fault !== 1'b0) begin
            $fatal(1, "Warm-up failed at index %0d", count);
          end
          count++;
        end

        if (cycles >= 3000 && count < 256) begin
          $fatal(1, "Warm-up timed out after %0d cycles", cycles);
        end
      end

      $display("Warm-up completed in %0d cycles", cycles);
    end
  endtask

  task automatic redirect_to_start;
    begin
      @(negedge clk);
      redirect_pc = RESET_PC;
      redirect_valid = 1'b1;

      @(negedge clk);
      redirect_valid = 1'b0;
    end
  endtask

  task automatic measure;
    int cycles;
    int request_count;
    int dequeue_count;
    int first_cycle;
    int last_cycle;
    int interval;
    int interval_hist [0:4];
    real throughput;
    begin
      request_count = 0;
      dequeue_count = 0;
      cycles = 0;

      while (dequeue_count < 256) begin
        @(posedge clk);
        cycles++;
        if (icache_req_valid && icache_req_ready && request_count < 256) begin
          if (icache_req_addr !== RESET_PC + 4 * request_count) begin
            $fatal(1, "Request address mismatch at index %0d", request_count);
          end

          if (request_count == 0) begin
            first_cycle = cycles;
          end else begin
            interval = cycles - last_cycle;
            if (interval >= 4) begin
              interval_hist[4]++;
            end else begin
              interval_hist[interval]++;
            end
          end

          last_cycle = cycles;
          request_count++;
        end

        if (fetch_valid && fetch_ready) begin
          if (fetch_entry.pc !== RESET_PC + 4 * dequeue_count ||
              fetch_entry.instr !== RESET_PC + 4 * dequeue_count ||
              fetch_entry.access_fault !== 1'b0) begin
            $fatal(1, "Bad dequeue at index %0d", dequeue_count);
          end

          dequeue_count++;
        end

        if (cycles >= 3000 && dequeue_count < 256) begin
          $fatal(1, "Measurement timed out after %0d cycles", cycles);
        end
        if (request_count > 0 && mem_req_valid) begin
          $fatal(1, "Unexpected I-Cache refill during measurement");
        end
      end
      throughput = real'(request_count - 1) / (last_cycle - first_cycle);
      $display("Measured throughput: %0f requests/cycle", throughput);
      $display("Interval histogram:");
      for (int i = 0; i < 5; i++) begin
        $display("  Interval %0d: %0d occurrences", i, interval_hist[i]);
      end
    end
  endtask

  initial begin
    initialize();
    warm_up();
    redirect_to_start();
    measure();
    $finish;
  end

endmodule
