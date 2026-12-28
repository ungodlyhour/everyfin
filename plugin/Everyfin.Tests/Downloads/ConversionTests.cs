using System.Diagnostics;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Downloads;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Model.Entities;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Downloads;

public sealed class ConversionTests : IDisposable
{
    private readonly Studio _jellyfin = new();
    private readonly Person _kim;

    public ConversionTests() => _kim = _jellyfin.AddPerson();

    private static CancellationToken End => TestContext.Current.CancellationToken;

    public void Dispose() => _jellyfin.Dispose();

    [Fact]
    public async Task It_makes_the_picture_and_then_the_whole_film()
    {
        var film = _jellyfin.Order(_kim, _jellyfin.AddFilm());

        await DoNext(_jellyfin.NewConversion());

        Assert.Equal(["film"], _jellyfin.Files);
        Assert.Equal((_jellyfin.Jellyfin.Clock.GetUtcNow(), 16, null), (_jellyfin.Find(film).MadeAt, _jellyfin.Find(film).Size, _jellyfin.Find(film).Folder));
        Assert.Collection(
            _jellyfin.Told,
            line => Assert.Contains(" -start_number 0 ", line, StringComparison.Ordinal),
            line => Assert.Contains("-itsoffset 0.500000 ", line, StringComparison.Ordinal));
    }

    [Fact]
    public void Nothing_is_done_until_somebody_orders_something()
    {
        var sut = _jellyfin.NewConversion();
        Assert.False(sut.IsWaiting);

        _jellyfin.Order(_kim, _jellyfin.AddFilm());
        Assert.True(sut.IsWaiting);
        sut.Setup = null;
        Assert.False(sut.IsWaiting);
    }

    // To look again each time costs a question to every service for TV.
    [Fact]
    public void What_cannot_be_made_now_is_looked_at_only_now_and_then()
    {
        var film = _jellyfin.AddFilm();
        _jellyfin.Order(_kim, film);
        film.HiddenFrom.Add(_kim.Id);
        var sut = _jellyfin.NewConversion();

        Assert.Null(FindNext(sut));

        Assert.False(sut.IsWaiting);
        _jellyfin.Jellyfin.Clock.Pass(sut.BetweenLooks);
        Assert.True(sut.IsWaiting);
        Assert.Null(FindNext(sut));
        _jellyfin.Order(_kim, _jellyfin.AddFilm());
        Assert.True(sut.IsWaiting);
    }

    // It hands out the same film whether it was broken off or not.
    [Fact]
    public async Task Broken_off_it_goes_on_after_the_last_whole_piece()
    {
        var film = _jellyfin.Order(_kim, _jellyfin.AddFilm());
        var sut = _jellyfin.NewConversion();

        await BreakOff(sut, "2");

        Assert.Equal(["0.mp4", "1.mp4", "head-0.mp4", "list-0.m3u8", "mark"], _jellyfin.Files);
        Assert.Equal(120, _jellyfin.NewStock().GetMade(_jellyfin.Find(film)));
        Assert.True(sut.IsWaiting);
        _jellyfin.NewOrders();
        sut = _jellyfin.NewConversion();
        await DoNext(sut);

        Assert.Equal(["film"], _jellyfin.Files);
        Assert.Contains(" -ss 120.480 ", _jellyfin.Told[1], StringComparison.Ordinal);
        Assert.Equal(3, _jellyfin.Told.Length);
    }

    [Fact]
    public async Task Broken_off_while_the_sound_is_added_it_keeps_the_picture()
    {
        _jellyfin.Order(_kim, _jellyfin.AddFilm());
        var sut = _jellyfin.NewConversion();
        await BreakOff(sut, "sound");
        Assert.DoesNotContain("whole.mp4", _jellyfin.Files);

        await DoNext(sut);

        Assert.Equal(["film"], _jellyfin.Files);
        Assert.Equal([true, false, false], _jellyfin.Told.Select(line => line.Contains(" -f hls ", StringComparison.Ordinal)));
    }

    // Where the system ends the server, it often ends ffmpeg with it, which then writes the end of its list wherever it is.
    [Theory]
    [InlineData(Studio.Seconds)]
    // So little is missing that it might be the end of the film.
    [InlineData(145)]
    public async Task What_somebody_else_has_ended_is_not_the_whole_picture(int seconds)
    {
        var film = _jellyfin.AddFilm();
        film.File.RunTimeTicks = TimeSpan.FromSeconds(seconds).Ticks;
        var ordered = _jellyfin.Order(_kim, film);
        await BreakOff(_jellyfin.NewConversion(), "2", ("ended", "ended.tmp"));
        Assert.Equal(120, _jellyfin.NewStock().GetMade(_jellyfin.Find(ordered)));
        _jellyfin.NewOrders();

        await DoNext(_jellyfin.NewConversion());

        Assert.Equal(["film"], _jellyfin.Files);
        Assert.Contains(" -ss 120.480 ", _jellyfin.Told[1], StringComparison.Ordinal);
        Assert.Equal(3, _jellyfin.Told.Length);
    }

    [Theory]
    [InlineData("the notes cannot be written")]
    [InlineData("in the middle of it")]
    [InlineData("right after it")]
    public async Task Broken_off_while_the_pieces_move_it_loses_none(string how)
    {
        var film = _jellyfin.Order(_kim, _jellyfin.AddFilm());
        var sut = _jellyfin.NewConversion();
        await BreakOff(sut, "2");
        var before = Folder(_jellyfin.Find(film).Folder!);
        switch (how)
        {
            case "the notes cannot be written":
                var notes = _jellyfin.Jellyfin.At("data/everyfin");
                File.SetUnixFileMode(notes, UnixFileMode.UserRead | UnixFileMode.UserExecute);
                await Assert.ThrowsAsync<UnauthorizedAccessException>(() => DoNext(sut));
                File.SetUnixFileMode(notes, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
                break;
            default:
                var after = Directory.CreateDirectory(Folder("after")).FullName;
                foreach (var file in Directory.GetFiles(before).Where(file => how != "in the middle of it" || !file.EndsWith("1.mp4", StringComparison.Ordinal)))
                {
                    File.Move(file, Path.Combine(after, Path.GetFileName(file)));
                }

                if (how != "in the middle of it")
                {
                    Directory.Delete(before);
                }

                _jellyfin.Orders.Change(film.Id, film => film with { Folder = "after", MovedFrom = Path.GetFileName(before) });
                break;
        }

        _jellyfin.NewOrders();
        sut = _jellyfin.NewConversion();
        sut.Tidy();
        await DoNext(sut);

        Assert.Equal(["film"], _jellyfin.Files);
        Assert.Contains(" -start_number 2 ", _jellyfin.Told[1], StringComparison.Ordinal);
    }

    // Without a container, an ffmpeg can go on by itself when the server has crashed.
    [Fact]
    public async Task What_still_writes_from_before_a_crash_does_no_harm()
    {
        var film = _jellyfin.Order(_kim, _jellyfin.AddFilm());
        var sut = _jellyfin.NewConversion();
        await BreakOff(sut, "1");
        var folder = Folder(_jellyfin.Find(film).Folder!);
        const string Script = "exec 3> 1.mp4.tmp; echo ready; read -r _; echo late >&3; echo late > 0.mp4; echo late > list-0.m3u8";
        using var left = Process.Start(new ProcessStartInfo("sh", ["-c", Script]) { WorkingDirectory = folder, RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true })!;
        Assert.Equal("ready", await left.StandardOutput.ReadLineAsync(TestContext.Current.CancellationToken));

        await BreakOff(sut, "2");
        left.StandardInput.Close();
        await left.WaitForExitAsync(TestContext.Current.CancellationToken);

        Assert.Null(_jellyfin.Find(film).MovedFrom);
        Assert.Equal(120, _jellyfin.NewStock().GetMade(_jellyfin.Find(film)));
        Assert.Equal(["0.mp4", "1.mp4", "all.m3u8", "head-0.mp4", "head-1.mp4", "list-0.m3u8", "list-1.m3u8", "mark"], _jellyfin.Files);
    }

    [Theory]
    [InlineData("other graphics")]
    [InlineData("another ffmpeg")]
    [InlineData("another file of the same date")]
    public async Task It_begins_anew_when_the_rest_would_not_fit(string what)
    {
        var film = _jellyfin.AddFilm();
        _jellyfin.Order(_kim, film);
        var sut = _jellyfin.NewConversion();
        await BreakOff(sut, "2");

        switch (what)
        {
            case "other graphics":
                _jellyfin.Encoders.Add("h264_nvenc");
                (_jellyfin.Options.HardwareAccelerationType, _jellyfin.Options.EnableHardwareEncoding) = (HardwareAccelerationType.nvenc, true);
                break;
            case "another ffmpeg":
                _jellyfin.EncoderVersion = new(8, 1);
                break;
            default:
                film.Replace();
                File.SetLastWriteTimeUtc(film.Path, film.DateModified);
                break;
        }

        await DoNext(sut);

        Assert.Contains(" -start_number 0 ", _jellyfin.Told[1], StringComparison.Ordinal);
    }

    [Theory]
    [InlineData("exit", "1")]
    [InlineData("empty", "")]
    [InlineData("say", "[in#0/matroska @ 0x7f] [error] Error during demuxing: Input/output error")]
    [InlineData("say", "[hls @ 0x7f] [error] av_interleaved_write_frame(): No space left on device")]
    public async Task What_is_not_whole_is_thrown_away(string how, string what)
    {
        var film = _jellyfin.Order(_kim, _jellyfin.AddFilm());
        var sut = _jellyfin.NewConversion();
        _jellyfin.Tell(how, what);

        var job = FindNext(sut)!;
        await Assert.ThrowsAsync<InvalidDataException>(() => sut.Do(job, End));
        sut.CleanUp(job);

        Assert.Empty(_jellyfin.Files);
        Assert.Null(_jellyfin.Find(film).MadeAt);
        // Not at once again: the disk may be back in an hour.
        Assert.Null(FindNext(sut));
        _jellyfin.Untell(how);
        _jellyfin.Jellyfin.Clock.Pass(sut.BetweenTries);
        await DoNext(sut);
        Assert.Equal(["film"], _jellyfin.Files);
    }

    // The queue leaves alone what has failed twice, by this name.
    [Theory]
    [InlineData(long.MaxValue, true)]
    [InlineData(1, false)]
    public async Task It_is_no_fault_of_the_film_that_there_is_no_more_room(long room, bool isSame)
    {
        var film = _jellyfin.Order(_kim, _jellyfin.AddFilm());
        var sut = _jellyfin.NewConversion();
        _jellyfin.Tell("empty");
        var job = FindNext(sut)!;
        _jellyfin.Jellyfin.Clock.Pass(TimeSpan.FromMinutes(1));

        sut.Setup = sut.Setup! with { Room = room };
        await Assert.ThrowsAsync<InvalidDataException>(() => sut.Do(job, End));

        Assert.Equal(isSame, _jellyfin.Find(film).Since == film.Since);
    }

    // A disk may be away for a moment. The film has a new folder by then.
    [Fact]
    public async Task What_cannot_be_deleted_holds_up_nobody()
    {
        _jellyfin.Order(_kim, _jellyfin.AddFilm());
        var sut = _jellyfin.NewConversion();
        var held = Directory.CreateDirectory(_jellyfin.Jellyfin.At("cache/everyfin/downloads/left/inside")).Parent!;
        File.SetUnixFileMode(held.FullName, UnixFileMode.UserRead | UnixFileMode.UserExecute);
        try
        {
            await DoNext(sut);
            sut.CleanUp(new("", "", []));
        }
        finally
        {
            File.SetUnixFileMode(held.FullName, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        }

        Assert.Equal(["film"], _jellyfin.Files);
        Assert.Single(_jellyfin.Log.Lines);
        sut.Tidy();
        Assert.False(held.Exists && Directory.Exists(held.FullName));
    }

    // Such as graphics or a disk that never answer. Everything else would wait for it.
    [Theory]
    [InlineData("0")]
    [InlineData("2")]
    [InlineData("sound")]
    public async Task One_that_writes_nothing_any_more_is_ended(string at)
    {
        var film = _jellyfin.Order(_kim, _jellyfin.AddFilm());
        var sut = _jellyfin.NewConversion();
        var (how, half) = GetWay(at);
        _jellyfin.Tell(how, at);
        var making = sut.Do(FindNext(sut)!, End);
        await Until(() => _jellyfin.Files.Contains(half));

        // One that is slow goes on for as long as it writes something now and then.
        await PassTimeToWrite(making);
        var another = Path.Combine(Folder(_jellyfin.Find(film).Folder!), "another");
        File.WriteAllText(another, "");
        File.SetLastWriteTimeUtc(another, DateTime.UtcNow.AddMinutes(1));
        await PassTimeToWrite(making);
        Assert.Equal((false, true), (making.IsCompleted, _jellyfin.IsRunning));

        await PassTimeToWrite(making);

        await Assert.ThrowsAsync<TimeoutException>(() => making);
        Assert.False(_jellyfin.IsRunning);
        Assert.Equal((_jellyfin.Jellyfin.Clock.GetUtcNow(), 0), (_jellyfin.Find(film).FailedAt, _jellyfin.Files.Length));
    }

    [Fact]
    public async Task What_it_says_beside_that_is_no_failure()
    {
        _jellyfin.Order(_kim, _jellyfin.AddFilm());
        _jellyfin.Tell("say", string.Concat(Enumerable.Repeat("[h264 @ 0x7f] [error] error while decoding MB 1 2, bytestream -5\n", 5000)));

        await DoNext(_jellyfin.NewConversion());

        Assert.Equal(["film"], _jellyfin.Files);
    }

    [Theory]
    [InlineData(180 + 9, true)]
    [InlineData(180 + 11, false)]
    [InlineData(18_180, true)]
    [InlineData(18_190, false)]
    public async Task Much_less_than_the_film_is_not_whole(int seconds, bool isWhole)
    {
        var film = _jellyfin.AddFilm();
        film.File.RunTimeTicks = TimeSpan.FromSeconds(seconds).Ticks;
        if (seconds > 1000)
        {
            // An hour a piece.
            File.WriteAllText(_jellyfin.At("ffmpeg"), File.ReadAllText(_jellyfin.At("ffmpeg")).Replace("60.000000", "6000.000000", StringComparison.Ordinal));
        }

        _jellyfin.Order(_kim, film);

        if (isWhole)
        {
            await DoNext(_jellyfin.NewConversion());
        }
        else
        {
            await Assert.ThrowsAsync<InvalidDataException>(() => DoNext(_jellyfin.NewConversion()));
        }
    }

    [Fact]
    public async Task A_film_that_is_replaced_while_it_is_made_is_not_handed_out()
    {
        var film = _jellyfin.AddFilm();
        _jellyfin.Order(_kim, film);
        var sut = _jellyfin.NewConversion();
        _jellyfin.Tell("say", "[warning] slow");
        _jellyfin.Tell("ffprobe", $"#!/bin/sh\necho another film > {film.Path}\necho 0");

        await Assert.ThrowsAsync<InvalidDataException>(() => DoNext(sut));
    }

    // The tracks may have other numbers in there. Once Jellyfin has seen it, whoever has ordered it hears that it is another one.
    [Fact]
    public void A_film_that_was_replaced_waits_until_Jellyfin_has_seen_it()
    {
        var film = _jellyfin.AddFilm();
        var ordered = _jellyfin.Order(_kim, film);
        var other = _jellyfin.Order(_kim, _jellyfin.AddFilm());
        film.Replace();

        Assert.Equal(other.Id, FindNext(_jellyfin.NewConversion())?.Id);
        Assert.False(_jellyfin.Find(ordered).HasFailed);
    }

    [Fact]
    public void What_fails_again_and_again_is_given_up_until_somebody_orders_it_again()
    {
        var film = _jellyfin.AddFilm();
        var ordered = _jellyfin.Order(_kim, film);
        var sut = _jellyfin.NewConversion();

        Assert.Null(sut.FindNext(_ => true, End));
        Assert.True(_jellyfin.Find(ordered).HasFailed);
        Assert.Null(FindNext(sut));

        _jellyfin.Jellyfin.Clock.Pass(TimeSpan.FromSeconds(1));
        Assert.Equal(ordered.Id, _jellyfin.Order(_kim, film).Id);
        Assert.False(_jellyfin.Find(ordered).HasFailed);
        var job = FindNext(sut)!;
        Assert.Equal((ordered.Id, $"{_jellyfin.Jellyfin.Clock.GetUtcNow().Ticks}-0"), (job.Id, job.Of));
    }

    // The queue leaves alone what has failed twice. A film that has got further since is another job.
    [Fact]
    public async Task Whoever_gets_further_has_not_failed()
    {
        _jellyfin.Order(_kim, _jellyfin.AddFilm());
        var sut = _jellyfin.NewConversion();
        var first = FindNext(sut)!;

        await BreakOff(sut, "1");

        Assert.NotEqual(first.Of, FindNext(sut)!.Of);
    }

    [Fact]
    public void It_works_only_in_its_hours()
    {
        var nobody = _jellyfin.Watching;
        var sut = _jellyfin.NewConversion();
        Assert.True(sut.MayWork(nobody));

        sut.Setup = new(new(new(13, 0), new(14, 0), TimeZoneInfo.Utc), long.MaxValue);
        Assert.False(sut.MayWork(nobody));
        _jellyfin.Jellyfin.Clock.Pass(TimeSpan.FromHours(1));
        Assert.True(sut.MayWork(nobody));
        _jellyfin.Jellyfin.Play();
        Assert.False(sut.MayWork(nobody));
    }

    [Theory]
    [InlineData("the right")]
    [InlineData("the title")]
    [InlineData("the wish")]
    [InlineData("the room")]
    public async Task It_is_stopped_when_somebody_loses(string what)
    {
        var nobody = _jellyfin.Watching;
        var film = _jellyfin.AddFilm();
        var ordered = _jellyfin.Orders.Add(_kim, "phone", _jellyfin.Plan(film))!;
        var sut = _jellyfin.NewConversion();
        _jellyfin.Tell("hang", "1");
        using var stop = CancellationTokenSource.CreateLinkedTokenSource(End);
        var making = sut.Do(FindNext(sut)!, stop.Token);
        await Until(() => _jellyfin.Files.Contains("1.mp4.tmp"));
        Assert.Equal((true, true), (sut.IsMaking(ordered.Film), sut.MayWork(nobody)));

        switch (what)
        {
            case "the right":
                _jellyfin.Allow(_kim, false, PermissionKind.EnableContentDownloading);
                break;
            case "the title":
                film.HiddenFrom.Add(_kim.Id);
                break;
            case "the wish":
                _jellyfin.Orders.Remove(_kim, "phone", ordered.Order.Id);
                break;
            default:
                sut.Setup = sut.Setup! with { Room = 1000 };
                break;
        }

        Assert.False(sut.MayWork(nobody));
        await stop.CancelAsync();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => making);
        Assert.Null(FindNext(sut));
        Assert.Equal((false, what == "the wish"), (sut.IsMaking(ordered.Film), _jellyfin.Files.Length == 0));
    }

    [Fact]
    public async Task Somebody_else_may_still_want_it()
    {
        var (ben, film) = (_jellyfin.AddPerson(), _jellyfin.AddFilm());
        _jellyfin.Order(_kim, film);
        _jellyfin.Order(ben, film);
        _jellyfin.Allow(_kim, false, PermissionKind.EnableContentDownloading);

        await DoNext(_jellyfin.NewConversion());

        Assert.Equal(["film"], _jellyfin.Files);
    }

    [Fact]
    public void What_cannot_be_read_holds_up_nobody_else()
    {
        var bad = _jellyfin.AddFilm();
        _jellyfin.Order(_kim, bad);
        var good = _jellyfin.Order(_kim, _jellyfin.AddFilm());
        bad.File.MediaStreams = null!;
        var sut = _jellyfin.NewConversion();

        Assert.Equal(good.Id, FindNext(sut)?.Id);
        Assert.Equal(good.Id, FindNext(sut)?.Id);
        Assert.Single(_jellyfin.Log.Lines);
    }

    [Fact]
    public void A_film_on_a_disk_that_is_away_waits()
    {
        var film = _jellyfin.AddFilm();
        _jellyfin.Order(_kim, film);
        File.Move(film.Path, $"{film.Path}.away");
        var sut = _jellyfin.NewConversion();
        Assert.Null(FindNext(sut));

        File.Move($"{film.Path}.away", film.Path);

        Assert.NotNull(FindNext(sut));
    }

    // Two of it lie there while the pieces are put together.
    [Fact]
    public async Task What_there_is_no_room_for_waits_and_what_fits_goes_first()
    {
        var large = _jellyfin.Orders.Add(_kim, "phone", _jellyfin.Plan(_jellyfin.AddFilm(), wish => wish with { Bitrate = 8_000_000 }))!.Film;
        var small = _jellyfin.Order(_kim, _jellyfin.AddFilm());
        var sut = _jellyfin.NewConversion();
        Assert.Equal(large.Id, FindNext(sut)!.Id);

        sut.Setup = sut.Setup! with { Room = (2 * large.Recipe.Bytes) - 1 };

        Assert.Equal((false, true), (sut.HasRoom(large), sut.HasRoom(small)));
        await DoNext(sut);
        Assert.NotNull(_jellyfin.Find(small).MadeAt);
        Assert.Null(FindNext(sut));
        _jellyfin.Orders.SetMade(_jellyfin.Find(small), 0);
        sut.Setup = sut.Setup! with { Room = 2 * large.Recipe.Bytes };
        Assert.True(sut.HasRoom(large));
    }

    // What is there of it already is a part of that.
    [Fact]
    public async Task A_film_that_only_just_fits_is_made_to_its_end()
    {
        var film = _jellyfin.Order(_kim, _jellyfin.AddFilm());
        var sut = _jellyfin.NewConversion();
        sut.Setup = sut.Setup! with { Room = 2 * film.Recipe.Bytes };

        foreach (var at in new[] { "1", "2", "sound" })
        {
            await BreakOff(sut, at, meanwhile: () => Assert.True(sut.MayWork(_jellyfin.Watching), at));
        }

        await DoNext(sut);
        Assert.Equal(["film"], _jellyfin.Files);
    }

    // Whoever makes it knows it as it was before it got its folder.
    [Fact]
    public void A_film_that_becomes_larger_than_it_should_needs_more_room()
    {
        const int Piece = 100_000_000;
        var film = _jellyfin.Order(_kim, _jellyfin.AddFilm());
        var (folder, sut) = (Directory.CreateDirectory(Folder("folder")).FullName, _jellyfin.NewStock());
        Assert.InRange(film.Recipe.Bytes, 0, Piece - 1);
        _jellyfin.Orders.Change(film.Id, film => film with { Folder = "folder" });
        File.WriteAllLines(Path.Combine(folder, "list-0.m3u8"), ["#EXTINF:60.000000,"]);
        using (var file = File.OpenWrite(Path.Combine(folder, "0.mp4")))
        {
            file.Write([0x05, 0xF5, 0xE1, 0x00, .. "moof"u8]);
            file.SetLength(Piece);
        }

        Assert.Equal((false, true), (sut.HasRoom(film, (2 * Piece) - 1), sut.HasRoom(film, 2 * Piece)));

        // With its sound.
        using (var file = File.OpenWrite(Path.Combine(folder, "whole.mp4")))
        {
            file.SetLength(Piece + 1000);
        }

        Assert.Equal((false, true), (sut.HasRoom(film, sut.Used - 1), sut.HasRoom(film, sut.Used)));
    }

    [Fact]
    public void A_disk_that_is_full_is_noticed()
    {
        var film = _jellyfin.Order(_kim, _jellyfin.AddFilm());
        Directory.CreateDirectory(_jellyfin.Jellyfin.At("cache/everyfin"));
        // A disk of the system without any room.
        Directory.CreateSymbolicLink(_jellyfin.Jellyfin.At("cache/everyfin/downloads"), "/proc");

        Assert.False(_jellyfin.NewConversion().HasRoom(film));
    }

    [Theory]
    [InlineData("replaced")]
    [InlineData("deleted")]
    [InlineData("lost")]
    public async Task What_was_made_of_a_film_goes_with_it(string how)
    {
        var film = _jellyfin.AddFilm();
        var ordered = _jellyfin.Order(_kim, film);
        var sut = _jellyfin.NewConversion();
        await DoNext(sut);
        sut.Tidy();
        Assert.Equal(["film"], _jellyfin.Files);

        switch (how)
        {
            case "replaced":
                film.Replace();
                film.Scan();
                break;
            case "deleted":
                _jellyfin.Films.Clear();
                break;
            default:
                // Jellyfin tidies up its cache by itself.
                Directory.Delete(_jellyfin.Jellyfin.At("cache/everyfin"), recursive: true);
                break;
        }

        sut.Tidy();

        Assert.Empty(_jellyfin.Files);
        Assert.Null(_jellyfin.Find(ordered).MadeAt);
        Assert.Equal(how == "lost", FindNext(sut) is not null);
    }

    // Its order may wait for a month, and would keep the room from others.
    [Theory]
    [InlineData("replaced")]
    [InlineData("deleted")]
    public async Task What_is_half_made_of_a_film_goes_with_it(string how)
    {
        var film = _jellyfin.AddFilm();
        var ordered = _jellyfin.Order(_kim, film);
        var sut = _jellyfin.NewConversion();
        await BreakOff(sut, "2", meanwhile: () =>
        {
            if (how == "replaced")
            {
                film.Replace();
                film.Scan();
            }
            else
            {
                _jellyfin.Films.Clear();
            }

            // It is ended first.
            sut.Tidy();
            Assert.Contains("2.mp4.tmp", _jellyfin.Files);
        });

        Assert.Empty(_jellyfin.Files);
        Assert.Equal(how == "replaced" ? State.Changed : State.Gone, _jellyfin.NewVersions().Refuse(_kim.Id, "phone", _jellyfin.Find(ordered).Recipe));
    }

    [Fact]
    public async Task What_nobody_has_ordered_is_deleted()
    {
        _jellyfin.Order(_kim, _jellyfin.AddFilm());
        var sut = _jellyfin.NewConversion();
        await BreakOff(sut, "2");
        var place = _jellyfin.Jellyfin.At("cache/everyfin/downloads");
        Directory.CreateDirectory(Path.Combine(place, "folder", "inside"));
        File.WriteAllText(Path.Combine(place, "left.mp4"), "from before a crash");

        sut.CleanUp(new("", "", []));

        Assert.Equal(["0.mp4", "1.mp4", "head-0.mp4", "list-0.m3u8", "mark"], _jellyfin.Files);
        Assert.Single(Directory.GetDirectories(place));
    }

    [Fact]
    public async Task It_says_when_a_film_is_ready_and_learns_how_fast_it_is()
    {
        var sut = _jellyfin.NewConversion();
        sut.Setup = new(new(new(1, 0), new(7, 0), TimeZoneInfo.Utc), long.MaxValue);
        var (first, second) = (_jellyfin.Order(_kim, _jellyfin.AddFilm()), _jellyfin.Order(_kim, _jellyfin.AddFilm()));
        var night = new DateTimeOffset(2026, 12, 28, 1, 0, 0, TimeSpan.Zero);
        // As much work as a minute in 1080p, which is made as fast as it plays until something else is known.
        var recipe = second.Recipe with { Width = 1920, Height = 360 };
        Assert.Equal((night.AddMinutes(1), night.AddMinutes(2), night.AddMinutes(3)), (sut.Foretell(first), sut.Foretell(second), sut.Foretell(recipe)));

        _jellyfin.Orders.SetPace(1280 * 532 * 2);
        Assert.Equal((night.AddMinutes(2), night.AddMinutes(3)), (sut.Foretell(first), sut.Foretell(second)));

        await BreakOff(sut, "2");
        Assert.Equal((night.AddMinutes(1), night.AddMinutes(2)), (sut.Foretell(first), sut.Foretell(second)));
        await DoNext(sut);
        Assert.Null(sut.Foretell(first));
        sut.Setup = null;
        Assert.Null(sut.Foretell(second));
        Assert.Null(sut.Foretell(recipe));
    }

    private static Job? FindNext(Conversion sut) => sut.FindNext(_ => false, End);

    private static async Task DoNext(Conversion sut) => await sut.Do(FindNext(sut) ?? throw new InvalidOperationException("There is nothing to do"), End);

    private static async Task Until(Func<bool> isSo)
    {
        for (var left = 500; !isSo(); left--)
        {
            Assert.True(left > 0, "Waited too long");
            await Task.Delay(20, End);
        }
    }

    /// <summary>How ffmpeg is made to hang there, and what lies there then.</summary>
    private static (string How, string Half) GetWay(string at) => at == "sound" ? ("hang-sound", "whole.mp4") : ("hang", $"{at}.mp4.tmp");

    /// <summary>Stops it in this piece, or while the sound is added.</summary>
    private async Task BreakOff(Conversion sut, string at, (string How, string Half)? way = null, Action? meanwhile = null)
    {
        var (how, half) = way ?? GetWay(at);
        _jellyfin.Tell(how, at);
        using var stop = CancellationTokenSource.CreateLinkedTokenSource(End);
        var making = sut.Do(FindNext(sut)!, stop.Token);
        await Until(() => _jellyfin.Files.Contains(half));
        meanwhile?.Invoke();
        await stop.CancelAsync();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => making);
        _jellyfin.Untell(how);
    }

    /// <summary>Lets it pass, and somebody look what was written.</summary>
    private async Task PassTimeToWrite(Task making)
    {
        var clock = _jellyfin.Jellyfin.Clock;
        await Until(() => clock.IsWaitingFor(Ffmpeg.TimeToWrite));
        clock.Pass(Ffmpeg.TimeToWrite);
        await Until(() => making.IsCompleted || clock.IsWaitingFor(Ffmpeg.TimeToWrite));
    }

    private string Folder(string name) => _jellyfin.Jellyfin.At($"cache/everyfin/downloads/{name}");
}
