(* Declarative RFC 5280 / CA/B Forum WebPKI X.509 v3 certificate builder and
   mini-CA supporting Root CAs, Intermediate CAs, TLS Server & mTLS Client
   certificates, OCSP Responders, and PKCS#10 CSR signing.

   Area: Cryptography and digests *)
signature X509_BUILDER =
sig
  (* Full specification for issuing an X.509 v3 certificate. *)
  type cert_spec = {
    serialNumber : IntInf.int option,
    issuer : PkiName.name,
    issuerKey : PkiKey.private_key,
    issuerCert : X509.certificate option,
    subject : PkiName.name,
    subjectPublicKey : PkiKey.public_key,
    sigAlg : PkiAlg.sig_alg,
    notBefore : DateTime.instant,
    notAfter : DateTime.instant,
    extensions : X509Ext.extension list
  }

  (* `issue rng spec` builds and signs a canonical DER X.509 v3 certificate (auto-generating a 128-bit serial and SKI/AKI when omitted). *)
  val issue : CryptoRandom.source -> cert_spec -> X509.certificate

  (* `issueRootCa rng spec` issues a self-signed WebPKI/RFC 5280 v3 Root CA (`cA = true`, `keyCertSign`, `cRLSign`, `SKI`). *)
  val issueRootCa : CryptoRandom.source -> {
    subject : PkiName.name,
    key : PkiKey.private_key,
    sigAlg : PkiAlg.sig_alg,
    notBefore : DateTime.instant,
    notAfter : DateTime.instant,
    pathLenConstraint : int option,
    extraExtensions : X509Ext.extension list
  } -> X509.certificate

  (* `issueIntermediateCa rng spec` issues a v3 Intermediate CA signed by `issuerCert`/`issuerKey`. *)
  val issueIntermediateCa : CryptoRandom.source -> {
    issuerCert : X509.certificate,
    issuerKey : PkiKey.private_key,
    subject : PkiName.name,
    subjectPublicKey : PkiKey.public_key,
    sigAlg : PkiAlg.sig_alg,
    notBefore : DateTime.instant,
    notAfter : DateTime.instant,
    pathLenConstraint : int option,
    nameConstraints : X509Ext.name_constraints option,
    extraExtensions : X509Ext.extension list
  } -> X509.certificate

  (* `issueTlsServer rng spec` issues a WebPKI-compliant TLS server certificate (`serverAuth`, `digitalSignature`, SAN DNS/IP entries, `SKI`/`AKI`). *)
  val issueTlsServer : CryptoRandom.source -> {
    issuerCert : X509.certificate,
    issuerKey : PkiKey.private_key,
    subject : PkiName.name,
    subjectPublicKey : PkiKey.public_key,
    sigAlg : PkiAlg.sig_alg,
    notBefore : DateTime.instant,
    notAfter : DateTime.instant,
    dnsNames : string list,
    ipAddresses : Word8Vector.vector list,
    extraExtensions : X509Ext.extension list
  } -> X509.certificate

  (* `issueTlsClient rng spec` issues an mTLS client authentication certificate (`clientAuth`, `digitalSignature`, `SKI`/`AKI`). *)
  val issueTlsClient : CryptoRandom.source -> {
    issuerCert : X509.certificate,
    issuerKey : PkiKey.private_key,
    subject : PkiName.name,
    subjectPublicKey : PkiKey.public_key,
    sigAlg : PkiAlg.sig_alg,
    notBefore : DateTime.instant,
    notAfter : DateTime.instant,
    sans : PkiName.general_name list,
    extraExtensions : X509Ext.extension list
  } -> X509.certificate

  (* `issueFromCsr rng spec` verifies `csr`'s Proof-of-Possession signature and issues a signed X.509 v3 certificate from its subject and extensions. *)
  val issueFromCsr : CryptoRandom.source -> {
    csr : X509Csr.csr,
    issuerCert : X509.certificate,
    issuerKey : PkiKey.private_key,
    sigAlg : PkiAlg.sig_alg,
    notBefore : DateTime.instant,
    notAfter : DateTime.instant,
    extraExtensions : X509Ext.extension list
  } -> X509.certificate
end
