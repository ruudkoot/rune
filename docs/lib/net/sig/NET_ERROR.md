# signature NET_ERROR

[Networking](../README.md) &rsaquo; Networking and protocols &rsaquo; **NET_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/net/error\_sig.sml](../../../../lib/net/error_sig.sml) |

## Synopsis

```sml
signature NET_ERROR
structure NetError :> NET_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NetError`](../str/NetError.md) |  | [lib/net/error.sml](../../../../lib/net/error.sml) |

What goes wrong on a network, as one exception with a kind that a
program can act on: try the next address where one was refused, take a
reset as the end of a peer, ask again where a lookup failed for now.

## Interface

<pre>
signature NET_ERROR =
sig
  datatype <a href="#type-kind">kind</a> =
      <a href="#con-refused">Refused</a>
    | <a href="#con-reset">Reset</a>
    | <a href="#con-aborted">Aborted</a>
    | <a href="#con-timedout">TimedOut</a>
    | <a href="#con-hostunreachable">HostUnreachable</a>
    | <a href="#con-networkunreachable">NetworkUnreachable</a>
    | <a href="#con-networkdown">NetworkDown</a>
    | <a href="#con-addressinuse">AddressInUse</a>
    | <a href="#con-addressnotavailable">AddressNotAvailable</a>
    | <a href="#con-notconnected">NotConnected</a>
    | <a href="#con-closed">Closed</a>
    | <a href="#con-cancelled">Cancelled</a>
    | <a href="#con-messagetoolong">MessageTooLong</a>
    | <a href="#con-permissiondenied">PermissionDenied</a>
    | <a href="#con-toomanyopen">TooManyOpen</a>
    | <a href="#con-nobufferspace">NoBufferSpace</a>
    | <a href="#con-unsupported">Unsupported</a>
    | <a href="#con-namenotfound">NameNotFound</a>
    | <a href="#con-nametemporary">NameTemporary</a>
    | <a href="#con-namefailure">NameFailure</a>
    | <a href="#con-unexpectedend">UnexpectedEnd</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-other">Other</a> of OS.syserror option
  type <a href="#type-error">error</a> = {<a href="#fld-error.kind">kind</a> : kind, <a href="#fld-error.operation">operation</a> : string, <a href="#fld-error.address">address</a> : SockAddr.t option, <a href="#fld-error.transferred">transferred</a> : int}
  exception <a href="#exn-error">Error</a> of error
  datatype 'a <a href="#type-outcome">outcome</a> = <a href="#con-done">Done</a> of 'a | <a href="#con-failed">Failed</a> of error
  val <a href="#val-fromsyserror">fromSysError</a> : OS.syserror -&gt; kind
  val <a href="#val-istransient">isTransient</a> : kind -&gt; bool
  val <a href="#val-kindtostring">kindToString</a> : kind -&gt; string
  val <a href="#val-tostring">toString</a> : error -&gt; string
  val <a href="#val-raisekind">raiseKind</a> : kind * string * SockAddr.t option -&gt; 'a
end
</pre>

### <a name="type-kind"></a>`kind`

```sml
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
```

Why an operation failed.

[`TimedOut`](#con-timedout) is a deadline that passed ([`NET_DEADLINE`](../sig/NET_DEADLINE.md)) or the system's
own time running out; [`Closed`](#con-closed) is a socket this program closed;
[`Cancelled`](#con-cancelled) an operation of a loop that was cancelled; [`UnexpectedEnd`](#con-unexpectedend)
the end of a stream before the bytes asked for; [`LimitExceeded`](#con-limitexceeded) more
than a bounded reader allows. [`NameNotFound`](#con-namenotfound), [`NameTemporary`](#con-nametemporary) and
[`NameFailure`](#con-namefailure) are a resolver's: no such name, try again later, it
failed. [`Other`](#con-other) keeps the system's error where no kind fits.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-refused"></a>`Refused` |  |  |
| <a name="con-reset"></a>`Reset` |  |  |
| <a name="con-aborted"></a>`Aborted` |  |  |
| <a name="con-timedout"></a>`TimedOut` |  |  |
| <a name="con-hostunreachable"></a>`HostUnreachable` |  |  |
| <a name="con-networkunreachable"></a>`NetworkUnreachable` |  |  |
| <a name="con-networkdown"></a>`NetworkDown` |  |  |
| <a name="con-addressinuse"></a>`AddressInUse` |  |  |
| <a name="con-addressnotavailable"></a>`AddressNotAvailable` |  |  |
| <a name="con-notconnected"></a>`NotConnected` |  |  |
| <a name="con-closed"></a>`Closed` |  |  |
| <a name="con-cancelled"></a>`Cancelled` |  |  |
| <a name="con-messagetoolong"></a>`MessageTooLong` |  |  |
| <a name="con-permissiondenied"></a>`PermissionDenied` |  |  |
| <a name="con-toomanyopen"></a>`TooManyOpen` |  |  |
| <a name="con-nobufferspace"></a>`NoBufferSpace` |  |  |
| <a name="con-unsupported"></a>`Unsupported` |  |  |
| <a name="con-namenotfound"></a>`NameNotFound` |  |  |
| <a name="con-nametemporary"></a>`NameTemporary` |  |  |
| <a name="con-namefailure"></a>`NameFailure` |  |  |
| <a name="con-unexpectedend"></a>`UnexpectedEnd` |  |  |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  |  |
| <a name="con-other"></a>`Other` | `OS.syserror option` |  |

### <a name="type-error"></a>`error`

```sml
type error = {kind : kind, operation : string, address : SockAddr.t option, transferred : int}
```

A failure: its kind, the operation that failed ("connect", "read"),
the address it was about where there is one, and the bytes it moved.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.kind"></a>`kind` | `kind` |  |
| <a name="fld-error.operation"></a>`operation` | `string` |  |
| <a name="fld-error.address"></a>`address` | `SockAddr.t option` |  |
| <a name="fld-error.transferred"></a>`transferred` | `int` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of error
```

What an operation of `lib/net` raises when it fails.

### <a name="type-outcome"></a>`outcome`

```sml
datatype 'a outcome = Done of 'a | Failed of error
```

The result an operation of a loop gives its function.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-done"></a>`Done` | `'a` |  |
| <a name="con-failed"></a>`Failed` | `error` |  |

### <a name="val-fromsyserror"></a>`fromSysError`

```sml
val fromSysError : OS.syserror -> kind
```

`fromSysError e` is the kind of the system's error `e`, by its name.

**Example** `(case OS.syserror "connrefused" of SOME e => fromSysError e = Refused | NONE => true) = true`

### <a name="val-istransient"></a>`isTransient`

```sml
val isTransient : kind -> bool
```

`isTransient k` is whether trying again may succeed: [`TimedOut`](#con-timedout),
[`NameTemporary`](#con-nametemporary), [`NoBufferSpace`](#con-nobufferspace), [`TooManyOpen`](#con-toomanyopen).

**Example** `isTransient Refused = false`

### <a name="val-kindtostring"></a>`kindToString`

```sml
val kindToString : kind -> string
```

`kindToString k` is the kind's name, as in "refused" or "timed out".

**Example** `kindToString TimedOut = "timed out"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : error -> string
```

`toString e` says what failed and why: "connect 127.0.0.1:80: refused".

### <a name="val-raisekind"></a>`raiseKind`

```sml
val raiseKind : kind * string * SockAddr.t option -> 'a
```

`raiseKind (kind, operation, address)` raises [`Error`](#exn-error) with nothing moved.

## See also

[`NET_CONN`](../sig/NET_CONN.md), [`NET_LOOP`](../sig/NET_LOOP.md)

---

<sub>Generated by runedoc from lib/net/error\_sig.sml; do not edit.</sub>
