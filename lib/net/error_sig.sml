(* What goes wrong on a network, as one exception with a kind that a
   program can act on: try the next address where one was refused, take a
   reset as the end of a peer, ask again where a lookup failed for now.

   Area: Networking and protocols

   See also: `NET_CONN`, `NET_LOOP` *)
signature NET_ERROR =
sig
  (* Why an operation failed.

     `TimedOut` is a deadline that passed (`NET_DEADLINE`) or the system's
     own time running out; `Closed` is a socket this program closed;
     `Cancelled` an operation of a loop that was cancelled; `UnexpectedEnd`
     the end of a stream before the bytes asked for; `LimitExceeded` more
     than a bounded reader allows. `NameNotFound`, `NameTemporary` and
     `NameFailure` are a resolver's: no such name, try again later, it
     failed. `Other` keeps the system's error where no kind fits. *)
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

  (* A failure: its kind, the operation that failed ("connect", "read"),
     the address it was about where there is one, and the bytes it moved. *)
  type error = {kind : kind, operation : string, address : SockAddr.t option, transferred : int}

  (* What an operation of `lib/net` raises when it fails. *)
  exception Error of error

  (* The result an operation of a loop gives its function. *)
  datatype 'a outcome = Done of 'a | Failed of error

  (* `fromSysError e` is the kind of the system's error `e`, by its name.

     Example: `(case OS.syserror "connrefused" of SOME e => fromSysError e = Refused | NONE => true) = true` *)
  val fromSysError : OS.syserror -> kind

  (* `isTransient k` is whether trying again may succeed: `TimedOut`,
     `NameTemporary`, `NoBufferSpace`, `TooManyOpen`.

     Example: `isTransient Refused = false` *)
  val isTransient : kind -> bool

  (* `kindToString k` is the kind's name, as in "refused" or "timed out".

     Example: `kindToString TimedOut = "timed out"` *)
  val kindToString : kind -> string

  (* `toString e` says what failed and why: "connect 127.0.0.1:80: refused". *)
  val toString : error -> string

  (* `raiseKind (kind, operation, address)` raises `Error` with nothing moved. *)
  val raiseKind : kind * string * SockAddr.t option -> 'a
end
