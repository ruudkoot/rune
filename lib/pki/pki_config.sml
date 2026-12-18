(* PkiConfig: PKI parsing policies, DoS limits, and structured error reporting
   (docs/plans/lib/pki.md, M5).

   Implements: PKI_CONFIG *)
structure PkiConfig :> PKI_CONFIG =
struct
  datatype parse_policy = StrictDer | WebPkiCompat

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

  exception PkiError of {kind : error_kind, code : string, message : string}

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

  val defaultLimits : limits = {
    maxCertBytes = 1048576,
    maxCrlBytes = 16777216,
    maxCrlEntries = 500000,
    maxExtensions = 256,
    maxChainDepth = 10,
    maxPathBuilds = 256,
    maxRsaBits = 8192,
    maxNameConstraintChecks = 10000,
    maxPbkdf2Iterations = 2000000,
    maxScryptN = 1048576,
    maxArgon2MemoryKiB = 262144
  }

  fun asn1ConfigFor (policy : parse_policy, lim : limits) : Asn1Config.config =
    let
      val base =
        case policy of
          StrictDer => Asn1Config.der
        | WebPkiCompat => Asn1Config.ber
      val maxIn = Int.max (#maxCertBytes lim, #maxCrlBytes lim)
      val dLim = Asn1Config.defaultLimits
      val asn1Lim : Asn1Config.limits = {
        maxDepth = #maxDepth dLim,
        maxLengthBytes = SOME maxIn,
        maxChildren = #maxChildren dLim,
        maxOidArcs = #maxOidArcs dLim,
        maxFragments = #maxFragments dLim,
        maxPemBlocks = #maxPemBlocks dLim,
        maxInputBytes = SOME maxIn,
        maxSchemaExpansion = #maxSchemaExpansion dLim
      }
    in
      Asn1Config.withLimits asn1Lim base
    end

  fun errorKindToString k =
    case k of
      MalformedDer => "MalformedDer"
    | MalformedPem => "MalformedPem"
    | UnsupportedAlgorithm => "UnsupportedAlgorithm"
    | WeakAlgorithm => "WeakAlgorithm"
    | KeyMismatch => "KeyMismatch"
    | BadSignature => "BadSignature"
    | Expired => "Expired"
    | NotYetValid => "NotYetValid"
    | UntrustedRoot => "UntrustedRoot"
    | PathTooLong => "PathTooLong"
    | NameConstraintViolation => "NameConstraintViolation"
    | HostnameMismatch => "HostnameMismatch"
    | InvalidKeyUsage => "InvalidKeyUsage"
    | InvalidExtKeyUsage => "InvalidExtKeyUsage"
    | CriticalUnknownExtension => "CriticalUnknownExtension"
    | Revoked => "Revoked"
    | OcspInvalid => "OcspInvalid"
    | PolicyViolation => "PolicyViolation"
    | SecurityLimitExceeded => "SecurityLimitExceeded"
    | WrongPassword => "WrongPassword"
    | IoError => "IoError"

  fun formatError {kind, code, message} =
    "[" ^ code ^ "/" ^ errorKindToString kind ^ "] " ^ message

  fun nowInstant () : DateTime.instant = DateTime.now ()
end
