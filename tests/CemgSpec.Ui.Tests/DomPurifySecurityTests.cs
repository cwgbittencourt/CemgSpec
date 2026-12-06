using System.Security.Cryptography;
using System.Text.Json;
using CemgSpec.Ui.Tests.Fixtures;
using Microsoft.Playwright;

namespace CemgSpec.Ui.Tests;

public sealed class DomPurifySecurityTests(LocalHostFixture host) : IClassFixture<LocalHostFixture>
{
    [Fact]
    public async Task SafeForTemplatesRemainsSafeAfterReparsingNestedForms()
    {
        using var client = host.CreateClient();
        using var manifest = JsonDocument.Parse(await client.GetStringAsync("lib/preview/vendor/manifest.json"));
        var shippedVersion = manifest.RootElement.GetProperty("packages").GetProperty("node_modules/dompurify")
            .GetProperty("version").GetString();
        Assert.Equal("3.5.1", shippedVersion);
        var inputs = manifest.RootElement.GetProperty("bundles").GetProperty("mermaid.js")
            .GetProperty("sourceInputs").EnumerateObject()
            .Where(input => input.Name.StartsWith("node_modules/dompurify/", StringComparison.Ordinal)).ToArray();
        Assert.NotEmpty(inputs);
        foreach (var input in inputs)
        {
            var bytes = await File.ReadAllBytesAsync(Path.Combine(host.Root, "tools", "preview", input.Name));
            Assert.Equal(input.Value.GetString(), Convert.ToHexStringLower(SHA256.HashData(bytes)));
        }

        using var playwright = await Playwright.CreateAsync();
        await using var browser = await playwright.Chromium.LaunchAsync(new() { Headless = true });
        var page = await browser.NewPageAsync();
        await page.SetContentAsync("<!doctype html><html><body></body></html>");
        await page.AddScriptTagAsync(new()
        {
            Path = Path.Combine(host.Root, "tools", "preview", "node_modules", "dompurify", "dist", "purify.min.js")
        });
        Assert.Equal(shippedVersion, await page.EvaluateAsync<string>("() => DOMPurify.version"));
        // Benign arithmetic reproduces the template-marker reassembly in GHSA-hrxw-jjj6-2g2j.
        var reparsed = await page.EvaluateAsync<string>("""
            () => {
                const clean = DOMPurify.sanitize('<form><div>{</form><form>{7*7}</form>}', { SAFE_FOR_TEMPLATES: true });
                const div = document.createElement('div');
                div.innerHTML = clean;
                return div.textContent;
            }
            """);
        Assert.DoesNotContain("{{", reparsed);
        Assert.DoesNotContain("}}", reparsed);
    }
}
