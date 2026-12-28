namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>Hands on everything that is written into it, and says each time how much that was. Until something comes, somebody waits for it.</summary>
internal sealed class Outflow : Stream
{
    private readonly Stream _to;
    private readonly Waits _waits;
    private readonly Action<int> _onFlow;
    private bool _isWaitedFor;

    public Outflow(Stream to, Waits waits, Action<int> onFlow)
    {
        (_to, _waits, _onFlow) = (to, waits, onFlow);
        Begin();
    }

    public override bool CanRead => false;

    public override bool CanSeek => false;

    public override bool CanWrite => true;

    public override long Length => throw new NotSupportedException();

    public override long Position
    {
        get => throw new NotSupportedException();
        set => throw new NotSupportedException();
    }

    public override void Write(byte[] buffer, int offset, int count) => Write(buffer.AsSpan(offset, count));

    public override void Write(ReadOnlySpan<byte> buffer)
    {
        End();
        _to.Write(buffer);
        Begin();
        _onFlow(buffer.Length);
    }

    public override Task WriteAsync(byte[] buffer, int offset, int count, CancellationToken cancellationToken) =>
        WriteAsync(buffer.AsMemory(offset, count), cancellationToken).AsTask();

    public override async ValueTask WriteAsync(ReadOnlyMemory<byte> buffer, CancellationToken cancellationToken = default)
    {
        End();
        await _to.WriteAsync(buffer, cancellationToken);
        Begin();
        _onFlow(buffer.Length);
    }

    public override void Flush() => _to.Flush();

    public override Task FlushAsync(CancellationToken cancellationToken) => _to.FlushAsync(cancellationToken);

    public override int Read(byte[] buffer, int offset, int count) => throw new NotSupportedException();

    public override long Seek(long offset, SeekOrigin origin) => throw new NotSupportedException();

    public override void SetLength(long value) => throw new NotSupportedException();

    /// <summary>Nobody waits for it any more, because there is something or because that was all.</summary>
    public void End()
    {
        if (_isWaitedFor)
        {
            _isWaitedFor = false;
            _waits.End();
        }
    }

    private void Begin()
    {
        _isWaitedFor = true;
        _waits.Begin();
    }
}
