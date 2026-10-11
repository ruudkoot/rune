(* primimpl.sml -- the APPLY cases of the primitives of spec/prims.txt (6.4:
   the meaning of the basic values the library binds with `_prim "NAME"`),
   one implementation per name, which the generated table
   src/spec/prims_apply.sml (runespec --gen-apply, `make spec`) dispatches
   to by name, arity and class.  The classes are the census's: a `pure`
   primitive is a function of its arguments over the host's Basis (int and
   word as IntInf under reading int.width, 63 bits; Int64.int and
   Word64.word 64 bits; reals as the host's double, read and written as
   text by the exact arithmetic of RealText below, so that every host
   writes the same digits); a `state` primitive reads or writes the memory
   of the state threaded through rule 101 (reading 101.state: the engine
   leaves the state in Builtins.applyState and takes the new one from
   applyStateOut; an array is an address holding a vector value, a byte
   array an address holding a string, a real array an address holding a
   vector of reals, so that rules 99 and 100 and the state convention stay
   as written); an `os` primitive is routed to the host's Basis where that
   is deterministic and harmless (the standard streams, the command line,
   exit, the rounding mode, the error texts of the two conditions the oracle
   can be in) and otherwise raises Builtins.Unsupported NAME, which ends the
   run with an `oracle gap` error line (tests/spec/README.md).  An argument
   of the wrong shape is a Builtins.Undefined, as it is for the book's `=`.
   The values: an int is Int n, a word Con("word", [Int n]), a real
   Con("real", [Str text]), a char Con("char", [Int code]), a string
   Con("string", [Str s]), a vector Con("vector", elems), an array
   Con("array", [addr, Int length]), a byte array Con("bytes", [addr, Int
   length]), a real array Con("reals", [addr, Int length]); bool, option,
   order and lists are the constructors of the basis (Builtins). *)
structure RealText =
struct
  (* ---- the exact arithmetic of the host's doubles: a finite real is m * 2^e, read and written as decimal text
     without the host's own conversions, so that every build of runespec writes the same digits and reads the same
     values (docs/building.md, rule 4) ---- *)
  val zero = IntInf.fromInt 0
  val one = IntInf.fromInt 1
  val two = IntInf.fromInt 2
  val ten = IntInf.fromInt 10
  fun pow2 (n : int) : IntInf.int = IntInf.pow (two, n)
  fun pow10 (n : int) : IntInf.int = IntInf.pow (ten, n)
  fun bits (n : IntInf.int) : int = if IntInf.<= (n, zero) then 0 else IntInf.log2 n + 1     (* the length in bits of n > 0 *)
  fun isEven n = IntInf.mod (n, two) = zero

  val two53 = Real.fromManExp {man = 1.0, exp = 53}
  (* |r| = m * 2^e exactly, for a finite r; m is 0 for a zero, else in [2^52, 2^53) *)
  fun decompose (r : real) : IntInf.int * int =
    if Real.== (r, 0.0) then (zero, 0)
    else let val {man, exp} = Real.toManExp (Real.abs r)
         in (Real.toLargeInt IEEEReal.TO_NEAREST (Real.* (man, two53)), exp - 53) end
  (* m * 2^e as a real: exact when m has at most 53 bits and the value is representable *)
  fun compose (neg : bool, m : IntInf.int, e : int) : real =
    let val r = Real.fromManExp {man = Real.fromLargeInt m, exp = e}
    in if neg then Real.~ r else r end

  (* round the integer N to n decimal digits of precision... the general rounding of a rational to a power of two:
     N / D, rounded to nearest-even, as Q * 2^g with Q of at most prec bits, the granularity never below 2^gmin, and
     infinity (NONE) when the value reaches 2^emax; N > 0, D > 0 *)
  fun roundRational (N : IntInf.int, D : IntInf.int, prec : int, gmin : int, emax : int) : (IntInf.int * int) option =
    let
      fun quotAt (g : int) : IntInf.int * IntInf.int * IntInf.int =     (* (Q, R, D') with N / D / 2^g = Q + R / D' *)
        if g >= 0 then let val d = IntInf.* (D, pow2 g) in (IntInf.div (N, d), IntInf.mod (N, d), d) end
        else let val n = IntInf.* (N, pow2 (~g)) in (IntInf.div (n, D), IntInf.mod (n, D), D) end
      val g0 = bits N - bits D - prec
      val g1 = (case quotAt g0 of (q, _, _) => if IntInf.>= (q, pow2 prec) then g0 + 1 else if IntInf.< (q, pow2 (prec - 1)) then g0 - 1 else g0)
      val g2 = (case quotAt g1 of (q, _, _) => if IntInf.>= (q, pow2 prec) then g1 + 1 else g1)
      val g = Int.max (g2, gmin)
      val (q, r, d) = quotAt g
      val twice = IntInf.* (r, two)
      val q = if IntInf.> (twice, d) orelse (twice = d andalso not (isEven q)) then IntInf.+ (q, one) else q
      val (q, g) = if IntInf.>= (q, pow2 prec) then (IntInf.div (q, two), g + 1) else (q, g)
    in if bits q + g > emax then NONE else SOME (q, g) end
  (* the binary64 and binary32 formats: precision, the exponent of the smallest unit, the exponent the value must stay below *)
  val double = (53, ~1074, 1024)
  val single = (24, ~149, 128)
  fun roundTo ((prec, gmin, emax), neg, N, D) : real =
    if N = zero then (if neg then Real.~ 0.0 else 0.0)
    else (case roundRational (N, D, prec, gmin, emax) of
            SOME (q, g) => compose (neg, q, g)
          | NONE => if neg then Real.negInf else Real.posInf)

  (* ---- reading a numeral: C's syntax ([-+]digits[.digits][e[-+]digits], also ~ for the minus and E), the special
     values inf, infinity and nan; NONE when the text is not a numeral ---- *)
  fun parseWith (fmt, s : string) : real option =
    let
      val n = String.size s
      fun at i = if i < n then String.sub (s, i) else #"\000"
      fun digits (i, acc : IntInf.int, cnt) =
        if Char.isDigit (at i) then digits (i + 1, IntInf.+ (IntInf.* (acc, ten), IntInf.fromInt (Char.ord (at i) - 48)), cnt + 1) else (i, acc, cnt)
      val (i, neg) = (case at 0 of #"-" => (1, true) | #"~" => (1, true) | #"+" => (1, false) | _ => (0, false))
      fun lowerFrom j = String.map Char.toLower (String.extract (s, j, NONE))
      val rest = lowerFrom i
    in
      if String.isPrefix "inf" rest then SOME (if neg then Real.negInf else Real.posInf)
      else if String.isPrefix "nan" rest then SOME (Real.posInf - Real.posInf)
      else
        let
          val (j, ip, ic) = digits (i, zero, 0)
          val (k, m, fc) = if at j = #"." then digits (j + 1, ip, 0) else (j, ip, 0)
        in
          if ic + fc = 0 then NONE
          else
            let
              val (ex : int, _) =
                if at k = #"e" orelse at k = #"E" then
                  let val (l, eneg) = (case at (k + 1) of #"-" => (k + 2, true) | #"~" => (k + 2, true) | #"+" => (k + 2, false) | _ => (k + 1, false))
                      val (l', ev, ec) = digits (l, zero, 0)
                  in if ec = 0 then (0, k)
                     else let val v = if IntInf.> (ev, IntInf.fromInt 1000000) then 1000000 else IntInf.toInt ev
                          in (if eneg then ~v else v, l') end
                  end
                else (0, k)
              val q = ex - fc
            in
              if m = zero then SOME (if neg then Real.~ 0.0 else 0.0)
              else if q >= 0 then SOME (roundTo (fmt, neg, IntInf.* (m, pow10 q), one))
              else SOME (roundTo (fmt, neg, m, pow10 (~q)))
            end
        end
    end
  fun parse s = parseWith (double, s)
  fun parseSingle s = parseWith (single, s)

  (* ---- writing: the exact decimal expansion of m * 2^e is the digits D with the value 0.D * 10^p ---- *)
  fun decimal (m : IntInf.int, e : int) : IntInf.int * int * int =     (* (D as an integer, its number of digits, p) *)
    if e >= 0 then let val d = IntInf.* (m, pow2 e) val s = IntInf.toString d in (d, String.size s, String.size s) end
    else let val d = IntInf.* (m, IntInf.pow (IntInf.fromInt 5, ~e)) val s = IntInf.toString d in (d, String.size s, String.size s + e) end
  (* D scaled to exactly n digits (n >= 1) and rounded half-even: the digits and the carry into one more digit *)
  fun scaleRound (d : IntInf.int, len : int, n : int) : IntInf.int * bool =
    let val k = n - len
        val q = if k >= 0 then IntInf.* (d, pow10 k)
                else let val p = pow10 (~k) val q = IntInf.div (d, p) val r = IntInf.mod (d, p) val twice = IntInf.* (r, two)
                     in if IntInf.> (twice, p) orelse (twice = p andalso not (isEven q)) then IntInf.+ (q, one) else q end
    in if IntInf.>= (q, pow10 n) then (IntInf.div (q, ten), true) else (q, false) end
  fun padLeft (s, n) = if String.size s >= n then s else String.implode (List.tabulate (n - String.size s, fn _ => #"0")) ^ s
  fun expText (x : int) = (if x < 0 then "-" else "+") ^ padLeft (Int.toString (Int.abs x), 2)

  (* C's %.ne of a finite non-negative value: the digits and the decimal exponent, and the text *)
  fun sciDigits (m : IntInf.int, e : int, n : int) : string * int =
    if m = zero then (padLeft ("", n + 1), 0)
    else let val (d, len, p) = decimal (m, e)
             val (q, carry) = scaleRound (d, len, n + 1)
         in (padLeft (IntInf.toString q, n + 1), (if carry then p + 1 else p) - 1) end
  fun fmtE (r : real, n : int) : string =
    if Real.isNan r then "nan" else if not (Real.isFinite r) then (if Real.< (r, 0.0) then "-inf" else "inf")
    else let val (m, e) = decompose r
             val (ds, x) = sciDigits (m, e, n)
             val body = if n = 0 then ds else String.substring (ds, 0, 1) ^ "." ^ String.extract (ds, 1, NONE)
         in (if Real.signBit r then "-" else "") ^ body ^ "e" ^ expText x end
  (* C's %.nf *)
  fun fmtF (r : real, n : int) : string =
    if Real.isNan r then "nan" else if not (Real.isFinite r) then (if Real.< (r, 0.0) then "-inf" else "inf")
    else
      let val (m, e) = decompose r
          val scaled = if m = zero then zero
                       else let val (d, len, p) = decimal (m, e)
                                (* the value times 10^n, rounded to an integer: D has len digits and the value is 0.D * 10^p *)
                                val k = n + p - len
                            in if k >= 0 then IntInf.* (d, pow10 k)
                               else let val pw = pow10 (~k) val q = IntInf.div (d, pw) val rm = IntInf.mod (d, pw) val twice = IntInf.* (rm, two)
                                    in if IntInf.> (twice, pw) orelse (twice = pw andalso not (isEven q)) then IntInf.+ (q, one) else q end
                            end
          val s = padLeft (IntInf.toString scaled, n + 1)
          val whole = String.substring (s, 0, String.size s - n)
          val frac = String.extract (s, String.size s - n, NONE)
      in (if Real.signBit r then "-" else "") ^ whole ^ (if n = 0 then "" else "." ^ frac) end

  (* the midpoints to the neighbouring doubles of m * 2^e (m in [2^52, 2^53)): the value is M * 2^u; its upper midpoint
     (2M + 1) * 2^(u - 1), its lower (2M - 1) * 2^(u - 1), or (4M - 1) * 2^(u - 2) when M is 2^52 and the value is above
     the smallest normal number *)
  fun compareScaled (n1 : IntInf.int, t1 : int, f1 : int, n2 : IntInf.int, t2 : int, f2 : int) : order =     (* n1 * 10^t1 * 2^f1 vs n2 * 10^t2 * 2^f2 *)
    let val a = Int.max (0, Int.max (~t1, ~t2)) val b = Int.max (0, Int.max (~f1, ~f2))
        val l = IntInf.* (IntInf.* (n1, pow10 (t1 + a)), pow2 (f1 + b))
        val r = IntInf.* (IntInf.* (n2, pow10 (t2 + a)), pow2 (f2 + b))
    in IntInf.compare (l, r) end
  fun roundTrips (m : IntInf.int, e : int, cand : IntInf.int, q : int) : bool =     (* cand * 10^q reads back as m * 2^e *)
    let val u = Int.max (e, ~1074)
        val mm = if e >= u then IntInf.* (m, pow2 (e - u)) else IntInf.div (m, pow2 (u - e))
        val even = isEven mm
        val (hiN, hiF) = (IntInf.+ (IntInf.* (mm, two), one), u - 1)
        val (loN, loF) = if mm = pow2 52 andalso e > ~1074 then (IntInf.- (IntInf.* (mm, IntInf.fromInt 4), one), u - 2)
                         else (IntInf.- (IntInf.* (mm, two), one), u - 1)
        val ch = compareScaled (cand, q, 0, hiN, 0, hiF)
        val cl = compareScaled (cand, q, 0, loN, 0, loF)
    in (ch = LESS orelse (ch = EQUAL andalso even)) andalso (cl = GREATER orelse (cl = EQUAL andalso even)) end
  (* the VM's real_shortest: %.ke for the least k whose text reads back as the value *)
  fun shortest (r : real) : string =
    if Real.isNan r orelse not (Real.isFinite r) orelse Real.== (r, 0.0) then fmtE (r, 0)
    else
      let val (m, e) = decompose r
          fun try k =
            if k >= 16 then fmtE (r, 16)
            else let val (ds, x) = sciDigits (m, e, k)
                 in if roundTrips (m, e, valOf (IntInf.fromString ds), x - k) then fmtE (r, k) else try (k + 1) end
      in try 0 end

  (* the VM's real_to_string (runtime/prims.c, format_real): C's %.12g, ~ for the minus, E for the exponent without
     its sign when positive and its leading zeros, and a fractional part or an exponent always *)
  fun toString (r : real) : string =
    if Real.isNan r then "nan" else if not (Real.isFinite r) then (if Real.< (r, 0.0) then "~inf" else "inf")
    else
      let
        val (m, e) = decompose r
        val neg = Real.signBit r
        val (ds, x) = sciDigits (m, e, 11)                 (* 12 significant digits *)
        fun stripZeros s = let fun go i = if i > 0 andalso String.sub (s, i - 1) = #"0" then go (i - 1) else i in String.substring (s, 0, go (String.size s)) end
        val body =
          if x < ~4 orelse x >= 12 then
            let val frac = stripZeros (String.extract (ds, 1, NONE))
            in String.substring (ds, 0, 1) ^ (if frac = "" then "" else "." ^ frac) ^ "E" ^ (if x < 0 then "~" else "") ^ Int.toString (Int.abs x) end
          else if x >= 0 then
            let val whole = String.substring (ds, 0, x + 1) val frac = stripZeros (String.extract (ds, x + 1, NONE))
            in whole ^ "." ^ (if frac = "" then "0" else frac) end
          else "0." ^ String.implode (List.tabulate (~x - 1, fn _ => #"0")) ^ stripZeros ds
      in (if neg then "~" else "") ^ body end

  (* ---- the IEEE 754 binary64 bit pattern ---- *)
  fun toBits (r : real) : IntInf.int =
    let val sign = if Real.signBit r then pow2 63 else zero
    in if Real.isNan r then IntInf.+ (sign, IntInf.fromInt 0x7FF8 * pow2 48)
       else if not (Real.isFinite r) then IntInf.+ (sign, IntInf.* (IntInf.fromInt 0x7FF, pow2 52))
       else let val (m, e) = decompose r
            in if m = zero then sign
               else let val biased = e + 52 + 1023
                    in if biased >= 1 then IntInf.+ (sign, IntInf.+ (IntInf.* (IntInf.fromInt biased, pow2 52), IntInf.- (m, pow2 52)))
                       else IntInf.+ (sign, IntInf.div (m, pow2 (1 - biased)))
                    end
            end
    end
  fun fromBits (w : IntInf.int) : real =
    let val neg = IntInf.>= (w, pow2 63)
        val w = IntInf.mod (w, pow2 63)
        val biased = IntInf.toInt (IntInf.div (w, pow2 52))
        val frac = IntInf.mod (w, pow2 52)
    in if biased = 2047 then (if frac = zero then (if neg then Real.negInf else Real.posInf) else Real.posInf - Real.posInf)
       else if biased = 0 then compose (neg, frac, ~1074)
       else compose (neg, IntInf.+ (frac, pow2 52), biased - 1075)
    end
  fun nextAfter (x : real, t : real) : real =
    if Real.isNan x orelse Real.isNan t then x + t
    else if Real.== (x, t) then t
    else if Real.== (x, 0.0) then compose (Real.< (t, 0.0), one, ~1074)
    else let val b = toBits x
             val up = (Real.> (t, x)) = (Real.> (x, 0.0))       (* away from zero *)
         in fromBits (if up then IntInf.+ (b, one) else IntInf.- (b, one)) end
  (* the value rounded to binary32, as a double *)
  fun toSingle (r : real) : real =
    if Real.isNan r orelse not (Real.isFinite r) orelse Real.== (r, 0.0) then r
    else let val (m, e) = decompose r
         in if e >= 0 then roundTo (single, Real.signBit r, IntInf.* (m, pow2 e), one) else roundTo (single, Real.signBit r, m, pow2 (~e)) end
  (* the integer nearest to a finite real under a rounding mode, exactly *)
  fun toInteger (mode : IEEEReal.rounding_mode, r : real) : IntInf.int =
    let val (m, e) = decompose r
        val neg = Real.signBit r
    in if e >= 0 then let val v = IntInf.* (m, pow2 e) in if neg then IntInf.~ v else v end
       else let val p = pow2 (~e) val q = IntInf.div (m, p) val rm = IntInf.mod (m, p) val twice = IntInf.* (rm, two)
                val up = (case mode of
                            IEEEReal.TO_NEAREST => IntInf.> (twice, p) orelse (twice = p andalso not (isEven q))
                          | IEEEReal.TO_ZERO => false
                          | IEEEReal.TO_POSINF => rm <> zero andalso not neg
                          | IEEEReal.TO_NEGINF => rm <> zero andalso neg)
                val v = if up then IntInf.+ (q, one) else q
            in if neg then IntInf.~ v else v end
    end
  (* C's round: half away from zero, as a real *)
  fun roundAway (r : real) : real =
    if Real.isNan r orelse not (Real.isFinite r) then r
    else let val (m, e) = decompose r
         in if e >= 0 then r
            else let val p = pow2 (~e) val q = IntInf.div (m, p) val rm = IntInf.mod (m, p)
                     val v = if IntInf.>= (IntInf.* (rm, two), p) then IntInf.+ (q, one) else q
                 in Real.copySign (Real.fromLargeInt v, r) end
         end
end

structure PrimImpl =
struct
  open Term
  structure B = Builtins
  structure R = RealText

  exception Unsupported = B.Unsupported
  fun undefined what = raise B.Undefined what

  (* ---- the values ---- *)
  fun packet e = Con ("Pack", [e])
  fun en n = (case findExName n of SOME e => e | NONE => undefined ("exception " ^ n ^ " is not in the initial basis"))
  fun raisePacket n = packet (en n)
  fun intOf v : IntInf.int = case deref v of Int n => n | _ => undefined "int"
  fun strOf v = case deref v of Con ("string", [Str s]) => s | _ => undefined "string"
  fun realOf v = case deref v of Con ("real", [Str r]) => (case R.parse r of SOME x => x | NONE => undefined "real") | _ => undefined "real"
  fun wordOf v : IntInf.int = case deref v of Con ("word", [Int n]) => n | _ => undefined "word"
  fun charOf v : IntInf.int = case deref v of Con ("char", [Int n]) => n | _ => undefined "char"
  fun boolOf v = case deref v of Str "true" => true | Str "false" => false | _ => undefined "bool"
  fun smallInt v : int = IntInf.toInt (intOf v) handle Overflow => undefined "int (too large for the host)"
  fun vInt (n : IntInf.int) = Int n
  val vBool = B.vBool
  val vString = B.vString
  val vWord = B.vWord
  fun vChar (c : IntInf.int) = Con ("char", [Int c])
  fun vReal (r : real) = B.vReal (R.shortest r)          (* the text every host reads back to the same double *)
  val vUnit = B.vUnit
  val vList = B.vList
  val listOf = B.listOf
  fun vOption NONE = Str "NONE" | vOption (SOME v) = Con ("tuple", [Str "SOME", v])
  fun orderVal ord = Str (case ord of LESS => "LESS" | EQUAL => "EQUAL" | GREATER => "GREATER")
  fun vVector (vs : term list) = Con ("vector", vs)
  fun vectorOf v = case deref v of Con ("vector", vs) => vs | _ => undefined "vector"
  fun strElems s = List.map (fn c => vChar (IntInf.fromInt (Char.ord c))) (String.explode s)
  fun arg1 f = fn [v] => f v | _ => undefined "arity"
  fun arg2 f = fn [a, b] => f (a, b) | _ => undefined "arity"
  fun arg3 f = fn [a, b, c] => f (a, b, c) | _ => undefined "arity"
  fun arg5 f = fn [a, b, c, d, e] => f (a, b, c, d, e) | _ => undefined "arity"

  (* ---- int and word under reading int.width: 63 bits; Int64.int and Word64.word: 64 ---- *)
  val maxInt64 = IntInf.- (two63, one)
  val minInt64 = IntInf.~ two63
  val two64 = IntInf.* (two63, IntInf.fromInt 2)
  fun inRange (r : IntInf.int) = not (IntInf.> (r, maxInt63) orelse IntInf.< (r, minInt63))
  fun inRange64 (r : IntInf.int) = not (IntInf.> (r, maxInt64) orelse IntInf.< (r, minInt64))
  fun checked (r : IntInf.int) : term = if inRange r then Int r else raisePacket "Overflow"
  fun checked64 (r : IntInf.int) : term = if inRange64 r then Int r else raisePacket "Overflow"
  fun intOp f = arg2 (fn (x, y) => checked (f (intOf x, intOf y)))
  fun intDivOp f = arg2 (fn (x, y) => if intOf y = zero then raisePacket "Div" else checked (f (intOf x, intOf y)))
  fun intCmp f = arg2 (fn (x, y) => vBool (f (intOf x, intOf y)))
  fun int64Op f = arg2 (fn (x, y) => checked64 (f (intOf x, intOf y)))
  fun int64DivOp f = arg2 (fn (x, y) => if intOf y = zero then raisePacket "Div" else checked64 (f (intOf x, intOf y)))
  fun wrapWord (n : IntInf.int) = IntInf.mod (n, two63)
  fun wrapWord64 (n : IntInf.int) = IntInf.mod (n, two64)
  fun wordOp f = arg2 (fn (x, y) => vWord (wrapWord (f (wordOf x, wordOf y))))
  fun wordDivOp f = arg2 (fn (x, y) => if wordOf y = zero then raisePacket "Div" else vWord (wrapWord (f (wordOf x, wordOf y))))
  fun wordCmp f = arg2 (fn (x, y) => vBool (f (wordOf x, wordOf y)))
  fun word64Op f = arg2 (fn (x, y) => vWord (wrapWord64 (f (wordOf x, wordOf y))))
  fun word64DivOp f = arg2 (fn (x, y) => if wordOf y = zero then raisePacket "Div" else vWord (wrapWord64 (f (wordOf x, wordOf y))))
  fun shiftAmount (y : IntInf.int) : int option = if IntInf.>= (y, IntInf.fromInt 64) then NONE else SOME (IntInf.toInt y)
  fun shiftLeft (x, y, wrap) = (case shiftAmount y of SOME k => vWord (wrap (IntInf.* (x, R.pow2 k))) | NONE => vWord zero)
  fun shiftRight (x, y) = (case shiftAmount y of SOME k => vWord (IntInf.div (x, R.pow2 k)) | NONE => vWord zero)
  (* the signed reading of a word of 63 or 64 bits *)
  fun signed (w : IntInf.int, half : IntInf.int, whole : IntInf.int) = if IntInf.>= (w, half) then IntInf.- (w, whole) else w
  fun intToString (i : IntInf.int) = IntInf.toString i
  fun wordToString (w : IntInf.int) = hexString w
  (* the VM's int_from_string: blanks, ~ or - or +, digits; Overflow beyond the range *)
  fun intFromString (s : string, ok : IntInf.int -> bool) : term =
    let val n = String.size s
        fun at i = if i < n then String.sub (s, i) else #"\000"
        fun skip i = if at i = #" " orelse at i = #"\t" orelse at i = #"\n" orelse at i = #"\r" then skip (i + 1) else i
        val i = skip 0
        val (i, neg) = (case at i of #"~" => (i + 1, true) | #"-" => (i + 1, true) | #"+" => (i + 1, false) | _ => (i, false))
        fun digits (i, acc) = if Char.isDigit (at i) then digits (i + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), IntInf.fromInt (Char.ord (at i) - 48))) else acc
    in if Char.isDigit (at i) then let val v = digits (i, zero) val v = if neg then IntInf.~ v else v in if ok v then vOption (SOME (Int v)) else raisePacket "Overflow" end
       else vOption NONE end

  (* ---- reals ---- *)
  fun realOp f = arg2 (fn (x, y) => vReal (f (realOf x, realOf y)))
  fun realCmp f = arg2 (fn (x, y) => vBool (f (realOf x, realOf y)))
  fun realFn f = arg1 (fn x => vReal (f (realOf x)))
  (* the VM's real_to_int: Domain for a NaN, Overflow outside the int, else the integer the rounding gives *)
  fun realToInt (mode : IEEEReal.rounding_mode) = arg1 (fn v =>
    let val r = realOf v
    in if Real.isNan r then raisePacket "Domain"
       else if not (Real.isFinite r) then raisePacket "Overflow"
       else checked (R.toInteger (mode, r)) end)
  fun realRoundEven v = realToInt IEEEReal.TO_NEAREST v
  val realToString = R.toString

  (* ---- the state: the memory of rule 101's state (reading 101.state) ---- *)
  fun state () = (case !B.applyState of SOME s => s | NONE => undefined "a state primitive outside the state convention")
  fun memOf s = (case deref s of Con ("State", [mem, _]) => B.mapTreeOf mem | _ => undefined "State")
  fun memGet a = (case mapFind (memOf (state ()), a) of SOME v => v | NONE => undefined "address")
  fun memSet (a, v) = (case deref (state ()) of Con ("State", [mem, ens]) => B.applyStateOut := SOME (Con ("State", [Map (mapInsert (B.mapTreeOf mem, a, v)), ens])) | _ => undefined "State")
  fun freshAddr () = Atom ("a", fresh ())       (* reading 99.fresh: addresses are counters *)
  fun allocate (v : term) : term = let val a = freshAddr () in memSet (a, v); a end
  fun arrayParts v = (case deref v of Con (_, [a, Int n]) => (deref a, IntInf.toInt n) | _ => undefined "array")
  fun index (i : term, n : int) : int option = let val i = intOf i in if IntInf.< (i, zero) orelse IntInf.>= (i, IntInf.fromInt n) then NONE else SOME (IntInf.toInt i) end
  fun updateNth (xs, i, x) = List.tabulate (List.length xs, fn j => if j = i then x else List.nth (xs, j))
  val maxLength = 100000000
  fun sizeOk (n : IntInf.int) = not (IntInf.< (n, zero) orelse IntInf.> (n, IntInf.fromInt maxLength))

  (* ---- the pure primitives, by the names of spec/prims.txt ---- *)
  val poly_eq = arg2 (fn (x, y) => vBool (equal (x, y)))
  val ptr_eq = poly_eq                                        (* identity of immutable values is not observable here: structural *)
  val imm_eq = poly_eq
  val int_add = intOp IntInf.+   val int_sub = intOp IntInf.-   val int_mul = intOp IntInf.*
  val int_div = intDivOp IntInf.div   val int_mod = intDivOp IntInf.mod   val int_quot = intDivOp IntInf.quot   val int_rem = intDivOp IntInf.rem
  val int_neg = arg1 (fn v => checked (IntInf.~ (intOf v)))
  val int_abs = arg1 (fn v => checked (IntInf.abs (intOf v)))
  val int_lt = intCmp IntInf.<   val int_le = intCmp IntInf.<=   val int_gt = intCmp IntInf.>   val int_ge = intCmp IntInf.>=
  val int_to_string = arg1 (fn v => vString (intToString (intOf v)))
  val int_from_string = arg1 (fn v => intFromString (strOf v, inRange))
  val int_to_char = arg1 (fn v => let val i = intOf v in if IntInf.< (i, zero) orelse IntInf.> (i, IntInf.fromInt 255) then raisePacket "Chr" else vChar i end)
  val int_to_real = arg1 (fn v => vReal (Real.fromLargeInt (intOf v)))
  val int_order = arg2 (fn (x, y) => orderVal (IntInf.compare (intOf x, intOf y)))
  val word_add = wordOp IntInf.+   val word_sub = wordOp IntInf.-   val word_mul = wordOp IntInf.*
  val word_div = wordDivOp IntInf.div   val word_mod = wordDivOp IntInf.mod
  val word_lt = wordCmp IntInf.<   val word_le = wordCmp IntInf.<=   val word_gt = wordCmp IntInf.>   val word_ge = wordCmp IntInf.>=
  val word_andb = wordOp IntInf.andb   val word_orb = wordOp IntInf.orb   val word_xorb = wordOp IntInf.xorb
  val word_notb = arg1 (fn v => vWord (wrapWord (IntInf.notb (wordOf v))))
  val word_lsl = arg2 (fn (x, y) => shiftLeft (wordOf x, wordOf y, wrapWord))
  val word_lsr = arg2 (fn (x, y) => shiftRight (wordOf x, wordOf y))
  val word_neg = arg1 (fn v => vWord (wrapWord (IntInf.~ (wordOf v))))
  val word_to_int = arg1 (fn v => let val w = wordOf v in if IntInf.> (w, maxInt63) then raisePacket "Overflow" else Int w end)
  val word_to_int_x = arg1 (fn v => Int (signed (wordOf v, two62, two63)))
  val word_from_int = arg1 (fn v => vWord (wrapWord (intOf v)))
  val word_order = arg2 (fn (x, y) => orderVal (IntInf.compare (wordOf x, wordOf y)))
  val word_to_string = arg1 (fn v => vString (wordToString (wordOf v)))
  val real_add = realOp Real.+   val real_sub = realOp Real.-   val real_mul = realOp Real.*   val real_div = realOp Real./
  val real_neg = realFn Real.~   val real_abs = realFn Real.abs
  val real_lt = realCmp Real.<   val real_le = realCmp Real.<=   val real_gt = realCmp Real.>   val real_ge = realCmp Real.>=
  val real_eq = realCmp Real.==
  val real_floor = realToInt IEEEReal.TO_NEGINF   val real_ceil = realToInt IEEEReal.TO_POSINF
  val real_round = realRoundEven   val real_trunc = realToInt IEEEReal.TO_ZERO
  val real_to_string = arg1 (fn v => vString (realToString (realOf v)))
  val real_from_string = arg1 (fn v => vOption (Option.map vReal (R.parse (strOf v))))
  val real_sqrt = realFn Math.sqrt   val real_exp = realFn Math.exp   val real_ln = realFn Math.ln
  val real_sin = realFn Math.sin   val real_cos = realFn Math.cos   val real_tan = realFn Math.tan   val real_atan = realFn Math.atan
  val real_atan2 = realOp Math.atan2   val real_pow = realOp Math.pow
  val real_is_nan = arg1 (fn v => vBool (Real.isNan (realOf v)))
  val real_floor_r = realFn Real.realFloor   val real_ceil_r = realFn Real.realCeil   val real_trunc_r = realFn Real.realTrunc
  (* the VM's real_round_r: to the nearest integer, a tie to the even one, the sign kept (~0.3 gives ~0.0) *)
  val real_round_r = realFn (fn r => if Real.isNan r orelse not (Real.isFinite r) then r else Real.copySign (Real.fromLargeInt (IntInf.abs (R.toInteger (IEEEReal.TO_NEAREST, r))), r))
  val real_sign_bit = arg1 (fn v => vBool (Real.signBit (realOf v)))
  val real_copy_sign = realOp Real.copySign
  val real_frexp_man = realFn (fn r => if Real.isNan r orelse not (Real.isFinite r) orelse Real.== (r, 0.0) then r else #man (Real.toManExp r))
  val real_frexp_exp = arg1 (fn v => let val r = realOf v in Int (IntInf.fromInt (if Real.isNan r orelse not (Real.isFinite r) orelse Real.== (r, 0.0) then 0 else #exp (Real.toManExp r))) end)
  val real_ldexp = arg2 (fn (x, k) => let val r = realOf x val e = intOf k
                                     in if Real.isNan r orelse not (Real.isFinite r) orelse Real.== (r, 0.0) then vReal r
                                        else if IntInf.> (e, IntInf.fromInt 4000) then vReal (Real.copySign (Real.posInf, r))
                                        else if IntInf.< (e, IntInf.fromInt ~4000) then vReal (Real.copySign (0.0, r))
                                        else let val (m, ex) = R.decompose r in vReal (R.roundTo (R.double, Real.signBit r, IntInf.* (m, R.pow2 (Int.max (0, ex + IntInf.toInt e))), R.pow2 (Int.max (0, ~(ex + IntInf.toInt e))))) end end)
  val real_next_after = realOp R.nextAfter
  val real_rem = realOp Real.rem
  val real_fmt_e = arg2 (fn (x, n) => let val k = intOf n in if IntInf.< (k, zero) orelse IntInf.> (k, IntInf.fromInt 100000) then raisePacket "Size" else vString (R.fmtE (realOf x, IntInf.toInt k)) end)
  val real_fmt_f = arg2 (fn (x, n) => let val k = intOf n in if IntInf.< (k, zero) orelse IntInf.> (k, IntInf.fromInt 100000) then raisePacket "Size" else vString (R.fmtF (realOf x, IntInf.toInt k)) end)
  val real_shortest = arg1 (fn v => vString (R.shortest (realOf v)))
  val real_sinh = realFn Math.sinh   val real_cosh = realFn Math.cosh   val real_tanh = realFn Math.tanh
  val real_to_bits = arg1 (fn v => vWord (R.toBits (realOf v)))
  val real_from_bits = arg1 (fn v => vReal (R.fromBits (wordOf v)))
  val real_to_single = realFn R.toSingle
  val real_single_from_string = arg1 (fn v => vOption (Option.map vReal (R.parseSingle (strOf v))))
  val char_ord = arg1 (fn v => Int (charOf v))
  fun charCmp f = arg2 (fn (x, y) => vBool (f (charOf x, charOf y)))
  val char_lt = charCmp IntInf.<   val char_le = charCmp IntInf.<=   val char_gt = charCmp IntInf.>   val char_ge = charCmp IntInf.>=
  val char_order = arg2 (fn (x, y) => orderVal (IntInf.compare (charOf x, charOf y)))
  val string_size = arg1 (fn v => ofInt (String.size (strOf v)))
  val string_sub = arg2 (fn (s, i) => let val s = strOf s in case index (i, String.size s) of SOME k => vChar (IntInf.fromInt (Char.ord (String.sub (s, k)))) | NONE => raisePacket "Subscript" end)
  val string_concat = arg2 (fn (x, y) => vString (strOf x ^ strOf y))
  val string_extract = arg3 (fn (s, i, n) =>
    let val s = strOf s val i = intOf i val n = intOf n
    in if IntInf.< (i, zero) orelse IntInf.< (n, zero) orelse IntInf.> (IntInf.+ (i, n), IntInf.fromInt (String.size s)) then raisePacket "Subscript"
       else vString (String.substring (s, IntInf.toInt i, IntInf.toInt n)) end)
  fun strCmp f = arg2 (fn (x, y) => vBool (f (strOf x, strOf y)))
  val string_lt = strCmp String.<   val string_le = strCmp String.<=   val string_gt = strCmp String.>   val string_ge = strCmp String.>=
  val string_compare = arg2 (fn (x, y) => ofInt (case String.compare (strOf x, strOf y) of LESS => ~1 | EQUAL => 0 | GREATER => 1))
  val string_order = arg2 (fn (x, y) => orderVal (String.compare (strOf x, strOf y)))
  val string_from_char = arg1 (fn v => vString (String.str (Char.chr (IntInf.toInt (charOf v)))))
  val string_implode = arg1 (fn v => vString (String.implode (List.map (fn c => Char.chr (IntInf.toInt (charOf c))) (listOf v))))
  val string_explode = arg1 (fn v => vList (strElems (strOf v)))
  val string_concat_list = arg1 (fn v => vString (String.concat (List.map strOf (listOf v))))
  val exn_name = arg1 (fn v => vString (case deref v of Con ("tuple", [e, _]) => exNameName e | e => exNameName e))
  val int64_add = int64Op IntInf.+   val int64_sub = int64Op IntInf.-   val int64_mul = int64Op IntInf.*
  val int64_div = int64DivOp IntInf.div   val int64_mod = int64DivOp IntInf.mod   val int64_quot = int64DivOp IntInf.quot   val int64_rem = int64DivOp IntInf.rem
  val int64_neg = arg1 (fn v => checked64 (IntInf.~ (intOf v)))
  val int64_abs = arg1 (fn v => checked64 (IntInf.abs (intOf v)))
  val int64_lt = int_lt   val int64_le = int_le   val int64_gt = int_gt   val int64_ge = int_ge   val int64_order = int_order
  val int64_to_string = int_to_string
  val int64_to_int = arg1 (fn v => checked (intOf v))
  val int64_from_int = arg1 (fn v => Int (intOf v))
  val word64_add = word64Op IntInf.+   val word64_sub = word64Op IntInf.-   val word64_mul = word64Op IntInf.*
  val word64_div = word64DivOp IntInf.div   val word64_mod = word64DivOp IntInf.mod
  val word64_neg = arg1 (fn v => vWord (wrapWord64 (IntInf.~ (wordOf v))))
  val word64_lt = word_lt   val word64_le = word_le   val word64_gt = word_gt   val word64_ge = word_ge   val word64_order = word_order
  val word64_andb = word64Op IntInf.andb   val word64_orb = word64Op IntInf.orb   val word64_xorb = word64Op IntInf.xorb
  val word64_notb = arg1 (fn v => vWord (wrapWord64 (IntInf.notb (wordOf v))))
  val word64_lsl = arg2 (fn (x, y) => shiftLeft (wordOf x, wordOf y, wrapWord64))
  val word64_lsr = arg2 (fn (x, y) => shiftRight (wordOf x, wordOf y))
  val word64_asr = arg2 (fn (x, y) => let val w = wordOf x val s = signed (w, two63, two64)
                                     in case shiftAmount (wordOf y) of SOME k => vWord (wrapWord64 (IntInf.div (s, R.pow2 k))) | NONE => vWord (if IntInf.< (s, zero) then IntInf.- (two64, one) else zero) end)
  val word64_to_int = word_to_int
  val word64_to_int_x = arg1 (fn v => checked (signed (wordOf v, two63, two64)))
  val word64_from_int = arg1 (fn v => vWord (wrapWord64 (intOf v)))
  val word64_to_word = arg1 (fn v => vWord (wrapWord (wordOf v)))
  val word64_from_word = arg1 (fn v => vWord (wordOf v))
  val word64_from_word_x = arg1 (fn v => vWord (wrapWord64 (signed (wordOf v, two62, two63))))
  val word64_to_string = word_to_string
  val word64_to_int64 = arg1 (fn v => Int (signed (wordOf v, two63, two64)))
  val word64_from_int64 = arg1 (fn v => vWord (wrapWord64 (intOf v)))
  val vector_from_list = arg1 (fn v => vVector (listOf v))
  val vector_length = arg1 (fn v => ofInt (List.length (vectorOf v)))
  val vector_sub = arg2 (fn (v, i) => let val xs = vectorOf v in case index (i, List.length xs) of SOME k => List.nth (xs, k) | NONE => raisePacket "Subscript" end)
  (* allocation is pure in the census (the heap is not the OS); here it makes an address, which needs the state *)
  val ref_new = arg1 (fn v => allocate v)
  val array_new = arg2 (fn (n, x) => let val k = intOf n in if sizeOk k then Con ("array", [allocate (vVector (List.tabulate (IntInf.toInt k, fn _ => x))), Int k]) else raisePacket "Size" end)
  val array_from_list = arg1 (fn v => let val xs = listOf v in Con ("array", [allocate (vVector xs), ofInt (List.length xs)]) end)
  val array_length = arg1 (fn v => ofInt (#2 (arrayParts v)))
  val bytes_new = arg2 (fn (n, c) => let val k = intOf n in if sizeOk k then Con ("bytes", [allocate (vString (String.implode (List.tabulate (IntInf.toInt k, fn _ => Char.chr (IntInf.toInt (IntInf.mod (intOf c, IntInf.fromInt 256))))))), Int k]) else raisePacket "Size" end)
  val bytes_length = arg1 (fn v => ofInt (#2 (arrayParts v)))
  val reals_new = arg2 (fn (n, x) => let val k = intOf n in if sizeOk k then Con ("reals", [allocate (vVector (List.tabulate (IntInf.toInt k, fn _ => x))), Int k]) else raisePacket "Size" end)
  val reals_length = arg1 (fn v => ofInt (#2 (arrayParts v)))

  (* ---- the state primitives: the memory of rule 101's state ---- *)
  val ref_get = arg1 (fn a => memGet (deref a))
  val ref_set = arg2 (fn (a, v) => (memSet (deref a, v); vUnit))
  val array_sub = arg2 (fn (arr, i) => let val (a, n) = arrayParts arr in case index (i, n) of SOME k => List.nth (vectorOf (memGet a), k) | NONE => raisePacket "Subscript" end)
  val array_update = arg3 (fn (arr, i, x) => let val (a, n) = arrayParts arr in case index (i, n) of SOME k => (memSet (a, vVector (updateNth (vectorOf (memGet a), k, x))); vUnit) | NONE => raisePacket "Subscript" end)
  val bytes_sub = arg2 (fn (arr, i) => let val (a, n) = arrayParts arr in case index (i, n) of SOME k => vChar (IntInf.fromInt (Char.ord (String.sub (strOf (memGet a), k)))) | NONE => raisePacket "Subscript" end)
  val bytes_update = arg3 (fn (arr, i, c) => let val (a, n) = arrayParts arr
                                              in case index (i, n) of
                                                   SOME k => let val s = strOf (memGet a) val ch = Char.chr (IntInf.toInt (charOf c))
                                                             in memSet (a, vString (String.substring (s, 0, k) ^ String.str ch ^ String.extract (s, k + 1, NONE))); vUnit end
                                                 | NONE => raisePacket "Subscript" end)
  (* blit (src, si, dst, di, n): n bytes of src from si into dst at di; Subscript when a run is out of bounds *)
  fun runOk (i : IntInf.int, n : IntInf.int, len : int) = not (IntInf.< (i, zero) orelse IntInf.< (n, zero) orelse IntInf.> (IntInf.+ (i, n), IntInf.fromInt len))
  fun blitBytes (src : string, si, dst, di, n) =
    let val (a, len) = arrayParts dst val si = intOf si val di = intOf di val n = intOf n
    in if runOk (si, n, String.size src) andalso runOk (di, n, len) then
         let val d = strOf (memGet a) val k = IntInf.toInt n val di = IntInf.toInt di val si = IntInf.toInt si
         in memSet (a, vString (String.substring (d, 0, di) ^ String.substring (src, si, k) ^ String.extract (d, di + k, NONE))); vUnit end
       else raisePacket "Subscript" end
  val bytes_blit = arg5 (fn (src, si, dst, di, n) => blitBytes (strOf (memGet (#1 (arrayParts src))), si, dst, di, n))
  val bytes_blit_string = arg5 (fn (src, si, dst, di, n) => blitBytes (strOf src, si, dst, di, n))
  val bytes_extract = arg3 (fn (arr, i, n) => let val (a, len) = arrayParts arr val i' = intOf i val n' = intOf n
                                               in if runOk (i', n', len) then vString (String.substring (strOf (memGet a), IntInf.toInt i', IntInf.toInt n')) else raisePacket "Subscript" end)
  val reals_sub = arg2 (fn (arr, i) => let val (a, n) = arrayParts arr in case index (i, n) of SOME k => List.nth (vectorOf (memGet a), k) | NONE => raisePacket "Subscript" end)
  val reals_update = arg3 (fn (arr, i, x) => let val (a, n) = arrayParts arr in case index (i, n) of SOME k => (memSet (a, vVector (updateNth (vectorOf (memGet a), k, x))); vUnit) | NONE => raisePacket "Subscript" end)
  val reals_blit = arg5 (fn (src, si, dst, di, n) =>
    let val (sa, slen) = arrayParts src val (da, dlen) = arrayParts dst val si = intOf si val di = intOf di val n = intOf n
    in if runOk (si, n, slen) andalso runOk (di, n, dlen) then
         let val s = vectorOf (memGet sa) val d = vectorOf (memGet da) val k = IntInf.toInt n val di = IntInf.toInt di val si = IntInf.toInt si
         in memSet (da, vVector (List.take (d, di) @ List.take (List.drop (s, si), k) @ List.drop (d, di + k))); vUnit end
       else raisePacket "Subscript" end)

  (* ---- the OS-bound primitives the oracle routes to the host ---- *)
  val progArgs : string list ref = ref []        (* the words after --oracle *)
  val progName = ref "runespec"
  val exitHook : (int -> unit) ref = ref (fn _ => ())
  val ioErrno = ref 0                            (* the oracle's two conditions: 0, or EBADF for a handle it has not *)
  val roundingMode = ref 0
  fun flushOut () = TextIO.flushOut TextIO.stdOut
  fun toErr s = (flushOut (); TextIO.output (TextIO.stdErr, s); TextIO.flushOut TextIO.stdErr)
  fun handleOf v = IntInf.toInt (intOf v) handle Overflow => ~1
  (* the constants of POSIX the library asks for when its files load (posix_filesys.sml, socket.sml, ...), as the VM
     answers them on Linux (runtime/sys/sys_posix.c, sys_const): a fixed table, the same on every host, so that the
     image is; a name the table lacks is ~1, as the VM answers an unknown name *)
  val posixConstants : (string * int) list =
    [ ("AF_INET", 2),
      ("AF_INET6", 10),
      ("AF_UNIX", 1),
      ("B0", 0),
      ("B110", 3),
      ("B1200", 9),
      ("B134", 4),
      ("B150", 5),
      ("B1800", 10),
      ("B19200", 14),
      ("B200", 6),
      ("B2400", 11),
      ("B300", 7),
      ("B38400", 15),
      ("B4800", 12),
      ("B50", 1),
      ("B600", 8),
      ("B75", 2),
      ("B9600", 13),
      ("EAGAIN", 11),
      ("EINPROGRESS", 115),
      ("EINVAL", 22),
      ("ENOENT", 2),
      ("EWOULDBLOCK", 11),
      ("FD_CLOEXEC", 1),
      ("F_DUPFD", 0),
      ("F_GETFD", 1),
      ("F_GETFL", 3),
      ("F_RDLCK", 0),
      ("F_SETFD", 2),
      ("F_SETFL", 4),
      ("F_UNLCK", 2),
      ("F_WRLCK", 1),
      ("IPPROTO_TCP", 6),
      ("MSG_DONTROUTE", 4),
      ("MSG_OOB", 1),
      ("MSG_PEEK", 2),
      ("NCCS", 32),
      ("O_APPEND", 1024),
      ("O_CREAT", 64),
      ("O_EXCL", 128),
      ("O_NOCTTY", 256),
      ("O_NONBLOCK", 2048),
      ("O_RDONLY", 0),
      ("O_RDWR", 2),
      ("O_SYNC", 1052672),
      ("O_TRUNC", 512),
      ("O_WRONLY", 1),
      ("SEEK_CUR", 1),
      ("SEEK_END", 2),
      ("SEEK_SET", 0),
      ("SHUT_RD", 0),
      ("SHUT_RDWR", 2),
      ("SHUT_WR", 1),
      ("SIGABRT", 6),
      ("SIGALRM", 14),
      ("SIGBUS", 7),
      ("SIGCHLD", 17),
      ("SIGCONT", 18),
      ("SIGFPE", 8),
      ("SIGHUP", 1),
      ("SIGILL", 4),
      ("SIGINT", 2),
      ("SIGKILL", 9),
      ("SIGPIPE", 13),
      ("SIGQUIT", 3),
      ("SIGSEGV", 11),
      ("SIGSTOP", 19),
      ("SIGTERM", 15),
      ("SIGTSTP", 20),
      ("SIGTTIN", 21),
      ("SIGTTOU", 22),
      ("SIGUSR1", 10),
      ("SIGUSR2", 12),
      ("SOCK_DGRAM", 2),
      ("SOCK_STREAM", 1),
      ("SOL_SOCKET", 1),
      ("SO_TYPE", 3),
      ("S_IRGRP", 32),
      ("S_IROTH", 4),
      ("S_IRUSR", 256),
      ("S_IRWXG", 56),
      ("S_IRWXO", 7),
      ("S_IRWXU", 448),
      ("S_ISGID", 1024),
      ("S_ISUID", 2048),
      ("S_IWGRP", 16),
      ("S_IWOTH", 2),
      ("S_IWUSR", 128),
      ("S_IXGRP", 8),
      ("S_IXOTH", 1),
      ("S_IXUSR", 64),
      ("TCIFLUSH", 0),
      ("TCIOFF", 2),
      ("TCIOFLUSH", 2),
      ("TCION", 3),
      ("TCOFLUSH", 1),
      ("TCOOFF", 0),
      ("TCOON", 1),
      ("TCP_NODELAY", 1),
      ("TCSADRAIN", 1),
      ("TCSAFLUSH", 2),
      ("TCSANOW", 0),
      ("VEOF", 4),
      ("VEOL", 11),
      ("VERASE", 2),
      ("VINTR", 0),
      ("VKILL", 3),
      ("VMIN", 6),
      ("VQUIT", 1),
      ("VSTART", 8),
      ("VSTOP", 9),
      ("VSUSP", 10),
      ("VTIME", 5),
      ("WNOHANG", 1),
      ("WUNTRACED", 2) ]
  fun posixConst (name : string) : term = ofInt (case List.find (fn (n, _) => n = name) posixConstants of SOME (_, v) => v | NONE => ~1)
  val routed : (string * (term list -> term)) list =
    [ ("print", arg1 (fn v => (TextIO.print (strOf v); vUnit))),
      ("print_err", arg1 (fn v => (toErr (strOf v); vUnit))),
      ("flush_out", arg1 (fn _ => (flushOut (); vUnit))),
      ("input_line", arg1 (fn _ => vOption (Option.map vString (TextIO.inputLine TextIO.stdIn)))),
      ("input_all", arg1 (fn _ => vString (TextIO.inputAll TextIO.stdIn))),
      ("exit", arg1 (fn v => (flushOut (); (!exitHook) (IntInf.toInt (intOf v)); vUnit))),
      ("command_args", arg1 (fn _ => vList (List.map vString (!progArgs)))),
      ("command_name", arg1 (fn _ => vString (!progName))),
      ("file_write", arg2 (fn (h, s) => (case handleOf h of
                                          1 => (TextIO.print (strOf s); vBool true)
                                        | 2 => (toErr (strOf s); vBool true)
                                        | _ => (ioErrno := 9; vBool false)))),
      ("file_flush", arg1 (fn h => ((case handleOf h of 1 => flushOut () | 2 => TextIO.flushOut TextIO.stdErr | _ => ()); vUnit))),
      ("file_close", arg1 (fn _ => vUnit)),
      ("file_read_vec", arg2 (fn (h, n) => let val k = intOf n
                                          in if IntInf.< (k, zero) then raisePacket "Size"
                                             else if handleOf h = 0 then vString (TextIO.inputN (TextIO.stdIn, IntInf.toInt k)) else vString "" end)),
      ("file_read_line", arg1 (fn h => if handleOf h = 0 then vOption (Option.map vString (TextIO.inputLine TextIO.stdIn)) else vOption NONE)),
      ("file_read_all", arg1 (fn h => vString (if handleOf h = 0 then TextIO.inputAll TextIO.stdIn else ""))),
      ("file_avail", arg1 (fn h => ofInt (if handleOf h >= 0 andalso handleOf h <= 2 then ~1 else 0))),
      ("file_error", arg1 (fn _ => vString (if !ioErrno = 0 then "Success" else "Bad file descriptor"))),
      ("file_errno", arg1 (fn _ => ofInt (!ioErrno))),
      ("file_descriptor", arg1 (fn h => ofInt (let val k = handleOf h in if k >= 0 andalso k <= 2 then k else ~1 end))),
      ("file_tell", arg1 (fn _ => ofInt ~1)),
      ("file_seek", arg2 (fn _ => ofInt ~1)),
      ("real_set_round", arg1 (fn v => (roundingMode := IntInf.toInt (intOf v);
                                       IEEEReal.setRoundingMode (case !roundingMode of 1 => IEEEReal.TO_NEGINF | 2 => IEEEReal.TO_POSINF | 3 => IEEEReal.TO_ZERO | _ => IEEEReal.TO_NEAREST);
                                       vUnit))),
      ("real_get_round", arg1 (fn _ => ofInt (!roundingMode))),
      (* the clock stands still at the epoch: the library reads it when it loads (timer.sml); a program that reads it
         is bound to the clock and skipped (tests/spec-skip.txt, CLOCK) *)
      ("time_now", arg1 (fn _ => ofInt 0)), ("time_user", arg1 (fn _ => ofInt 0)), ("time_sys", arg1 (fn _ => ofInt 0)),
      ("time_gc_user", arg1 (fn _ => ofInt 0)), ("time_gc_sys", arg1 (fn _ => ofInt 0)), ("time_sleep", arg1 (fn _ => vUnit)),
      ("posix_const", arg1 (fn v => posixConst (strOf v))),
      (* the Runtime structure's counters and version (lib/basis/runtime.sml reads the version when it loads): what a
         runtime with nothing to count answers; the programs that use Runtime are the VM's (tests/spec-skip.txt, RUNTIME) *)
      ("rt_version", arg1 (fn _ => vString "runespec")),
      ("rt_instructions", arg1 (fn _ => ofInt 0)), ("rt_bytes", arg1 (fn _ => ofInt 0)), ("rt_objects", arg1 (fn _ => ofInt 0)),
      ("rt_collections", arg1 (fn _ => ofInt 0)), ("rt_live", arg1 (fn _ => ofInt 0)), ("rt_heap_size", arg1 (fn _ => ofInt 0)),
      ("rt_collect", arg1 (fn _ => vUnit)), ("rt_trace", arg1 (fn _ => vList [])),
      (* the standard streams are files to the oracle (RuneIODesc.kind: 0 is a file), which fixes how TextIO buffers them *)
      ("os_desc_kind", arg1 (fn h => ofInt (let val k = handleOf h in if k >= 0 andalso k <= 2 then 0 else ~1 end))) ]
  fun os (name : string) : term list -> term =
    case List.find (fn (n, _) => n = name) routed of
      SOME (_, f) => f
    | NONE => (fn _ => raise Unsupported name)
  val routedNames = List.map #1 routed
end
