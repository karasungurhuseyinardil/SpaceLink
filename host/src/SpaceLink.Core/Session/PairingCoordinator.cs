using System.Globalization;
using System.Security.Cryptography;

namespace SpaceLink.Core.Session;

/// <summary>A client waiting to be paired, or a paired client waiting for approval to connect.</summary>
/// <param name="IsKnownDevice">Already paired; asks only to connect this time.</param>
public sealed record PendingPairing(
    Guid Id,
    string ClientName,
    string Platform,
    string RemoteEndpoint,
    int ScreenWidth,
    int ScreenHeight,
    DateTimeOffset RequestedAt,
    bool IsKnownDevice = false);

/// <summary>How a pairing request ended, as decided by the host user.</summary>
public enum PairingDecision
{
    Approved,
    Rejected,
}

/// <summary>
/// Holds the host's current pairing PIN and the clients waiting to pair.
/// The PIN changes on a timer, after every successful pairing, and after a
/// client uses up its attempts; while locked out, no pairing is possible.
/// </summary>
public sealed class PairingCoordinator : IDisposable
{
    private readonly Lock _gate = new();
    private readonly Dictionary<Guid, (PendingPairing Info, TaskCompletionSource<PairingDecision> Decision)> _pending = [];
    private readonly TimeProvider _time;
    private readonly ITimer _rotation;
    private DateTimeOffset _lockedUntil = DateTimeOffset.MinValue;

    public PairingCoordinator(TimeSpan pinLifetime, TimeSpan lockout, TimeProvider? time = null)
    {
        PinLifetime = pinLifetime;
        Lockout = lockout;
        _time = time ?? TimeProvider.System;
        CurrentPin = NewPin();
        PinExpiresAt = _time.GetLocalNow() + pinLifetime;
        _rotation = _time.CreateTimer(_ => RotatePin(), null, pinLifetime, pinLifetime);
    }

    /// <summary>Raised after the PIN changed.</summary>
    public event Action? PinChanged;

    /// <summary>Raised after a request was added or removed.</summary>
    public event Action? PendingChanged;

    public TimeSpan PinLifetime { get; }

    public TimeSpan Lockout { get; }

    public string CurrentPin { get; private set; }

    public DateTimeOffset PinExpiresAt { get; private set; }

    public bool IsLockedOut => _time.GetLocalNow() < _lockedUntil;

    public IReadOnlyList<PendingPairing> Pending
    {
        get
        {
            lock (_gate)
            {
                return _pending.Values.Select(p => p.Info).OrderBy(p => p.RequestedAt).ToArray();
            }
        }
    }

    /// <summary>Registers a waiting client. Its decision task completes when the host user acts.</summary>
    public (Guid Id, Task<PairingDecision> Decision) Add(string clientName, string platform, string endpoint, int width, int height, bool knownDevice = false)
    {
        var info = new PendingPairing(Guid.NewGuid(), clientName, platform, endpoint, width, height, _time.GetLocalNow(), knownDevice);
        var decision = new TaskCompletionSource<PairingDecision>(TaskCreationOptions.RunContinuationsAsynchronously);
        lock (_gate)
        {
            _pending[info.Id] = (info, decision);
        }

        PendingChanged?.Invoke();
        return (info.Id, decision.Task);
    }

    /// <summary>Removes a request (paired, rejected, or disconnected).</summary>
    public void Remove(Guid id)
    {
        bool removed;
        lock (_gate)
        {
            removed = _pending.Remove(id);
        }

        if (removed)
        {
            PendingChanged?.Invoke();
        }
    }

    public bool Approve(Guid id) => Decide(id, PairingDecision.Approved);

    public bool Reject(Guid id) => Decide(id, PairingDecision.Rejected);

    /// <summary>True when <paramref name="pin"/> is the current PIN. Compared in constant time.</summary>
    public bool Check(string pin)
    {
        string current;
        lock (_gate)
        {
            current = CurrentPin;
        }

        return pin.Length == current.Length &&
            CryptographicOperations.FixedTimeEquals(
                System.Text.Encoding.ASCII.GetBytes(pin),
                System.Text.Encoding.ASCII.GetBytes(current));
    }

    /// <summary>A PIN was used up (paired with it): issue a new one.</summary>
    public void Consumed() => RotatePin();

    /// <summary>A client used up its attempts: new PIN and no pairing for <see cref="Lockout"/>.</summary>
    public void LockOut()
    {
        lock (_gate)
        {
            _lockedUntil = _time.GetLocalNow() + Lockout;
        }

        RotatePin();
    }

    public void Dispose() => _rotation.Dispose();

    private bool Decide(Guid id, PairingDecision decision)
    {
        TaskCompletionSource<PairingDecision>? source;
        lock (_gate)
        {
            source = _pending.TryGetValue(id, out var entry) ? entry.Decision : null;
        }

        return source?.TrySetResult(decision) ?? false;
    }

    private void RotatePin()
    {
        lock (_gate)
        {
            CurrentPin = NewPin();
            PinExpiresAt = _time.GetLocalNow() + PinLifetime;
            _rotation?.Change(PinLifetime, PinLifetime);
        }

        PinChanged?.Invoke();
    }

    private static string NewPin() =>
        RandomNumberGenerator.GetInt32(0, 1_000_000).ToString("D6", CultureInfo.InvariantCulture);
}
