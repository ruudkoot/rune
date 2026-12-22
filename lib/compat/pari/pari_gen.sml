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
      | GPol (_, cs) => Vector.foldl (fn (a, acc) => acc andalso isZeroGen a) true cs
      | _ => false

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
      | (GComplex x, GComplex y) => cballEqual (x, y)
      | (GComplex z, GReal x) =>
          ComplexBall.isReal z andalso ballEqual (ComplexBall.re z, x)
      | (GReal x, GComplex z) =>
          ComplexBall.isReal z andalso ballEqual (x, ComplexBall.re z)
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
          v1 = v2 andalso val1 = val2 andalso vecEqual (c1, c2)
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
          andalso ListPair.all (fn ((k1, v1), (k2, v2)) =>
                                  equal (k1, k2) andalso equal (v1, v2)) (m1, m2)
      | (GZnStar g1, GZnStar g2) => ZnStar.modulus g1 = ZnStar.modulus g2
      | (GPrimeCert c1, GPrimeCert c2) =>
          Prime.certifiedPrime c1 = Prime.certifiedPrime c2
      | _ => false

  (* ---- Canonical GP formatting ---- *)

  fun fmtIntInf (n : IntInf.int) : string =
    if n < IntInf.fromInt 0 then "-" ^ IntInf.toString (IntInf.~ n)
    else IntInf.toString n

  fun fmtInt (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n)
    else Int.toString n

  fun decDigitsFromBits (bits : int) : int =
    let
      val d = Int.quot (bits * 30103, 100000) + 1
    in
      if d < 1 then 1 else d
    end

  fun hasDecimalOrExp (s : string) : bool =
    CharVector.exists (fn ch => ch = #"." orelse ch = #"e" orelse ch = #"E") s

  fun fmtRealBall (c : ctx, x : RealBall.t) : string =
    let
      val digits = decDigitsFromBits (#bitPrec c)
      val s = RealBall.toString {digits = digits, mode = RealBall.FmtMidpoint} x
    in
      if RealBall.isFinite x andalso not (hasDecimalOrExp s) then s ^ "."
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
          if RealBall.isNegative x then SOME (GReal (RealBall.neg x)) else NONE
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
            else if RealBall.isNegative im then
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
          if List.null entries then "Map([])"
          else
            "Map([" ^ String.concatWith "; "
                        (List.map (fn (k, v) => formatGen (c, k) ^ ", " ^ formatGen (c, v)) entries) ^ "])"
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
        (GInt x, GInt y) => GInt (IntInf.+ (x, y))
      | (GFrac x, GFrac y) => GFrac (Rational.+ (x, y))
      | (GInt x, GFrac y) => GFrac (Rational.+ (Rational.fromIntInf x, y))
      | (GFrac x, GInt y) => GFrac (Rational.+ (x, Rational.fromIntInf y))
      | (GComplex _, _) =>
          (case b of
               GPol (v, _) => addPolVec (c, v, Vector.fromList [a], case b of GPol (_, cs) => cs | _ => Vector.fromList [])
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
          else MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "modulus mismatch")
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
      GPol (v, res)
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
    in
      GSer (v, newVal, res)
    end

  and negNum (g : gen) : gen =
    case g of
        GInt n => GInt (IntInf.~ n)
      | GFrac r => GFrac (Rational.~ r)
      | GReal x => GReal (RealBall.neg x)
      | GComplex z => GComplex (ComplexBall.neg z)
      | GIntMod (r, e) => GIntMod (r, Zn.neg (r, e))
      | GPadic (f, x) => GPadic (f, Padic.neg (f, x))
      | GInf s => GInf (~s)
      | GPol (v, cs) => GPol (v, Vector.map negNum cs)
      | GSer (v, valn, cs) => GSer (v, valn, Vector.map negNum cs)
      | GRFrac (v, num, den) => GRFrac (v, negNum num, den)
      | GVec v => GVec (Vector.map negNum v)
      | GCol v => GCol (Vector.map negNum v)
      | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "unsupported negation in literal")

  and subNum (c : ctx, a : gen, b : gen) : gen =
    addNum (c, a, negNum b)

  and mulNum (c : ctx, a : gen, b : gen) : gen =
    case (a, b) of
        (GInt x, GInt y) => GInt (IntInf.* (x, y))
      | (GFrac x, GFrac y) => GFrac (Rational.* (x, y))
      | (GInt x, GFrac y) => GFrac (Rational.* (Rational.fromIntInf x, y))
      | (GFrac x, GInt y) => GFrac (Rational.* (x, Rational.fromIntInf y))
      | (GComplex _, _) =>
          (case b of
               GPol (v, cs) => GPol (v, Vector.map (fn x => mulNum (c, a, x)) cs)
             | GRFrac (v, n, d) => GRFrac (v, mulNum (c, a, n), d)
             | _ => GComplex (ComplexBall.mul (#bitPrec c) (toComplexBall (c, a), toComplexBall (c, b))))
      | (_, GComplex _) =>
          (case a of
               GPol (v, cs) => GPol (v, Vector.map (fn x => mulNum (c, x, b)) cs)
             | GRFrac (v, n, d) => GRFrac (v, mulNum (c, n, b), d)
             | _ => GComplex (ComplexBall.mul (#bitPrec c) (toComplexBall (c, a), toComplexBall (c, b))))
      | (GReal _, GReal _) => GReal (RealBall.mul (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GReal _, GInt _) => GReal (RealBall.mul (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GInt _, GReal _) => GReal (RealBall.mul (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GReal _, GFrac _) => GReal (RealBall.mul (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GFrac _, GReal _) => GReal (RealBall.mul (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GIntMod (r1, e1), GIntMod (r2, e2)) =>
          if Zn.modulus r1 = Zn.modulus r2 then GIntMod (r1, Zn.mul (r1, e1, e2))
          else MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "modulus mismatch")
      | (GIntMod (r, e), GInt n) => GIntMod (r, Zn.mul (r, e, Zn.ofInt (r, n)))
      | (GInt n, GIntMod (r, e)) => GIntMod (r, Zn.mul (r, Zn.ofInt (r, n), e))
      | (GIntMod (r, e), GFrac q) => GIntMod (r, Zn.mul (r, e, ratToZn (r, q)))
      | (GFrac q, GIntMod (r, e)) => GIntMod (r, Zn.mul (r, ratToZn (r, q), e))
      | (GRFrac (v1, n1, d1), GRFrac (v2, n2, d2)) =>
          if v1 = v2 then GRFrac (v1, mulNum (c, n1, n2), mulNum (c, d1, d2))
          else MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
      | (GRFrac (v, n1, d1), _) => GRFrac (v, mulNum (c, n1, b), d1)
      | (_, GRFrac (v, n2, d2)) => GRFrac (v, mulNum (c, a, n2), d2)
      | (GPol (v1, c1), GPol (v2, c2)) =>
          if v1 <> v2 then MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
          else
            let
              val l1 = Vector.length c1
              val l2 = Vector.length c2
            in
              if l1 = 0 orelse l2 = 0 then GPol (v1, (Vector.fromList []))
              else
                let
                  val outLen = l1 + l2 - 1
                  val res = Vector.tabulate (outLen, fn k =>
                    let
                      fun sumJ j acc =
                        if j > k then acc
                        else if j < l1 andalso (k - j) < l2 then
                          sumJ (j + 1) (addNum (c, acc, mulNum (c, Vector.sub (c1, j), Vector.sub (c2, k - j))))
                        else sumJ (j + 1) acc
                    in
                      sumJ 0 (GInt (IntInf.fromInt 0))
                    end)
                in
                  GPol (v1, res)
                end
            end
      | (GPol (v, cs), _) => GPol (v, Vector.map (fn x => mulNum (c, x, b)) cs)
      | (_, GPol (v, cs)) => GPol (v, Vector.map (fn x => mulNum (c, a, x)) cs)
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
               GPol (v, _) => GRFrac (v, GPol (v, Vector.fromList [a]), b)
             | _ => GComplex (ComplexBall.divide (#bitPrec c) (toComplexBall (c, a), toComplexBall (c, b))))
      | (_, GComplex _) =>
          (case a of
               GPol (v, cs) => GPol (v, Vector.map (fn x => divNum (c, x, b)) cs)
             | _ => GComplex (ComplexBall.divide (#bitPrec c) (toComplexBall (c, a), toComplexBall (c, b))))
      | (GReal _, GReal _) => GReal (RealBall.divide (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GReal _, GInt _) => GReal (RealBall.divide (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GInt _, GReal _) => GReal (RealBall.divide (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GReal _, GFrac _) => GReal (RealBall.divide (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GFrac _, GReal _) => GReal (RealBall.divide (#bitPrec c) (toRealBall (c, a), toRealBall (c, b)))
      | (GIntMod (r1, e1), GIntMod (r2, e2)) =>
          if Zn.modulus r1 <> Zn.modulus r2 then
            MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "modulus mismatch")
          else
            (case Zn.divOpt (r1, e1, e2) of
                 SOME res => GIntMod (r1, res)
               | NONE => MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "division by non-unit mod m"))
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
      | (GRFrac (v1, n1, d1), GRFrac (v2, n2, d2)) =>
          if v1 = v2 then GRFrac (v1, mulNum (c, n1, d2), mulNum (c, d1, n2))
          else MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
      | (GRFrac (v, n1, d1), _) => GRFrac (v, n1, mulNum (c, d1, b))
      | (_, GRFrac (v, n2, d2)) => GRFrac (v, mulNum (c, a, d2), n2)
      | (GPol (v, _), GPol (v2, _)) =>
          if v = v2 then GRFrac (v, a, b)
          else MathError.raiseError (MathError.RingMismatch, "PariGen.parseGen", "variable mismatch")
      | (GPol (v, cs), _) => GPol (v, Vector.map (fn x => divNum (c, x, b)) cs)
      | (_, GPol (v, _)) => GRFrac (v, GPol (v, (Vector.fromList [a])), b)
      | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "unsupported division in literal")

  and powNum (c : ctx, a : gen, e : IntInf.int) : gen =
    case (a, e) of
        (GInt x, _) =>
          if e >= IntInf.fromInt 0 then
            let
              fun loop base k acc =
                if k = IntInf.fromInt 0 then acc
                else if IntInf.rem (k, IntInf.fromInt 2) = IntInf.fromInt 1 then
                  loop (IntInf.* (base, base)) (IntInf.quot (k, IntInf.fromInt 2)) (IntInf.* (acc, base))
                else
                  loop (IntInf.* (base, base)) (IntInf.quot (k, IntInf.fromInt 2)) acc
            in
              GInt (loop x e (IntInf.fromInt 1))
            end
          else
            divNum (c, GInt (IntInf.fromInt 1), powNum (c, a, IntInf.~ e))
      | (GFrac r, _) => GFrac (Rational.pow (r, IntInf.toInt e))
      | (GReal x, _) => GReal (RealBall.powInt (#bitPrec c) (x, e))
      | (GComplex z, _) => GComplex (ComplexBall.powInt (#bitPrec c) (z, e))
      | (GIntMod (r, x), _) =>
          if e < IntInf.fromInt 0 then
            (case Zn.invOpt (r, x) of
                 SOME invX => powNum (c, GIntMod (r, invX), IntInf.~ e)
               | NONE => MathError.raiseError (MathError.DivByZero, "PariGen.parseGen", "non-invertible mod m"))
          else
            let
              fun loop base k acc =
                if k = IntInf.fromInt 0 then acc
                else if IntInf.rem (k, IntInf.fromInt 2) = IntInf.fromInt 1 then
                  loop (Zn.mul (r, base, base)) (IntInf.quot (k, IntInf.fromInt 2)) (Zn.mul (r, acc, base))
                else
                  loop (Zn.mul (r, base, base)) (IntInf.quot (k, IntInf.fromInt 2)) acc
            in
              GIntMod (r, loop x e (Zn.ofInt (r, IntInf.fromInt 1)))
            end
      | (GPol (v, _), _) =>
          if e < IntInf.fromInt 0 then GRFrac (v, GPol (v, (Vector.fromList [GInt (IntInf.fromInt 1)])), powNum (c, a, IntInf.~ e))
          else
            let
              fun loop base k acc =
                if k = IntInf.fromInt 0 then acc
                else if IntInf.rem (k, IntInf.fromInt 2) = IntInf.fromInt 1 then
                  loop (mulNum (c, base, base)) (IntInf.quot (k, IntInf.fromInt 2)) (mulNum (c, acc, base))
                else
                  loop (mulNum (c, base, base)) (IntInf.quot (k, IntInf.fromInt 2)) acc
            in
              loop a e (GPol (v, (Vector.fromList [GInt (IntInf.fromInt 1)])))
            end
      | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "unsupported exponentiation in literal")

  fun cmpNum (c : ctx, a : gen, b : gen) : order =
    case (a, b) of
        (GInt x, GInt y) => IntInf.compare (x, y)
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

      fun parseExpr ts = parseCmp ts

      and parseCmp ts =
        let
          val (lhs, rest) = parseAdd ts
          fun cmpBool (res : bool) = GInt (IntInf.fromInt (if res then 1 else 0))
        in
          case rest of
              TLt :: r =>
                let val (rhs, r2) = parseAdd r in (cmpBool (cmpNum (c, lhs, rhs) = LESS), r2) end
            | TLe :: r =>
                let val (rhs, r2) = parseAdd r in (cmpBool (cmpNum (c, lhs, rhs) <> GREATER), r2) end
            | TGt :: r =>
                let val (rhs, r2) = parseAdd r in (cmpBool (cmpNum (c, lhs, rhs) = GREATER), r2) end
            | TGe :: r =>
                let val (rhs, r2) = parseAdd r in (cmpBool (cmpNum (c, lhs, rhs) <> LESS), r2) end
            | TEqEq :: r =>
                let val (rhs, r2) = parseAdd r in (cmpBool (equal (lhs, rhs)), r2) end
            | TNeq :: r =>
                let val (rhs, r2) = parseAdd r in (cmpBool (not (equal (lhs, rhs))), r2) end
            | _ => (lhs, rest)
        end

      and parseAdd ts =
        let
          val (lhs, rest) = parseMul ts
          fun loop acc (TPlus :: r) =
                let val (rhs, r2) = parseMul r in loop (addNum (c, acc, rhs)) r2 end
            | loop acc (TMinus :: r) =
                let val (rhs, r2) = parseMul r in loop (subNum (c, acc, rhs)) r2 end
            | loop acc r = (acc, r)
        in
          loop lhs rest
        end

      and parseMul ts =
        let
          val (lhs, rest) = parseUnary ts
          fun eucDivRem (a : IntInf.int, b : IntInf.int) : IntInf.int * IntInf.int =
            FactorInt.divRem (a, b)
          fun loop acc (TStar :: r) =
                let val (rhs, r2) = parseUnary r in loop (mulNum (c, acc, rhs)) r2 end
            | loop acc (TSlash :: r) =
                let val (rhs, r2) = parseUnary r in loop (divNum (c, acc, rhs)) r2 end
            | loop acc (TBackslash :: r) =
                let
                  val (rhs, r2) = parseUnary r
                  val q = case (acc, rhs) of
                              (GInt x, GInt y) => GInt (#1 (eucDivRem (x, y)))
                            | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "expected integers for \\")
                in
                  loop q r2
                end
            | loop acc (TPercent :: r) =
                let
                  val (rhs, r2) = parseUnary r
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

      and parseUnary (TPlus :: r) = parseUnary r
        | parseUnary (TMinus :: r) =
            let val (v, r2) = parseUnary r in (negNum v, r2) end
        | parseUnary ts = parsePow ts

      and parsePow ts =
        let
          val (base, rest) = parsePostfix ts
        in
          case rest of
              TCaret :: r =>
                let
                  val (expVal, r2) = parseUnary r
                in
                  case expVal of
                      GInt e => (powNum (c, base, e), r2)
                    | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "non-integer exponent")
                end
            | _ => (base, rest)
        end

      and parsePostfix ts =
        let
          val (base, rest) = parseAtom ts
          fun index1 (target, GInt idxI) =
                let
                  val idx = IntInf.toInt idxI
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
                  val rIdx = IntInf.toInt ri
                  val cIdx = IntInf.toInt ci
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
                  val (i1, r1) = parseExpr r
                in
                  case r1 of
                      TRBracket :: r2 => loop (index1 (cur, i1)) r2
                    | TComma :: r2 =>
                        let
                          val (i2, r3) = parseExpr r2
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

      and parseArgList (TRParen :: r) acc = (List.rev acc, r)
        | parseArgList ts acc =
            let
              val (v, r) = parseExpr ts
            in
              case r of
                  TComma :: r2 => parseArgList r2 (v :: acc)
                | TRParen :: r2 => (List.rev (v :: acc), r2)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "expected ',' or ')'")
            end

      and parseBracket (TRBracket :: TTilde :: r) = (GCol (Vector.fromList []), r)
        | parseBracket (TRBracket :: r) = (GVec (Vector.fromList []), r)
        | parseBracket (TSemi :: TRBracket :: r) = (GMat (Vector.fromList []), r)
        | parseBracket ts =
            let
              fun parseRow r acc =
                let
                  val (v, r1) = parseExpr r
                in
                  case r1 of
                      TComma :: r2 => parseRow r2 (v :: acc)
                    | _ => (List.rev (v :: acc), r1)
                end
              fun parseRows r rowsAcc =
                let
                  val (row, r1) = parseRow r []
                in
                  case r1 of
                      TSemi :: r2 => parseRows r2 (Vector.fromList row :: rowsAcc)
                    | TRBracket :: TTilde :: r2 =>
                        if List.null rowsAcc then (GCol (Vector.fromList row), r2)
                        else MathError.raiseError (MathError.Domain, "PariGen.parseGen", "invalid '~' after matrix")
                    | TRBracket :: r2 =>
                        if List.null rowsAcc then (GVec (Vector.fromList row), r2)
                        else (GMat (Vector.fromList (List.rev (Vector.fromList row :: rowsAcc))), r2)
                    | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "malformed vector/matrix literal")
                end
            in
              parseRows ts []
            end

      and parseAtom (TInt n :: r) = (GInt n, r)
        | parseAtom (TReal s :: r) =
            (case RealBall.fromString (#bitPrec c) s of
                 SOME b => (GReal b, r)
               | NONE => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "bad real literal: " ^ s))
        | parseAtom (TStr s :: r) = (GStr s, r)
        | parseAtom (TLBracket :: r) = parseBracket r
        | parseAtom (TLParen :: r) =
            let
              val (v, r1) = parseExpr r
            in
              case r1 of
                  TRParen :: r2 => (v, r2)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "expected ')'")
            end
        | parseAtom (TIdent "oo" :: r) = (GInf 1, r)
        | parseAtom (TIdent "I" :: r) = (GComplex ComplexBall.i, r)
        | parseAtom (TIdent "O" :: TLParen :: TIdent v :: TRParen :: r) =
            (GSer (v, 1, (Vector.fromList [])), r)
        | parseAtom (TIdent "O" :: TLParen :: TIdent v :: TCaret :: r) =
            let
              val (eVal, r1) = parseUnary r
            in
              case (eVal, r1) of
                  (GInt k, TRParen :: r2) => (GSer (v, IntInf.toInt k, (Vector.fromList [])), r2)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "bad O(x^k) term")
            end
        | parseAtom (TIdent "O" :: TLParen :: TInt p :: TRParen :: r) =
            let val pf = Padic.makeField p in (GPadic (pf, Padic.zero (pf, 1)), r) end
        | parseAtom (TIdent "O" :: TLParen :: TInt p :: TCaret :: r) =
            let
              val (eVal, r1) = parseUnary r
            in
              case (eVal, r1) of
                  (GInt k, TRParen :: r2) =>
                    let val pf = Padic.makeField p in (GPadic (pf, Padic.zero (pf, IntInf.toInt k)), r2) end
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "bad O(p^k) term")
            end
        | parseAtom (TIdent "Mod" :: TLParen :: r) =
            let
              val (args, r1) = parseArgList r []
            in
              case args of
                  [GInt a, GInt m] =>
                    let val ring = Zn.make m in (GIntMod (ring, Zn.ofInt (ring, a)), r1) end
                | [p, m] =>
                    let
                      val v = case m of GPol (vn, _) => vn | _ => (case p of GPol (vn, _) => vn | _ => "x")
                    in
                      (GPolMod (v, p, m), r1)
                    end
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "Mod requires 2 arguments")
            end
        | parseAtom (TIdent "Qfb" :: TLParen :: r) =
            let
              val (args, r1) = parseArgList r []
            in
              case args of
                  [GInt a, GInt b, GInt cq] => (GQfb (Qfb.make (a, b, cq)), r1)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "Qfb requires 3 integer arguments")
            end
        | parseAtom (TIdent "Quad" :: TLParen :: r) =
            let
              val (args, r1) = parseArgList r []
            in
              case args of
                  [p, a, b] => (GQuad (p, a, b), r1)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "Quad requires 3 arguments")
            end
        | parseAtom (TIdent "List" :: TLParen :: r) =
            let
              val (args, r1) = parseArgList r []
            in
              case args of
                  [GVec v] => (GList (Vector.foldr op :: [] v), r1)
                | [] => (GList [], r1)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "List expects vector")
            end
        | parseAtom (TIdent "Vecsmall" :: TLParen :: r) =
            let
              val (args, r1) = parseArgList r []
            in
              case args of
                  [GVec v] =>
                    (GVecSmall (Vector.map (fn GInt n => IntInf.toInt n
                                              | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "Vecsmall expects ints")) v),
                     r1)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "Vecsmall expects vector")
            end
        | parseAtom (TIdent "Mat" :: TLParen :: r) =
            let
              val (args, r1) = parseArgList r []
            in
              case args of
                  [GVec v] =>
                    if Vector.length v = 0 then (GMat (Vector.fromList []), r1)
                    else (GMat (Vector.fromList [v]), r1)
                | [GMat m] => (GMat m, r1)
                | [] => (GMat (Vector.fromList []), r1)
                | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "Mat expects vector or matrix")
            end
        | parseAtom (TIdent "Map" :: TLParen :: r) =
            let
              val (args, r1) = parseArgList r []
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
        | parseAtom (TIdent v :: r) =
            (GPol (v, (Vector.fromList [GInt (IntInf.fromInt 0), GInt (IntInf.fromInt 1)])), r)
        | parseAtom _ =
            MathError.raiseError (MathError.Domain, "PariGen.parseGen", "syntax error in GP expression")

      val (res, rest) = parseExpr toks
    in
      case rest of
          [TEOF] => res
        | _ => MathError.raiseError (MathError.Domain, "PariGen.parseGen", "trailing tokens in GP expression")
    end
end
