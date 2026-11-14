using SpaceLink.Core.Security;
using SpaceLink.Core.Session;

namespace SpaceLink.Core.Tests;

public sealed class TrustStoreTests : IDisposable
{
    private readonly string _directory = Path.Combine(Path.GetTempPath(), "spacelink-tests", Guid.NewGuid().ToString("N"));

    private string StorePath => Path.Combine(_directory, "trust.json");

    [Fact]
    public void NewStore_CreatesFile_WithStableHostId()
    {
        var first = new JsonFileTrustStore(StorePath);
        var second = new JsonFileTrustStore(StorePath);

        Assert.True(File.Exists(StorePath));
        Assert.Equal(32, first.HostId.Length);
        Assert.Equal(first.HostId, second.HostId);
    }

    [Fact]
    public void PairedClient_VerifiesAfterReload_AndFileHoldsNoToken()
    {
        var token = new JsonFileTrustStore(StorePath).Pair("client-1", "Pixel 8", "android");

        var reloaded = new JsonFileTrustStore(StorePath);

        Assert.True(reloaded.Verify("client-1", token));
        Assert.False(reloaded.Verify("client-1", token + "x"));
        Assert.False(reloaded.Verify("client-2", token));
        Assert.False(reloaded.Verify("client-1", ""));
        Assert.DoesNotContain(token, File.ReadAllText(StorePath));
    }

    [Fact]
    public void PairingAgain_ReplacesTheOldToken()
    {
        var store = new JsonFileTrustStore(StorePath);
        var old = store.Pair("client-1", "Pixel 8", "android");

        var renewed = store.Pair("client-1", "Pixel 8", "android");

        Assert.False(store.Verify("client-1", old));
        Assert.True(store.Verify("client-1", renewed));
        Assert.Single(store.Clients);
    }

    [Fact]
    public void AllowInput_DefaultsToOn_IsSaved_AndRaisesChanged()
    {
        var store = new JsonFileTrustStore(StorePath);
        store.Pair("client-1", "Pixel 8", "android");
        Assert.True(store.Clients.Single().AllowInput);
        var changes = 0;
        store.Changed += () => changes++;

        Assert.True(store.SetAllowInput("client-1", false));
        Assert.False(store.SetAllowInput("unknown", false));

        Assert.Equal(1, changes);
        Assert.False(new JsonFileTrustStore(StorePath).Clients.Single().AllowInput);
    }

    [Fact]
    public void StoreWrittenBeforeInputPermissions_LoadsWithInputAllowed()
    {
        Directory.CreateDirectory(Path.GetDirectoryName(StorePath)!);
        File.WriteAllText(StorePath, """
            {"HostId":"abc","Clients":[{"ClientId":"c","Name":"n","Platform":"android","TokenHash":"00","PairedAt":"2026-01-01T00:00:00+00:00","LastSeen":"2026-01-01T00:00:00+00:00"}]}
            """);

        Assert.True(new JsonFileTrustStore(StorePath).Clients.Single().AllowInput);
    }

    [Fact]
    public void Forget_RemovesClient_AndPersists()
    {
        var store = new JsonFileTrustStore(StorePath);
        var token = store.Pair("client-1", "Pixel 8", "android");

        Assert.True(store.Forget("client-1"));
        Assert.False(store.Forget("client-1"));

        Assert.False(new JsonFileTrustStore(StorePath).Verify("client-1", token));
    }

    [Fact]
    public void Touch_UpdatesNameAndLastSeen()
    {
        var store = new JsonFileTrustStore(StorePath);
        store.Pair("client-1", "Old name", "android");
        var before = store.Clients[0].LastSeen;

        store.Touch("client-1", "New name", "android");

        Assert.Equal("New name", store.Clients[0].Name);
        Assert.True(store.Clients[0].LastSeen >= before);
    }

    [Fact]
    public void UnreadableFile_StartsOver()
    {
        Directory.CreateDirectory(_directory);
        File.WriteAllText(StorePath, "{ not json");

        var store = new JsonFileTrustStore(StorePath);

        Assert.Empty(store.Clients);
        Assert.Equal(32, store.HostId.Length);
    }

    [Fact]
    public void Pin_IsSixDigits_AndRotates()
    {
        using var pairing = new PairingCoordinator(TimeSpan.FromMinutes(5), TimeSpan.FromMinutes(1));
        var pin = pairing.CurrentPin;

        Assert.Matches("^[0-9]{6}$", pin);
        Assert.True(pairing.Check(pin));
        Assert.False(pairing.Check("12345"));

        pairing.Consumed();
        Assert.False(pairing.Check(pin) && pairing.CurrentPin == pin);
        Assert.False(pairing.IsLockedOut);

        pairing.LockOut();
        Assert.True(pairing.IsLockedOut);
    }

    public void Dispose()
    {
        try
        {
            Directory.Delete(_directory, recursive: true);
        }
        catch (DirectoryNotFoundException)
        {
            // Nothing was written.
        }
    }
}
