using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Microsoft.AspNetCore.Routing.Template;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>Who may ask at an address. Nobody may who is not signed in.</summary>
public enum Who
{
    Everybody,
    Administrators,
}

/// <summary>
/// The addresses of a feature, below /everyfin/api/[its name]/. They begin with a version: "1/word" or "1/films/{film}". An answer is written
/// as for MapGet of ASP.NET. They are no controllers, because one that names a missing part of Jellyfin ends the server at its start.
/// </summary>
public sealed class Addresses(IServiceProvider services)
{
    private readonly List<Address> _all = [];

    public void Get(string path, Delegate answer, Who who = Who.Everybody) => Add(HttpMethods.Get, path, answer, who);

    public void Post(string path, Delegate answer, Who who = Who.Everybody) => Add(HttpMethods.Post, path, answer, who);

    public void Put(string path, Delegate answer, Who who = Who.Everybody) => Add(HttpMethods.Put, path, answer, who);

    public void Delete(string path, Delegate answer, Who who = Who.Everybody) => Add(HttpMethods.Delete, path, answer, who);

    /// <summary>Finds the first one that fits, and what stands in the places of its path.</summary>
    internal (Address Address, RouteValueDictionary Values)? Find(string method, string path)
    {
        foreach (var address in _all)
        {
            var values = new RouteValueDictionary();
            if (HttpMethods.Equals(address.Method, method) && address.Path.TryMatch($"/{path}", values))
            {
                return (address, values);
            }
        }

        return null;
    }

    private void Add(string method, string path, Delegate answer, Who who)
    {
        var template = TemplateParser.Parse(path);
        var made = RequestDelegateFactory.Create(answer, new()
        {
            ServiceProvider = services,
            RouteParameterNames = template.Parameters.Select(parameter => parameter.Name!),
            DisableInferBodyFromParameters = !HttpMethods.IsPost(method) && !HttpMethods.IsPut(method),
        });
        _all.Add(new(method, new(template, []), made.RequestDelegate, who));
    }
}

/// <summary>An address that is answered.</summary>
internal sealed record Address(string Method, TemplateMatcher Path, RequestDelegate Answer, Who Who);
