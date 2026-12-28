using System.Net;
using System.Reflection;
using System.Runtime.Loader;
using MediaBrowser.Common.Plugins;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests;

/// <summary>
/// What Jellyfin does with a plugin that is taken off while it runs, which it goes on asking until the next start, and with one that lacks a
/// part of its web app.
/// </summary>
public sealed class TakenOffTests : IDisposable
{
    private const string Start = "start.3f2a9c41d07be5a8.js";

    private readonly DirectoryInfo _folder = Directory.CreateTempSubdirectory("everyfin-");
    private readonly string _web;
    private readonly Assembly _plugin;

    // In a folder and a context of its own, as in Jellyfin. The other tests keep theirs.
    public TakenOffTests()
    {
        var built = typeof(Plugin).Assembly.Location;
        var copy = Path.Combine(_folder.FullName, Path.GetFileName(built));
        File.Copy(built, copy);
        _web = _folder.CreateSubdirectory("web").FullName;
        File.WriteAllText(Path.Combine(_web, "index.html"), $"<title>Everyfin</title><script src=\"{Start}\" async></script>");
        File.WriteAllText(Path.Combine(_web, Start), "start");
        _plugin = new AssemblyLoadContext(_folder.Name).LoadFromAssemblyPath(copy);
    }

    public void Dispose() => _folder.Delete(recursive: true);

    [Fact]
    public async Task The_page_is_gone_at_once_even_when_its_files_cannot_be_deleted()
    {
        await CheckThatThePageGoes(server =>
            ((BasePlugin)ActivatorUtilities.CreateInstance(server.Services, _plugin.GetType(typeof(Plugin).FullName!)!)).OnUninstalling());

        Assert.True(File.Exists(Path.Combine(_web, "index.html")));
    }

    [Fact]
    public Task The_page_is_gone_when_somebody_deletes_its_files_by_hand() =>
        CheckThatThePageGoes(_ => Directory.Delete(_web, recursive: true));

    // It comes last in the package, so it is missing whenever Jellyfin could not unpack all of that, as onto a full disk.
    [Fact]
    public Task Nobody_is_led_to_a_page_whose_script_is_not_there() =>
        CheckThatNobodyIsLedThere(() => File.Delete(Path.Combine(_web, Start)));

    [Fact]
    public Task Nobody_is_led_to_half_a_page() =>
        CheckThatNobodyIsLedThere(() => File.WriteAllText(Path.Combine(_web, "index.html"), "<title>Everyfin"));

    [Fact]
    public async Task Nobody_is_led_to_a_page_that_cannot_be_read()
    {
        Assert.SkipWhen(OperatingSystem.IsWindows() || Environment.IsPrivilegedProcess, "Whoever may read everything is never kept from it");
        await CheckThatNobodyIsLedThere(() => File.SetUnixFileMode(Path.Combine(_web, "index.html"), UnixFileMode.None));
    }

    private async Task CheckThatNobodyIsLedThere(Action breakPage)
    {
        await using var sut = await OpenWithFrontDoor();
        Assert.Equal("everyfin/", await OpenServer(sut));

        breakPage();

        Assert.Equal("web/", await OpenServer(sut));
    }

    private async Task<WebServer> OpenWithFrontDoor()
    {
        var server = new WebServer(null, _plugin);
        await server.InitializeAsync();
        await server.AskAs("administrator", "/everyfin/api/settings/front", HttpMethod.Post, new { isOn = true });
        return server;
    }

    private async Task CheckThatThePageGoes(Action<WebServer> takeOff)
    {
        await using var sut = await OpenWithFrontDoor();
        using var before = await sut.Ask("/everyfin/");
        Assert.Equal("everyfin/", await OpenServer(sut));

        takeOff(sut);

        using var after = await sut.Ask("/everyfin/");
        Assert.Equal(HttpStatusCode.OK, before.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, after.StatusCode);
        Assert.Equal("web/", await OpenServer(sut));
    }

    /// <summary>Where a browser is led that opens the server's own address.</summary>
    private static async Task<string?> OpenServer(WebServer server)
    {
        using var answer = await server.Ask("/", ["User-Agent: Mozilla/5.0 Firefox/146.0"]);
        return answer.Headers.Location?.OriginalString;
    }
}
