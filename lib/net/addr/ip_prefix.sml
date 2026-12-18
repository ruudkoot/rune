(* IpPrefix: a prefix as its network address and its length, the bits of
   the address past the length kept zero.

   Implements: IP_PREFIX *)
structure IpPrefix :> IP_PREFIX =
struct
  structure B = NetAddrBits

  datatype t = P of IpAddr.t * int

  (* the bits of an address and how many there are *)
  fun bitsOf a =
    case IpAddr.toWord32 a of
      SOME w => (B.fromWord32 w, 32)
    | NONE => (IpAddr.toWords a, 128)

  fun ofBits (width, x : B.bits) = if width = 32 then IpAddr.fromWord32 (#4 x) else IpAddr.v6 x

  fun widthOf a = #2 (bitsOf a)

  (* the prefix of the first `len` bits of `x`, `len` within the width *)
  fun cut (x, width, len) = P (ofBits (width, B.andb (x, B.mask (width, len))), len)

  fun make (a, len) =
    let val (x, width) = bitsOf a
    in if len < 0 orelse len > width then NONE else SOME (cut (x, width, len)) end

  fun network (P (a, _)) = a
  fun length (P (_, len)) = len
  fun version (P (a, _)) = IpAddr.version a

  fun toString (P (a, len)) = IpAddr.toString a ^ "/" ^ Int.toString len

  fun read loose s =
    case NetAddrText.splitLast (s, #"/") of
      NONE => NONE
    | SOME (text, digits) =>
        case (IpAddr.fromString text, NetAddrText.decimal digits) of
          (SOME a, SOME n) =>
            if String.size digits > 1 andalso String.sub (digits, 0) = #"0" then NONE
            else if IntInf.> (n, IntInf.fromInt 128) then NONE
            else
              (case make (a, IntInf.toInt n) of
                 SOME (p as P (a', _)) => if loose orelse a = a' then SOME p else NONE
               | NONE => NONE)
        | _ => NONE

  val fromString = read false
  val fromStringLoose = read true

  fun contains (P (net, len), a) =
    IpAddr.version net = IpAddr.version a
    andalso let val (x, width) = bitsOf a
                val (y, _) = bitsOf net
            in B.common (x, y, width) >= len end

  fun subsumes (p as P (_, len), P (net, len')) = len <= len' andalso contains (p, net)

  fun overlaps (p, q) = subsumes (p, q) orelse subsumes (q, p)

  fun first (P (a, _)) = a

  fun last (P (a, len)) =
    let val (x, width) = bitsOf a
    in ofBits (width, B.orb (x, B.hostMask (width, len))) end

  fun netmask (P (a, len)) =
    let val width = widthOf a
    in ofBits (width, B.mask (width, len)) end

  fun size (P (a, len)) = IntInf.pow (IntInf.fromInt 2, widthOf a - len)

  fun split (P (a, len)) =
    let val (x, width) = bitsOf a
    in
      if len = width then NONE
      else SOME (P (a, len + 1), P (ofBits (width, B.orb (x, B.single (width, len))), len + 1))
    end

  fun supernet (P (a, len)) =
    if len = 0 then NONE
    else let val (x, width) = bitsOf a in SOME (cut (x, width, len - 1)) end

  fun compare (P (a, len), P (b, len')) =
    case IpAddr.compare (a, b) of
      EQUAL => Int.compare (len, len')
    | r => r

  fun fromRange (lo, hi) =
    if IpAddr.version lo <> IpAddr.version hi orelse IpAddr.compare (lo, hi) = GREATER then []
    else
      let
        val (x, width) = bitsOf lo
        val (y, _) = bitsOf hi
        (* the prefixes from x to y, x <= y, the last first *)
        fun go (x, acc) =
          let
            val gap = B.sub (y, x)
            (* the largest k with 2^k <= gap + 1, which is 2^128 at most *)
            val fits = if gap = B.mask (128, 128) then 128 else B.log2 (#1 (B.add (gap, B.one)))
            val k = Int.min (B.trailing (x, width), fits)
            val acc = P (ofBits (width, x), width - k) :: acc
            val top = #1 (B.add (x, B.sub (B.pow2 k, B.one)))
          in if top = y then List.rev acc else go (#1 (B.add (top, B.one)), acc) end
      in go (x, []) end

  (* the prefixes of one version, in order, with those inside others gone
     and pairs of halves joined *)
  fun aggregate1 ps =
    let
      fun outer ([], acc) = List.rev acc
        | outer (p :: rest, acc as q :: _) = outer (rest, if subsumes (q, p) then acc else p :: acc)
        | outer (p :: rest, []) = outer (rest, [p])
      (* whether `q` and `p` are the lower and the upper half of a prefix *)
      fun halves (q, p) =
        case Option.mapPartial split (supernet q) of
          SOME (lo, hi) => compare (lo, q) = EQUAL andalso compare (hi, p) = EQUAL
        | NONE => false
      fun push (p, q :: stack) =
            if halves (q, p) then push (valOf (supernet q), stack) else p :: q :: stack
        | push (p, []) = [p]
    in List.rev (List.foldl push [] (outer (B.sort compare ps, []))) end

  fun aggregate ps =
    let
      val (four, six) = List.partition (fn p => version p = IpAddr.V4) ps
    in aggregate1 four @ aggregate1 six end
end
