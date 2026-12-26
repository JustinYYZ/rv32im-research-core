# SPDX-License-Identifier: Apache-2.0
#
# Build and simulation entry points for RV32IM Research Core.
# Run all simulation regressions with `make test`, or select a target below.

.DEFAULT_GOAL := test

CAD_ENV   ?=
IVERILOG  ?= iverilog
VVP       ?= vvp
VERILATOR ?= verilator
YOSYS     ?= yosys
BUILD_DIR ?= build
RISCV_PREFIX ?= riscv64-unknown-elf-
RISCV_GCC     ?= $(RISCV_PREFIX)gcc
RISCV_OBJDUMP ?= $(RISCV_PREFIX)objdump
PYTHON        ?= python3
SPIKE         ?= spike
BENCHMARK_ROOT   ?=
OPENROAD      ?= openroad
NANGATE45_DIR ?=
OOO_PERIOD    ?= 10.0
BENCH_ENGINE  ?= icarus

PROGRAM           ?= sw/tests/smoke.c
PROGRAM_NAME      := $(basename $(notdir $(PROGRAM)))
PROGRAM_BUILD_DIR := $(BUILD_DIR)/sw/$(PROGRAM_NAME)
PROGRAM_ELF       := $(PROGRAM_BUILD_DIR)/program.elf
PROGRAM_DIS       := $(PROGRAM_BUILD_DIR)/program.dis
PROGRAM_MEMH      := $(PROGRAM_BUILD_DIR)/program.memh
PROGRAM_MAP       := $(PROGRAM_BUILD_DIR)/program.map

PROGRAM_CFLAGS := -march=rv32im -mabi=ilp32 -mcmodel=medany -O2 \
	-ffreestanding -fno-builtin -fno-pic -fno-pie -msmall-data-limit=0 \
	-ffunction-sections -fdata-sections
PROGRAM_LDFLAGS := -nostdlib -nostartfiles -static -no-pie \
	-Wl,--build-id=none,--gc-sections,--no-relax,-Map,$(PROGRAM_MAP) \
	-T sw/link.ld

# Leave CAD_ENV empty when the tools are already on PATH. A machine-specific
# setup script can be supplied with: make CAD_ENV=/path/to/env.sh <target>
ENV_SETUP = $(if $(strip $(CAD_ENV)),source "$(CAD_ENV)" >/dev/null &&,)

.PHONY: build-program inspect-program

build-program: $(PROGRAM_ELF) $(PROGRAM_DIS) $(PROGRAM_MEMH)

inspect-program: build-program
	$(RISCV_OBJDUMP) -h -t $(PROGRAM_ELF)

$(PROGRAM_ELF): $(PROGRAM) sw/link.ld sw/common/start.S
	mkdir -p $(PROGRAM_BUILD_DIR)
	case "$(suffix $(PROGRAM))" in \
		.elf) cp "$(PROGRAM)" "$@" ;; \
		.c) $(RISCV_GCC) $(PROGRAM_CFLAGS) $(PROGRAM_LDFLAGS) sw/common/start.S "$(PROGRAM)" -lgcc -o "$@" ;; \
		.s|.S) $(RISCV_GCC) $(PROGRAM_CFLAGS) $(PROGRAM_LDFLAGS) "$(PROGRAM)" -lgcc -o "$@" ;; \
		*) echo "Unsupported PROGRAM type: $(PROGRAM)" >&2; exit 1 ;; \
	esac

$(PROGRAM_DIS): $(PROGRAM_ELF)
	$(RISCV_OBJDUMP) -d -M no-aliases,numeric $< > $@

$(PROGRAM_MEMH): $(PROGRAM_ELF) scripts/elf_to_memh.py
	$(PYTHON) scripts/elf_to_memh.py $< $@

ALU_TEST := $(BUILD_DIR)/rv32_alu_tb
ALU_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/backend/rv32_alu.sv \
	tb/unit/rv32_alu_tb.sv

REGFILE_TEST := $(BUILD_DIR)/rv32_regfile_tb
REGFILE_SRCS := \
	rtl/backend/rv32_regfile.sv \
	tb/unit/rv32_regfile_tb.sv

FETCH_QUEUE_TEST := $(BUILD_DIR)/rv32_fetch_queue_tb
FETCH_QUEUE_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/frontend/rv32_fetch_queue.sv \
	tb/unit/rv32_fetch_queue_tb.sv

OOO_FRONTEND_TEST := $(BUILD_DIR)/rv32_ooo_frontend_tb
OOO_FRONTEND_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/frontend/rv32_fetch_queue.sv \
	rtl/frontend/rv32_ooo_frontend.sv \
	tb/unit/rv32_ooo_frontend_tb.sv

RENAME_DISPATCH_TEST := $(BUILD_DIR)/rv32_rename_dispatch_tb
RENAME_DISPATCH_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_rename_dispatch.sv \
	tb/unit/rv32_rename_dispatch_tb.sv

OOO_ISSUE_STAGE_TEST := $(BUILD_DIR)/rv32_issue_stage_tb
OOO_ISSUE_STAGE_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_alu.sv \
	rtl/backend/rv32_branch_unit.sv \
	rtl/backend/rv32_issue_stage.sv \
	tb/unit/rv32_issue_stage_tb.sv

OOO_COMPLETION_BUFFER_TEST := $(BUILD_DIR)/rv32_completion_buffer_tb
OOO_COMPLETION_BUFFER_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_completion_buffer.sv \
	tb/unit/rv32_completion_buffer_tb.sv

CDB_ARBITER_TEST := $(BUILD_DIR)/rv32_cdb_arbiter_tb
CDB_ARBITER_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_cdb_arbiter.sv \
	tb/unit/rv32_cdb_arbiter_tb.sv

OOO_MULTIPLIER_TEST := $(BUILD_DIR)/rv32_ooo_multiplier_tb
OOO_MULTIPLIER_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_multiplier.sv \
	rtl/backend/rv32_ooo_multiplier.sv \
	tb/unit/rv32_ooo_multiplier_tb.sv

OOO_DIVIDER_TEST := $(BUILD_DIR)/rv32_ooo_divider_tb
OOO_DIVIDER_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_divider.sv \
	rtl/backend/rv32_ooo_divider.sv \
	tb/unit/rv32_ooo_divider_tb.sv

OOO_LSU_TEST := $(BUILD_DIR)/rv32_ooo_lsu_tb
OOO_LSU_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_lsu.sv \
	rtl/backend/rv32_ooo_lsu.sv \
	tb/unit/rv32_ooo_lsu_tb.sv

OOO_RV32M_TEST := $(BUILD_DIR)/rv32_ooo_rv32m_tb
OOO_RV32M_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/frontend/rv32_fetch_queue.sv \
	rtl/frontend/rv32_ooo_frontend.sv \
	rtl/frontend/rv32_decoder.sv \
	rtl/frontend/rv32_imm_gen.sv \
	rtl/backend/rv32_alu.sv \
	rtl/backend/rv32_branch_unit.sv \
	rtl/backend/rv32_phys_regfile.sv \
	rtl/backend/rv32_rename_map.sv \
	rtl/backend/rv32_free_list.sv \
	rtl/backend/rv32_rob.sv \
	rtl/backend/rv32_issue_queue.sv \
	rtl/backend/rv32_rename_dispatch.sv \
	rtl/backend/rv32_issue_stage.sv \
	rtl/backend/rv32_completion_buffer.sv \
	rtl/backend/rv32_multiplier.sv \
	rtl/backend/rv32_divider.sv \
	rtl/backend/rv32_ooo_multiplier.sv \
	rtl/backend/rv32_ooo_divider.sv \
	rtl/backend/rv32_lsu.sv \
	rtl/backend/rv32_ooo_lsu.sv \
	rtl/backend/rv32_cdb_arbiter.sv \
	rtl/backend/rv32_ooo_backend.sv \
	rtl/core/rv32_ooo_core.sv \
	tb/model/rv32_simple_memory.sv \
	tb/core/rv32_ooo_rv32m_tb.sv

OOO_INTEGER_TEST := $(BUILD_DIR)/rv32_ooo_integer_tb
OOO_INTEGER_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_alu.sv \
	rtl/backend/rv32_branch_unit.sv \
	rtl/backend/rv32_phys_regfile.sv \
	rtl/backend/rv32_rename_map.sv \
	rtl/backend/rv32_free_list.sv \
	rtl/backend/rv32_rob.sv \
	rtl/backend/rv32_issue_queue.sv \
	rtl/backend/rv32_rename_dispatch.sv \
	rtl/backend/rv32_issue_stage.sv \
	rtl/backend/rv32_completion_buffer.sv \
	rtl/backend/rv32_multiplier.sv \
	rtl/backend/rv32_divider.sv \
	rtl/backend/rv32_ooo_multiplier.sv \
	rtl/backend/rv32_ooo_divider.sv \
	rtl/backend/rv32_lsu.sv \
	rtl/backend/rv32_ooo_lsu.sv \
	rtl/backend/rv32_cdb_arbiter.sv \
	rtl/backend/rv32_ooo_backend.sv \
	tb/core/rv32_ooo_integer_tb.sv

OOO_CORE_TEST := $(BUILD_DIR)/rv32_ooo_core_tb
OOO_CORE_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/frontend/rv32_fetch_queue.sv \
	rtl/frontend/rv32_ooo_frontend.sv \
	rtl/frontend/rv32_decoder.sv \
	rtl/frontend/rv32_imm_gen.sv \
	rtl/backend/rv32_alu.sv \
	rtl/backend/rv32_branch_unit.sv \
	rtl/backend/rv32_phys_regfile.sv \
	rtl/backend/rv32_rename_map.sv \
	rtl/backend/rv32_free_list.sv \
	rtl/backend/rv32_rob.sv \
	rtl/backend/rv32_issue_queue.sv \
	rtl/backend/rv32_rename_dispatch.sv \
	rtl/backend/rv32_issue_stage.sv \
	rtl/backend/rv32_completion_buffer.sv \
	rtl/backend/rv32_multiplier.sv \
	rtl/backend/rv32_divider.sv \
	rtl/backend/rv32_ooo_multiplier.sv \
	rtl/backend/rv32_ooo_divider.sv \
	rtl/backend/rv32_lsu.sv \
	rtl/backend/rv32_ooo_lsu.sv \
	rtl/backend/rv32_cdb_arbiter.sv \
	rtl/backend/rv32_ooo_backend.sv \
	rtl/core/rv32_ooo_core.sv \
	tb/core/rv32_ooo_core_tb.sv

OOO_MEMORY_TEST := $(BUILD_DIR)/rv32_ooo_memory_tb
# Keep both core regressions on the same RTL source list.
OOO_MEMORY_SRCS := $(filter-out tb/core/rv32_ooo_core_tb.sv,$(OOO_CORE_SRCS)) \
	tb/model/rv32_simple_memory.sv \
	tb/core/rv32_ooo_memory_tb.sv

OOO_L1_TEST := $(BUILD_DIR)/rv32_ooo_l1_tb
OOO_L1_SRCS := $(filter-out tb/core/rv32_ooo_core_tb.sv,$(OOO_CORE_SRCS)) \
	rtl/pkg/rv32_cache_pkg.sv \
	rtl/cache/rv32_icache.sv \
	rtl/cache/rv32_dcache.sv \
	rtl/core/rv32_ooo_l1_top.sv \
	tb/model/rv32_simple_memory.sv \
	tb/cache/rv32_ooo_l1_tb.sv

OOO_BENCHMARK_TEST := $(BUILD_DIR)/rv32_ooo_benchmark_tb
OOO_BENCHMARK_SRCS := $(filter-out tb/model/rv32_simple_memory.sv tb/cache/rv32_ooo_l1_tb.sv,$(OOO_L1_SRCS)) \
	tb/model/rv32_benchmark_memory.sv \
	tb/core/rv32_ooo_benchmark_tb.sv
OOO_SYNTH_SRCS := $(filter-out tb/core/rv32_ooo_core_tb.sv,$(OOO_CORE_SRCS))

.PHONY: synth-ooo sta-ooo
synth-ooo:
	@test -n "$(strip $(NANGATE45_DIR))" || { echo "Set NANGATE45_DIR=/path/to/Nangate45 for this target." >&2; exit 1; }
	bash -c '$(ENV_SETUP) $(PYTHON) scripts/synth_ooo.py --build-dir "$(abspath $(BUILD_DIR))" --platform "$(NANGATE45_DIR)" --yosys "$(YOSYS)" --period "$(OOO_PERIOD)" --sources $(OOO_SYNTH_SRCS)'

sta-ooo:
	@test -n "$(strip $(NANGATE45_DIR))" || { echo "Set NANGATE45_DIR=/path/to/Nangate45 for this target." >&2; exit 1; }
	bash -c '$(ENV_SETUP) $(PYTHON) scripts/synth_ooo.py --build-dir "$(abspath $(BUILD_DIR))" --platform "$(NANGATE45_DIR)" --yosys "$(YOSYS)" --openroad "$(OPENROAD)" --period "$(OOO_PERIOD)" --sta --sources $(OOO_SYNTH_SRCS)'

.PHONY: test-spike-tools test-spike test-benchmarks summarize-benchmarks
summarize-benchmarks:
	$(PYTHON) scripts/summarize_benchmarks.py "$(abspath $(BUILD_DIR))" --output "$(abspath $(BUILD_DIR))/benchmark-summary.md"

test-spike-tools:
	$(PYTHON) scripts/test_compare_commit_trace.py

test-spike:
	$(PYTHON) scripts/run_spike_diff.py "$(PROGRAM)" --build-dir "$(abspath $(BUILD_DIR))" --spike "$(SPIKE)" --iverilog "$(IVERILOG)" --vvp "$(VVP)" --engine "$(BENCH_ENGINE)" --verilator "$(VERILATOR)"

test-benchmarks:
	test -n "$(BENCHMARK_ROOT)"
	$(MAKE) test-spike PROGRAM="$(BENCHMARK_ROOT)/coremark_im.elf"
	$(MAKE) test-spike PROGRAM="$(BENCHMARK_ROOT)/aes_sha.elf"
	$(MAKE) test-spike PROGRAM="$(BENCHMARK_ROOT)/compression.elf"
	$(MAKE) test-spike PROGRAM="$(BENCHMARK_ROOT)/fft.elf"
	$(MAKE) test-spike PROGRAM="$(BENCHMARK_ROOT)/image.elf"
	$(MAKE) test-spike PROGRAM="$(BENCHMARK_ROOT)/mergesort.elf"

PHYS_REGFILE_TEST := $(BUILD_DIR)/rv32_phys_regfile_tb
PHYS_REGFILE_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_phys_regfile.sv \
	tb/unit/rv32_phys_regfile_tb.sv

RENAME_MAP_TEST := $(BUILD_DIR)/rv32_rename_map_tb
RENAME_MAP_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_rename_map.sv \
	tb/unit/rv32_rename_map_tb.sv

FREE_LIST_TEST := $(BUILD_DIR)/rv32_free_list_tb
FREE_LIST_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_free_list.sv \
	tb/unit/rv32_free_list_tb.sv

ISSUE_QUEUE_TEST := $(BUILD_DIR)/rv32_issue_queue_tb
ISSUE_QUEUE_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_issue_queue.sv \
	tb/unit/rv32_issue_queue_tb.sv

ROB_TEST := $(BUILD_DIR)/rv32_rob_tb
ROB_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_rob.sv \
	tb/unit/rv32_rob_tb.sv

ROB_STORAGE_TEST := $(BUILD_DIR)/rv32_rob_storage_tb
ROB_STORAGE_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_rob.sv \
	tb/unit/rv32_rob_storage_tb.sv

ROB_COMPLETION_TEST := $(BUILD_DIR)/rv32_rob_completion_tb
ROB_COMPLETION_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_rob.sv \
	tb/unit/rv32_rob_completion_tb.sv

ROB_RETIREMENT_TEST := $(BUILD_DIR)/rv32_rob_retirement_tb
ROB_RETIREMENT_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_ooo_pkg.sv \
	rtl/backend/rv32_rob.sv \
	tb/unit/rv32_rob_retirement_tb.sv

IMM_GEN_TEST := $(BUILD_DIR)/rv32_imm_gen_tb
IMM_GEN_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/frontend/rv32_imm_gen.sv \
	tb/unit/rv32_imm_gen_tb.sv

DECODER_TEST := $(BUILD_DIR)/rv32_decoder_tb
DECODER_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/frontend/rv32_decoder.sv \
	tb/unit/rv32_decoder_tb.sv

BRANCH_UNIT_TEST := $(BUILD_DIR)/rv32_branch_unit_tb
BRANCH_UNIT_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/backend/rv32_branch_unit.sv \
	tb/unit/rv32_branch_unit_tb.sv

HAZARD_UNIT_TEST := $(BUILD_DIR)/rv32_hazard_unit_tb
HAZARD_UNIT_SRCS := \
	rtl/pipeline/rv32_hazard_unit.sv \
	tb/unit/rv32_hazard_unit_tb.sv

FORWARDING_UNIT_TEST := $(BUILD_DIR)/rv32_forwarding_unit_tb
FORWARDING_UNIT_SRCS := \
	rtl/pipeline/rv32_forwarding_unit.sv \
	tb/unit/rv32_forwarding_unit_tb.sv

LSU_TEST := $(BUILD_DIR)/rv32_lsu_tb
LSU_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/backend/rv32_lsu.sv \
	tb/unit/rv32_lsu_tb.sv

MULTIPLIER_TEST := $(BUILD_DIR)/rv32_multiplier_tb
MULTIPLIER_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/backend/rv32_multiplier.sv \
	tb/unit/rv32_multiplier_tb.sv

DIVIDER_TEST := $(BUILD_DIR)/rv32_divider_tb
DIVIDER_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/backend/rv32_divider.sv \
	tb/unit/rv32_divider_tb.sv

REFERENCE_CORE_TEST := $(BUILD_DIR)/rv32_reference_core_tb
REFERENCE_CORE_RTL_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/frontend/rv32_decoder.sv \
	rtl/frontend/rv32_imm_gen.sv \
	rtl/backend/rv32_regfile.sv \
	rtl/backend/rv32_alu.sv \
	rtl/backend/rv32_branch_unit.sv \
	rtl/backend/rv32_lsu.sv \
	rtl/backend/rv32_multiplier.sv \
	rtl/backend/rv32_divider.sv \
	rtl/core/rv32_reference_core.sv

REFERENCE_CORE_SRCS := \
	$(REFERENCE_CORE_RTL_SRCS) \
	tb/model/rv32_simple_memory.sv \
	tb/core/rv32_reference_core_tb.sv

REFERENCE_CORE_TRAP_TEST := $(BUILD_DIR)/rv32_reference_core_trap_tb
REFERENCE_CORE_TRAP_SRCS := \
	$(REFERENCE_CORE_RTL_SRCS) \
	tb/model/rv32_simple_memory.sv \
	tb/core/rv32_reference_core_trap_tb.sv

REFERENCE_CORE_RESET_PC_TEST := $(BUILD_DIR)/rv32_reference_core_reset_pc_tb
REFERENCE_CORE_RESET_PC_SRCS := \
	$(REFERENCE_CORE_RTL_SRCS) \
	tb/core/rv32_reference_core_reset_pc_tb.sv

PIPELINE_CORE_COMPILE := $(BUILD_DIR)/rv32_pipeline_core_tb
PIPELINE_CORE_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_pipeline_pkg.sv \
	rtl/frontend/rv32_decoder.sv \
	rtl/frontend/rv32_imm_gen.sv \
	rtl/backend/rv32_regfile.sv \
	rtl/backend/rv32_alu.sv \
	rtl/backend/rv32_branch_unit.sv \
	rtl/backend/rv32_lsu.sv \
	rtl/backend/rv32_multiplier.sv \
	rtl/backend/rv32_divider.sv \
	rtl/pipeline/rv32_hazard_unit.sv \
	rtl/pipeline/rv32_forwarding_unit.sv \
	rtl/core/rv32_pipeline_core.sv \
	tb/model/rv32_simple_memory.sv \
	tb/core/rv32_pipeline_core_tb.sv

PIPELINE_HAZARD_COMPILE := $(BUILD_DIR)/rv32_pipeline_hazard_tb
PIPELINE_HAZARD_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_pipeline_pkg.sv \
	rtl/frontend/rv32_decoder.sv \
	rtl/frontend/rv32_imm_gen.sv \
	rtl/backend/rv32_regfile.sv \
	rtl/backend/rv32_alu.sv \
	rtl/backend/rv32_branch_unit.sv \
	rtl/backend/rv32_lsu.sv \
	rtl/backend/rv32_multiplier.sv \
	rtl/backend/rv32_divider.sv \
	rtl/pipeline/rv32_hazard_unit.sv \
	rtl/pipeline/rv32_forwarding_unit.sv \
	rtl/core/rv32_pipeline_core.sv \
	tb/model/rv32_simple_memory.sv \
	tb/core/rv32_pipeline_hazard_tb.sv

PIPELINE_FORWARDING_COMPILE := $(BUILD_DIR)/rv32_pipeline_forwarding_tb
PIPELINE_FORWARDING_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_pipeline_pkg.sv \
	rtl/frontend/rv32_decoder.sv \
	rtl/frontend/rv32_imm_gen.sv \
	rtl/backend/rv32_regfile.sv \
	rtl/backend/rv32_alu.sv \
	rtl/backend/rv32_branch_unit.sv \
	rtl/backend/rv32_lsu.sv \
	rtl/backend/rv32_multiplier.sv \
	rtl/backend/rv32_divider.sv \
	rtl/pipeline/rv32_hazard_unit.sv \
	rtl/pipeline/rv32_forwarding_unit.sv \
	rtl/core/rv32_pipeline_core.sv \
	tb/core/rv32_pipeline_forwarding_tb.sv

PIPELINE_CONTROL_FLOW_COMPILE := $(BUILD_DIR)/rv32_pipeline_control_flow_tb
PIPELINE_CONTROL_FLOW_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_pipeline_pkg.sv \
	rtl/frontend/rv32_decoder.sv \
	rtl/frontend/rv32_imm_gen.sv \
	rtl/backend/rv32_regfile.sv \
	rtl/backend/rv32_alu.sv \
	rtl/backend/rv32_branch_unit.sv \
	rtl/backend/rv32_lsu.sv \
	rtl/backend/rv32_multiplier.sv \
	rtl/backend/rv32_divider.sv \
	rtl/pipeline/rv32_hazard_unit.sv \
	rtl/pipeline/rv32_forwarding_unit.sv \
	rtl/core/rv32_pipeline_core.sv \
	tb/core/rv32_pipeline_control_flow_tb.sv

PIPELINE_MEMORY_COMPILE := $(BUILD_DIR)/rv32_pipeline_memory_tb
PIPELINE_MEMORY_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_pipeline_pkg.sv \
	rtl/frontend/rv32_decoder.sv \
	rtl/frontend/rv32_imm_gen.sv \
	rtl/backend/rv32_regfile.sv \
	rtl/backend/rv32_alu.sv \
	rtl/backend/rv32_branch_unit.sv \
	rtl/backend/rv32_lsu.sv \
	rtl/backend/rv32_multiplier.sv \
	rtl/backend/rv32_divider.sv \
	rtl/pipeline/rv32_hazard_unit.sv \
	rtl/pipeline/rv32_forwarding_unit.sv \
	rtl/core/rv32_pipeline_core.sv \
	tb/model/rv32_simple_memory.sv \
	tb/core/rv32_pipeline_memory_tb.sv

PIPELINE_MULDIV_COMPILE := $(BUILD_DIR)/rv32_pipeline_muldiv_tb
PIPELINE_MULDIV_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_pipeline_pkg.sv \
	rtl/frontend/rv32_decoder.sv \
	rtl/frontend/rv32_imm_gen.sv \
	rtl/backend/rv32_regfile.sv \
	rtl/backend/rv32_alu.sv \
	rtl/backend/rv32_branch_unit.sv \
	rtl/backend/rv32_lsu.sv \
	rtl/backend/rv32_multiplier.sv \
	rtl/backend/rv32_divider.sv \
	rtl/pipeline/rv32_hazard_unit.sv \
	rtl/pipeline/rv32_forwarding_unit.sv \
	rtl/core/rv32_pipeline_core.sv \
	tb/core/rv32_pipeline_muldiv_tb.sv

PIPELINE_TRAP_COMPILE := $(BUILD_DIR)/rv32_pipeline_trap_tb
PIPELINE_TRAP_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_pipeline_pkg.sv \
	rtl/frontend/rv32_decoder.sv \
	rtl/frontend/rv32_imm_gen.sv \
	rtl/backend/rv32_regfile.sv \
	rtl/backend/rv32_alu.sv \
	rtl/backend/rv32_branch_unit.sv \
	rtl/backend/rv32_lsu.sv \
	rtl/backend/rv32_multiplier.sv \
	rtl/backend/rv32_divider.sv \
	rtl/pipeline/rv32_hazard_unit.sv \
	rtl/pipeline/rv32_forwarding_unit.sv \
	rtl/core/rv32_pipeline_core.sv \
	tb/core/rv32_pipeline_trap_tb.sv

CORE_DIFFERENTIAL_COMPILE := $(BUILD_DIR)/rv32_core_differential_tb
CORE_DIFFERENTIAL_SRCS := \
	$(REFERENCE_CORE_RTL_SRCS) \
	rtl/pkg/rv32_pipeline_pkg.sv \
	rtl/pipeline/rv32_hazard_unit.sv \
	rtl/pipeline/rv32_forwarding_unit.sv \
	rtl/core/rv32_pipeline_core.sv \
	tb/model/rv32_simple_memory.sv \
	tb/core/rv32_core_differential_tb.sv

OOO_DIFFERENTIAL_COMPILE := $(BUILD_DIR)/rv32_ooo_differential_tb
OOO_DIFFERENTIAL_SRCS := \
	$(filter-out tb/core/rv32_ooo_core_tb.sv,$(OOO_CORE_SRCS)) \
	rtl/backend/rv32_regfile.sv \
	rtl/core/rv32_reference_core.sv \
	tb/model/rv32_simple_memory.sv \
	tb/core/rv32_ooo_differential_tb.sv

OOO_L1_DIFFERENTIAL_COMPILE := $(BUILD_DIR)/rv32_ooo_l1_differential_tb
OOO_L1_DIFFERENTIAL_SRCS := \
	$(filter-out tb/core/rv32_ooo_core_tb.sv,$(OOO_CORE_SRCS)) \
	rtl/pkg/rv32_cache_pkg.sv \
	rtl/cache/rv32_icache.sv \
	rtl/cache/rv32_dcache.sv \
	rtl/core/rv32_ooo_l1_top.sv \
	rtl/backend/rv32_regfile.sv \
	rtl/core/rv32_reference_core.sv \
	tb/model/rv32_simple_memory.sv \
	tb/core/rv32_ooo_differential_tb.sv

ICACHE_COMPILE := $(BUILD_DIR)/rv32_icache_tb
ICACHE_SRCS := \
	rtl/pkg/rv32_cache_pkg.sv \
	rtl/cache/rv32_icache.sv \
	tb/cache/rv32_icache_tb.sv

OOO_FETCH_STREAM_TEST := $(BUILD_DIR)/rv32_ooo_fetch_stream_tb
OOO_FETCH_STREAM_SRCS := $(filter-out tb/%,$(OOO_FRONTEND_SRCS) $(ICACHE_SRCS)) \
	tb/model/rv32_simple_memory.sv \
	tb/cache/rv32_ooo_fetch_stream_tb.sv

PIPELINE_L1_COMPILE := $(BUILD_DIR)/rv32_pipeline_l1_tb
PIPELINE_L1_SRCS := \
	rtl/pkg/rv32_pkg.sv \
	rtl/pkg/rv32_core_pkg.sv \
	rtl/pkg/rv32_pipeline_pkg.sv \
	rtl/pkg/rv32_cache_pkg.sv \
	rtl/frontend/rv32_decoder.sv \
	rtl/frontend/rv32_imm_gen.sv \
	rtl/backend/rv32_regfile.sv \
	rtl/backend/rv32_alu.sv \
	rtl/backend/rv32_branch_unit.sv \
	rtl/backend/rv32_lsu.sv \
	rtl/backend/rv32_multiplier.sv \
	rtl/backend/rv32_divider.sv \
	rtl/pipeline/rv32_hazard_unit.sv \
	rtl/pipeline/rv32_forwarding_unit.sv \
	rtl/cache/rv32_icache.sv \
	rtl/cache/rv32_dcache.sv \
	rtl/core/rv32_pipeline_core.sv \
	rtl/core/rv32_pipeline_l1_top.sv \
	tb/model/rv32_simple_memory.sv \
	tb/cache/rv32_pipeline_l1_tb.sv

DCACHE_COMPILE := $(BUILD_DIR)/rv32_dcache_tb
DCACHE_SRCS := \
	rtl/pkg/rv32_cache_pkg.sv \
	rtl/cache/rv32_dcache.sv \
	tb/cache/rv32_dcache_tb.sv

.PHONY: test test-alu test-regfile test-fetch-queue test-ooo-frontend test-rename-dispatch test-ooo-execute test-cdb-arbiter test-ooo-multiplier test-phys-regfile test-rename-map test-free-list test-issue-queue test-rob test-rob-storage test-rob-completion test-rob-retirement test-imm-gen test-decoder test-branch-unit test-hazard-unit test-forwarding-unit test-lsu \
	test-multiplier test-divider check-decoder lint-decoder synth-decoder \
	check-multiplier lint-multiplier synth-multiplier \
	check-divider lint-divider synth-divider tools clean

.PHONY: compile-cdb-arbiter compile-ooo-multiplier compile-ooo-divider test-ooo-divider compile-ooo-lsu test-ooo-lsu compile-ooo-rv32m test-ooo-rv32m

.PHONY: compile-reference-core test-reference-core test-reference-core-trap test-reference-core-reset-pc check-reference-core lint-reference-core synth-reference-core
.PHONY: compile-pipeline-core compile-pipeline-hazard compile-pipeline-forwarding compile-pipeline-control-flow compile-pipeline-memory compile-pipeline-muldiv compile-pipeline-trap test-pipeline-core test-pipeline-hazard test-pipeline-forwarding test-pipeline-control-flow test-pipeline-memory test-pipeline-muldiv test-pipeline-trap check-pipeline
.PHONY: compile-core-differential test-core-differential compile-ooo-differential test-ooo-differential compile-ooo-l1-differential test-ooo-l1-differential
.PHONY: compile-icache test-icache compile-pipeline-l1 test-pipeline-l1
.PHONY: compile-ooo-fetch-stream test-ooo-fetch-stream
.PHONY: compile-dcache test-dcache
.PHONY: compile-ooo-integer test-ooo-integer compile-ooo-core test-ooo-core test-ooo-memory compile-ooo-l1 test-ooo-l1 compile-ooo-benchmark test-ooo-benchmark

test: test-alu test-regfile test-fetch-queue test-ooo-frontend test-ooo-fetch-stream test-rename-dispatch test-ooo-execute test-cdb-arbiter test-ooo-multiplier test-ooo-divider test-ooo-lsu test-ooo-rv32m test-ooo-integer test-ooo-core test-ooo-memory test-ooo-l1 test-phys-regfile test-rename-map test-free-list test-issue-queue test-rob test-rob-storage test-rob-completion test-rob-retirement test-imm-gen test-decoder test-branch-unit test-lsu test-multiplier test-divider \
	test-reference-core test-reference-core-trap test-reference-core-reset-pc check-pipeline test-core-differential test-ooo-differential test-ooo-l1-differential test-icache test-pipeline-l1 test-dcache

test-alu: $(ALU_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(ALU_TEST): $(ALU_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_alu_tb -o $@ $(ALU_SRCS)'

test-regfile: $(REGFILE_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(REGFILE_TEST): $(REGFILE_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_regfile_tb -o $@ $(REGFILE_SRCS)'

# Compile and run the out-of-order frontend Fetch Queue regression.
test-fetch-queue: $(FETCH_QUEUE_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(FETCH_QUEUE_TEST): $(FETCH_QUEUE_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_fetch_queue_tb -o $@ $(FETCH_QUEUE_SRCS)'

# Compile and run the out-of-order instruction frontend regression.
test-ooo-frontend: $(OOO_FRONTEND_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(OOO_FRONTEND_TEST): $(OOO_FRONTEND_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_ooo_frontend_tb -o $@ $(OOO_FRONTEND_SRCS)'

# Compile and run the atomic Rename/Dispatch regression.
test-rename-dispatch: $(RENAME_DISPATCH_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(RENAME_DISPATCH_TEST): $(RENAME_DISPATCH_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_rename_dispatch_tb -o $@ $(RENAME_DISPATCH_SRCS)'

# Compile and run the integer Issue Stage and registered Completion Buffer regressions.
test-ooo-execute: $(OOO_ISSUE_STAGE_TEST) $(OOO_COMPLETION_BUFFER_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $(OOO_ISSUE_STAGE_TEST)'
	bash -c '$(ENV_SETUP) $(VVP) $(OOO_COMPLETION_BUFFER_TEST)'

$(OOO_ISSUE_STAGE_TEST): $(OOO_ISSUE_STAGE_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_issue_stage_tb -o $@ $(OOO_ISSUE_STAGE_SRCS)'

$(OOO_COMPLETION_BUFFER_TEST): $(OOO_COMPLETION_BUFFER_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_completion_buffer_tb -o $@ $(OOO_COMPLETION_BUFFER_SRCS)'

compile-cdb-arbiter: $(CDB_ARBITER_TEST)

test-cdb-arbiter: $(CDB_ARBITER_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(CDB_ARBITER_TEST): $(CDB_ARBITER_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_cdb_arbiter_tb -o $@ $(CDB_ARBITER_SRCS)'

# Compile or run the buffered OoO multiplier completion-path regression.
compile-ooo-multiplier: $(OOO_MULTIPLIER_TEST)

test-ooo-multiplier: $(OOO_MULTIPLIER_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(OOO_MULTIPLIER_TEST): $(OOO_MULTIPLIER_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_ooo_multiplier_tb -o $@ $(OOO_MULTIPLIER_SRCS)'

# Compile or run the buffered OoO divider completion-path regression.
compile-ooo-divider: $(OOO_DIVIDER_TEST)

test-ooo-divider: $(OOO_DIVIDER_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(OOO_DIVIDER_TEST): $(OOO_DIVIDER_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_ooo_divider_tb -o $@ $(OOO_DIVIDER_SRCS)'

# Compile or run the OoO LSU request, completion, fault, and recovery regression.
compile-ooo-lsu: $(OOO_LSU_TEST)

test-ooo-lsu: $(OOO_LSU_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(OOO_LSU_TEST): $(OOO_LSU_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_ooo_lsu_tb -o $@ $(OOO_LSU_SRCS)'

# Core-level MUL/DIV dependency, completion-arbitration, and recovery regression.
compile-ooo-rv32m: $(OOO_RV32M_TEST)

test-ooo-rv32m: $(OOO_RV32M_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(OOO_RV32M_TEST): $(OOO_RV32M_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_ooo_rv32m_tb -o $@ $(OOO_RV32M_SRCS)'

# Compile or run the integrated integer OoO backend regression.
compile-ooo-integer: $(OOO_INTEGER_TEST)

test-ooo-integer: $(OOO_INTEGER_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(OOO_INTEGER_TEST): $(OOO_INTEGER_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_ooo_integer_tb -o $@ $(OOO_INTEGER_SRCS)'

# Compile or run the O4 frontend/decode/integer-backend core regression.
compile-ooo-core: $(OOO_CORE_TEST)

test-ooo-core: $(OOO_CORE_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(OOO_CORE_TEST): $(OOO_CORE_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_ooo_core_tb -o $@ $(OOO_CORE_SRCS)'

# Exercise the ordered data port and architectural memory Commit path.
test-ooo-memory: $(OOO_MEMORY_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(OOO_MEMORY_TEST): $(OOO_MEMORY_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_ooo_memory_tb -o $@ $(OOO_MEMORY_SRCS)'

# Exercise the OoO core through separate blocking L1 instruction/data caches.
compile-ooo-l1: $(OOO_L1_TEST)

test-ooo-l1: $(OOO_L1_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(OOO_L1_TEST): $(OOO_L1_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_ooo_l1_tb -o $@ $(OOO_L1_SRCS)'

compile-ooo-benchmark: $(OOO_BENCHMARK_TEST)

test-ooo-benchmark: build-program $(OOO_BENCHMARK_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $(OOO_BENCHMARK_TEST) +MEMH="$(abspath $(PROGRAM_MEMH))" $(BENCHMARK_ARGS)'

.PHONY: test-ooo-benchmark-verilator
test-ooo-benchmark-verilator: build-program $(BUILD_DIR)/verilated-benchmark/Vrv32_ooo_benchmark_tb
	$(BUILD_DIR)/verilated-benchmark/Vrv32_ooo_benchmark_tb +MEMH="$(abspath $(PROGRAM_MEMH))" $(BENCHMARK_ARGS)

$(BUILD_DIR)/verilated-benchmark/Vrv32_ooo_benchmark_tb: $(OOO_BENCHMARK_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) $(VERILATOR) --binary --timing -Wno-fatal --top-module rv32_ooo_benchmark_tb --Mdir "$(abspath $(BUILD_DIR))/verilated-benchmark" -j 4 $(OOO_BENCHMARK_SRCS)'

$(OOO_BENCHMARK_TEST): $(OOO_BENCHMARK_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_ooo_benchmark_tb -o $@ $(OOO_BENCHMARK_SRCS)'

# Compile and run the physical-register data and readiness regression.
test-phys-regfile: $(PHYS_REGFILE_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(PHYS_REGFILE_TEST): $(PHYS_REGFILE_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_phys_regfile_tb -o $@ $(PHYS_REGFILE_SRCS)'

# Compile and run the speculative/committed rename-map regression.
test-rename-map: $(RENAME_MAP_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(RENAME_MAP_TEST): $(RENAME_MAP_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_rename_map_tb -o $@ $(RENAME_MAP_SRCS)'

# Compile and run the physical-register free-list regression.
test-free-list: $(FREE_LIST_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(FREE_LIST_TEST): $(FREE_LIST_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_free_list_tb -o $@ $(FREE_LIST_SRCS)'

# Compile and run the out-of-order wakeup/select queue regression.
test-issue-queue: $(ISSUE_QUEUE_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(ISSUE_QUEUE_TEST): $(ISSUE_QUEUE_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_issue_queue_tb -o $@ $(ISSUE_QUEUE_SRCS)'

# Compile and run the ROB allocation-order and occupancy regression.
test-rob: $(ROB_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(ROB_TEST): $(ROB_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_rob_tb -o $@ $(ROB_SRCS)'

# Compile and run the ROB entry-storage regression.
test-rob-storage: $(ROB_STORAGE_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(ROB_STORAGE_TEST): $(ROB_STORAGE_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_rob_storage_tb -o $@ $(ROB_STORAGE_SRCS)'

# Compile and run the ROB completion-writeback regression.
test-rob-completion: $(ROB_COMPLETION_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(ROB_COMPLETION_TEST): $(ROB_COMPLETION_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_rob_completion_tb -o $@ $(ROB_COMPLETION_SRCS)'

# Compile and run the ROB in-order retirement and backpressure regression.
test-rob-retirement: $(ROB_RETIREMENT_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(ROB_RETIREMENT_TEST): $(ROB_RETIREMENT_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_rob_retirement_tb -o $@ $(ROB_RETIREMENT_SRCS)'

test-imm-gen: $(IMM_GEN_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(IMM_GEN_TEST): $(IMM_GEN_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_imm_gen_tb -o $@ $(IMM_GEN_SRCS)'

test-decoder: $(DECODER_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(DECODER_TEST): $(DECODER_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_decoder_tb -o $@ $(DECODER_SRCS)'

# Run the decoder simulation, lint its RTL and testbench, and verify that the
# synthesizable decoder hierarchy passes Yosys structural checks.
check-decoder: test-decoder lint-decoder synth-decoder

lint-decoder:
	bash -c '$(ENV_SETUP) \
		$(VERILATOR) --lint-only --timing -Wall --Wno-fatal $(DECODER_SRCS)'

synth-decoder:
	bash -c '$(ENV_SETUP) \
		$(YOSYS) -q -p "read_verilog -sv rtl/pkg/rv32_pkg.sv rtl/frontend/rv32_decoder.sv; \
		hierarchy -check -top rv32_decoder; proc; opt; check"'

test-branch-unit: $(BRANCH_UNIT_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(BRANCH_UNIT_TEST): $(BRANCH_UNIT_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_branch_unit_tb -o $@ $(BRANCH_UNIT_SRCS)'

test-hazard-unit: $(HAZARD_UNIT_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(HAZARD_UNIT_TEST): $(HAZARD_UNIT_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_hazard_unit_tb -o $@ $(HAZARD_UNIT_SRCS)'

test-forwarding-unit: $(FORWARDING_UNIT_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(FORWARDING_UNIT_TEST): $(FORWARDING_UNIT_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_forwarding_unit_tb -o $@ $(FORWARDING_UNIT_SRCS)'

test-lsu: $(LSU_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(LSU_TEST): $(LSU_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_lsu_tb -o $@ $(LSU_SRCS)'

# Three-stage Radix-4 Booth/Wallace multiplier regression.
test-multiplier: $(MULTIPLIER_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(MULTIPLIER_TEST): $(MULTIPLIER_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_multiplier_tb -o $@ $(MULTIPLIER_SRCS)'

check-multiplier: test-multiplier lint-multiplier synth-multiplier

lint-multiplier:
	bash -c '$(ENV_SETUP) \
		$(VERILATOR) --lint-only --timing -Wall --Wno-fatal $(MULTIPLIER_SRCS)'

synth-multiplier:
	bash -c '$(ENV_SETUP) \
		$(YOSYS) -q -p "read_verilog -sv rtl/pkg/rv32_pkg.sv rtl/backend/rv32_multiplier.sv; \
		hierarchy -check -top rv32_multiplier; proc; opt; check"'

# 32-cycle Radix-2 restoring divider regression.
test-divider: $(DIVIDER_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(DIVIDER_TEST): $(DIVIDER_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_divider_tb -o $@ $(DIVIDER_SRCS)'

check-divider: test-divider lint-divider synth-divider

lint-divider:
	bash -c '$(ENV_SETUP) \
		$(VERILATOR) --lint-only --timing -Wall --Wno-fatal $(DIVIDER_SRCS)'

synth-divider:
	bash -c '$(ENV_SETUP) \
		$(YOSYS) -q -p "read_verilog -sv rtl/pkg/rv32_pkg.sv rtl/backend/rv32_divider.sv; \
		hierarchy -check -top rv32_divider; proc; opt; check"'

compile-reference-core: $(REFERENCE_CORE_TEST)

test-reference-core: $(REFERENCE_CORE_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(REFERENCE_CORE_TEST): $(REFERENCE_CORE_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_reference_core_tb -o $@ $(REFERENCE_CORE_SRCS)'

test-reference-core-trap: $(REFERENCE_CORE_TRAP_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(REFERENCE_CORE_TRAP_TEST): $(REFERENCE_CORE_TRAP_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_reference_core_trap_tb -o $@ $(REFERENCE_CORE_TRAP_SRCS)'

test-reference-core-reset-pc: $(REFERENCE_CORE_RESET_PC_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(REFERENCE_CORE_RESET_PC_TEST): $(REFERENCE_CORE_RESET_PC_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_reference_core_reset_pc_tb -o $@ $(REFERENCE_CORE_RESET_PC_SRCS)'

check-reference-core: test-reference-core test-reference-core-trap test-reference-core-reset-pc lint-reference-core synth-reference-core

lint-reference-core:
	bash -c '$(ENV_SETUP) \
		$(VERILATOR) --lint-only --timing -Wall --Wno-fatal --top-module rv32_reference_core_tb $(REFERENCE_CORE_SRCS)'
	bash -c '$(ENV_SETUP) \
		$(VERILATOR) --lint-only --timing -Wall --Wno-fatal --top-module rv32_reference_core_trap_tb $(REFERENCE_CORE_TRAP_SRCS)'
	bash -c '$(ENV_SETUP) \
		$(VERILATOR) --lint-only --timing -Wall --Wno-fatal --top-module rv32_reference_core_reset_pc_tb $(REFERENCE_CORE_RESET_PC_SRCS)'

synth-reference-core:
	bash -c '$(ENV_SETUP) \
		$(YOSYS) -q -p "read_verilog -sv $(REFERENCE_CORE_RTL_SRCS); \
		hierarchy -check -top rv32_reference_core; proc; opt; check"'

compile-pipeline-core: $(PIPELINE_CORE_COMPILE)

test-pipeline-core: $(PIPELINE_CORE_COMPILE)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(PIPELINE_CORE_COMPILE): $(PIPELINE_CORE_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_pipeline_core_tb -o $@ $(PIPELINE_CORE_SRCS)'

compile-pipeline-hazard: $(PIPELINE_HAZARD_COMPILE)

test-pipeline-hazard: $(PIPELINE_HAZARD_COMPILE)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(PIPELINE_HAZARD_COMPILE): $(PIPELINE_HAZARD_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_pipeline_hazard_tb -o $@ $(PIPELINE_HAZARD_SRCS)'

compile-pipeline-forwarding: $(PIPELINE_FORWARDING_COMPILE)

test-pipeline-forwarding: $(PIPELINE_FORWARDING_COMPILE)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(PIPELINE_FORWARDING_COMPILE): $(PIPELINE_FORWARDING_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_pipeline_forwarding_tb -o $@ $(PIPELINE_FORWARDING_SRCS)'

compile-pipeline-control-flow: $(PIPELINE_CONTROL_FLOW_COMPILE)

test-pipeline-control-flow: $(PIPELINE_CONTROL_FLOW_COMPILE)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(PIPELINE_CONTROL_FLOW_COMPILE): $(PIPELINE_CONTROL_FLOW_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_pipeline_control_flow_tb -o $@ $(PIPELINE_CONTROL_FLOW_SRCS)'

compile-pipeline-memory: $(PIPELINE_MEMORY_COMPILE)

test-pipeline-memory: $(PIPELINE_MEMORY_COMPILE)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(PIPELINE_MEMORY_COMPILE): $(PIPELINE_MEMORY_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_pipeline_memory_tb -o $@ $(PIPELINE_MEMORY_SRCS)'

compile-pipeline-muldiv: $(PIPELINE_MULDIV_COMPILE)

test-pipeline-muldiv: $(PIPELINE_MULDIV_COMPILE)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(PIPELINE_MULDIV_COMPILE): $(PIPELINE_MULDIV_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_pipeline_muldiv_tb -o $@ $(PIPELINE_MULDIV_SRCS)'

compile-pipeline-trap: $(PIPELINE_TRAP_COMPILE)

test-pipeline-trap: $(PIPELINE_TRAP_COMPILE)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(PIPELINE_TRAP_COMPILE): $(PIPELINE_TRAP_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_pipeline_trap_tb -o $@ $(PIPELINE_TRAP_SRCS)'

check-pipeline: test-hazard-unit test-forwarding-unit test-pipeline-core test-pipeline-hazard test-pipeline-forwarding test-pipeline-control-flow test-pipeline-memory test-pipeline-muldiv test-pipeline-trap

compile-core-differential: $(CORE_DIFFERENTIAL_COMPILE)

test-core-differential: $(CORE_DIFFERENTIAL_COMPILE)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(CORE_DIFFERENTIAL_COMPILE): $(CORE_DIFFERENTIAL_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_core_differential_tb -o $@ $(CORE_DIFFERENTIAL_SRCS)'

compile-ooo-differential: $(OOO_DIFFERENTIAL_COMPILE)

test-ooo-differential: $(OOO_DIFFERENTIAL_COMPILE)
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=mixed'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=control_flow'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=memory_widths'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=rv32m_edges'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=illegal_instructions'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=load_misaligned'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=store_misaligned'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=load_access_fault'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=store_access_fault'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=rv32i_alu_edges'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=branch_dependency_edges'

$(OOO_DIFFERENTIAL_COMPILE): $(OOO_DIFFERENTIAL_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_ooo_differential_tb -o $@ $(OOO_DIFFERENTIAL_SRCS)'

compile-ooo-l1-differential: $(OOO_L1_DIFFERENTIAL_COMPILE)

test-ooo-l1-differential: $(OOO_L1_DIFFERENTIAL_COMPILE)
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=mixed'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=control_flow'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=memory_widths'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=rv32m_edges'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=illegal_instructions'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=load_misaligned'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=store_misaligned'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=load_access_fault'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=store_access_fault'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=rv32i_alu_edges'
	bash -c '$(ENV_SETUP) $(VVP) $< +TEST=branch_dependency_edges'

$(OOO_L1_DIFFERENTIAL_COMPILE): $(OOO_L1_DIFFERENTIAL_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -DRV32_OOO_DIFF_L1 -s rv32_ooo_differential_tb -o $@ $(OOO_L1_DIFFERENTIAL_SRCS)'

compile-icache: $(ICACHE_COMPILE)

test-icache: $(ICACHE_COMPILE)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(ICACHE_COMPILE): $(ICACHE_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_icache_tb -o $@ $(ICACHE_SRCS)'

compile-ooo-fetch-stream: $(OOO_FETCH_STREAM_TEST)

test-ooo-fetch-stream: $(OOO_FETCH_STREAM_TEST)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(OOO_FETCH_STREAM_TEST): $(OOO_FETCH_STREAM_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_ooo_fetch_stream_tb -o $@ $(OOO_FETCH_STREAM_SRCS)'

compile-pipeline-l1: $(PIPELINE_L1_COMPILE)

test-pipeline-l1: $(PIPELINE_L1_COMPILE)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(PIPELINE_L1_COMPILE): $(PIPELINE_L1_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_pipeline_l1_tb -o $@ $(PIPELINE_L1_SRCS)'

compile-dcache: $(DCACHE_COMPILE)

test-dcache: $(DCACHE_COMPILE)
	bash -c '$(ENV_SETUP) $(VVP) $<'

$(DCACHE_COMPILE): $(DCACHE_SRCS)
	mkdir -p $(BUILD_DIR)
	bash -c '$(ENV_SETUP) \
		$(IVERILOG) -g2012 -Wall -s rv32_dcache_tb -o $@ $(DCACHE_SRCS)'

tools:
	bash -c '$(ENV_SETUP) \
		printf "iverilog: " && command -v $(IVERILOG) && \
		printf "vvp:      " && command -v $(VVP) && \
		printf "verilator: " && command -v $(VERILATOR) && \
		printf "yosys:     " && command -v $(YOSYS)'

clean:
	rm -f $(OOO_FETCH_STREAM_TEST)
	rm -f $(FETCH_QUEUE_TEST) $(OOO_FRONTEND_TEST) $(RENAME_DISPATCH_TEST) $(OOO_ISSUE_STAGE_TEST) $(OOO_COMPLETION_BUFFER_TEST) $(CDB_ARBITER_TEST) $(OOO_MULTIPLIER_TEST) $(OOO_DIVIDER_TEST) $(OOO_LSU_TEST) $(OOO_RV32M_TEST) $(OOO_INTEGER_TEST) $(OOO_CORE_TEST) $(OOO_MEMORY_TEST) $(OOO_L1_TEST) $(OOO_BENCHMARK_TEST) $(ISSUE_QUEUE_TEST)
	rm -f $(ALU_TEST) $(REGFILE_TEST) $(PHYS_REGFILE_TEST) $(RENAME_MAP_TEST) $(FREE_LIST_TEST) $(ROB_TEST) $(ROB_STORAGE_TEST) $(ROB_COMPLETION_TEST) $(ROB_RETIREMENT_TEST) $(IMM_GEN_TEST) $(DECODER_TEST) \
		$(BRANCH_UNIT_TEST) $(HAZARD_UNIT_TEST) $(FORWARDING_UNIT_TEST) $(LSU_TEST) $(MULTIPLIER_TEST) $(DIVIDER_TEST) $(REFERENCE_CORE_TEST) $(REFERENCE_CORE_TRAP_TEST) $(REFERENCE_CORE_RESET_PC_TEST) $(PIPELINE_CORE_COMPILE) $(PIPELINE_HAZARD_COMPILE) $(PIPELINE_FORWARDING_COMPILE) $(PIPELINE_CONTROL_FLOW_COMPILE) $(PIPELINE_MEMORY_COMPILE) $(PIPELINE_MULDIV_COMPILE) $(PIPELINE_TRAP_COMPILE) $(CORE_DIFFERENTIAL_COMPILE) $(OOO_DIFFERENTIAL_COMPILE) $(OOO_L1_DIFFERENTIAL_COMPILE) $(ICACHE_COMPILE) $(PIPELINE_L1_COMPILE) $(DCACHE_COMPILE)
