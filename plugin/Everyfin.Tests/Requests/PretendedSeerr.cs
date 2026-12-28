using System.Net;
using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Logging;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Requests;

/// <summary>What was asked, and with which headers and content.</summary>
public sealed record Asked(string What, string? Key, string? As, string? Cookie, string? Proof, string Content);

/// <summary>
/// Stands for Seerr. It knows who asks as the real one does: by the key, and by the number beside it, without which whoever has the key is the
/// administrator.
/// </summary>
public sealed class PretendedSeerr : IAsyncLifetime
{
    public const string Key = "MTcwMDAwMDAwMDAwMA==";

    private readonly WebApplication _app;
    private readonly Lock _turn = new();
    private readonly List<Asked> _asked = [];

    public PretendedSeerr()
    {
        var builder = WebApplication.CreateSlimBuilder();
        builder.WebHost.UseUrls("http://127.0.0.1:0");
        builder.Logging.ClearProviders();
        _app = builder.Build();
        _app.Run(Answer);
    }

    public string Address => _app.Urls.Single();

    /// <summary>What it says about itself.</summary>
    public JsonObject Facts { get; } = new() { ["initialized"] = true, ["mediaServerType"] = 2, ["mediaServerLogin"] = true, ["newPlexLogin"] = true };

    /// <summary>The Jellyfin that it belongs to.</summary>
    public string Jellyfin { get; set; } = WebServer.Id.ToString("D");

    /// <summary>Whom it knows, by their accounts in Jellyfin: number and rights.</summary>
    public Dictionary<string, (int Number, int Rights)> People { get; } = [];

    public Dictionary<int, JsonObject> Users { get; } = [];

    public JsonObject Add(int id, string name, int rights = 32) => Users[id] = new()
    {
        ["id"] = id,
        ["permissions"] = rights,
        ["displayName"] = name,
        ["plexUsername"] = name,
        ["email"] = $"{name}@example.org",
        ["createdAt"] = "2026-01-10T12:00:00.000Z",
        ["avatar"] = "private",
    };

    /// <summary>Answers beside those that it has by itself, such as for "GET movie/19".</summary>
    public Dictionary<string, (int Status, string Says)> Answers { get; } = [];

    /// <summary>Whether it wants proof that a change comes from its own page.</summary>
    public bool WantsProof { get; set; }

    public bool IsOld { get; set; }

    /// <summary>What everything waits for before it is answered.</summary>
    public Func<string, Task> Wait { get; set; } = _ => Task.CompletedTask;

    /// <summary>What was asked of it, without looking who somebody is.</summary>
    public Asked[] Questions => [.. All.Where(one => !one.What.StartsWith("GET user/jellyfin/", StringComparison.Ordinal))];

    public Asked[] All
    {
        get
        {
            lock (_turn)
            {
                return [.. _asked];
            }
        }
    }

    public async ValueTask InitializeAsync() => await _app.StartAsync();

    public ValueTask DisposeAsync() => _app.DisposeAsync();

    public void Forget()
    {
        lock (_turn)
        {
            _asked.Clear();
        }
    }

    public Task Stop() => _app.StopAsync();

    private async Task Answer(HttpContext context)
    {
        var request = context.Request;
        using var reader = new StreamReader(request.Body);
        var path = request.Path.Value!.TrimStart('/');
        if (!path.StartsWith("api/v1/", StringComparison.Ordinal))
        {
            await context.Response.WriteAsync("<!DOCTYPE html>");
            return;
        }

        path = path["api/v1/".Length..];
        string? Header(string name) => request.Headers.TryGetValue(name, out var value) ? (string?)value : null;
        var asked = new Asked($"{request.Method} {path}{request.QueryString}", Header("X-API-Key"), Header("X-API-User"), Header("Cookie"), Header("X-XSRF-TOKEN"), await reader.ReadToEndAsync());
        lock (_turn)
        {
            _asked.Add(asked);
        }

        await Wait(asked.What);
        if (WantsProof)
        {
            context.Response.Headers.Append("Set-Cookie", "_csrf=half; Path=/; HttpOnly");
            context.Response.Headers.Append("Set-Cookie", "XSRF-TOKEN=other%2Bhalf; Path=/");
        }

        int status;
        string says;
        lock (_turn)
        {
            (status, says) = GetAnswer(asked, request.Method, path);
        }

        context.Response.StatusCode = status;
        if (status is >= 300 and < 400)
        {
            context.Response.Headers.Location = says;
            return;
        }

        context.Response.ContentType = "application/json";
        await context.Response.WriteAsync(says);
    }

    private (int Status, string Says) GetAnswer(Asked asked, string method, string path)
    {
        if (WantsProof && method != "GET" && (asked.Cookie, asked.Proof) != ("_csrf=half", "other+half"))
        {
            return (403, """{"message":"invalid csrf token"}""");
        }

        if (Answers.TryGetValue($"{method} {path}", out var answer))
        {
            return answer;
        }

        if (path == "status")
        {
            return (200, """{"version":"3.5.2"}""");
        }

        if (path == "settings/public")
        {
            return (200, Facts.ToJsonString());
        }

        var number = asked.Key != Key ? 0 : asked.As is null ? 1 : int.Parse(asked.As, System.Globalization.CultureInfo.InvariantCulture);
        if (number == 0)
        {
            return (403, """{"status":403,"error":"You do not have permission to access this endpoint"}""");
        }

        if (path == "auth/me")
        {
            if (Users.TryGetValue(number, out var user))
            {
                return (200, user.ToJsonString());
            }

            var (account, (_, rights)) = People.FirstOrDefault(one => one.Value.Number == number);
            return (200, $$"""{"id":{{number}},"displayName":"Somebody","email":"somebody@example.org","jellyfinUserId":"{{account}}","permissions":{{rights}}}""");
        }

        if (number != 1)
        {
            return (404, """{"message":"Nothing is pretended for this."}""");
        }

        if (path == "user" && Users.Count > 0)
        {
            var query = Microsoft.AspNetCore.WebUtilities.QueryHelpers.ParseQuery(new Uri(Address + "/" + asked.What[4..]).Query);
            var skip = int.Parse(query["skip"].FirstOrDefault() ?? "0", System.Globalization.CultureInfo.InvariantCulture);
            var results = Users.Values.Skip(skip).Take(40);
            return (200, JsonSerializer.Serialize(new { pageInfo = new { results = Users.Count }, results }));
        }

        if (path.StartsWith("user/", StringComparison.Ordinal) && Users.TryGetValue(int.TryParse(path[5..], out var id) ? id : -1, out var found))
        {
            return (200, found.ToJsonString());
        }

        return (method, path) switch
        {
            ("GET", "user") => (200, $$"""{"pageInfo":{"results":{{People.Count}} },"results":[]}"""),
            ("GET", "settings/jellyfin") => (200, $$"""{"serverId":"{{Jellyfin}}","apiKey":"secret"}"""),
            ("GET", _) when path.StartsWith("user/jellyfin/", StringComparison.Ordinal) => Look(path["user/jellyfin/".Length..]),
            ("POST", "user/import-from-jellyfin") => Import(asked.Content),
            _ => (404, """{"message":"not found"}"""),
        };
    }

    private (int Status, string Says) Look(string account)
    {
        if (IsOld)
        {
            return (404, """{"message":"not found"}""");
        }

        if (!Guid.TryParse(account, out _))
        {
            return (400, """{"message":"Invalid Jellyfin User ID."}""");
        }

        return People.TryGetValue(account, out var found)
            ? (200, $$"""{"id":{{found.Number}},"jellyfinUserId":"{{account}}","permissions":{{found.Rights}},"email":"somebody@example.org"}""")
            : (404, """{"message":"User not found."}""");
    }

    private (int Status, string Says) Import(string content)
    {
        var account = (string)JsonNode.Parse(content)!["jellyfinUserIds"]!.AsArray().Single()!;
        People[account] = (People.Count + 100, 32);
        return (201, "[]");
    }
}
