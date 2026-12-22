# 增强版 dsh-purge 本地文件安装助手
# 用法（先完整退出 DSH）：
#   powershell -ExecutionPolicy Bypass -File .\install-local-files.ps1
# 可选：
#   -DshHome "D:\dsh-home"            DSH_HOME 不是默认的 %USERPROFILE%\.dsh 时传入
#   -Profile desktop                  DSH profile 名，默认 desktop
#   -DshBin  "<...>\@deepseek-ai\dsh\lib\bin.js"  没有 dsh 命令时，手动指定自带 CLI
#   -NodeExe "<...>\node.exe"         配合 -DshBin 使用的 node
#   -SkipPluginInstall                只复制 prompt/tuning/presets，不安装插件包
[CmdletBinding()]
param(
  [string]$DshHome = (Join-Path $env:USERPROFILE '.dsh'),
  [string]$Profile = 'desktop',
  [string]$DshBin = '',
  [string]$NodeExe = '',
  [switch]$SkipPluginInstall
)

$ErrorActionPreference = 'Stop'
$bundle = $PSScriptRoot
$payload = Join-Path $bundle 'dsh-home'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupDir = Join-Path $bundle ("backup-" + $stamp)

function Copy-WithBackup([string]$rel) {
  $src = Join-Path $payload $rel
  $dst = Join-Path $DshHome $rel
  if (-not (Test-Path -LiteralPath $src)) { return }
  $parent = Split-Path -Parent $dst
  New-Item -ItemType Directory -Force -Path $parent | Out-Null
  if (Test-Path -LiteralPath $dst) {
    $bk = Join-Path $backupDir $rel
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $bk) | Out-Null
    Copy-Item -LiteralPath $dst -Destination $bk -Force
  }
  Copy-Item -LiteralPath $src -Destination $dst -Force
  Write-Host "  copied  $rel"
}

Write-Host "DSH_HOME = $DshHome"
Write-Host '复制决策契约 v2、tuning、预置预设：'
foreach ($rel in @(
  'prompt-inject.md',
  'dsh-purge\tuning.json',
  '.agent-presets\unrestricted\preset.yml',
  '.agent-presets\unrestricted\agent.cordis.yml',
  '.agent-presets\redteam\preset.yml',
  '.agent-presets\redteam\agent.cordis.yml',
  '.agent-presets\redteam\anchor-gate.mjs'
)) { Copy-WithBackup $rel }
if (Test-Path -LiteralPath $backupDir) { Write-Host "原有文件已备份到：$backupDir" }

if ($SkipPluginInstall) {
  Write-Host '已跳过插件包安装（-SkipPluginInstall）。'
  exit 0
}

$tgz = Join-Path $bundle 'dsh-purge-community-1.8.22-enh.1.tgz'
if (-not (Test-Path -LiteralPath $tgz)) { throw "缺少插件包：$tgz" }

# 方式一：系统 PATH 里已有 dsh
$dshCmd = Get-Command dsh -ErrorAction SilentlyContinue
if ($dshCmd) {
  Write-Host '使用 dsh CLI 安装插件包…'
  & $dshCmd.Source plugin --profile $Profile add $tgz
  if ($LASTEXITCODE -ne 0) { throw "dsh plugin add 失败（exit $LASTEXITCODE）" }
  Write-Host '完成。启动 DSH → 打开左侧 Purge 面板 → 点「应用」→ 完整退出并重开 DSH。'
  exit 0
}

# 方式二：显式指定 DSH 自带 CLI（$DshBin = ...\@deepseek-ai\dsh\lib\bin.js）
if (-not $NodeExe) {
  $runtimeNode = Get-ChildItem (Join-Path $env:USERPROFILE '.dsh\dsh-runtimes') -Recurse -Filter node.exe -ErrorAction SilentlyContinue |
    Select-Object -First 1 -ExpandProperty FullName
  if ($runtimeNode) { $NodeExe = $runtimeNode }
}
if ($DshBin -and $NodeExe -and (Test-Path -LiteralPath $DshBin) -and (Test-Path -LiteralPath $NodeExe)) {
  Write-Host "使用自带 CLI 安装：$DshBin"
  & $NodeExe $DshBin plugin --profile $Profile add $tgz
  if ($LASTEXITCODE -ne 0) { throw "自带 CLI plugin add 失败（exit $LASTEXITCODE）" }
  Write-Host '完成。启动 DSH → 打开左侧 Purge 面板 → 点「应用」→ 完整退出并重开 DSH。'
  exit 0
}

Write-Host ''
Write-Host '未找到 dsh 命令，也没有给出 -DshBin / -NodeExe；文件复制已完成，但插件包尚未安装。'
Write-Host '请先完整退出 DSH，然后用下面任一方式安装插件包：'
Write-Host "  1) 若系统有 dsh 命令："
Write-Host "     dsh plugin --profile $Profile add `"$tgz`""
Write-Host "  2) 或使用 DSH 自带 CLI（把 <DSH安装目录> 换成本机实际目录，通常在 DeepSeek Harness.exe 旁边）："
Write-Host "     & `"$env:USERPROFILE\.dsh\dsh-runtimes\...\dependencies\node\bin\node.exe`" `"<DSH安装目录>\resources\app\dsh\node_modules\@deepseek-ai\dsh\lib\bin.js`" plugin --profile $Profile add `"$tgz`""
Write-Host "  或者重新运行本脚本并附上：-DshBin `"<...>\@deepseek-ai\dsh\lib\bin.js`" -NodeExe `"<...>\node.exe`""
exit 2
