param(
    [Parameter(Mandatory = $true)][string]$BaselineMsi,
    [Parameter(Mandatory = $true)][string]$CandidateMsi,
    [Parameter(Mandatory = $true)][string]$EvidenceDirectory
)

$ErrorActionPreference = 'Stop'
$baseline = (Resolve-Path -LiteralPath $BaselineMsi).Path
$candidate = (Resolve-Path -LiteralPath $CandidateMsi).Path
$evidence = [IO.Path]::GetFullPath($EvidenceDirectory)
New-Item -ItemType Directory -Path $evidence -ErrorAction Stop | Out-Null

function Get-Protection {
    $product = Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntivirusProduct |
        Where-Object displayName -Like 'Bitdefender*' | Select-Object -First 1
    $service = Get-Service -Name BDProtSrv
    if (!$product -or $service.Status -ne 'Running' -or (($product.productState -band 0xF000) -ne 0x1000)) {
        throw 'Bitdefender não está reportando proteção ativa.'
    }
    [pscustomobject]@{
        timeUtc = [DateTime]::UtcNow.ToString('o')
        product = $product.displayName
        reportedState = $product.productState
        protectionService = $service.Status.ToString()
    }
}

function Invoke-Installer([string]$operation, [string]$msi, [string]$step) {
    $log = Join-Path $evidence "$step.log"
    $arguments = "$operation `"$msi`" /qn /norestart /L*v `"$log`""
    if ($operation -eq '/i') { $arguments += ' ALLUSERS=2 MSIINSTALLPERUSER=1' }
    $process = Start-Process -FilePath (Join-Path $env:WINDIR 'System32/msiexec.exe') -ArgumentList $arguments -WindowStyle Hidden -Wait -PassThru
    if ($process.ExitCode -ne 0) {
        throw "$step retornou $($process.ExitCode). Consulte $log."
    }
}

function Assert-Installed([string]$expectedVersion) {
    $exe = Join-Path $installDir 'CemgSpec.exe'
    if (!(Test-Path -LiteralPath $exe -PathType Leaf) -or
        (Get-Item -LiteralPath $exe).VersionInfo.FileVersion -ne $expectedVersion -or
        !(Test-Path -LiteralPath $shortcut -PathType Leaf) -or
        (Test-Path -LiteralPath (Join-Path $installDir 'CemgSpec-Uninstall.exe'))) {
        throw "Arquivos instalados ou atalho incompatíveis com a versão $expectedVersion."
    }
}

function Get-MsiProperty([string]$path, [string]$name) {
    $installer = New-Object -ComObject WindowsInstaller.Installer
    $database = $installer.OpenDatabase($path, 0)
    $view = $database.OpenView("SELECT ``Value`` FROM ``Property`` WHERE ``Property`` = '$name'")
    $null = $view.Execute()
    $row = $view.Fetch()
    if (!$row) { throw "Propriedade MSI ausente: $name" }
    return [string]$row.StringData(1)
}

$installDir = Join-Path $env:LOCALAPPDATA 'Programs/CemgSpec MSI'
$shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'CemgSpec (MSI).lnk'
function Test-Registration([string]$productCode) {
    foreach ($hive in @('HKCU:', 'HKLM:')) {
        $key = Join-Path $hive "Software\Microsoft\Windows\CurrentVersion\Uninstall\$productCode"
        if (Test-Path -LiteralPath $key) { return $true }
    }
    return $false
}
$baselineCode = Get-MsiProperty $baseline 'ProductCode'
$candidateCode = Get-MsiProperty $candidate 'ProductCode'
$baselineVersion = Get-MsiProperty $baseline 'ProductVersion'
$candidateVersion = Get-MsiProperty $candidate 'ProductVersion'
if ($baselineCode -eq $candidateCode -or [version]$baselineVersion -ge [version]$candidateVersion -or
    (Get-MsiProperty $baseline 'UpgradeCode') -ne (Get-MsiProperty $candidate 'UpgradeCode')) {
    throw 'Os pacotes precisam ser versões distintas da mesma família MSI.'
}
if ((Test-Path -LiteralPath $installDir) -or (Test-Path -LiteralPath $shortcut) -or
    (Test-Registration $baselineCode) -or
    (Test-Registration $candidateCode)) {
    throw 'Já existe uma instalação MSI ou um atalho neste perfil. Use um perfil limpo.'
}

$observed = [ordered]@{
    baseline = @{ version = $baselineVersion; sha256 = (Get-FileHash -LiteralPath $baseline).Hash }
    candidate = @{ version = $candidateVersion; sha256 = (Get-FileHash -LiteralPath $candidate).Hash }
    protectionBefore = Get-Protection
    steps = [Collections.Generic.List[string]]::new()
}
try {
    Invoke-Installer /i $baseline '01-install'
    Assert-Installed "$baselineVersion.1"
    if (!(Test-Registration $baselineCode)) {
        throw 'O MSI de base não foi registrado para o usuário de teste.'
    }
    $observed.steps.Add('Install')

    Invoke-Installer /i $candidate '02-upgrade'
    Assert-Installed "$candidateVersion.1"
    if (!(Test-Registration $candidateCode)) {
        throw 'O MSI atualizado não foi registrado para o usuário de teste.'
    }
    if (Test-Registration $baselineCode) {
        throw 'A versão anterior continua registrada após atualizar.'
    }
    $observed.steps.Add('Upgrade')

    Invoke-Installer /x $candidate '03-uninstall'
    if ((Test-Path -LiteralPath (Join-Path $installDir 'CemgSpec.exe')) -or (Test-Path -LiteralPath $shortcut) -or
        (Test-Registration $candidateCode)) {
        throw 'A desinstalação deixou o executável, o atalho ou o produto registrado.'
    }
    $observed.steps.Add('Uninstall')
    $observed.protectionAfter = Get-Protection
    $observed.result = 'PASSED'
} finally {
    if (!$observed.result) { $observed.result = 'FAILED' }
    $observed | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $evidence 'result.json') -Encoding utf8
    foreach ($product in @(@($candidateCode, $candidate), @($baselineCode, $baseline))) {
        if (Test-Registration $product[0]) {
            Invoke-Installer /x $product[1] "cleanup-$($product[0])"
        }
    }
}
