using Org.BouncyCastle.Security;
using Org.BouncyCastle.Tls;
using Org.BouncyCastle.Tls.Crypto;
using Org.BouncyCastle.Tls.Crypto.Impl.BC;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;

namespace SoftDeck.Windows.Core;

internal sealed class AgentTls : DefaultTlsServer
{
    private readonly BcTlsCrypto _crypto;
    private readonly LanIdentityBundle _identity;
    private readonly string _alpn;
    private readonly string _label;
    internal byte[]? Exporter { get; private set; }

    internal AgentTls(LanIdentityBundle identity, string alpn, string label)
        : this(new BcTlsCrypto(new SecureRandom()), identity, alpn, label) { }

    private AgentTls(BcTlsCrypto crypto, LanIdentityBundle identity, string alpn, string label) : base(crypto)
    {
        _crypto = crypto;
        _identity = identity;
        _alpn = alpn;
        _label = label;
    }

    protected override ProtocolVersion[] GetSupportedVersions() => [ProtocolVersion.TLSv13];

    protected override IList<ProtocolName> GetProtocolNames() => [ProtocolName.AsUtf8Encoding(_alpn)];

    public override TlsCredentials GetCredentials()
    {
        var key = PrivateKeyFactory.CreateKey(_identity.CertificateKey);
        var leaf = _crypto.CreateCertificate(_identity.Certificate);
        var chain = new Certificate(Array.Empty<byte>(), [new CertificateEntry(leaf, null)]);
        return new BcDefaultTlsCredentialedSigner(new TlsCryptoParameters(m_context), _crypto, key, chain,
            SignatureAndHashAlgorithm.GetInstance(Org.BouncyCastle.Tls.HashAlgorithm.sha256, SignatureAlgorithm.ecdsa));
    }

    public override void NotifyHandshakeComplete()
    {
        base.NotifyHandshakeComplete();
        var parameters = m_context.SecurityParameters;
        if (parameters.NegotiatedVersion != ProtocolVersion.TLSv13 ||
            parameters.ApplicationProtocol?.GetUtf8Decoding() != _alpn)
            throw new TlsFatalAlert(AlertDescription.no_application_protocol);
        Exporter = m_context.ExportKeyingMaterial(_label, null, 32);
    }
}

public sealed record LanIdentityBundle(Guid Id, byte[] SigningKey, byte[] Certificate, byte[] CertificateKey)
{
    public static LanIdentityBundle Create()
    {
        using var signing = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        using var tls = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        var certificateRequest = new System.Security.Cryptography.X509Certificates.CertificateRequest("CN=SoftDeck Windows Agent", tls, HashAlgorithmName.SHA256);
        using var certificate = certificateRequest.CreateSelfSigned(DateTimeOffset.UtcNow.AddMinutes(-15),
            DateTimeOffset.UtcNow.AddYears(2));
        return new(Guid.NewGuid(), signing.ExportPkcs8PrivateKey(), certificate.RawData, tls.ExportPkcs8PrivateKey());
    }
}
