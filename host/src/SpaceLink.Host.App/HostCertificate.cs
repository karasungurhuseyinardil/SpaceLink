using System.Security.Cryptography.X509Certificates;
using SpaceLink.Core.Security;

namespace SpaceLink.Host.App;

/// <summary>
/// The host's TLS certificate, kept in the current user's Windows certificate
/// store ("Personal"). Windows protects the private key with the user's
/// account; it is created once and reused, so paired clients keep trusting it.
/// </summary>
internal static class HostCertificate
{
    /// <summary>Renewed this long before it expires (clients then pair again).</summary>
    private static readonly TimeSpan RenewBefore = TimeSpan.FromDays(30);

    public static X509Certificate2 LoadOrCreate(string hostId)
    {
        using var store = new X509Store(StoreName.My, StoreLocation.CurrentUser);
        store.Open(OpenFlags.ReadWrite);
        var subject = TlsCertificates.SubjectFor(hostId);
        var existing = store.Certificates
            .Where(c => c.Subject == subject && c.HasPrivateKey && c.NotAfter - DateTime.Now > RenewBefore)
            .OrderByDescending(c => c.NotAfter)
            .FirstOrDefault();
        if (existing is not null)
        {
            return existing;
        }

        // Persisted to the user's key store; not exportable from there.
        var created = TlsCertificates.CreateSelfSigned(hostId, X509KeyStorageFlags.PersistKeySet | X509KeyStorageFlags.UserKeySet);
        created.FriendlyName = "SpaceLink Host";
        store.Add(created);
        return created;
    }
}
