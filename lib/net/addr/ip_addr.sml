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

  fun toBytes (A4 w) = Word8Vector.tabulate (4, fn i => byteOf (w, i))
    | toBytes (A6 (a, b, c, d)) =
        Word8Vector.tabulate (16, fn i =>
          let val w = case i div 4 of 0 => a | 1 => b | 2 => c | _ => d
          in byteOf (w, i mod 4) end)

  (* the eight groups of an IPv6 address *)
  fun groups (a, b, c, d) =
    Vector.fromList
      (List.concat (List.map (fn w => [Word32.toInt (Word32.>> (w, 0w16)), Word32.toInt (Word32.andb (w, 0wxFFFF))])
                             [a, b, c, d]))

  fun ofGroups [g0, g1, g2, g3, g4, g5, g6, g7] =
        let
          fun w (hi, lo) = Word32.orb (Word32.<< (Word32.fromInt hi, 0w16), Word32.fromInt lo)
        in A6 (w (g0, g1), w (g2, g3), w (g4, g5), w (g6, g7)) end
    | ofGroups _ = raise Fail "IpAddr.ofGroups"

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

  (* a decimal number of 0 to 255 without a leading zero starting at `s[i]`,
     with `i < stop`, returning the value and the index after it *)
  fun octetAt (s, i, stop) =
    if i >= stop then NONE
    else
      let val c0 = String.sub (s, i)
      in
        if c0 = #"0" then
          if i + 1 < stop andalso T.isDigit (String.sub (s, i + 1)) then NONE
          else SOME (0, i + 1)
        else if T.isDigit c0 then
          let val d0 = Char.ord c0 - Char.ord #"0"
          in
            if i + 1 < stop andalso T.isDigit (String.sub (s, i + 1)) then
              let val n1 = d0 * 10 + (Char.ord (String.sub (s, i + 1)) - Char.ord #"0")
              in
                if i + 2 < stop andalso T.isDigit (String.sub (s, i + 2)) then
                  if i + 3 < stop andalso T.isDigit (String.sub (s, i + 3)) then NONE
                  else
                    let val n2 = n1 * 10 + (Char.ord (String.sub (s, i + 2)) - Char.ord #"0")
                    in if n2 <= 255 then SOME (n2, i + 3) else NONE end
                else SOME (n1, i + 2)
              end
            else SOME (d0, i + 1)
          end
        else NONE
      end

  (* a strict dotted quad covering `s[start..stop)` *)
  fun dottedQuadAt (s, start, stop) =
    if stop - start < 7 orelse stop - start > 15 then NONE
    else
      case octetAt (s, start, stop) of
        NONE => NONE
      | SOME (a, i1) =>
          if i1 >= stop orelse String.sub (s, i1) <> #"." then NONE
          else
            case octetAt (s, i1 + 1, stop) of
              NONE => NONE
            | SOME (b, i2) =>
                if i2 >= stop orelse String.sub (s, i2) <> #"." then NONE
                else
                  case octetAt (s, i2 + 1, stop) of
                    NONE => NONE
                  | SOME (c, i3) =>
                      if i3 >= stop orelse String.sub (s, i3) <> #"." then NONE
                      else
                        case octetAt (s, i3 + 1, stop) of
                          SOME (d, i4) =>
                            if i4 = stop then
                              SOME (quad (Word32.fromInt a, Word32.fromInt b, Word32.fromInt c, Word32.fromInt d))
                            else NONE
                        | NONE => NONE

  (* one to four hexadecimal digits starting at `s[i]` with `i < stop` *)
  fun groupAt (s, i, stop) =
    let
      fun go (j, n, k) =
        if k = 4 orelse j = stop then
          if k = 0 then NONE else SOME (n, j)
        else
          case T.hexValue (String.sub (s, j)) of
            SOME v => go (j + 1, n * 16 + v, k + 1)
          | NONE => if k = 0 then NONE else SOME (n, j)
    in go (i, 0, 0) end

  (* The groups before a "::" and the start index after it, or all the
     groups and NONE when there is no "::"; a quad takes the place of two
     groups and ends the text. *)
  fun partsAt (s, hasDot, i, stop, acc) =
    case (if hasDot then dottedQuadAt (s, i, stop) else NONE) of
      SOME w => SOME (List.rev acc @ [Word32.toInt (Word32.>> (w, 0w16)), Word32.toInt (Word32.andb (w, 0wxFFFF))], NONE)
    | NONE =>
        case groupAt (s, i, stop) of
          NONE => NONE
        | SOME (n, j) =>
            if j = stop then SOME (List.rev (n :: acc), NONE)
            else if String.sub (s, j) = #":" then
              if j + 1 < stop andalso String.sub (s, j + 1) = #":" then
                SOME (List.rev (n :: acc), SOME (j + 2))
              else partsAt (s, hasDot, j + 1, stop, n :: acc)
            else NONE

  fun fromString6 s =
    let val stop = String.size s
    in
      if stop < 2 orelse stop > 45 then NONE
      else
        let
          val hasDot = CharVector.exists (fn c => c = #".") s
          val split =
            if String.sub (s, 0) = #":" then
              if String.sub (s, 1) = #":" then SOME ([], SOME 2) else NONE
            else partsAt (s, hasDot, 0, stop, [])
          fun after i =
            if i = stop then SOME []
            else case partsAt (s, hasDot, i, stop, []) of SOME (back, NONE) => SOME back | _ => NONE
          fun joined (front, NONE) = if List.length front = 8 then SOME (ofGroups front) else NONE
            | joined (front, SOME restIdx) =
                case after restIdx of
                  NONE => NONE
                | SOME back =>
                    let val fill = 8 - List.length front - List.length back
                    in if fill < 1 then NONE else SOME (ofGroups (front @ List.tabulate (fill, fn _ => 0) @ back)) end
        in Option.mapPartial joined split end
    end

  fun fromString4 s = Option.map A4 (dottedQuadAt (s, 0, String.size s))

  fun fromString s =
    if String.size s > 45 then NONE
    else if CharVector.exists (fn c => c = #":") s then fromString6 s
    else fromString4 s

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

  (* A number of inet_aton in `s[lo..hi)`: decimal, octal after "0",
     hexadecimal after "0x", bounded at most by `limit`, or NONE. *)
  fun legacyNumber (s, lo, hi, limit : Word32.word) : Word32.word option =
    let
      fun parse (base, start) =
        if start >= hi then NONE
        else
          let
            val baseW = Word32.fromInt base
            val maxQ = Word32.div (limit, baseW)
            val maxR = Word32.mod (limit, baseW)
            fun go (i, v : Word32.word) =
              if i = hi then SOME v
              else
                case T.hexValue (String.sub (s, i)) of
                  SOME d =>
                    if d >= base then NONE
                    else
                      let val dW = Word32.fromInt d
                      in
                        if Word32.> (v, maxQ) orelse (v = maxQ andalso Word32.> (dW, maxR)) then NONE
                        else go (i + 1, Word32.+ (Word32.* (v, baseW), dW))
                      end
                | NONE => NONE
          in go (start, 0w0) end
      val len = hi - lo
    in
      if len >= 2 andalso String.sub (s, lo) = #"0"
         andalso (String.sub (s, lo + 1) = #"x" orelse String.sub (s, lo + 1) = #"X")
      then parse (16, lo + 2)
      else if len >= 1 andalso String.sub (s, lo) = #"0"
      then (if len = 1 then SOME 0w0 else parse (8, lo + 1))
      else parse (10, lo)
    end

  fun fromLegacy4 s =
    let
      val n = String.size s
      fun findDots (i, acc, k) =
        if i = n then SOME (List.rev acc)
        else if String.sub (s, i) = #"." then
          if k = 3 then NONE else findDots (i + 1, i :: acc, k + 1)
        else findDots (i + 1, acc, k)
    in
      if n = 0 then NONE
      else
        case findDots (0, [], 0) of
          NONE => NONE
        | SOME [] =>
            Option.map A4 (legacyNumber (s, 0, n, 0wxFFFFFFFF))
        | SOME [d0] =>
            (case (legacyNumber (s, 0, d0, 0wxFF), legacyNumber (s, d0 + 1, n, 0wxFFFFFF)) of
               (SOME a, SOME b) => SOME (A4 (Word32.orb (Word32.<< (a, 0w24), b)))
             | _ => NONE)
        | SOME [d0, d1] =>
            (case (legacyNumber (s, 0, d0, 0wxFF), legacyNumber (s, d0 + 1, d1, 0wxFF),
                   legacyNumber (s, d1 + 1, n, 0wxFFFF)) of
               (SOME a, SOME b, SOME c) =>
                 SOME (A4 (Word32.orb (Word32.orb (Word32.<< (a, 0w24), Word32.<< (b, 0w16)), c)))
             | _ => NONE)
        | SOME [d0, d1, d2] =>
            (case (legacyNumber (s, 0, d0, 0wxFF), legacyNumber (s, d0 + 1, d1, 0wxFF),
                   legacyNumber (s, d1 + 1, d2, 0wxFF), legacyNumber (s, d2 + 1, n, 0wxFF)) of
               (SOME a, SOME b, SOME c, SOME d) => SOME (A4 (quad (a, b, c, d)))
             | _ => NONE)
        | SOME _ => NONE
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

  (* Pre-sorted per-version tables (longest prefix first) with pre-computed
     masks so `special`, `isGlobal` and `isReserved` do not filter or sort on
     every call. *)
  fun byLengthDesc (r : special, s : special) = Int.compare (#length s, #length r)

  val registry4ByLen =
    List.map (fn r : special =>
                let val w = case #network r of A4 w => w | A6 _ => raise Fail "IpAddr.registry4"
                in (w, #4 (B.mask (32, #length r)), r) end)
             (B.sort byLengthDesc registry4)

  val registry6ByLen =
    List.map (fn r : special =>
                let val ws = case #network r of A6 ws => ws | A4 _ => raise Fail "IpAddr.registry6"
                in (ws, B.mask (128, #length r), r) end)
             (B.sort byLengthDesc registry6)

  fun match4 (w : Word32.word, (netW, maskW, _)) = Word32.andb (w, maskW) = netW

  fun match6 ((a, b, c, d), ((na, nb, nc, nd), (ma, mb, mc, md), _)) =
    Word32.andb (a, ma) = na andalso Word32.andb (b, mb) = nb
    andalso Word32.andb (c, mc) = nc andalso Word32.andb (d, md) = nd

  fun special (A4 w) = Option.map #3 (List.find (fn e => match4 (w, e)) registry4ByLen)
    | special (A6 ws) = Option.map #3 (List.find (fn e => match6 (ws, e)) registry6ByLen)

  (* the first value of a column in the rows that hold `a`, smallest block first *)
  fun column (pick, default) (A4 w) =
        (case List.find (fn e => match4 (w, e) andalso isSome (pick (#3 e))) registry4ByLen of
           SOME e => valOf (pick (#3 e))
         | NONE => default)
    | column (pick, default) (A6 ws) =
        (case List.find (fn e => match6 (ws, e) andalso isSome (pick (#3 e))) registry6ByLen of
           SOME e => valOf (pick (#3 e))
         | NONE => default)

  val isGlobal = column (fn r : special => #globallyReachable r, true)
  val isReserved = column (fn r : special => #reservedByProtocol r, false)

  fun isUnspecified a = a = anyV4 orelse a = anyV6

  fun isLoopback (A4 w) = Word32.andb (w, 0wxFF000000) = 0wx7F000000
    | isLoopback (A6 (0w0, 0w0, 0w0, 0w1)) = true
    | isLoopback (A6 _) = false

  fun isPrivate (A4 w) =
        Word32.andb (w, 0wxFF000000) = 0wx0A000000
        orelse Word32.andb (w, 0wxFFF00000) = 0wxAC100000
        orelse Word32.andb (w, 0wxFFFF0000) = 0wxC0A80000
    | isPrivate (A6 (w0, _, _, _)) = Word32.andb (w0, 0wxFE000000) = 0wxFC000000

  fun isLinkLocal (A4 w) = Word32.andb (w, 0wxFFFF0000) = 0wxA9FE0000
    | isLinkLocal (A6 (w0, _, _, _)) = Word32.andb (w0, 0wxFFC00000) = 0wxFE800000

  fun isSharedAddressSpace (A4 w) = Word32.andb (w, 0wxFFC00000) = 0wx64400000
    | isSharedAddressSpace (A6 _) = false

  fun isDocumentation (A4 w) =
        let val net = Word32.andb (w, 0wxFFFFFF00)
        in net = 0wxC0000200 orelse net = 0wxC6336400 orelse net = 0wxCB007100 end
    | isDocumentation (A6 (w0, _, _, _)) =
        w0 = 0wx20010DB8 orelse Word32.andb (w0, 0wxFFFFF000) = 0wx3FFF0000

  fun isBenchmarking (A4 w) = Word32.andb (w, 0wxFFFE0000) = 0wxC6120000
    | isBenchmarking (A6 (w0, w1, _, _)) = w0 = 0wx20010002 andalso Word32.andb (w1, 0wxFFFF0000) = 0w0

  fun isMulticast (A4 w) = Word32.andb (w, 0wxF0000000) = 0wxE0000000
    | isMulticast (A6 (w0, _, _, _)) = Word32.andb (w0, 0wxFF000000) = 0wxFF000000

  fun isBroadcast a = a = broadcast

  fun multicastScope (A6 (w0, _, _, _)) =
        if Word32.andb (w0, 0wxFF000000) = 0wxFF000000 then
          SOME (Word32.toInt (Word32.andb (Word32.>> (w0, 0w16), 0wxF)))
        else NONE
    | multicastScope (A4 w) =
        if Word32.andb (w, 0wxF0000000) <> 0wxE0000000 then NONE
        else if Word32.andb (w, 0wxFFFFFF00) = 0wxE0000000 then SOME 2
        else if Word32.andb (w, 0wxFFFF0000) = 0wxEFFF0000 then SOME 5
        else if Word32.andb (w, 0wxFFFC0000) = 0wxEFC00000 then SOME 8
        else if Word32.andb (w, 0wxFF000000) = 0wxEF000000 then SOME 4
        else SOME 14

  (* ---- Order *)

  fun compare (A4 _, A6 _) = LESS
    | compare (A6 _, A4 _) = GREATER
    | compare (A4 x, A4 y) = Word32.compare (x, y)
    | compare (A6 x, A6 y) = B.compare (x, y)

  fun hash a =
    let
      fun mix (h, w) = Word32.* (Word32.xorb (h, w), 0w16777619)
      fun finalize h =
        let
          val h = Word32.xorb (h, Word32.>> (h, 0w16))
          val h = Word32.* (h, 0wx85EBCA6B)
          val h = Word32.xorb (h, Word32.>> (h, 0w13))
          val h = Word32.* (h, 0wxC2B2AE35)
        in Word32.xorb (h, Word32.>> (h, 0w16)) end
      val h =
        case a of
          A4 w => mix (0wx811C9DC5, w)
        | A6 (w0, w1, w2, w3) => mix (mix (mix (mix (0wx050C5D1F, w0), w1), w2), w3)
    in Word.fromLarge (Word32.toLarge (finalize h)) end

  fun succ (A4 w) = if w = 0wxFFFFFFFF then NONE else SOME (A4 (w + 0w1))
    | succ (A6 ws) = (case B.add (ws, B.one) of (_, true) => NONE | (x, false) => SOME (A6 x))

  fun pred (A4 w) = if w = 0w0 then NONE else SOME (A4 (w - 0w1))
    | pred (A6 ws) = if ws = B.zero then NONE else SOME (A6 (B.sub (ws, B.one)))
end
