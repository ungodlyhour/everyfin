using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Model.Dto;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.Everyfin.Downloads;

/// <summary>Makes the films that people have ordered, in the hours that an administrator allows.</summary>
public sealed class Conversion : Work
{
    /// <summary>That of a server that makes 1080p no faster than it plays. It counts only until the first film is made.</summary>
    private const double UsualPace = 1920 * 1080;

    private readonly Orders _orders;
    private readonly Versions _versions;
    private readonly Lines _lines;
    private readonly Stock _stock;
    private readonly Ffmpeg _ffmpeg;
    private readonly TimeProvider _clock;
    private readonly ILogger<Conversion> _logger;
    private readonly HashSet<string> _said = [];

    private volatile Setup? _setup;
    private volatile Film? _next;
    private volatile Film? _making;
    private volatile bool _hasNews = true;
    private long? _looked;

    public Conversion(Orders orders, Versions versions, Lines lines, Stock stock, Ffmpeg ffmpeg, TimeProvider clock, ILogger<Conversion> logger)
    {
        (_orders, _versions, _lines, _stock, _ffmpeg, _clock, _logger) = (orders, versions, lines, stock, ffmpeg, clock, logger);
        orders.Added += () => _hasNews = true;
    }

    public override string Name => DownloadsFeature.Name;

    /// <summary>After subtitles, which are made in seconds.</summary>
    public override int Order => 1;

    /// <summary>Whether anything may be made, and what then.</summary>
    internal Setup? Setup
    {
        get => _setup;
        set => (_setup, _hasNews) = (value, true);
    }

    /// <summary>When there was nothing that could be done, it is so again for a while.</summary>
    internal TimeSpan BetweenLooks { get; set; } = TimeSpan.FromMinutes(10);

    /// <summary>What has failed is not tried again at once. The disk of the film may be back by then.</summary>
    internal TimeSpan BetweenTries { get; set; } = TimeSpan.FromHours(1);

    public override bool IsWaiting => _setup is not null
        && (_hasNews || _looked is not { } looked || _clock.GetElapsedTime(looked) >= BetweenLooks)
        && _orders.Films.Any(film => film is { MadeAt: null, HasFailed: false });

    public bool IsMaking(Film film) => _making?.Id == film.Id;

    public bool HasRoom(Film film) => _setup is { } setup && _stock.HasRoom(film, setup.Room);

    /// <summary>Somebody can lose a right or a film while it is made, or think better of it.</summary>
    public override bool MayWork(Watching watching) =>
        base.MayWork(watching) && _setup is { } setup && setup.Hours.Has(_clock.GetUtcNow()) && (_making is not { } film || (IsWanted(film) && HasRoom(film)));

    public override Job? FindNext(Func<Job, bool> isLeftAlone, CancellationToken stop)
    {
        (_hasNews, _looked) = (false, _clock.GetTimestamp());
        Tidy();
        foreach (var film in _orders.GetTurns())
        {
            stop.ThrowIfCancellationRequested();
            if (FindJob(film, isLeftAlone) is { } job)
            {
                _next = film;
                return job;
            }
        }

        return null;
    }

    public override async Task Do(Job job, CancellationToken stop)
    {
        var film = _making = _next!;
        try
        {
            await Make(film, _stock.OpenFolder(film), stop);
        }
        catch (Exception) when (!stop.IsCancellationRequested)
        {
            // Nobody knows which of the pieces are any good. When there is no more room it was no fault of this film, which counts as a new one.
            var (now, hasRoom) = (_clock.GetUtcNow(), HasRoom(film));
            _orders.Change(film.Id, film => film.Empty() with { FailedAt = now, Since = hasRoom ? film.Since : now });
            throw;
        }
        finally
        {
            (_making, _hasNews) = (null, true);
            Tidy();
        }
    }

    /// <summary>What cannot be deleted is in nobody's way, because the film begins anew in another folder.</summary>
    public override void CleanUp(Job job) => Tidy();

    /// <summary>When a film is there, as far as anybody can tell: whoever watches in these hours holds it up. Null when it is not to be made.</summary>
    public DateTimeOffset? Foretell(Film film)
    {
        var turns = _orders.GetTurns();
        var place = turns.ToList().FindIndex(one => one.Id == film.Id);
        return place < 0 ? null : Foretell(turns.Take(place + 1), 0);
    }

    /// <summary>The same for one that nobody has ordered yet.</summary>
    public DateTimeOffset? Foretell(Recipe recipe) => Foretell(_orders.GetTurns(), recipe.GetWork(recipe.Seconds));

    /// <summary>
    /// Deletes what nobody wants any more, what is half done, and what is made of a file that is gone or another one by now. All of it goes once
    /// it is turned off. What cannot be deleted is tried again within the hour.
    /// </summary>
    public void Tidy()
    {
        try
        {
            if (_setup is null)
            {
                _orders.Clear();
            }
            else
            {
                _orders.Tidy();
            }

            foreach (var film in _orders.Films.Where(film => !IsMaking(film) && IsLost(film)))
            {
                _orders.Change(film.Id, film => film.Empty());
            }

            _stock.Tidy(_making);
        }
        catch (Exception e)
        {
            Say(e, "Everyfin cannot delete all downloads that nobody wants any more");
        }
    }

    /// <summary>In whole minutes, as it is a guess.</summary>
    private DateTimeOffset? Foretell(IEnumerable<Film> before, double more)
    {
        if (_setup is not { } setup)
        {
            return null;
        }

        var work = before.Sum(film => film.Recipe.GetWork(film.Recipe.Seconds - _stock.GetMade(film))) + more;
        var ready = setup.Hours.Finish(_clock.GetUtcNow(), TimeSpan.FromSeconds(work / (_orders.Pace ?? UsualPace)));
        return new(((ready.UtcTicks + TimeSpan.TicksPerMinute - 1) / TimeSpan.TicksPerMinute) * TimeSpan.TicksPerMinute, TimeSpan.Zero);
    }

    /// <summary>Whether what is made of it, or half made, is of no use any more.</summary>
    private bool IsLost(Film film) =>
        (film.MadeAt is not null && !_stock.GetFile(film).Exists) || ((film.MadeAt is not null || film.Folder is not null) && !_versions.IsThere(film.Recipe));

    private bool IsWanted(Film film) => _orders.GetDevices(film).Any(one => _versions.Refuse(one.Person, one.Device, film.Recipe) is null);

    /// <summary>Returns null when a film cannot be made now, or not any more. What cannot even be found out holds up nobody else.</summary>
    private Job? FindJob(Film film, Func<Job, bool> isLeftAlone)
    {
        try
        {
            if (_clock.GetUtcNow() - film.FailedAt < BetweenTries || !IsWanted(film) || !HasRoom(film) || _versions.Find(film.Recipe.Source) is not var (file, _) || !File.Exists(file.Path) || _versions.IsUnseen(film.Recipe.Source))
            {
                return null;
            }

            // Whoever has got further than the last time has not failed.
            var job = new Job(film.Id, string.Create(CultureInfo.InvariantCulture, $"{film.Since.Ticks}-{_stock.GetMade(film):F0}"), []);
            if (isLeftAlone(job))
            {
                _orders.Change(film.Id, film => film with { HasFailed = true });
                return null;
            }

            return job;
        }
        catch (Exception e)
        {
            Say(e, "Everyfin has to leave out a download");
            return null;
        }
    }

    /// <summary>Each fault once, as it comes again whenever somebody looks.</summary>
    private void Say(Exception e, string what)
    {
        lock (_said)
        {
            if (!_said.Add(e.Message))
            {
                return;
            }
        }

        _logger.LogWarning(e, "{What}", what);
    }

    private async Task Make(Film film, string folder, CancellationToken stop)
    {
        var recipe = film.Recipe;
        var file = FindFile(recipe);
        var mark = Mark(file, recipe);
        var pieces = Open(folder, mark, recipe);
        if (!pieces.IsAll)
        {
            var (began, first, before) = (_clock.GetTimestamp(), pieces.Count, pieces.Made);
            await _ffmpeg.Run(_lines.WritePicture(file, recipe, first, before == 0 ? 0 : await FindBegin(pieces, folder, stop) + before), folder, stop);
            Pieces.Confirm(folder, first);
            pieces = new(folder, recipe.Seconds);
            if (!pieces.IsAll)
            {
                throw new InvalidDataException($"Only {pieces.Made:F0} of {recipe.Seconds:F0} seconds came of {file.Path}");
            }

            if (_clock.GetElapsedTime(began) is { Ticks: > 0 } took)
            {
                _orders.SetPace(recipe.GetWork(pieces.Made - before) / took.TotalSeconds);
            }
        }

        await _ffmpeg.Run(_lines.WriteWhole(file, recipe, await FindBegin(pieces, folder, stop)), folder, stop);
        var whole = Path.Combine(folder, Pieces.Whole);
        if (!Mp4.IsWhole(whole) || Mark(FindFile(recipe), recipe) != mark)
        {
            throw new InvalidDataException($"The film that was made of {file.Path} is not whole, or of two files");
        }

        _stock.Put(film, whole);
    }

    private MediaSourceInfo FindFile(Recipe recipe) => _versions.Find(recipe.Source) is var (file, of) && of == recipe.Of
        ? file
        : throw new InvalidDataException($"The file {recipe.Source} is another one by now");

    /// <summary>What was begun goes on only with the same file, the same settings of Jellyfin and the same ffmpeg. Otherwise its parts would not fit.</summary>
    private static Pieces Open(string folder, string mark, Recipe recipe)
    {
        var place = Path.Combine(folder, "mark");
        if (!File.Exists(place) || File.ReadAllText(place) != mark)
        {
            Directory.Delete(folder, recursive: true);
            Directory.CreateDirectory(folder);
            File.WriteAllText(place, mark);
        }

        return new(folder, recipe.Seconds);
    }

    // The file itself is asked, as Jellyfin may not have looked at it since it was replaced.
    private string Mark(MediaSourceInfo file, Recipe recipe)
    {
        var there = new FileInfo(file.Path);
        var all = string.Create(CultureInfo.InvariantCulture, $"{there.Length} {there.LastWriteTimeUtc.Ticks} {_lines.EncoderVersion} {_lines.WritePicture(file, recipe, 0, 0)}");
        return Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(all)));
    }

    /// <summary>When the first picture is shown. In some films the sound begins earlier.</summary>
    private async Task<double> FindBegin(Pieces pieces, string folder, CancellationToken stop)
    {
        pieces.WriteList();
        var said = await _ffmpeg.Ask($"-v error {Pieces.Input} -select_streams v:0 -show_entries packet=pts_time -read_intervals %+#1 -of csv=p=0", folder, stop);
        return double.Parse(said.Split(['\n', ','])[0], CultureInfo.InvariantCulture);
    }
}

/// <summary>What an administrator allows, once it is turned on.</summary>
/// <param name="Room">In bytes.</param>
internal sealed record Setup(Hours Hours, long Room);
