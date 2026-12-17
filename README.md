# Basalt-3060

**经过对 Basalt 源码重新编译，使其支持 3060 显卡（NVIDIA Ampere / sm_86）。**

上游 [Basalt](https://github.com/jesdga95/basalt) 只接受 Blackwell（sm_120），30 系卡连启动都会被拒绝。
本仓库是在社区 Ampere 分支基础上补齐 **sm_86 批量 prefill 的 FP8 回退内核**（上游 PR #3）后的完整可编译源码，
已在 RTX 3060 Laptop 12GB 上实机跑通 **Qwen4-35B-A3B NVFP4，256K 上下文，4 并发**。

---

## 部署方法也非常简单

1. **直接把模型下载好**（见下），全部放在同一个文件夹里；
2. 把本仓库（或发布包）解压到本机；
3. 直接让 AI 给你一键部署即可 —— 把本页和目录结构丢给任意 AI 助手，说"按 README 部署"。

可以用我提供的**消融版模型**：把模型文件全部下载好、和本仓库放在一起，然后让 AI 一键部署。
模型下载地址：

- 模型目录（消融版 Qwen4-35B-A3B NVFP4）：`D:\ModelsBasalt\Qwen4-35B-A3B-uncensored-NVFP4.basalt`
  （发布时请替换为你的公开下载链接，例如 HuggingFace / 百度网盘 / 123 云盘）
- 建议放在：`D:\ModelsBasalt\`（默认配置里就是这个路径）

> 模型与引擎分开存放：模型放 `D:\ModelsBasalt\`，引擎放 `D:\Basalt\`，源码放 `D:\Basalt-3060\`。

---

## 一键部署（Windows x64）

### 方式 A：直接用已编译好的程序（最快）

1. 下载预编译包（含已编译的 `bin\basalt.exe`、`bin\cublas*_13.dll`、`serve\`、`tools\`）：
   **[Release v0.7.2-ampere.1-3060](../../releases/latest)** → `basalt-v0.7.2-ampere.1-3060-windows-x64.zip`
   （SHA-256 见同页 `SHA256SUMS.txt`）；
2. 解压到 `D:\Basalt\`（压缩包内已是 `bin\ serve\ tools\ data\ docs\` 结构）；
3. 准备运行环境：
   - NVIDIA 驱动 R580 或更新（本机 621.47）；
   - Python 3.12：`cd D:\Basalt; uv sync` 或 `pip install -r requirements.txt`；
4. 把 `config.example.json` 改名 `basalt_config.json`，`model` 指向你的模型文件，密钥写进 `api-key.txt`；
5. 双击 `start-basalt.cmd`，等日志出现 `loaded`。

> GitHub 单文件上限 100 MB，`basalt.exe` 有 129 MB，所以程序不放仓库，放在 Release 里。

### 方式 B：自己重新编译（换卡/换 CUDA 时）

```bat
D:\Basalt-3060\build-3060.cmd
```

它会自动 `call vcvars64.bat`、配好 CUDA 13.5 与 Ninja，然后编译出 `bin\basalt.exe`。
环境要求与手动命令见 [`README-3060.md`](README-3060.md)。

---

## 配置示例（`basalt_config.json`）

```json
{
  "version": 2,
  "models": [{
    "model": "D:/ModelsBasalt/Qwen4-35B-A3B-uncensored-NVFP4.basalt",
    "alias": "qwen4",
    "aliases": ["deepseek-v4.1-flash", "deepseek4.1flsh", "deepseek-v4-pro"],
    "gpu": "0",
    "kv": "nvfp4",
    "max-context": 262144,
    "max-running": 4,
    "ple-io": "ram",
    "drafter": "dflash2",
    "spec": 8,
    "vram-reserve-mib": 700
  }],
  "engine": {
    "resident-experts": true,
    "resident-budget-gib": 21,
    "ram-reserve-mib": 2048,
    "adapt-swaps": 128
  },
  "server": { "host": "127.0.0.1", "port": 8080 }
}
```

`ple-io: ram` + `resident-experts: true` 让 **n-gram 表（10.7 GiB）与专家权重全部驻留内存/显存**，不再随机读 SSD。

---

## 实测（RTX 3060 Laptop 12GB / 驱动 621.47 / 256K / 4 并发）

| 项 | 数值 |
|---|---|
| 冷 prefill（全新 4,337 token） | **913 tok/s**（4.7 s） |
| 冷 prefill（全新 2,325 token） | **655 tok/s**（3.5 s） |
| 单流 decode | **54.3 tok/s** |
| 4 并发聚合 | **93.3 tok/s** |
| 显存占用 | 11.3 / 12.3 GiB |
| 主机内存 | 专家 10.4 GiB + n-gram 表 10.7 GiB |

> 对比：不做 sm_86 prefill 回退时，唯一可用配置（把 prompt 走 decode 窗口）冷 prefill 只有 40–46 tok/s。

---

## 仓库内容

| 路径 | 说明 |
|---|---|
| `src/` `include/` `serve/` `tools/` `cmake/` | Basalt 源码（Ampere 分支 + sm_86 补丁 + 别名补丁） |
| `bin/`（仅 Release） | 已编译的 Windows x64 可执行文件，见 **[Releases](../../releases/latest)** |
| `data/` | 专家 profile、benchmark 夹具 |
| `README-3060.md` | 构建环境、手动编译命令、关键补丁文件清单 |
| `DEPLOY.md` | 从零部署与排错步骤 |
| `build-3060.cmd` | 一键重编译脚本 |
| `start-basalt.cmd` / `stop-basalt.cmd` | 双击启停 |

### 本仓库相对上游的关键改动

1. **sm_86 FP8 prefill 回退**（上游 PR #3）
   - `src/kernels/cuda/fp8_gemm.cu`
   - `include/basalt/kernels/fp8_ampere/fp8_gemm.cuh`
   - `include/basalt/kernels/fp8_ampere/gr_up_mix.cuh`
   - `src/models/qwen4exp/prefill/kernels_body.inc`
2. **一个模型多个请求名**（`serve/`）
   - `serve/basalt_alias.py`（新增）、`serve/service.py`、`serve/server.py`、`serve/config.py`
   - 配置里 `"aliases": [...]`，`/v1/models` 仍只列一个 id

---

## 常见问题

- **启动报 `no Blackwell GPU of compute capability 12.0`**：你用的是上游原版，请用本仓库的 `bin\basalt.exe`。
- **请求时报 `fp8_a8_gemm requires sm_89 or higher`**：同样是上游原版，本仓库的补丁就是修这个。
- **加载报 commit 不足（Windows）**：加大页面文件，或把 `resident-budget-gib` 调小。
- **4 路都打满 256K 变慢**：12GB 卡的 KV 是弹性的，会向专家缓存借位；常用长对话把 `max-context` 降到 `131072`。

---

## 致谢与来源

- 上游：[jesdga95/basalt](https://github.com/jesdga95/basalt)（MIT）
- Ampere 分支：[dunkman/Basalt-Ampere](https://github.com/dunkman/Basalt-Ampere)
- sm_86 prefill 补丁：[jRodCt/Basalt-Ampere `ampere-prefill-fix`](https://github.com/jRodCt/Basalt-Ampere)（PR #3）
- 相关 issue：[dunkman/Basalt-Ampere#5](https://github.com/dunkman/Basalt-Ampere/issues/5)

本项目为社区编译分发，遵循上游 MIT 许可证。

---

**创杰AI开源** · <https://ai.baimingnet.cn>
