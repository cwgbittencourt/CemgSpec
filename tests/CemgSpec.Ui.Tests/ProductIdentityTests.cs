using System.Xml.Linq;
using CemgSpec.Ui.Tests.Fixtures;
using Microsoft.Playwright;
using static Microsoft.Playwright.Assertions;

namespace CemgSpec.Ui.Tests;

public sealed class ProductIdentityTests(LocalHostFixture host) : IClassFixture<LocalHostFixture>
{
    [Theory]
    [InlineData("dashboard", false)]
    [InlineData("dashboard", true)]
    [InlineData("sobre", false)]
    [InlineData("sobre", true)]
    public async Task FooterAndAboutShowTheDeclaredReleaseAndBuild(string route, bool light)
    {
        var project = XDocument.Load(Path.Combine(host.Root, "CemgSpec", "CemgSpec.csproj"));
        var version = project.Descendants("Version").Single().Value;
        var build = project.Descendants("BuildNumber").Single().Value;
        var expected = $"Versão {version} · Build {build}";
        using var playwright = await Playwright.CreateAsync();
        await using var browser = await playwright.Chromium.LaunchAsync(new() { Headless = true });
        var page = await browser.NewPageAsync(new() { ViewportSize = new() { Width = 1280, Height = 900 } });
        await page.GotoAsync(new Uri(host.Address, route).ToString());
        if (light)
        {
            // Wait for the interactive theme switch; clicks during prerender may be ignored.
            var theme = page.GetByRole(AriaRole.Button, new() { Name = "Claro", Exact = true });
            await theme.ClickAsync();
            if (await theme.GetAttributeAsync("aria-pressed") != "true") await theme.ClickAsync();
            await Expect(theme).ToHaveAttributeAsync("aria-pressed", "true");
        }
        var footer = page.GetByTestId("app-version");
        await Expect(footer).ToBeVisibleAsync();
        await Expect(footer).ToHaveTextAsync(expected);
        // Auto-retry across Blazor's initial prerender-to-interactive DOM replacement.
        await Expect(footer).ToBeInViewportAsync(new() { Ratio = 1 });
        if (route == "sobre")
        {
            await Expect(page.GetByTestId("about-version")).ToHaveTextAsync(expected);
            var capture = Environment.GetEnvironmentVariable("CEMGSPEC_VERSION_CAPTURE_DIR");
            if (!string.IsNullOrWhiteSpace(capture))
            {
                Directory.CreateDirectory(capture);
                await page.ScreenshotAsync(new() { Path = Path.Combine(capture, light ? "about-light.png" : "about-dark.png"), FullPage = true });
            }
        }
    }
}
