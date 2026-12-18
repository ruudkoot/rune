(* Dual X.509 certificate path builder and verifier supporting both strict
   CA/B Forum WebPKI (RFC 9525) and full RFC 5280 section 6 PKIX policy graph
   validation, with bounded multi-path DAG search, explicit `verifyTime`,
   `NameConstraints`, CRL/OCSP stapling, CT SCTs, and SPKI pinning.

   Area: Cryptography and digests *)
signature PKI_VERIFY =
sig
  (* Validation profile: modern WebPKI (TLS/HTTPS) or full RFC 5280 PKIX. *)
  datatype profile =
      WebPkiProfile
    | PkixProfile

  (* Revocation checking policy. *)
  datatype revocation_mode =
      NoRevocation
    | StapledOcspOnly
    | SoftFail
    | HardFail

  (* Structured failure diagnostic recorded at a specific chain depth (`0` = leaf). *)
  type verify_error = {
    kind : PkiConfig.error_kind,
    depth : int,
    message : string
  }

  (* Full verification configuration with explicit `verifyTime` (never hidden wall-clock state). *)
  type verify_options = {
    profile : profile,
    verifyTime : DateTime.instant,
    trustStore : PkiTrustStore.store,
    intermediates : X509.certificate list,
    requiredEku : Asn1Oid.oid option,
    host : PkiHost.host_id option,
    allowCommonNameFallback : bool,
    minRsaBits : int,
    allowSha1 : bool,
    requireCtScts : int,
    ctLogs : PkiCt.ct_log list,
    stapledOcsp : Word8Vector.vector option,
    tlsSctList : Word8Vector.vector option,
    crls : X509Crl.crl list,
    revocationMode : revocation_mode,
    fetchCrl : (string -> Word8Vector.vector option) option,
    fetchOcsp : ({url : string, requestDer : Word8Vector.vector} -> Word8Vector.vector option) option,
    spkiPinsSha256 : Word8Vector.vector list,
    initialPolicySet : Asn1Oid.oid list,
    requireExplicitPolicy : bool,
    inhibitPolicyMapping : bool,
    inhibitAnyPolicy : bool,
    limits : PkiConfig.limits
  }

  (* Verification verdict containing the verified chain (leaf -> ... -> root) on success or diagnostics on failure. *)
  type verify_result = {
    valid : bool,
    verifiedChain : X509.certificate list,
    validPolicies : Asn1Oid.oid list,
    ocspStatus : X509Ocsp.cert_status option,
    validScts : int,
    errors : verify_error list
  }

  (* `defaultWebPkiOptions {trustStore, verifyTime}` builds strict CA/B Forum WebPKI options (`serverAuth`, min 2048-bit RSA, no SHA-1, no CN fallback). *)
  val defaultWebPkiOptions : {trustStore : PkiTrustStore.store, verifyTime : DateTime.instant} -> verify_options

  (* `defaultPkixOptions {trustStore, verifyTime}` builds RFC 5280 section 6 PKIX options. *)
  val defaultPkixOptions : {trustStore : PkiTrustStore.store, verifyTime : DateTime.instant} -> verify_options

  (* `verify opts leaf` builds candidate chains (handling cross-signed intermediates up to `maxPathBuilds`) and validates `leaf` against `opts`. *)
  val verify : verify_options -> X509.certificate -> verify_result

  (* `verifyPins {chain, spkiPinsSha256}` returns `true` iff pins are empty or a certificate in `chain` matches a pin's SPKI SHA-256 hash. *)
  val verifyPins : {chain : X509.certificate list, spkiPinsSha256 : Word8Vector.vector list} -> bool
end
