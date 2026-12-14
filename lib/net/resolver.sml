(* Implements: NET_RESOLVER *)
structure NetResolver :> NET_RESOLVER =
struct
  datatype family = AnyFamily | OnlyV4 | OnlyV6
  type query = {host : string, family : family, deadline : NetDeadline.t}
  datatype resolver = Resolver of {name : string, lookup : query -> IpAddr.t list,
                                   reverse : IpAddr.t * NetDeadline.t -> string list}

  fun lower s = String.map Char.toLower s
  fun stripDot s = if size s > 0 andalso String.sub (s, size s - 1) = #"." then String.substring (s, 0, size s - 1) else s
  fun isLocalhost name =
    let val n = lower (stripDot name)
    in n = "localhost" orelse String.isSuffix ".localhost" n end

  fun fits (OnlyV4, a) = IpAddr.version a = IpAddr.V4
    | fits (OnlyV6, a) = IpAddr.version a = IpAddr.V6
    | fits (AnyFamily, _) = true
  fun notFound host = NetError.raiseKind (NetError.NameNotFound, "lookup " ^ host, NONE)
  fun distinct [] = []
    | distinct (x :: r) = x :: distinct (List.filter (fn y => y <> x) r)

  (* the address a name writes, brackets and zone allowed *)
  fun literal host =
    let
      val h = if size host >= 2 andalso String.sub (host, 0) = #"[" andalso String.sub (host, size host - 1) = #"]"
              then String.substring (host, 1, size host - 2) else host
      val h = case CharVector.findi (fn (_, c) => c = #"%") h of SOME (i, _) => String.substring (h, 0, i) | NONE => h
    in IpAddr.fromString h end

  fun lookup (Resolver {lookup = f, ...}, q as {host, family, ...} : query) =
    let
      val found =
        case literal host of
          SOME a => [a]
        | NONE =>
            if isLocalhost host then [IpAddr.loopbackV6, IpAddr.loopbackV4]
            else f q
      val wanted = distinct (List.filter (fn a => fits (family, a)) found)
    in if null wanted then notFound host else wanted end

  fun familyNumber AnyFamily = 0
    | familyNumber OnlyV4 = 1
    | familyNumber OnlyV6 = 2

  val system =
    Resolver {name = "system",
              lookup = fn {host, family, ...} =>
                #resolve (NetDriver.current ()) {host = host, family = familyNumber family, passive = false},
              reverse = fn (a, _) => #reverse (NetDriver.current ()) a}

  fun lookupHost host = lookup (system, {host = host, family = AnyFamily, deadline = NetDeadline.never})
  fun reverse (Resolver {reverse = f, ...}, a, d) = f (a, d)
  fun custom {name, lookup, reverse} = Resolver {name = name, lookup = lookup, reverse = reverse}

  fun static table =
    let
      val entries = List.map (fn (n, addrs) => (lower (stripDot n), addrs)) table
    in
      Resolver {name = "static",
                lookup = fn {host, ...} =>
                  (case List.find (fn (n, _) => n = lower (stripDot host)) entries of
                     SOME (_, addrs) => addrs
                   | NONE => notFound host),
                reverse = fn (a, _) => List.map #1 (List.filter (fn (_, addrs) => List.exists (fn b => b = a) addrs) entries)}
    end

  fun fallback (a as Resolver {name = na, ...}, b as Resolver {name = nb, ...}) =
    Resolver {name = na ^ "+" ^ nb,
              lookup = fn q => (lookup (a, q)
                                handle NetError.Error {kind = NetError.NameNotFound, ...} => lookup (b, q)),
              reverse = fn (x, d) => case reverse (a, x, d) of [] => reverse (b, x, d) | names => names}

  fun name (Resolver {name, ...}) = name

  fun servicePort (service, {udp}) =
    case Int.fromString service of
      SOME p => if p >= 0 andalso p <= 65535 andalso CharVector.all Char.isDigit service then SOME p else NONE
    | NONE =>
        (case NetServDB.getByName (service, SOME (if udp then "udp" else "tcp")) of
           SOME entry => SOME (NetServDB.port entry)
         | NONE => NONE)
        handle OS.SysErr _ => NONE

  fun hostName () = NetHostDB.getHostName ()
end
