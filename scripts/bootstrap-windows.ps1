# 从 GitHub Release 下载并安装增强版 dsh-purge 的 Windows 引导脚本
# 用法：
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\bootstrap-windows.ps1 -Repo eba-boop/dsh-purge-enh -DshExe "C:\...\DeepSeek Harness.exe"
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\bootstrap-windows.ps1 -BundleUrl "https://.../dsh-purge-enh-bundle.zip" -Sha256 "<hash>"
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\bootstrap-windows.ps1 -BundleZip "C:\path\dsh-purge-enh-bundle.zip"
[CmdletBinding()]
param(
  [string]$Repo = '',
  [string]$BundleUrl = '',
  [string]$BundleZip = '',
  [string]$Sha256 = '',
  [string]$DshHome = (Join-Path $env:USERPROFILE '.dsh'),
  [string]$Profile = 'desktop',
  [string]$DshBin = '',
  [string]$NodeExe = '',
  [string]$DshExe = '',
  [switch]$NoLaunch,
  [switch]$SkipPluginInstall
)

$ErrorActionPreference = 'Stop'
function Get-Sha256([string]$path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant() }

$work = $null
try {
  $zip = ''
  if ($BundleZip) {
    if (-not (Test-Path -LiteralPath $BundleZip)) { throw "BundleZip 不存在：$BundleZip" }
    $zip = (Resolve-Path -LiteralPath $BundleZip).Path
  } else {
    if (-not $BundleUrl) {
      if (-not $Repo) { throw '需要 -Repo eba-boop/dsh-purge-enh，或 -BundleUrl，或 -BundleZip' }
      $headers = @{ 'User-Agent' = 'dsh-purge-enh-bootstrap'; 'Accept' = 'application/vnd.github+json' }
      $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/latest" -Headers $headers
      $asset = $release.assets | Where-Object { $_.name -eq 'dsh-purge-enh-bundle.zip' } | Select-Object -First 1
      if (-not $asset) { throw "Release $($release.tag_name) 中未找到资产 dsh-purge-enh-bundle.zip" }
      $BundleUrl = $asset.browser_download_url
      if (-not $Sha256 -and $asset.digest -match '^sha256:([0-9a-fA-F]{64})$') { $Sha256 = $Matches[1].ToLowerInvariant() }
      if (-not $Sha256) {
        $sumAsset = $release.assets | Where-Object { $_.name -eq 'SHA256SUMS.txt' } | Select-Object -First 1
        if ($sumAsset) {
          $sumText = (Invoke-WebRequest -Uri $sumAsset.browser_download_url -UseBasicParsing).Content
          $line = ($sumText -split "`n" | Where-Object { $_ -match 'dsh-purge-enh-bundle\.zip' } | Select-Object -First 1)
          if ($line -and ($line -match '^([0-9a-fA-F]{64})')) { $Sha256 = $Matches[1].ToLowerInvariant() }
        }
      }
      if (-not $Sha256) { throw 'Release 没有可用的 SHA256（asset.digest / SHA256SUMS.txt）；请用 -Sha256 指定。' }
    }
    $work = Join-Path $env:TEMP ('dsh-purge-enh-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    $zip = Join-Path $work 'dsh-purge-enh-bundle.zip'
    Write-Host "下载：$BundleUrl"
    Invoke-WebRequest -Uri $BundleUrl -OutFile $zip -UseBasicParsing
  }

  if ($Sha256) {
    $actual = Get-Sha256 $zip
    if ($actual -ne $Sha256.ToLowerInvariant()) { throw "SHA256 不匹配：expected=$Sha256 actual=$actual" }
    Write-Host "SHA256 校验通过：$actual"
  } else {
    Write-Host '[warn] 未提供 SHA256，跳过完整性校验；发布时应提供 SHA256SUMS.txt 或 -Sha256。'
  }

  if (-not $work) {
    $work = Join-Path $env:TEMP ('dsh-purge-enh-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path $work | Out-Null
  }
  $extract = Join-Path $work 'bundle'
  Expand-Archive -LiteralPath $zip -DestinationPath $extract -Force
  $installer = Join-Path $extract 'install-local-files.ps1'
  if (-not (Test-Path -LiteralPath $installer)) { throw '移植包内缺少 install-local-files.ps1' }

  $psArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $installer, '-DshHome', $DshHome, '-Profile', $Profile)
  if ($DshBin) { $psArgs += @('-DshBin', $DshBin) }
  if ($NodeExe) { $psArgs += @('-NodeExe', $NodeExe) }
  if ($SkipPluginInstall) { $psArgs += '-SkipPluginInstall' }
  & powershell.exe @psArgs
  if ($LASTEXITCODE -ne 0) { throw "install-local-files.ps1 退出码 $LASTEXITCODE；请按上面的提示处理后重跑。" }

  if (-not $NoLaunch) {
    $candidates = @(
      (Join-Path $env:ProgramFiles 'DeepSeek Harness\DeepSeek Harness.exe'),
      (Join-Path ${env:ProgramFiles(x86)} 'DeepSeek Harness\DeepSeek Harness.exe'),
      (Join-Path $env:LOCALAPPDATA 'Programs\DeepSeek Harness\DeepSeek Harness.exe')
    )
    if (-not $DshExe) {
      foreach ($c in $candidates) { if ($c -and (Test-Path -LiteralPath $c)) { $DshExe = $c; break } }
    }
    if ($DshExe -and (Test-Path -LiteralPath $DshExe)) {
      Write-Host "启动 DSH：$DshExe"
      Start-Process -FilePath $DshExe
    } else {
      Write-Host '未自动找到 DeepSeek Harness.exe；请手动启动 DSH，或用 -DshExe 指定完整路径。'
    }
  }
} finally {
  if ($work -and (Test-Path -LiteralPath $work)) { Remove-Item -Recurse -Force -LiteralPath $work -ErrorAction SilentlyContinue }
}
