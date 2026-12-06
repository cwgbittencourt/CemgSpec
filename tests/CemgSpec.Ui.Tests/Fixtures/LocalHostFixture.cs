using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using Microsoft.Playwright;
namespace CemgSpec.Ui.Tests.Fixtures;
public sealed class LocalHostFixture : IAsyncLifetime
{
    private Process? process;
    private DirectoryInfo? testState;
    public int ProcessId => process?.Id ?? throw new InvalidOperationException("Local host is not running.");
    public Uri Address { get; private set; } = null!;
    public string Root { get; private set; } = "";
    public string Output { get; private set; } = "";
    public async Task InitializeAsync()
    {
        var current = new DirectoryInfo(AppContext.BaseDirectory);
        while(current is not null && !File.Exists(Path.Combine(current.FullName,"CemgSpec.slnx"))) current=current.Parent;
        Root=current?.FullName ?? throw new InvalidOperationException("Development checkout not found.");
        using(var listener=new TcpListener(IPAddress.Loopback,0)) { listener.Start(); Address=new Uri($"http://127.0.0.1:{((IPEndPoint)listener.LocalEndpoint).Port}"); }
        var published = Environment.GetEnvironmentVariable("CEMGSPEC_TEST_PUBLISH_DIR");
        var contentRoot = string.IsNullOrWhiteSpace(published) ? Path.Combine(Root, "CemgSpec") : Path.GetFullPath(published);
        var executable = string.IsNullOrWhiteSpace(published) ? "dotnet" : Path.Combine(contentRoot, "CemgSpec.exe");
        var start=new ProcessStartInfo(executable) { WorkingDirectory=contentRoot,UseShellExecute=false,CreateNoWindow=true,RedirectStandardOutput=true,RedirectStandardError=true };
        if (string.IsNullOrWhiteSpace(published))
            start.ArgumentList.Add(Path.Combine(Root,"CemgSpec","bin","Debug","net10.0","CemgSpec.dll"));
        start.ArgumentList.Add("--urls");start.ArgumentList.Add(Address.ToString());
        start.Environment["ASPNETCORE_ENVIRONMENT"]=string.IsNullOrWhiteSpace(published) ? "Development" : "Production";
        start.Environment["DOTNET_NOLOGO"]="1";
        testState = Directory.CreateTempSubdirectory("CemgSpec-UiState-");
        start.Environment["CEMGSPEC_RECENT_STORE_PATH"] = Path.Combine(testState.FullName, "recent-projects.json");
        process=new Process{StartInfo=start};
        process.OutputDataReceived+=(_,e)=>{if(e.Data is not null) Output+=e.Data+"\n";};
        process.ErrorDataReceived+=(_,e)=>{if(e.Data is not null) Output+=e.Data+"\n";};
        process.Start();process.BeginOutputReadLine();process.BeginErrorReadLine();
        using var probe=new HttpClient{Timeout=TimeSpan.FromSeconds(1)};
        for(var attempt=0;attempt<100;attempt++)
        {
            if(process.HasExited) throw new InvalidOperationException("Host startup failed: "+Output);
            try { using var response=await probe.GetAsync(Address); return; }
            catch(HttpRequestException){} catch(TaskCanceledException){}
            await Task.Delay(100);
        }
        await DisposeAsync();throw new TimeoutException("Own loopback host failed to start.");
    }
    public async Task<ILocator> OpenProjectPanelAsync(IPage page)
    {
        var circuit = page.WaitForWebSocketAsync(new() { Predicate = socket => socket.Url.Contains("/_blazor?", StringComparison.Ordinal) });
        await page.GotoAsync(Address.ToString());
        await circuit;
        var loadProject = page.GetByRole(AriaRole.Button, new() { Name = "Carregar projeto", Exact = true });
        var panel = page.GetByRole(AriaRole.Region, new() { Name = "Novo projeto" });
        await loadProject.ClickAsync();
        try
        {
            await panel.WaitForAsync(new() { Timeout = 1000 });
        }
        catch (TimeoutException)
        {
            // The prerendered button can receive the first click before Blazor attaches its handler.
            if (!await panel.IsVisibleAsync())
                await loadProject.ClickAsync();
            await Assertions.Expect(panel).ToBeVisibleAsync();
        }
        return panel;
    }
    public HttpClient CreateClient(bool cookies=true) => new(new HttpClientHandler{UseCookies=cookies,AllowAutoRedirect=false}) { BaseAddress=Address,Timeout=TimeSpan.FromSeconds(10) };
    public async Task DisposeAsync()
    {
        if(process is null)return;
        if(!process.HasExited){process.Kill(entireProcessTree:true);await process.WaitForExitAsync();}
        process.Dispose();process=null;
        if (testState is not null)
        {
            var expectedParent = Path.GetFullPath(Path.GetTempPath()).TrimEnd(Path.DirectorySeparatorChar);
            if (!string.Equals(testState.Parent?.FullName.TrimEnd(Path.DirectorySeparatorChar), expectedParent, StringComparison.OrdinalIgnoreCase) ||
                !testState.Name.StartsWith("CemgSpec-UiState-", StringComparison.Ordinal))
                throw new InvalidOperationException("Unexpected test state cleanup path.");
            testState.Delete(recursive: true);
            testState = null;
        }
    }
}
