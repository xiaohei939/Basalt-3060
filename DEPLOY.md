# DEPLOY — 从零部署 Basalt-3060

适用：Windows 10/11 x64 + NVIDIA RTX 30 系（sm_86，如 3060 / 3070 / 3080 / 3090）。
本文以 **RTX 3060 Laptop 12GB + Qwen4-35B-A3B NVFP4** 为实测对象。

---

## 0. 目录规划（建议照此摆放）

```
D:\Basalt-3060\        源码 + bin（本仓库）
D:\Basalt\             运行目录（从本仓库复制 bin/ serve/ tools/ data/ docs/）
D:\ModelsBasalt\       模型（*.basalt）
D:\cuda\13.5\          CUDA 13.5（方式 B 编译时需要；方式 A 只要 cublas64_13.dll 可加载）
```

---

## 1. 准备模型

把模型文件放进 `D:\ModelsBasalt\`，例如：

```
D:\ModelsBasalt\Qwen4-35B-A3B-uncensored-NVFP4.basalt
```

模型是单个 `.basalt` 文件（约 34 GB）。文件名可以不同，但 `basalt_config.json` 里的 `model` 必须指向它。

> 显存说明：12GB 卡放不下 34GB，引擎会把专家放内存、n-gram 表锁内存，**这是正常设计**，不是 OOM。

---

## 2. 准备 CUDA 运行库

`basalt.exe` 运行时需要 CUDA 13 的 cuBLAS：

```
cublas64_13.dll
cublasLt64_13.dll
```

两种来源，任选：

- 装 CUDA 13 工具包后，从 `C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.x\bin\x64\` 复制到 `D:\Basalt\bin\`；
- 或 `pip download nvidia-cublas --platform win_amd64 --only-binary=:all: --python-version 3.12`，解包 wheel 里的 `nvidia/cu13/bin/x86_64/*.dll` 复制到 `D:\Basalt\bin\`。

---

## 3. 准备 Python 环境（服务端）

`basalt serve` 是一个 Python HTTP 服务，需要本仓库 `requirements.txt` 里的包：

```powershell
cd D:\Basalt
# 有 uv：
uv venv --python 3.12 .venv
uv pip install --python .venv\Scripts\python.exe -r requirements.txt
# 或用系统 Python 3.12：
py -3.12 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
```

版本必须一致（numpy 2.5.3 / jinja2 3.1.6 / markupsafe 3.0.3 / regex 2026.9.10 / pyyaml 6.0.3 /
tqdm 4.70.1 / pillow 12.3.0 / pypdf 7.0.1 / psutil 7.2.2），否则服务端与引擎的握手检查会拒绝。

---

## 4. 写配置

`D:\Basalt\basalt_config.json`（照抄 README 的示例即可），并把 API 密钥单独放一处：

```
D:\Basalt\api-key.txt      # 第一行就是密钥，例如 hjy2000224
```

密钥只从命令行 `--api-key-file` 读入，不会出现在配置文件或进程列表里。

---

## 5. 启动 / 停止

```powershell
cd D:\Basalt
.\start-basalt.ps1          # 等日志出现 loaded，打印 http://127.0.0.1:8080/v1
.\stop-basalt.ps1           # 停止
```

若 PowerShell 禁止运行脚本：

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
# 或者直接双击 start-basalt.cmd（内部用 -ExecutionPolicy Bypass）
```

首次加载约 2–4 分钟（读 30 GB 权重 + 锁 10.7 GiB n-gram 表）。看到下面这行就算就绪：

```
[server] loaded   30.3GiB ... cuda0=9.2GiB ram=10.4GiB n-gram table=10.7GiB
```

---

## 6. 验证

```powershell
# /v1/models
curl -H "Authorization: Bearer <你的key>" http://127.0.0.1:8080/v1/models

# 对话
curl -s http://127.0.0.1:8080/v1/chat/completions ^
  -H "Content-Type: application/json" -H "Authorization: Bearer <你的key>" ^
  -d "{\"model\":\"qwen4\",\"messages\":[{\"role\":\"user\",\"content\":\"你好\"}],\"max_tokens\":64}"
```

`model` 可以是 `qwen4`，也可以是你配置的任一别名（如 `deepseek-v4.1-flash`）。

---

## 7. 自己编译（可选，换 CUDA/换机器时）

```bat
D:\Basalt-3060\build-3060.cmd
```

需要：

| 组件 | 版本 |
|---|---|
| Visual Studio 2022 Build Tools（MSVC 19.44+） | 含 "Desktop development with C++" |
| CUDA Toolkit | 13.0+（实测 13.5.79） |
| CMake | 3.24+（实测 3.29.6） |
| Ninja | 任意新版本 |

编译产物在 `D:\Basalt-3060\bin\`，复制到 `D:\Basalt\bin\` 即可。

---

## 8. 排错

| 现象 | 原因 | 处理 |
|---|---|---|
| `no Blackwell GPU of compute capability 12.0 is visible` | 用了上游原版二进制 | 换本仓库 `bin\basalt.exe` |
| `fp8_a8_gemm requires sm_89 or higher` | 同上（缺 sm_86 回退） | 同上 |
| `cuBLAS 13 did not load` | 缺 `cublas64_13.dll` | 见第 2 步 |
| Python 包版本不符 | 手工装错版本 | 按第 3 步的固定版本重装 |
| 加载时 commit 不足 | Windows pinned RAM 计入 commit | 加大页面文件，或调小 `resident-budget-gib` |
| 4 路 256K 变慢 | 12GB 卡 KV 弹性借位 | `max-context` 降到 131072 |
| 端口占用 | 8080 被占 | 改配置 `server.port` |

---

**创杰AI开源** · <https://ai.baimingnet.cn>
