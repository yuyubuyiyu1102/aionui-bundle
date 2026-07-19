#Requires -Version 5.1
<#
.SYNOPSIS
  下载构建所需的依赖文件到 assets/ 目录。
.DESCRIPTION
  1. 通过 GitHub API 获取 AionUI 最新 release，下载 win-x64.exe 安装包
  2. 下载 OfficeCLI win-x64.exe
  3. 已存在且大小正常的文件跳过下载
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ============================================================
# 配置
# ============================================================
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectDir = Split-Path -Parent $ScriptDir
$AssetsDir = Join-Path $ProjectDir 'assets'
$AionUIRepo = 'iOfficeAI/AionUi'
$OfficeCLIRepo = 'iOfficeAI/OfficeCLI'

# ============================================================
# 工具函数
# ============================================================

function Write-Step {
    param([string]$Message)
    Write-Host ">>> $Message" -ForegroundColor Cyan
}

function Write-OK {
    param([string]$Message)
    Write-Host "  ✓ $Message" -ForegroundColor Green
}

function Write-Skip {
    param([string]$Message)
    Write-Host "  ○ $Message" -ForegroundColor DarkGray
}

function Test-FileValid {
    param([string]$Path)
    if (-not (Test-Path $Path)) { return $false }
    # 文件小于 1MB 视为损坏
    $size = (Get-Item $Path).Length
    return $size -gt 1MB
}

function Format-FileSize {
    param([long]$Bytes)
    return '{0:N1} MB' -f ($Bytes / 1MB)
}

<#
.SYNOPSIS
  带进度条的下载函数，已存在且有效则跳过
#>
function Download-File {
    param(
        [string]$Url,
        [string]$OutputPath,
        [string]$DisplayName,
        [hashtable]$Headers = @{}
    )

    if (Test-FileValid $OutputPath) {
        $size = Format-FileSize (Get-Item $OutputPath).Length
        Write-Skip "$DisplayName 已存在 ($size)，跳过下载"
        return $true
    }

    Write-Step "正在下载 $DisplayName ..."
    Write-Host "  URL: $Url"

    try {
        Invoke-WebRequest -Uri $Url -OutFile $OutputPath -UseBasicParsing @Headers
    }
    catch {
        # 清理可能的不完整文件
        if (Test-Path $OutputPath) { Remove-Item $OutputPath -Force }
        throw
    }

    if (-not (Test-FileValid $OutputPath)) {
        $actualSize = if (Test-Path $OutputPath) { (Get-Item $OutputPath).Length } else { 0 }
        throw "下载后文件过小: $DisplayName ($actualSize bytes)，可能下载失败"
    }

    $size = Format-FileSize (Get-Item $OutputPath).Length
    Write-OK "$DisplayName 下载完成 ($size)"
    Write-Host "  路径: $OutputPath"
    return $true
}

<#
.SYNOPSIS
  从 GitHub API 获取 AionUI 最新 win-x64.exe 下载地址
#>
function Get-LatestAionUIDownload {
    $apiUrl = "https://api.github.com/repos/$AionUIRepo/releases/latest"
    $headers = @{ 'User-Agent' = 'aionui-build-script' }

    try {
        Write-Step '正在查询 AionUI 最新 release ...'
        $response = Invoke-RestMethod -Uri $apiUrl -Headers $headers

        $version = $response.tag_name
        Write-Host "  最新版本: $version"

        $asset = $response.assets | Where-Object { $_.name -match 'win-x64\.exe$' } | Select-Object -First 1

        if ($asset) {
            Write-OK "找到资产: $($asset.name) ($(Format-FileSize $asset.size))"
            return @{
                Url     = $asset.browser_download_url
                Version = $version
                Name    = $asset.name
            }
        }
        else {
            Write-Host '  未在 assets 列表中找到 win-x64.exe，使用 fallback URL' -ForegroundColor Yellow
            return $null
        }
    }
    catch {
        Write-Host "  GitHub API 请求失败: $_" -ForegroundColor Yellow
        Write-Host '  将使用 fallback URL' -ForegroundColor Yellow
        return $null
    }
}

# ============================================================
# 主流程
# ============================================================

Write-Host ''
Write-Host '========================================' -ForegroundColor Magenta
Write-Host '  AionUI 依赖文件下载工具' -ForegroundColor Magenta
Write-Host '========================================' -ForegroundColor Magenta
Write-Host ''

# 1. 确保 assets/ 目录存在
if (-not (Test-Path $AssetsDir)) {
    New-Item -ItemType Directory -Path $AssetsDir -Force | Out-Null
    Write-OK "已创建目录: $AssetsDir"
}
else {
    Write-Host "  目录已存在: $AssetsDir"
}

Write-Host ''

# 2. 下载 AionUI 安装包
$fallbackUrl = 'https://github.com/iOfficeAI/AionUi/releases/latest/download/AionUi-2.1.37-win-x64.exe'
$fallbackName = 'AionUi-2.1.37-win-x64.exe'

$info = Get-LatestAionUIDownload

if ($info) {
    $outputPath = Join-Path $AssetsDir $info.Name
    Download-File -Url $info.Url -OutputPath $outputPath -DisplayName "AionUI ($($info.Version))"
}
else {
    # Fallback: 先检查 fallback 文件名是否已存在
    $outputPath = Join-Path $AssetsDir $fallbackName
    Download-File -Url $fallbackUrl -OutputPath $outputPath -DisplayName 'AionUI (fallback)'
}

Write-Host ''

# 3. 下载 OfficeCLI
$officeCliUrl = 'https://github.com/iOfficeAI/OfficeCLI/releases/latest/download/officecli-win-x64.exe'
$officeCliPath = Join-Path $AssetsDir 'officecli-win-x64.exe'

Download-File -Url $officeCliUrl -OutputPath $officeCliPath -DisplayName 'OfficeCLI (win-x64)'

# ============================================================
# 汇总
# ============================================================
Write-Host ''
Write-Host '========================================' -ForegroundColor Magenta
Write-Host '  下载完成，assets/ 目录内容:' -ForegroundColor Magenta
Write-Host '========================================' -ForegroundColor Magenta

Get-ChildItem $AssetsDir | ForEach-Object {
    $sizeMB = '{0:N1} MB' -f ($_.Length / 1MB)
    Write-Host "  $($_.Name)  -  $sizeMB"
}

Write-Host ''
Write-Host '完毕。' -ForegroundColor Green
