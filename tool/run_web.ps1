param(
  [string]$Flutter = 'D:\flutter\flutter\bin\flutter.bat'
)

$projectRoot = Split-Path -Parent $PSScriptRoot
$dart = Join-Path (Split-Path -Parent (Split-Path -Parent $Flutter)) 'bin\cache\dart-sdk\bin\dart.exe'

if (-not (Test-Path -LiteralPath $Flutter)) {
  throw "找不到 Flutter：$Flutter"
}
if (-not (Test-Path -LiteralPath $dart)) {
  throw "找不到 Dart：$dart"
}

$proxy = Start-Process -FilePath $dart `
  -ArgumentList @('run', 'tool\twse_proxy.dart') `
  -WorkingDirectory $projectRoot `
  -WindowStyle Hidden `
  -PassThru

try {
  Start-Sleep -Seconds 1
  & $Flutter run -d chrome
} finally {
  if (-not $proxy.HasExited) {
    Stop-Process -Id $proxy.Id
  }
}
