(* file: lib/sqlite/sqlite_value.sml *)
(* SQLite 3 dynamic values, storage classes, type affinities, collations,
   and exact SQLite arithmetic and total ordering semantics.

   Implements: SQLITE_VALUE *)
structure SqliteValue :> SQLITE_VALUE =
struct
  datatype storage_class =
      NullClass
    | IntClass
    | RealClass
    | TextClass
    | BlobClass

  datatype value =
      Null
    | Int of Int64.int
    | Real of real
    | Text of string
    | Blob of Word8Vector.vector

  datatype affinity =
      AffinityBlob
    | AffinityText
    | AffinityNumeric
    | AffinityInteger
    | AffinityReal

  datatype text_encoding =
      Utf8
    | Utf16Le
    | Utf16Be

  type collation = string * string -> order

  val pow2_63 : real = 9223372036854775808.0
  val negPow2_63 : real = ~9223372036854775808.0
  val minInt64 : Int64.int =
    case Int64.minInt of
      SOME m => m
    | NONE => ~9223372036854775808
  val maxInt64 : Int64.int =
    case Int64.maxInt of
      SOME m => m
    | NONE => 9223372036854775807
  val maxInt64Inf : IntInf.int = Int64.toLarge maxInt64
  val minInt64Inf : IntInf.int = Int64.toLarge minInt64

  fun normalize (v : value) : value =
    case v of
      Real r => if Real.isNan r then Null else v
    | _ => v

  fun int64ToReal (i : Int64.int) : real =
    Real.fromLargeInt (Int64.toLarge i)

  fun int64ToWord64 (i : Int64.int) : Word64.word =
    Word64.fromLargeInt (Int64.toLarge i)

  fun word64ToInt64 (w : Word64.word) : Int64.int =
    Int64.fromLarge (Word64.toLargeIntX w)

  fun normRealVal (r : real) : value =
    if Real.isNan r then Null else Real r

  fun storageClass (v : value) : storage_class =
    case normalize v of
      Null => NullClass
    | Int _ => IntClass
    | Real _ => RealClass
    | Text _ => TextClass
    | Blob _ => BlobClass

  fun typeName (v : value) : string =
    case normalize v of
      Null => "null"
    | Int _ => "integer"
    | Real _ => "real"
    | Text _ => "text"
    | Blob _ => "blob"

  fun isNull (v : value) : bool =
    case normalize v of
      Null => true
    | _ => false

  fun binaryCollation (a : string, b : string) : order =
    String.compare (a, b)

  fun nocaseCollation (a : string, b : string) : order =
    let
      val la = String.size a
      val lb = String.size b
      val n = if la < lb then la else lb
      fun loop i =
        if i >= n then Int.compare (la, lb)
        else
          let
            val ca = Ascii.toLowerChar (String.sub (a, i))
            val cb = Ascii.toLowerChar (String.sub (b, i))
          in
            case Char.compare (ca, cb) of
              EQUAL => loop (i + 1)
            | ord => ord
          end
    in
      loop 0
    end

  fun rtrimLen (s : string) : int =
    let
      fun loop i =
        if i <= 0 then 0
        else if String.sub (s, i - 1) = #" " then loop (i - 1)
        else i
    in
      loop (String.size s)
    end

  fun rtrimCollation (a : string, b : string) : order =
    let
      val la = rtrimLen a
      val lb = rtrimLen b
      val n = if la < lb then la else lb
      fun loop i =
        if i >= n then Int.compare (la, lb)
        else
          case Char.compare (String.sub (a, i), String.sub (b, i)) of
            EQUAL => loop (i + 1)
          | ord => ord
    in
      loop 0
    end

  fun compareIntReal (i : Int64.int, r : real) : order =
    if not (Real.isFinite r) then
      if r < 0.0 then GREATER else LESS
    else if r < negPow2_63 then GREATER
    else if r >= pow2_63 then LESS
    else if Real.== (r, 0.0) then Int64.compare (i, 0 : Int64.int)
    else
      let
        val {man, exp} = Real.toManExp r
      in
        if exp <= 0 then
          if i > (0 : Int64.int) then GREATER
          else if i < (0 : Int64.int) then LESS
          else if r > 0.0 then LESS
          else GREATER
        else
          let
            val m = Real.toLargeInt IEEEReal.TO_ZERO (Real.fromManExp {man = man, exp = 53})
            val shift = exp - 53
            val li = Int64.toLarge i
          in
            if shift >= 0 then
              IntInf.compare (li, IntInf.<< (m, Word.fromInt shift))
            else
              IntInf.compare (IntInf.<< (li, Word.fromInt (~shift)), m)
          end
      end

  fun compareWith (coll : collation) (a : value, b : value) : order =
    case (normalize a, normalize b) of
      (Null, Null) => EQUAL
    | (Null, _) => LESS
    | (_, Null) => GREATER
    | (Int x, Int y) => Int64.compare (x, y)
    | (Real x, Real y) => Real.compare (x, y)
    | (Int x, Real y) => compareIntReal (x, y)
    | (Real x, Int y) =>
        (case compareIntReal (y, x) of
           LESS => GREATER
         | GREATER => LESS
         | EQUAL => EQUAL)
    | (Int _, _) => LESS
    | (Real _, _) => LESS
    | (_, Int _) => GREATER
    | (_, Real _) => GREATER
    | (Text x, Text y) => coll (x, y)
    | (Text _, Blob _) => LESS
    | (Blob _, Text _) => GREATER
    | (Blob x, Blob y) =>
        let
          val lx = Word8Vector.length x
          val ly = Word8Vector.length y
          val n = if lx < ly then lx else ly
          fun loop i =
            if i >= n then Int.compare (lx, ly)
            else
              case Word8.compare (Word8Vector.sub (x, i), Word8Vector.sub (y, i)) of
                EQUAL => loop (i + 1)
              | ord => ord
        in
          loop 0
        end

  fun compare (a : value, b : value) : order =
    compareWith binaryCollation (a, b)

  fun equalWith (coll : collation) (a : value, b : value) : bool =
    compareWith coll (a, b) = EQUAL

  fun isSpaceChar (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\012" orelse c = #"\011"

  fun skipSpaces (s : string, i : int, n : int) : int =
    if i < n andalso isSpaceChar (String.sub (s, i)) then skipSpaces (s, i + 1, n) else i

  fun takeDigits (s : string, i : int, n : int) : int =
    if i < n andalso Ascii.isDigit (String.sub (s, i)) then takeDigits (s, i + 1, n) else i

  fun skipZeros (s : string, i : int, stop : int) : int =
    if i < stop andalso String.sub (s, i) = #"0" then skipZeros (s, i + 1, stop) else i

  (* Parse integer prefix `[ws]* [+-]? [0-9]+` with saturation to Int64. *)
  fun parseInt64Prefix (s : string) : Int64.int =
    let
      val n = String.size s
      val i0 = skipSpaces (s, 0, n)
      val (neg, i1) =
        if i0 < n then
          let val c = String.sub (s, i0)
          in if c = #"-" then (true, i0 + 1)
             else if c = #"+" then (false, i0 + 1)
             else (false, i0)
          end
        else (false, i0)
      val i2 = takeDigits (s, i1, n)
    in
      if i2 = i1 then 0 : Int64.int
      else
        let
          val nz = skipZeros (s, i1, i2)
          val sigLen = i2 - nz
        in
          if sigLen = 0 then 0 : Int64.int
          else if sigLen > 19 then
            if neg then minInt64 else maxInt64
          else
            let
              val digits = String.substring (s, nz, sigLen)
              val raw = if neg then "~" ^ digits else digits
            in
              case IntInf.fromString raw of
                NONE => 0 : Int64.int
              | SOME v =>
                  if v > maxInt64Inf then maxInt64
                  else if v < minInt64Inf then minInt64
                  else Int64.fromLarge v
            end
        end
    end

  type parsed_num =
    {neg : bool,
     intStart : int,
     intEnd : int,
     fracStart : int,
     fracEnd : int,
     hasDot : bool,
     expNeg : bool,
     expStart : int,
     expEnd : int,
     hasExp : bool,
     complete : bool}

  fun parseNumberPrefix (s : string) : parsed_num option =
    let
      val n = String.size s
      val i0 = skipSpaces (s, 0, n)
      val (neg, i1) =
        if i0 < n then
          let val c = String.sub (s, i0)
          in if c = #"-" then (true, i0 + 1)
             else if c = #"+" then (false, i0 + 1)
             else (false, i0)
          end
        else (false, i0)
      val intStart = i1
      val intEnd = takeDigits (s, intStart, n)
      val (hasDot, fracStart, fracEnd, afterFrac) =
        if intEnd < n andalso String.sub (s, intEnd) = #"." then
          let
            val fs = intEnd + 1
            val fe = takeDigits (s, fs, n)
          in
            (true, fs, fe, fe)
          end
        else
          (false, intEnd, intEnd, intEnd)
      val hasAnyMantissaDigit = (intEnd > intStart) orelse (fracEnd > fracStart)
    in
      if not hasAnyMantissaDigit then NONE
      else
        let
          val (hasExp, expNeg, expStart, expEnd, afterNum) =
            if afterFrac < n andalso (String.sub (s, afterFrac) = #"e" orelse String.sub (s, afterFrac) = #"E") then
              let
                val j0 = afterFrac + 1
                val (eNeg, j1) =
                  if j0 < n then
                    let val c = String.sub (s, j0)
                    in if c = #"-" then (true, j0 + 1)
                       else if c = #"+" then (false, j0 + 1)
                       else (false, j0)
                    end
                  else (false, j0)
                val j2 = takeDigits (s, j1, n)
              in
                if j2 > j1 then (true, eNeg, j1, j2, j2)
                else (false, false, afterFrac, afterFrac, afterFrac)
              end
            else
              (false, false, afterFrac, afterFrac, afterFrac)
          val afterWs = skipSpaces (s, afterNum, n)
        in
          SOME
            {neg = neg,
             intStart = intStart,
             intEnd = intEnd,
             fracStart = fracStart,
             fracEnd = fracEnd,
             hasDot = hasDot,
             expNeg = expNeg,
             expStart = expStart,
             expEnd = expEnd,
             hasExp = hasExp,
             complete = (afterWs = n)}
        end
    end

  fun parsedToReal (s : string, p : parsed_num) : real =
    let
      val signStr = if #neg p then "~" else ""
      val intStr =
        if #intEnd p > #intStart p then String.substring (s, #intStart p, #intEnd p - #intStart p)
        else "0"
      val fracStr =
        if #fracEnd p > #fracStart p then "." ^ String.substring (s, #fracStart p, #fracEnd p - #fracStart p)
        else ""
      val expStr =
        if #hasExp p then
          "E" ^ (if #expNeg p then "~" else "") ^ String.substring (s, #expStart p, #expEnd p - #expStart p)
        else ""
      val smlStr = signStr ^ intStr ^ fracStr ^ expStr
    in
      case Real.fromString smlStr of
        SOME r => r
      | NONE => 0.0
    end

  fun parsedToExactInt64 (s : string, p : parsed_num) : Int64.int option =
    if #hasDot p orelse #hasExp p then NONE
    else
      let
        val nz = skipZeros (s, #intStart p, #intEnd p)
        val sigLen = #intEnd p - nz
      in
        if sigLen = 0 then SOME (0 : Int64.int)
        else if sigLen > 19 then NONE
        else
          let
            val digits = String.substring (s, nz, sigLen)
            val raw = if #neg p then "~" ^ digits else digits
          in
            case IntInf.fromString raw of
              NONE => NONE
            | SOME v =>
                if v >= minInt64Inf andalso v <= maxInt64Inf then SOME (Int64.fromLarge v)
                else NONE
          end
      end

  fun realToInt64ExactOpt (r : real) : Int64.int option =
    if Real.isFinite r andalso r > negPow2_63 andalso r < pow2_63 andalso Real.== (Real.realTrunc r, r) then
      SOME (Int64.fromLarge (Real.toLargeInt IEEEReal.TO_ZERO r))
    else
      NONE

  fun toInt64 (v : value) : Int64.int =
    case normalize v of
      Null => 0 : Int64.int
    | Int i => i
    | Real r =>
        if r >= pow2_63 then maxInt64
        else if r <= negPow2_63 then minInt64
        else Int64.fromLarge (Real.toLargeInt IEEEReal.TO_ZERO r)
    | Text s => parseInt64Prefix s
    | Blob b => parseInt64Prefix (Byte.bytesToString b)

  fun toReal (v : value) : real =
    case normalize v of
      Null => 0.0
    | Int i => int64ToReal i
    | Real r => r
    | Text s =>
        (case parseNumberPrefix s of
           NONE => 0.0
         | SOME p => parsedToReal (s, p))
    | Blob b =>
        let val s = Byte.bytesToString b
        in
          case parseNumberPrefix s of
            NONE => 0.0
          | SOME p => parsedToReal (s, p)
        end

  fun isTruthy (v : value) : bool =
    case normalize v of
      Null => false
    | Int i => i <> (0 : Int64.int)
    | Real r => Real.!= (r, 0.0)
    | Text s => Real.!= (toReal (Text s), 0.0)
    | Blob b => Real.!= (toReal (Blob b), 0.0)

  fun formatInt64 (i : Int64.int) : string =
    let
      val s = Int64.toString i
    in
      if String.size s > 0 andalso String.sub (s, 0) = #"~" then
        "-" ^ String.extract (s, 1, NONE)
      else s
    end

  fun formatSmlReal (r : real) : string =
    if Real.isNan r then ""
    else if not (Real.isFinite r) then
      if r < 0.0 then "-Inf" else "Inf"
    else if Real.== (r, 0.0) then "0.0"
    else
      let
        val raw = Real.fmt (StringCvt.GEN (SOME 15)) r
        fun replaceTilde c = if c = #"~" then #"-" else c
        fun splitE i n =
          if i >= n then (raw, NONE)
          else if String.sub (raw, i) = #"E" then
            (String.substring (raw, 0, i), SOME (String.extract (raw, i + 1, NONE)))
          else splitE (i + 1) n
        val (mantRaw, expOpt) = splitE 0 (String.size raw)
        val mantAscii = String.map replaceTilde mantRaw
        val mantWithDot =
          if CharVector.exists (fn c => c = #".") mantAscii then mantAscii
          else mantAscii ^ ".0"
      in
        case expOpt of
          NONE => mantWithDot
        | SOME expRaw =>
            let
              val (eSign, eDigits) =
                if String.size expRaw > 0 andalso String.sub (expRaw, 0) = #"~" then
                  ("-", String.extract (expRaw, 1, NONE))
                else if String.size expRaw > 0 andalso String.sub (expRaw, 0) = #"+" then
                  ("+", String.extract (expRaw, 1, NONE))
                else
                  ("+", expRaw)
              val ePadded = if String.size eDigits = 1 then "0" ^ eDigits else eDigits
            in
              mantWithDot ^ "e" ^ eSign ^ ePadded
            end
      end

  fun toText (v : value) : string =
    case normalize v of
      Null => ""
    | Int i => formatInt64 i
    | Real r => formatSmlReal r
    | Text s => s
    | Blob b => Byte.bytesToString b

  fun toBlob (v : value) : Word8Vector.vector =
    case normalize v of
      Null => Word8Vector.fromList []
    | Int i => Byte.stringToBytes (formatInt64 i)
    | Real r => Byte.stringToBytes (formatSmlReal r)
    | Text s => Byte.stringToBytes s
    | Blob b => b

  fun affinityFromTypeName (s : string) : affinity =
    let
      val u = Ascii.toUpper s
    in
      if String.isSubstring "INT" u then AffinityInteger
      else if String.isSubstring "CHAR" u
           orelse String.isSubstring "CLOB" u
           orelse String.isSubstring "TEXT" u then AffinityText
      else if u = "" orelse String.isSubstring "BLOB" u then AffinityBlob
      else if String.isSubstring "REAL" u
           orelse String.isSubstring "FLOA" u
           orelse String.isSubstring "DOUB" u then AffinityReal
      else AffinityNumeric
    end

  fun applyAffinity (aff : affinity, v : value) : value =
    case (aff, normalize v) of
      (_, Null) => Null
    | (AffinityBlob, valNorm) => valNorm
    | (AffinityText, Text s) => Text s
    | (AffinityText, Blob b) => Blob b
    | (AffinityText, Int i) => Text (formatInt64 i)
    | (AffinityText, Real r) => Text (formatSmlReal r)
    | (AffinityReal, Real r) => Real r
    | (AffinityReal, Int i) => Real (int64ToReal i)
    | (AffinityReal, Blob b) => Blob b
    | (AffinityReal, Text s) =>
        (case parseNumberPrefix s of
           SOME p => if #complete p then normRealVal (parsedToReal (s, p)) else Text s
         | NONE => Text s)
    | (AffinityInteger, Int i) => Int i
    | (AffinityInteger, Blob b) => Blob b
    | (AffinityInteger, Real r) =>
        (case realToInt64ExactOpt r of
           SOME i => Int i
         | NONE => Real r)
    | (AffinityInteger, Text s) =>
        (case parseNumberPrefix s of
           NONE => Text s
         | SOME p =>
             if not (#complete p) then Text s
             else
               (case parsedToExactInt64 (s, p) of
                  SOME i => Int i
                | NONE =>
                    let val r = parsedToReal (s, p)
                    in
                      if Real.isNan r then Null
                      else
                        case realToInt64ExactOpt r of
                          SOME i => Int i
                        | NONE => Real r
                    end))
    | (AffinityNumeric, Int i) => Int i
    | (AffinityNumeric, Blob b) => Blob b
    | (AffinityNumeric, Real r) =>
        (case realToInt64ExactOpt r of
           SOME i => Int i
         | NONE => Real r)
    | (AffinityNumeric, Text s) =>
        (case parseNumberPrefix s of
           NONE => Text s
         | SOME p =>
             if not (#complete p) then Text s
             else
               (case parsedToExactInt64 (s, p) of
                  SOME i => Int i
                | NONE =>
                    let val r = parsedToReal (s, p)
                    in
                      if Real.isNan r then Null
                      else
                        case realToInt64ExactOpt r of
                          SOME i => Int i
                        | NONE => Real r
                    end))

  fun toArithNum (v : value) : value =
    case normalize v of
      Null => Null
    | Int i => Int i
    | Real r => Real r
    | Text s =>
        (case parseNumberPrefix s of
           NONE => Int (0 : Int64.int)
         | SOME p =>
             (case parsedToExactInt64 (s, p) of
                SOME i => Int i
              | NONE => normRealVal (parsedToReal (s, p))))
    | Blob b =>
        let val s = Byte.bytesToString b
        in
          case parseNumberPrefix s of
            NONE => Int (0 : Int64.int)
          | SOME p =>
              (case parsedToExactInt64 (s, p) of
                 SOME i => Int i
               | NONE => normRealVal (parsedToReal (s, p)))
        end

  fun add (a : value, b : value) : value =
    case (toArithNum a, toArithNum b) of
      (Null, _) => Null
    | (_, Null) => Null
    | (Int x, Int y) =>
        (Int (Int64.+ (x, y))
         handle Overflow => normRealVal (Real.+ (int64ToReal x, int64ToReal y)))
    | (Int x, Real y) => normRealVal (Real.+ (int64ToReal x, y))
    | (Real x, Int y) => normRealVal (Real.+ (x, int64ToReal y))
    | (Real x, Real y) => normRealVal (Real.+ (x, y))
    | _ => Null

  fun sub (a : value, b : value) : value =
    case (toArithNum a, toArithNum b) of
      (Null, _) => Null
    | (_, Null) => Null
    | (Int x, Int y) =>
        (Int (Int64.- (x, y))
         handle Overflow => normRealVal (Real.- (int64ToReal x, int64ToReal y)))
    | (Int x, Real y) => normRealVal (Real.- (int64ToReal x, y))
    | (Real x, Int y) => normRealVal (Real.- (x, int64ToReal y))
    | (Real x, Real y) => normRealVal (Real.- (x, y))
    | _ => Null

  fun mul (a : value, b : value) : value =
    case (toArithNum a, toArithNum b) of
      (Null, _) => Null
    | (_, Null) => Null
    | (Int x, Int y) =>
        (Int (Int64.* (x, y))
         handle Overflow => normRealVal (Real.* (int64ToReal x, int64ToReal y)))
    | (Int x, Real y) => normRealVal (Real.* (int64ToReal x, y))
    | (Real x, Int y) => normRealVal (Real.* (x, int64ToReal y))
    | (Real x, Real y) => normRealVal (Real.* (x, y))
    | _ => Null

  fun divide (a : value, b : value) : value =
    case (toArithNum a, toArithNum b) of
      (Null, _) => Null
    | (_, Null) => Null
    | (Int x, Int y) =>
        if y = (0 : Int64.int) then Null
        else if x = minInt64 andalso y = (~1 : Int64.int) then Real pow2_63
        else Int (Int64.quot (x, y))
    | (Int x, Real y) =>
        if Real.== (y, 0.0) then Null else normRealVal (Real./ (int64ToReal x, y))
    | (Real x, Int y) =>
        if y = (0 : Int64.int) then Null else normRealVal (Real./ (x, int64ToReal y))
    | (Real x, Real y) =>
        if Real.== (y, 0.0) then Null else normRealVal (Real./ (x, y))
    | _ => Null

  fun modulo (a : value, b : value) : value =
    case (toArithNum a, toArithNum b) of
      (Null, _) => Null
    | (_, Null) => Null
    | (Int x, Int y) =>
        if y = (0 : Int64.int) then Null
        else Int (Int64.rem (x, y))
    | (va, vb) =>
        let
          val ia = toInt64 va
          val ib = toInt64 vb
        in
          if ib = (0 : Int64.int) then Null
          else Real (int64ToReal (Int64.rem (ia, ib)))
        end

  fun negate (v : value) : value =
    case toArithNum v of
      Null => Null
    | Int x =>
        if x = minInt64 then Real pow2_63
        else Int (Int64.~ x)
    | Real r => normRealVal (Real.~ r)
    | _ => Null

  fun bitAnd (a : value, b : value) : value =
    case (normalize a, normalize b) of
      (Null, _) => Null
    | (_, Null) => Null
    | (va, vb) =>
        Int (word64ToInt64 (Word64.andb (int64ToWord64 (toInt64 va), int64ToWord64 (toInt64 vb))))

  fun bitOr (a : value, b : value) : value =
    case (normalize a, normalize b) of
      (Null, _) => Null
    | (_, Null) => Null
    | (va, vb) =>
        Int (word64ToInt64 (Word64.orb (int64ToWord64 (toInt64 va), int64ToWord64 (toInt64 vb))))

  fun bitNot (v : value) : value =
    case normalize v of
      Null => Null
    | va => Int (word64ToInt64 (Word64.notb (int64ToWord64 (toInt64 va))))

  fun shiftLeft (a : value, b : value) : value =
    case (normalize a, normalize b) of
      (Null, _) => Null
    | (_, Null) => Null
    | (va, vb) =>
        let
          val ia = toInt64 va
          val ib = toInt64 vb
          val wa = int64ToWord64 ia
        in
          if ib = (0 : Int64.int) then Int ia
          else if ib > (0 : Int64.int) then
            if ib >= (64 : Int64.int) then Int (0 : Int64.int)
            else Int (word64ToInt64 (Word64.<< (wa, Word.fromInt (Int64.toInt ib))))
          else
            if ib = minInt64 orelse Int64.~ ib >= (64 : Int64.int) then
              Int (if ia < (0 : Int64.int) then ~1 : Int64.int else 0 : Int64.int)
            else
              Int (word64ToInt64 (Word64.~>> (wa, Word.fromInt (Int64.toInt (Int64.~ ib)))))
        end

  fun shiftRight (a : value, b : value) : value =
    case (normalize a, normalize b) of
      (Null, _) => Null
    | (_, Null) => Null
    | (va, vb) =>
        let
          val ia = toInt64 va
          val ib = toInt64 vb
          val wa = int64ToWord64 ia
        in
          if ib = (0 : Int64.int) then Int ia
          else if ib > (0 : Int64.int) then
            if ib >= (64 : Int64.int) then
              Int (if ia < (0 : Int64.int) then ~1 : Int64.int else 0 : Int64.int)
            else
              Int (word64ToInt64 (Word64.~>> (wa, Word.fromInt (Int64.toInt ib))))
          else
            if ib = minInt64 orelse Int64.~ ib >= (64 : Int64.int) then
              Int (0 : Int64.int)
            else
              Int (word64ToInt64 (Word64.<< (wa, Word.fromInt (Int64.toInt (Int64.~ ib)))))
        end

  fun sqlQuote (v : value) : string =
    case normalize v of
      Null => "NULL"
    | Int i => formatInt64 i
    | Real r => formatSmlReal r
    | Text s =>
        let
          val buf = CharBuf.new (String.size s + 2)
          val () = CharBuf.pushChar (buf, #"'")
          val () = CharVector.app (fn c =>
            if c = #"'" then CharBuf.pushString (buf, "''")
            else CharBuf.pushChar (buf, c)) s
          val () = CharBuf.pushChar (buf, #"'")
        in
          CharBuf.toString buf
        end
    | Blob b => "X'" ^ Hex.encodeUpper b ^ "'"
end
