using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Subtitles;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Subtitles;

public sealed class ShelfTests : IDisposable
{
    private readonly Cinema _jellyfin = new();
    private readonly Shelf _sut;
    private readonly List<string> _closed = [];

    public ShelfTests() => _sut = _jellyfin.Shelf;

    public void Dispose()
    {
        // What a test has closed cannot be deleted otherwise.
        Array.ForEach(_closed.ToArray(), folder => File.SetUnixFileMode(folder, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute));
        _jellyfin.Dispose();
    }

    [Fact]
    public void What_is_ready_is_known_after_a_restart()
    {
        Make("a", bytes: 30);
        Make("b", bytes: 12);

        var later = new Shelf(new(_jellyfin.Jellyfin.Paths), _jellyfin.Places, _jellyfin.Jellyfin.Clock);

        Assert.Equal((2, 42L), (later.Count, later.Bytes));
        Assert.True(later.Has(new(Guid.Empty, "a", "first")));
        Assert.False(later.Has(new(Guid.Empty, "a", "another file")));
        Assert.False(later.Has(new(Guid.Empty, "c", "first")));
    }

    [Fact]
    public void What_was_there_before_stays_when_the_rest_goes()
    {
        Write("a", 5);
        var before = _sut.List("a");
        Write("a", 5, "2.srt");
        Write("a", 5, "font.ttf", "attachments");

        _sut.Delete("a", before);

        Assert.Equal(before, _sut.List("a"));
        Assert.False(Directory.Exists(GetFolder("a", "attachments")));
        _sut.Delete("a", []);
        Assert.False(Directory.Exists(GetFolder("a")));
    }

    [Fact]
    public void An_empty_file_is_as_good_as_none()
    {
        Write("a", 0);

        Assert.Empty(_sut.List("a"));
    }

    // Jellyfin 10.11 would hand them out for the new file, whoever made them.
    [Theory]
    [InlineData("another file", false, false)]
    [InlineData("another file", true, false)]
    [InlineData("first", false, true)]
    public void What_was_made_of_a_file_that_is_another_one_now_goes(string now, bool wasThere, bool stays)
    {
        Make("a", bytes: 5, wasThere);

        _sut.DeleteOld(new(Guid.Empty, "a", now));

        Assert.Equal(stays, Directory.Exists(GetFolder("a")));
        Assert.Equal(stays ? 1 : 0, _sut.Count);
    }

    [Fact]
    public void What_Jellyfin_has_deleted_is_forgotten()
    {
        Make("a", bytes: 5);
        Make("b", bytes: 5);
        Directory.Delete(GetFolder("a"), recursive: true);

        _sut.ForgetWhatIsGone();

        Assert.Equal((1, 5L), (_sut.Count, _sut.Bytes));
    }

    [Fact]
    public void The_oldest_goes_when_the_room_is_used_up()
    {
        Make("old", bytes: 5);
        Make("older", bytes: 5, age: TimeSpan.FromDays(2));
        Make("wanted", bytes: 5, age: TimeSpan.FromDays(3));
        Make("not ours", bytes: 5, wasThere: true, age: TimeSpan.FromDays(4));
        _sut.Most = 16;
        Assert.True(_sut.MakeRoom(new HashSet<string> { "wanted" }));
        Assert.Equal(4, _sut.Count);

        _sut.Most = 15;
        Assert.True(_sut.MakeRoom(new HashSet<string> { "wanted" }));

        Assert.Equal((false, true, true, true), (IsThere("older"), IsThere("old"), IsThere("wanted"), IsThere("not ours")));
    }

    // Such as the fonts of a film whose subtitles somebody else has taken out before.
    [Fact]
    public void What_was_added_to_the_files_of_somebody_else_takes_room_and_goes_without_them()
    {
        Write("a", 20);
        var before = _sut.List("a");
        Write("a", 8, "font.ttf", "attachments");
        _sut.Add(new("a", "first", before));
        Assert.Equal(8, _sut.Bytes);

        _sut.Most = 9;
        Assert.True(_sut.MakeRoom(new HashSet<string>()));
        Assert.True(_sut.Knows("a"));
        _sut.Most = 8;
        Assert.True(_sut.MakeRoom(new HashSet<string>()));

        Assert.False(_sut.Knows("a"));
        Assert.Equal(before, _sut.List("a"));
    }

    [Fact]
    public void A_note_from_before_that_says_nothing_of_theirs_is_as_good_as_none()
    {
        Directory.CreateDirectory(_jellyfin.Jellyfin.At("data/everyfin"));
        File.WriteAllText(
            _jellyfin.Jellyfin.At("data/everyfin/subtitles.json"), """{"ready":{"a":{"of":"first","bytes":5,"at":"2026-12-27T12:00:00+00:00","isOurs":true}}}""");

        Assert.Equal(0, new Shelf(new(_jellyfin.Jellyfin.Paths), _jellyfin.Places, _jellyfin.Jellyfin.Clock).Count);
    }

    // Such as a folder that belongs to somebody else, since the server has run as another user.
    [Fact]
    public void A_folder_that_cannot_be_read_holds_up_nobody_and_goes_on_counting()
    {
        Make("oldest", bytes: 5, age: TimeSpan.FromDays(2));
        Make("old", bytes: 5, age: TimeSpan.FromDays(1));
        Make("gone", bytes: 5);
        Directory.Delete(GetFolder("gone"), recursive: true);
        Close("oldest");
        _sut.Most = 10;

        _sut.ForgetWhatIsGone();
        Assert.True(_sut.MakeRoom(new HashSet<string>()));

        Assert.Equal((true, false, 5L), (_sut.Knows("oldest"), _sut.Knows("old"), _sut.Bytes));
        _sut.Most = 5;
        Assert.False(_sut.MakeRoom(new HashSet<string>()));
    }

    [Fact]
    public void What_is_still_wanted_does_not_make_room()
    {
        Make("a", bytes: 5);
        Make("b", bytes: 5);
        _sut.Most = 5;

        Assert.False(_sut.MakeRoom(new HashSet<string> { "a", "b" }));

        Assert.Equal(2, _sut.Count);
    }

    private bool IsThere(string id) => Directory.Exists(GetFolder(id));

    private string GetFolder(string id, string kind = "subtitles") => _jellyfin.Jellyfin.At($"data/{kind}/{id}");

    private void Close(string id)
    {
        _closed.Add(GetFolder(id));
        File.SetUnixFileMode(GetFolder(id), UnixFileMode.None);
    }

    private void Write(string id, int bytes, string name = "1.srt", string kind = "subtitles") =>
        File.WriteAllBytes(Path.Combine(Directory.CreateDirectory(GetFolder(id, kind)).FullName, name), new byte[bytes]);

    private void Make(string id, int bytes, bool wasThere = false, TimeSpan age = default)
    {
        Write(id, bytes);
        _jellyfin.Jellyfin.Clock.Pass(-age);
        _sut.Add(new(id, "first", wasThere ? _sut.List(id) : []));
        _jellyfin.Jellyfin.Clock.Pass(age);
    }
}
