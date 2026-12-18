(* TLS alert descriptions (RFC 8446 section 6 & IANA TLS Alert Registry),
   structured TLS/PKI error reporting, and PKI-to-alert mappings.

   Area: Networking and protocols

   See also: `TLS_TYPES`, `TLS_ENGINE`, `TLS` *)
signature TLS_ERROR =
sig
  (* TLS alert severity level on the wire (`1` = warning, `2` = fatal). *)
  datatype alert_level = Warning | Fatal

  (* IANA TLS alert descriptions for TLS 1.3 and TLS 1.2. *)
  datatype alert_description =
      CloseNotify
    | UnexpectedMessage
    | BadRecordMac
    | RecordOverflow
    | HandshakeFailure
    | BadCertificate
    | UnsupportedCertificate
    | CertificateRevoked
    | CertificateExpired
    | CertificateUnknown
    | IllegalParameter
    | UnknownCa
    | AccessDenied
    | DecodeError
    | DecryptError
    | ProtocolVersion
    | InsufficientSecurity
    | InternalError
    | InappropriateFallback
    | UserCanceled
    | NoRenegotiation
    | MissingExtension
    | UnsupportedExtension
    | UnrecognizedName
    | BadCertificateStatusResponse
    | UnknownPskIdentity
    | CertificateRequired
    | NoApplicationProtocol
    | UnknownAlert of Word8.word

  (* Structured category of a TLS protocol, alert, verification, or configuration failure. *)
  datatype error_kind =
      LocalAlert of alert_description
    | RemoteAlert of alert_description
    | CertificateError of PkiVerify.verify_result
    | HandshakeFailed of string
    | ProtocolError of string
    | InvalidConfig of string
    | LimitExceeded of string
    | UnexpectedEof
    | Closed
    | Unsupported of string

  (* Full TLS failure diagnostic payload. *)
  type error = {
    kind : error_kind,
    code : string,
    message : string
  }

  (* Raised on TLS protocol errors, fatal alerts, certificate verification failures, or limit breaches. *)
  exception Error of error

  (* `alertToByte d` encodes `d` to its single-byte IANA wire code.

     Example: `TlsError.alertToByte TlsError.CloseNotify = 0w0 andalso TlsError.alertToByte TlsError.NoApplicationProtocol = 0w120` *)
  val alertToByte : alert_description -> Word8.word

  (* `alertFromByte b` decodes a wire alert byte into `alert_description`.

     Example: `TlsError.alertFromByte 0w20 = TlsError.BadRecordMac` *)
  val alertFromByte : Word8.word -> alert_description

  (* `alertToString d` returns a concise human-readable name for `d`.

     Example: `TlsError.alertToString TlsError.UnknownCa = "unknown_ca"` *)
  val alertToString : alert_description -> string

  (* `pkiErrorToAlert k` maps a `lib/pki` verification failure kind to its RFC 8446 section 6.2 TLS alert.

     Example: `TlsError.pkiErrorToAlert PkiConfig.Expired = TlsError.CertificateExpired` *)
  val pkiErrorToAlert : PkiConfig.error_kind -> alert_description

  (* `kindToString k` returns a concise human-readable label for `k`. *)
  val kindToString : error_kind -> string

  (* `toString e` formats `e` as a single human-readable diagnostic string. *)
  val toString : error -> string

  (* `toPretty e` formats `e` as a `lib/pretty` document. *)
  val toPretty : error -> unit Pretty.doc

  (* `raiseError (kind, code, message)` raises `Error {kind, code, message}`. *)
  val raiseError : error_kind * string * string -> 'a
end
