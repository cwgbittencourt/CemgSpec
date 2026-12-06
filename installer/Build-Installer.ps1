param(
    [switch]$InstallLocally
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$publishDir = Join-Path $PSScriptRoot "dist\CemgSpec-win-x64"
$payloadZip = Join-Path $PSScriptRoot "dist\payload.zip"
$canonicalSetupExe = Join-Path $PSScriptRoot "dist\CemgSpec-Setup.exe"
$icoPath = Join-Path $repoRoot "CemgSpec\wwwroot\cemgspec.ico"
$csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"

# Evaluate the same MSBuild properties used by the application; no duplicate release numbers.
$identityOutput = & dotnet msbuild (Join-Path $repoRoot 'CemgSpec\CemgSpec.csproj') -nologo -getProperty:Version,BuildNumber,AssemblyVersion,FileVersion,InformationalVersion
if ($LASTEXITCODE -ne 0) { throw 'Nao foi possivel avaliar a identificacao da entrega.' }
$identity = (($identityOutput -join [Environment]::NewLine) | ConvertFrom-Json).Properties
$productVersion = [string]$identity.Version
$buildNumber = [string]$identity.BuildNumber
$assemblyVersion = [string]$identity.AssemblyVersion
$fileVersion = [string]$identity.FileVersion
$informationalVersion = [string]$identity.InformationalVersion
if ($productVersion -notmatch '^\d+\.\d+\.\d+$' -or $buildNumber -notmatch '^\d+$' -or [int]$buildNumber -gt 65534) {
    throw 'Version deve ter tres componentes numericos e BuildNumber deve estar entre 0 e 65534.'
}
$numericVersion = [version]$fileVersion
if (@($numericVersion.Major,$numericVersion.Minor,$numericVersion.Build,$numericVersion.Revision | Where-Object { $_ -lt 0 -or $_ -gt 65534 }).Count) {
    throw 'FileVersion excede os limites do formato Windows.'
}
$displayVersion = "$productVersion · Build $buildNumber"
$versionLabel = "Versão $displayVersion"
$setupExe = Join-Path $PSScriptRoot "dist\CemgSpec-Setup-$productVersion-build$buildNumber.exe"
function Set-ReleaseIdentity([string]$code) {
    $expanded = $code.Replace('__ASSEMBLY_VERSION__',$assemblyVersion).Replace('__FILE_VERSION__',$fileVersion)
    $expanded = $expanded.Replace('__INFORMATIONAL_VERSION__',$informationalVersion).Replace('__DISPLAY_VERSION__',$displayVersion)
    return $expanded.Replace('__VERSION_LABEL__',$versionLabel)
}
Write-Host "Gerando CEMG Spec — $versionLabel" -ForegroundColor Cyan

# Build must never install unless -InstallLocally was explicitly requested.
if (-not (Test-Path -LiteralPath $csc -PathType Leaf)) { throw '.NET Framework v4 x64 compiler is required.' }
$resolvedPublish = [IO.Path]::GetFullPath($publishDir)
$expectedPublish = [IO.Path]::GetFullPath((Join-Path $repoRoot 'installer\dist\CemgSpec-win-x64'))
if ($resolvedPublish -ne $expectedPublish) { throw 'Unsafe publish cleanup path.' }
& node (Join-Path $repoRoot 'tools\preview\verify.mjs')
if ($LASTEXITCODE -ne 0) { throw 'Preview integrity failed; rebuild tools/preview first.' }
if (Test-Path -LiteralPath $resolvedPublish) { Remove-Item -LiteralPath $resolvedPublish -Recurse -Force }
New-Item -ItemType Directory -Force -Path $publishDir | Out-Null

Copy-Item -LiteralPath (Join-Path $repoRoot "CemgSpec\packages.lock.json") -Destination (Join-Path $PSScriptRoot "dist\publish.packages.lock.json") -Force

Write-Host "1/4 Publicando CemgSpec Windows (win-x64, Self-Contained, Release com icone oficial)..." -ForegroundColor Cyan
dotnet publish (Join-Path $repoRoot "CemgSpec\CemgSpec.csproj") `
    -c Release `
    -r win-x64 `
    --self-contained true `
    -p:PublishSingleFile=false `
    "-p:NuGetLockFilePath=$(Join-Path $PSScriptRoot 'dist\publish.packages.lock.json')" `
    -o $publishDir `
    --nologo

if ($LASTEXITCODE -ne 0) { throw "Falha no dotnet publish; instalador nao sera gerado." }

& (Join-Path $PSScriptRoot 'Copy-RuntimeNotices.ps1') -PublishDir $publishDir -AssetsPath (Join-Path $repoRoot 'CemgSpec\obj\project.assets.json')
if (-not $?) { throw 'Falha ao coletar avisos de runtime.' }
& node (Join-Path $repoRoot 'tools\preview\verify.mjs') (Join-Path $publishDir 'wwwroot\lib\preview\vendor')
if ($LASTEXITCODE -ne 0) { throw 'Published preview integrity failed.' }

# Entregar a licenca propria junto com os avisos acessiveis pela tela Sobre.
Copy-Item (Join-Path $repoRoot "LICENSE") (Join-Path $publishDir "LICENSE.txt") -Force
$requiredNotices = @(
    "runtime-licenses\manifest.json",
    "LICENSE.txt",
    "wwwroot\licenses\MIT.txt",
    "wwwroot\licenses\THIRD-PARTY-NOTICES-DOTNET.txt",
    "wwwroot\lib\preview\vendor\THIRD-PARTY-NOTICES.txt"
)
foreach ($notice in $requiredNotices) {
    $noticePath = Join-Path $publishDir $notice
    if (-not (Test-Path -LiteralPath $noticePath -PathType Leaf)) {
        throw "Aviso obrigatorio ausente do publish: $notice"
    }
    if ((Get-Item -LiteralPath $noticePath).Length -eq 0) {
        throw "Aviso obrigatorio vazio no publish: $notice"
    }
}
# Esta verificacao nao substitui o inventario do runtime nem a conferencia EPL.

Copy-Item $icoPath (Join-Path $publishDir "cemgspec.ico") -Force

$docsOut = Join-Path $publishDir "docs"
New-Item -ItemType Directory -Force -Path $docsOut | Out-Null
foreach ($doc in @("GUIA_DE_USO_TELAS.md", "apresentacao-cemg-spec.html", "apresentacao-cemg-spec.pdf")) {
    $srcDoc = Join-Path $repoRoot "docs\$doc"
    if (Test-Path $srcDoc) { Copy-Item $srcDoc $docsOut -Force }
}

Write-Host "2/4 Compilando CemgSpec-Launcher.exe (sem janela de prompt) e CemgSpec-Uninstall.exe..." -ForegroundColor Cyan

# --- CemgSpec-Launcher.exe ---
$launcherCs = Join-Path $PSScriptRoot "dist\LauncherProgram.cs"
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

# --- CemgSpec-Uninstall.exe ---
$uninstallCs = Join-Path $PSScriptRoot "dist\UninstallProgram.cs"
$uninstallCode = @'
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Desinstalador do CemgSpec")]
[assembly: AssemblyDescription("Desinstalador oficial do CemgSpec")]
[assembly: AssemblyCompany("Carlos Wagner G. Bittencourt")]
[assembly: AssemblyProduct("CemgSpec")]
[assembly: AssemblyVersion("__ASSEMBLY_VERSION__")]
[assembly: AssemblyFileVersion("__FILE_VERSION__")]
[assembly: AssemblyInformationalVersion("__INFORMATIONAL_VERSION__")]

namespace CemgSpecUninstall
{
    public static class Program
    {
        [STAThread]
        public static void Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            bool quiet = args != null && Array.Exists(args, a => string.Equals(a, "--quiet", StringComparison.OrdinalIgnoreCase) || string.Equals(a, "/S", StringComparison.OrdinalIgnoreCase));

            if (!quiet)
            {
                var confirm = MessageBox.Show(
                    "Deseja desinstalar o CemgSpec do seu computador?\n\n(Seus projetos auditados e relatórios salvos não serão afetados.)",
                    "Desinstalar CemgSpec",
                    MessageBoxButtons.YesNo,
                    MessageBoxIcon.Question);
                if (confirm != DialogResult.Yes) return;
            }

            string installDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "CemgSpec");

            foreach (var procName in new[] { "CemgSpec-Launcher", "CemgSpec" })
            {
                foreach (var p in Process.GetProcessesByName(procName))
                {
                    try { p.Kill(); p.WaitForExit(3000); } catch { }
                }
            }

            try
            {
                var desktopLnk = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "CemgSpec.lnk");
                if (File.Exists(desktopLnk)) File.Delete(desktopLnk);
            }
            catch { }

            try
            {
                var startMenuDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "CemgSpec");
                if (Directory.Exists(startMenuDir)) Directory.Delete(startMenuDir, true);
            }
            catch { }

            try
            {
                Registry.CurrentUser.DeleteSubKeyTree(@"Software\Microsoft\Windows\CurrentVersion\Uninstall\CemgSpec", false);
            }
            catch { }

            if (!quiet)
            {
                MessageBox.Show(
                    "O CemgSpec foi desinstalado com sucesso.",
                    "Desinstalar CemgSpec",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Information);
            }

            try
            {
                if (Directory.Exists(installDir))
                {
                    Process.Start(new ProcessStartInfo
                    {
                        FileName = "cmd.exe",
                        Arguments = "/c timeout /t 2 /nobreak >nul & rmdir /s /q \"" + installDir + "\"",
                        UseShellExecute = false,
                        CreateNoWindow = true,
                        WindowStyle = ProcessWindowStyle.Hidden,
                        WorkingDirectory = Path.GetTempPath()
                    });
                }
            }
            catch { }
        }
    }
}
'@
$uninstallCode = Set-ReleaseIdentity $uninstallCode
[System.IO.File]::WriteAllText($uninstallCs, $uninstallCode, (New-Object System.Text.UTF8Encoding($true)))
$uninstallExe = Join-Path $publishDir "CemgSpec-Uninstall.exe"
& $csc /nologo /target:winexe /optimize+ `
    "/out:$uninstallExe" `
    "/win32icon:$icoPath" `
    /r:System.dll /r:System.Windows.Forms.dll `
    $uninstallCs
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $uninstallExe)) { throw "Falha ao compilar desinstalador." }
Remove-Item $uninstallCs -Force -ErrorAction SilentlyContinue

Write-Host "3/4 Empacotando payload Windows e compilando CemgSpec-Setup.exe..." -ForegroundColor Cyan
if (Test-Path $payloadZip) { Remove-Item $payloadZip -Force }
# Include hashes of actual source files, not just the last committed revision.
$sourceCommit = & git -c "safe.directory=$repoRoot" -C $repoRoot rev-parse HEAD
if ($LASTEXITCODE -ne 0) { throw 'Git commit unavailable.' }
$sourceStatus = @(& git -c "safe.directory=$repoRoot" -C $repoRoot status --porcelain)
$files = @(& git -c "safe.directory=$repoRoot" -C $repoRoot ls-files --cached --others --exclude-standard)
$sourceFiles = @($files | ForEach-Object {
    $path = Join-Path $repoRoot $_
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        [pscustomobject]@{path=$_; sha256=(Get-FileHash -LiteralPath $path).Hash.ToLowerInvariant()}
    }
})
$buildInfo = [ordered]@{
    productVersion=$productVersion; buildNumber=$buildNumber; fileVersion=$fileVersion
    informationalVersion=$informationalVersion; displayVersion=$displayVersion
    sourceCommit=("$sourceCommit").Trim(); workingTreeStatus=$sourceStatus; sourceFiles=$sourceFiles
    sdk=(& dotnet --version); node=(& node --version); npm=(& npm --version)
    windows=[Environment]::OSVersion.VersionString
    builtAtUtc=[DateTime]::UtcNow.ToString('o'); target='win-x64'; selfContained=$true
    localInstallationRequested=[bool]$InstallLocally; frameworkCompiler=$csc
}
$buildInfo | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $publishDir 'BUILD-INFO.json') -Encoding UTF8
Copy-Item -LiteralPath (Join-Path $repoRoot 'tools\preview\elkjs-source.json') -Destination (Join-Path $publishDir 'elkjs-source.json')
Compress-Archive -Path (Join-Path $publishDir "*") -DestinationPath $payloadZip -CompressionLevel Optimal

$setupCs = Join-Path $PSScriptRoot "dist\SetupProgram.cs"
$csCode = @'
using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Instalador do CEMG Spec")]
[assembly: AssemblyDescription("Instalador oficial do CEMG Spec - Auditoria técnica e visão executiva de negócios com garantia 100% somente Leitura")]
[assembly: AssemblyCompany("Carlos Wagner G. Bittencourt")]
[assembly: AssemblyProduct("CEMG Spec")]
[assembly: AssemblyCopyright("Copyright (c) 2026 Carlos Wagner G. Bittencourt")]
[assembly: AssemblyVersion("__ASSEMBLY_VERSION__")]
[assembly: AssemblyFileVersion("__FILE_VERSION__")]
[assembly: AssemblyInformationalVersion("__INFORMATIONAL_VERSION__")]

namespace CemgSpecSetup
{
    public sealed class SetupForm : Form
    {
        private readonly CheckBox chkDesktop;
        private readonly CheckBox chkLaunch;
        private readonly ProgressBar progress;
        private readonly Label lblStatus;
        private readonly Button btnInstall;
        private readonly Button btnUninstall;
        private readonly Button btnClose;
        private readonly string targetDir;

        public SetupForm()
        {
            targetDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "CemgSpec");
            Text = "Instalador do CEMG Spec — __VERSION_LABEL__";
            Size = new Size(560, 390);
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.FromArgb(17, 21, 31);
            ForeColor = Color.FromArgb(243, 246, 251);
            Font = new Font("Segoe UI", 9.5f, FontStyle.Regular);
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

            var header = new Panel { Dock = DockStyle.Top, Height = 92, BackColor = Color.FromArgb(23, 31, 46) };
            header.Paint += (s, e) =>
            {
                e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
                var r = new Rectangle(20, 16, 58, 58);
                using (var br = new LinearGradientBrush(r, Color.FromArgb(30, 64, 175), Color.FromArgb(124, 58, 237), 45f))
                using (var pen = new Pen(Color.FromArgb(147, 197, 253), 2f))
                {
                    e.Graphics.FillEllipse(br, r);
                    e.Graphics.DrawEllipse(pen, r);
                }
                using (var f = new Font("Segoe UI", 19f, FontStyle.Bold))
                {
                    var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
                    e.Graphics.DrawString("CS", f, Brushes.White, r, sf);
                }
                var badge = new Rectangle(58, 54, 22, 22);
                using (var bBr = new SolidBrush(Color.FromArgb(16, 185, 129)))
                using (var bPen = new Pen(Color.FromArgb(17, 21, 31), 2.5f))
                using (var bf = new Font("Segoe UI Symbol", 10f, FontStyle.Bold))
                {
                    e.Graphics.FillEllipse(bBr, badge);
                    e.Graphics.DrawEllipse(bPen, badge);
                    var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
                    e.Graphics.DrawString("✓", bf, Brushes.White, badge, sf);
                }
            };

            var lblTitle = new Label
            {
                Text = "CEMG Spec — Auditoria Técnica e Visão Executiva",
                Font = new Font("Segoe UI", 13.5f, FontStyle.Bold),
                ForeColor = Color.White,
                Location = new Point(92, 20),
                AutoSize = true
            };
            var lblSub = new Label
            {
                Text = "Garantia 100% Somente Leitura · Autor: Carlos Wagner G. Bittencourt",
                Font = new Font("Segoe UI", 9f, FontStyle.Regular),
                ForeColor = Color.FromArgb(154, 167, 189),
                Location = new Point(94, 49),
                AutoSize = true
            };
            var lblVersion = new Label
            {
                Text = "__VERSION_LABEL__",
                Font = new Font("Segoe UI", 8.5f, FontStyle.Regular),
                ForeColor = Color.FromArgb(154, 167, 189),
                Location = new Point(94, 69),
                AutoSize = true
            };
            header.Controls.Add(lblTitle);
            header.Controls.Add(lblSub);
            header.Controls.Add(lblVersion);
            Controls.Add(header);

            var lblPathCaption = new Label
            {
                Text = "Pasta de instalação (não requer privilégios de Administrador):",
                ForeColor = Color.FromArgb(154, 167, 189),
                Location = new Point(24, 110),
                AutoSize = true
            };
            var txtPath = new TextBox
            {
                Text = targetDir,
                ReadOnly = true,
                BackColor = Color.FromArgb(23, 31, 46),
                ForeColor = Color.FromArgb(216, 222, 235),
                BorderStyle = BorderStyle.FixedSingle,
                Location = new Point(24, 134),
                Width = 496
            };

            chkDesktop = new CheckBox
            {
                Text = "Criar atalho com ícone CS na Área de Trabalho e no Menu Iniciar",
                Checked = true,
                Location = new Point(24, 174),
                AutoSize = true
            };
            chkLaunch = new CheckBox
            {
                Text = "Iniciar o CEMG Spec em segundo plano (ícone CS perto do relógio) e abrir navegador",
                Checked = true,
                Location = new Point(24, 202),
                AutoSize = true
            };

            lblStatus = new Label
            {
                Text = "Pronto para instalar ou desinstalar.",
                ForeColor = Color.FromArgb(147, 197, 253),
                Location = new Point(24, 238),
                AutoSize = true
            };
            progress = new ProgressBar
            {
                Location = new Point(24, 262),
                Width = 496,
                Height = 18,
                Minimum = 0,
                Maximum = 100,
                Value = 0
            };

            btnUninstall = new Button
            {
                Text = "Desinstalar versão atual",
                BackColor = Color.FromArgb(127, 29, 29),
                ForeColor = Color.White,
                FlatStyle = FlatStyle.Flat,
                Location = new Point(24, 302),
                Size = new Size(165, 36),
                Cursor = Cursors.Hand
            };
            btnUninstall.FlatAppearance.BorderSize = 0;
            btnUninstall.Click += async (s, e) => await RunUninstallAsync();

            btnInstall = new Button
            {
                Text = "Instalar agora",
                BackColor = Color.FromArgb(79, 140, 255),
                ForeColor = Color.White,
                FlatStyle = FlatStyle.Flat,
                Font = new Font("Segoe UI", 9.5f, FontStyle.Bold),
                Location = new Point(268, 302),
                Size = new Size(134, 36),
                Cursor = Cursors.Hand
            };
            btnInstall.FlatAppearance.BorderSize = 0;
            btnInstall.Click += async (s, e) => await RunInstallAsync();

            btnClose = new Button
            {
                Text = "Cancelar",
                BackColor = Color.FromArgb(37, 46, 64),
                ForeColor = Color.White,
                FlatStyle = FlatStyle.Flat,
                Location = new Point(412, 302),
                Size = new Size(108, 36),
                Cursor = Cursors.Hand
            };
            btnClose.FlatAppearance.BorderSize = 0;
            btnClose.Click += (s, e) => Close();

            Controls.AddRange(new Control[] { lblPathCaption, txtPath, chkDesktop, chkLaunch, lblStatus, progress, btnUninstall, btnInstall, btnClose });
        }

        private async Task RunUninstallAsync()
        {
            var confirm = MessageBox.Show(
                "Deseja desinstalar o CemgSpec desta máquina?\n\n(Seus projetos auditados e relatórios salvos não serão afetados.)",
                "Desinstalar CemgSpec",
                MessageBoxButtons.YesNo,
                MessageBoxIcon.Question);
            if (confirm != DialogResult.Yes) return;

            btnInstall.Enabled = false;
            btnUninstall.Enabled = false;
            lblStatus.Text = "Removendo CemgSpec...";
            progress.Value = 40;

            await Task.Run(() =>
            {
                foreach (var procName in new[] { "CemgSpec-Launcher", "CemgSpec" })
                {
                    foreach (var p in Process.GetProcessesByName(procName))
                    {
                        try { p.Kill(); p.WaitForExit(3000); } catch { }
                    }
                }
                try
                {
                    var desktopLnk = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "CemgSpec.lnk");
                    if (File.Exists(desktopLnk)) File.Delete(desktopLnk);
                }
                catch { }
                try
                {
                    var startMenuDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "CemgSpec");
                    if (Directory.Exists(startMenuDir)) Directory.Delete(startMenuDir, true);
                }
                catch { }
                try
                {
                    Registry.CurrentUser.DeleteSubKeyTree(@"Software\Microsoft\Windows\CurrentVersion\Uninstall\CemgSpec", false);
                }
                catch { }
                try
                {
                    if (Directory.Exists(targetDir)) Directory.Delete(targetDir, true);
                }
                catch { }
            });

            progress.Value = 100;
            lblStatus.ForeColor = Color.FromArgb(74, 222, 128);
            lblStatus.Text = "CemgSpec desinstalado com sucesso desta máquina!";
            btnClose.Text = "Fechar";
            btnInstall.Enabled = true;
        }

        private async Task RunInstallAsync()
        {
            btnInstall.Enabled = false;
            btnUninstall.Enabled = false;
            chkDesktop.Enabled = false;
            chkLaunch.Enabled = false;
            try
            {
                lblStatus.Text = "Encerrando instâncias anteriores do CemgSpec...";
                progress.Value = 15;
                await Task.Run(() =>
                {
                    foreach (var procName in new[] { "CemgSpec-Launcher", "CemgSpec" })
                    {
                        foreach (var p in Process.GetProcessesByName(procName))
                        {
                            try { p.Kill(); p.WaitForExit(3000); } catch { }
                        }
                    }
                });

                lblStatus.Text = "Extraindo arquivos do CemgSpec...";
                progress.Value = 40;
                await Task.Run(() =>
                {
                    if (Directory.Exists(targetDir))
                    {
                        foreach (var f in Directory.GetFiles(targetDir, "*", SearchOption.AllDirectories))
                        {
                            try { File.SetAttributes(f, FileAttributes.Normal); } catch { }
                        }
                    }
                    Directory.CreateDirectory(targetDir);
                    using (var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip"))
                    {
                        if (stream == null) throw new InvalidOperationException("Pacote interno payload.zip não encontrado.");
                        var tempZip = Path.Combine(Path.GetTempPath(), "cemgspec-payload-" + Guid.NewGuid().ToString("N") + ".zip");
                        try
                        {
                            using (var fs = File.Create(tempZip)) stream.CopyTo(fs);
                            using (var archive = ZipFile.OpenRead(tempZip))
                            {
                                foreach (var entry in archive.Entries)
                                {
                                    var fullPath = Path.Combine(targetDir, entry.FullName);
                                    var dir = Path.GetDirectoryName(fullPath);
                                    if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                                    if (!string.IsNullOrEmpty(entry.Name))
                                        entry.ExtractToFile(fullPath, overwrite: true);
                                }
                            }
                        }
                        finally
                        {
                            if (File.Exists(tempZip)) File.Delete(tempZip);
                        }
                    }
                });

                progress.Value = 80;
                var launcherPath = Path.Combine(targetDir, "CemgSpec-Launcher.exe");
                var uninstallPath = Path.Combine(targetDir, "CemgSpec-Uninstall.exe");
                var icoFile = Path.Combine(targetDir, "cemgspec.ico");

                if (chkDesktop.Checked)
                {
                    lblStatus.Text = "Criando atalhos com ícone oficial (sem janela de prompt)...";
                    CreateShortcut(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "CemgSpec.lnk"), launcherPath, targetDir, icoFile, "CemgSpec - Auditoria Documental SpecKit");
                    var startDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "CemgSpec");
                    Directory.CreateDirectory(startDir);
                    CreateShortcut(Path.Combine(startDir, "CemgSpec.lnk"), launcherPath, targetDir, icoFile, "CemgSpec - Auditoria Documental SpecKit");
                    CreateShortcut(Path.Combine(startDir, "Desinstalar CemgSpec.lnk"), uninstallPath, targetDir, icoFile, "Desinstalar o CemgSpec");
                }

                RegisterUninstaller(targetDir, launcherPath, uninstallPath);
                progress.Value = 100;
                lblStatus.ForeColor = Color.FromArgb(74, 222, 128);
                lblStatus.Text = "Instalação concluída com sucesso!";
                btnClose.Text = "Concluir";
                btnUninstall.Enabled = true;

                if (chkLaunch.Checked && File.Exists(launcherPath))
                {
                    Process.Start(new ProcessStartInfo
                    {
                        FileName = launcherPath,
                        WorkingDirectory = targetDir,
                        UseShellExecute = true
                    });
                }
            }
            catch (Exception ex)
            {
                lblStatus.ForeColor = Color.FromArgb(248, 113, 113);
                lblStatus.Text = "Erro: " + ex.Message;
                btnInstall.Enabled = true;
                btnUninstall.Enabled = true;
            }
        }

        private static void CreateShortcut(string lnkPath, string targetExe, string workDir, string icoFile, string description)
        {
            var shellType = Type.GetTypeFromProgID("WScript.Shell");
            if (shellType == null) return;
            dynamic shell = Activator.CreateInstance(shellType);
            dynamic sc = shell.CreateShortcut(lnkPath);
            sc.TargetPath = targetExe;
            sc.Arguments = "";
            sc.WorkingDirectory = workDir;
            sc.Description = description;
            sc.IconLocation = File.Exists(icoFile) ? icoFile : (targetExe + ",0");
            sc.Save();
        }

        private static void RegisterUninstaller(string installDir, string displayIconPath, string uninstallExePath)
        {
            try
            {
                using (var key = Registry.CurrentUser.CreateSubKey(@"Software\Microsoft\Windows\CurrentVersion\Uninstall\CemgSpec"))
                {
                    if (key == null) return;
                    key.SetValue("DisplayName", "CEMG Spec — Auditoria técnica e visão executiva de negócios");
                    key.SetValue("DisplayVersion", "__DISPLAY_VERSION__");
                    key.SetValue("Publisher", "Carlos Wagner G. Bittencourt");
                    key.SetValue("InstallLocation", installDir);
                    key.SetValue("DisplayIcon", displayIconPath);
                    key.SetValue("UninstallString", "\"" + uninstallExePath + "\"");
                    key.SetValue("QuietUninstallString", "\"" + uninstallExePath + "\" --quiet");
                    key.SetValue("NoModify", 1, RegistryValueKind.DWord);
                    key.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                }
            }
            catch { }
        }

        [STAThread]
        public static void Main()
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new SetupForm());
        }
    }
}
'@
$csCode = Set-ReleaseIdentity $csCode
[System.IO.File]::WriteAllText($setupCs, $csCode, (New-Object System.Text.UTF8Encoding($true)))

& $csc /nologo /target:winexe /optimize+ `
    "/out:$setupExe" `
    "/win32icon:$icoPath" `
    "/resource:$payloadZip,payload.zip" `
    /r:System.dll /r:System.Drawing.dll /r:System.Windows.Forms.dll /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll /r:Microsoft.CSharp.dll `
    $setupCs
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $setupExe)) { throw "Falha ao compilar instalador." }

Remove-Item $setupCs, $payloadZip -Force -ErrorAction SilentlyContinue
Unblock-File -Path $setupExe -ErrorAction SilentlyContinue

Write-Host "4/4 Build concluido. Instalacao local somente com -InstallLocally." -ForegroundColor Cyan
$installedDir = Join-Path $env:LOCALAPPDATA "Programs\CemgSpec"
if ($InstallLocally) {
    Stop-Process -Name "CemgSpec-Launcher", "CemgSpec" -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 600

    New-Item -ItemType Directory -Force -Path $installedDir | Out-Null
    Copy-Item (Join-Path $publishDir "*") $installedDir -Recurse -Force

    $regPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\CemgSpec"
    if (-not (Test-Path $regPath)) { New-Item -Path $regPath -Force | Out-Null }
    $instLauncher = Join-Path $installedDir "CemgSpec-Launcher.exe"
    $instUninstall = Join-Path $installedDir "CemgSpec-Uninstall.exe"
    $instIco = Join-Path $installedDir "cemgspec.ico"
    Set-ItemProperty -Path $regPath -Name "DisplayName" -Value "CEMG Spec - Auditoria tecnica e visao executiva de negocios"
    Set-ItemProperty -Path $regPath -Name "DisplayVersion" -Value $displayVersion
    Set-ItemProperty -Path $regPath -Name "Publisher" -Value "Carlos Wagner G. Bittencourt"
    Set-ItemProperty -Path $regPath -Name "InstallLocation" -Value $installedDir
    Set-ItemProperty -Path $regPath -Name "DisplayIcon" -Value $instLauncher
    Set-ItemProperty -Path $regPath -Name "UninstallString" -Value "`"$instUninstall`""
    Set-ItemProperty -Path $regPath -Name "QuietUninstallString" -Value "`"$instUninstall`" --quiet"
    Set-ItemProperty -Path $regPath -Name "NoModify" -Value 1 -Type DWord
    Set-ItemProperty -Path $regPath -Name "NoRepair" -Value 1 -Type DWord

    $wsh = New-Object -ComObject WScript.Shell
    $desktopLnk = Join-Path ([Environment]::GetFolderPath("DesktopDirectory")) "CemgSpec.lnk"
    if (Test-Path $desktopLnk) {
        $sc = $wsh.CreateShortcut($desktopLnk)
        $sc.TargetPath = $instLauncher
        $sc.Arguments = ""
        $sc.WorkingDirectory = $installedDir
        $sc.Description = "CemgSpec - Auditoria Documental SpecKit"
        $sc.IconLocation = $instIco
        $sc.Save()
    }
    $startDir = Join-Path ([Environment]::GetFolderPath("Programs")) "CemgSpec"
    if (Test-Path $startDir) {
        $sc2 = $wsh.CreateShortcut((Join-Path $startDir "CemgSpec.lnk"))
        $sc2.TargetPath = $instLauncher
        $sc2.Arguments = ""
        $sc2.WorkingDirectory = $installedDir
        $sc2.Description = "CemgSpec - Auditoria Documental SpecKit"
        $sc2.IconLocation = $instIco
        $sc2.Save()

        $sc3 = $wsh.CreateShortcut((Join-Path $startDir "Desinstalar CemgSpec.lnk"))
        $sc3.TargetPath = $instUninstall
        $sc3.Arguments = ""
        $sc3.WorkingDirectory = $installedDir
        $sc3.Description = "Desinstalar o CemgSpec"
        $sc3.IconLocation = $instIco
        $sc3.Save()
    }

    Start-Process -FilePath $instLauncher -ArgumentList "--no-browser" -WorkingDirectory $installedDir
    Write-Host "Instalacao local em $installedDir atualizada e reiniciada em segundo plano!" -ForegroundColor Green
}

$canonicalUpdated = $false
try {
    Copy-Item -LiteralPath $setupExe -Destination $canonicalSetupExe -Force -ErrorAction Stop
    $canonicalUpdated = $true
} catch [System.IO.IOException] {
    Write-Warning "O instalador sem versao no nome esta em uso. Use o artefato versionado: $setupExe"
}
[ordered]@{
    productVersion=$productVersion; buildNumber=$buildNumber; fileVersion=$fileVersion
    informationalVersion=$informationalVersion; canonicalSetup=$canonicalSetupExe; canonicalUpdated=$canonicalUpdated
    setup=$setupExe; bytes=(Get-Item -LiteralPath $setupExe).Length
    sha256=(Get-FileHash -LiteralPath $setupExe).Hash.ToLowerInvariant()
    sourceCommit=$buildInfo.sourceCommit; payloadBuildInfo='CemgSpec-win-x64/BUILD-INFO.json'
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $PSScriptRoot 'dist\build-receipt.json') -Encoding UTF8
Get-Item $setupExe | Select-Object Name, Length, FullName
