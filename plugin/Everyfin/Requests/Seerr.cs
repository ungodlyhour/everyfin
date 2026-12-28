using System.Collections.Concurrent;
using System.Globalization;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.Json.Serialization;

namespace Jellyfin.Plugin.Everyfin.Requests;

/// <summary>What Seerr has answered, and as whom it was asked.</summary>
internal sealed record SeerrAnswer(int Status, JsonNode? Says, SeerrPerson Reader);

/// <summary>
/// The Seerr at one address, with its key. Nobody else in here talks to it. When an administrator sets another address or key, there is a new
/// one of these, and everything that was known about people goes with the old one, which has its <see cref="End"/>. Whatever cannot be asked is
/// a <see cref="SeerrIsAwayException"/>.
/// </summary>
internal sealed class Seerr(HttpClient http, string address, string key, Guid server, TimeProvider clock)
{
    /// <summary>How long nobody is asked again after there was no answer. Everybody hears at once that it is away.</summary>
    public static readonly TimeSpan Pause = TimeSpan.FromSeconds(15);

    /// <summary>For what Seerr has at hand.</summary>
    public static readonly TimeSpan Patience = TimeSpan.FromSeconds(8);

    // An app gives up on the slowest answers after 30 seconds.
    private static readonly TimeSpan LongPatience = TimeSpan.FromSeconds(35);

    private const string CannotAdd = "Seerr could not add somebody who is new there. Its log says why.";
    private const string Facts = "settings/public";
    private const string ProofCookie = "_csrf";
    private const string ProofHeaderCookie = "XSRF-TOKEN";
    private const int Jellyfin = 2;

    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web) { DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull };

    private readonly ConcurrentDictionary<Guid, SeerrPerson> _people = new();
    private readonly ConcurrentDictionary<Guid, NotAdded> _notAdded = new();
    private readonly ConcurrentDictionary<Guid, Lazy<Task<SeerrPerson?>>> _adding = new();
    private volatile Absence? _absence;
    private volatile Proof? _proof;
    private volatile bool _hasAnswered;
    private volatile bool _hasEnded;

    /// <summary>How it stands, in a sentence. Null as long as nobody has asked anything.</summary>
    public string? State => _absence?.Why ?? (_notAdded.Values.Any(one => one.HasFailed) ? CannotAdd : _hasAnswered ? "Connected." : null);

    private string NoSeerr => $"There is no Seerr at {address}.";

    /// <summary>Nothing more is asked of it, also for somebody whom it was about to add. What it has been asked already goes on.</summary>
    public void End() => _hasEnded = true;

    /// <summary>
    /// Whether it can be used for this Jellyfin, whatever it has said before. Returns a sentence about what is wrong, or null.
    /// </summary>
    public async Task<string?> Check(CancellationToken stop)
    {
        _absence = null;
        _notAdded.Clear();
        try
        {
            await GetFacts(stop);
            return null;
        }
        catch (SeerrIsAwayException e)
        {
            return e.Message;
        }
    }

    /// <summary>Only for the button. What Seerr can tell us about itself does not decide whether it works.</summary>
    public async Task<string> Describe(CancellationToken stop)
    {
        try
        {
            var (status, facts) = await Send(HttpMethod.Get, "status?checkUpdateAvailable=false", null, Patience, stop);
            var (listed, users) = await SendAsAdministrator(HttpMethod.Get, "user?take=1", null, Patience, stop);
            if (status == (int)HttpStatusCode.OK && listed == (int)HttpStatusCode.OK
                && Read<string>(facts, "version") is { Length: > 0 } version && !version.Contains(key, StringComparison.Ordinal)
                && users is JsonObject list && Read<int?>(list["pageInfo"], "results") is >= 0 and var count)
            {
                return $"It works. This is Seerr {version}, and it knows {count} {(count == 1 ? "person" : "people")}.";
            }
        }
        catch (SeerrIsAwayException)
        {
            // The connection itself has already been checked.
        }

        return "It works. Seerr did not give its version and the number of people it knows.";
    }

    /// <summary>
    /// Asks for somebody. Which number they have there is asked along with it, and when it is another one than last time, nobody gets what was
    /// answered to the old one. Null for somebody whom Seerr does not know.
    /// </summary>
    public async Task<SeerrAnswer?> Ask(Guid person, string path, CancellationToken stop)
    {
        if (_people.TryGetValue(person, out var before))
        {
            using var isNeeded = CancellationTokenSource.CreateLinkedTokenSource(stop);
            var asked = SendAs(before, HttpMethod.Get, path, null, isNeeded.Token);
            try
            {
                if (await Look(person, stop) is { } now && now.Number == before.Number)
                {
                    return await asked with { Reader = now };
                }
            }
            finally
            {
                await isNeeded.CancelAsync();
                await ((Task)asked).ConfigureAwait(ConfigureAwaitOptions.SuppressThrowing);
            }
        }

        return await Find(person, stop) is { } found ? await SendAs(found, HttpMethod.Get, path, null, stop) : null;
    }

    /// <summary>Changes something for somebody, once it is certain which number they have.</summary>
    public async Task<SeerrAnswer?> Change(Guid person, HttpMethod method, string path, object? content, CancellationToken stop) =>
        await Find(person, stop) is { } found ? await SendAs(found, method, path, content, stop) : null;

    /// <summary>Finds somebody by their account in Jellyfin, or has Seerr add them if it lets new people in.</summary>
    public async Task<SeerrPerson?> Find(Guid person, CancellationToken stop) => await Look(person, stop) ?? await Add(person, stop);

    private async Task<SeerrPerson?> Look(Guid person, CancellationToken stop)
    {
        var (status, says) = await SendAsAdministrator(HttpMethod.Get, $"user/jellyfin/{person:N}", null, Patience, stop);
        if (status == (int)HttpStatusCode.NotFound)
        {
            _people.TryRemove(person, out _);
            return null;
        }

        // It is somebody else's word. What is not exactly as expected counts for nothing.
        var isTheirs = status == (int)HttpStatusCode.OK && Guid.TryParse(Read<string>(says, "jellyfinUserId"), out var id) && id == person;
        if (!isTheirs || Read<int>(says, "id") is not (> 0 and var number))
        {
            throw IsAway(NoSeerr);
        }

        _notAdded.TryRemove(person, out _);
        return _people[person] = new(number, Read<int>(says, "permissions"));
    }

    /// <summary>Whoever asks for several things at once waits for the same answer, or Seerr would add them several times.</summary>
    private Task<SeerrPerson?> Add(Guid person, CancellationToken stop) =>
        _adding.GetOrAdd(person, _ => new(() => TryToAdd(person))).Value.WaitAsync(stop);

    private async Task<SeerrPerson?> TryToAdd(Guid person)
    {
        try
        {
            if (await Look(person, CancellationToken.None) is { } found)
            {
                return found;
            }

            if (_notAdded.TryGetValue(person, out var before) && clock.GetUtcNow() < before.Until)
            {
                return before.HasFailed ? throw new SeerrIsAwayException(CannotAdd) : null;
            }

            var hasFailed = false;
            // Only whom it would let sign in by themselves.
            var facts = await GetFacts(CancellationToken.None);
            if (Read<bool>(facts, "mediaServerLogin") && Read<bool>(facts, "newPlexLogin"))
            {
                var people = new { JellyfinUserIds = new[] { person.ToString("N") } };
                var (status, _) = await SendAsAdministrator(HttpMethod.Post, "user/import-from-jellyfin", people, LongPatience, CancellationToken.None);
                if (await Look(person, CancellationToken.None) is { } added)
                {
                    return added;
                }

                hasFailed = status >= (int)HttpStatusCode.BadRequest;
            }

            _notAdded[person] = new(hasFailed, clock.GetUtcNow() + Pause);
            return hasFailed ? throw new SeerrIsAwayException(CannotAdd) : null;
        }
        finally
        {
            _adding.TryRemove(person, out _);
        }
    }

    /// <summary>What it says about itself, once it is certain that it is one for this Jellyfin.</summary>
    private async Task<JsonNode?> GetFacts(CancellationToken stop)
    {
        // The key goes nowhere before that.
        var (status, facts) = await Send(HttpMethod.Get, Facts, null, Patience, stop);
        if (status != (int)HttpStatusCode.OK || Read<int?>(facts, "mediaServerType") is not { } kind)
        {
            throw IsAway(NoSeerr);
        }

        if (!Read<bool>(facts, "initialized"))
        {
            throw IsAway("This Seerr is not set up yet.");
        }

        if (kind != Jellyfin)
        {
            throw IsAway("This Seerr is for a Plex or an Emby, and not for a Jellyfin.");
        }

        (_, var jellyfin) = await SendAsAdministrator(HttpMethod.Get, "settings/jellyfin", null, Patience, stop);
        if (!Guid.TryParse(Read<string>(jellyfin, "serverId"), out var id) || id != server)
        {
            throw IsAway("This Seerr belongs to another Jellyfin.");
        }

        // It would be told that this is no ID. Older ones have nothing at this address.
        (status, _) = await SendAsAdministrator(HttpMethod.Get, "user/jellyfin/nobody", null, Patience, stop);
        return status == (int)HttpStatusCode.NotFound ? throw IsAway("This Seerr is too old. It has to be 3.3 or newer.") : facts;
    }

    private async Task<SeerrAnswer> SendAs(SeerrPerson person, HttpMethod method, string path, object? content, CancellationToken stop)
    {
        var number = person.Number.ToString(CultureInfo.InvariantCulture);
        var (status, says) = await Send(method, path, content, LongPatience, stop, ("X-API-Key", key), ("X-API-User", number));
        return new(status, says, person);
    }

    /// <summary>For what no app is ever handed.</summary>
    private async Task<(int Status, JsonNode? Says)> SendAsAdministrator(HttpMethod method, string path, object? content, TimeSpan patience, CancellationToken stop)
    {
        var (status, says) = await Send(method, path, content, patience, stop, ("X-API-Key", key));
        return status is (int)HttpStatusCode.Unauthorized or (int)HttpStatusCode.Forbidden ? throw IsAway("Seerr does not take this key.") : (status, says);
    }

    private async Task<(int Status, JsonNode? Says)> Send(
        HttpMethod method, string path, object? content, TimeSpan patience, CancellationToken stop, params (string Name, string Value)[] identity)
    {
        if (_absence is { } absence && clock.GetUtcNow() < absence.Until)
        {
            throw new SeerrIsAwayException(absence.Why);
        }

        var (status, says) = await SendOnce(method, path, content, patience, stop, identity);
        if (status != (int)HttpStatusCode.Forbidden || Read<string>(says, "message") != "invalid csrf token")
        {
            return (status, says);
        }

        // It is set to want proof that a change comes from its own page, and hands that out with every answer to a question.
        await SendOnce(HttpMethod.Get, Facts, null, patience, stop);
        return await SendOnce(method, path, content, patience, stop, identity);
    }

    private async Task<(int Status, JsonNode? Says)> SendOnce(
        HttpMethod method, string path, object? content, TimeSpan patience, CancellationToken stop, params (string Name, string Value)[] identity)
    {
        if (_hasEnded)
        {
            throw new SeerrIsAwayException("This Seerr is no longer connected.");
        }

        using var isOver = new CancellationTokenSource(patience, clock);
        using var end = CancellationTokenSource.CreateLinkedTokenSource(stop, isOver.Token);
        using var request = new HttpRequestMessage(method, $"{address}/api/v1/{path}");
        request.Content = content is null ? null : JsonContent.Create(content, options: Json);
        foreach (var (name, value) in identity)
        {
            request.Headers.Add(name, value);
        }

        if (method != HttpMethod.Get && _proof is { } proof)
        {
            request.Headers.Add("Cookie", $"{ProofCookie}={proof.Cookie}");
            request.Headers.Add("X-XSRF-TOKEN", proof.Header);
        }

        try
        {
            using var answer = await http.SendAsync(request, end.Token);
            // Seerr itself says 500 at most. The rest is what stands in front of it.
            if (answer.StatusCode > HttpStatusCode.InternalServerError)
            {
                throw IsAway($"Nobody answers at {address}.");
            }

            if (answer.Headers.Location is { } elsewhere)
            {
                if (identity.Length > 0 || elsewhere.ToString().Contains(key, StringComparison.Ordinal))
                {
                    throw IsAway($"{address} leads on to another address. Enter the address that is meant.");
                }

                throw IsAway($"{address} leads on to {elsewhere}. Enter the address that is meant.");
            }

            var text = await answer.Content.ReadAsByteArrayAsync(end.Token);
            var says = text.Length == 0 ? null : JsonNode.Parse(text);
            KeepProof(answer.Headers);
            (_absence, _hasAnswered) = (null, true);
            return ((int)answer.StatusCode, says);
        }
        catch (JsonException e)
        {
            throw IsAway(NoSeerr, e);
        }
        catch (HttpRequestException e)
        {
            throw IsAway(e.HttpRequestError == HttpRequestError.SecureConnectionError ? $"There is no secure connection to {address}. Its certificate may not be trusted." : $"Nobody answers at {address}.", e);
        }
        // One long answer that does not come in time says nothing about the others.
        catch (OperationCanceledException e) when (!stop.IsCancellationRequested)
        {
            var why = $"Nobody answers at {address} in time.";
            throw isOver.IsCancellationRequested && patience > Patience ? new SeerrIsAwayException(why, e) : IsAway(why, e);
        }
    }

    private SeerrIsAwayException IsAway(string why, Exception? reason = null)
    {
        _absence = new(why, clock.GetUtcNow() + Pause);
        return new(why, reason);
    }

    private void KeepProof(HttpResponseHeaders headers)
    {
        var cookies = headers.TryGetValues("Set-Cookie", out var all) ? all.Select(cookie => cookie.Split(';')[0].Split('=', 2)).ToArray() : [];
        string? Find(string name) => cookies.FirstOrDefault(cookie => cookie.Length == 2 && cookie[0] == name)?[1];
        if (Find(ProofCookie) is { } cookie && Find(ProofHeaderCookie) is { } header)
        {
            _proof = new(cookie, Uri.UnescapeDataString(header));
        }
    }

    /// <summary>A field of what Seerr said, or nothing when it is not there or not of this kind.</summary>
    public static T? Read<T>(JsonNode? says, string name) =>
        says is JsonObject fields && fields[name] is JsonValue value && value.TryGetValue<T>(out var found) ? found : default;

    /// <summary>Why nobody asks it for a while.</summary>
    private sealed record Absence(string Why, DateTimeOffset Until);

    /// <summary>Whether Seerr failed to add somebody or does not let them in, and until when neither is tried again.</summary>
    private sealed record NotAdded(bool HasFailed, DateTimeOffset Until);

    /// <summary>Two halves that belong together.</summary>
    private sealed record Proof(string Cookie, string Header);
}
