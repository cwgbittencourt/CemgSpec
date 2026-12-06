param(
    [Parameter(Mandatory=$true)][string]$PublishDir,
    [Parameter(Mandatory=$true)][string]$AssetsPath
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$deps = Get-Content -LiteralPath (Join-Path $PublishDir 'CemgSpec.deps.json') -Raw | ConvertFrom-Json
$assets = Get-Content -LiteralPath $AssetsPath -Raw | ConvertFrom-Json
$folders = @($assets.packageFolders.PSObject.Properties.Name)
$runtimeLibraries = @($deps.libraries.PSObject.Properties.Name | Where-Object { $_ -match '^runtimepack\.Microsoft\.(NETCore|AspNetCore)\.App\.Runtime\.win-x64/' })
if ($runtimeLibraries.Count -ne 2) { throw 'Esperados os dois runtimepacks win-x64 no publish.' }
$records = @()
foreach ($library in $runtimeLibraries) {
    $parts = $library -split '/'
    $id = $parts[0] -replace '^runtimepack\.', ''
    $version = $parts[1]
    $relative = "$($id.ToLowerInvariant())\$version\$($id.ToLowerInvariant()).$version.nupkg"
    $package = @($folders | ForEach-Object { Join-Path $_ $relative } | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1)
    if ($package.Count -ne 1) { throw "Pacote oficial nao localizado no cache NuGet: $library" }
    $archive = [IO.Compression.ZipFile]::OpenRead($package[0])
    try {
        foreach ($notice in @('LICENSE.txt','THIRD-PARTY-NOTICES.txt')) {
            $entries = @($archive.Entries | Where-Object { $_.FullName -ieq $notice })
            if ($entries.Count -ne 1 -or $entries[0].Length -eq 0) { throw "Aviso ausente ou ambiguo: $library/$notice" }
            $destination = Join-Path $PublishDir "runtime-licenses\$id\$version\$notice"
            New-Item -ItemType Directory -Path (Split-Path $destination) -Force | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entries[0], $destination, $true)
            $records += [pscustomobject]@{
                package=$id; version=$version
                packageUrl="https://api.nuget.org/v3-flatcontainer/$($id.ToLowerInvariant())/$version/$($id.ToLowerInvariant()).$version.nupkg"
                packageSha256=(Get-FileHash -LiteralPath $package[0]).Hash.ToLowerInvariant()
                entry=$entries[0].FullName
                path=$destination.Substring($PublishDir.Length+1).Replace('\','/')
                sha256=(Get-FileHash -LiteralPath $destination).Hash.ToLowerInvariant()
            }
        }
    } finally { $archive.Dispose() }
}
$records | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $PublishDir 'runtime-licenses\manifest.json') -Encoding UTF8
Write-Host 'Licencas e avisos dos dois runtimepacks incluidos a partir dos pacotes NuGet efetivamente publicados.'
