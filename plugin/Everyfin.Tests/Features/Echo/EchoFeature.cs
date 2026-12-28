using System.Runtime.InteropServices;
using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Library;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace Jellyfin.Plugin.Everyfin.Echo;

/// <summary>Says a word to whoever asks. It is only in the tests, and does everything that a feature can do, in this folder alone.</summary>
[Feature("echo", 1)]
public sealed class EchoFeature(Kept kept, IUserManager users) : Feature
{
    public const string Name = "echo";

    private EchoSettings _settings = kept.GetSettings<EchoSettings>(Name) ?? new("Hello", 1, false);
    private int _answers;

    public override JsonObject Describe(Person person) => new() { ["on"] = true, ["word"] = _settings.Word };

    public override void Map(Addresses addresses)
    {
        addresses.Get("1/word", GetWord);
        addresses.Get("1/people/{id}", (Guid id) => new { state = users.GetUserById(id) is null ? "unknown" : "known" }, Who.Administrators);
        addresses.Post("1/said", Say);
    }

    public override async Task Run(CancellationToken stop)
    {
        try
        {
            await Task.Delay(Timeout.Infinite, stop);
        }
        finally
        {
            kept.SetNote(Name, new EchoNote(kept.GetNote<EchoNote>(Name)?.Times + 1 ?? 1));
        }
    }

    public override Func<ResourceExecutedContext?, Task>? Look(ResourceExecutingContext request)
    {
        if (!request.HttpContext.Request.Headers.TryGetValue("X-Echo", out var asked))
        {
            return null;
        }

        request.Result = asked == "refuse" ? new StatusCodeResult(403) : null;
        return done =>
        {
            _answers += done is null ? 0 : 1;
            return Task.CompletedTask;
        };
    }

    public override object GetSettings() => _settings;

    public override Task<SettingsTest?> TestSettings(JsonElement settings) =>
        Task.FromResult<SettingsTest?>(new(null, settings.GetProperty("word").GetString()));

    public override Task<string?> SaveSettings(JsonElement settings)
    {
        var changed = settings.Deserialize<EchoSettings>(JsonSerializerOptions.Web)!;
        if (string.IsNullOrWhiteSpace(changed.Word))
        {
            return Task.FromResult<string?>("It needs a word.");
        }

        kept.SetSettings(Name, changed);
        _settings = changed;
        return Task.FromResult<string?>(null);
    }

    public override string GetState() => $"{_answers} answers looked at.";

    /// <summary>What only another system has does not turn a feature off.</summary>
    [DllImport("only-elsewhere")]
    [DefaultDllImportSearchPaths(DllImportSearchPath.SafeDirectories)]
    internal static extern int CountElsewhere();

    private object GetWord(Person person) =>
        new { state = "ready", word = string.Join(' ', Enumerable.Repeat(_settings.Word, _settings.Times)), said = GetSaid(person) };

    private object Say(EchoNote note, Person person)
    {
        kept.SetNote(Name, new EchoNote(GetSaid(person) + note.Times), person);
        return new { said = GetSaid(person) };
    }

    private int GetSaid(Person person) => kept.GetNote<EchoNote>(Name, person)?.Times ?? 0;
}

public sealed record EchoSettings(string Word, int Times, bool IsLoud);

public sealed record EchoNote(int Times);
