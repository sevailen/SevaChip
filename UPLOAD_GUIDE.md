# GitLab 安全上传指南

本文说明如何把当前 CPU 提交文件安全上传到本项目的 GitLab `Stable` 分支。官方目录规则仍以 [README.md](README.md) 为准。

## 1. 基本原则

- 提交目录中的 RTL 必须是从顶层模块 `thinpad_top` 实际可达、会参与综合和 bitstream 生成的最小闭包。
- 源码目录中存在但未被当前设计实例化的模块，不得复制到 `src/soc/`。
- 当前 CPU 是完整替换：更新设计时，应先清除提交副本中旧 CPU 的 RTL/IP 输入，再复制新 CPU 的可达闭包，不能混用两版文件。
- `.gitlab-ci.yml` 和 `run_vivado/flow/**` 是受控文件，未经维护者明确要求不得修改。
- 禁止使用 `git add .` 或 `git add -A`；只暂存经过审计的允许路径。
- 不上传凭据、Vivado 工程、日志、报告、bitstream 或其他生成物。

本文命令使用 Git Bash。先设置提交仓库路径：

```bash
REPO="C:/Users/Sevailen/Desktop/submit/preT2026104860011868"
```

## 2. 允许放置的文件

### RTL 和头文件

放入：

```text
src/soc/**
```

每个 `.v` 文件都必须至少定义一个从 `thinpad_top` 实际可达的模块。保留源码中的相对目录结构和文件名大小写。

### Xilinx IP

每个 IP 使用独立目录，只保留输入描述文件：

```text
src/soc/xilinx_ip/<ip_name>/<ip_name>.xci
```

或：

```text
src/soc/xilinx_ip/<ip_name>/<ip_name>.xcix
```

不得上传 Vivado 生成的 DCP、stub、仿真网表、VHDL、XML 或派生 XDC。

### 约束

板级和时序约束放入：

```text
run_vivado/constraints/**
```

### 其他允许内容

以下内容仅在确有需要时修改：

```text
asm/**
src/vivado_cannot/**
README.md
design.pdf
UPLOAD_GUIDE.md
```

## 3. 禁止上传的生成物

不得上传以下内容：

```text
run_vivado/project/
run_vivado/.Xil/
*.runs/
*.cache/
*.gen/
ip_user_files/
*.dcp
*_stub.v
*_stub.vhdl
*_sim_netlist.v
*_sim_netlist.vhdl
*.jou
*.log
*.pb
*.rpt
*.rpx
*.bit
*.xpr
__pycache__/
```

上传前可预览忽略文件：

```bash
git -C "$REPO" status --short --ignored --untracked-files=all
git -C "$REPO" clean -ndX
```

`git clean -ndX` 只做预览。确认路径确为生成物后再按明确路径删除；不要直接运行 `git clean -fdx`，因为它也会删除尚未跟踪的有效提交文件。

## 4. 上传前检查

### 4.1 更新远程引用

```bash
git -C "$REPO" fetch origin main Stable
git -C "$REPO" branch -vv
git -C "$REPO" status --short --branch
```

如果远程尚无 `Stable` 分支，第一条命令可能提示找不到该远程 ref；首次推送时创建即可。

### 4.2 检查改动范围

```bash
git -C "$REPO" diff --check
git -C "$REPO" diff --name-status
git -C "$REPO" diff -- .gitlab-ci.yml run_vivado/flow
```

预期：

- `git diff --check` 无输出；
- 受控文件差异为空；
- 设计改动仅出现在允许路径。

还应重新计算以 `thinpad_top` 为根的模块实例闭包，并确认：

1. 每个提交的 RTL 文件都在闭包中；
2. 没有缺失任何可达内部模块；
3. XCI 只对应实际实例化的 IP；
4. 注释中的示例实例和旧实现不算可达模块。

### 4.3 执行原有检测流程

在 Vivado 2019.2 环境中创建全新工程：

```bash
cd "$REPO"
vivado -mode batch -source run_vivado/flow/create_vivado_project.tcl
```

使用 WSL Verilator 运行模板原生 lint：

```bash
wsl -e bash -lc \
  'cd /mnt/c/Users/Sevailen/Desktop/submit/preT2026104860011868 && \
   python3 run_vivado/flow/lint_hdl.py run_vivado/project/thinpad_top.xpr'
```

预期输出：

```text
HDL lint passed.
```

执行实现和最终时序检查：

```bash
cd "$REPO"
vivado -mode batch -source run_vivado/flow/implement_design.tcl
python run_vivado/flow/check_timing.py \
  run_vivado/project/thinpad_top.runs/impl_1/timing_summary.rpt
```

必须确认：

- `impl_1 progress: 100%`；
- `route_design Complete!`；
- Failed/Unrouted Nets 均为 0；
- 最终 timing summary 的 WNS、WHS 均满足要求；
- 不使用布局或布线过程中的中间估计值代替最终报告。

生成 bitstream：

```bash
cd "$REPO"
vivado -mode batch -source run_vivado/flow/generate_bitstream.tcl
```

预期：`write_bitstream completed successfully`，并生成一个 `thinpad_top.bit`。bitstream 只用于验证，不提交到 GitLab。

验证完成后，删除 `run_vivado/project/`、Vivado 日志及 IP 派生文件；每个 IP 目录重新确认只剩 XCI/XCIX。

## 5. 创建 Stable 分支和本地提交

如果本地还没有 `Stable` 分支：

```bash
git -C "$REPO" switch -c Stable
```

只暂存允许路径：

```bash
git -C "$REPO" add -- \
  src/soc \
  run_vivado/constraints \
  UPLOAD_GUIDE.md
```

如需提交 `design.pdf` 或其他允许文档，单独执行：

```bash
git -C "$REPO" add -- design.pdf
```

逐项审计暂存区：

```bash
git -C "$REPO" diff --cached --check
git -C "$REPO" diff --cached --stat
git -C "$REPO" diff --cached --name-status
git -C "$REPO" diff --cached
```

确认没有生成物、未使用 RTL、受控 flow 修改或凭据后，创建本地提交：

```bash
git -C "$REPO" commit -m "submit: add current stable MIPS CPU"
```

## 6. 推送 Stable 分支

首次推送：

```bash
git -C "$REPO" push -u origin HEAD:Stable
```

后续仍建议使用明确目标：

```bash
git -C "$REPO" push origin HEAD:Stable
```

推送会触发在线 CI。推送后检查远程 SHA：

```bash
git -C "$REPO" fetch origin Stable
git -C "$REPO" rev-parse HEAD origin/Stable
git -C "$REPO" status --short --branch
```

本地 `HEAD` 与 `origin/Stable` 应一致。

## 7. 检查 GitLab CI

在线日志中依次确认：

1. checkout 的 commit SHA 与刚推送的 SHA 一致；
2. `HDL lint passed.`；
3. Vivado implementation 完成；
4. 路由后 Failed/Unrouted Nets 为 0；
5. 最终 timing summary 的 WNS 满足要求；
6. `write_bitstream completed successfully`；
7. 最终状态为 `Job succeeded`。

缓存复用超时、没有匹配到可选 artifact、已知非阻塞 XDC warning 不等同于 RTL 或 implementation 失败，应以最终 Job 状态和关键检测结果为准。

## 8. 出错时恢复

### 尚未提交：取消暂存但保留文件

```bash
git -C "$REPO" restore --staged -- src/soc run_vivado/constraints UPLOAD_GUIDE.md
```

### 已提交但尚未推送：撤销提交并保留修改

```bash
git -C "$REPO" reset --mixed HEAD^
```

### 已推送：创建可审计的反向提交

```bash
git -C "$REPO" revert <commit-sha>
git -C "$REPO" push origin HEAD:Stable
```

只有在明确要求改写远程分支到已知基线时，才使用绑定旧远程 SHA 的 `--force-with-lease`。禁止把无保护的 `git push --force` 作为常规恢复方式。

## 9. 最终检查清单

- [ ] 当前分支为 `Stable`。
- [ ] `src/soc/` 已完整替换旧 CPU，不混入旧版 RTL。
- [ ] 每个提交 RTL 文件至少包含一个从 `thinpad_top` 可达的模块。
- [ ] 不存在仅在注释、示例或旧实现中出现的未使用模块。
- [ ] IP 目录只包含实际使用的 XCI/XCIX。
- [ ] `.gitlab-ci.yml` 和 `run_vivado/flow/**` 没有修改。
- [ ] WSL 模板 Verilator lint 通过。
- [ ] Vivado implementation、路由、最终时序和 bitstream 全部通过。
- [ ] 已清理 project、DCP、stub、网表、日志、报告和 bitstream。
- [ ] 已逐项检查暂存区。
- [ ] 推送目标明确为远程 `Stable`。
- [ ] 在线 CI 检出的 SHA 与本地提交一致并最终成功。
