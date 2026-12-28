using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.Everyfin.Requests;

/// <summary>
/// Lets people request films and series with Seerr, which an administrator enters once. An app asks here what it would ask Seerr, and Seerr is
/// asked with its key and the number that this person has there. README.md has the addresses.
/// </summary>
[Feature("requests", 1)]
internal sealed class RequestsFeature : Feature
{
    private const string Name = "requests";

    // How it stands for somebody, as apps read it.
    private const string On = "on";
    private const string Off = "off";
    private const string NotForYou = "not_for_you";
    private const string UnknownThere = "unknown_there";
    private const string Unreachable = "unreachable";
    private const string Failed = "failed";

    private static readonly HttpClient Http = new(new SocketsHttpHandler
    {
        // It follows nobody to another address, because the key would go there too.
        AllowAutoRedirect = false,
        UseCookies = false,
        ConnectTimeout = TimeSpan.FromSeconds(5),
        PooledConnectionLifetime = TimeSpan.FromMinutes(5),
    })
    {
        Timeout = Timeout.InfiniteTimeSpan,
        MaxResponseContentBufferSize = 20_000_000,
    };

    private readonly Lock _turn = new();
    private readonly Kept _kept;
    private readonly Readers _readers;
    private readonly Pictures _pictures;
    private readonly TimeProvider _clock;
    private readonly Guid _server;
    private readonly ILogger<RequestsFeature> _logger;

    private volatile Setup _setup;
    private CancellationToken _serverStops;
    private Task<string?> _lastSave = Task.FromResult<string?>(null);

    public RequestsFeature(Kept kept, Readers readers, Pictures pictures, IServerApplicationHost host, TimeProvider clock, ILogger<RequestsFeature> logger)
    {
        (_kept, _readers, _pictures, _clock, _server) = (kept, readers, pictures, clock, Guid.Parse(host.SystemId));
        _logger = logger;
        var settings = kept.GetSettings<RequestsSettings>(Name) ?? new(null, null);
        _setup = new(settings, settings is { Address: { } address, Key: { } key } ? NewSeerr(address, key) : null);
    }

    /// <summary>An administrator hears that it is on also when it is not for them, as their app shows what is on. The state has the rest.</summary>
    public override JsonObject Describe(Person person)
    {
        var state = GetStateOf(person, _setup);
        return new() { ["on"] = state == On || (state == NotForYou && _readers.IsAdministrator(person.Id)), ["state"] = state };
    }

    public override void Map(Addresses addresses)
    {
        addresses.Get("1", GetStateThere);
        addresses.Get("1/api/v1/{**path}", Ask);
        addresses.Post("1/api/v1/request", (Wish wish, Person person, CancellationToken stop) => Change(person, HttpMethod.Post, "request", wish, stop));
        addresses.Put("1/api/v1/request/{request}", (int request, Wish wish, Person person, CancellationToken stop) =>
            Change(person, HttpMethod.Put, $"request/{request}", wish, stop));
        addresses.Delete("1/api/v1/request/{request}", (int request, Person person, CancellationToken stop) =>
            Change(person, HttpMethod.Delete, $"request/{request}", null, stop));
        foreach (var step in new[] { "approve", "decline", "retry" })
        {
            addresses.Post($"1/api/v1/request/{{request}}/{step}", (int request, Person person, CancellationToken stop) =>
                Change(person, HttpMethod.Post, $"request/{request}/{step}", null, stop));
        }

        addresses.Get("1/picture/{size}/{file}", GetPicture);
    }

    /// <summary>What is still asked when the server ends is not worth waiting for, and nothing is begun any more.</summary>
    public override Task Run(CancellationToken stop)
    {
        _serverStops = stop;
        stop.Register(() => _setup.Seerr?.End());
        return Task.CompletedTask;
    }

    /// <summary>The key itself never comes back.</summary>
    public override object GetSettings()
    {
        var settings = _setup.Settings;
        return new { settings.Address, HasKey = settings.Key is not null, settings.Without, People = _readers.GetAll() };
    }

    public override async Task<SettingsTest?> TestSettings(JsonElement settings)
    {
        var sent = settings.Deserialize<RequestsSettings>(JsonSerializerOptions.Web)!;
        var (found, problem) = await Check(sent, saving: false);
        if (found is null)
        {
            return new(problem);
        }

        var answer = await found.Seerr!.Describe(_serverStops);
        var saved = _setup.Settings;
        var isSaved = (found.Settings.Address, found.Settings.Key) == (saved.Address, saved.Key)
            && saved.Without.ToHashSet().SetEquals(sent.Without ?? []);
        return new(null, isSaved ? answer : answer + " Press Save to use it.");
    }

    /// <summary>One after the other, so that what was sent last counts, however long Seerr takes to answer for what was sent before.</summary>
    public override Task<string?> SaveSettings(JsonElement settings)
    {
        var sent = settings.Deserialize<RequestsSettings>(JsonSerializerOptions.Web)!;
        lock (_turn)
        {
            return _lastSave = Save(sent, _lastSave);
        }
    }

    public override string? GetState() => _setup.Seerr is { } seerr ? seerr.State : "Not connected.";

    private static string? ReadAddress(string typed)
    {
        var isWhole = Uri.TryCreate(typed.Contains("://", StringComparison.Ordinal) ? typed : $"http://{typed}", UriKind.Absolute, out var address);
        return isWhole && address!.Scheme is "http" or "https" && address.UserInfo.Length == 0 ? address.GetLeftPart(UriPartial.Path).TrimEnd('/') : null;
    }

    private static IResult Say(string state, int status = StatusCodes.Status200OK) => Results.Json(new { state }, JsonSerializerOptions.Web, statusCode: status);

    private Seerr NewSeerr(string address, string key) => new(Http, address, key, _server, _clock);

    /// <summary>
    /// Another address or key counts only once Seerr has answered there. What has not changed is kept also while it is away, and the line on the
    /// page says how it stands.
    /// </summary>
    private async Task<string?> Save(RequestsSettings sent, Task last)
    {
        await last.ConfigureAwait(ConfigureAwaitOptions.SuppressThrowing);
        var without = _readers.GetAll().Select(reader => reader.Id).Intersect(sent.Without ?? []).ToArray();
        if (string.IsNullOrWhiteSpace(sent.Address) && string.IsNullOrWhiteSpace(sent.Key))
        {
            Keep(new(null, null) { Without = without }, null);
            return null;
        }

        var (found, problem) = await Check(sent, saving: true);
        if (found is null)
        {
            _logger.LogWarning("Everyfin did not save the Seerr connection");
            return problem;
        }

        Keep(found.Settings with { Without = without }, found.Seerr);
        return null;
    }

    private async Task<(Setup? Found, string? Problem)> Check(RequestsSettings sent, bool saving)
    {
        var (typed, key) = (sent.Address?.Trim() ?? "", sent.Key?.Trim() ?? "");
        if (ReadAddress(typed) is not { } address)
        {
            return (null, "This is no address. One looks like this: http://10.0.0.20:5055");
        }

        var (before, current) = _setup;
        var useSavedKey = key.Length == 0;
        if (useSavedKey)
        {
            if (before.Key is null || before.Address != address)
            {
                return (null, "It needs the key of the Seerr at this address.");
            }

            key = before.Key;
        }

        if (!key.All(sign => sign is > ' ' and <= '~'))
        {
            return (null, "This is no key.");
        }

        if (saving && current is not null && (before.Address, before.Key) == (address, key))
        {
            // It stays the same one, because it may be adding somebody. A test always asks one of its own.
            await current.Check(_serverStops);
            return (new(before, current), null);
        }

        // A page may have been copied. Only a freshly entered key can be tried at the root as well.
        var root = useSavedKey ? address : new Uri(address).GetLeftPart(UriPartial.Authority);
        string? problem = null;
        foreach (var candidate in new[] { address, root }.Distinct())
        {
            var seerr = NewSeerr(candidate, key);
            problem = await seerr.Check(_serverStops);
            if (problem is null)
            {
                return (new(new(candidate, key), seerr), null);
            }
        }

        return (null, problem);
    }

    private void Keep(RequestsSettings settings, Seerr? seerr)
    {
        var before = _setup.Seerr;
        _kept.SetSettings(Name, settings);
        _setup = new(settings, seerr);
        if (before != seerr)
        {
            before?.End();
        }
    }

    /// <summary>Without asking Seerr.</summary>
    private string GetStateOf(Person person, Setup setup) => setup switch
    {
        { Seerr: null } => Off,
        _ when setup.Settings.Without.Contains(person.Id) || _readers.HasAgeLimit(person.Id) => NotForYou,
        _ => On,
    };

    private async Task<IResult> GetStateThere(Person person, CancellationToken stop)
    {
        var setup = _setup;
        var state = GetStateOf(person, setup);
        if (state != On)
        {
            return Say(state);
        }

        using var end = CancellationTokenSource.CreateLinkedTokenSource(stop, _serverStops);
        try
        {
            return Say(await setup.Seerr!.Find(person.Id, end.Token) is null ? UnknownThere : On);
        }
        catch (SeerrIsAwayException)
        {
            return Say(Unreachable);
        }
    }

    private Task<IResult> Ask(string? path, HttpRequest request, Person person, CancellationToken stop) =>
        path is null || !Questions.IsKnown(path)
            ? Task.FromResult(Results.NotFound())
            : Answer(
                person,
                (seerr, end) => seerr.Ask(person.Id, path + Questions.PickParameters(request.QueryString), end),
                answer => Questions.Tidy(path, answer),
                stop);

    private Task<IResult> Change(Person person, HttpMethod method, string path, Wish? wish, CancellationToken stop) =>
        Answer(person, (seerr, end) => seerr.Change(person.Id, method, path, wish, end), Questions.TidyChange, stop);

    /// <summary>Hands on what Seerr says, if this person may ask it at all.</summary>
    private async Task<IResult> Answer(
        Person person, Func<Seerr, CancellationToken, Task<SeerrAnswer?>> ask, Action<SeerrAnswer> tidy, CancellationToken stop)
    {
        var setup = _setup;
        if (Refuse(person, setup) is { } refusal)
        {
            return refusal;
        }

        using var end = CancellationTokenSource.CreateLinkedTokenSource(stop, _serverStops);
        try
        {
            if (await ask(setup.Seerr!, end.Token) is not { } answer)
            {
                return Say(UnknownThere, StatusCodes.Status403Forbidden);
            }

            if (answer.Status >= StatusCodes.Status500InternalServerError)
            {
                return Say(Failed, StatusCodes.Status424FailedDependency);
            }

            tidy(answer);
            // An app would take a 401 for the end of its sign-in to Jellyfin.
            var status = answer.Status == StatusCodes.Status401Unauthorized ? StatusCodes.Status403Forbidden : answer.Status;
            return answer.Says is null ? Results.StatusCode(status) : Results.Json(answer.Says, JsonSerializerOptions.Web, statusCode: status);
        }
        catch (SeerrIsAwayException)
        {
            return Say(Unreachable, StatusCodes.Status424FailedDependency);
        }
    }

    private async Task<IResult> GetPicture(string size, string file, Person person, HttpResponse response, CancellationToken stop)
    {
        if (!Pictures.IsKnown(size, file))
        {
            return Results.NotFound();
        }

        if (Refuse(person, _setup) is { } refusal)
        {
            return refusal;
        }

        try
        {
            if (await _pictures.Get(size, file, stop) is not var (content, kind))
            {
                return Results.NotFound();
            }

            // One with this name never changes. ASP.NET has written that nothing is kept.
            response.Headers.Remove("Pragma");
            response.Headers.CacheControl = "private, max-age=31536000, immutable";
            return Results.Bytes(content, kind);
        }
        catch (Exception e) when (e is HttpRequestException || (e is OperationCanceledException && !stop.IsCancellationRequested))
        {
            return Say(Unreachable, StatusCodes.Status424FailedDependency);
        }
    }

    private IResult? Refuse(Person person, Setup setup) => GetStateOf(person, setup) switch
    {
        On => null,
        Off => Say(Off, StatusCodes.Status404NotFound),
        var state => Say(state, StatusCodes.Status403Forbidden),
    };

    /// <summary>The settings and the Seerr that they lead to, which change together.</summary>
    private sealed record Setup(RequestsSettings Settings, Seerr? Seerr);
}
