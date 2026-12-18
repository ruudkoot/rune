(* RFC 2986 PKCS#10 Certificate Signing Requests (CSRs) for TLS / ACME
   automation: DER/PEM parsing, Proof-of-Possession self-signature verification,
   `extensionRequest` extraction, and CSR creation.

   Area: Cryptography and digests *)
signature X509_CSR =
sig
  (* A parsed or constructed PKCS#10 Certificate Signing Request. *)
  type csr = {
    version : int,
    subject : PkiName.name,
    publicKey : PkiKey.public_key,
    requestedExtensions : X509Ext.extension list,
    signatureAlgorithm : PkiAlg.sig_alg,
    signatureBytes : Word8Vector.vector,
    rawDer : Word8Vector.vector,
    criDer : Word8Vector.vector
  }

  (* `parseDerWith (policy, limits) der` parses a DER PKCS#10 CSR retaining exact `criDer`. *)
  val parseDerWith : PkiConfig.parse_policy * PkiConfig.limits -> Word8Vector.vector -> csr

  (* `parseDer der` parses a strict DER PKCS#10 CSR. *)
  val parseDer : Word8Vector.vector -> csr

  (* `parsePem pem` parses a `"CERTIFICATE REQUEST"` (or `"NEW CERTIFICATE REQUEST"`) PEM block. *)
  val parsePem : string -> csr

  (* `encodePem c` emits a canonical RFC 7468 `"CERTIFICATE REQUEST"` PEM block. *)
  val encodePem : csr -> string

  (* `verifyPop c` verifies the CSR Proof-of-Possession signature over verbatim `#criDer c` using `#publicKey c`. *)
  val verifyPop : csr -> bool

  (* `create rng spec` generates and signs a new RFC 2986 PKCS#10 CSR (including optional SANs and extensions via `pkcs-9-at-extensionRequest`). *)
  val create : CryptoRandom.source -> {
    subject : PkiName.name,
    key : PkiKey.private_key,
    sigAlg : PkiAlg.sig_alg,
    sans : PkiName.general_name list,
    extensions : X509Ext.extension list
  } -> csr
end
