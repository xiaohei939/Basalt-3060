# D:\Basalt-3060 — RTX 3060 (sm_86) 可编译源码备份

这是 **Basalt-Ampere + PR #3（sm_86 hc_fp8 批量 prefill 回退）** 的完整源码树，已从本机实际构建并验证通过
（Qwen4-35B-A3B NVFP4，256k 上下文，4 并发）。

- 上游：<https://github.com/jesdga95/basalt>
- Ampere 分支：<https://github.com/dunkman/Basalt-Ampere>（`ampere-sm86`）
- 本树使用的补丁分支：<https://github.com/jRodCt/Basalt-Ampere> 分支 `ampere-prefill-fix`（PR #3）
- 基线版本：Basalt 0.7.2（Ampere v0.7.2-ampere.1 系列）

## 本机已验证的构建环境

| 组件 | 版本 | 路径 |
|---|---|---|
| MSVC | 19.44.35207（VS 2022 Build Tools） | `D:\VSBuildTools`（`VC\Auxiliary\Build\vcvars64.bat`） |
| CUDA | 13.5.79 | `D:\cuda\13.5`（由 NVIDIA redist 组件拼装） |
| CMake | 3.29.6 | `D:\toolchain\cmake\cmake-3.29.6-windows-x86_64\bin\cmake.exe` |
| Ninja | 1.13 | `D:\toolchain\ninja\ninja.exe` |
| Python | 3.12.16 | `D:\Basalt\.venv`（requirements.txt 与本树一致） |

## 重新编译（两步）

```bat
:: 1) 配置 + 编译（本目录下的脚本；会自己 call vcvars64）
D:\Basalt-3060\build-3060.cmd

:: 或者手动：
call "D:\VSBuildTools\VC\Auxiliary\Build\vcvars64.bat"
set PATH=D:\cuda\13.5\bin;D:\cuda\13.5\nvvm\bin\x64;D:\toolchain\ninja;%PATH%
"D:\toolchain\cmake\cmake-3.29.6-windows-x86_64\bin\cmake.exe" -S . -B build -G Ninja ^
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_CUDA_ARCHITECTURES=86 ^
  -DBASALT_MODELS=qwen4exp -DBUILD_TESTING=OFF ^
  -DCMAKE_CUDA_COMPILER=D:\cuda\13.5\bin\nvcc.exe
"D:\toolchain\cmake\cmake-3.29.6-windows-x86_64\bin\cmake.exe" --build build -j 14
```

产物在 `bin\basalt.exe`（`basalt-bench.exe`、`basalt-probe.exe`、`basalt-vision.exe` 一并生成）。
构建耗时：本机（Xeon E5-2698B v3，14 并发）约 8 分钟，448 个目标。

编译完把 `bin\*.exe` 覆盖到 `D:\Basalt\bin\`，并把本树的 `serve\`、`tools\` 同步到 `D:\Basalt\`（Python 服务端与本二进制同源）。

## 本树相对上游 PR #3 的额外改动（服务端别名）

在客户端不改 `model` 字段的前提下，让同一个模型额外响应多个名字。改动三处：

1. **`serve/basalt_alias.py`（新增）**
   - `config_extras(config_path, model_path, alias)`：按模型绝对路径匹配配置条目，读出其 `"aliases"` 列表；
   - `check_unique(...)`：两个模型抢同一个名字时给出拒绝信息。
2. **`serve/service.py`** — `served_names()` 追加 `self.extra_names`（原来的名字 + 模型文件名之后）。
3. **`serve/server.py`**
   - `check_model()` 末尾写入 `cfg["extra_names"]`；
   - 启动时调用 `check_unique` 做冲突检查；
   - `Service` 构造后 `svc.extra_names = ...`。
4. **`serve/config.py`** — 模型条目里的 `"aliases": [...]` 被识别为列表键（否则会被当成引擎开关而报错）。

客户端用法（OpenAI 兼容 `/v1/chat/completions`）：

```json
{"model": "deepseek-v4.1-flash", "messages": [...]}
```

`/v1/models` 里仍然只列出 `qwen4` 一个 id；`aliases` 是额外的路由名。

## 关键补丁文件（升级上游时要重新打）

- `src/kernels/cuda/fp8_gemm.cu` — `fp8_a8_gemm` 的 sm_86 回退分支
- `include/basalt/kernels/fp8_ampere/fp8_gemm.cuh` — 按 128 token × 64 行分块的 Ampere 内核
- `include/basalt/kernels/fp8_ampere/gr_up_mix.cuh` — hyper-connection up/mix 的 Ampere 分块内核
- `src/models/qwen4exp/prefill/kernels_body.inc` — `gr_up_mix_f8` 的 sm_86 分支
- `tests/kernels/fp8_a8_gemm_ampere_test.cu`、`tests/kernels/gr_up_mix_f8_ampere_test.cu`（可选，测试）

对应上游 issue/PR：
- <https://github.com/dunkman/Basalt-Ampere/issues/5>（sm_86 上 NVFP4 包 prefill 崩溃的根因）
- <https://github.com/dunkman/Basalt-Ampere/pull/3>（本树所用的回退补丁）

## 已验证的运行参数（D:\Basalt\basalt_config.json）

```json
{
  "version": 2,
  "models": [{
    "model": "D:/ModelsBasalt/Qwen4-35B-A3B-uncensored-NVFP4.basalt",
    "alias": "qwen4",
    "aliases": ["deepseek-v4.1-flash", "deepseek4.1flsh", "deepseek-v4-pro"],
    "gpu": "0", "kv": "nvfp4", "max-context": 262144, "max-running": 4,
    "ple-io": "ram", "drafter": "dflash2", "spec": 8, "vram-reserve-mib": 700
  }],
  "engine": { "resident-experts": true, "resident-budget-gib": 21, "ram-reserve-mib": 2048, "adapt-swaps": 128 },
  "server": { "host": "127.0.0.1", "port": 8080 }
}
```

实测（RTX 3060 Laptop 12GB）：冷 prefill 655–913 tok/s，单流 decode 54.3 tok/s，4 并发 93.3 tok/s，
显存 11.3/12.3 GiB，主机内存专家 10.4 GiB + n-gram 表 10.7 GiB（都不再从 SSD 读）。

## 注意

- 本树包含 `build\`（增量编译缓存）与 `bin\`（已编译产物），体量约 870 MB；只要源码可删这两个目录。
- `bin\` 里的 `cublas64_13.dll` / `cublasLt64_13.dll` 未复制（太大），运行时从 `D:\Basalt\bin` 或 CUDA 目录取。
- 若换 CUDA 版本，务必重新 configure（`-DCMAKE_CUDA_COMPILER=...`）。
- 这是**社区未合并分支**，不是上游支持路径；升级 Basalt 上游时需按上面"关键补丁文件"重新应用。
