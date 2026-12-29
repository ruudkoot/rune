(* MathmlEval: Multi-domain exact/certified Content MathML evaluator over
   Rational, Complex, RealBall (lib/math/realinf), vectors/matrices/sets/logic,
   lexical closures, plus symbolic differentiation and simplification
   (docs/plans/lib/mathml.md, M5).

   Implements: MATHML_EVAL *)
structure MathmlEval :> MATHML_EVAL =
struct
  structure T = MathmlTypes
  structure B = MathmlBuild

  datatype value =
      VBool of bool
    | VInt of IntInf.int
    | VRat of Rational.t
    | VReal of real
    | VComplex of Complex.t
    | VBall of RealBall.t
    | VVector of value list
    | VMatrix of value list list
    | VSet of value list

  type eval_config = {
    env : (string * value) list,
    precisionBits : int,
    limits : MathmlLimits.limits
  }

  val defaultConfig : eval_config = {
    env = [],
    precisionBits = 0,
    limits = MathmlLimits.defaults
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val zNeg1 : IntInf.int = IntInf.fromInt ~1
  val maxIntBits : int = 65536
  val maxPrecBitsCap : int = 65536
  val eulerGammaReal : real = 0.57721566490153286061

  fun fail msg = MathmlError.fail (MathmlError.EvalError, "MML-EVAL", msg)
  fun failLimit (code, msg) = MathmlError.fail (MathmlError.LimitExceeded, code, msg)

  (* ---- Bit-length bounds & exact integer/rational helpers ---- *)

  fun bitLen (n : IntInf.int) : int =
    let val a = IntInf.abs n
    in if a = z0 then 0 else IntInf.log2 a + 1 end

  fun checkIntBits (n : IntInf.int) : IntInf.int =
    if bitLen n > maxIntBits then failLimit ("MML-EVAL-BITS", "integer bit length exceeded limit")
    else n

  fun checkRatBits (r : Rational.t) : Rational.t =
    if bitLen (Rational.num r) > maxIntBits orelse bitLen (Rational.den r) > maxIntBits then
      failLimit ("MML-EVAL-BITS", "rational bit length exceeded limit")
    else r

  fun intInfAddBounded (a : IntInf.int, b : IntInf.int) : IntInf.int =
    checkIntBits (IntInf.+ (a, b))

  fun intInfSubBounded (a : IntInf.int, b : IntInf.int) : IntInf.int =
    checkIntBits (IntInf.- (a, b))

  fun intInfMulBounded (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = z0 orelse b = z0 then z0
    else if bitLen a + bitLen b - 1 > maxIntBits then
      failLimit ("MML-EVAL-BITS", "integer multiplication exceeded bit limit")
    else checkIntBits (IntInf.* (a, b))

  fun intInfPowBounded (b : IntInf.int, e : IntInf.int) : IntInf.int =
    if e = z0 then z1
    else if b = z0 then z0
    else if b = z1 then z1
    else if b = zNeg1 then (if IntInf.rem (e, z2) = z0 then z1 else zNeg1)
    else
      let
        val bl = bitLen b
        val minBitsPerPow = Int.max (1, bl - 1)
        val estBits = IntInf.* (e, IntInf.fromInt minBitsPerPow)
      in
        if IntInf.> (estBits, IntInf.fromInt maxIntBits) then
          failLimit ("MML-EVAL-BITS", "integer exponentiation exceeded bit limit")
        else
          let
            fun powPos (base : IntInf.int, exp : int, acc : IntInf.int) : IntInf.int =
              if exp <= 0 then acc
              else if exp mod 2 = 0 then
                powPos (intInfMulBounded (base, base), exp div 2, acc)
              else
                powPos (base, exp - 1, intInfMulBounded (acc, base))
          in powPos (b, IntInf.toInt e, z1) end
      end

  fun ratPowBounded (r : Rational.t, e : IntInf.int) : Rational.t =
    if e = z0 then Rational.one
    else if Rational.isZero r then
      if IntInf.< (e, z0) then fail "division by zero"
      else Rational.zero
    else
      let
        val (p, q, ae) =
          if IntInf.< (e, z0) then (Rational.den r, Rational.num r, IntInf.~ e)
          else (Rational.num r, Rational.den r, e)
        val p' = intInfPowBounded (p, ae)
        val q' = intInfPowBounded (q, ae)
      in checkRatBits (Rational.make (p', q')) end

  fun factorialInf (k : IntInf.int) : IntInf.int =
    if IntInf.< (k, z0) then fail "factorial requires non-negative integer"
    else if IntInf.> (k, IntInf.fromInt 2000) then
      failLimit ("MML-EVAL-FACT", "factorial argument exceeds limit")
    else
      let
        fun lp (m, acc) =
          if m <= 1 then acc
          else lp (m - 1, intInfMulBounded (acc, IntInf.fromInt m))
      in lp (IntInf.toInt k, z1) end

  (* ---- Numeric projections ---- *)

  fun toReal v =
    case v of
      VInt n => SOME (Real.fromLargeInt n)
    | VRat r => SOME (Rational.toReal r)
    | VReal x => SOME x
    | VBall b => SOME (RealBall.toReal b)
    | VComplex {re, im} =>
        if Real.== (im, 0.0) orelse
           (Real.isFinite re andalso Real.isFinite im andalso Real.abs im < 1e~12)
        then SOME re
        else NONE
    | _ => NONE

  fun requireReal v =
    case toReal v of
      SOME x => x
    | NONE => fail "expected real-valued operand"

  fun toBall (prec : int, v : value) : RealBall.t =
    case v of
      VBall b => b
    | VInt n => RealBall.fromIntInf n
    | VRat r => RealBall.fromRational prec r
    | VReal x => RealBall.fromRealExact x
    | _ => fail "expected real-valued operand for ball arithmetic"

  fun toRatOpt v =
    case v of
      VInt n => SOME (Rational.fromIntInf n)
    | VRat r => SOME r
    | _ => NONE

  fun toComplex v =
    case v of
      VComplex z => z
    | _ =>
        case toReal v of
          SOME x => Complex.fromReal x
        | NONE => fail "expected numeric operand"

  fun toBool v =
    case v of
      VBool b => b
    | _ => fail "expected boolean operand"

  fun asExactInt (v : value) : IntInf.int option =
    case v of
      VInt k => SOME k
    | VRat r => if Rational.isInt r then SOME (Rational.num r) else NONE
    | VReal x =>
        if Real.isFinite x andalso Real.== (x, Real.realTrunc x) then
          (case Rational.fromRealExact x of
             SOME r => if Rational.isInt r then SOME (checkIntBits (Rational.num r)) else NONE
           | NONE => NONE)
        else NONE
    | VBall b =>
        if RealBall.isExact b andalso RealBall.isFinite b then
          (case RealBall.floor b of
             SOME fl =>
               (case RealBall.ceil b of
                  SOME cl => if fl = cl then SOME (checkIntBits fl) else NONE
                | NONE => NONE)
           | NONE => NONE)
        else NONE
    | _ => NONE

  (* ---- Strict <cn> literal parsers (bases 2..36, decimal, hexdouble) ---- *)

  fun digitVal (c : char) : int option =
    if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
    else if c >= #"a" andalso c <= #"z" then SOME (10 + Char.ord c - Char.ord #"a")
    else if c >= #"A" andalso c <= #"Z" then SOME (10 + Char.ord c - Char.ord #"A")
    else NONE

  fun parseBaseInt (base : int, raw : string) : IntInf.int option =
    if base < 2 orelse base > 36 then NONE
    else
      let
        val t = Ascii.trim raw
        val n = String.size t
      in
        if n = 0 then NONE
        else
          let
            val (neg, startIdx) =
              if String.sub (t, 0) = #"-" then (true, 1)
              else if String.sub (t, 0) = #"+" then (false, 1)
              else (false, 0)
            fun skipZeros i =
              if i < n andalso String.sub (t, i) = #"0" then skipZeros (i + 1) else i
          in
            if startIdx >= n then NONE
            else
              let
                val firstNz = skipZeros startIdx
                val sigDigits = n - firstNz
                val baseInf = IntInf.fromInt base
                fun loop (i, acc) =
                  if i >= n then SOME (if neg then IntInf.~ acc else acc)
                  else
                    case digitVal (String.sub (t, i)) of
                      SOME d =>
                        if d < base then
                          let val next = IntInf.+ (IntInf.* (acc, baseInf), IntInf.fromInt d)
                          in
                            if bitLen next > maxIntBits then
                              failLimit ("MML-EVAL-BITS", "integer literal exceeded bit limit")
                            else loop (i + 1, next)
                          end
                        else NONE
                    | NONE => NONE
              in
                if firstNz >= n then SOME z0
                else if sigDigits > maxIntBits then
                  failLimit ("MML-EVAL-BITS", "integer literal exceeded bit limit")
                else loop (firstNz, z0)
              end
          end
      end

  fun parseHexDouble (raw : string) : real option =
    let
      val t = Ascii.trim raw
    in
      if String.size t <> 16 then NONE
      else
        let
          fun hexNib c =
            case digitVal c of
              SOME d => if d < 16 then SOME d else NONE
            | NONE => NONE
          fun buildBytes (i, acc) =
            if i >= 16 then SOME (Word8Vector.fromList (List.rev acc))
            else
              case (hexNib (String.sub (t, i)), hexNib (String.sub (t, i + 1))) of
                (SOME hi, SOME lo) => buildBytes (i + 2, Word8.fromInt (hi * 16 + lo) :: acc)
              | _ => NONE
        in
          Option.map PackRealBig.fromBytes (buildBytes (0, []))
        end
    end

  (* Strictly validates MathML decimal syntax (including ".5", "1.", "1.e5", "-2.3e+4",
     "INF", "-INF", "NaN") and returns canonical ASCII decimal string without trailing junk. *)
  datatype parsed_decimal =
      DecFinite of string
    | DecPosInf
    | DecNegInf
    | DecNan

  fun parseStrictDecimal (raw : string) : parsed_decimal option =
    let
      val t = Ascii.trim raw
      val n = String.size t
      val tl = Ascii.toLower t
    in
      if n = 0 then NONE
      else if tl = "nan" then SOME DecNan
      else if tl = "inf" orelse tl = "+inf" orelse tl = "infinity" orelse tl = "+infinity" then SOME DecPosInf
      else if tl = "-inf" orelse tl = "-infinity" then SOME DecNegInf
      else
        let
          val (neg, i0) =
            if String.sub (t, 0) = #"-" then (true, 1)
            else if String.sub (t, 0) = #"+" then (false, 1)
            else (false, 0)
          fun scanDigits i =
            if i < n andalso Char.isDigit (String.sub (t, i)) then scanDigits (i + 1) else i
          val i1 = scanDigits i0
          val hasInt = i1 > i0
          val (hasDot, fracStart, i2, hasFrac) =
            if i1 < n andalso String.sub (t, i1) = #"." then
              let val j = scanDigits (i1 + 1)
              in (true, i1 + 1, j, j > i1 + 1) end
            else (false, i1, i1, false)
        in
          if not (hasInt orelse hasFrac) then NONE
          else
            let
              val (expOk, expPart) =
                if i2 >= n then (true, "")
                else if String.sub (t, i2) = #"e" orelse String.sub (t, i2) = #"E" then
                  let
                    val (eSign, eStart) =
                      if i2 + 1 < n andalso String.sub (t, i2 + 1) = #"-" then ("-", i2 + 2)
                      else if i2 + 1 < n andalso String.sub (t, i2 + 1) = #"+" then ("", i2 + 2)
                      else ("", i2 + 1)
                    val eEnd = scanDigits eStart
                  in
                    if eEnd > eStart andalso eEnd = n then
                      (true, "e" ^ eSign ^ String.substring (t, eStart, eEnd - eStart))
                    else (false, "")
                  end
                else (false, "")
            in
              if not expOk then NONE
              else
                let
                  val signStr = if neg then "-" else ""
                  val intStr = if hasInt then String.substring (t, i0, i1 - i0) else "0"
                  val fracStr =
                    if not hasDot then ""
                    else if hasFrac then "." ^ String.substring (t, fracStart, i2 - fracStart)
                    else ".0"
                in SOME (DecFinite (signStr ^ intStr ^ fracStr ^ expPart)) end
            end
        end
    end

  fun asciiDecToSmlReal (s : string) : real option =
    let val sml = String.translate (fn #"-" => "~" | c => String.str c) s
    in Real.fromString sml end

  fun parseBaseRealRat (base : int, raw : string) : Rational.t option =
    if base < 2 orelse base > 36 then NONE
    else
      let
        val t = Ascii.trim raw
        val n = String.size t
      in
        if n = 0 then NONE
        else
          let
            val (neg, startIdx) =
              if String.sub (t, 0) = #"-" then (true, 1)
              else if String.sub (t, 0) = #"+" then (false, 1)
              else (false, 0)
            fun findDot i =
              if i >= n then NONE
              else if String.sub (t, i) = #"." then SOME i
              else findDot (i + 1)
            val (intStr, fracStr) =
              case findDot startIdx of
                NONE => (String.extract (t, startIdx, NONE), "")
              | SOME di => (String.substring (t, startIdx, di - startIdx), String.extract (t, di + 1, NONE))
          in
            if intStr = "" andalso fracStr = "" then NONE
            else
              let
                fun parseUnsignedDigits s =
                  let
                    val len = String.size s
                    val baseInf = IntInf.fromInt base
                    fun lp (i, acc) =
                      if i >= len then SOME acc
                      else
                        case digitVal (String.sub (s, i)) of
                          SOME d =>
                            if d < base then
                              let val next = IntInf.+ (IntInf.* (acc, baseInf), IntInf.fromInt d)
                              in
                                if bitLen next > maxIntBits then
                                  failLimit ("MML-EVAL-BITS", "real literal exceeded bit limit")
                                else lp (i + 1, next)
                              end
                            else NONE
                        | NONE => NONE
                  in lp (0, z0) end
              in
                case (parseUnsignedDigits intStr, parseUnsignedDigits fracStr) of
                  (SOME iv, SOME fv) =>
                    let
                      val fracLen = String.size fracStr
                      val denom = intInfPowBounded (IntInf.fromInt base, IntInf.fromInt fracLen)
                      val numAbs = intInfAddBounded (intInfMulBounded (iv, denom), fv)
                      val numSigned = if neg then IntInf.~ numAbs else numAbs
                    in SOME (checkRatBits (Rational.make (numSigned, denom))) end
                | _ => NONE
              end
          end
      end

  (* ---- Pre-processing before toStrict: <share>, <cn base=...>, sum/product <condition> ---- *)

  fun containsShare (maxD : int, root : T.node) : bool =
    let
      fun goBvar d (T.Bvar {var, degree, ...}) =
        go d var orelse (case degree of SOME x => go d x | NONE => false)
      and goQual d q =
        case q of
          T.QualBvar bv => goBvar d bv
        | T.QualLowlimit x => go d x
        | T.QualUplimit x => go d x
        | T.QualDegree x => go d x
        | T.QualLogbase x => go d x
        | T.QualCondition x => go d x
        | T.QualDomainOfApp x => go d x
        | T.QualMomentAbout x => go d x
        | T.QualInterval (a, b) => go d a orelse go d b
      and go (d : int) (n : T.node) : bool =
        if d > maxD then false
        else
          case n of
            T.Cshare _ => true
          | T.Capply {operator = f, qualifiers, args, ...} =>
              go (d + 1) f orelse List.exists (goQual (d + 1)) qualifiers orelse List.exists (go (d + 1)) args
          | T.Cbind {operator = f, bvars, qualifiers, body, ...} =>
              go (d + 1) f orelse List.exists (goBvar (d + 1)) bvars
              orelse List.exists (goQual (d + 1)) qualifiers orelse go (d + 1) body
          | T.Cerror {operator = f, args, ...} =>
              go (d + 1) f orelse List.exists (go (d + 1)) args
          | T.Ccontainer {qualifiers, items, ...} =>
              List.exists (goQual (d + 1)) qualifiers orelse List.exists (go (d + 1)) items
          | T.Semantics {body, ...} => go (d + 1) body
          | _ => false
    in go 0 root end

  fun csym (cd, nm) = B.csymbol {cd = cd, name = nm}

  fun preRewriteForEval (maxD : int, root : T.node) : T.node =
    let
      fun rwBvar d (T.Bvar {attrs, var, degree}) =
        T.Bvar {attrs = attrs, var = rw (d + 1) var, degree = Option.map (rw (d + 1)) degree}
      and rwQual d q =
        case q of
          T.QualBvar bv => T.QualBvar (rwBvar d bv)
        | T.QualLowlimit x => T.QualLowlimit (rw (d + 1) x)
        | T.QualUplimit x => T.QualUplimit (rw (d + 1) x)
        | T.QualDegree x => T.QualDegree (rw (d + 1) x)
        | T.QualLogbase x => T.QualLogbase (rw (d + 1) x)
        | T.QualCondition x => T.QualCondition (rw (d + 1) x)
        | T.QualDomainOfApp x => T.QualDomainOfApp (rw (d + 1) x)
        | T.QualMomentAbout x => T.QualMomentAbout (rw (d + 1) x)
        | T.QualInterval (a, b) => T.QualInterval (rw (d + 1) a, rw (d + 1) b)
      and rw (d : int) (n : T.node) : T.node =
        if d > maxD then failLimit ("MML-EVAL-DEPTH", "expression nesting depth exceeded maxDepth")
        else
          case n of
            (* Preserve non-base-10 base on multi-part <cn> before toStrict strips it *)
            T.Cn {attrs, cnType = T.CnRational, base = SOME b, parts = [p, q]} =>
              T.Capply {
                attrs = attrs, operator = csym ("nums1", "rational"), qualifiers = [],
                args = [T.Cn {attrs = T.emptyAttrs, cnType = T.CnInteger, base = SOME b, parts = [p]},
                        T.Cn {attrs = T.emptyAttrs, cnType = T.CnInteger, base = SOME b, parts = [q]}]
              }
          | T.Cn {attrs, cnType = T.CnComplexCartesian, base = SOME b, parts = [a, im]} =>
              T.Capply {
                attrs = attrs, operator = csym ("complex1", "complex_cartesian"), qualifiers = [],
                args = [T.Cn {attrs = T.emptyAttrs, cnType = T.CnReal, base = SOME b, parts = [a]},
                        T.Cn {attrs = T.emptyAttrs, cnType = T.CnReal, base = SOME b, parts = [im]}]
              }
          | T.Cn {attrs, cnType = T.CnComplexPolar, base = SOME b, parts = [r, th]} =>
              T.Capply {
                attrs = attrs, operator = csym ("complex1", "complex_polar"), qualifiers = [],
                args = [T.Cn {attrs = T.emptyAttrs, cnType = T.CnReal, base = SOME b, parts = [r]},
                        T.Cn {attrs = T.emptyAttrs, cnType = T.CnReal, base = SOME b, parts = [th]}]
              }
          | T.Cn {attrs, cnType = T.CnENotation, base = SOME b, parts = [m, e]} =>
              T.Capply {
                attrs = attrs, operator = csym ("arith1", "times"), qualifiers = [],
                args = [T.Cn {attrs = T.emptyAttrs, cnType = T.CnReal, base = SOME b, parts = [m]},
                        T.Capply {
                          attrs = T.emptyAttrs, operator = csym ("arith1", "power"), qualifiers = [],
                          args = [B.cnInt (IntInf.fromInt b),
                                  T.Cn {attrs = T.emptyAttrs, cnType = T.CnInteger, base = SOME b, parts = [e]}]
                        }]
              }
          | T.Capply {attrs, operator = opN, qualifiers, args} =>
              let
                val opN' = rw (d + 1) opN
                val qs' = List.map (rwQual d) qualifiers
                val args' = List.map (rw (d + 1)) args
                val opNm =
                  case opN' of
                    T.Cbuiltin {name, ...} => SOME name
                  | T.Csymbol {cd = SOME "arith1", name, ...} => SOME name
                  | _ => NONE
              in
                case (opNm, args') of
                  (SOME nm, [body]) =>
                    if nm <> "sum" andalso nm <> "product" then
                      T.Capply {attrs = attrs, operator = opN', qualifiers = qs', args = [body]}
                    else
                    let
                      val condOpt = List.find (fn T.QualCondition _ => true | _ => false) qs'
                      val hasExplicitDom =
                        List.exists (fn T.QualLowlimit _ => true | T.QualUplimit _ => true | T.QualDomainOfApp _ => true | _ => false) qs'
                      val bvarNameOpt =
                        case List.find (fn T.QualBvar _ => true | _ => false) qs' of
                          SOME (T.QualBvar (T.Bvar {var = T.Ci {name = vn, ...}, ...})) => SOME vn
                        | _ => NONE
                    in
                      case condOpt of
                        NONE => T.Capply {attrs = attrs, operator = opN', qualifiers = qs', args = [body]}
                      | SOME (T.QualCondition cond) =>
                          let
                            val noCondQs = List.filter (fn T.QualCondition _ => false | _ => true) qs'
                            (* If no explicit domain/limits and condition is `x in S`, promote S to domainofapplication *)
                            val inDomOpt =
                              if hasExplicitDom then NONE
                              else
                                case (bvarNameOpt, cond) of
                                  (SOME vn, T.Capply {operator = T.Cbuiltin {name = "in", ...}, args = [T.Ci {name = cn, ...}, dom], ...}) =>
                                    if cn = vn then SOME dom else NONE
                                | (SOME vn, T.Capply {operator = T.Csymbol {cd = SOME "set1", name = "in", ...}, args = [T.Ci {name = cn, ...}, dom], ...}) =>
                                    if cn = vn then SOME dom else NONE
                                | _ => NONE
                          in
                            case inDomOpt of
                              SOME dom =>
                                T.Capply {attrs = attrs, operator = opN', qualifiers = T.QualDomainOfApp dom :: noCondQs, args = [body]}
                            | NONE =>
                                let
                                  val ident = if nm = "sum" then B.cnInt z0 else B.cnInt z1
                                  val guardedBody =
                                    T.Capply {
                                      attrs = T.emptyAttrs, operator = csym ("piece1", "piecewise"), qualifiers = [],
                                      args = [
                                        T.Capply {attrs = T.emptyAttrs, operator = csym ("piece1", "piece"), qualifiers = [], args = [body, cond]},
                                        T.Capply {attrs = T.emptyAttrs, operator = csym ("piece1", "otherwise"), qualifiers = [], args = [ident]}
                                      ]
                                    }
                                in
                                  T.Capply {attrs = attrs, operator = opN', qualifiers = noCondQs, args = [guardedBody]}
                                end
                          end
                      | _ => T.Capply {attrs = attrs, operator = opN', qualifiers = qs', args = [body]}
                    end
                | _ => T.Capply {attrs = attrs, operator = opN', qualifiers = qs', args = args'}
              end
          | T.Cbind {attrs, operator = f, bvars, qualifiers, body} =>
              T.Cbind {
                attrs = attrs, operator = rw (d + 1) f,
                bvars = List.map (rwBvar d) bvars,
                qualifiers = List.map (rwQual d) qualifiers,
                body = rw (d + 1) body
              }
          | T.Ccontainer {attrs, kind = "reln", qualifiers, items = opN :: args} =>
              rw d (T.Capply {attrs = attrs, operator = opN, qualifiers = qualifiers, args = args})
          | T.Ccontainer {attrs, kind, qualifiers, items} =>
              T.Ccontainer {
                attrs = attrs, kind = kind,
                qualifiers = List.map (rwQual d) qualifiers,
                items = List.map (rw (d + 1)) items
              }
          | T.Semantics {attrs, body, annotations} =>
              T.Semantics {attrs = attrs, body = rw (d + 1) body, annotations = annotations}
          | other => other
    in rw 0 root end

  (* ---- Symbolic Differentiation & Algebraic Simplification (forward-used by eval too) ---- *)

  fun nodeEqSimple (a : T.node, b : T.node) : bool =
    case (a, b) of
      (T.Ci {name = x, ...}, T.Ci {name = y, ...}) => x = y
    | (T.Cn {cnType = t1, base = b1, parts = p1, ...}, T.Cn {cnType = t2, base = b2, parts = p2, ...}) =>
        t1 = t2 andalso b1 = b2 andalso p1 = p2
    | (T.Csymbol {cd = c1, name = n1, ...}, T.Csymbol {cd = c2, name = n2, ...}) =>
        c1 = c2 andalso n1 = n2
    | (T.Cbuiltin {name = n1, ...}, T.Cbuiltin {name = n2, ...}) => n1 = n2
    | _ => false

  fun simplifyWithLimits (lim : MathmlLimits.limits) (root : T.node) : T.node =
    let
      val maxD = Int.max (0, #maxDepth lim)
      val maxN = Int.max (0, #maxNodes lim)
      val visited = ref 0
      fun tick () =
        (visited := !visited + 1;
         if !visited > maxN then failLimit ("MML-EVAL-NODES", "simplify exceeded maxNodes") else ())

      fun asConstInt (T.Cn {cnType = T.CnInteger, base, parts = [s], ...}) =
            parseBaseInt (Option.getOpt (base, 10), s)
        | asConstInt _ = NONE

      fun isZero n =
        case asConstInt n of SOME k => k = z0 | NONE => false

      fun isOne n =
        case asConstInt n of SOME k => k = z1 | NONE => false

      fun simp (d : int) (n : T.node) : T.node =
        if d > maxD then failLimit ("MML-EVAL-DEPTH", "simplify exceeded maxDepth")
        else
          let val () = tick ()
          in
            case n of
              T.Capply {attrs, operator = f, qualifiers, args} =>
                let
                  val sArgs = List.map (simp (d + 1)) args
                  val k =
                    case f of
                      T.Cbuiltin {name, ...} => name
                    | T.Csymbol {name, ...} => name
                    | _ => ""
                in
                  case (k, sArgs) of
                    ("plus", xs) =>
                      let
                        val (constSum, nonConsts) =
                          List.foldl (fn (x, (cs, nc)) =>
                            case asConstInt x of
                              SOME kv => (intInfAddBounded (cs, kv), nc)
                            | NONE => (cs, x :: nc)) (z0, []) xs
                        val terms0 = List.rev nonConsts
                        val terms =
                          if constSum = z0 then terms0
                          else terms0 @ [B.cnInt constSum]
                      in
                        case terms of
                          [] => B.cnInt z0
                        | [single] => single
                        | many => T.Capply {attrs = attrs, operator = f, qualifiers = qualifiers, args = many}
                      end
                  | ("minus", [a, b]) =>
                      (case (asConstInt a, asConstInt b) of
                         (SOME x, SOME y) => B.cnInt (intInfSubBounded (x, y))
                       | _ =>
                           if isZero b then a
                           else if isZero a then B.capply (csym ("arith1", "unary_minus"), [b])
                           else if nodeEqSimple (a, b) then B.cnInt z0
                           else T.Capply {attrs = attrs, operator = f, qualifiers = qualifiers, args = [a, b]})
                  | ("unary_minus", [a]) =>
                      (case asConstInt a of
                         SOME x => B.cnInt (checkIntBits (IntInf.~ x))
                       | NONE =>
                           case a of
                             T.Capply {operator = T.Csymbol {name = "unary_minus", ...}, args = [inner], ...} => inner
                           | _ => T.Capply {attrs = attrs, operator = f, qualifiers = qualifiers, args = [a]})
                  | ("times", xs) =>
                      let
                        val (hasZero, constProd, nonConsts) =
                          List.foldl (fn (x, (hz, cp, nc)) =>
                            if hz then (true, z0, [])
                            else
                              case asConstInt x of
                                SOME kv =>
                                  if kv = z0 then (true, z0, [])
                                  else (false, intInfMulBounded (cp, kv), nc)
                              | NONE => (false, cp, x :: nc)) (false, z1, []) xs
                      in
                        if hasZero then B.cnInt z0
                        else
                          let
                            val terms0 = List.rev nonConsts
                            val terms =
                              if constProd = z1 then terms0
                              else B.cnInt constProd :: terms0
                          in
                            case terms of
                              [] => B.cnInt z1
                            | [single] => single
                            | many => T.Capply {attrs = attrs, operator = f, qualifiers = qualifiers, args = many}
                          end
                      end
                  | ("divide", [a, b]) =>
                      if isOne b then a
                      else if isZero a andalso (case asConstInt b of SOME kv => kv <> z0 | NONE => false) then
                        B.cnInt z0
                      else T.Capply {attrs = attrs, operator = f, qualifiers = qualifiers, args = [a, b]}
                  | ("power", [a, b]) =>
                      if isZero b then B.cnInt z1
                      else if isOne b then a
                      else if isOne a then B.cnInt z1
                      else
                        (case (asConstInt a, asConstInt b) of
                           (SOME x, SOME y) =>
                             if IntInf.>= (y, z0) andalso IntInf.<= (y, IntInf.fromInt 64) then
                               B.cnInt (intInfPowBounded (x, y))
                             else T.Capply {attrs = attrs, operator = f, qualifiers = qualifiers, args = [a, b]}
                         | _ => T.Capply {attrs = attrs, operator = f, qualifiers = qualifiers, args = [a, b]})
                  | _ => T.Capply {attrs = attrs, operator = f, qualifiers = qualifiers, args = sArgs}
                end
            | T.Cbind {attrs, operator = f, bvars, qualifiers, body} =>
                T.Cbind {attrs = attrs, operator = f, bvars = bvars, qualifiers = qualifiers, body = simp (d + 1) body}
            | T.Ccontainer {attrs, kind, qualifiers, items} =>
                T.Ccontainer {attrs = attrs, kind = kind, qualifiers = qualifiers, items = List.map (simp (d + 1)) items}
            | T.Semantics {attrs, body, annotations} =>
                T.Semantics {attrs = attrs, body = simp (d + 1) body, annotations = annotations}
            | other => other
          end
    in simp 0 root end

  fun simplify (n : T.node) : T.node = simplifyWithLimits MathmlLimits.defaults n

  fun freeInVar (maxD : int, var : string, root : T.node) : bool =
    let
      fun go (d : int) (n : T.node) : bool =
        if d > maxD then true
        else
          case n of
            T.Ci {name, ...} => name = var
          | T.Capply {operator = f, args, ...} =>
              go (d + 1) f orelse List.exists (go (d + 1)) args
          | T.Cbind {bvars, body, ...} =>
              let
                val shadowed = List.exists (fn T.Bvar {var = T.Ci {name, ...}, ...} => name = var | _ => false) bvars
              in if shadowed then false else go (d + 1) body end
          | T.Ccontainer {items, ...} => List.exists (go (d + 1)) items
          | T.Semantics {body, ...} => go (d + 1) body
          | _ => false
    in go 0 root end

  fun diffWithLimits (lim : MathmlLimits.limits) {var : string} (root : T.node) : T.node =
    let
      val maxD = Int.max (0, #maxDepth lim)
      val maxN = Int.max (0, #maxNodes lim)
      val expanded =
        if containsShare (maxD, root) then
          hd (#body (MathmlContent.expandShares lim (B.math T.Inline [root])))
        else root
      val sn = MathmlContent.toStrict lim expanded
      val z0N = B.cnInt z0
      val z1N = B.cnInt z1
      val z2N = B.cnInt z2
      val steps = ref 0
      fun tick () =
        (steps := !steps + 1;
         if !steps > maxN then failLimit ("MML-EVAL-NODES", "symbolic diff exceeded node budget") else ())

      fun plus2 (a, b) = B.capply (csym ("arith1", "plus"), [a, b])
      fun minus2 (a, b) = B.capply (csym ("arith1", "minus"), [a, b])
      fun neg1 a = B.capply (csym ("arith1", "unary_minus"), [a])
      fun times2 (a, b) = B.capply (csym ("arith1", "times"), [a, b])
      fun div2N (a, b) = B.capply (csym ("arith1", "divide"), [a, b])
      fun pow2N (a, b) = B.capply (csym ("arith1", "power"), [a, b])
      fun sqrtN u = B.capply (csym ("arith1", "root"), [u, z2N])

      fun d (depth : int) (n : T.node) : T.node =
        if depth > maxD then failLimit ("MML-EVAL-DEPTH", "symbolic diff exceeded maxDepth")
        else
          let val () = tick ()
          in
            case n of
              T.Cn _ => z0N
            | T.Csymbol _ => z0N
            | T.Ci {name, ...} => if name = var then z1N else z0N
            | T.Cbind {bvars, ...} =>
                let
                  val shadowed = List.exists (fn T.Bvar {var = T.Ci {name, ...}, ...} => name = var | _ => false) bvars
                in
                  if shadowed then z0N
                  else fail "symbolic differentiation not supported for this bound expression"
                end
            | T.Capply {operator = T.Csymbol {cd = SOME "arith1", name = "plus", ...}, args, ...} =>
                (case args of
                   [] => z0N
                 | [a] => d (depth + 1) a
                 | a :: rest => List.foldl (fn (x, acc) => plus2 (acc, d (depth + 1) x)) (d (depth + 1) a) rest)
            | T.Capply {operator = T.Csymbol {cd = SOME "arith1", name = "minus", ...}, args = [a, b], ...} =>
                minus2 (d (depth + 1) a, d (depth + 1) b)
            | T.Capply {operator = T.Csymbol {cd = SOME "arith1", name = "unary_minus", ...}, args = [a], ...} =>
                neg1 (d (depth + 1) a)
            | T.Capply {operator = T.Csymbol {cd = SOME "arith1", name = "times", ...}, args, ...} =>
                let
                  fun dProd [] = z0N
                    | dProd [a] = d (depth + 1) a
                    | dProd [a, b] = plus2 (times2 (d (depth + 1) a, b), times2 (a, d (depth + 1) b))
                    | dProd (a :: rest) =
                        let val restProd = B.capply (csym ("arith1", "times"), rest)
                        in plus2 (times2 (d (depth + 1) a, restProd), times2 (a, dProd rest)) end
                in dProd args end
            | T.Capply {operator = T.Csymbol {cd = SOME "arith1", name = "divide", ...}, args = [a, b], ...} =>
                div2N (minus2 (times2 (d (depth + 1) a, b), times2 (a, d (depth + 1) b)), pow2N (b, z2N))
            | T.Capply {operator = T.Csymbol {cd = SOME "arith1", name = "power", ...}, args = [u, v], ...} =>
                let
                  val uFree = freeInVar (maxD, var, u)
                  val vFree = freeInVar (maxD, var, v)
                in
                  if not uFree andalso not vFree then z0N
                  else if not vFree then
                    (case v of
                       T.Cn {cnType = T.CnInteger, base, parts = [ks], ...} =>
                         (case parseBaseInt (Option.getOpt (base, 10), ks) of
                            SOME k =>
                              if k = z0 then z0N
                              else if k = z1 then d (depth + 1) u
                              else times2 (times2 (B.cnInt k, pow2N (u, B.cnInt (intInfSubBounded (k, z1)))), d (depth + 1) u)
                          | NONE => fail ("invalid exponent literal: " ^ ks))
                     | _ => times2 (times2 (v, pow2N (u, minus2 (v, z1N))), d (depth + 1) u))
                  else if not uFree then
                    times2 (times2 (pow2N (u, v), B.capply (csym ("transc1", "ln"), [u])), d (depth + 1) v)
                  else
                    times2 (pow2N (u, v),
                      plus2 (times2 (d (depth + 1) v, B.capply (csym ("transc1", "ln"), [u])),
                             div2N (times2 (v, d (depth + 1) u), u)))
                end
            | T.Capply {operator = T.Csymbol {cd = SOME "arith1", name = "root", ...}, args = [u, deg], ...} =>
                d (depth + 1) (pow2N (u, div2N (z1N, deg)))
            | T.Capply {operator = T.Csymbol {cd = SOME "transc1", name = "sin", ...}, args = [u], ...} =>
                times2 (B.capply (csym ("transc1", "cos"), [u]), d (depth + 1) u)
            | T.Capply {operator = T.Csymbol {cd = SOME "transc1", name = "cos", ...}, args = [u], ...} =>
                times2 (neg1 (B.capply (csym ("transc1", "sin"), [u])), d (depth + 1) u)
            | T.Capply {operator = T.Csymbol {cd = SOME "transc1", name = "tan", ...}, args = [u], ...} =>
                div2N (d (depth + 1) u, pow2N (B.capply (csym ("transc1", "cos"), [u]), z2N))
            | T.Capply {operator = T.Csymbol {cd = SOME "transc1", name = "sinh", ...}, args = [u], ...} =>
                times2 (B.capply (csym ("transc1", "cosh"), [u]), d (depth + 1) u)
            | T.Capply {operator = T.Csymbol {cd = SOME "transc1", name = "cosh", ...}, args = [u], ...} =>
                times2 (B.capply (csym ("transc1", "sinh"), [u]), d (depth + 1) u)
            | T.Capply {operator = T.Csymbol {cd = SOME "transc1", name = "tanh", ...}, args = [u], ...} =>
                div2N (d (depth + 1) u, pow2N (B.capply (csym ("transc1", "cosh"), [u]), z2N))
            | T.Capply {operator = T.Csymbol {cd = SOME "transc1", name = "arcsin", ...}, args = [u], ...} =>
                div2N (d (depth + 1) u, sqrtN (minus2 (z1N, pow2N (u, z2N))))
            | T.Capply {operator = T.Csymbol {cd = SOME "transc1", name = "arccos", ...}, args = [u], ...} =>
                div2N (neg1 (d (depth + 1) u), sqrtN (minus2 (z1N, pow2N (u, z2N))))
            | T.Capply {operator = T.Csymbol {cd = SOME "transc1", name = "arctan", ...}, args = [u], ...} =>
                div2N (d (depth + 1) u, plus2 (z1N, pow2N (u, z2N)))
            | T.Capply {operator = T.Csymbol {cd = SOME "transc1", name = "exp", ...}, args = [u], ...} =>
                times2 (B.capply (csym ("transc1", "exp"), [u]), d (depth + 1) u)
            | T.Capply {operator = T.Csymbol {cd = SOME "transc1", name = "ln", ...}, args = [u], ...} =>
                div2N (d (depth + 1) u, u)
            | T.Capply {operator = T.Csymbol {cd = SOME "transc1", name = "log", ...}, args = [b, u], ...} =>
                if freeInVar (maxD, var, b) then
                  d (depth + 1) (div2N (B.capply (csym ("transc1", "ln"), [u]), B.capply (csym ("transc1", "ln"), [b])))
                else
                  div2N (d (depth + 1) u, times2 (u, B.capply (csym ("transc1", "ln"), [b])))
            | T.Semantics {body, ...} => d (depth + 1) body
            | _ => fail "symbolic differentiation not supported for this Content MathML form"
          end
    in simplifyWithLimits lim (d 0 sn) end

  fun diff {var : string} (root : T.node) : T.node =
    diffWithLimits MathmlLimits.defaults {var = var} root

  (* ---- Internal evaluator runtime values (supports lexical closures) ---- *)

  datatype eval_val =
      EVal of value
    | EClosure of {params : string list, body : T.node, env : (string * eval_val) list}
    | EBuiltinOp of string * string
    | ECompose of eval_val * eval_val

  fun requireVal (EVal v) = v
    | requireVal (EBuiltinOp (cd, nm)) = fail ("cannot evaluate symbol as value: " ^ cd ^ ":" ^ nm)
    | requireVal _ = fail "expected a value (got function/lambda)"

  (* ---- Core Evaluator ---- *)

  fun eval (cfg : eval_config) (root : T.node) : value =
    let
      val prec = #precisionBits cfg
      val () =
        if prec < 0 then fail "precisionBits must be non-negative"
        else if prec > maxPrecBitsCap then failLimit ("MML-EVAL-PREC", "precisionBits exceeds limit")
        else ()
      val useBall = prec > 0
      val lim = #limits cfg
      val maxDepth = Int.max (0, #maxDepth lim)
      val maxSteps = Int.max (0, #maxEvalSteps lim)

      val expandedRoot =
        if containsShare (maxDepth, root) then
          hd (#body (MathmlContent.expandShares lim (B.math T.Inline [root])))
        else root
      val preRoot = preRewriteForEval (maxDepth, expandedRoot)
      val strictRoot = MathmlContent.toStrict lim preRoot

      val steps = ref 0
      fun tick () =
        (steps := !steps + 1;
         if !steps > maxSteps then
           failLimit ("MML-EVAL-STEPS", "Content MathML evaluation exceeded maxEvalSteps")
         else ())

      val zeroVal = if useBall then VBall RealBall.zero else VInt z0
      val oneVal = if useBall then VBall RealBall.one else VInt z1

      fun isZeroComplex (z : Complex.t) : bool =
        Real.== (#re z, 0.0) andalso Real.== (#im z, 0.0)

      fun realPow (x : real, y : real) : real =
        if Real.isNan x orelse Real.isNan y then 0.0 / 0.0
        else if Real.== (y, 0.0) then 1.0
        else if Real.== (x, 0.0) andalso y < 0.0 then fail "division by zero"
        else Math.pow (x, y)

      fun complexPowInt (z : Complex.t, n : int) : Complex.t =
        if n = 0 then Complex.one
        else if n < 0 then
          if isZeroComplex z then fail "division by zero"
          else Complex.divide (Complex.one, complexPowInt (z, ~n))
        else
          let
            fun lp (b, e, acc) =
              if e <= 0 then acc
              else if e mod 2 = 0 then lp (Complex.mul (b, b), e div 2, acc)
              else lp (b, e - 1, Complex.mul (acc, b))
          in lp (z, n, Complex.one) end

      (* Vector/Matrix/Scalar arithmetic *)
      fun neg1 (a : value) : value =
        case a of
          VVector xs => VVector (List.map neg1 xs)
        | VMatrix rs => VMatrix (List.map (List.map neg1) rs)
        | _ =>
            if useBall then VBall (RealBall.neg (toBall (prec, a)))
            else
              case a of
                VInt x => VInt (checkIntBits (IntInf.~ x))
              | VRat r => VRat (Rational.~ r)
              | VReal x => VReal (~x)
              | VComplex z => VComplex (Complex.neg z)
              | VBall b => VBall (RealBall.neg b)
              | _ => fail "unary minus requires numeric, vector, or matrix operand"

      fun add2 (a : value, b : value) : value =
        case (a, b) of
          (VVector xs, VVector ys) =>
            if length xs <> length ys then fail "vector addition length mismatch"
            else VVector (ListPair.map add2 (xs, ys))
        | (VMatrix rs1, VMatrix rs2) =>
            if length rs1 <> length rs2 then fail "matrix addition dimension mismatch"
            else
              VMatrix (ListPair.map (fn (r1, r2) =>
                if length r1 <> length r2 then fail "matrix addition dimension mismatch"
                else ListPair.map add2 (r1, r2)) (rs1, rs2))
        | _ =>
            if useBall then VBall (RealBall.add prec (toBall (prec, a), toBall (prec, b)))
            else
              case (a, b) of
                (VInt x, VInt y) => VInt (intInfAddBounded (x, y))
              | (VComplex x, _) => VComplex (Complex.add (x, toComplex b))
              | (_, VComplex y) => VComplex (Complex.add (toComplex a, y))
              | (VBall _, _) => VBall (RealBall.add 53 (toBall (53, a), toBall (53, b)))
              | (_, VBall _) => VBall (RealBall.add 53 (toBall (53, a), toBall (53, b)))
              | _ =>
                  (case (toRatOpt a, toRatOpt b) of
                     (SOME rx, SOME ry) => VRat (checkRatBits (Rational.+ (rx, ry)))
                   | _ => VReal (requireReal a + requireReal b))

      fun sub2 (a : value, b : value) : value =
        case (a, b) of
          (VVector xs, VVector ys) =>
            if length xs <> length ys then fail "vector subtraction length mismatch"
            else VVector (ListPair.map sub2 (xs, ys))
        | (VMatrix rs1, VMatrix rs2) =>
            if length rs1 <> length rs2 then fail "matrix subtraction dimension mismatch"
            else
              VMatrix (ListPair.map (fn (r1, r2) =>
                if length r1 <> length r2 then fail "matrix subtraction dimension mismatch"
                else ListPair.map sub2 (r1, r2)) (rs1, rs2))
        | _ =>
            if useBall then VBall (RealBall.sub prec (toBall (prec, a), toBall (prec, b)))
            else
              case (a, b) of
                (VInt x, VInt y) => VInt (intInfSubBounded (x, y))
              | (VComplex x, _) => VComplex (Complex.sub (x, toComplex b))
              | (_, VComplex y) => VComplex (Complex.sub (toComplex a, y))
              | (VBall _, _) => VBall (RealBall.sub 53 (toBall (53, a), toBall (53, b)))
              | (_, VBall _) => VBall (RealBall.sub 53 (toBall (53, a), toBall (53, b)))
              | _ =>
                  (case (toRatOpt a, toRatOpt b) of
                     (SOME rx, SOME ry) => VRat (checkRatBits (Rational.- (rx, ry)))
                   | _ => VReal (requireReal a - requireReal b))

      fun dotVec (xs : value list, ys : value list) : value =
        if length xs <> length ys then fail "vector length mismatch"
        else ListPair.foldl (fn (x, y, acc) => (tick (); add2 (acc, mul2 (x, y)))) zeroVal (xs, ys)

      and transposeRows (rows : value list list) : value list list =
        case rows of
          [] => []
        | r0 :: rest =>
            let
              val nCols = length r0
              val () =
                if List.all (fn r => length r = nCols) rest then ()
                else fail "non-rectangular matrix"
              fun buildCol j =
                if j >= nCols then []
                else (tick (); List.map (fn r => List.nth (r, j)) rows :: buildCol (j + 1))
            in buildCol 0 end

      and mul2 (a : value, b : value) : value =
        case (a, b) of
          (VMatrix m1, VMatrix m2) =>
            let
              val cols2 = transposeRows m2
              val nInner = length m2
              val () =
                if List.all (fn r => length r = nInner) m1 then ()
                else fail "matrix multiplication dimension mismatch"
            in
              VMatrix (List.map (fn r => List.map (fn c => dotVec (r, c)) cols2) m1)
            end
        | (VMatrix m, VVector v) =>
            let
              val n = length v
              val () =
                if List.all (fn r => length r = n) m then ()
                else fail "matrix-vector multiplication dimension mismatch"
            in VVector (List.map (fn r => dotVec (r, v)) m) end
        | (VVector v, VMatrix m) =>
            let
              val cols = transposeRows m
              val () = if length v = length m then () else fail "vector-matrix multiplication dimension mismatch"
            in VVector (List.map (fn c => dotVec (v, c)) cols) end
        | (VVector xs, s) => VVector (List.map (fn x => mul2 (x, s)) xs)
        | (s, VVector ys) => VVector (List.map (fn y => mul2 (s, y)) ys)
        | (VMatrix rs, s) => VMatrix (List.map (List.map (fn x => mul2 (x, s))) rs)
        | (s, VMatrix rs) => VMatrix (List.map (List.map (fn y => mul2 (s, y))) rs)
        | _ =>
            if useBall then VBall (RealBall.mul prec (toBall (prec, a), toBall (prec, b)))
            else
              case (a, b) of
                (VInt x, VInt y) => VInt (intInfMulBounded (x, y))
              | (VComplex x, _) => VComplex (Complex.mul (x, toComplex b))
              | (_, VComplex y) => VComplex (Complex.mul (toComplex a, y))
              | (VBall _, _) => VBall (RealBall.mul 53 (toBall (53, a), toBall (53, b)))
              | (_, VBall _) => VBall (RealBall.mul 53 (toBall (53, a), toBall (53, b)))
              | _ =>
                  (case (toRatOpt a, toRatOpt b) of
                     (SOME rx, SOME ry) => VRat (checkRatBits (Rational.* (rx, ry)))
                   | _ => VReal (requireReal a * requireReal b))

      fun div2 (a : value, b : value) : value =
        if useBall then
          let val bb = toBall (prec, b)
          in
            if RealBall.isZero bb then fail "division by zero"
            else VBall (RealBall.divide prec (toBall (prec, a), bb))
          end
        else
          case (a, b) of
            (VComplex x, _) =>
              let val y = toComplex b
              in if isZeroComplex y then fail "division by zero" else VComplex (Complex.divide (x, y)) end
          | (_, VComplex y) =>
              if isZeroComplex y then fail "division by zero"
              else VComplex (Complex.divide (toComplex a, y))
          | (VBall _, _) =>
              let val bb = toBall (53, b)
              in if RealBall.isZero bb then fail "division by zero" else VBall (RealBall.divide 53 (toBall (53, a), bb)) end
          | (_, VBall _) =>
              let val bb = toBall (53, b)
              in if RealBall.isZero bb then fail "division by zero" else VBall (RealBall.divide 53 (toBall (53, a), bb)) end
          | _ =>
              (case (toRatOpt a, toRatOpt b) of
                 (SOME rx, SOME ry) =>
                   if Rational.isZero ry then fail "division by zero"
                   else VRat (checkRatBits (Rational./ (rx, ry)))
               | _ =>
                   let val x = requireReal a val y = requireReal b
                   in if Real.== (y, 0.0) then fail "division by zero" else VReal (x / y) end)

      fun pow2 (a : value, b : value) : value =
        if useBall then
          let
            val ba = toBall (prec, a)
            val bb = toBall (prec, b)
          in
            case asExactInt b of
              SOME k =>
                if IntInf.< (k, z0) andalso RealBall.isZero ba then fail "division by zero"
                else if IntInf.> (IntInf.abs k, IntInf.fromInt 1000000) then
                  failLimit ("MML-EVAL-BITS", "exponent magnitude exceeds limit")
                else VBall (RealBall.powInt prec (ba, k))
            | NONE => VBall (RealElem.pow prec (ba, bb))
          end
        else
          case (a, b) of
            (VComplex z, _) =>
              (case asExactInt b of
                 SOME k =>
                   if IntInf.<= (IntInf.abs k, IntInf.fromInt 10000) then
                     VComplex (complexPowInt (z, IntInf.toInt k))
                   else VComplex (Complex.pow (z, toComplex b))
               | NONE => VComplex (Complex.pow (z, toComplex b)))
          | (_, VComplex w) =>
              VComplex (Complex.pow (toComplex a, w))
          | (VInt x, VInt y) =>
              if IntInf.>= (y, z0) then VInt (intInfPowBounded (x, y))
              else if x = z0 then fail "division by zero"
              else VRat (ratPowBounded (Rational.fromIntInf x, y))
          | (VRat rx, VInt y) =>
              VRat (ratPowBounded (rx, y))
          | (VInt x, VRat ry) =>
              if Rational.isInt ry then pow2 (VInt x, VInt (Rational.num ry))
              else VReal (realPow (Real.fromLargeInt x, Rational.toReal ry))
          | (VRat rx, VRat ry) =>
              if Rational.isInt ry then VRat (ratPowBounded (rx, Rational.num ry))
              else VReal (realPow (Rational.toReal rx, Rational.toReal ry))
          | _ => VReal (realPow (requireReal a, requireReal b))

      (* ---- Exact & IEEE Value Equality and Ordering ---- *)

      fun valEq (a : value, b : value) : bool =
        case (a, b) of
          (VBool x, VBool y) => x = y
        | (VInt x, VInt y) => x = y
        | (VRat x, VRat y) => x = y
        | (VInt x, VRat y) => Rational.fromIntInf x = y
        | (VRat x, VInt y) => x = Rational.fromIntInf y
        | (VReal x, VReal y) => Real.== (x, y)
        | (VReal x, VInt y) =>
            (case Rational.fromRealExact x of SOME rx => rx = Rational.fromIntInf y | NONE => false)
        | (VInt x, VReal y) =>
            (case Rational.fromRealExact y of SOME ry => Rational.fromIntInf x = ry | NONE => false)
        | (VReal x, VRat y) =>
            (case Rational.fromRealExact x of SOME rx => rx = y | NONE => false)
        | (VRat x, VReal y) =>
            (case Rational.fromRealExact y of SOME ry => x = ry | NONE => false)
        | (VComplex x, VComplex y) => Real.== (#re x, #re y) andalso Real.== (#im x, #im y)
        | (VComplex x, _) =>
            if Real.== (#im x, 0.0) then valEq (VReal (#re x), b) else false
        | (_, VComplex y) =>
            if Real.== (#im y, 0.0) then valEq (a, VReal (#re y)) else false
        | (VBall x, _) =>
            let val p = if useBall then prec else 53
                val by = toBall (p, b)
            in
              case RealBall.eq (x, by) of
                RealBall.SurelyTrue => true
              | RealBall.SurelyFalse => false
              | RealBall.Unknown =>
                  if BigFloat.isNan (RealBall.mid x) orelse BigFloat.isNan (RealBall.mid by) then false
                  else fail "indeterminate equality on overlapping balls"
            end
        | (_, VBall y) => valEq (VBall y, a)
        | (VVector xs, VVector ys) =>
            length xs = length ys andalso ListPair.all valEq (xs, ys)
        | (VMatrix rs1, VMatrix rs2) =>
            length rs1 = length rs2
            andalso ListPair.all (fn (r1, r2) => length r1 = length r2 andalso ListPair.all valEq (r1, r2)) (rs1, rs2)
        | (VSet xs, VSet ys) =>
            List.all (fn x => List.exists (fn y => valEq (x, y)) ys) xs
            andalso List.all (fn y => List.exists (fn x => valEq (x, y)) xs) ys
        | _ => false

      fun valOrder (a : value, b : value) : order option =
        case (a, b) of
          (VInt x, VInt y) => SOME (IntInf.compare (x, y))
        | (VRat x, VRat y) => SOME (Rational.compare (x, y))
        | (VInt x, VRat y) => SOME (Rational.compare (Rational.fromIntInf x, y))
        | (VRat x, VInt y) => SOME (Rational.compare (x, Rational.fromIntInf y))
        | (VReal x, VReal y) =>
            if Real.isNan x orelse Real.isNan y then NONE
            else SOME (Real.compare (x, y))
        | (VReal x, VInt y) =>
            if Real.isNan x then NONE
            else if Real.== (x, Real.posInf) then SOME GREATER
            else if Real.== (x, Real.negInf) then SOME LESS
            else Option.map (fn rx => Rational.compare (rx, Rational.fromIntInf y)) (Rational.fromRealExact x)
        | (VInt x, VReal y) =>
            Option.map (fn LESS => GREATER | GREATER => LESS | EQUAL => EQUAL) (valOrder (VReal y, VInt x))
        | (VReal x, VRat y) =>
            if Real.isNan x then NONE
            else if Real.== (x, Real.posInf) then SOME GREATER
            else if Real.== (x, Real.negInf) then SOME LESS
            else Option.map (fn rx => Rational.compare (rx, y)) (Rational.fromRealExact x)
        | (VRat x, VReal y) =>
            Option.map (fn LESS => GREATER | GREATER => LESS | EQUAL => EQUAL) (valOrder (VReal y, VRat x))
        | (VBall x, _) =>
            let val p = if useBall then prec else 53
                val by = toBall (p, b)
            in
              case RealBall.compare (x, by) of
                SOME ord => SOME ord
              | NONE =>
                  if BigFloat.isNan (RealBall.mid x) orelse BigFloat.isNan (RealBall.mid by) then NONE
                  else fail "indeterminate ordering on overlapping balls"
            end
        | (_, VBall y) =>
            Option.map (fn LESS => GREATER | GREATER => LESS | EQUAL => EQUAL) (valOrder (VBall y, a))
        | _ => fail "expected ordered real operand"

      fun isNanVal (VReal x) = Real.isNan x
        | isNanVal (VBall b) = BigFloat.isNan (RealBall.mid b)
        | isNanVal (VComplex z) = Complex.isNan z
        | isNanVal _ = false

      fun dedupValues (xs : value list) : value list =
        let
          fun go ([], acc) = List.rev acc
            | go (x :: rest, acc) =
                if List.exists (fn y => valEq (x, y)) acc then go (rest, acc)
                else go (rest, x :: acc)
        in go (xs, []) end

      (* ---- O(n^3) Matrix Determinant (Bareiss / Rational / Pivoted Gaussian) ---- *)

      fun matDet (rows : value list list) : value =
        let
          val n = length rows
          val () =
            if List.all (fn r => length r = n) rows then ()
            else fail "determinant requires a square matrix"
        in
          if n = 0 then oneVal
          else if n = 1 then
            let val v = hd (hd rows)
            in if useBall then VBall (toBall (prec, v)) else v end
          else if useBall then
            let
              val a = Array.fromList (List.map (fn r => Array.fromList (List.map (fn x => toBall (prec, x)) r)) rows)
              fun loop (k, det, sign) =
                if k >= n then VBall (if sign < 0 then RealBall.neg det else det)
                else
                  let
                    fun findPiv (r, bestP, bestMag, allZero) =
                      if r >= n then (bestP, allZero)
                      else
                        let
                          val v = Array.sub (Array.sub (a, r), k)
                          val allZ' = allZero andalso RealBall.isZero v
                        in
                          if RealBall.isNonzero v then
                            let val m = Real.abs (RealBall.toReal v)
                            in
                              if bestP < 0 orelse m > bestMag then findPiv (r + 1, r, m, allZ')
                              else findPiv (r + 1, bestP, bestMag, allZ')
                            end
                          else findPiv (r + 1, bestP, bestMag, allZ')
                        end
                    val (pivRow, allZero) = findPiv (k, ~1, ~1.0, true)
                  in
                    if pivRow < 0 then
                      if allZero then VBall RealBall.zero else VBall RealBall.indeterminate
                    else
                      let
                        val sign' =
                          if pivRow <> k then
                            let val tmp = Array.sub (a, k)
                            in Array.update (a, k, Array.sub (a, pivRow)); Array.update (a, pivRow, tmp); ~sign end
                          else sign
                        val rowK = Array.sub (a, k)
                        val piv = Array.sub (rowK, k)
                        val det' = RealBall.mul prec (det, piv)
                        fun elimRow i =
                          if i >= n then ()
                          else
                            let
                              val rowI = Array.sub (a, i)
                              val fac = RealBall.divide prec (Array.sub (rowI, k), piv)
                              fun elimCol j =
                                if j >= n then ()
                                else
                                  (tick ();
                                   Array.update (rowI, j,
                                     RealBall.sub prec (Array.sub (rowI, j),
                                       RealBall.mul prec (fac, Array.sub (rowK, j))));
                                   elimCol (j + 1))
                            in elimCol (k + 1); elimRow (i + 1) end
                      in elimRow (k + 1); loop (k + 1, det', sign') end
                  end
            in loop (0, RealBall.one, 1) end
          else if List.all (List.all (fn VInt _ => true | _ => false)) rows then
            (* Exact O(n^3) fraction-free Bareiss algorithm over IntInf *)
            let
              val a = Array.fromList (List.map (fn r =>
                Array.fromList (List.map (fn VInt x => x | _ => z0) r)) rows)
              fun loop (k, prevPiv, sign) =
                if k >= n - 1 then
                  let val d = Array.sub (Array.sub (a, n - 1), n - 1)
                  in VInt (if sign < 0 then checkIntBits (IntInf.~ d) else d) end
                else
                  let
                    fun findNz r =
                      if r >= n then ~1
                      else if Array.sub (Array.sub (a, r), k) <> z0 then r
                      else findNz (r + 1)
                    val pivRow = findNz k
                  in
                    if pivRow < 0 then VInt z0
                    else
                      let
                        val sign' =
                          if pivRow <> k then
                            let val tmp = Array.sub (a, k)
                            in Array.update (a, k, Array.sub (a, pivRow)); Array.update (a, pivRow, tmp); ~sign end
                          else sign
                        val rowK = Array.sub (a, k)
                        val piv = Array.sub (rowK, k)
                        fun elimRow i =
                          if i >= n then ()
                          else
                            let
                              val rowI = Array.sub (a, i)
                              val aik = Array.sub (rowI, k)
                              fun elimCol j =
                                if j >= n then ()
                                else
                                  (tick ();
                                   let
                                     val t1 = intInfMulBounded (Array.sub (rowI, j), piv)
                                     val t2 = intInfMulBounded (aik, Array.sub (rowK, j))
                                     val num = intInfSubBounded (t1, t2)
                                   in Array.update (rowI, j, checkIntBits (IntInf.quot (num, prevPiv))) end;
                                   elimCol (j + 1))
                            in elimCol (k + 1); elimRow (i + 1) end
                      in elimRow (k + 1); loop (k + 1, piv, sign') end
                  end
            in loop (0, z1, 1) end
          else if List.all (List.all (fn x => Option.isSome (toRatOpt x))) rows then
            (* Exact O(n^3) Gaussian elimination over Rational *)
            let
              val a = Array.fromList (List.map (fn r =>
                Array.fromList (List.map (fn x => Option.getOpt (toRatOpt x, Rational.zero)) r)) rows)
              fun loop (k, det, sign) =
                if k >= n then VRat (if sign < 0 then Rational.~ det else det)
                else
                  let
                    fun findNz r =
                      if r >= n then ~1
                      else if not (Rational.isZero (Array.sub (Array.sub (a, r), k))) then r
                      else findNz (r + 1)
                    val pivRow = findNz k
                  in
                    if pivRow < 0 then VRat Rational.zero
                    else
                      let
                        val sign' =
                          if pivRow <> k then
                            let val tmp = Array.sub (a, k)
                            in Array.update (a, k, Array.sub (a, pivRow)); Array.update (a, pivRow, tmp); ~sign end
                          else sign
                        val rowK = Array.sub (a, k)
                        val piv = Array.sub (rowK, k)
                        val det' = checkRatBits (Rational.* (det, piv))
                        fun elimRow i =
                          if i >= n then ()
                          else
                            let
                              val rowI = Array.sub (a, i)
                              val aik = Array.sub (rowI, k)
                            in
                              if Rational.isZero aik then elimRow (i + 1)
                              else
                                let
                                  val fac = checkRatBits (Rational./ (aik, piv))
                                  fun elimCol j =
                                    if j >= n then ()
                                    else
                                      (tick ();
                                       Array.update (rowI, j,
                                         checkRatBits (Rational.- (Array.sub (rowI, j),
                                           checkRatBits (Rational.* (fac, Array.sub (rowK, j))))));
                                       elimCol (j + 1))
                                in elimCol (k + 1); elimRow (i + 1) end
                            end
                      in elimRow (k + 1); loop (k + 1, det', sign') end
                  end
            in loop (0, Rational.one, 1) end
          else if List.exists (List.exists (fn VComplex _ => true | _ => false)) rows then
            (* O(n^3) Gaussian elimination with partial pivoting over Complex *)
            let
              val a = Array.fromList (List.map (fn r => Array.fromList (List.map toComplex r)) rows)
              val hasNan = List.exists (List.exists (fn x => Complex.isNan (toComplex x))) rows
              fun loop (k, det, sign) =
                if k >= n then VComplex (if sign < 0 then Complex.neg det else det)
                else
                  let
                    fun findPiv (r, bestP, bestM) =
                      if r >= n then (bestP, bestM)
                      else
                        let val v = Array.sub (Array.sub (a, r), k)
                            val m = Complex.abs v
                        in
                          if Real.isNan m then (r, m)
                          else if bestP < 0 orelse m > bestM then findPiv (r + 1, r, m)
                          else findPiv (r + 1, bestP, bestM)
                        end
                    val (pivRow, bestM) = findPiv (k, ~1, ~1.0)
                  in
                    if Real.isNan bestM then VComplex (Complex.rect (0.0 / 0.0, 0.0 / 0.0))
                    else if pivRow < 0 orelse Real.== (bestM, 0.0) then VComplex Complex.zero
                    else
                      let
                        val sign' =
                          if pivRow <> k then
                            let val tmp = Array.sub (a, k)
                            in Array.update (a, k, Array.sub (a, pivRow)); Array.update (a, pivRow, tmp); ~sign end
                          else sign
                        val rowK = Array.sub (a, k)
                        val piv = Array.sub (rowK, k)
                        val det' = Complex.mul (det, piv)
                        fun elimRow i =
                          if i >= n then ()
                          else
                            let
                              val rowI = Array.sub (a, i)
                              val fac = Complex.divide (Array.sub (rowI, k), piv)
                              fun elimCol j =
                                if j >= n then ()
                                else
                                  (tick ();
                                   Array.update (rowI, j,
                                     Complex.sub (Array.sub (rowI, j), Complex.mul (fac, Array.sub (rowK, j))));
                                   elimCol (j + 1))
                            in elimCol (k + 1); elimRow (i + 1) end
                      in elimRow (k + 1); loop (k + 1, det', sign') end
                  end
            in if hasNan then VComplex (Complex.rect (0.0 / 0.0, 0.0 / 0.0)) else loop (0, Complex.one, 1) end
          else
            (* O(n^3) Gaussian elimination with partial pivoting over Real *)
            let
              val a = Array.fromList (List.map (fn r => Array.fromList (List.map requireReal r)) rows)
              val hasNan = List.exists (List.exists (fn x => Real.isNan (requireReal x))) rows
              fun loop (k, det, sign) =
                if k >= n then VReal (if sign < 0 then ~det else det)
                else
                  let
                    fun findPiv (r, bestP, bestM) =
                      if r >= n then (bestP, bestM)
                      else
                        let val v = Array.sub (Array.sub (a, r), k)
                            val m = Real.abs v
                        in
                          if Real.isNan m then (r, m)
                          else if bestP < 0 orelse m > bestM then findPiv (r + 1, r, m)
                          else findPiv (r + 1, bestP, bestM)
                        end
                    val (pivRow, bestM) = findPiv (k, ~1, ~1.0)
                  in
                    if Real.isNan bestM then VReal (0.0 / 0.0)
                    else if pivRow < 0 orelse Real.== (bestM, 0.0) then VReal 0.0
                    else
                      let
                        val sign' =
                          if pivRow <> k then
                            let val tmp = Array.sub (a, k)
                            in Array.update (a, k, Array.sub (a, pivRow)); Array.update (a, pivRow, tmp); ~sign end
                          else sign
                        val rowK = Array.sub (a, k)
                        val piv = Array.sub (rowK, k)
                        val det' = det * piv
                        fun elimRow i =
                          if i >= n then ()
                          else
                            let
                              val rowI = Array.sub (a, i)
                              val fac = Array.sub (rowI, k) / piv
                              fun elimCol j =
                                if j >= n then ()
                                else
                                  (tick ();
                                   Array.update (rowI, j, Array.sub (rowI, j) - fac * Array.sub (rowK, j));
                                   elimCol (j + 1))
                            in elimCol (k + 1); elimRow (i + 1) end
                      in elimRow (k + 1); loop (k + 1, det', sign') end
                  end
            in if hasNan then VReal (0.0 / 0.0) else loop (0, 1.0, 1) end
        end

      (* ---- Transcendental helpers across Ball / Complex / Real ---- *)

      fun evalUnaryTransc (ballF : int -> RealBall.t -> RealBall.t,
                           complexFOpt : (Complex.t -> Complex.t) option,
                           realF : real -> real,
                           va : value) : value =
        if useBall then VBall (ballF prec (toBall (prec, va)))
        else
          case (va, complexFOpt) of
            (VComplex z, SOME cf) => VComplex (cf z)
          | _ => VReal (realF (requireReal va))

      fun evalChainRel (pred : value * value -> bool, vs : value list) : value =
        case vs of
          a :: (rest as (_ :: _)) =>
            let
              fun lp (_, []) = true
                | lp (prev, cur :: more) = pred (prev, cur) andalso lp (cur, more)
            in VBool (lp (a, rest)) end
        | _ => fail "relation requires at least 2 arguments"

      fun floorVal (va : value) : value =
        if useBall then
          let val b = toBall (prec, va)
          in
            if not (RealBall.isFinite b) then
              if BigFloat.isInf (RealBall.mid b) andalso RealBall.isExact b then VBall b
              else VBall RealBall.indeterminate
            else
              case RealBall.floor b of
                SOME n => VBall (RealBall.fromIntInf (checkIntBits n))
              | NONE =>
                  let
                    val lo = BigFloat.floor (RealBall.lower prec b)
                    val hi = BigFloat.floor (RealBall.upper prec b)
                  in VBall (RealBall.fromInterval prec (BigFloat.fromIntInf (checkIntBits lo), BigFloat.fromIntInf (checkIntBits hi))) end
          end
        else
          case va of
            VInt n => VInt n
          | VRat r => VInt (checkIntBits (Rational.floor r))
          | VReal x =>
              if not (Real.isFinite x) then VReal x
              else
                (case Rational.fromRealExact x of
                   SOME r => VInt (checkIntBits (Rational.floor r))
                 | NONE => VReal x)
          | VBall b =>
              (case RealBall.floor b of
                 SOME n => VInt (checkIntBits n)
               | NONE => fail "floor indeterminate on ball straddling integer")
          | _ => fail "floor requires real operand"

      fun ceilVal (va : value) : value =
        if useBall then
          let val b = toBall (prec, va)
          in
            if not (RealBall.isFinite b) then
              if BigFloat.isInf (RealBall.mid b) andalso RealBall.isExact b then VBall b
              else VBall RealBall.indeterminate
            else
              case RealBall.ceil b of
                SOME n => VBall (RealBall.fromIntInf (checkIntBits n))
              | NONE =>
                  let
                    val lo = BigFloat.ceil (RealBall.lower prec b)
                    val hi = BigFloat.ceil (RealBall.upper prec b)
                  in VBall (RealBall.fromInterval prec (BigFloat.fromIntInf (checkIntBits lo), BigFloat.fromIntInf (checkIntBits hi))) end
          end
        else
          case va of
            VInt n => VInt n
          | VRat r => VInt (checkIntBits (Rational.ceil r))
          | VReal x =>
              if not (Real.isFinite x) then VReal x
              else
                (case Rational.fromRealExact x of
                   SOME r => VInt (checkIntBits (Rational.ceil r))
                 | NONE => VReal x)
          | VBall b =>
              (case RealBall.ceil b of
                 SOME n => VInt (checkIntBits n)
               | NONE => fail "ceiling indeterminate on ball straddling integer")
          | _ => fail "ceiling requires real operand"

      fun rootVal (va : value, vd : value) : value =
        if useBall then
          let val ba = toBall (prec, va)
          in
            case asExactInt vd of
              SOME k =>
                if k = z0 then fail "zeroth root is undefined"
                else if k = z2 then VBall (RealBall.sqrt prec ba)
                else if IntInf.> (k, z0) andalso IntInf.<= (k, IntInf.fromInt 1000000) then
                  VBall (RealBall.rootN prec (IntInf.toInt k, ba))
                else pow2 (va, div2 (VBall RealBall.one, vd))
            | NONE => pow2 (va, div2 (VBall RealBall.one, vd))
          end
        else
          case (va, vd) of
            (VComplex z, _) =>
              (case asExactInt vd of
                 SOME k =>
                   if k = z0 then fail "zeroth root is undefined"
                   else if k = z2 then VComplex (Complex.sqrt z)
                   else VComplex (Complex.pow (z, Complex.divide (Complex.one, toComplex vd)))
               | NONE =>
                   let val dw = toComplex vd
                   in if isZeroComplex dw then fail "zeroth root is undefined"
                      else VComplex (Complex.pow (z, Complex.divide (Complex.one, dw))) end)
          | _ =>
              let
                val x = requireReal va
                val n = requireReal vd
              in
                if Real.isNan x orelse Real.isNan n then VReal (0.0 / 0.0)
                else if Real.== (n, 0.0) then fail "zeroth root is undefined"
                else if Real.== (n, 2.0) then VReal (Math.sqrt x)
                else
                  case asExactInt vd of
                    SOME k =>
                      if x < 0.0 andalso IntInf.rem (k, z2) <> z0 then
                        VReal (~(Math.pow (~x, 1.0 / n)))
                      else VReal (Math.pow (x, 1.0 / n))
                  | NONE => VReal (Math.pow (x, 1.0 / n))
              end

      (* ---- Operator value-level evaluator ---- *)

      fun evalOpValues (cd : string, name : string, vs : value list) : value =
        case (cd, name, vs) of
          ("arith1", "plus", []) => zeroVal
        | ("arith1", "plus", x :: xs) => List.foldl (fn (a, acc) => add2 (acc, a)) x xs
        | ("arith1", "minus", [a, b]) => sub2 (a, b)
        | ("arith1", "minus", [a]) => neg1 a
        | ("arith1", "unary_minus", [a]) => neg1 a
        | ("arith1", "times", []) => oneVal
        | ("arith1", "times", x :: xs) => List.foldl (fn (a, acc) => mul2 (acc, a)) x xs
        | ("arith1", "divide", [a, b]) => div2 (a, b)
        | ("nums1", "rational", [a, b]) => div2 (a, b)
        | ("complex1", "complex_cartesian", [a, b]) => VComplex (Complex.rect (requireReal a, requireReal b))
        | ("complex1", "complex_polar", [r, th]) => VComplex (Complex.polar (requireReal r, requireReal th))
        | ("complex1", "conjugate", [a]) =>
            (case a of VComplex z => VComplex (Complex.conj z) | _ => a)
        | ("complex1", "real", [a]) =>
            (case a of VComplex z => VReal (#re z) | _ => a)
        | ("complex1", "imaginary", [a]) =>
            (case a of VComplex z => VReal (#im z) | _ => zeroVal)
        | ("complex1", "argument", [a]) => VReal (Complex.arg (toComplex a))
        | ("arith1", "power", [a, b]) => pow2 (a, b)
        | ("arith1", "root", [a, deg]) => rootVal (a, deg)
        | ("arith1", "root", [a]) => rootVal (a, VInt z2)
        | ("arith1", "abs", [a]) =>
            if useBall then VBall (RealBall.abs (toBall (prec, a)))
            else
              (case a of
                 VInt x => VInt (IntInf.abs x)
               | VRat r => VRat (Rational.abs r)
               | VComplex z => VReal (Complex.abs z)
               | VBall b => VBall (RealBall.abs b)
               | _ => VReal (Real.abs (requireReal a)))
        | ("integer1", "factorial", [a]) =>
            (case asExactInt a of
               SOME k =>
                 let val res = factorialInf k
                 in if useBall then VBall (RealBall.fromIntInf res) else VInt res end
             | NONE => fail "factorial requires integer")
        | ("integer1", "quotient", [a, b]) =>
            (case (asExactInt a, asExactInt b) of
               (SOME x, SOME y) =>
                 if y = z0 then fail "division by zero"
                 else
                   let val q = IntInf.quot (x, y)
                   in if useBall then VBall (RealBall.fromIntInf q) else VInt q end
             | _ => fail "quotient requires integers")
        | ("integer1", "remainder", [a, b]) =>
            (case (asExactInt a, asExactInt b) of
               (SOME x, SOME y) =>
                 if y = z0 then fail "division by zero"
                 else
                   let val r = IntInf.rem (x, y)
                   in if useBall then VBall (RealBall.fromIntInf r) else VInt r end
             | _ => fail "remainder requires integers")
        | ("integer1", "factorof", [a, b]) =>
            (case (asExactInt a, asExactInt b) of
               (SOME x, SOME y) =>
                 if x = z0 then VBool (y = z0)
                 else VBool (IntInf.rem (y, x) = z0)
             | _ => fail "factorof requires integers")
        | ("arith1", "gcd", x :: xs) =>
            let
              fun reqI v = case asExactInt v of SOME k => k | NONE => fail "gcd requires integers"
              val g = List.foldl (fn (v, acc) => Rational.gcd (acc, reqI v)) (IntInf.abs (reqI x)) xs
            in if useBall then VBall (RealBall.fromIntInf g) else VInt g end
        | ("arith1", "lcm", x :: xs) =>
            let
              fun reqI v = case asExactInt v of SOME k => k | NONE => fail "lcm requires integers"
              fun lcmB (a0, b0) = checkIntBits (Rational.lcm (a0, b0))
              val l = List.foldl (fn (v, acc) => lcmB (acc, reqI v)) (IntInf.abs (reqI x)) xs
            in if useBall then VBall (RealBall.fromIntInf l) else VInt l end
        | ("rounding1", "floor", [a]) => floorVal a
        | ("rounding1", "ceiling", [a]) => ceilVal a
        | ("minmax1", "max", x :: xs) =>
            if useBall then
              VBall (List.foldl (fn (v, acc) => RealBall.max prec (acc, toBall (prec, v))) (toBall (prec, x)) xs)
            else
              List.foldl (fn (v, acc) =>
                if isNanVal acc then acc
                else if isNanVal v then v
                else
                  case valOrder (v, acc) of
                    SOME GREATER => v
                  | SOME _ => acc
                  | NONE => VReal (0.0 / 0.0)) x xs
        | ("minmax1", "min", x :: xs) =>
            if useBall then
              VBall (List.foldl (fn (v, acc) => RealBall.min prec (acc, toBall (prec, v))) (toBall (prec, x)) xs)
            else
              List.foldl (fn (v, acc) =>
                if isNanVal acc then acc
                else if isNanVal v then v
                else
                  case valOrder (v, acc) of
                    SOME LESS => v
                  | SOME _ => acc
                  | NONE => VReal (0.0 / 0.0)) x xs
        | ("transc1", "sin", [a]) => evalUnaryTransc (RealElem.sin, SOME Complex.sin, Math.sin, a)
        | ("transc1", "cos", [a]) => evalUnaryTransc (RealElem.cos, SOME Complex.cos, Math.cos, a)
        | ("transc1", "tan", [a]) => evalUnaryTransc (RealElem.tan, SOME Complex.tan, Math.tan, a)
        | ("transc1", "sec", [a]) => evalUnaryTransc (RealElem.sec, SOME (fn z => Complex.divide (Complex.one, Complex.cos z)), fn x => 1.0 / Math.cos x, a)
        | ("transc1", "csc", [a]) => evalUnaryTransc (RealElem.csc, SOME (fn z => Complex.divide (Complex.one, Complex.sin z)), fn x => 1.0 / Math.sin x, a)
        | ("transc1", "cot", [a]) => evalUnaryTransc (RealElem.cot, SOME (fn z => Complex.divide (Complex.cos z, Complex.sin z)), fn x => Math.cos x / Math.sin x, a)
        | ("transc1", "exp", [a]) => evalUnaryTransc (RealElem.exp, SOME Complex.exp, Math.exp, a)
        | ("transc1", "ln", [a]) => evalUnaryTransc (RealElem.ln, SOME Complex.ln, Math.ln, a)
        | ("transc1", "log", [a]) => evalOpValues ("transc1", "log", [VInt (IntInf.fromInt 10), a])
        | ("transc1", "log", [b, a]) =>
            if useBall then VBall (RealElem.logBase prec (toBall (prec, b), toBall (prec, a)))
            else
              (case (b, a) of
                 (VComplex _, _) =>
                   let val lb = Complex.ln (toComplex b)
                   in if isZeroComplex lb then fail "logarithm with base 1" else VComplex (Complex.divide (Complex.ln (toComplex a), lb)) end
               | (_, VComplex _) =>
                   let val lb = Complex.ln (toComplex b)
                   in if isZeroComplex lb then fail "logarithm with base 1" else VComplex (Complex.divide (Complex.ln (toComplex a), lb)) end
               | _ =>
                   let val bx = requireReal b val ax = requireReal a
                   in
                     if Real.isNan bx orelse Real.isNan ax then VReal (0.0 / 0.0)
                     else if Real.== (bx, 1.0) then fail "logarithm with base 1"
                     else VReal (Math.ln ax / Math.ln bx)
                   end)
        | ("transc1", "sinh", [a]) => evalUnaryTransc (RealElem.sinh, SOME Complex.sinh, Math.sinh, a)
        | ("transc1", "cosh", [a]) => evalUnaryTransc (RealElem.cosh, SOME Complex.cosh, Math.cosh, a)
        | ("transc1", "tanh", [a]) => evalUnaryTransc (RealElem.tanh, SOME Complex.tanh, Math.tanh, a)
        | ("transc1", "sech", [a]) => evalUnaryTransc (RealElem.sech, SOME (fn z => Complex.divide (Complex.one, Complex.cosh z)), fn x => 1.0 / Math.cosh x, a)
        | ("transc1", "csch", [a]) => evalUnaryTransc (RealElem.csch, SOME (fn z => Complex.divide (Complex.one, Complex.sinh z)), fn x => 1.0 / Math.sinh x, a)
        | ("transc1", "coth", [a]) => evalUnaryTransc (RealElem.coth, SOME (fn z => Complex.divide (Complex.cosh z, Complex.sinh z)), fn x => Math.cosh x / Math.sinh x, a)
        | ("transc1", "arcsin", [a]) => evalUnaryTransc (RealElem.asin, SOME Complex.asin, Math.asin, a)
        | ("transc1", "arccos", [a]) => evalUnaryTransc (RealElem.acos, SOME Complex.acos, Math.acos, a)
        | ("transc1", "arctan", [a]) => evalUnaryTransc (RealElem.atan, SOME Complex.atan, Math.atan, a)
        | ("transc1", "arccot", [a]) => evalUnaryTransc (RealElem.acot, NONE, fn x => Math.atan (1.0 / x), a)
        | ("transc1", "arcsec", [a]) => evalUnaryTransc (RealElem.asec, NONE, fn x => Math.acos (1.0 / x), a)
        | ("transc1", "arccsc", [a]) => evalUnaryTransc (RealElem.acsc, NONE, fn x => Math.asin (1.0 / x), a)
        | ("transc1", "arcsinh", [a]) => evalUnaryTransc (RealElem.asinh, SOME Complex.asinh, fn x => #re (Complex.asinh (Complex.fromReal x)), a)
        | ("transc1", "arccosh", [a]) => evalUnaryTransc (RealElem.acosh, SOME Complex.acosh, fn x => if x < 1.0 then 0.0 / 0.0 else #re (Complex.acosh (Complex.fromReal x)), a)
        | ("transc1", "arctanh", [a]) => evalUnaryTransc (RealElem.atanh, SOME Complex.atanh, fn x => if Real.abs x >= 1.0 then 0.0 / 0.0 else #re (Complex.atanh (Complex.fromReal x)), a)
        | ("transc1", "arccoth", [a]) => evalUnaryTransc (RealElem.acoth, NONE, fn x => if Real.abs x <= 1.0 then 0.0 / 0.0 else 0.5 * Math.ln ((x + 1.0) / (x - 1.0)), a)
        | ("transc1", "arcsech", [a]) => evalUnaryTransc (RealElem.asech, NONE, fn x => if x <= 0.0 orelse x > 1.0 then 0.0 / 0.0 else Math.ln ((1.0 + Math.sqrt (1.0 - x * x)) / x), a)
        | ("transc1", "arccsch", [a]) => evalUnaryTransc (RealElem.acsch, NONE, fn x => if Real.== (x, 0.0) then 0.0 / 0.0 else Math.ln (1.0 / x + Math.sqrt (1.0 / (x * x) + 1.0)), a)
        | ("relation1", "eq", xs) => evalChainRel (valEq, xs)
        | ("relation1", "neq", [a, b]) => VBool (not (valEq (a, b)))
        | ("relation1", "lt", xs) => evalChainRel (fn (a, b) => valOrder (a, b) = SOME LESS, xs)
        | ("relation1", "leq", xs) =>
            evalChainRel (fn (a, b) => case valOrder (a, b) of SOME LESS => true | SOME EQUAL => true | _ => false, xs)
        | ("relation1", "gt", xs) => evalChainRel (fn (a, b) => valOrder (a, b) = SOME GREATER, xs)
        | ("relation1", "geq", xs) =>
            evalChainRel (fn (a, b) => case valOrder (a, b) of SOME GREATER => true | SOME EQUAL => true | _ => false, xs)
        | ("relation1", "approx", xs) =>
            evalChainRel (fn (a, b) =>
              let val x = requireReal a val y = requireReal b
              in
                if Real.isNan x orelse Real.isNan y then false
                else if Real.== (x, y) then true
                else Real.abs (x - y) <= 1e~9 * Real.max (1.0, Real.max (Real.abs x, Real.abs y))
              end, xs)
        | ("logic1", "not", [x]) => VBool (not (toBool x))
        | ("logic1", "xor", xs) =>
            VBool (List.foldl (fn (v, acc) => (toBool v) <> acc) false xs)
        | ("logic1", "equivalent", xs) =>
            evalChainRel (fn (a, b) => toBool a = toBool b, xs)
        | ("linalg2", "vector", xs) => VVector xs
        | ("list1", "list", xs) => VVector xs
        | ("linalg1", "determinant", [VMatrix rows]) => matDet rows
        | ("linalg1", "determinant", [_]) => fail "determinant requires matrix"
        | ("linalg1", "transpose", [VMatrix rows]) => VMatrix (transposeRows rows)
        | ("linalg1", "transpose", [_]) => fail "transpose requires matrix"
        | ("linalg1", "scalarproduct", [VVector xs, VVector ys]) => dotVec (xs, ys)
        | ("linalg1", "scalarproduct", [_, _]) => fail "scalarproduct requires vectors"
        | ("linalg1", "outerproduct", [VVector xs, VVector ys]) =>
            VMatrix (List.map (fn x => List.map (fn y => (tick (); mul2 (x, y))) ys) xs)
        | ("linalg1", "outerproduct", [_, _]) => fail "outerproduct requires vectors"
        | ("linalg1", "vectorproduct", [VVector [a1, a2, a3], VVector [b1, b2, b3]]) =>
            VVector [sub2 (mul2 (a2, b3), mul2 (a3, b2)),
                     sub2 (mul2 (a3, b1), mul2 (a1, b3)),
                     sub2 (mul2 (a1, b2), mul2 (a2, b1))]
        | ("linalg1", "vectorproduct", [_, _]) => fail "vectorproduct requires two 3D vectors"
        | ("linalg1", "vector_selector", [VVector xs, idxV]) =>
            (case asExactInt idxV of
               SOME k =>
                 if IntInf.< (k, z1) orelse IntInf.> (k, IntInf.fromInt (length xs)) then
                   fail "selector index out of bounds"
                 else List.nth (xs, IntInf.toInt k - 1)
             | NONE => fail "selector index must be integer")
        | ("linalg1", "vector_selector", [idxV, VVector xs]) =>
            (case asExactInt idxV of
               SOME k =>
                 if IntInf.< (k, z1) orelse IntInf.> (k, IntInf.fromInt (length xs)) then
                   fail "selector index out of bounds"
                 else List.nth (xs, IntInf.toInt k - 1)
             | NONE => fail "selector index must be integer")
        | ("linalg1", "vector_selector", [VMatrix rows, rV]) =>
            (case asExactInt rV of
               SOME k =>
                 if IntInf.< (k, z1) orelse IntInf.> (k, IntInf.fromInt (length rows)) then
                   fail "matrix selector row out of bounds"
                 else VVector (List.nth (rows, IntInf.toInt k - 1))
             | NONE => fail "selector index must be integer")
        | ("linalg1", "vector_selector", [VMatrix rows, rV, cV]) =>
            (case (asExactInt rV, asExactInt cV) of
               (SOME rk, SOME ck) =>
                 if IntInf.< (rk, z1) orelse IntInf.> (rk, IntInf.fromInt (length rows)) then
                   fail "matrix selector row out of bounds"
                 else
                   let val row = List.nth (rows, IntInf.toInt rk - 1)
                   in
                     if IntInf.< (ck, z1) orelse IntInf.> (ck, IntInf.fromInt (length row)) then
                       fail "matrix selector column out of bounds"
                     else List.nth (row, IntInf.toInt ck - 1)
                   end
             | _ => fail "selector indices must be integers")
        | ("set1", "set", xs) => VSet (dedupValues xs)
        | ("set1", "size", [VSet xs]) => VInt (IntInf.fromInt (length (dedupValues xs)))
        | ("set1", "size", [VVector xs]) => VInt (IntInf.fromInt (length xs))
        | ("set1", "size", [_]) => fail "card requires set or list"
        | ("set1", "in", [x, VSet ys]) => VBool (List.exists (fn y => valEq (x, y)) ys)
        | ("set1", "notin", [x, VSet ys]) => VBool (not (List.exists (fn y => valEq (x, y)) ys))
        | ("set1", "union", sets) =>
            let
              fun reqSet (VSet xs) = xs | reqSet _ = fail "union requires sets"
            in VSet (dedupValues (List.concat (List.map reqSet sets))) end
        | ("set1", "intersect", s0 :: rest) =>
            let
              fun reqSet (VSet xs) = dedupValues xs | reqSet _ = fail "intersect requires sets"
              val init = reqSet s0
              val others = List.map reqSet rest
            in VSet (List.filter (fn x => List.all (fn ys => List.exists (fn y => valEq (x, y)) ys) others) init) end
        | ("set1", "setdiff", [VSet xs, VSet ys]) =>
            VSet (List.filter (fn x => not (List.exists (fn y => valEq (x, y)) ys)) (dedupValues xs))
        | ("set1", "subset", [VSet xs, VSet ys]) =>
            VBool (List.all (fn x => List.exists (fn y => valEq (x, y)) ys) xs)
        | ("set1", "notsubset", [VSet xs, VSet ys]) =>
            VBool (not (List.all (fn x => List.exists (fn y => valEq (x, y)) ys) xs))
        | ("set1", "prsubset", [VSet xs, VSet ys]) =>
            let val dx = dedupValues xs val dy = dedupValues ys
            in VBool (length dx < length dy andalso List.all (fn x => List.exists (fn y => valEq (x, y)) dy) dx) end
        | ("set1", "notprsubset", [VSet xs, VSet ys]) =>
            let val dx = dedupValues xs val dy = dedupValues ys
            in VBool (not (length dx < length dy andalso List.all (fn x => List.exists (fn y => valEq (x, y)) dy) dx)) end
        | ("set1", "cartesian_product", [VSet xs, VSet ys]) =>
            let
              val dx = dedupValues xs val dy = dedupValues ys
              val prodSize = IntInf.* (IntInf.fromInt (length dx), IntInf.fromInt (length dy))
              val () =
                if IntInf.> (prodSize, IntInf.fromInt (Int.max (0, maxSteps - !steps))) then
                  failLimit ("MML-EVAL-STEPS", "cartesian_product size exceeds maxEvalSteps")
                else ()
            in
              VSet (List.concat (List.map (fn x => List.map (fn y => (tick (); VVector [x, y])) dy) dx))
            end
        | ("s_data1", "mean", []) => fail "mean requires at least one argument"
        | ("s_data1", "mean", xs) =>
            if useBall then
              let val s = List.foldl (fn (v, acc) => RealBall.add prec (acc, toBall (prec, v))) RealBall.zero xs
              in VBall (RealBall.divide prec (s, RealBall.fromInt (length xs))) end
            else
              let val s = List.foldl (fn (v, acc) => acc + requireReal v) 0.0 xs
              in VReal (s / Real.fromInt (length xs)) end
        | ("s_data1", "variance", []) => fail "variance requires at least one argument"
        | ("s_data1", "variance", xs) =>
            let
              val n = Real.fromInt (length xs)
              val rs = List.map requireReal xs
              val m = List.foldl (op +) 0.0 rs / n
              val sq = List.foldl (fn (x, acc) => let val d = x - m in acc + d * d end) 0.0 rs
            in VReal (sq / n) end
        | ("s_data1", "sdev", []) => fail "sdev requires at least one argument"
        | ("s_data1", "sdev", xs) =>
            let
              val v = evalOpValues ("s_data1", "variance", xs)
            in VReal (Math.sqrt (requireReal v)) end
        | ("s_data1", "median", []) => fail "median requires at least one argument"
        | ("s_data1", "median", xs) =>
            let
              val rs = List.map requireReal xs
              fun insert (x, []) = [x]
                | insert (x, y :: ys) = if x <= y then x :: y :: ys else y :: insert (x, ys)
              val sorted = List.foldl insert [] rs
              val n = length sorted
            in
              if List.exists Real.isNan rs then VReal (0.0 / 0.0)
              else if n mod 2 = 1 then VReal (List.nth (sorted, n div 2))
              else VReal (0.5 * (List.nth (sorted, n div 2 - 1) + List.nth (sorted, n div 2)))
            end
        | _ => fail ("unsupported Content MathML operator: " ^ cd ^ ":" ^ name)

      (* ---- Main recursive AST evaluator with lexical scoping ---- *)

      fun evalCn (cnType : T.cn_type, baseOpt : int option, parts : string list) : value =
        let val base = Option.getOpt (baseOpt, 10)
        in
          case (cnType, parts) of
            (T.CnInteger, [s]) =>
              (case parseBaseInt (base, s) of
                 SOME k => if useBall then VBall (RealBall.fromIntInf k) else VInt k
               | NONE => fail ("invalid integer literal: " ^ s))
          | (T.CnHexDouble, [s]) =>
              (case parseHexDouble s of
                 SOME x => if useBall then VBall (RealBall.fromRealExact x) else VReal x
               | NONE => fail ("invalid hexdouble literal: " ^ s))
          | (T.CnDouble, [s]) =>
              (case parseStrictDecimal s of
                 SOME (DecFinite norm) =>
                   (case asciiDecToSmlReal norm of
                      SOME x => if useBall then VBall (RealBall.fromRealExact x) else VReal x
                    | NONE => fail ("invalid double literal: " ^ s))
               | SOME DecPosInf => if useBall then VBall RealBall.posInf else VReal Real.posInf
               | SOME DecNegInf => if useBall then VBall RealBall.negInf else VReal Real.negInf
               | SOME DecNan => if useBall then VBall RealBall.indeterminate else VReal (0.0 / 0.0)
               | NONE => fail ("invalid double literal: " ^ s))
          | (T.CnReal, [s]) =>
              if base <> 10 then
                (case parseBaseRealRat (base, s) of
                   SOME r => if useBall then VBall (RealBall.fromRational prec r) else VReal (Rational.toReal r)
                 | NONE => fail ("invalid base-" ^ Int.toString base ^ " real literal: " ^ s))
              else
                (case parseStrictDecimal s of
                   SOME (DecFinite norm) =>
                     if useBall then
                       (case RealBall.fromString prec norm of
                          SOME b => VBall b
                        | NONE => fail ("invalid real literal: " ^ s))
                     else
                       (case asciiDecToSmlReal norm of
                          SOME x => VReal x
                        | NONE => fail ("invalid real literal: " ^ s))
                 | SOME DecPosInf => if useBall then VBall RealBall.posInf else VReal Real.posInf
                 | SOME DecNegInf => if useBall then VBall RealBall.negInf else VReal Real.negInf
                 | SOME DecNan => if useBall then VBall RealBall.indeterminate else VReal (0.0 / 0.0)
                 | NONE => fail ("invalid real literal: " ^ s))
          | (_, [s]) =>
              (case parseStrictDecimal s of
                 SOME (DecFinite norm) =>
                   if useBall then
                     (case RealBall.fromString prec norm of SOME b => VBall b | NONE => fail ("invalid numeric literal: " ^ s))
                   else
                     (case asciiDecToSmlReal norm of SOME x => VReal x | NONE => fail ("invalid numeric literal: " ^ s))
               | SOME DecPosInf => if useBall then VBall RealBall.posInf else VReal Real.posInf
               | SOME DecNegInf => if useBall then VBall RealBall.negInf else VReal Real.negInf
               | SOME DecNan => if useBall then VBall RealBall.indeterminate else VReal (0.0 / 0.0)
               | NONE => fail ("invalid numeric literal: " ^ s))
          | _ => fail "malformed <cn> literal"
        end

      fun applyFn (depth : int, fnVal : eval_val, argVals : eval_val list) : eval_val =
        if depth > maxDepth then failLimit ("MML-EVAL-DEPTH", "function call depth exceeded maxDepth")
        else
          let val () = tick ()
          in
            case fnVal of
              EClosure {params, body, env = cEnv} =>
                if length params <> length argVals then
                  fail "lambda argument count mismatch"
                else
                  ev (depth + 1, ListPair.zip (params, argVals) @ cEnv, body)
            | ECompose (f, g) =>
                let val mid = applyFn (depth + 1, g, argVals)
                in applyFn (depth + 1, f, [mid]) end
            | EBuiltinOp (cd, name) =>
                EVal (evalOpValues (cd, name, List.map requireVal argVals))
            | EVal _ => fail "cannot apply non-function value"
          end

      and evalDomainIter (depth : int, env : (string * eval_val) list, domNode : T.node, fnNode : T.node, isSum : bool) : value =
        let
          val fnVal = ev (depth + 1, env, fnNode)
          val initAcc = if isSum then zeroVal else oneVal
          val combine = if isSum then add2 else mul2
          val intervalOpt =
            case domNode of
              T.Capply {operator = T.Csymbol {cd = SOME "interval1", name, ...}, args = [loE, hiE], ...} =>
                if name = "integer_interval" orelse name = "interval" then SOME (loE, hiE) else NONE
            | _ => NONE
        in
          case intervalOpt of
            SOME (loE, hiE) =>
              let
                val loV = requireVal (ev (depth + 1, env, loE))
                val hiV = requireVal (ev (depth + 1, env, hiE))
                val lo = case asExactInt loV of SOME k => k | NONE => fail "sum/product lower limit must be integer"
                val hi = case asExactInt hiV of SOME k => k | NONE => fail "sum/product upper limit must be integer"
              in
                if IntInf.> (lo, hi) then initAcc
                else
                  let
                    val count = IntInf.+ (IntInf.- (hi, lo), z1)
                    val remSteps = IntInf.fromInt (Int.max (0, maxSteps - !steps))
                    val () =
                      if IntInf.> (count, remSteps) then
                        failLimit ("MML-EVAL-STEPS", "sum/product iteration count exceeds maxEvalSteps")
                      else ()
                    fun lp (k, acc) =
                      if IntInf.> (k, hi) then acc
                      else
                        let
                          val () = tick ()
                          val kv = if useBall then VBall (RealBall.fromIntInf k) else VInt k
                          val term = requireVal (applyFn (depth + 1, fnVal, [EVal kv]))
                        in lp (IntInf.+ (k, z1), combine (acc, term)) end
                  in lp (lo, initAcc) end
              end
          | NONE =>
              let
                val domV = requireVal (ev (depth + 1, env, domNode))
                val items =
                  case domV of
                    VSet xs => dedupValues xs
                  | VVector xs => xs
                  | _ => fail "sum/product requires finite integer interval, set, or list domain"
                val () =
                  if length items > Int.max (0, maxSteps - !steps) then
                    failLimit ("MML-EVAL-STEPS", "sum/product domain size exceeds maxEvalSteps")
                  else ()
              in
                List.foldl (fn (x, acc) =>
                  let val () = tick ()
                      val term = requireVal (applyFn (depth + 1, fnVal, [EVal x]))
                  in combine (acc, term) end) initAcc items
              end
        end

      and ev (depth : int, env : (string * eval_val) list, n : T.node) : eval_val =
        if depth > maxDepth then failLimit ("MML-EVAL-DEPTH", "evaluation nesting depth exceeded maxDepth")
        else
          let val () = tick ()
          in
            case n of
              T.Cn {cnType, base, parts, ...} => EVal (evalCn (cnType, base, parts))
            | T.Ci {name, ...} =>
                (case List.find (fn (k, _) => k = name) env of
                   SOME (_, v) => v
                 | NONE => fail ("unbound variable: " ^ name))
            | T.Csymbol {cd, name, ...} =>
                (case (cd, name) of
                   (SOME "nums1", "pi") => EVal (if useBall then VBall (RealConst.pi prec) else VReal Math.pi)
                 | (SOME "nums1", "e") => EVal (if useBall then VBall (RealConst.e prec) else VReal Math.e)
                 | (SOME "nums1", "i") => EVal (VComplex Complex.i)
                 | (SOME "nums1", "gamma") => EVal (if useBall then VBall (RealConst.eulerGamma prec) else VReal eulerGammaReal)
                 | (SOME "nums1", "infinity") => EVal (if useBall then VBall RealBall.posInf else VReal Real.posInf)
                 | (SOME "nums1", "NaN") => EVal (if useBall then VBall RealBall.indeterminate else VReal (0.0 / 0.0))
                 | (SOME "logic1", "true") => EVal (VBool true)
                 | (SOME "logic1", "false") => EVal (VBool false)
                 | (SOME "set1", "emptyset") => EVal (VSet [])
                 | (SOME "fns1", "identity") => EClosure {params = ["__id_x"], body = B.ci "__id_x", env = []}
                 | (SOME cdName, symName) => EBuiltinOp (cdName, symName)
                 | (NONE, symName) => fail ("cannot evaluate symbol without cd: " ^ symName))
            | T.Semantics {body, ...} => ev (depth + 1, env, body)
            | T.Ccontainer {kind = "fn", items = [f], ...} => ev (depth + 1, env, f)
            | T.Cbind {operator = T.Csymbol {cd = SOME "fns1", name = "lambda", ...}, bvars, body, ...} =>
                let
                  val pNames =
                    List.map (fn T.Bvar {var = T.Ci {name, ...}, ...} => name
                               | _ => fail "lambda bound variable must be <ci>") bvars
                in EClosure {params = pNames, body = body, env = env} end
            | T.Cbind {operator = T.Csymbol {cd = SOME "quant1", name = qName, ...}, bvars = [T.Bvar {var = T.Ci {name = vn, ...}, ...}], body, ...} =>
                let
                  val (isForall, domOpt, predBody) =
                    if qName = "forall" then
                      case body of
                        T.Capply {operator = T.Csymbol {cd = SOME "logic1", name = "implies", ...},
                                  args = [T.Capply {operator = T.Csymbol {cd = SOME "set1", name = "in", ...}, args = [T.Ci {name = cn, ...}, dom], ...}, pBody], ...} =>
                          if cn = vn then (true, SOME dom, pBody) else (true, NONE, body)
                      | _ => (true, NONE, body)
                    else if qName = "exists" then
                      case body of
                        T.Capply {operator = T.Csymbol {cd = SOME "logic1", name = "and", ...},
                                  args = [T.Capply {operator = T.Csymbol {cd = SOME "set1", name = "in", ...}, args = [T.Ci {name = cn, ...}, dom], ...}, pBody], ...} =>
                          if cn = vn then (false, SOME dom, pBody) else (false, NONE, body)
                      | _ => (false, NONE, body)
                    else fail ("unsupported quantifier: quant1:" ^ qName)
                in
                  case domOpt of
                    NONE => fail ("quantifier quant1:" ^ qName ^ " requires finite membership domain")
                  | SOME domNode =>
                      let
                        val domV = requireVal (ev (depth + 1, env, domNode))
                        val items =
                          case domV of
                            VSet xs => dedupValues xs
                          | VVector xs => xs
                          | _ => fail ("quantifier quant1:" ^ qName ^ " requires finite set or list domain")
                        val () =
                          if length items > Int.max (0, maxSteps - !steps) then
                            failLimit ("MML-EVAL-STEPS", "quantifier domain size exceeds maxEvalSteps")
                          else ()
                        fun testItem x =
                          (tick (); toBool (requireVal (ev (depth + 1, (vn, EVal x) :: env, predBody))))
                      in
                        EVal (VBool (if isForall then List.all testItem items else List.exists testItem items))
                      end
                end
            | T.Capply {operator = T.Csymbol {cd = SOME "logic1", name = "and", ...}, args, ...} =>
                EVal (VBool (List.all (fn x => toBool (requireVal (ev (depth + 1, env, x)))) args))
            | T.Capply {operator = T.Csymbol {cd = SOME "logic1", name = "or", ...}, args, ...} =>
                EVal (VBool (List.exists (fn x => toBool (requireVal (ev (depth + 1, env, x)))) args))
            | T.Capply {operator = T.Csymbol {cd = SOME "logic1", name = "implies", ...}, args = [a, b], ...} =>
                EVal (VBool (not (toBool (requireVal (ev (depth + 1, env, a)))) orelse toBool (requireVal (ev (depth + 1, env, b)))))
            | T.Capply {operator = T.Csymbol {cd = SOME "arith1", name = "sum", ...}, args = [domNode, fnNode], ...} =>
                EVal (evalDomainIter (depth, env, domNode, fnNode, true))
            | T.Capply {operator = T.Csymbol {cd = SOME "arith1", name = "product", ...}, args = [domNode, fnNode], ...} =>
                EVal (evalDomainIter (depth, env, domNode, fnNode, false))
            | T.Capply {operator = T.Csymbol {cd = SOME "linalg2", name = "matrix", ...}, args = rs, ...} =>
                let
                  fun evalRow (T.Capply {operator = T.Csymbol {cd = SOME "linalg2", name = "matrixrow", ...}, args = cs, ...}) =
                        List.map (fn c => requireVal (ev (depth + 1, env, c))) cs
                    | evalRow (T.Capply {args = cs, ...}) =
                        List.map (fn c => requireVal (ev (depth + 1, env, c))) cs
                    | evalRow _ = fail "matrix child must be matrixrow"
                  val mat = List.map evalRow rs
                  val () =
                    case mat of
                      [] => ()
                    | r0 :: more =>
                        if List.all (fn r => length r = length r0) more then ()
                        else fail "matrix rows must have equal length"
                in EVal (VMatrix mat) end
            | T.Capply {operator = T.Csymbol {cd = SOME "piece1", name = "piecewise", ...}, args = ps, ...} =>
                let
                  (* Check all <piece> branches first; use <otherwise> only if no <piece> matches. *)
                  fun scan ([], othOpt) =
                        (case othOpt of
                           SOME vE => ev (depth + 1, env, vE)
                         | NONE => fail "no piecewise branch matched")
                    | scan (T.Capply {operator = T.Csymbol {name = "piece", ...}, args = [vE, cE], ...} :: rest, othOpt) =
                        if toBool (requireVal (ev (depth + 1, env, cE))) then ev (depth + 1, env, vE)
                        else scan (rest, othOpt)
                    | scan (T.Capply {operator = T.Csymbol {name = "otherwise", ...}, args = [vE], ...} :: rest, othOpt) =
                        scan (rest, case othOpt of NONE => SOME vE | SOME _ => othOpt)
                    | scan (_ :: _, _) = fail "malformed child inside <piecewise>"
                in scan (ps, NONE) end
            | T.Capply {operator = T.Csymbol {cd = SOME "fns1", name = "left_compose", ...}, args = [fE, gE], ...} =>
                ECompose (ev (depth + 1, env, fE), ev (depth + 1, env, gE))
            | T.Capply {operator = T.Csymbol {cd = SOME "calculus1", name = "diff", ...}, args = [fnE], ...} =>
                (case ev (depth + 1, env, fnE) of
                   EClosure {params = [p], body, env = cEnv} =>
                     EClosure {params = [p], body = diffWithLimits lim {var = p} body, env = cEnv}
                 | _ => fail "diff requires a unary lambda function")
            | T.Capply {operator = T.Csymbol {cd = SOME cdName, name = symName, ...}, args, ...} =>
                let val argVals = List.map (fn a => requireVal (ev (depth + 1, env, a))) args
                in EVal (evalOpValues (cdName, symName, argVals)) end
            | T.Capply {operator = opNode, args, ...} =>
                let
                  val fnVal = ev (depth + 1, env, opNode)
                  val argVals = List.map (fn a => ev (depth + 1, env, a)) args
                in applyFn (depth + 1, fnVal, argVals) end
            | _ => fail "unsupported Content MathML expression in eval"
          end

      val initEnv = List.map (fn (k, v) => (k, EVal v)) (#env cfg)
    in
      (requireVal (ev (0, initEnv, strictRoot)))
      handle MathmlError.Error e => raise MathmlError.Error e
           | Rational.DivByZero => fail "division by zero"
           | Div => fail "division by zero"
           | Overflow => fail "numeric overflow"
           | Size => failLimit ("MML-EVAL-SIZE", "numeric size limit exceeded")
           | ex => fail (General.exnMessage ex)
    end

  fun evalBall {env, precisionBits, limits} node =
    let
      val () =
        if precisionBits > maxPrecBitsCap then
          failLimit ("MML-EVAL-PREC", "precisionBits exceeds limit")
        else ()
      val p = Int.max (53, precisionBits)
      val v = eval {env = List.map (fn (k, b) => (k, VBall b)) env, precisionBits = p, limits = limits} node
    in toBall (p, v) end
end
