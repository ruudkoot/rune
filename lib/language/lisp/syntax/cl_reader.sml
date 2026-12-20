(* Full ANSI Common Lisp Chapter 2/23 programmable reader, span-preserving
   datum AST, numeric literal parser, `#` dispatch macros, `#n=`/`#n#` datum
   labels, and interactive completeness probe.

   Implements: CL_READER *)
structure ClReader :> CL_READER =
struct
  structure S = ClSource
  structure Rt = ClReadtable
  structure P = ClPackage

  datatype float_format =
      ShortFloat
    | SingleFloat
    | DoubleFloat
    | LongFloat

  datatype num_lit =
      NumInt of IntInf.int
    | NumRat of IntInf.int * IntInf.int
    | NumSFloat of real
    | NumDFloat of real
    | NumComp of num_lit * num_lit

  datatype atom =
      ANil
    | AT
    | ASym of ClSym.sym
    | AChar of int
    | ANum of num_lit

  datatype datum =
      DAtom of atom
    | DStr of string
    | DCons of datum * datum
    | DVec of datum vector
    | DBitVec of bool vector
    | DPath of string
    | DStruct of {typeName : ClSym.sym, slots : (ClSym.sym * datum) list}
    | DArray of {rank : int, dims : int list, elems : datum vector}
    | DLabelDef of int * datum
    | DLabelRef of int

  datatype spanned_node =
      SAtom of atom
    | SStr of string
    | SCons of spanned * spanned
    | SVec of spanned vector
    | SBitVec of bool vector
    | SPath of string
    | SStruct of {typeName : ClSym.sym, slots : (ClSym.sym * spanned) list}
    | SArray of {rank : int, dims : int list, elems : spanned vector}
    | SLabelDef of int * spanned
    | SLabelRef of int

  and spanned = Spanned of spanned_node * S.span

  datatype err_kind =
      ErrEof
    | ErrSyntax
    | ErrPackage
    | ErrReadEval

  exception ReadError of {span : S.span, kind : err_kind, message : string}

  datatype completeness_status =
      Complete
    | Incomplete
    | Invalid of S.span * string

  type config = {
    pkgReg : P.registry,
    package : P.package ref,
    readtable : spanned Rt.readtable ref,
    readBase : int ref,
    readSuppress : bool ref,
    readEval : bool ref,
    defaultFloatFormat : float_format ref,
    features : ClSym.sym list ref,
    evalHook : (spanned -> spanned) option ref
  }

  val quasiquoteSym : ClSym.sym = ClSym.makeSymbol "QUASIQUOTE"
  val unquoteSym : ClSym.sym = ClSym.makeSymbol "UNQUOTE"
  val unquoteSplicingSym : ClSym.sym = ClSym.makeSymbol "UNQUOTE-SPLICING"
  val unquoteNsplicingSym : ClSym.sym = ClSym.makeSymbol "UNQUOTE-NSPLICING"

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val z10 = IntInf.fromInt 10
  val maxSmallIntInf = IntInf.fromInt 1000000000

  fun spanOf (Spanned (_, sp)) = sp
  fun nodeOf (Spanned (n, _)) = n

  fun toPlain (Spanned (n, _)) : datum =
    case n of
      SAtom a => DAtom a
    | SStr s => DStr s
    | SCons (a, d) => DCons (toPlain a, toPlain d)
    | SVec v => DVec (Vector.map toPlain v)
    | SBitVec bv => DBitVec bv
    | SPath s => DPath s
    | SStruct {typeName, slots} =>
        DStruct {
          typeName = typeName,
          slots = List.map (fn (k, v) => (k, toPlain v)) slots
        }
    | SArray {rank, dims, elems} =>
        DArray {rank = rank, dims = dims, elems = Vector.map toPlain elems}
    | SLabelDef (id, body) => DLabelDef (id, toPlain body)
    | SLabelRef id => DLabelRef id

  fun fromPlain (d : datum) : spanned =
    let val ns = S.noSpan in
      case d of
        DAtom a => Spanned (SAtom a, ns)
      | DStr s => Spanned (SStr s, ns)
      | DCons (a, b) => Spanned (SCons (fromPlain a, fromPlain b), ns)
      | DVec v => Spanned (SVec (Vector.map fromPlain v), ns)
      | DBitVec bv => Spanned (SBitVec bv, ns)
      | DPath s => Spanned (SPath s, ns)
      | DStruct {typeName, slots} =>
          Spanned (SStruct {
            typeName = typeName,
            slots = List.map (fn (k, v) => (k, fromPlain v)) slots
          }, ns)
      | DArray {rank, dims, elems} =>
          Spanned (SArray {rank = rank, dims = dims, elems = Vector.map fromPlain elems}, ns)
      | DLabelDef (id, body) => Spanned (SLabelDef (id, fromPlain body), ns)
      | DLabelRef id => Spanned (SLabelRef id, ns)
    end

  fun realEq (a : real, b : real) : bool =
    if Real.isNan a andalso Real.isNan b then
      Real.signBit a = Real.signBit b
    else
      Real.== (a, b) andalso Real.signBit a = Real.signBit b

  fun numLitEq (a : num_lit, b : num_lit) : bool =
    case (a, b) of
      (NumInt x, NumInt y) => IntInf.compare (x, y) = EQUAL
    | (NumRat (n1, d1), NumRat (n2, d2)) =>
        IntInf.compare (n1, n2) = EQUAL andalso IntInf.compare (d1, d2) = EQUAL
    | (NumSFloat x, NumSFloat y) => realEq (x, y)
    | (NumDFloat x, NumDFloat y) => realEq (x, y)
    | (NumComp (r1, i1), NumComp (r2, i2)) =>
        numLitEq (r1, r2) andalso numLitEq (i1, i2)
    | _ => false

  fun atomEq (a : atom, b : atom) : bool =
    case (a, b) of
      (ANil, ANil) => true
    | (AT, AT) => true
    | (ASym x, ASym y) => ClSym.equal (x, y)
    | (AChar x, AChar y) => x = y
    | (ANum x, ANum y) => numLitEq (x, y)
    | _ => false

  fun vecAllEq (eq : 'a * 'a -> bool) (v1 : 'a vector, v2 : 'a vector) : bool =
    let
      val n = Vector.length v1
      fun loop i =
        if i >= n then true
        else eq (Vector.sub (v1, i), Vector.sub (v2, i)) andalso loop (i + 1)
    in
      n = Vector.length v2 andalso loop 0
    end

  fun equal (a : datum, b : datum) : bool =
    let
      val lmap : (int * int) list ref = ref []
      fun lookupLeft n1 =
        case List.find (fn (x, _) => x = n1) (!lmap) of
          SOME (_, y) => SOME y
        | NONE => NONE
      fun lookupRight n2 =
        case List.find (fn (_, y) => y = n2) (!lmap) of
          SOME (x, _) => SOME x
        | NONE => NONE
      fun eq (x : datum, y : datum) : bool =
        case (x, y) of
          (DAtom ax, DAtom ay) => atomEq (ax, ay)
        | (DStr sx, DStr sy) => sx = sy
        | (DPath px, DPath py) => px = py
        | (DCons (a1, d1), DCons (a2, d2)) => eq (a1, a2) andalso eq (d1, d2)
        | (DVec v1, DVec v2) => vecAllEq eq (v1, v2)
        | (DBitVec b1, DBitVec b2) => vecAllEq (fn (u, v) => u = v) (b1, b2)
        | (DStruct s1, DStruct s2) =>
            ClSym.equal (#typeName s1, #typeName s2) andalso
            ListPair.allEq
              (fn ((k1, v1), (k2, v2)) => ClSym.equal (k1, k2) andalso eq (v1, v2))
              (#slots s1, #slots s2)
        | (DArray a1, DArray a2) =>
            #rank a1 = #rank a2 andalso
            #dims a1 = #dims a2 andalso
            vecAllEq eq (#elems a1, #elems a2)
        | (DLabelDef (n1, d1), DLabelDef (n2, d2)) =>
            (case (lookupLeft n1, lookupRight n2) of
               (NONE, NONE) => (lmap := (n1, n2) :: !lmap; eq (d1, d2))
             | (SOME m2, SOME m1) => m2 = n2 andalso m1 = n1 andalso eq (d1, d2)
             | _ => false)
        | (DLabelRef n1, DLabelRef n2) =>
            (case (lookupLeft n1, lookupRight n2) of
               (SOME m2, SOME m1) => m2 = n2 andalso m1 = n1
             | (NONE, NONE) => n1 = n2
             | _ => false)
        | _ => false
    in
      eq (a, b)
    end

  fun formatError {span, kind = _, message} : string =
    S.formatDiagnostic (span, "read error", message)

  fun defaultConfig (reg : P.registry) : config =
    let
      val kwPkg = P.keywordPackage reg
      fun kw s = #1 (P.intern (reg, s, kwPkg))
    in
      {
        pkgReg = reg,
        package = ref (P.clUserPackage reg),
        readtable = ref (Rt.standardReadtable ()),
        readBase = ref 10,
        readSuppress = ref false,
        readEval = ref true,
        defaultFloatFormat = ref SingleFloat,
        features = ref [kw "ANSI-CL", kw "COMMON-LISP", kw "IEEE-FLOATING-POINT", kw "RLISP"],
        evalHook = ref NONE
      }
    end

  (* ---- Numeric parsing and binary32/binary64 rounding ---- *)

  fun asciiUpper (cp : int) : int =
    if cp >= 97 andalso cp <= 122 then cp - 32 else cp

  fun asciiLower (cp : int) : int =
    if cp >= 65 andalso cp <= 90 then cp + 32 else cp

  fun digitVal (base : int, cp : int) : int option =
    let
      val d =
        if cp >= 48 andalso cp <= 57 then SOME (cp - 48)
        else if cp >= 65 andalso cp <= 90 then SOME (cp - 55)
        else if cp >= 97 andalso cp <= 122 then SOME (cp - 87)
        else NONE
    in
      case d of
        SOME v => if v < base then SOME v else NONE
      | NONE => NONE
    end

  fun parseDigits (base : int, cps : int list) : IntInf.int option =
    if null cps then NONE
    else
      let
        val b = IntInf.fromInt base
        fun loop ([], acc) = SOME acc
          | loop (c :: rest, acc) =
              case digitVal (base, c) of
                NONE => NONE
              | SOME d => loop (rest, IntInf.+ (IntInf.* (acc, b), IntInf.fromInt d))
      in
        loop (cps, z0)
      end

  fun powIntInf (base : IntInf.int, exp : int) : IntInf.int =
    if exp <= 0 then z1
    else
      let
        fun loop (b, e, acc) =
          if e = 0 then acc
          else if e mod 2 = 1 then loop (IntInf.* (b, b), e div 2, IntInf.* (acc, b))
          else loop (IntInf.* (b, b), e div 2, acc)
      in
        loop (base, exp, z1)
      end

  fun stripLeadingZeros (0 :: rest) = stripLeadingZeros rest
    | stripLeadingZeros xs = xs

  fun stripTrailingZerosWithExp (ds : int list, exp : int) : int list * int =
    let
      fun drop ([], e) = ([], e)
        | drop (0 :: rest, e) = drop (rest, e + 1)
        | drop (xs, e) = (xs, e)
      val (revKept, newExp) = drop (List.rev ds, exp)
    in
      (List.rev revKept, newExp)
    end

  fun negZero () : real = Real.copySign (0.0, ~1.0)

  fun roundRationalToSinglePos (a : IntInf.int, b : IntInf.int) : real option =
    let
      val ka = IntInf.log2 a
      val kb = IntInf.log2 b
      val e0 = ka - kb
    in
      if e0 > 128 then NONE
      else if e0 < ~151 then SOME 0.0
      else
        let
          val e =
            if e0 >= 0 then
              if IntInf.compare (a, IntInf.<< (b, Word.fromInt e0)) = LESS then e0 - 1 else e0
            else
              if IntInf.compare (IntInf.<< (a, Word.fromInt (~e0)), b) = LESS then e0 - 1 else e0
        in
          if e > 127 then NONE
          else if e < ~151 then SOME 0.0
          else
            let
              val shift = if e >= ~126 then 23 - e else 149
              val (q, r, denom) =
                if shift >= 0 then
                  let val (q, r) = IntInf.divMod (IntInf.<< (a, Word.fromInt shift), b)
                  in (q, r, b) end
                else
                  let
                    val b' = IntInf.<< (b, Word.fromInt (~shift))
                    val (q, r) = IntInf.divMod (a, b')
                  in (q, r, b') end
              val r2 = IntInf.+ (r, r)
              val m =
                case IntInf.compare (r2, denom) of
                  LESS => q
                | GREATER => IntInf.+ (q, z1)
                | EQUAL =>
                    if IntInf.compare (IntInf.andb (q, z1), z0) = EQUAL then q
                    else IntInf.+ (q, z1)
            in
              if e = 127 andalso IntInf.>= (m, IntInf.<< (z1, 0w24)) then NONE
              else
                let
                  val raw = Real.fromManExp {man = Real.fromLargeInt m, exp = ~shift}
                  val f32 = BinaryFloat.getF32BE (BinaryFloat.encodeF32 (Binary.BigEndian, raw), 0)
                in
                  SOME f32
                end
            end
        end
    end

  fun rationalToSingle (isNeg : bool, rat : Rational.t) : real option =
    if Rational.isZero rat then SOME (if isNeg then negZero () else 0.0)
    else
      let
        val a = IntInf.abs (Rational.num rat)
        val b = Rational.den rat
      in
        case roundRationalToSinglePos (a, b) of
          NONE => NONE
        | SOME r => SOME (if isNeg then Real.copySign (r, ~1.0) else r)
      end

  fun rationalToDouble (isNeg : bool, rat : Rational.t) : real option =
    if Rational.isZero rat then SOME (if isNeg then negZero () else 0.0)
    else
      let
        val r = Rational.toReal (if isNeg then Rational.~ rat else rat)
      in
        if Real.isFinite r then
          SOME (if Real.== (r, 0.0) andalso isNeg then negZero () else r)
        else NONE
      end

  datatype num_parse =
      PNumOk of num_lit
    | PNumErr of string
    | PNotNum

  fun decimalToFloat (fmt : float_format, isNeg : bool, digits0 : int list, exp0 : int) : num_parse =
    let
      val isSingle = (fmt = ShortFloat orelse fmt = SingleFloat)
      val digits1 = stripLeadingZeros digits0
      val (digits, exp10) = stripTrailingZerosWithExp (digits1, exp0)
    in
      case digits of
        [] =>
          let val z = if isNeg then negZero () else 0.0 in
            PNumOk (if isSingle then NumSFloat z else NumDFloat z)
          end
      | _ =>
          let
            val dlen = List.length digits
            val approxLog10 = dlen + exp10
            val maxLog10 = if isSingle then 40 else 312
            val minLog10 = if isSingle then ~48 else ~330
          in
            if approxLog10 > maxLog10 then
              PNumErr (if isSingle then "single-float literal overflow" else "double-float literal overflow")
            else if approxLog10 < minLog10 then
              let val z = if isNeg then negZero () else 0.0 in
                PNumOk (if isSingle then NumSFloat z else NumDFloat z)
              end
            else
              let
                val (keptDigits, finalExp) =
                  if dlen <= 800 then (digits, exp10)
                  else
                    let
                      val head800 = List.take (digits, 800)
                      val tailRest = List.drop (digits, 800)
                      val hasNonZero = List.exists (fn d => d <> 0) tailRest
                    in
                      if hasNonZero then (head800 @ [1], exp10 + (dlen - 801))
                      else (head800, exp10 + (dlen - 800))
                    end
                val m =
                  List.foldl (fn (d, acc) => IntInf.+ (IntInf.* (acc, z10), IntInf.fromInt d)) z0 keptDigits
                val rat =
                  if finalExp >= 0 then
                    Rational.fromIntInf (IntInf.* (m, powIntInf (z10, finalExp)))
                  else
                    Rational.make (m, powIntInf (z10, ~finalExp))
              in
                if isSingle then
                  case rationalToSingle (isNeg, rat) of
                    SOME r => PNumOk (NumSFloat r)
                  | NONE => PNumErr "single-float literal overflow"
                else
                  case rationalToDouble (isNeg, rat) of
                    SOME r => PNumOk (NumDFloat r)
                  | NONE => PNumErr "double-float literal overflow"
              end
          end
    end

  fun splitAtFirst (pred : 'a -> bool, xs : 'a list) : ('a list * 'a * 'a list) option =
    let
      fun go (_, []) = NONE
        | go (acc, x :: rest) =
            if pred x then SOME (List.rev acc, x, rest)
            else go (x :: acc, rest)
    in
      go ([], xs)
    end

  fun parseExponent (defaultFmt : float_format, cps : int list) : (float_format * int) option =
    case cps of
      [] => SOME (defaultFmt, 0)
    | m :: rest =>
        let
          val fmtOpt =
            case asciiLower m of
              101 => SOME defaultFmt    (* e *)
            | 115 => SOME ShortFloat    (* s *)
            | 102 => SOME SingleFloat   (* f *)
            | 100 => SOME DoubleFloat   (* d *)
            | 108 => SOME LongFloat     (* l *)
            | _ => NONE
        in
          case fmtOpt of
            NONE => NONE
          | SOME fmt =>
              let
                val (negExp, digCps) =
                  case rest of
                    43 :: r => (false, r) (* + *)
                  | 45 :: r => (true, r)  (* - *)
                  | r => (false, r)
              in
                case parseDigits (10, digCps) of
                  NONE => NONE
                | SOME ev =>
                    let
                      val clamped =
                        if IntInf.> (ev, IntInf.fromInt 10000000) then 10000000
                        else IntInf.toInt ev
                    in
                      SOME (fmt, if negExp then ~clamped else clamped)
                    end
              end
        end

  fun isExpMarkerCp (cp : int) : bool =
    let val lc = asciiLower cp in
      lc = 101 orelse lc = 115 orelse lc = 102 orelse lc = 100 orelse lc = 108
    end

  fun parseRatioInBase (base : int, isNeg : bool, numCps : int list, denCps : int list) : num_parse =
    case (parseDigits (base, numCps), parseDigits (base, denCps)) of
      (SOME nv, SOME dv) =>
        if IntInf.compare (dv, z0) = EQUAL then
          PNumErr "division by zero in ratio literal"
        else
          let
            val snv = if isNeg then IntInf.~ nv else nv
            val rat = Rational.make (snv, dv)
          in
            if Rational.isInt rat then PNumOk (NumInt (Rational.num rat))
            else PNumOk (NumRat (Rational.num rat, Rational.den rat))
          end
    | _ => PNotNum

  fun parseNumericCps (base : int, defaultFmt : float_format, cps : int list) : num_parse =
    if null cps then PNotNum
    else
      let
        val (isNeg, body) =
          case cps of
            43 :: rest => (false, rest) (* + *)
          | 45 :: rest => (true, rest)  (* - *)
          | _ => (false, cps)
      in
        if null body then PNotNum
        else
          (* Step A: trailing '.' forces base-10 integer (e.g. 123.) *)
          let
            val revBody = List.rev body
          in
            case revBody of
              46 :: revDigs =>
                (case parseDigits (10, List.rev revDigs) of
                   SOME v => PNumOk (NumInt (if isNeg then IntInf.~ v else v))
                 | NONE =>
                     (* Could be a float ending in exponent? No, revBody ends in '.' *)
                     PNotNum)
            | _ =>
                (* Step B: integer in *read-base* *)
                (case parseDigits (base, body) of
                   SOME v => PNumOk (NumInt (if isNeg then IntInf.~ v else v))
                 | NONE =>
                     (* Step C: ratio in *read-base* *)
                     (case splitAtFirst (fn c => c = 47, body) of
                        SOME (numCps, _, denCps) => parseRatioInBase (base, isNeg, numCps, denCps)
                      | NONE =>
                          (* Step D: base-10 float *)
                          parseFloatBody (defaultFmt, isNeg, body)))
          end
      end

  and parseFloatBody (defaultFmt : float_format, isNeg : bool, body : int list) : num_parse =
    let
      fun toDigList cps =
        List.map (fn c => Option.valOf (digitVal (10, c))) cps
      fun allDecDigits cps =
        List.all (fn c => Option.isSome (digitVal (10, c))) cps
    in
      case splitAtFirst (fn c => c = 46, body) of
        SOME (intCps, _, afterDot) =>
          if not (allDecDigits intCps) then PNotNum
          else
            let
              val (fracCps, expCps) =
                case splitAtFirst (isExpMarkerCp, afterDot) of
                  SOME (fc, m, ec) => (fc, m :: ec)
                | NONE => (afterDot, [])
            in
              if not (allDecDigits fracCps) then PNotNum
              else if null intCps andalso null fracCps then PNotNum
              else if null fracCps andalso null expCps then PNotNum
              else
                case parseExponent (defaultFmt, expCps) of
                  NONE => PNotNum
                | SOME (fmt, expVal) =>
                    let
                      val allDigs = toDigList intCps @ toDigList fracCps
                      val effExp = expVal - List.length fracCps
                    in
                      decimalToFloat (fmt, isNeg, allDigs, effExp)
                    end
            end
      | NONE =>
          (* No decimal point: must have non-empty int digits and an exponent *)
          (case splitAtFirst (isExpMarkerCp, body) of
             SOME (intCps, m, ec) =>
               if null intCps orelse not (allDecDigits intCps) then PNotNum
               else
                 (case parseExponent (defaultFmt, m :: ec) of
                    NONE => PNotNum
                  | SOME (fmt, expVal) =>
                      decimalToFloat (fmt, isNeg, toDigList intCps, expVal))
           | NONE => PNotNum)
    end

  fun realToSingleNum (r : real) : num_lit option =
    case Rational.fromRealExact r of
      NONE => NONE
    | SOME rat =>
        let val isNeg = Real.signBit r in
          case rationalToSingle (isNeg, rat) of
            SOME f32 => SOME (NumSFloat f32)
          | NONE => NONE
        end

  fun coerceToSFloat (n : num_lit) : num_lit option =
    case n of
      NumSFloat _ => SOME n
    | NumDFloat r => realToSingleNum r
    | NumInt v =>
        let
          val isNeg = IntInf.< (v, z0)
          val rat = Rational.fromIntInf (IntInf.abs v)
        in
          Option.map NumSFloat (rationalToSingle (isNeg, rat))
        end
    | NumRat (p, q) =>
        let
          val isNeg = IntInf.< (p, z0)
          val rat = Rational.make (IntInf.abs p, q)
        in
          Option.map NumSFloat (rationalToSingle (isNeg, rat))
        end
    | NumComp _ => NONE

  fun coerceToDFloat (n : num_lit) : num_lit option =
    case n of
      NumDFloat _ => SOME n
    | NumSFloat r => SOME (NumDFloat r)
    | NumInt v =>
        let
          val isNeg = IntInf.< (v, z0)
          val rat = Rational.fromIntInf (IntInf.abs v)
        in
          Option.map NumDFloat (rationalToDouble (isNeg, rat))
        end
    | NumRat (p, q) =>
        let
          val isNeg = IntInf.< (p, z0)
          val rat = Rational.make (IntInf.abs p, q)
        in
          Option.map NumDFloat (rationalToDouble (isNeg, rat))
        end
    | NumComp _ => NONE

  fun isExactZeroNum (NumInt v) = IntInf.compare (v, z0) = EQUAL
    | isExactZeroNum _ = false

  fun makeComplex (re : num_lit, im : num_lit) : num_lit option =
    case (re, im) of
      (NumComp _, _) => NONE
    | (_, NumComp _) => NONE
    | (NumDFloat _, _) =>
        (case coerceToDFloat im of SOME im' => SOME (NumComp (re, im')) | NONE => NONE)
    | (_, NumDFloat _) =>
        (case coerceToDFloat re of SOME re' => SOME (NumComp (re', im)) | NONE => NONE)
    | (NumSFloat _, _) =>
        (case coerceToSFloat im of SOME im' => SOME (NumComp (re, im')) | NONE => NONE)
    | (_, NumSFloat _) =>
        (case coerceToSFloat re of SOME re' => SOME (NumComp (re', im)) | NONE => NONE)
    | _ =>
        if isExactZeroNum im then SOME re
        else SOME (NumComp (re, im))

  (* ---- Character name lookup (CLHS section 13.1.7 + Unicode U+...) ---- *)

  val charNames : (string * int) list = [
    ("NULL", 0), ("NUL", 0), ("SOH", 1), ("STX", 2), ("ETX", 3), ("EOT", 4),
    ("ENQ", 5), ("ACK", 6), ("BEL", 7), ("BELL", 7), ("BACKSPACE", 8), ("BS", 8),
    ("TAB", 9), ("HT", 9), ("NEWLINE", 10), ("LINEFEED", 10), ("LF", 10),
    ("VT", 11), ("VTAB", 11), ("PAGE", 12), ("FF", 12), ("RETURN", 13), ("CR", 13),
    ("SO", 14), ("SI", 15), ("DLE", 16), ("DC1", 17), ("DC2", 18), ("DC3", 19),
    ("DC4", 20), ("NAK", 21), ("SYN", 22), ("ETB", 23), ("CAN", 24), ("EM", 25),
    ("SUB", 26), ("ESC", 27), ("ESCAPE", 27), ("FS", 28), ("GS", 29), ("RS", 30),
    ("US", 31), ("SPACE", 32), ("SP", 32), ("RUBOUT", 127), ("DEL", 127), ("DELETE", 127)
  ]

  fun parseHexDigits (s : string) : int option =
    if String.size s = 0 orelse String.size s > 6 then NONE
    else
      let
        fun loop (i, acc) =
          if i >= String.size s then SOME acc
          else
            case digitVal (16, Char.ord (String.sub (s, i))) of
              NONE => NONE
            | SOME d => loop (i + 1, acc * 16 + d)
      in
        case loop (0, 0) of
          SOME cp => if Utf8.isScalar cp then SOME cp else NONE
        | NONE => NONE
      end

  fun lookupCharName (raw : string) : int option =
    let
      val upper = String.map (fn c => Char.chr (asciiUpper (Char.ord c))) raw
    in
      case List.find (fn (nm, _) => nm = upper) charNames of
        SOME (_, cp) => SOME cp
      | NONE =>
          if String.size upper >= 3 andalso String.isPrefix "U+" upper then
            parseHexDigits (String.extract (upper, 2, NONE))
          else NONE
    end

  (* ---- Stream representation ---- *)

  type pos_rec = {line : int, col : int, offset : int}

  type stream = {
    cfg : config,
    file : string,
    src : string,
    limit : int,
    offset : int ref,
    line : int ref,
    col : int ref,
    lastPos : pos_rec ref,
    unread : (int * pos_rec) list ref
  }

  fun openStringRange (cfg : config, file : string, src : string, startByte : int, endByte : int) : stream =
    {
      cfg = cfg,
      file = file,
      src = src,
      limit = endByte,
      offset = ref startByte,
      line = ref 1,
      col = ref 1,
      lastPos = ref {line = 1, col = 1, offset = startByte},
      unread = ref []
    }

  fun openString (cfg : config, file : string, src : string) : stream =
    openStringRange (cfg, file, src, 0, String.size src)

  fun openInStream (cfg : config, file : string, ins : TextIO.instream) : stream =
    openString (cfg, file, TextIO.inputAll ins)

  fun curPos (st : stream) : pos_rec =
    case !(#unread st) of
      (_, p) :: _ => p
    | [] => {line = !(#line st), col = !(#col st), offset = !(#offset st)}

  fun streamPos (st : stream) : {line : int, col : int, offset : int} =
    curPos st

  fun makeSpan (st : stream, p0 : pos_rec, p1 : pos_rec) : S.span =
    S.makeSpan {
      file = #file st,
      line = #line p0,
      col = #col p0,
      endLine = #line p1,
      endCol = #col p1
    }

  fun curSpan (st : stream) : S.span =
    let val p = curPos st in makeSpan (st, p, p) end

  fun advancePos (p : pos_rec, cp : int, width : int) : pos_rec =
    if cp = 10 then
      {line = #line p + 1, col = 1, offset = #offset p + width}
    else
      {line = #line p, col = #col p + 1, offset = #offset p + width}

  fun peekChar (st : stream) : int option =
    case !(#unread st) of
      (cp, _) :: _ => SOME cp
    | [] =>
        let val off = !(#offset st) in
          if off >= #limit st then NONE
          else
            let val (cp, _) = Utf8.next (#src st, off) in
              SOME cp
            end
        end

  fun readChar (st : stream) : int option =
    case !(#unread st) of
      (cp, prevP) :: rest =>
        (#unread st := rest;
         #lastPos st := prevP;
         SOME cp)
    | [] =>
        let val off = !(#offset st) in
          if off >= #limit st then NONE
          else
            let
              val (cp, w) = Utf8.next (#src st, off)
              val nextOff = Int.min (#limit st, off + w)
              val prevP = {line = !(#line st), col = !(#col st), offset = off}
              val p' = advancePos (prevP, cp, nextOff - off)
            in
              #lastPos st := prevP;
              #offset st := #offset p';
              #line st := #line p';
              #col st := #col p';
              SOME cp
            end
        end

  fun unreadChar (st : stream, cp : int) : unit =
    #unread st := (cp, !(#lastPos st)) :: !(#unread st)

  fun failAt (st : stream, p0 : pos_rec, kind : err_kind, msg : string) : 'a =
    raise ReadError {span = makeSpan (st, p0, curPos st), kind = kind, message = msg}

  (* ---- Internal reader engine ---- *)

  datatype label_state = LabelOpen | LabelClosed

  val opaqueSeqHookRef : (ClSym.sym -> spanned list option) ref = ref (fn _ => NONE)
  val opaqueStrHookRef : (ClSym.sym -> string option) ref = ref (fn _ => NONE)
  fun setOpaqueSeqHook f = opaqueSeqHookRef := f
  fun setOpaqueStrHook f = opaqueStrHookRef := f

  val nextGlobalLabelId : int ref = ref 1
  fun allocLabelIntId () : int =
    let val id = !nextGlobalLabelId in
      nextGlobalLabelId := id + 1;
      id
    end

  type ctx = {
    cfg : config,
    labels : (int * label_state) StringMap.map ref,
    unwrapped : IntSet.set,
    bqDepth : int,
    preservingWs : bool
  }

  datatype list_item =
      ItemClose of S.span
    | ItemDot of S.span
    | ItemElem of spanned

  fun isSuppressed (ctx : ctx) : bool = !(#readSuppress (#cfg ctx))

  fun symDatum (s : ClSym.sym, sp : S.span) : spanned =
    if ClSym.isNil s then Spanned (SAtom ANil, sp)
    else if ClSym.isT s then Spanned (SAtom AT, sp)
    else Spanned (SAtom (ASym s), sp)

  fun makeListSpanned (xs : spanned list, tail : spanned, fullSp : S.span) : spanned =
    let
      val node =
        List.foldr
          (fn (elem, acc) =>
            let val csp = S.join (spanOf elem, spanOf acc) in
              Spanned (SCons (elem, acc), csp)
            end)
          tail
          xs
    in
      Spanned (nodeOf node, fullSp)
    end

  fun makeAbbrev (sym : ClSym.sym, arg : spanned, p0 : pos_rec, st : stream) : spanned =
    let
      val fullSp = makeSpan (st, p0, curPos st)
      val nilSp = Spanned (SAtom ANil, fullSp)
      val tail = Spanned (SCons (arg, nilSp), fullSp)
    in
      Spanned (SCons (symDatum (sym, fullSp), tail), fullSp)
    end

  fun internCl (reg : P.registry, name : string) : ClSym.sym =
    #1 (P.intern (reg, name, P.clPackage reg))

  fun readExtendedToken (ctx : ctx, st : stream, initChars : (int * bool) list, startPos : pos_rec)
    : (int * bool) list * bool * pos_rec =
    let
      val rt = !(#readtable (#cfg ctx))
      val sup = isSuppressed ctx

      fun readEscapedChar () : int =
        case readChar st of
          NONE => failAt (st, startPos, ErrEof, "unexpected end of input after \\")
        | SOME cp => cp

      fun loopMulti (acc : (int * bool) list) : (int * bool) list * bool * pos_rec =
        case readChar st of
          NONE => failAt (st, startPos, ErrEof, "unterminated |...| symbol escape")
        | SOME cp =>
            case Rt.syntaxTrait (rt, cp) of
              Rt.MultipleEscape => loopNormal (acc, true)
            | Rt.SingleEscape =>
                let val c = readEscapedChar () in
                  loopMulti ((c, true) :: acc)
                end
            | _ => loopMulti ((cp, true) :: acc)

      and loopNormal (acc : (int * bool) list, hadMulti : bool) : (int * bool) list * bool * pos_rec =
        case peekChar st of
          NONE => (List.rev acc, hadMulti, curPos st)
        | SOME cp =>
            case Rt.syntaxTrait (rt, cp) of
              Rt.Constituent =>
                (ignore (readChar st);
                 if not sup andalso Rt.isInvalidConstituent cp then
                   failAt (st, startPos, ErrSyntax,
                           "invalid constituent character code " ^ Int.toString cp)
                 else ();
                 loopNormal ((cp, false) :: acc, hadMulti))
            | Rt.NonTerminatingMacro =>
                (ignore (readChar st);
                 loopNormal ((cp, false) :: acc, hadMulti))
            | Rt.SingleEscape =>
                let
                  val _ = readChar st
                  val c = readEscapedChar ()
                in
                  loopNormal ((c, true) :: acc, hadMulti)
                end
            | Rt.MultipleEscape =>
                (ignore (readChar st);
                 loopMulti acc)
            | Rt.TerminatingMacro =>
                (List.rev acc, hadMulti, curPos st)
            | Rt.Whitespace =>
                let val endPos = curPos st in
                  if not (#preservingWs ctx) then ignore (readChar st) else ();
                  (List.rev acc, hadMulti, endPos)
                end
    in
      loopNormal (initChars, false)
    end

  fun interpretSymbolToken (ctx : ctx, st : stream, p0 : pos_rec, endP : pos_rec,
                            chars : (int * bool) list, hadMulti : bool) : spanned =
    let
      val sp = makeSpan (st, p0, endP)
      val cfg = #cfg ctx
      val rt = !(#readtable cfg)
      val caseMode = Rt.readtableCase rt
      val pkgReg = #pkgReg cfg
      val curPkg = !(#package cfg)

      (* Partition chars at unescaped ':' (code 58) *)
      fun findColons ([], _, acc) = List.rev acc
        | findColons ((58, false) :: rest, idx, acc) = findColons (rest, idx + 1, idx :: acc)
        | findColons (_ :: rest, idx, acc) = findColons (rest, idx + 1, acc)

      val colonIdxs = findColons (chars, 0, [])

      fun slice (xs, lo, hi) =
        List.take (List.drop (xs, lo), hi - lo)

      fun resolveSym () : ClSym.sym =
        case colonIdxs of
          [] =>
            let val name = Rt.applyCase (caseMode, chars) in
              #1 (P.intern (pkgReg, name, curPkg))
              handle P.PackageError {message, ...} => failAt (st, p0, ErrPackage, message)
            end
        | [0] =>
            if List.length chars = 1 andalso not hadMulti then
              failAt (st, p0, ErrSyntax, "missing symbol name after ':'")
            else
              let
                val name = Rt.applyCase (caseMode, tl chars)
                val kwPkg = P.keywordPackage pkgReg
              in
                #1 (P.intern (pkgReg, name, kwPkg))
                handle P.PackageError {message, ...} => failAt (st, p0, ErrPackage, message)
              end
        | [c] =>
            if c + 1 = List.length chars andalso not hadMulti then
              failAt (st, p0, ErrSyntax, "missing symbol name after package marker ':'")
            else
              let
                val pkgName = Rt.applyCase (caseMode, slice (chars, 0, c))
                val symName = Rt.applyCase (caseMode, List.drop (chars, c + 1))
                val pkg =
                  case P.findPackageIn (pkgReg, curPkg, pkgName) of
                    SOME p => p
                  | NONE => failAt (st, p0, ErrPackage, "package \"" ^ pkgName ^ "\" not found")
              in
                if P.packageEqual (pkg, P.keywordPackage pkgReg) then
                  #1 (P.intern (pkgReg, symName, pkg))
                else
                  case P.findSymbol (symName, pkg) of
                    SOME (s, P.External) => s
                  | SOME (_, _) =>
                      failAt (st, p0, ErrPackage,
                              "symbol \"" ^ symName ^ "\" is not external in package \"" ^ pkgName ^ "\"")
                  | NONE =>
                      failAt (st, p0, ErrPackage,
                              "symbol \"" ^ symName ^ "\" not found in package \"" ^ pkgName ^ "\"")
              end
        | [c1, c2] =>
            if c1 = 0 orelse c2 <> c1 + 1 then
              failAt (st, p0, ErrSyntax, "invalid package marker placement")
            else if c2 + 1 = List.length chars andalso not hadMulti then
              failAt (st, p0, ErrSyntax, "missing symbol name after package marker '::'")
            else
              let
                val pkgName = Rt.applyCase (caseMode, slice (chars, 0, c1))
                val symName = Rt.applyCase (caseMode, List.drop (chars, c2 + 1))
                val pkg =
                  case P.findPackageIn (pkgReg, curPkg, pkgName) of
                    SOME p => p
                  | NONE => failAt (st, p0, ErrPackage, "package \"" ^ pkgName ^ "\" not found")
              in
                #1 (P.intern (pkgReg, symName, pkg))
                handle P.PackageError {message, ...} => failAt (st, p0, ErrPackage, message)
              end
        | _ => failAt (st, p0, ErrSyntax, "too many package markers ':' in token")
    in
      symDatum (resolveSym (), sp)
    end

  fun interpretToken (ctx : ctx, st : stream, p0 : pos_rec, endP : pos_rec,
                      chars : (int * bool) list, hadMulti : bool) : spanned =
    let
      val sp = makeSpan (st, p0, endP)
    in
      if isSuppressed ctx then Spanned (SAtom ANil, sp)
      else
        let
          val allUnescaped = List.all (fn (_, esc) => not esc) chars
          val allUnescapedDots =
            not hadMulti andalso not (null chars) andalso List.all (fn (cp, esc) => cp = 46 andalso not esc) chars
        in
          if allUnescapedDots then
            if List.length chars = 1 then
              failAt (st, p0, ErrSyntax, "dot '.' in invalid context")
            else
              failAt (st, p0, ErrSyntax, "too many dots in token")
          else if allUnescaped andalso not hadMulti then
            let
              val cps = List.map #1 chars
              val base = !(#readBase (#cfg ctx))
              val fmt = !(#defaultFloatFormat (#cfg ctx))
            in
              case parseNumericCps (base, fmt, cps) of
                PNumOk n => Spanned (SAtom (ANum n), sp)
              | PNumErr msg => failAt (st, p0, ErrSyntax, msg)
              | PNotNum => interpretSymbolToken (ctx, st, p0, endP, chars, hadMulti)
            end
          else
            interpretSymbolToken (ctx, st, p0, endP, chars, hadMulti)
        end
    end

  fun makeStreamOps (ctx : ctx, st : stream) : spanned Rt.stream_ops =
    {
      peekChar = fn () => peekChar st,
      readChar = fn () => readChar st,
      unreadChar = fn cp => unreadChar (st, cp),
      read = fn () => readRequired ({cfg = #cfg ctx, labels = #labels ctx, unwrapped = IntSet.empty,
                                     bqDepth = #bqDepth ctx, preservingWs = false}, st),
      readPreservingWhitespace = fn () =>
        readRequired ({cfg = #cfg ctx, labels = #labels ctx, unwrapped = IntSet.empty,
                       bqDepth = #bqDepth ctx, preservingWs = true}, st),
      readDelimitedList = fn (delimCp, recP) => readDelimitedInternal (ctx, st, delimCp, recP),
      readSuppress = fn () => isSuppressed ctx,
      span = fn () => curSpan st
    }

  and readRequired (ctx : ctx, st : stream) : spanned =
    case readMaybe (ctx, st, false) of
      SOME d => d
    | NONE => failAt (st, curPos st, ErrEof, "unexpected end of input")

  and readMaybe (ctx : ctx, st : stream, allowTopEof : bool) : spanned option =
    let
      val rt = !(#readtable (#cfg ctx))
      fun loop () =
        let val p0 = curPos st in
          case readChar st of
            NONE =>
              if allowTopEof then NONE
              else failAt (st, p0, ErrEof, "unexpected end of input")
          | SOME cp =>
              case Rt.syntaxTrait (rt, cp) of
                Rt.Whitespace => loop ()
              | Rt.TerminatingMacro => invokeMacro (ctx, st, p0, cp, loop)
              | Rt.NonTerminatingMacro => invokeMacro (ctx, st, p0, cp, loop)
              | Rt.SingleEscape =>
                  (case readChar st of
                     NONE => failAt (st, p0, ErrEof, "unexpected end of input after \\")
                   | SOME c =>
                       let val (chars, hm, endP) = readExtendedToken (ctx, st, [(c, true)], p0) in
                         SOME (interpretToken (ctx, st, p0, endP, chars, hm))
                       end)
              | Rt.MultipleEscape =>
                  let
                    val (chars, hm, endP) =
                      readMultipleStart (ctx, st, p0)
                  in
                    SOME (interpretToken (ctx, st, p0, endP, chars, hm))
                  end
              | Rt.Constituent =>
                  (if not (isSuppressed ctx) andalso Rt.isInvalidConstituent cp then
                     failAt (st, p0, ErrSyntax,
                             "invalid constituent character code " ^ Int.toString cp)
                   else ();
                   let val (chars, hm, endP) = readExtendedToken (ctx, st, [(cp, false)], p0) in
                     SOME (interpretToken (ctx, st, p0, endP, chars, hm))
                   end)
        end
    in
      loop ()
    end

  and readMultipleStart (ctx : ctx, st : stream, p0 : pos_rec) : (int * bool) list * bool * pos_rec =
    let
      val rt = !(#readtable (#cfg ctx))
      fun loopMulti acc =
        case readChar st of
          NONE => failAt (st, p0, ErrEof, "unterminated |...| symbol escape")
        | SOME cp =>
            case Rt.syntaxTrait (rt, cp) of
              Rt.MultipleEscape => readExtendedToken (ctx, st, acc, p0)
            | Rt.SingleEscape =>
                (case readChar st of
                   NONE => failAt (st, p0, ErrEof, "unexpected end of input after \\")
                 | SOME c => loopMulti ((c, true) :: acc))
            | _ => loopMulti ((cp, true) :: acc)
    in
      loopMulti []
    end

  and invokeMacro (ctx : ctx, st : stream, p0 : pos_rec, cp : int, onEmpty : unit -> spanned option)
    : spanned option =
    let
      val rt = !(#readtable (#cfg ctx))
    in
      case Rt.getMacroCharacter (rt, cp) of
        (NONE, _) =>
          failAt (st, p0, ErrSyntax, "macro character has no handler")
      | (SOME (Rt.UserMacro f), _) =>
          (case f (makeStreamOps (ctx, st), cp) of
             Rt.MacroNoValue => onEmpty ()
           | Rt.MacroValue d =>
               if isSuppressed ctx then SOME (Spanned (SAtom ANil, spanOf d))
               else SOME d)
      | (SOME (Rt.BuiltinMacro m), _) =>
          (case runStdMacro (ctx, st, p0, cp, m) of
             Rt.MacroNoValue => onEmpty ()
           | Rt.MacroValue d => SOME d)
    end
    (* Wait: onEmpty returns 'a = spanned option, so wrap SOME in UserMacro/BuiltinMacro *)

  and runStdMacro (ctx : ctx, st : stream, p0 : pos_rec, dispCp : int, m : Rt.std_macro)
    : spanned Rt.macro_result =
    case m of
      Rt.StdSemicolon =>
        let
          fun skip () =
            case readChar st of
              NONE => Rt.MacroNoValue
            | SOME 10 => Rt.MacroNoValue
            | SOME _ => skip ()
        in
          skip ()
        end
    | Rt.StdRParen =>
        failAt (st, p0, ErrSyntax, "unmatched closing parenthesis ')'")
    | Rt.StdQuote =>
        let
          val innerCtx = {
            cfg = #cfg ctx,
            labels = #labels ctx,
            unwrapped = IntSet.empty,
            bqDepth = #bqDepth ctx,
            preservingWs = #preservingWs ctx
          }
          val body = readRequired (innerCtx, st)
        in
          if isSuppressed ctx then Rt.MacroValue (Spanned (SAtom ANil, makeSpan (st, p0, curPos st)))
          else
            let val qSym = internCl (#pkgReg (#cfg ctx), "QUOTE") in
              Rt.MacroValue (makeAbbrev (qSym, body, p0, st))
            end
        end
    | Rt.StdBackquote =>
        let
          val innerCtx = {
            cfg = #cfg ctx,
            labels = #labels ctx,
            unwrapped = IntSet.empty,
            bqDepth = #bqDepth ctx + 1,
            preservingWs = #preservingWs ctx
          }
          val body = readRequired (innerCtx, st)
        in
          if isSuppressed ctx then Rt.MacroValue (Spanned (SAtom ANil, makeSpan (st, p0, curPos st)))
          else Rt.MacroValue (makeAbbrev (quasiquoteSym, body, p0, st))
        end
    | Rt.StdComma =>
        let
          val marker =
            case peekChar st of
              SOME 64 => (ignore (readChar st); unquoteSplicingSym)   (* ,@ *)
            | SOME 46 => (ignore (readChar st); unquoteNsplicingSym)  (* ,. *)
            | _ => unquoteSym
        in
          if not (isSuppressed ctx) andalso #bqDepth ctx <= 0 then
            failAt (st, p0, ErrSyntax, "comma outside backquote")
          else
            let
              val nextDepth = if #bqDepth ctx > 0 then #bqDepth ctx - 1 else 0
              val innerCtx = {
                cfg = #cfg ctx,
                labels = #labels ctx,
                unwrapped = IntSet.empty,
                bqDepth = nextDepth,
                preservingWs = #preservingWs ctx
              }
              val body = readRequired (innerCtx, st)
            in
              if isSuppressed ctx then Rt.MacroValue (Spanned (SAtom ANil, makeSpan (st, p0, curPos st)))
              else Rt.MacroValue (makeAbbrev (marker, body, p0, st))
            end
        end
    | Rt.StdString =>
        let
          val rt = !(#readtable (#cfg ctx))
          val buf = CharBuf.new 32
          fun loop () =
            case readChar st of
              NONE => failAt (st, p0, ErrEof, "unterminated string literal")
            | SOME cp =>
                if cp = dispCp then ()
                else if Rt.syntaxTrait (rt, cp) = Rt.SingleEscape then
                  (case readChar st of
                     NONE => failAt (st, p0, ErrEof, "unterminated string escape")
                   | SOME c => (CharBuf.pushString (buf, Utf8.encode c); loop ()))
                else (CharBuf.pushString (buf, Utf8.encode cp); loop ())
          val () = loop ()
          val sp = makeSpan (st, p0, curPos st)
        in
          if isSuppressed ctx then Rt.MacroValue (Spanned (SAtom ANil, sp))
          else Rt.MacroValue (Spanned (SStr (CharBuf.toString buf), sp))
        end
    | Rt.StdLParen =>
        Rt.MacroValue (readParenList (ctx, st, p0))
    | Rt.StdDispatch =>
        runDispatch (ctx, st, p0, dispCp)

  and readListItem (ctx : ctx, st : stream) : list_item =
    let
      val rt = !(#readtable (#cfg ctx))
      fun loop () =
        let val p0 = curPos st in
          case readChar st of
            NONE => failAt (st, p0, ErrEof, "unterminated list")
          | SOME cp =>
              case Rt.syntaxTrait (rt, cp) of
                Rt.Whitespace => loop ()
              | Rt.TerminatingMacro =>
                  (case Rt.getMacroCharacter (rt, cp) of
                     (SOME (Rt.BuiltinMacro Rt.StdRParen), _) =>
                       ItemClose (makeSpan (st, p0, curPos st))
                   | (SOME (Rt.UserMacro f), _) =>
                       (case f (makeStreamOps (ctx, st), cp) of
                          Rt.MacroNoValue => loop ()
                        | Rt.MacroValue d => ItemElem d)
                   | (SOME (Rt.BuiltinMacro m), _) =>
                       (case runStdMacro (ctx, st, p0, cp, m) of
                          Rt.MacroNoValue => loop ()
                        | Rt.MacroValue d => ItemElem d)
                   | (NONE, _) => failAt (st, p0, ErrSyntax, "macro character has no handler"))
              | Rt.NonTerminatingMacro =>
                  (case Rt.getMacroCharacter (rt, cp) of
                     (SOME (Rt.UserMacro f), _) =>
                       (case f (makeStreamOps (ctx, st), cp) of
                          Rt.MacroNoValue => loop ()
                        | Rt.MacroValue d => ItemElem d)
                   | (SOME (Rt.BuiltinMacro m), _) =>
                       (case runStdMacro (ctx, st, p0, cp, m) of
                          Rt.MacroNoValue => loop ()
                        | Rt.MacroValue d => ItemElem d)
                   | (NONE, _) => failAt (st, p0, ErrSyntax, "macro character has no handler"))
              | Rt.SingleEscape =>
                  (case readChar st of
                     NONE => failAt (st, p0, ErrEof, "unexpected end of input after \\")
                   | SOME c =>
                       let val (chars, hm, endP) = readExtendedToken (ctx, st, [(c, true)], p0) in
                         ItemElem (interpretToken (ctx, st, p0, endP, chars, hm))
                       end)
              | Rt.MultipleEscape =>
                  let val (chars, hm, endP) = readMultipleStart (ctx, st, p0) in
                    ItemElem (interpretToken (ctx, st, p0, endP, chars, hm))
                  end
              | Rt.Constituent =>
                  (if not (isSuppressed ctx) andalso Rt.isInvalidConstituent cp then
                     failAt (st, p0, ErrSyntax,
                             "invalid constituent character code " ^ Int.toString cp)
                   else ();
                   let
                     val (chars, hm, endP) = readExtendedToken (ctx, st, [(cp, false)], p0)
                     val allUnescapedDots =
                       not hm andalso not (null chars) andalso List.all (fn (c, esc) => c = 46 andalso not esc) chars
                   in
                     if allUnescapedDots then
                       if List.length chars = 1 then
                         ItemDot (makeSpan (st, p0, endP))
                       else if isSuppressed ctx then
                         ItemElem (Spanned (SAtom ANil, makeSpan (st, p0, endP)))
                       else
                         failAt (st, p0, ErrSyntax, "too many dots in token")
                     else
                       ItemElem (interpretToken (ctx, st, p0, endP, chars, hm))
                   end)
        end
    in
      loop ()
    end

  and readParenList (ctx : ctx, st : stream, p0 : pos_rec) : spanned =
    let
      val elemCtx = {
        cfg = #cfg ctx,
        labels = #labels ctx,
        unwrapped = IntSet.empty,
        bqDepth = #bqDepth ctx,
        preservingWs = false
      }
      val sup = isSuppressed ctx
      fun loop acc =
        case readListItem (elemCtx, st) of
          ItemClose endSp =>
            let val fullSp = S.join (makeSpan (st, p0, p0), endSp) in
              if sup then Spanned (SAtom ANil, fullSp)
              else makeListSpanned (List.rev acc, Spanned (SAtom ANil, fullSp), fullSp)
            end
        | ItemDot dotSp =>
            if sup then loop acc
            else if null acc then
              raise ReadError {span = dotSp, kind = ErrSyntax, message = "dot '.' before any list elements"}
            else
              let
                val tail = readRequired (elemCtx, st)
                fun expectClose () =
                  case readListItem (elemCtx, st) of
                    ItemClose endSp =>
                      let val fullSp = S.join (makeSpan (st, p0, p0), endSp) in
                        if sup then Spanned (SAtom ANil, fullSp)
                        else makeListSpanned (List.rev acc, tail, fullSp)
                      end
                  | ItemDot sp2 =>
                      if sup then expectClose ()
                      else raise ReadError {span = sp2, kind = ErrSyntax, message = "multiple dots in list"}
                  | ItemElem e =>
                      if sup then expectClose ()
                      else raise ReadError {span = spanOf e, kind = ErrSyntax, message = "more than one object follows '.' in list"}
              in
                expectClose ()
              end
        | ItemElem e => loop (e :: acc)
    in
      loop []
    end

  and readDelimitedInternal (ctx : ctx, st : stream, delimCp : int, recP : bool) : spanned list =
    let
      val rt = !(#readtable (#cfg ctx))
      val labelsRef = if recP then #labels ctx else ref StringMap.empty
      val elemCtx = {
        cfg = #cfg ctx,
        labels = labelsRef,
        unwrapped = IntSet.empty,
        bqDepth = #bqDepth ctx,
        preservingWs = false
      }
      fun loop acc =
        let val p0 = curPos st in
          case readChar st of
            NONE => failAt (st, p0, ErrEof, "unterminated delimited list")
          | SOME cp =>
              if cp = delimCp then List.rev acc
              else
                case Rt.syntaxTrait (rt, cp) of
                  Rt.Whitespace => loop acc
                | Rt.TerminatingMacro =>
                    (case invokeMacro (elemCtx, st, p0, cp, fn () => NONE) of
                       NONE => loop acc
                     | SOME d => loop (d :: acc))
                | Rt.NonTerminatingMacro =>
                    (case invokeMacro (elemCtx, st, p0, cp, fn () => NONE) of
                       NONE => loop acc
                     | SOME d => loop (d :: acc))
                | Rt.SingleEscape =>
                    (case readChar st of
                       NONE => failAt (st, p0, ErrEof, "unexpected end of input after \\")
                     | SOME c =>
                         let val (chars, hm, endP) = readExtendedToken (elemCtx, st, [(c, true)], p0) in
                           loop (interpretToken (elemCtx, st, p0, endP, chars, hm) :: acc)
                         end)
                | Rt.MultipleEscape =>
                    let val (chars, hm, endP) = readMultipleStart (elemCtx, st, p0) in
                      loop (interpretToken (elemCtx, st, p0, endP, chars, hm) :: acc)
                    end
                | Rt.Constituent =>
                    (if not (isSuppressed elemCtx) andalso Rt.isInvalidConstituent cp then
                       failAt (st, p0, ErrSyntax,
                               "invalid constituent character code " ^ Int.toString cp)
                     else ();
                     let val (chars, hm, endP) = readExtendedToken (elemCtx, st, [(cp, false)], p0) in
                       loop (interpretToken (elemCtx, st, p0, endP, chars, hm) :: acc)
                     end)
        end
    in
      loop []
    end

  and runDispatch (ctx : ctx, st : stream, p0 : pos_rec, dispCp : int) : spanned Rt.macro_result =
    let
      val rt = !(#readtable (#cfg ctx))
      val sup = isSuppressed ctx

      fun readInfixArg (acc : IntInf.int, saw : bool) : IntInf.int option =
        case peekChar st of
          SOME cp =>
            if cp >= 48 andalso cp <= 57 then
              (ignore (readChar st);
               readInfixArg (IntInf.+ (IntInf.* (acc, z10), IntInf.fromInt (cp - 48)), true))
            else if saw then SOME acc
            else NONE
        | NONE => if saw then SOME acc else NONE

      val argOpt = readInfixArg (z0, false)
    in
      case readChar st of
        NONE => failAt (st, p0, ErrEof, "unexpected end of input in dispatch macro")
      | SOME subCp =>
          case Rt.getDispatchMacroCharacter (rt, dispCp, subCp) of
            NONE =>
              if sup then Rt.MacroValue (Spanned (SAtom ANil, makeSpan (st, p0, curPos st)))
              else failAt (st, p0, ErrSyntax,
                           "no dispatch function defined for #" ^ Utf8.encode subCp)
          | SOME (Rt.UserDispatch f) =>
              (case f (makeStreamOps (ctx, st), CodePoint.toUpper subCp, argOpt) of
                 Rt.MacroNoValue => Rt.MacroNoValue
               | Rt.MacroValue d =>
                   if sup then Rt.MacroValue (Spanned (SAtom ANil, spanOf d))
                   else Rt.MacroValue d)
          | SOME (Rt.BuiltinDispatch d) =>
              runStdDispatch (ctx, st, p0, argOpt, d)
    end

  and runStdDispatch (ctx : ctx, st : stream, p0 : pos_rec, argOpt : IntInf.int option, d : Rt.std_dispatch)
    : spanned Rt.macro_result =
    let
      val cfg = #cfg ctx
      val sup = isSuppressed ctx
      val rt = !(#readtable cfg)

      fun rejectInfix name =
        case (sup, argOpt) of
          (false, SOME _) => failAt (st, p0, ErrSyntax, "infix argument not allowed on " ^ name)
        | _ => ()

      fun checkSmallInt (name : string, n : IntInf.int) : int =
        if IntInf.< (n, z0) orelse IntInf.> (n, maxSmallIntInf) then
          failAt (st, p0, ErrSyntax, name ^ " infix argument out of range")
        else IntInf.toInt n

      fun readInnerPreserving () =
        readRequired ({
          cfg = cfg,
          labels = #labels ctx,
          unwrapped = IntSet.empty,
          bqDepth = #bqDepth ctx,
          preservingWs = #preservingWs ctx
        }, st)

      fun readInnerSuppressed () =
        let
          val prevSup = !(#readSuppress cfg)
          val () = #readSuppress cfg := true
          val res =
            readRequired ({
              cfg = cfg,
              labels = #labels ctx,
              unwrapped = IntSet.empty,
              bqDepth = #bqDepth ctx,
              preservingWs = #preservingWs ctx
            }, st)
            handle e => (#readSuppress cfg := prevSup; raise e)
        in
          #readSuppress cfg := prevSup;
          res
        end
    in
      case d of
        Rt.DispUnknown =>
          failAt (st, p0, ErrSyntax, "illegal sharp dispatch syntax")
      | Rt.DispSharpQuote =>
          let
            val () = rejectInfix "#'"
            val body = readInnerPreserving ()
          in
            if sup then Rt.MacroValue (Spanned (SAtom ANil, makeSpan (st, p0, curPos st)))
            else
              let val fnSym = internCl (#pkgReg cfg, "FUNCTION") in
                Rt.MacroValue (makeAbbrev (fnSym, body, p0, st))
              end
          end
      | Rt.DispLParen =>
          let
            val elems = readDelimitedInternal (ctx, st, 41, true)
            val sp = makeSpan (st, p0, curPos st)
          in
            if sup then Rt.MacroValue (Spanned (SAtom ANil, sp))
            else
              case argOpt of
                NONE => Rt.MacroValue (Spanned (SVec (Vector.fromList elems), sp))
              | SOME nInf =>
                  let
                    val n = checkSmallInt ("#(", nInf)
                    val len = List.length elems
                  in
                    if len > n then
                      failAt (st, p0, ErrSyntax, "vector initializer longer than specified length")
                    else if len = 0 andalso n > 0 then
                      failAt (st, p0, ErrSyntax, "vector length > 0 requires at least one element")
                    else if len = n then
                      Rt.MacroValue (Spanned (SVec (Vector.fromList elems), sp))
                    else
                      let
                        val last = List.last elems
                        val pad = List.tabulate (n - len, fn _ => last)
                      in
                        Rt.MacroValue (Spanned (SVec (Vector.fromList (elems @ pad)), sp))
                      end
                  end
          end
      | Rt.DispStar =>
          let
            fun readBits acc =
              case readChar st of
                NONE => List.rev acc
              | SOME cp =>
                  case Rt.syntaxTrait (rt, cp) of
                    Rt.Whitespace =>
                      (if #preservingWs ctx then unreadChar (st, cp) else ();
                       List.rev acc)
                  | Rt.TerminatingMacro =>
                      (unreadChar (st, cp); List.rev acc)
                  | Rt.Constituent =>
                      if cp = 48 then readBits (false :: acc)
                      else if cp = 49 then readBits (true :: acc)
                      else if sup then readBits acc
                      else failAt (st, p0, ErrSyntax, "invalid character in #* bit-vector")
                  | _ =>
                      if sup then readBits acc
                      else failAt (st, p0, ErrSyntax, "invalid escape in #* bit-vector")
            val bits = readBits []
            val sp = makeSpan (st, p0, curPos st)
          in
            if sup then Rt.MacroValue (Spanned (SAtom ANil, sp))
            else
              case argOpt of
                NONE => Rt.MacroValue (Spanned (SBitVec (Vector.fromList bits), sp))
              | SOME nInf =>
                  let
                    val n = checkSmallInt ("#*", nInf)
                    val len = List.length bits
                  in
                    if len > n then
                      failAt (st, p0, ErrSyntax, "bit-vector literal longer than specified length")
                    else if len = 0 andalso n > 0 then
                      failAt (st, p0, ErrSyntax, "bit-vector length > 0 requires at least one bit")
                    else if len = n then
                      Rt.MacroValue (Spanned (SBitVec (Vector.fromList bits), sp))
                    else
                      let
                        val last = List.last bits
                        val pad = List.tabulate (n - len, fn _ => last)
                      in
                        Rt.MacroValue (Spanned (SBitVec (Vector.fromList (bits @ pad)), sp))
                      end
                  end
          end
      | Rt.DispColon =>
          let
            val () = rejectInfix "#:"
            val tokStart = curPos st
            val (chars, hadMulti, endP) = readExtendedToken (ctx, st, [], tokStart)
            val sp = makeSpan (st, p0, endP)
          in
            if sup then Rt.MacroValue (Spanned (SAtom ANil, sp))
            else if null chars andalso not hadMulti then
              failAt (st, p0, ErrSyntax, "missing symbol name after #:")
            else if List.exists (fn (cp, esc) => cp = 58 andalso not esc) chars then
              failAt (st, p0, ErrSyntax, "package marker ':' not allowed in #: uninterned symbol")
            else
              let
                val name = Rt.applyCase (Rt.readtableCase rt, chars)
              in
                Rt.MacroValue (Spanned (SAtom (ASym (ClSym.makeSymbol name)), sp))
              end
          end
      | Rt.DispDot =>
          let
            val () = rejectInfix "#."
          in
            if sup then
              (ignore (readInnerSuppressed ());
               Rt.MacroValue (Spanned (SAtom ANil, makeSpan (st, p0, curPos st))))
            else if not (!(#readEval cfg)) then
              failAt (st, p0, ErrReadEval, "read-time evaluation #. disabled (*read-eval* is NIL)")
            else
              let
                val formCtx = {
                  cfg = cfg,
                  labels = #labels ctx,
                  unwrapped = IntSet.empty,
                  bqDepth = 0,
                  preservingWs = #preservingWs ctx
                }
                val form = readRequired (formCtx, st)
              in
                case !(#evalHook cfg) of
                  SOME evalFn => Rt.MacroValue (evalFn form)
                | NONE => failAt (st, p0, ErrReadEval, "no #. evaluator hook installed")
              end
          end
      | Rt.DispRadix r0 =>
          let
            val radix =
              if r0 = 0 then
                case argOpt of
                  SOME nInf =>
                    if sup then 10
                    else
                      let val r = checkSmallInt ("#R", nInf) in
                        if r >= 2 andalso r <= 36 then r
                        else failAt (st, p0, ErrSyntax, "radix in #nR must be between 2 and 36")
                      end
                | NONE =>
                    if sup then 10
                    else failAt (st, p0, ErrSyntax, "#R requires a radix argument 2..36")
              else
                (rejectInfix "#B/#O/#X"; r0)
            val tokStart = curPos st
            val (chars, hadMulti, endP) = readExtendedToken (ctx, st, [], tokStart)
            val sp = makeSpan (st, p0, endP)
          in
            if sup then Rt.MacroValue (Spanned (SAtom ANil, sp))
            else if null chars orelse hadMulti orelse List.exists #2 chars then
              failAt (st, p0, ErrSyntax, "invalid radix numeric literal")
            else
              let
                val cps = List.map #1 chars
                val (isNeg, body) =
                  case cps of
                    43 :: rest => (false, rest)
                  | 45 :: rest => (true, rest)
                  | _ => (false, cps)
              in
                case splitAtFirst (fn c => c = 47, body) of
                  SOME (numCps, _, denCps) =>
                    (case parseRatioInBase (radix, isNeg, numCps, denCps) of
                       PNumOk n => Rt.MacroValue (Spanned (SAtom (ANum n), sp))
                     | PNumErr msg => failAt (st, p0, ErrSyntax, msg)
                     | PNotNum => failAt (st, p0, ErrSyntax, "invalid radix ratio literal"))
                | NONE =>
                    (case parseDigits (radix, body) of
                       SOME v =>
                         Rt.MacroValue (Spanned (SAtom (ANum (NumInt (if isNeg then IntInf.~ v else v))), sp))
                     | NONE => failAt (st, p0, ErrSyntax, "invalid radix integer literal"))
              end
          end
      | Rt.DispComplex =>
          let
            val () = rejectInfix "#C"
            val body = readInnerPreserving ()
            val sp = makeSpan (st, p0, curPos st)
          in
            if sup then Rt.MacroValue (Spanned (SAtom ANil, sp))
            else
              case nodeOf body of
                SCons (reSp, Spanned (SCons (imSp, Spanned (SAtom ANil, _)), _)) =>
                  (case (nodeOf reSp, nodeOf imSp) of
                     (SAtom (ANum reN), SAtom (ANum imN)) =>
                       (case makeComplex (reN, imN) of
                          SOME c => Rt.MacroValue (Spanned (SAtom (ANum c), sp))
                        | NONE => failAt (st, p0, ErrSyntax, "invalid components in #C(...)"))
                   | _ => failAt (st, p0, ErrSyntax, "#C(...) components must be real numbers"))
              | _ => failAt (st, p0, ErrSyntax, "#C(...) expects a 2-element list of real numbers")
          end
      | Rt.DispArray =>
          let
            val rank =
              case argOpt of
                SOME nInf =>
                  if sup then 0 else checkSmallInt ("#A", nInf)
              | NONE =>
                  if sup then 0
                  else failAt (st, p0, ErrSyntax, "#A requires a non-negative integer rank")
            val body = readInnerPreserving ()
            val sp = makeSpan (st, p0, curPos st)
          in
            if sup then Rt.MacroValue (Spanned (SAtom ANil, sp))
            else if rank = 0 then
              Rt.MacroValue (Spanned (SArray {rank = 0, dims = [], elems = Vector.fromList [body]}, sp))
            else
              let
                fun seqToList (s : spanned) : spanned list option =
                  case nodeOf s of
                    SAtom ANil => SOME []
                  | SCons (a, d) =>
                      (case seqToList d of
                         SOME rest => SOME (a :: rest)
                       | NONE => NONE)
                  | SVec v => SOME (Vector.foldr op:: [] v)
                  | SArray {rank = 1, elems, ...} => SOME (Vector.foldr op:: [] elems)
                  | SBitVec bv =>
                      SOME (Vector.foldr (fn (b, acc) =>
                        Spanned (SAtom (ANum (NumInt (if b then z1 else z0))), spanOf s) :: acc) [] bv)
                  | SStr str =>
                      SOME (List.map (fn cp => Spanned (SAtom (AChar cp), spanOf s))
                              (Utf8.explode str))
                  | SAtom (ASym sym) => (!opaqueSeqHookRef) sym
                  | _ => NONE

                fun extract (lvl : int, node : spanned) : int list * spanned list =
                  if lvl = 0 then ([], [node])
                  else
                    case seqToList node of
                      NONE => failAt (st, p0, ErrSyntax, "non-sequence element inside #nA array")
                    | SOME [] =>
                        (* Empty sequence at this level: remaining dimensions default to 0 *)
                        (List.tabulate (lvl, fn _ => 0), [])
                    | SOME (x :: xs) =>
                        let
                          val (subDims, subElems0) = extract (lvl - 1, x)
                          val subElemsRest =
                            List.map
                              (fn y =>
                                let val (yd, ye) = extract (lvl - 1, y) in
                                  if yd <> subDims then
                                    failAt (st, p0, ErrSyntax, "ragged dimensions inside #nA array")
                                  else ye
                                end)
                              xs
                        in
                          ((1 + List.length xs) :: subDims, subElems0 @ List.concat subElemsRest)
                        end

                val (dims, elemsList) = extract (rank, body)
              in
                Rt.MacroValue (Spanned (SArray {
                  rank = rank,
                  dims = dims,
                  elems = Vector.fromList elemsList
                }, sp))
              end
          end
      | Rt.DispStruct =>
          let
            val () = rejectInfix "#S"
            val body = readInnerPreserving ()
            val sp = makeSpan (st, p0, curPos st)
          in
            if sup then Rt.MacroValue (Spanned (SAtom ANil, sp))
            else
              let
                fun improperToList (s : spanned) : spanned list option =
                  case nodeOf s of
                    SAtom ANil => SOME []
                  | SCons (a, d) =>
                      (case improperToList d of
                         SOME rest => SOME (a :: rest)
                       | NONE => NONE)
                  | _ => NONE

                fun asSym (s : spanned) : ClSym.sym option =
                  case nodeOf s of
                    SAtom ANil => SOME ClSym.nilSym
                  | SAtom AT => SOME ClSym.tSym
                  | SAtom (ASym sym) => SOME sym
                  | _ => NONE

                fun asSlotName (s : spanned) : string option =
                  case nodeOf s of
                    SAtom ANil => SOME "NIL"
                  | SAtom AT => SOME "T"
                  | SAtom (ASym sym) =>
                      (case (!opaqueStrHookRef) sym of
                         SOME str => SOME str
                       | NONE => SOME (ClSym.name sym))
                  | SStr str => SOME str
                  | SAtom (AChar cp) => SOME (Utf8.encode cp)
                  | _ => NONE

                val kwPkg = P.keywordPackage (#pkgReg cfg)

                fun parseSlots ([], acc) = List.rev acc
                  | parseSlots ([_], _) =
                      failAt (st, p0, ErrSyntax, "odd number of slot elements in #S(...)")
                  | parseSlots (k :: v :: rest, acc) =
                      case asSlotName k of
                        NONE => failAt (st, p0, ErrSyntax, "slot name in #S(...) must be a string designator")
                      | SOME nm =>
                          let
                            val kwSym = #1 (P.intern (#pkgReg cfg, nm, kwPkg))
                          in
                            parseSlots (rest, (kwSym, v) :: acc)
                          end
              in
                case improperToList body of
                  SOME (typeNode :: rest) =>
                    (case asSym typeNode of
                       NONE => failAt (st, p0, ErrSyntax, "structure name in #S(...) must be a symbol")
                     | SOME typeSym =>
                         Rt.MacroValue (Spanned (SStruct {
                           typeName = typeSym,
                           slots = parseSlots (rest, [])
                         }, sp)))
                | _ => failAt (st, p0, ErrSyntax, "#S(...) expects a non-empty proper list")
              end
          end
      | Rt.DispPathname =>
          let
            val () = rejectInfix "#P"
            val body = readInnerPreserving ()
            val sp = makeSpan (st, p0, curPos st)
          in
            if sup then Rt.MacroValue (Spanned (SAtom ANil, sp))
            else
              case nodeOf body of
                SStr s => Rt.MacroValue (Spanned (SPath s, sp))
              | SAtom (ASym sym) =>
                  (case (!opaqueStrHookRef) sym of
                     SOME s => Rt.MacroValue (Spanned (SPath s, sp))
                   | NONE => failAt (st, p0, ErrSyntax, "#P expects a string namestring"))
              | _ => failAt (st, p0, ErrSyntax, "#P expects a string namestring")
          end
      | Rt.DispLabelDef =>
          (case argOpt of
             NONE =>
               if sup then
                 (ignore (readInnerSuppressed ());
                  Rt.MacroValue (Spanned (SAtom ANil, makeSpan (st, p0, curPos st))))
               else failAt (st, p0, ErrSyntax, "#= requires an integer label")
           | SOME nInf =>
               if sup then
                 (ignore (readInnerSuppressed ());
                  Rt.MacroValue (Spanned (SAtom ANil, makeSpan (st, p0, curPos st))))
               else
                 let
                   val key = IntInf.toString nInf
                   val labelsRef = #labels ctx
                 in
                   if StringMap.member (!labelsRef, key) then
                     failAt (st, p0, ErrSyntax, "duplicate datum label #" ^ key ^ "=")
                   else
                     let
                       val id = allocLabelIntId ()
                       val () = labelsRef := StringMap.insert (!labelsRef, key, (id, LabelOpen))
                       val subCtx = {
                         cfg = cfg,
                         labels = labelsRef,
                         unwrapped = IntSet.add (#unwrapped ctx, id),
                         bqDepth = #bqDepth ctx,
                         preservingWs = #preservingWs ctx
                       }
                       val body = readRequired (subCtx, st)
                       val () = labelsRef := StringMap.insert (!labelsRef, key, (id, LabelClosed))
                       val sp = makeSpan (st, p0, curPos st)
                     in
                       Rt.MacroValue (Spanned (SLabelDef (id, body), sp))
                     end
                 end)
      | Rt.DispLabelRef =>
          (case argOpt of
             NONE =>
               if sup then Rt.MacroValue (Spanned (SAtom ANil, makeSpan (st, p0, curPos st)))
               else failAt (st, p0, ErrSyntax, "## requires an integer label")
           | SOME nInf =>
               let val sp = makeSpan (st, p0, curPos st) in
                 if sup then Rt.MacroValue (Spanned (SAtom ANil, sp))
                 else
                   let
                     val key = IntInf.toString nInf
                   in
                     case StringMap.find (!(#labels ctx), key) of
                       NONE =>
                         failAt (st, p0, ErrSyntax, "undefined datum label #" ^ key ^ "#")
                     | SOME (id, _) =>
                         if IntSet.member (#unwrapped ctx, id) then
                           failAt (st, p0, ErrSyntax, "self-referential datum label #" ^ key ^ "#")
                         else
                           Rt.MacroValue (Spanned (SLabelRef id, sp))
                   end
               end)
      | Rt.DispFeature isPlus =>
          let
            val () = rejectInfix (if isPlus then "#+" else "#-")
            val prevPkg = !(#package cfg)
            val () = #package cfg := P.keywordPackage (#pkgReg cfg)
            val featCtx = {
              cfg = cfg,
              labels = ref StringMap.empty,
              unwrapped = IntSet.empty,
              bqDepth = 0,
              preservingWs = false
            }
            val featExpr =
              readRequired (featCtx, st)
              handle e => (#package cfg := prevPkg; raise e)
            val () = #package cfg := prevPkg
          in
            if sup then
              (ignore (readInnerSuppressed ());
               Rt.MacroValue (Spanned (SAtom ANil, makeSpan (st, p0, curPos st))))
            else if evalFeature (ctx, st, p0, !(#features cfg), featExpr) = isPlus then
              Rt.MacroValue (readInnerPreserving ())
            else
              (ignore (readInnerSuppressed ());
               Rt.MacroNoValue)
          end
      | Rt.DispBlockComment =>
          let
            fun skipComment depth =
              if depth = 0 then Rt.MacroNoValue
              else
                case readChar st of
                  NONE => failAt (st, p0, ErrEof, "unterminated #| ... |# block comment")
                | SOME 35 => (* # *)
                    (case peekChar st of
                       SOME 124 => (ignore (readChar st); skipComment (depth + 1))
                     | _ => skipComment depth)
                | SOME 124 => (* | *)
                    (case peekChar st of
                       SOME 35 => (ignore (readChar st); skipComment (depth - 1))
                     | _ => skipComment depth)
                | SOME _ => skipComment depth
          in
            skipComment 1
          end
      | Rt.DispChar =>
          let
            val () = rejectInfix "#\\"
            val c0 =
              case readChar st of
                NONE => failAt (st, p0, ErrEof, "unexpected end of input after #\\")
              | SOME cp => cp
            fun collectName acc =
              case peekChar st of
                NONE => List.rev acc
              | SOME cp =>
                  case Rt.syntaxTrait (rt, cp) of
                    Rt.Constituent => (ignore (readChar st); collectName (cp :: acc))
                  | Rt.NonTerminatingMacro => (ignore (readChar st); collectName (cp :: acc))
                  | _ => List.rev acc
            val restCps = collectName []
            val () =
              if not (#preservingWs ctx) then
                case peekChar st of
                  SOME w =>
                    (case Rt.syntaxTrait (rt, w) of
                       Rt.Whitespace => ignore (readChar st)
                     | _ => ())
                | NONE => ()
              else ()
            val sp = makeSpan (st, p0, curPos st)
          in
            if sup then Rt.MacroValue (Spanned (SAtom ANil, sp))
            else if null restCps then
              Rt.MacroValue (Spanned (SAtom (AChar c0), sp))
            else
              let
                val fullName = Utf8.implode (c0 :: restCps)
              in
                case lookupCharName fullName of
                  SOME cp => Rt.MacroValue (Spanned (SAtom (AChar cp), sp))
                | NONE => failAt (st, p0, ErrSyntax, "unrecognized character name \"" ^ fullName ^ "\"")
              end
          end
    end

  and evalFeature (ctx : ctx, st : stream, p0 : pos_rec, features : ClSym.sym list, expr : spanned) : bool =
    let
      fun isOpSym (s : ClSym.sym, target : string) : bool =
        ClSym.name s = target andalso
        (ClSym.isKeyword s orelse ClSym.homePkgId s = SOME ClSym.clPkgId)

      fun properList (s : spanned) : spanned list option =
        case nodeOf s of
          SAtom ANil => SOME []
        | SCons (a, d) =>
            (case properList d of
               SOME rest => SOME (a :: rest)
             | NONE => NONE)
        | _ => NONE

      fun evalNode (s : spanned) : bool =
        case nodeOf s of
          SAtom ANil => List.exists (fn f => ClSym.equal (f, ClSym.nilSym)) features
        | SAtom AT => List.exists (fn f => ClSym.equal (f, ClSym.tSym)) features
        | SAtom (ASym sym) => List.exists (fn f => ClSym.equal (f, sym)) features
        | SCons (opNode, argsNode) =>
            let
              val opSym =
                case nodeOf opNode of
                  SAtom (ASym s) => s
                | _ => failAt (st, p0, ErrSyntax, "feature expression operator must be a symbol")
            in
              case properList argsNode of
                NONE => failAt (st, p0, ErrSyntax, "feature expression must be a proper list")
              | SOME args =>
                  if isOpSym (opSym, "AND") then List.all evalNode args
                  else if isOpSym (opSym, "OR") then List.exists evalNode args
                  else if isOpSym (opSym, "NOT") then
                    (case args of
                       [arg] => not (evalNode arg)
                     | _ => failAt (st, p0, ErrSyntax, "feature expression NOT requires 1 argument"))
                  else
                    failAt (st, p0, ErrSyntax, "unknown feature expression operator: " ^ ClSym.name opSym)
            end
        | _ => failAt (st, p0, ErrSyntax, "invalid feature expression")
    in
      evalNode expr
    end

  (* ---- Public reader entry points ---- *)

  fun readWithPreserve (st : stream, preserveWs : bool) : spanned option =
    let
      val ctx : ctx = {
        cfg = #cfg st,
        labels = ref StringMap.empty,
        unwrapped = IntSet.empty,
        bqDepth = 0,
        preservingWs = preserveWs
      }
    in
      readMaybe (ctx, st, true)
    end

  fun read (st : stream) : spanned option =
    readWithPreserve (st, false)

  fun readPreservingWhitespace (st : stream) : spanned option =
    readWithPreserve (st, true)

  fun readDelimitedList (st : stream, delimCp : int, recP : bool) : spanned list =
    let
      val ctx : ctx = {
        cfg = #cfg st,
        labels = ref StringMap.empty,
        unwrapped = IntSet.empty,
        bqDepth = 0,
        preservingWs = false
      }
    in
      readDelimitedInternal (ctx, st, delimCp, recP)
    end

  fun readFromStringRange (cfg : config, src : string, startByte : int, endByteOpt : int option, preserveWs : bool)
    : spanned option * int =
    let
      val sz = String.size src
      val endByte = Option.getOpt (endByteOpt, sz)
    in
      if startByte < 0 orelse endByte < startByte orelse endByte > sz then
        raise ReadError {span = S.noSpan, kind = ErrSyntax, message = "invalid string slice bounds"}
      else
        let
          val st = openStringRange (cfg, "<string>", src, startByte, endByte)
          val res = readWithPreserve (st, preserveWs)
        in
          (res, #offset (curPos st))
        end
    end

  fun readFromString (cfg : config, src : string) : spanned option * int =
    readFromStringRange (cfg, src, 0, NONE, false)

  fun readAll (cfg : config, file : string, src : string) : spanned list =
    let
      val st = openString (cfg, file, src)
      fun loop acc =
        case read st of
          NONE => List.rev acc
        | SOME d => loop (d :: acc)
    in
      loop []
    end

  fun readAllPlain (cfg : config, file : string, src : string) : datum list =
    List.map toPlain (readAll (cfg, file, src))

  fun completeness (cfg : config, src : string) : completeness_status =
    let
      val prevSup = !(#readSuppress cfg)
      val prevEval = !(#readEval cfg)
      val () = #readSuppress cfg := true
      val () = #readEval cfg := false
      val st = openString (cfg, "<repl>", src)
      fun drain () =
        case read st of
          NONE => Complete
        | SOME _ => drain ()
      fun restore () = (
        #readSuppress cfg := prevSup;
        #readEval cfg := prevEval
      )
      val status =
        (drain ()
         handle ReadError {span, kind, message} =>
           (case kind of
              ErrEof => Incomplete
            | _ => Invalid (span, message)))
        handle ex => (restore (); raise ex)
    in
      restore ();
      status
    end

  fun isComplete (cfg : config, src : string) : bool =
    case completeness (cfg, src) of
      Incomplete => false
    | Complete => true
    | Invalid _ => true
end
