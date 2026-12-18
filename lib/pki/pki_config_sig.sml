(* PKI parsing policies, resource and DoS limits, and structured error reporting.

   Area: Cryptography and digests *)
signature PKI_CONFIG =
sig
  (* ASN.1 DER parsing strictness mode. *)
  datatype parse_policy =
      StrictDer    (* Strict ITU-T X.690 DER (default for signing, issuance, and PKITS). *)
    | WebPkiCompat (* Strict cryptography & extensions with tolerance for legacy root CA quirks. *)

  (* Structured PKI error category. *)
  datatype error_kind =
      MalformedDer
    | MalformedPem
    | UnsupportedAlgorithm
    | WeakAlgorithm
    | KeyMismatch
    | BadSignature
    | Expired
    | NotYetValid
    | UntrustedRoot
    | PathTooLong
    | NameConstraintViolation
    | HostnameMismatch
    | InvalidKeyUsage
    | InvalidExtKeyUsage
    | CriticalUnknownExtension
    | Revoked
    | OcspInvalid
    | PolicyViolation
    | SecurityLimitExceeded
    | WrongPassword
    | IoError

  (* Raised on malformed DER/PEM, unsupported algorithms, password failures, or limit violations. *)
  exception PkiError of {kind : error_kind, code : string, message : string}

  (* Adversarial DoS bounds enforced across parsing, path building, and key derivation. *)
  type limits = {
    maxCertBytes : int,
    maxCrlBytes : int,
    maxCrlEntries : int,
    maxExtensions : int,
    maxChainDepth : int,
    maxPathBuilds : int,
    maxRsaBits : int,
    maxNameConstraintChecks : int,
    maxPbkdf2Iterations : int,
    maxScryptN : int,
    maxArgon2MemoryKiB : int
  }

  (* Default safe PKI DoS bounds.

     Example: `#maxChainDepth PkiConfig.defaultLimits = 10` *)
  val defaultLimits : limits

  (* `asn1ConfigFor (policy, lim)` derives the `Asn1Config.config` corresponding to `policy` and `lim`. *)
  val asn1ConfigFor : parse_policy * limits -> Asn1Config.config

  (* `errorKindToString k` returns a concise diagnostic name for `k`. *)
  val errorKindToString : error_kind -> string

  (* `formatError e` formats a `PkiError` payload as a human-readable string. *)
  val formatError : {kind : error_kind, code : string, message : string} -> string

  (* `nowInstant ()` converts `Time.now ()` into a `lib/calendar` `DateTime.instant`. *)
  val nowInstant : unit -> DateTime.instant
end
