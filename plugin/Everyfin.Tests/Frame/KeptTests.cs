using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Frame;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Frame;

public sealed class KeptTests : IAsyncLifetime
{
    private const UnixFileMode OnlyTheServer = UnixFileMode.UserRead | UnixFileMode.UserWrite;

    private readonly WebServer _server = new();
    private readonly Person _kim = new(WebServer.Kim);
    private readonly Person _dad = new(Guid.NewGuid());

    private string SettingsFile => _server.At("config/everyfin.json");

    public async ValueTask InitializeAsync()
    {
        await _server.InitializeAsync();
        // It is answered once the server has forgotten who is gone, which would otherwise happen in the middle of a test.
        await _server.AskAs("kim", "/everyfin/api/about");
    }

    public ValueTask DisposeAsync() => _server.DisposeAsync();

    [Fact]
    public void Nothing_is_there_at_first_and_reading_makes_nothing()
    {
        var sut = NewKept();

        Assert.Null(sut.GetSettings<Thing>("a"));
        Assert.Null(sut.GetNote<Thing>("a"));
        Assert.Null(sut.GetNote<Thing>("a", _kim));
        Assert.Empty(Directory.EnumerateFileSystemEntries(_server.At("config")));
        Assert.Empty(Directory.EnumerateFileSystemEntries(_server.At("data")));
    }

    [Fact]
    public void Settings_of_all_features_are_in_one_file_that_only_the_server_can_read()
    {
        var sut = NewKept();

        sut.SetSettings("a", new Thing("first"));
        sut.SetSettings("b", new Thing("second"));
        sut.SetSettings("a", new Thing("third"));

        var later = NewKept();
        Assert.Equal(new("third"), later.GetSettings<Thing>("a"));
        Assert.Equal(new("second"), later.GetSettings<Thing>("b"));
        Assert.Equal([SettingsFile], Directory.EnumerateFileSystemEntries(_server.At("config")));
        Assert.Equal(OnlyTheServer, File.GetUnixFileMode(SettingsFile));
    }

    [Theory]
    [InlineData("{\"a\":{\"word\":")]
    [InlineData("[]")]
    [InlineData("{\"a\":[1]}")]
    public void Settings_that_cannot_be_read_stay_as_they_are(string content)
    {
        File.WriteAllText(SettingsFile, content);
        var sut = NewKept();

        var problem = Assert.Throws<InvalidDataException>(() => sut.GetSettings<Thing>("a"));

        Assert.StartsWith($"{SettingsFile} cannot be read.", problem.Message, StringComparison.Ordinal);
        Assert.Equal(content, File.ReadAllText(SettingsFile));
    }

    [Fact]
    public void A_file_that_cannot_be_written_leaves_the_old_one_and_nothing_beside_it()
    {
        var sut = NewKept();
        sut.SetNote("a", new Thing("old"));

        // What cannot be put into words fails halfway, as a full disk does.
        Assert.ThrowsAny<Exception>(() => sut.SetNote("a", new Endless()));

        Assert.Equal(new("old"), sut.GetNote<Thing>("a"));
        Assert.Equal([_server.At("data/everyfin/a.json")], Directory.EnumerateFiles(_server.At("data"), "*", SearchOption.AllDirectories));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void What_lies_in_the_way_of_a_file_is_not_written_into(bool isLink)
    {
        var other = _server.At("cache/other");
        File.WriteAllText(other, "not ours");
        File.SetUnixFileMode(other, OnlyTheServer | UnixFileMode.OtherRead);
        if (isLink)
        {
            File.CreateSymbolicLink($"{SettingsFile}.new", other);
        }
        else
        {
            File.Move(other, $"{SettingsFile}.new");
        }

        NewKept().SetSettings("a", new Thing("new"));

        Assert.Equal(new("new"), NewKept().GetSettings<Thing>("a"));
        Assert.Null(new FileInfo(SettingsFile).LinkTarget);
        Assert.Equal(OnlyTheServer, File.GetUnixFileMode(SettingsFile));
        Assert.Equal(isLink ? "not ours" : null, File.Exists(other) ? File.ReadAllText(other) : null);
    }

    [Fact]
    public void Settings_that_cannot_be_saved_do_not_count()
    {
        var sut = NewKept();
        sut.SetSettings("a", new Thing("old"));
        File.SetUnixFileMode(_server.At("config"), UnixFileMode.UserRead | UnixFileMode.UserExecute);

        Assert.Throws<UnauthorizedAccessException>(() => sut.SetSettings("a", new Thing("new")));

        File.SetUnixFileMode(_server.At("config"), UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        Assert.Equal(new("old"), sut.GetSettings<Thing>("a"));
    }

    [Fact]
    public void What_a_newer_version_has_set_stays_when_an_older_one_saves()
    {
        File.WriteAllText(
            SettingsFile,
            """
            {"a":{"Word":"old","newer":[1],"people":{"kim":{"word":"old","newer":true},"dad":{"word":"old","newer":true}}},"b":{"newer":null}}
            """);

        NewKept().SetSettings("a", new Things("new", new() { ["kim"] = new("new") }));

        Assert.Equal(
            """{"a":{"word":"new","people":{"kim":{"word":"new","newer":true}},"newer":[1]},"b":{"newer":null}}""",
            JsonNode.Parse(File.ReadAllText(SettingsFile))!.ToJsonString());
    }

    [Fact]
    public void Each_person_has_notes_of_their_own()
    {
        var sut = NewKept();

        sut.SetNote("a", new Thing("server"));
        sut.SetNote("a", new Thing("kim"), _kim);

        Assert.Equal((new Thing("server"), new Thing("kim"), null), (sut.GetNote<Thing>("a"), sut.GetNote<Thing>("a", _kim), sut.GetNote<Thing>("a", _dad)));
        Assert.Equal(OnlyTheServer, File.GetUnixFileMode(_server.At($"data/everyfin/people/{_kim.Id:N}/a.json")));
    }

    [Fact]
    public void A_note_that_cannot_be_read_is_none()
    {
        var sut = NewKept();
        sut.SetNote("a", new Thing("whole"));
        File.WriteAllText(_server.At("data/everyfin/a.json"), "{\"wo");

        Assert.Null(sut.GetNote<Thing>("a"));
    }

    [Fact]
    public void What_was_noted_of_somebody_goes_with_their_account()
    {
        var sut = NewKept();
        sut.ForgetAllBut(new HashSet<Guid> { _kim.Id });
        sut.SetNote("a", new Thing("server"));
        sut.SetNote("a", new Thing("kim"), _kim);
        sut.SetNote("a", new Thing("dad"), _dad);

        sut.ForgetAllBut(new HashSet<Guid>());
        Assert.NotNull(sut.GetNote<Thing>("a", _dad));

        sut.ForgetAllBut(new HashSet<Guid> { _kim.Id });
        Assert.Equal((new Thing("server"), new Thing("kim"), null), (sut.GetNote<Thing>("a"), sut.GetNote<Thing>("a", _kim), sut.GetNote<Thing>("a", _dad)));
    }

    [Fact]
    public void Folders_that_are_not_from_here_stay_when_somebody_is_gone()
    {
        // On another disk, with other things beside them.
        Directory.CreateDirectory(_server.At("cache/disk/films"));
        Directory.CreateDirectory(_server.At("data/everyfin"));
        Directory.CreateSymbolicLink(_server.At("data/everyfin/people"), _server.At("cache/disk"));
        var sut = NewKept();
        sut.SetNote("a", new Thing("dad"), _dad);

        sut.ForgetAllBut(new HashSet<Guid> { _kim.Id });

        Assert.Equal([_server.At("cache/disk/films")], Directory.EnumerateDirectories(_server.At("cache/disk")));
    }

    [Fact]
    public void A_folder_that_cannot_be_deleted_does_not_keep_the_others()
    {
        var sut = NewKept();
        var people = Enumerable.Range(0, 5).Select(_ => new Person(Guid.NewGuid())).ToArray();
        foreach (var person in people)
        {
            sut.SetNote("a", new Thing("a"), person);
        }

        var stuck = Directory.EnumerateDirectories(_server.At("data/everyfin/people")).First();
        File.SetUnixFileMode(stuck, UnixFileMode.UserRead | UnixFileMode.UserExecute);

        Assert.Equal([stuck], sut.ForgetAllBut(new HashSet<Guid> { _kim.Id }));

        File.SetUnixFileMode(stuck, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        Assert.Equal([stuck], Directory.EnumerateDirectories(_server.At("data/everyfin/people")));
    }

    [Fact]
    public async Task The_server_forgets_who_is_gone_when_it_starts()
    {
        await using var server = new WebServer();
        var kept = new Kept(server.Paths);
        kept.SetNote("a", new Thing("kim"), _kim);
        kept.SetNote("a", new Thing("dad"), _dad);

        await server.InitializeAsync();
        await server.AskAs("kim", "/everyfin/api/about");

        Assert.Equal([server.At($"data/everyfin/people/{_kim.Id:N}")], Directory.EnumerateDirectories(server.At("data/everyfin/people")));
    }

    [Fact]
    public void After_deleting_everything_nothing_is_written()
    {
        var sut = NewKept();
        sut.SetSettings("a", new Thing("a"));
        sut.SetNote("a", new Thing("kim"), _kim);
        File.WriteAllText($"{SettingsFile}.new", "left by a crash");
        Directory.CreateDirectory(sut.Cache);

        Assert.Empty(sut.DeleteEverything());
        sut.SetSettings("a", new Thing("b"));
        sut.SetNote("a", new Thing("b"));

        foreach (var folder in new[] { "config", "data", "cache" })
        {
            Assert.Empty(Directory.EnumerateFileSystemEntries(_server.At(folder)));
        }
    }

    [Fact]
    public void What_could_not_be_deleted_is_named_and_the_rest_goes()
    {
        var sut = NewKept();
        sut.SetSettings("a", new Thing("a"));
        sut.SetNote("a", new Thing("a"));
        File.SetUnixFileMode(_server.At("config"), UnixFileMode.UserRead | UnixFileMode.UserExecute);

        var left = sut.DeleteEverything();

        File.SetUnixFileMode(_server.At("config"), UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        Assert.Equal([SettingsFile], left);
        Assert.False(Directory.Exists(_server.At("data/everyfin")));
    }

    [Fact]
    public void A_folder_in_place_of_a_file_is_not_from_here_and_stays()
    {
        Directory.CreateDirectory(SettingsFile);
        File.WriteAllText(Path.Combine(SettingsFile, "film"), "not ours");

        Assert.Equal([SettingsFile], NewKept().DeleteEverything());

        Assert.True(File.Exists(Path.Combine(SettingsFile, "film")));
    }

    private Kept NewKept() => new(_server.Paths);

    private sealed record Thing(string Word);

    private sealed record Things(string Word, Dictionary<string, Thing> People);

    private sealed class Endless
    {
        public string Word { get; } = new('a', 100_000);

        public Endless Again => this;
    }
}
