(* TlsError: TLS alert descriptions, structured errors, and PKI-to-alert
   mappings (docs/plans/lib/tls.md, M2).

   Implements: TLS_ERROR *)
structure TlsError :> TLS_ERROR =
struct
  datatype alert_level = Warning | Fatal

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

  type error = {
    kind : error_kind,
    code : string,
    message : string
  }

  exception Error of error

  fun alertToByte d =
    case d of
      CloseNotify                  => 0w0
    | UnexpectedMessage            => 0w10
    | BadRecordMac                 => 0w20
    | RecordOverflow               => 0w22
    | HandshakeFailure             => 0w40
    | BadCertificate               => 0w42
    | UnsupportedCertificate       => 0w43
    | CertificateRevoked           => 0w44
    | CertificateExpired           => 0w45
    | CertificateUnknown           => 0w46
    | IllegalParameter             => 0w47
    | UnknownCa                    => 0w48
    | AccessDenied                 => 0w49
    | DecodeError                  => 0w50
    | DecryptError                 => 0w51
    | ProtocolVersion              => 0w70
    | InsufficientSecurity         => 0w71
    | InternalError                => 0w80
    | InappropriateFallback        => 0w86
    | UserCanceled                 => 0w90
    | NoRenegotiation              => 0w100
    | MissingExtension             => 0w109
    | UnsupportedExtension         => 0w110
    | UnrecognizedName             => 0w112
    | BadCertificateStatusResponse => 0w113
    | UnknownPskIdentity           => 0w115
    | CertificateRequired          => 0w116
    | NoApplicationProtocol        => 0w120
    | UnknownAlert w               => w

  fun alertFromByte w =
    case Word8.toInt w of
      0   => CloseNotify
    | 10  => UnexpectedMessage
    | 20  => BadRecordMac
    | 22  => RecordOverflow
    | 40  => HandshakeFailure
    | 42  => BadCertificate
    | 43  => UnsupportedCertificate
    | 44  => CertificateRevoked
    | 45  => CertificateExpired
    | 46  => CertificateUnknown
    | 47  => IllegalParameter
    | 48  => UnknownCa
    | 49  => AccessDenied
    | 50  => DecodeError
    | 51  => DecryptError
    | 70  => ProtocolVersion
    | 71  => InsufficientSecurity
    | 80  => InternalError
    | 86  => InappropriateFallback
    | 90  => UserCanceled
    | 100 => NoRenegotiation
    | 109 => MissingExtension
    | 110 => UnsupportedExtension
    | 112 => UnrecognizedName
    | 113 => BadCertificateStatusResponse
    | 115 => UnknownPskIdentity
    | 116 => CertificateRequired
    | 120 => NoApplicationProtocol
    | _   => UnknownAlert w

  fun alertToString d =
    case d of
      CloseNotify                  => "close_notify"
    | UnexpectedMessage            => "unexpected_message"
    | BadRecordMac                 => "bad_record_mac"
    | RecordOverflow               => "record_overflow"
    | HandshakeFailure             => "handshake_failure"
    | BadCertificate               => "bad_certificate"
    | UnsupportedCertificate       => "unsupported_certificate"
    | CertificateRevoked           => "certificate_revoked"
    | CertificateExpired           => "certificate_expired"
    | CertificateUnknown           => "certificate_unknown"
    | IllegalParameter             => "illegal_parameter"
    | UnknownCa                    => "unknown_ca"
    | AccessDenied                 => "access_denied"
    | DecodeError                  => "decode_error"
    | DecryptError                 => "decrypt_error"
    | ProtocolVersion              => "protocol_version"
    | InsufficientSecurity         => "insufficient_security"
    | InternalError                => "internal_error"
    | InappropriateFallback        => "inappropriate_fallback"
    | UserCanceled                 => "user_canceled"
    | NoRenegotiation              => "no_renegotiation"
    | MissingExtension             => "missing_extension"
    | UnsupportedExtension         => "unsupported_extension"
    | UnrecognizedName             => "unrecognized_name"
    | BadCertificateStatusResponse => "bad_certificate_status_response"
    | UnknownPskIdentity           => "unknown_psk_identity"
    | CertificateRequired          => "certificate_required"
    | NoApplicationProtocol        => "no_application_protocol"
    | UnknownAlert w               => "alert(" ^ Int.toString (Word8.toInt w) ^ ")"

  fun pkiErrorToAlert k =
    case k of
      PkiConfig.MalformedDer             => BadCertificate
    | PkiConfig.MalformedPem             => BadCertificate
    | PkiConfig.UnsupportedAlgorithm     => UnsupportedCertificate
    | PkiConfig.WeakAlgorithm            => InsufficientSecurity
    | PkiConfig.KeyMismatch              => BadCertificate
    | PkiConfig.BadSignature             => BadCertificate
    | PkiConfig.Expired                  => CertificateExpired
    | PkiConfig.NotYetValid              => CertificateExpired
    | PkiConfig.UntrustedRoot            => UnknownCa
    | PkiConfig.PathTooLong              => BadCertificate
    | PkiConfig.NameConstraintViolation  => BadCertificate
    | PkiConfig.HostnameMismatch         => BadCertificate
    | PkiConfig.InvalidKeyUsage          => BadCertificate
    | PkiConfig.InvalidExtKeyUsage       => BadCertificate
    | PkiConfig.CriticalUnknownExtension => UnsupportedCertificate
    | PkiConfig.Revoked                  => CertificateRevoked
    | PkiConfig.OcspInvalid              => BadCertificateStatusResponse
    | PkiConfig.PolicyViolation          => BadCertificate
    | PkiConfig.SecurityLimitExceeded    => BadCertificate
    | PkiConfig.WrongPassword            => InternalError
    | PkiConfig.IoError                  => InternalError

  fun kindToString k =
    case k of
      LocalAlert a         => "local alert " ^ alertToString a
    | RemoteAlert a        => "remote alert " ^ alertToString a
    | CertificateError res =>
        (case #errors res of
           [] => "certificate verification failed"
         | e :: _ => "certificate error (" ^ PkiConfig.errorKindToString (#kind e) ^ "): " ^ #message e)
    | HandshakeFailed s    => "handshake failed: " ^ s
    | ProtocolError s      => "protocol error: " ^ s
    | InvalidConfig s      => "invalid config: " ^ s
    | LimitExceeded s      => "limit exceeded: " ^ s
    | UnexpectedEof        => "unexpected EOF without close_notify"
    | Closed               => "TLS connection closed"
    | Unsupported s        => "unsupported: " ^ s

  fun toString ({kind, code, message} : error) =
    "TLS[" ^ code ^ "] (" ^ kindToString kind ^ "): " ^ message

  fun toPretty e = Pretty.text (toString e)

  fun raiseError (kind, code, message) =
    raise Error {kind = kind, code = code, message = message}
end
