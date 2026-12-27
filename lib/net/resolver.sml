(* Implements: NET_RESOLVER *)
structure NetResolver :> NET_RESOLVER =
struct
  datatype family = AnyFamily | OnlyV4 | OnlyV6
  type query = {host : string, family : family, deadline : NetDeadline.t}
  datatype resolver = Resolver of {name : string, lookup : query -> IpAddr.t list,
                                   reverse : IpAddr.t * NetDeadline.t -> string list}

  fun lower s = String.map Char.toLower s
  fun stripDot s = if size s > 0 andalso String.sub (s, size s - 1) = #"." then String.substring (s, 0, size s - 1) else s
  fun validLabels s =
    let
      val n = size s
      fun go (i, labelLen) =
        if i >= n then labelLen > 0 andalso labelLen <= 63
        else if String.sub (s, i) = #"." then
          labelLen > 0 andalso labelLen <= 63 andalso go (i + 1, 0)
        else
          let val c = String.sub (s, i)
          in c <> #"\000" andalso not (Char.isSpace c) andalso go (i + 1, labelLen + 1) end
    in n > 0 andalso n <= 253 andalso go (0, 0) end

  fun isLocalhost name =
    let val n = lower (stripDot name)
    in validLabels n andalso (n = "localhost" orelse (size n > 10 andalso String.isSuffix ".localhost" n)) end

  fun fits (OnlyV4, a) = IpAddr.version a = IpAddr.V4
    | fits (OnlyV6, a) = IpAddr.version a = IpAddr.V6
    | fits (AnyFamily, _) = true
  fun notFound host = NetError.raiseKind (NetError.NameNotFound, "lookup " ^ host, NONE)
  fun distinct [] = []
    | distinct (x :: r) = x :: distinct (List.filter (fn y => y <> x) r)

  (* the address a name writes, brackets and zone allowed for IPv6 only *)
  fun literal host =
    let
      val bracketed = size host >= 2 andalso String.sub (host, 0) = #"[" andalso String.sub (host, size host - 1) = #"]"
      val inner = if bracketed then String.substring (host, 1, size host - 2) else host
      val (addrPart, hasZone, validZone) =
        case CharVector.findi (fn (_, c) => c = #"%") inner of
          SOME (i, _) => (String.substring (inner, 0, i), true, i + 1 < size inner)
        | NONE => (inner, false, true)
    in
      if not validZone then NONE
      else
        case IpAddr.fromString addrPart of
          SOME a =>
            if (bracketed orelse hasZone) andalso IpAddr.version a <> IpAddr.V6 then NONE
            else SOME a
        | NONE => NONE
    end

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

  fun parsePort s =
    let
      val n = size s
      fun go (i, acc) =
        if i >= n then SOME acc
        else
          let val c = String.sub (s, i)
          in
            if Char.isDigit c then
              let val acc' = acc * 10 + (Char.ord c - Char.ord #"0")
              in if acc' > 65535 then NONE else go (i + 1, acc') end
            else NONE
          end
    in if n = 0 then NONE else go (0, 0) end

  fun servicePort (service, {udp}) =
    if size service > 0 andalso CharVector.all Char.isDigit service then parsePort service
    else
      (case NetServDB.getByName (service, SOME (if udp then "udp" else "tcp")) of
         SOME entry => SOME (NetServDB.port entry)
       | NONE => NONE)
      handle OS.SysErr _ => NONE

  fun hostName () = NetHostDB.getHostName ()
end
