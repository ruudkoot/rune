(* SockAddr: the addresses of the ends of sockets and their text.

   Implements: SOCK_ADDR *)
structure SockAddr :> SOCK_ADDR =
struct
  structure T = NetAddrText

  datatype t =
      Ip of {addr : IpAddr.t, port : int, flow : Word32.word, scope : Word32.word}
    | Unix of string
    | UnixAbstract of string

  fun ip (a, port) =
    if T.isPort port then Ip {addr = a, port = port, flow = 0w0, scope = 0w0} else raise Domain

  fun addr (Ip {addr, ...}) = SOME addr
    | addr _ = NONE

  fun port (Ip {port, ...}) = SOME port
    | port _ = NONE

  fun withPort (s, p) =
    if not (T.isPort p) then raise Domain
    else
      case s of
        Ip {addr, flow, scope, ...} => Ip {addr = addr, port = p, flow = flow, scope = scope}
      | _ => s

  fun toString (Ip {addr, port, scope, ...}) =
        (case IpAddr.version addr of
           IpAddr.V4 => IpAddr.toString addr
         | IpAddr.V6 =>
             "[" ^ IpAddr.toString addr ^ (if scope = 0w0 then "" else "%" ^ Word32.fmt StringCvt.DEC scope) ^ "]")
        ^ ":" ^ Int.toString port
    | toString (Unix path) = "unix:" ^ path
    | toString (UnixAbstract name) = "unix:@" ^ name

  fun fromStringWith zone s =
    if String.isPrefix "unix:" s then
      let val rest = String.extract (s, 5, NONE)
      in
        if String.isPrefix "@" rest then SOME (UnixAbstract (String.extract (rest, 1, NONE)))
        else SOME (Unix rest)
      end
    else
      case T.splitLast (s, #":") of
        NONE => NONE
      | SOME (host, digits) =>
          case T.port digits of
            NONE => NONE
          | SOME p =>
              if String.isPrefix "[" host andalso String.isSuffix "]" host then
                let
                  val inside = String.substring (host, 1, String.size host - 2)
                  val (text, zoneOpt) =
                    case T.splitFirst (inside, #"%") of
                      NONE => (inside, NONE)
                    | SOME (text, z) => (text, SOME z)
                in
                  case IpAddr.fromString text of
                    SOME a =>
                      if IpAddr.version a = IpAddr.V6 then
                        (case zoneOpt of
                           NONE => SOME (Ip {addr = a, port = p, flow = 0w0, scope = 0w0})
                         | SOME z =>
                             if not (T.isZone z) then NONE
                             else
                               case (case T.index z of
                                       SOME n => SOME n
                                     | NONE => if CharVector.all T.isDigit z then NONE else zone z) of
                                 SOME sc => SOME (Ip {addr = a, port = p, flow = 0w0, scope = sc})
                               | NONE => NONE)
                      else NONE
                  | NONE => NONE
                end
              else
                case IpAddr.fromString host of
                  SOME a => if IpAddr.version a = IpAddr.V4 then SOME (ip (a, p)) else NONE
                | NONE => NONE

  val fromString = fromStringWith (fn _ => NONE)

  fun rank (Ip _) = 0
    | rank (Unix _) = 1
    | rank (UnixAbstract _) = 2

  fun compare (Ip x, Ip y) =
        (case IpAddr.compare (#addr x, #addr y) of
           EQUAL =>
             (case Int.compare (#port x, #port y) of
                EQUAL => (case Word32.compare (#flow x, #flow y) of EQUAL => Word32.compare (#scope x, #scope y) | r => r)
              | r => r)
         | r => r)
    | compare (Unix x, Unix y) = String.compare (x, y)
    | compare (UnixAbstract x, UnixAbstract y) = String.compare (x, y)
    | compare (s, t) = Int.compare (rank s, rank t)
end
