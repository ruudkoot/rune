(* HostPort: a host and maybe a port, and their text.

   Implements: HOST_PORT *)
structure HostPort :> HOST_PORT =
struct
  structure T = NetAddrText

  datatype host =
      Name of string
    | Addr of IpAddr.t * string option

  type t = {host : host, port : int option}

  (* whether `s` is a valid name: non-empty, no forbidden characters, no
     empty label except possibly after one trailing dot, and the last label
     is not a WHATWG numeric label (all digits, or "0x"/"0X" + hex digits). *)
  fun isName s =
    let
      val n = String.size s
      val stop = if n > 0 andalso String.sub (s, n - 1) = #"." then n - 1 else n
      fun checkChars (i, prevDot) =
        if i = stop then true
        else
          let val c = String.sub (s, i)
          in
            if T.forbidden c then false
            else if c = #"." then
              if prevDot then false else checkChars (i + 1, true)
            else checkChars (i + 1, false)
          end
      fun lastLabelStart i =
        if i = 0 then 0
        else if String.sub (s, i - 1) = #"." then i
        else lastLabelStart (i - 1)
      fun allDigits (i, hi) =
        i = hi orelse (T.isDigit (String.sub (s, i)) andalso allDigits (i + 1, hi))
      fun allHex (i, hi) =
        i = hi orelse (Char.isHexDigit (String.sub (s, i)) andalso allHex (i + 1, hi))
      fun endsInNumber () =
        let
          val lo = lastLabelStart stop
          val len = stop - lo
        in
          (len > 0 andalso allDigits (lo, stop))
          orelse (len >= 2 andalso String.sub (s, lo) = #"0"
                  andalso (String.sub (s, lo + 1) = #"x" orelse String.sub (s, lo + 1) = #"X")
                  andalso allHex (lo + 2, stop))
        end
    in
      stop > 0
      andalso String.sub (s, stop - 1) <> #"."
      andalso checkChars (0, true)
      andalso not (endsInNumber ())
    end

  (* an IPv6 address and maybe its zone *)
  fun scoped text =
    let
      val (a, zone) =
        case T.splitFirst (text, #"%") of
          NONE => (text, SOME NONE)
        | SOME (a, z) => (a, if T.isZone z then SOME (SOME z) else NONE)
    in
      case (IpAddr.fromString a, zone) of
        (SOME a, SOME z) => if IpAddr.version a = IpAddr.V6 then SOME (Addr (a, z)) else NONE
      | _ => NONE
    end

  (* an IPv4 address or a name *)
  fun plain text =
    case IpAddr.fromString text of
      SOME a => if IpAddr.version a = IpAddr.V4 then SOME (Addr (a, NONE)) else NONE
    | NONE => if isName text then SOME (Name text) else NONE

  fun withPort (host, NONE) = Option.map (fn h => {host = h, port = NONE}) host
    | withPort (host, SOME digits) =
        case (host, T.port digits) of
          (SOME h, SOME p) => SOME {host = h, port = SOME p}
        | _ => NONE

  fun fromString s =
    if String.isPrefix "[" s then
      case T.splitFirst (String.extract (s, 1, NONE), #"]") of
        NONE => NONE
      | SOME (inside, "") => withPort (scoped inside, NONE)
      | SOME (inside, after) =>
          if String.isPrefix ":" after then withPort (scoped inside, SOME (String.extract (after, 1, NONE))) else NONE
    else
      case T.count (s, #":") of
        0 => withPort (plain s, NONE)
      | 1 => (case T.splitFirst (s, #":") of
                SOME (host, digits) => withPort (plain host, SOME digits)
              | NONE => NONE)
      | _ => withPort (scoped s, NONE)

  fun hostText (Name n) = n
    | hostText (Addr (a, zone)) =
        case IpAddr.version a of
          IpAddr.V4 => IpAddr.toString a
        | IpAddr.V6 =>
            "[" ^ IpAddr.toString a
            ^ (case zone of SOME "" => "" | SOME z => "%" ^ z | NONE => "") ^ "]"

  fun toString ({host, port} : t) =
    hostText host ^ (case port of SOME p => ":" ^ Int.toString p | NONE => "")

  fun withDefaultPort ({host, port} : t, p) =
    if T.isPort p then {host = host, port = getOpt (port, p)} else raise Domain
end
