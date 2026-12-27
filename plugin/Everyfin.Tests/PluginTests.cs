using System.Reflection;
using Jellyfin.Plugin.Everyfin.Frame;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests;

public sealed class PluginTests
{
    [Fact]
    public void Jellyfin_learns_its_name_and_its_version()
    {
        var sut = NewPlugin();

        Assert.Equal("Everyfin", sut.Name);
        Assert.Equal(typeof(Plugin).Assembly.GetName().Version, sut.Version);
        Assert.Equal(typeof(Plugin).Assembly.Location, sut.AssemblyFilePath);
    }

    [Fact]
    public void Its_page_is_in_the_menu_and_names_the_version()
    {
        var page = Assert.Single(NewPlugin().GetPages());
        var assembly = typeof(Plugin).Assembly;

        using var content = new StreamReader(assembly.GetManifestResourceStream(page.EmbeddedResourcePath)!);
        var text = content.ReadToEnd();

        var version = assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()!.InformationalVersion;
        Assert.True(page.EnableInMainMenu);
        Assert.Contains($"<p>Version {version}</p>", text, StringComparison.Ordinal);
        Assert.Contains("ApiClient.getUrl('everyfin/');", text, StringComparison.Ordinal);
    }

    [Fact]
    public void Without_a_feature_the_page_has_no_part_of_one()
    {
        using var content = new StreamReader(typeof(Plugin).Assembly.GetManifestResourceStream("page.html")!);
        var text = content.ReadToEnd();

        Assert.DoesNotContain("data-feature=", text, StringComparison.Ordinal);
        Assert.DoesNotContain("{parts}", text, StringComparison.Ordinal);
        // Jellyfin would put a translation there.
        Assert.DoesNotContain("${", text, StringComparison.Ordinal);
        Assert.Contains("<span>Delete everything</span>", text, StringComparison.Ordinal);
    }

    private static Plugin NewPlugin() => new(new(null!, NullLogger<Features>.Instance, [], TimeProvider.System));
}
