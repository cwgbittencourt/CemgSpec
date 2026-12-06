using CemgSpec.Ui.Tests.Fixtures;
using Microsoft.Playwright;
using static Microsoft.Playwright.Assertions;

namespace CemgSpec.Ui.Tests;

public sealed class AboutNoticesTests(LocalHostFixture host) : IClassFixture<LocalHostFixture>
{
    [Fact]
    public async Task AboutLinksOpenTheActualDistributedNotices()
    {
        using var playwright = await Playwright.CreateAsync();
        await using var browser = await playwright.Chromium.LaunchAsync(new() { Headless = true });
        var page = await browser.NewPageAsync();
        await page.GotoAsync(new Uri(host.Address, "sobre").ToString());
        await Expect(page.GetByRole(AriaRole.Heading, new() { Name = "CEMG Spec", Exact = true })).ToBeVisibleAsync();
        using var client = host.CreateClient();
        foreach (var (path, text) in new[]
        {
            ("licenses/MIT.txt", "Permission is hereby granted"),
            ("licenses/THIRD-PARTY-NOTICES-DOTNET.txt", "AngleSharp"),
            ("lib/preview/vendor/THIRD-PARTY-NOTICES.txt", "elkjs")
        })
        {
            var link = page.Locator("a[href='" + path + "']");
            await Expect(link).ToBeVisibleAsync();
            var popup = await page.RunAndWaitForPopupAsync(() => link.ClickAsync());
            await popup.WaitForLoadStateAsync();
            await Expect(popup.Locator("body")).ToContainTextAsync(text);
            using var response = await client.GetAsync(path);
            response.EnsureSuccessStatusCode();
            var expected = await File.ReadAllBytesAsync(Path.Combine(host.Root, "CemgSpec", "wwwroot", path.Replace('/', Path.DirectorySeparatorChar)));
            Assert.Equal(expected, await response.Content.ReadAsByteArrayAsync());
            await popup.CloseAsync();
        }
    }
}
