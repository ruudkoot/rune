(* Shallow dynamic GP value model (`PariGen.gen`), immutable GP execution
   context (`PariGen.ctx`), and GP expression text parser/formatter for
   `lib/compat/pari`.

   Pure SML '97 implementation delegating numeric and algebraic conversions
   strictly to `lib/math/*`. *)

structure PariGen :> PARI_GEN =
struct
  type var_name = string

  type ctx = {
    bitPrec : int,
    seriesPrec : int,
    factorProven : bool,
    extraPrimes : IntInf.int list,
    varOrder : var_name list,
    dataCfg : MathData.config,
    budget : MathBudget.t,
    rng : Random.gen
  }

  datatype gen =
      GInt of IntInf.int
    | GReal of RealBall.t
    | GIntMod of Zn.ring * Zn.elem
    | GFrac of Rational.t
    | GFfElt of FiniteField.field * FiniteField.elt
    | GComplex of ComplexBall.t
    | GPadic of Padic.field * Padic.t
    | GQuad of gen * gen * gen
    | GPolMod of var_name * gen * gen
    | GPol of var_name * gen vector
    | GSer of var_name * int * gen vector
    | GRFrac of var_name * gen * gen
    | GQfb of Qfb.t
    | GVec of gen vector
    | GCol of gen vector
    | GMat of gen vector vector
    | GList of gen list
    | GStr of string
    | GVecSmall of int vector
    | GInf of int
    | GMap of (gen * gen) list
    | GClosure of ctx * gen list -> gen
    | GZnStar of ZnStar.group
    | GLData of LSeries.ldata
    | GLTheta of LSeries.theta_data
    | GPrimeCert of Prime.cert
    | GIntNumTab of BallAnalysis.intnum_tab
    | GGaussTab of BallAnalysis.gauss_tab
    | GIntFuncTab of BallAnalysis.intfunc_tab
    | GSumNumTab of BallAnalysis.sumnum_tab
    | GCfTab of BallAnalysis.cf_tab
    | GGammaMellin of SpecialBall.gamma_mellin_data
    | GIsomData of Lattice.isom_data

  type t = gen

  (* ---- Context management ---- *)

  val defaultCtx : ctx = {
    bitPrec = 128,
    seriesPrec = 16,
    factorProven = false,
    extraPrimes = [],
    varOrder = ["x", "y", "z", "t"],
    dataCfg = MathData.defaultConfig,
    budget = MathBudget.default,
    rng = Random.fromSeed 0w1
  }

  fun withBitPrec (c : ctx, bits : int) : ctx =
    let
      val _ = MathBudget.checkBits (#budget c, "PariGen.withBitPrec", bits)
    in
      {bitPrec = bits,
       seriesPrec = #seriesPrec c,
       factorProven = #factorProven c,
       extraPrimes = #extraPrimes c,
       varOrder = #varOrder c,
       dataCfg = #dataCfg c,
       budget = #budget c,
       rng = #rng c}
    end

  fun withSeriesPrec (c : ctx, n : int) : ctx =
    let
      val _ = MathBudget.checkSeriesTerms (#budget c, "PariGen.withSeriesPrec", n)
    in
      {bitPrec = #bitPrec c,
       seriesPrec = n,
       factorProven = #factorProven c,
       extraPrimes = #extraPrimes c,
       varOrder = #varOrder c,
       dataCfg = #dataCfg c,
       budget = #budget c,
       rng = #rng c}
    end

  fun withFactorProven (c : ctx, flag : bool) : ctx =
    {bitPrec = #bitPrec c,
     seriesPrec = #seriesPrec c,
     factorProven = flag,
     extraPrimes = #extraPrimes c,
     varOrder = #varOrder c,
     dataCfg = #dataCfg c,
     budget = #budget c,
     rng = #rng c}

  fun withDataDir (c : ctx, dirOpt : string option) : ctx =
    {bitPrec = #bitPrec c,
     seriesPrec = #seriesPrec c,
     factorProven = #factorProven c,
     extraPrimes = #extraPrimes c,
     varOrder = #varOrder c,
     dataCfg = {dataDir = dirOpt, budget = #budget c},
     budget = #budget c,
     rng = #rng c}

  fun withExtraPrimes (c : ctx, ps : IntInf.int list) : ctx =
    {bitPrec = #bitPrec c,
     seriesPrec = #seriesPrec c,
     factorProven = #factorProven c,
     extraPrimes = (#extraPrimes c) @ ps,
     varOrder = #varOrder c,
     dataCfg = #dataCfg c,
     budget = #budget c,
     rng = #rng c}

  fun withSeed (c : ctx, seed : Word64.word) : ctx =
    {bitPrec = #bitPrec c,
     seriesPrec = #seriesPrec c,
     factorProven = #factorProven c,
     extraPrimes = #extraPrimes c,
     varOrder = #varOrder c,
     dataCfg = #dataCfg c,
     budget = #budget c,
     rng = Random.fromSeed seed}

  (* ---- Type inspection ---- *)

  fun typeName (g : gen) : string =
    case g of
        GInt _ => "t_INT"
      | GReal _ => "t_REAL"
      | GIntMod _ => "t_INTMOD"
      | GFrac _ => "t_FRAC"
      | GFfElt _ => "t_FFELT"
      | GComplex _ => "t_COMPLEX"
      | GPadic _ => "t_PADIC"
      | GQuad _ => "t_QUAD"
      | GPolMod _ => "t_POLMOD"
      | GPol _ => "t_POL"
      | GSer _ => "t_SER"
      | GRFrac _ => "t_RFRAC"
      | GQfb _ => "t_QFB"
      | GVec _ => "t_VEC"
      | GCol _ => "t_COL"
      | GMat _ => "t_MAT"
      | GList _ => "t_LIST"
      | GStr _ => "t_STR"
      | GVecSmall _ => "t_VECSMALL"
      | GInf _ => "t_INFINITY"
      | GMap _ => "t_MAP"
      | GClosure _ => "t_CLOSURE"
      | GZnStar _ => "t_VEC"
      | GLData _ => "t_VEC"
      | GLTheta _ => "t_VEC"
      | GPrimeCert _ => "t_VEC"
      | GIntNumTab _ => "t_VEC"
      | GGaussTab _ => "t_VEC"
      | GIntFuncTab _ => "t_VEC"
      | GSumNumTab _ => "t_VEC"
      | GCfTab _ => "t_VEC"
      | GGammaMellin _ => "t_VEC"
      | GIsomData _ => "t_VEC"

  (* ---- Scalar conversions ---- *)

  fun toIntOpt (g : gen) : IntInf.int option =
    case g of
        GInt n => SOME n
      | _ => NONE

  fun toRatOpt (g : gen) : Rational.t option =
    case g of
        GInt n => SOME (Rational.fromIntInf n)
      | GFrac r => SOME r
      | _ => NONE

  fun toRealBall (c : ctx, g : gen) : RealBall.t =
    case g of
        GInt n => RealBall.fromIntInf n
      | GFrac r => RealBall.fromRational (#bitPrec c) r
      | GReal x => x
      | GComplex z =>
          if ComplexBall.isReal z then ComplexBall.re z
          else MathError.raiseError (MathError.Domain, "PariGen.toRealBall",
                                     "complex value has nonzero imaginary part")
      | GInf s => if s >= 0 then RealBall.posInf else RealBall.negInf
      | _ => MathError.raiseError (MathError.Domain, "PariGen.toRealBall",
                                   "expected real numeric gen")

  fun toComplexBall (c : ctx, g : gen) : ComplexBall.t =
    case g of
        GComplex z => z
      | GInt n => ComplexBall.fromIntInf n
      | GFrac r => ComplexBall.fromRational (#bitPrec c) r
      | GReal x => ComplexBall.fromRealBall x
      | _ => MathError.raiseError (MathError.Domain, "PariGen.toComplexBall",
                                   "expected complex numeric gen")

  (* ---- Mathematical equality ---- *)

  fun isZeroGen (g : gen) : bool =
    case g of
        GInt n => n = IntInf.fromInt 0
      | GFrac r => Rational.isZero r
      | GReal x => RealBall.isZero x
      | GComplex z => ComplexBall.isZero z
      | GIntMod (_, e) => Zn.isZero e
      | GFfElt (_, e) => FiniteField.isZero e
      | GPadic (_, x) => Padic.isZero x
      | GQuad (_, a, b) => isZeroGen a andalso isZeroGen b
      | GPolMod (_, p, _) => isZeroGen p
      | GPol (_, cs) => Vector.foldl (fn (a, acc) => acc andalso isZeroGen a) true cs
      | GRFrac (_, n, _) => isZeroGen n
      | _ => false

  fun normalizeSerCoeffs (valn : int, cs : gen vector) : int * gen vector =
    let
      val n = Vector.length cs
      fun firstNz i =
        if i >= n then n
        else if isZeroGen (Vector.sub (cs, i)) then firstNz (i + 1)
        else i
      val k = firstNz 0
    in
      if k = 0 then (valn, cs)
      else (valn + k, Vector.tabulate (n - k, fn i => Vector.sub (cs, i + k)))
    end

  fun ballEqual (a : RealBall.t, b : RealBall.t) : bool =
    case RealBall.eq (a, b) of
        RealBall.SurelyTrue => true
      | RealBall.SurelyFalse => false
      | RealBall.Unknown =>
          BigFloat.same (RealBall.mid a, RealBall.mid b)
          andalso Mag.compare (RealBall.rad a, RealBall.rad b) = EQUAL

  fun cballEqual (a : ComplexBall.t, b : ComplexBall.t) : bool =
    ballEqual (ComplexBall.re a, ComplexBall.re b)
    andalso ballEqual (ComplexBall.im a, ComplexBall.im b)

  fun vecEqual (a : gen vector, b : gen vector) : bool =
    Vector.length a = Vector.length b
    andalso let
      val n = Vector.length a
      fun loop i =
        if i >= n then true
        else equal (Vector.sub (a, i), Vector.sub (b, i)) andalso loop (i + 1)
    in
      loop 0
    end

  and polyVecEqual (a : gen vector, b : gen vector) : bool =
    let
      fun effLen v =
        let
          fun loop i =
            if i < 0 then 0
            else if isZeroGen (Vector.sub (v, i)) then loop (i - 1)
            else i + 1
        in
          loop (Vector.length v - 1)
        end
      val la = effLen a
      val lb = effLen b
      fun loop i =
        if i >= la then true
        else equal (Vector.sub (a, i), Vector.sub (b, i)) andalso loop (i + 1)
    in
      la = lb andalso loop 0
    end

  and equal (a : gen, b : gen) : bool =
    case (a, b) of
        (GInt x, GInt y) => x = y
      | (GFrac x, GFrac y) => x = y
      | (GInt x, GFrac y) => Rational.fromIntInf x = y
      | (GFrac x, GInt y) => x = Rational.fromIntInf y
      | (GReal x, GReal y) => ballEqual (x, y)
      | (GInt x, GReal y) => ballEqual (RealBall.fromIntInf x, y)
      | (GReal x, GInt y) => ballEqual (x, RealBall.fromIntInf y)
      | (GComplex x, GComplex y) => cballEqual (x, y)
      | (GComplex z, GReal x) =>
          ComplexBall.isReal z andalso ballEqual (ComplexBall.re z, x)
      | (GReal x, GComplex z) =>
          ComplexBall.isReal z andalso ballEqual (x, ComplexBall.re z)
      | (GComplex z, GInt x) =>
          ComplexBall.isReal z andalso ballEqual (ComplexBall.re z, RealBall.fromIntInf x)
      | (GInt x, GComplex z) =>
          ComplexBall.isReal z andalso ballEqual (RealBall.fromIntInf x, ComplexBall.re z)
      | (GIntMod (r1, e1), GIntMod (r2, e2)) =>
          Zn.modulus r1 = Zn.modulus r2 andalso Zn.lift e1 = Zn.lift e2
      | (GFfElt (f1, e1), GFfElt (f2, e2)) =>
          FiniteField.prime f1 = FiniteField.prime f2
          andalso FiniteField.modulusPoly f1 = FiniteField.modulusPoly f2
          andalso FiniteField.toCoeffs (f1, e1) = FiniteField.toCoeffs (f2, e2)
      | (GPadic (f1, x1), GPadic (f2, x2)) =>
          Padic.prime f1 = Padic.prime f2 andalso x1 = x2
      | (GQuad (p1, a1, b1), GQuad (p2, a2, b2)) =>
          equal (p1, p2) andalso equal (a1, a2) andalso equal (b1, b2)
      | (GPolMod (v1, p1, m1), GPolMod (v2, p2, m2)) =>
          v1 = v2 andalso equal (p1, p2) andalso equal (m1, m2)
      | (GPol (v1, c1), GPol (v2, c2)) =>
          (v1 = v2 orelse (polyVecEqual (c1, (Vector.fromList [])) andalso polyVecEqual (c2, (Vector.fromList []))))
          andalso polyVecEqual (c1, c2)
      | (GSer (v1, val1, c1), GSer (v2, val2, c2)) =>
          let
            val (nv1, nc1) = normalizeSerCoeffs (val1, c1)
            val (nv2, nc2) = normalizeSerCoeffs (val2, c2)
          in
            v1 = v2 andalso nv1 = nv2 andalso vecEqual (nc1, nc2)
          end
      | (GRFrac (v1, n1, d1), GRFrac (v2, n2, d2)) =>
          v1 = v2 andalso equal (n1, n2) andalso equal (d1, d2)
      | (GQfb q1, GQfb q2) => q1 = q2
      | (GVec v1, GVec v2) => vecEqual (v1, v2)
      | (GCol v1, GCol v2) => vecEqual (v1, v2)
      | (GMat m1, GMat m2) =>
          Vector.length m1 = Vector.length m2
          andalso let
            val r = Vector.length m1
            fun loop i =
              if i >= r then true
              else vecEqual (Vector.sub (m1, i), Vector.sub (m2, i)) andalso loop (i + 1)
          in
            loop 0
          end
      | (GList l1, GList l2) =>
          List.length l1 = List.length l2
          andalso ListPair.all equal (l1, l2)
      | (GStr s1, GStr s2) => s1 = s2
      | (GVecSmall v1, GVecSmall v2) => v1 = v2
      | (GInf s1, GInf s2) => (s1 >= 0) = (s2 >= 0)
      | (GMap m1, GMap m2) =>
          List.length m1 = List.length m2
          andalso List.all (fn (k1, v1) =>
            List.exists (fn (k2, v2) => equal (k1, k2) andalso equal (v1, v2)) m2) m1
          andalso List.all (fn (k2, v2) =>
            List.exists (fn (k1, v1) => equal (k1, k2) andalso equal (v1, v2)) m1) m2
      | (GZnStar g1, GZnStar g2) => ZnStar.modulus g1 = ZnStar.modulus g2
      | (GPrimeCert c1, GPrimeCert c2) =>
          Prime.certifiedPrime c1 = Prime.certifiedPrime c2
      | _ => false

  (* ---- Canonical GP formatting ---- *)

  fun fmtIntInf (n : IntInf.int) : string =
    if n < IntInf.fromInt 0 then "-" ^ IntInf.toString (IntInf.~ n)
    else IntInf.toString n

  fun fmtInt (n : int) : string = fmtIntInf (IntInf.fromInt n)

  fun decDigitsFromBits (bits : int) : int =
    let
      val d = IntInf.toInt (IntInf.quot (IntInf.* (IntInf.fromInt bits, IntInf.fromInt 30103),
                                         IntInf.fromInt 100000)) + 1
    in
      if d < 1 then 1 else d
    end

  fun hasDecimalOrExp (s : string) : bool =
    CharVector.exists (fn ch => ch = #"." orelse ch = #"e" orelse ch = #"E") s

  fun fmtRealBall (c : ctx, x : RealBall.t) : string =
    if not (RealBall.isFinite x) then
      let val m = RealBall.mid x
      in if BigFloat.isNan m orelse BigFloat.isFinite m then "NaN"
         else if BigFloat.sign m >= 0 then "+oo"
         else "-oo"
      end
    else
      let
        val digits = decDigitsFromBits (#bitPrec c)
        val s =
          if RealBall.isExact x orelse RealBall.relAccuracyBits x > 4 then
            RealBall.toString {digits = digits, mode = RealBall.FmtMidpoint} x
          else
            BigFloat.toDecimalString (digits, BigFloat.ToNearestEven, RealBall.mid x)
      in
        if not (hasDecimalOrExp s) then s ^ "."
        else s
      end

  fun escapeStr (s : string) : string =
    let
      val n = String.size s
      fun step i acc =
        if i >= n then String.concat (List.rev acc)
        else
          let
            val ch = String.sub (s, i)
            val piece =
              case ch of
                  #"\"" => "\\\""
                | #"\\" => "\\\\"
                | #"\n" => "\\n"
                | #"\t" => "\\t"
                | #"\r" => "\\r"
                | _ => String.str ch
          in
            step (i + 1) (piece :: acc)
          end
    in
      "\"" ^ step 0 [] ^ "\""
    end

  fun isSimpleTerm (g : gen) : bool =
    case g of
        GInt _ => true
      | GFrac _ => true
      | GReal _ => true
      | GIntMod _ => true
      | _ => false

  fun isOneGen (g : gen) : bool =
    case g of
        GInt n => n = IntInf.fromInt 1
      | GFrac r => r = Rational.one
      | _ => false

  fun isNegOneGen (g : gen) : bool =
    case g of
        GInt n => n = IntInf.fromInt ~1
      | GFrac r => r = Rational.fromInt ~1
      | _ => false

  fun negTermOpt (g : gen) : gen option =
    case g of
        GInt n => if n < IntInf.fromInt 0 then SOME (GInt (IntInf.~ n)) else NONE
      | GFrac r => if Rational.sign r < 0 then SOME (GFrac (Rational.~ r)) else NONE
      | GReal x =>
          if RealBall.isNegative x
             orelse (RealBall.isFinite x andalso BigFloat.sign (RealBall.mid x) < 0)
          then SOME (GReal (RealBall.neg x))
          else NONE
      | _ => NONE

  fun fmtMono (c : ctx, v : var_name, k : int, coeff : gen) : string =
    let
      val varPart =
        if k = 0 then ""
        else if k = 1 then v
        else v ^ "^" ^ fmtInt k
    in
      if k = 0 then formatGen (c, coeff)
      else if isOneGen coeff then varPart
      else if isNegOneGen coeff then "-" ^ varPart
      else if isSimpleTerm coeff then formatGen (c, coeff) ^ "*" ^ varPart
      else "(" ^ formatGen (c, coeff) ^ ")*" ^ varPart
    end

  and fmtPolyTerms (c : ctx, v : var_name, terms : (int * gen) list) : string =
    let
      fun loop [] first acc =
            if first then "0" else String.concat (List.rev acc)
        | loop ((k, coeff) :: rest) first acc =
            if isZeroGen coeff then loop rest first acc
            else if first then
              loop rest false (fmtMono (c, v, k, coeff) :: acc)
            else
              case negTermOpt coeff of
                  SOME posCoeff =>
                    loop rest false ((" - " ^ fmtMono (c, v, k, posCoeff)) :: acc)
                | NONE =>
                    loop rest false ((" + " ^ fmtMono (c, v, k, coeff)) :: acc)
    in
      loop terms true []
    end

  and formatGen (c : ctx, g : gen) : string =
    case g of
        GInt n => fmtIntInf n
      | GFrac r => Rational.toString r
      | GReal x => fmtRealBall (c, x)
      | GIntMod (r, e) =>
          "Mod(" ^ fmtIntInf (Zn.lift e) ^ ", " ^ fmtIntInf (Zn.modulus r) ^ ")"
      | GFfElt (f, e) =>
          FiniteField.toString (f, "a", e)
      | GComplex z =>
          let
            val re = ComplexBall.re z
            val im = ComplexBall.im z
          in
            if RealBall.isZero im then fmtRealBall (c, re)
            else if RealBall.isZero re then
              if ballEqual (im, RealBall.one) then "I"
              else if ballEqual (im, RealBall.negOne) then "-I"
              else fmtRealBall (c, im) ^ "*I"
            else if RealBall.isNegative im
                    orelse (RealBall.isFinite im andalso BigFloat.sign (RealBall.mid im) < 0) then
              let
                val absIm = RealBall.neg im
                val imStr = if ballEqual (absIm, RealBall.one) then "I"
                            else fmtRealBall (c, absIm) ^ "*I"
              in
                fmtRealBall (c, re) ^ " - " ^ imStr
              end
            else
              let
                val imStr = if ballEqual (im, RealBall.one) then "I"
                            else fmtRealBall (c, im) ^ "*I"
              in
                fmtRealBall (c, re) ^ " + " ^ imStr
              end
          end
      | GPadic (f, x) => Padic.toString (f, x)
      | GQuad (p, a, b) =>
          "Quad(" ^ formatGen (c, p) ^ ", " ^ formatGen (c, a) ^ ", " ^ formatGen (c, b) ^ ")"
      | GPolMod (_, p, m) =>
          "Mod(" ^ formatGen (c, p) ^ ", " ^ formatGen (c, m) ^ ")"
      | GPol (v, cs) =>
          let
            val n = Vector.length cs
            fun collect i acc =
              if i >= n then acc
              else collect (i + 1) ((i, Vector.sub (cs, i)) :: acc)
            val desc = collect 0 []
          in
            fmtPolyTerms (c, v, desc)
          end
      | GSer (v, valn, cs) =>
          let
            val n = Vector.length cs
            val endDeg = valn + n
            fun collect i acc =
              if i >= n then List.rev acc
              else collect (i + 1) ((valn + i, Vector.sub (cs, i)) :: acc)
            val terms = collect 0 []
            val body = fmtPolyTerms (c, v, terms)
            val oTerm = "O(" ^ v ^ "^" ^ fmtInt endDeg ^ ")"
          in
            if body = "0" then oTerm
            else body ^ " + " ^ oTerm
          end
      | GRFrac (_, num, den) =>
          "(" ^ formatGen (c, num) ^ ")/(" ^ formatGen (c, den) ^ ")"
      | GQfb q =>
          let
            val (a, b, cq) = Qfb.coeffs q
          in
            "Qfb(" ^ fmtIntInf a ^ ", " ^ fmtIntInf b ^ ", " ^ fmtIntInf cq ^ ")"
          end
      | GVec v =>
          "[" ^ String.concatWith ", "
                  (List.tabulate (Vector.length v, fn i => formatGen (c, Vector.sub (v, i)))) ^ "]"
      | GCol v =>
          "[" ^ String.concatWith ", "
                  (List.tabulate (Vector.length v, fn i => formatGen (c, Vector.sub (v, i)))) ^ "]~"
      | GMat m =>
          let
            val nr = Vector.length m
          in
            if nr = 0 then "Mat([])"
            else if Vector.length (Vector.sub (m, 0)) = 0 then "[;]"
            else if nr = 1 then
              let
                val row0 = Vector.sub (m, 0)
              in
                "Mat([" ^ String.concatWith ", "
                            (List.tabulate (Vector.length row0, fn j => formatGen (c, Vector.sub (row0, j)))) ^ "])"
              end
            else
              "[" ^ String.concatWith "; "
                      (List.tabulate (nr, fn i =>
                         let
                           val row = Vector.sub (m, i)
                         in
                           String.concatWith ", "
                             (List.tabulate (Vector.length row, fn j => formatGen (c, Vector.sub (row, j))))
                         end)) ^ "]"
          end
      | GList xs =>
          "List([" ^ String.concatWith ", " (List.map (fn x => formatGen (c, x)) xs) ^ "])"
      | GStr s => escapeStr s
      | GVecSmall v =>
          "Vecsmall([" ^ String.concatWith ", "
                           (List.tabulate (Vector.length v, fn i => fmtInt (Vector.sub (v, i)))) ^ "])"
      | GInf s => if s >= 0 then "+oo" else "-oo"
      | GMap entries =>
          (case entries of
               [] => "Map([])"
             | [(k, v)] =>
                 "Map(Mat([" ^ formatGen (c, k) ^ ", " ^ formatGen (c, v) ^ "]))"
             | _ =>
                 "Map([" ^ String.concatWith "; "
                             (List.map (fn (k, v) => formatGen (c, k) ^ ", " ^ formatGen (c, v)) entries) ^ "])")
      | GClosure _ => "<closure>"
      | GZnStar g => "znstar(" ^ fmtIntInf (ZnStar.modulus g) ^ ")"
      | GLData _ => "<ldata>"
      | GLTheta _ => "<ltheta>"
      | GPrimeCert cert => "primecert(" ^ fmtIntInf (Prime.certifiedPrime cert) ^ ")"
      | GIntNumTab _ => "<intnum_tab>"
      | GGaussTab _ => "<gauss_tab>"
      | GIntFuncTab _ => "<intfunc_tab>"
      | GSumNumTab _ => "<sumnum_tab>"
      | GCfTab _ => "<cf_tab>"
      | GGammaMellin _ => "<gamma_mellin>"
      | GIsomData _ => "<isom_data>"

  (* ---- GP expression literal parser ---- *)

  datatype tok =
      TInt of IntInf.int
    | TReal of string
    | TStr of string
    | TIdent of string
    | TPlus
    | TMinus
    | TStar
    | TSlash
    | TBackslash
    | TPercent
    | TCaret
    | TLt
    | TLe
    | TGt
    | TGe
    | TEqEq
    | TNeq
    | TLBracket
    | TRBracket
    | TLParen
    | TRParen
    | TComma
    | TSemi
    | TTilde
    | TEOF

  fun tokenize (s : string) : tok list =
    let
      val n = String.size s
      fun isDigit ch = ch >= #"0" andalso ch <= #"9"
      fun isAlpha ch = (ch >= #"a" andalso ch <= #"z")
                       orelse (ch >= #"A" andalso ch <= #"Z")
                       orelse ch = #"_"
      fun isAlnum ch = isAlpha ch orelse isDigit ch
      fun skipSpace i =
        if i < n andalso (String.sub (s, i) = #" "
                          orelse String.sub (s, i) = #"\t"
                          orelse String.sub (s, i) = #"\n"
                          orelse String.sub (s, i) = #"\r")
        then skipSpace (i + 1)
        else i
      fun readDigits i =
        if i < n andalso isDigit (String.sub (s, i)) then readDigits (i + 1) else i
      fun readIdent i =
        if i < n andalso isAlnum (String.sub (s, i)) then readIdent (i + 1) else i
      fun readString i acc =
        if i >= n then
          MathError.raiseError (MathError.Domain, "PariGen.parseGen", "unterminated string literal")
        else
          let
            val ch = String.sub (s, i)
          in
            if ch = #"\"" then (String.concat (List.rev acc), i + 1)
            else if ch = #"\\" then
              if i + 1 >= n then
                MathError.raiseError (MathError.Domain, "PariGen.parseGen", "unterminated escape")
              else
                let
                  val esc = String.sub (s, i + 1)
                  val rep =
                    case esc of
                        #"n" => "\n"
                      | #"t" => "\t"
                      | #"r" => "\r"
                      | #"\"" => "\""
                      | #"\\" => "\\"
                      | _ => String.str esc
                in
                  readString (i + 2) (rep :: acc)
                end
            else readString (i + 1) (String.str ch :: acc)
          end
      fun loop i acc =
        let
          val i = skipSpace i
        in
          if i >= n then List.rev (TEOF :: acc)
          else
            let
              val ch = String.sub (s, i)
            in
              case ch of
                  #"+" => loop (i + 1) (TPlus :: acc)
                | #"-" => loop (i + 1) (TMinus :: acc)
                | #"*" => loop (i + 1) (TStar :: acc)
                | #"/" => loop (i + 1) (TSlash :: acc)
                | #"\\" => loop (i + 1) (TBackslash :: acc)
                | #"%" => loop (i + 1) (TPercent :: acc)
                | #"^" => loop (i + 1) (TCaret :: acc)
                | #"<" =>
                    if i + 1 < n andalso String.sub (s, i + 1) = #"=" then loop (i + 2) (TLe :: acc)
                    else loop (i + 1) (TLt :: acc)
                | #">" =>
                    if i + 1 < n andalso String.sub (s, i + 1) = #"=" then loop (i + 2) (TGe :: acc)
                    else loop (i + 1) (TGt :: acc)
                | #"=" =>
                    if i + 1 < n andalso String.sub (s, i + 1) = #"=" then loop (i + 2) (TEqEq :: acc)
                    else MathError.raiseError (MathError.Domain, "PariGen.parseGen", "unexpected '=' in GP input")
                | #"!" =>
                    if i + 1 < n andalso String.sub (s, i + 1) = #"=" then loop (i + 2) (TNeq :: acc)
                    else MathError.raiseError (MathError.Domain, "PariGen.parseGen", "unexpected '!' in GP input")
                | #"[" => loop (i + 1) (TLBracket :: acc)
                | #"]" => loop (i + 1) (TRBracket :: acc)
                | #"(" => loop (i + 1) (TLParen :: acc)
                | #")" => loop (i + 1) (TRParen :: acc)
                | #"," => loop (i + 1) (TComma :: acc)
                | #";" => loop (i + 1) (TSemi :: acc)
                | #"~" => loop (i + 1) (TTilde :: acc)
                | #"\"" =>
                    let
                      val (str, nextI) = readString (i + 1) []
                    in
                      loop nextI (TStr str :: acc)
                    end
                | _ =>
                    if isDigit ch orelse ch = #"." then
                      let
                        val j0 = readDigits i
                        val hasDot = j0 < n andalso String.sub (s, j0) = #"."
                        val j1 = if hasDot then readDigits (j0 + 1) else j0
                        (* Handle optional exponent including PARI's "1.5 E-5" or "1.5e-5" *)
                        val jSp =
                          if hasDot andalso j1 < n andalso String.sub (s, j1) = #" "
                             andalso j1 + 1 < n
                             andalso (String.sub (s, j1 + 1) = #"e" orelse String.sub (s, j1 + 1) = #"E")
                          then j1 + 1
                          else j1
                        val hasExp = jSp < n andalso (String.sub (s, jSp) = #"e" orelse String.sub (s, jSp) = #"E")
                      in
                        if hasDot orelse hasExp then
                          let
                            val j2 = if hasExp then
                                       let
                                         val k = jSp + 1
                                         val k1 = if k < n andalso (String.sub (s, k) = #"+" orelse String.sub (s, k) = #"-")
                                                  then k + 1 else k
                                         val k2 = readDigits k1
                                       in
                                         if k2 = k1 then
                                           MathError.raiseError (MathError.Domain, "PariGen.parseGen", "malformed exponent")
                                         else k2
                                       end
                                     else j1
                            val raw = String.substring (s, i, j2 - i)
                            (* Strip internal space before E if present *)
                            val clean = String.translate (fn c => if c = #" " then "" else String.str c) raw
                          in
                            loop j2 (TReal clean :: acc)
                          end
                        else
                          let
                            val numStr = String.substring (s, i, j0 - i)
                          in
                            case IntInf.fromString numStr of
                                SOME iv => loop j0 (TInt iv :: acc)
                              | NONE => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "bad integer")
                          end
                      end
                    else if isAlpha ch then
                      let
                        val j = readIdent i
                        val id = String.substring (s, i, j - i)
                      in
                        loop j (TIdent id :: acc)
                      end
                    else
                      MathError.raiseError (MathError.Domain, "PariGen.parseGen",
                                            "unexpected character in GP input: " ^ String.str ch)
            end
        end
    in
      loop 0 []
    end

  (* Lightweight arithmetic over parsed gen values for GP literal expressions *)

  fun safeSmallInt (oper : string, n : IntInf.int) : int =
    IntInf.toInt n
    handle Overflow => MathError.raiseError (MathError.Domain, oper, "integer out of small int range")

  fun trimPol (cs : gen vector) : gen vector =
    let
      fun findLast i =
        if i < 0 then 0
        else if isZeroGen (Vector.sub (cs, i)) then findLast (i - 1)
        else i + 1
      val len = findLast (Vector.length cs - 1)
    in
      if len = Vector.length cs then cs
      else Vector.tabulate (len, fn i => Vector.sub (cs, i))
    end

  fun monomialDenOpt (g : gen) : (var_name * int * gen) option =
    case g of
        GPol (v, cs) =>
          let
            val n = Vector.length cs
            fun allZeroBefore i =
              if i >= n - 1 then true
              else isZeroGen (Vector.sub (cs, i)) andalso allZeroBefore (i + 1)
          in
            if n >= 1 andalso not (isZeroGen (Vector.sub (cs, n - 1))) andalso allZeroBefore 0 then
              SOME (v, n - 1, Vector.sub (cs, n - 1))
            else NONE
          end
      | _ => NONE

  fun padicFromIntAtAbs (f : Padic.field, n : IntInf.int, absP : int) : Padic.t =
    if n = IntInf.fromInt 0 then Padic.zero (f, absP)
    else
      case MathBits.valuation (n, Padic.prime f) of
          NONE => Padic.zero (f, absP)
        | SOME (v, _) =>
            let val rel = absP - v
            in if rel < 1 then Padic.zero (f, absP) else Padic.fromInt (f, n, rel) end

  fun padicFromRatAtAbs (f : Padic.field, q : Rational.t, absP : int) : Padic.t =
    if Rational.isZero q then Padic.zero (f, absP)
    else
      let
        val p = Padic.prime f
        val vn = case MathBits.valuation (Rational.num q, p) of SOME (v, _) => v | NONE => absP
        val vd = case MathBits.valuation (Rational.den q, p) of SOME (v, _) => v | NONE => 0
        val rel = absP - (vn - vd)
      in
        if rel < 1 then Padic.zero (f, absP)
        else Padic.fromRat (f, q, rel)
      end

  fun padicMulInt (f : Padic.field, x : Padic.t, n : IntInf.int) : gen =
    if n = IntInf.fromInt 0 then GInt (IntInf.fromInt 0)
    else if Padic.isZero x then
      let
        val vn = case MathBits.valuation (n, Padic.prime f) of SOME (v, _) => v | NONE => 0
      in
        GPadic (f, Padic.zero (f, Padic.valuation x + vn))
      end
    else
      GPadic (f, Padic.mul (f, x, Padic.fromInt (f, n, Int.max (1, Padic.relPrec x))))

  fun padicMulRat (f : Padic.field, x : Padic.t, q : Rational.t) : gen =
    if Rational.isZero q then GInt (IntInf.fromInt 0)
    else if Padic.isZero x then
      let
        val p = Padic.prime f
        val vn = case MathBits.valuation (Rational.num q, p) of SOME (v, _) => v | NONE => 0
        val vd = case MathBits.valuation (Rational.den q, p) of SOME (v, _) => v | NONE => 0
      in
        GPadic (f, Padic.zero (f, Padic.valuation x + vn - vd))
      end
    else
      GPadic (f, Padic.mul (f, x, Padic.fromRat (f, q, Int.max (1, Padic.relPrec x))))

  fun padicDivInt (f : Padic.field, x : Padic.t, n : IntInf.int) : gen =
    if n = IntInf.fromInt 0 then
      MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
    else if Padic.isZero x then
      let
        val vn = case MathBits.valuation (n, Padic.prime f) of SOME (v, _) => v | NONE => 0
      in
        GPadic (f, Padic.zero (f, Padic.valuation x - vn))
      end
    else
      GPadic (f, Padic.divF (f, x, Padic.fromInt (f, n, Int.max (1, Padic.relPrec x))))

  fun padicDivRat (f : Padic.field, x : Padic.t, q : Rational.t) : gen =
    if Rational.isZero q then
      MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
    else if Padic.isZero x then
      let
        val p = Padic.prime f
        val vn = case MathBits.valuation (Rational.num q, p) of SOME (v, _) => v | NONE => 0
        val vd = case MathBits.valuation (Rational.den q, p) of SOME (v, _) => v | NONE => 0
      in
        GPadic (f, Padic.zero (f, Padic.valuation x - (vn - vd)))
      end
    else
      GPadic (f, Padic.divF (f, x, Padic.fromRat (f, q, Int.max (1, Padic.relPrec x))))

  fun ratToZn (r : Zn.ring, q : Rational.t) : Zn.elem =
    let
      val numE = Zn.ofInt (r, Rational.num q)
      val denE = Zn.ofInt (r, Rational.den q)
    in
      case Zn.divOpt (r, numE, denE) of
          SOME res => res
        | NONE => MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "denominator not invertible mod m")
    end

  fun addNum (c : ctx, a : gen, b : gen) : gen =
    case (a, b) of
        (GInf s1, GInf s2) =>
          if (s1 >= 0) = (s2 >= 0) then GInf (if s1 >= 0 then 1 else ~1)
          else MathError.raiseError (MathError.Domain, "PariGen.parseGen", "undefined oo - oo")
      | (GInf s, _) =>
          (case b of
               GInt _ => GInf (if s >= 0 then 1 else ~1)
             | GFrac _ => GInf (if s >= 0 then 1 else ~1)
             | GReal _ => GInf (if s >= 0 then 1 else ~1)
             | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "unsupported addition with oo"))
      | (_, GInf s) =>
          (case a of
               GInt _ => GInf (if s >= 0 then 1 else ~1)
             | GFrac _ => GInf (if s >= 0 then 1 else ~1)
             | GReal _ => GInf (if s >= 0 then 1 else ~1)
             | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "unsupported addition with oo"))
      | (GInt x, GInt y) => GInt (IntInf.+ (x, y))
      | (GFrac x, GFrac y) =>
          let val r = Rational.+ (x, y)
          in if Rational.isInt r then GInt (Rational.num r) else GFrac r end
      | (GInt x, GFrac y) =>
          let val r = Rational.+ (Rational.fromIntInf x, y)
          in if Rational.isInt r then GInt (Rational.num r) else GFrac r end
      | (GFrac x, GInt y) =>
          let val r = Rational.+ (x, Rational.fromIntInf y)
          in if Rational.isInt r then GInt (Rational.num r) else GFrac r end
      | (GComplex _, _) =>
          (case b of
               GPol (v, cs) => addPolVec (c, v, Vector.fromList [a], cs)
             | GSer (v, valn, cs) => addLaurentToSer (c, v, valn, cs, 0, Vector.fromList [a])
             | _ => GComplex (ComplexBall.add (#bitPrec c) (toComplexBall (c, a), toComplexBall (c, b))))
      | (_, GComplex _) =>
          (case a of
               GPol (v, cs) => addPolVec (c, v, cs, Vector.fromList [b])
             | GSer (v, valn, cs) => addLaurentToSer (c, v, valn, cs, 0, Vector.fromList [b])
             | _ => GComplex (ComplexBall.add (#bitPrec c) (toComplexBall (c, a), toComplexBall (c, b))))
      | (GReal _, GReal _) => GReal (RealBall.add (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GReal _, GInt _) => GReal (RealBall.add (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GInt _, GReal _) => GReal (RealBall.add (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GReal _, GFrac _) => GReal (RealBall.add (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GFrac _, GReal _) => GReal (RealBall.add (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GIntMod (r1, e1), GIntMod (r2, e2)) =>
          if Zn.modulus r1 = Zn.modulus r2 then GIntMod (r1, Zn.add (r1, e1, e2))
          else
            let
              val g = FactorInt.gcd (Zn.modulus r1, Zn.modulus r2)
              val r = Zn.make g
            in
              GIntMod (r, Zn.add (r, Zn.ofInt (r, Zn.lift e1), Zn.ofInt (r, Zn.lift e2)))
            end
      | (GIntMod (r, e), GInt n) => GIntMod (r, Zn.add (r, e, Zn.ofInt (r, n)))
      | (GInt n, GIntMod (r, e)) => GIntMod (r, Zn.add (r, Zn.ofInt (r, n), e))
      | (GIntMod (r, e), GFrac q) => GIntMod (r, Zn.add (r, e, ratToZn (r, q)))
      | (GFrac q, GIntMod (r, e)) => GIntMod (r, Zn.add (r, ratToZn (r, q), e))
      | (GPadic (f, x), GPadic (f2, y)) =>
          if Padic.prime f = Padic.prime f2 then GPadic (f, Padic.add (f, x, y))
          else MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "p-adic prime mismatch")
      | (GPadic (f, x), GInt n) =>
          let val absP = Padic.valuation x + Padic.relPrec x
          in GPadic (f, Padic.add (f, x, padicFromIntAtAbs (f, n, absP))) end
      | (GInt n, GPadic (f, x)) =>
          let val absP = Padic.valuation x + Padic.relPrec x
          in GPadic (f, Padic.add (f, padicFromIntAtAbs (f, n, absP), x)) end
      | (GPadic (f, x), GFrac q) =>
          let val absP = Padic.valuation x + Padic.relPrec x
          in GPadic (f, Padic.add (f, x, padicFromRatAtAbs (f, q, absP))) end
      | (GFrac q, GPadic (f, x)) =>
          let val absP = Padic.valuation x + Padic.relPrec x
          in GPadic (f, Padic.add (f, padicFromRatAtAbs (f, q, absP), x)) end
      | (GSer (v1, val1, c1), GSer (v2, val2, c2)) =>
          if v1 <> v2 then MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
          else
            let
              val e1 = val1 + Vector.length c1
              val e2 = val2 + Vector.length c2
              val endDeg = Int.min (e1, e2)
              val minVal = Int.min (val1, val2)
              val newLen = if endDeg > minVal then endDeg - minVal else 0
              val () = MathBudget.checkSeriesTerms (#budget c, "PariGen.parseGen", newLen)
              val res = Vector.tabulate (newLen, fn i =>
                let
                  val deg = minVal + i
                  val x1 = if deg >= val1 andalso deg < e1 then Vector.sub (c1, deg - val1)
                           else GInt (IntInf.fromInt 0)
                  val x2 = if deg >= val2 andalso deg < e2 then Vector.sub (c2, deg - val2)
                           else GInt (IntInf.fromInt 0)
                in
                  addNum (c, x1, x2)
                end)
              val (nv, ncs) = normalizeSerCoeffs (minVal, res)
            in
              GSer (v1, nv, ncs)
            end
      | (GSer (v, valn, cs), GRFrac (vr, num, den)) =>
          addRFracToSer (c, v, valn, cs, vr, num, den)
      | (GRFrac (vr, num, den), GSer (v, valn, cs)) =>
          addRFracToSer (c, v, valn, cs, vr, num, den)
      | (GSer (v, valn, cs), GPol (vp, pcs)) =>
          if v = vp orelse Vector.length pcs = 0 then addLaurentToSer (c, v, valn, cs, 0, pcs)
          else MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
      | (GPol (vp, pcs), GSer (v, valn, cs)) =>
          if v = vp orelse Vector.length pcs = 0 then addLaurentToSer (c, v, valn, cs, 0, pcs)
          else MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
      | (GSer (v, valn, cs), _) => addLaurentToSer (c, v, valn, cs, 0, (Vector.fromList [b]))
      | (_, GSer (v, valn, cs)) => addLaurentToSer (c, v, valn, cs, 0, (Vector.fromList [a]))
      | (GRFrac (v1, n1, d1), GRFrac (v2, n2, d2)) =>
          if v1 = v2 then GRFrac (v1, addNum (c, mulNum (c, n1, d2), mulNum (c, n2, d1)), mulNum (c, d1, d2))
          else MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
      | (GRFrac (v1, n1, d1), GPol (v2, _)) =>
          if v1 = v2 then GRFrac (v1, addNum (c, n1, mulNum (c, b, d1)), d1)
          else MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
      | (GPol (v1, _), GRFrac (v2, n2, d2)) =>
          if v1 = v2 then GRFrac (v1, addNum (c, mulNum (c, a, d2), n2), d2)
          else MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
      | (GRFrac (v1, n1, d1), _) =>
          GRFrac (v1, addNum (c, n1, mulNum (c, b, d1)), d1)
      | (_, GRFrac (v2, n2, d2)) =>
          GRFrac (v2, addNum (c, mulNum (c, a, d2), n2), d2)
      | (GPol (v1, c1), GPol (v2, c2)) =>
          if v1 = v2 then addPolVec (c, v1, c1, c2)
          else MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "polynomial variable mismatch")
      | (GPol (v, cs), _) => addPolVec (c, v, cs, (Vector.fromList [b]))
      | (_, GPol (v, cs)) => addPolVec (c, v, (Vector.fromList [a]), cs)
      | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "unsupported addition in literal")

  and addRFracToSer (c : ctx, v : var_name, valn : int, scs : gen vector,
                     vr : var_name, num : gen, den : gen) : gen =
    if v <> vr then MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
    else
      case monomialDenOpt den of
          SOME (_, k, dCoeff) =>
            let
              val numCs = case num of GPol (_, cs) => cs | _ => Vector.fromList [num]
              val scaled = Vector.map (fn x => divNum (c, x, dCoeff)) numCs
            in
              addLaurentToSer (c, v, valn, scs, ~k, scaled)
            end
        | NONE => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "non-monomial denominator in series literal")

  and addPolVec (c : ctx, v : var_name, a : gen vector, b : gen vector) : gen =
    let
      val la = Vector.length a
      val lb = Vector.length b
      val n = Int.max (la, lb)
      val res = Vector.tabulate (n, fn i =>
        let
          val x = if i < la then Vector.sub (a, i) else GInt (IntInf.fromInt 0)
          val y = if i < lb then Vector.sub (b, i) else GInt (IntInf.fromInt 0)
        in
          addNum (c, x, y)
        end)
    in
      GPol (v, trimPol res)
    end

  and addLaurentToSer (c : ctx, v : var_name, valn : int, scs : gen vector, pBase : int, pcs : gen vector) : gen =
    let
      val endDeg = valn + Vector.length scs
      val pLen = Vector.length pcs
      fun minNonzero i =
        if i >= pLen then endDeg
        else if not (isZeroGen (Vector.sub (pcs, i))) then pBase + i
        else minNonzero (i + 1)
      val pMin = minNonzero 0
      val newVal = Int.min (valn, pMin)
      val newLen = if endDeg > newVal then endDeg - newVal else 0
      val _ = MathBudget.checkSeriesTerms (#budget c, "PariGen.parseGen", newLen)
      val res = Vector.tabulate (newLen, fn i =>
        let
          val deg = newVal + i
          val sv = if deg >= valn andalso deg < endDeg then Vector.sub (scs, deg - valn)
                   else GInt (IntInf.fromInt 0)
          val pIdx = deg - pBase
          val pv = if pIdx >= 0 andalso pIdx < pLen then Vector.sub (pcs, pIdx)
                   else GInt (IntInf.fromInt 0)
        in
          addNum (c, sv, pv)
        end)
      val (nv, ncs) = normalizeSerCoeffs (newVal, res)
    in
      GSer (v, nv, ncs)
    end

  and negNum (g : gen) : gen =
    case g of
        GInt n => GInt (IntInf.~ n)
      | GFrac r => GFrac (Rational.~ r)
      | GReal x => GReal (RealBall.neg x)
      | GComplex z => GComplex (ComplexBall.neg z)
      | GIntMod (r, e) => GIntMod (r, Zn.neg (r, e))
      | GPadic (f, x) => GPadic (f, Padic.neg (f, x))
      | GQuad (p, a, b) => GQuad (p, negNum a, negNum b)
      | GPolMod (v, p, m) => GPolMod (v, negNum p, m)
      | GInf s => GInf (if s >= 0 then ~1 else 1)
      | GPol (v, cs) => GPol (v, Vector.map negNum cs)
      | GSer (v, valn, cs) => GSer (v, valn, Vector.map negNum cs)
      | GRFrac (v, num, den) => GRFrac (v, negNum num, den)
      | GVec v => GVec (Vector.map negNum v)
      | GCol v => GCol (Vector.map negNum v)
      | GMat m => GMat (Vector.map (Vector.map negNum) m)
      | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "unsupported negation in literal")

  and subNum (c : ctx, a : gen, b : gen) : gen =
    addNum (c, a, negNum b)

  and mulNum (c : ctx, a : gen, b : gen) : gen =
    case (a, b) of
        (GInt x, GInt y) => GInt (IntInf.* (x, y))
      | (GFrac x, GFrac y) =>
          let val r = Rational.* (x, y)
          in if Rational.isInt r then GInt (Rational.num r) else GFrac r end
      | (GInt x, GFrac y) =>
          let val r = Rational.* (Rational.fromIntInf x, y)
          in if Rational.isInt r then GInt (Rational.num r) else GFrac r end
      | (GFrac x, GInt y) =>
          let val r = Rational.* (x, Rational.fromIntInf y)
          in if Rational.isInt r then GInt (Rational.num r) else GFrac r end
      | (GComplex _, _) =>
          (case b of
               GPol (v, cs) => GPol (v, trimPol (Vector.map (fn x => mulNum (c, a, x)) cs))
             | GSer (v, valn, cs) =>
                 let val (nv, ncs) = normalizeSerCoeffs (valn, Vector.map (fn x => mulNum (c, a, x)) cs)
                 in GSer (v, nv, ncs) end
             | GRFrac (v, n, d) => GRFrac (v, mulNum (c, a, n), d)
             | _ => GComplex (ComplexBall.mul (#bitPrec c) (toComplexBall (c, a), toComplexBall (c, b))))
      | (_, GComplex _) =>
          (case a of
               GPol (v, cs) => GPol (v, trimPol (Vector.map (fn x => mulNum (c, x, b)) cs))
             | GSer (v, valn, cs) =>
                 let val (nv, ncs) = normalizeSerCoeffs (valn, Vector.map (fn x => mulNum (c, x, b)) cs)
                 in GSer (v, nv, ncs) end
             | GRFrac (v, n, d) => GRFrac (v, mulNum (c, n, b), d)
             | _ => GComplex (ComplexBall.mul (#bitPrec c) (toComplexBall (c, a), toComplexBall (c, b))))
      | (GReal _, GReal _) => GReal (RealBall.mul (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GReal _, GInt _) => GReal (RealBall.mul (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GInt _, GReal _) => GReal (RealBall.mul (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GReal _, GFrac _) => GReal (RealBall.mul (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GFrac _, GReal _) => GReal (RealBall.mul (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GIntMod (r1, e1), GIntMod (r2, e2)) =>
          if Zn.modulus r1 = Zn.modulus r2 then GIntMod (r1, Zn.mul (r1, e1, e2))
          else
            let
              val g = FactorInt.gcd (Zn.modulus r1, Zn.modulus r2)
              val r = Zn.make g
            in
              GIntMod (r, Zn.mul (r, Zn.ofInt (r, Zn.lift e1), Zn.ofInt (r, Zn.lift e2)))
            end
      | (GIntMod (r, e), GInt n) => GIntMod (r, Zn.mul (r, e, Zn.ofInt (r, n)))
      | (GInt n, GIntMod (r, e)) => GIntMod (r, Zn.mul (r, Zn.ofInt (r, n), e))
      | (GIntMod (r, e), GFrac q) => GIntMod (r, Zn.mul (r, e, ratToZn (r, q)))
      | (GFrac q, GIntMod (r, e)) => GIntMod (r, Zn.mul (r, ratToZn (r, q), e))
      | (GPadic (f1, x), GPadic (f2, y)) =>
          if Padic.prime f1 = Padic.prime f2 then GPadic (f1, Padic.mul (f1, x, y))
          else MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "p-adic prime mismatch")
      | (GPadic (f, x), GInt n) => padicMulInt (f, x, n)
      | (GInt n, GPadic (f, x)) => padicMulInt (f, x, n)
      | (GPadic (f, x), GFrac q) => padicMulRat (f, x, q)
      | (GFrac q, GPadic (f, x)) => padicMulRat (f, x, q)
      | (GSer (v1, val1, c1), GSer (v2, val2, c2)) =>
          if v1 <> v2 then MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
          else
            let
              val (nv1, nc1) = normalizeSerCoeffs (val1, c1)
              val (nv2, nc2) = normalizeSerCoeffs (val2, c2)
              val l1 = Vector.length nc1
              val l2 = Vector.length nc2
            in
              if l1 = 0 orelse l2 = 0 then GSer (v1, nv1 + nv2, Vector.fromList [])
              else
                let
                  val outLen = Int.min (l1, l2)
                  val res = Vector.tabulate (outLen, fn k =>
                    let
                      fun sumJ j acc =
                        if j > k then acc
                        else sumJ (j + 1) (addNum (c, acc, mulNum (c, Vector.sub (nc1, j), Vector.sub (nc2, k - j))))
                    in
                      sumJ 0 (GInt (IntInf.fromInt 0))
                    end)
                  val (nv, ncs) = normalizeSerCoeffs (nv1 + nv2, res)
                in
                  GSer (v1, nv, ncs)
                end
            end
      | (GSer (v, valn, cs), GPol (vp, pcs)) =>
          if v <> vp then MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
          else
            let
              val (nv, ncs) = normalizeSerCoeffs (valn, cs)
              val (pv, npcs) = normalizeSerCoeffs (0, trimPol pcs)
              val ls = Vector.length ncs
              val lp = Vector.length npcs
            in
              if lp = 0 then GInt (IntInf.fromInt 0)
              else if ls = 0 then GSer (v, nv + pv, Vector.fromList [])
              else
                let
                  val res = Vector.tabulate (ls, fn k =>
                    let
                      fun sumJ j acc =
                        if j > k orelse j >= lp then acc
                        else sumJ (j + 1) (addNum (c, acc, mulNum (c, Vector.sub (npcs, j), Vector.sub (ncs, k - j))))
                    in
                      sumJ 0 (GInt (IntInf.fromInt 0))
                    end)
                  val (rv, rcs) = normalizeSerCoeffs (nv + pv, res)
                in
                  GSer (v, rv, rcs)
                end
            end
      | (GPol (vp, pcs), GSer (v, valn, cs)) => mulNum (c, GSer (v, valn, cs), GPol (vp, pcs))
      | (GSer (v, valn, cs), _) =>
          let val (nv, ncs) = normalizeSerCoeffs (valn, Vector.map (fn x => mulNum (c, x, b)) cs)
          in GSer (v, nv, ncs) end
      | (_, GSer (v, valn, cs)) =>
          let val (nv, ncs) = normalizeSerCoeffs (valn, Vector.map (fn x => mulNum (c, a, x)) cs)
          in GSer (v, nv, ncs) end
      | (GRFrac (v1, n1, d1), GRFrac (v2, n2, d2)) =>
          if v1 = v2 then GRFrac (v1, mulNum (c, n1, n2), mulNum (c, d1, d2))
          else MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
      | (GRFrac (v, n1, d1), _) => GRFrac (v, mulNum (c, n1, b), d1)
      | (_, GRFrac (v, n2, d2)) => GRFrac (v, mulNum (c, a, n2), d2)
      | (GPol (v1, c1), GPol (v2, c2)) =>
          if v1 <> v2 then MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
          else
            let
              val tc1 = trimPol c1
              val tc2 = trimPol c2
              val l1 = Vector.length tc1
              val l2 = Vector.length tc2
            in
              if l1 = 0 orelse l2 = 0 then GPol (v1, (Vector.fromList []))
              else
                let
                  val outLen = l1 + l2 - 1
                  val _ = MathBudget.checkDegree (#budget c, "PariGen.parseGen", outLen - 1)
                  val res = Vector.tabulate (outLen, fn k =>
                    let
                      fun sumJ j acc =
                        if j > k then acc
                        else if j < l1 andalso (k - j) < l2 then
                          sumJ (j + 1) (addNum (c, acc, mulNum (c, Vector.sub (tc1, j), Vector.sub (tc2, k - j))))
                        else sumJ (j + 1) acc
                    in
                      sumJ 0 (GInt (IntInf.fromInt 0))
                    end)
                in
                  GPol (v1, trimPol res)
                end
            end
      | (GPol (v, cs), _) => GPol (v, trimPol (Vector.map (fn x => mulNum (c, x, b)) cs))
      | (_, GPol (v, cs)) => GPol (v, trimPol (Vector.map (fn x => mulNum (c, a, x)) cs))
      | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "unsupported multiplication in literal")

  and divNum (c : ctx, a : gen, b : gen) : gen =
    case (a, b) of
        (GInt x, GInt y) =>
          if y = IntInf.fromInt 0 then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else let val r = Rational.make (x, y) in if Rational.isInt r then GInt (Rational.num r) else GFrac r end
      | (GFrac x, GFrac y) =>
          if Rational.isZero y then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else let val r = Rational./ (x, y) in if Rational.isInt r then GInt (Rational.num r) else GFrac r end
      | (GInt x, GFrac y) => divNum (c, GFrac (Rational.fromIntInf x), GFrac y)
      | (GFrac x, GInt y) => divNum (c, GFrac x, GFrac (Rational.fromIntInf y))
      | (GComplex _, _) =>
          (case b of
               GPol (v, _) =>
                 if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
                 else GRFrac (v, GPol (v, Vector.fromList [a]), b)
             | _ =>
                 if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
                 else GComplex (ComplexBall.divide (#bitPrec c) (toComplexBall (c, a), toComplexBall (c, b))))
      | (_, GComplex _) =>
          if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else
            (case a of
                 GPol (v, cs) => GPol (v, trimPol (Vector.map (fn x => divNum (c, x, b)) cs))
               | GSer (v, valn, cs) =>
                   let val (nv, ncs) = normalizeSerCoeffs (valn, Vector.map (fn x => divNum (c, x, b)) cs)
                   in GSer (v, nv, ncs) end
               | _ => GComplex (ComplexBall.divide (#bitPrec c) (toComplexBall (c, a), toComplexBall (c, b))))
      | (GReal _, GReal _) =>
          if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else GReal (RealBall.divide (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GReal _, GInt _) =>
          if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else GReal (RealBall.divide (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GInt _, GReal _) =>
          if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else GReal (RealBall.divide (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GReal _, GFrac _) =>
          if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else GReal (RealBall.divide (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GFrac _, GReal _) =>
          if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else GReal (RealBall.divide (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GIntMod (r1, e1), GIntMod (r2, e2)) =>
          let
            val (r, x1, x2) =
              if Zn.modulus r1 = Zn.modulus r2 then (r1, e1, e2)
              else
                let val rg = Zn.make (FactorInt.gcd (Zn.modulus r1, Zn.modulus r2))
                in (rg, Zn.ofInt (rg, Zn.lift e1), Zn.ofInt (rg, Zn.lift e2)) end
          in
            case Zn.divOpt (r, x1, x2) of
                SOME res => GIntMod (r, res)
              | NONE => MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by non-unit mod m")
          end
      | (GIntMod (r, e), GInt n) =>
          (case Zn.divOpt (r, e, Zn.ofInt (r, n)) of
               SOME res => GIntMod (r, res)
             | NONE => MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by non-unit mod m"))
      | (GInt n, GIntMod (r, e)) =>
          (case Zn.divOpt (r, Zn.ofInt (r, n), e) of
               SOME res => GIntMod (r, res)
             | NONE => MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by non-unit mod m"))
      | (GIntMod (r, e), GFrac q) =>
          (case Zn.divOpt (r, e, ratToZn (r, q)) of
               SOME res => GIntMod (r, res)
             | NONE => MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by non-unit mod m"))
      | (GFrac q, GIntMod (r, e)) =>
          (case Zn.divOpt (r, ratToZn (r, q), e) of
               SOME res => GIntMod (r, res)
             | NONE => MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by non-unit mod m"))
      | (GPadic (f1, x), GPadic (f2, y)) =>
          if Padic.prime f1 <> Padic.prime f2 then
            MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "p-adic prime mismatch")
          else GPadic (f1, Padic.divF (f1, x, y))
      | (GPadic (f, x), GInt n) => padicDivInt (f, x, n)
      | (GInt n, GPadic (f, x)) =>
          if Padic.isZero x then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else padicMulInt (f, Padic.inv (f, x), n)
      | (GPadic (f, x), GFrac q) => padicDivRat (f, x, q)
      | (GFrac q, GPadic (f, x)) =>
          if Padic.isZero x then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else padicMulRat (f, Padic.inv (f, x), q)
      | (GSer (v, valn, cs), _) =>
          if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else
            let val (nv, ncs) = normalizeSerCoeffs (valn, Vector.map (fn x => divNum (c, x, b)) cs)
            in GSer (v, nv, ncs) end
      | (GRFrac (v1, n1, d1), GRFrac (v2, n2, d2)) =>
          if v1 <> v2 then MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
          else if isZeroGen n2 then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else GRFrac (v1, mulNum (c, n1, d2), mulNum (c, d1, n2))
      | (GRFrac (v, n1, d1), _) =>
          if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else GRFrac (v, n1, mulNum (c, d1, b))
      | (_, GRFrac (v, n2, d2)) =>
          if isZeroGen n2 then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else GRFrac (v, mulNum (c, a, d2), n2)
      | (GPol (v, _), GPol (v2, _)) =>
          if v <> v2 then MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
          else if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else GRFrac (v, a, b)
      | (GPol (v, cs), _) =>
          if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else GPol (v, trimPol (Vector.map (fn x => divNum (c, x, b)) cs))
      | (_, GPol (v, _)) =>
          if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
          else GRFrac (v, GPol (v, (Vector.fromList [a])), b)
      | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "unsupported division in literal")

  and powNum (c : ctx, a : gen, e : IntInf.int) : gen =
    let
      val z0 = IntInf.fromInt 0
      val z1 = IntInf.fromInt 1
      val z2 = IntInf.fromInt 2
      val maxB = IntInf.fromInt (#maxBits (#budget c))
      fun checkIntPowBudget (base : IntInf.int, absE : IntInf.int) : unit =
        let
          val absBase = IntInf.abs base
        in
          if absBase <= z1 then ()
          else
            let val bl = IntInf.fromInt (Int.max (1, MathBits.bitLength absBase))
            in
              if IntInf.> (IntInf.* (absE, bl), maxB) then
                MathError.raiseError (MathError.Budget, "PariGen.parseGen", "exponent exceeds bit budget")
              else ()
            end
        end
    in
      case a of
          GInt x =>
            if e = z0 then GInt z1
            else if x = z0 then
              if IntInf.< (e, z0) then
                MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
              else GInt z0
            else if x = z1 then GInt z1
            else if x = IntInf.fromInt ~1 then
              GInt (if IntInf.rem (e, z2) = z0 then z1 else IntInf.fromInt ~1)
            else if IntInf.< (e, z0) then
              divNum (c, GInt z1, powNum (c, a, IntInf.~ e))
            else
              let
                val () = checkIntPowBudget (x, e)
                fun loop base k acc =
                  if k = z0 then acc
                  else
                    let
                      val acc' = if IntInf.rem (k, z2) = z1 then IntInf.* (acc, base) else acc
                      val k' = IntInf.quot (k, z2)
                    in
                      if k' = z0 then acc'
                      else loop (IntInf.* (base, base)) k' acc'
                    end
              in
                GInt (loop x e z1)
              end
        | GFrac r =>
            if e = z0 then GInt z1
            else if Rational.isZero r then
              if IntInf.< (e, z0) then
                MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
              else GInt z0
            else
              let
                val absE = IntInf.abs e
                val () = checkIntPowBudget (Rational.num r, absE)
                val () = checkIntPowBudget (Rational.den r, absE)
                val ei = safeSmallInt ("PariGen.parseGen", e)
                val res = Rational.pow (r, ei)
              in
                if Rational.isInt res then GInt (Rational.num res) else GFrac res
              end
        | GReal x => GReal (RealBall.powInt (#bitPrec c) (x, e))
        | GComplex z => GComplex (ComplexBall.powInt (#bitPrec c) (z, e))
        | GPadic (f, x) => GPadic (f, Padic.pow (f, x, e))
        | GIntMod (r, x) =>
            if IntInf.< (e, z0) then
              (case Zn.invOpt (r, x) of
                   SOME invX => powNum (c, GIntMod (r, invX), IntInf.~ e)
                 | NONE => MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "non-invertible mod m"))
            else
              let
                fun loop base k acc =
                  if k = z0 then acc
                  else
                    let
                      val acc' = if IntInf.rem (k, z2) = z1 then Zn.mul (r, acc, base) else acc
                      val k' = IntInf.quot (k, z2)
                    in
                      if k' = z0 then acc'
                      else loop (Zn.mul (r, base, base)) k' acc'
                    end
              in
                GIntMod (r, loop x e (Zn.ofInt (r, z1)))
              end
        | GRFrac (v, n, d) =>
            if e = z0 then GInt z1
            else if IntInf.> (e, z0) then GRFrac (v, powNum (c, n, e), powNum (c, d, e))
            else if isZeroGen n then
              MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
            else GRFrac (v, powNum (c, d, IntInf.~ e), powNum (c, n, IntInf.~ e))
        | GPol (v, cs) =>
            if IntInf.< (e, z0) then
              if isZeroGen a then
                MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by zero")
              else
                GRFrac (v, GPol (v, (Vector.fromList [GInt z1])), powNum (c, a, IntInf.~ e))
            else if e = z0 then GPol (v, Vector.fromList [GInt z1])
            else
              let
                val tcs = trimPol cs
                val deg = Vector.length tcs - 1
                val () =
                  if deg > 0 then
                    let
                      val maxDeg = IntInf.fromInt (#maxDegree (#budget c))
                    in
                      if IntInf.> (IntInf.* (e, IntInf.fromInt deg), maxDeg) then
                        MathError.raiseError (MathError.Budget, "PariGen.parseGen", "polynomial power degree exceeds budget")
                      else ()
                    end
                  else ()
                fun loop base k acc =
                  if k = z0 then acc
                  else
                    let
                      val acc' = if IntInf.rem (k, z2) = z1 then mulNum (c, acc, base) else acc
                      val k' = IntInf.quot (k, z2)
                    in
                      if k' = z0 then acc'
                      else loop (mulNum (c, base, base)) k' acc'
                    end
              in
                loop (GPol (v, tcs)) e (GPol (v, (Vector.fromList [GInt z1])))
              end
        | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "unsupported exponentiation in literal")
    end

  fun cmpNum (c : ctx, a : gen, b : gen) : order =
    case (a, b) of
        (GInf s1, GInf s2) => Int.compare (if s1 >= 0 then 1 else ~1, if s2 >= 0 then 1 else ~1)
      | (GInf s1, _) => if s1 >= 0 then GREATER else LESS
      | (_, GInf s2) => if s2 >= 0 then LESS else GREATER
      | (GInt x, GInt y) => IntInf.compare (x, y)
      | (GFrac x, GFrac y) => Rational.compare (x, y)
      | (GInt x, GFrac y) => Rational.compare (Rational.fromIntInf x, y)
      | (GFrac x, GInt y) => Rational.compare (x, Rational.fromIntInf y)
      | (GStr s1, GStr s2) => String.compare (s1, s2)
      | _ =>
          let
            val ra = toRealBall (c, a)
            val rb = toRealBall (c, b)
          in
            case RealBall.compare (ra, rb) of
                SOME ord => ord
              | NONE => BigFloat.compare (RealBall.mid ra, RealBall.mid rb)
          end

  fun parseGen (c : ctx, text : string) : gen =
    let
      val toks = tokenize text
      val maxDepth = 512

      fun checkDepth d =
        if d > maxDepth then
          MathError.raiseError (MathError.Domain, "PariGen.parseGen", "expression nesting depth exceeded")
        else ()

      fun parseExpr d ts =
        (checkDepth d; parseCmp d ts)

      and parseCmp d ts =
        let
          val (lhs, rest) = parseAdd d ts
          fun cmpBool (res : bool) = GInt (IntInf.fromInt (if res then 1 else 0))
        in
          case rest of
              TLt :: r =>
                let val (rhs, r2) = parseAdd d r in (cmpBool (cmpNum (c, lhs, rhs) = LESS), r2) end
            | TLe :: r =>
                let val (rhs, r2) = parseAdd d r in (cmpBool (cmpNum (c, lhs, rhs) <> GREATER), r2) end
            | TGt :: r =>
                let val (rhs, r2) = parseAdd d r in (cmpBool (cmpNum (c, lhs, rhs) = GREATER), r2) end
            | TGe :: r =>
                let val (rhs, r2) = parseAdd d r in (cmpBool (cmpNum (c, lhs, rhs) <> LESS), r2) end
            | TEqEq :: r =>
                let val (rhs, r2) = parseAdd d r in (cmpBool (equal (lhs, rhs)), r2) end
            | TNeq :: r =>
                let val (rhs, r2) = parseAdd d r in (cmpBool (not (equal (lhs, rhs))), r2) end
            | _ => (lhs, rest)
        end

      and parseAdd d ts =
        let
          val (lhs, rest) = parseMul d ts
          fun loop acc (TPlus :: r) =
                let val (rhs, r2) = parseMul d r in loop (addNum (c, acc, rhs)) r2 end
            | loop acc (TMinus :: r) =
                let val (rhs, r2) = parseMul d r in loop (subNum (c, acc, rhs)) r2 end
            | loop acc r = (acc, r)
        in
          loop lhs rest
        end

      and parseMul d ts =
        let
          val (lhs, rest) = parseUnary d ts
          fun eucDivRem (a : IntInf.int, b : IntInf.int) : IntInf.int * IntInf.int =
            FactorInt.divRem (a, b)
          fun loop acc (TStar :: r) =
                let val (rhs, r2) = parseUnary d r in loop (mulNum (c, acc, rhs)) r2 end
            | loop acc (TSlash :: r) =
                let val (rhs, r2) = parseUnary d r in loop (divNum (c, acc, rhs)) r2 end
            | loop acc (TBackslash :: r) =
                let
                  val (rhs, r2) = parseUnary d r
                  val q = case (acc, rhs) of
                              (GInt x, GInt y) => GInt (#1 (eucDivRem (x, y)))
                            | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "expected integers for \\")
                in
                  loop q r2
                end
            | loop acc (TPercent :: r) =
                let
                  val (rhs, r2) = parseUnary d r
                  val rem = case (acc, rhs) of
                                (GInt x, GInt y) => GInt (#2 (eucDivRem (x, y)))
                              | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "expected integers for %")
                in
                  loop rem r2
                end
            | loop acc r = (acc, r)
        in
          loop lhs rest
        end

      and parseUnary d (TPlus :: r) = (checkDepth (d + 1); parseUnary (d + 1) r)
        | parseUnary d (TMinus :: r) =
            let
              val () = checkDepth (d + 1)
              val (v, r2) = parseUnary (d + 1) r
            in
              (negNum v, r2)
            end
        | parseUnary d ts = parsePow d ts

      and parsePow d ts =
        let
          val (base, rest) = parsePostfix d ts
        in
          case rest of
              TCaret :: r =>
                let
                  val () = checkDepth (d + 1)
                  val (expVal, r2) = parseUnary (d + 1) r
                in
                  case expVal of
                      GInt e => (powNum (c, base, e), r2)
                    | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "non-integer exponent")
                end
            | _ => (base, rest)
        end

      and parsePostfix d ts =
        let
          val (base, rest) = parseAtom d ts
          fun index1 (target, GInt idxI) =
                let
                  val idx = safeSmallInt ("PariGen.parseGen", idxI)
                in
                  case target of
                      GVec v =>
                        if idx < 1 orelse idx > Vector.length v then
                          MathError.raiseError (MathError.Domain, "PariGen.parseGen", "index out of range")
                        else Vector.sub (v, idx - 1)
                    | GCol v =>
                        if idx < 1 orelse idx > Vector.length v then
                          MathError.raiseError (MathError.Domain, "PariGen.parseGen", "index out of range")
                        else Vector.sub (v, idx - 1)
                    | GVecSmall v =>
                        if idx < 1 orelse idx > Vector.length v then
                          MathError.raiseError (MathError.Domain, "PariGen.parseGen", "index out of range")
                        else GInt (IntInf.fromInt (Vector.sub (v, idx - 1)))
                    | GList l =>
                        if idx < 1 orelse idx > List.length l then
                          MathError.raiseError (MathError.Domain, "PariGen.parseGen", "index out of range")
                        else List.nth (l, idx - 1)
                    | GMat m =>
                        let
                          val nr = Vector.length m
                          val nc = if nr = 0 then 0 else Vector.length (Vector.sub (m, 0))
                        in
                          if idx < 1 orelse idx > nc then
                            MathError.raiseError (MathError.Domain, "PariGen.parseGen", "column index out of range")
                          else GCol (Vector.tabulate (nr, fn i => Vector.sub (Vector.sub (m, i), idx - 1)))
                        end
                    | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "cannot index non-container")
                end
            | index1 _ = MathError.raiseError (MathError.Domain, "PariGen.parseGen", "expected integer index")
          fun index2 (GMat m, GInt ri, GInt ci) =
                let
                  val rIdx = safeSmallInt ("PariGen.parseGen", ri)
                  val cIdx = safeSmallInt ("PariGen.parseGen", ci)
                  val nr = Vector.length m
                  val nc = if nr = 0 then 0 else Vector.length (Vector.sub (m, 0))
                in
                  if rIdx < 1 orelse rIdx > nr orelse cIdx < 1 orelse cIdx > nc then
                    MathError.raiseError (MathError.Domain, "PariGen.parseGen", "matrix index out of range")
                  else Vector.sub (Vector.sub (m, rIdx - 1), cIdx - 1)
                end
            | index2 _ = MathError.raiseError (MathError.Domain, "PariGen.parseGen", "expected matrix and integer indices")
          fun loop cur (TLBracket :: r) =
                let
                  val (i1, r1) = parseExpr (d + 1) r
                in
                  case r1 of
                      TRBracket :: r2 => loop (index1 (cur, i1)) r2
                    | TComma :: r2 =>
                        let
                          val (i2, r3) = parseExpr (d + 1) r2
                        in
                          case r3 of
                              TRBracket :: r4 => loop (index2 (cur, i1, i2)) r4
                            | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "expected ']'")
                        end
                    | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "expected ']' or ','")
                end
            | loop cur r = (cur, r)
        in
          loop base rest
        end

      and parseArgList _ (TRParen :: r) acc = (List.rev acc, r)
        | parseArgList d ts acc =
            let
              val (v, r) = parseExpr (d + 1) ts
            in
              case r of
                  TComma :: r2 => parseArgList d r2 (v :: acc)
                | TRParen :: r2 => (List.rev (v :: acc), r2)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "expected ',' or ')'")
            end

      and parseBracket _ (TRBracket :: TTilde :: r) = (GCol (Vector.fromList []), r)
        | parseBracket _ (TRBracket :: r) = (GVec (Vector.fromList []), r)
        | parseBracket _ (TSemi :: TRBracket :: r) = (GMat (Vector.fromList []), r)
        | parseBracket d ts =
            let
              fun parseRow r acc =
                let
                  val (v, r1) = parseExpr (d + 1) r
                in
                  case r1 of
                      TComma :: r2 => parseRow r2 (v :: acc)
                    | _ => (List.rev (v :: acc), r1)
                end
              fun buildMat rowsList =
                let
                  val rowsVec = Vector.fromList rowsList
                  val nr = Vector.length rowsVec
                  val nc = if nr = 0 then 0 else Vector.length (Vector.sub (rowsVec, 0))
                  fun checkUniform i =
                    if i >= nr then ()
                    else if Vector.length (Vector.sub (rowsVec, i)) <> nc then
                      MathError.raiseError (MathError.Domain, "PariGen.parseGen", "ragged matrix literal")
                    else checkUniform (i + 1)
                  val () = checkUniform 1
                in
                  rowsVec
                end
              fun transposeMat rowsVec =
                let
                  val nr = Vector.length rowsVec
                  val nc = if nr = 0 then 0 else Vector.length (Vector.sub (rowsVec, 0))
                in
                  if nr = 0 orelse nc = 0 then Vector.fromList []
                  else Vector.tabulate (nc, fn j =>
                    Vector.tabulate (nr, fn i => Vector.sub (Vector.sub (rowsVec, i), j)))
                end
              fun parseRows r rowsAcc =
                let
                  val (row, r1) = parseRow r []
                in
                  case r1 of
                      TSemi :: r2 => parseRows r2 (Vector.fromList row :: rowsAcc)
                    | TRBracket :: TTilde :: r2 =>
                        if List.null rowsAcc then (GCol (Vector.fromList row), r2)
                        else (GMat (transposeMat (buildMat (List.rev (Vector.fromList row :: rowsAcc)))), r2)
                    | TRBracket :: r2 =>
                        if List.null rowsAcc then (GVec (Vector.fromList row), r2)
                        else (GMat (buildMat (List.rev (Vector.fromList row :: rowsAcc))), r2)
                    | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "malformed vector/matrix literal")
                end
            in
              parseRows ts []
            end

      and parseAtom _ (TInt n :: r) = (GInt n, r)
        | parseAtom _ (TReal s :: r) =
            (case RealBall.fromString (#bitPrec c) s of
                 SOME b => (GReal b, r)
               | NONE => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "bad real literal: " ^ s))
        | parseAtom _ (TStr s :: r) = (GStr s, r)
        | parseAtom d (TLBracket :: r) = (checkDepth (d + 1); parseBracket (d + 1) r)
        | parseAtom d (TLParen :: r) =
            let
              val (v, r1) = parseExpr (d + 1) r
            in
              case r1 of
                  TRParen :: r2 => (v, r2)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "expected ')'")
            end
        | parseAtom _ (TIdent "oo" :: r) = (GInf 1, r)
        | parseAtom _ (TIdent "I" :: r) = (GComplex ComplexBall.i, r)
        | parseAtom _ (TIdent "O" :: TLParen :: TIdent v :: TRParen :: r) =
            (GSer (v, 1, (Vector.fromList [])), r)
        | parseAtom d (TIdent "O" :: TLParen :: TIdent v :: TCaret :: r) =
            let
              val (eVal, r1) = parseUnary (d + 1) r
            in
              case (eVal, r1) of
                  (GInt k, TRParen :: r2) => (GSer (v, safeSmallInt ("PariGen.parseGen", k), (Vector.fromList [])), r2)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "bad O(x^k) term")
            end
        | parseAtom _ (TIdent "O" :: TLParen :: TInt p :: TRParen :: r) =
            let val pf = Padic.makeField p in (GPadic (pf, Padic.zero (pf, 1)), r) end
        | parseAtom d (TIdent "O" :: TLParen :: TInt p :: TCaret :: r) =
            let
              val (eVal, r1) = parseUnary (d + 1) r
            in
              case (eVal, r1) of
                  (GInt k, TRParen :: r2) =>
                    let val pf = Padic.makeField p
                    in (GPadic (pf, Padic.zero (pf, safeSmallInt ("PariGen.parseGen", k))), r2) end
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "bad O(p^k) term")
            end
        | parseAtom d (TIdent "Mod" :: TLParen :: r) =
            let
              val (args, r1) = parseArgList d r []
            in
              case args of
                  [GInt a, GInt m] =>
                    let
                      val mPos = IntInf.abs m
                      val ring = Zn.make mPos
                    in
                      (GIntMod (ring, Zn.ofInt (ring, a)), r1)
                    end
                | [GFrac q, GInt m] =>
                    let
                      val mPos = IntInf.abs m
                      val ring = Zn.make mPos
                    in
                      (GIntMod (ring, ratToZn (ring, q)), r1)
                    end
                | [GPol (v, cs), GInt m] =>
                    let
                      val mPos = IntInf.abs m
                      val ring = Zn.make mPos
                      fun redCoeff (GInt k) = GIntMod (ring, Zn.ofInt (ring, k))
                        | redCoeff (GFrac q) = GIntMod (ring, ratToZn (ring, q))
                        | redCoeff (GIntMod (_, e)) = GIntMod (ring, Zn.ofInt (ring, Zn.lift e))
                        | redCoeff _ = MathError.raiseError (MathError.Domain, "PariGen.parseGen", "cannot reduce coeff mod m")
                    in
                      (GPol (v, trimPol (Vector.map redCoeff cs)), r1)
                    end
                | [p, m] =>
                    let
                      val v = case m of GPol (vn, _) => vn | _ => (case p of GPol (vn, _) => vn | _ => "x")
                    in
                      (GPolMod (v, p, m), r1)
                    end
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "Mod requires 2 arguments")
            end
        | parseAtom d (TIdent "Qfb" :: TLParen :: r) =
            let
              val (args, r1) = parseArgList d r []
            in
              case args of
                  [GInt a, GInt b, GInt cq] => (GQfb (Qfb.make (a, b, cq)), r1)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "Qfb requires 3 integer arguments")
            end
        | parseAtom d (TIdent "Quad" :: TLParen :: r) =
            let
              val (args, r1) = parseArgList d r []
            in
              case args of
                  [p, a, b] => (GQuad (p, a, b), r1)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "Quad requires 3 arguments")
            end
        | parseAtom d (TIdent "List" :: TLParen :: r) =
            let
              val (args, r1) = parseArgList d r []
            in
              case args of
                  [GVec v] => (GList (Vector.foldr op :: [] v), r1)
                | [] => (GList [], r1)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "List expects vector")
            end
        | parseAtom d (TIdent "Vecsmall" :: TLParen :: r) =
            let
              val (args, r1) = parseArgList d r []
            in
              case args of
                  [GVec v] =>
                    (GVecSmall (Vector.map (fn GInt n => safeSmallInt ("PariGen.parseGen", n)
                                              | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "Vecsmall expects ints")) v),
                     r1)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "Vecsmall expects vector")
            end
        | parseAtom d (TIdent "Mat" :: TLParen :: r) =
            let
              val (args, r1) = parseArgList d r []
            in
              case args of
                  [GVec v] =>
                    if Vector.length v = 0 then (GMat (Vector.fromList []), r1)
                    else (GMat (Vector.fromList [v]), r1)
                | [GCol v] =>
                    if Vector.length v = 0 then (GMat (Vector.fromList []), r1)
                    else (GMat (Vector.map (fn x => Vector.fromList [x]) v), r1)
                | [GMat m] => (GMat m, r1)
                | [] => (GMat (Vector.fromList []), r1)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "Mat expects vector or matrix")
            end
        | parseAtom d (TIdent "Map" :: TLParen :: r) =
            let
              val (args, r1) = parseArgList d r []
            in
              case args of
                  [GVec v] =>
                    if Vector.length v = 0 then (GMap [], r1)
                    else MathError.raiseError (MathError.Domain, "PariGen.parseGen", "Map expects 2-col matrix")
                | [GMat m] =>
                    let
                      val pairs = Vector.foldr (fn (row, acc) =>
                        if Vector.length row = 2 then (Vector.sub (row, 0), Vector.sub (row, 1)) :: acc
                        else MathError.raiseError (MathError.Domain, "PariGen.parseGen", "Map expects 2-col matrix")) [] m
                    in
                      (GMap pairs, r1)
                    end
                | [] => (GMap [], r1)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "Map expects matrix")
            end
        | parseAtom _ (TIdent v :: r) =
            (GPol (v, (Vector.fromList [GInt (IntInf.fromInt 0), GInt (IntInf.fromInt 1)])), r)
        | parseAtom _ _ =
            MathError.raiseError (MathError.Domain, "PariGen.parseGen", "syntax error in GP expression")

      val (res, rest) = parseExpr 0 toks
    in
      case rest of
          [TEOF] => res
        | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "trailing tokens in GP expression")
    end
end
