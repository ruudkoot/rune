(* Pki: Unified Public Key Infrastructure facade for lib/tls, lib/http, and
   general PKI tooling (docs/plans/lib/pki.md, M10).

   Implements: PKI *)
structure Pki :> PKI =
struct
  type tls_identity = {
    privateKey : PkiKey.private_key,
    chain : X509.certificate list
  }

  datatype pki_object =
      ObjCertificate of X509.certificate
    | ObjCsr of X509Csr.csr
    | ObjCrl of X509Crl.crl
    | ObjPublicKey of PkiKey.public_key
    | ObjPrivateKey of PkiKey.private_key

  val fail = PkiAsn1.fail

  fun verifyTlsServer {chain, hostName, trustStore, verifyTime, stapledOcsp, tlsSctList, ctLogs, requireCtScts, spkiPinsSha256} =
    case chain of
      [] => {valid = false, verifiedChain = [], validPolicies = [], ocspStatus = NONE, validScts = 0,
             errors = [{kind = PkiConfig.UntrustedRoot, depth = 0, message = "empty server certificate chain"}]}
    | leaf :: inters =>
        (let
           val hostId = PkiHost.parseHostId hostName
           val base = PkiVerify.defaultWebPkiOptions {trustStore = trustStore, verifyTime = verifyTime}
           val opts : PkiVerify.verify_options = {
             profile = PkiVerify.WebPkiProfile, verifyTime = verifyTime, trustStore = trustStore,
             intermediates = inters, requiredEku = SOME PkiOid.ekuServerAuth,
             host = SOME hostId, allowCommonNameFallback = false,
             minRsaBits = #minRsaBits base, allowSha1 = false,
             requireCtScts = requireCtScts, ctLogs = ctLogs,
             stapledOcsp = stapledOcsp, tlsSctList = tlsSctList, crls = [],
             revocationMode = PkiVerify.StapledOcspOnly, fetchCrl = NONE, fetchOcsp = NONE,
             spkiPinsSha256 = spkiPinsSha256, initialPolicySet = [PkiOid.anyPolicy],
             requireExplicitPolicy = false, inhibitPolicyMapping = false, inhibitAnyPolicy = false,
             limits = PkiConfig.defaultLimits
           }
         in PkiVerify.verify opts leaf end
         handle PkiConfig.PkiError {kind, message, ...} =>
           {valid = false, verifiedChain = [], validPolicies = [], ocspStatus = NONE, validScts = 0,
            errors = [{kind = kind, depth = 0, message = message}]})

  fun verifyTlsClient {chain, trustStore, verifyTime} =
    case chain of
      [] => {valid = false, verifiedChain = [], validPolicies = [], ocspStatus = NONE, validScts = 0,
             errors = [{kind = PkiConfig.UntrustedRoot, depth = 0, message = "empty client certificate chain"}]}
    | leaf :: inters =>
        let
          val base = PkiVerify.defaultWebPkiOptions {trustStore = trustStore, verifyTime = verifyTime}
          val opts : PkiVerify.verify_options = {
            profile = PkiVerify.WebPkiProfile, verifyTime = verifyTime, trustStore = trustStore,
            intermediates = inters, requiredEku = SOME PkiOid.ekuClientAuth,
            host = NONE, allowCommonNameFallback = false,
            minRsaBits = #minRsaBits base, allowSha1 = false,
            requireCtScts = 0, ctLogs = [], stapledOcsp = NONE, tlsSctList = NONE, crls = [],
            revocationMode = PkiVerify.NoRevocation, fetchCrl = NONE, fetchOcsp = NONE,
            spkiPinsSha256 = [], initialPolicySet = [PkiOid.anyPolicy],
            requireExplicitPolicy = false, inhibitPolicyMapping = false, inhibitAnyPolicy = false,
            limits = PkiConfig.defaultLimits
          }
        in PkiVerify.verify opts leaf end

  fun loadTlsIdentityPem {certChainPem, privateKeyPem, password} : tls_identity =
    let
      val chain = X509.parsePemBundle certChainPem
      val priv = PkiKey.parsePrivatePem {password = password, pem = privateKeyPem, limits = PkiConfig.defaultLimits}
    in
      case chain of
        [] => fail (PkiConfig.MalformedPem, "PKI-ID-EMPTY", "TLS certificate chain PEM contains no certificates")
      | leaf :: _ =>
          if PkiKey.equalPublic (#publicKey leaf, PkiKey.publicOf priv) then
            {privateKey = priv, chain = chain}
          else fail (PkiConfig.KeyMismatch, "PKI-ID-MISMATCH", "private key does not match leaf certificate public key")
    end

  fun loadTlsIdentityPkcs12 {p12Der, password} : tls_identity =
    let val b = PkiPkcs12.parse {password = password, der = p12Der, limits = PkiConfig.defaultLimits}
    in
      case (#privateKey b, #leafCert b) of
        (SOME pk, SOME leaf) =>
          if PkiKey.equalPublic (#publicKey leaf, PkiKey.publicOf pk) then
            {privateKey = pk, chain = leaf :: #caCerts b}
          else fail (PkiConfig.KeyMismatch, "PKI-ID-MISMATCH", "PKCS#12 private key does not match leaf certificate public key")
      | _ => fail (PkiConfig.MalformedDer, "PKI-ID-P12", "PKCS#12 bundle missing private key or leaf certificate")
    end

  fun inspectPem {pem, password} : pki_object =
    let
      val pemCfg = Asn1Config.withPemMode Asn1Config.PemLenient (PkiConfig.asn1ConfigFor (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits))
      val blk = Asn1.parsePemWith pemCfg pem
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedPem, "PKI-INSPECT", message)
    in
      case #label blk of
        "CERTIFICATE" => ObjCertificate (X509.parseDerWith (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits) (#bytes blk))
      | "X509 CERTIFICATE" => ObjCertificate (X509.parseDerWith (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits) (#bytes blk))
      | "TRUSTED CERTIFICATE" => ObjCertificate (X509.parseDerWith (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits) (#bytes blk))
      | "CERTIFICATE REQUEST" => ObjCsr (X509Csr.parseDer (#bytes blk))
      | "NEW CERTIFICATE REQUEST" => ObjCsr (X509Csr.parseDer (#bytes blk))
      | "X509 CRL" => ObjCrl (X509Crl.parseDer (#bytes blk))
      | "PUBLIC KEY" => ObjPublicKey (PkiKey.parseSpkiDer PkiConfig.defaultLimits (#bytes blk))
      | "RSA PUBLIC KEY" => ObjPublicKey (PkiKey.parsePublicPem PkiConfig.defaultLimits pem)
      | _ => ObjPrivateKey (PkiKey.parsePrivatePem {password = password, pem = pem, limits = PkiConfig.defaultLimits})
    end

  fun toPretty obj =
    case obj of
      ObjCertificate c => X509.toPretty c
    | ObjCsr c => Pretty.text ("PKCS#10 CSR: " ^ PkiName.toRfc4514 (#subject c) ^ " (PoP=" ^ Bool.toString (X509Csr.verifyPop c) ^ ")")
    | ObjCrl c => Pretty.text ("X.509 v" ^ Int.toString (#version c) ^ " CRL: issuer=" ^ PkiName.toRfc4514 (#issuer c) ^ " revoked=" ^ Int.toString (length (#revoked c)))
    | ObjPublicKey pk => Pretty.text ("Public Key (" ^ Int.toString (PkiKey.keyBits pk) ^ " bits, SPKI SHA-256=" ^ Hex.encode (PkiKey.spkiSha256 pk) ^ ")")
    | ObjPrivateKey sk => Pretty.text ("Private Key (" ^ Int.toString (PkiKey.keyBits (PkiKey.publicOf sk)) ^ " bits)")
end
