(* Demand-driven arbitrary-precision exact complex numbers combining an exact
   Gaussian-rational fast-path, precision-cached Arb ComplexBall.t evaluation,
   NIST DLMF principal branch cuts, CAS lifting, and REPL formatting
   (docs/plans/lib/realinf.md, D3, D4, D5, D7, Section 10). *)

structure ComplexInf :> COMPLEX_INF =
struct
  (* ---- Types ---- *)

  datatype node =
      ExactGaussRat of Rational.t * Rational.t
    | LazyRect of {
        rePart : RealInf.t,
        imPart : RealInf.t,
        cache : (int * ComplexBall.t) option ref,
        depth : int
      }
    | LazyComplex of {
        cache : (int * ComplexBall.t) option ref,
        eval : int option -> int -> ComplexBall.t,
        depth : int
      }

  type t = node

  (* ---- Constants & bounds ---- *)

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val z10 : IntInf.int = IntInf.fromInt 10

  val maxDagDepth : int = 4096
  val initEvalPrec : int = 64
  val evalDepth : int ref = ref 0
  val maxRatExactBits : int = 65536
  val maxRatPowExp : int = 65536
  val maxFmtDigits : int = 100000

  fun clampInt (lo : int, hi : int, v : int) : int =
    if Int.< (v, lo) then lo else if Int.> (v, hi) then hi else v

  fun checkPrec (prec : int) : unit =
    if Int.< (prec, 1) then
      MathError.raiseError (MathError.Precision, "ComplexInf",
        "precision out of bounds: " ^ Int.toString prec)
    else if Int.> (prec, BigFloat.maxPrecBits) then
      MathError.raiseError (MathError.Budget, "ComplexInf",
        "precision exceeds maxPrecBits: " ^ Int.toString prec)
    else ()

  fun checkBudget (maxBits : int) : unit =
    if Int.< (maxBits, 1) orelse Int.> (maxBits, BigFloat.maxPrecBits) then
      MathError.raiseError (MathError.Budget, "ComplexInf",
        "maxBits budget out of bounds: " ^ Int.toString maxBits)
    else ()

  fun checkDigits (lo : int, d : int) : unit =
    if Int.< (d, lo) orelse Int.> (d, maxFmtDigits) then
      MathError.raiseError (MathError.Domain, "ComplexInf",
        "digits out of bounds: " ^ Int.toString d)
    else ()

  fun depthOf (ExactGaussRat _) : int = 0
    | depthOf (LazyRect {depth, ...}) = depth
    | depthOf (LazyComplex {depth, ...}) = depth

  fun checkDepth (d : int) : int =
    if Int.> (d, maxDagDepth) then
      MathError.raiseError (MathError.Budget, "ComplexInf",
        "DAG depth limit exceeded: " ^ Int.toString d)
    else d

  fun intInfBits (n : IntInf.int) : int =
    if IntInf.compare (n, z0) = EQUAL then 0
    else Int.+ (IntInf.log2 (IntInf.abs n), 1)

  fun ratBits (q : Rational.t) : int =
    Int.+ (intInfBits (Rational.num q), intInfBits (Rational.den q))

  fun gaussBits (qr : Rational.t, qi : Rational.t) : int =
    Int.+ (ratBits qr, ratBits qi)

  (* ---- Evaluation & monotonic precision cache ---- *)

  fun realMeetsAbsOrExact (prec : int, b : RealBall.t) : bool =
    if not (RealBall.isFinite b) then false
    else if RealBall.isExact b then true
    else
      case RealBall.absAccuracyBits b of
        SOME a => Int.>= (a, prec)
      | NONE => false

  fun meetsTarget (prec : int, z : ComplexBall.t) : bool =
    if not (ComplexBall.isFinite z) then false
    else if ComplexBall.isExact z then true
    else
      (realMeetsAbsOrExact (prec, ComplexBall.re z) andalso
       realMeetsAbsOrExact (prec, ComplexBall.im z))
      orelse Int.>= (ComplexBall.relAccuracyBits z, prec)

  fun boxRad (z : ComplexBall.t) : Mag.t =
    Mag.max (RealBall.rad (ComplexBall.re z), RealBall.rad (ComplexBall.im z))

  fun isSharperBall (oldZ : ComplexBall.t, newZ : ComplexBall.t) : bool =
    if not (ComplexBall.isFinite oldZ) then ComplexBall.isFinite newZ
    else if not (ComplexBall.isFinite newZ) then false
    else Mag.compare (boxRad newZ, boxRad oldZ) = LESS

  fun updateCache (cache : (int * ComplexBall.t) option ref, w : int, z : ComplexBall.t) : ComplexBall.t =
    case !cache of
      NONE => (cache := SOME (w, z); z)
    | SOME (oldW, oldZ) =>
        if isSharperBall (oldZ, z) orelse
           (Mag.compare (boxRad z, boxRad oldZ) = EQUAL andalso Int.> (w, oldW)) then
          (cache := SOME (w, z); z)
        else
          oldZ

  fun trimToPrec (prec : int, z : ComplexBall.t) : ComplexBall.t =
    if not (ComplexBall.isFinite z) orelse ComplexBall.isExact z then z
    else
      let
        val rb = ComplexBall.re z
        val ib = ComplexBall.im z
        val tooLong =
          Int.> (BigFloat.bitLength (RealBall.mid rb), Int.+ (prec, 64)) orelse
          Int.> (BigFloat.bitLength (RealBall.mid ib), Int.+ (prec, 64))
      in
        if not tooLong then z
        else ComplexBall.add (Int.min (BigFloat.maxPrecBits, Int.+ (prec, 24))) (z, ComplexBall.zero)
      end

  fun evalNode (budgetOpt : int option) (prec : int) (z : t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      case z of
        ExactGaussRat (qr, qi) => ComplexBall.fromRationalPair prec (qr, qi)
      | LazyRect {rePart, imPart, cache, ...} =>
          let
            val savedDepth = !evalDepth
            val nextDepth = Int.+ (savedDepth, 1)
            val () =
              if Int.> (nextDepth, maxDagDepth) then
                MathError.raiseError (MathError.Budget, "ComplexInf.eval",
                  "DAG depth exceeds maxDagDepth: " ^ Int.toString nextDepth)
              else
                evalDepth := nextDepth
            fun run () =
              let
                val cachedOk =
                  case !cache of
                    SOME (cW, cZ) =>
                      if meetsTarget (prec, cZ) then SOME (trimToPrec (prec, cZ))
                      else
                        let
                          val maxW =
                            case budgetOpt of
                              SOME cap => Int.min (BigFloat.maxPrecBits, cap)
                            | NONE => Int.min (BigFloat.maxPrecBits, Int.max (16384, Int.* (prec, 16)))
                        in
                          if Int.>= (cW, maxW) then SOME cZ else NONE
                        end
                  | NONE => NONE
              in
                case cachedOk of
                  SOME res => res
                | NONE =>
                    let
                      val w =
                        case budgetOpt of
                          SOME cap => Int.min (cap, prec)
                        | NONE => prec
                      val rb = RealInf.approxBall w rePart
                      val ib = RealInf.approxBall w imPart
                      val res = updateCache (cache, w, ComplexBall.rect (rb, ib))
                    in
                      trimToPrec (prec, res)
                    end
              end
            val res = (run ()) handle e => (evalDepth := savedDepth; raise e)
            val () = evalDepth := savedDepth
          in
            res
          end
      | LazyComplex {cache, eval, ...} =>
          let
            val savedDepth = !evalDepth
            val nextDepth = Int.+ (savedDepth, 1)
            val () =
              if Int.> (nextDepth, maxDagDepth) then
                MathError.raiseError (MathError.Budget, "ComplexInf.eval",
                  "DAG depth exceeds maxDagDepth: " ^ Int.toString nextDepth)
              else
                evalDepth := nextDepth
            fun run () =
              let
                val cachedOk =
                  case !cache of
                    SOME (cW, cZ) =>
                      if meetsTarget (prec, cZ) then SOME (trimToPrec (prec, cZ))
                      else
                        let
                          val maxW =
                            case budgetOpt of
                              SOME cap => Int.min (BigFloat.maxPrecBits, cap)
                            | NONE => Int.min (BigFloat.maxPrecBits, Int.max (16384, Int.* (prec, 16)))
                        in
                          if Int.>= (cW, maxW) then SOME cZ else NONE
                        end
                  | NONE => NONE
              in
                case cachedOk of
                  SOME res => res
                | NONE =>
                    let
                      val maxWork =
                        case budgetOpt of
                          SOME cap => Int.min (BigFloat.maxPrecBits, cap)
                        | NONE => Int.min (BigFloat.maxPrecBits, Int.max (16384, Int.* (prec, 16)))
                      val effPrec =
                        case budgetOpt of
                          SOME cap => Int.min (prec, cap)
                        | NONE => prec
                      val indetGiveUp =
                        case budgetOpt of
                          SOME cap => Int.min (maxWork, cap)
                        | NONE => Int.min (maxWork, Int.max (1024, Int.* (prec, 4)))
                      val startW =
                        case !cache of
                          SOME (cW, _) =>
                            Int.min (maxWork, Int.max (effPrec, Int.min (BigFloat.maxPrecBits, Int.* (2, cW))))
                        | NONE =>
                            Int.min (maxWork, Int.max (initEvalPrec, effPrec))
                      fun loop (w : int, indetStreak : int) : ComplexBall.t =
                        let
                          val raw = eval budgetOpt w
                          val best = updateCache (cache, w, raw)
                        in
                          if meetsTarget (effPrec, best) then
                            trimToPrec (effPrec, best)
                          else if Int.>= (w, maxWork) then
                            best
                          else if not (ComplexBall.isFinite raw) andalso
                                  Int.>= (indetStreak, 3) andalso
                                  Int.>= (w, indetGiveUp) then
                            best
                          else
                            let
                              val nextStreak = if ComplexBall.isFinite raw then 0 else Int.+ (indetStreak, 1)
                              val nextW =
                                if Int.> (w, Int.quot (maxWork, 2)) then maxWork
                                else Int.* (w, 2)
                            in
                              loop (nextW, nextStreak)
                            end
                        end
                    in
                      loop (startW, 0)
                    end
              end
            val res = (run ()) handle e => (evalDepth := savedDepth; raise e)
            val () = evalDepth := savedDepth
          in
            res
          end
    end

  fun approxBall (prec : int) (z : t) : ComplexBall.t =
    let
      val () = checkPrec prec
    in
      case z of
        ExactGaussRat (qr, qi) => ComplexBall.fromRationalPair prec (qr, qi)
      | _ =>
          let
            val initCap = Int.min (BigFloat.maxPrecBits, Int.max (initEvalPrec, Int.+ (prec, 32)))
            val maxCap = Int.min (BigFloat.maxPrecBits, Int.max (16384, Int.* (prec, 16)))
            val indetCap = Int.min (maxCap, Int.max (1024, Int.* (prec, 4)))
            fun loop cap =
              let
                val zb = evalNode (SOME cap) prec z
              in
                if meetsTarget (prec, zb) then zb
                else if Int.>= (cap, maxCap) then zb
                else if not (ComplexBall.isFinite zb) andalso Int.>= (cap, indetCap) then zb
                else
                  let
                    val nextCap = if Int.> (cap, Int.quot (maxCap, 2)) then maxCap else Int.* (cap, 2)
                  in
                    loop nextCap
                  end
              end
          in
            loop initCap
          end
    end

  (* ---- Lazy DAG helpers ---- *)

  fun childPrec (bOpt : int option, w : int) : int =
    case bOpt of
      SOME cap => Int.min (cap, Int.+ (w, 2))
    | NONE => Int.min (BigFloat.maxPrecBits, Int.+ (w, 2))

  fun mkLeaf (f : int -> ComplexBall.t) : t =
    LazyComplex {
      cache = ref NONE,
      eval = fn _ => fn w => f w,
      depth = 1
    }

  fun mkUnary (opB : int -> ComplexBall.t -> ComplexBall.t) (z : t) : t =
    let
      val d = checkDepth (Int.+ (depthOf z, 1))
    in
      LazyComplex {
        cache = ref NONE,
        eval = fn bOpt => fn w =>
          let val wp = childPrec (bOpt, w)
          in opB w (evalNode bOpt wp z) end,
        depth = d
      }
    end

  fun mkBinary (opB : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t) (z : t, w : t) : t =
    let
      val d = checkDepth (Int.+ (Int.max (depthOf z, depthOf w), 1))
    in
      LazyComplex {
        cache = ref NONE,
        eval = fn bOpt => fn prec =>
          let val wp = childPrec (bOpt, prec)
          in opB prec (evalNode bOpt wp z, evalNode bOpt wp w) end,
        depth = d
      }
    end

  fun mkTernary (opB : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t)
                (a : t, b : t, c : t) : t =
    let
      val d = checkDepth (Int.+ (Int.max (depthOf a, Int.max (depthOf b, depthOf c)), 1))
    in
      LazyComplex {
        cache = ref NONE,
        eval = fn bOpt => fn prec =>
          let val wp = childPrec (bOpt, prec)
          in opB prec (evalNode bOpt wp a, evalNode bOpt wp b, evalNode bOpt wp c) end,
        depth = d
      }
    end

  fun mkQuaternary (opB : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t)
                   (a : t, b : t, c : t, dArg : t) : t =
    let
      val d = checkDepth (Int.+ (Int.max (Int.max (depthOf a, depthOf b), Int.max (depthOf c, depthOf dArg)), 1))
    in
      LazyComplex {
        cache = ref NONE,
        eval = fn bOpt => fn prec =>
          let val wp = childPrec (bOpt, prec)
          in opB prec (evalNode bOpt wp a, evalNode bOpt wp b, evalNode bOpt wp c, evalNode bOpt wp dArg) end,
        depth = d
      }
    end

  (* ---- Constants, constructors and CAS lifting ---- *)

  val zero : t = ExactGaussRat (Rational.zero, Rational.zero)
  val one : t = ExactGaussRat (Rational.one, Rational.zero)
  val i : t = ExactGaussRat (Rational.zero, Rational.one)

  fun rect (reX : RealInf.t, imX : RealInf.t) : t =
    case (RealInf.toRationalExact reX, RealInf.toRationalExact imX) of
      (SOME qr, SOME qi) => ExactGaussRat (qr, qi)
    | _ => LazyRect {rePart = reX, imPart = imX, cache = ref NONE, depth = 1}

  fun polar (r : RealInf.t, theta : RealInf.t) : t =
    LazyComplex {
      cache = ref NONE,
      eval = fn bOpt => fn w =>
        let
          val wp = childPrec (bOpt, w)
          val wUse = case bOpt of SOME cap => Int.min (cap, wp) | NONE => wp
        in
          ComplexElem.polar w (RealInf.approxBall wUse r, RealInf.approxBall wUse theta)
        end,
      depth = 1
    }

  fun fromRealInf (x : RealInf.t) : t =
    case RealInf.toRationalExact x of
      SOME q => ExactGaussRat (q, Rational.zero)
    | NONE => LazyRect {rePart = x, imPart = RealInf.zero, cache = ref NONE, depth = 1}

  fun fromInt (n : int) : t = ExactGaussRat (Rational.fromInt n, Rational.zero)
  fun fromIntInf (n : IntInf.int) : t = ExactGaussRat (Rational.fromIntInf n, Rational.zero)
  fun fromRational (q : Rational.t) : t = ExactGaussRat (q, Rational.zero)
  fun fromRationalPair (qr : Rational.t, qi : Rational.t) : t = ExactGaussRat (qr, qi)

  fun trimStr (s : string) : string =
    let
      val n = String.size s
      fun skipL i = if Int.< (i, n) andalso Char.isSpace (String.sub (s, i)) then skipL (Int.+ (i, 1)) else i
      fun skipR i = if Int.> (i, 0) andalso Char.isSpace (String.sub (s, Int.- (i, 1))) then skipR (Int.- (i, 1)) else i
      val lo = skipL 0
      val hi = skipR n
    in
      if Int.>= (lo, hi) then "" else String.substring (s, lo, Int.- (hi, lo))
    end

  fun parseImagTerm (raw : string) : Rational.t option =
    let
      val s = trimStr raw
      val n = String.size s
    in
      if n = 0 orelse String.sub (s, Int.- (n, 1)) <> #"i" then NONE
      else
        let
          val body0 = trimStr (String.substring (s, 0, Int.- (n, 1)))
          val bn = String.size body0
          val body =
            if Int.> (bn, 0) andalso String.sub (body0, Int.- (bn, 1)) = #"*" then
              trimStr (String.substring (body0, 0, Int.- (bn, 1)))
            else body0
        in
          if body = "" orelse body = "+" then SOME Rational.one
          else if body = "-" orelse body = "~" then SOME (Rational.fromInt ~1)
          else
            case RealInf.fromString body of
              SOME r => RealInf.toRationalExact r
            | NONE => NONE
        end
    end

  fun findSplitOp (s : string) : (int * bool) option =
    let
      val n = String.size s
      fun scan (idx, prevNonSpace, lastMatch) =
        if Int.>= (idx, n) then lastMatch
        else
          let
            val c = String.sub (s, idx)
            val nextPrev = if Char.isSpace c then prevNonSpace else c
          in
            if Int.> (idx, 0) andalso (c = #"+" orelse c = #"-") then
              let
                val prev = String.sub (s, Int.- (idx, 1))
                val skip = prev = #"e" orelse prev = #"E" orelse
                           prevNonSpace = #"/" orelse prevNonSpace = #"+" orelse
                           prevNonSpace = #"-" orelse prevNonSpace = #"\000"
              in
                if skip then scan (Int.+ (idx, 1), nextPrev, lastMatch)
                else scan (Int.+ (idx, 1), nextPrev, SOME (idx, c = #"-"))
              end
            else
              scan (Int.+ (idx, 1), nextPrev, lastMatch)
          end
    in
      scan (0, #"\000", NONE)
    end

  fun fromString (raw : string) : t option =
    let
      val s = trimStr raw
      val n = String.size s
    in
      if n = 0 orelse Int.> (n, 200000) then NONE
      else
        case findSplitOp s of
          SOME (opIdx, isNeg) =>
            let
              val lhs = trimStr (String.substring (s, 0, opIdx))
              val rhs = trimStr (String.substring (s, Int.+ (opIdx, 1), Int.- (n, Int.+ (opIdx, 1))))
            in
              if lhs = "" then
                (case parseImagTerm s of
                   SOME qi => SOME (ExactGaussRat (Rational.zero, qi))
                 | NONE =>
                     (case RealInf.fromString s of
                        SOME r => Option.map (fn q => ExactGaussRat (q, Rational.zero)) (RealInf.toRationalExact r)
                      | NONE => NONE))
              else
                case (RealInf.fromString lhs, parseImagTerm rhs) of
                  (SOME r, SOME qi) =>
                    (case RealInf.toRationalExact r of
                       SOME qr => SOME (ExactGaussRat (qr, if isNeg then Rational.~ qi else qi))
                     | NONE => NONE)
                | _ => NONE
            end
        | NONE =>
            (case parseImagTerm s of
               SOME qi => SOME (ExactGaussRat (Rational.zero, qi))
             | NONE =>
                 (case RealInf.fromString s of
                    SOME r => Option.map (fn q => ExactGaussRat (q, Rational.zero)) (RealInf.toRationalExact r)
                  | NONE => NONE))
    end

  fun fromBallOracle (f : int -> ComplexBall.t) : t = mkLeaf f
  fun fromAdaptive (f : int -> ComplexBall.t) : t = mkLeaf f

  fun fromPolyRoot (coeffs : Rational.t list, box : ComplexBall.t) : t =
    if List.null coeffs orelse not (ComplexBall.isFinite box) then
      mkLeaf (fn _ => ComplexBall.indeterminate)
    else
      let
        val cache : (int * ComplexBall.t) option ref = ref NONE
        fun eval _ (w : int) : ComplexBall.t =
          let
            val wp = Int.min (BigFloat.maxPrecBits, Int.+ (w, 32))
            val tol = Int.min (wp, Int.+ (w, 16))
            val opts = {tolBits = tol, maxIters = 128}
            val (startBox, usedCached) =
              case !cache of
                SOME (_, prevB) =>
                  if ComplexBall.isFinite prevB andalso ComplexBall.contains (box, prevB) then (prevB, true)
                  else (box, false)
              | NONE => (box, false)
            fun runBox bx =
              case BallCalc.refinePolyRootComplex wp opts (coeffs, bx) of
                BallCalc.UniqueRoot b => b
              | BallCalc.Uncertified b => b
              | BallCalc.NoRoot => ComplexBall.indeterminate
            val res = runBox startBox
          in
            if ComplexBall.isFinite res then res
            else if not usedCached then res
            else runBox box
          end
      in
        LazyComplex {cache = cache, eval = eval, depth = 1}
      end

  fun fromIntegral (f : int -> ComplexBall.t -> ComplexBall.t, a : t, b : t) : t =
    let
      val d = checkDepth (Int.+ (Int.max (depthOf a, depthOf b), 1))
    in
      LazyComplex {
        cache = ref NONE,
        eval = fn bOpt => fn w =>
          let
            val endWp =
              case bOpt of
                SOME cap => Int.min (cap, Int.+ (w, 16))
              | NONE => Int.min (BigFloat.maxPrecBits, Int.+ (w, 16))
            val aB = evalNode bOpt endWp a
            val bB = evalNode bOpt endWp b
            val opts = {
              relTolBits = w,
              absTolBits = w,
              maxEvals = 16384,
              maxDepth = 16
            }
          in
            BallCalc.integrateComplex w opts (f, aB, bB)
          end,
        depth = d
      }
    end

  (* ---- Projections, exact fast-path and certified separation ---- *)

  fun re (z : t) : RealInf.t =
    case z of
      ExactGaussRat (qr, _) => RealInf.fromRational qr
    | LazyRect {rePart, ...} => rePart
    | LazyComplex _ => RealInf.fromAdaptive (fn wp => ComplexBall.re (approxBall wp z))

  fun im (z : t) : RealInf.t =
    case z of
      ExactGaussRat (_, qi) => RealInf.fromRational qi
    | LazyRect {imPart, ...} => imPart
    | LazyComplex _ => RealInf.fromAdaptive (fn wp => ComplexBall.im (approxBall wp z))

  fun conj (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) => ExactGaussRat (qr, Rational.~ qi)
    | LazyRect {rePart, imPart, depth, ...} =>
        LazyRect {rePart = rePart, imPart = RealInf.~ imPart, cache = ref NONE, depth = depth}
    | LazyComplex _ => mkUnary (fn _ => ComplexBall.conj) z

  fun absSq (z : t) : RealInf.t =
    case z of
      ExactGaussRat (qr, qi) =>
        RealInf.fromRational (Rational.+ (Rational.* (qr, qr), Rational.* (qi, qi)))
    | LazyRect {rePart, imPart, ...} =>
        RealInf.+ (RealInf.sqr rePart, RealInf.sqr imPart)
    | LazyComplex _ => RealInf.fromAdaptive (fn wp => ComplexBall.absSq wp (approxBall wp z))

  fun abs (z : t) : RealInf.t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qi then RealInf.fromRational (Rational.abs qr)
        else if Rational.isZero qr then RealInf.fromRational (Rational.abs qi)
        else RealInf.sqrt (absSq z)
    | LazyRect {rePart, imPart, ...} => RealInf.hypot (rePart, imPart)
    | LazyComplex _ => RealInf.fromAdaptive (fn wp => ComplexBall.abs wp (approxBall wp z))

  fun arg (z : t) : RealInf.t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qi then
          if Rational.sign qr > 0 then RealInf.zero
          else if Rational.sign qr < 0 then RealInf.pi
          else RealInf.fromBallOracle (fn _ => RealBall.indeterminate)
        else if Rational.isZero qr then
          if Rational.sign qi > 0 then RealInf.halfPi
          else RealInf.~ RealInf.halfPi
        else RealInf.fromAdaptive (fn wp => ComplexBall.arg wp (approxBall wp z))
    | _ => RealInf.fromAdaptive (fn wp => ComplexBall.arg wp (approxBall wp z))

  fun isExactGaussianRat (ExactGaussRat _) : bool = true
    | isExactGaussianRat _ = false

  fun toGaussianRatExact (ExactGaussRat pair) : (Rational.t * Rational.t) option = SOME pair
    | toGaussianRatExact _ = NONE

  fun decideZero {maxBits : int} (z : t) : bool option =
    let
      val () = checkBudget maxBits
    in
      case z of
        ExactGaussRat (qr, qi) => SOME (Rational.isZero qr andalso Rational.isZero qi)
      | LazyRect {rePart, imPart, ...} =>
          (case (RealInf.decideSign {maxBits = maxBits} rePart,
                 RealInf.decideSign {maxBits = maxBits} imPart) of
             (SOME 0, SOME 0) => SOME true
           | (SOME 0, NONE) => NONE
           | (NONE, SOME 0) => NONE
           | (NONE, NONE) => NONE
           | _ => SOME false)
      | LazyComplex _ =>
          let
            fun loop p =
              let
                val zb = evalNode (SOME maxBits) p z
              in
                if ComplexBall.isZero zb then SOME true
                else if ComplexBall.isFinite zb andalso not (ComplexBall.containsZero zb) then SOME false
                else if Int.>= (p, maxBits) then NONE
                else
                  let
                    val nextP = if Int.> (p, Int.quot (maxBits, 2)) then maxBits else Int.* (p, 2)
                  in
                    loop nextP
                  end
              end
          in
            loop (Int.min (maxBits, 64))
          end
    end

  (* ---- Arithmetic ---- *)

  fun add (z : t, w : t) : t =
    case (z, w) of
      (ExactGaussRat (r1, i1), ExactGaussRat (r2, i2)) =>
        ExactGaussRat (Rational.+ (r1, r2), Rational.+ (i1, i2))
    | _ => mkBinary ComplexBall.add (z, w)

  fun sub (z : t, w : t) : t =
    case (z, w) of
      (ExactGaussRat (r1, i1), ExactGaussRat (r2, i2)) =>
        ExactGaussRat (Rational.- (r1, r2), Rational.- (i1, i2))
    | _ => mkBinary ComplexBall.sub (z, w)

  fun mul (z : t, w : t) : t =
    case (z, w) of
      (ExactGaussRat (a, b), ExactGaussRat (c, d)) =>
        ExactGaussRat (Rational.- (Rational.* (a, c), Rational.* (b, d)),
                       Rational.+ (Rational.* (a, d), Rational.* (b, c)))
    | _ => mkBinary ComplexBall.mul (z, w)

  fun divide (z : t, w : t) : t =
    case (z, w) of
      (_, ExactGaussRat (c, d)) =>
        if Rational.isZero c andalso Rational.isZero d then
          MathError.raiseError (MathError.DivByZero, "ComplexInf./", "division by zero")
        else
          (case z of
             ExactGaussRat (a, b) =>
               let
                 val den = Rational.+ (Rational.* (c, c), Rational.* (d, d))
               in
                 ExactGaussRat (Rational./ (Rational.+ (Rational.* (a, c), Rational.* (b, d)), den),
                                Rational./ (Rational.- (Rational.* (b, c), Rational.* (a, d)), den))
               end
           | _ => mkBinary ComplexBall.divide (z, w))
    | _ => mkBinary ComplexBall.divide (z, w)

  fun neg (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) => ExactGaussRat (Rational.~ qr, Rational.~ qi)
    | LazyRect {rePart, imPart, depth, ...} =>
        LazyRect {rePart = RealInf.~ rePart, imPart = RealInf.~ imPart, cache = ref NONE, depth = depth}
    | LazyComplex _ => mkUnary (fn _ => ComplexBall.neg) z

  fun inv (z : t) : t =
    case z of
      ExactGaussRat (a, b) =>
        if Rational.isZero a andalso Rational.isZero b then
          MathError.raiseError (MathError.DivByZero, "ComplexInf.inv", "division by zero")
        else
          let val den = Rational.+ (Rational.* (a, a), Rational.* (b, b))
          in ExactGaussRat (Rational./ (a, den), Rational./ (Rational.~ b, den)) end
    | _ => mkUnary ComplexBall.inv z

  fun sqr (z : t) : t =
    case z of
      ExactGaussRat (a, b) =>
        ExactGaussRat (Rational.- (Rational.* (a, a), Rational.* (b, b)),
                       Rational.* (Rational.fromInt 2, Rational.* (a, b)))
    | _ => mkUnary ComplexBall.sqr z

  fun scale (s : RealInf.t, z : t) : t =
    case (RealInf.toRationalExact s, z) of
      (SOME qs, ExactGaussRat (qr, qi)) =>
        ExactGaussRat (Rational.* (qs, qr), Rational.* (qs, qi))
    | (_, LazyRect {rePart, imPart, ...}) =>
        rect (RealInf.* (s, rePart), RealInf.* (s, imPart))
    | _ =>
        let
          val d = checkDepth (Int.+ (depthOf z, 1))
        in
          LazyComplex {
            cache = ref NONE,
            eval = fn bOpt => fn w =>
              let
                val wp = childPrec (bOpt, w)
                val sUse = case bOpt of SOME cap => Int.min (cap, wp) | NONE => wp
              in
                ComplexBall.scale w (RealInf.approxBall sUse s, evalNode bOpt wp z)
              end,
            depth = d
          }
        end

  fun powInt (z : t, n : IntInf.int) : t =
    if IntInf.compare (n, z0) = EQUAL then one
    else
      case z of
        ExactGaussRat (qr, qi) =>
          if Rational.isZero qr andalso Rational.isZero qi then
            if IntInf.compare (n, z0) = LESS then
              MathError.raiseError (MathError.DivByZero, "ComplexInf.powInt", "zero raised to negative power")
            else zero
          else if qr = Rational.one andalso Rational.isZero qi then one
          else if IntInf.compare (IntInf.abs n, IntInf.fromInt maxRatPowExp) <> GREATER andalso
                  IntInf.compare (IntInf.* (IntInf.abs n, IntInf.fromInt (gaussBits (qr, qi))),
                                  IntInf.fromInt maxRatExactBits) <> GREATER then
            let
              val pos = IntInf.compare (n, z0) = GREATER
              val base = if pos then z else inv z
              val absN = IntInf.toInt (IntInf.abs n)
              fun powLoop (b, k, acc) =
                if k = 0 then acc
                else
                  let
                    val acc' = if Int.rem (k, 2) = 1 then mul (acc, b) else acc
                    val k' = Int.quot (k, 2)
                  in
                    if k' = 0 then acc' else powLoop (sqr b, k', acc')
                  end
            in
              powLoop (base, absN, one)
            end
          else
            mkUnary (fn wp => fn b => ComplexBall.powInt wp (b, n)) z
      | _ => mkUnary (fn wp => fn b => ComplexBall.powInt wp (b, n)) z

  fun apartAt {maxBits : int} (z : t, w : t) : bool =
    case decideZero {maxBits = maxBits} (sub (z, w)) of
      SOME false => true
    | _ => false

  (* ---- Always-terminating formatting ---- *)

  fun snapNearZero (b : RealBall.t) : RealBall.t =
    if not (RealBall.isFinite b) orelse RealBall.isExact b then b
    else if not (RealBall.containsZero b) then b
    else
      let
        val m = RealBall.mid b
        val r = RealBall.rad b
        val mMag = BigFloat.magUpper m
      in
        if Mag.compare (mMag, r) = LESS then
          RealBall.fromMidRad (BigFloat.zero, Mag.add (mMag, r))
        else b
      end

  datatype comp_fmt =
      CompCert of string * bool (* string, isNegative *)
    | CompBall of RealBall.t

  fun formatUnsignedFixed (k : IntInf.int, isNeg : bool, digits : int) : string =
    if IntInf.compare (k, z0) = EQUAL then
      if digits = 0 then "0"
      else "0." ^ String.implode (List.tabulate (digits, fn _ => #"0"))
    else
      let
        val signStr = if isNeg then "-" else ""
      in
        if digits = 0 then
          signStr ^ IntInf.toString k
        else
          let
            val p10 = IntInf.pow (z10, digits)
            val (intPart, fracPart) = IntInf.quotRem (k, p10)
            val fracRaw = IntInf.toString fracPart
            val padLen = Int.- (digits, String.size fracRaw)
            val fracStr =
              if Int.> (padLen, 0) then
                String.implode (List.tabulate (padLen, fn _ => #"0")) ^ fracRaw
              else fracRaw
          in
            signStr ^ IntInf.toString intPart ^ "." ^ fracStr
          end
      end

  fun tryBallFixed (digits : int, b : RealBall.t) : comp_fmt =
    if not (RealBall.isFinite b) then CompBall b
    else
      let
        val topOpt =
          case BigFloat.toManExp (RealBall.mid b) of
            NONE => SOME 0
          | SOME {man, exp} =>
              let val topI = IntInf.+ (exp, IntInf.fromInt (IntInf.log2 (IntInf.abs man)))
              in
                if IntInf.compare (topI, IntInf.fromInt 1000000) = GREATER then NONE
                else if IntInf.compare (topI, z0) = LESS then SOME 0
                else SOME (IntInf.toInt topI)
              end
      in
        case topOpt of
          NONE => CompBall (snapNearZero b)
        | SOME top =>
            let
              val pow10 = IntInf.pow (z10, digits)
              val wp = Int.min (BigFloat.maxPrecBits,
                         Int.max (Int.+ (BigFloat.bitLength (RealBall.mid b), 64),
                                  Int.+ (top, Int.+ (Int.quot (Int.* (digits, 333), 100), 64))))
              val roundRes =
                let val yBall = RealBall.mul wp (b, RealBall.fromIntInf pow10)
                in SOME (RealBall.roundInt yBall) end
                handle MathError.Error {kind = MathError.Budget, ...} => NONE
                     | MathError.Error {kind = MathError.Precision, ...} => NONE
            in
              case roundRes of
                NONE => CompBall (snapNearZero b)
              | SOME (SOME k) =>
                  let val isNeg = IntInf.sign k < 0
                  in CompCert (formatUnsignedFixed (IntInf.abs k, isNeg, digits),
                               isNeg andalso IntInf.compare (k, z0) <> EQUAL) end
              | SOME NONE => CompBall (snapNearZero b)
            end
      end

  fun tryBallSci (sigDigits : int, b : RealBall.t) : comp_fmt =
    if not (RealBall.isFinite b) orelse not (RealBall.isNonzero b) then
      CompBall (snapNearZero b)
    else
      let
        val wp = Int.min (BigFloat.maxPrecBits,
                   Int.max (Int.+ (Int.quot (Int.* (sigDigits, 333), 100), 64),
                            Int.+ (BigFloat.bitLength (RealBall.mid b), 64)))
        val res =
          let
            val lo = RealBall.lower wp b
            val hi = RealBall.upper wp b
          in
            if BigFloat.isFinite lo andalso BigFloat.isFinite hi andalso
               Int.compare (BigFloat.sign lo, BigFloat.sign hi) = EQUAL andalso
               BigFloat.sign lo <> 0 then
              let
                val sLo = BigFloat.toDecimalString (sigDigits, BigFloat.ToNearestEven, lo)
                val sHi = BigFloat.toDecimalString (sigDigits, BigFloat.ToNearestEven, hi)
              in
                if sLo = sHi then CompCert (sLo, BigFloat.sign lo < 0)
                else CompBall (snapNearZero b)
              end
            else CompBall (snapNearZero b)
          end
          handle MathError.Error {kind = MathError.Budget, ...} => CompBall (snapNearZero b)
               | MathError.Error {kind = MathError.Precision, ...} => CompBall (snapNearZero b)
      in
        res
      end

  fun stripLeadMinus (s : string) : string =
    if Int.> (String.size s, 0) andalso String.sub (s, 0) = #"-" then
      String.substring (s, 1, Int.- (String.size s, 1))
    else s

  fun startsMinus (s : string) : bool =
    Int.> (String.size s, 0) andalso String.sub (s, 0) = #"-"

  fun formatAsciiCompPair (sigD : int, rZero : bool, iZero : bool, rFmt : comp_fmt, iFmt : comp_fmt) : string =
    let
      fun asAsciiStr (CompCert (s, _)) = s
        | asAsciiStr (CompBall b) = RealBall.toBallString (sigD, b)
    in
      if iZero then asAsciiStr rFmt
      else if rZero then asAsciiStr iFmt ^ "i"
      else
        let
          val rs = asAsciiStr rFmt
        in
          case iFmt of
            CompCert (ims, true) => rs ^ " - " ^ stripLeadMinus ims ^ "i"
          | _ => rs ^ " + " ^ asAsciiStr iFmt ^ "i"
        end
    end

  fun addMidDecError (m : BigFloat.t, mStr : string, r : Mag.t) : Mag.t =
    if not (BigFloat.isFinite m) orelse Mag.isInf r then r
    else
      let
        val strBits = Int.quot (Int.* (String.size mStr, 34), 10)
        val wp = Int.min (BigFloat.maxPrecBits,
                   Int.max (64, Int.max (Int.+ (BigFloat.bitLength m, 64), Int.+ (strBits, 64))))
      in
        case (BigFloat.fromString (wp, BigFloat.ToNegInf, mStr),
              BigFloat.fromString (wp, BigFloat.ToPosInf, mStr)) of
          (SOME lo, SOME hi) =>
            if BigFloat.isFinite lo andalso BigFloat.isFinite hi then
              let
                val d1 = BigFloat.magUpper (BigFloat.sub (64, BigFloat.AwayFromZero, m, lo))
                val d2 = BigFloat.magUpper (BigFloat.sub (64, BigFloat.AwayFromZero, hi, m))
              in
                Mag.add (r, Mag.max (d1, d2))
              end
            else Mag.posInf
        | _ => Mag.posInf
      end

  fun formatReplBallStr (digits : int, b : RealBall.t, ascii : bool) : string =
    let
      val pm = if ascii then " +/- " else " \194\177 "
    in
      if not (RealBall.isFinite b) andalso BigFloat.isNan (RealBall.mid b) then
        "NaN" ^ pm ^ "inf"
      else
        let
          val m = RealBall.mid b
          val mStr = BigFloat.toDecimalString (digits, BigFloat.ToNearestEven, m)
          val totalRad = addMidDecError (m, mStr, RealBall.rad b)
        in
          mStr ^ pm ^ Mag.toString totalRad
        end
    end

  fun formatReplCompPair (digits : int, ascii : bool, rZero : bool, iZero : bool,
                          rFmt : comp_fmt, iFmt : comp_fmt) : string =
    let
      fun wrapBall (CompCert (s, _)) = s
        | wrapBall (CompBall b) = "(" ^ formatReplBallStr (digits, b, ascii) ^ ")"
      fun standalone (CompCert (s, _)) = s
        | standalone (CompBall b) = formatReplBallStr (digits, b, ascii)
    in
      if iZero then standalone rFmt
      else if rZero then wrapBall iFmt ^ "i"
      else
        let
          val rs = wrapBall rFmt
        in
          case iFmt of
            CompCert (ims, true) => rs ^ " - " ^ stripLeadMinus ims ^ "i"
          | _ => rs ^ " + " ^ wrapBall iFmt ^ "i"
        end
    end

  fun prettyBallComponent (digits : int, b : RealBall.t, ascii : bool) : Compiler.pretty =
    if not (RealBall.isFinite b) andalso BigFloat.isNan (RealBall.mid b) then
      let
        val tailDoc =
          if ascii then
            Compiler.PrettyBlock
              (0, false, [Compiler.ContextProperty ("role", "faint")],
               [Compiler.PrettyString " +/- inf"])
          else
            Compiler.PrettyBlock
              (0, false, [Compiler.ContextProperty ("role", "faint")],
               [Compiler.PrettyString " ",
                Compiler.PrettyStringWithWidth ("\194\177", 1),
                Compiler.PrettyString " inf"])
      in
        Compiler.PrettyBlock (0, false, [], [Compiler.PrettyString "NaN", tailDoc])
      end
    else
      let
        val m = RealBall.mid b
        val mStr = BigFloat.toDecimalString (digits, BigFloat.ToNearestEven, m)
        val totalRad = addMidDecError (m, mStr, RealBall.rad b)
        val midDoc = Compiler.PrettyString mStr
        val tailDoc =
          if ascii then
            Compiler.PrettyBlock
              (0, false, [Compiler.ContextProperty ("role", "faint")],
               [Compiler.PrettyString (" +/- " ^ Mag.toString totalRad)])
          else
            Compiler.PrettyBlock
              (0, false, [Compiler.ContextProperty ("role", "faint")],
               [Compiler.PrettyString " ",
                Compiler.PrettyStringWithWidth ("\194\177", 1),
                Compiler.PrettyString (" " ^ Mag.toString totalRad)])
      in
        Compiler.PrettyBlock (0, false, [], [midDoc, tailDoc])
      end

  fun prettyCompPair (digits : int, ascii : bool, rZero : bool, iZero : bool,
                      rFmt : comp_fmt, iFmt : comp_fmt) : Compiler.pretty =
    let
      val iTok =
        Compiler.PrettyBlock
          (0, false, [Compiler.ContextProperty ("role", "syn.imaginary")],
           [Compiler.PrettyString "i"])
      fun compDoc wrap (CompCert (s, _)) = Compiler.PrettyString s
        | compDoc wrap (CompBall b) =
            let val inner = prettyBallComponent (digits, b, ascii)
            in
              if wrap then Compiler.PrettyBlock (0, false, [], [Compiler.PrettyString "(", inner, Compiler.PrettyString ")"])
              else inner
            end
      val items =
        if iZero then [compDoc false rFmt]
        else if rZero then [compDoc true iFmt, iTok]
        else
          case iFmt of
            CompCert (ims, true) =>
              [compDoc true rFmt, Compiler.PrettyString (" - " ^ stripLeadMinus ims), iTok]
          | _ =>
              [compDoc true rFmt, Compiler.PrettyString " + ", compDoc true iFmt, iTok]
    in
      Compiler.PrettyBlock
        (0, false, [Compiler.ContextProperty ("role", "syn.number")], items)
    end

  fun resolveLazyComplexPair (initP : int, maxBits : int, tryComp : RealBall.t -> comp_fmt, z : t)
      : bool * bool * comp_fmt * comp_fmt =
    let
      fun isCert (CompCert _) = true
        | isCert (CompBall _) = false
      fun loop p =
        let
          val zb = evalNode (SOME maxBits) p z
          val rb = ComplexBall.re zb
          val ib = ComplexBall.im zb
          val rZero = RealBall.isExact rb andalso RealBall.isZero rb
          val iZero = RealBall.isExact ib andalso RealBall.isZero ib
          val rFmt = if rZero then CompCert ("0", false) else tryComp rb
          val iFmt = if iZero then CompCert ("0", false) else tryComp ib
        in
          if (rZero orelse isCert rFmt) andalso (iZero orelse isCert iFmt) then
            (rZero, iZero, rFmt, iFmt)
          else if Int.>= (p, maxBits) then
            (rZero, iZero, rFmt, iFmt)
          else
            let
              val nextP = if Int.> (p, Int.quot (maxBits, 2)) then maxBits else Int.* (p, 2)
            in
              loop nextP
            end
        end
    in
      loop (Int.min (maxBits, initP))
    end

  fun isBallBrackets (s : string) : bool =
    Int.> (String.size s, 0) andalso String.sub (s, 0) = #"["

  fun formatRectAscii (reStr : string, imStr : string, reZero : bool, imZero : bool) : string =
    if imZero then reStr
    else if reZero then imStr ^ "i"
    else if not (isBallBrackets imStr) andalso startsMinus imStr then
      reStr ^ " - " ^ stripLeadMinus imStr ^ "i"
    else
      reStr ^ " + " ^ imStr ^ "i"

  fun toDecimalFixed {digits : int, maxBits : int} (z : t) : string =
    let
      val () = checkDigits (0, digits)
      val () = checkBudget maxBits
      val sigD = Int.max (1, Int.min (maxFmtDigits, digits))
    in
      case z of
        ExactGaussRat (qr, qi) =>
          let
            val rStr = RealInf.toDecimalFixed {digits = digits, maxBits = maxBits} (RealInf.fromRational qr)
            val iStr = RealInf.toDecimalFixed {digits = digits, maxBits = maxBits} (RealInf.fromRational qi)
          in
            formatRectAscii (rStr, iStr, Rational.isZero qr, Rational.isZero qi)
          end
      | LazyRect {rePart, imPart, ...} =>
          let
            val rZero = RealInf.toRationalExact rePart = SOME Rational.zero
            val iZero = RealInf.toRationalExact imPart = SOME Rational.zero
            val rStr = if rZero then "0" else RealInf.toDecimalFixed {digits = digits, maxBits = maxBits} rePart
            val iStr = if iZero then "0" else RealInf.toDecimalFixed {digits = digits, maxBits = maxBits} imPart
          in
            formatRectAscii (rStr, iStr, rZero, iZero)
          end
      | LazyComplex _ =>
          let
            val initP = Int.max (64, Int.+ (Int.quot (Int.* (digits, 333), 100), 48))
            val (rZ, iZ, rF, iF) = resolveLazyComplexPair (initP, maxBits, fn b => tryBallFixed (digits, b), z)
          in
            formatAsciiCompPair (sigD, rZ, iZ, rF, iF)
          end
    end

  fun toDecimalSci {sigDigits : int, maxBits : int} (z : t) : string =
    let
      val () = checkDigits (1, sigDigits)
      val () = checkBudget maxBits
    in
      case z of
        ExactGaussRat (qr, qi) =>
          let
            val rStr = RealInf.toDecimalSci {sigDigits = sigDigits, maxBits = maxBits} (RealInf.fromRational qr)
            val iStr = RealInf.toDecimalSci {sigDigits = sigDigits, maxBits = maxBits} (RealInf.fromRational qi)
          in
            formatRectAscii (rStr, iStr, Rational.isZero qr, Rational.isZero qi)
          end
      | LazyRect {rePart, imPart, ...} =>
          let
            val rZero = RealInf.toRationalExact rePart = SOME Rational.zero
            val iZero = RealInf.toRationalExact imPart = SOME Rational.zero
            val rStr = if rZero then "0" else RealInf.toDecimalSci {sigDigits = sigDigits, maxBits = maxBits} rePart
            val iStr = if iZero then "0" else RealInf.toDecimalSci {sigDigits = sigDigits, maxBits = maxBits} imPart
          in
            formatRectAscii (rStr, iStr, rZero, iZero)
          end
      | LazyComplex _ =>
          let
            val initP = Int.max (64, Int.+ (Int.quot (Int.* (sigDigits, 333), 100), 48))
            val (rZ, iZ, rF, iF) = resolveLazyComplexPair (initP, maxBits, fn b => tryBallSci (sigDigits, b), z)
          in
            formatAsciiCompPair (sigDigits, rZ, iZ, rF, iF)
          end
    end

  fun toBallString {prec : int, digits : int} (z : t) : string =
    let
      val () = checkPrec prec
      val () = checkDigits (1, digits)
      val zb = approxBall prec z
      val rb = snapNearZero (ComplexBall.re zb)
      val ib = snapNearZero (ComplexBall.im zb)
    in
      RealBall.toBallString (digits, rb) ^ " + " ^ RealBall.toBallString (digits, ib) ^ "i"
    end

  fun toStringAt (digits : int, z : t) : string =
    let
      val () = checkDigits (1, digits)
      val budget = Int.min (BigFloat.maxPrecBits, Int.max (1024, Int.+ (Int.* (digits, 4), 128)))
    in
      toDecimalSci {sigDigits = digits, maxBits = budget} z
    end

  fun hasPlusMinusStr (s : string) : bool =
    let
      val n = String.size s
      fun find (pat, idx) =
        let val plen = String.size pat
        in
          if Int.> (Int.+ (idx, plen), n) then false
          else if String.substring (s, idx, plen) = pat then true
          else find (pat, Int.+ (idx, 1))
        end
    in
      find ("+/-", 0) orelse find ("\194\177", 0)
    end

  fun hasPlusMinusPretty (p : Compiler.pretty) : bool =
    case p of
      Compiler.PrettyString s => hasPlusMinusStr s
    | Compiler.PrettyStringWithWidth (s, _) => hasPlusMinusStr s
    | Compiler.PrettyBlock (_, _, _, items) => List.exists hasPlusMinusPretty items
    | _ => false

  fun prettyStrStartsMinus (p : Compiler.pretty) : bool =
    case p of
      Compiler.PrettyString s => startsMinus s
    | Compiler.PrettyStringWithWidth (s, _) => startsMinus s
    | Compiler.PrettyBlock (_, _, _, items) =>
        (case items of
           [] => false
         | x :: _ => prettyStrStartsMinus x)
    | _ => false

  fun stripPrettyRole (p : Compiler.pretty) : Compiler.pretty =
    case p of
      Compiler.PrettyBlock (ind, con, _, items) =>
        Compiler.PrettyBlock (ind, con, [], items)
    | _ => p

  fun toReplString (z : t) : string =
    let
      val digits = clampInt (1, maxFmtDigits, !RealInf.replDigits)
      val maxBits = clampInt (64, BigFloat.maxPrecBits, !RealInf.replMaxBits)
      val ascii = !RealInf.replAscii
      val style = !RealInf.replStyle
      fun wrapRect s = if hasPlusMinusStr s then "(" ^ s ^ ")" else s
      fun formatRectRepl (rePart, imPart) =
        let
          val rZero = RealInf.toRationalExact rePart = SOME Rational.zero
          val iZero = RealInf.toRationalExact imPart = SOME Rational.zero
        in
          if iZero then RealInf.toReplString rePart
          else if rZero then wrapRect (RealInf.toReplString imPart) ^ "i"
          else
            let
              val rs = RealInf.toReplString rePart
              val ims = RealInf.toReplString imPart
            in
              if not (hasPlusMinusStr ims) andalso startsMinus ims then
                wrapRect rs ^ " - " ^ stripLeadMinus ims ^ "i"
              else
                wrapRect rs ^ " + " ^ wrapRect ims ^ "i"
            end
        end
    in
      case z of
        ExactGaussRat (qr, qi) =>
          formatRectRepl (RealInf.fromRational qr, RealInf.fromRational qi)
      | LazyRect {rePart, imPart, ...} =>
          formatRectRepl (rePart, imPart)
      | LazyComplex _ =>
          (case style of
             RealInf.StyleAuto =>
               let
                 val initP = Int.max (64, Int.+ (Int.quot (Int.* (digits, 333), 100), 48))
                 val (rZ, iZ, rF, iF) = resolveLazyComplexPair (initP, maxBits, fn b => tryBallSci (digits, b), z)
               in
                 formatReplCompPair (digits, ascii, rZ, iZ, rF, iF)
               end
           | RealInf.StyleSci =>
               let
                 val initP = Int.max (64, Int.+ (Int.quot (Int.* (digits, 333), 100), 48))
                 val (rZ, iZ, rF, iF) = resolveLazyComplexPair (initP, maxBits, fn b => tryBallSci (digits, b), z)
               in
                 formatReplCompPair (digits, ascii, rZ, iZ, rF, iF)
               end
           | RealInf.StyleFixed =>
               let
                 val initP = Int.max (64, Int.+ (Int.quot (Int.* (digits, 333), 100), 48))
                 val (rZ, iZ, rF, iF) = resolveLazyComplexPair (initP, maxBits, fn b => tryBallFixed (digits, b), z)
               in
                 formatReplCompPair (digits, ascii, rZ, iZ, rF, iF)
               end
           | RealInf.StyleBall =>
               let
                 val p = Int.min (maxBits, Int.max (64, Int.+ (Int.quot (Int.* (digits, 333), 100), 20)))
                 val zb = evalNode (SOME maxBits) p z
                 val rb = snapNearZero (ComplexBall.re zb)
                 val ib = snapNearZero (ComplexBall.im zb)
                 val rZ = RealBall.isExact rb andalso RealBall.isZero rb
                 val iZ = RealBall.isExact ib andalso RealBall.isZero ib
               in
                 formatReplCompPair (digits, ascii, rZ, iZ, CompBall rb, CompBall ib)
               end)
    end

  fun pretty (z : t) : Compiler.pretty =
    let
      val digits = clampInt (1, maxFmtDigits, !RealInf.replDigits)
      val maxBits = clampInt (64, BigFloat.maxPrecBits, !RealInf.replMaxBits)
      val ascii = !RealInf.replAscii
      val style = !RealInf.replStyle
      val iTok =
        Compiler.PrettyBlock
          (0, false, [Compiler.ContextProperty ("role", "syn.imaginary")],
           [Compiler.PrettyString "i"])
      fun formatRectPretty (rePart, imPart) =
        let
          val rZero = RealInf.toRationalExact rePart = SOME Rational.zero
          val iZero = RealInf.toRationalExact imPart = SOME Rational.zero
        in
          if iZero then RealInf.pretty rePart
          else if rZero then
            let
              val ip = stripPrettyRole (RealInf.pretty imPart)
              val imWrapped =
                if hasPlusMinusPretty ip then
                  Compiler.PrettyBlock (0, false, [], [Compiler.PrettyString "(", ip, Compiler.PrettyString ")"])
                else ip
            in
              Compiler.PrettyBlock
                (0, false, [Compiler.ContextProperty ("role", "syn.number")],
                 [imWrapped, iTok])
            end
          else
            let
              val rp = stripPrettyRole (RealInf.pretty rePart)
              val ip = stripPrettyRole (RealInf.pretty imPart)
              val rWrapped =
                if hasPlusMinusPretty rp then
                  Compiler.PrettyBlock (0, false, [], [Compiler.PrettyString "(", rp, Compiler.PrettyString ")"])
                else rp
              val negCert = not (hasPlusMinusPretty ip) andalso prettyStrStartsMinus ip
              val items =
                if negCert then
                  [rWrapped, Compiler.PrettyString " - ", stripPrettyRole (RealInf.pretty (RealInf.~ imPart)), iTok]
                else
                  let
                    val iWrapped =
                      if hasPlusMinusPretty ip then
                        Compiler.PrettyBlock (0, false, [], [Compiler.PrettyString "(", ip, Compiler.PrettyString ")"])
                      else ip
                  in
                    [rWrapped, Compiler.PrettyString " + ", iWrapped, iTok]
                  end
            in
              Compiler.PrettyBlock
                (0, false, [Compiler.ContextProperty ("role", "syn.number")], items)
            end
        end
    in
      case z of
        ExactGaussRat (qr, qi) =>
          formatRectPretty (RealInf.fromRational qr, RealInf.fromRational qi)
      | LazyRect {rePart, imPart, ...} =>
          formatRectPretty (rePart, imPart)
      | LazyComplex _ =>
          (case style of
             RealInf.StyleAuto =>
               let
                 val initP = Int.max (64, Int.+ (Int.quot (Int.* (digits, 333), 100), 48))
                 val (rZ, iZ, rF, iF) = resolveLazyComplexPair (initP, maxBits, fn b => tryBallSci (digits, b), z)
               in
                 prettyCompPair (digits, ascii, rZ, iZ, rF, iF)
               end
           | RealInf.StyleSci =>
               let
                 val initP = Int.max (64, Int.+ (Int.quot (Int.* (digits, 333), 100), 48))
                 val (rZ, iZ, rF, iF) = resolveLazyComplexPair (initP, maxBits, fn b => tryBallSci (digits, b), z)
               in
                 prettyCompPair (digits, ascii, rZ, iZ, rF, iF)
               end
           | RealInf.StyleFixed =>
               let
                 val initP = Int.max (64, Int.+ (Int.quot (Int.* (digits, 333), 100), 48))
                 val (rZ, iZ, rF, iF) = resolveLazyComplexPair (initP, maxBits, fn b => tryBallFixed (digits, b), z)
               in
                 prettyCompPair (digits, ascii, rZ, iZ, rF, iF)
               end
           | RealInf.StyleBall =>
               let
                 val p = Int.min (maxBits, Int.max (64, Int.+ (Int.quot (Int.* (digits, 333), 100), 20)))
                 val zb = evalNode (SOME maxBits) p z
                 val rb = snapNearZero (ComplexBall.re zb)
                 val ib = snapNearZero (ComplexBall.im zb)
                 val rZ = RealBall.isExact rb andalso RealBall.isZero rb
                 val iZ = RealBall.isExact ib andalso RealBall.isZero ib
               in
                 prettyCompPair (digits, ascii, rZ, iZ, CompBall rb, CompBall ib)
               end)
    end

  (* ---- Other arithmetic ---- *)

  fun pow (z : t, w : t) : t =
    case w of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qi andalso Rational.isInt qr then powInt (z, Rational.num qr)
        else mkBinary ComplexElem.pow (z, w)
    | _ => mkBinary ComplexElem.pow (z, w)

  fun sqrt (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qr andalso Rational.isZero qi then zero
        else if qr = Rational.one andalso Rational.isZero qi then one
        else if qr = Rational.fromInt ~1 andalso Rational.isZero qi then i
        else mkUnary ComplexBall.sqrt z
    | _ => mkUnary ComplexBall.sqrt z

  fun agm (a : t, b : t) : t = mkBinary ComplexElem.agm (a, b)

  (* ---- Complex elementary functions ---- *)

  fun exp (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qr andalso Rational.isZero qi then one
        else mkUnary ComplexElem.exp z
    | _ => mkUnary ComplexElem.exp z

  fun expm1 (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qr andalso Rational.isZero qi then zero
        else mkUnary ComplexElem.expm1 z
    | _ => mkUnary ComplexElem.expm1 z

  fun expPiI (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qi then
          if Rational.isInt qr then
            if IntInf.compare (IntInf.rem (Rational.num qr, z2), z0) = EQUAL then one
            else ExactGaussRat (Rational.fromInt ~1, Rational.zero)
          else if IntInf.compare (Rational.den qr, z2) = EQUAL then
            let val m4 = IntInf.mod (Rational.num qr, IntInf.fromInt 4)
            in if IntInf.compare (m4, z1) = EQUAL then i else ExactGaussRat (Rational.zero, Rational.fromInt ~1) end
          else mkUnary ComplexElem.expPiI z
        else mkUnary ComplexElem.expPiI z
    | _ => mkUnary ComplexElem.expPiI z

  fun ln (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if qr = Rational.one andalso Rational.isZero qi then zero
        else mkUnary ComplexElem.ln z
    | _ => mkUnary ComplexElem.ln z

  fun log1p (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qr andalso Rational.isZero qi then zero
        else mkUnary ComplexElem.log1p z
    | _ => mkUnary ComplexElem.log1p z

  fun sin (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qr andalso Rational.isZero qi then zero else mkUnary ComplexElem.sin z
    | _ => mkUnary ComplexElem.sin z

  fun cos (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qr andalso Rational.isZero qi then one else mkUnary ComplexElem.cos z
    | _ => mkUnary ComplexElem.cos z

  fun tan (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qr andalso Rational.isZero qi then zero else mkUnary ComplexElem.tan z
    | _ => mkUnary ComplexElem.tan z

  fun cot (z : t) : t = mkUnary ComplexElem.cot z
  fun sec (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qr andalso Rational.isZero qi then one else mkUnary ComplexElem.sec z
    | _ => mkUnary ComplexElem.sec z
  fun csc (z : t) : t = mkUnary ComplexElem.csc z

  fun sinPi (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qi andalso Rational.isInt qr then zero
        else if Rational.isZero qi andalso IntInf.compare (Rational.den qr, z2) = EQUAL then
          let val m4 = IntInf.mod (Rational.num qr, IntInf.fromInt 4)
          in if IntInf.compare (m4, z1) = EQUAL then one else ExactGaussRat (Rational.fromInt ~1, Rational.zero) end
        else mkUnary ComplexElem.sinPi z
    | _ => mkUnary ComplexElem.sinPi z

  fun cosPi (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qi andalso Rational.isInt qr then
          if IntInf.compare (IntInf.rem (Rational.num qr, z2), z0) = EQUAL then one
          else ExactGaussRat (Rational.fromInt ~1, Rational.zero)
        else if Rational.isZero qi andalso IntInf.compare (Rational.den qr, z2) = EQUAL then zero
        else mkUnary ComplexElem.cosPi z
    | _ => mkUnary ComplexElem.cosPi z

  fun tanPi (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qi andalso Rational.isInt qr then zero else mkUnary ComplexElem.tanPi z
    | _ => mkUnary ComplexElem.tanPi z

  fun sinc (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qr andalso Rational.isZero qi then one else mkUnary ComplexElem.sinc z
    | _ => mkUnary ComplexElem.sinc z

  fun sincPi (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qr andalso Rational.isZero qi then one
        else if Rational.isZero qi andalso Rational.isInt qr then zero
        else mkUnary ComplexElem.sincPi z
    | _ => mkUnary ComplexElem.sincPi z

  fun asin (z : t) : t = mkUnary ComplexElem.asin z
  fun acos (z : t) : t = mkUnary ComplexElem.acos z
  fun atan (z : t) : t = mkUnary ComplexElem.atan z
  fun acot (z : t) : t = mkUnary ComplexElem.acot z

  fun sinh (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qr andalso Rational.isZero qi then zero else mkUnary ComplexElem.sinh z
    | _ => mkUnary ComplexElem.sinh z

  fun cosh (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qr andalso Rational.isZero qi then one else mkUnary ComplexElem.cosh z
    | _ => mkUnary ComplexElem.cosh z

  fun tanh (z : t) : t =
    case z of
      ExactGaussRat (qr, qi) =>
        if Rational.isZero qr andalso Rational.isZero qi then zero else mkUnary ComplexElem.tanh z
    | _ => mkUnary ComplexElem.tanh z

  fun coth (z : t) : t = mkUnary ComplexElem.coth z
  fun asinh (z : t) : t = mkUnary ComplexElem.asinh z
  fun acosh (z : t) : t = mkUnary ComplexElem.acosh z
  fun atanh (z : t) : t = mkUnary ComplexElem.atanh z

  (* ---- Complex special, hypergeometric, theta and Weierstrass elliptic functions ---- *)

  fun gamma (z : t) : t = mkUnary SpecialBall.gammaComplex z
  fun rgamma (z : t) : t = mkUnary SpecialBall.rgammaComplex z
  fun lgamma (z : t) : t = mkUnary SpecialBall.lgammaComplex z
  fun digamma (z : t) : t = mkUnary SpecialBall.digammaComplex z
  fun polygamma (n : int, z : t) : t =
    if Int.< (n, 0) then
      MathError.raiseError (MathError.Domain, "ComplexInf.polygamma", "order must be non-negative")
    else mkUnary (fn wp => fn b => SpecialBall.polygammaComplex wp (n, b)) z
  fun beta (a : t, b : t) : t = mkBinary SpecialBall.betaComplex (a, b)
  fun risingFactorial (z : t, n : int) : t =
    if n = 0 then one
    else mkUnary (fn wp => fn b => SpecialBall.risingFactorialComplex wp (b, n)) z
  fun lowerGamma (s : t, z : t) : t = mkBinary SpecialBall.lowerGammaComplex (s, z)
  fun upperGamma (s : t, z : t) : t = mkBinary SpecialBall.upperGammaComplex (s, z)

  fun erf (z : t) : t = mkUnary SpecialBall.erfComplex z
  fun erfc (z : t) : t = mkUnary SpecialBall.erfcComplex z
  fun erfi (z : t) : t = mkUnary SpecialBall.erfiComplex z
  fun expIntE1 (z : t) : t = mkUnary SpecialBall.expIntE1 z
  fun expIntEn (n : int, z : t) : t =
    if Int.< (n, 0) then
      MathError.raiseError (MathError.Domain, "ComplexInf.expIntEn", "order must be non-negative")
    else mkUnary (fn wp => fn b => SpecialBall.expIntEn wp (n, b)) z

  fun zeta (s : t) : t = mkUnary SpecialBall.zetaComplex s
  fun hurwitzZeta (s : t, a : t) : t = mkBinary SpecialBall.hurwitzZetaComplex (s, a)
  fun dirichletEta (s : t) : t = mkUnary SpecialBall.dirichletEtaComplex s
  fun polylog (s : t, z : t) : t = mkBinary SpecialBall.polylogComplex (s, z)

  fun besselJ (nu : t, z : t) : t = mkBinary SpecialBall.besselJComplex (nu, z)
  fun besselY (nu : t, z : t) : t = mkBinary SpecialBall.besselYComplex (nu, z)
  fun besselI (nu : t, z : t) : t = mkBinary SpecialBall.besselIComplex (nu, z)
  fun besselK (nu : t, z : t) : t = mkBinary SpecialBall.besselKComplex (nu, z)

  fun airyAi (z : t) : t = mkUnary SpecialBall.airyAiComplex z
  fun airyBi (z : t) : t = mkUnary SpecialBall.airyBiComplex z
  fun airyAiPrime (z : t) : t = mkUnary SpecialBall.airyAiPrimeComplex z
  fun airyBiPrime (z : t) : t = mkUnary SpecialBall.airyBiPrimeComplex z

  fun hypergeom0F1 (b : t, z : t) : t = mkBinary SpecialBall.hypergeom0F1 (b, z)
  fun hypergeom1F1 (a : t, b : t, z : t) : t = mkTernary SpecialBall.hypergeom1F1 (a, b, z)
  fun hypergeom2F1 (a : t, b : t, c : t, z : t) : t = mkQuaternary SpecialBall.hypergeom2F1 (a, b, c, z)

  fun hypergeomPFQ (aList : t list, bList : t list, z : t) : t =
    let
      val maxD = List.foldl (fn (v, m) => Int.max (depthOf v, m)) (depthOf z) (aList @ bList)
      val d = checkDepth (Int.+ (maxD, 1))
    in
      LazyComplex {
        cache = ref NONE,
        eval = fn bOpt => fn w =>
          let
            val wp = childPrec (bOpt, w)
            val aBs = List.map (evalNode bOpt wp) aList
            val bBs = List.map (evalNode bOpt wp) bList
            val zB = evalNode bOpt wp z
          in
            SpecialBall.hypergeomPFQ w (aBs, bBs, zB)
          end,
        depth = d
      }
    end

  fun ellipticK (m : t) : t = mkUnary SpecialBall.ellipticK m
  fun ellipticE (m : t) : t = mkUnary SpecialBall.ellipticE m
  fun ellipticPi (n : t, m : t) : t = mkBinary SpecialBall.ellipticPi (n, m)
  fun carlsonRF (x : t, y : t, z : t) : t = mkTernary SpecialBall.carlsonRF (x, y, z)
  fun carlsonRD (x : t, y : t, z : t) : t = mkTernary SpecialBall.carlsonRD (x, y, z)
  fun carlsonRJ (x : t, y : t, z : t, p : t) : t = mkQuaternary SpecialBall.carlsonRJ (x, y, z, p)

  fun jacobiTheta (z : t, tau : t) : {t1 : t, t2 : t, t3 : t, t4 : t} =
    let
      val d = checkDepth (Int.+ (Int.max (depthOf z, depthOf tau), 1))
      val shared : (int * {t1 : ComplexBall.t, t2 : ComplexBall.t, t3 : ComplexBall.t, t4 : ComplexBall.t}) option ref = ref NONE
      fun compute bOpt w =
        case !shared of
          SOME (sw, res) => if Int.>= (sw, w) then res else
            let
              val wp = childPrec (bOpt, w)
              val res' = SpecialBall.jacobiTheta w (evalNode bOpt wp z, evalNode bOpt wp tau)
              val () = shared := SOME (w, res')
            in
              res'
            end
        | NONE =>
            let
              val wp = childPrec (bOpt, w)
              val res' = SpecialBall.jacobiTheta w (evalNode bOpt wp z, evalNode bOpt wp tau)
              val () = shared := SOME (w, res')
            in
              res'
            end
      fun proj sel =
        LazyComplex {
          cache = ref NONE,
          eval = fn bOpt => fn w => sel (compute bOpt w),
          depth = d
        }
    in
      {t1 = proj #t1, t2 = proj #t2, t3 = proj #t3, t4 = proj #t4}
    end

  fun weierstrassInvariants (tau : t) : {g2 : t, g3 : t, delta : t} =
    let
      val d = checkDepth (Int.+ (depthOf tau, 1))
      val shared : (int * {g2 : ComplexBall.t, g3 : ComplexBall.t, delta : ComplexBall.t}) option ref = ref NONE
      fun compute bOpt w =
        case !shared of
          SOME (sw, res) => if Int.>= (sw, w) then res else
            let
              val wp = childPrec (bOpt, w)
              val res' = SpecialBall.weierstrassInvariants w (evalNode bOpt wp tau)
              val () = shared := SOME (w, res')
            in
              res'
            end
        | NONE =>
            let
              val wp = childPrec (bOpt, w)
              val res' = SpecialBall.weierstrassInvariants w (evalNode bOpt wp tau)
              val () = shared := SOME (w, res')
            in
              res'
            end
      fun proj sel =
        LazyComplex {
          cache = ref NONE,
          eval = fn bOpt => fn w => sel (compute bOpt w),
          depth = d
        }
    in
      {g2 = proj #g2, g3 = proj #g3, delta = proj #delta}
    end

  fun weierstrassP (z : t, tau : t) : t = mkBinary SpecialBall.weierstrassP (z, tau)
  fun weierstrassPPrime (z : t, tau : t) : t = mkBinary SpecialBall.weierstrassPPrime (z, tau)
  fun weierstrassZeta (z : t, tau : t) : t = mkBinary SpecialBall.weierstrassZeta (z, tau)
  fun weierstrassSigma (z : t, tau : t) : t = mkBinary SpecialBall.weierstrassSigma (z, tau)
  fun lambertW (branch : int, z : t) : t =
    mkUnary (fn wp => fn b => SpecialBall.lambertWComplex wp (branch, b)) z

  val op + = add
  val op - = sub
  val op * = mul
  val op / = divide
  val ~ = neg
end
