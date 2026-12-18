(* RFC 5652 Cryptographic Message Syntax (CMS / PKCS#7): attached and detached
   `SignedData` signing and verification (with canonical DER `signedAttrs`),
   certs-only `.p7b` bundles, and `EnvelopedData` (RSA-OAEP/PKCS1v15 + AES).

   Area: Cryptography and digests *)
signature PKI_CMS =
sig
  (* Verification result for one `SignedData` structure. *)
  type signed_data_info = {
    contentType : Asn1Oid.oid,
    content : Word8Vector.vector option,
    certificates : X509.certificate list,
    signerCert : X509.certificate option,
    signingTime : DateTime.instant option,
    signatureValid : bool
  }

  (* `signData rng spec` creates a DER RFC 5652 `ContentInfo(SignedData)` (attached when `detached = false`, detached when `detached = true`). *)
  val signData : CryptoRandom.source -> {
    contentType : Asn1Oid.oid,
    content : Word8Vector.vector,
    detached : bool,
    signerCert : X509.certificate,
    signerKey : PkiKey.private_key,
    sigAlg : PkiAlg.sig_alg,
    extraCerts : X509.certificate list,
    signingTime : DateTime.instant option
  } -> Word8Vector.vector

  (* `verifySignedData {cmsDer, detachedContent, extraCerts}` parses a CMS `SignedData` structure and verifies its `messageDigest` and cryptographic signature. *)
  val verifySignedData : {
    cmsDer : Word8Vector.vector,
    detachedContent : Word8Vector.vector option,
    extraCerts : X509.certificate list
  } -> signed_data_info

  (* `encodeCertsOnly certs` creates a certs-only PKCS#7 / CMS `.p7b` bundle. *)
  val encodeCertsOnly : X509.certificate list -> Word8Vector.vector

  (* `parseCertsOnly der` extracts all X.509 certificates from a PKCS#7 / CMS `.p7b` or `SignedData` structure. *)
  val parseCertsOnly : Word8Vector.vector -> X509.certificate list

  (* `encryptEnvelopedData rng {recipientCert, plaintext}` encrypts `plaintext` for an RSA recipient under AES-256-CBC + RSAES-PKCS1-v1_5 (`EnvelopedData`). *)
  val encryptEnvelopedData : CryptoRandom.source -> {
    recipientCert : X509.certificate,
    plaintext : Word8Vector.vector
  } -> Word8Vector.vector

  (* `decryptEnvelopedData rng {recipientKey, cmsDer}` decrypts a CMS `EnvelopedData` structure using `recipientKey`. *)
  val decryptEnvelopedData : CryptoRandom.source -> {
    recipientKey : PkiKey.private_key,
    cmsDer : Word8Vector.vector
  } -> Word8Vector.vector
end
