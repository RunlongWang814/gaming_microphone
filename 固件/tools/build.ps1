# build.ps1 - 用 STM32CubeIDE 2.1 自带的 gcc / cmake / ninja 编译固件。
# 用法（PowerShell）：
#   powershell -ExecutionPolicy Bypass -File C:\stm32\gaming_mic_fw\tools\build.ps1            # Debug
#   powershell -ExecutionPolicy Bypass -File C:\stm32\gaming_mic_fw\tools\build.ps1 Release    # Release
# 一定要在 C:\stm32\gaming_mic_fw（指向仓库“固件”文件夹的目录联接）里编译，路径里不能有中文。
param([string]$Preset = "Debug")

$plugins = "C:\ST\STM32CubeIDE_2.1.0\STM32CubeIDE\plugins"
$gcc   = (Get-ChildItem $plugins -Directory -Filter "*gnu-tools-for-stm32*.win32_*" | Select-Object -Last 1).FullName + "\tools\bin"
$cmake = (Get-ChildItem $plugins -Directory -Filter "*externaltools.cmake.win32_*" | Select-Object -Last 1).FullName + "\tools\bin"
$ninja = (Get-ChildItem $plugins -Directory -Filter "*externaltools.ninja.win32_*" | Select-Object -Last 1).FullName + "\tools\bin"
$env:PATH = "$gcc;$cmake;$ninja;$env:PATH"

Set-Location "C:\stm32\gaming_mic_fw"
cmake --preset $Preset
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
cmake --build --preset $Preset
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
arm-none-eabi-objcopy -O ihex "build\$Preset\gaming_mic_fw.elf" "build\$Preset\gaming_mic_fw.hex"
arm-none-eabi-size "build\$Preset\gaming_mic_fw.elf"
Write-Host "HEX: C:\stm32\gaming_mic_fw\build\$Preset\gaming_mic_fw.hex"
