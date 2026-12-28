using System.Globalization;
using System.Security.Claims;
using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Frame;
using Microsoft.AspNetCore.Http;

namespace Jellyfin.Plugin.Everyfin.Downloads;

/// <summary>
/// Makes smaller films for phones in quiet hours, and hands them out. It is off until an administrator says how much room they may take. An
/// app says what a film is to become, and never how. README.md has the addresses.
/// </summary>
[Feature("downloads", 1)]
public sealed class DownloadsFeature : Feature
{
    /// <summary>Under which its settings and notes are kept, too.</summary>
    public const string Name = "downloads";

    private const long Gigabyte = 1_000_000_000;

    private static readonly TimeSpan BetweenTidying = TimeSpan.FromHours(1);

    private readonly Kept _kept;
    private readonly Orders _orders;
    private readonly Versions _versions;
    private readonly Lines _lines;
    private readonly Stock _stock;
    private readonly Conversion _conversion;
    private readonly Workshop _workshop;
    private readonly Quiet _quiet;
    private readonly TakingAlong _taking;
    private readonly TimeProvider _clock;
    private volatile DownloadsSettings _settings;

    public DownloadsFeature(
        Kept kept, Orders orders, Versions versions, Lines lines, Stock stock, Conversion conversion, Workshop workshop, Quiet quiet,
        TakingAlong taking, TimeProvider clock)
    {
        (_kept, _orders, _versions, _lines, _stock, _conversion, _workshop, _quiet, _taking, _clock) =
            (kept, orders, versions, lines, stock, conversion, workshop, quiet, taking, clock);
        _settings = kept.GetSettings<DownloadsSettings>(Name) ?? DownloadsSettings.AtFirst;
        if (_settings.FindProblem() is { } problem)
        {
            throw new InvalidDataException($"Its settings cannot be used. {problem}");
        }

        _conversion.Setup = GetSetup(_settings);
    }

    /// <summary>What an app needs to know before it offers this. An administrator hears that it is on also when it is not for them.</summary>
    public override JsonObject Describe(Person person)
    {
        var settings = _settings;
        var state = !settings.IsOn ? State.Off : _versions.MayConvert(person.Id, person.Device) ? State.On : State.NotForYou;
        var described = new JsonObject { ["on"] = state == State.On || (state == State.NotForYou && _versions.IsAdministrator(person.Id)), ["state"] = state };
        if (settings.IsOn)
        {
            (described["from"], described["to"], described["zone"]) = (settings.From, settings.To, settings.Zone);
            described["codecs"] = new JsonArray([.. _lines.GetCodecs().Select(codec => JsonValue.Create(codec))]);
        }

        return described;
    }

    public override void Map(Addresses addresses)
    {
        addresses.Get("1/orders", (Person person, ClaimsPrincipal who) => _settings.IsOn ? SayAll(person, who) : Say(State.Off, StatusCodes.Status404NotFound));
        addresses.Post("1/orders", (Wish wish, Person person, ClaimsPrincipal who) => Plan(person, who, wish, recipe =>
            _orders.Add(person, _taking.FindDevice(who), recipe) is { } ordered ? Say(Describe(person, ordered)) : Say(State.TooMany, StatusCodes.Status403Forbidden)));
        addresses.Post("1/forecast", (Wish wish, Person person, ClaimsPrincipal who) => Plan(person, who, wish, recipe => Say(Foretell(recipe))));
        addresses.Delete("1/orders/{order}", Remove);
        addresses.Get("1/orders/{order}/file", GetFile);
    }

    public override Task Run(CancellationToken stop) => Task.WhenAll(_workshop.Run(_conversion, stop), TidyEachHour(stop));

    public override object GetSettings() => _settings;

    public override Task<string?> SaveSettings(JsonElement settings)
    {
        var changed = settings.Deserialize<DownloadsSettings>(JsonSerializerOptions.Web)!;
        if (changed.FindProblem() is { } problem)
        {
            return Task.FromResult<string?>(problem);
        }

        _kept.SetSettings(Name, changed);
        _settings = changed;
        _conversion.Setup = GetSetup(changed);
        if (!changed.IsOn)
        {
            _conversion.Tidy();
        }

        return Task.FromResult<string?>(null);
    }

    public override string? GetState()
    {
        if (!_settings.IsOn)
        {
            return null;
        }

        var films = _orders.Films;
        var waiting = films.Where(film => film is { MadeAt: null, HasFailed: false }).ToArray();
        var state = string.Create(CultureInfo.InvariantCulture, $"{waiting.Length} waiting, {films.Count(film => film.MadeAt is not null)} ready. {(double)_stock.Used / Gigabyte:0.#} GB used.");
        if (films.Count(film => film.HasFailed) is > 0 and var failed)
        {
            state += $" {failed} could not be made. The log says why.";
        }

        if (!_quiet.HasRoom)
        {
            return $"{state} It goes on once {Quiet.LeastRoomInGigabytes} GB are free.";
        }

        return waiting.All(_conversion.HasRoom) ? state : $"{state} There is no room for all of them.";
    }

    private static Setup? GetSetup(DownloadsSettings settings) => settings is { IsOn: true, Room: { } room } ? new(settings.GetHours(), room * Gigabyte) : null;

    private static IResult Say(string state, int status = StatusCodes.Status200OK) => Results.Json(new { state }, JsonSerializerOptions.Web, statusCode: status);

    private static IResult Say(JsonObject content) => Results.Json(content, JsonSerializerOptions.Web);

    private IResult SayAll(Person person, ClaimsPrincipal who) =>
        Say(new JsonObject { ["orders"] = new JsonArray([.. _orders.GetOf(person, _taking.FindDevice(who)).Select(ordered => Describe(person, ordered))]) });

    /// <summary>Works out what comes of a wish, for whoever may have it.</summary>
    private IResult Plan(Person person, ClaimsPrincipal who, Wish wish, Func<Recipe, IResult> answer)
    {
        if (!_settings.IsOn)
        {
            return Say(State.Off, StatusCodes.Status404NotFound);
        }

        var device = _taking.FindDevice(who);
        _ = Guid.TryParse(wish.Source, out var source);
        if (_versions.RefuseSource(person.Id, device, source) is { } refusal)
        {
            return Say(refusal, StatusCodes.Status403Forbidden);
        }

        if (_versions.Find(source) is not var (file, of) || _lines.Plan(source, of, file, wish) is not { } recipe)
        {
            return Say(State.Impossible, StatusCodes.Status400BadRequest);
        }

        // Whether the sound changes is known only now.
        return _versions.Refuse(person.Id, device, recipe) is { } later ? Say(later, StatusCodes.Status403Forbidden) : answer(recipe);
    }

    private IResult Remove(string order, Person person, ClaimsPrincipal who)
    {
        _orders.Remove(person, _taking.FindDevice(who), order);
        _conversion.Tidy();
        return _settings.IsOn ? SayAll(person, who) : Say(State.Off, StatusCodes.Status404NotFound);
    }

    /// <summary>A file like any other, so whoever was broken off goes on where that was.</summary>
    /// <param name="edition">Which one it has to be, for whoever has a part of that. Null for the one that there is.</param>
    private IResult GetFile(string order, string? edition, Person person, ClaimsPrincipal who)
    {
        if (!_settings.IsOn)
        {
            return Say(State.Off, StatusCodes.Status404NotFound);
        }

        if (_orders.GetOf(person, _taking.FindDevice(who)).FirstOrDefault(ordered => ordered.Order.Id == order) is not { } ordered)
        {
            return Say(State.Unknown, StatusCodes.Status404NotFound);
        }

        var film = ordered.Film;
        return GetStateOf(person, ordered) switch
        {
            State.Made when edition is not null && edition != GetEdition(film) => Say(State.Made, StatusCodes.Status409Conflict),
            State.Made => Results.File(
                _stock.GetFile(film).FullName, "video/mp4", lastModified: film.MadeAt, entityTag: new($"\"{film.Id}-{GetEdition(film)}\""), enableRangeProcessing: true),
            (State.NotForYou or State.Gone) and var state => Say(state, StatusCodes.Status403Forbidden),
            var state => Say(state, StatusCodes.Status409Conflict),
        };
    }

    /// <summary>What was lost is made anew under the same order, and may be as long as before.</summary>
    private static string GetEdition(Film film) => film.MadeAt!.Value.Ticks.ToString("x", CultureInfo.InvariantCulture);

    private string GetStateOf(Person person, Ordered ordered)
    {
        var film = ordered.Film;
        if (_versions.Refuse(person.Id, ordered.Order.Device, film.Recipe) is { } refusal)
        {
            return refusal;
        }

        return film switch
        {
            { MadeAt: not null } when _stock.GetFile(film).Exists => State.Made,
            { HasFailed: true } => State.Failed,
            _ when _conversion.IsMaking(film) => State.Making,
            _ => _conversion.HasRoom(film) ? State.Waiting : State.NoRoom,
        };
    }

    private JsonObject Describe(Person person, Ordered ordered)
    {
        var (order, film) = ordered;
        var state = GetStateOf(person, ordered);
        var described = Describe(film.Recipe);
        (described["id"], described["state"]) = (order.Id, state);
        if (state == State.Made)
        {
            (described["size"], described["edition"]) = (film.Size, GetEdition(film));
        }

        described["progress"] = state == State.Made ? 100 : (int)(100 * _stock.GetMade(film) / film.Recipe.Seconds);
        described["readyAt"] = state is State.Waiting or State.Making ? JsonValue.Create(_conversion.Foretell(film)) : null;
        return described;
    }

    private JsonObject Foretell(Recipe recipe)
    {
        var described = Describe(recipe);
        var hasRoom = _conversion.HasRoom(new("", recipe, default));
        described["state"] = hasRoom ? State.Waiting : State.NoRoom;
        described["readyAt"] = hasRoom ? JsonValue.Create(_conversion.Foretell(recipe)) : null;
        return described;
    }

    /// <summary>What a film becomes, as an app shows it. The size is a guess that is seldom too small.</summary>
    private static JsonObject Describe(Recipe recipe) => new()
    {
        ["source"] = recipe.Source.ToString("N"),
        ["codec"] = recipe.Codec,
        ["width"] = recipe.Width,
        ["height"] = recipe.Height,
        ["bitrate"] = recipe.TotalBitrate,
        ["size"] = recipe.Bytes,
    };

    private async Task TidyEachHour(CancellationToken stop)
    {
        using var timer = new PeriodicTimer(BetweenTidying, _clock);
        do
        {
            _conversion.Tidy();
        }
        while (await timer.WaitForNextTickAsync(stop));
    }
}
