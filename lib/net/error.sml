(* Implements: NET_ERROR *)
structure NetError :> NET_ERROR =
struct
  datatype kind =
      Refused
    | Reset
    | Aborted
    | TimedOut
    | HostUnreachable
    | NetworkUnreachable
    | NetworkDown
    | AddressInUse
    | AddressNotAvailable
    | NotConnected
    | Closed
    | Cancelled
    | MessageTooLong
    | PermissionDenied
    | TooManyOpen
    | NoBufferSpace
    | Unsupported
    | NameNotFound
    | NameTemporary
    | NameFailure
    | UnexpectedEnd
    | LimitExceeded
    | Other of OS.syserror option

  type error = {kind : kind, operation : string, address : SockAddr.t option, transferred : int}

  exception Error of error

  datatype 'a outcome = Done of 'a | Failed of error

  fun fromSysError e =
    case OS.errorName e of
      "connrefused" => Refused
    | "connreset" => Reset
    | "pipe" => Reset
    | "connaborted" => Aborted
    | "timedout" => TimedOut
    | "hostunreach" => HostUnreachable
    | "netunreach" => NetworkUnreachable
    | "netdown" => NetworkDown
    | "netreset" => Reset
    | "addrinuse" => AddressInUse
    | "addrnotavail" => AddressNotAvailable
    | "notconn" => NotConnected
    | "badf" => Closed
    | "notsock" => Closed
    | "canceled" => Cancelled
    | "msgsize" => MessageTooLong
    | "acces" => PermissionDenied
    | "perm" => PermissionDenied
    | "mfile" => TooManyOpen
    | "nfile" => TooManyOpen
    | "nobufs" => NoBufferSpace
    | "nomem" => NoBufferSpace
    | "afnosupport" => Unsupported
    | "protonosupport" => Unsupported
    | "noprotoopt" => Unsupported
    | "nosys" => Unsupported
    | "notsup" => Unsupported
    | "opnotsupp" => Unsupported
    | "prototype" => Unsupported
    | _ => Other (SOME e)

  fun isTransient k =
    case k of
      TimedOut => true
    | NameTemporary => true
    | NoBufferSpace => true
    | TooManyOpen => true
    | _ => false

  fun kindToString k =
    case k of
      Refused => "refused"
    | Reset => "reset"
    | Aborted => "aborted"
    | TimedOut => "timed out"
    | HostUnreachable => "host unreachable"
    | NetworkUnreachable => "network unreachable"
    | NetworkDown => "network down"
    | AddressInUse => "address in use"
    | AddressNotAvailable => "address not available"
    | NotConnected => "not connected"
    | Closed => "closed"
    | Cancelled => "cancelled"
    | MessageTooLong => "message too long"
    | PermissionDenied => "permission denied"
    | TooManyOpen => "too many open"
    | NoBufferSpace => "no buffer space"
    | Unsupported => "unsupported"
    | NameNotFound => "name not found"
    | NameTemporary => "name lookup failed for now"
    | NameFailure => "name lookup failed"
    | UnexpectedEnd => "unexpected end"
    | LimitExceeded => "limit exceeded"
    | Other (SOME e) => OS.errorMsg e
    | Other NONE => "failed"

  fun toString ({kind, operation, address, ...} : error) =
    operation ^ (case address of SOME a => " " ^ SockAddr.toString a | NONE => "") ^ ": " ^ kindToString kind

  fun raiseKind (kind, operation, address) =
    raise Error {kind = kind, operation = operation, address = address, transferred = 0}
end
