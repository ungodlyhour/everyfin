using System.Diagnostics;
using System.Globalization;
using Jellyfin.Plugin.Everyfin.Subtitles;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.Entities;
using Xunit;
using static Jellyfin.Plugin.Everyfin.Tests.Subtitles.Tracks;

namespace Jellyfin.Plugin.Everyfin.Tests.Subtitles;

public sealed class ExtractionTests : IDisposable
{
    private const string NoWords = "1\n00:00:00,000 --> 00:00:00,001\n\n";

    /// <summary>What a script does until it is ended: it waits for a word that nobody says.</summary>
    private const string Wait = "read never";

    /// <summary>How long it waits until it looks for the ffmpeg again.</summary>
    private static readonly TimeSpan Glance = TimeSpan.FromMilliseconds(100);

    private readonly Cinema _jellyfin = new();
    private readonly CancellationTokenSource _stop = new();

    private static CancellationToken Now => TestContext.Current.CancellationToken;

    public void Dispose()
    {
        _stop.Dispose();
        _jellyfin.Dispose();
    }

    [Fact]
    public async Task All_tracks_come_out_in_one_reading_and_the_fonts_with_them()
    {
        var film = _jellyfin.AddFilm("Film", Words(), Styled());
        _jellyfin.GetFile(film).MediaAttachments = [new MediaAttachment()];

        await Take(film);

        Assert.Equal(["Film: 1, 2"], _jellyfin.Read);
        Assert.Equal(["1.srt: words", "1.srt.meta: note", "2.ass: words", "2.ass.meta: note"], _jellyfin.ListFiles(film));
        Assert.Equal(["font.ttf: font"], _jellyfin.ListFiles(film, "attachments"));
    }

    // When all tracks are there, a second call with none can only pick up the report of another ffmpeg.
    [Fact]
    public async Task A_report_for_nothing_cannot_take_away_a_whole_track()
    {
        var film = _jellyfin.AddFilm("Film", Words());
        _jellyfin.OnTurn = _ =>
        {
            if (!_jellyfin.GetFile(film).MediaStreams.Any(track => track.SupportsExternalStream))
            {
                File.WriteAllText(Path.Combine(_jellyfin.Kept.Cache, "ffmpeg.log"), Cinema.CutReport);
            }

            return Task.CompletedTask;
        };

        await Take(film);

        Assert.Equal(["1.srt: words", "1.srt.meta: note"], _jellyfin.ListFiles(film));
    }

    [Theory]
    [InlineData(false, true)]
    [InlineData(true, false)]
    public async Task Fonts_nobody_needs_stay_where_they_are(bool isStyled, bool hasFonts)
    {
        var film = _jellyfin.AddFilm("Film", isStyled ? Styled() : Words());
        _jellyfin.GetFile(film).MediaAttachments = hasFonts ? [new MediaAttachment()] : [];

        await Take(film);

        Assert.Empty(_jellyfin.ListFiles(film, "attachments"));
    }

    [Fact]
    public void Only_what_Jellyfin_can_take_out_counts()
    {
        var inside = Words();
        var (beside, inPictures, inOneOfTheirs, picture) = (Words(), Track("DVDSUB"), Words(), Track("h264"));
        (beside.IsExternal, beside.Path) = (true, "/films/Film.srt");
        (inOneOfTheirs.IsExternal, inOneOfTheirs.Path) = (true, "/films/Film.MKS");
        (inPictures.SupportsExternalStream, picture.Type) = (false, MediaStreamType.Video);

        Assert.Equal([inside, inOneOfTheirs], Extraction.GetTracks(new() { MediaStreams = [picture, inside, beside, inPictures, inOneOfTheirs] }));
    }

    // Jellyfin would read the whole film again for each of them, every time.
    [Fact]
    public async Task A_track_without_a_line_gets_one_that_shows_nothing()
    {
        var film = _jellyfin.AddFilm("Film", Words(), Words(), Pictures());
        (_jellyfin.Inside[2], _jellyfin.Inside[3]) = (string.Empty, string.Empty);

        await Take(film);

        Assert.Equal(["Film: 1, 2, 3", "Film: 2, 3", "Film: 1"], _jellyfin.Read);
        Assert.Equal(
            ["1.srt: words", "1.srt.meta: note", $"2.srt: {NoWords}", "2.srt.meta: note", "3.sup: PG\0\0\0\0\0\0\0\0\ufffd\0\0", "3.sup.meta: note"],
            _jellyfin.ListFiles(film));
    }

    [Theory]
    [InlineData("10.11.0")]
    [InlineData("10.11.11")]
    public async Task Before_Jellyfin_12_it_has_no_note(string version)
    {
        _jellyfin.Version = new(version);
        var film = _jellyfin.AddFilm("Film", Words(), Words());
        _jellyfin.Inside[2] = string.Empty;

        await Take(film);

        Assert.Equal(["1.srt: words", $"2.srt: {NoWords}"], _jellyfin.ListFiles(film));
    }

    // Jellyfin takes them out of one file after the other, and gives up at the first in which a track is empty.
    [Theory]
    [InlineData("10.11.0")]
    [InlineData("10.11.11")]
    [InlineData("12.4.0")]
    public async Task Words_beside_the_film_come_out_also_when_a_track_inside_is_empty(string version)
    {
        _jellyfin.Version = new(version);
        var film = _jellyfin.AddFilm("Film", Words(), Words(), Beside("/films/Film.mks"), Beside("/films/Film.mks"), Beside("/films/Film.de.mks"));
        (_jellyfin.Inside[2], _jellyfin.Inside[4]) = (string.Empty, string.Empty);

        await Take(film);

        Assert.Equal(
            ["1.srt: words", $"2.srt: {NoWords}", "3.srt: words", $"4.srt: {NoWords}", "5.srt: words"],
            _jellyfin.ListFiles(film).Where(file => !file.EndsWith(": note", StringComparison.Ordinal)));
    }

    // Jellyfin 12 has noted nothing of the film then, and takes nothing without a note for what there is.
    [Theory]
    [InlineData("10.11.11", $"1.srt: {NoWords}", "2.srt: words")]
    [InlineData("12.4.0", "2.srt: words", "2.srt.meta: note")]
    public async Task Words_beside_the_film_come_out_also_when_there_are_none_inside(string version, params string[] expected)
    {
        _jellyfin.Version = new(version);
        var film = _jellyfin.AddFilm("Film", Words(), Beside("/films/Film.mks"));
        _jellyfin.Inside[1] = string.Empty;

        await Take(film);

        Assert.Equal(expected, _jellyfin.ListFiles(film));
        Assert.Equal(["Film: 1", "Film: 2", "Film: 1"], _jellyfin.Read);
    }

    // An app has asked for them meanwhile. Jellyfin has seen for it that one is missing, and tries that one again when it is its turn.
    [Theory]
    [InlineData("10.11.11")]
    [InlineData("12.4.0")]
    public async Task Whoever_asks_in_between_takes_away_nothing_for_good(string version)
    {
        _jellyfin.Version = new(version);
        var film = _jellyfin.AddFilm("Film", Words(), Words());
        _jellyfin.Inside[2] = string.Empty;
        var asking = 2;
        _jellyfin.OnTurn = _ =>
        {
            if (asking > 0 && File.Exists(NewFolder(film, "2.srt")))
            {
                asking--;
                _jellyfin.Report = null;
                File.Delete(NewFolder(film, "2.srt"));
            }

            return Task.CompletedTask;
        };

        await Take(film);

        Assert.Equal(0, asking);
        Assert.Contains($"2.srt: {NoWords}", _jellyfin.ListFiles(film));
    }

    [Fact]
    public async Task With_somebody_asking_all_the_time_it_comes_to_an_end()
    {
        var film = _jellyfin.AddFilm("Film", Words(), Words());
        _jellyfin.Inside[2] = string.Empty;
        _jellyfin.OnTurn = _ =>
        {
            File.Delete(NewFolder(film, "2.srt"));
            return Task.CompletedTask;
        };

        await Take(film);

        Assert.Equal(["Film: 1, 2", "Film: 2", "Film: 1", "Film: 2", "Film: 2", "Film: 2"], _jellyfin.Read);
    }

    [Fact]
    public async Task What_was_empty_by_chance_is_not_empty()
    {
        var film = _jellyfin.AddFilm("Film", Words(), Words());
        _jellyfin.Inside[2] = string.Empty;
        _jellyfin.Reading = (places, _) =>
        {
            _jellyfin.Inside[2] = places.Length == 1 ? "late words" : string.Empty;
            return Task.CompletedTask;
        };

        await Take(film);

        Assert.Equal(["Film: 1, 2", "Film: 2"], _jellyfin.Read);
        Assert.Equal(["1.srt: words", "2.srt: late words", "2.srt.meta: note"], _jellyfin.ListFiles(film));
    }

    [Fact]
    public async Task A_kind_that_nothing_stands_for_stays_empty()
    {
        var film = _jellyfin.AddFilm("Film", Words(), Styled());
        _jellyfin.Inside[2] = string.Empty;

        await Take(film);

        Assert.Equal(["1.srt: words", "1.srt.meta: note"], _jellyfin.ListFiles(film));
    }

    // Each could be a disk that is away just now, so nothing is put there.
    [Fact]
    public async Task A_film_that_gives_nothing_at_all_has_failed()
    {
        var film = _jellyfin.AddFilm("Film", Words(), Words());
        (_jellyfin.Inside[1], _jellyfin.Inside[2]) = (string.Empty, string.Empty);

        var error = await Assert.ThrowsAsync<InvalidDataException>(() => Take(film));

        Assert.Equal($"Jellyfin has got no subtitles out of {_jellyfin.GetFile(film).Path}", error.Message);
        Assert.Equal(["Film: 1, 2"], _jellyfin.Read);
        Assert.Empty(_jellyfin.ListFiles(film));
    }

    // Jellyfin takes the half that it has got for all that there is, and ffmpeg ends as if all was well when a disk gives it no more.
    [Theory]
    [InlineData(Cinema.BrokenReport)]
    [InlineData(Cinema.FullDiskReport)]
    [InlineData(Cinema.CutReport)]
    [InlineData(null)]
    public async Task What_was_not_read_to_the_end_leaves_nothing_half_done(string? report)
    {
        _jellyfin.Version = new(10, 11, 11);
        var film = _jellyfin.AddFilm("Film", Words(), Words());
        var earlier = NewFolder(film, "1.srt");
        await File.WriteAllTextAsync(earlier, "earlier", Now);
        _jellyfin.Inside[2] = "half";
        _jellyfin.Report = report;

        var error = await Assert.ThrowsAsync<InvalidDataException>(() => Take(film, [earlier]));

        Assert.Equal($"{_jellyfin.GetFile(film).Path} was not read to its end", error.Message);
        Assert.Equal(["1.srt: earlier"], _jellyfin.ListFiles(film));
    }

    // Jellyfin 12 makes what has no note anew, such as everything that is there from before.
    [Fact]
    public async Task What_was_there_and_is_only_half_there_now_goes_too()
    {
        var film = _jellyfin.AddFilm("Film", Words(), Words());
        var (noted, other) = (NewFolder(film, "1.srt"), NewFolder(film, "2.srt"));
        foreach (var file in new[] { noted, $"{noted}.meta", other })
        {
            await File.WriteAllTextAsync(file, "earlier", Now);
            File.SetLastWriteTimeUtc(file, DateTime.UtcNow.AddMinutes(-1));
        }

        _jellyfin.Report = Cinema.BrokenReport;

        await Assert.ThrowsAsync<InvalidDataException>(() => Take(film, [noted, $"{noted}.meta", other]));

        Assert.Equal(["1.srt: earlier", "1.srt.meta: earlier"], _jellyfin.ListFiles(film));
    }

    // The first 10.11 would leave it at that, whoever has left it there.
    [Fact]
    public async Task An_empty_file_from_before_is_made_anew()
    {
        _jellyfin.Version = new(10, 11, 0);
        var film = _jellyfin.AddFilm("Film", Words());
        await File.WriteAllTextAsync(NewFolder(film, "1.srt"), string.Empty, Now);

        await Take(film);

        Assert.Equal(["1.srt: words"], _jellyfin.ListFiles(film));
    }

    [Fact]
    public async Task What_is_there_already_needs_no_word_of_ffmpeg()
    {
        var film = _jellyfin.AddFilm("Film", Words());
        await Take(film);
        _jellyfin.Report = null;

        await Take(film, [.. _jellyfin.Shelf.List($"{film.Id:N}")]);

        Assert.Single(_jellyfin.Read);
    }

    // Whatever Jellyfin starts later is not to write there.
    [Fact]
    public async Task Nothing_of_what_ffmpeg_says_is_left()
    {
        await Take(_jellyfin.AddFilm("Film", Words()));

        lock (Report.Turn)
        {
            Assert.Null(Environment.GetEnvironmentVariable("FFREPORT"));
        }

        Assert.Empty(Directory.EnumerateFiles(_jellyfin.Jellyfin.At("cache"), "*", SearchOption.AllDirectories));
    }

    [Fact]
    public async Task Jellyfin_12_ends_by_itself_when_it_is_told_to()
    {
        var film = _jellyfin.AddFilm("Film", Words());
        _jellyfin.Reading = (_, stop) => Task.Delay(Timeout.Infinite, stop);

        var taking = Take(film);
        await _stop.CancelAsync();

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => taking);
        Assert.Single(_jellyfin.Read);
    }

    // Whoever asks for them ends ours, and then Jellyfin takes them out for that person.
    [Theory]
    [InlineData("12.4.0")]
    [InlineData("10.11.11")]
    public async Task What_somebody_else_has_half_of_by_then_is_not_ready(string version)
    {
        _jellyfin.Version = new(version);
        var film = _jellyfin.AddFilm("Film", Words());
        _jellyfin.Reading = async (places, _) =>
        {
            await _stop.CancelAsync();
            await File.WriteAllTextAsync(places[0], "half", Now);
            throw new OperationCanceledException();
        };

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => Take(film));

        Assert.Equal(["1.srt: half"], _jellyfin.ListFiles(film));
    }

    // It goes on to the end of the film otherwise, and hands out the half that it has.
    [Fact]
    public async Task Before_that_its_ffmpeg_is_ended_and_what_is_half_done_deleted()
    {
        _jellyfin.Version = new(10, 11, 0);
        var film = _jellyfin.AddFilm("Film", Words(), Words());
        var earlier = NewFolder(film, "1.srt");
        await File.WriteAllTextAsync(earlier, "earlier", Now);
        var reading = ReadSlowly(film);

        await Stop(Take(film, [earlier]), reading);

        Assert.Equal(["1.srt: earlier"], _jellyfin.ListFiles(film));
    }

    // Jellyfin converts files beside the film into the same folder, for whoever watches, and somebody may copy what lies there.
    [Fact]
    public async Task What_belongs_to_somebody_else_goes_on()
    {
        _jellyfin.Version = new(10, 11, 0);
        var film = _jellyfin.AddFilm("Film", Words(), Words());
        var earlier = NewFolder(film, "1.srt");
        await File.WriteAllTextAsync(earlier, "earlier", Now);
        using var copies = Open($"exec 3<>\"$1\" && echo ready; {Wait}", earlier);
        using var converts = Open($"echo converted > \"$1\" && echo ready; {Wait}", NewFolder(film, "5.srt"));
        // It is not of this server, whatever it writes.
        using var starts = Open($"exec 3<&0; sh -c 'echo $$; {Wait}' other \"$1\" <&3 & wait", NewFolder(film, "2.srt"), "more");
        using var other = Process.GetProcessById(int.Parse((await starts.StandardOutput.ReadLineAsync(Now))!, CultureInfo.InvariantCulture));
        Assert.Equal("ready", await copies.StandardOutput.ReadLineAsync(Now));
        Assert.Equal("ready", await converts.StandardOutput.ReadLineAsync(Now));
        var reading = ReadSlowly(film);

        await Stop(Take(film, [earlier]), reading);

        Assert.Equal((false, false, false), (copies.HasExited, converts.HasExited, other.HasExited));
        Assert.Equal(["1.srt: earlier", "5.srt: converted\n"], _jellyfin.ListFiles(film));
        Array.ForEach([copies, converts, other, starts], process => process.Kill());
    }

    // An app has asked for the same before, and somebody sits there and waits for it.
    [Fact]
    public async Task Whoever_had_the_turn_before_is_not_slowed_down()
    {
        var film = _jellyfin.AddFilm("Film", Words());
        using var theirs = Open($"echo ready; {Wait}", NewFolder(film, "1.srt"));
        Assert.Equal("ready", await theirs.StandardOutput.ReadLineAsync(Now));
        _jellyfin.OnTurn = theirs.WaitForExitAsync;

        var taking = TakeSlowly(film);
        for (var glance = 0; glance < 3; glance++)
        {
            await _jellyfin.Jellyfin.Clock.WhenWaitingFor(Glance);
            Assert.False(TrickleTests.IsStanding(theirs.Id));
            _jellyfin.Jellyfin.Clock.Pass(Glance);
        }

        theirs.Kill(entireProcessTree: true);

        // What is read after that has no report, so this comes another time.
        await Assert.ThrowsAsync<InvalidDataException>(() => Soon(taking));
    }

    // It has just read the whole film for them, so that the plugin finds it in memory when it has to read it once more.
    [Fact]
    public async Task Whoever_asks_in_between_is_not_slowed_down()
    {
        var film = _jellyfin.AddFilm("Film", Words(), Words());
        _jellyfin.Inside[2] = string.Empty;
        var asked = new TaskCompletionSource<Process>();
        _jellyfin.OnTurn = async token =>
        {
            if (!asked.Task.IsCompleted && File.Exists(NewFolder(film, "2.srt")))
            {
                var reads = Open($"echo ready; {Wait}", NewFolder(film, "2.srt"));
                asked.SetResult(reads);
                await reads.WaitForExitAsync(token);
            }
        };

        var taking = TakeSlowly(film);

        using var theirs = await asked.Task.WaitAsync(TimeSpan.FromSeconds(10), Now);
        Assert.Equal("ready", await theirs.StandardOutput.ReadLineAsync(Now));
        Assert.False(TrickleTests.IsStanding(theirs.Id));
        theirs.Kill(entireProcessTree: true);
        await Soon(taking);
    }

    // It would stand still for ever, and whoever waits for it as well.
    [Fact]
    public async Task What_was_held_back_and_is_not_ours_goes_on_when_this_ends()
    {
        var film = _jellyfin.AddFilm("Film", Words());
        var turn = new TaskCompletionSource();
        _jellyfin.OnTurn = turn.Task.WaitAsync;
        var clock = _jellyfin.Jellyfin.Clock;
        var taking = TakeSlowly(film);
        using var theirs = Open($"echo ready; {Wait}", NewFolder(film, "1.srt"));
        await UntilStanding(theirs, clock);

        await _stop.CancelAsync();

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => Soon(taking));
        Assert.False(TrickleTests.IsStanding(theirs.Id));
        theirs.Kill(entireProcessTree: true);
    }

    // The film would be read to its end while somebody watches.
    [Fact]
    public async Task Its_ffmpeg_ends_also_when_nothing_can_be_deleted()
    {
        _jellyfin.Version = new(10, 11, 0);
        var film = _jellyfin.AddFilm("Film", Words(), Words());
        var folder = Path.GetDirectoryName(NewFolder(film, "2.srt"))!;
        var reading = ReadSlowly(film);
        var taking = Take(film);
        await Soon(reading.Opened);
        File.SetUnixFileMode(folder, UnixFileMode.UserRead | UnixFileMode.UserExecute);
        try
        {
            await _stop.CancelAsync();

            await Assert.ThrowsAsync<UnauthorizedAccessException>(() => Soon(taking));
            Assert.True(reading.Ended.IsCompleted);
        }
        finally
        {
            File.SetUnixFileMode(folder, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        }
    }

    [Theory]
    [InlineData(12)]
    [InlineData(10)]
    public async Task Until_somebody_stops_it_nothing_does(int version)
    {
        _jellyfin.Version = new(version, 11, 0);
        var film = _jellyfin.AddFilm("Film", Words());
        var finish = new TaskCompletionSource();
        _jellyfin.Reading = (_, token) => finish.Task.WaitAsync(token);

        var taking = Take(film);
        Assert.False(taking.IsCompleted);
        finish.SetResult();
        await taking;

        Assert.NotEmpty(_jellyfin.ListFiles(film));
        Assert.Single(_jellyfin.Read);
    }

    // It would read as fast as it can beside somebody who watches, and before Jellyfin 12 nothing would stop it any more.
    [Theory]
    [InlineData(12)]
    [InlineData(10)]
    public async Task What_nothing_holds_back_any_more_is_ended(int version)
    {
        _jellyfin.Version = new(version, 11, 0);
        var film = _jellyfin.AddFilm("Film", Words(), Words());
        var reading = ReadSlowly(film, endsWhenTold: version == 12);
        var broken = new Trickle(_jellyfin.Jellyfin.NewWatching(), new BrokenClock());

        var taking = _jellyfin.NewExtraction().Take(_jellyfin.GetFile(film), [], _stop.Token, broken);

        var error = await Assert.ThrowsAsync<InvalidOperationException>(() => Soon(taking));
        Assert.Equal("broken", error.Message);
        Assert.True(reading.Ended.IsCompleted);
    }

    // As when the server has too many files open.
    [Fact]
    public async Task While_no_process_can_be_listed_it_looks_again()
    {
        _jellyfin.Version = new(10, 11, 0);
        var film = _jellyfin.AddFilm("Film", Words(), Words());
        var list = _jellyfin.Jellyfin.At("processes");
        var reading = ReadSlowly(film);
        var clock = _jellyfin.Jellyfin.Clock;
        var glance = TimeSpan.FromMilliseconds(50);
        var taking = _jellyfin.NewExtraction(list, clock).Take(_jellyfin.GetFile(film), [], _stop.Token);
        await Soon(reading.Opened);
        await _stop.CancelAsync();
        await clock.WhenWaitingFor(glance);
        clock.Pass(glance);
        await clock.WhenWaitingFor(glance);
        Assert.False(taking.IsCompleted || reading.Ended.IsCompleted);

        Directory.CreateSymbolicLink(list, "/proc");
        clock.Pass(glance);

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => Soon(taking));
        Assert.True(reading.Ended.IsCompleted);
    }

    [Fact]
    public async Task Fonts_that_fail_leave_the_subtitles_alone()
    {
        var film = _jellyfin.AddFilm("Film", Styled());
        _jellyfin.GetFile(film).MediaAttachments = [new MediaAttachment()];
        _jellyfin.ReadingFonts = (_, _) => throw new InvalidOperationException("ffmpeg has failed");

        await Take(film);

        Assert.Equal(["1.ass: words", "1.ass.meta: note"], _jellyfin.ListFiles(film));
        Assert.Empty(_jellyfin.ListFiles(film, "attachments"));
    }

    [Theory]
    [InlineData("12.0.0", true, true)]
    [InlineData("12.4.0", false, true)]
    [InlineData("10.11.11", true, false)]
    public void Which_Jellyfin_ends_by_itself(string version, bool isLinux, bool expected) => Assert.Equal(expected, Extraction.StopsWhenTold(new(version), isLinux));

    [Fact]
    public void Where_nothing_could_end_it_the_page_says_what_is_needed()
    {
        var error = Assert.Throws<PlatformNotSupportedException>(() => Extraction.StopsWhenTold(new(10, 11, 11), isLinux: false));

        Assert.Equal("Needs Jellyfin 12.", error.Message);
    }

    /// <summary>A process that somebody else has started. It does what the script says with these files.</summary>
    internal static Process Open(string script, params string[] files) =>
        Process.Start(new ProcessStartInfo("sh", ["-c", script, "sh", .. files]) { RedirectStandardInput = true, RedirectStandardOutput = true })!;

    internal static async Task UntilStanding(Process process, StandingClock clock)
    {
        await clock.WhenWaitingFor(Glance);
        Assert.Equal("ready", await process.StandardOutput.ReadLineAsync(Now));
        clock.Pass(Glance);
        await clock.WhenWaitingFor(TimeSpan.FromMilliseconds(800));
        await TrickleTests.Until(() => TrickleTests.IsStanding(process.Id));
    }

    private static Task Soon(Task task) => task.WaitAsync(TimeSpan.FromSeconds(10), Now);

    /// <summary>
    /// Has the second track taken out by an ffmpeg that writes half of it and does not come to an end by itself, as with a slow disk. It is
    /// started by a script, as on servers that have something of their own around ffmpeg.
    /// </summary>
    private (Task Opened, Task Ended) ReadSlowly(BaseItem film, bool endsWhenTold = false)
    {
        var (opened, ended) = (new TaskCompletionSource(), new TaskCompletionSource());
        _jellyfin.Reading = async (places, token) =>
        {
            var place = NewFolder(film, "2.srt");
            Assert.Contains(place, places);
            using var script = Open($"sh -c 'echo half > \"$1\"; echo $$; {Wait}' ffmpeg \"$1\"; exit 1", place);
            await using var _ = endsWhenTold ? token.Register(() => script.Kill(entireProcessTree: true)) : default;

            // Whoever ends it at once may be there before it has begun, or has said so.
            if (await script.StandardOutput.ReadLineAsync(Now) is { } id)
            {
                opened.SetResult();
                try
                {
                    using var ffmpeg = Process.GetProcessById(int.Parse(id, CultureInfo.InvariantCulture));
                    await ffmpeg.WaitForExitAsync(Now);
                }
                catch (ArgumentException)
                {
                    // It has ended already.
                }
            }

            await script.WaitForExitAsync(Now);
            ended.SetResult();
            throw new InvalidOperationException("ffmpeg has failed");
        };
        return (opened.Task, ended.Task);
    }

    private async Task Stop(Task taking, (Task Opened, Task Ended) reading)
    {
        await Soon(reading.Opened);
        await _stop.CancelAsync();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => Soon(taking));
        Assert.True(reading.Ended.IsCompleted);
    }

    private Task Take(BaseItem film, params string[] wasThere) => _jellyfin.NewExtraction().Take(_jellyfin.GetFile(film), wasThere, _stop.Token);

    /// <summary>As beside somebody who watches.</summary>
    private Task TakeSlowly(BaseItem film) =>
        _jellyfin.NewExtraction().Take(_jellyfin.GetFile(film), [], _stop.Token, _jellyfin.NewTrickle(_jellyfin.Jellyfin.NewWatching()));

    private string NewFolder(BaseItem film, string name) =>
        Path.Combine(Directory.CreateDirectory(_jellyfin.Jellyfin.At($"data/subtitles/{film.Id:N}")).FullName, name);
}
