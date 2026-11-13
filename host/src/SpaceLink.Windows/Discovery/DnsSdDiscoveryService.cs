using System.ComponentModel;
using System.Runtime.InteropServices;
using SpaceLink.Core;
using SpaceLink.Protocol;

namespace SpaceLink.Windows.Discovery;

/// <summary>
/// Advertises the host over mDNS / DNS-SD using the Windows built-in responder
/// (dnsapi.dll <c>DnsServiceRegister</c>, Windows 10 1809 or newer).
/// </summary>
public sealed class DnsSdDiscoveryService : IDiscoveryService
{
    private const uint DnsQueryRequestVersion1 = 1;
    private const uint DnsRequestPending = 9506;
    private static readonly TimeSpan CallbackTimeout = TimeSpan.FromSeconds(10);

    // Kept in fields so the native side never calls a collected delegate.
    private readonly DnsServiceRegisterComplete _onRegistered;
    private readonly DnsServiceRegisterComplete _onDeregistered;
    private readonly TaskCompletionSource<uint> _registered = new(TaskCreationOptions.RunContinuationsAsynchronously);
    private readonly TaskCompletionSource<uint> _deregistered = new(TaskCreationOptions.RunContinuationsAsynchronously);

    private IntPtr _instance;
    private bool _isRegistered;

    public DnsSdDiscoveryService()
    {
        _onRegistered = (status, _, instance) => Complete(_registered, status, instance);
        _onDeregistered = (status, _, instance) => Complete(_deregistered, status, instance);
    }

    public async Task AdvertiseAsync(string hostName, int port, CancellationToken cancellationToken)
    {
        if (_instance != IntPtr.Zero)
        {
            throw new InvalidOperationException("Already advertising.");
        }

        var serviceName = $"{ToDnsLabel(hostName)}.{ProtocolInfo.MdnsServiceType}.local";
        var machineHost = $"{Environment.MachineName}.local";

        _instance = ConstructInstance(serviceName, machineHost, (ushort)port, new Dictionary<string, string>
        {
            ["v"] = ProtocolInfo.Version.ToString(System.Globalization.CultureInfo.InvariantCulture),
        });

        var request = CreateRequest(_onRegistered);
        var result = DnsServiceRegister(ref request, IntPtr.Zero);
        if (result != DnsRequestPending)
        {
            FreeInstance();
            throw new Win32Exception((int)result, $"DnsServiceRegister failed with error {result}.");
        }

        var status = await _registered.Task.WaitAsync(CallbackTimeout, cancellationToken).ConfigureAwait(false);
        if (status != 0)
        {
            FreeInstance();
            throw new Win32Exception((int)status, $"mDNS registration failed with error {status}.");
        }

        _isRegistered = true;
    }

    public async ValueTask DisposeAsync()
    {
        if (_instance == IntPtr.Zero)
        {
            return;
        }

        if (_isRegistered)
        {
            _isRegistered = false;
            var request = CreateRequest(_onDeregistered);
            if (DnsServiceDeRegister(ref request, IntPtr.Zero) == DnsRequestPending)
            {
                try
                {
                    await _deregistered.Task.WaitAsync(CallbackTimeout).ConfigureAwait(false);
                }
                catch (TimeoutException)
                {
                    // The OS drops the registration when the process exits anyway.
                }
            }
        }

        FreeInstance();
    }

    private DnsServiceRegisterRequest CreateRequest(DnsServiceRegisterComplete callback) => new()
    {
        Version = DnsQueryRequestVersion1,
        InterfaceIndex = 0, // all interfaces
        ServiceInstance = _instance,
        CompletionCallback = Marshal.GetFunctionPointerForDelegate(callback),
    };

    private void FreeInstance()
    {
        if (_instance != IntPtr.Zero)
        {
            DnsServiceFreeInstance(_instance);
            _instance = IntPtr.Zero;
        }
    }

    private static void Complete(TaskCompletionSource<uint> completion, uint status, IntPtr instance)
    {
        // The callback receives its own copy of the instance, which we must free.
        if (instance != IntPtr.Zero)
        {
            DnsServiceFreeInstance(instance);
        }

        completion.TrySetResult(status);
    }

    /// <summary>A DNS-SD instance name is one label: no dots, at most 63 bytes.</summary>
    private static string ToDnsLabel(string name)
    {
        var label = name.Replace('.', '-').Trim();
        if (label.Length == 0)
        {
            label = "SpaceLink";
        }

        while (System.Text.Encoding.UTF8.GetByteCount(label) > 63)
        {
            label = label[..^1];
        }

        return label;
    }

    private static IntPtr ConstructInstance(string serviceName, string hostName, ushort port, Dictionary<string, string> properties)
    {
        var count = properties.Count;
        var keys = Marshal.AllocHGlobal(IntPtr.Size * count);
        var values = Marshal.AllocHGlobal(IntPtr.Size * count);
        var strings = new List<IntPtr>(count * 2);
        try
        {
            var i = 0;
            foreach (var (key, value) in properties)
            {
                var keyPtr = Marshal.StringToHGlobalUni(key);
                var valuePtr = Marshal.StringToHGlobalUni(value);
                strings.Add(keyPtr);
                strings.Add(valuePtr);
                Marshal.WriteIntPtr(keys, i * IntPtr.Size, keyPtr);
                Marshal.WriteIntPtr(values, i * IntPtr.Size, valuePtr);
                i++;
            }

            // The instance copies every string, so ours can be freed afterwards.
            var instance = DnsServiceConstructInstance(serviceName, hostName, IntPtr.Zero, IntPtr.Zero, port, 0, 0, (uint)count, keys, values);
            if (instance == IntPtr.Zero)
            {
                throw new InvalidOperationException("DnsServiceConstructInstance returned null.");
            }

            return instance;
        }
        finally
        {
            strings.ForEach(Marshal.FreeHGlobal);
            Marshal.FreeHGlobal(keys);
            Marshal.FreeHGlobal(values);
        }
    }

    [UnmanagedFunctionPointer(CallingConvention.Winapi)]
    private delegate void DnsServiceRegisterComplete(uint status, IntPtr queryContext, IntPtr instance);

    [StructLayout(LayoutKind.Sequential)]
    private struct DnsServiceRegisterRequest
    {
        public uint Version;
        public uint InterfaceIndex;
        public IntPtr ServiceInstance;
        public IntPtr CompletionCallback;
        public IntPtr QueryContext;
        public IntPtr Credentials;
        public int UnicastEnabled;
    }

    [DllImport("dnsapi.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    private static extern IntPtr DnsServiceConstructInstance(
        string serviceName,
        string hostName,
        IntPtr ip4,
        IntPtr ip6,
        ushort port,
        ushort priority,
        ushort weight,
        uint propertiesCount,
        IntPtr keys,
        IntPtr values);

    [DllImport("dnsapi.dll", ExactSpelling = true)]
    private static extern void DnsServiceFreeInstance(IntPtr instance);

    [DllImport("dnsapi.dll", ExactSpelling = true)]
    private static extern uint DnsServiceRegister(ref DnsServiceRegisterRequest request, IntPtr cancel);

    [DllImport("dnsapi.dll", ExactSpelling = true)]
    private static extern uint DnsServiceDeRegister(ref DnsServiceRegisterRequest request, IntPtr cancel);
}
