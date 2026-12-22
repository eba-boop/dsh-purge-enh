# 构建增强版移植包：dist/dsh-purge-community-<Version>.tgz + dist + 上层 dsh-purge-enh-bundle.zip
# 用法（仓库根目录或任意目录）：
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\build-enh-bundle.ps1 -Version 1.8.22-enh.1
[CmdletBinding()]
param(
  [string]$Version = '1.8.22-enh.1',
  [string]$OutDir = ''
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not $OutDir) { $OutDir = Join-Path $repo 'dist' }
$OutDir = [System.IO.Path]::GetFullPath($OutDir)
$parent = Split-Path -Parent $OutDir

if (Test-Path -LiteralPath $OutDir) { Remove-Item -Recurse -Force -LiteralPath $OutDir }
$stageDir = Join-Path $OutDir '_stage'
$stage = Join-Path $stageDir 'package'
New-Item -ItemType Directory -Force -Path $stage | Out-Null

# 与上游 package.json 的 files 清单保持一致
$files = @('package.json', 'README.md', 'README.zh-CN.md', 'LICENSE', 'NOTICE.md', 'CONTRIBUTORS.md', 'AGENTS.md', 'cordis.patch.yml', 'client.js', 'icon.png', 'screenshots.json')
foreach ($f in $files) {
  $src = Join-Path $repo $f
  if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination (Join-Path $stage $f) -Force }
}
foreach ($d in @('lib', 'bin', 'docs', 'presets', 'skills', 'locale', 'scripts')) {
  $src = Join-Path $repo $d
  if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination (Join-Path $stage $d) -Recurse -Force }
}
foreach ($skip in @('lib\default-prompt-inject.md', 'lib\official-installer.source', 'scripts\redteam-setup.sh')) {
  $p = Join-Path $stage $skip
  if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
}
$skipDir = Join-Path $stage 'docs\preview\next-host'
if (Test-Path -LiteralPath $skipDir) { Remove-Item -Recurse -Force -LiteralPath $skipDir }

# 仅构建产物里改版本号（仓库 package.json 保持上游 1.8.21，便于对照上游）
$pkgPath = Join-Path $stage 'package.json'
$pkg = Get-Content -LiteralPath $pkgPath -Raw -Encoding UTF8 | ConvertFrom-Json
$pkg.version = $Version
$jsonOut = $pkg | ConvertTo-Json -Depth 50
[System.IO.File]::WriteAllText($pkgPath, $jsonOut + "`n", (New-Object System.Text.UTF8Encoding($false)))

$tgzName = "dsh-purge-community-$Version.tgz"
$tgz = Join-Path $OutDir $tgzName
Push-Location $stageDir
try {
  tar.exe -czf $tgz 'package'
  if ($LASTEXITCODE -ne 0) { throw "tar 打包失败（exit $LASTEXITCODE）" }
} finally { Pop-Location }

# 复制 dsh-home 配置载荷和本地安装助手
$packaging = Join-Path $repo 'packaging'
if (-not (Test-Path -LiteralPath (Join-Path $packaging 'dsh-home'))) { throw '缺少 packaging/dsh-home' }
Copy-Item -LiteralPath (Join-Path $packaging 'dsh-home') -Destination (Join-Path $OutDir 'dsh-home') -Recurse -Force
Copy-Item -LiteralPath (Join-Path $packaging 'install-local-files.ps1') -Destination (Join-Path $OutDir 'install-local-files.ps1') -Force
Copy-Item -LiteralPath (Join-Path $packaging '安装说明.md') -Destination (Join-Path $OutDir '安装说明.md') -Force

Remove-Item -Recurse -Force -LiteralPath $stageDir
$zip = Join-Path $parent 'dsh-purge-enh-bundle.zip'
if (Test-Path -LiteralPath $zip) { Remove-Item -Force -LiteralPath $zip }
Compress-Archive -Path (Join-Path $OutDir '*') -DestinationPath $zip -CompressionLevel Optimal
$hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
$tgzHash = (Get-FileHash -LiteralPath $tgz -Algorithm SHA256).Hash.ToLowerInvariant()
Write-Host "tgz : $tgz ($((Get-Item -LiteralPath $tgz).Length) bytes) sha256=$tgzHash"
Write-Host "zip : $zip ($((Get-Item -LiteralPath $zip).Length) bytes) sha256=$hash"
Write-Host "将 $zip 作为 Release asset 上传（资产名保持 dsh-purge-enh-bundle.zip）；可再上传 SHA256SUMS.txt 包含：`n$hash  dsh-purge-enh-bundle.zip"
