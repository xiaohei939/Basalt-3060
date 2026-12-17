@echo off
rem build-3060.cmd - configure + build Basalt for RTX 3060 (sm_86) with the PR #3 fp8 prefill fallback.
rem Tested on: MSVC 19.44 (D:\VSBuildTools), CUDA 13.5.79 (D:\cuda\13.5), CMake 3.29.6, Ninja.
setlocal
cd /d "%~dp0"

if not exist "D:\VSBuildTools\VC\Auxiliary\Build\vcvars64.bat" (
  echo ERROR: vcvars64.bat not found at D:\VSBuildTools\VC\Auxiliary\Build\vcvars64.bat
  exit /b 1
)
call "D:\VSBuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 ( echo ERROR: vcvars64 failed & exit /b 1 )

set "PATH=D:\cuda\13.5\bin;D:\cuda\13.5\nvvm\bin\x64;D:\toolchain\ninja;%PATH%"
set "CUDA_PATH=D:\cuda\13.5"

set "CMAKE=D:\toolchain\cmake\cmake-3.29.6-windows-x86_64\bin\cmake.exe"

echo === configure ===
"%CMAKE%" -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CUDA_ARCHITECTURES=86 -DBASALT_MODELS=qwen4exp -DBUILD_TESTING=OFF -DCMAKE_CUDA_COMPILER=D:\cuda\13.5\bin\nvcc.exe
if errorlevel 1 ( echo ERROR: configure failed & exit /b 1 )

echo === build ===
"%CMAKE%" --build build -j 14
if errorlevel 1 ( echo ERROR: build failed & exit /b 1 )

echo.
echo Built:
dir /b bin\*.exe
echo.
echo Copy bin\*.exe over D:\Basalt\bin\ and sync serve\ + tools\ to D:\Basalt\ before serving.
