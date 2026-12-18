(* HostPort: a host and maybe a port, and their text.

   Implements: HOST_PORT *)
structure HostPort :> HOST_PORT =
struct
  structure T = NetAddrText

  datatype host =
      Name of string
    | Addr of IpAddr.t * string option

  type t = {host : host, port : int option}

  (* the labels of a name, without the empty one after a final dot *)
  fun labels s =
    case String.fields (fn c => c = #".") s of
      [l] => [l]
    | ls => if List.last ls = "" then List.take (ls, List.length ls - 1) else ls

  (* whether the last label is a number, as WHATWG's "ends in a number"
     reads it: decimal digits, or "0x" and hexadecimal digits *)
  fun endsInNumber s =
    let val l = List.last (labels s)
    in
      (l <> "" andalso CharVector.all T.isDigit l)
      orelse (String.size l >= 2 andalso String.sub (l, 0) = #"0"
              andalso (String.sub (l, 1) = #"x" orelse String.sub (l, 1) = #"X")
              andalso CharVector.all Char.isHexDigit (String.extract (l, 2, NONE)))
    end

  fun isName s =
    s <> "" andalso not (CharVector.exists T.forbidden s)
    andalso List.all (fn l => l <> "") (labels s)
    andalso not (endsInNumber s)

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
        | IpAddr.V6 => "[" ^ IpAddr.toString a ^ (case zone of SOME z => "%" ^ z | NONE => "") ^ "]"

  fun toString ({host, port} : t) =
    hostText host ^ (case port of SOME p => ":" ^ Int.toString p | NONE => "")

  fun withDefaultPort ({host, port} : t, p) =
    if T.isPort p then {host = host, port = getOpt (port, p)} else raise Domain
end
