using System.Reflection;

namespace CemgSpec.Application;

public static class ProductIdentity
{
    private static readonly Assembly ProductAssembly = typeof(ProductIdentity).Assembly;
    public static string Version { get; } =
        ProductAssembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion.Split('+')[0]
        ?? ProductAssembly.GetName().Version?.ToString(3) ?? "não informada";
    public static string Build { get; } = ProductAssembly.GetCustomAttributes<AssemblyMetadataAttribute>()
        .SingleOrDefault(attribute => attribute.Key == "BuildNumber")?.Value ?? "não informado";
    public static string Display => $"Versão {Version} · Build {Build}";
}
