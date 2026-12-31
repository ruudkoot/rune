(* INet6Sock: the sockets of the Internet protocol version 6 (Rune's own, not
   of the specification). An address is the layer's encoding of it
   (RuneNetSys), which only this structure takes apart. *)
structure RuneINet6Sock =
struct
  local
    structure N = RuneNetSys
    val getOpt' = _prim "net_getopt" : int * int -> int
    val setOpt' = _prim "net_setopt" : int * int * int -> int
    abstype inet6' = Inet6Family with end
  in
    type inet6 = inet6'
    type 'sock_type sock = (inet6, 'sock_type) RuneSocket.sock
    type 'mode stream_sock = 'mode RuneSocket.stream sock
    type dgram_sock = RuneSocket.dgram sock
    type sock_addr = inet6 RuneSocket.sock_addr

    (* An address is its canonical text, so that two addresses written
       differently are one string and `=` compares addresses. Reading and
       writing are done here and not by the system, as `NetHostDB` does them
       for IPv4: then a host that compiles this library can run the checks
       even though it has no sockets. *)
    type in6_addr = string

    fun toString (a : in6_addr) = a

    local
      val digits = "0123456789abcdef"
      fun hex 0 = "0"
        | hex n =
            let fun go (0, acc) = acc
                  | go (k, acc) = go (Int.div (k, 16), String.str (String.sub (digits, Int.mod (k, 16))) ^ acc)
            in go (n, "") end
      fun digitOf c =
        if Char.isDigit c then SOME (Char.ord c - Char.ord #"0")
        else if c >= #"a" andalso c <= #"f" then SOME (Char.ord c - Char.ord #"a" + 10)
        else if c >= #"A" andalso c <= #"F" then SOME (Char.ord c - Char.ord #"A" + 10)
        else NONE
      (* up to four hexadecimal digits, and what is left *)
      fun group cs =
        let
          fun go (n, k, rest) =
            if k = 4 then SOME (n, rest)
            else
              case rest of
                c :: more => (case digitOf c of
                                SOME d => go (n * 16 + d, k + 1, more)
                              | NONE => if k = 0 then NONE else SOME (n, rest))
              | [] => if k = 0 then NONE else SOME (n, rest)
        in go (0, 0, cs) end
      (* a dotted quad, which fills the last two groups *)
      fun quad cs =
        let
          fun byte rest =
            let
              fun go (n, k, rest) =
                if k = 3 then (if n <= 255 then SOME (n, rest) else NONE)
                else
                  case rest of
                    c :: more => if Char.isDigit c then
                                   (* (inet_pton takes no 0 before another digit) *)
                                   if k > 0 andalso n = 0 then NONE
                                   else go (n * 10 + (Char.ord c - Char.ord #"0"), k + 1, more)
                                 else if k = 0 then NONE else SOME (n, rest)
                  | [] => if k = 0 then NONE else SOME (n, rest)
            in go (0, 0, rest) end
          fun dot (#"." :: rest) = SOME rest
            | dot _ = NONE
        in
          case byte cs of
            SOME (a, r1) =>
              (case Option.mapPartial byte (dot r1) of
                 SOME (b, r2) =>
                   (case Option.mapPartial byte (dot r2) of
                      SOME (c, r3) =>
                        (case Option.mapPartial byte (dot r3) of
                           SOME (d, []) => if a <= 255 andalso b <= 255 andalso c <= 255 andalso d <= 255
                                           then SOME [a * 256 + b, c * 256 + d] else NONE
                         | _ => NONE)
                    | NONE => NONE)
               | NONE => NONE)
          | NONE => NONE
        end
      (* the groups before a "::" and the text after it, or all the groups and
         NONE when there is no "::"; a "::" that ends the text leaves SOME [],
         which is not the same as no "::" at all *)
      fun parts cs =
        let
          fun go (cs, acc) =
            case quad cs of
              SOME two => SOME (List.rev acc @ two, NONE)
            | NONE =>
                case group cs of
                  NONE => NONE
                | SOME (n, rest) =>
                    (case rest of
                       [] => SOME (List.rev (n :: acc), NONE)
                     | #":" :: #":" :: more => SOME (List.rev (n :: acc), SOME more)
                     | #":" :: more => go (more, n :: acc)
                     | _ => NONE)
        in go (cs, []) end
      (* the groups after the "::", which may not have another *)
      fun after cs = case parts cs of SOME (back, NONE) => SOME back | _ => NONE
      (* glibc writes the dotted tail for a mapped or a compatible address,
         of which one whose seventh group is 0 too, as "::2", is none *)
      fun dotted (base, len, g : int list) =
        base = 0 andalso (len = 6 orelse (len = 5 andalso List.nth (g, 5) = 65535))
      (* the longest run of zero groups, leftmost on a tie, of two or more *)
      fun longestZeros g =
        let
          fun go (i, bestBase, bestLen, base, len) =
            if i = 8 then
              let val (b, l) = if len > bestLen then (base, len) else (bestBase, bestLen)
              in if l >= 2 then (b, l) else (~1, 0) end
            else if List.nth (g, i) = 0 then
              go (i + 1, bestBase, bestLen, if len = 0 then i else base, len + 1)
            else
              let val (b, l) = if len > bestLen then (base, len) else (bestBase, bestLen)
              in go (i + 1, b, l, ~1, 0) end
        in go (0, ~1, 0, ~1, 0) end
      fun render g =
        let
          val (base, len) = longestZeros g
          fun colon i = if i > 0 andalso not (base >= 0 andalso i = base + len) then [":"] else []
          fun tail i =
            if dotted (base, len, g) andalso i = 6 then
              colon 6 @
              [Int.toString (Int.div (List.nth (g, 6), 256)), ".", Int.toString (Int.mod (List.nth (g, 6), 256)),
               ".", Int.toString (Int.div (List.nth (g, 7), 256)), ".", Int.toString (Int.mod (List.nth (g, 7), 256))]
            else if i = 8 then []
            else if base = i then "::" :: tail (i + len)
            else colon i @ hex (List.nth (g, i)) :: tail (i + 1)
        in String.concat (tail 0) end
    in
      (* The forms of inet_pton: eight groups of up to four hexadecimal
         digits, at most one "::" for a run of zeros, and a dotted quad in
         place of the last two groups. A scope after "%" is not taken. *)
      fun groupsOf s =
        let
          val cs = String.explode s
          fun whole g = if List.length g = 8 then SOME g else NONE
          (* the groups before the "::", if the text begins with one *)
          fun split (#":" :: #":" :: rest) = SOME ([], SOME rest)
            | split (#":" :: _) = NONE
            | split cs = parts cs
          fun joined (front, NONE) = whole front
            | joined (front, SOME rest) =
                case (if rest = [] then SOME [] else after rest) of
                  NONE => NONE
                | SOME back =>
                    let val fill = 8 - List.length front - List.length back
                    in if fill < 1 then NONE
                       else whole (front @ List.tabulate (fill, fn _ => 0) @ back)
                    end
        in
          if s = "" then NONE else Option.mapPartial joined (split cs)
        end
      fun textOf g = render g
    end
    fun fromString s = Option.map textOf (groupsOf s)

    val inet6AF = RuneNet.familyFromInt N.inet6

    (* the family byte 6, the port, the flow information and the scope (0
       here), and the address's sixteen bytes (RuneNetSys) *)
    fun toAddr (host : in6_addr, port) : sock_addr =
      case groupsOf host of
        SOME g => RuneSocket.ofEncoding (String.concat (String.str (Char.chr 6) :: N.be16 port :: String.implode (List.tabulate (8, fn _ => Char.chr 0))
                                                  :: List.map N.be16 g))
      | NONE => raise N.invalid ()

    fun any port : sock_addr = toAddr ("::", port)

    fun fromAddr (address : sock_addr) =
      let val a = RuneSocket.encoding address
      in
        if size a <> 27 orelse N.byteOf (a, 0) <> 6 then raise N.invalid ()
        else (textOf (List.tabulate (8, fn i => N.u16 (a, 11 + 2 * i))), N.u16 (a, 1))
      end

    (* The datagram sockets of IPv6, which carry messages that may be lost or
       arrive out of order. *)
    structure UDP =
    struct
      fun socket () : dgram_sock = RuneSocket.socket (inet6AF, RuneSocket.SOCK.dgram)
      fun socket' protocol : dgram_sock = RuneSocket.socket' (inet6AF, RuneSocket.SOCK.dgram, protocol)
    end

    (* The stream sockets of IPv6, which carry a connection's bytes in order,
       and the one option of TCP itself, `TCP_NODELAY`. *)
    structure TCP =
    struct
      fun 'mode socket () : 'mode stream_sock = RuneSocket.socket (inet6AF, RuneSocket.SOCK.stream)
      fun 'mode socket' protocol : 'mode stream_sock =
        RuneSocket.socket' (inet6AF, RuneSocket.SOCK.stream, protocol)
      fun 'mode getNODELAY (s : 'mode stream_sock) = N.check (getOpt' (RuneSocket.handle' s, N.optNoDelay)) <> 0
      fun 'mode setNODELAY (s : 'mode stream_sock, v) =
        ignore (N.check (setOpt' (RuneSocket.handle' s, N.optNoDelay, if v then 1 else 0)))
    end
  end
end

(* INet6Sock: the sockets and addresses of IPv6, Rune's own and not part of
   the specification. The text of an address is written and read here, in
   SML, and the sockets are the system's.

   Implements: INET6_SOCK

   Status: extension *)
structure INet6Sock = RuneINet6Sock
