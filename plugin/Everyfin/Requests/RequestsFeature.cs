using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller;
using MediaBrowser.Controller.Library;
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
    private readonly ILibraryManager _library;
    private readonly Readers _readers;
    private readonly Pictures _pictures;
    private readonly TimeProvider _clock;
    private readonly Guid _server;
    private readonly ILogger<RequestsFeature> _logger;

    private volatile Setup _setup;
    private volatile Tested? _tested;
    private CancellationToken _serverStops;
    private Task<string?> _lastSave = Task.FromResult<string?>(null);

    public RequestsFeature(Kept kept, Readers readers, Pictures pictures, ILibraryManager library, IServerApplicationHost host, TimeProvider clock, ILogger<RequestsFeature> logger)
    {
        (_kept, _readers, _pictures, _clock, _server) = (kept, readers, pictures, clock, Guid.Parse(host.SystemId));
        _logger = logger;
        _library = library;
        var settings = kept.GetSettings<RequestsSettings>(Name) ?? new(null, null);
        _setup = new(settings, settings is { Address: { } address, Key: { } key } ? NewSeerr(address, key) : null,
            settings.Matching is null ? null : new LocalLibrary(library, clock, logger));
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
        stop.Register(() =>
        {
            _setup.Seerr?.End();
            _setup.Library?.End();
        });
        return Task.CompletedTask;
    }

    /// <summary>The key itself never comes back.</summary>
    public override object GetSettings()
    {
        var settings = _setup.Settings;
        return new { settings.Address, HasKey = settings.Key is not null, settings.Without, settings.Matching, People = _readers.GetAll() };
    }

    public override async Task<SettingsTest?> TestSettings(JsonElement settings)
    {
        var sent = settings.Deserialize<RequestsSettings>(JsonSerializerOptions.Web)!;
        var (found, problem, users) = await Check(sent, saving: false);
        if (found is null)
        {
            return new(problem);
        }

        var answer = await found.Seerr!.Describe(users?.Count, _serverStops);
        var saved = _setup.Settings;
        var matching = found.Settings.Matching;
        var isSaved = (found.Settings.Address, found.Settings.Key) == (saved.Address, saved.Key)
            && saved.Without.ToHashSet().SetEquals(sent.Without ?? [])
            && saved.Matching?.Kind == matching?.Kind
            && (matching is null || matching.Choices.ToHashSet().SetEquals(saved.Matching!.Choices));
        if (matching is not null)
        {
            _tested = new(matching.Address, found.Settings.Key!, matching.Kind);
            answer += " " + matching.Explain();
        }

        return new(null, isSaved ? answer : answer + " Save changes to use it.")
        {
            Details = matching is null ? null : new { matching, users },
        };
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

    public override string? GetState()
    {
        var setup = _setup;
        return setup.Seerr is { } seerr ? seerr.GetState(setup.Settings.Matching) : "Not connected.";
    }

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
        var people = _readers.GetAll().Select(reader => reader.Id).ToHashSet();
        var without = people.Intersect(sent.Without ?? []).ToArray();
        if (string.IsNullOrWhiteSpace(sent.Address) && string.IsNullOrWhiteSpace(sent.Key))
        {
            Keep(new(null, null) { Without = without }, null);
            return null;
        }

        // A lookup already on its way must not send a change while Save waits for the new connection.
        var before = _setup;
        var replacing = sent.Matching is not null || before.Settings.Matching is not null;
        if (replacing)
        {
            before.Seerr?.End();
        }

        try
        {
            return await SaveConnection(sent, people, without);
        }
        finally
        {
            if (replacing && ReferenceEquals(_setup, before) && before.Settings is { Address: { } address, Key: { } key })
            {
                _setup = before with { Seerr = NewSeerr(address, key) };
            }
        }
    }

    private async Task<string?> SaveConnection(RequestsSettings sent, HashSet<Guid> people, Guid[] without)
    {
        var (found, problem, _) = await Check(sent, saving: true);
        if (found is null)
        {
            _logger.LogWarning("Everyfin did not save the Seerr connection");
            return problem;
        }

        var matching = found.Settings.Matching;
        if (matching is not null)
        {
            matching = matching with { Choices = matching.Choices.Where(pair => people.Contains(pair.Key)).ToDictionary() };
        }

        Keep(found.Settings with { Without = without, Matching = matching }, found.Seerr);
        return null;
    }

    private async Task<(Setup? Found, string? Problem, IReadOnlyList<SeerrUser>? Users)> Check(RequestsSettings sent, bool saving)
    {
        var (typed, key) = (sent.Address?.Trim() ?? "", sent.Key?.Trim() ?? "");
        if (ReadAddress(typed) is not { } address)
        {
            return (null, "This is no address. One looks like this: http://10.0.0.20:5055", null);
        }

        var (before, current, _) = _setup;
        var useSavedKey = key.Length == 0;
        if (useSavedKey)
        {
            if (before.Key is null || before.Address != address)
            {
                return (null, "It needs the key of the Seerr at this address.", null);
            }

            key = before.Key;
        }

        if (!key.All(sign => sign is > ' ' and <= '~'))
        {
            return (null, "This is no key.", null);
        }

        // A page may have been copied. Only a freshly entered key can be tried at the root as well.
        var keep = saving && current is not null && (before.Address, before.Key) == (address, key);
        var root = useSavedKey || keep ? address : new Uri(address).GetLeftPart(UriPartial.Authority);
        string? problem = null;
        foreach (var candidate in new[] { address, root }.Distinct())
        {
            const string changed = "This Seerr has changed. Test the connection again before saving the accounts.";
            if (saving && sent.Matching is { } draft && (draft.Address != candidate || draft.Kind is not (1 or 3) || draft.Choices is null))
            {
                problem ??= changed;
                continue;
            }

            // A Jellyfin may still be adding somebody. A test always asks one of its own.
            var reuse = keep && sent.Matching is null && before.Matching is null;
            var seerr = reuse ? current! : NewSeerr(candidate, key);
            try
            {
                var (kind, users) = await seerr.Check(saving ? sent.Matching?.Kind : null, _serverStops);
                var choices = sent.Matching ?? before.Matching;
                Matching? matching = users is null ? null
                    : choices is { Choices: not null } && choices.Address == candidate && choices.Kind == kind ? choices
                    : new(candidate, kind, new Dictionary<Guid, SeerrAccount?>());
                if (reuse && matching is not null)
                {
                    seerr = NewSeerr(candidate, key);
                }

                return (new(new(candidate, key) { Matching = matching }, seerr), null, users);
            }
            catch (SeerrIsAwayException e)
            {
                // The page has already tried this key. Keep the outage on the new connection, and check every choice before use.
                if (e.IsOutage && saving && sent.Matching is { } selected && (keep || _tested == new Tested(candidate, key, selected.Kind)))
                {
                    return (new(new(candidate, key) { Matching = selected }, seerr), null, null);
                }

                if (e.IsOutage && keep)
                {
                    return (new(before, seerr), null, null);
                }

                problem = e.Message;
            }
        }

        return (null, problem, null);
    }

    private void Keep(RequestsSettings settings, Seerr? seerr)
    {
        var before = _setup;
        _kept.SetSettings(Name, settings);
        _tested = null;
        if (before.Seerr != seerr)
        {
            before.Seerr?.End();
        }

        _setup = new(settings, seerr, settings.Matching is null ? null : before.Library ?? new LocalLibrary(_library, _clock, _logger));
        if (settings.Matching is null)
        {
            before.Library?.End();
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
            if (await setup.Seerr!.Find(person.Id, setup.Settings.Matching, end.Token) is null)
            {
                return Say(UnknownThere);
            }

            _ = setup.Library?.Prepare();
            return Say(On);
        }
        catch (SeerrIsAwayException)
        {
            return Say(Unreachable);
        }
    }

    private Task<IResult> Ask(string? path, HttpRequest request, Person person, CancellationToken stop) =>
        path is null || !Questions.IsKnown(path)
            ? Task.FromResult(Results.NotFound())
            : Answer(person, HttpMethod.Get, path, Questions.PickParameters(request.QueryString), null, stop);

    private Task<IResult> Change(Person person, HttpMethod method, string path, Wish? wish, CancellationToken stop) =>
        Answer(person, method, path, "", wish, stop);

    /// <summary>Hands on what Seerr says, if this person may ask it at all.</summary>
    private async Task<IResult> Answer(Person person, HttpMethod method, string path, string query, Wish? wish, CancellationToken stop)
    {
        var setup = _setup;
        if (Refuse(person, setup) is { } refusal)
        {
            return refusal;
        }

        using var end = CancellationTokenSource.CreateLinkedTokenSource(stop, _serverStops);
        try
        {
            var matching = setup.Settings.Matching;
            var answer = await setup.Seerr!.Ask(person.Id, matching, method, path + query, wish, end.Token);
            if (answer is null || (answer.Reader.Account is { } account && path == "auth/me" && answer.Status == StatusCodes.Status200OK
                && Seerr.Account(answer.Says) != account))
            {
                return Say(UnknownThere, StatusCodes.Status403Forbidden);
            }

            if (answer.Status >= StatusCodes.Status500InternalServerError)
            {
                return Say(Failed, StatusCodes.Status424FailedDependency);
            }

            var hasTitles = true;
            if (method == HttpMethod.Get)
            {
                hasTitles = Questions.Tidy(path, answer);
            }
            else
            {
                Questions.TidyChange(answer);
            }

            if (hasTitles && setup.Library is { } library && answer.Status is 200 or 201 && answer.Says is JsonObject says)
            {
                var snapshot = await library.Prepare().WaitAsync(end.Token);
                new LocalTitles(snapshot, answer.Reader).Apply(path, says);
            }

            // An app would take a 401 for the end of its sign-in to Jellyfin.
            var status = answer.Status == StatusCodes.Status401Unauthorized ? StatusCodes.Status403Forbidden : answer.Status;
            // Reading the library may have taken longer than a change of accounts on the dashboard.
            setup.Seerr.CheckConnected();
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
    private sealed record Setup(RequestsSettings Settings, Seerr? Seerr, LocalLibrary? Library = null);

    private sealed record Tested(string Address, string Key, int Kind);
}
