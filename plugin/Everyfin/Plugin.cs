using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Common.Plugins;
using MediaBrowser.Model.Plugins;

namespace Jellyfin.Plugin.Everyfin;

/// <summary>What Jellyfin asks about the plugin.</summary>
public sealed class Plugin : BasePlugin, IHasWebPages
{
    private readonly Features _features;

    public Plugin(Features features)
    {
        _features = features;
        var assembly = typeof(Plugin).Assembly;
        SetAttributes(assembly.Location, Path.GetDirectoryName(assembly.Location), assembly.GetName().Version);
    }

    public override string Name => "Everyfin";

    public override Guid Id { get; } = new("8bb28105-4e1b-44b2-b182-183a628b20bf");

    public IEnumerable<PluginPageInfo> GetPages() =>
        [new() { Name = Name, DisplayName = Name, EmbeddedResourcePath = "page.html", EnableInMainMenu = true, MenuIcon = "live_tv" }];

    public override void OnUninstalling()
    {
        WebFolder.Close();
        _features.DeleteEverything().GetAwaiter().GetResult();
    }
}
