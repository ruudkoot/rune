(* Demand-driven arbitrary-precision exact real numbers combining an exact
   Rational.t fast-path, precision-cached Arb ball evaluation, CAS lifting
   constructors, always-terminating formatters, and REPL display settings
   (docs/plans/lib/realinf.md, D3, D4, D5, Section 10). *)

structure RealInf :> REAL_INF =
struct
  (* ---- Types ---- *)

  datatype repl_style =
      StyleAuto
    | StyleFixed
    | StyleSci
    | StyleBall

  datatype node =
      ExactRat of Rational.t
    | LazyBall of {
        cache : (int * RealBall.t) option ref,
        eval : int option -> int -> RealBall.t,
        depth : int
      }

  type t = node

  (* ---- Global REPL display controls (display only, never arithmetic) ---- *)

  val replDigits : int ref = ref 20
  val replMaxBits : int ref = ref 1024
  val replStyle : repl_style ref = ref StyleAuto
  val replAscii : bool ref = ref false

  (* ---- Operational constants & bounds ---- *)

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val z10 : IntInf.int = IntInf.fromInt 10

  val maxDagDepth : int = 4096
  val initEvalPrec : int = 64
  val evalDepth : int ref = ref 0
  val maxRatExactBits : int = 65536
  val maxRatPowExp : int = 65536
  val maxDecParseScale : int = 50000
  val maxFactExactN : int = 20000
  val maxFmtDigits : int = 100000

  val log10Two60 : IntInf.int =
    case IntInf.fromString "347063955532709821" of
      SOME v => v
    | NONE => raise Fail "RealInf: bad log10Two60"

  fun clampInt (lo : int, hi : int, v : int) : int =
    if Int.< (v, lo) then lo else if Int.> (v, hi) then hi else v

  fun checkPrec (prec : int) : unit =
    if Int.< (prec, 1) then
      MathError.raiseError (MathError.Precision, "RealInf",
        "precision out of bounds: " ^ Int.toString prec)
    else if Int.> (prec, BigFloat.maxPrecBits) then
      MathError.raiseError (MathError.Budget, "RealInf",
        "precision exceeds maxPrecBits: " ^ Int.toString prec)
    else ()

  fun checkBudget (maxBits : int) : unit =
    if Int.< (maxBits, 1) orelse Int.> (maxBits, BigFloat.maxPrecBits) then
      MathError.raiseError (MathError.Budget, "RealInf",
        "maxBits budget out of bounds: " ^ Int.toString maxBits)
    else ()

  fun depthOf (ExactRat _) : int = 0
    | depthOf (LazyBall {depth, ...}) = depth

  fun checkDepth (d : int) : int =
    if Int.> (d, maxDagDepth) then
      MathError.raiseError (MathError.Budget, "RealInf",
        "DAG depth limit exceeded: " ^ Int.toString d)
    else d

  fun intInfBits (n : IntInf.int) : int =
    if IntInf.compare (n, z0) = EQUAL then 0
    else Int.+ (IntInf.log2 (IntInf.abs n), 1)

  fun ratBits (q : Rational.t) : int =
    Int.+ (intInfBits (Rational.num q), intInfBits (Rational.den q))

  (* ---- Evaluation & monotonic precision cache ---- *)

  fun meetsTarget (prec : int, b : RealBall.t) : bool =
    if not (RealBall.isFinite b) then false
    else if RealBall.isExact b then true
    else
      (case RealBall.absAccuracyBits b of
         SOME a => Int.>= (a, prec)
       | NONE => false)
      orelse Int.>= (RealBall.relAccuracyBits b, prec)

  fun isSharperBall (oldB : RealBall.t, newB : RealBall.t) : bool =
    if not (RealBall.isFinite oldB) then RealBall.isFinite newB
    else if not (RealBall.isFinite newB) then false
    else Mag.compare (RealBall.rad newB, RealBall.rad oldB) = LESS

  fun updateCache (cache : (int * RealBall.t) option ref, w : int, b : RealBall.t) : RealBall.t =
    case !cache of
      NONE => (cache := SOME (w, b); b)
    | SOME (oldW, oldB) =>
        if isSharperBall (oldB, b) orelse
           (Mag.compare (RealBall.rad b, RealBall.rad oldB) = EQUAL andalso Int.> (w, oldW)) then
          (cache := SOME (w, b); b)
        else
          oldB

  fun trimToPrec (prec : int, b : RealBall.t) : RealBall.t =
    if not (RealBall.isFinite b) orelse RealBall.isExact b then b
    else if Int.<= (BigFloat.bitLength (RealBall.mid b), Int.+ (prec, 64)) then b
    else RealBall.add (Int.min (BigFloat.maxPrecBits, Int.+ (prec, 24))) (b, RealBall.zero)

  fun evalNode (budgetOpt : int option) (prec : int) (x : t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      case x of
        ExactRat q => RealBall.fromRational prec q
      | LazyBall {cache, eval, ...} =>
          let
            val savedDepth = !evalDepth
            val nextDepth = Int.+ (savedDepth, 1)
            val () =
              if Int.> (nextDepth, maxDagDepth) then
                MathError.raiseError (MathError.Budget, "RealInf.eval",
                  "DAG depth exceeds maxDagDepth: " ^ Int.toString nextDepth)
              else
                evalDepth := nextDepth
            fun run () =
              let
                val cachedOk =
                  case !cache of
                    SOME (cW, cB) =>
                      if meetsTarget (prec, cB) then SOME (trimToPrec (prec, cB))
                      else
                        let
                          val maxW =
                            case budgetOpt of
                              SOME cap => Int.min (BigFloat.maxPrecBits, cap)
                            | NONE => Int.min (BigFloat.maxPrecBits, Int.max (16384, Int.* (prec, 16)))
                        in
                          if Int.>= (cW, maxW) then SOME cB else NONE
                        end
                  | NONE => NONE
              in
                case cachedOk of
                  SOME b => b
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
                      fun loop (w : int, indetStreak : int) : RealBall.t =
                        let
                          val raw = eval budgetOpt w
                          val best = updateCache (cache, w, raw)
                        in
                          if meetsTarget (effPrec, best) then
                            trimToPrec (effPrec, best)
                          else if Int.>= (w, maxWork) then
                            best
                          else if not (RealBall.isFinite raw) andalso
                                  Int.>= (indetStreak, 3) andalso
                                  Int.>= (w, indetGiveUp) then
                            best
                          else
                            let
                              val nextStreak = if RealBall.isFinite raw then 0 else Int.+ (indetStreak, 1)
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

  fun approxBall (prec : int) (x : t) : RealBall.t =
    let
      val () = checkPrec prec
    in
      case x of
        ExactRat q => RealBall.fromRational prec q
      | LazyBall _ =>
          let
            val initCap = Int.min (BigFloat.maxPrecBits, Int.max (initEvalPrec, Int.+ (prec, 32)))
            val maxCap = Int.min (BigFloat.maxPrecBits, Int.max (16384, Int.* (prec, 16)))
            val indetCap = Int.min (maxCap, Int.max (1024, Int.* (prec, 4)))
            fun loop cap =
              let
                val b = evalNode (SOME cap) prec x
              in
                if meetsTarget (prec, b) then b
                else if Int.>= (cap, maxCap) then b
                else if not (RealBall.isFinite b) andalso Int.>= (cap, indetCap) then b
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

  fun approxBigFloat (prec : int) (x : t) : BigFloat.t =
    RealBall.mid (approxBall prec x)

  (* ---- Lazy DAG node helpers ---- *)

  fun mkLeaf (f : int -> RealBall.t) : t =
    LazyBall {
      cache = ref NONE,
      eval = fn _ => fn w => f w,
      depth = 1
    }

  fun childPrec (bOpt : int option, w : int) : int =
    case bOpt of
      SOME cap => Int.min (cap, Int.+ (w, 2))
    | NONE => Int.min (BigFloat.maxPrecBits, Int.+ (w, 2))

  fun mkUnary (opB : int -> RealBall.t -> RealBall.t) (x : t) : t =
    let
      val d = checkDepth (Int.+ (depthOf x, 1))
    in
      LazyBall {
        cache = ref NONE,
        eval = fn bOpt => fn w =>
          let val wp = childPrec (bOpt, w)
          in opB w (evalNode bOpt wp x) end,
        depth = d
      }
    end

  fun mkBinary (opB : int -> RealBall.t * RealBall.t -> RealBall.t) (x : t, y : t) : t =
    let
      val d = checkDepth (Int.+ (Int.max (depthOf x, depthOf y), 1))
    in
      LazyBall {
        cache = ref NONE,
        eval = fn bOpt => fn w =>
          let val wp = childPrec (bOpt, w)
          in opB w (evalNode bOpt wp x, evalNode bOpt wp y) end,
        depth = d
      }
    end

  fun mkTernary (opB : int -> RealBall.t * RealBall.t * RealBall.t -> RealBall.t) (x : t, y : t, z : t) : t =
    let
      val d = checkDepth (Int.+ (Int.max (depthOf x, Int.max (depthOf y, depthOf z)), 1))
    in
      LazyBall {
        cache = ref NONE,
        eval = fn bOpt => fn w =>
          let val wp = childPrec (bOpt, w)
          in opB w (evalNode bOpt wp x, evalNode bOpt wp y, evalNode bOpt wp z) end,
        depth = d
      }
    end

  (* ---- Exact and mathematical constants ---- *)

  val zero : t = ExactRat Rational.zero
  val one : t = ExactRat Rational.one
  val negOne : t = ExactRat (Rational.fromInt ~1)

  val pi : t = mkLeaf RealConst.pi
  val tau : t = mkLeaf RealConst.tau
  val halfPi : t = mkLeaf RealConst.halfPi
  val e : t = mkLeaf RealConst.e
  val ln2 : t = mkLeaf RealConst.ln2
  val ln10 : t = mkLeaf RealConst.ln10
  val eulerGamma : t = mkLeaf RealConst.eulerGamma
  val catalan : t = mkLeaf RealConst.catalan
  val apery : t = mkLeaf RealConst.apery
  val goldenRatio : t = mkLeaf RealConst.goldenRatio
  val sqrt2 : t = mkLeaf RealConst.sqrt2
  val glaisher : t = mkLeaf RealConst.glaisher
  val khinchin : t = mkLeaf RealConst.khinchin

  (* ---- Constructors and CAS lifting ---- *)

  fun fromInt (n : int) : t = ExactRat (Rational.fromInt n)
  fun fromIntInf (n : IntInf.int) : t = ExactRat (Rational.fromIntInf n)
  fun fromRational (q : Rational.t) : t = ExactRat q

  fun fromBigFloat (x : BigFloat.t) : t =
    case BigFloat.toRational x of
      SOME q => ExactRat q
    | NONE => MathError.raiseError (MathError.Domain, "RealInf.fromBigFloat",
                "cannot lift non-finite BigFloat")

  fun fromRealExact (x : real) : t =
    case Rational.fromRealExact x of
      SOME q => ExactRat q
    | NONE => MathError.raiseError (MathError.Domain, "RealInf.fromRealExact",
                "cannot lift non-finite real")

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

  fun parseDigitsBase10 (s : string, start : int, stop : int) : IntInf.int option =
    let
      fun allDigits i =
        if Int.>= (i, stop) then true
        else if Char.isDigit (String.sub (s, i)) then allDigits (Int.+ (i, 1))
        else false
      fun parseRange (lo, hi) =
        let val len = Int.- (hi, lo)
        in
          if Int.<= (len, 32) then
            let
              fun loop (i, acc) =
                if Int.>= (i, hi) then acc
                else
                  let val d = Int.- (Char.ord (String.sub (s, i)), Char.ord #"0")
                  in loop (Int.+ (i, 1), IntInf.+ (IntInf.* (acc, z10), IntInf.fromInt d)) end
            in
              loop (lo, z0)
            end
          else
            let
              val mid = Int.+ (lo, Int.quot (len, 2))
              val hiVal = parseRange (lo, mid)
              val loVal = parseRange (mid, hi)
            in
              if IntInf.compare (hiVal, z0) = EQUAL then loVal
              else IntInf.+ (IntInf.* (hiVal, IntInf.pow (z10, Int.- (hi, mid))), loVal)
            end
        end
    in
      if Int.>= (start, stop) then SOME z0
      else if not (allDigits start) then NONE
      else SOME (parseRange (start, stop))
    end

  fun parseSignedDigits (s : string, start : int, stop : int) : (bool * IntInf.int) option =
    if Int.>= (start, stop) then NONE
    else
      let
        val (isNeg, pos) =
          case String.sub (s, start) of
            #"-" => (true, Int.+ (start, 1))
          | #"~" => (true, Int.+ (start, 1))
          | #"+" => (false, Int.+ (start, 1))
          | _ => (false, start)
      in
        if Int.>= (pos, stop) then NONE
        else
          case parseDigitsBase10 (s, pos, stop) of
            SOME v => SOME (isNeg, v)
          | NONE => NONE
      end

  fun parseDecExpBounded (s : string, start : int, stop : int) : IntInf.int option =
    if Int.>= (start, stop) then NONE
    else
      let
        val (isNeg, pos) =
          case String.sub (s, start) of
            #"-" => (true, Int.+ (start, 1))
          | #"~" => (true, Int.+ (start, 1))
          | #"+" => (false, Int.+ (start, 1))
          | _ => (false, start)
        fun allDigits i =
          if Int.>= (i, stop) then true
          else if Char.isDigit (String.sub (s, i)) then allDigits (Int.+ (i, 1))
          else false
        fun skipZeros i =
          if Int.< (i, stop) andalso String.sub (s, i) = #"0" then skipZeros (Int.+ (i, 1))
          else i
      in
        if Int.>= (pos, stop) orelse not (allDigits pos) then NONE
        else
          let
            val nz = skipZeros pos
            val sigLen = Int.- (stop, nz)
          in
            if sigLen = 0 then SOME z0
            else if Int.> (sigLen, 12) then NONE
            else
              case parseDigitsBase10 (s, nz, stop) of
                SOME ev =>
                  if IntInf.compare (ev, BigFloat.maxExpBits) = GREATER then NONE
                  else SOME (if isNeg then IntInf.~ ev else ev)
              | NONE => NONE
          end
      end

  fun parseDecToRat (s : string) : t option =
    let
      val len = String.size s
    in
      if len = 0 orelse Int.> (len, maxDecParseScale) then NONE
      else
        let
          val (isNeg, pos) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"~" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          fun findE i =
            if Int.>= (i, len) then len
            else if String.sub (s, i) = #"e" orelse String.sub (s, i) = #"E" then i
            else findE (Int.+ (i, 1))
          val eIdx = findE pos
          val expOpt =
            if Int.< (eIdx, len) then parseDecExpBounded (s, Int.+ (eIdx, 1), len)
            else SOME z0
        in
          case expOpt of
            NONE => NONE
          | SOME e10 =>
              if IntInf.compare (IntInf.abs e10, BigFloat.maxExpBits) = GREATER then NONE
              else
                let
                  fun findDot i =
                    if Int.>= (i, eIdx) then NONE
                    else if String.sub (s, i) = #"." then SOME i
                    else findDot (Int.+ (i, 1))
                in
                  case findDot pos of
                    NONE =>
                      if Int.>= (pos, eIdx) then NONE
                      else
                        (case parseDigitsBase10 (s, pos, eIdx) of
                           NONE => NONE
                         | SOME m0 =>
                             let val m = if isNeg then IntInf.~ m0 else m0
                             in
                               if IntInf.compare (m, z0) = EQUAL then SOME zero
                               else if IntInf.compare (IntInf.abs e10, IntInf.fromInt maxDecParseScale) <> GREATER then
                                 let val s10 = IntInf.toInt e10
                                 in
                                   if Int.>= (s10, 0) then
                                     SOME (ExactRat (Rational.fromIntInf (IntInf.* (m, IntInf.pow (z10, s10)))))
                                   else
                                     SOME (ExactRat (Rational.make (m, IntInf.pow (z10, Int.~ s10))))
                                 end
                               else
                                 SOME (mkLeaf (fn p =>
                                   case RealBall.fromString p s of
                                     SOME b => b
                                   | NONE => RealBall.indeterminate))
                             end)
                  | SOME dIdx =>
                      let
                        val intDigits = Int.- (dIdx, pos)
                        val fracDigits = Int.- (eIdx, Int.+ (dIdx, 1))
                      in
                        if Int.+ (intDigits, fracDigits) = 0 then NONE
                        else
                          case (parseDigitsBase10 (s, pos, dIdx), parseDigitsBase10 (s, Int.+ (dIdx, 1), eIdx)) of
                            (SOME hi, SOME lo) =>
                              let
                                val m0 =
                                  if IntInf.compare (hi, z0) = EQUAL then lo
                                  else IntInf.+ (IntInf.* (hi, IntInf.pow (z10, fracDigits)), lo)
                                val m = if isNeg then IntInf.~ m0 else m0
                                val effE10 = IntInf.- (e10, IntInf.fromInt fracDigits)
                              in
                                if IntInf.compare (IntInf.abs effE10, BigFloat.maxExpBits) = GREATER then NONE
                                else if IntInf.compare (m, z0) = EQUAL then SOME zero
                                else if IntInf.compare (IntInf.abs effE10, IntInf.fromInt maxDecParseScale) <> GREATER then
                                  let val s10 = IntInf.toInt effE10
                                  in
                                    if Int.>= (s10, 0) then
                                      SOME (ExactRat (Rational.fromIntInf (IntInf.* (m, IntInf.pow (z10, s10)))))
                                    else
                                      SOME (ExactRat (Rational.make (m, IntInf.pow (z10, Int.~ s10))))
                                  end
                                else
                                  SOME (mkLeaf (fn p =>
                                    case RealBall.fromString p s of
                                      SOME b => b
                                    | NONE => RealBall.indeterminate))
                              end
                          | _ => NONE
                      end
                end
        end
    end

  fun fromString (raw : string) : t option =
    let
      val s = trimStr raw
      val len = String.size s
    in
      if len = 0 orelse Int.> (len, 200000) then NONE
      else
        let
          fun findSlash i =
            if Int.>= (i, len) then NONE
            else if String.sub (s, i) = #"/" then SOME i
            else findSlash (Int.+ (i, 1))
        in
          case findSlash 0 of
            SOME sl =>
              let
                val numStr = trimStr (String.substring (s, 0, sl))
                val denStr = trimStr (String.substring (s, Int.+ (sl, 1), Int.- (len, Int.+ (sl, 1))))
              in
                case (parseSignedDigits (numStr, 0, String.size numStr),
                      parseSignedDigits (denStr, 0, String.size denStr)) of
                  (SOME (nNeg, nAbs), SOME (dNeg, dAbs)) =>
                    if IntInf.compare (dAbs, z0) = EQUAL then NONE
                    else
                      let
                        val n = if nNeg then IntInf.~ nAbs else nAbs
                        val d = if dNeg then IntInf.~ dAbs else dAbs
                      in
                        SOME (ExactRat (Rational.make (n, d)))
                      end
                | _ => NONE
              end
          | NONE => parseDecToRat s
        end
    end

  fun fromBallOracle (f : int -> RealBall.t) : t = mkLeaf f
  fun fromAdaptive (f : int -> RealBall.t) : t = mkLeaf f

  fun fromPolyRoot (coeffs : Rational.t list, isolate : RealBall.t) : t =
    if List.null coeffs orelse not (RealBall.isFinite isolate) then
      mkLeaf (fn _ => RealBall.indeterminate)
    else
      let
        val cache : (int * RealBall.t) option ref = ref NONE
        fun eval _ (w : int) : RealBall.t =
          let
            val wp = Int.min (BigFloat.maxPrecBits, Int.+ (w, 32))
            val tol = Int.min (wp, Int.+ (w, 16))
            val opts = {tolBits = tol, maxIters = 128}
            val (startBracket, usedCached) =
              case !cache of
                SOME (_, prevB) =>
                  if RealBall.isFinite prevB andalso RealBall.contains (isolate, prevB) then (prevB, true)
                  else (isolate, false)
              | NONE => (isolate, false)
            fun runBracket br =
              case BallCalc.refinePolyRootReal wp opts (coeffs, br) of
                BallCalc.UniqueRoot b => b
              | BallCalc.Uncertified b => b
              | BallCalc.NoRoot => RealBall.indeterminate
            val res = runBracket startBracket
          in
            if RealBall.isFinite res then res
            else if not usedCached then res
            else runBracket isolate
          end
      in
        LazyBall {cache = cache, eval = eval, depth = 1}
      end

  fun fromIntegral (f : int -> ComplexBall.t -> ComplexBall.t, a : t, b : t) : t =
    let
      val d = checkDepth (Int.+ (Int.max (depthOf a, depthOf b), 1))
    in
      LazyBall {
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
            BallCalc.integrateReal w opts (f, aB, bB)
          end,
        depth = d
      }
    end

  (* ---- Inspection, approximation and budgeted comparisons ---- *)

  fun isExactRational (ExactRat _) : bool = true
    | isExactRational _ = false

  fun toRationalExact (ExactRat q) : Rational.t option = SOME q
    | toRationalExact _ = NONE

  fun toReal (x : t) : real =
    case x of
      ExactRat q => Rational.toReal q
    | LazyBall _ =>
        let
          fun loop p =
            let
              val b = evalNode (SOME 1024) p x
            in
              if not (RealBall.isFinite b) then
                BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid b)
              else if RealBall.isExact b then
                BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid b)
              else
                let
                  val rLo = BigFloat.toReal (BigFloat.ToNearestEven, RealBall.lower 128 b)
                  val rHi = BigFloat.toReal (BigFloat.ToNearestEven, RealBall.upper 128 b)
                in
                  if Real.== (rLo, rHi) orelse Int.>= (p, 1024) then
                    BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid b)
                  else
                    loop (Int.min (1024, Int.* (p, 2)))
                end
            end
        in
          loop 64
        end

  fun topExpEstimate (b : RealBall.t) : int option =
    if not (RealBall.isFinite b) then NONE
    else if BigFloat.isZero (RealBall.mid b) then SOME 0
    else
      case BigFloat.toManExp (RealBall.mid b) of
        NONE => SOME 0
      | SOME {man, exp} =>
          let
            val bits = Int.+ (IntInf.log2 (IntInf.abs man), 1)
            val topInf = IntInf.+ (exp, IntInf.fromInt (Int.- (bits, 1)))
          in
            if IntInf.compare (topInf, IntInf.fromInt 1000000) = GREATER then NONE
            else if IntInf.compare (topInf, IntInf.fromInt ~1000000) = LESS then SOME 0
            else SOME (IntInf.toInt topInf)
          end

  fun nextAdaptivePrec (p : int, maxBits : int, b : RealBall.t) : int =
    let
      val doubled = if Int.> (p, Int.quot (maxBits, 2)) then maxBits else Int.* (p, 2)
    in
      case topExpEstimate b of
        SOME top =>
          if Int.> (top, 0) andalso Int.< (p, Int.+ (top, 64)) then
            Int.min (maxBits, Int.max (doubled, Int.+ (top, 64)))
          else doubled
      | NONE => doubled
    end

  fun compareAt (prec : int) (x : t, y : t) : order option =
    let
      val () = checkPrec prec
    in
      case (x, y) of
        (ExactRat q1, ExactRat q2) => SOME (Rational.compare (q1, q2))
      | _ =>
          let
            val xb = evalNode (SOME prec) prec x
            val yb = evalNode (SOME prec) prec y
          in
            RealBall.compare (xb, yb)
          end
    end

  fun decideCompare {maxBits : int} (x : t, y : t) : order option =
    let
      val () = checkBudget maxBits
    in
      case (x, y) of
        (ExactRat q1, ExactRat q2) => SOME (Rational.compare (q1, q2))
      | _ =>
          let
            fun loop p =
              let
                val xb = evalNode (SOME maxBits) p x
                val yb = evalNode (SOME maxBits) p y
              in
                case RealBall.compare (xb, yb) of
                  SOME ord => SOME ord
                | NONE =>
                    if Int.>= (p, maxBits) then NONE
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

  fun signAt (prec : int) (x : t) : int option =
    let
      val () = checkPrec prec
    in
      case x of
        ExactRat q => SOME (Rational.sign q)
      | LazyBall _ =>
          let
            val xb = evalNode (SOME prec) prec x
          in
            if RealBall.isExact xb andalso RealBall.isZero xb then SOME 0
            else if RealBall.isPositive xb then SOME 1
            else if RealBall.isNegative xb then SOME ~1
            else NONE
          end
    end

  fun decideSign {maxBits : int} (x : t) : int option =
    let
      val () = checkBudget maxBits
    in
      case x of
        ExactRat q => SOME (Rational.sign q)
      | LazyBall _ =>
          let
            fun loop p =
              let
                val xb = evalNode (SOME maxBits) p x
              in
                if RealBall.isExact xb andalso RealBall.isZero xb then SOME 0
                else if RealBall.isPositive xb then SOME 1
                else if RealBall.isNegative xb then SOME ~1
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

  fun apartAt {maxBits : int} (x : t, y : t) : bool =
    case decideCompare {maxBits = maxBits} (x, y) of
      SOME EQUAL => false
    | SOME _ => true
    | NONE => false

  fun intRoundLoop (maxBits : int) (ratFn : Rational.t -> IntInf.int)
                   (ballFn : RealBall.t -> IntInf.int option) (x : t) : IntInf.int option =
    let
      val () = checkBudget maxBits
    in
      case x of
        ExactRat q => SOME (ratFn q)
      | LazyBall _ =>
          let
            fun loop p =
              let
                val xb = evalNode (SOME maxBits) p x
                val (res, hitBudgetErr) =
                  (ballFn xb, false)
                  handle MathError.Error {kind = MathError.Budget, ...} => (NONE, true)
                       | MathError.Error {kind = MathError.Precision, ...} => (NONE, true)
              in
                case res of
                  SOME n => SOME n
                | NONE =>
                    if hitBudgetErr then NONE
                    else if RealBall.isFinite xb andalso topExpEstimate xb = NONE then NONE
                    else if Int.>= (p, maxBits) then NONE
                    else loop (nextAdaptivePrec (p, maxBits, xb))
              end
          in
            loop (Int.min (maxBits, 64))
          end
    end

  fun floorAt {maxBits : int} (x : t) : IntInf.int option =
    intRoundLoop maxBits Rational.floor RealBall.floor x

  fun ceilAt {maxBits : int} (x : t) : IntInf.int option =
    intRoundLoop maxBits Rational.ceil RealBall.ceil x

  fun truncAt {maxBits : int} (x : t) : IntInf.int option =
    intRoundLoop maxBits Rational.trunc RealBall.trunc x

  fun roundAt {maxBits : int} (x : t) : IntInf.int option =
    intRoundLoop maxBits Rational.round RealBall.roundInt x

  (* ---- Always-terminating string formatting ---- *)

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

  fun roundRatNearestEven (num : IntInf.int, den : IntInf.int) : IntInf.int =
    let
      val (q, r) = IntInf.quotRem (num, den)
      val r2 = IntInf.+ (r, r)
      val up =
        case IntInf.compare (r2, den) of
          LESS => false
        | GREATER => true
        | EQUAL => IntInf.compare (IntInf.andb (q, z1), z0) <> EQUAL
    in
      if up then IntInf.+ (q, z1) else q
    end

  fun formatRatFixed (q : Rational.t, digits : int) : string =
    if Rational.isZero q then formatUnsignedFixed (z0, false, digits)
    else
      let
        val isNeg = Rational.sign q < 0
        val absN = IntInf.abs (Rational.num q)
        val den = Rational.den q
        val scaled = if digits = 0 then absN else IntInf.* (absN, IntInf.pow (z10, digits))
        val k = roundRatNearestEven (scaled, den)
      in
        formatUnsignedFixed (k, isNeg, digits)
      end

  fun padLeft (n : int, ch : char, s : string) : string =
    if Int.>= (String.size s, n) then s
    else String.implode (List.tabulate (Int.- (n, String.size s), fn _ => ch)) ^ s

  fun stripTrailingZeros (s : string) : string =
    let
      fun findLast i =
        if Int.<= (i, 0) then 1
        else if String.sub (s, i) = #"0" then findLast (Int.- (i, 1))
        else Int.+ (i, 1)
      val n = String.size s
    in
      if Int.<= (n, 1) then s
      else String.substring (s, 0, findLast (Int.- (n, 1)))
    end

  fun fmtDecSignedExp (e : IntInf.int) : string =
    if IntInf.compare (e, z0) = LESS then "-" ^ IntInf.toString (IntInf.abs e)
    else IntInf.toString e

  fun formatDecSigDigits (isNeg : bool, sigDigits : int, q : IntInf.int, decExp : IntInf.int) : string =
    let
      val signStr = if isNeg then "-" else ""
      val raw = IntInf.toString q
      val rawPadded = if Int.< (String.size raw, sigDigits) then padLeft (sigDigits, #"0", raw) else raw
      val stripped = stripTrailingZeros rawPadded
      val len = String.size stripped
    in
      if IntInf.compare (decExp, z0) <> LESS andalso
         IntInf.compare (decExp, IntInf.fromInt sigDigits) = LESS then
        let
          val de = IntInf.toInt decExp
        in
          if Int.<= (len, Int.+ (de, 1)) then
            signStr ^ stripped ^
            String.implode (List.tabulate (Int.- (Int.+ (de, 1), len), fn _ => #"0"))
          else
            signStr ^ String.substring (stripped, 0, Int.+ (de, 1)) ^ "." ^
            String.substring (stripped, Int.+ (de, 1), Int.- (len, Int.+ (de, 1)))
        end
      else if IntInf.compare (decExp, z0) = LESS andalso
              IntInf.compare (decExp, IntInf.fromInt ~4) <> LESS then
        let
          val zeros = Int.- (IntInf.toInt (IntInf.abs decExp), 1)
        in
          signStr ^ "0." ^ String.implode (List.tabulate (zeros, fn _ => #"0")) ^ stripped
        end
      else if len = 1 then
        signStr ^ stripped ^ "e" ^ fmtDecSignedExp decExp
      else
        signStr ^ String.substring (stripped, 0, 1) ^ "." ^
        String.substring (stripped, 1, Int.- (len, 1)) ^ "e" ^ fmtDecSignedExp decExp
    end

  fun formatRatSci (sigDigits : int, q : Rational.t) : string =
    if Rational.isZero q then "0"
    else
      let
        val isNeg = Rational.sign q < 0
        val absN = IntInf.abs (Rational.num q)
        val den = Rational.den q
        val bN = Int.+ (IntInf.log2 absN, 1)
        val bD = Int.+ (IntInf.log2 den, 1)
        val top = IntInf.fromInt (Int.- (bN, bD))
        val two60 = IntInf.<< (z1, 0w60)
        val estE10 = IntInf.div (IntInf.* (top, log10Two60), two60)
        val scale = IntInf.- (IntInf.fromInt (Int.- (sigDigits, 1)), estE10)
      in
        if IntInf.compare (IntInf.abs scale, IntInf.fromInt 100000) = GREATER then
          let
            val bf = BigFloat.fromRational (Int.min (BigFloat.maxPrecBits, Int.+ (Int.quot (Int.* (sigDigits, 333), 100), 64)),
                                            BigFloat.ToNearestEven, q)
          in
            BigFloat.toDecimalString (sigDigits, BigFloat.ToNearestEven, bf)
          end
        else
          let
            val sInt = IntInf.toInt scale
            val (num0, den0) =
              if Int.>= (sInt, 0) then (IntInf.* (absN, IntInf.pow (z10, sInt)), den)
              else (absN, IntInf.* (den, IntInf.pow (z10, Int.~ sInt)))
            val lowLim = IntInf.pow (z10, Int.- (sigDigits, 1))
            val highLim = IntInf.pow (z10, sigDigits)
            fun adjust (n, d, de) =
              let val q0 = IntInf.quot (n, d)
              in
                if IntInf.compare (q0, lowLim) = LESS then adjust (IntInf.* (n, z10), d, IntInf.- (de, z1))
                else if IntInf.compare (q0, highLim) <> LESS then adjust (n, IntInf.* (d, z10), IntInf.+ (de, z1))
                else (n, d, de)
              end
            val (num1, den1, decExp) = adjust (num0, den0, estE10)
            val qRounded = roundRatNearestEven (num1, den1)
            val (qFinal, decExpFinal) =
              if IntInf.compare (qRounded, highLim) <> LESS then
                (lowLim, IntInf.+ (decExp, z1))
              else
                (qRounded, decExp)
          in
            formatDecSigDigits (isNeg, sigDigits, qFinal, decExpFinal)
          end
      end

  datatype fmt_outcome =
      FmtExact of string
    | FmtBallFallback of RealBall.t

  fun resolveFixed (digits : int, maxBits : int, x : t) : fmt_outcome =
    case x of
      ExactRat q => FmtExact (formatRatFixed (q, digits))
    | LazyBall _ =>
        let
          val pow10 = IntInf.pow (z10, digits)
          val pow10Ball = RealBall.fromIntInf pow10
          val basePrec = Int.min (maxBits, Int.max (64, Int.+ (Int.quot (Int.* (digits, 333), 100), 48)))
          fun loop p =
            let
              val xb = evalNode (SOME maxBits) p x
            in
              if RealBall.isFinite xb then
                (case topExpEstimate xb of
                   NONE => FmtBallFallback (snapNearZero xb)
                 | SOME topRaw =>
                     let
                       val top = Int.max (0, topRaw)
                       val wp = Int.min (BigFloat.maxPrecBits,
                                  Int.max (Int.+ (p, 64), Int.+ (top, Int.+ (Int.quot (Int.* (digits, 333), 100), 64))))
                       val roundRes =
                         let
                           val yBall = RealBall.mul wp (xb, pow10Ball)
                         in
                           SOME (RealBall.roundInt yBall)
                         end
                         handle MathError.Error {kind = MathError.Budget, ...} => NONE
                              | MathError.Error {kind = MathError.Precision, ...} => NONE
                     in
                       case roundRes of
                         NONE => FmtBallFallback (snapNearZero xb)
                       | SOME (SOME k) =>
                           let val isNeg = IntInf.sign k < 0
                           in FmtExact (formatUnsignedFixed (IntInf.abs k, isNeg, digits)) end
                       | SOME NONE =>
                           if Int.>= (p, maxBits) then FmtBallFallback (snapNearZero xb)
                           else loop (nextAdaptivePrec (p, maxBits, xb))
                     end)
              else if Int.>= (p, maxBits) then
                FmtBallFallback xb
              else
                loop (if Int.> (p, Int.quot (maxBits, 2)) then maxBits else Int.* (p, 2))
            end
        in
          loop basePrec
        end

  fun resolveSci (sigDigits : int, maxBits : int, x : t) : fmt_outcome =
    case x of
      ExactRat q => FmtExact (formatRatSci (sigDigits, q))
    | LazyBall _ =>
        let
          val basePrec = Int.min (maxBits, Int.max (64, Int.+ (Int.quot (Int.* (sigDigits, 333), 100), 48)))
          fun loop p =
            let
              val xb = evalNode (SOME maxBits) p x
            in
              if RealBall.isZero xb then FmtExact "0"
              else if RealBall.isFinite xb andalso RealBall.isNonzero xb then
                let
                  val wp = Int.min (BigFloat.maxPrecBits,
                             Int.max (Int.+ (p, 48), Int.+ (BigFloat.bitLength (RealBall.mid xb), 64)))
                  val roundRes =
                    let
                      val lo = RealBall.lower wp xb
                      val hi = RealBall.upper wp xb
                    in
                      if BigFloat.isFinite lo andalso BigFloat.isFinite hi andalso
                         Int.compare (BigFloat.sign lo, BigFloat.sign hi) = EQUAL andalso
                         BigFloat.sign lo <> 0 then
                        let
                          val sLo = BigFloat.toDecimalString (sigDigits, BigFloat.ToNearestEven, lo)
                          val sHi = BigFloat.toDecimalString (sigDigits, BigFloat.ToNearestEven, hi)
                        in
                          SOME (if sLo = sHi then SOME sLo else NONE)
                        end
                      else SOME NONE
                    end
                    handle MathError.Error {kind = MathError.Budget, ...} => NONE
                         | MathError.Error {kind = MathError.Precision, ...} => NONE
                in
                  case roundRes of
                    NONE => FmtBallFallback (snapNearZero xb)
                  | SOME (SOME s) => FmtExact s
                  | SOME NONE =>
                      if Int.>= (p, maxBits) then FmtBallFallback (snapNearZero xb)
                      else loop (if Int.> (p, Int.quot (maxBits, 2)) then maxBits else Int.* (p, 2))
                end
              else if Int.>= (p, maxBits) then
                FmtBallFallback (snapNearZero xb)
              else
                loop (if Int.> (p, Int.quot (maxBits, 2)) then maxBits else Int.* (p, 2))
            end
        in
          loop basePrec
        end

  fun checkDigits (lo : int, d : int) : unit =
    if Int.< (d, lo) orelse Int.> (d, maxFmtDigits) then
      MathError.raiseError (MathError.Domain, "RealInf", "digits out of bounds: " ^ Int.toString d)
    else ()

  fun toBallString {prec : int, digits : int} (x : t) : string =
    let
      val () = checkPrec prec
      val () = checkDigits (1, digits)
      val xb = snapNearZero (approxBall prec x)
    in
      RealBall.toBallString (digits, xb)
    end

  fun toDecimalFixed {digits : int, maxBits : int} (x : t) : string =
    let
      val () = checkDigits (0, digits)
      val () = checkBudget maxBits
      val sigD = Int.max (1, Int.min (maxFmtDigits, digits))
    in
      case resolveFixed (digits, maxBits, x) of
        FmtExact s => s
      | FmtBallFallback b => RealBall.toBallString (sigD, b)
    end

  fun toDecimalSci {sigDigits : int, maxBits : int} (x : t) : string =
    let
      val () = checkDigits (1, sigDigits)
      val () = checkBudget maxBits
    in
      case resolveSci (sigDigits, maxBits, x) of
        FmtExact s => s
      | FmtBallFallback b => RealBall.toBallString (sigDigits, b)
    end

  fun toStringAt (digits : int, x : t) : string =
    let
      val () = checkDigits (1, digits)
      val budget = Int.min (BigFloat.maxPrecBits, Int.max (1024, Int.+ (Int.* (digits, 4), 128)))
    in
      toDecimalSci {sigDigits = digits, maxBits = budget} x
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

  fun formatAutoExactRat (digits : int, maxBits : int, q : Rational.t) : string =
    if Rational.isInt q then
      let
        val n = Rational.num q
        val isNeg = IntInf.sign n < 0
        val absStr = IntInf.toString (IntInf.abs n)
      in
        if Int.<= (String.size absStr, Int.max (digits, 40)) then
          if isNeg then "-" ^ absStr else absStr
        else
          formatRatSci (digits, q)
      end
    else
      formatRatSci (digits, q)

  fun evalForStyleBall (digits : int, maxBits : int, x : t) : RealBall.t =
    let
      val targetP = Int.min (maxBits, Int.max (64, Int.+ (Int.quot (Int.* (digits, 333), 100), 20)))
    in
      snapNearZero (evalNode (SOME maxBits) targetP x)
    end

  fun toReplString (x : t) : string =
    let
      val digits = clampInt (1, maxFmtDigits, !replDigits)
      val maxBits = clampInt (64, BigFloat.maxPrecBits, !replMaxBits)
      val ascii = !replAscii
    in
      case !replStyle of
        StyleAuto =>
          (case x of
             ExactRat q => formatAutoExactRat (digits, maxBits, q)
           | LazyBall _ =>
               (case resolveSci (digits, maxBits, x) of
                  FmtExact s => s
                | FmtBallFallback b => formatReplBallStr (digits, b, ascii)))
      | StyleFixed =>
          (case resolveFixed (digits, maxBits, x) of
             FmtExact s => s
           | FmtBallFallback b => formatReplBallStr (digits, b, ascii))
      | StyleSci =>
          (case resolveSci (digits, maxBits, x) of
             FmtExact s => s
           | FmtBallFallback b => formatReplBallStr (digits, b, ascii))
      | StyleBall =>
          (case x of
             ExactRat q =>
               let
                 val pRat = Int.min (BigFloat.maxPrecBits, Int.max (128, Int.+ (Int.quot (Int.* (digits, 333), 100), 64)))
               in
                 formatReplBallStr (digits, RealBall.fromRational pRat q, ascii)
               end
           | LazyBall _ =>
               formatReplBallStr (digits, evalForStyleBall (digits, maxBits, x), ascii))
    end

  fun prettyBallDoc (digits : int, b : RealBall.t, ascii : bool) : Compiler.pretty =
    if not (RealBall.isFinite b) andalso BigFloat.isNan (RealBall.mid b) then
      let
        val pm = if ascii then " +/- " else " \194\177 "
      in
        Compiler.PrettyBlock
          (0, false, [Compiler.ContextProperty ("role", "syn.number")],
           [Compiler.PrettyString "NaN",
            Compiler.PrettyBlock
              (0, false, [Compiler.ContextProperty ("role", "faint")],
               if ascii then [Compiler.PrettyString (pm ^ "inf")]
               else [Compiler.PrettyString " ",
                     Compiler.PrettyStringWithWidth ("\194\177", 1),
                     Compiler.PrettyString " inf"])])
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
        Compiler.PrettyBlock
          (0, false, [Compiler.ContextProperty ("role", "syn.number")],
           [midDoc, tailDoc])
      end

  fun pretty (x : t) : Compiler.pretty =
    let
      val digits = clampInt (1, maxFmtDigits, !replDigits)
      val maxBits = clampInt (64, BigFloat.maxPrecBits, !replMaxBits)
      val ascii = !replAscii
      fun exactDoc s =
        Compiler.PrettyBlock
          (0, false, [Compiler.ContextProperty ("role", "syn.number")],
           [Compiler.PrettyString s])
    in
      case !replStyle of
        StyleAuto =>
          (case x of
             ExactRat q => exactDoc (formatAutoExactRat (digits, maxBits, q))
           | LazyBall _ =>
               (case resolveSci (digits, maxBits, x) of
                  FmtExact s => exactDoc s
                | FmtBallFallback b => prettyBallDoc (digits, b, ascii)))
      | StyleFixed =>
          (case resolveFixed (digits, maxBits, x) of
             FmtExact s => exactDoc s
           | FmtBallFallback b => prettyBallDoc (digits, b, ascii))
      | StyleSci =>
          (case resolveSci (digits, maxBits, x) of
             FmtExact s => exactDoc s
           | FmtBallFallback b => prettyBallDoc (digits, b, ascii))
      | StyleBall =>
          (case x of
             ExactRat q =>
               let
                 val pRat = Int.min (BigFloat.maxPrecBits, Int.max (128, Int.+ (Int.quot (Int.* (digits, 333), 100), 64)))
               in
                 prettyBallDoc (digits, RealBall.fromRational pRat q, ascii)
               end
           | LazyBall _ =>
               prettyBallDoc (digits, evalForStyleBall (digits, maxBits, x), ascii))
    end

  (* ---- Arithmetic ---- *)

  fun add (x : t, y : t) : t =
    case (x, y) of
      (ExactRat q1, ExactRat q2) => ExactRat (Rational.+ (q1, q2))
    | _ => mkBinary RealBall.add (x, y)

  fun sub (x : t, y : t) : t =
    case (x, y) of
      (ExactRat q1, ExactRat q2) => ExactRat (Rational.- (q1, q2))
    | _ => mkBinary RealBall.sub (x, y)

  fun mul (x : t, y : t) : t =
    case (x, y) of
      (ExactRat q1, ExactRat q2) => ExactRat (Rational.* (q1, q2))
    | _ => mkBinary RealBall.mul (x, y)

  fun divide (x : t, y : t) : t =
    case (x, y) of
      (_, ExactRat q2) =>
        if Rational.isZero q2 then
          MathError.raiseError (MathError.DivByZero, "RealInf./", "division by zero")
        else
          (case x of
             ExactRat q1 => ExactRat (Rational./ (q1, q2))
           | _ => mkBinary RealBall.divide (x, y))
    | _ => mkBinary RealBall.divide (x, y)

  fun neg (x : t) : t =
    case x of
      ExactRat q => ExactRat (Rational.~ q)
    | _ => mkUnary (fn _ => RealBall.neg) x

  fun abs (x : t) : t =
    case x of
      ExactRat q => ExactRat (Rational.abs q)
    | _ => mkUnary (fn _ => RealBall.abs) x

  fun inv (x : t) : t =
    case x of
      ExactRat q =>
        if Rational.isZero q then
          MathError.raiseError (MathError.DivByZero, "RealInf.inv", "division by zero")
        else ExactRat (Rational.inv q)
    | _ => mkUnary RealBall.inv x

  fun sqr (x : t) : t =
    case x of
      ExactRat q => ExactRat (Rational.* (q, q))
    | _ => mkUnary RealBall.sqr x

  fun isqrtExact (n : IntInf.int) : IntInf.int option =
    if IntInf.compare (n, z0) = LESS then NONE
    else if IntInf.compare (n, z0) = EQUAL then SOME z0
    else if IntInf.compare (n, z1) = EQUAL then SOME z1
    else
      let
        val b = Int.+ (IntInf.log2 n, 1)
        val x0 = IntInf.<< (z1, Word.fromInt (Int.quot (Int.+ (b, 1), 2)))
        fun newton u =
          let
            val u1 = IntInf.~>> (IntInf.+ (u, IntInf.quot (n, u)), 0w1)
          in
            if IntInf.compare (u1, u) <> LESS then u else newton u1
          end
        val s = newton x0
      in
        if IntInf.compare (IntInf.* (s, s), n) = EQUAL then SOME s else NONE
      end

  fun sqrt (x : t) : t =
    case x of
      ExactRat q =>
        if Rational.sign q < 0 then mkUnary RealBall.sqrt x
        else if Rational.isZero q then zero
        else if Int.<= (ratBits q, maxRatExactBits) then
          (case (isqrtExact (Rational.num q), isqrtExact (Rational.den q)) of
             (SOME sn, SOME sd) => ExactRat (Rational.make (sn, sd))
           | _ => mkUnary RealBall.sqrt x)
        else mkUnary RealBall.sqrt x
    | _ => mkUnary RealBall.sqrt x

  fun cbrt (x : t) : t = mkUnary RealBall.cbrt x

  fun rootN (n : int, x : t) : t =
    if Int.< (n, 1) then
      MathError.raiseError (MathError.Domain, "RealInf.rootN", "root order must be >= 1")
    else if n = 1 then x
    else mkUnary (fn wp => fn b => RealBall.rootN wp (n, b)) x

  fun powInt (x : t, n : IntInf.int) : t =
    if IntInf.compare (n, z0) = EQUAL then one
    else
      case x of
        ExactRat q =>
          if Rational.isZero q then
            if IntInf.compare (n, z0) = LESS then
              MathError.raiseError (MathError.DivByZero, "RealInf.powInt", "zero raised to negative power")
            else zero
          else if q = Rational.one then one
          else if q = Rational.fromInt ~1 then
            if IntInf.compare (IntInf.rem (n, z2), z0) = EQUAL then one else negOne
          else if IntInf.compare (IntInf.abs n, IntInf.fromInt maxRatPowExp) <> GREATER andalso
                  IntInf.compare (IntInf.* (IntInf.abs n, IntInf.fromInt (ratBits q)),
                                  IntInf.fromInt maxRatExactBits) <> GREATER then
            ExactRat (Rational.pow (q, IntInf.toInt n))
          else
            mkUnary (fn wp => fn b => RealBall.powInt wp (b, n)) x
      | _ => mkUnary (fn wp => fn b => RealBall.powInt wp (b, n)) x

  fun pow (x : t, y : t) : t =
    case y of
      ExactRat q =>
        if Rational.isInt q then powInt (x, Rational.num q)
        else mkBinary RealElem.pow (x, y)
    | _ => mkBinary RealElem.pow (x, y)

  fun hypot (x : t, y : t) : t =
    case (x, y) of
      (ExactRat q1, ExactRat q2) =>
        sqrt (ExactRat (Rational.+ (Rational.* (q1, q1), Rational.* (q2, q2))))
    | _ => mkBinary RealBall.hypot (x, y)

  fun min (x : t, y : t) : t =
    case (x, y) of
      (ExactRat q1, ExactRat q2) => if Rational.< (q1, q2) then x else y
    | _ => mkBinary RealBall.min (x, y)

  fun max (x : t, y : t) : t =
    case (x, y) of
      (ExactRat q1, ExactRat q2) => if Rational.> (q1, q2) then x else y
    | _ => mkBinary RealBall.max (x, y)

  fun agm (a : t, b : t) : t = mkBinary RealElem.agm (a, b)

  (* ---- Elementary functions ---- *)

  fun exp (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then one else mkUnary RealElem.exp x
    | _ => mkUnary RealElem.exp x

  fun expm1 (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary RealElem.expm1 x
    | _ => mkUnary RealElem.expm1 x

  fun exp2 (x : t) : t =
    case x of
      ExactRat q =>
        if Rational.isInt q andalso
           IntInf.compare (IntInf.abs (Rational.num q), IntInf.fromInt maxRatPowExp) <> GREATER then
          powInt (fromInt 2, Rational.num q)
        else mkUnary RealElem.exp2 x
    | _ => mkUnary RealElem.exp2 x

  fun exp10 (x : t) : t =
    case x of
      ExactRat q =>
        if Rational.isInt q andalso
           IntInf.compare (IntInf.abs (Rational.num q), IntInf.fromInt 10000) <> GREATER then
          powInt (fromInt 10, Rational.num q)
        else mkUnary RealElem.exp10 x
    | _ => mkUnary RealElem.exp10 x

  fun ln (x : t) : t =
    case x of
      ExactRat q => if q = Rational.one then zero else mkUnary RealElem.ln x
    | _ => mkUnary RealElem.ln x

  fun log1p (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary RealElem.log1p x
    | _ => mkUnary RealElem.log1p x

  fun log2 (x : t) : t =
    case x of
      ExactRat q => if q = Rational.one then zero else mkUnary RealElem.log2 x
    | _ => mkUnary RealElem.log2 x

  fun log10 (x : t) : t =
    case x of
      ExactRat q => if q = Rational.one then zero else mkUnary RealElem.log10 x
    | _ => mkUnary RealElem.log10 x

  fun logBase (b : t, x : t) : t = mkBinary RealElem.logBase (b, x)

  fun sin (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary RealElem.sin x
    | _ => mkUnary RealElem.sin x

  fun cos (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then one else mkUnary RealElem.cos x
    | _ => mkUnary RealElem.cos x

  fun tan (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary RealElem.tan x
    | _ => mkUnary RealElem.tan x

  fun cot (x : t) : t = mkUnary RealElem.cot x
  fun sec (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then one else mkUnary RealElem.sec x
    | _ => mkUnary RealElem.sec x
  fun csc (x : t) : t = mkUnary RealElem.csc x

  fun sinPi (x : t) : t =
    case x of
      ExactRat q =>
        if Rational.isInt q then zero
        else if IntInf.compare (Rational.den q, z2) = EQUAL then
          let val m4 = IntInf.mod (Rational.num q, IntInf.fromInt 4)
          in if IntInf.compare (m4, z1) = EQUAL then one else negOne end
        else mkUnary RealElem.sinPi x
    | _ => mkUnary RealElem.sinPi x

  fun cosPi (x : t) : t =
    case x of
      ExactRat q =>
        if Rational.isInt q then
          if IntInf.compare (IntInf.rem (Rational.num q, z2), z0) = EQUAL then one else negOne
        else if IntInf.compare (Rational.den q, z2) = EQUAL then zero
        else mkUnary RealElem.cosPi x
    | _ => mkUnary RealElem.cosPi x

  fun tanPi (x : t) : t =
    case x of
      ExactRat q => if Rational.isInt q then zero else mkUnary RealElem.tanPi x
    | _ => mkUnary RealElem.tanPi x

  fun sinc (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then one else mkUnary RealElem.sinc x
    | _ => mkUnary RealElem.sinc x

  fun sincPi (x : t) : t =
    case x of
      ExactRat q =>
        if Rational.isZero q then one
        else if Rational.isInt q then zero
        else mkUnary RealElem.sincPi x
    | _ => mkUnary RealElem.sincPi x

  fun asin (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary RealElem.asin x
    | _ => mkUnary RealElem.asin x

  fun acos (x : t) : t =
    case x of
      ExactRat q => if q = Rational.one then zero else mkUnary RealElem.acos x
    | _ => mkUnary RealElem.acos x

  fun atan (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary RealElem.atan x
    | _ => mkUnary RealElem.atan x

  fun atan2 (y : t, x : t) : t = mkBinary RealElem.atan2 (y, x)
  fun acot (x : t) : t = mkUnary RealElem.acot x
  fun asec (x : t) : t = mkUnary RealElem.asec x
  fun acsc (x : t) : t = mkUnary RealElem.acsc x

  fun sinh (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary RealElem.sinh x
    | _ => mkUnary RealElem.sinh x

  fun cosh (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then one else mkUnary RealElem.cosh x
    | _ => mkUnary RealElem.cosh x

  fun tanh (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary RealElem.tanh x
    | _ => mkUnary RealElem.tanh x

  fun coth (x : t) : t = mkUnary RealElem.coth x
  fun sech (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then one else mkUnary RealElem.sech x
    | _ => mkUnary RealElem.sech x
  fun csch (x : t) : t = mkUnary RealElem.csch x

  fun asinh (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary RealElem.asinh x
    | _ => mkUnary RealElem.asinh x

  fun acosh (x : t) : t =
    case x of
      ExactRat q => if q = Rational.one then zero else mkUnary RealElem.acosh x
    | _ => mkUnary RealElem.acosh x

  fun atanh (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary RealElem.atanh x
    | _ => mkUnary RealElem.atanh x

  fun acoth (x : t) : t = mkUnary RealElem.acoth x
  fun asech (x : t) : t =
    case x of
      ExactRat q => if q = Rational.one then zero else mkUnary RealElem.asech x
    | _ => mkUnary RealElem.asech x
  fun acsch (x : t) : t = mkUnary RealElem.acsch x

  (* ---- Special functions ---- *)

  fun gamma (x : t) : t = mkUnary SpecialBall.gammaReal x
  fun rgamma (x : t) : t = mkUnary SpecialBall.rgammaReal x
  fun lgamma (x : t) : t = mkUnary SpecialBall.lgammaReal x
  fun digamma (x : t) : t = mkUnary SpecialBall.digammaReal x
  fun polygamma (n : int, x : t) : t =
    if Int.< (n, 0) then
      MathError.raiseError (MathError.Domain, "RealInf.polygamma", "order must be non-negative")
    else mkUnary (fn wp => fn b => SpecialBall.polygammaReal wp (n, b)) x

  fun beta (a : t, b : t) : t = mkBinary SpecialBall.betaReal (a, b)
  fun lbeta (a : t, b : t) : t = mkBinary SpecialBall.lbetaReal (a, b)

  fun factTree (lo : int, hi : int) : IntInf.int =
    if Int.> (lo, hi) then z1
    else if lo = hi then IntInf.fromInt lo
    else
      let val m = Int.+ (lo, Int.quot (Int.- (hi, lo), 2))
      in IntInf.* (factTree (lo, m), factTree (Int.+ (m, 1), hi)) end

  fun factorial (n : int) : t =
    if Int.< (n, 0) then
      MathError.raiseError (MathError.Domain, "RealInf.factorial", "n must be non-negative")
    else if Int.<= (n, maxFactExactN) then ExactRat (Rational.fromIntInf (factTree (2, n)))
    else mkLeaf (fn wp => SpecialBall.factorial wp n)

  fun risingFactorial (x : t, n : int) : t =
    if n = 0 then one
    else
      case x of
        ExactRat q =>
          if Int.> (n, 0) andalso Int.<= (n, 500) andalso Int.<= (ratBits q, 4096) then
            let
              fun prod (k, acc) =
                if Int.>= (k, n) then acc
                else prod (Int.+ (k, 1), Rational.* (acc, Rational.+ (q, Rational.fromInt k)))
            in
              ExactRat (prod (0, Rational.one))
            end
          else mkUnary (fn wp => fn b => SpecialBall.risingFactorialReal wp (b, n)) x
      | _ => mkUnary (fn wp => fn b => SpecialBall.risingFactorialReal wp (b, n)) x

  fun binomial (x : t, k : int) : t =
    if Int.< (k, 0) then
      MathError.raiseError (MathError.Domain, "RealInf.binomial", "k must be non-negative")
    else if k = 0 then one
    else
      case x of
        ExactRat q =>
          if Int.<= (k, 500) andalso Int.<= (ratBits q, 4096) then
            let
              fun prod (i, acc) =
                if Int.>= (i, k) then acc
                else
                  let
                    val term = Rational./ (Rational.- (q, Rational.fromInt i), Rational.fromInt (Int.+ (i, 1)))
                  in
                    prod (Int.+ (i, 1), Rational.* (acc, term))
                  end
            in
              ExactRat (prod (0, Rational.one))
            end
          else mkUnary (fn wp => fn b => SpecialBall.binomialReal wp (b, k)) x
      | _ => mkUnary (fn wp => fn b => SpecialBall.binomialReal wp (b, k)) x

  fun lowerGamma (s : t, x : t) : t = mkBinary SpecialBall.lowerGammaReal (s, x)
  fun upperGamma (s : t, x : t) : t = mkBinary SpecialBall.upperGammaReal (s, x)
  fun regGammaP (a : t, x : t) : t = mkBinary SpecialBall.regGammaP (a, x)
  fun regGammaQ (a : t, x : t) : t = mkBinary SpecialBall.regGammaQ (a, x)
  fun regBetaI (a : t, b : t, x : t) : t = mkTernary SpecialBall.regBetaI (a, b, x)

  fun erf (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary SpecialBall.erfReal x
    | _ => mkUnary SpecialBall.erfReal x

  fun erfc (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then one else mkUnary SpecialBall.erfcReal x
    | _ => mkUnary SpecialBall.erfcReal x

  fun erfi (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary SpecialBall.erfiReal x
    | _ => mkUnary SpecialBall.erfiReal x

  fun erfinv (y : t) : t =
    case y of
      ExactRat q => if Rational.isZero q then zero else mkUnary SpecialBall.erfinv y
    | _ => mkUnary SpecialBall.erfinv y

  fun erfcinv (y : t) : t =
    case y of
      ExactRat q => if q = Rational.one then zero else mkUnary SpecialBall.erfcinv y
    | _ => mkUnary SpecialBall.erfcinv y

  fun fresnelS (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary SpecialBall.fresnelS x
    | _ => mkUnary SpecialBall.fresnelS x

  fun fresnelC (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary SpecialBall.fresnelC x
    | _ => mkUnary SpecialBall.fresnelC x

  fun expIntEi (x : t) : t = mkUnary SpecialBall.expIntEi x
  fun logIntLi (x : t) : t = mkUnary SpecialBall.logIntLi x
  fun sinIntSi (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary SpecialBall.sinIntSi x
    | _ => mkUnary SpecialBall.sinIntSi x
  fun cosIntCi (x : t) : t = mkUnary SpecialBall.cosIntCi x
  fun sinhIntShi (x : t) : t =
    case x of
      ExactRat q => if Rational.isZero q then zero else mkUnary SpecialBall.sinhIntShi x
    | _ => mkUnary SpecialBall.sinhIntShi x
  fun coshIntChi (x : t) : t = mkUnary SpecialBall.coshIntChi x

  fun zeta (s : t) : t = mkUnary SpecialBall.zetaReal s
  fun hurwitzZeta (s : t, a : t) : t = mkBinary SpecialBall.hurwitzZetaReal (s, a)
  fun dirichletEta (s : t) : t = mkUnary SpecialBall.dirichletEtaReal s
  fun polylog (s : t, x : t) : t = mkBinary SpecialBall.polylogReal (s, x)
  fun clausen (x : t) : t = mkUnary SpecialBall.clausen x

  fun besselJ (nu : t, x : t) : t = mkBinary SpecialBall.besselJReal (nu, x)
  fun besselY (nu : t, x : t) : t = mkBinary SpecialBall.besselYReal (nu, x)
  fun besselI (nu : t, x : t) : t = mkBinary SpecialBall.besselIReal (nu, x)
  fun besselK (nu : t, x : t) : t = mkBinary SpecialBall.besselKReal (nu, x)

  fun airyAi (x : t) : t = mkUnary SpecialBall.airyAiReal x
  fun airyBi (x : t) : t = mkUnary SpecialBall.airyBiReal x
  fun airyAiPrime (x : t) : t = mkUnary SpecialBall.airyAiPrimeReal x
  fun airyBiPrime (x : t) : t = mkUnary SpecialBall.airyBiPrimeReal x

  fun chebyshevT (n : int, x : t) : t = mkUnary (fn wp => fn b => SpecialBall.chebyshevT wp (n, b)) x
  fun chebyshevU (n : int, x : t) : t = mkUnary (fn wp => fn b => SpecialBall.chebyshevU wp (n, b)) x
  fun legendreP (n : int, x : t) : t = mkUnary (fn wp => fn b => SpecialBall.legendreP wp (n, b)) x
  fun legendreQ (n : int, x : t) : t = mkUnary (fn wp => fn b => SpecialBall.legendreQ wp (n, b)) x
  fun hermiteH (n : int, x : t) : t = mkUnary (fn wp => fn b => SpecialBall.hermiteH wp (n, b)) x
  fun laguerreL (n : int, alpha : t, x : t) : t =
    mkBinary (fn wp => fn (a, b) => SpecialBall.laguerreL wp (n, a, b)) (alpha, x)
  fun jacobiP (n : int, alpha : t, beta : t, x : t) : t =
    mkTernary (fn wp => fn (a, b, c) => SpecialBall.jacobiP wp (n, a, b, c)) (alpha, beta, x)
  fun gegenbauerC (n : int, lambda : t, x : t) : t =
    mkBinary (fn wp => fn (l, b) => SpecialBall.gegenbauerC wp (n, l, b)) (lambda, x)

  fun ellipticK (m : t) : t =
    mkUnary (fn wp => fn b =>
      if RealBall.lt (b, RealBall.one) <> RealBall.SurelyTrue then RealBall.indeterminate
      else ComplexBall.re (SpecialBall.ellipticK wp (ComplexBall.fromRealBall b))) m
  fun ellipticE (m : t) : t =
    mkUnary (fn wp => fn b =>
      if RealBall.le (b, RealBall.one) <> RealBall.SurelyTrue then RealBall.indeterminate
      else ComplexBall.re (SpecialBall.ellipticE wp (ComplexBall.fromRealBall b))) m
  fun lambertW (branch : int, x : t) : t =
    mkUnary (fn wp => fn b => SpecialBall.lambertWReal wp (branch, b)) x

  val op + = add
  val op - = sub
  val op * = mul
  val op / = divide
  val ~ = neg
end
