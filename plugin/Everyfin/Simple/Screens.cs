using System.Collections.Concurrent;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Session;

namespace Jellyfin.Plugin.Everyfin.Simple;

/// <summary>A connection stays open for music in the background too. Ask which screen is in front only when somebody wants to start something.</summary>
internal sealed class Screens(Messages messages, TimeProvider clock)
{
    private readonly ConcurrentDictionary<Guid, Question> _waiting = new();

    public void Changed(Guid owner, bool switched, string? except = null) => Tell(owner, switched ? "simple-switch" : "simple", except: except);

    public Guid? Ready(Person person, Guid request)
    {
        if (!_waiting.TryGetValue(request, out var question) || question.Owner != person.Id
            || person.Device is not { } device || !question.Devices.Contains(device))
        {
            return null;
        }

        var state = question.Check();
        return question.Answer.TrySetResult(state) && state == "sent" ? question.Title : null;
    }

    public async Task<string?> Ask(Guid owner, Guid title, Func<string?> check, CancellationToken stop)
    {
        var devices = For(owner).Select(one => one.DeviceId).Where(id => !string.IsNullOrEmpty(id)).ToHashSet();
        if (devices.Count == 0)
        {
            return "away";
        }

        var id = Guid.NewGuid();
        var question = _waiting[id] = new(owner, devices, title, check);
        try
        {
            using var timeout = clock.CreateTimer(_ => question.Answer.TrySetResult("away"), null, messages.Patience, Timeout.InfiniteTimeSpan);
            using var cancelled = stop.Register(() => question.Answer.TrySetCanceled(stop));
            Tell(owner, "simple-ready", id);
            return await question.Answer.Task;
        }
        finally
        {
            _waiting.TryRemove(id, out _);
        }
    }

    private IEnumerable<SessionInfo> For(Guid owner) =>
        messages.Apps.Where(one => one.UserId == owner && one.Client == "Everyfin");

    private void Tell(Guid owner, string what, Guid? request = null, string? except = null)
    {
        foreach (var session in For(owner))
        {
            if (except is not null && session.DeviceId == except)
            {
                continue;
            }

            messages.Tell(session.Id, what, request: request);
        }
    }

    private sealed record Question(Guid Owner, HashSet<string> Devices, Guid Title, Func<string?> Check)
    {
        public TaskCompletionSource<string?> Answer { get; } = new(TaskCreationOptions.RunContinuationsAsynchronously);
    }
}
