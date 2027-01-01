param(
    [string]$Version,
    [string]$OutputDirectory,
    [string]$Wix = 'wix'
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$project = Join-Path $repoRoot 'CemgSpec/CemgSpec.csproj'
$repoProperties = @()
if ($Version) { $repoProperties += "-p:Version=$Version" }
$identityJson = & dotnet msbuild $project -nologo -getProperty:Version,BuildNumber,AssemblyVersion,FileVersion,InformationalVersion @repoProperties
if ($LASTEXITCODE) { throw 'Falha ao avaliar a versão do CemgSpec.' }
$identity = ($identityJson -join [Environment]::NewLine | ConvertFrom-Json).Properties
$productVersion = $identity.Version
$buildNumber = $identity.BuildNumber
$assemblyVersion = $identity.AssemblyVersion
$fileVersion = $identity.FileVersion
$informationalVersion = $identity.InformationalVersion
if ($productVersion -notmatch '^\d+\.\d+\.\d+$' -or $buildNumber -notmatch '^\d+$') {
    throw 'A versão MSI precisa ter o formato major.minor.patch e o build precisa ser numérico.'
}

if (!$OutputDirectory) { $OutputDirectory = Join-Path $PSScriptRoot "dist/$productVersion" }
$output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
New-Item -ItemType Directory -Path $output -Force | Out-Null
$work = Join-Path $output ('build-' + [guid]::NewGuid().ToString('N'))
$publishDir = Join-Path $work 'publish'
New-Item -ItemType Directory -Path $publishDir -Force | Out-Null
$icoPath = Join-Path $repoRoot 'CemgSpec/wwwroot/cemgspec.ico'
$csc = Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
$displayVersion = "$productVersion · Build $buildNumber"

function Set-ReleaseIdentity([string]$code) {
    return $code.Replace('__ASSEMBLY_VERSION__', $assemblyVersion).
        Replace('__FILE_VERSION__', $fileVersion).
        Replace('__INFORMATIONAL_VERSION__', $informationalVersion).
        Replace('__DISPLAY_VERSION__', $displayVersion)
}

& node (Join-Path $repoRoot 'tools/preview/verify.mjs')
if ($LASTEXITCODE) { throw 'A verificação dos arquivos de pré-visualização falhou.' }
$lockFile = Join-Path $work 'publish.packages.lock.json'
Copy-Item -LiteralPath (Join-Path $repoRoot 'CemgSpec/packages.lock.json') -Destination $lockFile
& dotnet publish $project -c Release -r win-x64 --self-contained true -p:PublishSingleFile=false "-p:NuGetLockFilePath=$lockFile" -o $publishDir --nologo @repoProperties
if ($LASTEXITCODE) { throw 'Falha ao publicar o CemgSpec para win-x64.' }
& (Join-Path $PSScriptRoot 'Copy-RuntimeNotices.ps1') -PublishDir $publishDir -AssetsPath (Join-Path $repoRoot 'CemgSpec/obj/project.assets.json')
& node (Join-Path $repoRoot 'tools/preview/verify.mjs') (Join-Path $publishDir 'wwwroot/lib/preview/vendor')
if ($LASTEXITCODE) { throw 'A verificação dos arquivos de pré-visualização publicados falhou.' }

Copy-Item -LiteralPath (Join-Path $repoRoot 'LICENSE') -Destination (Join-Path $publishDir 'LICENSE.txt')
Copy-Item -LiteralPath $icoPath -Destination (Join-Path $publishDir 'cemgspec.ico')
Copy-Item -LiteralPath (Join-Path $repoRoot 'tools/preview/elkjs-source.json') -Destination $publishDir
$docsOut = Join-Path $publishDir 'docs'
New-Item -ItemType Directory -Path $docsOut | Out-Null
foreach ($doc in @('GUIA_DE_USO_TELAS.md', 'apresentacao-cemg-spec.html', 'apresentacao-cemg-spec.pdf')) {
    $sourceDoc = Join-Path $repoRoot "docs/$doc"
    if (Test-Path -LiteralPath $sourceDoc -PathType Leaf) {
        Copy-Item -LiteralPath $sourceDoc -Destination $docsOut
    }
}


# --- CemgSpec-Launcher.exe ---
$launcherCs = Join-Path $work "LauncherProgram.cs"
$launcherCode = @'
using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Net.Sockets;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("CEMG Spec Launcher")]
[assembly: AssemblyDescription("Inicializador em segundo plano do CEMG Spec (sem janela de prompt)")]
[assembly: AssemblyCompany("Carlos Wagner G. Bittencourt")]
[assembly: AssemblyProduct("CEMG Spec")]
[assembly: AssemblyVersion("__ASSEMBLY_VERSION__")]
[assembly: AssemblyFileVersion("__FILE_VERSION__")]
[assembly: AssemblyInformationalVersion("__INFORMATIONAL_VERSION__")]

namespace CemgSpecLauncher
{
    public sealed class TrayContext : ApplicationContext
    {
        private readonly NotifyIcon trayIcon;
        private Process serverProcess;
        private readonly string url = "http://127.0.0.1:5187";

        public TrayContext()
        {
            var baseDir = AppDomain.CurrentDomain.BaseDirectory;
            var exePath = Path.Combine(baseDir, "CemgSpec.exe");
            var icoPath = Path.Combine(baseDir, "cemgspec.ico");

            Icon appIcon = SystemIcons.Application;
            try
            {
                if (File.Exists(icoPath)) appIcon = new Icon(icoPath);
                else appIcon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            }
            catch { }

            var menu = new ContextMenuStrip();
            var itemOpen = new ToolStripMenuItem("Abrir CEMG Spec no navegador (127.0.0.1:5187)");
            itemOpen.Font = new Font(itemOpen.Font, FontStyle.Bold);
            itemOpen.Click += (s, e) => OpenBrowser();

            var itemStop = new ToolStripMenuItem("Encerrar CEMG Spec");
            itemStop.Click += (s, e) => ExitServer();

            menu.Items.Add(itemOpen);
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add(itemStop);

            trayIcon = new NotifyIcon
            {
                Icon = appIcon,
                Text = "CEMG Spec __DISPLAY_VERSION__ (127.0.0.1:5187)",
                ContextMenuStrip = menu,
                Visible = true
            };
            trayIcon.DoubleClick += (s, e) => OpenBrowser();

            StartHiddenServer(exePath, baseDir);
        }

        private void StartHiddenServer(string exePath, string baseDir)
        {
            try
            {
                serverProcess = new Process
                {
                    StartInfo = new ProcessStartInfo
                    {
                        FileName = exePath,
                        WorkingDirectory = baseDir,
                        UseShellExecute = false,
                        CreateNoWindow = true,
                        WindowStyle = ProcessWindowStyle.Hidden
                    },
                    EnableRaisingEvents = true
                };
                serverProcess.Exited += (s, e) =>
                {
                    trayIcon.Visible = false;
                    Application.Exit();
                };
                serverProcess.Start();

                ThreadPool.QueueUserWorkItem(_ =>
                {
                    for (int i = 0; i < 30; i++)
                    {
                        if (Program.IsPortListening(5187)) break;
                        Thread.Sleep(200);
                    }
                    OpenBrowser();
                });

                trayIcon.ShowBalloonTip(
                    3000,
                    "CEMG Spec ativo em segundo plano",
                    "O CEMG Spec foi aberto no navegador sem janela de prompt. Clique neste ícone CS perto do relógio para reabrir ou encerrar.",
                    ToolTipIcon.Info);
            }
            catch (Exception ex)
            {
                MessageBox.Show("Não foi possível iniciar o CEMG Spec: " + ex.Message, "CEMG Spec", MessageBoxButtons.OK, MessageBoxIcon.Error);
                trayIcon.Visible = false;
                Environment.Exit(1);
            }
        }

        private void OpenBrowser()
        {
            try
            {
                Process.Start(new ProcessStartInfo { FileName = url, UseShellExecute = true });
            }
            catch { }
        }

        private void ExitServer()
        {
            try
            {
                trayIcon.Visible = false;
                if (serverProcess != null && !serverProcess.HasExited)
                {
                    serverProcess.Kill();
                    serverProcess.WaitForExit(2000);
                }
            }
            catch { }
            Application.Exit();
        }
    }

    public static class Program
    {
        public static bool IsPortListening(int port)
        {
            try
            {
                using (var client = new TcpClient())
                {
                    var ar = client.BeginConnect("127.0.0.1", port, null, null);
                    var ok = ar.AsyncWaitHandle.WaitOne(TimeSpan.FromMilliseconds(200));
                    if (!ok) return false;
                    client.EndConnect(ar);
                    return true;
                }
            }
            catch
            {
                return false;
            }
        }

        [STAThread]
        public static void Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            bool noBrowser = args != null && Array.Exists(args, a => string.Equals(a, "--no-browser", StringComparison.OrdinalIgnoreCase));

            if (IsPortListening(5187))
            {
                if (!noBrowser)
                {
                    try
                    {
                        Process.Start(new ProcessStartInfo { FileName = "http://127.0.0.1:5187", UseShellExecute = true });
                    }
                    catch { }
                }
                return;
            }

            Application.Run(new TrayContext());
        }
    }
}
'@
$launcherCode = Set-ReleaseIdentity $launcherCode
[System.IO.File]::WriteAllText($launcherCs, $launcherCode, (New-Object System.Text.UTF8Encoding($true)))
$launcherExe = Join-Path $publishDir "CemgSpec-Launcher.exe"
& $csc /nologo /target:winexe /optimize+ `
    "/out:$launcherExe" `
    "/win32icon:$icoPath" `
    /r:System.dll /r:System.Drawing.dll /r:System.Windows.Forms.dll `
    $launcherCs
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $launcherExe)) { throw "Falha ao compilar launcher." }
Remove-Item $launcherCs -Force -ErrorAction SilentlyContinue

$sourceCommit = & git -c "safe.directory=$repoRoot" -C $repoRoot rev-parse HEAD
if ($LASTEXITCODE) { throw 'Não foi possível identificar a revisão de origem.' }
$sourceStatus = @(& git -c "safe.directory=$repoRoot" -C $repoRoot status --porcelain)
if ($LASTEXITCODE) { throw 'Não foi possível identificar as alterações locais.' }
[ordered]@{
    sourceCommit = $sourceCommit
    workingTreeStatus = $sourceStatus
    productVersion = $productVersion
    buildNumber = $buildNumber
    fileVersion = $fileVersion
    target = 'win-x64'
    selfContained = $true
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $publishDir 'BUILD-INFO.json') -Encoding utf8

$msiName = "CemgSpec-$productVersion-win-x64.msi"
$temporaryMsi = Join-Path $work $msiName
& $Wix build -arch x64 -d "Version=$productVersion" -bindpath "payload=$publishDir" -out $temporaryMsi (Join-Path $PSScriptRoot 'CemgSpec.wxs')
if ($LASTEXITCODE -or !(Test-Path -LiteralPath $temporaryMsi -PathType Leaf)) { throw 'Falha ao gerar o MSI.' }
$msi = Join-Path $output $msiName
Copy-Item -LiteralPath $temporaryMsi -Destination $msi -Force
$sha256 = (Get-FileHash -LiteralPath $msi).Hash.ToLowerInvariant()
Set-Content -LiteralPath (Join-Path $output "$msiName.sha256") -Value "$sha256  $msiName" -Encoding ascii
Get-Item -LiteralPath $msi
