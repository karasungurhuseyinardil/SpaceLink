using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;

namespace SpaceLink.Core.Security;

/// <summary>
/// The host's TLS identity: a self-signed ECDSA P-256 certificate. Clients do
/// not check it against a certificate authority; they pin its fingerprint
/// (see docs/PROTOCOL.md "Security").
/// </summary>
public static class TlsCertificates
{
    public static readonly TimeSpan Lifetime = TimeSpan.FromDays(3650);

    /// <summary>Subject name of the certificate for one host.</summary>
    public static string SubjectFor(string hostId) => $"CN=SpaceLink Host {hostId}";

    /// <summary>
    /// A new certificate with its private key, usable by SslStream on every
    /// platform (keys created in memory are not; this round-trips through PKCS#12).
    /// </summary>
    public static X509Certificate2 CreateSelfSigned(string hostId, X509KeyStorageFlags flags = X509KeyStorageFlags.DefaultKeySet)
    {
        using var key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        var request = new CertificateRequest(SubjectFor(hostId), key, HashAlgorithmName.SHA256);
        request.CertificateExtensions.Add(new X509BasicConstraintsExtension(false, false, 0, true));
        request.CertificateExtensions.Add(new X509KeyUsageExtension(X509KeyUsageFlags.DigitalSignature, true));
        request.CertificateExtensions.Add(new X509EnhancedKeyUsageExtension([new Oid("1.3.6.1.5.5.7.3.1")], false)); // server auth
        var now = DateTimeOffset.UtcNow;
        using var created = request.CreateSelfSigned(now.AddDays(-1), now + Lifetime);
        return X509CertificateLoader.LoadPkcs12(created.Export(X509ContentType.Pkcs12), password: null, flags);
    }

    /// <summary>SHA-256 of the certificate's DER encoding, lowercase hex: what clients pin.</summary>
    public static string Fingerprint(X509Certificate2 certificate) => Convert.ToHexStringLower(SHA256.HashData(certificate.RawData));

    /// <summary>The fingerprint in groups of four, upper case, for people to compare.</summary>
    public static string FormatForPeople(string fingerprint) =>
        string.Join(' ', Enumerable.Range(0, fingerprint.Length / 4).Select(i => fingerprint.Substring(i * 4, 4).ToUpperInvariant()));
}
