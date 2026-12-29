using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Subtitles;
using MediaBrowser.Controller.Entities.Movies;
using Xunit;
using static Jellyfin.Plugin.Everyfin.Tests.Subtitles.Tracks;

namespace Jellyfin.Plugin.Everyfin.Tests.Subtitles;

public sealed class PreparationTests : IDisposable
{
    private readonly Cinema _jellyfin = new();
    private readonly List<string> _leftAlone = [];
    private readonly Preparation _sut;

    public PreparationTests() => _sut = _jellyfin.NewPreparation();

    public void Dispose() => _jellyfin.Dispose();

    [Fact]
    public async Task Everything_that_is_wanted_is_made_ready_once()
    {
        AddNew("A");
        AddNew("B");

        await DoAll();

        Assert.Equal(["A: 1", "B: 1"], _jellyfin.Read);
        Assert.Equal(2, _jellyfin.Shelf.Count);
        Assert.False(_sut.IsWaiting);
        PassTen();
        _jellyfin.TellNews();
        await DoAll();
        Assert.Equal(2, _jellyfin.Read.Count);
    }

    [Fact]
    public async Task It_looks_again_when_there_is_news_but_not_all_the_time()
    {
        await DoAll();
        var looked = _jellyfin.Asked.Count;
        PassTen();
        Assert.False(_sut.IsWaiting);

        _jellyfin.TellNews();
        Assert.True(_sut.IsWaiting);
        await DoAll();
        _jellyfin.TellNews();
        Assert.False(_sut.IsWaiting);
        PassTen();
        Assert.True(_sut.IsWaiting);

        Assert.Equal(looked * 2, _jellyfin.Asked.Count);
    }

    [Fact]
    public async Task What_arrives_while_it_looks_is_made_ready_the_next_time()
    {
        _jellyfin.AfterFindingNew = () =>
        {
            AddNew("A");
            _jellyfin.TellNews();
        };
        await DoAll();
        _jellyfin.AfterFindingNew = null;
        Assert.Empty(_jellyfin.Read);

        PassTen();
        await DoAll();

        Assert.Equal(["A: 1"], _jellyfin.Read);
    }

    [Fact]
    public async Task What_was_replaced_is_made_anew()
    {
        var film = AddNew("A");
        await DoAll();

        _jellyfin.GetFile(film).ETag = "second";
        _jellyfin.Inside[1] = "other words";
        PassTen();
        _jellyfin.TellNews();
        await DoAll();

        Assert.Equal(["1.srt: other words", "1.srt.meta: note"], _jellyfin.ListFiles(film));
        Assert.Equal(1, _jellyfin.Shelf.Count);
    }

    // Jellyfin keeps them by the number of the track, and would hand out those of another one.
    [Fact]
    public async Task When_the_tracks_get_other_numbers_what_is_there_goes_at_once()
    {
        var film = AddNew("A");
        var other = AddNew("B");
        await DoAll();

        _jellyfin.AddBeside(film);

        Assert.Empty(_jellyfin.ListFiles(film));
        Assert.Equal(["1.srt: words", "1.srt.meta: note"], _jellyfin.ListFiles(other));
        PassTen();
        await DoAll();
        Assert.Equal(["2.srt: words", "2.srt.meta: note"], _jellyfin.ListFiles(film));
        Assert.Equal(["A: 1", "B: 1", "A: 2"], _jellyfin.Read);
    }

    [Fact]
    public async Task What_changes_and_was_never_made_ready_is_left_alone()
    {
        var film = _jellyfin.AddFilm("A", Words());
        var folder = Directory.CreateDirectory(_jellyfin.Jellyfin.At($"data/subtitles/{film.Id:N}")).FullName;
        await File.WriteAllTextAsync(Path.Combine(folder, "1.srt"), "earlier", TestContext.Current.CancellationToken);
        await DoAll();

        _jellyfin.AddBeside(film);

        Assert.Equal(["1.srt: earlier"], _jellyfin.ListFiles(film));
    }

    [Fact]
    public async Task What_has_failed_waits_for_news_and_holds_up_nobody()
    {
        AddNew("A");
        AddNew("B");
        _jellyfin.Reading = (places, _) => _jellyfin.Read.Last().StartsWith('A') ? throw new InvalidOperationException("ffmpeg has failed") : Task.CompletedTask;

        await Assert.ThrowsAsync<InvalidDataException>(DoAll);
        await DoAll();
        Assert.Equal(["A: 1", "B: 1"], _jellyfin.Read);
        Assert.False(_sut.IsWaiting);

        PassTen();
        _jellyfin.TellNews();
        await Assert.ThrowsAsync<InvalidDataException>(DoAll);
        await DoAll();
        Assert.Equal(["A: 1", "B: 1", "A: 1"], _jellyfin.Read);
    }

    [Fact]
    public async Task What_has_failed_too_often_is_left_alone()
    {
        _leftAlone.Add(AddNew("A").Id.ToString("N"));
        AddNew("B");

        await DoAll();

        Assert.Equal(["B: 1"], _jellyfin.Read);
    }

    [Fact]
    public async Task What_was_stopped_is_still_the_next_one()
    {
        AddNew("A");
        using var stop = new CancellationTokenSource();
        _jellyfin.Reading = (_, token) => Task.Delay(Timeout.Infinite, token);
        var job = _sut.FindNext(IsLeftAlone, stop.Token)!;

        var doing = _sut.Do(job, stop.Token);
        await stop.CancelAsync();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => doing);

        Assert.True(_sut.IsWaiting);
        _jellyfin.Reading = null;
        await DoAll();
        Assert.Equal(["A: 1", "A: 1"], _jellyfin.Read);
    }

    [Fact]
    public async Task A_film_that_is_gone_by_now_holds_up_nobody()
    {
        var gone = AddNew("A");
        AddNew("B");
        Assert.Equal(gone.Id.ToString("N"), _sut.FindNext(IsLeftAlone, CancellationToken.None)!.Id);
        _jellyfin.Items.Remove(gone);

        await DoAll();

        Assert.Equal(["B: 1"], _jellyfin.Read);
        Assert.False(_sut.IsWaiting);
    }

    // Such as a folder that belongs to somebody else, since the server has run as another user.
    [Fact]
    public async Task A_title_whose_folder_cannot_be_read_holds_up_nobody_and_comes_again()
    {
        var closed = Directory.CreateDirectory(_jellyfin.Jellyfin.At($"data/subtitles/{AddNew("A").Id:N}")).FullName;
        AddNew("B");
        File.SetUnixFileMode(closed, UnixFileMode.None);
        try
        {
            await DoAll();
            PassTen();
            _jellyfin.TellNews();
            await DoAll();
        }
        finally
        {
            File.SetUnixFileMode(closed, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        }

        Assert.Equal(["B: 1"], _jellyfin.Read);
        Assert.Equal([$"Everyfin has to leave out the subtitles of {Path.GetFileName(closed)}: Access to the path '{closed}' is denied."], _jellyfin.Log.Lines);
        PassTen();
        _jellyfin.TellNews();
        await DoAll();
        Assert.Equal(["B: 1", "A: 1"], _jellyfin.Read);
    }

    // It would count as a failure for good otherwise.
    [Fact]
    public async Task A_film_on_a_disk_that_is_away_is_made_ready_once_it_is_back()
    {
        var path = _jellyfin.GetFile(AddNew("A")).Path;
        File.Delete(path);

        await DoAll();
        Assert.Empty(_jellyfin.Read);

        await File.WriteAllTextAsync(path, "film", TestContext.Current.CancellationToken);
        PassTen();
        _jellyfin.TellNews();
        await DoAll();
        Assert.Equal(["A: 1"], _jellyfin.Read);
    }

    // There may be no other job for weeks.
    [Fact]
    public async Task What_goes_beyond_the_room_makes_the_oldest_go_at_once()
    {
        var old = AddNew("A");
        await DoAll();
        _jellyfin.New.Clear();
        var film = AddNew("B");
        _jellyfin.Shelf.Most = _jellyfin.Shelf.Bytes + 1;
        PassTen();
        _jellyfin.TellNews();

        await DoAll();

        Assert.Empty(_jellyfin.ListFiles(old));
        Assert.Equal(["1.srt: words", "1.srt.meta: note"], _jellyfin.ListFiles(film));
    }

    [Fact]
    public async Task Without_room_it_waits_for_news()
    {
        AddNew("A");
        AddNew("B");
        _jellyfin.Shelf.Most = 1;

        await DoAll();

        Assert.Equal(["A: 1"], _jellyfin.Read);
        Assert.False(_sut.IsWaiting);
    }

    [Fact]
    public void What_is_half_done_goes_and_what_was_there_stays()
    {
        var film = AddNew("A");
        var folder = Directory.CreateDirectory(_jellyfin.Jellyfin.At($"data/subtitles/{film.Id:N}")).FullName;
        File.WriteAllText(Path.Combine(folder, "1.srt"), "earlier");
        var job = _sut.FindNext(IsLeftAlone, CancellationToken.None)!;
        File.WriteAllText(Path.Combine(folder, "2.srt"), "half");

        _sut.CleanUp(job);

        Assert.Equal(["1.srt: earlier"], _jellyfin.ListFiles(film));
    }

    [Theory]
    [InlineData(true, false, true)]
    [InlineData(false, false, false)]
    [InlineData(true, true, false)]
    public void It_works_when_it_is_on_and_nobody_watches(bool isOn, bool isWatched, bool expected)
    {
        var watching = _jellyfin.Jellyfin.NewWatching();
        if (isWatched)
        {
            _jellyfin.Jellyfin.Play();
        }

        _sut.IsOn = isOn;

        Assert.Equal((isOn, expected), (_sut.IsWaiting, _sut.MayWork(watching)));
    }

    private Movie AddNew(string name)
    {
        var film = _jellyfin.AddFilm(name, Words());
        _jellyfin.New.Add(film);
        return film;
    }

    private void PassTen() => _jellyfin.Jellyfin.Clock.Pass(TimeSpan.FromMinutes(10));

    private bool IsLeftAlone(Job job) => _leftAlone.Contains(job.Id);

    /// <summary>As the queue does it, but without its guards.</summary>
    private async Task DoAll()
    {
        while (_sut.IsWaiting && _sut.FindNext(IsLeftAlone, CancellationToken.None) is { } job)
        {
            await _sut.Do(job, CancellationToken.None);
        }
    }
}
