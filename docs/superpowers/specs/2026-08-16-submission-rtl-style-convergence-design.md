# 当前 CPU RTL 风格收敛设计

## 目标

在不改变当前最新 CPU 功能、时钟配置、板卡接口和 Xilinx IP 契约的前提下，使 `src/soc` 中的 RTL 更接近参考目录的组织方式：删除不可达的旧 dcache/demo 代码，内部标识符统一使用驼峰命名，并只保留必要的解释性注释。

README 中规定 `src/soc/` 为 Vivado 可直接读取的 RTL，顶层模块必须为 `thinpad_top`；因此本次处理以可综合、可提交和接口兼容为优先。

## 范围与保护规则

- 只处理当前仓库 `src/soc/**` 中的 RTL 风格和无效代码；不修改 `run_vivado/constraints/**`、`run_vivado/flow/**`、`.gitlab-ci.yml`、README 或设计功能。
- 保留顶层模块 `thinpad_top`。
- 保留所有官方板级端口名称，即时钟、按键、拨码、LED、数码管、BaseRAM、ExtRAM、直连 UART、Flash 和 VGA 端口。未连接的模板端口仍属于板卡兼容契约，不因未使用而删除。
- 保留 Xilinx IP 的模块名、生成端口名和相关约束契约，例如 `pll_example`、`icache_tag`、`cache_bank`、`clk_in1`、`clk_out1`、`clk_out2`、`clka`、`wea`、`addra`、`dina`、`douta`、`a`、`d`、`spo`。
- 保留全大写宏、参数和 Xilinx 属性名称，例如 `` `FETCHSLOTWIDTH``、`CPU_FREQ_HZ`、`CLK_FREQ_HZ`、`HOLDMASKWIDTH`、`IOB`、`KEEP`、`DONT_TOUCH` 等。
- 只把内部 RTL 模块名、实例名、内部信号名、内部端口名和命名端口连接改为 lower camel case；若某个名称是板级、IP、宏或外部流程契约，则加入保护例外，不强行改名。
- 不删除任何仍被综合路径使用的模块、状态机、赋值、时序属性或功能逻辑。

## 处理顺序

### 1. 顶层 live graph 清理

从 `thinpad_top.v` 的实际连接图出发，保留 PLL、复位同步、CPU core、数据路由、iCache、SRAM 控制器和串口配置路径。

删除已无 live reference 的内容：

- `stallreq_dcache`、`stallreq_dwb`；
- `drd_req`、`drd_addr`、`dreload`、`dcacheline_new`；
- `dwr_req`、`dwr_wstrb`、`dwr_addr`、`dwr_data`、`dwr_end`；
- 仅服务旧直连 SRAM 方案的 `base_ram_*_r`、`ext_ram_*_r` 寄存器及对应注释掉的 assign/always；
- 无用途的 `clk_10M`、`clk_20M`、`soc_clk` 等声明；
- 注释掉的 dcache、write buffer、直连 SRAM、LED/数码管、UART 回环、VGA demo 和 `Your Code` 模板块。

保留当前 iCache 的 BaseRAM 数据读通道、store adapter、SRAM 采样时钟和复位逻辑。顶层内部信号采用明确的 camelCase 名称，并同步更新所有声明、实例连接和使用点。

### 2. SoC 外围模块

按依赖顺序处理数据路由、外部采样时钟、SRAM 控制器和 UART 模块：

- `data_access_router` → `dataAccessRouter`；
- `ext_sample_clock` → `extSampleClock`；
- `sram_ctrl` → `sramCtrl`；
- `uart_baud_ce`、`uart_controller`、`uart_rx_engine`、`uart_tx_engine` 及其内部 lower snake case 名称改为 camelCase。

SRAM 控制器中的 BaseRAM/ExtRAM 物理端口保持官方名称不变。保留解释相位采样、外部 SRAM 请求来源、UART 外部 `txd`/`rxd` 契约以及必要的综合属性的短注释。

### 3. Core wrapper 与流水线

将 `core_top` 和其直接实例改为 `coreTop`，并把 wrapper、pipeline、IF/IC/ID/EX/DC/MEM/WB/STALL、iCache 及 `lib` 中的内部 lower snake case 接口统一为 camelCase。阶段模块的大写名称 `IF`、`IC`、`ID`、`EX`、`DC`、`MEM`、`WB`、`STALL` 可保留，因为它们是现有层次结构名称而非 snake case。

重命名必须以引用闭合为单位执行：每个声明、位置连接、命名端口连接、跨阶段总线和实例引用在同一批次中更新。保持流水级边界、旁路路径、分支预测、乘法 late-bind、停顿和内存响应选择逻辑完全不变。

宏定义所在的 `core_defs.vh` 和 `control_token.vh` 只做必要的注释整理，不改宏名或位宽契约。

## 注释规则

保留以下非显然行为的短注释：

- PLL 锁定后的异步复位、同步释放和时钟相位关系；
- 外部 SRAM 的采样时钟、读写时序和请求/响应保持规则；
- iCache 命中、回填、store 写回和失效脉冲的时序；
- 流水线 stall、旁路、分支预测更新、乘法结果延迟绑定等容易误改的约束；
- MEM 数据位段映射以及必要的 lint/synthesis 属性原因。

删除只描述变量名称、旧路径、历史频率、旧候选方案或已删除实现的注释。官方模板中描述板卡电气含义的端口注释保留。

## 验证策略

按分层方式验证：

1. 每个依赖批次后检查旧模块名、旧端口名、旧死符号是否仍有引用，并确认声明方向和位宽未改变。
2. 对 `src/soc/**/*.v` 和 `*.vh` 做注释/字符串剥离后的 snake case 扫描，允许保护清单中的板级端口、IP 名、宏和参数，禁止新的内部 lower snake case。
3. 执行 `git diff --check`，检查未闭合连接、重复端口和空白错误。
4. 若本机可用，运行项目已有 Verilator/HDL lint；若 Vivado 可用，在仓库外建立镜像执行项目的创建工程和 lint/综合检查，避免把生成物写入提交目录。
5. 报告工具不可用时的具体原因，不把未执行的综合或实现检查描述为已通过。

## 完成标准

- 当前 CPU 的最新功能性改动和 144 MHz 配置保持不变。
- `thinpad_top`、板级端口、Xilinx IP、宏/参数和约束接口保持兼容。
- 旧 dcache/demo/直连 SRAM 死代码不再出现在顶层 live source 中。
- 内部 RTL 命名统一为 camelCase，所有引用闭合。
- 只保留必要解释性注释。
- 分层静态检查通过；可用 HDL 工具的结果和不可用工具的限制均被明确记录。
