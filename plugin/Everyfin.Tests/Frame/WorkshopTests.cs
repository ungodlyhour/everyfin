using System.Collections.Concurrent;
using System.Threading.Channels;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Library;
using MediaBrowser.Model.Tasks;
using Microsoft.Extensions.Logging;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Frame;

public sealed class WorkshopTests : IDisposable
{
    private static readonly TimeSpan Patience = TimeSpan.FromSeconds(10);

    private readonly Inside _jellyfin = new();
    private readonly ServerLog _log = new();
    private readonly CancellationTokenSource _stop = new();
    private readonly List<Workshop> _made = [];
    private Watching _watching = null!;

    public void Dispose()
    {
        _stop.Cancel();
        _stop.Dispose();
        _made.ForEach(sut => sut.Dispose());
        _log.Dispose();
        _jellyfin.Dispose();
    }

    [Fact]
    public async Task Jobs_are_done_one_after_the_other()
    {
        var work = new Fake("films", "a", "b", "c");

        var running = Start(NewSut(), work);
        await work.Until(() => work.Done.Count == 3);

        Assert.Equal(["a", "b", "c"], work.Done);
        Assert.Equal(1, work.MostAtOnce);
        await End(running);
    }

    [Fact]
    public async Task What_goes_first_is_done_first_also_when_it_comes_later()
    {
        var sut = NewSut();
        var films = new Fake("films", "a", "b") { Rank = 1, IsSlow = true };
        var subtitles = new Fake("subtitles", "x", "y") { IsWanted = false };
        var order = new ConcurrentQueue<string>();
        films.OnDone = subtitles.OnDone = order.Enqueue;

        var running = Task.WhenAll(Start(sut, subtitles), Start(sut, films));
        await films.Until(() => films.Now == "a");
        subtitles.IsWanted = true;
        films.Finish("a");
        await films.Until(() => films.Now == "b");
        films.Finish("b");
        await films.Until(() => order.Count == 4);

        Assert.Equal(["a", "x", "y", "b"], order);
        Assert.Equal((1, 1), (films.MostAtOnce, subtitles.MostAtOnce));
        await End(running);
    }

    [Fact]
    public async Task What_goes_first_but_has_to_wait_holds_up_nobody()
    {
        var sut = NewSut();
        var subtitles = new Fake("subtitles", "x") { MayWorkNow = false };
        var films = new Fake("films", "a") { Rank = 1 };

        var running = Task.WhenAll(Start(sut, subtitles), Start(sut, films));
        await films.Until(() => films.Done.Count == 1);

        Assert.Empty(subtitles.Done);
        await End(running);
    }

    // Such as what is made ready for later, which asks at the same moments as what is made ready for whoever watches.
    [Fact]
    public async Task What_only_asks_whether_it_may_begin_holds_up_nobody()
    {
        var sut = NewSut();
        var asks = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        using var answer = new ManualResetEventSlim();
        var subtitles = new Fake("subtitles", "x")
        {
            IsWanted = false,
            MayWorkNow = false,
            OnAsked = () =>
            {
                if (asks.TrySetResult())
                {
                    answer.Wait(_stop.Token);
                }
            },
        };
        var films = new Fake("films", "a") { Rank = 1, IsWanted = false };
        var running = Task.WhenAll(Start(sut, subtitles), Start(sut, films));

        subtitles.IsWanted = true;
        await asks.Task.WaitAsync(StandingClock.AtMost, TestContext.Current.CancellationToken);
        films.IsWanted = true;
        try
        {
            await films.Until(() => films.Done.Count == 1);
        }
        finally
        {
            answer.Set();
        }

        Assert.Empty(subtitles.Done);
        await End(running);
    }

    [Fact]
    public async Task Nothing_begins_while_somebody_watches()
    {
        var sut = NewSut(clock: _jellyfin.Clock);
        var session = _jellyfin.Play();
        var work = new Fake("films", "a");

        var running = Start(sut, work);
        await WaitAnotherTurn(sut.Pace);
        Assert.Equal(0, work.Looks);

        session.NowPlayingItem = null;
        _jellyfin.Clock.Pass(sut.Pace);
        await work.Until(() => work.Done.Count == 1);
        await End(running);
    }

    [Fact]
    public async Task Whoever_presses_play_ends_it_at_once_and_that_is_no_failure()
    {
        var sut = NewSut(pace: TimeSpan.FromSeconds(30));
        var work = new Fake("films", "a") { IsSlow = true };
        var running = Start(sut, work);
        await work.Until(() => work.Now == "a");

        _jellyfin.Play();
        await work.Until(() => work.Stopped.Count == 1);
        Assert.Empty(work.Done);

        await End(running);
        Assert.Contains("\"times\": 0", ReadNote(), StringComparison.Ordinal);
    }

    // Each time that it looks whether the server is quiet, it asks the services for TV, and one of those may be far away.
    [Fact]
    public async Task Whoever_presses_play_does_not_wait_for_a_TV_service_that_does_not_answer()
    {
        var work = new Fake("films", "a") { IsSlow = true };
        var running = Start(NewSut(), work);
        await work.Until(() => work.Now == "a");
        var asked = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        _jellyfin.AskingForRecordings = stop =>
        {
            asked.TrySetResult();
            return Task.Delay(Timeout.Infinite, stop);
        };
        await asked.Task.WaitAsync(Patience, TestContext.Current.CancellationToken);

        _jellyfin.Play();
        await work.Until(() => work.Stopped.Count == 1);

        await End(running);
    }

    [Fact]
    public async Task Nothing_begins_when_somebody_has_pressed_play_while_it_still_looked()
    {
        var answer = new TaskCompletionSource();
        var asked = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        _jellyfin.AskingForRecordings = _ =>
        {
            asked.TrySetResult();
            return answer.Task;
        };
        var work = new Fake("films", "a");
        var sut = NewSut(clock: _jellyfin.Clock);
        var running = Start(sut, work);
        await asked.Task.WaitAsync(Patience, TestContext.Current.CancellationToken);

        _jellyfin.Play();
        answer.SetResult();
        await WaitAnotherTurn(sut.Pace);

        Assert.Equal(0, work.Looks);
        await End(running);
    }

    [Fact]
    public async Task The_end_of_the_server_does_not_wait_for_a_TV_service_either()
    {
        var asked = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        _jellyfin.AskingForRecordings = _ =>
        {
            asked.TrySetResult();
            return Task.Delay(Timeout.Infinite, CancellationToken.None);
        };
        var work = new Fake("films", "a");
        var running = Start(NewSut(), work);
        await asked.Task.WaitAsync(Patience, TestContext.Current.CancellationToken);

        await End(running);

        Assert.Equal(0, work.Looks);
    }

    [Fact]
    public async Task A_task_of_Jellyfin_ends_it_too()
    {
        var work = new Fake("films", "a") { IsSlow = true };
        var running = Start(NewSut(), work);
        await work.Until(() => work.Now == "a");

        _jellyfin.Tasks.Add(TaskState.Running);
        await work.Until(() => work.Stopped.Count == 1);

        _jellyfin.Tasks.Clear();
        await work.Until(() => work.Now == "a");
        work.Finish("a");
        await work.Until(() => work.Done.Count == 1);
        await End(running);
    }

    [Fact]
    public async Task The_end_of_the_server_ends_it()
    {
        var work = new Fake("films", "a") { IsSlow = true };
        var running = Start(NewSut(), work);
        await work.Until(() => work.Now == "a");

        await End(running);

        Assert.Equal(["a"], work.Stopped);
        Assert.Contains("\"open\": null", ReadNote(), StringComparison.Ordinal);
    }

    [Fact]
    public async Task What_a_killed_server_left_half_done_is_deleted_before_anything_begins()
    {
        // The note as it is while a job is being done.
        var before = new Fake("films", "a") { IsSlow = true };
        var running = Start(NewSut(), before);
        await before.Until(() => before.Now == "a");
        var note = ReadNote();
        await End(running);
        await File.WriteAllTextAsync(_jellyfin.At("data/everyfin/work.json"), note, TestContext.Current.CancellationToken);

        var (work, other) = (new Fake("films", "a"), new Fake("subtitles"));
        var sut = NewSut();
        using var later = new CancellationTokenSource();
        running = Task.WhenAll(Start(sut, other, stop: later.Token), Start(sut, work, stop: later.Token));
        await work.Until(() => work.Done.Count == 1);

        Assert.Equal(["a: there"], work.Cleaned);
        Assert.Empty(other.Cleaned);
        await later.CancelAsync();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => running);
    }

    [Fact]
    public async Task What_has_failed_twice_is_left_alone_until_its_file_changes()
    {
        var work = new Fake("films", "a", "b") { Fails = "a" };
        var running = Start(NewSut(), work);
        await work.Until(() => work.Done.Count == 1);
        work.Ask("a", "a", "c");
        await work.Until(() => work.Done.Count == 2);

        Assert.Equal(["a", "a"], work.Failed);
        Assert.Equal(["b", "c"], work.Done);
        Assert.Contains("films of Everyfin has failed for a, 2 of 2 times: It cannot be read", _log.Lines);

        work.Of = "changed";
        work.Fails = null;
        work.Ask("a");
        await work.Until(() => work.Done.Count == 3);
        await End(running);
        Assert.DoesNotContain("films/a", ReadNote(), StringComparison.Ordinal);
    }

    [Fact]
    public async Task A_job_that_ends_the_server_twice_is_left_alone()
    {
        Directory.CreateDirectory(_jellyfin.At("data/everyfin"));
        await File.WriteAllTextAsync(
            _jellyfin.At("data/everyfin/work.json"),
            """{"open":{"work":"films","job":{"id":"a","of":"1","wasThere":[]}},"failed":{"films/a":{"of":"1","times":2}}}""",
            TestContext.Current.CancellationToken);
        var work = new Fake("films", "a", "b");

        var running = Start(NewSut(), work);
        await work.Until(() => work.Done.Count == 1);

        Assert.Equal(["b"], work.Done);
        await End(running);
    }

    // The next job has its place in the note, and Jellyfin 10.11 would take the half for the whole.
    [Fact]
    public async Task What_cannot_be_deleted_after_a_crash_stays_noted_and_holds_up_only_its_own_job()
    {
        Directory.CreateDirectory(_jellyfin.At("data/everyfin"));
        await File.WriteAllTextAsync(
            _jellyfin.At("data/everyfin/work.json"),
            """{"open":{"work":"films","job":{"id":"a","of":"1","wasThere":["earlier"]}},"failed":{}}""",
            TestContext.Current.CancellationToken);
        var work = new Fake("films", "a", "b") { CannotCleanUp = true };
        var running = Start(NewSut(), work);
        await work.Until(() => work.Done.Count == 1);
        await End(running);
        Assert.Equal(["b"], work.Done);
        Assert.Contains("Everyfin cannot delete what is half done of films for a: The disk is away", _log.Lines);

        // It is still known after another start, and done as soon as there is nothing half of it any more.
        work = new("films", "a") { CannotCleanUp = true };
        using var later = new CancellationTokenSource();
        running = Start(NewSut(), work, stop: later.Token);
        await work.Until(() => work.Cleaned.Count > 2);
        Assert.Empty(work.Done);
        work.CannotCleanUp = false;
        work.Ask("a");
        await work.Until(() => work.Done.Count == 1);

        Assert.All(work.Cleaned, cleaned => Assert.Equal("a: earlier", cleaned));
        Assert.Contains("\"left\": []", ReadNote(), StringComparison.Ordinal);
        await later.CancelAsync();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => running);
    }

    [Fact]
    public async Task What_a_job_leaves_behind_that_has_failed_is_deleted_before_the_next_one()
    {
        var work = new Fake("films", "a", "b") { Fails = "a" };
        var order = new ConcurrentQueue<string>();
        (work.OnDone, work.OnCleaned) = (id => order.Enqueue($"done {id}"), id => order.Enqueue($"cleaned {id}"));

        var running = Start(NewSut(), work);
        await work.Until(() => work.Done.Count == 1);

        Assert.Equal(["cleaned a", "done b"], order);
        await End(running);
    }

    // Somebody who watches may have the same files made for them by then.
    [Fact]
    public async Task What_could_not_be_deleted_when_somebody_pressed_play_goes_once_they_are_done()
    {
        var work = new Fake("films", "a") { IsSlow = true, LeavesHalf = true };
        var sut = NewSut(clock: _jellyfin.Clock);
        var running = Start(sut, work);
        await work.Until(() => work.Now == "a");

        var session = _jellyfin.Play();
        await work.Until(() => work.Stopped.Count == 1);
        await WaitAnotherTurn(sut.Rest);
        Assert.Empty(work.Cleaned);

        (session.NowPlayingItem, work.IsWanted) = (null, false);
        _jellyfin.Clock.Pass(sut.Rest);
        await work.Until(() => work.Cleaned.Count == 1);
        await End(running);
        Assert.Contains("\"left\": []", ReadNote(), StringComparison.Ordinal);
    }

    [Fact]
    public async Task What_goes_wrong_beside_a_job_ends_nothing_but_has_it_rest()
    {
        var work = new Fake("films", "a") { CannotLook = true };
        var sut = NewSut(rest: TimeSpan.FromMinutes(10), clock: _jellyfin.Clock);
        var running = Start(sut, work);

        await _jellyfin.Clock.WhenWaitingFor(sut.Rest);
        _jellyfin.Clock.Pass(sut.Rest - TimeSpan.FromTicks(1));

        Assert.Equal(1, work.Looks);
        Assert.Equal(["Everyfin goes on with films in 10 minutes: The library is locked"], _log.Lines);
        Assert.False(running.IsCompleted);
        await End(running);
    }

    [Fact]
    public async Task Nothing_is_noted_when_there_is_nothing_to_do()
    {
        var work = new Fake("films") { HasNews = true };
        var running = Start(NewSut(), work);

        await work.Until(() => work.Looks > 2);

        await End(running);
        Assert.False(Directory.Exists(_jellyfin.At("data/everyfin")));
    }

    private Workshop NewSut(TimeSpan? pace = null, TimeSpan? rest = null, TimeProvider? clock = null)
    {
        var library = JellyfinStub.Create<ILibraryManager>(("get_IsScanRunning", _ => false));
        var quiet = new Quiet(_jellyfin.Paths, library, _jellyfin.TaskManager, _jellyfin.Tv, _jellyfin.Clock) { Head = TimeSpan.Zero };
        _watching = _jellyfin.NewWatching();
        var logger = LoggerFactory.Create(builder => builder.AddProvider(_log)).CreateLogger<Workshop>();
        var sut = new Workshop(quiet, _watching, new(_jellyfin.Paths), logger)
        {
            Clock = clock ?? TimeProvider.System,
            Pace = pace ?? TimeSpan.FromMilliseconds(20),
            Rest = rest ?? TimeSpan.FromMilliseconds(20),
        };
        _made.Add(sut);
        return sut;
    }

    private Task Start(Workshop sut, Work work, CancellationToken? stop = null) => sut.Run(work, stop ?? _stop.Token);

    private async Task WaitAnotherTurn(TimeSpan delay)
    {
        await _jellyfin.Clock.WhenWaitingFor(delay);
        _jellyfin.Clock.Pass(delay);
        await _jellyfin.Clock.WhenWaitingFor(delay);
    }

    private async Task End(Task running)
    {
        await _stop.CancelAsync();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => running.WaitAsync(Patience, TestContext.Current.CancellationToken));
    }

    private string ReadNote() => File.ReadAllText(_jellyfin.At("data/everyfin/work.json"));

    /// <summary>Does its jobs at once, or when a test says so.</summary>
    private sealed class Fake(string name, params string[] jobs) : Work
    {
        private readonly ConcurrentQueue<string> _jobs = new(jobs);
        private readonly Channel<bool> _changed = Channel.CreateBounded<bool>(1);
        private volatile TaskCompletionSource _finished = new();
        private int _atOnce;

        public ConcurrentQueue<string> Done { get; } = [];

        public ConcurrentQueue<string> Stopped { get; } = [];

        public ConcurrentQueue<string> Failed { get; } = [];

        public ConcurrentQueue<string> Cleaned { get; } = [];

        public string? Now { get; private set; }

        public int Looks { get; private set; }

        public int MostAtOnce { get; private set; }

        public int Rank { get; init; }

        public bool IsSlow { get; init; }

        public bool CannotLook { get; init; }

        /// <summary>Whether it cannot delete what it has begun, when it is told to stop.</summary>
        public bool LeavesHalf { get; init; }

        public bool CannotCleanUp { get; set; }

        /// <summary>Whether it wants to look for jobs although there are none.</summary>
        public bool HasNews { get; init; }

        public bool IsWanted { get; set; } = true;

        public bool MayWorkNow { get; init; } = true;

        public string Of { get; set; } = "1";

        public string? Fails { get; set; }

        /// <summary>What happens while it is asked whether it may work.</summary>
        public Action? OnAsked { get; init; }

        public Action<string>? OnDone { get; set; }

        public Action<string>? OnCleaned { get; set; }

        public override string Name => name;

        public override int Order => Rank;

        public override bool IsWaiting => IsWanted && (HasNews || !_jobs.IsEmpty);

        public override bool MayWork(Watching watching)
        {
            OnAsked?.Invoke();
            return MayWorkNow && base.MayWork(watching);
        }

        public override Job? FindNext(Func<Job, bool> isLeftAlone, CancellationToken stop)
        {
            Looks++;
            _changed.Writer.TryWrite(true);
            if (CannotLook)
            {
                throw new InvalidOperationException("The library is locked");
            }

            while (_jobs.TryPeek(out var id))
            {
                var job = new Job(id, Of, ["there"]);
                if (!isLeftAlone(job))
                {
                    return job;
                }

                _jobs.TryDequeue(out _);
            }

            return null;
        }

        public override async Task Do(Job job, CancellationToken stop)
        {
            (_finished, Now) = (new(), job.Id);
            _changed.Writer.TryWrite(true);
            MostAtOnce = Math.Max(MostAtOnce, Interlocked.Increment(ref _atOnce));
            try
            {
                if (IsSlow)
                {
                    await _finished.Task.WaitAsync(stop);
                }

                _jobs.TryDequeue(out _);
                if (Fails == job.Id)
                {
                    Failed.Enqueue(job.Id);
                    throw new InvalidDataException("It cannot be read");
                }

                OnDone?.Invoke(job.Id);
                Done.Enqueue(job.Id);
                _changed.Writer.TryWrite(true);
            }
            catch (OperationCanceledException)
            {
                Now = null;
                Stopped.Enqueue(job.Id);
                _changed.Writer.TryWrite(true);
                if (LeavesHalf)
                {
                    throw new IOException("The disk is away");
                }

                throw;
            }
            finally
            {
                Interlocked.Decrement(ref _atOnce);
                Now = null;
            }
        }

        public override void CleanUp(Job job)
        {
            Cleaned.Enqueue($"{job.Id}: {string.Join(", ", job.WasThere)}");
            _changed.Writer.TryWrite(true);
            if (CannotCleanUp)
            {
                throw new IOException("The disk is away");
            }

            OnCleaned?.Invoke(job.Id);
        }

        public void Finish(string id)
        {
            Assert.Equal(id, Now);
            _finished.SetResult();
        }

        public void Ask(params string[] ids) => Array.ForEach(ids, _jobs.Enqueue);

        public async Task Until(Func<bool> isSo)
        {
            while (!isSo())
            {
                await _changed.Reader.ReadAsync(TestContext.Current.CancellationToken).AsTask().WaitAsync(StandingClock.AtMost, TestContext.Current.CancellationToken);
            }
        }
    }
}
