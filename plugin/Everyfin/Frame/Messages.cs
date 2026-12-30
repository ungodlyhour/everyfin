using Jellyfin.Data.Enums;
using MediaBrowser.Controller.Session;
using MediaBrowser.Model.Session;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>Only Everyfin understands a message without words. A player of any kind can be told to stop.</summary>
internal sealed class Messages(ISessionManager sessions, TimeProvider clock)
{
    public TimeSpan Patience { get; init; } = TimeSpan.FromSeconds(4);
    public Action<Exception>? Failed { get; init; }

    public IEnumerable<SessionInfo> Apps => sessions.Sessions.Where(one => one.UserId != Guid.Empty && one.Client is "Everyfin" or "Everyfin video");

    public void Tell(string session, string what, string? text = null, Guid? request = null)
    {
        var message = new GeneralCommand(new() { ["Everyfin"] = what }) { Name = GeneralCommandType.DisplayMessage };
        if (text != null)
        {
            message.Arguments["Header"] = "Everyfin";
            message.Arguments["Text"] = text;
            message.Arguments["TimeoutMs"] = "10000";
        }

        if (request is { } id)
        {
            message.Arguments["Request"] = id.ToString("N");
        }

        _ = Send(stop => sessions.SendGeneralCommand(null, session, message, stop));
    }

    public void Stop(string session) =>
        _ = Send(stop => sessions.SendPlaystateCommand(null, session, new() { Command = PlaystateCommand.Stop }, stop));

    private async Task Send(Func<CancellationToken, Task> send)
    {
        try
        {
            using var enough = new CancellationTokenSource(Patience, clock);
            await send(enough.Token);
        }
        catch (Exception error)
        {
            // A device can have gone. Nobody waits for it.
            Failed?.Invoke(error);
        }
    }
}
