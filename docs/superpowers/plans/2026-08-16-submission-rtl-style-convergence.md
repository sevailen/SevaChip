# Submission RTL Style Convergence Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Preserve the current CPU behavior while removing obsolete top-level code and converting internal RTL identifiers to lower camel case with only necessary explanatory comments.

**Architecture:** Work in three dependency-ordered batches. First clean `thinpad_top` and rename the SoC peripheral/UART/SRAM fabric; then rename the core wrapper and all connected pipeline interfaces; finally run a compact static closure check and, when available, HDL lint in an external mirror. Board ports, generated IP ports, macros, parameters, and synthesis attributes are protected contracts.

**Tech Stack:** Verilog RTL, Python one-line/static scans, existing Vivado Tcl flow, Verilator or Vivado when available, Git working tree without staging or committing.

## Global Constraints

- Modify only `src/soc/**` for RTL cleanup; preserve `run_vivado/constraints/**`, `run_vivado/flow/**`, `.gitlab-ci.yml`, README, and CPU behavior.
- Keep `thinpad_top` and every official board port, including `clk_50M`, `clk_11M0592`, `base_ram_*`, `ext_ram_*`, `flash_*`, `video_*`, `touch_btn`, `clock_btn`, `reset_btn`, `leds`, and `dpy*`.
- Keep Xilinx IP/module and generated-port names exactly: `pll_example`, `icache_tag`, `cache_bank`, `clk_in1`, `clk_out1`, `clk_out2`, `clka`, `wea`, `addra`, `dina`, `douta`, `a`, `d`, and `spo`.
- Keep all-uppercase macros, parameters, and synthesis/IP attributes such as `CPU_FREQ_HZ`, `CLK_FREQ_HZ`, `HOLDMASKWIDTH`, `IOB`, `KEEP`, and `DONT_TOUCH` unchanged.
- Convert internal lower-snake-case module names, instances, signals, ports, and named connections to lower camel case. Stage names `IF`, `IC`, `ID`, `EX`, `DC`, `MEM`, `WB`, and `STALL` remain unchanged.
- Delete only unreachable declarations and commented-out dcache, write-buffer, direct-SRAM, and demo blocks. Do not delete live state, assignments, timing attributes, or functional paths.
- Preserve short comments explaining clock/reset release, SRAM timing, cache refill/store/invalidation, pipeline stall/forwarding/branch/multiply behavior, MEM mapping, and lint/synthesis workarounds.
- Do not stage, commit, push, or place generated Vivado artifacts in the submission repository.

---

### Task 1: Clean `thinpad_top` and rename the SoC peripheral fabric

**Files:**
- Modify: `src/soc/thinpad_top.v`
- Rename and modify: `src/soc/data_access_router.v` → `src/soc/dataAccessRouter.v`
- Rename and modify: `src/soc/ext_sample_clock.v` → `src/soc/extSampleClock.v`
- Rename and modify: `src/soc/sram_ctrl.v` → `src/soc/sramCtrl.v`
- Rename and modify: `src/soc/uart_baud_ce.v` → `src/soc/uartBaudCe.v`
- Rename and modify: `src/soc/uart_controller.v` → `src/soc/uartController.v`
- Rename and modify: `src/soc/uart_rx_engine.v` → `src/soc/uartRxEngine.v`
- Rename and modify: `src/soc/uart_tx_engine.v` → `src/soc/uartTxEngine.v`
- Modify: `src/soc/serialPortBank.v`

**Interfaces:**
- Consumes the current live top-level connections.
- Produces `dataAccessRouter`, `extSampleClock`, `sramCtrl`, `uartBaudCe`, `uartController`, `uartRxEngine`, and `uartTxEngine`; all physical RAM and external UART ports retain their existing spellings and widths.

- [ ] **Step 1: Remove top-level dead source**

In `thinpad_top.v`, remove declarations and commented references for `stallreq_dcache`, `stallreq_dwb`, `drd_req`, `drd_addr`, `dreload`, `dcacheline_new`, `dwr_req`, `dwr_wstrb`, `dwr_addr`, `dwr_data`, `dwr_end`, `base_ram_*_r`, `ext_ram_*_r`, `clk_10M`, `clk_20M`, and `soc_clk`. Remove the commented dcache/write-buffer instances, old direct-SRAM assign/always blocks, `wire a`, and the LED/7-segment/UART-loopback/VGA demo blocks. Keep official board ports, PLL/reset logic, iCache store/data-read path, SRAM path, serial path, and debug-port comments.

- [ ] **Step 2: Rename live top-level internal wires**

Update every declaration and use with this exact mapping; do not rename board ports or Xilinx ports:

```text
ext_sample_locked -> extSampleLocked
reset_of_clk10M -> resetOfCpuClock
cpu_inst_en/wen/addr/wdata/rdata -> cpuInstEn/cpuInstWen/cpuInstAddr/cpuInstWdata/cpuInstRdata
cpu_data_en/wen/addr/wdata/rdata -> cpuDataEn/cpuDataWen/cpuDataAddr/cpuDataWdata/cpuDataRdata
data_target_en -> dataTargetEn
data_routed_wen/addr/wdata -> dataRoutedWen/dataRoutedAddr/dataRoutedWdata
base_data_rdata -> baseDataRdata
ext_data_rdata -> extDataRdata
data_response_is_ext -> dataResponseIsExt
stallreq_icache/iWB/data/bdata -> stallReqIcache/stallReqIcacheWrite/stallReqExtData/stallReqBaseData
icache_rdata -> icacheRdata
ird_req/ird_addr/ireload -> instructionReadReq/instructionReadAddr/instructionReload
iwr_req/iwr_wstrb/iwr_addr/iwr_data/iwr_end -> instructionWriteReq/instructionWriteStrb/instructionWriteAddr/instructionWriteData/instructionWriteEnd
bd_rdata -> baseDataRead
conf_rdata -> confRdata
```

Use clear camel-case instance names such as `clockGen`, `cpuCore`, `dataRouter`, `instructionCache`, `ramController`, and `serialPort`.

- [ ] **Step 3: Rename router, sample clock, and UART interfaces**

Apply these module/port mappings everywhere in declarations and named connections:

```text
data_access_router -> dataAccessRouter
request_en/wen/addr/wdata -> requestEn/requestWen/requestAddr/requestWdata
target_en -> targetEn
routed_wen/addr/wdata -> routedWen/routedAddr/routedWdata
base_rdata/mmio_rdata -> baseRdata/mmioRdata
response_rdata/response_is_ext -> responseRdata/responseIsExt
ext_sample_clock -> extSampleClock
clk_in/clk_out -> clkIn/clkOut
clkfb_buf/clk_shifted -> clkfbBuf/clkShifted
uart_baud_ce/uart_controller/uart_rx_engine/uart_tx_engine -> uartBaudCe/uartController/uartRxEngine/uartTxEngine
conf_en/wen/addr/wdata/rdata -> confEn/confWen/confAddr/confWdata/confRdata
write_pulse/write_data/read_pulse/read_data -> writePulse/writeData/readPulse/readData
rx_available/tx_pending/tx_command/rx_buffer -> rxAvailable/txPending/txCommand/rxBuffer
tx_busy/rx_done/rx_data -> txBusy/rxDone/rxData
baud_ce/sample_ce/bit_index/start_pending/launch_armed -> baudCe/sampleCe/bitIndex/startPending/launchArmed
```

Keep `txd`, `rxd`, `CPU_FREQ_HZ`, `CLK_FREQ_HZ`, baud timing, reset polarity, and all UART behavior unchanged.

- [ ] **Step 4: Rename SRAM internals and protect physical RAM ports**

Rename internal request/state/buffer identifiers in `sramCtrl.v` to camel case, including `instructionFillActive`, `bufferedDataBurst`, `bufferMiss`, `bufferLineHit`, `bufferRefillHit`, `bufferReadyMask`, `bufferStartOffset`, `bufferPromotionPending`, `bufferPendingOffset`, `bufferRestartPending`, `bufferReadValue`, `bufferLineData`, `bufferWordIndex`, `bufferLineValid`, and `bufferLineTag`. Keep every `base_ram_*` and `ext_ram_*` physical port unchanged. Preserve phase-shifted sampling, request arbitration, state transitions, `IOB`/`KEEP`/`DONT_TOUCH`, and a concise timing explanation.

- [ ] **Step 5: Run the batch closure scan**

Run from the repository root:

```bash
python - <<'PY'
from pathlib import Path
import re
root = Path('src/soc')
old = re.compile(r'\b(data_access_router|ext_sample_clock|sram_ctrl|uart_(?:baud_ce|controller|rx_engine|tx_engine)|stallreq_dcache|stallreq_dwb|drd_req|dwr_req|base_ram_data_r|ext_ram_data_r)\b')
snake = re.compile(r'\b[a-z][a-z0-9]*_[a-z0-9_]+\b')
protected = re.compile(r'^(?:base_ram_|ext_ram_|flash_|video_|clk_50M$|clk_11M0592$|clock_btn$|reset_btn$|touch_btn$|dip_sw$|leds$|dpy[01]$|txd$|rxd$|pll_example$|icache_tag$|cache_bank$|CPU_FREQ_HZ$|CLK_FREQ_HZ$|HOLDMASKWIDTH$)')
for path in sorted(root.rglob('*')):
    if path.suffix not in {'.v', '.vh'}: continue
    text = re.sub(r'//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\])*"', '', path.read_text(encoding='utf-8'), flags=re.S)
    stale = sorted(set(old.findall(text)))
    bad = sorted(token for token in set(snake.findall(text)) if not protected.match(token) and not token.isupper())
    if stale or bad: print(path, {'stale': stale, 'snake': bad})
PY

git diff --check
```

Expected: no stale renamed/deleted internal symbols and no new lower-snake internal names; remaining matches must be explicitly protected board/IP/macro/attribute contracts.

---

### Task 2: Rename the core wrapper and all pipeline-facing RTL interfaces

**Files:**
- Rename and modify: `src/soc/core/core_top.v` → `src/soc/core/coreTop.v`
- Modify: `src/soc/thinpad_top.v`
- Modify: `src/soc/core/pipeline.v`
- Modify: `src/soc/core/{IF.v,IC.v,ID.v,EX.v,DC.v,MEM.v,WB.v,STALL.v,iCache.v}`
- Modify: `src/soc/core/lib/{aluUnit.v,branchPredictor.v,branchUnit.v,icSlot.v,mmu.v,registerBank.v,boothMul.v,core_defs.vh,control_token.vh}`

**Interfaces:**
- Consumes the renamed SoC shell from Task 1.
- Produces `coreTop` and camel-case internal core connections while preserving all stage names, macros, widths, pipeline behavior, IP names, and board-facing behavior.

- [ ] **Step 1: Rename `core_top` and its direct top instance**

Change the module identifier and direct instance to `coreTop`. Rename the wrapper ports and every corresponding `pipeline` connection:

```text
ext_int -> extInt
inst_sram_en/wen/addr/wdata/rdata -> instSramEn/instSramWen/instSramAddr/instSramWdata/instSramRdata
data_sram_en/wen/addr/wdata/rdata -> dataSramEn/dataSramWen/dataSramAddr/dataSramWdata/dataSramRdata
ext_sram_rdata -> extSramRdata
data_response_is_ext -> dataResponseIsExt
debug_wb_pc/rf_wen/rf_wnum/rf_wdata -> debugWbPc/debugWbRfWen/debugWbRfWnum/debugWbRfWdata
```

Retain `clk`, `resetn`, `rst`, and `externalHold` where they are existing internal compatibility names; do not introduce aliases.

- [ ] **Step 2: Rename pipeline and stage ports in one connected pass**

Apply the same `instSram*`, `dataSram*`, `extSramRdata`, `dataResponseIsExt`, `debugWb*`, and `extInt` names to `pipeline.v` and all declarations/connections in IF/IC/ID/EX/DC/MEM/WB/STALL/iCache. Update both sides of each named connection together. Keep existing camel-case shared buses (`ifToIcBus`, `icToIdBus`, `idToExPayload`, `idToExToken`, `exToDcPayload`, `exToDcToken`, `dcToMemBus`, `memToWbBus`, `exToRfBus`, `dcToRfBus`, `memToRfBus`, `wbToRfBus`) unchanged.

- [ ] **Step 3: Rename remaining lower-snake internal library signals**

Use the final source scan to rename lower-snake identifiers in `aluUnit.v`, `branchPredictor.v`, `branchUnit.v`, `icSlot.v`, `mmu.v`, `registerBank.v`, `boothMul.v`, `iCache.v`, and stage files. Preserve module names that are already camelCase or uppercase, generated IP ports, Verilator lint guards, RAM attributes, and all macro names/widths in `core_defs.vh` and `control_token.vh`.

- [ ] **Step 4: Reduce comments without changing logic**

Remove historical branch-mode narratives, superseded divider notes, dead implementation descriptions, and comments that only restate declarations. Retain short comments where behavior is non-obvious, such as:

```verilog
// A load-dependent simple operation consumes registered MEM data through the short bypass path.
// Branch predictor state updates only after the EX stage resolves a branch.
// Capture store data before an external-memory stall can overwrite the live bypass source.
```

Keep comments only when they accurately describe the existing logic; do not alter expressions, state encodings, or bit slices while editing prose.

- [ ] **Step 5: Run the full source scan after the core pass**

Run the same Python scan from Task 1 and:

```bash
git diff --check
git status --short
```

Expected: no stale old module/port/dead symbols, no unprotected internal lower-snake identifiers, and no modifications outside the intended RTL/docs paths.

---

### Task 3: Perform final source closure and available HDL verification

**Files:**
- Read: `src/soc/**`, `run_vivado/flow/**`, `run_vivado/constraints/**`
- Create only outside the repository if needed: `C:/Users/Sevailen/Desktop/submission-style-final-build/`

**Interfaces:**
- Consumes the completed RTL rename and cleanup.
- Produces source-closure evidence and actual lint/build results, with unavailable tools reported explicitly.

- [ ] **Step 1: Check source inventory and forbidden generated files**

Run:

```bash
python - <<'PY'
from pathlib import Path
root = Path('.')
forbidden = {'.Xil', 'ip_user_files', 'project'}
suffixes = {'.dcp', '.bit', '.xpr', '.jou', '.log', '.rpt', '.rpx'}
found = [p for p in root.rglob('*') if p.name in forbidden or p.suffix in suffixes or '_stub.' in p.name]
assert not found, found
print('source closure passed')
PY
```

- [ ] **Step 2: Confirm controlled files are untouched**

Run:

```bash
git diff --check
git diff -- .gitlab-ci.yml run_vivado/flow
```

Expected: no whitespace errors and no diff under controlled flow files. Do not restore or discard the existing user changes in `run_vivado/constraints/thinpad_top.xdc`; report that pre-existing change separately if it remains.

- [ ] **Step 3: Run whichever HDL tool is installed**

Check availability with `command -v verilator` and `command -v vivado`. If Vivado is available, copy the repository to `C:/Users/Sevailen/Desktop/submission-style-final-build/` and run from the mirror:

```bash
vivado -mode batch -source run_vivado/flow/create_vivado_project.tcl
```

If only Verilator is available, run the project’s existing Verilator/template lint command over the source tree. If neither is available, record the exact missing executable result and rely on the static source scan; never describe an unrun HDL tool as passing.

- [ ] **Step 4: Review the final diff without staging or committing**

Run:

```bash
git status --short
git diff --stat
git diff -- src/soc
```

Confirm current functional changes, CPU frequency, board ports, generated IP names, macros, and attributes are preserved; only requested dead-code/comment/name cleanup was added; and no generated artifact entered the repository.
