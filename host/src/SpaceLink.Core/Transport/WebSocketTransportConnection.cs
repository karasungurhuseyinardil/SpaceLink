using System.Net.Sockets;
using System.Net.WebSockets;
using System.Runtime.CompilerServices;
using SpaceLink.Protocol;

namespace SpaceLink.Core.Transport;

/// <summary>One WebSocket connection carrying SpaceLink messages as binary frames.</summary>
internal sealed class WebSocketTransportConnection(WebSocket webSocket, TcpClient client, string remoteEndpoint) : ITransportConnection
{
    private static readonly TimeSpan CloseTimeout = TimeSpan.FromSeconds(1);
    private readonly SemaphoreSlim _sendLock = new(1, 1);
    private int _disposed;

    public string RemoteEndpoint { get; } = remoteEndpoint;

    public async ValueTask SendAsync(MessageType type, ReadOnlyMemory<byte> payload, CancellationToken cancellationToken)
    {
        var frame = MessageCodec.EncodeFrame(type, payload.Span);

        // WebSocket allows only one send at a time.
        await _sendLock.WaitAsync(cancellationToken).ConfigureAwait(false);
        try
        {
            await webSocket.SendAsync(frame, WebSocketMessageType.Binary, endOfMessage: true, cancellationToken).ConfigureAwait(false);
        }
        finally
        {
            _sendLock.Release();
        }
    }

    public async IAsyncEnumerable<(MessageType Type, ReadOnlyMemory<byte> Payload)> ReceiveAsync([EnumeratorCancellation] CancellationToken cancellationToken)
    {
        var chunk = new byte[64 * 1024];
        using var message = new MemoryStream();

        while (true)
        {
            message.SetLength(0);
            ValueWebSocketReceiveResult result;
            do
            {
                try
                {
                    result = await webSocket.ReceiveAsync(chunk.AsMemory(), cancellationToken).ConfigureAwait(false);
                }
                catch (Exception e) when (e is WebSocketException or IOException or ObjectDisposedException)
                {
                    // Peer vanished without a close frame.
                    yield break;
                }

                if (result.MessageType == WebSocketMessageType.Close)
                {
                    yield break;
                }

                if (result.MessageType == WebSocketMessageType.Text)
                {
                    throw new ProtocolException("Text WebSocket frames are not part of the protocol.");
                }

                if (message.Length + result.Count > MessageCodec.MaxMessageSize)
                {
                    throw new ProtocolException($"Message exceeds the {MessageCodec.MaxMessageSize} byte limit.");
                }

                message.Write(chunk, 0, result.Count);
            }
            while (!result.EndOfMessage);

            yield return MessageCodec.DecodeFrame(message.ToArray());
        }
    }

    public async ValueTask DisposeAsync()
    {
        if (Interlocked.Exchange(ref _disposed, 1) != 0)
        {
            return;
        }

        try
        {
            if (webSocket.State is WebSocketState.Open or WebSocketState.CloseReceived)
            {
                using var timeout = new CancellationTokenSource(CloseTimeout);
                await webSocket.CloseOutputAsync(WebSocketCloseStatus.NormalClosure, null, timeout.Token).ConfigureAwait(false);
            }
        }
        catch (Exception e) when (e is WebSocketException or IOException or OperationCanceledException or ObjectDisposedException)
        {
            // Best effort: the socket is being torn down either way.
        }

        webSocket.Dispose();
        client.Dispose();
        _sendLock.Dispose();
    }
}
