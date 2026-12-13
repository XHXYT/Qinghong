param(
  [string]$BuildMode = 'debug'
)

$ErrorActionPreference = 'Stop'

# ohos 分支专用：module.json5 已提交 default 设备类型，无需构建期交换。
# SDK 定位与 daemon 缓存清理后走 devecocli 构建 ohos product（OpenHarmony 6.1 / API 23）。
$env:OHOS_BASE_SDK_HOME = 'D:\HUAWEI\OpenSDK'
$hvigorw = 'D:\HUAWEI\DevEco Studio\release\DevEco Studio\tools\hvigor\bin\hvigorw.js'
$nodeExe = 'D:\HUAWEI\DevEco Studio\release\DevEco Studio\tools\node\node.exe'
& $nodeExe $hvigorw --stop-daemon | Out-Null

devecocli build --product ohos --build-mode $BuildMode
if ($LASTEXITCODE -ne 0) { throw "ohos product build failed" }
