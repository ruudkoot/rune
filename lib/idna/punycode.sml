(* RFC 3492 Punycode (Bootstring) implementation (docs/plans/lib/idna.md, M2).
   All accumulator arithmetic uses checked Word32 capped at 0x7FFFFFFF so
   overflow behavior is identical on 32-bit and 64-bit platforms. *)

(* Implements: PUNYCODE *)
structure Punycode :> PUNYCODE =
struct
  datatype error_kind =
      InvalidUtf8
    | NonScalarCodePoint
    | InvalidDigit
    | NonAsciiInput
    | TruncatedCodePoint
    | Overflow
    | OutputLimitExceeded

  exception PunycodeError of error_kind * string

  val defaultMaxOutput = 65536

  val baseW : Word32.word = 0w36
  val tminW : Word32.word = 0w1
  val tmaxW : Word32.word = 0w26
  val skewW : Word32.word = 0w38
  val dampW : Word32.word = 0w700
  val initialBiasW : Word32.word = 0w72
  val initialNW : Word32.word = 0w128
  val maxValW : Word32.word = 0wx7FFFFFFF
  val maxScalarW : Word32.word = 0wx10FFFF
  val adaptThreshW : Word32.word = 0w455 (* ((base - tmin) * tmax) div 2 *)
  val baseMinusTminW : Word32.word = 0w35

  fun errorToString k =
    case k of
      InvalidUtf8 => "invalid utf-8 in punycode input"
    | NonScalarCodePoint => "non-scalar unicode code point"
    | InvalidDigit => "invalid punycode digit"
    | NonAsciiInput => "non-ascii byte in punycode input"
    | TruncatedCodePoint => "truncated punycode variable-length integer"
    | Overflow => "punycode integer overflow"
    | OutputLimitExceeded => "punycode decoded output exceeds limit"

  fun fail k = raise PunycodeError (k, errorToString k)

  fun adapt (delta0 : Word32.word, numpoints : Word32.word, firsttime : bool) : Word32.word =
    let
      val d0 = if firsttime then Word32.div (delta0, dampW) else Word32.>> (delta0, 0w1)
      val d1 = Word32.+ (d0, Word32.div (d0, numpoints))
      fun loop (d, k) =
        if Word32.> (d, adaptThreshW) then
          loop (Word32.div (d, baseMinusTminW), Word32.+ (k, baseW))
        else
          Word32.+ (k, Word32.div (Word32.* (Word32.+ (baseMinusTminW, 0w1), d), Word32.+ (d, skewW)))
    in
      loop (d1, 0w0)
    end

  fun encodeDigit (d : int) : char =
    if d < 26 then Char.chr (Char.ord #"a" + d)
    else Char.chr (Char.ord #"0" + (d - 26))

  fun decodeDigit (c : char) : Word32.word option =
    let val b = Char.ord c
    in
      if b >= 0x61 andalso b <= 0x7A then SOME (Word32.fromInt (b - 0x61))
      else if b >= 0x41 andalso b <= 0x5A then SOME (Word32.fromInt (b - 0x41))
      else if b >= 0x30 andalso b <= 0x39 then SOME (Word32.fromInt (b - 0x30 + 26))
      else NONE
    end

  fun threshold (k : Word32.word, bias : Word32.word) : Word32.word =
    if Word32.<= (k, bias) then tminW
    else if Word32.>= (k, Word32.+ (bias, tmaxW)) then tmaxW
    else Word32.- (k, bias)

  fun decodeUtf8Strict (s : string) : int list =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then List.rev acc
        else
          case Utf8.decode (s, i) of
            NONE => fail InvalidUtf8
          | SOME (cp, len) => loop (i + len, cp :: acc)
    in
      loop (0, [])
    end

  fun encodeCodes (cs : int list) : string =
    let
      val () = List.app (fn c => if Utf8.isScalar c then () else fail NonScalarCodePoint) cs
      val input = Vector.fromList cs
      val inputLen = Vector.length input
      val outRev = ref ([] : char list)
      fun emit c = outRev := c :: !outRev

      (* Copy all basic code points (< 0x80) in order. *)
      fun copyBasic (i, count) =
        if i >= inputLen then count
        else
          let val c = Vector.sub (input, i)
          in
            if c < 128 then (emit (Char.chr c); copyBasic (i + 1, count + 1))
            else copyBasic (i + 1, count)
          end

      val b = copyBasic (0, 0)
      val () = if b > 0 then emit #"-" else ()

      fun minGe (n : int) : int =
        let
          fun loop (i, best) =
            if i >= inputLen then best
            else
              let val c = Vector.sub (input, i)
              in
                if c >= n andalso c < best then loop (i + 1, c)
                else loop (i + 1, best)
              end
        in
          loop (0, 0x110000)
        end

      fun emitDelta (q0 : Word32.word, bias : Word32.word) =
        let
          fun loop (q, k) =
            let val t = threshold (k, bias)
            in
              if Word32.< (q, t) then
                emit (encodeDigit (Word32.toInt q))
              else
                let
                  val qt = Word32.- (q, t)
                  val bt = Word32.- (baseW, t)
                  val digit = Word32.+ (t, Word32.mod (qt, bt))
                in
                  emit (encodeDigit (Word32.toInt digit));
                  loop (Word32.div (qt, bt), Word32.+ (k, baseW))
                end
            end
        in
          loop (q0, baseW)
        end

      fun outer (h : int, n : int, delta : Word32.word, bias : Word32.word) =
        if h >= inputLen then ()
        else
          let
            val m = minGe n
            val diff = Word32.fromInt (m - n)
            val h1 = Word32.fromInt (h + 1)
            val () =
              if Word32.> (diff, Word32.div (Word32.- (maxValW, delta), h1)) then
                fail Overflow
              else ()
            val delta1 = Word32.+ (delta, Word32.* (diff, h1))
            val n1 = m

            fun inner (i, hCur, dCur, biasCur) =
              if i >= inputLen then (hCur, dCur, biasCur)
              else
                let val c = Vector.sub (input, i)
                in
                  if c < n1 then
                    if dCur = maxValW then fail Overflow
                    else inner (i + 1, hCur, Word32.+ (dCur, 0w1), biasCur)
                  else if c = n1 then
                    let
                      val () = emitDelta (dCur, biasCur)
                      val nextBias = adapt (dCur, Word32.fromInt (hCur + 1), hCur = b)
                    in
                      inner (i + 1, hCur + 1, 0w0, nextBias)
                    end
                  else
                    inner (i + 1, hCur, dCur, biasCur)
                end

            val (h2, delta2, bias2) = inner (0, h, delta1, bias)
            val () = if delta2 = maxValW then fail Overflow else ()
          in
            outer (h2, n1 + 1, Word32.+ (delta2, 0w1), bias2)
          end
    in
      outer (b, 128, 0w0, initialBiasW);
      String.implode (List.rev (!outRev))
    end

  fun encode s = encodeCodes (decodeUtf8Strict s)

  fun encodeOpt s =
    SOME (encode s) handle PunycodeError _ => NONE

  fun decodeCodesWithLimit (maxCodes : int) (s : string) : int list =
    let
      val limit = if maxCodes < 0 then 0 else maxCodes
      val slen = String.size s

      (* Validate all bytes are 7-bit ASCII and find last '-' delimiter. *)
      fun scanAscii (i, lastDelim) =
        if i >= slen then lastDelim
        else
          let val c = String.sub (s, i)
          in
            if Char.ord c >= 0x80 then fail NonAsciiInput
            else if c = #"-" then scanAscii (i + 1, i)
            else scanAscii (i + 1, lastDelim)
          end

      val delim = scanAscii (0, ~1)
      (* RFC 3492 section 6.3 only emits a delimiter when b > 0; a leading '-'
         at index 0 with zero basic code points (e.g. "-" in "xn---") is invalid. *)
      val () = if delim = 0 then fail InvalidDigit else ()
      val basicLen = if delim < 0 then 0 else delim
      val extStart = if delim < 0 then 0 else delim + 1
      val () = if basicLen > limit then fail OutputLimitExceeded else ()

      (* Dynamic array bounded by limit for insertion. *)
      val initCap = Int.min (limit, Int.max (16, basicLen + (slen - extStart)))
      val arrRef = ref (Array.array (Int.max (1, initCap), 0))
      val lenRef = ref basicLen

      fun initBasic i =
        if i >= basicLen then ()
        else (Array.update (!arrRef, i, Char.ord (String.sub (s, i))); initBasic (i + 1))
      val () = initBasic 0

      fun ensureCap need =
        let
          val a = !arrRef
          val cap = Array.length a
        in
          if need <= cap then ()
          else
            let
              val newCap = Int.min (limit, Int.max (need, cap * 2))
              val na = Array.array (newCap, 0)
              val curLen = !lenRef
              fun cp j = if j >= curLen then () else (Array.update (na, j, Array.sub (a, j)); cp (j + 1))
            in
              cp 0;
              arrRef := na
            end
        end

      fun insertAt (pos : int, v : int) =
        let
          val curLen = !lenRef
          val () = if curLen >= limit then fail OutputLimitExceeded else ()
          val () = ensureCap (curLen + 1)
          val a = !arrRef
          fun shift j =
            if j <= pos then ()
            else (Array.update (a, j, Array.sub (a, j - 1)); shift (j - 1))
        in
          shift curLen;
          Array.update (a, pos, v);
          lenRef := curLen + 1
        end

      fun decodeLoop (idx : int, n : Word32.word, i0 : Word32.word, bias : Word32.word) =
        if idx >= slen then ()
        else
          let
            val oldi = i0
            fun readVarInt (j : int, i : Word32.word, w : Word32.word, k : Word32.word) =
              if j >= slen then fail TruncatedCodePoint
              else
                case decodeDigit (String.sub (s, j)) of
                  NONE => fail InvalidDigit
                | SOME digit =>
                    let
                      val () =
                        if Word32.> (digit, Word32.div (Word32.- (maxValW, i), w)) then
                          fail Overflow
                        else ()
                      val i1 = Word32.+ (i, Word32.* (digit, w))
                      val t = threshold (k, bias)
                    in
                      if Word32.< (digit, t) then (j + 1, i1)
                      else
                        let
                          val bt = Word32.- (baseW, t)
                          val () =
                            if Word32.> (w, Word32.div (maxValW, bt)) then fail Overflow
                            else ()
                        in
                          readVarInt (j + 1, i1, Word32.* (w, bt), Word32.+ (k, baseW))
                        end
                    end

            val (nextIdx, i1) = readVarInt (idx, i0, 0w1, baseW)
            val curLen = !lenRef
            val () = if curLen >= limit then fail OutputLimitExceeded else ()
            val outPlus1 = Word32.fromInt (curLen + 1)
            val nextBias = adapt (Word32.- (i1, oldi), outPlus1, oldi = 0w0)
            val inc = Word32.div (i1, outPlus1)
            val () = if Word32.> (inc, Word32.- (maxValW, n)) then fail Overflow else ()
            val n1 = Word32.+ (n, inc)
            val () =
              if Word32.> (n1, maxScalarW) orelse not (Utf8.isScalar (Word32.toInt n1)) then
                fail NonScalarCodePoint
              else ()
            val pos = Word32.toInt (Word32.mod (i1, outPlus1))
            val () = insertAt (pos, Word32.toInt n1)
            val nextI = Word32.+ (Word32.fromInt pos, 0w1)
          in
            decodeLoop (nextIdx, n1, nextI, nextBias)
          end
    in
      decodeLoop (extStart, initialNW, 0w0, initialBiasW);
      let val a = !arrRef
      in List.tabulate (!lenRef, fn j => Array.sub (a, j)) end
    end

  fun decodeCodes s = decodeCodesWithLimit defaultMaxOutput s

  fun decodeWithLimit maxCodes s =
    Utf8.implode (decodeCodesWithLimit maxCodes s)

  fun decode s = decodeWithLimit defaultMaxOutput s

  fun decodeOpt s =
    SOME (decode s) handle PunycodeError _ => NONE
end
