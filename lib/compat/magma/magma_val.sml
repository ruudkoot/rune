(* Unified dynamic Magma V2.30 value model (`MagmaVal.t`), immutable execution
   context, canonical Magma ASCII formatter, and pure functional recursive-
   descent literal parser.

   Implements: MAGMA_VAL *)
structure MagmaVal :> MAGMA_VAL =
struct
  type ctx = {
    budget : MathBudget.t,
    prec : int,
    rng : Random.gen,
    randMode : MathError.rand_mode,
    tables : MathData.config
  }

  datatype t =
      MInt of IntInf.int
    | MRat of Rational.t
    | MReal of RealBall.t
    | MComplex of ComplexBall.t
    | MBool of bool
    | MString of string
    | MFinField of FiniteField.field * FiniteField.elt
    | MGaloisRing of GaloisRing.ring * GaloisRing.elt
    | MIntPoly of IntPoly.t
    | MRatPoly of Rational.t PolyCtx.poly
    | MMPolyQ of Rational.t MPoly.mpoly
    | MIntMat of IntMat.t
    | MRatMat of RatMat.t
    | MSMatQ of Rational.t SparseExactCore.csr
    | MLat of LatticeExt.t
    | MPerm of Perm.t
    | MPermGrp of PermGroup.t
    | MMatGrp of FiniteField.elt MatGroupFF.t
    | MPcGrp of PcGroup.t
    | MFpGrp of FpGroup.t
    | MAbelGrp of AbelianGroup.t
    | MAlgQ of Rational.t StructConstAlg.t
    | MCharTable of Perm.t CharTable.t
    | MRootDatum of RootDatum.t
    | MCoxeterGrp of CoxeterGroup.t
    | MLieAlgQ of Rational.t LieAlg.t
    | MIdealQ of Rational.t PolyIdeal.ideal
    | MNumField of Nf.t
    | MNumFieldElt of Nf.t * Nf.elt
    | MFunFieldQ of Rational.t AlgFunField.field
    | MDivisorQ of Rational.t Divisor.divisor
    | MPolytope of Polytope.t
    | MSchemeQ of Rational.t Scheme.scheme
    | MEllCurveQ of Ell.curve_q
    | MHypCurveQ of Rational.t Hyperell.curve
    | MModForm of ModForm.space
    | MModFormElt of ModForm.space * ModForm.form
    | MBrandtMod of BrandtMod.t
    | MLFun of LFun.t
    | MCode of LinCode.t
    | MGraph of AlgGraph.t
    | MTableau of Tableau.t
    | MList of t list
    | MTuple of t list
    | MSet of t list
    | MMap of (t -> t)

  (* ---- Context constructors and updaters ---- *)

  val defaultCtx : ctx = {
    budget = MathBudget.default,
    prec = 128,
    rng = Random.fromSeed (Word64.fromInt 20260230),
    randMode = MathError.LasVegas,
    tables = MathData.defaultConfig
  }

  val strict16MiBCtx : ctx = {
    budget = MathBudget.strict16MiB,
    prec = 64,
    rng = Random.fromSeed (Word64.fromInt 20260230),
    randMode = MathError.LasVegas,
    tables = {
      dataDir = #dataDir MathData.defaultConfig,
      budget = MathBudget.strict16MiB
    }
  }

  fun withBudget (c : ctx, b : MathBudget.t) : ctx = {
    budget = b,
    prec = #prec c,
    rng = #rng c,
    randMode = #randMode c,
    tables = #tables c
  }

  fun withPrec (c : ctx, p : int) : ctx =
    if p < 1 then
      MathError.raiseError (MathError.Domain, "MagmaVal.withPrec", "precision must be >= 1")
    else
      {
        budget = #budget c,
        prec = p,
        rng = #rng c,
        randMode = #randMode c,
        tables = #tables c
      }

  fun withSeed (c : ctx, s : Word64.word) : ctx = {
    budget = #budget c,
    prec = #prec c,
    rng = Random.fromSeed s,
    randMode = #randMode c,
    tables = #tables c
  }

  fun withRandMode (c : ctx, m : MathError.rand_mode) : ctx = {
    budget = #budget c,
    prec = #prec c,
    rng = #rng c,
    randMode = m,
    tables = #tables c
  }

  fun withTables (c : ctx, cfg : MathData.config) : ctx = {
    budget = #budget c,
    prec = #prec c,
    rng = #rng c,
    randMode = #randMode c,
    tables = cfg
  }

  (* ---- Type inspection ---- *)

  fun typeName (v : t) : string =
    case v of
      MInt _ => "RngIntElt"
    | MRat _ => "FldRatElt"
    | MReal _ => "FldReElt"
    | MComplex _ => "FldComElt"
    | MBool _ => "BoolElt"
    | MString _ => "MonStgElt"
    | MFinField _ => "FldFinElt"
    | MGaloisRing _ => "RngGalElt"
    | MIntPoly _ => "RngUPolElt"
    | MRatPoly _ => "RngUPolElt"
    | MMPolyQ _ => "RngMPolElt"
    | MIntMat _ => "AlgMatElt"
    | MRatMat _ => "AlgMatElt"
    | MSMatQ _ => "MtrxSprs"
    | MLat _ => "Lat"
    | MPerm _ => "GrpPermElt"
    | MPermGrp _ => "GrpPerm"
    | MMatGrp _ => "GrpMat"
    | MPcGrp _ => "GrpPC"
    | MFpGrp _ => "GrpFP"
    | MAbelGrp _ => "GrpAb"
    | MAlgQ _ => "AlgCon"
    | MCharTable _ => "AlgChtr"
    | MRootDatum _ => "RootDtm"
    | MCoxeterGrp _ => "GrpCox"
    | MLieAlgQ _ => "AlgLie"
    | MIdealQ _ => "RngMPol"
    | MNumField _ => "FldNum"
    | MNumFieldElt _ => "FldNumElt"
    | MFunFieldQ _ => "FldFunG"
    | MDivisorQ _ => "DivFunElt"
    | MPolytope _ => "TorPol"
    | MSchemeQ _ => "Sch"
    | MEllCurveQ _ => "CrvEll"
    | MHypCurveQ _ => "CrvHyp"
    | MModForm _ => "ModFrm"
    | MModFormElt _ => "ModFrmElt"
    | MBrandtMod _ => "ModBrdt"
    | MLFun _ => "LSer"
    | MCode _ => "CodeLinFld"
    | MGraph g =>
        (case AlgGraph.direction g of
           AlgGraph.Directed => "GrphDir"
         | AlgGraph.Undirected => "GrphUnd"
         | AlgGraph.Mixed => "GrphDir")
    | MTableau _ => "Tbl"
    | MList _ => "SeqEnum"
    | MTuple _ => "Tup"
    | MSet _ => "SetEnum"
    | MMap _ => "Map"

  (* ---- Equality ---- *)

  local
    fun listAll2 (eq : 'a * 'a -> bool) (xs : 'a list, ys : 'a list) : bool =
      case (xs, ys) of
        ([], []) => true
      | (x :: xr, y :: yr) => eq (x, y) andalso listAll2 eq (xr, yr)
      | _ => false

    fun vecAll2 (eq : 'a * 'a -> bool) (u : 'a vector, v : 'a vector) : bool =
      let
        val n = Vector.length u
        fun loop i =
          if i >= n then true
          else eq (Vector.sub (u, i), Vector.sub (v, i)) andalso loop (i + 1)
      in
        n = Vector.length v andalso loop 0
      end
  in
    fun equal (a : t, b : t) : bool =
    case (a, b) of
      (MInt x, MInt y) => x = y
    | (MRat x, MRat y) => x = y
    | (MInt x, MRat y) => Rational.fromIntInf x = y
    | (MRat x, MInt y) => x = Rational.fromIntInf y
    | (MReal x, MReal y) => RealBall.eq (x, y) = RealBall.SurelyTrue
    | (MComplex x, MComplex y) => ComplexBall.eq (x, y) = RealBall.SurelyTrue
    | (MBool x, MBool y) => x = y
    | (MString x, MString y) => x = y
    | (MFinField (f1, x1), MFinField (f2, x2)) =>
        FiniteField.prime f1 = FiniteField.prime f2
        andalso FiniteField.degree f1 = FiniteField.degree f2
        andalso FiniteField.modulusPoly f1 = FiniteField.modulusPoly f2
        andalso x1 = x2
    | (MGaloisRing (r1, x1), MGaloisRing (r2, x2)) =>
        GaloisRing.prime r1 = GaloisRing.prime r2
        andalso GaloisRing.precision r1 = GaloisRing.precision r2
        andalso GaloisRing.degree r1 = GaloisRing.degree r2
        andalso GaloisRing.modulusPoly r1 = GaloisRing.modulusPoly r2
        andalso x1 = x2
    | (MIntPoly p, MIntPoly q) => p = q
    | (MRatPoly p, MRatPoly q) => RatPoly.fromCoeffs p = RatPoly.fromCoeffs q
    | (MMPolyQ p, MMPolyQ q) =>
        #vars (MPoly.spec p) = #vars (MPoly.spec q)
        andalso MPoly.equal (#ring RingCtx.ratFieldCtx) (p, q)
    | (MIntMat m1, MIntMat m2) => m1 = m2
    | (MRatMat m1, MRatMat m2) => m1 = m2
    | (MSMatQ m1, MSMatQ m2) =>
        SparseExactCore.rows m1 = SparseExactCore.rows m2
        andalso SparseExactCore.cols m1 = SparseExactCore.cols m2
        andalso SparseExactCore.toTriplets m1 = SparseExactCore.toTriplets m2
    | (MLat l1, MLat l2) =>
        LatticeExt.basisMatrix l1 = LatticeExt.basisMatrix l2
        andalso LatticeExt.innerProductMatrix l1 = LatticeExt.innerProductMatrix l2
    | (MPerm p1, MPerm p2) => p1 = p2
    | (MPermGrp g1, MPermGrp g2) =>
        PermGroup.degree g1 = PermGroup.degree g2
        andalso PermGroup.equal (g1, g2)
    | (MMatGrp g1, MMatGrp g2) =>
        ((MatGroupFF.degree g1 = MatGroupFF.degree g2
          andalso MatGroupFF.order g1 = MatGroupFF.order g2
          andalso MatGroupFF.isSubgroup (g1, g2)
          andalso MatGroupFF.isSubgroup (g2, g1))
         handle MathError.Error _ => false)
    | (MPcGrp g1, MPcGrp g2) =>
        (PcGroup.equal (g1, g2) handle MathError.Error _ => false)
    | (MFpGrp g1, MFpGrp g2) =>
        FpGroup.numGenerators g1 = FpGroup.numGenerators g2
        andalso FpGroup.relators g1 = FpGroup.relators g2
    | (MAbelGrp g1, MAbelGrp g2) =>
        AbelianGroup.freeRank g1 = AbelianGroup.freeRank g2
        andalso AbelianGroup.invariants g1 = AbelianGroup.invariants g2
    | (MAlgQ a1, MAlgQ a2) =>
        StructConstAlg.dim a1 = StructConstAlg.dim a2
        andalso StructConstAlg.toSparseEntries a1 = StructConstAlg.toSparseEntries a2
    | (MCharTable t1, MCharTable t2) =>
        CharTable.degrees t1 = CharTable.degrees t2
    | (MRootDatum r1, MRootDatum r2) =>
        RootDatum.rank r1 = RootDatum.rank r2
        andalso RootDatum.dimension r1 = RootDatum.dimension r2
        andalso RootDatum.simpleRoots r1 = RootDatum.simpleRoots r2
        andalso RootDatum.simpleCoroots r1 = RootDatum.simpleCoroots r2
    | (MCoxeterGrp w1, MCoxeterGrp w2) =>
        CoxeterGroup.rank w1 = CoxeterGroup.rank w2
        andalso CoxeterGroup.coxeterMatrix w1 = CoxeterGroup.coxeterMatrix w2
    | (MLieAlgQ l1, MLieAlgQ l2) =>
        LieAlg.dim l1 = LieAlg.dim l2
        andalso LieAlg.structureConstants l1 = LieAlg.structureConstants l2
    | (MIdealQ i1, MIdealQ i2) =>
        ((#vars (#spec (PolyIdeal.ringOf i1)) = #vars (#spec (PolyIdeal.ringOf i2))
          andalso PolyIdeal.equal CommAlgBudget.default RingCtx.ratFieldCtx (i1, i2))
         handle MathError.Error _ => false)
    | (MNumField k1, MNumField k2) => Nf.pol k1 = Nf.pol k2
    | (MNumFieldElt (k1, x1), MNumFieldElt (k2, x2)) =>
        Nf.pol k1 = Nf.pol k2 andalso x1 = x2
    | (MFunFieldQ f1, MFunFieldQ f2) =>
        AlgFunField.degree f1 = AlgFunField.degree f2
        andalso AlgFunField.integralDefiningPoly f1 = AlgFunField.integralDefiningPoly f2
    | (MDivisorQ d1, MDivisorQ d2) =>
        (Divisor.equal (d1, d2) handle MathError.Error _ => false)
    | (MPolytope p1, MPolytope p2) => p1 = p2
    | (MSchemeQ s1, MSchemeQ s2) =>
        (Scheme.equal SchemeBudget.default (s1, s2) handle MathError.Error _ => false)
    | (MEllCurveQ e1, MEllCurveQ e2) => Ell.modelQ e1 = Ell.modelQ e2
    | (MHypCurveQ c1, MHypCurveQ c2) => #p c1 = #p c2 andalso #q c1 = #q c2
    | (MModForm s1, MModForm s2) =>
        (listAll2 ModForm.isEqual (ModForm.basis s1, ModForm.basis s2)
         handle MathError.Error _ => false)
    | (MModFormElt (_, f1), MModFormElt (_, f2)) =>
        (ModForm.isEqual (f1, f2) handle MathError.Error _ => false)
    | (MBrandtMod b1, MBrandtMod b2) =>
        BrandtMod.discriminant b1 = BrandtMod.discriminant b2
        andalso BrandtMod.level b1 = BrandtMod.level b2
        andalso BrandtMod.weight b1 = BrandtMod.weight b2
    | (MLFun l1, MLFun l2) =>
        ((let
            val p1 = LFun.params l1
            val p2 = LFun.params l2
          in
            #weight p1 = #weight p2
            andalso RealBall.overlaps (#conductor p1, #conductor p2)
            andalso listAll2 ComplexBall.overlaps (#gammaShifts p1, #gammaShifts p2)
            andalso vecAll2 ComplexBall.overlaps (LFun.an 64 (l1, 8), LFun.an 64 (l2, 8))
          end)
         handle MathError.Error _ => false)
    | (MCode c1, MCode c2) => LinCode.equal (c1, c2)
    | (MGraph g1, MGraph g2) =>
        AlgGraph.direction g1 = AlgGraph.direction g2
        andalso AlgGraph.adjacencyMatrix g1 = AlgGraph.adjacencyMatrix g2
    | (MTableau t1, MTableau t2) => t1 = t2
    | (MList xs, MList ys) => listAll2 equal (xs, ys)
    | (MTuple xs, MTuple ys) => listAll2 equal (xs, ys)
    | (MSet xs, MSet ys) =>
        List.all (fn x => List.exists (fn y => equal (x, y)) ys) xs
        andalso List.all (fn y => List.exists (fn x => equal (x, y)) xs) ys
    | (MMap _, MMap _) => false
    | _ => false
  end

  (* ---- Canonical Magma ASCII formatting ---- *)

  local
    val zeroI : IntInf.int = IntInf.fromInt 0

    fun fmtIntInf (n : IntInf.int) : string =
      if IntInf.< (n, zeroI) then "-" ^ IntInf.toString (IntInf.~ n)
      else IntInf.toString n

    fun fmtInt (n : int) : string = fmtIntInf (IntInf.fromInt n)

    fun escapeString (s : string) : string =
      let
        val len = String.size s
        fun loop (i, acc) =
          if i >= len then String.concat (List.rev acc)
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
              loop (i + 1, piece :: acc)
            end
      in
        "\"" ^ loop (0, []) ^ "\""
      end

    fun fmtSeq (xs : string list) : string =
      case xs of
        [] => "[]"
      | _ => "[ " ^ String.concatWith ", " xs ^ " ]"

    fun fmtPerm (p : Perm.t) : string =
      let
        val nonTriv = List.filter (fn cyc => List.length cyc > 1) (Perm.cycles p)
      in
        case nonTriv of
          [] => "Id(Sym(" ^ fmtInt (Perm.degree p) ^ "))"
        | cycs =>
            String.concat
              (List.map (fn cyc =>
                "(" ^ String.concatWith ", " (List.map fmtInt cyc) ^ ")") cycs)
      end

    fun fmtIntMat (m : IntMat.t) : string =
      let
        val r = IntMat.rows m
        val c = IntMat.cols m
        val flat =
          Vector.foldr (fn (row, acc) =>
            Vector.foldr (fn (x, a) => fmtIntInf x :: a) acc row) [] (IntMat.toRows m)
      in
        "Matrix(Z, " ^ fmtInt r ^ ", " ^ fmtInt c ^ ", " ^ fmtSeq flat ^ ")"
      end

    fun fmtRatMat (m : RatMat.t) : string =
      let
        val r = RatMat.rows m
        val c = RatMat.cols m
        val flat =
          Vector.foldr (fn (row, acc) =>
            Vector.foldr (fn (x, a) => Rational.toString x :: a) acc row) [] (RatMat.toRows m)
      in
        "Matrix(Q, " ^ fmtInt r ^ ", " ^ fmtInt c ^ ", " ^ fmtSeq flat ^ ")"
      end
  in
    fun format (v : t) : string =
    case v of
      MInt n => fmtIntInf n
    | MRat q => Rational.toString q
    | MReal r => RealBall.toString {digits = 15, mode = RealBall.FmtMidpoint} r
    | MComplex z => ComplexBall.toString {digits = 15, mode = RealBall.FmtMidpoint} z
    | MBool true => "true"
    | MBool false => "false"
    | MString s => escapeString s
    | MFinField (f, x) => FiniteField.toString (f, "w", x)
    | MGaloisRing (r, x) => GaloisRing.toString (r, "w", x)
    | MIntPoly p => IntPoly.toString ("x", p)
    | MRatPoly p => RatPoly.toString ("x", RatPoly.fromCoeffs p)
    | MMPolyQ p => MPoly.toString (#ring RingCtx.ratFieldCtx) p
    | MIntMat m => fmtIntMat m
    | MRatMat m => fmtRatMat m
    | MSMatQ m =>
        "SparseMatrix(Q, " ^ fmtInt (SparseExactCore.rows m) ^ ", "
        ^ fmtInt (SparseExactCore.cols m) ^ ", nnz="
        ^ fmtInt (SparseExactCore.nnz m) ^ ")"
    | MLat l =>
        "Lattice(rank=" ^ fmtInt (LatticeExt.rank l)
        ^ ", degree=" ^ fmtInt (LatticeExt.degree l)
        ^ ", det=" ^ Rational.toString (LatticeExt.discriminant l) ^ ")"
    | MPerm p => fmtPerm p
    | MPermGrp g =>
        "PermutationGroup(degree=" ^ fmtInt (PermGroup.degree g)
        ^ ", order=" ^ fmtIntInf (PermGroup.order g) ^ ")"
    | MMatGrp g =>
        "MatrixGroup(degree=" ^ fmtInt (MatGroupFF.degree g)
        ^ ", order=" ^ fmtIntInf (MatGroupFF.order g) ^ ")"
    | MPcGrp g =>
        "PcGroup(order=" ^ fmtIntInf (PcGroup.order g) ^ ")"
    | MFpGrp g => FpGroup.toString g
    | MAbelGrp g =>
        "AbelianGroup(freeRank=" ^ fmtInt (AbelianGroup.freeRank g)
        ^ ", invariants=" ^ fmtSeq (List.map fmtIntInf (AbelianGroup.invariants g)) ^ ")"
    | MAlgQ a =>
        "Algebra(Q, dim=" ^ fmtInt (StructConstAlg.dim a) ^ ")"
    | MCharTable tbl =>
        let
          val degs =
            List.map (fn (d, c) => "<" ^ fmtInt d ^ ", " ^ fmtInt c ^ ">")
              (CharTable.degrees tbl)
        in
          "CharacterTable(degrees=" ^ fmtSeq degs ^ ")"
        end
    | MRootDatum rd =>
        "RootDatum(rank=" ^ fmtInt (RootDatum.rank rd)
        ^ ", dim=" ^ fmtInt (RootDatum.dimension rd) ^ ")"
    | MCoxeterGrp w =>
        "CoxeterGroup(rank=" ^ fmtInt (CoxeterGroup.rank w)
        ^ (case CoxeterGroup.orderOpt w of
             SOME n => ", order=" ^ fmtIntInf n
           | NONE => ", infinite") ^ ")"
    | MLieAlgQ l =>
        "LieAlgebra(Q, dim=" ^ fmtInt (LieAlg.dim l) ^ ")"
    | MIdealQ id =>
        "Ideal("
        ^ fmtSeq (List.map (MPoly.toString (#ring RingCtx.ratFieldCtx)) (PolyIdeal.gens id))
        ^ ")"
    | MNumField k =>
        "NumberField(" ^ IntPoly.toString ("x", Nf.pol k) ^ ")"
    | MNumFieldElt (k, x) =>
        RatPoly.toString ("theta", Nf.basisToAlg (k, x))
    | MFunFieldQ ff =>
        "FunctionField(Q, degree=" ^ fmtInt (AlgFunField.degree ff) ^ ")"
    | MDivisorQ d => Divisor.toString d
    | MPolytope p =>
        "Polytope(dim=" ^ fmtInt (Polytope.dimension p)
        ^ ", ambient=" ^ fmtInt (Polytope.ambientDim p)
        ^ ", vertices=" ^ fmtInt (List.length (Polytope.vertices p)) ^ ")"
    | MSchemeQ x =>
        "Scheme(ambientDim=" ^ fmtInt (Scheme.ambientDim (Scheme.ambientOf x))
        ^ ", eqs=" ^ fmtInt (List.length (Scheme.definingPolys x)) ^ ")"
    | MEllCurveQ e =>
        let
          val {a1, a2, a3, a4, a6} = Ell.modelQ e
        in
          "EllipticCurve("
          ^ fmtSeq (List.map Rational.toString [a1, a2, a3, a4, a6]) ^ ")"
        end
    | MHypCurveQ c =>
        "HyperellipticCurve("
        ^ RatPoly.toString ("x", RatPoly.fromCoeffs (#p c)) ^ ", "
        ^ RatPoly.toString ("x", RatPoly.fromCoeffs (#q c)) ^ ")"
    | MModForm sp =>
        "ModularForms(dim=" ^ fmtInt (List.length (ModForm.basis sp)) ^ ")"
    | MModFormElt (_, f) =>
        "ModularForm(" ^ ModForm.describe f ^ ")"
    | MBrandtMod bm =>
        "BrandtModule(disc=" ^ fmtIntInf (BrandtMod.discriminant bm)
        ^ ", level=" ^ fmtIntInf (BrandtMod.level bm)
        ^ ", weight=" ^ fmtInt (BrandtMod.weight bm)
        ^ ", dim=" ^ fmtInt (BrandtMod.dimension bm) ^ ")"
    | MLFun lf =>
        let
          val {weight, conductor, ...} = LFun.params lf
        in
          "LSeries(weight=" ^ fmtInt weight
          ^ ", conductor="
          ^ RealBall.toString {digits = 10, mode = RealBall.FmtMidpoint} conductor
          ^ ")"
        end
    | MCode c =>
        "LinearCode(length=" ^ fmtInt (LinCode.length c)
        ^ ", dim=" ^ fmtInt (LinCode.dimension c) ^ ")"
    | MGraph g =>
        "Graph(vertices=" ^ fmtInt (AlgGraph.order g)
        ^ ", edges=" ^ fmtInt (AlgGraph.size g) ^ ")"
    | MTableau tab => Tableau.toString tab
    | MList [] => "[]"
    | MList xs => "[ " ^ String.concatWith ", " (List.map format xs) ^ " ]"
    | MTuple [] => "<>"
    | MTuple xs => "<" ^ String.concatWith ", " (List.map format xs) ^ ">"
    | MSet [] => "{}"
    | MSet xs => "{ " ^ String.concatWith ", " (List.map format xs) ^ " }"
    | MMap _ => "<Map>"
  end

  (* ---- Pure functional recursive-descent Magma ASCII literal parser ---- *)

  local
    val zeroI : IntInf.int = IntInf.fromInt 0
    val maxParseDepth : int = 256

  fun parseErr (msg : string) : 'a =
    MathError.raiseError (MathError.Domain, "MagmaVal.parseLiteral", msg)

  fun isSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun isDigit (c : char) : bool = c >= #"0" andalso c <= #"9"

  fun isIdentCont (c : char) : bool =
    (c >= #"a" andalso c <= #"z")
    orelse (c >= #"A" andalso c <= #"Z")
    orelse isDigit c
    orelse c = #"_"

  fun skipWs (s : string, i : int) : int =
    if i < String.size s andalso isSpace (String.sub (s, i)) then
      skipWs (s, i + 1)
    else i

  fun parseSignedInt (s : string, i0 : int) : IntInf.int * int =
    let
      val len = String.size s
      val (neg, i1) =
        if i0 < len andalso String.sub (s, i0) = #"-" then (true, i0 + 1)
        else if i0 < len andalso String.sub (s, i0) = #"+" then (false, i0 + 1)
        else (false, i0)
      val ten = IntInf.fromInt 10
      fun readDigits (i, acc, count) =
        if i < len andalso isDigit (String.sub (s, i)) then
          let
            val d = IntInf.fromInt (Char.ord (String.sub (s, i)) - Char.ord #"0")
          in
            readDigits (i + 1, IntInf.+ (IntInf.* (acc, ten), d), count + 1)
          end
        else if count = 0 then
          parseErr ("expected integer digit at offset " ^ Int.toString i1)
        else
          (if neg then IntInf.~ acc else acc, i)
    in
      readDigits (i1, zeroI, 0)
    end

  fun parseStringLit (s : string, i0 : int) : string * int =
    let
      val len = String.size s
      fun loop (i, acc) =
        if i >= len then parseErr "unterminated string literal"
        else
          let val c = String.sub (s, i) in
            if c = #"\"" then (String.concat (List.rev acc), i + 1)
            else if c = #"\\" then
              if i + 1 >= len then parseErr "unterminated escape sequence in string literal"
              else
                let
                  val esc =
                    case String.sub (s, i + 1) of
                      #"\"" => "\""
                    | #"\\" => "\\"
                    | #"n" => "\n"
                    | #"t" => "\t"
                    | #"r" => "\r"
                    | bad => parseErr ("invalid escape sequence \\" ^ String.str bad)
                in
                  loop (i + 2, esc :: acc)
                end
            else
              loop (i + 1, String.str c :: acc)
          end
    in
      loop (i0 + 1, [])
    end

  fun matchWord (s : string, i : int, word : string) : int option =
    let
      val wlen = String.size word
      val slen = String.size s
    in
      if i + wlen <= slen
         andalso String.substring (s, i, wlen) = word
         andalso (i + wlen = slen orelse not (isIdentCont (String.sub (s, i + wlen))))
      then SOME (i + wlen)
      else NONE
    end

  fun parseExpr (depth : int, s : string, i0 : int) : t * int =
    if depth > maxParseDepth then
      parseErr "maximum literal nesting depth exceeded"
    else
      let
        val i = skipWs (s, i0)
        val len = String.size s
      in
        if i >= len then parseErr "unexpected end of input"
        else
          let val c = String.sub (s, i) in
            if c = #"\"" then
              let val (strVal, next) = parseStringLit (s, i) in
                (MString strVal, next)
              end
            else if c = #"[" then
              let val (xs, next) = parseDelimited (depth + 1, s, i + 1, #"]") in
                (MList xs, next)
              end
            else if c = #"<" then
              let val (xs, next) = parseDelimited (depth + 1, s, i + 1, #">") in
                (MTuple xs, next)
              end
            else if c = #"{" then
              let val (xs, next) = parseDelimited (depth + 1, s, i + 1, #"}") in
                (MSet xs, next)
              end
            else if c = #"-" orelse c = #"+" orelse isDigit c then
              let
                val (num, i1) = parseSignedInt (s, i)
                val i2 = skipWs (s, i1)
              in
                if i2 < len andalso String.sub (s, i2) = #"/" then
                  let
                    val i3 = skipWs (s, i2 + 1)
                    val (den, i4) = parseSignedInt (s, i3)
                  in
                    if den = zeroI then
                      parseErr "zero denominator in rational literal"
                    else
                      (MRat (Rational.make (num, den)), i4)
                  end
                else
                  (MInt num, i1)
              end
            else
              case matchWord (s, i, "true") of
                SOME next => (MBool true, next)
              | NONE =>
                  (case matchWord (s, i, "false") of
                     SOME next => (MBool false, next)
                   | NONE =>
                       parseErr ("unexpected token at offset " ^ Int.toString i))
          end
      end

  and parseDelimited (depth : int, s : string, i0 : int, closeCh : char) : t list * int =
    let
      val len = String.size s
      val i1 = skipWs (s, i0)
      fun loop (idx, acc) =
        let
          val (elem, idx1) = parseExpr (depth, s, idx)
          val idx2 = skipWs (s, idx1)
        in
          if idx2 >= len then
            parseErr ("unclosed delimiter, expected '" ^ String.str closeCh ^ "'")
          else
            let val ch = String.sub (s, idx2) in
              if ch = closeCh then (List.rev (elem :: acc), idx2 + 1)
              else if ch = #"," then loop (idx2 + 1, elem :: acc)
              else parseErr ("expected ',' or '" ^ String.str closeCh ^ "' at offset " ^ Int.toString idx2)
            end
        end
    in
      if i1 >= len then
        parseErr ("unclosed delimiter, expected '" ^ String.str closeCh ^ "'")
      else if String.sub (s, i1) = closeCh then
        ([], i1 + 1)
      else
        loop (i1, [])
    end

  in
    fun parseLiteral (text : string) : t =
      let
        val (v, next) = parseExpr (0, text, 0)
        val tail = skipWs (text, next)
      in
        if tail = String.size text then v
        else parseErr ("unexpected trailing input at offset " ^ Int.toString tail)
      end
  end
end
