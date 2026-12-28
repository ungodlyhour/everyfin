using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.Json.Serialization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// Something that the plugin does beside handing out the web app. Whatever is named by <see cref="FeatureAttribute"/> is made once, in the
/// background, and what it throws turns off nothing but itself. docs/plugin.md says how to add one, and what it must not do.
/// </summary>
public abstract class Feature
{
    /// <summary>What an app hears about it for this person, beside the versions. "on" says whether it is there for them.</summary>
    public virtual JsonObject Describe(Person person) => new() { ["on"] = true };

    /// <summary>Says which addresses it answers.</summary>
    public virtual void Map(Addresses addresses)
    {
    }

    /// <summary>Works in the background, until it is told to stop. It has five seconds for that.</summary>
    public virtual Task Run(CancellationToken stop) => Task.CompletedTask;

    /// <summary>
    /// Looks at every request to Jellyfin before that does, so it has to be quick. A result in there refuses it. What this returns is called
    /// once the answer is out, with null when it was refused.
    /// </summary>
    public virtual Func<ResourceExecutedContext?, Task>? Look(ResourceExecutingContext request) => null;

    /// <summary>Returns a replacement for a successful answer before Jellyfin writes it, or null to leave it alone. Never change the original.</summary>
    public virtual object? BeforeSending(ActionContext request, object answer) => null;

    /// <summary>What its part of the page shows, by the names of the fields. Nothing secret, only that there is something.</summary>
    public virtual object? GetSettings() => null;

    /// <summary>Tries what the page sends without keeping it. Null when there is nothing to try.</summary>
    public virtual Task<SettingsTest?> TestSettings(JsonElement settings) => Task.FromResult<SettingsTest?>(null);

    /// <summary>Takes what the page sends, and returns a sentence about what is wrong with it, or null.</summary>
    public virtual Task<string?> SaveSettings(JsonElement settings) => Task.FromResult<string?>(null);

    /// <summary>One line for the page on how it stands, such as "3 waiting. 12 GB used."</summary>
    public virtual string? GetState() => null;
}

/// <summary>What is wrong, or what the page says when it works.</summary>
public sealed record SettingsTest(string? Problem, string? Answer = null)
{
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public object? Details { get; init; }
}

/// <summary>Names a feature as in its addresses, so that it can also be told of one that could not be made.</summary>
[AttributeUsage(AttributeTargets.Class, Inherited = false)]
public sealed class FeatureAttribute(string name, params int[] versions) : Attribute
{
    public string Name => name;

    public IReadOnlyList<int> Versions => versions;
}
