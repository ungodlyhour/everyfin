using MediaBrowser.Controller;
using MediaBrowser.Controller.Plugins;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>Gives Jellyfin one service, one filter and one step before its own, and nothing of any feature.</summary>
public sealed class Registrator : IPluginServiceRegistrator
{
    public void RegisterServices(IServiceCollection serviceCollection, IServerApplicationHost applicationHost)
    {
        serviceCollection.AddSingleton<Features>(jellyfin =>
            new(jellyfin, jellyfin.GetRequiredService<ILogger<Features>>(), Features.FindAll(typeof(Features).Assembly), TimeProvider.System));
        serviceCollection.AddHostedService(jellyfin => jellyfin.GetRequiredService<Features>());
        serviceCollection.AddOptions<MvcOptions>().Configure<Features>((options, features) => options.Filters.Add(new RequestFilter(features)));
        serviceCollection.AddSingleton<IStartupFilter, FrontDoor>();
    }
}
