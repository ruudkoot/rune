(* IpAddr: addresses of IPv4 as one 32-bit word and of IPv6 as four, with
   their text, their bytes and the IANA special-purpose registries.

   Implements: IP_ADDR *)
structure IpAddr :> IP_ADDR =
struct
  structure B = NetAddrBits
  structure T = NetAddrText

  datatype t = A4 of Word32.word | A6 of Word32.word * Word32.word * Word32.word * Word32.word
  datatype version = V4 | V6

  fun version (A4 _) = V4
    | version (A6 _) = V6

  (* ---- Making and taking apart *)

  fun w8 (b : Word8.word) = Word32.fromInt (Word8.toInt b)

  fun quad (a, b, c, d) : Word32.word =
    Word32.orb (Word32.orb (Word32.<< (a, 0w24), Word32.<< (b, 0w16)), Word32.orb (Word32.<< (c, 0w8), d))

  fun v4 (a, b, c, d) = A4 (quad (w8 a, w8 b, w8 c, w8 d))

  fun fromWord32 w = A4 w

  fun toWord32 (A4 w) = SOME w
    | toWord32 (A6 _) = NONE

  fun v6 ws = A6 ws

  fun toWords (A4 w) = (0w0, 0w0, 0wxFFFF, w)
    | toWords (A6 ws) = ws

  fun byteOf (w, k) = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, Word.fromInt (24 - 8 * k)), 0wxFF)))

  fun wordAt (v, i) =
    quad (w8 (Word8Vector.sub (v, i)), w8 (Word8Vector.sub (v, i + 1)),
          w8 (Word8Vector.sub (v, i + 2)), w8 (Word8Vector.sub (v, i + 3)))

  fun fromBytes v =
    case Word8Vector.length v of
      4 => SOME (A4 (wordAt (v, 0)))
    | 16 => SOME (A6 (wordAt (v, 0), wordAt (v, 4), wordAt (v, 8), wordAt (v, 12)))
    | _ => NONE

  fun wordsOf (A4 w) = [w]
    | wordsOf (A6 (a, b, c, d)) = [a, b, c, d]

  fun toBytes a =
    let val ws = Vector.fromList (wordsOf a)
    in Word8Vector.tabulate (4 * Vector.length ws, fn i => byteOf (Vector.sub (ws, i div 4), i mod 4)) end

  (* the eight groups of an IPv6 address *)
  fun groups (a, b, c, d) =
    Vector.fromList
      (List.concat (List.map (fn w => [Word32.toInt (Word32.>> (w, 0w16)), Word32.toInt (Word32.andb (w, 0wxFFFF))])
                             [a, b, c, d]))

  fun ofGroups g =
    let fun word i = Word32.orb (Word32.<< (Word32.fromInt (List.nth (g, 2 * i)), 0w16), Word32.fromInt (List.nth (g, 2 * i + 1)))
    in A6 (word 0, word 1, word 2, word 3) end

  (* ---- Text *)

  fun hex n = String.map Char.toLower (Int.fmt StringCvt.HEX n)

  fun pad4 s = CharVector.tabulate (4 - String.size s, fn _ => #"0") ^ s

  fun dotted w =
    String.concatWith "." (List.tabulate (4, fn k => Int.toString (Word8.toInt (byteOf (w, k)))))

  (* the longest run of zero groups, the first of the longest, of two or
     more: its first group and its length, or (~1, 0) *)
  fun longestZeros (g : int vector) =
    let
      fun better ((b, l), (b', l')) = if l' > l then (b', l') else (b, l)
      fun go (i, best, run as (base, len)) =
        if i = 8 then better (best, run)
        else if Vector.sub (g, i) = 0 then go (i + 1, best, if len = 0 then (i, 1) else (base, len + 1))
        else go (i + 1, better (best, run), (~1, 0))
      val (base, len) = go (0, (~1, 0), (~1, 0))
    in if len >= 2 then (base, len) else (~1, 0) end

  fun render6 (ws as (_, _, _, d)) =
    let
      val g = groups ws
      val (base, len) = longestZeros g
      (* the dotted tail of inet_ntop: an IPv4-compatible address (the run
         is the first six groups) or an IPv4-mapped one (the first five,
         then ffff) *)
      val tail = base = 0 andalso (len = 6 orelse (len = 5 andalso Vector.sub (g, 5) = 0xFFFF))
      val last = if tail then 6 else 8
      fun colon i = if i > 0 andalso i <> base + len then [":"] else []
      fun go i =
        if i = last then (if tail then colon i @ [dotted d] else [])
        else if i = base then "::" :: go (i + len)
        else colon i @ hex (Vector.sub (g, i)) :: go (i + 1)
    in String.concat (go 0) end

  fun toString (A4 w) = dotted w
    | toString (A6 ws) = render6 ws

  fun toExpandedString (A4 w) = dotted w
    | toExpandedString (A6 ws) = String.concatWith ":" (List.map (pad4 o hex) (Vector.foldr op :: [] (groups ws)))

  (* a decimal number of 0 to 255 without a leading zero, and what follows *)
  fun octet cs =
    let
      fun go (n, k, rest) =
        case rest of
          c :: more =>
            if T.isDigit c andalso k < 3 then go (n * 10 + (Char.ord c - Char.ord #"0"), k + 1, more)
            else if T.isDigit c then NONE
            else SOME (n, k, rest)
        | [] => SOME (n, k, rest)
    in
      case cs of
        #"0" :: c :: _ => if T.isDigit c then NONE else SOME (0, List.tl cs)
      | _ =>
          case go (0, 0, cs) of
            SOME (n, k, rest) => if k > 0 andalso n <= 255 then SOME (n, rest) else NONE
          | NONE => NONE
    end

  (* a strict dotted quad that is all of `cs` *)
  fun dottedQuad cs =
    let
      fun dot (#"." :: rest) = SOME rest
        | dot _ = NONE
      fun more (0, ns, []) = SOME (List.rev ns)
        | more (0, _, _) = NONE
        | more (k, ns, cs) =
            case (if k = 4 then SOME cs else dot cs) of
              NONE => NONE
            | SOME cs => (case octet cs of SOME (n, rest) => more (k - 1, n :: ns, rest) | NONE => NONE)
    in
      case more (4, [], cs) of
        SOME [a, b, c, d] => SOME (quad (Word32.fromInt a, Word32.fromInt b, Word32.fromInt c, Word32.fromInt d))
      | _ => NONE
    end

  (* one to four hexadecimal digits, and what follows *)
  fun group cs =
    let
      fun go (n, k, rest) =
        if k = 4 then SOME (n, rest)
        else
          case rest of
            c :: more => (case T.hexValue c of
                            SOME v => go (n * 16 + v, k + 1, more)
                          | NONE => if k = 0 then NONE else SOME (n, rest))
          | [] => if k = 0 then NONE else SOME (n, rest)
    in go (0, 0, cs) end

  (* The groups before a "::" and the text after it, or all the groups and
     NONE when there is no "::"; a quad takes the place of two groups and
     ends the text. As lib/basis/inet6sock.sml reads them, but for the
     quad, whose numbers have no leading zero here, as inet_pton's have
     none. *)
  fun parts (cs, acc) =
    case dottedQuad cs of
      SOME w => SOME (List.rev acc @ [Word32.toInt (Word32.>> (w, 0w16)), Word32.toInt (Word32.andb (w, 0wxFFFF))], NONE)
    | NONE =>
        case group cs of
          NONE => NONE
        | SOME (n, rest) =>
            case rest of
              [] => SOME (List.rev (n :: acc), NONE)
            | #":" :: #":" :: more => SOME (List.rev (n :: acc), SOME more)
            | #":" :: more => parts (more, n :: acc)
            | _ => NONE

  fun fromString6 s =
    let
      fun split (#":" :: #":" :: rest) = SOME ([], SOME rest)
        | split (#":" :: _) = NONE
        | split cs = parts (cs, [])
      fun after cs = case parts (cs, []) of SOME (back, NONE) => SOME back | _ => NONE
      fun joined (front, NONE) = if List.length front = 8 then SOME (ofGroups front) else NONE
        | joined (front, SOME rest) =
            case (if null rest then SOME [] else after rest) of
              NONE => NONE
            | SOME back =>
                let val fill = 8 - List.length front - List.length back
                in if fill < 1 then NONE else SOME (ofGroups (front @ List.tabulate (fill, fn _ => 0) @ back)) end
    in Option.mapPartial joined (split (String.explode s)) end

  fun fromString4 s = Option.map A4 (dottedQuad (String.explode s))

  fun fromString s =
    if CharVector.exists (fn c => c = #":") s then fromString6 s else fromString4 s

  fun scan getc src =
    let
      fun alphabet c = Char.isHexDigit c orelse c = #":" orelse c = #"."
      fun take (src, k, acc) =
        if k = 46 then List.rev acc
        else
          case getc src of
            SOME (c, rest) => if alphabet c then take (rest, k + 1, (c, rest) :: acc) else List.rev acc
          | NONE => List.rev acc
      val run = Vector.fromList (take (src, 0, []))
      val n = Vector.length run
      fun charAt i = #1 (Vector.sub (run, i))
      fun boundary i = i = n orelse not (Char.isHexDigit (charAt (i - 1)) andalso Char.isHexDigit (charAt i))
      fun try i =
        if i = 0 then NONE
        else if i <= 45 andalso boundary i then
          case fromString (CharVector.tabulate (i, charAt)) of
            SOME a => SOME (a, #2 (Vector.sub (run, i - 1)))
          | NONE => try (i - 1)
        else try (i - 1)
    in try n end

  (* A number of inet_aton: decimal, octal after "0", hexadecimal after
     "0x", or NONE; its value, which stops being exact past 2^32. *)
  fun legacyNumber s =
    let
      val n = String.size s
      val limit = IntInf.* (B.w16, B.w16)
      fun value (base, from) =
        if from >= n then NONE
        else
          let
            fun go (i, v) =
              if i = n then SOME v
              else
                case T.hexValue (String.sub (s, i)) of
                  SOME d => if d >= base then NONE
                            else go (i + 1, if IntInf.>= (v, limit) then v
                                            else IntInf.+ (IntInf.* (v, IntInf.fromInt base), IntInf.fromInt d))
                | NONE => NONE
          in go (from, IntInf.fromInt 0) end
    in
      if n >= 2 andalso String.sub (s, 0) = #"0" andalso (String.sub (s, 1) = #"x" orelse String.sub (s, 1) = #"X")
      then value (16, 2)
      else if n >= 1 andalso String.sub (s, 0) = #"0" then (if n = 1 then SOME (IntInf.fromInt 0) else value (8, 1))
      else value (10, 0)
    end

  fun fromLegacy4 s =
    let
      val fields = String.fields (fn c => c = #".") s
      val k = List.length fields
      fun bits n = IntInf.pow (IntInf.fromInt 2, n)
      fun numbers ([], acc) = SOME (List.rev acc)
        | numbers (f :: fs, acc) = case legacyNumber f of SOME v => numbers (fs, v :: acc) | NONE => NONE
    in
      if k < 1 orelse k > 4 then NONE
      else
        case numbers (fields, []) of
          NONE => NONE
        | SOME vs =>
            let
              val front = List.take (vs, k - 1)
              val last = List.last vs
              val lastBits = 8 * (5 - k)
            in
              if List.all (fn v => IntInf.< (v, bits 8)) front andalso IntInf.< (last, bits lastBits) then
                let
                  val total = List.foldl (fn (v, acc) => IntInf.+ (IntInf.* (acc, bits 8), v)) (IntInf.fromInt 0) front
                in SOME (A4 (B.infToWord (IntInf.+ (IntInf.* (total, bits lastBits), last)))) end
              else NONE
            end
    end

  fun fromStringLegacy s =
    if CharVector.exists (fn c => c = #":") s then fromString6 s else fromLegacy4 s

  fun toReverseName (A4 w) =
        String.concatWith "." (List.tabulate (4, fn k => Int.toString (Word8.toInt (byteOf (w, 3 - k))))) ^ ".in-addr.arpa"
    | toReverseName (A6 (a, b, c, d)) =
        let
          fun nibbles w = List.tabulate (8, fn k => hex (Word32.toInt (Word32.andb (Word32.>> (w, Word.fromInt (4 * k)), 0wxF))))
        in String.concatWith "." (List.concat (List.map nibbles [d, c, b, a])) ^ ".ip6.arpa" end

  (* ---- Well-known addresses *)

  val anyV4 = A4 0w0
  val anyV6 = A6 (0w0, 0w0, 0w0, 0w0)
  val loopbackV4 = A4 0wx7F000001
  val loopbackV6 = A6 (0w0, 0w0, 0w0, 0w1)
  val broadcast = A4 0wxFFFFFFFF

  (* ---- IPv4 inside IPv6 *)

  fun toMapped (A4 w) = A6 (0w0, 0w0, 0wxFFFF, w)
    | toMapped a = a

  fun unmap (A6 (0w0, 0w0, 0wxFFFF, w)) = A4 w
    | unmap a = a

  (* ---- The special-purpose registries *)

  type special = {network : t, length : int, name : string, rfc : string,
                  allocated : string, terminated : string option,
                  source : bool option, destination : bool option, forwardable : bool option,
                  globallyReachable : bool option, reservedByProtocol : bool option}

  fun bitsOf (A4 w) = (B.fromWord32 w, 32)
    | bitsOf (A6 ws) = (ws, 128)

  (* whether `a` is in the block of `net` and `len` *)
  fun within (a, net, len) =
    version a = version net
    andalso let val (x, width) = bitsOf a
                val (y, _) = bitsOf net
            in B.common (x, y, width) >= len end

  val T' = SOME true
  val F' = SOME false
  val NA = NONE

  fun row (network, length, name, rfc, allocated, terminated, (source, destination, forwardable, globallyReachable, reservedByProtocol)) : special =
    {network = network, length = length, name = name, rfc = rfc, allocated = allocated, terminated = terminated,
     source = source, destination = destination, forwardable = forwardable, globallyReachable = globallyReachable,
     reservedByProtocol = reservedByProtocol}

  fun ip4 (a, b, c, d) = v4 (Word8.fromInt a, Word8.fromInt b, Word8.fromInt c, Word8.fromInt d)

  (* The IANA IPv4 Special-Purpose Address Space registry, updated
     2026-12-08 (https://www.iana.org/assignments/iana-ipv4-special-registry),
     its columns Source, Destination, Forwardable, Globally Reachable and
     Reserved-by-Protocol in that order. *)
  val registry4 =
    [row (ip4 (0, 0, 0, 0), 8, "\"This network\"", "[RFC 791, Section 3.2]", "1981-09", NONE, (T', F', F', F', T')),
     row (ip4 (0, 0, 0, 0), 32, "\"This host on this network\"", "[RFC 1122, Section 3.2.1.3]", "1981-09", NONE, (T', F', F', F', T')),
     row (ip4 (10, 0, 0, 0), 8, "Private-Use", "[RFC 1918]", "1996-02", NONE, (T', T', T', F', F')),
     row (ip4 (100, 64, 0, 0), 10, "Shared Address Space", "[RFC 6598]", "2012-04", NONE, (T', T', T', F', F')),
     row (ip4 (127, 0, 0, 0), 8, "Loopback", "[RFC 1122, Section 3.2.1.3]", "1981-09", NONE, (F', F', F', F', T')),
     row (ip4 (169, 254, 0, 0), 16, "Link Local", "[RFC 3927]", "2005-05", NONE, (T', T', F', F', T')),
     row (ip4 (172, 16, 0, 0), 12, "Private-Use", "[RFC 1918]", "1996-02", NONE, (T', T', T', F', F')),
     row (ip4 (192, 0, 0, 0), 24, "IETF Protocol Assignments", "[RFC 6890, Section 2.1]", "2010-01", NONE, (F', F', F', F', F')),
     row (ip4 (192, 0, 0, 0), 29, "IPv4 Service Continuity Prefix", "[RFC 7335]", "2011-06", NONE, (T', T', T', F', F')),
     row (ip4 (192, 0, 0, 8), 32, "IPv4 dummy address", "[RFC 7600]; [RFC-ietf-intarea-v4-via-v6-12]", "2015-03", NONE,
          (T', F', F', F', F')),
     row (ip4 (192, 0, 0, 9), 32, "Port Control Protocol Anycast", "[RFC 7723]", "2015-10", NONE, (T', T', T', T', F')),
     row (ip4 (192, 0, 0, 10), 32, "Traversal Using Relays around NAT Anycast", "[RFC 8155]", "2017-02", NONE,
          (T', T', T', T', F')),
     row (ip4 (192, 0, 0, 170), 32, "NAT64/DNS64 Discovery", "[RFC 8880]; [RFC 7050, Section 2.2]", "2013-02", NONE,
          (F', F', F', F', T')),
     row (ip4 (192, 0, 0, 171), 32, "NAT64/DNS64 Discovery", "[RFC 8880]; [RFC 7050, Section 2.2]", "2013-02", NONE,
          (F', F', F', F', T')),
     row (ip4 (192, 0, 2, 0), 24, "Documentation (TEST-NET-1)", "[RFC 5737]", "2010-01", NONE, (F', F', F', F', F')),
     row (ip4 (192, 31, 196, 0), 24, "AS112-v4", "[RFC 7535]", "2014-12", NONE, (T', T', T', T', F')),
     row (ip4 (192, 52, 193, 0), 24, "AMT", "[RFC 7450]", "2014-12", NONE, (T', T', T', T', F')),
     row (ip4 (192, 88, 99, 0), 24, "Deprecated (6to4 Relay Anycast)", "[RFC 7526]", "2001-06", SOME "2015-03",
          (NA, NA, NA, NA, NA)),
     row (ip4 (192, 88, 99, 2), 32, "6a44-relay anycast address", "[RFC 6751]", "2012-10", NONE, (T', T', T', F', F')),
     row (ip4 (192, 168, 0, 0), 16, "Private-Use", "[RFC 1918]", "1996-02", NONE, (T', T', T', F', F')),
     row (ip4 (192, 175, 48, 0), 24, "Direct Delegation AS112 Service", "[RFC 7534]", "1996-01", NONE, (T', T', T', T', F')),
     row (ip4 (198, 18, 0, 0), 15, "Benchmarking", "[RFC 2544]", "1999-03", NONE, (T', T', T', F', F')),
     row (ip4 (198, 51, 100, 0), 24, "Documentation (TEST-NET-2)", "[RFC 5737]", "2010-01", NONE, (F', F', F', F', F')),
     row (ip4 (203, 0, 113, 0), 24, "Documentation (TEST-NET-3)", "[RFC 5737]", "2010-01", NONE, (F', F', F', F', F')),
     row (ip4 (240, 0, 0, 0), 4, "Reserved", "[RFC 1112, Section 4]", "1989-08", NONE, (F', F', F', F', T')),
     row (ip4 (255, 255, 255, 255), 32, "Limited Broadcast", "[RFC 8190]; [RFC 919, Section 7]", "1984-10", NONE,
          (F', T', F', F', T'))]

  (* The IANA IPv6 Special-Purpose Address Registry, updated 2025-10-09
     (https://www.iana.org/assignments/iana-ipv6-special-registry), its
     columns as those of IPv4. *)
  val registry6 =
    [row (A6 (0w0, 0w0, 0w0, 0w1), 128, "Loopback Address", "[RFC 4291]", "2006-02", NONE, (F', F', F', F', T')),
     row (A6 (0w0, 0w0, 0w0, 0w0), 128, "Unspecified Address", "[RFC 4291]", "2006-02", NONE, (T', F', F', F', T')),
     row (A6 (0w0, 0w0, 0wxFFFF, 0w0), 96, "IPv4-mapped Address", "[RFC 4291]", "2006-02", NONE, (F', F', F', F', T')),
     row (A6 (0wx0064FF9B, 0w0, 0w0, 0w0), 96, "IPv4-IPv6 Translat.", "[RFC 6052]", "2010-10", NONE, (T', T', T', T', F')),
     row (A6 (0wx0064FF9B, 0wx00010000, 0w0, 0w0), 48, "IPv4-IPv6 Translat.", "[RFC 8215]", "2017-06", NONE,
          (T', T', T', F', F')),
     row (A6 (0wx01000000, 0w0, 0w0, 0w0), 64, "Discard-Only Address Block", "[RFC 6666]", "2012-06", NONE,
          (T', T', T', F', F')),
     row (A6 (0wx01000000, 0wx00000001, 0w0, 0w0), 64, "Dummy IPv6 Prefix", "[RFC 9780]", "2025-04", NONE,
          (T', F', F', F', F')),
     row (A6 (0wx20010000, 0w0, 0w0, 0w0), 23, "IETF Protocol Assignments", "[RFC 2928]", "2000-09", NONE,
          (F', F', F', F', F')),
     row (A6 (0wx20010000, 0w0, 0w0, 0w0), 32, "TEREDO", "[RFC 4380]; [RFC 8190]", "2006-01", NONE, (T', T', T', NA, F')),
     row (A6 (0wx20010001, 0w0, 0w0, 0w1), 128, "Port Control Protocol Anycast", "[RFC 7723]", "2015-10", NONE,
          (T', T', T', T', F')),
     row (A6 (0wx20010001, 0w0, 0w0, 0w2), 128, "Traversal Using Relays around NAT Anycast", "[RFC 8155]", "2017-02", NONE,
          (T', T', T', T', F')),
     row (A6 (0wx20010001, 0w0, 0w0, 0w3), 128, "DNS-SD Service Registration Protocol Anycast", "[RFC 9665]", "2024-04",
          NONE, (T', T', T', T', F')),
     row (A6 (0wx20010002, 0w0, 0w0, 0w0), 48, "Benchmarking", "[RFC 5180]; [RFC Errata 1752]", "2008-04", NONE,
          (T', T', T', F', F')),
     row (A6 (0wx20010003, 0w0, 0w0, 0w0), 32, "AMT", "[RFC 7450]", "2014-12", NONE, (T', T', T', T', F')),
     row (A6 (0wx20010004, 0wx01120000, 0w0, 0w0), 48, "AS112-v6", "[RFC 7535]", "2014-12", NONE, (T', T', T', T', F')),
     row (A6 (0wx20010010, 0w0, 0w0, 0w0), 28, "Deprecated (previously ORCHID)", "[RFC 4843]", "2007-03", SOME "2014-03",
          (NA, NA, NA, NA, NA)),
     row (A6 (0wx20010020, 0w0, 0w0, 0w0), 28, "ORCHIDv2", "[RFC 7343]", "2014-07", NONE, (T', T', T', T', F')),
     row (A6 (0wx20010030, 0w0, 0w0, 0w0), 28, "Drone Remote ID Protocol Entity Tags (DETs) Prefix", "[RFC 9374]",
          "2022-12", NONE, (T', T', T', T', F')),
     row (A6 (0wx20010DB8, 0w0, 0w0, 0w0), 32, "Documentation", "[RFC 3849]", "2004-07", NONE, (F', F', F', F', F')),
     row (A6 (0wx20020000, 0w0, 0w0, 0w0), 16, "6to4", "[RFC 3056]", "2001-02", NONE, (T', T', T', NA, F')),
     row (A6 (0wx2620004F, 0wx80000000, 0w0, 0w0), 48, "Direct Delegation AS112 Service", "[RFC 7534]", "2011-05", NONE,
          (T', T', T', T', F')),
     row (A6 (0wx3FFF0000, 0w0, 0w0, 0w0), 20, "Documentation", "[RFC 9637]", "2024-07", NONE, (F', F', F', F', F')),
     row (A6 (0wx5F000000, 0w0, 0w0, 0w0), 16, "Segment Routing (SRv6) SIDs", "[RFC 9602]", "2024-04", NONE,
          (T', T', T', F', F')),
     row (A6 (0wxFC000000, 0w0, 0w0, 0w0), 7, "Unique-Local", "[RFC 4193]; [RFC 8190]", "2005-10", NONE, (T', T', T', F', F')),
     row (A6 (0wxFE800000, 0w0, 0w0, 0w0), 10, "Link-Local Unicast", "[RFC 4291]", "2006-02", NONE, (T', T', F', F', T'))]

  val registry = registry4 @ registry6

  (* the rows whose blocks hold `a`, the smallest first *)
  fun holding a =
    B.sort (fn (r : special, s : special) => Int.compare (#length s, #length r))
           (List.filter (fn r : special => within (a, #network r, #length r)) registry)

  fun special a = case holding a of r :: _ => SOME r | [] => NONE

  (* the first value of a column in the rows that hold `a` *)
  fun column (pick, default) a =
    case List.find (fn r => isSome (pick r)) (holding a) of
      SOME r => valOf (pick r)
    | NONE => default

  val isGlobal = column (fn r : special => #globallyReachable r, true)
  val isReserved = column (fn r : special => #reservedByProtocol r, false)

  fun inAny blocks a = List.exists (fn (net, len) => within (a, net, len)) blocks

  fun isUnspecified a = a = anyV4 orelse a = anyV6

  val isLoopback = inAny [(ip4 (127, 0, 0, 0), 8), (loopbackV6, 128)]

  val isPrivate = inAny [(ip4 (10, 0, 0, 0), 8), (ip4 (172, 16, 0, 0), 12), (ip4 (192, 168, 0, 0), 16),
                         (A6 (0wxFC000000, 0w0, 0w0, 0w0), 7)]

  val isLinkLocal = inAny [(ip4 (169, 254, 0, 0), 16), (A6 (0wxFE800000, 0w0, 0w0, 0w0), 10)]

  val isSharedAddressSpace = inAny [(ip4 (100, 64, 0, 0), 10)]

  val isDocumentation = inAny [(ip4 (192, 0, 2, 0), 24), (ip4 (198, 51, 100, 0), 24), (ip4 (203, 0, 113, 0), 24),
                               (A6 (0wx20010DB8, 0w0, 0w0, 0w0), 32), (A6 (0wx3FFF0000, 0w0, 0w0, 0w0), 20)]

  val isBenchmarking = inAny [(ip4 (198, 18, 0, 0), 15), (A6 (0wx20010002, 0w0, 0w0, 0w0), 48)]

  val isMulticast = inAny [(ip4 (224, 0, 0, 0), 4), (A6 (0wxFF000000, 0w0, 0w0, 0w0), 8)]

  fun isBroadcast a = a = broadcast

  fun multicastScope a =
    if not (isMulticast a) then NONE
    else
      case a of
        A6 (w, _, _, _) => SOME (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxF)))
      | A4 _ =>
          if inAny [(ip4 (224, 0, 0, 0), 24)] a then SOME 2
          else if inAny [(ip4 (239, 255, 0, 0), 16)] a then SOME 5
          else if inAny [(ip4 (239, 192, 0, 0), 14)] a then SOME 8
          else if inAny [(ip4 (239, 0, 0, 0), 8)] a then SOME 4
          else SOME 14

  (* ---- Order *)

  fun compare (A4 _, A6 _) = LESS
    | compare (A6 _, A4 _) = GREATER
    | compare (A4 x, A4 y) = Word32.compare (x, y)
    | compare (A6 x, A6 y) = B.compare (x, y)

  fun hash a =
    let
      fun mix (w, h) = Word32.xorb (Word32.* (h, 0w16777619), w)
      val start : Word32.word = case a of A4 _ => 0wx811C9DC5 | A6 _ => 0wx050C5D1F
    in Word.fromLarge (Word32.toLarge (List.foldl mix start (wordsOf a))) end

  fun succ (A4 w) = if w = 0wxFFFFFFFF then NONE else SOME (A4 (w + 0w1))
    | succ (A6 ws) = (case B.add (ws, B.one) of (_, true) => NONE | (x, false) => SOME (A6 x))

  fun pred (A4 w) = if w = 0w0 then NONE else SOME (A4 (w - 0w1))
    | pred (A6 ws) = if ws = B.zero then NONE else SOME (A6 (B.sub (ws, B.one)))
end
