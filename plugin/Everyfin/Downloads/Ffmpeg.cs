using System.ComponentModel;
using System.Diagnostics;
using MediaBrowser.Controller.MediaEncoding;

namespace Jellyfin.Plugin.Everyfin.Downloads;

/// <summary>Runs the ffmpeg of Jellyfin behind everything else, and ends it as soon as it is told to or does nothing any more.</summary>
public sealed class Ffmpeg(IMediaEncoder encoder, TimeProvider clock)
{
    /// <summary>So much of its log is in that of the server when it has failed.</summary>
    private const int LastLines = 5;

    /// <summary>It ends with 0 when a disk gives it no more of a film, and when one has no more room. Only its log tells.</summary>
    private static readonly string[] Failures = ["Error during demuxing", "Error writing", "Error muxing", "No space left on device", "Input/output error", "Conversion failed!"];

    /// <summary>One that writes nothing for so long hangs. It writes a piece at a time, so one that is so slow would take five days for a film.</summary>
    internal static readonly TimeSpan TimeToWrite = TimeSpan.FromHours(1);

    /// <summary>One that waits for a disk cannot even be killed.</summary>
    private static readonly TimeSpan TimeToEnd = TimeSpan.FromSeconds(2);

    /// <summary>Does what the line says in this folder.</summary>
    public Task Run(string line, string folder, CancellationToken stop) => WhileItWrites(folder, stop => Encode(line, folder, stop), stop);

    /// <summary>What its other half finds out.</summary>
    public async Task<string> Ask(string line, string folder, CancellationToken stop)
    {
        var said = "";
        await WhileItWrites(folder, async stop => said = await Probe(line, folder, stop), stop);
        return said;
    }

    /// <summary>Ends what hangs, such as with graphics or a disk that do not answer. Everything else that takes long would wait for it.</summary>
    private async Task WhileItWrites(string folder, Func<CancellationToken, Task> run, CancellationToken stop)
    {
        using var enough = CancellationTokenSource.CreateLinkedTokenSource(stop);
        var last = GetLastTime(folder);
        var running = run(enough.Token);
        try
        {
            while (await Task.WhenAny(running, Task.Delay(TimeToWrite, clock, enough.Token)) != running && !stop.IsCancellationRequested)
            {
                var time = GetLastTime(folder);
                if (time == last)
                {
                    throw new TimeoutException($"ffmpeg has written nothing for {TimeToWrite.TotalMinutes} minutes");
                }

                last = time;
            }
        }
        finally
        {
            await enough.CancelAsync();
            await Task.WhenAny(running);
        }

        await running;
    }

    private static DateTime GetLastTime(string folder) => Directory.EnumerateFiles(folder).Select(File.GetLastWriteTimeUtc).DefaultIfEmpty().Max();

    private async Task Encode(string line, string folder, CancellationToken stop)
    {
        using var process = Start(new(encoder.EncoderPath, line) { WorkingDirectory = folder, RedirectStandardError = true });
        var (last, hasFailed) = (new Queue<string>(), false);
        try
        {
            while (await process.StandardError.ReadLineAsync(stop) is { } said)
            {
                hasFailed |= Failures.Any(failure => said.Contains(failure, StringComparison.Ordinal));
                last.Enqueue(said);
                if (last.Count > LastLines)
                {
                    last.Dequeue();
                }
            }

            await process.WaitForExitAsync(stop);
        }
        finally
        {
            await End(process);
        }

        if (hasFailed || process.ExitCode != 0)
        {
            throw new InvalidDataException($"ffmpeg has failed ({process.ExitCode}): {string.Join(' ', last)}");
        }
    }

    private async Task<string> Probe(string line, string folder, CancellationToken stop)
    {
        using var process = Start(new(encoder.ProbePath, line) { WorkingDirectory = folder, RedirectStandardOutput = true });
        try
        {
            var said = await process.StandardOutput.ReadToEndAsync(stop);
            await process.WaitForExitAsync(stop);
            return said;
        }
        finally
        {
            await End(process);
        }
    }

    private static Process Start(ProcessStartInfo how)
    {
        var process = Process.Start(how)!;
        try
        {
            process.PriorityClass = ProcessPriorityClass.Idle;
        }
        catch (Exception e) when (e is Win32Exception or InvalidOperationException)
        {
            // It is over already.
        }

        return process;
    }

    /// <summary>Some servers have a script around their ffmpeg, so whatever it has started ends as well.</summary>
    private static async Task End(Process process)
    {
        if (process.HasExited)
        {
            return;
        }

        try
        {
            process.Kill(entireProcessTree: true);
        }
        catch (Exception e) when (e is AggregateException or InvalidOperationException or Win32Exception)
        {
            // It ends by itself at this moment, or cannot be ended.
        }

        await Task.WhenAny(process.WaitForExitAsync(CancellationToken.None), Task.Delay(TimeToEnd));
    }
}
