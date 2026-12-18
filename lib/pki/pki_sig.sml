(* Unified Public Key Infrastructure (`lib/pki`) facade providing one-shot TLS
   server/client verification entry points (for `lib/tls` and `lib/http`),
   identity bundle loading (PEM and PKCS#12), and `Pretty.doc` inspection.

   Area: Cryptography and digests *)
signature PKI =
sig
  (* Loaded TLS server or mTLS client identity (private key + leaf-first certificate chain). *)
  type tls_identity = {
    privateKey : PkiKey.private_key,
    chain : X509.certificate list
  }

  (* Auto-detected PKI object parsed from PEM or DER input. *)
  datatype pki_object =
      ObjCertificate of X509.certificate
    | ObjCsr of X509Csr.csr
    | ObjCrl of X509Crl.crl
    | ObjPublicKey of PkiKey.public_key
    | ObjPrivateKey of PkiKey.private_key

  (* `verifyTlsServer spec` validates a TLS server certificate chain against `hostName`, `trustStore`, `verifyTime`, OCSP staple, CT SCTs, and SPKI pins. *)
  val verifyTlsServer : {
    chain : X509.certificate list,
    hostName : string,
    trustStore : PkiTrustStore.store,
    verifyTime : DateTime.instant,
    stapledOcsp : Word8Vector.vector option,
    tlsSctList : Word8Vector.vector option,
    ctLogs : PkiCt.ct_log list,
    requireCtScts : int,
    spkiPinsSha256 : Word8Vector.vector list
  } -> PkiVerify.verify_result

  (* `verifyTlsClient spec` validates an mTLS client certificate chain against `trustStore` and `id-kp-clientAuth` EKU. *)
  val verifyTlsClient : {
    chain : X509.certificate list,
    trustStore : PkiTrustStore.store,
    verifyTime : DateTime.instant
  } -> PkiVerify.verify_result

  (* `loadTlsIdentityPem {certChainPem, privateKeyPem, password}` loads and validates matching leaf certificate + intermediate chain + private key from PEM strings. *)
  val loadTlsIdentityPem : {
    certChainPem : string,
    privateKeyPem : string,
    password : string option
  } -> tls_identity

  (* `loadTlsIdentityPkcs12 {p12Der, password}` loads a TLS identity from an RFC 7292 `.p12`/`.pfx` bundle. *)
  val loadTlsIdentityPkcs12 : {
    p12Der : Word8Vector.vector,
    password : string
  } -> tls_identity

  (* `inspectPem {pem, password}` auto-detects and parses a PEM certificate, CSR, CRL, public key, or private key. *)
  val inspectPem : {pem : string, password : string option} -> pki_object

  (* `toPretty obj` renders a human-readable `lib/pretty` summary of `obj`. *)
  val toPretty : pki_object -> unit Pretty.doc
end
