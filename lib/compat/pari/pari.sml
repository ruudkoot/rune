(* Complete shallow PARI/GP 2.19.1 mathematical compatibility facade
   (`structure Pari :> PARI`) covering all 1,101 in-scope mathematical GP
   functions over `PariGen.ctx` and `PariGen.gen`.

   Delegates the 493 lower-domain functions directly to `PariPart1`,
   extends the 7 lower-domain member functions and 17 `lfun*` functions to
   full upper-domain objects, and implements all 584 upper-domain GP wrappers
   as thin typed adapters over `lib/math/{nf,csa,curve,modform,lfun}`.

   Pure SML '97; zero prim extensions, zero C FFI, zero non-ASCII bytes, zero
   top-level `open`.

   Area: Mathematics

   Implements: PARI *)

structure Pari :> PARI =
struct
  structure PG = PariGen
  structure PP = PariPart1

  type args = PG.gen list

  (* ---- Internal constants and error helpers ---- *)

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4

  fun argErr (oper : string, msg : string) : 'a =
    MathError.raiseError (MathError.Domain, "Pari." ^ oper, msg)

  fun expect0 (oper : string) (xs : args) : unit =
    case xs of
        [] => ()
      | _ => argErr (oper, "expected 0 arguments")

  fun expect1 (oper : string) (xs : args) : PG.gen =
    case xs of
        [a] => a
      | _ => argErr (oper, "expected 1 argument")

  fun expect2 (oper : string) (xs : args) : PG.gen * PG.gen =
    case xs of
        [a, b] => (a, b)
      | _ => argErr (oper, "expected 2 arguments")

  fun expect3 (oper : string) (xs : args) : PG.gen * PG.gen * PG.gen =
    case xs of
        [a, b, c] => (a, b, c)
      | _ => argErr (oper, "expected 3 arguments")

  fun expect4 (oper : string) (xs : args) : PG.gen * PG.gen * PG.gen * PG.gen =
    case xs of
        [a, b, c, d] => (a, b, c, d)
      | _ => argErr (oper, "expected 4 arguments")

  fun asInt (oper : string) (g : PG.gen) : IntInf.int =
    case g of
        PG.GInt n => n
      | _ => argErr (oper, "expected t_INT")

  fun intInfToSmall (oper : string) (n : IntInf.int) : int =
    IntInf.toInt n handle Overflow => argErr (oper, "integer out of small int range")

  fun asSmallInt (oper : string) (g : PG.gen) : int =
    intInfToSmall oper (asInt oper g)

  fun checkPrec (c : PG.ctx, oper : string, bits : int) : int =
    let
      val () = MathBudget.checkBits (#budget c, "Pari." ^ oper, bits)
    in
      bits
    end

  fun checkRectMat (oper : string) (m : 'a vector vector) : int * int =
    let
      val nr = Vector.length m
    in
      if nr = 0 then (0, 0)
      else
        let
          val nc = Vector.length (Vector.sub (m, 0))
          fun chk i =
            if i >= nr then ()
            else if Vector.length (Vector.sub (m, i)) <> nc then
              argErr (oper, "ragged matrix row lengths")
            else chk (i + 1)
          val () = chk 1
        in
          (nr, nc)
        end
    end

  fun isVecLike (g : PG.gen) : bool =
    case g of
        PG.GVec _ => true
      | PG.GCol _ => true
      | PG.GList _ => true
      | PG.GVecSmall _ => true
      | _ => false

  fun asBoolFlag (oper : string) (g : PG.gen) : bool =
    case g of
        PG.GInt n => n <> zeroI
      | _ => argErr (oper, "expected integer flag")

  fun asRat (oper : string) (g : PG.gen) : Rational.t =
    case g of
        PG.GInt n => Rational.fromIntInf n
      | PG.GFrac r => r
      | _ => argErr (oper, "expected t_INT or t_FRAC")

  fun asStr (oper : string) (g : PG.gen) : string =
    case g of
        PG.GStr s => s
      | _ => argErr (oper, "expected t_STR")

  fun asClosure (oper : string) (g : PG.gen) : PG.ctx * PG.gen list -> PG.gen =
    case g of
        PG.GClosure f => f
      | _ => argErr (oper, "expected t_CLOSURE")

  fun asVec (oper : string) (g : PG.gen) : PG.gen vector =
    case g of
        PG.GVec v => v
      | PG.GCol v => v
      | PG.GList xs => Vector.fromList xs
      | PG.GVecSmall v => Vector.map (fn n => PG.GInt (IntInf.fromInt n)) v
      | _ => argErr (oper, "expected vector")

  fun asVecList (oper : string) (g : PG.gen) : PG.gen list =
    case g of
        PG.GVec v => Vector.foldr op :: [] v
      | PG.GCol v => Vector.foldr op :: [] v
      | PG.GList xs => xs
      | PG.GVecSmall v => Vector.foldr (fn (n, acc) => PG.GInt (IntInf.fromInt n) :: acc) [] v
      | _ => argErr (oper, "expected vector")

  fun isEmptyOrZeroOpt (g : PG.gen) : bool =
    case g of
        PG.GInt n => n = zeroI
      | PG.GVec v => Vector.length v = 0
      | PG.GCol v => Vector.length v = 0
      | PG.GList [] => true
      | _ => false

  fun optVarName (default : string) (g : PG.gen) : string =
    case g of
        PG.GStr s => s
      | PG.GPol (v, _) => v
      | PG.GSer (v, _, _) => v
      | PG.GPolMod (v, _, _) => v
      | _ => default

  fun ratToGen (r : Rational.t) : PG.gen =
    if Rational.isInt r then PG.GInt (Rational.num r)
    else PG.GFrac r

  fun cballToGen (z : ComplexBall.t) : PG.gen =
    if ComplexBall.isReal z then PG.GReal (ComplexBall.re z)
    else PG.GComplex z

  fun boolToGen (b : bool) : PG.gen =
    PG.GInt (IntInf.fromInt (if b then 1 else 0))

  fun isZeroGen (g : PG.gen) : bool =
    case g of
        PG.GInt n => n = zeroI
      | PG.GFrac r => Rational.isZero r
      | PG.GReal x => RealBall.isZero x
      | PG.GComplex z => ComplexBall.isZero z
      | PG.GIntMod (_, e) => Zn.isZero e
      | PG.GFfElt (_, e) => FiniteField.isZero e
      | PG.GPadic (_, x) => Padic.isZero x
      | PG.GPol (_, cs) => Vector.foldl (fn (a, acc) => acc andalso isZeroGen a) true cs
      | _ => false

  fun intPolyToGen (v : string, p : IntPoly.t) : PG.gen =
    PG.GPol (v, Vector.map PG.GInt (IntPoly.toCoeffs p))

  fun ratPolyToGen (v : string, p : RatPoly.t) : PG.gen =
    PG.GPol (v, Vector.map ratToGen (RatPoly.toCoeffs p))

  fun genToIntPoly (oper : string) (g : PG.gen) : string * IntPoly.t =
    case g of
        PG.GPol (v, cs) => (v, IntPoly.fromCoeffs (Vector.map (asInt oper) cs))
      | PG.GInt n => ("x", IntPoly.const n)
      | _ => argErr (oper, "expected integer polynomial")

  fun genToRatPoly (oper : string) (g : PG.gen) : string * RatPoly.t =
    case g of
        PG.GPol (v, cs) => (v, RatPoly.fromCoeffs (Vector.map (asRat oper) cs))
      | PG.GPolMod (v, num, _) => genToRatPoly oper num
      | PG.GInt n => ("x", RatPoly.const (Rational.fromIntInf n))
      | PG.GFrac r => ("x", RatPoly.const r)
      | _ => argErr (oper, "expected rational polynomial")

  fun intMatToGen (m : IntMat.t) : PG.gen =
    PG.GMat (Vector.map (Vector.map PG.GInt) (IntMat.toRows m))

  fun ratMatToGen (m : RatMat.t) : PG.gen =
    PG.GMat (Vector.map (Vector.map ratToGen) (RatMat.toRows m))

  fun genToIntMat (oper : string) (g : PG.gen) : IntMat.t =
    case g of
        PG.GMat m => IntMat.fromRows (Vector.map (Vector.map (asInt oper)) m)
      | _ => argErr (oper, "expected integer matrix")

  fun genToRatMat (oper : string) (g : PG.gen) : RatMat.t =
    case g of
        PG.GMat m => RatMat.fromRows (Vector.map (Vector.map (asRat oper)) m)
      | _ => argErr (oper, "expected rational matrix")

  fun realMatToGen (m : BallLinAlg.real_mat) : PG.gen =
    PG.GMat (Vector.fromList (List.map (fn row =>
      Vector.fromList (List.map PG.GReal row)) (BallLinAlg.realToLists m)))

  fun complexMatToGen (m : BallLinAlg.complex_mat) : PG.gen =
    PG.GMat (Vector.fromList (List.map (fn row =>
      Vector.fromList (List.map cballToGen row)) (BallLinAlg.complexToLists m)))

  fun genToRealMat (c : PG.ctx) (oper : string) (g : PG.gen) : BallLinAlg.real_mat =
    case g of
        PG.GMat m =>
          let
            val rows = Vector.foldr (fn (r, acc) =>
              Vector.foldr (fn (x, rAcc) => PG.toRealBall (c, x) :: rAcc) [] r :: acc) [] m
          in
            BallLinAlg.realFromLists rows
          end
      | _ => argErr (oper, "expected real matrix")

  fun genToComplexMat (c : PG.ctx) (oper : string) (g : PG.gen) : BallLinAlg.complex_mat =
    case g of
        PG.GMat m =>
          let
            val rows = Vector.foldr (fn (r, acc) =>
              Vector.foldr (fn (x, rAcc) => PG.toComplexBall (c, x) :: rAcc) [] r :: acc) [] m
          in
            BallLinAlg.complexFromLists rows
          end
      | _ => argErr (oper, "expected complex matrix")

  fun factorToGen (fac : FactorInt.factorization) : PG.gen =
    let
      val rows0 = List.map (fn (p, e) =>
        Vector.fromList [PG.GInt p, PG.GInt (IntInf.fromInt e)]) (#factors fac)
      val rows =
        if #sign fac < 0 then
          Vector.fromList [PG.GInt (IntInf.fromInt ~1), PG.GInt oneI] :: rows0
        else if #sign fac = 0 then
          [Vector.fromList [PG.GInt zeroI, PG.GInt oneI]]
        else rows0
    in
      PG.GMat (Vector.fromList rows)
    end

  fun genToFactor (oper : string) (g : PG.gen) : FactorInt.factorization =
    case g of
        PG.GMat m =>
          let
            val nr = Vector.length m
            fun loop (i, sgn, acc) =
              if i >= nr then {sign = sgn, factors = List.rev acc, provenance = MathError.Proven}
              else
                let
                  val row = Vector.sub (m, i)
                  val _ = if Vector.length row <> 2 then argErr (oper, "expected 2-column factorization matrix") else ()
                  val p = asInt oper (Vector.sub (row, 0))
                  val e = asSmallInt oper (Vector.sub (row, 1))
                in
                  if p = IntInf.fromInt ~1 then
                    loop (i + 1, if e mod 2 = 1 then ~sgn else sgn, acc)
                  else if p = zeroI then
                    {sign = 0, factors = [], provenance = MathError.Proven}
                  else
                    loop (i + 1, sgn, (p, e) :: acc)
                end
          in
            loop (0, 1, [])
          end
      | _ => argErr (oper, "expected factorization matrix")

  fun permToGen (p : Perm.t) : PG.gen =
    PG.GVecSmall (Perm.toImages p)

  fun genToPerm (oper : string) (g : PG.gen) : Perm.t =
    case g of
        PG.GVecSmall v => Perm.fromImages v
      | PG.GVec v => Perm.fromImages (Vector.map (asSmallInt oper) v)
      | PG.GCol v => Perm.fromImages (Vector.map (asSmallInt oper) v)
      | _ => argErr (oper, "expected permutation vector")

  fun ratInverseImageRight (a : RatMat.t, b : RatMat.t) : RatMat.t option =
    Option.map RatMat.transpose (RatMat.inverseImage (RatMat.transpose a, RatMat.transpose b))

  fun intMatRevBoth (m : IntMat.t) : IntMat.t =
    let
      val nr = IntMat.rows m
      val nc = IntMat.cols m
    in
      IntMat.tabulate (nr, nc, fn (i, j) => IntMat.sub (m, nr - 1 - i, nc - 1 - j))
    end

  fun subgroupToGen (sub : AbelianGroup.subgroup) : PG.gen =
    let
      val rows = #hnfRows sub
      val m = Vector.length rows
    in
      if m = 0 then PG.GMat (Vector.fromList [])
      else
        let
          val k = Vector.length (Vector.sub (rows, 0))
        in
          if k = 0 then PG.GMat (Vector.fromList [])
          else
            PG.GMat (Vector.tabulate (k, fn r =>
              Vector.tabulate (m, fn c =>
                PG.GInt (Vector.sub (Vector.sub (rows, m - 1 - c), k - 1 - r)))))
        end
    end

  fun genToSubgroup (oper : string) (g : PG.gen) : AbelianGroup.subgroup =
    case g of
        PG.GMat m =>
          let
            val (nr, nc) = checkRectMat oper m
            val cols = Vector.map (Vector.map (asInt oper)) m
          in
            if nr = 0 orelse nc = 0 then {index = SOME oneI, hnfRows = Vector.fromList []}
            else
              let
                val ascRows = Vector.tabulate (nc, fn i =>
                  Vector.tabulate (nr, fn j => Vector.sub (Vector.sub (cols, nr - 1 - j), nc - 1 - i)))
                val idx =
                  if nr = nc then IntInf.abs (IntMat.det (IntMat.fromRows ascRows))
                  else oneI
              in
                {index = SOME idx, hnfRows = ascRows}
              end
          end
      | PG.GVec v =>
          if Vector.length v = 0 then {index = SOME oneI, hnfRows = Vector.fromList []}
          else argErr (oper, "expected HNF subgroup matrix")
      | _ => argErr (oper, "expected HNF subgroup matrix")

  fun abGroupToGen (grp : AbelianGroup.t, gens : PG.gen list) : PG.gen =
    PG.GVec (Vector.fromList [
      PG.GInt (AbelianGroup.order grp),
      PG.GVec (Vector.fromList (List.map PG.GInt (List.rev (AbelianGroup.invariants grp)))),
      PG.GVec (Vector.fromList (List.rev gens))
    ])

  fun sl2ToGen (m : Qfb.sl2) : PG.gen =
    PG.GMat (Vector.fromList [
      Vector.fromList [PG.GInt (#u00 m), PG.GInt (#u01 m)],
      Vector.fromList [PG.GInt (#u10 m), PG.GInt (#u11 m)]
    ])

  fun genToSl2 (oper : string) (g : PG.gen) : Qfb.sl2 =
    let
      val m = genToIntMat oper g
    in
      if IntMat.rows m = 2 andalso IntMat.cols m = 2 then
        {u00 = IntMat.sub (m, 0, 0),
         u01 = IntMat.sub (m, 0, 1),
         u10 = IntMat.sub (m, 1, 0),
         u11 = IntMat.sub (m, 1, 1)}
      else argErr (oper, "expected 2x2 SL_2(Z) matrix")
    end

  fun cuspToGen (cuspOpt : Rational.t option) : PG.gen =
    case cuspOpt of
        NONE => PG.GInf 1
      | SOME q => ratToGen q

  fun genToCusp (oper : string) (g : PG.gen) : Rational.t option =
    case g of
        PG.GInf _ => NONE
      | PG.GInt n => SOME (Rational.fromIntInf n)
      | PG.GFrac r => SOME r
      | PG.GVec v =>
          if Vector.length v = 2 then
            let
              val a = asInt oper (Vector.sub (v, 0))
              val b = asInt oper (Vector.sub (v, 1))
            in
              if b = zeroI then NONE else SOME (Rational.make (a, b))
            end
          else argErr (oper, "expected rational cusp or oo")
      | _ => argErr (oper, "expected rational cusp or oo")

  fun serRatToGen (vname : PG.var_name, s : Rational.t PowerSeries.ser) : PG.gen =
    let
      val rCtx = #ring RingCtx.ratFieldCtx
      val valn = PowerSeries.valuation s
      val n = PowerSeries.relPrec s
      val coeffs = Vector.tabulate (n, fn i =>
        ratToGen (PowerSeries.coeff rCtx (s, valn + i)))
    in
      PG.GSer (vname, valn, coeffs)
    end

  fun serPadicToGen (vname : PG.var_name, f : Padic.field, relPrec : int, s : Padic.t PowerSeries.ser) : PG.gen =
    let
      val rCtx = #ring (#field (Padic.valuedFieldCtx (f, relPrec)))
      val valn = PowerSeries.valuation s
      val n = PowerSeries.relPrec s
      val coeffs = Vector.tabulate (n, fn i =>
        PG.GPadic (f, PowerSeries.coeff rCtx (s, valn + i)))
    in
      PG.GSer (vname, valn, coeffs)
    end

  fun cFieldCtx (prec : int) : ComplexBall.t RingCtx.field_ctx =
    let
      val r : ComplexBall.t RingCtx.ring_ctx = {
        name = "C",
        isCommutative = true,
        characteristic = zeroI,
        zero = ComplexBall.zero,
        one = ComplexBall.one,
        isZero = ComplexBall.isZero,
        equal = fn (a, b) => ComplexBall.eq (a, b) = RealBall.SurelyTrue,
        compare = fn _ => EQUAL,
        toString = fn z => ComplexBall.toString {digits = 20, mode = RealBall.FmtMidpoint} z,
        add = fn (a, b) => ComplexBall.add prec (a, b),
        sub = fn (a, b) => ComplexBall.sub prec (a, b),
        neg = ComplexBall.neg,
        mul = fn (a, b) => ComplexBall.mul prec (a, b),
        fromInt = ComplexBall.fromIntInf,
        invOpt = fn z =>
          if ComplexBall.containsZero z then NONE
          else SOME (ComplexBall.inv prec z)
      }
    in
      {ring = r,
       inv = fn z => ComplexBall.inv prec z,
       divF = fn (a, b) => ComplexBall.divide prec (a, b),
       fromRational = ComplexBall.fromRational prec}
    end

  (* ---- Opaque upper-domain handle carrier ---- *)

  datatype domain_handle =
      HNf of Nf.t
    | HBnf of Bnf.t
    | HBnr of Bnr.t * Ideal.t list option
    | HRnf of Rnf.t
    | HRelElt of Rnf.t * Rnf.rel_elt
    | HBid of Nf.t * Ideal.modulus * Ideal.bid
    | HGalois of Galois.t * IntPoly.t
    | HGChar of GChar.t * Bnf.t * Ideal.modulus
    | HGCharChi of GChar.t * GChar.chi
    | HThue of Thue.t * IntPoly.t
    | HModPr of Nf.t * Nf.prime_ideal * Nf.modpr * FiniteField.field
    | HQuadClassUnit of QuadField.class_unit
    | HSUnit of Bnf.t * Nf.prime_ideal list * Bnf.sunit_data
    | HRnfNormCtx of Rnf.norm_ctx * Nf.t * Nf.elt PolyCtx.poly * Rnf.t option ref
    | HAssocAlg of AssocAlg.t
    | HCsAlg of CsAlg.t
    | HCsElt of CsAlg.t * CsAlg.elt
    | HCsModPr of CsAlg.t * Nf.prime_ideal * CsAlg.modpr
    | HCsLattice of CsAlg.t * CsAlg.lattice
    | HEllQ of Ell.curve_q
    | HEllNf of Nf.t * Ell.curve_nf * Nf.elt Ell.weierstrass
    | HEllFf of FiniteField.field * Ell.curve_ff * FiniteField.elt Ell.weierstrass
    | HEllC of Ell.curve_c * ComplexBall.t Ell.weierstrass
    | HEllPadic of Padic.field * int * Ell.curve_padic * Padic.t Ell.weierstrass
    | HEllRankCtx of Ell.rank_ctx * Ell.curve_q
    | HEllIsogenyQ of Rational.t Ell.isogeny_map
    | HEllIsogenyNf of Nf.t * Nf.elt Ell.isogeny_map
    | HEllIsogenyFf of FiniteField.field * FiniteField.elt Ell.isogeny_map
    | HEllIsogenyC of ComplexBall.t Ell.isogeny_map
    | HEllIsogenyPadic of Padic.field * int * Padic.t Ell.isogeny_map
    | HModFormSpace of ModForm.space * ModForm.params * ModForm.subspace_kind
    | HModForm of ModForm.form
    | HModFormAtkin of ModForm.atkin_data * ModForm.space
    | HModFormSym of ModForm.mf_symbol * ModForm.space * ModForm.form
    | HModSymSpace of ModSym.space
    | HModSymSub of ModSym.space * ModSym.subspace
    | HModSym of ModSym.space * ModSym.sym
    | HModSymOms of ModSym.padic_ctx * ModSym.sym * ModSym.oms
    | HModSymPadicCtx of ModSym.padic_ctx * IntInf.int * int
    | HModSymPadicMom of ModSym.padic_moments * IntInf.int * int
    | HLFun of LFun.t
    | HHgm of Hgm.t

  exception WrapHandle of domain_handle

  val handleMarker : string = "__rune_pari_handle__"

  fun makeTag (h : domain_handle) : PG.gen =
    PG.GVec (Vector.fromList [
      PG.GStr handleMarker,
      PG.GClosure (fn _ => raise WrapHandle h)
    ])

  fun wrapVec (visible : PG.gen list, h : domain_handle) : PG.gen =
    PG.GVec (Vector.fromList (visible @ [makeTag h]))

  fun unwrapOpt (g : PG.gen) : domain_handle option =
    case g of
        PG.GVec v =>
          let
            val n = Vector.length v
          in
            if n = 0 then NONE
            else
              case Vector.sub (v, n - 1) of
                  PG.GVec pair =>
                    if Vector.length pair = 2 then
                      (case (Vector.sub (pair, 0), Vector.sub (pair, 1)) of
                           (PG.GStr m, PG.GClosure f) =>
                             if m = handleMarker then
                               ((let val _ = f (PG.defaultCtx, []) in NONE end)
                                handle WrapHandle h => SOME h
                                     | _ => NONE)
                             else NONE
                         | _ => NONE)
                    else NONE
                | _ => NONE
          end
      | _ => NONE

  (* ---- Number-field, ideal, and algebra conversion helpers ---- *)

  fun nfEltToCol (x : Nf.elt) : PG.gen =
    PG.GCol (Vector.map ratToGen (Nf.toCoords x))

  fun ratPolyFromGen (oper : string) (g : PG.gen) : RatPoly.t =
    #2 (genToRatPoly oper g)

  fun genToNfElt (oper : string) (k : Nf.t) (g : PG.gen) : Nf.elt =
    let
      val n = Nf.degree k
    in
      case g of
          PG.GInt m =>
            Nf.algToBasis (k, RatPoly.const (Rational.fromIntInf m))
        | PG.GFrac r =>
            Nf.algToBasis (k, RatPoly.const r)
        | PG.GCol v =>
            if Vector.length v = n then
              Nf.fromCoords (Vector.map (asRat oper) v)
            else argErr (oper, "number field element vector length mismatch")
        | PG.GVec v =>
            if Vector.length v = n then
              Nf.fromCoords (Vector.map (asRat oper) v)
            else argErr (oper, "number field element vector length mismatch")
        | PG.GPol _ =>
            Nf.algToBasis (k, ratPolyFromGen oper g)
        | PG.GPolMod (_, num, _) =>
            Nf.algToBasis (k, ratPolyFromGen oper num)
        | PG.GQuad (_, c0, c1) =>
            Nf.algToBasis (k, RatPoly.fromCoeffs (Vector.fromList [asRat oper c0, asRat oper c1]))
        | _ => argErr (oper, "expected number field element")
    end

  fun nfEltToPolModVar (vname : string, k : Nf.t, x : Nf.elt) : PG.gen =
    if Nf.degree k = 1 then
      ratToGen (Vector.sub (Nf.toCoords x, 0))
    else
      PG.GPolMod (vname, ratPolyToGen (vname, Nf.basisToAlg (k, x)), intPolyToGen (vname, Nf.pol k))

  fun nfEltToPolMod (k : Nf.t, x : Nf.elt) : PG.gen =
    nfEltToPolModVar ("x", k, x)

  fun nfVarOf (g : PG.gen) : string =
    case g of
        PG.GVec v =>
          if Vector.length v >= 1 then
            (case Vector.sub (v, 0) of
                 PG.GPol (vn, _) => vn
               | PG.GVec v2 =>
                   if Vector.length v2 >= 7 then nfVarOf (Vector.sub (v2, 6))
                   else if Vector.length v >= 7 then nfVarOf (Vector.sub (v, 6))
                   else "x"
               | _ => "x")
          else "x"
      | _ => "x"

  fun genToNfEltPoly (oper : string) (k : Nf.t) (g : PG.gen) : string * Nf.elt PolyCtx.poly =
    let
      val rCtx = #ring (Nf.fieldCtx k)
    in
      case g of
          PG.GPol (v, cs) =>
            (v, PolyCtx.normalize rCtx (Vector.map (genToNfElt oper k) cs))
        | PG.GPolMod (v, num, _) =>
            genToNfEltPoly oper k num
        | _ =>
            ("y", PolyCtx.normalize rCtx (Vector.fromList [genToNfElt oper k g]))
    end

  fun nfEltPolyToGen (v : string, k : Nf.t, p : Nf.elt PolyCtx.poly) : PG.gen =
    PG.GPol (v, Vector.map nfEltToCol p)

  fun pridToGen (pr : Nf.prime_ideal) : PG.gen =
    PG.GVec (Vector.fromList [
      PG.GInt (#p pr),
      nfEltToCol (#gen pr),
      PG.GInt (IntInf.fromInt (#e pr)),
      PG.GInt (IntInf.fromInt (#f pr)),
      nfEltToCol (#antiUniformizer pr)
    ])

  fun isPridGen (g : PG.gen) : bool =
    case g of
        PG.GVec v =>
          Vector.length v = 5 andalso
          (case (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2), Vector.sub (v, 3), Vector.sub (v, 4)) of
               (PG.GInt _, PG.GCol _, PG.GInt _, PG.GInt _, PG.GCol _) => true
             | _ => false)
      | _ => false

  fun genToPrid (oper : string) (k : Nf.t) (g : PG.gen) : Nf.prime_ideal =
    case g of
        PG.GVec v =>
          if Vector.length v = 5 then
            {p = asInt oper (Vector.sub (v, 0)),
             gen = genToNfElt oper k (Vector.sub (v, 1)),
             e = asSmallInt oper (Vector.sub (v, 2)),
             f = asSmallInt oper (Vector.sub (v, 3)),
             antiUniformizer = genToNfElt oper k (Vector.sub (v, 4))}
          else argErr (oper, "expected 5-element prime ideal (prid)")
      | _ => argErr (oper, "expected prime ideal (prid)")

  fun idealToGen (idl : Ideal.t) : PG.gen =
    let
      val (m, d) = Ideal.toMatrix idl
      val rows = IntMat.toRows m
    in
      PG.GMat (Vector.map (Vector.map (fn x => ratToGen (Rational.make (x, d)))) rows)
    end

  fun genToIdeal (oper : string) (k : Nf.t) (g : PG.gen) : Ideal.t =
    let
      val n = Nf.degree k
    in
      case g of
          PG.GInt m => Ideal.fromInt (k, m)
        | PG.GFrac r => Ideal.hnf (k, [Nf.algToBasis (k, RatPoly.const r)])
        | PG.GMat m =>
            let
              val (nr, nc) = checkRectMat oper m
              val _ = if nr <> n then argErr (oper, "ideal matrix row count does not match field degree") else ()
              val gens = List.tabulate (nc, fn j =>
                Nf.fromCoords (Vector.tabulate (n, fn i =>
                  asRat oper (Vector.sub (Vector.sub (m, i), j)))))
            in
              Ideal.hnf (k, gens)
            end
        | PG.GVec v =>
            if isPridGen g then
              Ideal.fromPrime (k, genToPrid oper k g)
            else if Vector.length v = 2 then
              let
                val a = genToNfElt oper k (Vector.sub (v, 0))
                val b = genToNfElt oper k (Vector.sub (v, 1))
              in
                Ideal.fromTwoElt (k, a, b)
              end
            else
              Ideal.hnf (k, Vector.foldr (fn (x, acc) => genToNfElt oper k x :: acc) [] v)
        | _ =>
            Ideal.hnf (k, [genToNfElt oper k g])
    end

  fun genToModulus (oper : string) (k : Nf.t) (g : PG.gen) : Ideal.modulus =
    let
      val (r1, _) = Nf.sign k
      val emptyArch = Vector.tabulate (r1, fn _ => false)
    in
      case g of
          PG.GVec v =>
            if Vector.length v = 2 andalso not (isPridGen g) andalso isVecLike (Vector.sub (v, 1)) then
              let
                val idl = genToIdeal oper k (Vector.sub (v, 0))
                val archSrc = asVec oper (Vector.sub (v, 1))
                val alen = Vector.length archSrc
                val () =
                  if alen = 0 orelse alen = r1 then ()
                  else argErr (oper, "archimedean modulus vector length must be 0 or r1")
                val arch = Vector.tabulate (r1, fn i =>
                  if i < alen then
                    let val bit = asInt oper (Vector.sub (archSrc, i)) in
                      if bit = zeroI then false
                      else if bit = oneI then true
                      else argErr (oper, "archimedean modulus entry must be 0 or 1")
                    end
                  else false)
              in
                (idl, arch)
              end
            else (genToIdeal oper k g, emptyArch)
        | _ => (genToIdeal oper k g, emptyArch)
    end

  fun modulusToGen (idl : Ideal.t, arch : bool vector) : PG.gen =
    PG.GVec (Vector.fromList [
      idealToGen idl,
      PG.GVec (Vector.map (fn b => PG.GInt (IntInf.fromInt (if b then 1 else 0))) arch)
    ])

  fun residueFieldFromModPr (k : Nf.t, pr : Nf.prime_ideal, mp : Nf.modpr) : FiniteField.field =
    let
      val p = #p pr
      val f = #f pr
    in
      if f = 1 then FiniteField.init (p, 1)
      else
        let
          val ffTmp = FiniteField.init (p, f)
          val tElt = FiniteField.fromCoeffs (ffTmp, Vector.fromList [zeroI, oneI])
          val genK = Nf.modPrLift (k, tElt, mp)
          val genFPow = Nf.eltPowModPr (k, genK, IntInf.fromInt f, mp)
          val remFF = Nf.modPr (k, genFPow, mp)
          val remCs = FiniteField.toCoeffs (ffTmp, remFF)
          val modCoeffs = Vector.tabulate (f + 1, fn i =>
            if i = f then oneI
            else
              let val ci = if i < Vector.length remCs then Vector.sub (remCs, i) else zeroI
              in IntInf.mod (IntInf.~ ci, p) end)
        in
          FiniteField.fromPoly (p, modCoeffs)
        end
    end

  fun wrapNfVar (vname : string, nf : Nf.t) : PG.gen =
    let
      val (r1, r2) = Nf.sign nf
    in
      wrapVec ([
        intPolyToGen (vname, Nf.pol nf),
        PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt r1), PG.GInt (IntInf.fromInt r2)]),
        PG.GInt (Nf.fieldDisc nf),
        PG.GInt (Nf.index nf),
        PG.GVec (Vector.fromList [
          realMatToGen (Nf.t2Matrix nf),
          intMatToGen (Nf.diff nf),
          ratMatToGen (Nf.codiff nf)
        ]),
        PG.GVec (Vector.map cballToGen (Nf.roots nf)),
        PG.GVec (Vector.map (fn p => ratPolyToGen (vname, p)) (Nf.zk nf)),
        PG.GInt zeroI
      ], HNf nf)
    end

  fun wrapNf (nf : Nf.t) : PG.gen =
    wrapNfVar ("x", nf)

  fun wrapBid (k : Nf.t, modl : Ideal.modulus, bid : Ideal.bid) : PG.gen =
    let
      val grp = Ideal.bidGroup bid
      val gens = List.map nfEltToCol (Ideal.bidGens bid)
    in
      wrapVec ([
        modulusToGen modl,
        abGroupToGen (grp, gens),
        PG.GInt zeroI
      ], HBid (k, modl, bid))
    end

  fun wrapBnfVar (vname : string, b : Bnf.t) : PG.gen =
    let
      val nf = Bnf.nf b
      val {group = grp, gens = clGens} = Bnf.classGroup b
      val clgpGen = abGroupToGen (grp, List.map idealToGen clGens)
      val regGen = PG.GReal (Bnf.regulator b)
      val (w, zeta) = Bnf.torsionUnit b
      val tuGen = PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt w), nfEltToCol zeta])
      val fuGen = PG.GVec (Vector.fromList (List.map nfEltToCol (Bnf.fundUnits b)))
      val emptyV = PG.GVec (Vector.fromList [])
    in
      wrapVec ([
        emptyV, emptyV, emptyV, emptyV, emptyV, emptyV,
        wrapNfVar (vname, nf),
        PG.GVec (Vector.fromList [clgpGen, regGen, emptyV, tuGen, fuGen]),
        fuGen
      ], HBnf b)
    end

  fun wrapBnf (b : Bnf.t) : PG.gen =
    wrapBnfVar ("x", b)

  fun wrapBnrVar (vname : string, r : Bnr.t, gensOpt : Ideal.t list option) : PG.gen =
    let
      val b = Bnr.bnf r
      val k = Bnf.nf b
      val modl = Bnr.modulus r
      val bid = Ideal.star (k, modl)
      val grp = Bnr.group r
      val clgpGen =
        case gensOpt of
            SOME gs => abGroupToGen (grp, List.map idealToGen gs)
          | NONE => PG.GVec (Vector.fromList [
                      PG.GInt (AbelianGroup.order grp),
                      PG.GVec (Vector.fromList (List.map PG.GInt (List.rev (AbelianGroup.invariants grp))))
                    ])
    in
      wrapVec ([
        wrapBnfVar (vname, b),
        wrapBid (k, modl, bid),
        PG.GVec (Vector.fromList []),
        PG.GVec (Vector.fromList []),
        clgpGen
      ], HBnr (r, gensOpt))
    end

  fun wrapBnr (r : Bnr.t, gensOpt : Ideal.t list option) : PG.gen =
    wrapBnrVar ("x", r, gensOpt)

  fun wrapRnf (r : Rnf.t, relPoly : Nf.elt PolyCtx.poly) : PG.gen =
    let
      val k = Rnf.baseNf r
      val absK = Rnf.absNf r
    in
      wrapVec ([
        nfEltPolyToGen ("y", k, relPoly),
        intPolyToGen ("x", Nf.pol absK),
        wrapNf k
      ], HRnf r)
    end

  fun wrapGalois (g : Galois.t, pol : IntPoly.t) : PG.gen =
    let
      val perms = Galois.group g
    in
      wrapVec ([
        intPolyToGen ("x", pol),
        PG.GInt (IntInf.fromInt (Galois.order g)),
        PG.GVec (Vector.fromList (List.map permToGen perms))
      ], HGalois (g, pol))
    end

  fun unwrapNf (oper : string) (g : PG.gen) : Nf.t =
    case unwrapOpt g of
        SOME (HNf k) => k
      | SOME (HBnf b) => Bnf.nf b
      | SOME (HBnr (r, _)) => Bnf.nf (Bnr.bnf r)
      | SOME (HRnf r) => Rnf.baseNf r
      | SOME (HBid (k, _, _)) => k
      | _ => argErr (oper, "expected nf (or bnf/bnr)")

  fun unwrapBnf (oper : string) (g : PG.gen) : Bnf.t =
    case unwrapOpt g of
        SOME (HBnf b) => b
      | SOME (HBnr (r, _)) => Bnr.bnf r
      | _ => argErr (oper, "expected bnf (or bnr)")

  fun unwrapBnr (oper : string) (g : PG.gen) : Bnr.t =
    case unwrapOpt g of
        SOME (HBnr (r, _)) => r
      | _ => argErr (oper, "expected bnr")

  fun unwrapBid (oper : string) (g : PG.gen) : Nf.t * Ideal.modulus * Ideal.bid =
    case unwrapOpt g of
        SOME (HBid x) => x
      | SOME (HBnr (r, _)) =>
          (case g of
               PG.GVec v =>
                 if Vector.length v >= 2 then
                   (case unwrapOpt (Vector.sub (v, 1)) of
                        SOME (HBid x) => x
                      | _ =>
                          let
                            val k = Bnf.nf (Bnr.bnf r)
                            val m = Bnr.modulus r
                          in
                            (k, m, Ideal.star (k, m))
                          end)
                 else
                   let
                     val k = Bnf.nf (Bnr.bnf r)
                     val m = Bnr.modulus r
                   in
                     (k, m, Ideal.star (k, m))
                   end
             | _ =>
                 let
                   val k = Bnf.nf (Bnr.bnf r)
                   val m = Bnr.modulus r
                 in
                   (k, m, Ideal.star (k, m))
                 end)
      | _ => argErr (oper, "expected bid (or bnr)")

  fun unwrapRnf (oper : string) (g : PG.gen) : Rnf.t =
    case unwrapOpt g of
        SOME (HRnf r) => r
      | _ => argErr (oper, "expected rnf")

  fun unwrapGalois (oper : string) (g : PG.gen) : Galois.t * IntPoly.t =
    case unwrapOpt g of
        SOME (HGalois x) => x
      | _ => argErr (oper, "expected galoisinit structure")

  (* ---- Elliptic curve wrapping/unwrapping helpers ---- *)

  fun qWeierstrassToC (prec : int) (w : Rational.t Ell.weierstrass) : ComplexBall.t Ell.weierstrass =
    {a1 = ComplexBall.fromRational prec (#a1 w),
     a2 = ComplexBall.fromRational prec (#a2 w),
     a3 = ComplexBall.fromRational prec (#a3 w),
     a4 = ComplexBall.fromRational prec (#a4 w),
     a6 = ComplexBall.fromRational prec (#a6 w)}

  fun wrapEllQ (e : Ell.curve_q) : PG.gen =
    let
      val w = Ell.modelQ e
      val inv = Ell.invariantsCtx RingCtx.ratFieldCtx w
    in
      wrapVec ([
        ratToGen (#a1 w), ratToGen (#a2 w), ratToGen (#a3 w), ratToGen (#a4 w), ratToGen (#a6 w),
        ratToGen (#b2 inv), ratToGen (#b4 inv), ratToGen (#b6 inv), ratToGen (#b8 inv),
        ratToGen (#c4 inv), ratToGen (#c6 inv), ratToGen (#disc inv), ratToGen (#j inv),
        PG.GInt zeroI,
        PG.GVec (Vector.fromList [])
      ], HEllQ e)
    end

  fun wrapEllNf (k : Nf.t, e : Ell.curve_nf, w : Nf.elt Ell.weierstrass) : PG.gen =
    let
      val inv = Ell.invariantsCtx (Nf.fieldCtx k) w
    in
      wrapVec ([
        nfEltToCol (#a1 w), nfEltToCol (#a2 w), nfEltToCol (#a3 w), nfEltToCol (#a4 w), nfEltToCol (#a6 w),
        nfEltToCol (#b2 inv), nfEltToCol (#b4 inv), nfEltToCol (#b6 inv), nfEltToCol (#b8 inv),
        nfEltToCol (#c4 inv), nfEltToCol (#c6 inv), nfEltToCol (#disc inv), nfEltToCol (#j inv),
        wrapNf k,
        PG.GVec (Vector.fromList [])
      ], HEllNf (k, e, w))
    end

  fun wrapEllFf (f : FiniteField.field, e : Ell.curve_ff, w : FiniteField.elt Ell.weierstrass) : PG.gen =
    let
      val inv = Ell.invariantsCtx (FiniteField.fieldCtx f) w
      fun ff x = PG.GFfElt (f, x)
    in
      wrapVec ([
        ff (#a1 w), ff (#a2 w), ff (#a3 w), ff (#a4 w), ff (#a6 w),
        ff (#b2 inv), ff (#b4 inv), ff (#b6 inv), ff (#b8 inv),
        ff (#c4 inv), ff (#c6 inv), ff (#disc inv), ff (#j inv),
        ff (FiniteField.gen f),
        PG.GVec (Vector.fromList [])
      ], HEllFf (f, e, w))
    end

  fun wrapEllC (prec : int, e : Ell.curve_c, w : ComplexBall.t Ell.weierstrass) : PG.gen =
    let
      val inv = Ell.invariantsCtx (cFieldCtx prec) w
    in
      wrapVec ([
        cballToGen (#a1 w), cballToGen (#a2 w), cballToGen (#a3 w), cballToGen (#a4 w), cballToGen (#a6 w),
        cballToGen (#b2 inv), cballToGen (#b4 inv), cballToGen (#b6 inv), cballToGen (#b8 inv),
        cballToGen (#c4 inv), cballToGen (#c6 inv), cballToGen (#disc inv), cballToGen (#j inv),
        PG.GInt oneI,
        PG.GVec (Vector.fromList [])
      ], HEllC (e, w))
    end

  fun wrapEllPadic (f : Padic.field, relPrec : int, e : Ell.curve_padic, w : Padic.t Ell.weierstrass) : PG.gen =
    let
      val inv = Ell.invariantsCtx (#field (Padic.valuedFieldCtx (f, relPrec))) w
      fun pd x = PG.GPadic (f, x)
    in
      wrapVec ([
        pd (#a1 w), pd (#a2 w), pd (#a3 w), pd (#a4 w), pd (#a6 w),
        pd (#b2 inv), pd (#b4 inv), pd (#b6 inv), pd (#b8 inv),
        pd (#c4 inv), pd (#c6 inv), pd (#disc inv), pd (#j inv),
        PG.GPadic (f, Padic.zero (f, relPrec)),
        PG.GVec (Vector.fromList [])
      ], HEllPadic (f, relPrec, e, w))
    end

  fun rawVecToEllQ (c : PG.ctx) (oper : string) (g : PG.gen) : Ell.curve_q option =
    case g of
        PG.GVec v =>
          if Vector.length v = 2 then
            let
              val a4 = asRat oper (Vector.sub (v, 0))
              val a6 = asRat oper (Vector.sub (v, 1))
              val z = Rational.zero
            in
              SOME (Ell.initQ {model = {a1 = z, a2 = z, a3 = z, a4 = a4, a6 = a6}, prec = #bitPrec c})
            end
          else if Vector.length v = 5 then
            let
              val w = {a1 = asRat oper (Vector.sub (v, 0)),
                       a2 = asRat oper (Vector.sub (v, 1)),
                       a3 = asRat oper (Vector.sub (v, 2)),
                       a4 = asRat oper (Vector.sub (v, 3)),
                       a6 = asRat oper (Vector.sub (v, 4))}
            in
              SOME (Ell.initQ {model = w, prec = #bitPrec c})
            end
          else NONE
      | _ => NONE

  fun unwrapEllQ (c : PG.ctx) (oper : string) (g : PG.gen) : Ell.curve_q =
    case unwrapOpt g of
        SOME (HEllQ e) => e
      | _ =>
          (case rawVecToEllQ c oper g of
               SOME e => e
             | NONE => argErr (oper, "expected elliptic curve over Q"))

  fun unwrapEllC (c : PG.ctx) (oper : string) (g : PG.gen) : Ell.curve_c =
    case unwrapOpt g of
        SOME (HEllC (e, _)) => e
      | SOME (HEllQ e) => Ell.initC (#bitPrec c) (qWeierstrassToC (#bitPrec c) (Ell.modelQ e))
      | _ => argErr (oper, "expected elliptic curve over C or Q")

  fun ellPointToGen (toG : 'a -> PG.gen) (pt : 'a Ell.point) : PG.gen =
    case pt of
        Ell.Inf => PG.GVec (Vector.fromList [PG.GInt zeroI])
      | Ell.Affine (x, y) => PG.GVec (Vector.fromList [toG x, toG y])

  fun genToEllPoint (oper : string) (fromG : PG.gen -> 'a) (g : PG.gen) : 'a Ell.point =
    case g of
        PG.GInf _ => Ell.Inf
      | PG.GVec v =>
          if Vector.length v <= 1 then Ell.Inf
          else if Vector.length v = 2 then Ell.Affine (fromG (Vector.sub (v, 0)), fromG (Vector.sub (v, 1)))
          else argErr (oper, "expected elliptic curve point [x, y] or [0]")
      | PG.GCol v =>
          if Vector.length v <= 1 then Ell.Inf
          else if Vector.length v = 2 then Ell.Affine (fromG (Vector.sub (v, 0)), fromG (Vector.sub (v, 1)))
          else argErr (oper, "expected elliptic curve point [x, y] or [0]")
      | _ => argErr (oper, "expected elliptic curve point")

  fun ellChangeToGen (toG : 'a -> PG.gen) (ch : 'a Ell.change) : PG.gen =
    PG.GVec (Vector.fromList [toG (#u ch), toG (#r ch), toG (#s ch), toG (#t ch)])

  fun genToEllChange (oper : string) (fromG : PG.gen -> 'a) (g : PG.gen) : 'a Ell.change =
    let
      val v = asVec oper g
    in
      if Vector.length v = 4 then
        {u = fromG (Vector.sub (v, 0)),
         r = fromG (Vector.sub (v, 1)),
         s = fromG (Vector.sub (v, 2)),
         t = fromG (Vector.sub (v, 3))}
      else argErr (oper, "expected 4-element Weierstrass change [u, r, s, t]")
    end

  (* ---- Member functions (46 total: 39 new + 7 extended from PariPart1) ---- *)

  fun m_a1 (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HEllQ e) => ratToGen (#a1 (Ell.modelQ e))
      | SOME (HEllNf (_, _, w)) => nfEltToCol (#a1 w)
      | SOME (HEllFf (f, _, w)) => PG.GFfElt (f, #a1 w)
      | SOME (HEllC (_, w)) => cballToGen (#a1 w)
      | SOME (HEllPadic (f, _, _, w)) => PG.GPadic (f, #a1 w)
      | _ =>
          (case rawVecToEllQ c "m_a1" x of
               SOME e => ratToGen (#a1 (Ell.modelQ e))
             | NONE => argErr ("m_a1", "object has no .a1 member"))

  fun m_a2 (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HEllQ e) => ratToGen (#a2 (Ell.modelQ e))
      | SOME (HEllNf (_, _, w)) => nfEltToCol (#a2 w)
      | SOME (HEllFf (f, _, w)) => PG.GFfElt (f, #a2 w)
      | SOME (HEllC (_, w)) => cballToGen (#a2 w)
      | SOME (HEllPadic (f, _, _, w)) => PG.GPadic (f, #a2 w)
      | _ =>
          (case rawVecToEllQ c "m_a2" x of
               SOME e => ratToGen (#a2 (Ell.modelQ e))
             | NONE => argErr ("m_a2", "object has no .a2 member"))

  fun m_a3 (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HEllQ e) => ratToGen (#a3 (Ell.modelQ e))
      | SOME (HEllNf (_, _, w)) => nfEltToCol (#a3 w)
      | SOME (HEllFf (f, _, w)) => PG.GFfElt (f, #a3 w)
      | SOME (HEllC (_, w)) => cballToGen (#a3 w)
      | SOME (HEllPadic (f, _, _, w)) => PG.GPadic (f, #a3 w)
      | _ =>
          (case rawVecToEllQ c "m_a3" x of
               SOME e => ratToGen (#a3 (Ell.modelQ e))
             | NONE => argErr ("m_a3", "object has no .a3 member"))

  fun m_a4 (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HEllQ e) => ratToGen (#a4 (Ell.modelQ e))
      | SOME (HEllNf (_, _, w)) => nfEltToCol (#a4 w)
      | SOME (HEllFf (f, _, w)) => PG.GFfElt (f, #a4 w)
      | SOME (HEllC (_, w)) => cballToGen (#a4 w)
      | SOME (HEllPadic (f, _, _, w)) => PG.GPadic (f, #a4 w)
      | _ =>
          (case rawVecToEllQ c "m_a4" x of
               SOME e => ratToGen (#a4 (Ell.modelQ e))
             | NONE => argErr ("m_a4", "object has no .a4 member"))

  fun m_a6 (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HEllQ e) => ratToGen (#a6 (Ell.modelQ e))
      | SOME (HEllNf (_, _, w)) => nfEltToCol (#a6 w)
      | SOME (HEllFf (f, _, w)) => PG.GFfElt (f, #a6 w)
      | SOME (HEllC (_, w)) => cballToGen (#a6 w)
      | SOME (HEllPadic (f, _, _, w)) => PG.GPadic (f, #a6 w)
      | _ =>
          (case rawVecToEllQ c "m_a6" x of
               SOME e => ratToGen (#a6 (Ell.modelQ e))
             | NONE => argErr ("m_a6", "object has no .a6 member"))

  fun ellInvGeneric (c : PG.ctx) (oper : string) (x : PG.gen)
                    (selQ : {b2 : Rational.t, b4 : Rational.t, b6 : Rational.t, b8 : Rational.t,
                             c4 : Rational.t, c6 : Rational.t, disc : Rational.t, j : Rational.t} -> Rational.t)
                    (selNf : {b2 : Nf.elt, b4 : Nf.elt, b6 : Nf.elt, b8 : Nf.elt,
                              c4 : Nf.elt, c6 : Nf.elt, disc : Nf.elt, j : Nf.elt} -> Nf.elt)
                    (selFf : {b2 : FiniteField.elt, b4 : FiniteField.elt, b6 : FiniteField.elt, b8 : FiniteField.elt,
                              c4 : FiniteField.elt, c6 : FiniteField.elt, disc : FiniteField.elt, j : FiniteField.elt} -> FiniteField.elt)
                    (selC : {b2 : ComplexBall.t, b4 : ComplexBall.t, b6 : ComplexBall.t, b8 : ComplexBall.t,
                             c4 : ComplexBall.t, c6 : ComplexBall.t, disc : ComplexBall.t, j : ComplexBall.t} -> ComplexBall.t)
                    (selP : {b2 : Padic.t, b4 : Padic.t, b6 : Padic.t, b8 : Padic.t,
                             c4 : Padic.t, c6 : Padic.t, disc : Padic.t, j : Padic.t} -> Padic.t) : PG.gen =
    case unwrapOpt x of
        SOME (HEllQ e) => ratToGen (selQ (Ell.invariantsCtx RingCtx.ratFieldCtx (Ell.modelQ e)))
      | SOME (HEllNf (k, _, w)) => nfEltToCol (selNf (Ell.invariantsCtx (Nf.fieldCtx k) w))
      | SOME (HEllFf (f, _, w)) => PG.GFfElt (f, selFf (Ell.invariantsCtx (FiniteField.fieldCtx f) w))
      | SOME (HEllC (_, w)) => cballToGen (selC (Ell.invariantsCtx (cFieldCtx (#bitPrec c)) w))
      | SOME (HEllPadic (f, rp, _, w)) =>
          PG.GPadic (f, selP (Ell.invariantsCtx (#field (Padic.valuedFieldCtx (f, rp))) w))
      | _ =>
          (case rawVecToEllQ c oper x of
               SOME e => ratToGen (selQ (Ell.invariantsCtx RingCtx.ratFieldCtx (Ell.modelQ e)))
             | NONE => argErr (oper, "expected elliptic curve"))

  fun m_b2 (c : PG.ctx) (x : PG.gen) : PG.gen =
    ellInvGeneric c "m_b2" x #b2 #b2 #b2 #b2 #b2

  fun m_b4 (c : PG.ctx) (x : PG.gen) : PG.gen =
    ellInvGeneric c "m_b4" x #b4 #b4 #b4 #b4 #b4

  fun m_b6 (c : PG.ctx) (x : PG.gen) : PG.gen =
    ellInvGeneric c "m_b6" x #b6 #b6 #b6 #b6 #b6

  fun m_b8 (c : PG.ctx) (x : PG.gen) : PG.gen =
    ellInvGeneric c "m_b8" x #b8 #b8 #b8 #b8 #b8

  fun m_c4 (c : PG.ctx) (x : PG.gen) : PG.gen =
    ellInvGeneric c "m_c4" x #c4 #c4 #c4 #c4 #c4

  fun m_c6 (c : PG.ctx) (x : PG.gen) : PG.gen =
    ellInvGeneric c "m_c6" x #c6 #c6 #c6 #c6 #c6

  fun m_j (c : PG.ctx) (x : PG.gen) : PG.gen =
    ellInvGeneric c "m_j" x #j #j #j #j #j

  fun m_area (c : PG.ctx) (x : PG.gen) : PG.gen =
    let val ec = unwrapEllC c "m_area" x
    in PG.GReal (#area (Ell.periods (#bitPrec c) ec)) end

  fun m_omega (c : PG.ctx) (x : PG.gen) : PG.gen =
    let
      val ec = unwrapEllC c "m_omega" x
      val {omega1, omega2, ...} = Ell.periods (#bitPrec c) ec
    in
      PG.GVec (Vector.fromList [cballToGen omega1, cballToGen omega2])
    end

  fun m_eta (c : PG.ctx) (x : PG.gen) : PG.gen =
    let
      val ec = unwrapEllC c "m_eta" x
      val (eta1, eta2) = Ell.eta (#bitPrec c) ec
    in
      PG.GVec (Vector.fromList [cballToGen eta1, cballToGen eta2])
    end

  fun m_tate (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HEllPadic (f, rp, _, w)) =>
          let
            val ctx = #field (Padic.valuedFieldCtx (f, rp))
            val inv = Ell.invariantsCtx ctx w
            val pZero = Padic.zero (f, rp)
            val pOne = Padic.fromInt (f, oneI, rp)
            val jInv = #j inv
            val () =
              if Padic.isZero jInv orelse Padic.valuation jInv >= 0 then
                argErr ("m_tate", "curve does not have multiplicative reduction (v_p(j) >= 0)")
              else ()
            val invJ = Padic.inv (f, jInv)
            val vq = ~(Padic.valuation jInv)
            val maxK = Int.max (1, (rp + vq - 1) div vq + 2)
            val () = MathBudget.checkSeriesTerms (#budget c, "Pari.m_tate", maxK)
            fun sigmaPow (k : int, e : int) : IntInf.int =
              let
                fun loop d acc =
                  if d * d > k then acc
                  else if k mod d = 0 then
                    let
                      val d1 = IntInf.pow (IntInf.fromInt d, e)
                      val d2 = if d * d = k then zeroI else IntInf.pow (IntInf.fromInt (k div d), e)
                    in
                      loop (d + 1) (acc + d1 + d2)
                    end
                  else loop (d + 1) acc
              in
                loop 1 zeroI
              end
            val sig1 = Vector.tabulate (maxK + 1, fn k => if k = 0 then zeroI else sigmaPow (k, 1))
            val sig3 = Vector.tabulate (maxK + 1, fn k => if k = 0 then zeroI else sigmaPow (k, 3))
            val sig5 = Vector.tabulate (maxK + 1, fn k => if k = 0 then zeroI else sigmaPow (k, 5))
            fun pow24 z =
              let
                val z2 = Padic.mul (f, z, z)
                val z3 = Padic.mul (f, z2, z)
                val z6 = Padic.mul (f, z3, z3)
                val z12 = Padic.mul (f, z6, z6)
              in
                Padic.mul (f, z12, z12)
              end
            (* Evaluate Delta_0(q) = prod_{k=1..maxK} (1 - q^k)^24, E_4(q), q*E_4'(q), E_2(q) *)
            fun evalData (q : Padic.t) =
              let
                fun loop k qk prodD s2 s4 s4d =
                  if k > maxK orelse Padic.isZero qk then (prodD, s2, s4, s4d)
                  else
                    let
                      val oneMinus = Padic.sub (f, pOne, qk)
                      val prodD' = Padic.mul (f, prodD, pow24 oneMinus)
                      val c1 = Padic.fromInt (f, Vector.sub (sig1, k), rp)
                      val c3 = Padic.fromInt (f, Vector.sub (sig3, k), rp)
                      val kInt = Padic.fromInt (f, IntInf.fromInt k, rp)
                      val s2' = Padic.add (f, s2, Padic.mul (f, c1, qk))
                      val term3 = Padic.mul (f, c3, qk)
                      val s4' = Padic.add (f, s4, term3)
                      val s4d' = Padic.add (f, s4d, Padic.mul (f, kInt, term3))
                    in
                      loop (k + 1) (Padic.mul (f, qk, q)) prodD' s2' s4' s4d'
                    end
                val (prodD, s2, s4, s4d) = loop 1 q pOne pZero pZero pZero
                val p24 = Padic.fromInt (f, IntInf.fromInt 24, rp)
                val p240 = Padic.fromInt (f, IntInf.fromInt 240, rp)
                val p3 = Padic.fromInt (f, threeI, rp)
                val e2 = Padic.sub (f, pOne, Padic.mul (f, p24, s2))
                val e4 = Padic.add (f, pOne, Padic.mul (f, p240, s4))
                val qDe4 = Padic.mul (f, p240, s4d)
                val e4_3 = Padic.mul (f, e4, Padic.mul (f, e4, e4))
                fun pdiv (a, b) = Padic.mul (f, a, Padic.inv (f, b))
                val gq = pdiv (prodD, e4_3)
                val fq = Padic.mul (f, q, gq)
                val logRatio = Padic.sub (f, e2, Padic.mul (f, p3, pdiv (qDe4, e4)))
                val dfq = Padic.mul (f, gq, logRatio)
              in
                (e4, fq, dfq)
              end
            fun pdiv (a, b) = Padic.mul (f, a, Padic.inv (f, b))
            fun newton step q =
              if step >= 24 then q
              else
                let
                  val (_, fq, dfq) = evalData q
                  val diff = Padic.sub (f, fq, invJ)
                in
                  if Padic.isZero diff orelse Padic.isZero dfq then q
                  else
                    let val qNext = Padic.sub (f, q, pdiv (diff, dfq))
                    in if Padic.isZero (Padic.sub (f, qNext, q)) then qNext else newton (step + 1) qNext end
                end
            val qEst = newton 0 invJ
            fun evalE6 q =
              let
                fun loop k qk acc =
                  if k > maxK orelse Padic.isZero qk then acc
                  else loop (k + 1) (Padic.mul (f, qk, q))
                         (Padic.add (f, acc, Padic.mul (f, Padic.fromInt (f, Vector.sub (sig5, k), rp), qk)))
                val s6 = loop 1 q pZero
                val p504 = Padic.fromInt (f, IntInf.fromInt 504, rp)
              in
                Padic.sub (f, pOne, Padic.mul (f, p504, s6))
              end
            val (e4, _, _) = evalData qEst
            val e6 = evalE6 qEst
            val c4 = #c4 inv
            val c6 = #c6 inv
            val u2Est =
              if Padic.isZero c6 orelse Padic.isZero e4 then pZero
              else Padic.neg (f, pdiv (Padic.mul (f, c4, e6), Padic.mul (f, c6, e4)))
            val uGen =
              if Padic.isZero u2Est then PG.GPadic (f, pZero)
              else
                case Padic.sqrtOpt (f, u2Est) of
                    SOME s => PG.GPadic (f, s)
                  | NONE =>
                      PG.GPolMod
                        ("x",
                         PG.GPol ("x", Vector.fromList [PG.GInt zeroI, PG.GInt oneI]),
                         PG.GPol ("x", Vector.fromList [
                           PG.GPadic (f, Padic.neg (f, u2Est)),
                           PG.GInt zeroI,
                           PG.GInt oneI]))
          in
            PG.GVec (Vector.fromList [
              PG.GPadic (f, u2Est),
              uGen,
              PG.GPadic (f, qEst)
            ])
          end
      | _ => argErr ("m_tate", "expected p-adic elliptic curve")

  fun m_disc (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HNf k) => PG.GInt (Nf.fieldDisc k)
      | SOME (HBnf b) => PG.GInt (Nf.fieldDisc (Bnf.nf b))
      | SOME (HBnr (r, _)) => PG.GInt (Nf.fieldDisc (Bnf.nf (Bnr.bnf r)))
      | SOME (HQuadClassUnit cu) => PG.GInt (#disc cu)
      | SOME (HCsAlg al) => PG.GInt (CsAlg.disc al)
      | SOME (HEllQ _) => ellInvGeneric c "m_disc" x #disc #disc #disc #disc #disc
      | SOME (HEllNf _) => ellInvGeneric c "m_disc" x #disc #disc #disc #disc #disc
      | SOME (HEllFf _) => ellInvGeneric c "m_disc" x #disc #disc #disc #disc #disc
      | SOME (HEllC _) => ellInvGeneric c "m_disc" x #disc #disc #disc #disc #disc
      | SOME (HEllPadic _) => ellInvGeneric c "m_disc" x #disc #disc #disc #disc #disc
      | _ =>
          (case x of
               PG.GQfb q => PG.GInt (Qfb.disc q)
             | _ =>
                 (case rawVecToEllQ c "m_disc" x of
                      SOME e => ratToGen (#disc (Ell.invariantsCtx RingCtx.ratFieldCtx (Ell.modelQ e)))
                    | NONE => argErr ("m_disc", "object has no .disc member")))

  fun m_nf (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HNf _) => x
      | SOME (HBnf b) => wrapNfVar (nfVarOf x, Bnf.nf b)
      | SOME (HBnr (r, _)) => wrapNfVar (nfVarOf x, Bnf.nf (Bnr.bnf r))
      | SOME (HRnf r) => wrapNf (Rnf.baseNf r)
      | SOME (HBid (k, _, _)) => wrapNf k
      | SOME (HCsAlg al) => wrapNf (CsAlg.centerNf al)
      | SOME (HEllNf (k, _, _)) => wrapNf k
      | _ => argErr ("m_nf", "object has no .nf member")

  fun m_bnf (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HBnf _) => x
      | SOME (HBnr (r, _)) => wrapBnfVar (nfVarOf x, Bnr.bnf r)
      | SOME (HGChar (_, b, _)) => wrapBnf b
      | _ => argErr ("m_bnf", "object has no .bnf member")

  fun m_bid (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HBid _) => x
      | SOME (HBnr (r, _)) =>
          (case x of
               PG.GVec v =>
                 if Vector.length v >= 2 andalso
                    (case unwrapOpt (Vector.sub (v, 1)) of SOME (HBid _) => true | _ => false)
                 then Vector.sub (v, 1)
                 else
                   let
                     val k = Bnf.nf (Bnr.bnf r)
                     val m = Bnr.modulus r
                   in
                     wrapBid (k, m, Ideal.star (k, m))
                   end
             | _ =>
                 let
                   val k = Bnf.nf (Bnr.bnf r)
                   val m = Bnr.modulus r
                 in
                   wrapBid (k, m, Ideal.star (k, m))
                 end)
      | _ => argErr ("m_bid", "object has no .bid member")

  fun m_no (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HBnf b) => PG.GInt (AbelianGroup.order (#group (Bnf.classGroup b)))
      | SOME (HBnr (r, _)) => PG.GInt (AbelianGroup.order (Bnr.group r))
      | SOME (HBid (_, _, bid)) => PG.GInt (AbelianGroup.order (Ideal.bidGroup bid))
      | SOME (HQuadClassUnit cu) => PG.GInt (AbelianGroup.order (#group cu))
      | SOME (HGalois (g, _)) => PG.GInt (IntInf.fromInt (Galois.order g))
      | SOME (HEllFf (_, e, _)) => PG.GInt (AbelianGroup.order (#group (Ell.groupFf (SOME (MathTables.seaHook (#dataCfg c)), e))))
      | _ => PP.m_no c x

  fun m_cyc (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HBnf b) =>
          PG.GVec (Vector.fromList (List.map PG.GInt (List.rev (AbelianGroup.invariants (#group (Bnf.classGroup b))))))
      | SOME (HBnr (r, _)) =>
          PG.GVec (Vector.fromList (List.map PG.GInt (List.rev (AbelianGroup.invariants (Bnr.group r)))))
      | SOME (HBid (_, _, bid)) =>
          PG.GVec (Vector.fromList (List.map PG.GInt (List.rev (AbelianGroup.invariants (Ideal.bidGroup bid)))))
      | SOME (HQuadClassUnit cu) =>
          PG.GVec (Vector.fromList (List.map PG.GInt (List.rev (AbelianGroup.invariants (#group cu)))))
      | SOME (HEllFf (_, e, _)) =>
          PG.GVec (Vector.fromList (List.map PG.GInt (List.rev (AbelianGroup.invariants (#group (Ell.groupFf (SOME (MathTables.seaHook (#dataCfg c)), e)))))))
      | _ => PP.m_cyc c x

  fun m_gen (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HBnf b) =>
          PG.GVec (Vector.fromList (List.map idealToGen (List.rev (#gens (Bnf.classGroup b)))))
      | SOME (HBnr (_, SOME gs)) =>
          PG.GVec (Vector.fromList (List.map idealToGen (List.rev gs)))
      | SOME (HBnr (_, NONE)) =>
          argErr ("m_gen", "bnrinit called without generators (flag=0)")
      | SOME (HBid (_, _, bid)) =>
          PG.GVec (Vector.fromList (List.map nfEltToCol (List.rev (Ideal.bidGens bid))))
      | SOME (HQuadClassUnit cu) =>
          PG.GVec (Vector.fromList (List.map PG.GQfb (List.rev (#gens cu))))
      | SOME (HGalois (g, _)) =>
          PG.GVec (Vector.fromList (List.map permToGen (Galois.group g)))
      | SOME (HEllQ e) =>
          let
            val (pts, _) = Ell.generators (SOME (MathTables.ellHook (#dataCfg c)), e)
          in
            PG.GVec (Vector.fromList (List.map (ellPointToGen ratToGen) pts))
          end
      | SOME (HEllFf (f, e, _)) =>
          let
            val {gens, ...} = Ell.groupFf (SOME (MathTables.seaHook (#dataCfg c)), e)
          in
            PG.GVec (Vector.fromList (List.map (ellPointToGen (fn a => PG.GFfElt (f, a))) (List.rev gens)))
          end
      | _ => PP.m_gen c x

  fun m_clgp (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HBnf b) =>
          let val {group = grp, gens = gs} = Bnf.classGroup b
          in abGroupToGen (grp, List.map idealToGen gs) end
      | SOME (HBnr (r, SOME gs)) =>
          abGroupToGen (Bnr.group r, List.map idealToGen gs)
      | SOME (HBnr (r, NONE)) =>
          let val grp = Bnr.group r
          in PG.GVec (Vector.fromList [
               PG.GInt (AbelianGroup.order grp),
               PG.GVec (Vector.fromList (List.map PG.GInt (List.rev (AbelianGroup.invariants grp))))
             ])
          end
      | SOME (HBid (_, _, bid)) =>
          abGroupToGen (Ideal.bidGroup bid, List.map nfEltToCol (Ideal.bidGens bid))
      | SOME (HQuadClassUnit cu) =>
          abGroupToGen (#group cu, List.map PG.GQfb (#gens cu))
      | _ =>
          (case x of
               PG.GZnStar zs =>
                 let
                   val r = Zn.make (ZnStar.modulus zs)
                   val gs = List.map (fn gi => PG.GIntMod (r, Zn.ofInt (r, gi))) (ZnStar.gens zs)
                 in
                   abGroupToGen (ZnStar.abelianGroup zs, gs)
                 end
             | _ => argErr ("m_clgp", "object has no .clgp member"))

  fun m_reg (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HBnf b) => PG.GReal (Bnf.regulator b)
      | SOME (HBnr (r, _)) => PG.GReal (Bnf.regulator (Bnr.bnf r))
      | SOME (HQuadClassUnit cu) => PG.GReal (#regulator cu)
      | _ => argErr ("m_reg", "object has no .reg member")

  fun m_tu (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HBnf b) =>
          let val (w, z) = Bnf.torsionUnit b
          in PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt w), nfEltToCol z]) end
      | SOME (HBnr (r, _)) =>
          let val (w, z) = Bnf.torsionUnit (Bnr.bnf r)
          in PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt w), nfEltToCol z]) end
      | SOME (HNf k) =>
          let val (w, z) = Nf.rootsOf1 k
          in PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt w), nfEltToCol z]) end
      | _ => argErr ("m_tu", "object has no .tu member")

  fun m_fu (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HBnf b) =>
          PG.GVec (Vector.fromList (List.map nfEltToCol (Bnf.fundUnits b)))
      | SOME (HBnr (r, _)) =>
          PG.GVec (Vector.fromList (List.map nfEltToCol (Bnf.fundUnits (Bnr.bnf r))))
      | _ => argErr ("m_fu", "object has no .fu member")

  fun m_normfu (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HBnf b) =>
          let val k = Bnf.nf b
          in PG.GVec (Vector.fromList (List.map (fn u => ratToGen (Nf.eltNorm (k, u))) (Bnf.fundUnits b))) end
      | SOME (HBnr (r, _)) =>
          let val b = Bnr.bnf r
              val k = Bnf.nf b
          in PG.GVec (Vector.fromList (List.map (fn u => ratToGen (Nf.eltNorm (k, u))) (Bnf.fundUnits b))) end
      | _ => argErr ("m_normfu", "object has no .normfu member")

  fun m_zkst (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HBid _) => m_clgp c x
      | SOME (HBnr (_, _)) => m_clgp c (m_bid c x)
      | _ =>
          (case x of
               PG.GZnStar _ => m_clgp c x
             | _ => argErr ("m_zkst", "object has no .zkst member"))

  fun m_group (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HGalois (g, _)) => PG.GVec (Vector.fromList (List.map permToGen (Galois.group g)))
      | SOME (HBnf _) => m_clgp c x
      | SOME (HBnr _) => m_clgp c x
      | SOME (HBid _) => m_clgp c x
      | _ => PP.m_group c x

  fun m_orders (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HGalois (g, _)) =>
          PG.GVec (Vector.fromList (List.map (fn p => PG.GInt (Perm.order p)) (Galois.group g)))
      | SOME (HBnf _) => m_cyc c x
      | SOME (HBnr _) => m_cyc c x
      | SOME (HBid _) => m_cyc c x
      | _ => PP.m_orders c x

  fun m_pol (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HNf k) => intPolyToGen (nfVarOf x, Nf.pol k)
      | SOME (HBnf b) => intPolyToGen (nfVarOf x, Nf.pol (Bnf.nf b))
      | SOME (HBnr (r, _)) => intPolyToGen (nfVarOf x, Nf.pol (Bnf.nf (Bnr.bnf r)))
      | SOME (HRnf r) =>
          (case x of
               PG.GVec v => if Vector.length v >= 1 then Vector.sub (v, 0) else argErr ("m_pol", "bad rnf")
             | _ => argErr ("m_pol", "bad rnf"))
      | SOME (HGalois (_, p)) => intPolyToGen ("x", p)
      | SOME (HThue (_, p)) => intPolyToGen ("x", p)
      | _ =>
          (case x of
               PG.GPolMod (_, _, m) => m
             | PG.GFfElt (f, _) =>
                 PG.GPol ("x", Vector.map PG.GInt (FiniteField.modulusPoly f))
             | _ => argErr ("m_pol", "object has no .pol member"))

  fun m_polabs (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HRnf r) => intPolyToGen ("x", Nf.pol (Rnf.absNf r))
      | SOME (HNf k) => intPolyToGen ("x", Nf.pol k)
      | SOME (HBnf b) => intPolyToGen ("x", Nf.pol (Bnf.nf b))
      | _ => argErr ("m_polabs", "object has no .polabs member")

  fun m_sign (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HNf k) =>
          let val (r1, r2) = Nf.sign k
          in PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt r1), PG.GInt (IntInf.fromInt r2)]) end
      | SOME (HBnf b) =>
          let val (r1, r2) = Nf.sign (Bnf.nf b)
          in PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt r1), PG.GInt (IntInf.fromInt r2)]) end
      | SOME (HBnr (r, _)) =>
          let val (r1, r2) = Nf.sign (Bnf.nf (Bnr.bnf r))
          in PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt r1), PG.GInt (IntInf.fromInt r2)]) end
      | SOME (HModSymSpace m) =>
          PG.GInt (IntInf.fromInt (ModSym.getSign m))
      | _ => argErr ("m_sign", "object has no .sign member")

  fun m_r1 (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HNf k) => PG.GInt (IntInf.fromInt (#1 (Nf.sign k)))
      | SOME (HBnf b) => PG.GInt (IntInf.fromInt (#1 (Nf.sign (Bnf.nf b))))
      | SOME (HBnr (r, _)) => PG.GInt (IntInf.fromInt (#1 (Nf.sign (Bnf.nf (Bnr.bnf r)))))
      | _ => argErr ("m_r1", "object has no .r1 member")

  fun m_r2 (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HNf k) => PG.GInt (IntInf.fromInt (#2 (Nf.sign k)))
      | SOME (HBnf b) => PG.GInt (IntInf.fromInt (#2 (Nf.sign (Bnf.nf b))))
      | SOME (HBnr (r, _)) => PG.GInt (IntInf.fromInt (#2 (Nf.sign (Bnf.nf (Bnr.bnf r)))))
      | _ => argErr ("m_r2", "object has no .r2 member")

  fun m_index (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HNf k) => PG.GInt (Nf.index k)
      | SOME (HBnf b) => PG.GInt (Nf.index (Bnf.nf b))
      | SOME (HBnr (r, _)) => PG.GInt (Nf.index (Bnf.nf (Bnr.bnf r)))
      | _ => argErr ("m_index", "object has no .index member")

  fun m_zk (_ : PG.ctx) (x : PG.gen) : PG.gen =
    let
      val vn = nfVarOf x
    in
      case unwrapOpt x of
          SOME (HNf k) => PG.GVec (Vector.map (fn p => ratPolyToGen (vn, p)) (Nf.zk k))
        | SOME (HBnf b) => PG.GVec (Vector.map (fn p => ratPolyToGen (vn, p)) (Nf.zk (Bnf.nf b)))
        | SOME (HBnr (r, _)) => PG.GVec (Vector.map (fn p => ratPolyToGen (vn, p)) (Nf.zk (Bnf.nf (Bnr.bnf r))))
        | _ => argErr ("m_zk", "object has no .zk member")
    end

  fun m_roots (c : PG.ctx) (x : PG.gen) : PG.gen =
    let
      fun ellCRoots (w : ComplexBall.t Ell.weierstrass) : PG.gen =
        let
          val p = #bitPrec c
          val inv = Ell.invariantsCtx (cFieldCtx p) w
          (* 4x^3 + b2 x^2 + 2 b4 x + b6 *)
          val poly = PG.GPol ("x", Vector.fromList [
            cballToGen (#b6 inv),
            cballToGen (ComplexBall.scale p (RealBall.fromInt 2, #b4 inv)),
            cballToGen (#b2 inv),
            PG.GInt fourI
          ])
        in
          PP.polroots c [poly]
        end
    in
      case unwrapOpt x of
          SOME (HNf k) => PG.GVec (Vector.map cballToGen (Nf.roots k))
        | SOME (HBnf b) => PG.GVec (Vector.map cballToGen (Nf.roots (Bnf.nf b)))
        | SOME (HBnr (r, _)) => PG.GVec (Vector.map cballToGen (Nf.roots (Bnf.nf (Bnr.bnf r))))
        | SOME (HEllQ e) => ellCRoots (qWeierstrassToC (#bitPrec c) (Ell.modelQ e))
        | SOME (HEllC (_, w)) => ellCRoots w
        | _ =>
            (case rawVecToEllQ c "m_roots" x of
                 SOME e => ellCRoots (qWeierstrassToC (#bitPrec c) (Ell.modelQ e))
               | NONE => argErr ("m_roots", "object has no .roots member"))
    end

  fun m_t2 (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HNf k) => realMatToGen (Nf.t2Matrix k)
      | SOME (HBnf b) => realMatToGen (Nf.t2Matrix (Bnf.nf b))
      | SOME (HBnr (r, _)) => realMatToGen (Nf.t2Matrix (Bnf.nf (Bnr.bnf r)))
      | _ => argErr ("m_t2", "object has no .t2 member")

  fun m_diff (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HNf k) => intMatToGen (Nf.diff k)
      | SOME (HBnf b) => intMatToGen (Nf.diff (Bnf.nf b))
      | SOME (HBnr (r, _)) => intMatToGen (Nf.diff (Bnf.nf (Bnr.bnf r)))
      | _ => argErr ("m_diff", "object has no .diff member")

  fun m_codiff (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HNf k) => ratMatToGen (Nf.codiff k)
      | SOME (HBnf b) => ratMatToGen (Nf.codiff (Bnf.nf b))
      | SOME (HBnr (r, _)) => ratMatToGen (Nf.codiff (Bnf.nf (Bnr.bnf r)))
      | _ => argErr ("m_codiff", "object has no .codiff member")

  fun m_p (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HModPr (_, pr, _, _)) => PG.GInt (#p pr)
      | SOME (HCsModPr (_, pr, _)) => PG.GInt (#p pr)
      | SOME (HAssocAlg al) => PG.GInt (AssocAlg.char al)
      | SOME (HEllFf (f, _, _)) => PG.GInt (FiniteField.prime f)
      | SOME (HEllPadic (f, _, _, _)) => PG.GInt (Padic.prime f)
      | _ =>
          if isPridGen x then
            (case x of PG.GVec v => Vector.sub (v, 0) | _ => argErr ("m_p", "bad prid"))
          else PP.m_p c x

  fun m_e (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HModPr (_, pr, _, _)) => PG.GInt (IntInf.fromInt (#e pr))
      | SOME (HCsModPr (_, pr, _)) => PG.GInt (IntInf.fromInt (#e pr))
      | _ =>
          if isPridGen x then
            (case x of PG.GVec v => Vector.sub (v, 2) | _ => argErr ("m_e", "bad prid"))
          else argErr ("m_e", "object has no .e member")

  fun m_f (_ : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HModPr (_, pr, _, _)) => PG.GInt (IntInf.fromInt (#f pr))
      | SOME (HCsModPr (_, pr, _)) => PG.GInt (IntInf.fromInt (#f pr))
      | SOME (HBnr (r, _)) => idealToGen (#1 (Bnr.modulus r))
      | SOME (HBid (_, (idl, _), _)) => idealToGen idl
      | _ =>
          if isPridGen x then
            (case x of PG.GVec v => Vector.sub (v, 3) | _ => argErr ("m_f", "bad prid"))
          else argErr ("m_f", "object has no .f member")

  fun m_mod (c : PG.ctx) (x : PG.gen) : PG.gen =
    case unwrapOpt x of
        SOME (HBnr (r, _)) => modulusToGen (Bnr.modulus r)
      | SOME (HBid (_, modl, _)) => modulusToGen modl
      | SOME (HGChar (_, _, modl)) => modulusToGen modl
      | _ => PP.m_mod c x

  (* ---- Algebras (80 functions: AssocAlg + CsAlg) ---- *)

  fun wrapAssocAlg (al : AssocAlg.t) : PG.gen =
    let
      val d = AssocAlg.dim al
      val p = AssocAlg.char al
      val mt = PG.GVec (Vector.map ratMatToGen (AssocAlg.mulTable al))
      val kindCode =
        case AssocAlg.algType al of
            AssocAlg.TableAlg => oneI
          | AssocAlg.CyclicAlg => twoI
          | AssocAlg.QuatAlg => threeI
    in
      wrapVec ([
        PG.GInt (IntInf.fromInt d),
        PG.GInt p,
        mt,
        PG.GInt kindCode
      ], HAssocAlg al)
    end

  fun wrapCsAlg (al : CsAlg.t) : PG.gen =
    let
      val k = CsAlg.centerNf al
      val d = CsAlg.degree al
      val disc = CsAlg.disc al
    in
      wrapVec ([
        wrapNf k,
        PG.GInt (IntInf.fromInt d),
        PG.GInt disc,
        ratMatToGen (CsAlg.basis al),
        ratMatToGen (CsAlg.invBasis al)
      ], HCsAlg al)
    end

  fun wrapCsElt (al : CsAlg.t, x : CsAlg.elt) : PG.gen =
    let
      val coords = Vector.map ratToGen (CsAlg.algToBasis (al, x))
    in
      wrapVec ([PG.GCol coords], HCsElt (al, x))
    end

  fun wrapCsLat (al : CsAlg.t, lat : CsAlg.lattice) : PG.gen =
    wrapVec ([PG.GInt (IntInf.fromInt (CsAlg.degree al))], HCsLattice (al, lat))

  fun assocEltFromGen (oper : string) (al : AssocAlg.t) (g : PG.gen) : AssocAlg.elt =
    let
      val d = AssocAlg.dim al
    in
      case g of
          PG.GInt n =>
            AssocAlg.fromCoords (Vector.tabulate (d, fn i =>
              if i = 0 then Rational.fromIntInf n else Rational.zero))
        | PG.GFrac r =>
            AssocAlg.fromCoords (Vector.tabulate (d, fn i =>
              if i = 0 then r else Rational.zero))
        | PG.GCol v =>
            if Vector.length v = d then AssocAlg.fromCoords (Vector.map (asRat oper) v)
            else argErr (oper, "algebra element coordinate length mismatch")
        | PG.GVec v =>
            if Vector.length v = d then AssocAlg.fromCoords (Vector.map (asRat oper) v)
            else argErr (oper, "algebra element coordinate length mismatch")
        | _ => argErr (oper, "expected algebra element")
    end

  fun assocEltToGen (x : AssocAlg.elt) : PG.gen =
    PG.GCol (Vector.map ratToGen (AssocAlg.toCoords x))

  fun csEltFromGen (oper : string) (al : CsAlg.t) (g : PG.gen) : CsAlg.elt =
    case unwrapOpt g of
        SOME (HCsElt (_, x)) => x
      | _ =>
          let
            val k = CsAlg.centerNf al
            val dimQ = Nf.degree k * CsAlg.degree al * CsAlg.degree al
          in
            case g of
                PG.GCol v =>
                  if Vector.length v = dimQ then
                    CsAlg.basisToAlg (al, Vector.map (asRat oper) v)
                  else if Vector.length v = Nf.degree k then
                    CsAlg.eltFromNf (al, genToNfElt oper k g)
                  else argErr (oper, "CSA element coordinate length mismatch")
              | PG.GVec v =>
                  if Vector.length v = dimQ then
                    CsAlg.basisToAlg (al, Vector.map (asRat oper) v)
                  else if Vector.length v = Nf.degree k then
                    CsAlg.eltFromNf (al, genToNfElt oper k g)
                  else argErr (oper, "CSA element coordinate length mismatch")
              | PG.GInt _ => CsAlg.eltFromNf (al, genToNfElt oper k g)
              | PG.GFrac _ => CsAlg.eltFromNf (al, genToNfElt oper k g)
              | PG.GPol _ => CsAlg.eltFromNf (al, genToNfElt oper k g)
              | PG.GPolMod _ => CsAlg.eltFromNf (al, genToNfElt oper k g)
              | _ => argErr (oper, "expected CSA element")
          end

  fun isCsAlgEltGen (g : PG.gen) : bool =
    case unwrapOpt g of
        SOME (HCsElt _) => true
      | _ => false

  fun csEltResultGen (al : CsAlg.t, asAlgElt : bool, x : CsAlg.elt) : PG.gen =
    if asAlgElt then wrapCsElt (al, x)
    else PG.GCol (Vector.map ratToGen (CsAlg.algToBasis (al, x)))

  fun unwrapAssocAlg (oper : string) (g : PG.gen) : AssocAlg.t =
    case unwrapOpt g of
        SOME (HAssocAlg al) => al
      | _ => argErr (oper, "expected associative algebra (algtableinit)")

  fun unwrapCsAlg (oper : string) (g : PG.gen) : CsAlg.t =
    case unwrapOpt g of
        SOME (HCsAlg al) => al
      | _ => argErr (oper, "expected central simple algebra (alginit)")

  fun unwrapCsLat (oper : string) (al : CsAlg.t) (g : PG.gen) : CsAlg.lattice =
    case unwrapOpt g of
        SOME (HCsLattice (_, lat)) => lat
      | _ =>
          (case g of
               PG.GMat _ => CsAlg.latHnf (al, genToRatMat oper g)
             | _ => argErr (oper, "expected CSA lattice or matrix"))

  fun genToPlace (oper : string) (k : Nf.t) (g : PG.gen) : CsAlg.place =
    case g of
        PG.GInt idx =>
          let
            val i = intInfToSmall oper idx
            val (r1, _) = Nf.sign k
          in
            if i >= 1 andalso i <= r1 then CsAlg.RealPlace (i - 1)
            else argErr (oper, "real place index out of range")
          end
      | _ =>
          if isPridGen g then CsAlg.FinitePlace (genToPrid oper k g)
          else
            let val idl = genToIdeal oper k g
            in
              case Ideal.isMaximal (k, idl) of
                  SOME pr => CsAlg.FinitePlace pr
                | NONE => argErr (oper, "expected prime ideal or real place index")
            end

  fun placeToGen (pl : CsAlg.place) : PG.gen =
    case pl of
        CsAlg.FinitePlace pr => pridToGen pr
      | CsAlg.RealPlace i => PG.GInt (IntInf.fromInt (i + 1))

  fun nfOrRatQ (c : PG.ctx) (oper : string) (g : PG.gen) : Nf.t =
    case unwrapOpt g of
        SOME (HNf k) => k
      | SOME (HBnf b) => Bnf.nf b
      | SOME (HBnr (r, _)) => Bnf.nf (Bnr.bnf r)
      | _ =>
          (case g of
               PG.GInt n =>
                 if n = oneI then
                   Nf.init {poly = IntPoly.fromCoeffs (Vector.fromList [IntInf.fromInt ~1, oneI]),
                            prec = #bitPrec c, partialMaxOrder = false}
                 else argErr (oper, "expected number field or polynomial")
             | PG.GPol _ => Nf.init {poly = #2 (genToIntPoly oper g), prec = #bitPrec c, partialMaxOrder = false}
             | _ => argErr (oper, "expected number field or polynomial"))

  fun genToPermList (c : PG.ctx) (oper : string) (g : PG.gen) : Perm.t list =
    case unwrapOpt g of
        SOME (HGalois (gal, _)) => Galois.group gal
      | _ =>
          (case g of
               PG.GInt n =>
                 let
                   val m = intInfToSmall oper n
                   val () = if m < 1 then argErr (oper, "expected positive cyclic group order") else ()
                   val () = MathBudget.checkMatrixDim (#budget c, "Pari." ^ oper, m, m)
                   val p = Perm.fromImages (Vector.tabulate (m, fn i => ((i + 1) mod m) + 1))
                   fun pows (k, cur, acc) =
                     if k >= m then List.rev acc
                     else pows (k + 1, Perm.composeLeft (cur, p), cur :: acc)
                 in
                   pows (0, Perm.identity m, [])
                 end
             | _ => List.map (genToPerm oper) (asVecList oper g))

  fun csLeftMulMat (al : CsAlg.t, x : CsAlg.elt) : RatMat.t =
    let
      val dimQ = Nf.degree (CsAlg.centerNf al) * CsAlg.degree al * CsAlg.degree al
      val cols = Vector.tabulate (dimQ, fn j =>
        let
          val ej = CsAlg.basisToAlg (al, Vector.tabulate (dimQ, fn i =>
            if i = j then Rational.one else Rational.zero))
        in
          CsAlg.algToBasis (al, CsAlg.mul (al, x, ej))
        end)
    in
      RatMat.fromRows (Vector.tabulate (dimQ, fn i =>
        Vector.tabulate (dimQ, fn j => Vector.sub (Vector.sub (cols, j), i))))
    end

  fun csRightMulMat (al : CsAlg.t, y : CsAlg.elt) : RatMat.t =
    let
      val dimQ = Nf.degree (CsAlg.centerNf al) * CsAlg.degree al * CsAlg.degree al
      val cols = Vector.tabulate (dimQ, fn j =>
        let
          val ej = CsAlg.basisToAlg (al, Vector.tabulate (dimQ, fn i =>
            if i = j then Rational.one else Rational.zero))
        in
          CsAlg.algToBasis (al, CsAlg.mul (al, ej, y))
        end)
    in
      RatMat.fromRows (Vector.tabulate (dimQ, fn i =>
        Vector.tabulate (dimQ, fn j => Vector.sub (Vector.sub (cols, j), i))))
    end

  fun rnfRelPoly (r : Rnf.t) : Nf.elt PolyCtx.poly =
    let
      val k = Rnf.baseNf r
      val d = Nf.degree (Rnf.absNf r) div Nf.degree k
      val yd = Vector.tabulate (d + 1, fn i => if i = d then Nf.one k else Nf.zero k)
      val rem = Rnf.basisToAlg (r, Rnf.algToBasis (r, yd))
      val rCtx = #ring (Nf.fieldCtx k)
    in
      PolyCtx.sub rCtx (yd, rem)
    end

  fun algtableinit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gmt, gpOpt) =
        case xs of
            [mt] => (mt, NONE)
          | [mt, gp] =>
              let val p = asInt "algtableinit" gp
              in (mt, if p = zeroI then NONE else SOME p) end
          | _ => argErr ("algtableinit", "expected (mt) or (mt, p)")
      val mats = Vector.map (genToRatMat "algtableinit") (asVec "algtableinit" gmt)
    in
      wrapAssocAlg (AssocAlg.tableInit (mats, gpOpt))
    end

  fun alginit (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gpl, maxOrd) =
        case xs of
            [k, pl] => (k, pl, true)
          | [k, pl, _] => (k, pl, true)
          | [k, pl, _, gfl] => (k, pl, asInt "alginit" gfl = zeroI)
          | _ => argErr ("alginit", "expected (nf, pl, [v], [flag])")
      val k = nfOrRatQ c "alginit" gk
      val plVec = asVec "alginit" gpl
      val nPl = Vector.length plVec
    in
      if nPl = 2 then
        let
          val a = genToNfElt "alginit" k (Vector.sub (plVec, 0))
          val b = genToNfElt "alginit" k (Vector.sub (plVec, 1))
        in
          wrapCsAlg (CsAlg.initQuaternion {center = k, a = a, b = b, maxOrder = maxOrd})
        end
      else if nPl = 3 then
        case Vector.sub (plVec, 0) of
            PG.GInt dGen =>
              let
                val d = intInfToSmall "alginit" dGen
                fun parseHasseNum (g : PG.gen) : int =
                  case g of
                      PG.GInt n => intInfToSmall "alginit" n
                    | PG.GFrac r =>
                        let val scaled = Rational.* (r, Rational.fromInt d) in
                          if Rational.isInt scaled then intInfToSmall "alginit" (Rational.num scaled)
                          else argErr ("alginit", "Hasse invariant denominator does not divide degree")
                        end
                    | _ => argErr ("alginit", "expected integer or rational Hasse invariant")
                val hfRaw = asVec "alginit" (Vector.sub (plVec, 1))
                val hfList =
                  if Vector.length hfRaw = 2
                     andalso isVecLike (Vector.sub (hfRaw, 0))
                     andalso isVecLike (Vector.sub (hfRaw, 1))
                     andalso not (isPridGen (Vector.sub (hfRaw, 0))) then
                    let
                      val prsV = asVecList "alginit" (Vector.sub (hfRaw, 0))
                      val hsV = asVecList "alginit" (Vector.sub (hfRaw, 1))
                      val zipped = ListPair.zipEq (prsV, hsV)
                        handle UnequalLengths => argErr ("alginit", "alghassef primes/values length mismatch")
                    in
                      List.map (fn (prG, hG) => (genToPrid "alginit" k prG, parseHasseNum hG)) zipped
                    end
                  else
                    List.map (fn item =>
                      let
                        val iv = asVec "alginit" item
                        val _ = if Vector.length iv <> 2 then argErr ("alginit", "expected [pr, h] pair") else ()
                        val pr = genToPrid "alginit" k (Vector.sub (iv, 0))
                        val h = parseHasseNum (Vector.sub (iv, 1))
                      in
                        (pr, h)
                      end) (asVecList "alginit" (Vector.sub (plVec, 1)))
                val hiVec = Vector.map parseHasseNum (asVec "alginit" (Vector.sub (plVec, 2)))
              in
                wrapCsAlg (CsAlg.initFromHasse {
                  center = k, degree = d, finiteHasse = hfList, realHasse = hiVec, maxOrder = maxOrd
                })
              end
          | _ =>
              let
                val (_, relP) = genToNfEltPoly "alginit" k (Vector.sub (plVec, 0))
                val (_, autP) = genToNfEltPoly "alginit" k (Vector.sub (plVec, 1))
                val b = genToNfElt "alginit" k (Vector.sub (plVec, 2))
              in
                wrapCsAlg (CsAlg.initCyclic {
                  center = k, relPoly = relP, aut = autP, b = b, maxOrder = maxOrd
                })
              end
      else argErr ("alginit", "expected [a, b] or [P, aut, b] or [d, hf, hi]")
    end

  fun algadd (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx, gy) = expect3 "algadd" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            assocEltToGen (AssocAlg.add (al, assocEltFromGen "algadd" al gx, assocEltFromGen "algadd" al gy))
        | SOME (HCsAlg al) =>
            let
              val keepAlg = isCsAlgEltGen gx orelse isCsAlgEltGen gy
              val res = CsAlg.add (al, csEltFromGen "algadd" al gx, csEltFromGen "algadd" al gy)
            in
              csEltResultGen (al, keepAlg, res)
            end
        | _ => argErr ("algadd", "expected algebra")
    end

  fun algsub (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx, gy) = expect3 "algsub" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            assocEltToGen (AssocAlg.sub (al, assocEltFromGen "algsub" al gx, assocEltFromGen "algsub" al gy))
        | SOME (HCsAlg al) =>
            let
              val keepAlg = isCsAlgEltGen gx orelse isCsAlgEltGen gy
              val res = CsAlg.sub (al, csEltFromGen "algsub" al gx, csEltFromGen "algsub" al gy)
            in
              csEltResultGen (al, keepAlg, res)
            end
        | _ => argErr ("algsub", "expected algebra")
    end

  fun algneg (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx) = expect2 "algneg" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            assocEltToGen (AssocAlg.neg (al, assocEltFromGen "algneg" al gx))
        | SOME (HCsAlg al) =>
            csEltResultGen (al, isCsAlgEltGen gx, CsAlg.neg (al, csEltFromGen "algneg" al gx))
        | _ => argErr ("algneg", "expected algebra")
    end

  fun algmul (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx, gy) = expect3 "algmul" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            assocEltToGen (AssocAlg.mul (al, assocEltFromGen "algmul" al gx, assocEltFromGen "algmul" al gy))
        | SOME (HCsAlg al) =>
            let
              val keepAlg = isCsAlgEltGen gx orelse isCsAlgEltGen gy
              val res = CsAlg.mul (al, csEltFromGen "algmul" al gx, csEltFromGen "algmul" al gy)
            in
              csEltResultGen (al, keepAlg, res)
            end
        | _ => argErr ("algmul", "expected algebra")
    end

  fun algsqr (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx) = expect2 "algsqr" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            assocEltToGen (AssocAlg.sqr (al, assocEltFromGen "algsqr" al gx))
        | SOME (HCsAlg al) =>
            csEltResultGen (al, isCsAlgEltGen gx, CsAlg.sqr (al, csEltFromGen "algsqr" al gx))
        | _ => argErr ("algsqr", "expected algebra")
    end

  fun algpow (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx, gn) = expect3 "algpow" xs
      val n = asInt "algpow" gn
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            assocEltToGen (AssocAlg.pow (al, assocEltFromGen "algpow" al gx, n))
        | SOME (HCsAlg al) =>
            csEltResultGen (al, isCsAlgEltGen gx, CsAlg.pow (al, csEltFromGen "algpow" al gx, n))
        | _ => argErr ("algpow", "expected algebra")
    end

  fun alginv (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx) = expect2 "alginv" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            (case AssocAlg.isInv (al, assocEltFromGen "alginv" al gx) of
                 SOME inv => assocEltToGen inv
               | NONE => MathError.raiseError (MathError.DivByZero, "Pari.alginv", "element is not invertible"))
        | SOME (HCsAlg al) =>
            (case CsAlg.invOpt (al, csEltFromGen "alginv" al gx) of
                 SOME inv => csEltResultGen (al, isCsAlgEltGen gx, inv)
               | NONE => MathError.raiseError (MathError.DivByZero, "Pari.alginv", "element is not invertible"))
        | _ => argErr ("alginv", "expected algebra")
    end

  fun algisinv (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx) = expect2 "algisinv" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            boolToGen (Option.isSome (AssocAlg.isInv (al, assocEltFromGen "algisinv" al gx)))
        | SOME (HCsAlg al) =>
            boolToGen (Option.isSome (CsAlg.invOpt (al, csEltFromGen "algisinv" al gx)))
        | _ => argErr ("algisinv", "expected algebra")
    end

  fun algdivl (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx, gy) = expect3 "algdivl" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            (case AssocAlg.isDivL (al, assocEltFromGen "algdivl" al gx, assocEltFromGen "algdivl" al gy) of
                 SOME z => assocEltToGen z
               | NONE => MathError.raiseError (MathError.DivByZero, "Pari.algdivl", "element is not left-divisible"))
        | SOME (HCsAlg al) =>
            let
              val keepAlg = isCsAlgEltGen gx orelse isCsAlgEltGen gy
              val ex = csEltFromGen "algdivl" al gx
              val ey = csEltFromGen "algdivl" al gy
            in
              case CsAlg.invOpt (al, ex) of
                  SOME ix => csEltResultGen (al, keepAlg, CsAlg.mul (al, ix, ey))
                | NONE =>
                    let
                      val lx = csLeftMulMat (al, ex)
                      val rhs = RatMat.fromRows (Vector.map (fn r => Vector.fromList [r]) (CsAlg.algToBasis (al, ey)))
                    in
                      case ratInverseImageRight (lx, rhs) of
                          SOME sol =>
                            let
                              val cs = Vector.tabulate (RatMat.rows sol, fn i => RatMat.sub (sol, i, 0))
                            in
                              csEltResultGen (al, keepAlg, CsAlg.basisToAlg (al, cs))
                            end
                        | NONE => MathError.raiseError (MathError.DivByZero, "Pari.algdivl", "element is not left-divisible")
                    end
            end
        | _ => argErr ("algdivl", "expected algebra")
    end

  fun algisdivl (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx, gy) = expect3 "algisdivl" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            boolToGen (Option.isSome (AssocAlg.isDivL (al, assocEltFromGen "algisdivl" al gx, assocEltFromGen "algisdivl" al gy)))
        | SOME (HCsAlg al) =>
            let
              val ex = csEltFromGen "algisdivl" al gx
              val ey = csEltFromGen "algisdivl" al gy
            in
              case CsAlg.invOpt (al, ex) of
                  SOME _ => PG.GInt oneI
                | NONE =>
                    let
                      val lx = csLeftMulMat (al, ex)
                      val rhs = RatMat.fromRows (Vector.map (fn r => Vector.fromList [r]) (CsAlg.algToBasis (al, ey)))
                    in
                      boolToGen (Option.isSome (ratInverseImageRight (lx, rhs)))
                    end
            end
        | _ => argErr ("algisdivl", "expected algebra")
    end

  fun algdivr (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx, gy) = expect3 "algdivr" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            (case AssocAlg.divR (al, assocEltFromGen "algdivr" al gx, assocEltFromGen "algdivr" al gy) of
                 SOME z => assocEltToGen z
               | NONE => MathError.raiseError (MathError.DivByZero, "Pari.algdivr", "element is not right-divisible"))
        | SOME (HCsAlg al) =>
            let
              val keepAlg = isCsAlgEltGen gx orelse isCsAlgEltGen gy
              val ex = csEltFromGen "algdivr" al gx
              val ey = csEltFromGen "algdivr" al gy
            in
              case CsAlg.invOpt (al, ey) of
                  SOME iy => csEltResultGen (al, keepAlg, CsAlg.mul (al, ex, iy))
                | NONE =>
                    let
                      val ry = csRightMulMat (al, ey)
                      val rhs = RatMat.fromRows (Vector.map (fn r => Vector.fromList [r]) (CsAlg.algToBasis (al, ex)))
                    in
                      case ratInverseImageRight (ry, rhs) of
                          SOME sol =>
                            let
                              val cs = Vector.tabulate (RatMat.rows sol, fn i => RatMat.sub (sol, i, 0))
                            in
                              csEltResultGen (al, keepAlg, CsAlg.basisToAlg (al, cs))
                            end
                        | NONE => MathError.raiseError (MathError.DivByZero, "Pari.algdivr", "element is not right-divisible")
                    end
            end
        | _ => argErr ("algdivr", "expected algebra")
    end

  fun algpoleval (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gpol, gx) = expect3 "algpoleval" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            let val (_, rp) = genToRatPoly "algpoleval" gpol
            in assocEltToGen (AssocAlg.polEval (al, rp, assocEltFromGen "algpoleval" al gx)) end
        | SOME (HCsAlg al) =>
            let
              val k = CsAlg.centerNf al
              val (_, kPoly) = genToNfEltPoly "algpoleval" k gpol
              val x = csEltFromGen "algpoleval" al gx
              val deg = Vector.length kPoly - 1
              fun horner i acc =
                if i < 0 then acc
                else
                  let
                    val ci = CsAlg.eltFromNf (al, Vector.sub (kPoly, i))
                  in
                    horner (i - 1) (CsAlg.add (al, CsAlg.mul (al, acc, x), ci))
                  end
              val res = horner deg (CsAlg.zero al)
            in
              csEltResultGen (al, isCsAlgEltGen gx, res)
            end
        | _ => argErr ("algpoleval", "expected algebra")
    end

  fun algdim (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, absFlag) =
        case xs of
            [a] => (a, false)
          | [a, gf] => (a, asBoolFlag "algdim" gf)
          | _ => argErr ("algdim", "expected (al, [abs])")
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) => PG.GInt (IntInf.fromInt (AssocAlg.dim al))
        | SOME (HCsAlg al) =>
            let
              val d = CsAlg.degree al
              val relDim = d * d
              val total = if absFlag then relDim * Nf.degree (CsAlg.centerNf al) else relDim
            in
              PG.GInt (IntInf.fromInt total)
            end
        | _ => argErr ("algdim", "expected algebra")
    end

  fun algchar (_ : PG.ctx) (xs : args) : PG.gen =
    let val gal = expect1 "algchar" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) => PG.GInt (AssocAlg.char al)
        | SOME (HCsAlg _) => PG.GInt zeroI
        | _ => argErr ("algchar", "expected algebra")
    end

  fun algtype (_ : PG.ctx) (xs : args) : PG.gen =
    let val gal = expect1 "algtype" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            PG.GInt (case AssocAlg.algType al of
                         AssocAlg.TableAlg => oneI
                       | AssocAlg.CyclicAlg => twoI
                       | AssocAlg.QuatAlg => threeI)
        | SOME (HCsAlg al) =>
            PG.GInt (case CsAlg.isQuatAlg al of SOME _ => threeI | NONE => twoI)
        | _ => PG.GInt zeroI
    end

  fun algmultable (_ : PG.ctx) (xs : args) : PG.gen =
    let val al = unwrapAssocAlg "algmultable" (expect1 "algmultable" xs)
    in PG.GVec (Vector.map ratMatToGen (AssocAlg.mulTable al)) end

  fun algtomatrix (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx, absOpt) =
        case xs of
            [a, x] => (a, x, NONE)
          | [a, x, gabs] => (a, x, SOME (asBoolFlag "algtomatrix" gabs))
          | _ => argErr ("algtomatrix", "expected (al, x, [abs])")
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            ratMatToGen (AssocAlg.toMatrix (al, assocEltFromGen "algtomatrix" al gx, false))
        | SOME (HCsAlg al) =>
            let
              val elt = csEltFromGen "algtomatrix" al gx
              val wantAbs = case absOpt of SOME b => b | NONE => true
            in
              if wantAbs then ratMatToGen (csLeftMulMat (al, elt))
              else
                case CsAlg.split al of
                    SOME splitFn =>
                      let
                        val k = CsAlg.centerNf al
                        val m = splitFn elt
                      in
                        PG.GMat (Vector.map (Vector.map (fn e => nfEltToPolMod (k, e))) m)
                      end
                  | NONE => ratMatToGen (csLeftMulMat (al, elt))
            end
        | _ => argErr ("algtomatrix", "expected algebra")
    end

  fun algcharpoly (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx, vname, absFlag) =
        case xs of
            [a, x] => (a, x, "x", false)
          | [a, x, gv] => (a, x, optVarName "x" gv, false)
          | [a, x, gv, gabs] => (a, x, optVarName "x" gv, asBoolFlag "algcharpoly" gabs)
          | _ => argErr ("algcharpoly", "expected (al, x, [v], [abs])")
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            ratPolyToGen (vname, AssocAlg.charPoly (al, assocEltFromGen "algcharpoly" al gx))
        | SOME (HCsAlg al) =>
            let
              val elt = csEltFromGen "algcharpoly" al gx
            in
              if absFlag then
                ratPolyToGen (vname, RatMat.charPoly (csLeftMulMat (al, elt)))
              else
                let
                  val k = CsAlg.centerNf al
                  val cp = CsAlg.charPoly (al, elt)
                in
                  PG.GPol (vname, Vector.map (fn e => nfEltToPolMod (k, e)) cp)
                end
            end
        | _ => argErr ("algcharpoly", "expected algebra")
    end

  fun algnorm (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx, absFlag) =
        case xs of
            [a, x] => (a, x, false)
          | [a, x, gabs] => (a, x, asBoolFlag "algnorm" gabs)
          | _ => argErr ("algnorm", "expected (al, x, [abs])")
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            ratToGen (AssocAlg.norm (al, assocEltFromGen "algnorm" al gx))
        | SOME (HCsAlg al) =>
            let
              val k = CsAlg.centerNf al
              val nrd = CsAlg.norm (al, csEltFromGen "algnorm" al gx)
            in
              if absFlag then
                ratToGen (Rational.pow (Nf.eltNorm (k, nrd), CsAlg.degree al))
              else
                nfEltToPolMod (k, nrd)
            end
        | _ => argErr ("algnorm", "expected algebra")
    end

  fun algtrace (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx, absFlag) =
        case xs of
            [a, x] => (a, x, false)
          | [a, x, gabs] => (a, x, asBoolFlag "algtrace" gabs)
          | _ => argErr ("algtrace", "expected (al, x, [abs])")
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            ratToGen (AssocAlg.trace (al, assocEltFromGen "algtrace" al gx))
        | SOME (HCsAlg al) =>
            let
              val k = CsAlg.centerNf al
              val trd = CsAlg.trace (al, csEltFromGen "algtrace" al gx)
            in
              if absFlag then
                ratToGen (Rational.* (Rational.fromInt (CsAlg.degree al), Nf.eltTrace (k, trd)))
              else
                nfEltToPolMod (k, trd)
            end
        | _ => argErr ("algtrace", "expected algebra")
    end

  fun alginvol (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx) = expect2 "alginvol" xs
      val al = unwrapAssocAlg "alginvol" gal
    in
      assocEltToGen (AssocAlg.invol (al, assocEltFromGen "alginvol" al gx))
    end

  fun algrandom (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gb) = expect2 "algrandom" xs
      val b = asInt "algrandom" gb
      val () = if b < zeroI then argErr ("algrandom", "bound must be >= 0") else ()
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            let val (elt, _) = AssocAlg.random (#rng c, al, b)
            in assocEltToGen elt end
        | SOME (HCsAlg al) =>
            let
              val dimQ = Nf.degree (CsAlg.centerNf al) * CsAlg.degree al * CsAlg.degree al
              val span = twoI * b + oneI
              val w64Max = IntInf.pow (twoI, 64)
              fun drawBelow (lim : IntInf.int, rng : Random.gen) : IntInf.int * Random.gen =
                if lim < w64Max then
                  let val (w, r') = Random.below (Word64.fromLargeInt lim) rng
                  in (Word64.toLargeInt w, r') end
                else
                  let
                    val bl = MathBits.bitLength (lim - oneI)
                    fun sample r0 =
                      let
                        fun build (rem, acc, g0) =
                          if rem <= 0 then (acc, g0)
                          else
                            let
                              val chunk = Int.min (62, rem)
                              val (w, g1) = Random.below (Word64.<< (0w1, Word.fromInt chunk)) g0
                              val acc' = acc * IntInf.pow (twoI, chunk) + Word64.toLargeInt w
                            in
                              build (rem - chunk, acc', g1)
                            end
                        val (v, gNext) = build (bl, zeroI, r0)
                      in
                        if v < lim then (v, gNext) else sample gNext
                      end
                  in
                    sample rng
                  end
              fun genCoords (i, rng, acc) =
                if i >= dimQ then Vector.fromList (List.rev acc)
                else
                  let val (v, r') = drawBelow (span, rng)
                  in genCoords (i + 1, r', PG.GInt (v - b) :: acc) end
            in
              PG.GCol (genCoords (0, #rng c, []))
            end
        | _ => argErr ("algrandom", "expected algebra")
    end

  fun algisassociative (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gmt, gpOpt) =
        case xs of
            [mt] =>
              (case unwrapOpt mt of
                   SOME (HAssocAlg al) =>
                     let val ch = AssocAlg.char al
                     in (PG.GVec (Vector.map ratMatToGen (AssocAlg.mulTable al)), if ch = zeroI then NONE else SOME ch) end
                 | _ => (mt, NONE))
          | [mt, gp] =>
              let val p = asInt "algisassociative" gp
              in (mt, if p = zeroI then NONE else SOME p) end
          | _ => argErr ("algisassociative", "expected (mt, [p])")
      val mats = Vector.map (genToRatMat "algisassociative") (asVec "algisassociative" gmt)
    in
      boolToGen (AssocAlg.isAssociative (mats, gpOpt))
    end

  fun algiscommutative (_ : PG.ctx) (xs : args) : PG.gen =
    let val gal = expect1 "algiscommutative" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) => boolToGen (AssocAlg.isCommutative al)
        | SOME (HCsAlg al) => boolToGen (CsAlg.degree al = 1)
        | _ => argErr ("algiscommutative", "expected algebra")
    end

  fun algissimple (_ : PG.ctx) (xs : args) : PG.gen =
    let val gal = expect1 "algissimple" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) => boolToGen (AssocAlg.isSimple al)
        | SOME (HCsAlg _) => PG.GInt oneI
        | _ => argErr ("algissimple", "expected algebra")
    end

  fun algissemisimple (_ : PG.ctx) (xs : args) : PG.gen =
    let val gal = expect1 "algissemisimple" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) => boolToGen (AssocAlg.isSemisimple al)
        | SOME (HCsAlg _) => PG.GInt oneI
        | _ => argErr ("algissemisimple", "expected algebra")
    end

  fun algisdivision (_ : PG.ctx) (xs : args) : PG.gen =
    let val gal = expect1 "algisdivision" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) => boolToGen (AssocAlg.isDivisionWithHook CsAlg.relQuatHook al)
        | SOME (HCsAlg al) => boolToGen (CsAlg.index (al, NONE) = CsAlg.degree al)
        | _ => argErr ("algisdivision", "expected algebra")
    end

  fun algradical (_ : PG.ctx) (xs : args) : PG.gen =
    let val al = unwrapAssocAlg "algradical" (expect1 "algradical" xs)
    in ratMatToGen (RatMat.transpose (AssocAlg.radical al)) end

  fun algcenter (_ : PG.ctx) (xs : args) : PG.gen =
    let val gal = expect1 "algcenter" xs
    in
      case unwrapOpt gal of
          SOME (HAssocAlg al) =>
            let val (_, inc) = AssocAlg.center al
            in ratMatToGen inc end
        | SOME (HCsAlg al) => wrapNf (CsAlg.centerNf al)
        | _ => argErr ("algcenter", "expected algebra")
    end

  fun algsimpledec (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val al = unwrapAssocAlg "algsimpledec" (expect1 "algsimpledec" xs)
      val (rad, facs) = AssocAlg.simpleDec al
      val facVec = PG.GVec (Vector.fromList (List.map (fn (fAl, proj) =>
        PG.GVec (Vector.fromList [wrapAssocAlg fAl, ratMatToGen proj])) facs))
    in
      PG.GVec (Vector.fromList [ratMatToGen (RatMat.transpose rad), facVec])
    end

  fun algcentralproj (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gidems) = expect2 "algcentralproj" xs
      val al = unwrapAssocAlg "algcentralproj" gal
      val idems = List.map (assocEltFromGen "algcentralproj" al) (asVecList "algcentralproj" gidems)
      val facs = AssocAlg.centralProj (al, idems)
    in
      PG.GVec (Vector.fromList (List.map (fn (fAl, proj) =>
        PG.GVec (Vector.fromList [wrapAssocAlg fAl, ratMatToGen proj])) facs))
    end

  fun algsubalg (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gb) = expect2 "algsubalg" xs
      val al = unwrapAssocAlg "algsubalg" gal
      val (sub, inc) = AssocAlg.subAlg (al, RatMat.transpose (genToRatMat "algsubalg" gb))
    in
      PG.GVec (Vector.fromList [wrapAssocAlg sub, ratMatToGen inc])
    end

  fun algquotient (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gi) = expect2 "algquotient" xs
      val al = unwrapAssocAlg "algquotient" gal
      val (qAl, proj) = AssocAlg.quotient (al, RatMat.transpose (genToRatMat "algquotient" gi))
    in
      PG.GVec (Vector.fromList [wrapAssocAlg qAl, ratMatToGen proj])
    end

  fun algtensor (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (g1, g2) = expect2 "algtensor" xs
      val a1 = unwrapAssocAlg "algtensor" g1
      val a2 = unwrapAssocAlg "algtensor" g2
    in
      wrapAssocAlg (AssocAlg.tensor (a1, a2))
    end

  fun algprimesubalg (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val al = unwrapAssocAlg "algprimesubalg" (expect1 "algprimesubalg" xs)
      val (pAl, inc) = AssocAlg.primeSubAlg al
    in
      PG.GVec (Vector.fromList [wrapAssocAlg pAl, ratMatToGen inc])
    end

  fun algisisom (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (g1, g2) = expect2 "algisisom" xs
      val a1 = unwrapAssocAlg "algisisom" g1
      val a2 = unwrapAssocAlg "algisisom" g2
    in
      case AssocAlg.isIsomWithHook CsAlg.relQuatHook (a1, a2) of
          SOME m => ratMatToGen m
        | NONE => PG.GInt zeroI
    end

  fun alggroup (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggrp, gpOpt) =
        case xs of
            [grp] => (grp, NONE)
          | [grp, gp] =>
              let val p = asInt "alggroup" gp
              in (grp, if p = zeroI then NONE else SOME p) end
          | _ => argErr ("alggroup", "expected (G, [p])")
    in
      wrapAssocAlg (AssocAlg.groupAlg (genToPermList c "alggroup" ggrp, gpOpt))
    end

  fun alggroupcenter (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggrp, gpOpt) =
        case xs of
            [grp] => (grp, NONE)
          | [grp, gp] =>
              let val p = asInt "alggroupcenter" gp
              in (grp, if p = zeroI then NONE else SOME p) end
          | _ => argErr ("alggroupcenter", "expected (G, [p])")
    in
      wrapAssocAlg (AssocAlg.groupCenter (genToPermList c "alggroupcenter" ggrp, gpOpt))
    end

  fun algdegree (_ : PG.ctx) (xs : args) : PG.gen =
    let val al = unwrapCsAlg "algdegree" (expect1 "algdegree" xs)
    in PG.GInt (IntInf.fromInt (CsAlg.degree al)) end

  fun algdisc (_ : PG.ctx) (xs : args) : PG.gen =
    let val al = unwrapCsAlg "algdisc" (expect1 "algdisc" xs)
    in PG.GInt (CsAlg.disc al) end

  fun algaut (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val al = unwrapCsAlg "algaut" (expect1 "algaut" xs)
      val k = CsAlg.centerNf al
    in
      nfEltPolyToGen ("y", k, CsAlg.aut al)
    end

  fun algb (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val al = unwrapCsAlg "algb" (expect1 "algb" xs)
      val k = CsAlg.centerNf al
    in
      nfEltToPolMod (k, CsAlg.bElem al)
    end

  fun algbasis (_ : PG.ctx) (xs : args) : PG.gen =
    let val al = unwrapCsAlg "algbasis" (expect1 "algbasis" xs)
    in ratMatToGen (CsAlg.basis al) end

  fun alginvbasis (_ : PG.ctx) (xs : args) : PG.gen =
    let val al = unwrapCsAlg "alginvbasis" (expect1 "alginvbasis" xs)
    in ratMatToGen (CsAlg.invBasis al) end

  fun algrelmultable (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val al = unwrapCsAlg "algrelmultable" (expect1 "algrelmultable" xs)
      val tbl = CsAlg.relMulTable al
    in
      PG.GVec (Vector.map (fn mat =>
        PG.GMat (Vector.map (Vector.map nfEltToCol) mat)) tbl)
    end

  fun algalgtobasis (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx) = expect2 "algalgtobasis" xs
      val al = unwrapCsAlg "algalgtobasis" gal
      val coords = CsAlg.algToBasis (al, csEltFromGen "algalgtobasis" al gx)
    in
      PG.GCol (Vector.map ratToGen coords)
    end

  fun algbasistoalg (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx) = expect2 "algbasistoalg" xs
      val al = unwrapCsAlg "algbasistoalg" gal
      val coords = Vector.map (asRat "algbasistoalg") (asVec "algbasistoalg" gx)
    in
      wrapCsElt (al, CsAlg.basisToAlg (al, coords))
    end

  fun algeltfromnf (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx) = expect2 "algeltfromnf" xs
      val al = unwrapCsAlg "algeltfromnf" gal
      val k = CsAlg.centerNf al
    in
      wrapCsElt (al, CsAlg.eltFromNf (al, genToNfElt "algeltfromnf" k gx))
    end

  fun algisquatalg (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val al = unwrapCsAlg "algisquatalg" (expect1 "algisquatalg" xs)
      val k = CsAlg.centerNf al
    in
      case CsAlg.isQuatAlg al of
          NONE => PG.GInt zeroI
        | SOME (a, b) => PG.GVec (Vector.fromList [nfEltToPolMod (k, a), nfEltToPolMod (k, b)])
    end

  fun algquattobasis (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx) = expect2 "algquattobasis" xs
      val al = unwrapCsAlg "algquattobasis" gal
      val k = CsAlg.centerNf al
      val qCoords = Vector.map (genToNfElt "algquattobasis" k) (asVec "algquattobasis" gx)
    in
      PG.GCol (Vector.map ratToGen (CsAlg.quatToBasis (al, qCoords)))
    end

  fun algbasistoquat (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx) = expect2 "algbasistoquat" xs
      val al = unwrapCsAlg "algbasistoquat" gal
      val k = CsAlg.centerNf al
      val coords = Vector.map (asRat "algbasistoquat") (asVec "algbasistoquat" gx)
    in
      PG.GCol (Vector.map (fn e => nfEltToPolMod (k, e)) (CsAlg.basisToQuat (al, coords)))
    end

  fun algmakeintegral (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gmt, maxOrd) =
        case xs of
            [mt] => (mt, true)
          | [mt, gfl] => (mt, asBoolFlag "algmakeintegral" gfl)
          | _ => argErr ("algmakeintegral", "expected (mt, [flag])")
      val mats = Vector.map (genToRatMat "algmakeintegral") (asVec "algmakeintegral" gmt)
      val (iMats, den) = CsAlg.makeIntegral (mats, maxOrd)
    in
      PG.GVec (Vector.fromList [PG.GVec (Vector.map intMatToGen iMats), PG.GInt den])
    end

  fun algnewprec (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, bits) =
        case xs of
            [a] => (a, #bitPrec c)
          | [a, gp] => (a, checkPrec (c, "algnewprec", asSmallInt "algnewprec" gp))
          | _ => argErr ("algnewprec", "expected (al, [prec])")
      val al = unwrapCsAlg "algnewprec" gal
    in
      wrapCsAlg (CsAlg.newPrec (al, bits))
    end

  fun alghasse (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gpl) = expect2 "alghasse" xs
      val al = unwrapCsAlg "alghasse" gal
      val pl = genToPlace "alghasse" (CsAlg.centerNf al) gpl
    in
      ratToGen (CsAlg.hasse (al, pl))
    end

  fun alghassef (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val al = unwrapCsAlg "alghassef" (expect1 "alghassef" xs)
      val hs = CsAlg.hasseFinite al
      val prs = PG.GVec (Vector.fromList (List.map (pridToGen o #1) hs))
      val vals = PG.GVec (Vector.fromList (List.map (ratToGen o #2) hs))
    in
      PG.GVec (Vector.fromList [prs, vals])
    end

  fun alghassei (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val al = unwrapCsAlg "alghassei" (expect1 "alghassei" xs)
    in
      PG.GVec (Vector.map ratToGen (CsAlg.hasseInf al))
    end

  fun algindex (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, plOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, gpl] => (a, SOME gpl)
          | _ => argErr ("algindex", "expected (al, [pl])")
      val al = unwrapCsAlg "algindex" gal
      val pl = Option.map (genToPlace "algindex" (CsAlg.centerNf al)) plOpt
    in
      PG.GInt (IntInf.fromInt (CsAlg.index (al, pl)))
    end

  fun algisramified (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gpl) = expect2 "algisramified" xs
      val al = unwrapCsAlg "algisramified" gal
      val pl = genToPlace "algisramified" (CsAlg.centerNf al) gpl
    in
      boolToGen (CsAlg.isRamified (al, pl))
    end

  fun algramifiedplaces (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val al = unwrapCsAlg "algramifiedplaces" (expect1 "algramifiedplaces" xs)
    in
      PG.GVec (Vector.fromList (List.map placeToGen (CsAlg.ramifiedPlaces al)))
    end

  fun algissplit (_ : PG.ctx) (xs : args) : PG.gen =
    let val al = unwrapCsAlg "algissplit" (expect1 "algissplit" xs)
    in boolToGen (CsAlg.isSplit al) end

  fun algsplit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gxOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, x] => (a, SOME x)
          | _ => argErr ("algsplit", "expected (al, [x])")
      val al = unwrapCsAlg "algsplit" gal
      val k = CsAlg.centerNf al
    in
      case CsAlg.split al of
          NONE => PG.GInt zeroI
        | SOME splitFn =>
            (case gxOpt of
                 SOME gx =>
                   let val m = splitFn (csEltFromGen "algsplit" al gx)
                   in PG.GMat (Vector.map (Vector.map (fn e => nfEltToPolMod (k, e))) m) end
               | NONE =>
                   let
                     val dimQ = Nf.degree k * CsAlg.degree al * CsAlg.degree al
                     val imgs = Vector.tabulate (dimQ, fn j =>
                       let
                         val e = Vector.tabulate (dimQ, fn i => if i = j then Rational.one else Rational.zero)
                         val m = splitFn (CsAlg.basisToAlg (al, e))
                       in
                         PG.GMat (Vector.map (Vector.map (fn c => nfEltToPolMod (k, c))) m)
                       end)
                   in
                     PG.GVec imgs
                   end)
    end

  fun algsplittingdata (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val al = unwrapCsAlg "algsplittingdata" (expect1 "algsplittingdata" xs)
      val k = CsAlg.centerNf al
      val (rnf, autP, bEl) = CsAlg.splittingData al
    in
      PG.GVec (Vector.fromList [
        wrapRnf (rnf, rnfRelPoly rnf),
        nfEltPolyToGen ("y", k, autP),
        nfEltToPolMod (k, bEl)
      ])
    end

  fun algsplittingfield (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val al = unwrapCsAlg "algsplittingfield" (expect1 "algsplittingfield" xs)
      val (rnf, _, _) = CsAlg.splittingData al
    in
      wrapRnf (rnf, rnfRelPoly rnf)
    end

  fun algskolemnoether (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gphi) = expect2 "algskolemnoether" xs
      val al = unwrapCsAlg "algskolemnoether" gal
      val embFn : CsAlg.elt -> CsAlg.elt =
        case gphi of
            PG.GClosure f =>
              (fn x => csEltFromGen "algskolemnoether" al (f (c, [wrapCsElt (al, x)])))
          | PG.GMat m =>
              let
                val rm = genToRatMat "algskolemnoether" (PG.GMat m)
              in
                fn x =>
                  let
                    val cs = CsAlg.algToBasis (al, x)
                    val col = RatMat.fromRows (Vector.map (fn x => Vector.fromList [x]) cs)
                    val prod = RatMat.mul (rm, col)
                    val out = Vector.tabulate (RatMat.rows prod, fn i => RatMat.sub (prod, i, 0))
                  in
                    CsAlg.basisToAlg (al, out)
                  end
              end
          | _ => argErr ("algskolemnoether", "expected automorphism closure or matrix")
    in
      wrapCsElt (al, CsAlg.skolemNoether (al, embFn))
    end

  fun algeichlerbasis (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gidl) = expect2 "algeichlerbasis" xs
      val al = unwrapCsAlg "algeichlerbasis" gal
      val idl = genToIdeal "algeichlerbasis" (CsAlg.centerNf al) gidl
    in
      wrapCsLat (al, CsAlg.eichlerBasis (al, idl))
    end

  fun algmodprinit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gpr) = expect2 "algmodprinit" xs
      val al = unwrapCsAlg "algmodprinit" gal
      val pr = genToPrid "algmodprinit" (CsAlg.centerNf al) gpr
      val mp = CsAlg.modPrInit (al, pr)
    in
      wrapVec ([pridToGen pr], HCsModPr (al, pr, mp))
    end

  fun unwrapCsModPr (oper : string) (g : PG.gen) : CsAlg.t * Nf.prime_ideal * CsAlg.modpr =
    case unwrapOpt g of
        SOME (HCsModPr x) => x
      | _ => argErr (oper, "expected algmodprinit handle")

  fun algmodpr (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gx, gmp) = expect3 "algmodpr" xs
      val al = unwrapCsAlg "algmodpr" gal
      val (_, pr, mp) = unwrapCsModPr "algmodpr" gmp
      val ff = FiniteField.init (#p pr, #f pr)
      val m = CsAlg.modPr (al, csEltFromGen "algmodpr" al gx, mp)
    in
      PG.GMat (Vector.map (Vector.map (fn e => PG.GFfElt (ff, e))) m)
    end

  fun algmodprlift (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gm, gmp) = expect3 "algmodprlift" xs
      val al = unwrapCsAlg "algmodprlift" gal
      val (_, pr, mp) = unwrapCsModPr "algmodprlift" gmp
      val ff = FiniteField.init (#p pr, #f pr)
      val p = #p pr
      val modP = FiniteField.modulusPoly ff
      fun toFF (g : PG.gen) : FiniteField.elt =
        case g of
            PG.GFfElt (f2, e) =>
              if FiniteField.prime f2 = p andalso FiniteField.modulusPoly f2 = modP then e
              else argErr ("algmodprlift", "finite field mismatch")
          | PG.GInt n => FiniteField.ofInt (ff, n)
          | PG.GIntMod (r, e) =>
              if Zn.modulus r = p then FiniteField.ofInt (ff, Zn.lift e)
              else argErr ("algmodprlift", "modulus mismatch")
          | _ => argErr ("algmodprlift", "expected finite field matrix entry")
    in
      case gm of
          PG.GMat rows =>
            let
              val _ = checkRectMat "algmodprlift" rows
              val elt = CsAlg.modPrLift (al, Vector.map (Vector.map toFF) rows, mp)
            in
              PG.GCol (Vector.map ratToGen (CsAlg.algToBasis (al, elt)))
            end
        | _ => argErr ("algmodprlift", "expected matrix")
    end

  fun alglathnf (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, gm) = expect2 "alglathnf" xs
      val al = unwrapCsAlg "alglathnf" gal
    in
      wrapCsLat (al, CsAlg.latHnf (al, genToRatMat "alglathnf" gm))
    end

  fun alglatadd (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, g1, g2) = expect3 "alglatadd" xs
      val al = unwrapCsAlg "alglatadd" gal
    in
      wrapCsLat (al, CsAlg.latAdd (al, unwrapCsLat "alglatadd" al g1, unwrapCsLat "alglatadd" al g2))
    end

  fun alglatinter (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, g1, g2) = expect3 "alglatinter" xs
      val al = unwrapCsAlg "alglatinter" gal
    in
      wrapCsLat (al, CsAlg.latInter (al, unwrapCsLat "alglatinter" al g1, unwrapCsLat "alglatinter" al g2))
    end

  fun alglatmul (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, g1, g2) = expect3 "alglatmul" xs
      val al = unwrapCsAlg "alglatmul" gal
    in
      wrapCsLat (al, CsAlg.latMul (al, unwrapCsLat "alglatmul" al g1, unwrapCsLat "alglatmul" al g2))
    end

  fun alglatcontains (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, glat, gx) = expect3 "alglatcontains" xs
      val al = unwrapCsAlg "alglatcontains" gal
      val lat = unwrapCsLat "alglatcontains" al glat
    in
      boolToGen (Option.isSome (CsAlg.latContains (al, lat, csEltFromGen "alglatcontains" al gx)))
    end

  fun alglatelement (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, glat, gcs) = expect3 "alglatelement" xs
      val al = unwrapCsAlg "alglatelement" gal
      val lat = unwrapCsLat "alglatelement" al glat
      val cs = Vector.map (asInt "alglatelement") (asVec "alglatelement" gcs)
    in
      PG.GCol (Vector.map ratToGen (CsAlg.algToBasis (al, CsAlg.latElement (al, lat, cs))))
    end

  fun alglatindex (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, g1, g2) = expect3 "alglatindex" xs
      val al = unwrapCsAlg "alglatindex" gal
    in
      ratToGen (CsAlg.latIndex (al, unwrapCsLat "alglatindex" al g1, unwrapCsLat "alglatindex" al g2))
    end

  fun alglatsubset (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, g1, g2) = expect3 "alglatsubset" xs
      val al = unwrapCsAlg "alglatsubset" gal
    in
      boolToGen (Option.isSome (CsAlg.latSubset (al, unwrapCsLat "alglatsubset" al g1, unwrapCsLat "alglatsubset" al g2)))
    end

  fun alglatlefttransporter (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, g1, g2) = expect3 "alglatlefttransporter" xs
      val al = unwrapCsAlg "alglatlefttransporter" gal
    in
      wrapCsLat (al, CsAlg.latLeftTransporter (al, unwrapCsLat "alglatlefttransporter" al g1, unwrapCsLat "alglatlefttransporter" al g2))
    end

  fun alglatrighttransporter (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, g1, g2) = expect3 "alglatrighttransporter" xs
      val al = unwrapCsAlg "alglatrighttransporter" gal
    in
      wrapCsLat (al, CsAlg.latRightTransporter (al, unwrapCsLat "alglatrighttransporter" al g1, unwrapCsLat "alglatrighttransporter" al g2))
    end

  (* ---- Number fields (110 new functions + conjvec + bestapprnf + thueinit + thue) ---- *)

  fun parseMaxPrimeOpt (oper : string) (xs : args) : IntPoly.t * IntInf.int option =
    case xs of
        [gp] => (#2 (genToIntPoly oper gp), NONE)
      | [gp, gfa] =>
          (case gfa of
               PG.GInt p => (#2 (genToIntPoly oper gp), if p <= zeroI then NONE else SOME p)
             | PG.GMat _ => (#2 (genToIntPoly oper gp), NONE)
             | _ => (#2 (genToIntPoly oper gp), NONE))
      | [gp, _, gfa] =>
          (case gfa of
               PG.GInt p => (#2 (genToIntPoly oper gp), if p <= zeroI then NONE else SOME p)
             | _ => (#2 (genToIntPoly oper gp), NONE))
      | _ => argErr (oper, "expected (P, [flag], [fa])")

  fun nfinit (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, flag) =
        case xs of
            [p] => (p, zeroI)
          | [p, gfl] => (p, asInt "nfinit" gfl)
          | _ => argErr ("nfinit", "expected (P) or (P, flag)")
      val (vname, poly0, partial) =
        case gp of
            PG.GVec v =>
              if Vector.length v >= 1 then
                let val (vn, p) = genToIntPoly "nfinit" (Vector.sub (v, 0))
                in (vn, p, Vector.length v >= 2) end
              else argErr ("nfinit", "empty nfinit vector")
          | _ =>
              let val (vn, p) = genToIntPoly "nfinit" gp
              in (vn, p, false) end
      val wantEmb = IntInf.andb (flag, oneI) <> zeroI
      val wantRed = IntInf.andb (flag, twoI) <> zeroI
      val (poly, emb) =
        if wantRed then Nf.polRedBest poly0
        else (poly0, RatPoly.x)
      val nfGen = wrapNfVar (vname, Nf.init {poly = poly, prec = #bitPrec c, partialMaxOrder = partial})
    in
      if wantEmb then
        PG.GVec (Vector.fromList [
          nfGen,
          PG.GPolMod (vname, ratPolyToGen (vname, emb), intPolyToGen (vname, poly))
        ])
      else nfGen
    end

  fun nfbasis (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val vname =
        case xs of
            gp :: _ => #1 (genToIntPoly "nfbasis" gp)
          | [] => "x"
      val (poly, maxPOpt) = parseMaxPrimeOpt "nfbasis" xs
      val bs = Nf.basis {poly = poly, maxPrimeOpt = maxPOpt}
    in
      PG.GVec (Vector.map (fn p => ratPolyToGen (vname, p)) bs)
    end

  fun nfdisc (_ : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [g] =>
          (case unwrapOpt g of
               SOME (HNf k) => PG.GInt (Nf.fieldDisc k)
             | SOME (HBnf b) => PG.GInt (Nf.fieldDisc (Bnf.nf b))
             | SOME (HBnr (r, _)) => PG.GInt (Nf.fieldDisc (Bnf.nf (Bnr.bnf r)))
             | _ =>
                 let val (poly, maxPOpt) = parseMaxPrimeOpt "nfdisc" xs
                 in PG.GInt (Nf.disc {poly = poly, maxPrimeOpt = maxPOpt}) end)
      | _ =>
          let val (poly, maxPOpt) = parseMaxPrimeOpt "nfdisc" xs
          in PG.GInt (Nf.disc {poly = poly, maxPrimeOpt = maxPOpt}) end

  fun nfdiscfactors (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (_, poly) = genToIntPoly "nfdiscfactors" (expect1 "nfdiscfactors" xs)
      val (d, fac) = Nf.discFactors poly
    in
      PG.GVec (Vector.fromList [PG.GInt d, factorToGen fac])
    end

  fun nfcertify (_ : PG.ctx) (xs : args) : PG.gen =
    let val k = unwrapNf "nfcertify" (expect1 "nfcertify" xs)
    in PG.GVec (Vector.fromList (List.map PG.GInt (Nf.certify k))) end

  fun nfnewprec (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, bits) =
        case xs of
            [k] => (k, #bitPrec c)
          | [k, gp] => (k, checkPrec (c, "nfnewprec", asSmallInt "nfnewprec" gp))
          | _ => argErr ("nfnewprec", "expected (nf, [prec])")
      val vname = nfVarOf gk
    in
      case unwrapOpt gk of
          SOME (HNf k) => wrapNfVar (vname, Nf.newPrec (k, bits))
        | SOME (HBnf b) => wrapNfVar (vname, Nf.newPrec (Bnf.nf b, bits))
        | SOME (HBnr (r, _)) => wrapNfVar (vname, Nf.newPrec (Bnf.nf (Bnr.bnf r), bits))
        | _ => argErr ("nfnewprec", "expected nf")
    end

  fun nfalgtobasis (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx) = expect2 "nfalgtobasis" xs
      val k = unwrapNf "nfalgtobasis" gk
    in
      nfEltToCol (genToNfElt "nfalgtobasis" k gx)
    end

  fun nfbasistoalg (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx) = expect2 "nfbasistoalg" xs
      val k = unwrapNf "nfbasistoalg" gk
      val vname = nfVarOf gk
    in
      nfEltToPolModVar (vname, k, genToNfElt "nfbasistoalg" k gx)
    end

  fun matalgtobasis (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gm) = expect2 "matalgtobasis" xs
      val k = unwrapNf "matalgtobasis" gk
    in
      case gm of
          PG.GMat rows =>
            let
              val _ = checkRectMat "matalgtobasis" rows
              val bMat = Vector.map (Vector.map (genToNfElt "matalgtobasis" k)) rows
            in
              PG.GMat (Vector.map (Vector.map nfEltToCol) bMat)
            end
        | _ => argErr ("matalgtobasis", "expected matrix")
    end

  fun matbasistoalg (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gm) = expect2 "matbasistoalg" xs
      val k = unwrapNf "matbasistoalg" gk
      val vname = nfVarOf gk
    in
      case gm of
          PG.GMat rows =>
            let
              val _ = checkRectMat "matbasistoalg" rows
              val bMat = Vector.map (Vector.map (genToNfElt "matbasistoalg" k)) rows
            in
              PG.GMat (Vector.map (Vector.map (fn e => nfEltToPolModVar (vname, k, e))) bMat)
            end
        | _ => argErr ("matbasistoalg", "expected matrix")
    end

  fun nfeltadd (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gy) = expect3 "nfeltadd" xs
      val k = unwrapNf "nfeltadd" gk
    in
      nfEltToCol (Nf.eltAdd (k, genToNfElt "nfeltadd" k gx, genToNfElt "nfeltadd" k gy))
    end

  fun nfeltmul (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gy) = expect3 "nfeltmul" xs
      val k = unwrapNf "nfeltmul" gk
    in
      nfEltToCol (Nf.eltMul (k, genToNfElt "nfeltmul" k gx, genToNfElt "nfeltmul" k gy))
    end

  fun nfeltdiv (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gy) = expect3 "nfeltdiv" xs
      val k = unwrapNf "nfeltdiv" gk
    in
      nfEltToCol (Nf.eltDiv (k, genToNfElt "nfeltdiv" k gx, genToNfElt "nfeltdiv" k gy))
    end

  fun nfeltpow (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gn) = expect3 "nfeltpow" xs
      val k = unwrapNf "nfeltpow" gk
    in
      nfEltToCol (Nf.eltPow (k, genToNfElt "nfeltpow" k gx, asInt "nfeltpow" gn))
    end

  fun nfeltdiveuc (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gy) = expect3 "nfeltdiveuc" xs
      val k = unwrapNf "nfeltdiveuc" gk
      val (q, _) = Nf.eltDivRem (k, genToNfElt "nfeltdiveuc" k gx, genToNfElt "nfeltdiveuc" k gy)
    in
      nfEltToCol q
    end

  fun nfeltmod (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gy) = expect3 "nfeltmod" xs
      val k = unwrapNf "nfeltmod" gk
      val (_, r) = Nf.eltDivRem (k, genToNfElt "nfeltmod" k gx, genToNfElt "nfeltmod" k gy)
    in
      nfEltToCol r
    end

  fun nfeltdivrem (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gy) = expect3 "nfeltdivrem" xs
      val k = unwrapNf "nfeltdivrem" gk
      val (q, r) = Nf.eltDivRem (k, genToNfElt "nfeltdivrem" k gx, genToNfElt "nfeltdivrem" k gy)
    in
      PG.GVec (Vector.fromList [nfEltToCol q, nfEltToCol r])
    end

  fun nfeltreduce (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gidl) = expect3 "nfeltreduce" xs
      val k = unwrapNf "nfeltreduce" gk
      val elt = genToNfElt "nfeltreduce" k gx
      val idl = genToIdeal "nfeltreduce" k gidl
      val (m, d) = Ideal.toMatrix idl
    in
      if d = oneI then
        nfEltToCol (Nf.eltReduce (k, elt, m))
      else
        let
          val dRat = Rational.fromIntInf d
          val scaled = Nf.fromCoords (Vector.map (fn r => Rational.* (r, dRat)) (Nf.toCoords elt))
          val redScaled = Nf.eltReduce (k, scaled, m)
          val res = Nf.fromCoords (Vector.map (fn r => Rational./ (r, dRat)) (Nf.toCoords redScaled))
        in
          nfEltToCol res
        end
    end

  fun nfeltnorm (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx) = expect2 "nfeltnorm" xs
      val k = unwrapNf "nfeltnorm" gk
    in
      ratToGen (Nf.eltNorm (k, genToNfElt "nfeltnorm" k gx))
    end

  fun nfelttrace (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx) = expect2 "nfelttrace" xs
      val k = unwrapNf "nfelttrace" gk
    in
      ratToGen (Nf.eltTrace (k, genToNfElt "nfelttrace" k gx))
    end

  fun nfeltembed (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, plOpt) =
        case xs of
            [k, x] => (k, x, NONE)
          | [k, x, gi] => (k, x, SOME gi)
          | _ => argErr ("nfeltembed", "expected (nf, x, [k])")
      val k = unwrapNf "nfeltembed" gk
      val embs = Nf.eltEmbed (#bitPrec c) (k, genToNfElt "nfeltembed" k gx)
      fun atIdx (idx : int) : PG.gen =
        if idx >= 1 andalso idx <= Vector.length embs then cballToGen (Vector.sub (embs, idx - 1))
        else argErr ("nfeltembed", "embedding index out of range")
    in
      case plOpt of
          NONE => PG.GVec (Vector.map cballToGen embs)
        | SOME (PG.GInt i) => atIdx (intInfToSmall "nfeltembed" i)
        | SOME gpl =>
            if isEmptyOrZeroOpt gpl then PG.GVec (Vector.map cballToGen embs)
            else PG.GVec (Vector.map (fn item => atIdx (asSmallInt "nfeltembed" item)) (asVec "nfeltembed" gpl))
    end

  fun expandConjVec (k : Nf.t, embs : ComplexBall.t vector) : PG.gen vector =
    let
      val (r1, r2) = Nf.sign k
      fun build i acc =
        if i < r1 then build (i + 1) (cballToGen (Vector.sub (embs, i)) :: acc)
        else if i < r1 + r2 then
          let val z = Vector.sub (embs, i)
          in build (i + 1) (cballToGen z :: cballToGen (ComplexBall.conj z) :: acc) end
        else Vector.fromList (List.rev acc)
    in
      build 0 []
    end

  fun conjvec (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gx, arg2Opt) =
        case xs of
            [x] => (x, NONE)
          | [x, g2] => (x, SOME g2)
          | _ => argErr ("conjvec", "expected (x) or (x, prec)")
      fun effPrec () =
        case arg2Opt of
            SOME (PG.GInt b) => checkPrec (c, "conjvec", intInfToSmall "conjvec" b)
          | SOME _ => argErr ("conjvec", "expected integer precision")
          | NONE => #bitPrec c
    in
      case gx of
          PG.GPolMod (_, num, modP) =>
            let
              val p = effPrec ()
              val (_, ip) = genToIntPoly "conjvec" modP
              val k = Nf.init {poly = ip, prec = p, partialMaxOrder = false}
              val elt = genToNfElt "conjvec" k num
            in
              PG.GCol (expandConjVec (k, Nf.eltEmbed p (k, elt)))
            end
        | PG.GQuad (pol, a, b) =>
            let
              val (_, ip) = genToIntPoly "conjvec" pol
              val qa = asRat "conjvec" a
              val qb = asRat "conjvec" b
            in
              if not (Option.isSome arg2Opt) andalso IntPoly.degree ip = 2 andalso IntPoly.coeff (ip, 2) = oneI then
                let
                  val t = Rational.fromIntInf (IntInf.~ (IntPoly.coeff (ip, 1)))
                  val conjA = Rational.+ (qa, Rational.* (qb, t))
                  val conjB = Rational.~ qb
                in
                  PG.GCol (Vector.fromList [
                    gx,
                    PG.GQuad (pol, ratToGen conjA, ratToGen conjB)
                  ])
                end
              else
                let
                  val p = effPrec ()
                  val k = Nf.init {poly = ip, prec = p, partialMaxOrder = false}
                  val elt = Nf.algToBasis (k, RatPoly.fromCoeffs (Vector.fromList [qa, qb]))
                in
                  PG.GCol (expandConjVec (k, Nf.eltEmbed p (k, elt)))
                end
            end
        | PG.GInt _ => PG.GCol (Vector.fromList [PG.GReal (PG.toRealBall (c, gx))])
        | PG.GFrac _ => PG.GCol (Vector.fromList [PG.GReal (PG.toRealBall (c, gx))])
        | PG.GReal _ => PG.GCol (Vector.fromList [gx])
        | PG.GComplex _ => PG.GCol (Vector.fromList [gx])
        | PG.GVec v =>
            (case arg2Opt of
                 SOME g2 =>
                   (case unwrapOpt gx of
                        SOME _ => nfeltembed c [gx, g2]
                      | NONE => PG.GVec (Vector.map (fn item => conjvec c [item, g2]) v))
               | NONE => PG.GVec (Vector.map (fn item => conjvec c [item]) v))
        | _ =>
            (case arg2Opt of
                 SOME g2 => nfeltembed c [gx, g2]
               | NONE => argErr ("conjvec", "expected t_POLMOD, t_QUAD, or [nf, x]"))
    end

  fun nfeltsign (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, plOpt) =
        case xs of
            [k, x] => (k, x, NONE)
          | [k, x, gi] => (k, x, SOME gi)
          | _ => argErr ("nfeltsign", "expected (nf, x, [pl])")
      val k = unwrapNf "nfeltsign" gk
      val sgns = Nf.eltSign (k, genToNfElt "nfeltsign" k gx)
      fun atIdx (idx : int) : PG.gen =
        if idx >= 1 andalso idx <= Vector.length sgns then
          PG.GInt (IntInf.fromInt (Vector.sub (sgns, idx - 1)))
        else argErr ("nfeltsign", "real place index out of range")
    in
      case plOpt of
          NONE => PG.GVec (Vector.map (PG.GInt o IntInf.fromInt) sgns)
        | SOME (PG.GInt i) => atIdx (intInfToSmall "nfeltsign" i)
        | SOME gpl =>
            if isEmptyOrZeroOpt gpl then PG.GVec (Vector.map (PG.GInt o IntInf.fromInt) sgns)
            else PG.GVec (Vector.map (fn item => atIdx (asSmallInt "nfeltsign" item)) (asVec "nfeltsign" gpl))
    end

  fun nfeltval (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gpr) = expect3 "nfeltval" xs
      val k = unwrapNf "nfeltval" gk
      val elt = genToNfElt "nfeltval" k gx
      val pr = genToPrid "nfeltval" k gpr
    in
      case Nf.eltVal (k, elt, pr) of
          SOME v => PG.GInt (IntInf.fromInt v)
        | NONE => PG.GInf 1
    end

  fun nfeltissquare (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx) =
        case xs of
            [k, x] => (k, x)
          | [k, x, _] => (k, x)
          | _ => argErr ("nfeltissquare", "expected (nf, x)")
      val k = unwrapNf "nfeltissquare" gk
    in
      boolToGen (Option.isSome (Nf.eltIsSquare (k, genToNfElt "nfeltissquare" k gx)))
    end

  fun nfeltispower (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gn) =
        case xs of
            [k, x, n] => (k, x, n)
          | [k, x, n, _] => (k, x, n)
          | _ => argErr ("nfeltispower", "expected (nf, x, n)")
      val k = unwrapNf "nfeltispower" gk
    in
      boolToGen (Option.isSome (Nf.eltIsPower (k, genToNfElt "nfeltispower" k gx, asSmallInt "nfeltispower" gn)))
    end

  fun resolveModPr (oper : string) (k : Nf.t) (gpr : PG.gen) : Nf.prime_ideal * Nf.modpr * FiniteField.field =
    case unwrapOpt gpr of
        SOME (HModPr (_, pr, mp, ff)) => (pr, mp, ff)
      | _ =>
          let
            val pr = genToPrid oper k gpr
            val mp = Nf.modPrInit (k, pr)
            val ff = residueFieldFromModPr (k, pr, mp)
          in
            (pr, mp, ff)
          end

  fun nfmodprinit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gpr) =
        case xs of
            [k, pr] => (k, pr)
          | [k, pr, _] => (k, pr)
          | _ => argErr ("nfmodprinit", "expected (nf, pr, [v])")
      val k = unwrapNf "nfmodprinit" gk
      val pr = genToPrid "nfmodprinit" k gpr
      val mp = Nf.modPrInit (k, pr)
      val ff = residueFieldFromModPr (k, pr, mp)
    in
      wrapVec ([pridToGen pr], HModPr (k, pr, mp, ff))
    end

  fun nfmodpr (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gpr) = expect3 "nfmodpr" xs
      val k = unwrapNf "nfmodpr" gk
      val (_, mp, ff) = resolveModPr "nfmodpr" k gpr
    in
      PG.GFfElt (ff, Nf.modPr (k, genToNfElt "nfmodpr" k gx, mp))
    end

  fun nfmodprlift (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gpr) = expect3 "nfmodprlift" xs
      val k = unwrapNf "nfmodprlift" gk
      val (_, mp, ff) = resolveModPr "nfmodprlift" k gpr
      val p = FiniteField.prime ff
      val modP = FiniteField.modulusPoly ff
      val ffElt =
        case gx of
            PG.GFfElt (f2, e) =>
              if FiniteField.prime f2 = p andalso FiniteField.modulusPoly f2 = modP then e
              else argErr ("nfmodprlift", "finite field mismatch")
          | PG.GInt n => FiniteField.ofInt (ff, n)
          | PG.GIntMod (r, e) =>
              if Zn.modulus r = p then FiniteField.ofInt (ff, Zn.lift e)
              else argErr ("nfmodprlift", "modulus mismatch")
          | PG.GPol (_, cs) => FiniteField.fromCoeffs (ff, Vector.map (asInt "nfmodprlift") cs)
          | _ => argErr ("nfmodprlift", "expected finite field element")
    in
      nfEltToCol (Nf.modPrLift (k, ffElt, mp))
    end

  fun nfeltreducemodpr (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gpr) = expect3 "nfeltreducemodpr" xs
      val k = unwrapNf "nfeltreducemodpr" gk
      val (_, mp, _) = resolveModPr "nfeltreducemodpr" k gpr
      val ffElt = Nf.modPr (k, genToNfElt "nfeltreducemodpr" k gx, mp)
    in
      nfEltToCol (Nf.modPrLift (k, ffElt, mp))
    end

  fun nfeltmulmodpr (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gy, gpr) = expect4 "nfeltmulmodpr" xs
      val k = unwrapNf "nfeltmulmodpr" gk
      val (_, mp, _) = resolveModPr "nfeltmulmodpr" k gpr
    in
      nfEltToCol (Nf.eltMulModPr (k, genToNfElt "nfeltmulmodpr" k gx, genToNfElt "nfeltmulmodpr" k gy, mp))
    end

  fun nfeltdivmodpr (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gy, gpr) = expect4 "nfeltdivmodpr" xs
      val k = unwrapNf "nfeltdivmodpr" gk
      val (_, mp, _) = resolveModPr "nfeltdivmodpr" k gpr
    in
      nfEltToCol (Nf.eltDivModPr (k, genToNfElt "nfeltdivmodpr" k gx, genToNfElt "nfeltdivmodpr" k gy, mp))
    end

  fun nfeltpowmodpr (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gn, gpr) = expect4 "nfeltpowmodpr" xs
      val k = unwrapNf "nfeltpowmodpr" gk
      val (_, mp, _) = resolveModPr "nfeltpowmodpr" k gpr
    in
      nfEltToCol (Nf.eltPowModPr (k, genToNfElt "nfeltpowmodpr" k gx, asInt "nfeltpowmodpr" gn, mp))
    end

  fun nfkermodpr (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gm, gpr) = expect3 "nfkermodpr" xs
      val k = unwrapNf "nfkermodpr" gk
      val (_, mp, _) = resolveModPr "nfkermodpr" k gpr
      val mat =
        case gm of
            PG.GMat rows =>
              let val _ = checkRectMat "nfkermodpr" rows
              in Vector.map (Vector.map (genToNfElt "nfkermodpr" k)) rows end
          | _ => argErr ("nfkermodpr", "expected matrix")
      val ker = Nf.kerModPr (k, mat, mp)
    in
      PG.GMat (Vector.map (Vector.map nfEltToCol) ker)
    end

  fun nfsolvemodpr (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, ga, gb, gpr) = expect4 "nfsolvemodpr" xs
      val k = unwrapNf "nfsolvemodpr" gk
      val (_, mp, _) = resolveModPr "nfsolvemodpr" k gpr
      val mat =
        case ga of
            PG.GMat rows =>
              let val _ = checkRectMat "nfsolvemodpr" rows
              in Vector.map (Vector.map (genToNfElt "nfsolvemodpr" k)) rows end
          | _ => argErr ("nfsolvemodpr", "expected matrix")
      val rhs = Vector.map (genToNfElt "nfsolvemodpr" k) (asVec "nfsolvemodpr" gb)
    in
      case Nf.solveModPr (k, mat, rhs, mp) of
          SOME sol => PG.GCol (Vector.map nfEltToCol sol)
        | NONE => PG.GVec (Vector.fromList [])
    end

  fun nffactor (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp) = expect2 "nffactor" xs
      val k = unwrapNf "nffactor" gk
      val kVar = nfVarOf gk
      val (v, p) = genToNfEltPoly "nffactor" k gp
      val (_, facs) = Nf.factorPoly (k, p)
      val rows = Vector.fromList (List.map (fn (f, m) =>
        Vector.fromList [PG.GPol (v, Vector.map (fn e => nfEltToPolModVar (kVar, k, e)) f), PG.GInt (IntInf.fromInt m)]) facs)
    in
      PG.GMat rows
    end

  fun factornf (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, gt) = expect2 "factornf" xs
      val (tVar, tp) = genToIntPoly "factornf" gt
      val k = Nf.init {poly = tp, prec = #bitPrec c, partialMaxOrder = false}
      val (v, p) = genToNfEltPoly "factornf" k gp
      val (_, facs) = Nf.factorPoly (k, p)
      val rows = Vector.fromList (List.map (fn (f, m) =>
        Vector.fromList [PG.GPol (v, Vector.map (fn e => nfEltToPolModVar (tVar, k, e)) f), PG.GInt (IntInf.fromInt m)]) facs)
    in
      PG.GMat rows
    end

  fun nffactorback (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gf, geOpt) =
        case xs of
            [k, f] => (k, f, NONE)
          | [k, f, e] => (k, f, SOME e)
          | _ => argErr ("nffactorback", "expected (nf, L, [e])")
      val k = unwrapNf "nffactorback" gk
      val pairs : (Nf.elt * IntInf.int) list =
        case (gf, geOpt) of
            (PG.GMat m, NONE) =>
              Vector.foldr (fn (row, acc) =>
                if Vector.length row <> 2 then argErr ("nffactorback", "expected 2-column matrix")
                else (genToNfElt "nffactorback" k (Vector.sub (row, 0)),
                      asInt "nffactorback" (Vector.sub (row, 1))) :: acc) [] m
          | (_, NONE) =>
              List.map (fn x => (genToNfElt "nffactorback" k x, oneI)) (asVecList "nffactorback" gf)
          | (_, SOME ge) =>
              let
                val ls = List.map (genToNfElt "nffactorback" k) (asVecList "nffactorback" gf)
                val es = List.map (asInt "nffactorback") (asVecList "nffactorback" ge)
              in
                ListPair.zipEq (ls, es)
                handle UnequalLengths => argErr ("nffactorback", "length mismatch")
              end
      val res = List.foldl (fn ((x, e), acc) =>
        Nf.eltMul (k, acc, Nf.eltPow (k, x, e))) (Nf.one k) pairs
    in
      nfEltToCol res
    end

  fun nffactormod (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp, gpr) = expect3 "nffactormod" xs
      val k = unwrapNf "nffactormod" gk
      val (v, p) = genToNfEltPoly "nffactormod" k gp
      val pr = genToPrid "nffactormod" k gpr
      val facs = Nf.factorPolyMod (k, p, pr)
      val rows = Vector.fromList (List.map (fn (f, m) =>
        Vector.fromList [nfEltPolyToGen (v, k, f), PG.GInt (IntInf.fromInt m)]) facs)
    in
      PG.GMat rows
    end

  fun nfroots (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp) = expect2 "nfroots" xs
      val k = unwrapNf "nfroots" gk
      val kVar = nfVarOf gk
      val (_, p) = genToNfEltPoly "nfroots" k gp
    in
      PG.GVec (Vector.fromList (List.map (fn e => nfEltToPolModVar (kVar, k, e)) (Nf.rootsPoly (k, p))))
    end

  fun nfpolsturm (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp, rangeOpt) =
        case xs of
            [k, p] => (k, p, NONE)
          | [k, p, gr] =>
              if isEmptyOrZeroOpt gr then (k, p, NONE)
              else
                let val rv = asVec "nfpolsturm" gr
                in
                  if Vector.length rv = 2 then
                    (k, p, SOME (asRat "nfpolsturm" (Vector.sub (rv, 0)),
                                 asRat "nfpolsturm" (Vector.sub (rv, 1))))
                  else argErr ("nfpolsturm", "expected interval [a, b]")
                end
          | _ => argErr ("nfpolsturm", "expected (nf, P, [ab])")
      val k = unwrapNf "nfpolsturm" gk
      val (_, p) = genToNfEltPoly "nfpolsturm" k gp
    in
      PG.GVec (Vector.map (PG.GInt o IntInf.fromInt) (Nf.polSturm (k, p, rangeOpt)))
    end

  fun nfhilbert (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, ga, gb, gplOpt) =
        case xs of
            [k, a, b] => (k, a, b, NONE)
          | [k, a, b, pl] => (k, a, b, SOME pl)
          | _ => argErr ("nfhilbert", "expected (nf, a, b, [pr])")
      val k = unwrapNf "nfhilbert" gk
      val a = genToNfElt "nfhilbert" k ga
      val b = genToNfElt "nfhilbert" k gb
      val () =
        if a = Nf.zero k orelse b = Nf.zero k then
          MathError.raiseError (MathError.Domain, "Pari.nfhilbert", "arguments must be nonzero")
        else ()
    in
      case gplOpt of
          SOME (PG.GInt idxI) =>
            let
              val idx = intInfToSmall "nfhilbert" idxI
              val (r1, _) = Nf.sign k
              val () =
                if idx < 1 orelse idx > r1 then
                  argErr ("nfhilbert", "real place index out of range")
                else ()
              val sa = Nf.eltSign (k, a)
              val sb = Nf.eltSign (k, b)
              val s = if Vector.sub (sa, idx - 1) < 0 andalso Vector.sub (sb, idx - 1) < 0 then ~1 else 1
            in
              PG.GInt (IntInf.fromInt s)
            end
        | SOME gpr =>
            PG.GInt (IntInf.fromInt (Nf.hilbert (k, a, b, SOME (genToPrid "nfhilbert" k gpr))))
        | NONE =>
            let
              (* Global Hasse-Minkowski solubility: +1 iff every real and finite local symbol is +1. *)
              val (r1, _) = Nf.sign k
              val sa = Nf.eltSign (k, a)
              val sb = Nf.eltSign (k, b)
              fun realFail i =
                if i >= r1 then false
                else if Vector.sub (sa, i) < 0 andalso Vector.sub (sb, i) < 0 then true
                else realFail (i + 1)
            in
              if realFail 0 then PG.GInt (IntInf.fromInt ~1)
              else
                let
                  val prs2 = Ideal.primeDec (k, twoI, NONE)
                  val prsA = List.map #1 (Ideal.factor (k, Ideal.hnf (k, [a])))
                  val prsB = List.map #1 (Ideal.factor (k, Ideal.hnf (k, [b])))
                  fun dedup ([], acc) = List.rev acc
                    | dedup (pr :: rest, acc) =
                        if List.exists (fn q => #p q = #p pr andalso #gen q = #gen pr) acc then
                          dedup (rest, acc)
                        else dedup (rest, pr :: acc)
                  val allPrs = dedup (prs2 @ prsA @ prsB, [])
                  val ok = List.all (fn pr => Nf.hilbert (k, a, b, SOME pr) = 1) allPrs
                in
                  PG.GInt (IntInf.fromInt (if ok then 1 else ~1))
                end
            end
    end

  fun nfislocalpower (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gpr, ga, gn) = expect4 "nfislocalpower" xs
      val k = unwrapNf "nfislocalpower" gk
      val pr = genToPrid "nfislocalpower" k gpr
      val a = genToNfElt "nfislocalpower" k ga
      val n = asSmallInt "nfislocalpower" gn
    in
      boolToGen (Nf.isLocalPower (k, pr, a, n))
    end

  fun nfrootsof1 (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val k = unwrapNf "nfrootsof1" (expect1 "nfrootsof1" xs)
      val (w, z) = Nf.rootsOf1 k
    in
      PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt w), nfEltToCol z])
    end

  fun nfweilheight (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx) = expect2 "nfweilheight" xs
      val k = unwrapNf "nfweilheight" gk
    in
      PG.GReal (Nf.weilHeight (#bitPrec c) (k, genToNfElt "nfweilheight" k gx))
    end

  fun bestapprnf (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gx, gt, bound) =
        case xs of
            [x, t] => (x, t, IntInf.fromInt 1000000)
          | [x, t, gb] => (x, t, asInt "bestapprnf" gb)
          | _ => argErr ("bestapprnf", "expected (x, T, [B])")
      val k = nfOrRatQ c "bestapprnf" gt
      val z = PG.toComplexBall (c, gx)
      val elt = Nf.bestApprNf (#bitPrec c) (k, z, bound)
    in
      nfEltToPolModVar (nfVarOf gt, k, elt)
    end

  fun nfisisom (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (g1, g2) = expect2 "nfisisom" xs
      val k1 = nfOrRatQ c "nfisisom" g1
      val k2 = nfOrRatQ c "nfisisom" g2
    in
      case Nf.isIsom (k1, k2) of
          [] => PG.GInt zeroI
        | xs => PG.GVec (Vector.fromList (List.map (fn p => ratPolyToGen ("x", p)) xs))
    end

  fun nfisincl (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (g1, g2, flag) =
        case xs of
            [a, b] => (a, b, zeroI)
          | [a, b, gf] => (a, b, asInt "nfisincl" gf)
          | _ => argErr ("nfisincl", "expected (nf1, nf2, [flag])")
      val k1 = nfOrRatQ c "nfisincl" g1
      val k2 = nfOrRatQ c "nfisincl" g2
      val single = IntInf.andb (flag, oneI) <> zeroI
    in
      case Nf.isIncl (k1, k2) of
          [] => PG.GInt zeroI
        | x :: rest =>
            if single then ratPolyToGen ("x", x)
            else PG.GVec (Vector.fromList (List.map (fn p => ratPolyToGen ("x", p)) (x :: rest)))
    end

  fun nfcompositum (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (p1, p2, flag) =
        case xs of
            [a, b] => (Nf.pol (nfOrRatQ c "nfcompositum" a), Nf.pol (nfOrRatQ c "nfcompositum" b), zeroI)
          | [a, b, c3] =>
              (case c3 of
                   PG.GInt fl => (Nf.pol (nfOrRatQ c "nfcompositum" a), Nf.pol (nfOrRatQ c "nfcompositum" b), fl)
                 | _ =>
                     let
                       val k = nfOrRatQ c "nfcompositum" a
                     in
                       if Nf.degree k = 1 then
                         (#2 (genToIntPoly "nfcompositum" b), #2 (genToIntPoly "nfcompositum" c3), zeroI)
                       else
                         MathError.raiseError (MathError.Unsupported, "Pari.nfcompositum",
                           "relative compositum over non-Q base field is not supported")
                     end)
          | [a, b, c3, gf] =>
              let
                val k = nfOrRatQ c "nfcompositum" a
              in
                if Nf.degree k = 1 then
                  (#2 (genToIntPoly "nfcompositum" b), #2 (genToIntPoly "nfcompositum" c3), asInt "nfcompositum" gf)
                else
                  MathError.raiseError (MathError.Unsupported, "Pari.nfcompositum",
                    "relative compositum over non-Q base field is not supported")
              end
          | _ => argErr ("nfcompositum", "expected (nf, P, Q, [flag]) or (nf1, nf2, [flag])")
      val cs = Nf.compositum (p1, p2)
      val detailed = IntInf.andb (flag, oneI) <> zeroI
    in
      if not detailed then
        PG.GVec (Vector.fromList (List.map (fn r => intPolyToGen ("x", #poly r)) cs))
      else
        PG.GVec (Vector.fromList (List.map (fn r =>
          PG.GVec (Vector.fromList [
            intPolyToGen ("x", #poly r),
            ratPolyToGen ("x", #emb1 r),
            ratPolyToGen ("x", #emb2 r),
            PG.GInt (IntInf.fromInt (#k r))
          ])) cs))
    end

  fun polcompositum (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (g1, g2, flag) =
        case xs of
            [a, b] => (a, b, zeroI)
          | [a, b, gf] => (a, b, asInt "polcompositum" gf)
          | _ => argErr ("polcompositum", "expected (P, Q, [flag])")
      val (_, p1) = genToIntPoly "polcompositum" g1
      val (_, p2) = genToIntPoly "polcompositum" g2
      val cs = Nf.compositum (p1, p2)
      val detailed = IntInf.andb (flag, oneI) <> zeroI
    in
      if not detailed then
        PG.GVec (Vector.fromList (List.map (fn r => intPolyToGen ("x", #poly r)) cs))
      else
        PG.GVec (Vector.fromList (List.map (fn r =>
          PG.GVec (Vector.fromList [
            intPolyToGen ("x", #poly r),
            ratPolyToGen ("x", #emb1 r),
            ratPolyToGen ("x", #emb2 r),
            PG.GInt (IntInf.fromInt (#k r))
          ])) cs))
    end

  fun nfsplitting (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, dOpt) =
        case xs of
            [p] => (p, NONE)
          | [p, gd] => (p, SOME (asSmallInt "nfsplitting" gd))
          | _ => argErr ("nfsplitting", "expected (T, [d])")
      val (v, p) = genToIntPoly "nfsplitting" gp
    in
      intPolyToGen (v, Nf.splittingField (p, dOpt))
    end

  fun nfsubfields (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, dOpt) =
        case xs of
            [k] => (k, NONE)
          | [k, gd] => (k, SOME (asSmallInt "nfsubfields" gd))
          | _ => argErr ("nfsubfields", "expected (nf, [d])")
      val k = nfOrRatQ c "nfsubfields" gk
    in
      PG.GVec (Vector.fromList (List.map (fn (p, emb) =>
        PG.GVec (Vector.fromList [intPolyToGen ("x", p), ratPolyToGen ("x", emb)])) (Nf.subfields (k, dOpt))))
    end

  fun nfsubfieldsmax (c : PG.ctx) (xs : args) : PG.gen =
    let
      val gk = case xs of [k] => k | [k, _] => k | _ => argErr ("nfsubfieldsmax", "expected (nf, [d])")
      val k = nfOrRatQ c "nfsubfieldsmax" gk
    in
      PG.GVec (Vector.fromList (List.map (fn (p, emb) =>
        PG.GVec (Vector.fromList [intPolyToGen ("x", p), ratPolyToGen ("x", emb)])) (Nf.subfieldsMax k)))
    end

  fun nfsubfieldscm (c : PG.ctx) (xs : args) : PG.gen =
    let
      val k = nfOrRatQ c "nfsubfieldscm" (expect1 "nfsubfieldscm" xs)
    in
      case Nf.subfieldsCm k of
          NONE => PG.GInt zeroI
        | SOME (p, emb) => PG.GVec (Vector.fromList [intPolyToGen ("x", p), ratPolyToGen ("x", emb)])
    end

  fun nfgaloisconj (c : PG.ctx) (xs : args) : PG.gen =
    let
      val gk = case xs of [k] => k | [k, _] => k | [k, _, _] => k | _ => argErr ("nfgaloisconj", "expected (nf, [flag], [d])")
      val k = nfOrRatQ c "nfgaloisconj" gk
    in
      PG.GVec (Vector.fromList (List.map (fn p => ratPolyToGen ("x", p)) (Nf.galoisConj k)))
    end

  fun nfgaloisapply (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gaut, gx) = expect3 "nfgaloisapply" xs
      val k = unwrapNf "nfgaloisapply" gk
      val (_, autP) = genToRatPoly "nfgaloisapply" gaut
    in
      case gx of
          PG.GMat _ =>
            let
              val idl = genToIdeal "nfgaloisapply" k gx
              val (m, d) = Ideal.toMatrix idl
              val n = Nf.degree k
              val nc = IntMat.cols m
              val imgs = List.tabulate (nc, fn j =>
                let
                  val colElt = Nf.fromCoords (Vector.tabulate (n, fn i =>
                    Rational.make (IntMat.sub (m, i, j), d)))
                in
                  Nf.galoisApply (k, autP, colElt)
                end)
            in
              idealToGen (Ideal.hnf (k, imgs))
            end
        | _ =>
            nfEltToCol (Nf.galoisApply (k, autP, genToNfElt "nfgaloisapply" k gx))
    end

  fun modreverse (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (aPoly, modPoly, vname) =
        case xs of
            [PG.GPolMod (v, a, m)] => (ratPolyFromGen "modreverse" a, ratPolyFromGen "modreverse" m, v)
          | [ga, gt] =>
              let val (v, a) = genToRatPoly "modreverse" ga
              in (a, ratPolyFromGen "modreverse" gt, v) end
          | _ => argErr ("modreverse", "expected (Mod(a, T)) or (a, T)")
      val n = RatPoly.degree modPoly
      val () =
        if n <= 0 then argErr ("modreverse", "modulus polynomial must have degree >= 1")
        else ()
      val rev = Nf.modReverse (aPoly, modPoly)
      val aRed = #2 (RatPoly.divRem (aPoly, modPoly))
      fun mulByX (p : RatPoly.t) : RatPoly.t =
        #2 (RatPoly.divRem (RatPoly.mul (p, RatPoly.x), modPoly))
      fun buildCols (j, cur, acc) =
        if j >= n then Vector.fromList (List.rev acc)
        else buildCols (j + 1, mulByX cur, Vector.tabulate (n, fn i => RatPoly.coeff (cur, i)) :: acc)
      val cols = buildCols (0, aRed, [])
      val mulMat = RatMat.fromRows (Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => Vector.sub (Vector.sub (cols, j), i))))
      val revMod = RatMat.charPoly mulMat
    in
      PG.GPolMod (vname, ratPolyToGen (vname, rev), ratPolyToGen (vname, revMod))
    end

  fun polred (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, _) = parseMaxPrimeOpt "polred" xs
    in
      PG.GVec (Vector.fromList (List.map (fn p => intPolyToGen ("x", p)) (Nf.polRed gp)))
    end

  fun polredabs (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, flag) =
        case xs of
            [p] => (p, 0)
          | [p, gf] => (p, asSmallInt "polredabs" gf)
          | _ => argErr ("polredabs", "expected (T, [flag])")
      val (v, ip) = genToIntPoly "polredabs" gp
      val (redP, emb) = Nf.polRedAbs ip
    in
      if flag <> 0 then
        PG.GVec (Vector.fromList [
          intPolyToGen (v, redP),
          PG.GPolMod (v, ratPolyToGen (v, emb), intPolyToGen (v, redP))
        ])
      else intPolyToGen (v, redP)
    end

  fun polredbest (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, flag) =
        case xs of
            [p] => (p, 0)
          | [p, gf] => (p, asSmallInt "polredbest" gf)
          | _ => argErr ("polredbest", "expected (T, [flag])")
      val (v, ip) = genToIntPoly "polredbest" gp
      val (redP, emb) = Nf.polRedBest ip
    in
      if flag <> 0 then
        PG.GVec (Vector.fromList [
          intPolyToGen (v, redP),
          PG.GPolMod (v, ratPolyToGen (v, emb), intPolyToGen (v, redP))
        ])
      else intPolyToGen (v, redP)
    end

  fun polredord (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (v, ip) = genToIntPoly "polredord" (expect1 "polredord" xs)
    in
      PG.GVec (Vector.fromList (List.map (fn p => intPolyToGen (v, p)) (Nf.polRedOrd ip)))
    end

  fun poltschirnhaus (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (v, ip) = genToIntPoly "poltschirnhaus" (expect1 "poltschirnhaus" xs)
      val (res, _) = Nf.polTschirnhaus (#rng c, ip)
    in
      intPolyToGen (v, res)
    end

  (* ---- Ideals (32 functions) ---- *)

  fun idealhnf (_ : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [gk, ga] =>
          let val k = unwrapNf "idealhnf" gk
          in idealToGen (genToIdeal "idealhnf" k ga) end
      | [gk, ga, gb] =>
          let val k = unwrapNf "idealhnf" gk
          in idealToGen (Ideal.fromTwoElt (k, genToNfElt "idealhnf" k ga, genToNfElt "idealhnf" k gb)) end
      | _ => argErr ("idealhnf", "expected (nf, a, [b])")

  fun idealfromgens (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gg) = expect2 "idealfromgens" xs
      val k = unwrapNf "idealfromgens" gk
      val elts = List.map (genToNfElt "idealfromgens" k) (asVecList "idealfromgens" gg)
    in
      idealToGen (Ideal.hnf (k, elts))
    end

  fun idealtwoelt (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gidl) =
        case xs of
            [k, x] => (k, x)
          | [k, x, _] => (k, x)
          | _ => argErr ("idealtwoelt", "expected (nf, x, [a])")
      val k = unwrapNf "idealtwoelt" gk
      val (a, b) = Ideal.twoElt (k, genToIdeal "idealtwoelt" k gidl)
    in
      PG.GVec (Vector.fromList [ratToGen a, nfEltToCol b])
    end

  fun nfisideal (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx) = expect2 "nfisideal" xs
      val k = unwrapNf "nfisideal" gk
    in
      boolToGen (Ideal.isIdeal (k, genToRatMat "nfisideal" gx))
    end

  fun idealadd (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, g1, g2) = expect3 "idealadd" xs
      val k = unwrapNf "idealadd" gk
    in
      idealToGen (Ideal.add (k, genToIdeal "idealadd" k g1, genToIdeal "idealadd" k g2))
    end

  fun idealaddtoone (_ : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [gk, gvec] =>
          let
            val k = unwrapNf "idealaddtoone" gk
            val idls = List.map (genToIdeal "idealaddtoone" k) (asVecList "idealaddtoone" gvec)
          in
            PG.GVec (Vector.fromList (List.map nfEltToCol (Ideal.addToOne (k, idls))))
          end
      | [gk, g1, g2] =>
          let
            val k = unwrapNf "idealaddtoone" gk
            val idls = [genToIdeal "idealaddtoone" k g1, genToIdeal "idealaddtoone" k g2]
          in
            PG.GVec (Vector.fromList (List.map nfEltToCol (Ideal.addToOne (k, idls))))
          end
      | _ => argErr ("idealaddtoone", "expected (nf, list) or (nf, x, y)")

  fun idealmul (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, g1, g2, flag) =
        case xs of
            [k, a, b] => (k, a, b, zeroI)
          | [k, a, b, gf] => (k, a, b, asInt "idealmul" gf)
          | _ => argErr ("idealmul", "expected (nf, x, y, [flag])")
      val k = unwrapNf "idealmul" gk
      val prod = Ideal.mul (k, genToIdeal "idealmul" k g1, genToIdeal "idealmul" k g2)
    in
      if flag <> zeroI then idealToGen (#1 (Ideal.red (k, prod, NONE)))
      else idealToGen prod
    end

  fun idealdiv (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, g1, g2) =
        case xs of
            [k, a, b] => (k, a, b)
          | [k, a, b, _] => (k, a, b)
          | _ => argErr ("idealdiv", "expected (nf, x, y, [flag])")
      val k = unwrapNf "idealdiv" gk
    in
      idealToGen (Ideal.divI (k, genToIdeal "idealdiv" k g1, genToIdeal "idealdiv" k g2))
    end

  fun idealinv (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, g1) = expect2 "idealinv" xs
      val k = unwrapNf "idealinv" gk
    in
      idealToGen (Ideal.inv (k, genToIdeal "idealinv" k g1))
    end

  fun idealpow (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, g1, gn, flag) =
        case xs of
            [k, a, n] => (k, a, n, zeroI)
          | [k, a, n, gf] => (k, a, n, asInt "idealpow" gf)
          | _ => argErr ("idealpow", "expected (nf, x, n, [flag])")
      val k = unwrapNf "idealpow" gk
      val res = Ideal.pow (k, genToIdeal "idealpow" k g1, asInt "idealpow" gn)
    in
      if flag <> zeroI then idealToGen (#1 (Ideal.red (k, res, NONE)))
      else idealToGen res
    end

  fun idealintersect (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, g1, g2) = expect3 "idealintersect" xs
      val k = unwrapNf "idealintersect" gk
    in
      idealToGen (Ideal.intersect (k, genToIdeal "idealintersect" k g1, genToIdeal "idealintersect" k g2))
    end

  fun idealnorm (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, g1) = expect2 "idealnorm" xs
      val k = unwrapNf "idealnorm" gk
    in
      ratToGen (Ideal.norm (k, genToIdeal "idealnorm" k g1))
    end

  fun idealnumden (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, g1) = expect2 "idealnumden" xs
      val k = unwrapNf "idealnumden" gk
      val (num, den) = Ideal.numDen (k, genToIdeal "idealnumden" k g1)
    in
      PG.GVec (Vector.fromList [idealToGen num, idealToGen den])
    end

  fun idealdown (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, g1) =
        case xs of
            [k, x] => (k, x)
          | [k, x, _] => (k, x)
          | _ => argErr ("idealdown", "expected (nf, x, [flag])")
      val k = unwrapNf "idealdown" gk
    in
      ratToGen (Ideal.down (k, genToIdeal "idealdown" k g1))
    end

  fun idealprimedec (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp, fOpt) =
        case xs of
            [k, p] => (k, p, NONE)
          | [k, p, gf] => (k, p, SOME (asSmallInt "idealprimedec" gf))
          | _ => argErr ("idealprimedec", "expected (nf, p, [f])")
      val k = unwrapNf "idealprimedec" gk
      val prs = Ideal.primeDec (k, asInt "idealprimedec" gp, fOpt)
    in
      PG.GVec (Vector.fromList (List.map pridToGen prs))
    end

  fun idealfactor (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx) =
        case xs of
            [k, x] => (k, x)
          | [k, x, _] => (k, x)
          | _ => argErr ("idealfactor", "expected (nf, x, [lim])")
      val k = unwrapNf "idealfactor" gk
      val fac = Ideal.factor (k, genToIdeal "idealfactor" k gx)
    in
      PG.GMat (Vector.fromList (List.map (fn (pr, e) =>
        Vector.fromList [pridToGen pr, PG.GInt (IntInf.fromInt e)]) fac))
    end

  fun idealfactorback (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gf, geOpt) =
        case xs of
            [k, f] => (k, f, NONE)
          | [k, f, e] => (k, f, SOME e)
          | [k, f, e, _] => (k, f, SOME e)
          | _ => argErr ("idealfactorback", "expected (nf, L, [e], [flag])")
      val k = unwrapNf "idealfactorback" gk
      val pairs =
        case (gf, geOpt) of
            (PG.GMat m, NONE) =>
              Vector.foldr (fn (row, acc) =>
                if Vector.length row <> 2 then argErr ("idealfactorback", "expected 2-col factorization matrix")
                else (genToIdeal "idealfactorback" k (Vector.sub (row, 0)),
                      asSmallInt "idealfactorback" (Vector.sub (row, 1))) :: acc) [] m
          | (_, NONE) =>
              List.map (fn x => (genToIdeal "idealfactorback" k x, 1)) (asVecList "idealfactorback" gf)
          | (_, SOME ge) =>
              let
                val is = List.map (genToIdeal "idealfactorback" k) (asVecList "idealfactorback" gf)
                val es = List.map (asSmallInt "idealfactorback") (asVecList "idealfactorback" ge)
              in
                ListPair.zipEq (is, es)
                handle UnequalLengths => argErr ("idealfactorback", "length mismatch")
              end
    in
      idealToGen (Ideal.factorBack (k, pairs))
    end

  fun idealval (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gpr) = expect3 "idealval" xs
      val k = unwrapNf "idealval" gk
    in
      PG.GInt (IntInf.fromInt (Ideal.valAt (k, genToIdeal "idealval" k gx, genToPrid "idealval" k gpr)))
    end

  fun idealismaximal (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx) = expect2 "idealismaximal" xs
      val k = unwrapNf "idealismaximal" gk
    in
      case Ideal.isMaximal (k, genToIdeal "idealismaximal" k gx) of
          SOME pr => pridToGen pr
        | NONE => PG.GInt zeroI
    end

  fun idealispower (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gn) =
        case xs of
            [k, x, n] => (k, x, n)
          | [k, x, n, _] => (k, x, n)
          | _ => argErr ("idealispower", "expected (nf, x, n)")
      val k = unwrapNf "idealispower" gk
    in
      boolToGen (Option.isSome (Ideal.isPower (k, genToIdeal "idealispower" k gx, asSmallInt "idealispower" gn)))
    end

  fun idealcoprime (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gy) = expect3 "idealcoprime" xs
      val k = unwrapNf "idealcoprime" gk
    in
      nfEltToCol (Ideal.coprime (k, genToIdeal "idealcoprime" k gx, genToIdeal "idealcoprime" k gy))
    end

  fun idealchinese (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gyOpt) =
        case xs of
            [k, x] => (k, x, NONE)
          | [k, x, y] => (k, x, SOME y)
          | _ => argErr ("idealchinese", "expected (nf, x, [y])")
      val k = unwrapNf "idealchinese" gk
      fun parseEntry (g : PG.gen, rhsOpt : PG.gen option) : Nf.prime_ideal * int * Nf.elt =
        let
          val v = asVec "idealchinese" g
        in
          if Vector.length v = 3 andalso not (Option.isSome rhsOpt) then
            (genToPrid "idealchinese" k (Vector.sub (v, 0)),
             asSmallInt "idealchinese" (Vector.sub (v, 1)),
             genToNfElt "idealchinese" k (Vector.sub (v, 2)))
          else if Vector.length v = 2 andalso Option.isSome rhsOpt then
            (genToPrid "idealchinese" k (Vector.sub (v, 0)),
             asSmallInt "idealchinese" (Vector.sub (v, 1)),
             genToNfElt "idealchinese" k (Option.valOf rhsOpt))
          else if isPridGen g andalso Option.isSome rhsOpt then
            (genToPrid "idealchinese" k g, 1, genToNfElt "idealchinese" k (Option.valOf rhsOpt))
          else argErr ("idealchinese", "invalid idealchinese congruence entry")
        end
      val (congs, archOpt) =
        case gyOpt of
            NONE => (List.map (fn g => parseEntry (g, NONE)) (asVecList "idealchinese" gx), NONE)
          | SOME gy =>
              let
                val ys = asVecList "idealchinese" gy
                val (xItems, archO) =
                  case gx of
                      PG.GMat m =>
                        (Vector.foldr (fn (row, acc) =>
                           (PG.GVec row) :: acc) [] m, NONE)
                    | PG.GVec v =>
                        if Vector.length v = 2 then
                          (case (Vector.sub (v, 0), Vector.sub (v, 1)) of
                               (PG.GMat m, PG.GVec av) =>
                                 (Vector.foldr (fn (row, acc) => (PG.GVec row) :: acc) [] m,
                                  SOME (Vector.map (asSmallInt "idealchinese") av))
                             | (PG.GVec lv, PG.GVec av) =>
                                 if Vector.length lv > 0 andalso not (isPridGen (Vector.sub (v, 0))) then
                                   (Vector.foldr op :: [] lv,
                                    SOME (Vector.map (asSmallInt "idealchinese") av))
                                 else (Vector.foldr op :: [] v, NONE)
                             | _ => (Vector.foldr op :: [] v, NONE))
                        else (Vector.foldr op :: [] v, NONE)
                    | _ => (asVecList "idealchinese" gx, NONE)
                val pairs = ListPair.zipEq (xItems, ys)
                  handle UnequalLengths => argErr ("idealchinese", "congruence length mismatch")
              in
                (List.map (fn (a, b) => parseEntry (a, SOME b)) pairs, archO)
              end
    in
      nfEltToCol (Ideal.chinese (k, congs, archOpt))
    end

  fun idealappr (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx) =
        case xs of
            [k, x] => (k, x)
          | [k, x, _] => (k, x)
          | _ => argErr ("idealappr", "expected (nf, x, [flag])")
      val k = unwrapNf "idealappr" gk
    in
      nfEltToCol (Ideal.appr (k, genToIdeal "idealappr" k gx))
    end

  fun idealmin (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, wOpt) =
        case xs of
            [k, x] => (k, x, NONE)
          | [k, x, gw] => (k, x, SOME (Vector.map (fn z => PG.toRealBall (c, z)) (asVec "idealmin" gw)))
          | _ => argErr ("idealmin", "expected (nf, x, [vdir])")
      val k = unwrapNf "idealmin" gk
    in
      nfEltToCol (Ideal.min (k, genToIdeal "idealmin" k gx, wOpt))
    end

  fun idealred (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, wOpt) =
        case xs of
            [k, x] => (k, x, NONE)
          | [k, x, gw] =>
              (k, x, if isEmptyOrZeroOpt gw then NONE
                     else SOME (Vector.map (fn z => PG.toRealBall (c, z)) (asVec "idealred" gw)))
          | _ => argErr ("idealred", "expected (nf, x, [vdir])")
      val k = unwrapNf "idealred" gk
    in
      case gx of
          PG.GVec v =>
            if Vector.length v = 2 andalso not (isPridGen gx) then
              let
                val idl = genToIdeal "idealred" k (Vector.sub (v, 0))
                val alpha = genToNfElt "idealred" k (Vector.sub (v, 1))
                val (redIdl, fac) = Ideal.red (k, idl, wOpt)
                (* GP contract: J_red = J / (beta / alpha) = (alpha / beta) * J,
                   while Ideal.red returns redIdl = fac * J, so beta = alpha / fac. *)
              in
                PG.GVec (Vector.fromList [idealToGen redIdl, nfEltToCol (Nf.eltDiv (k, alpha, fac))])
              end
            else
              let val (redIdl, _) = Ideal.red (k, genToIdeal "idealred" k gx, wOpt)
              in idealToGen redIdl end
        | _ =>
            let val (redIdl, _) = Ideal.red (k, genToIdeal "idealred" k gx, wOpt)
            in idealToGen redIdl end
    end

  fun idealredmodpower (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gn) =
        case xs of
            [k, x, n] => (k, x, n)
          | [k, x, n, _] => (k, x, n)
          | _ => argErr ("idealredmodpower", "expected (nf, x, n, [B])")
      val k = unwrapNf "idealredmodpower" gk
    in
      nfEltToCol (Ideal.redModPower (k, genToIdeal "idealredmodpower" k gx, asSmallInt "idealredmodpower" gn))
    end

  fun idealstar (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gmod, flag) =
        case xs of
            [k, m] => (k, m, oneI)
          | [k, m, gf] => (k, m, asInt "idealstar" gf)
          | _ => argErr ("idealstar", "expected (nf, mod, [flag])")
      val k = unwrapNf "idealstar" gk
      val modl = genToModulus "idealstar" k gmod
      val bid = Ideal.star (k, modl)
    in
      if flag = zeroI then
        abGroupToGen (Ideal.bidGroup bid, List.map nfEltToCol (Ideal.bidGens bid))
      else
        wrapBid (k, modl, bid)
    end

  fun ideallog (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gx, gbid) = expect3 "ideallog" xs
      val k = unwrapNf "ideallog" gk
      val (_, _, bid) = unwrapBid "ideallog" gbid
    in
      PG.GCol (Vector.fromList (List.map PG.GInt (List.rev (Ideal.log (k, genToNfElt "ideallog" k gx, bid)))))
    end

  fun idealprincipalunits (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gpr, ge) = expect3 "idealprincipalunits" xs
      val k = unwrapNf "idealprincipalunits" gk
      val pr = genToPrid "idealprincipalunits" k gpr
      val (grp, gens) = Ideal.principalUnits (k, pr, asSmallInt "idealprincipalunits" ge)
    in
      abGroupToGen (grp, List.map nfEltToCol gens)
    end

  fun galAutosFromGen (oper : string) (k : Nf.t) (ggal : PG.gen) : RatPoly.t list =
    case unwrapOpt ggal of
        SOME (HGalois (g, _)) =>
          List.map (fn p => Galois.permToPol (g, p)) (Galois.group g)
      | _ => List.map (ratPolyFromGen oper) (asVecList oper ggal)

  fun idealfrobenius (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, ggal, gpr) = expect3 "idealfrobenius" xs
      val k = unwrapNf "idealfrobenius" gk
      val autos = galAutosFromGen "idealfrobenius" k ggal
      val pr = genToPrid "idealfrobenius" k gpr
    in
      permToGen (Ideal.frobenius (k, autos, pr))
    end

  fun idealramgroups (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, ggal, gpr) = expect3 "idealramgroups" xs
      val k = unwrapNf "idealramgroups" gk
      val autos = galAutosFromGen "idealramgroups" k ggal
      val pr = genToPrid "idealramgroups" k gpr
      val grps = Ideal.ramGroups (k, autos, pr)
    in
      PG.GVec (Vector.fromList (List.map (fn sub =>
        PG.GVec (Vector.fromList (List.map permToGen sub))) grps))
    end

  fun ideallist (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gb, flag) =
        case xs of
            [k, b] => (k, b, IntInf.fromInt 4)
          | [k, b, gf] => (k, b, asInt "ideallist" gf)
          | _ => argErr ("ideallist", "expected (nf, bound, [flag])")
      val k = unwrapNf "ideallist" gk
      val bound = asSmallInt "ideallist" gb
      val () =
        if bound < 0 then argErr ("ideallist", "bound must be >= 0")
        else if bound > #maxIters (#budget c) then
          MathError.raiseError (MathError.Budget, "Pari.ideallist", "bound exceeds iteration budget")
        else ()
      val vec = Ideal.list (k, bound)
      val idealsOnly = IntInf.andb (flag, IntInf.fromInt 4) <> zeroI
    in
      if idealsOnly then
        PG.GVec (Vector.map (fn idls =>
          PG.GVec (Vector.fromList (List.map idealToGen idls))) vec)
      else
        let
          val (r1, _) = Nf.sign k
          val emptyArch = Vector.tabulate (r1, fn _ => false)
        in
          PG.GVec (Vector.map (fn idls =>
            PG.GVec (Vector.fromList (List.map (fn idl =>
              wrapBid (k, (idl, emptyArch), Ideal.star (k, (idl, emptyArch)))) idls))) vec)
        end
    end

  fun ideallistarch (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, glist, garchOpt) =
        case xs of
            [k, l] => (k, l, NONE)
          | [k, l, a] => (k, l, SOME a)
          | [k, l, a, _] => (k, l, SOME a)
          | _ => argErr ("ideallistarch", "expected (nf, list, [ar], [flag])")
      val k = unwrapNf "ideallistarch" gk
      val (r1, _) = Nf.sign k
      val idlVec = Vector.map (fn g => List.map (genToIdeal "ideallistarch" k) (asVecList "ideallistarch" g))
                              (asVec "ideallistarch" glist)
      val arch =
        case garchOpt of
            NONE => Vector.tabulate (r1, fn _ => false)
          | SOME ga =>
              let val av = asVec "ideallistarch" ga
              in Vector.tabulate (r1, fn i => if i < Vector.length av then asInt "ideallistarch" (Vector.sub (av, i)) <> zeroI else false) end
      val res = Ideal.listArch (k, idlVec, arch)
    in
      PG.GVec (Vector.map (fn pairs =>
        PG.GVec (Vector.fromList (List.map (fn (idl, bid) =>
          wrapBid (k, (idl, arch), bid)) pairs))) res)
    end

  (* ---- Buchmann class/unit groups (`bnf*`) & `dirzetak` ---- *)

  fun bnfinit (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, techOpt) =
        case xs of
            [p] => (p, NONE)
          | [p, _] => (p, NONE)
          | [p, _, gt] =>
              if isEmptyOrZeroOpt gt then (p, NONE)
              else
                let val tv = asVec "bnfinit" gt
                in
                  if Vector.length tv >= 2 then
                    let
                      val c1 = RealBall.toReal (PG.toRealBall (c, Vector.sub (tv, 0)))
                      val c2 = RealBall.toReal (PG.toRealBall (c, Vector.sub (tv, 1)))
                      val () =
                        if not (Real.isFinite c1) orelse not (Real.isFinite c2)
                           orelse c1 <= 0.0 orelse c2 <= 0.0 then
                          argErr ("bnfinit", "tech parameters [c1, c2] must be finite and positive")
                        else ()
                    in
                      (p, SOME {c1 = c1, c2 = c2})
                    end
                  else argErr ("bnfinit", "tech parameter must be [c1, c2, ...]")
                end
          | _ => argErr ("bnfinit", "expected (P, [flag], [tech])")
      val (vname, poly) = genToIntPoly "bnfinit" gp
    in
      wrapBnfVar (vname, Bnf.init {poly = poly, prec = #bitPrec c, tech = techOpt})
    end

  fun bnfcertify (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val gb = case xs of [b] => b | [b, _] => b | _ => argErr ("bnfcertify", "expected (bnf, [flag])")
      val _ = Bnf.certify (unwrapBnf "bnfcertify" gb)
    in
      PG.GInt oneI
    end

  fun bnfisprincipal (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, gx, flag) =
        case xs of
            [b, x] => (b, x, oneI)
          | [b, x, gf] => (b, x, asInt "bnfisprincipal" gf)
          | _ => argErr ("bnfisprincipal", "expected (bnf, x, [flag])")
      val b = unwrapBnf "bnfisprincipal" gb
      val k = Bnf.nf b
      val idl = genToIdeal "bnfisprincipal" k gx
      val {classCoords, generator} = Bnf.isPrincipal (b, idl)
      val coordsCol = PG.GCol (Vector.fromList (List.map PG.GInt (List.rev classCoords)))
    in
      if IntInf.andb (flag, oneI) = zeroI then coordsCol
      else
        let
          val genElt =
            case generator of
                SOME a => a
              | NONE =>
                  let
                    val gens = #gens (Bnf.classGroup b)
                    val idl0 = ListPair.foldl (fn (gi, ei, acc) =>
                      Ideal.mul (k, acc, Ideal.pow (k, gi, IntInf.~ ei))) idl (gens, classCoords)
                  in
                    case #generator (Bnf.isPrincipal (b, idl0)) of
                        SOME a => a
                      | NONE => Nf.zero k
                  end
        in
          PG.GVec (Vector.fromList [coordsCol, nfEltToCol genElt])
        end
    end

  fun bnfsunit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, gs) = expect2 "bnfsunit" xs
      val b = unwrapBnf "bnfsunit" gb
      val k = Bnf.nf b
      val prs = List.map (genToPrid "bnfsunit" k) (asVecList "bnfsunit" gs)
      val su = Bnf.sUnits (b, prs)
    in
      wrapVec ([PG.GVec (Vector.fromList (List.map pridToGen prs))], HSUnit (b, prs, su))
    end

  fun bnfunits (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [gb] =>
          let
            val b = unwrapBnf "bnfunits" gb
            val (_, zeta) = Bnf.torsionUnit b
            val fus = Bnf.fundUnits b
          in
            PG.GVec (Vector.fromList (List.map nfEltToCol (fus @ [zeta])))
          end
      | [gb, gs] => bnfsunit c [gb, gs]
      | _ => argErr ("bnfunits", "expected (bnf, [S])")

  fun bnfisunit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, gx) = expect2 "bnfisunit" xs
      val b = unwrapBnf "bnfisunit" gb
      val elt = genToNfElt "bnfisunit" (Bnf.nf b) gx
    in
      case Bnf.isUnit (b, elt) of
          SOME cs => PG.GCol (Vector.fromList (List.map PG.GInt cs))
        | NONE => PG.GCol (Vector.fromList [])
    end

  fun bnfissunit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, gsu, gx) = expect3 "bnfissunit" xs
      val b = unwrapBnf "bnfissunit" gb
      val su =
        case unwrapOpt gsu of
            SOME (HSUnit (_, _, s)) => s
          | _ => argErr ("bnfissunit", "expected S-unit structure from bnfsunit")
      val elt = genToNfElt "bnfissunit" (Bnf.nf b) gx
    in
      case Bnf.isSUnit (b, su, elt) of
          SOME cs => PG.GCol (Vector.fromList (List.map PG.GInt cs))
        | NONE => PG.GCol (Vector.fromList [])
    end

  fun bnfsignunit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val b = unwrapBnf "bnfsignunit" (expect1 "bnfsignunit" xs)
      val m = Bnf.signUnit b
    in
      PG.GMat (Vector.map (Vector.map (PG.GInt o IntInf.fromInt)) m)
    end

  fun bnfnarrow (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val b = unwrapBnf "bnfnarrow" (expect1 "bnfnarrow" xs)
      val {group = grp, gens} = Bnf.narrow b
    in
      abGroupToGen (grp, List.map idealToGen gens)
    end

  fun bnfisnorm (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, gx, flag) =
        case xs of
            [b, x] => (b, x, true)
          | [b, x, gf] => (b, x, asInt "bnfisnorm" gf <> zeroI)
          | _ => argErr ("bnfisnorm", "expected (bnf, x, [flag])")
      val b = unwrapBnf "bnfisnorm" gb
      val {solution, obstruction} = Bnf.isNorm (b, asRat "bnfisnorm" gx, flag)
    in
      PG.GVec (Vector.fromList [nfEltToPolMod (Bnf.nf b, solution), PG.GInt obstruction])
    end

  fun bnfisintnorm (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, gx) = expect2 "bnfisintnorm" xs
      val b = unwrapBnf "bnfisintnorm" gb
      val sols = Bnf.isIntNorm (b, asInt "bnfisintnorm" gx)
    in
      PG.GVec (Vector.fromList (List.map (fn s => nfEltToPolMod (Bnf.nf b, s)) sols))
    end

  fun bnfdecodemodule (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gm) = expect2 "bnfdecodemodule" xs
      val k = unwrapNf "bnfdecodemodule" gk
    in
      modulusToGen (Bnf.decodeModule (k, asInt "bnfdecodemodule" gm))
    end

  fun bnflog (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, gl) = expect2 "bnflog" xs
      val grp = Bnf.logClassGroup (unwrapBnf "bnflog" gb, asInt "bnflog" gl)
    in
      PG.GVec (Vector.fromList (List.map PG.GInt (List.rev (AbelianGroup.invariants grp))))
    end

  fun bnflogdegree (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gpr, gl) = expect3 "bnflogdegree" xs
      val k = unwrapNf "bnflogdegree" gk
      val pr = genToPrid "bnflogdegree" k gpr
    in
      PG.GInt (IntInf.fromInt (Bnf.logDegree (k, pr, asInt "bnflogdegree" gl)))
    end

  fun bnflogef (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gpr, gl) = expect3 "bnflogef" xs
      val k = unwrapNf "bnflogef" gk
      val pr = genToPrid "bnflogef" k gpr
      val (e, f) = Bnf.logEf (k, pr, asInt "bnflogef" gl)
    in
      PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt e), PG.GInt (IntInf.fromInt f)])
    end

  fun dirzetak (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gb) = expect2 "dirzetak" xs
      val k = unwrapNf "dirzetak" gk
      val v = Bnf.dirZetaK (k, asSmallInt "dirzetak" gb)
    in
      PG.GVec (Vector.map PG.GInt v)
    end

  (* ---- Thue solver (`thueinit`, `thue`) ---- *)

  fun thueinit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, uncond) =
        case xs of
            [p] => (p, false)
          | [p, gf] => (p, asInt "thueinit" gf <> zeroI)
          | [p, gf, _] => (p, asInt "thueinit" gf <> zeroI)
          | _ => argErr ("thueinit", "expected (P, [flag], [poly])")
      val (_, ip) = genToIntPoly "thueinit" gp
      val th = Thue.init {poly = ip, unconditional = uncond}
    in
      wrapVec ([intPolyToGen ("x", ip)], HThue (th, ip))
    end

  fun thue (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gth, ga, gsolOpt) =
        case xs of
            [t, a] => (t, a, NONE)
          | [t, a, s] => (t, a, if isEmptyOrZeroOpt s then NONE else SOME (genToFactor "thue" s))
          | _ => argErr ("thue", "expected (tnf, a, [sol])")
      val t =
        case unwrapOpt gth of
            SOME (HThue (th, _)) => th
          | _ =>
              let val (_, ip) = genToIntPoly "thue" gth
              in Thue.init {poly = ip, unconditional = false} end
      val sols = Thue.solve (t, asInt "thue" ga, gsolOpt)
    in
      PG.GVec (Vector.fromList (List.map (fn (x, y) =>
        PG.GVec (Vector.fromList [PG.GInt x, PG.GInt y])) sols))
    end

  (* ---- Quadratic fields (10 functions) ---- *)

  fun quaddisc (_ : PG.ctx) (xs : args) : PG.gen =
    PG.GInt (QuadField.disc (asRat "quaddisc" (expect1 "quaddisc" xs)))

  fun quadpoly (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gd, vname) =
        case xs of
            [d] => (d, "x")
          | [d, gv] => (d, optVarName "x" gv)
          | _ => argErr ("quadpoly", "expected (D, [v])")
    in
      intPolyToGen (vname, QuadField.poly (asInt "quadpoly" gd))
    end

  fun quadgen (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gd, vname) =
        case xs of
            [d] => (d, "w")
          | [d, gv] => (d, optVarName "w" gv)
          | _ => argErr ("quadgen", "expected (D, [v])")
      val d = asInt "quadgen" gd
      val _ = QuadField.gen d
    in
      PG.GQuad (intPolyToGen (vname, QuadField.poly d), PG.GInt zeroI, PG.GInt oneI)
    end

  fun quadUnitCoords (c : PG.ctx, d : IntInf.int) : IntInf.int * IntInf.int =
    let
      val _ = QuadField.unit d
      val maxIters = #maxIters (#budget c)
      val sD = #1 (MathBits.sqrtInt d)
      val b0 = IntInf.andb (d, oneI)
      fun loop (iter, pk, qk, pPrev, qPrev, pCur, qCur) =
        if iter >= maxIters then
          MathError.raiseError (MathError.Budget, "Pari.quadunit", "continued fraction exceeded iteration budget")
        else
          let
            val ak = IntInf.quot (IntInf.+ (pk, sD), qk)
            val pNext = IntInf.- (IntInf.* (ak, qk), pk)
            val qNext = IntInf.quot (IntInf.- (d, IntInf.* (pNext, pNext)), qk)
            val pConv = IntInf.+ (IntInf.* (ak, pCur), pPrev)
            val qConv = IntInf.+ (IntInf.* (ak, qCur), qPrev)
          in
            if qNext = twoI then (IntInf.- (pConv, IntInf.* (qConv, b0)), qConv)
            else loop (iter + 1, pNext, qNext, pCur, qCur, pConv, qConv)
          end
    in
      loop (0, b0, twoI, zeroI, oneI, oneI, zeroI)
    end

  fun quadunit (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gd, vname) =
        case xs of
            [d] => (d, "w")
          | [d, gv] => (d, optVarName "w" gv)
          | _ => argErr ("quadunit", "expected (D, [v])")
      val d = asInt "quadunit" gd
      val (a, b) = quadUnitCoords (c, d)
    in
      PG.GQuad (intPolyToGen (vname, QuadField.poly d), PG.GInt a, PG.GInt b)
    end

  fun quadunitindex (_ : PG.ctx) (xs : args) : PG.gen =
    PG.GInt (QuadField.unitIndex (asInt "quadunitindex" (expect1 "quadunitindex" xs)))

  fun quadunitnorm (_ : PG.ctx) (xs : args) : PG.gen =
    PG.GInt (IntInf.fromInt (QuadField.unitNorm (asInt "quadunitnorm" (expect1 "quadunitnorm" xs))))

  fun quadregulator (c : PG.ctx) (xs : args) : PG.gen =
    PG.GReal (QuadField.regulator (#bitPrec c) (asInt "quadregulator" (expect1 "quadregulator" xs)))

  fun quadclassunit (c : PG.ctx) (xs : args) : PG.gen =
    let
      val gd =
        case xs of
            [d] => d
          | [d, _] => d
          | [d, _, _] => d
          | _ => argErr ("quadclassunit", "expected (D, [flag], [tech])")
      val cu = QuadField.classUnit (#bitPrec c) (asInt "quadclassunit" gd)
      val grp = #group cu
    in
      wrapVec ([
        PG.GInt (AbelianGroup.order grp),
        PG.GVec (Vector.fromList (List.map PG.GInt (List.rev (AbelianGroup.invariants grp)))),
        PG.GVec (Vector.fromList (List.map PG.GQfb (List.rev (#gens cu)))),
        PG.GReal (#regulator cu)
      ], HQuadClassUnit cu)
    end

  fun quadhilbert (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val gd = case xs of [d] => d | [d, _] => d | _ => argErr ("quadhilbert", "expected (D, [flag])")
    in
      intPolyToGen ("x", QuadField.hilbert (asInt "quadhilbert" gd))
    end

  fun quadray (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gd, gf) =
        case xs of
            [d, f] => (d, f)
          | [d, f, _] => (d, f)
          | _ => argErr ("quadray", "expected (D, f, [flag])")
    in
      intPolyToGen ("x", QuadField.ray (asInt "quadray" gd, asInt "quadray" gf))
    end

  (* ---- Number fields Galois: BNR, Galois, GChar, NfTables (55 functions) ---- *)

  fun bnrComputeGens (r : Bnr.t) : Ideal.t list =
    let
      val b = Bnr.bnf r
      val k = Bnf.nf b
      val (fIdl, _) = Bnr.modulus r
      val grp = Bnr.group r
      val cyc = AbelianGroup.invariants grp
      val m = List.length cyc
    in
      if m = 0 then []
      else
        let
          val cycVec = Vector.fromList cyc
          val fNorm = Rational.num (Ideal.norm (k, fIdl))
          val slots : Ideal.t option array = Array.array (m, NONE)
          val filledRef = ref 0
          val seen : (Ideal.t * IntInf.int list) list ref = ref []
          fun singleNzIdx (cs : IntInf.int list) : (int * IntInf.int) option =
            let
              fun loop [] _ found = found
                | loop (c :: rest) i found =
                    if c = zeroI then loop rest (i + 1) found
                    else if not (Option.isSome found) then loop rest (i + 1) (SOME (i, c))
                    else NONE
            in
              loop cs 0 NONE
            end
          fun tryFill (idl : Ideal.t, coords : IntInf.int list) : unit =
            case singleNzIdx coords of
                SOME (idx, c) =>
                  if not (Option.isSome (Array.sub (slots, idx))) then
                    let
                      val di = Vector.sub (cycVec, idx)
                      val {g, u, ...} = FactorInt.gcdExt (c, di)
                    in
                      if g = oneI then
                        let
                          val invC = IntInf.mod (u, di)
                          val genIdl = if invC = oneI then idl else Ideal.pow (k, idl, invC)
                        in
                          Array.update (slots, idx, SOME genIdl);
                          filledRef := !filledRef + 1
                        end
                      else ()
                    end
                  else ()
              | NONE => ()
          fun checkIdeal idl =
            let
              val {coords, ...} = Bnr.isPrincipal (r, idl)
              val allZero = List.all (fn c => c = zeroI) coords
            in
              if not allZero then
                (seen := (idl, coords) :: !seen;
                 tryFill (idl, coords))
              else ()
            end
          fun scanPrimes pInt =
            if !filledRef = m orelse pInt > 800 then ()
            else
              let
                val p = IntInf.fromInt pInt
                val () =
                  if Prime.isPrime p andalso fNorm mod p <> zeroI then
                    List.app (fn pr =>
                      if !filledRef < m then checkIdeal (Ideal.fromPrime (k, pr)) else ())
                      (Ideal.primeDec (k, p, NONE))
                  else ()
              in
                scanPrimes (pInt + 1)
              end
          val () = scanPrimes 2
          val () =
            if !filledRef < m then
              let
                val pool = !seen
                fun addCoords (c1, c2) =
                  let
                    fun loop [] [] _ acc = List.rev acc
                      | loop (a :: ra) (b :: rb) i acc =
                          loop ra rb (i + 1) (IntInf.mod (a + b, Vector.sub (cycVec, i)) :: acc)
                      | loop _ _ _ acc = List.rev acc
                  in
                    loop c1 c2 0 []
                  end
                fun tryPairs [] = ()
                  | tryPairs ((i1, c1) :: rest) =
                      if !filledRef = m then ()
                      else
                        (List.app (fn (i2, c2) =>
                           if !filledRef < m then
                             let
                               val cs = addCoords (c1, c2)
                             in
                               case singleNzIdx cs of
                                   SOME (idx, _) =>
                                     if not (Option.isSome (Array.sub (slots, idx))) then
                                       tryFill (Ideal.mul (k, i1, i2), cs)
                                     else ()
                                 | NONE => ()
                             end
                           else ()) pool;
                         tryPairs rest)
              in
                tryPairs pool
              end
            else ()
        in
          List.tabulate (m, fn i =>
            case Array.sub (slots, i) of
                SOME idl => idl
              | NONE => Ideal.hnf (k, [Nf.one k]))
        end
    end

  fun bnrinit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, gm, fl) =
        case xs of
            [b, m] => (b, m, false)
          | [b, m, gf] => (b, m, asInt "bnrinit" gf <> zeroI)
          | _ => argErr ("bnrinit", "expected (bnf, f, [flag])")
      val b = unwrapBnf "bnrinit" gb
      val k = Bnf.nf b
      val modl = genToModulus "bnrinit" k gm
      val r = Bnr.init (b, modl, fl)
      val gensOpt = if fl then SOME (bnrComputeGens r) else NONE
    in
      wrapBnrVar (nfVarOf gb, r, gensOpt)
    end

  fun optSubgroup (oper : string) (g : PG.gen) : AbelianGroup.subgroup option =
    if isEmptyOrZeroOpt g then NONE
    else SOME (genToSubgroup oper g)

  fun trivSubgroupOf (grp : AbelianGroup.t) : AbelianGroup.subgroup =
    let
      val cyc = Vector.fromList (AbelianGroup.invariants grp)
      val rk = Vector.length cyc
    in
      {index = SOME (AbelianGroup.order grp),
       hnfRows = Vector.tabulate (rk, fn i =>
         Vector.tabulate (rk, fn j => if i = j then Vector.sub (cyc, i) else zeroI))}
    end

  fun parseBnrSubFlag (oper : string) (xs : args) : string * Bnr.t * AbelianGroup.subgroup option * IntInf.int =
    case xs of
        [gr] => (nfVarOf gr, unwrapBnr oper gr, NONE, zeroI)
      | [g1, g2] =>
          (case unwrapOpt g1 of
               SOME (HBnr (r, _)) => (nfVarOf g1, r, optSubgroup oper g2, zeroI)
             | _ =>
                 let
                   val b = unwrapBnf oper g1
                   val modl = genToModulus oper (Bnf.nf b) g2
                 in
                   (nfVarOf g1, Bnr.init (b, modl, false), NONE, zeroI)
                 end)
      | [g1, g2, g3] =>
          (case unwrapOpt g1 of
               SOME (HBnr (r, _)) => (nfVarOf g1, r, optSubgroup oper g2, asInt oper g3)
             | _ =>
                 let
                   val b = unwrapBnf oper g1
                   val modl = genToModulus oper (Bnf.nf b) g2
                 in
                   (nfVarOf g1, Bnr.init (b, modl, false), optSubgroup oper g3, zeroI)
                 end)
      | [g1, g2, g3, g4] =>
          (case unwrapOpt g1 of
               SOME (HBnr (r, _)) => (nfVarOf g1, r, optSubgroup oper g2, asInt oper g4)
             | _ =>
                 let
                   val b = unwrapBnf oper g1
                   val modl = genToModulus oper (Bnf.nf b) g2
                 in
                   (nfVarOf g1, Bnr.init (b, modl, false), optSubgroup oper g3, asInt oper g4)
                 end)
      | _ => argErr (oper, "expected (bnr, [sub], [flag]) or (bnf, mod, [sub], [flag])")

  fun bnrclassno (_ : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [gr] =>
          (case unwrapOpt gr of
               SOME (HBnr (r, _)) => PG.GInt (AbelianGroup.order (Bnr.group r))
             | _ => argErr ("bnrclassno", "expected (bnr) or (bnf, f, [sub])"))
      | [gb, gm] =>
          (case unwrapOpt gb of
               SOME (HBnr (r, _)) =>
                 PG.GInt (Bnr.classNo (Bnr.bnf r, Bnr.modulus r, optSubgroup "bnrclassno" gm))
             | _ =>
                 let
                   val b = unwrapBnf "bnrclassno" gb
                   val modl = genToModulus "bnrclassno" (Bnf.nf b) gm
                 in
                   PG.GInt (Bnr.classNo (b, modl, NONE))
                 end)
      | [gb, gm, gsub] =>
          let
            val b = unwrapBnf "bnrclassno" gb
            val modl = genToModulus "bnrclassno" (Bnf.nf b) gm
          in
            PG.GInt (Bnr.classNo (b, modl, optSubgroup "bnrclassno" gsub))
          end
      | _ => argErr ("bnrclassno", "expected (bnf, f, [sub])")

  fun bnrclassnolist (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, glist) = expect2 "bnrclassnolist" xs
      val b = unwrapBnf "bnrclassnolist" gb
      val k = Bnf.nf b
      val (r1, _) = Nf.sign k
      val emptyArch = Vector.tabulate (r1, fn _ => false)
      val inVec = Vector.map (fn item =>
        List.map (fn x =>
          case unwrapOpt x of
              SOME (HBid (_, (idl, _), bid)) => (idl, bid)
            | _ =>
                let
                  val idl = genToIdeal "bnrclassnolist" k x
                  val bid = Ideal.star (k, (idl, emptyArch))
                in
                  (idl, bid)
                end) (asVecList "bnrclassnolist" item)) (asVec "bnrclassnolist" glist)
      val res = Bnr.classNoList (b, inVec)
    in
      PG.GVec (Vector.map (fn hs => PG.GVec (Vector.fromList (List.map PG.GInt hs))) res)
    end

  fun bnrisprincipal (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx, flag) =
        case xs of
            [r, x] => (r, x, 1)
          | [r, x, gf] => (r, x, asSmallInt "bnrisprincipal" gf)
          | _ => argErr ("bnrisprincipal", "expected (bnr, x, [flag])")
      val r = unwrapBnr "bnrisprincipal" gr
      val k = Bnf.nf (Bnr.bnf r)
      val idl = genToIdeal "bnrisprincipal" k gx
      val {coords, generator} = Bnr.isPrincipal (r, idl)
      val coordsCol = PG.GCol (Vector.fromList (List.map PG.GInt (List.rev coords)))
    in
      if flag = 0 then coordsCol
      else
        let
          val genCol =
            case generator of
                SOME a => nfEltToCol a
              | NONE => PG.GCol (Vector.fromList [])
        in
          PG.GVec (Vector.fromList [coordsCol, genCol])
        end
    end

  fun bnrconductor (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (vname, r, subOpt, flag) = parseBnrSubFlag "bnrconductor" xs
      val cond = Bnr.conductor (r, subOpt)
    in
      if flag = zeroI then modulusToGen cond
      else if flag = oneI orelse flag = twoI then
        let
          val b = Bnr.bnf r
          val rc = Bnr.init (b, cond, false)
          val gc = Bnr.group rc
          val cycC = Vector.fromList (AbelianGroup.invariants gc)
          val r2 = Vector.length cycC
          val subC =
            case subOpt of
                NONE => trivSubgroupOf gc
              | SOME sub =>
                  if r2 = 0 then {index = SOME oneI, hnfRows = Vector.fromList []}
                  else
                    let
                      val proj = Bnr.map (r, rc)
                      val r1 = IntMat.cols proj
                      val sRows = #hnfRows sub
                      val mRows = Vector.length sRows
                      val () =
                        if Vector.exists (fn row => Vector.length row <> r1) sRows then
                          argErr ("bnrconductor", "subgroup rank mismatch")
                        else ()
                      val imgRows = Vector.tabulate (mRows, fn j =>
                        let val row = Vector.sub (sRows, j)
                        in Vector.tabulate (r2, fn i =>
                             let
                               fun dot k acc =
                                 if k >= r1 then acc
                                 else dot (k + 1) (acc + IntMat.sub (proj, i, k) * Vector.sub (row, k))
                             in
                               dot 0 zeroI
                             end)
                        end)
                      val allRows = Vector.tabulate (mRows + r2, fn j =>
                        if j < mRows then Vector.sub (imgRows, j)
                        else
                          let val idx = j - mRows
                          in Vector.tabulate (r2, fn i => if i = idx then Vector.sub (cycC, i) else zeroI) end)
                      val h = IntMat.hnf (IntMat.fromRows allRows)
                      val hRows = Vector.tabulate (r2, fn i =>
                        Vector.tabulate (r2, fn j => IntMat.sub (h, i, j)))
                      fun prodDiag i acc =
                        if i >= r2 then acc
                        else prodDiag (i + 1) (acc * IntInf.abs (IntMat.sub (h, i, i)))
                    in
                      {index = SOME (prodDiag 0 oneI), hnfRows = hRows}
                    end
        in
          if flag = oneI then
            PG.GVec (Vector.fromList [
              modulusToGen cond,
              PG.GVec (Vector.fromList [
                PG.GInt (AbelianGroup.order gc),
                PG.GVec (Vector.fromList (List.map PG.GInt (List.rev (AbelianGroup.invariants gc))))
              ]),
              subgroupToGen subC
            ])
          else
            PG.GVec (Vector.fromList [
              modulusToGen cond,
              wrapBnrVar (vname, rc, NONE),
              subgroupToGen subC
            ])
        end
      else argErr ("bnrconductor", "flag must be 0, 1, or 2")
    end

  fun bnrconductorofchar (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gchi) = expect2 "bnrconductorofchar" xs
      val r = unwrapBnr "bnrconductorofchar" gr
      val chi = List.rev (List.map (asInt "bnrconductorofchar") (asVecList "bnrconductorofchar" gchi))
    in
      modulusToGen (Bnr.conductorOfChar (r, chi))
    end

  fun bnrisconductor (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (_, r, subOpt, _) = parseBnrSubFlag "bnrisconductor" xs
    in
      boolToGen (Bnr.isConductor (r, subOpt))
    end

  fun bnrdisc (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (_, r, subOpt, flag) = parseBnrSubFlag "bnrdisc" xs
      val checkCond = IntInf.andb (flag, twoI) <> zeroI
      val relFlag = IntInf.andb (flag, oneI) <> zeroI
    in
      if checkCond andalso not (Bnr.isConductor (r, subOpt)) then PG.GInt zeroI
      else
        let
          val {degree, r1, absDisc} = Bnr.disc (r, subOpt)
        in
          if not relFlag then
            PG.GVec (Vector.fromList [PG.GInt degree, PG.GInt (IntInf.fromInt r1), PG.GInt absDisc])
          else
            let
              val k = Bnf.nf (Bnr.bnf r)
              val relDeg = IntInf.quot (degree, IntInf.fromInt (Nf.degree k))
              val relDegInt = intInfToSmall "bnrdisc" relDeg
              val unramReal = if relDegInt > 0 then r1 div relDegInt else 0
              val subEff =
                case subOpt of
                    SOME s => s
                  | NONE => trivSubgroupOf (Bnr.group r)
              val chars = Bnr.charList (r, subEff, NONE)
              val relDisc = List.foldl (fn (chi, acc) =>
                Ideal.mul (k, acc, #1 (Bnr.conductorOfChar (r, chi)))) (Ideal.fromInt (k, oneI)) chars
            in
              PG.GVec (Vector.fromList [
                PG.GInt relDeg,
                PG.GInt (IntInf.fromInt unramReal),
                idealToGen relDisc
              ])
            end
        end
    end

  fun bnrdisclist (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, gbd, archOpt) =
        case xs of
            [b, bd] => (b, bd, NONE)
          | [b, bd, ga] =>
              if isEmptyOrZeroOpt ga then (b, bd, NONE)
              else (b, bd, SOME (Vector.map (fn x => asInt "bnrdisclist" x <> zeroI) (asVec "bnrdisclist" ga)))
          | [b, bd, ga, _] =>
              if isEmptyOrZeroOpt ga then (b, bd, NONE)
              else (b, bd, SOME (Vector.map (fn x => asInt "bnrdisclist" x <> zeroI) (asVec "bnrdisclist" ga)))
          | _ => argErr ("bnrdisclist", "expected (bnf, bound, [arch], [flag])")
      val b = unwrapBnf "bnrdisclist" gb
      val entries = Bnr.discList (b, asSmallInt "bnrdisclist" gbd, archOpt)
    in
      PG.GVec (Vector.fromList (List.map (fn e =>
        PG.GVec (Vector.fromList [
          modulusToGen (#modulus e),
          PG.GInt (#degree e),
          PG.GInt (#absDisc e)
        ])) entries))
    end

  fun bnrchar (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gsub, valsOpt) =
        case xs of
            [r, sub] => (r, sub, NONE)
          | [r, sub, gv] => (r, sub, SOME gv)
          | _ => argErr ("bnrchar", "expected (bnr, sub, [v])")
      val r = unwrapBnr "bnrchar" gr
      val k = Bnf.nf (Bnr.bnf r)
      val sub = genToSubgroup "bnrchar" gsub
      val parsedVals =
        Option.map (fn gv =>
          List.map (fn item =>
            let
              val iv = asVec "bnrchar" item
              val _ = if Vector.length iv <> 2 then argErr ("bnrchar", "expected [elt, rat] pair") else ()
            in
              (genToNfElt "bnrchar" k (Vector.sub (iv, 0)),
               asRat "bnrchar" (Vector.sub (iv, 1)))
            end) (asVecList "bnrchar" gv)) valsOpt
      val chars = Bnr.charList (r, sub, parsedVals)
    in
      PG.GVec (Vector.fromList (List.map (fn chi =>
        PG.GCol (Vector.fromList (List.map PG.GInt (List.rev chi)))) chars))
    end

  fun bnrgaloisapply (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gmat, gx) = expect3 "bnrgaloisapply" xs
      val r = unwrapBnr "bnrgaloisapply" gr
      val k = Bnf.nf (Bnr.bnf r)
      val (_, autP) = genToRatPoly "bnrgaloisapply" gmat
      val idl = genToIdeal "bnrgaloisapply" k gx
    in
      PG.GCol (Vector.fromList (List.map PG.GInt (List.rev (Bnr.galoisApply (r, autP, idl)))))
    end

  fun bnrgaloismatrix (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gmat) = expect2 "bnrgaloismatrix" xs
      val r = unwrapBnr "bnrgaloismatrix" gr
      val (_, autP) = genToRatPoly "bnrgaloismatrix" gmat
    in
      intMatToGen (intMatRevBoth (Bnr.galoisMatrix (r, autP)))
    end

  fun bnrisgalois (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gsub) = expect2 "bnrisgalois" xs
      val r = unwrapBnr "bnrisgalois" gr
    in
      boolToGen (Bnr.isGalois (r, genToSubgroup "bnrisgalois" gsub))
    end

  fun bnrmap (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (g1, g2) = expect2 "bnrmap" xs
      val r1 = unwrapBnr "bnrmap" g1
      val r2 = unwrapBnr "bnrmap" g2
    in
      intMatToGen (intMatRevBoth (Bnr.map (r1, r2)))
    end

  fun bnrcompositum (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr1, gs1, gr2, gs2) = expect4 "bnrcompositum" xs
      val r1 = unwrapBnr "bnrcompositum" gr1
      val r2 = unwrapBnr "bnrcompositum" gr2
      val (rc, subc) = Bnr.compositum (r1, genToSubgroup "bnrcompositum" gs1,
                                       r2, genToSubgroup "bnrcompositum" gs2)
    in
      PG.GVec (Vector.fromList [wrapBnr (rc, NONE), subgroupToGen subc])
    end

  fun bnrclassfield (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (r, subOpt) =
        case xs of
            [gr] => (unwrapBnr "bnrclassfield" gr, NONE)
          | [gr, gs] => (unwrapBnr "bnrclassfield" gr, optSubgroup "bnrclassfield" gs)
          | [gr, gs, _] => (unwrapBnr "bnrclassfield" gr, optSubgroup "bnrclassfield" gs)
          | _ => argErr ("bnrclassfield", "expected (bnr, [sub], [flag])")
      val k = Bnf.nf (Bnr.bnf r)
      val pols = Bnr.classField (r, subOpt)
    in
      PG.GVec (Vector.fromList (List.map (fn p => nfEltPolyToGen ("y", k, p)) pols))
    end

  fun bnrL1 (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (r, subOpt) =
        case xs of
            [gr] => (unwrapBnr "bnrL1" gr, NONE)
          | [gr, gs] => (unwrapBnr "bnrL1" gr, optSubgroup "bnrL1" gs)
          | [gr, gs, _] => (unwrapBnr "bnrL1" gr, optSubgroup "bnrL1" gs)
          | _ => argErr ("bnrL1", "expected (bnr, [sub], [flag])")
      val res = Bnr.l1 (#bitPrec c) (r, subOpt)
    in
      PG.GVec (Vector.fromList (List.map (fn (chi, v) =>
        PG.GVec (Vector.fromList [PG.GCol (Vector.fromList (List.map PG.GInt (List.rev chi))), cballToGen v])) res))
    end

  fun bnrrootnumber (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gchi) =
        case xs of
            [r, chi] => (r, chi)
          | [r, chi, _] => (r, chi)
          | _ => argErr ("bnrrootnumber", "expected (bnr, chi, [flag])")
      val r = unwrapBnr "bnrrootnumber" gr
      val chi = List.rev (List.map (asInt "bnrrootnumber") (asVecList "bnrrootnumber" gchi))
    in
      cballToGen (Bnr.rootNumber (#bitPrec c) (r, chi))
    end

  fun bnrstark (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (r, subOpt) =
        case xs of
            [gr] => (unwrapBnr "bnrstark" gr, NONE)
          | [gr, gs] => (unwrapBnr "bnrstark" gr, optSubgroup "bnrstark" gs)
          | [gr, gs, _] => (unwrapBnr "bnrstark" gr, optSubgroup "bnrstark" gs)
          | _ => argErr ("bnrstark", "expected (bnr, [sub], [flag])")
      val pols = Bnr.stark (#bitPrec c) (r, subOpt)
    in
      PG.GVec (Vector.fromList (List.map (fn p => intPolyToGen ("x", p)) pols))
    end

  fun bnrstarkunit (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (r, subOpt) =
        case xs of
            [gr] => (unwrapBnr "bnrstarkunit" gr, NONE)
          | [gr, gs] => (unwrapBnr "bnrstarkunit" gr, optSubgroup "bnrstarkunit" gs)
          | _ => argErr ("bnrstarkunit", "expected (bnr, [sub])")
      val us = Bnr.starkUnit (#bitPrec c) (r, subOpt)
    in
      PG.GVec (Vector.fromList (List.map PG.GReal us))
    end

  fun nfgrunwaldwang (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gl, gd) =
        case xs of
            [k, l, d] => (k, l, d)
          | [k, l, d, _] => (k, l, d)
          | _ => argErr ("nfgrunwaldwang", "expected (nf, L, d, [v])")
      val k = unwrapNf "nfgrunwaldwang" gk
      val exps = List.map (fn item =>
        let
          val v = asVec "nfgrunwaldwang" item
          val _ = if Vector.length v <> 2 then argErr ("nfgrunwaldwang", "expected [pr, deg] pair") else ()
        in
          (genToPrid "nfgrunwaldwang" k (Vector.sub (v, 0)),
           asSmallInt "nfgrunwaldwang" (Vector.sub (v, 1)))
        end) (asVecList "nfgrunwaldwang" gl)
      val p = Bnr.grunwaldWang {baseNf = k, localExps = exps, degree = asSmallInt "nfgrunwaldwang" gd}
    in
      nfEltPolyToGen ("y", k, p)
    end

  (* ---- Galois (21 functions) ---- *)

  fun galSubToGen (s : Galois.subgroup) : PG.gen =
    PG.GVec (Vector.fromList [
      PG.GVec (Vector.fromList (List.map permToGen (#gens s))),
      PG.GVec (Vector.fromList (List.map (PG.GInt o IntInf.fromInt) (#orders s)))
    ])

  fun genToGalSub (oper : string) (g : PG.gen) : Galois.subgroup =
    case g of
        PG.GVec v =>
          if Vector.length v = 2 then
            (case (Vector.sub (v, 0), Vector.sub (v, 1)) of
                 (PG.GVec gs, PG.GVec os) =>
                   {gens = Vector.foldr (fn (x, acc) => genToPerm oper x :: acc) [] gs,
                    orders = Vector.foldr (fn (x, acc) => asSmallInt oper x :: acc) [] os}
               | _ =>
                   let val gs = Vector.foldr (fn (x, acc) => genToPerm oper x :: acc) [] v
                   in {gens = gs, orders = List.map (intInfToSmall oper o Perm.order) gs} end)
          else
            let val gs = Vector.foldr (fn (x, acc) => genToPerm oper x :: acc) [] v
            in {gens = gs, orders = List.map (intInfToSmall oper o Perm.order) gs} end
      | PG.GVecSmall _ =>
          let val p = genToPerm oper g
          in {gens = [p], orders = [intInfToSmall oper (Perm.order p)]} end
      | _ => argErr (oper, "expected Galois subgroup [gens, orders]")

  fun galoisinit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, denOpt) =
        case xs of
            [p] => (p, NONE)
          | [p, gd] => (p, if isEmptyOrZeroOpt gd then NONE else SOME (asInt "galoisinit" gd))
          | _ => argErr ("galoisinit", "expected (pol, [den])")
      val ip =
        case unwrapOpt gp of
            SOME (HNf k) => Nf.pol k
          | SOME (HBnf b) => Nf.pol (Bnf.nf b)
          | SOME (HBnr (r, _)) => Nf.pol (Bnf.nf (Bnr.bnf r))
          | _ => #2 (genToIntPoly "galoisinit" gp)
    in
      case Galois.init (ip, denOpt) of
          NONE => PG.GInt zeroI
        | SOME gal => wrapGalois (gal, ip)
    end

  fun galoissplittinginit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, dOpt) =
        case xs of
            [p] => (p, NONE)
          | [p, gd] => (p, if isEmptyOrZeroOpt gd then NONE else SOME (asSmallInt "galoissplittinginit" gd))
          | _ => argErr ("galoissplittinginit", "expected (P, [d])")
      val (_, ip) = genToIntPoly "galoissplittinginit" gp
      val sp = Nf.splittingField (ip, dOpt)
    in
      wrapGalois (Galois.splittingInit (ip, dOpt), sp)
    end

  fun polgalois (c : PG.ctx) (xs : args) : PG.gen =
    let
      val gp = case xs of [p] => p | [p, _] => p | _ => argErr ("polgalois", "expected (T, [prec])")
      val (_, ip) = genToIntPoly "polgalois" gp
      val deg = IntPoly.degree ip
      val {order, sign, index, name} = Galois.polGalois (SOME (MathTables.galHook (#dataCfg c)), ip)
      val gpK =
        if deg <= 5 orelse deg = 7 then 1
        else if deg = 6 then (if index = 2 orelse index = 8 then 2 else 1)
        else index
    in
      PG.GVec (Vector.fromList [
        PG.GInt (IntInf.fromInt order),
        PG.GInt (IntInf.fromInt sign),
        PG.GInt (IntInf.fromInt gpK),
        PG.GStr name
      ])
    end

  fun galoisidentify (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, _) = unwrapGalois "galoisidentify" (expect1 "galoisidentify" xs)
      val (ord, idx) = Galois.identify gal
    in
      PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt ord), PG.GInt (IntInf.fromInt idx)])
    end

  fun galoisgetgroup (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (go, gi) = expect2 "galoisgetgroup" xs
      val gens = Galois.getGroup (SOME (MathTables.galHook (#dataCfg c)), asSmallInt "galoisgetgroup" go, asSmallInt "galoisgetgroup" gi)
    in
      PG.GVec (Vector.fromList (List.map permToGen gens))
    end

  fun galoisgetname (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (go, gi) = expect2 "galoisgetname" xs
    in
      PG.GStr (Galois.getName (SOME (MathTables.galHook (#dataCfg c)), asSmallInt "galoisgetname" go, asSmallInt "galoisgetname" gi))
    end

  fun galoisgetpol (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (go, gi, subOpt) =
        case xs of
            [a, b] => (a, b, NONE)
          | [a, b, s] => (a, b, SOME (asSmallInt "galoisgetpol" s))
          | _ => argErr ("galoisgetpol", "expected (a, b, [s])")
    in
      intPolyToGen ("x", Galois.getPol (SOME (MathTables.galHook (#dataCfg c)), asSmallInt "galoisgetpol" go, asSmallInt "galoisgetpol" gi, subOpt))
    end

  fun galoisorder (_ : PG.ctx) (xs : args) : PG.gen =
    let val (gal, _) = unwrapGalois "galoisorder" (expect1 "galoisorder" xs)
    in PG.GInt (IntInf.fromInt (Galois.order gal)) end

  fun abelianGaloisCyc (gal : Galois.t) : IntInf.int list =
    let
      val perms = Galois.group gal
      val n = List.length perms
    in
      if n <= 1 then []
      else
        let
          val orders = List.map Perm.order perms
          val {factors, ...} = FactorInt.factorInt (IntInf.fromInt n)
          fun exactLogP (p : IntInf.int, m : int) : int =
            let
              fun go (cur, acc) =
                if cur <= oneI then acc
                else go (IntInf.quot (cur, p), acc + 1)
            in
              go (IntInf.fromInt m, 0)
            end
          fun countDiv (bound : IntInf.int) : int =
            List.foldl (fn (ord, acc) =>
              if IntInf.rem (bound, ord) = zeroI then acc + 1 else acc) 0 orders
          fun powI (b : IntInf.int, e : int) : IntInf.int =
            let
              fun go (k, acc) = if k <= 0 then acc else go (k - 1, acc * b)
            in
              go (e, oneI)
            end
          fun forPrime ((p, e), acc) =
            let
              val logs = Array.array (e + 1, 0)
              fun fill j =
                if j > e then ()
                else
                  (Array.update (logs, j, exactLogP (p, countDiv (powI (p, j))));
                   fill (j + 1))
              val () = fill 1
              fun aOf j =
                if j < 1 orelse j > e then 0
                else Array.sub (logs, j) - Array.sub (logs, j - 1)
              fun collect (j, out) =
                if j < 1 then out
                else
                  let
                    val mult = aOf j - aOf (j + 1)
                    val pj = powI (p, j)
                    fun addM (k, o2) = if k <= 0 then o2 else addM (k - 1, pj :: o2)
                  in
                    collect (j - 1, addM (mult, out))
                  end
            in
              collect (e, acc)
            end
          val pPowers = List.foldl forPrime [] factors
        in
          List.rev (AbelianGroup.invariants (AbelianGroup.fromInvariants (0, pPowers)))
        end
    end

  fun galoisisabelian (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggal, flag) =
        case xs of
            [g] => (g, 0)
          | [g, gf] => (g, asSmallInt "galoisisabelian" gf)
          | _ => argErr ("galoisisabelian", "expected (gal, [flag])")
      val (gal, _) = unwrapGalois "galoisisabelian" ggal
    in
      if not (Galois.isAbelian gal) then PG.GInt zeroI
      else if flag = 1 then PG.GInt oneI
      else if flag = 2 then
        PG.GVec (Vector.fromList (List.map PG.GInt (abelianGaloisCyc gal)))
      else if flag = 0 then
        let val cyc = abelianGaloisCyc gal
        in
          if List.null cyc then PG.GMat (Vector.fromList [])
          else intMatToGen (IntMat.diagonal (Vector.fromList cyc))
        end
      else argErr ("galoisisabelian", "flag must be 0, 1, or 2")
    end

  fun galoisisnormal (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggal, gsub, _) =
        case xs of
            [g, s] => (g, s, 0)
          | [g, s, f] => (g, s, asSmallInt "galoisisnormal" f)
          | _ => argErr ("galoisisnormal", "expected (gal, sub, [flag])")
      val (gal, _) = unwrapGalois "galoisisnormal" ggal
    in
      boolToGen (Galois.isNormal (gal, genToGalSub "galoisisnormal" gsub))
    end

  fun galoisconjclasses (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, _) = unwrapGalois "galoisconjclasses" (expect1 "galoisconjclasses" xs)
      val ccs = Galois.conjClasses gal
    in
      PG.GVec (Vector.fromList (List.map (fn cc =>
        PG.GVec (Vector.fromList (List.map permToGen cc))) ccs))
    end

  fun galoischartable (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, _) = unwrapGalois "galoischartable" (expect1 "galoischartable" xs)
      val {conjClasses, table} = Galois.charTable (#bitPrec c) gal
      val ccGen = PG.GVec (Vector.fromList (List.map (fn cc =>
        PG.GVec (Vector.fromList (List.map permToGen cc))) conjClasses))
      val tabGen = PG.GMat (Vector.map (Vector.map cballToGen) table)
    in
      PG.GVec (Vector.fromList [ccGen, tabGen])
    end

  fun galoischarpoly (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggal, gchi, gperm) =
        case xs of
            [g, chi, perm] => (g, chi, perm)
          | [g, chi, perm, _] => (g, chi, perm)
          | _ => argErr ("galoischarpoly", "expected (gal, chi, perm, [d])")
      val (gal, _) = unwrapGalois "galoischarpoly" ggal
      val chi = Vector.map (fn z => PG.toComplexBall (c, z)) (asVec "galoischarpoly" gchi)
      val p = genToPerm "galoischarpoly" gperm
      val cp = Galois.charPoly (#bitPrec c) (gal, chi, p)
    in
      PG.GPol ("x", Vector.map cballToGen cp)
    end

  fun galoischardet (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggal, gchi) = expect2 "galoischardet" xs
      val (gal, _) = unwrapGalois "galoischardet" ggal
      val chi = Vector.map (fn z => PG.toComplexBall (c, z)) (asVec "galoischardet" gchi)
    in
      PG.GVec (Vector.map cballToGen (Galois.charDet (#bitPrec c) (gal, chi)))
    end

  fun galoissubgroups (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gal, _) = unwrapGalois "galoissubgroups" (expect1 "galoissubgroups" xs)
    in
      PG.GVec (Vector.fromList (List.map galSubToGen (Galois.subgroups gal)))
    end

  fun galoisfixedfield (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggal, gsub, flag, vname) =
        case xs of
            [g, s] => (g, s, 0, "x")
          | [g, s, gf] => (g, s, asSmallInt "galoisfixedfield" gf, "x")
          | [g, s, gf, gv] => (g, s, asSmallInt "galoisfixedfield" gf, optVarName "x" gv)
          | _ => argErr ("galoisfixedfield", "expected (gal, perm, [flag], [v])")
      val (gal, _) = unwrapGalois "galoisfixedfield" ggal
      val (pol, emb) = Galois.fixedField (gal, genToGalSub "galoisfixedfield" gsub)
    in
      if flag = 1 then intPolyToGen (vname, pol)
      else PG.GVec (Vector.fromList [intPolyToGen (vname, pol), ratPolyToGen ("x", emb)])
    end

  fun galoissubfields (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggal, flag, vname) =
        case xs of
            [g] => (g, 0, "x")
          | [g, gf] => (g, asSmallInt "galoissubfields" gf, "x")
          | [g, gf, gv] => (g, asSmallInt "galoissubfields" gf, optVarName "x" gv)
          | _ => argErr ("galoissubfields", "expected (gal, [flag], [v])")
      val (gal, _) = unwrapGalois "galoissubfields" ggal
      val sfs = Galois.subfields gal
    in
      PG.GVec (Vector.fromList (List.map (fn (pol, emb) =>
        if flag = 1 then intPolyToGen (vname, pol)
        else PG.GVec (Vector.fromList [intPolyToGen (vname, pol), ratPolyToGen ("x", emb)])) sfs))
    end

  fun galoispermtopol (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggal, gperm) = expect2 "galoispermtopol" xs
      val (gal, _) = unwrapGalois "galoispermtopol" ggal
      val p = genToPerm "galoispermtopol" gperm
    in
      ratPolyToGen ("x", Galois.permToPol (gal, p))
    end

  fun znResiduesToSubgroup (oper : string) (zn : ZnStar.group) (elems : IntInf.int list) : AbelianGroup.subgroup =
    let
      val n = ZnStar.modulus zn
      val cyc = Vector.fromList (AbelianGroup.invariants (ZnStar.abelianGroup zn))
      val rk = Vector.length cyc
      val () = List.app (fn a =>
        if FactorInt.gcd (a, n) <> oneI then
          argErr (oper, "subgroup generator must be coprime to modulus")
        else ()) elems
    in
      if rk = 0 then {index = SOME oneI, hnfRows = Vector.fromList []}
      else
        let
          val basisChars = Vector.tabulate (rk, fn i =>
            ZnStar.charFromVec (zn, List.tabulate (rk, fn j => if j = i then oneI else zeroI)))
          fun elemRow (a : IntInf.int) : IntInf.int vector =
            Vector.tabulate (rk, fn i =>
              let
                val di = Vector.sub (cyc, i)
                val r = ZnStar.charEvalRat (zn, Vector.sub (basisChars, i), a)
                val q = Rational.* (r, Rational.fromIntInf di)
              in
                IntInf.mod (Rational.num q, di)
              end)
          val genRows = List.map elemRow elems
          val relRows = List.tabulate (rk, fn i =>
            Vector.tabulate (rk, fn j => if i = j then Vector.sub (cyc, i) else zeroI))
          val h = IntMat.hnf (IntMat.fromRows (Vector.fromList (genRows @ relRows)))
          val hRows = Vector.tabulate (rk, fn i =>
            Vector.tabulate (rk, fn j => IntMat.sub (h, i, j)))
          fun prodDiag i acc =
            if i >= rk then acc
            else prodDiag (i + 1) (acc * IntInf.abs (IntMat.sub (h, i, i)))
        in
          {index = SOME (prodDiag 0 oneI), hnfRows = hRows}
        end
    end

  fun galoissubcyclo (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gn, gH, vname) =
        case xs of
            [n, h] => (n, h, "x")
          | [n, h, _] => (n, h, "x")
          | [n, h, _, gv] => (n, h, optVarName "x" gv)
          | _ => argErr ("galoissubcyclo", "expected (n, H, [fl], [v])")
      val zn =
        case gn of
            PG.GZnStar g => g
          | PG.GInt m => ZnStar.init m
          | _ => argErr ("galoissubcyclo", "expected znstar or integer conductor")
      fun parseResGen (g : PG.gen) : IntInf.int =
        case g of
            PG.GInt a => a
          | PG.GIntMod (r, e) =>
              if Zn.modulus r = ZnStar.modulus zn then Zn.lift e
              else argErr ("galoissubcyclo", "IntMod modulus mismatch")
          | _ => argErr ("galoissubcyclo", "expected integer or IntMod subgroup generator")
      val sub =
        case gH of
            PG.GMat _ => genToSubgroup "galoissubcyclo" gH
          | PG.GInt a => znResiduesToSubgroup "galoissubcyclo" zn [a]
          | PG.GIntMod _ => znResiduesToSubgroup "galoissubcyclo" zn [parseResGen gH]
          | _ =>
              if isVecLike gH then
                znResiduesToSubgroup "galoissubcyclo" zn (List.map parseResGen (asVecList "galoissubcyclo" gH))
              else argErr ("galoissubcyclo", "expected HNF matrix, integer, or vector of generators for H")
    in
      intPolyToGen (vname, Galois.subcyclo (zn, sub))
    end

  fun galoisexport (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggal, fmt) =
        case xs of
            [g] => (g, 0)
          | [g, gf] => (g, asSmallInt "galoisexport" gf)
          | _ => argErr ("galoisexport", "expected (gal, [format])")
      val (gal, _) = unwrapGalois "galoisexport" ggal
      val fmtStr = if fmt = 1 then "magma" else "gap"
    in
      PG.GStr (Galois.export (gal, fmtStr))
    end

  fun nfresolvent (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, fl) =
        case xs of
            [p] => (p, 0)
          | [p, gf] => (p, asSmallInt "nfresolvent" gf)
          | _ => argErr ("nfresolvent", "expected (pol, [flag])")
      val (v, ip) = genToIntPoly "nfresolvent" gp
    in
      intPolyToGen (v, Galois.nfResolvent (ip, fl))
    end

  (* ---- Grossencharacters (`gchar*`, 10 functions) ---- *)

  fun wrapGChar (gc : GChar.t, b : Bnf.t, modl : Ideal.modulus) : PG.gen =
    wrapVec ([wrapBnf b, modulusToGen modl], HGChar (gc, b, modl))

  fun unwrapGChar (oper : string) (g : PG.gen) : GChar.t * Bnf.t * Ideal.modulus =
    case unwrapOpt g of
        SOME (HGChar x) => x
      | _ => argErr (oper, "expected gcharinit handle")

  fun wrapGCharChi (gc : GChar.t, chi : GChar.chi, prec : int) : PG.gen =
    wrapVec ([PG.GVec (Vector.map PG.GReal (GChar.identify prec (gc, chi)))], HGCharChi (gc, chi))

  fun unwrapGCharChi (oper : string) (g : PG.gen) : GChar.t * GChar.chi =
    case unwrapOpt g of
        SOME (HGCharChi x) => x
      | _ => argErr (oper, "expected Grossencharacter chi")

  fun gcharinit (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, gm) = expect2 "gcharinit" xs
      val b = unwrapBnf "gcharinit" gb
      val modl = genToModulus "gcharinit" (Bnf.nf b) gm
    in
      wrapGChar (GChar.init (#bitPrec c) (b, modl), b, modl)
    end

  fun gcharnewprec (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggc, bits) =
        case xs of
            [gc] => (gc, #bitPrec c)
          | [gc, gp] => (gc, checkPrec (c, "gcharnewprec", asSmallInt "gcharnewprec" gp))
          | _ => argErr ("gcharnewprec", "expected (gc, [prec])")
      val (gc, b, modl) = unwrapGChar "gcharnewprec" ggc
    in
      wrapGChar (GChar.newPrec (gc, bits), b, modl)
    end

  fun gchareval (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggc, gchi, gx, flag) =
        case xs of
            [gc, chi, x] => (gc, chi, x, 1)
          | [gc, chi, x, gf] => (gc, chi, x, asSmallInt "gchareval" gf)
          | _ => argErr ("gchareval", "expected (gc, chi, x, [flag])")
      val (gc, b, _) = unwrapGChar "gchareval" ggc
      val (_, chi) = unwrapGCharChi "gchareval" gchi
      val idl = genToIdeal "gchareval" (Bnf.nf b) gx
      val p = #bitPrec c
      val v = GChar.eval p (gc, chi, idl)
    in
      if flag = 0 then
        let
          val twoPiI = ComplexBall.mulI (ComplexBall.scale p (RealBall.fromInt 2, ComplexBall.fromRealBall (RealConst.pi p)))
        in
          cballToGen (ComplexBall.divide p (ComplexElem.ln p v, twoPiI))
        end
      else cballToGen v
    end

  fun gcharconductor (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggc, gchi) = expect2 "gcharconductor" xs
      val (gc, _, _) = unwrapGChar "gcharconductor" ggc
      val (_, chi) = unwrapGCharChi "gcharconductor" gchi
    in
      idealToGen (GChar.conductor (gc, chi))
    end

  fun gcharalgebraic (c : PG.ctx) (xs : args) : PG.gen =
    let
      fun parseInfVec (oper : string) (g : PG.gen) : int vector =
        let
          val xs0 = asVecList oper g
          val isNested =
            case xs0 of
                [] => false
              | PG.GVec _ :: _ => true
              | PG.GCol _ :: _ => true
              | PG.GList _ :: _ => true
              | PG.GVecSmall _ :: _ => true
              | _ => false
        in
          if isNested then
            Vector.fromList (List.concat (List.map (fn sub =>
              List.map (asSmallInt oper) (asVecList oper sub)) xs0))
          else
            Vector.fromList (List.map (asSmallInt oper) xs0)
        end
      fun ballToExactGen (rb : RealBall.t) : PG.gen =
        let
          fun tryDenom d =
            let val scaled = RealBall.mul (#bitPrec c) (rb, RealBall.fromInt d)
            in
              case RealBall.roundInt scaled of
                  SOME n =>
                    if RealBall.contains (scaled, RealBall.fromIntInf n) then
                      SOME (ratToGen (Rational.make (n, IntInf.fromInt d)))
                    else NONE
                | NONE => NONE
            end
        in
          case tryDenom 1 of
              SOME g => g
            | NONE =>
                (case tryDenom 2 of
                     SOME g => g
                   | NONE => PG.GReal rb)
        end
    in
      case xs of
          [ggc] =>
            let
              val (gc, b, _) = unwrapGChar "gcharalgebraic" ggc
              val k = Bnf.nf b
              val (r1, r2) = Nf.sign k
              val nPlaces = r1 + r2
              val zeroInf = Vector.tabulate (2 * nPlaces, fn _ => 0)
              fun findNtors i acc =
                if i >= 64 then acc
                else
                  let
                    val fin = List.tabulate (i + 1, fn j => if j = i then oneI else zeroI)
                    val chi = GChar.algebraic (gc, zeroInf, fin)
                    val idv = GChar.identify (#bitPrec c) (gc, chi)
                    val nz = Vector.exists (fn b0 => not (RealBall.containsZero b0)) idv
                  in
                    if nz then findNtors (i + 1) (chi :: acc)
                    else List.rev acc
                  end
              val torsChis = findNtors 0 []
              val normInf = Vector.tabulate (2 * nPlaces, fn _ => 1)
              val normChi = GChar.algebraic (gc, normInf, [])
              val freeChis =
                if r1 > 0 then []
                else
                  List.tabulate (r2, fn idx =>
                    let
                      fun tryM m =
                        if m > 48 then normChi
                        else
                          let
                            val infV =
                              if r2 = 1 then Vector.fromList [m, 0]
                              else Vector.tabulate (2 * r2, fn j =>
                                let val pl = j div 2
                                    val isQ = (j mod 2 = 1)
                                in
                                  if pl = idx then (if isQ then 0 else 2 * m)
                                  else m
                                end)
                          in
                            (GChar.algebraic (gc, infV, [])
                             handle MathError.Error _ => tryM (m + 1))
                          end
                    in
                      tryM 1
                    end)
              val cols = torsChis @ freeChis @ [normChi]
              val colVecs = List.map (fn ch => GChar.identify (#bitPrec c) (gc, ch)) cols
              val nRows =
                case colVecs of
                    v :: _ => Vector.length v
                  | [] => 0
              val rows = Vector.tabulate (nRows, fn r =>
                Vector.fromList (List.map (fn col => ballToExactGen (Vector.sub (col, r))) colVecs))
            in
              PG.GMat rows
            end
        | [ggc, ginf] =>
            let
              val (gc, _, _) = unwrapGChar "gcharalgebraic" ggc
              val infVec = parseInfVec "gcharalgebraic" ginf
            in
              (let val chi = GChar.algebraic (gc, infVec, [])
               in PG.GVec (Vector.fromList [wrapGCharChi (gc, chi, #bitPrec c)]) end)
              handle MathError.Error _ => PG.GVec (Vector.fromList [])
            end
        | [ggc, ginf, gfin] =>
            let
              val (gc, _, _) = unwrapGChar "gcharalgebraic" ggc
              val infVec = parseInfVec "gcharalgebraic" ginf
              val finList = List.map (asInt "gcharalgebraic") (asVecList "gcharalgebraic" gfin)
            in
              (let val chi = GChar.algebraic (gc, infVec, finList)
               in PG.GVec (Vector.fromList [wrapGCharChi (gc, chi, #bitPrec c)]) end)
              handle MathError.Error _ => PG.GVec (Vector.fromList [])
            end
        | _ => argErr ("gcharalgebraic", "expected (gc, [vec], [fin])")
    end

  fun gcharisalgebraic (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggc, gchi) = expect2 "gcharisalgebraic" xs
      val (gc, _, _) = unwrapGChar "gcharisalgebraic" ggc
      val (_, chi) = unwrapGCharChi "gcharisalgebraic" gchi
    in
      case GChar.isAlgebraic (gc, chi) of
          NONE => PG.GInt zeroI
        | SOME w => PG.GVec (Vector.map (PG.GInt o IntInf.fromInt) w)
    end

  fun gcharlocal (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggc, gchi, gpr, gx) = expect4 "gcharlocal" xs
      val (gc, b, _) = unwrapGChar "gcharlocal" ggc
      val (_, chi) = unwrapGCharChi "gcharlocal" gchi
      val k = Bnf.nf b
      val pr = genToPrid "gcharlocal" k gpr
      val elt = genToNfElt "gcharlocal" k gx
    in
      cballToGen (GChar.localComponent (#bitPrec c) (gc, chi, pr, elt))
    end

  fun gcharlog (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggc, gx) = expect2 "gcharlog" xs
      val (gc, b, _) = unwrapGChar "gcharlog" ggc
      val idl = genToIdeal "gcharlog" (Bnf.nf b) gx
    in
      PG.GCol (Vector.map PG.GReal (GChar.log (#bitPrec c) (gc, idl)))
    end

  fun gcharduallog (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggc, gchi) = expect2 "gcharduallog" xs
      val (gc, _, _) = unwrapGChar "gcharduallog" ggc
      val (_, chi) = unwrapGCharChi "gcharduallog" gchi
    in
      PG.GCol (Vector.map PG.GReal (GChar.dualLog (#bitPrec c) (gc, chi)))
    end

  fun gcharidentify (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggc, gchi) = expect2 "gcharidentify" xs
      val (gc, _, _) = unwrapGChar "gcharidentify" ggc
      val (_, chi) = unwrapGCharChi "gcharidentify" gchi
    in
      PG.GCol (Vector.map PG.GReal (GChar.identify (#bitPrec c) (gc, chi)))
    end

  (* ---- NF Tables & Subcyclotomic invariants (4 functions) ---- *)

  fun nflist (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ggrp, gdOpt, flag) =
        case xs of
            [g] => (g, NONE, 0)
          | [g, d] => (g, SOME d, 0)
          | [g, d, _] => (g, SOME d, 0)
          | [g, d, _, gf] => (g, SOME d, asSmallInt "nflist" gf)
          | _ => argErr ("nflist", "expected (G, [disc], [v], [flag])")
      val gname = asStr "nflist" ggrp
      val (dMin, dMax) =
        case gdOpt of
            NONE => (oneI, IntInf.fromInt 1000)
          | SOME gd =>
              if isEmptyOrZeroOpt gd then (oneI, IntInf.fromInt 1000)
              else
                (case gd of
                     PG.GInt d => (oneI, IntInf.abs d)
                   | PG.GVec v =>
                       if Vector.length v = 2 then
                         (asInt "nflist" (Vector.sub (v, 0)), asInt "nflist" (Vector.sub (v, 1)))
                       else argErr ("nflist", "expected discriminant bound D or [Dmin, Dmax]")
                   | _ => argErr ("nflist", "expected discriminant bound D or [Dmin, Dmax]"))
      val onlyR =
        if flag = 1 then SOME true
        else if flag = ~1 then SOME false
        else NONE
      val pols = NfTables.nfList {
        groupName = gname,
        discMin = dMin,
        discMax = dMax,
        onlyReal = onlyR,
        dataHook = SOME (MathTables.nfHook (#dataCfg c))
      }
    in
      PG.GVec (Vector.fromList (List.map (fn p => intPolyToGen ("x", p)) pols))
    end

  fun subcyclohminus (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gn, gH) = expect2 "subcyclohminus" xs
    in
      PG.GInt (NfTables.subcycloHMinus (asInt "subcyclohminus" gn, genToSubgroup "subcyclohminus" gH))
    end

  fun subcycloiwasawa (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, gn, gH) = expect3 "subcycloiwasawa" xs
      val {lambda, mu, nu} =
        NfTables.subcycloIwasawa (asInt "subcycloiwasawa" gp, asInt "subcycloiwasawa" gn, genToSubgroup "subcycloiwasawa" gH)
    in
      PG.GVec (Vector.fromList [
        PG.GInt (IntInf.fromInt lambda),
        PG.GInt (IntInf.fromInt mu),
        PG.GInt (IntInf.fromInt nu)
      ])
    end

  fun subcyclopclgp (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, gn, gH) = expect3 "subcyclopclgp" xs
      val grp = NfTables.subcycloPClGp (asInt "subcyclopclgp" gp, asInt "subcyclopclgp" gn, genToSubgroup "subcyclopclgp" gH)
    in
      PG.GVec (Vector.fromList (List.map PG.GInt (List.rev (AbelianGroup.invariants grp))))
    end

  (* ---- Relative Number Fields & Pseudo-matrices (`nfhnf`..`rnf*`, 45 functions) ---- *)

  fun genToPseudoMat (oper : string) (k : Nf.t) (g : PG.gen) : Rnf.pseudo_mat =
    let
      val v = asVec oper g
      val _ = if Vector.length v <> 2 then argErr (oper, "expected pseudo-matrix [mat, ideals]") else ()
      val mat =
        case Vector.sub (v, 0) of
            PG.GMat rows =>
              let val _ = checkRectMat oper rows
              in Vector.map (Vector.map (genToNfElt oper k)) rows end
          | _ => argErr (oper, "expected matrix in pseudo-matrix")
      val idls = Vector.map (genToIdeal oper k) (asVec oper (Vector.sub (v, 1)))
    in
      {mat = mat, ideals = idls}
    end

  fun pseudoMatToGen (pm : Rnf.pseudo_mat) : PG.gen =
    PG.GVec (Vector.fromList [
      PG.GMat (Vector.map (Vector.map nfEltToCol) (#mat pm)),
      PG.GVec (Vector.map idealToGen (#ideals pm))
    ])

  fun relEltToGen (r : Rnf.t, re : Rnf.rel_elt) : PG.gen =
    let
      val k = Rnf.baseNf r
      val p = Rnf.basisToAlg (r, re)
    in
      wrapVec ([nfEltPolyToGen ("y", k, p)], HRelElt (r, re))
    end

  fun genToRelElt (oper : string) (r : Rnf.t) (g : PG.gen) : Rnf.rel_elt =
    case unwrapOpt g of
        SOME (HRelElt (_, re)) => re
      | _ =>
          let
            val k = Rnf.baseNf r
            val (_, p) = genToNfEltPoly oper k g
          in
            Rnf.algToBasis (r, p)
          end

  fun nfhnf (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gpm) = expect2 "nfhnf" xs
      val k = unwrapNf "nfhnf" gk
    in
      pseudoMatToGen (Rnf.nfHnf (k, genToPseudoMat "nfhnf" k gpm))
    end

  fun nfhnfmod (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gpm, gdet) = expect3 "nfhnfmod" xs
      val k = unwrapNf "nfhnfmod" gk
    in
      pseudoMatToGen (Rnf.nfHnfMod (k, genToPseudoMat "nfhnfmod" k gpm, genToIdeal "nfhnfmod" k gdet))
    end

  fun nfsnf (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gpm) = expect2 "nfsnf" xs
      val k = unwrapNf "nfsnf" gk
    in
      PG.GVec (Vector.fromList (List.map idealToGen (Rnf.nfSnf (k, genToPseudoMat "nfsnf" k gpm))))
    end

  fun nfdetint (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gpm) = expect2 "nfdetint" xs
      val k = unwrapNf "nfdetint" gk
    in
      idealToGen (Rnf.nfDetInt (k, genToPseudoMat "nfdetint" k gpm))
    end

  fun rnfinit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp) =
        case xs of
            [k, p] => (k, p)
          | [k, p, _] => (k, p)
          | _ => argErr ("rnfinit", "expected (nf, pol, [flag])")
      val k = unwrapNf "rnfinit" gk
      val (_, relP) = genToNfEltPoly "rnfinit" k gp
    in
      wrapRnf (Rnf.init (k, relP), relP)
    end

  fun rnfequation (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp, flag) =
        case xs of
            [k, p] => (k, p, 0)
          | [k, p, gf] => (k, p, asSmallInt "rnfequation" gf)
          | _ => argErr ("rnfequation", "expected (nf, pol, [flag])")
      val k = unwrapNf "rnfequation" gk
      val (_, relP) = genToNfEltPoly "rnfequation" k gp
      val {absPoly, baseRoot, shift} = Rnf.equation (k, relP)
    in
      if flag = 0 then intPolyToGen ("x", absPoly)
      else
        PG.GVec (Vector.fromList [
          intPolyToGen ("x", absPoly),
          PG.GPolMod ("x", ratPolyToGen ("x", baseRoot), intPolyToGen ("x", absPoly)),
          PG.GInt (IntInf.fromInt shift)
        ])
    end

  fun rnfpseudobasis (_ : PG.ctx) (xs : args) : PG.gen =
    let val r = unwrapRnf "rnfpseudobasis" (expect1 "rnfpseudobasis" xs)
    in pseudoMatToGen (Rnf.pseudoBasis r) end

  fun rnfsteinitz (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, gp) = expect2 "rnfsteinitz" xs
      val b = unwrapBnf "rnfsteinitz" gb
      val (_, relP) = genToNfEltPoly "rnfsteinitz" (Bnf.nf b) gp
      val (_, stIdl) = Rnf.steinitz (b, relP)
    in
      idealToGen stIdl
    end

  fun rnfisfree (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, gp) = expect2 "rnfisfree" xs
      val b = unwrapBnf "rnfisfree" gb
      val (_, relP) = genToNfEltPoly "rnfisfree" (Bnf.nf b) gp
    in
      boolToGen (Rnf.isFree (b, relP))
    end

  fun rnfbasis (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, gp) = expect2 "rnfbasis" xs
      val b = unwrapBnf "rnfbasis" gb
      val k = Bnf.nf b
      val (_, relP) = genToNfEltPoly "rnfbasis" k gp
    in
      case Rnf.basis (b, relP) of
          SOME bs => PG.GVec (Vector.map (fn p => nfEltPolyToGen ("y", k, p)) bs)
        | NONE => PG.GInt zeroI
    end

  fun rnfhnfbasis (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, gp) = expect2 "rnfhnfbasis" xs
      val b = unwrapBnf "rnfhnfbasis" gb
      val (_, relP) = genToNfEltPoly "rnfhnfbasis" (Bnf.nf b) gp
    in
      case Rnf.hnfBasis (b, relP) of
          SOME rows => PG.GMat (Vector.map (Vector.map nfEltToCol) rows)
        | NONE => PG.GInt zeroI
    end

  fun rnfdisc (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp) = expect2 "rnfdisc" xs
      val k = unwrapNf "rnfdisc" gk
      val (_, relP) = genToNfEltPoly "rnfdisc" k gp
      val (idl, elt) = Rnf.disc (k, relP)
      val (hMat, denom) = Ideal.toMatrix idl
      val nr = IntMat.rows hMat
      val nc = IntMat.cols hMat
      fun isScalarMat () =
        if nr = 0 orelse nr <> nc then NONE
        else
          let
            val c0 = IntMat.sub (hMat, 0, 0)
            fun ok i j =
              if i >= nr then true
              else if j >= nc then ok (i + 1) 0
              else
                let val v = IntMat.sub (hMat, i, j)
                    val want = if i = j then c0 else zeroI
                in v = want andalso ok i (j + 1) end
          in
            if ok 0 0 then SOME (ratToGen (Rational.make (c0, denom))) else NONE
          end
      val dIdealGen =
        case isScalarMat () of
            SOME g => g
          | NONE => idealToGen idl
      val algElt = Nf.basisToAlg (k, elt)
      val dEltGen =
        if RatPoly.degree algElt <= 0 then ratToGen (RatPoly.coeff (algElt, 0))
        else nfEltToCol elt
    in
      PG.GVec (Vector.fromList [dIdealGen, dEltGen])
    end

  fun rnfdet (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp) = expect2 "rnfdet" xs
      val k = unwrapNf "rnfdet" gk
      val (_, relP) = genToNfEltPoly "rnfdet" k gp
    in
      idealToGen (Rnf.det (k, relP))
    end

  fun rnfdedekind (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp, gpr, flag) =
        case xs of
            [k, p, pr] => (k, p, pr, zeroI)
          | [k, p, pr, gf] => (k, p, pr, asInt "rnfdedekind" gf)
          | _ => argErr ("rnfdedekind", "expected (nf, P, pr, [flag])")
      val k = unwrapNf "rnfdedekind" gk
      val (_, relP) = genToNfEltPoly "rnfdedekind" k gp
      val pr = genToPrid "rnfdedekind" k gpr
      val {isMaximal, factor, valDisc} = Rnf.dedekind (k, relP, pr)
    in
      if flag <> zeroI then boolToGen isMaximal
      else
        PG.GVec (Vector.fromList [
          boolToGen isMaximal,
          nfEltPolyToGen ("y", k, factor),
          PG.GInt (IntInf.fromInt valDisc)
        ])
    end

  fun rnfisabelian (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp) = expect2 "rnfisabelian" xs
      val k = unwrapNf "rnfisabelian" gk
      val (_, relP) = genToNfEltPoly "rnfisabelian" k gp
    in
      boolToGen (Rnf.isAbelian (k, relP))
    end

  fun rnfconductor (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gb, gp, flag) =
        case xs of
            [b, p] => (b, p, zeroI)
          | [b, p, gf] => (b, p, asInt "rnfconductor" gf)
          | _ => argErr ("rnfconductor", "expected (bnf, pol, [flag])")
      val b = unwrapBnf "rnfconductor" gb
      val k = Bnf.nf b
      val (_, relP) = genToNfEltPoly "rnfconductor" k gp
    in
      case Rnf.conductor (b, relP) of
          NONE => PG.GInt zeroI
        | SOME {modulus, normSubgroup} =>
            if flag = twoI then
              let
                val fac = Ideal.factor (k, #1 modulus)
                val facMat = PG.GMat (Vector.fromList (List.map (fn (pr, e) =>
                  Vector.fromList [pridToGen pr, PG.GInt (IntInf.fromInt e)]) fac))
              in
                PG.GVec (Vector.fromList [modulusToGen modulus, facMat])
              end
            else
              let
                val bnr = Bnr.init (b, modulus, false)
              in
                PG.GVec (Vector.fromList [
                  modulusToGen modulus,
                  wrapBnrVar (nfVarOf gb, bnr, NONE),
                  subgroupToGen normSubgroup
                ])
              end
    end

  fun rnfislocalcyclo (_ : PG.ctx) (xs : args) : PG.gen =
    boolToGen (Rnf.isLocalCyclo (unwrapRnf "rnfislocalcyclo" (expect1 "rnfislocalcyclo" xs)))

  fun rnfkummer (_ : PG.ctx) (xs : args) : PG.gen =
    let
      fun fromBnr (r : Bnr.t, subOpt : AbelianGroup.subgroup option) =
        let
          val b = Bnr.bnf r
          val k = Bnf.nf b
          val sub = case subOpt of SOME s => s | NONE => trivSubgroupOf (Bnr.group r)
        in
          nfEltPolyToGen ("y", k, Rnf.kummer (b, Bnr.modulus r, sub))
        end
    in
      case xs of
          [gr] => fromBnr (unwrapBnr "rnfkummer" gr, NONE)
        | [gr, gs] => fromBnr (unwrapBnr "rnfkummer" gr, optSubgroup "rnfkummer" gs)
        | [g1, g2, g3] =>
            (case unwrapOpt g1 of
                 SOME (HBnr (r, _)) => fromBnr (r, optSubgroup "rnfkummer" g2)
               | _ =>
                   let
                     val b = unwrapBnf "rnfkummer" g1
                     val k = Bnf.nf b
                     val modl = genToModulus "rnfkummer" k g2
                     val sub = genToSubgroup "rnfkummer" g3
                   in
                     nfEltPolyToGen ("y", k, Rnf.kummer (b, modl, sub))
                   end)
        | [g1, g2, g3, _] =>
            (case unwrapOpt g1 of
                 SOME (HBnr (r, _)) => fromBnr (r, optSubgroup "rnfkummer" g2)
               | _ =>
                   let
                     val b = unwrapBnf "rnfkummer" g1
                     val k = Bnf.nf b
                     val modl = genToModulus "rnfkummer" k g2
                     val sub = genToSubgroup "rnfkummer" g3
                   in
                     nfEltPolyToGen ("y", k, Rnf.kummer (b, modl, sub))
                   end)
        | _ => argErr ("rnfkummer", "expected (bnr, [sub], [d]) or (bnf, mod, sub)")
    end

  fun rnfnormgroup (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (b, modl, relP) =
        case xs of
            [gr, gp] =>
              let
                val r = unwrapBnr "rnfnormgroup" gr
                val b0 = Bnr.bnf r
              in
                (b0, Bnr.modulus r, #2 (genToNfEltPoly "rnfnormgroup" (Bnf.nf b0) gp))
              end
          | [g1, g2, g3] =>
              (case unwrapOpt g1 of
                   SOME (HBnr (r, _)) =>
                     let val b0 = Bnr.bnf r
                     in (b0, Bnr.modulus r, #2 (genToNfEltPoly "rnfnormgroup" (Bnf.nf b0) g2)) end
                 | _ =>
                     let val b0 = unwrapBnf "rnfnormgroup" g1
                         val k = Bnf.nf b0
                     in (b0, genToModulus "rnfnormgroup" k g2, #2 (genToNfEltPoly "rnfnormgroup" k g3)) end)
          | _ => argErr ("rnfnormgroup", "expected (bnr, pol) or (bnf, mod, pol)")
    in
      subgroupToGen (Rnf.normGroup (b, modl, relP))
    end

  fun rnfisnorminit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp, flag) =
        case xs of
            [k, p] => (k, p, false)
          | [k, p, gf] => (k, p, asInt "rnfisnorminit" gf <> zeroI)
          | _ => argErr ("rnfisnorminit", "expected (nf, relpol, [flag])")
      val k = unwrapNf "rnfisnorminit" gk
      val (_, relP) = genToNfEltPoly "rnfisnorminit" k gp
      val ctx = Rnf.isNormInit (k, relP, flag)
    in
      wrapVec ([wrapNf k, nfEltPolyToGen ("y", k, relP)], HRnfNormCtx (ctx, k, relP, ref NONE))
    end

  fun rnfisnorm (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gT, ga) =
        case xs of
            [t, a] => (t, a)
          | [t, a, _] => (t, a)
          | _ => argErr ("rnfisnorm", "expected (T, a, [flag])")
      val (nctx, k, relP, rnfCache) =
        case unwrapOpt gT of
            SOME (HRnfNormCtx x) => x
          | _ => argErr ("rnfisnorm", "expected handle from rnfisnorminit")
      val r =
        case !rnfCache of
            SOME r0 => r0
          | NONE =>
              let val r0 = Rnf.init (k, relP)
              in rnfCache := SOME r0; r0 end
      val (sol, obs) = Rnf.isNorm (nctx, genToNfElt "rnfisnorm" k ga)
    in
      PG.GVec (Vector.fromList [relEltToGen (r, sol), nfEltToCol obs])
    end

  fun rnfeltabstorel (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfeltabstorel" xs
      val r = unwrapRnf "rnfeltabstorel" gr
      val elt = genToNfElt "rnfeltabstorel" (Rnf.absNf r) gx
    in
      relEltToGen (r, Rnf.eltAbsToRel (r, elt))
    end

  fun rnfeltreltoabs (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfeltreltoabs" xs
      val r = unwrapRnf "rnfeltreltoabs" gr
    in
      nfEltToCol (Rnf.eltRelToAbs (r, genToRelElt "rnfeltreltoabs" r gx))
    end

  fun rnfeltup (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfeltup" xs
      val r = unwrapRnf "rnfeltup" gr
      val elt = genToNfElt "rnfeltup" (Rnf.baseNf r) gx
    in
      relEltToGen (r, Rnf.eltUp (r, elt))
    end

  fun rnfeltdown (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfeltdown" xs
      val r = unwrapRnf "rnfeltdown" gr
    in
      case Rnf.eltDown (r, genToRelElt "rnfeltdown" r gx) of
          SOME e => nfEltToCol e
        | NONE => MathError.raiseError (MathError.Domain, "Pari.rnfeltdown", "element does not lie in base field")
    end

  fun rnfeltnorm (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfeltnorm" xs
      val r = unwrapRnf "rnfeltnorm" gr
    in
      nfEltToCol (Rnf.eltNorm (r, genToRelElt "rnfeltnorm" r gx))
    end

  fun rnfelttrace (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfelttrace" xs
      val r = unwrapRnf "rnfelttrace" gr
    in
      nfEltToCol (Rnf.eltTrace (r, genToRelElt "rnfelttrace" r gx))
    end

  fun rnfalgtobasis (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfalgtobasis" xs
      val r = unwrapRnf "rnfalgtobasis" gr
      val (_, p) = genToNfEltPoly "rnfalgtobasis" (Rnf.baseNf r) gx
    in
      relEltToGen (r, Rnf.algToBasis (r, p))
    end

  fun rnfbasistoalg (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfbasistoalg" xs
      val r = unwrapRnf "rnfbasistoalg" gr
      val k = Rnf.baseNf r
      val p = Rnf.basisToAlg (r, genToRelElt "rnfbasistoalg" r gx)
    in
      nfEltPolyToGen ("y", k, p)
    end

  fun rnfcharpoly (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp, gx, vname) =
        case xs of
            [k, p, x] => (k, p, x, "y")
          | [k, p, x, gv] => (k, p, x, optVarName "y" gv)
          | _ => argErr ("rnfcharpoly", "expected (nf, T, a, [v])")
      val k = unwrapNf "rnfcharpoly" gk
      val (_, relP) = genToNfEltPoly "rnfcharpoly" k gp
      val (_, aP) = genToNfEltPoly "rnfcharpoly" k gx
      val cp = Rnf.charPoly (k, relP, aP)
    in
      PG.GPol (vname, Vector.map (fn e => nfEltToPolMod (k, e)) cp)
    end

  fun rnfidealabstorel (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfidealabstorel" xs
      val r = unwrapRnf "rnfidealabstorel" gr
      val idl = genToIdeal "rnfidealabstorel" (Rnf.absNf r) gx
    in
      pseudoMatToGen (Rnf.idealAbsToRel (r, idl))
    end

  fun rnfidealreltoabs (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfidealreltoabs" xs
      val r = unwrapRnf "rnfidealreltoabs" gr
      val pm = genToPseudoMat "rnfidealreltoabs" (Rnf.baseNf r) gx
    in
      idealToGen (Rnf.idealRelToAbs (r, pm))
    end

  fun rnfidealup (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfidealup" xs
      val r = unwrapRnf "rnfidealup" gr
      val idl = genToIdeal "rnfidealup" (Rnf.baseNf r) gx
    in
      pseudoMatToGen (Rnf.idealUp (r, idl))
    end

  fun rnfidealdown (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfidealdown" xs
      val r = unwrapRnf "rnfidealdown" gr
      val pm = genToPseudoMat "rnfidealdown" (Rnf.baseNf r) gx
    in
      idealToGen (Rnf.idealDown (r, pm))
    end

  fun rnfidealhnf (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfidealhnf" xs
      val r = unwrapRnf "rnfidealhnf" gr
      val pm = genToPseudoMat "rnfidealhnf" (Rnf.baseNf r) gx
    in
      pseudoMatToGen (Rnf.idealHnf (r, pm))
    end

  fun rnfidealmul (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, g1, g2) = expect3 "rnfidealmul" xs
      val r = unwrapRnf "rnfidealmul" gr
      val k = Rnf.baseNf r
    in
      pseudoMatToGen (Rnf.idealMul (r, genToPseudoMat "rnfidealmul" k g1, genToPseudoMat "rnfidealmul" k g2))
    end

  fun rnfidealfactor (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfidealfactor" xs
      val r = unwrapRnf "rnfidealfactor" gr
      val pm = genToPseudoMat "rnfidealfactor" (Rnf.baseNf r) gx
      val facs = Rnf.idealFactor (r, pm)
    in
      PG.GMat (Vector.fromList (List.map (fn (pr, e) =>
        Vector.fromList [pridToGen pr, PG.GInt (IntInf.fromInt e)]) facs))
    end

  fun rnfidealprimedec (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gpr) = expect2 "rnfidealprimedec" xs
      val r = unwrapRnf "rnfidealprimedec" gr
      val pr = genToPrid "rnfidealprimedec" (Rnf.baseNf r) gpr
      val dec = Rnf.idealPrimeDec (r, pr)
    in
      PG.GVec (Vector.fromList (List.map (fn (p, e, f) =>
        PG.GVec (Vector.fromList [pridToGen p, PG.GInt (IntInf.fromInt e), PG.GInt (IntInf.fromInt f)])) dec))
    end

  fun rnfidealnormabs (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfidealnormabs" xs
      val r = unwrapRnf "rnfidealnormabs" gr
      val pm = genToPseudoMat "rnfidealnormabs" (Rnf.baseNf r) gx
    in
      ratToGen (Rnf.idealNormAbs (r, pm))
    end

  fun rnfidealnormrel (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfidealnormrel" xs
      val r = unwrapRnf "rnfidealnormrel" gr
      val pm = genToPseudoMat "rnfidealnormrel" (Rnf.baseNf r) gx
    in
      idealToGen (Rnf.idealNormRel (r, pm))
    end

  fun rnfidealtwoelt (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gr, gx) = expect2 "rnfidealtwoelt" xs
      val r = unwrapRnf "rnfidealtwoelt" gr
      val pm = genToPseudoMat "rnfidealtwoelt" (Rnf.baseNf r) gx
      val (a, b) = Rnf.idealTwoElt (r, pm)
    in
      PG.GVec (Vector.fromList [relEltToGen (r, a), relEltToGen (r, b)])
    end

  fun rnfpolred (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp) = expect2 "rnfpolred" xs
      val k = unwrapNf "rnfpolred" gk
      val (v, relP) = genToNfEltPoly "rnfpolred" k gp
    in
      PG.GVec (Vector.fromList (List.map (fn p => nfEltPolyToGen (v, k, p)) (Rnf.polRed (k, relP))))
    end

  fun rnfpolredabs (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp) =
        case xs of
            [k, p] => (k, p)
          | [k, p, _] => (k, p)
          | _ => argErr ("rnfpolredabs", "expected (nf, relpol, [flag])")
      val k = unwrapNf "rnfpolredabs" gk
      val (v, relP) = genToNfEltPoly "rnfpolredabs" k gp
    in
      nfEltPolyToGen (v, k, Rnf.polRedAbs (k, relP))
    end

  fun rnfpolredbest (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp) =
        case xs of
            [k, p] => (k, p)
          | [k, p, _] => (k, p)
          | _ => argErr ("rnfpolredbest", "expected (nf, relpol, [flag])")
      val k = unwrapNf "rnfpolredbest" gk
      val (v, relP) = genToNfEltPoly "rnfpolredbest" k gp
    in
      nfEltPolyToGen (v, k, Rnf.polRedBest (k, relP))
    end

  fun rnflllgram (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, gp, ggram) = expect3 "rnflllgram" xs
      val k = unwrapNf "rnflllgram" gk
      val (_, relP) = genToNfEltPoly "rnflllgram" k gp
      val gram = genToRealMat c "rnflllgram" ggram
    in
      pseudoMatToGen (Rnf.lllGram (k, relP, gram))
    end

  (* ---- Elliptic curves (95 functions) + forell ---- *)

  fun ratToFiniteField (oper : string) (f : FiniteField.field) (q : Rational.t) : FiniteField.elt =
    let
      val numE = FiniteField.ofInt (f, Rational.num q)
      val denE = FiniteField.ofInt (f, Rational.den q)
    in
      if FiniteField.isZero denE then
        MathError.raiseError (MathError.DivByZero, oper, "denominator vanishes in finite field")
      else
        FiniteField.divF (f, numE, denE)
    end

  fun genToFfElt (oper : string) (f : FiniteField.field) (g : PG.gen) : FiniteField.elt =
    case g of
        PG.GFfElt (f2, e) =>
          if FiniteField.prime f2 = FiniteField.prime f
             andalso FiniteField.modulusPoly f2 = FiniteField.modulusPoly f then e
          else argErr (oper, "finite field mismatch")
      | PG.GInt n => FiniteField.ofInt (f, n)
      | PG.GFrac q => ratToFiniteField oper f q
      | PG.GIntMod (r, e) =>
          if Zn.modulus r = FiniteField.prime f then FiniteField.ofInt (f, Zn.lift e)
          else argErr (oper, "modulus mismatch")
      | PG.GPol (_, cs) => FiniteField.fromCoeffs (f, Vector.map (asInt oper) cs)
      | _ => argErr (oper, "expected finite field element")

  fun genToPadicElt (oper : string) (f : Padic.field) (rp : int) (g : PG.gen) : Padic.t =
    case g of
        PG.GPadic (f2, e) =>
          if Padic.prime f2 = Padic.prime f then e
          else argErr (oper, "p-adic prime mismatch")
      | PG.GInt n => Padic.fromInt (f, n, rp)
      | PG.GFrac q => Padic.fromRat (f, q, rp)
      | _ => argErr (oper, "expected p-adic element")

  fun weierstrassFromVec (oper : string) (fromG : PG.gen -> 'a) (zeroVal : 'a) (v : PG.gen vector) : 'a Ell.weierstrass =
    if Vector.length v = 2 then
      {a1 = zeroVal, a2 = zeroVal, a3 = zeroVal,
       a4 = fromG (Vector.sub (v, 0)), a6 = fromG (Vector.sub (v, 1))}
    else if Vector.length v = 5 then
      {a1 = fromG (Vector.sub (v, 0)),
       a2 = fromG (Vector.sub (v, 1)),
       a3 = fromG (Vector.sub (v, 2)),
       a4 = fromG (Vector.sub (v, 3)),
       a6 = fromG (Vector.sub (v, 4))}
    else argErr (oper, "expected [a4, a6] or [a1, a2, a3, a4, a6]")

  fun qCurveToFf (oper : string) (e : Ell.curve_q) (p : IntInf.int) : FiniteField.field * Ell.curve_ff * FiniteField.elt Ell.weierstrass =
    let
      val f = FiniteField.initSparse (p, 1)
      val wq = Ell.modelQ e
      val wff : FiniteField.elt Ell.weierstrass = {
        a1 = ratToFiniteField oper f (#a1 wq),
        a2 = ratToFiniteField oper f (#a2 wq),
        a3 = ratToFiniteField oper f (#a3 wq),
        a4 = ratToFiniteField oper f (#a4 wq),
        a6 = ratToFiniteField oper f (#a6 wq)
      }
    in
      (f, Ell.initFf (f, wff), wff)
    end

  fun ellinit (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gx, domOpt0, precOpt) =
        case xs of
            [x] => (x, NONE, NONE)
          | [x, d] => (x, SOME d, NONE)
          | [x, d, p] => (x, SOME d, SOME (asSmallInt "ellinit" p))
          | _ => argErr ("ellinit", "expected (x, [D], [prec])")
      val domOpt =
        case domOpt0 of
            SOME (PG.GVec v) => if Vector.length v = 0 then NONE else domOpt0
          | _ => domOpt0
      val prec = checkPrec (c, "ellinit", case precOpt of SOME p => p | NONE => #bitPrec c)
      fun initVecWithDom (v : PG.gen vector) : PG.gen =
        let
          fun hasFf () = Vector.exists (fn PG.GFfElt _ => true | _ => false) v
          fun hasIntMod () = Vector.exists (fn PG.GIntMod _ => true | _ => false) v
          fun hasPadic () = Vector.exists (fn PG.GPadic _ => true | _ => false) v
          fun hasRealOrC () = Vector.exists (fn PG.GReal _ => true | PG.GComplex _ => true | _ => false) v
          fun hasPolMod () = Vector.exists (fn PG.GPolMod _ => true | PG.GPol _ => true | PG.GCol _ => true | _ => false) v
          fun findFf () =
            Vector.foldl (fn (PG.GFfElt (f, _), NONE) => SOME f | (_, acc) => acc) NONE v
          fun findIntMod () =
            Vector.foldl (fn (PG.GIntMod (r, _), NONE) => SOME r | (_, acc) => acc) NONE v
          fun findPadic () =
            Vector.foldl (fn (PG.GPadic (f, e), NONE) =>
              SOME (f, if Padic.isZero e then Int.max (1, Padic.valuation e) else Int.max (1, Padic.relPrec e))
                           | (_, acc) => acc) NONE v
        in
          case domOpt of
              SOME (PG.GFfElt (f, _)) =>
                let val w = weierstrassFromVec "ellinit" (genToFfElt "ellinit" f) (FiniteField.zero f) v
                in wrapEllFf (f, Ell.initFf (f, w), w) end
            | SOME (PG.GIntMod (r, _)) =>
                let
                  val f = FiniteField.initSparse (Zn.modulus r, 1)
                  val w = weierstrassFromVec "ellinit" (genToFfElt "ellinit" f) (FiniteField.zero f) v
                in
                  wrapEllFf (f, Ell.initFf (f, w), w)
                end
            | SOME (PG.GPadic (f, e)) =>
                let
                  val rp0 = if Padic.isZero e then Int.max (1, Padic.valuation e) else Int.max (1, Padic.relPrec e)
                  val rp = Int.max (#seriesPrec c, rp0 + 6)
                  val () = MathBudget.checkSeriesTerms (#budget c, "Pari.ellinit", rp)
                  val w = weierstrassFromVec "ellinit" (genToPadicElt "ellinit" f rp) (Padic.zero (f, rp)) v
                in
                  wrapEllPadic (f, rp, Ell.initPadic (f, w, rp), w)
                end
            | SOME (PG.GReal _) =>
                let val w = weierstrassFromVec "ellinit" (fn z => PG.toComplexBall (c, z)) ComplexBall.zero v
                in wrapEllC (prec, Ell.initC prec w, w) end
            | SOME (PG.GComplex _) =>
                let val w = weierstrassFromVec "ellinit" (fn z => PG.toComplexBall (c, z)) ComplexBall.zero v
                in wrapEllC (prec, Ell.initC prec w, w) end
            | SOME (PG.GInt n) =>
                if n = oneI then
                  let val w = weierstrassFromVec "ellinit" (asRat "ellinit") Rational.zero v
                  in wrapEllQ (Ell.initQ {model = w, prec = prec}) end
                else if IntInf.>= (n, twoI) andalso Prime.isPrime n then
                  let
                    val f = FiniteField.initSparse (n, 1)
                    val w = weierstrassFromVec "ellinit" (genToFfElt "ellinit" f) (FiniteField.zero f) v
                  in
                    wrapEllFf (f, Ell.initFf (f, w), w)
                  end
                else argErr ("ellinit", "domain integer must be 1 (Q) or a prime p (F_p)")
            | SOME d =>
                (case unwrapOpt d of
                     SOME (HNf k) =>
                       let val w = weierstrassFromVec "ellinit" (genToNfElt "ellinit" k) (Nf.zero k) v
                       in wrapEllNf (k, Ell.initNf (k, w), w) end
                   | SOME (HBnf b) =>
                       let val k = Bnf.nf b
                           val w = weierstrassFromVec "ellinit" (genToNfElt "ellinit" k) (Nf.zero k) v
                       in wrapEllNf (k, Ell.initNf (k, w), w) end
                   | SOME (HBnr (r, _)) =>
                       let val k = Bnf.nf (Bnr.bnf r)
                           val w = weierstrassFromVec "ellinit" (genToNfElt "ellinit" k) (Nf.zero k) v
                       in wrapEllNf (k, Ell.initNf (k, w), w) end
                   | _ => argErr ("ellinit", "unsupported elliptic curve domain"))
            | NONE =>
                if hasFf () then
                  let
                    val f = Option.valOf (findFf ())
                    val w = weierstrassFromVec "ellinit" (genToFfElt "ellinit" f) (FiniteField.zero f) v
                  in
                    wrapEllFf (f, Ell.initFf (f, w), w)
                  end
                else if hasIntMod () then
                  let
                    val r = Option.valOf (findIntMod ())
                    val f = FiniteField.initSparse (Zn.modulus r, 1)
                    val w = weierstrassFromVec "ellinit" (genToFfElt "ellinit" f) (FiniteField.zero f) v
                  in
                    wrapEllFf (f, Ell.initFf (f, w), w)
                  end
                else if hasPadic () then
                  let
                    val (f, rp) = Option.valOf (findPadic ())
                    val () = MathBudget.checkSeriesTerms (#budget c, "Pari.ellinit", rp)
                    val w = weierstrassFromVec "ellinit" (genToPadicElt "ellinit" f rp) (Padic.zero (f, rp)) v
                  in
                    wrapEllPadic (f, rp, Ell.initPadic (f, w, rp), w)
                  end
                else if hasRealOrC () then
                  let val w = weierstrassFromVec "ellinit" (fn z => PG.toComplexBall (c, z)) ComplexBall.zero v
                  in wrapEllC (prec, Ell.initC prec w, w) end
                else if hasPolMod () then
                  let
                    val modP = Vector.foldl (fn (PG.GPolMod (_, _, m), NONE) => SOME m | (_, acc) => acc) NONE v
                  in
                    case modP of
                        SOME m =>
                          let
                            val (_, ip) = genToIntPoly "ellinit" m
                            val k = Nf.init {poly = ip, prec = prec, partialMaxOrder = false}
                            val w = weierstrassFromVec "ellinit" (genToNfElt "ellinit" k) (Nf.zero k) v
                          in
                            wrapEllNf (k, Ell.initNf (k, w), w)
                          end
                      | NONE => argErr ("ellinit", "cannot infer number field for curve")
                  end
                else
                  let val w = weierstrassFromVec "ellinit" (asRat "ellinit") Rational.zero v
                  in wrapEllQ (Ell.initQ {model = w, prec = prec}) end
        end
      fun ratModelVec (w : Rational.t Ell.weierstrass) : PG.gen vector =
        Vector.fromList [ratToGen (#a1 w), ratToGen (#a2 w), ratToGen (#a3 w), ratToGen (#a4 w), ratToGen (#a6 w)]
    in
      case gx of
          PG.GStr name =>
            (case EllDb.searchByName (SOME (MathTables.ellHook (#dataCfg c)), name) of
                 entry :: _ =>
                   (case domOpt of
                        NONE => wrapEllQ (Ell.initQ {model = #model entry, prec = prec})
                      | SOME _ => initVecWithDom (ratModelVec (#model entry)))
               | [] => MathError.raiseError (MathError.Domain, "Pari.ellinit", "unknown Cremona curve label: " ^ name))
        | _ =>
            (case unwrapOpt gx of
                 SOME (HEllQ e) =>
                   (case domOpt of
                        NONE => wrapEllQ (Ell.initQ {model = Ell.modelQ e, prec = prec})
                      | SOME _ => initVecWithDom (ratModelVec (Ell.modelQ e)))
               | _ => initVecWithDom (asVec "ellinit" gx))
    end

  fun ellfromj (c : PG.ctx) (xs : args) : PG.gen =
    let val gj = expect1 "ellfromj" xs
    in
      case gj of
          PG.GFfElt (f, j) =>
            let val w = Ell.fromJCtx (FiniteField.fieldCtx f) j
            in wrapEllFf (f, Ell.initFf (f, w), w) end
        | PG.GIntMod (r, e) =>
            let
              val f = FiniteField.initSparse (Zn.modulus r, 1)
              val j = FiniteField.ofInt (f, Zn.lift e)
              val w = Ell.fromJCtx (FiniteField.fieldCtx f) j
            in
              wrapEllFf (f, Ell.initFf (f, w), w)
            end
        | PG.GPadic (f, j) =>
            let
              val rp = if Padic.isZero j then Int.max (1, Padic.valuation j) else Int.max (1, Padic.relPrec j)
              val () = MathBudget.checkSeriesTerms (#budget c, "Pari.ellfromj", rp)
              val w = Ell.fromJCtx (#field (Padic.valuedFieldCtx (f, rp))) j
            in
              wrapEllPadic (f, rp, Ell.initPadic (f, w, rp), w)
            end
        | PG.GReal _ =>
            let val prec = #bitPrec c
                val w = Ell.fromJCtx (cFieldCtx prec) (PG.toComplexBall (c, gj))
            in wrapEllC (prec, Ell.initC prec w, w) end
        | PG.GComplex _ =>
            let val prec = #bitPrec c
                val w = Ell.fromJCtx (cFieldCtx prec) (PG.toComplexBall (c, gj))
            in wrapEllC (prec, Ell.initC prec w, w) end
        | _ =>
            let val w = Ell.fromJCtx RingCtx.ratFieldCtx (asRat "ellfromj" gj)
            in wrapEllQ (Ell.initQ {model = w, prec = #bitPrec c}) end
    end

  fun ellfromeqn (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (geq, ptOpt) =
        case xs of
            [eq] => (eq, NONE)
          | [eq, gpt] =>
              if isEmptyOrZeroOpt gpt then (eq, NONE)
              else
                let val pv = asVec "ellfromeqn" gpt
                in
                  if Vector.length pv = 2 then
                    (eq, SOME (asRat "ellfromeqn" (Vector.sub (pv, 0)),
                               asRat "ellfromeqn" (Vector.sub (pv, 1))))
                  else argErr ("ellfromeqn", "expected point [x, y]")
                end
          | _ => argErr ("ellfromeqn", "expected (P, [pt])")
      val coeffs = Vector.map (asRat "ellfromeqn") (asVec "ellfromeqn" geq)
      val w = Ell.fromEqn (coeffs, ptOpt)
    in
      PG.GVec (Vector.fromList [
        ratToGen (#a1 w), ratToGen (#a2 w), ratToGen (#a3 w), ratToGen (#a4 w), ratToGen (#a6 w)
      ])
    end

  fun ellchangecurve (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gch) = expect2 "ellchangecurve" xs
    in
      case unwrapOpt ge of
          SOME (HEllQ e) =>
            let
              val ch = genToEllChange "ellchangecurve" (asRat "ellchangecurve") gch
              val w = Ell.changeCurveCtx RingCtx.ratFieldCtx (Ell.modelQ e, ch)
            in
              wrapEllQ (Ell.initQ {model = w, prec = #bitPrec c})
            end
        | SOME (HEllNf (k, _, w)) =>
            let
              val ch = genToEllChange "ellchangecurve" (genToNfElt "ellchangecurve" k) gch
              val w2 = Ell.changeCurveCtx (Nf.fieldCtx k) (w, ch)
            in
              wrapEllNf (k, Ell.initNf (k, w2), w2)
            end
        | SOME (HEllFf (f, _, w)) =>
            let
              val ch = genToEllChange "ellchangecurve" (genToFfElt "ellchangecurve" f) gch
              val w2 = Ell.changeCurveCtx (FiniteField.fieldCtx f) (w, ch)
            in
              wrapEllFf (f, Ell.initFf (f, w2), w2)
            end
        | SOME (HEllC (_, w)) =>
            let
              val prec = #bitPrec c
              val ch = genToEllChange "ellchangecurve" (fn z => PG.toComplexBall (c, z)) gch
              val w2 = Ell.changeCurveCtx (cFieldCtx prec) (w, ch)
            in
              wrapEllC (prec, Ell.initC prec w2, w2)
            end
        | SOME (HEllPadic (f, rp, _, w)) =>
            let
              val ch = genToEllChange "ellchangecurve" (genToPadicElt "ellchangecurve" f rp) gch
              val w2 = Ell.changeCurveCtx (#field (Padic.valuedFieldCtx (f, rp))) (w, ch)
            in
              wrapEllPadic (f, rp, Ell.initPadic (f, w2, rp), w2)
            end
        | _ =>
            let
              val e = unwrapEllQ c "ellchangecurve" ge
              val ch = genToEllChange "ellchangecurve" (asRat "ellchangecurve") gch
              val w = Ell.changeCurveCtx RingCtx.ratFieldCtx (Ell.modelQ e, ch)
            in
              wrapEllQ (Ell.initQ {model = w, prec = #bitPrec c})
            end
    end

  fun ellchangepoint (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gpt, gch) = expect2 "ellchangepoint" xs
      val ch = genToEllChange "ellchangepoint" (asRat "ellchangepoint") gch
      val pt = genToEllPoint "ellchangepoint" (asRat "ellchangepoint") gpt
    in
      ellPointToGen ratToGen (Ell.changePointCtx RingCtx.ratFieldCtx (pt, ch))
    end

  fun ellchangepointinv (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gpt, gch) = expect2 "ellchangepointinv" xs
      val ch = genToEllChange "ellchangepointinv" (asRat "ellchangepointinv") gch
      val pt = genToEllPoint "ellchangepointinv" (asRat "ellchangepointinv") gpt
    in
      ellPointToGen ratToGen (Ell.changePointInvCtx RingCtx.ratFieldCtx (pt, ch))
    end

  fun ellchangecompose (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (g1, g2) = expect2 "ellchangecompose" xs
      val c1 = genToEllChange "ellchangecompose" (asRat "ellchangecompose") g1
      val c2 = genToEllChange "ellchangecompose" (asRat "ellchangecompose") g2
    in
      ellChangeToGen ratToGen (Ell.changeComposeCtx RingCtx.ratFieldCtx (c1, c2))
    end

  fun ellchangeinvert (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val ch = genToEllChange "ellchangeinvert" (asRat "ellchangeinvert") (expect1 "ellchangeinvert" xs)
    in
      ellChangeToGen ratToGen (Ell.changeInvertCtx RingCtx.ratFieldCtx ch)
    end

  fun ellisoncurve (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gpt) = expect2 "ellisoncurve" xs
    in
      case unwrapOpt ge of
          SOME (HEllQ e) =>
            boolToGen (Ell.isOnCurveCtx RingCtx.ratFieldCtx (Ell.modelQ e, genToEllPoint "ellisoncurve" (asRat "ellisoncurve") gpt))
        | SOME (HEllNf (k, _, w)) =>
            boolToGen (Ell.isOnCurveCtx (Nf.fieldCtx k) (w, genToEllPoint "ellisoncurve" (genToNfElt "ellisoncurve" k) gpt))
        | SOME (HEllFf (f, _, w)) =>
            boolToGen (Ell.isOnCurveCtx (FiniteField.fieldCtx f) (w, genToEllPoint "ellisoncurve" (genToFfElt "ellisoncurve" f) gpt))
        | SOME (HEllC (_, w)) =>
            boolToGen (Ell.isOnCurveCtx (cFieldCtx (#bitPrec c)) (w, genToEllPoint "ellisoncurve" (fn z => PG.toComplexBall (c, z)) gpt))
        | SOME (HEllPadic (f, rp, _, w)) =>
            boolToGen (Ell.isOnCurveCtx (#field (Padic.valuedFieldCtx (f, rp))) (w, genToEllPoint "ellisoncurve" (genToPadicElt "ellisoncurve" f rp) gpt))
        | _ =>
            let val e = unwrapEllQ c "ellisoncurve" ge
            in boolToGen (Ell.isOnCurveCtx RingCtx.ratFieldCtx (Ell.modelQ e, genToEllPoint "ellisoncurve" (asRat "ellisoncurve") gpt)) end
    end

  fun ellordinate (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gx) = expect2 "ellordinate" xs
    in
      case unwrapOpt ge of
          SOME (HEllQ e) =>
            PG.GVec (Vector.fromList (List.map ratToGen (Ell.ordinateQ (e, asRat "ellordinate" gx))))
        | SOME (HEllFf (f, _, w)) =>
            let
              val x = genToFfElt "ellordinate" f gx
              val x2 = FiniteField.mul (f, x, x)
              val x3 = FiniteField.mul (f, x2, x)
              val b = FiniteField.add (f, FiniteField.mul (f, #a1 w, x), #a3 w)
              val rhs = FiniteField.add (f, x3,
                FiniteField.add (f, FiniteField.mul (f, #a2 w, x2),
                  FiniteField.add (f, FiniteField.mul (f, #a4 w, x), #a6 w)))
              val poly = Vector.fromList [FiniteField.neg (f, rhs), b, FiniteField.one f]
              val roots = PolyCtx.rootsFiniteField (FiniteField.finiteFieldCtx f) poly
            in
              PG.GVec (Vector.fromList (List.map (fn (r, _) => PG.GFfElt (f, r)) roots))
            end
        | SOME (HEllNf (k, _, w)) =>
            let
              val x = genToNfElt "ellordinate" k gx
              val x2 = Nf.eltMul (k, x, x)
              val x3 = Nf.eltMul (k, x2, x)
              val b = Nf.eltAdd (k, Nf.eltMul (k, #a1 w, x), #a3 w)
              val rhs = Nf.eltAdd (k, x3,
                Nf.eltAdd (k, Nf.eltMul (k, #a2 w, x2),
                  Nf.eltAdd (k, Nf.eltMul (k, #a4 w, x), #a6 w)))
              val poly = Vector.fromList [Nf.eltSub (k, Nf.zero k, rhs), b, Nf.one k]
              val ys = Nf.rootsPoly (k, poly)
            in
              PG.GVec (Vector.fromList (List.map nfEltToCol ys))
            end
        | SOME (HEllC (_, w)) =>
            let
              val prec = #bitPrec c
              val x = PG.toComplexBall (c, gx)
              val x2 = ComplexBall.mul prec (x, x)
              val x3 = ComplexBall.mul prec (x2, x)
              val b = ComplexBall.add prec (ComplexBall.mul prec (#a1 w, x), #a3 w)
              val rhs = ComplexBall.add prec (x3,
                ComplexBall.add prec (ComplexBall.mul prec (#a2 w, x2),
                  ComplexBall.add prec (ComplexBall.mul prec (#a4 w, x), #a6 w)))
              val disc = ComplexBall.add prec (ComplexBall.mul prec (b, b),
                ComplexBall.mul prec (ComplexBall.fromInt 4, rhs))
              val sq = ComplexBall.sqrt prec disc
              val twoC = ComplexBall.fromInt 2
              val negB = ComplexBall.neg b
              val y1 = ComplexBall.divide prec (ComplexBall.add prec (negB, sq), twoC)
              val y2 = ComplexBall.divide prec (ComplexBall.sub prec (negB, sq), twoC)
            in
              PG.GVec (Vector.fromList [cballToGen y1, cballToGen y2])
            end
        | SOME (HEllPadic (f, rp, _, w)) =>
            let
              val x = genToPadicElt "ellordinate" f rp gx
              val x2 = Padic.mul (f, x, x)
              val x3 = Padic.mul (f, x2, x)
              val b = Padic.add (f, Padic.mul (f, #a1 w, x), #a3 w)
              val rhs = Padic.add (f, x3,
                Padic.add (f, Padic.mul (f, #a2 w, x2),
                  Padic.add (f, Padic.mul (f, #a4 w, x), #a6 w)))
            in
              if Padic.prime f <> twoI then
                let
                  val twoP = Padic.fromInt (f, twoI, rp)
                  val fourP = Padic.fromInt (f, IntInf.fromInt 4, rp)
                  val disc = Padic.add (f, Padic.mul (f, b, b), Padic.mul (f, fourP, rhs))
                  val negB = Padic.neg (f, b)
                in
                  if Padic.isZero disc then
                    PG.GVec (Vector.fromList [PG.GPadic (f, Padic.divF (f, negB, twoP))])
                  else
                    (case Padic.sqrtOpt (f, disc) of
                         NONE => PG.GVec (Vector.fromList [])
                       | SOME sq =>
                           PG.GVec (Vector.fromList [
                             PG.GPadic (f, Padic.divF (f, Padic.add (f, negB, sq), twoP)),
                             PG.GPadic (f, Padic.divF (f, Padic.sub (f, negB, sq), twoP))
                           ]))
                end
              else if Padic.isZero b then
                (case Padic.sqrtOpt (f, rhs) of
                     NONE => PG.GVec (Vector.fromList [])
                   | SOME sq => PG.GVec (Vector.fromList [PG.GPadic (f, sq), PG.GPadic (f, Padic.neg (f, sq))]))
              else
                MathError.raiseError (MathError.Unsupported, "Pari.ellordinate",
                  "ellordinate over Q_2 with nonzero linear term is not supported")
            end
        | _ =>
            let val e = unwrapEllQ c "ellordinate" ge
            in PG.GVec (Vector.fromList (List.map ratToGen (Ell.ordinateQ (e, asRat "ellordinate" gx)))) end
    end

  fun elladd (c : PG.ctx) (xs : args) : PG.gen =
    let val (ge, gp, gq) = expect3 "elladd" xs
    in
      case unwrapOpt ge of
          SOME (HEllQ e) =>
            let val w = Ell.modelQ e
                val p = genToEllPoint "elladd" (asRat "elladd") gp
                val q = genToEllPoint "elladd" (asRat "elladd") gq
            in ellPointToGen ratToGen (Ell.addCtx RingCtx.ratFieldCtx (w, p, q)) end
        | SOME (HEllNf (k, _, w)) =>
            let val p = genToEllPoint "elladd" (genToNfElt "elladd" k) gp
                val q = genToEllPoint "elladd" (genToNfElt "elladd" k) gq
            in ellPointToGen nfEltToCol (Ell.addCtx (Nf.fieldCtx k) (w, p, q)) end
        | SOME (HEllFf (f, _, w)) =>
            let val p = genToEllPoint "elladd" (genToFfElt "elladd" f) gp
                val q = genToEllPoint "elladd" (genToFfElt "elladd" f) gq
            in ellPointToGen (fn u => PG.GFfElt (f, u)) (Ell.addCtx (FiniteField.fieldCtx f) (w, p, q)) end
        | SOME (HEllC (_, w)) =>
            let val p = genToEllPoint "elladd" (fn z => PG.toComplexBall (c, z)) gp
                val q = genToEllPoint "elladd" (fn z => PG.toComplexBall (c, z)) gq
            in ellPointToGen cballToGen (Ell.addCtx (cFieldCtx (#bitPrec c)) (w, p, q)) end
        | SOME (HEllPadic (f, rp, _, w)) =>
            let val p = genToEllPoint "elladd" (genToPadicElt "elladd" f rp) gp
                val q = genToEllPoint "elladd" (genToPadicElt "elladd" f rp) gq
            in ellPointToGen (fn u => PG.GPadic (f, u)) (Ell.addCtx (#field (Padic.valuedFieldCtx (f, rp))) (w, p, q)) end
        | _ =>
            let val e = unwrapEllQ c "elladd" ge
                val w = Ell.modelQ e
                val p = genToEllPoint "elladd" (asRat "elladd") gp
                val q = genToEllPoint "elladd" (asRat "elladd") gq
            in ellPointToGen ratToGen (Ell.addCtx RingCtx.ratFieldCtx (w, p, q)) end
    end

  fun ellsub (c : PG.ctx) (xs : args) : PG.gen =
    let val (ge, gp, gq) = expect3 "ellsub" xs
    in
      case unwrapOpt ge of
          SOME (HEllQ e) =>
            let val w = Ell.modelQ e
                val p = genToEllPoint "ellsub" (asRat "ellsub") gp
                val q = genToEllPoint "ellsub" (asRat "ellsub") gq
            in ellPointToGen ratToGen (Ell.subCtx RingCtx.ratFieldCtx (w, p, q)) end
        | SOME (HEllNf (k, _, w)) =>
            let val p = genToEllPoint "ellsub" (genToNfElt "ellsub" k) gp
                val q = genToEllPoint "ellsub" (genToNfElt "ellsub" k) gq
            in ellPointToGen nfEltToCol (Ell.subCtx (Nf.fieldCtx k) (w, p, q)) end
        | SOME (HEllFf (f, _, w)) =>
            let val p = genToEllPoint "ellsub" (genToFfElt "ellsub" f) gp
                val q = genToEllPoint "ellsub" (genToFfElt "ellsub" f) gq
            in ellPointToGen (fn u => PG.GFfElt (f, u)) (Ell.subCtx (FiniteField.fieldCtx f) (w, p, q)) end
        | SOME (HEllC (_, w)) =>
            let val p = genToEllPoint "ellsub" (fn z => PG.toComplexBall (c, z)) gp
                val q = genToEllPoint "ellsub" (fn z => PG.toComplexBall (c, z)) gq
            in ellPointToGen cballToGen (Ell.subCtx (cFieldCtx (#bitPrec c)) (w, p, q)) end
        | SOME (HEllPadic (f, rp, _, w)) =>
            let val p = genToEllPoint "ellsub" (genToPadicElt "ellsub" f rp) gp
                val q = genToEllPoint "ellsub" (genToPadicElt "ellsub" f rp) gq
            in ellPointToGen (fn u => PG.GPadic (f, u)) (Ell.subCtx (#field (Padic.valuedFieldCtx (f, rp))) (w, p, q)) end
        | _ =>
            let val e = unwrapEllQ c "ellsub" ge
                val w = Ell.modelQ e
                val p = genToEllPoint "ellsub" (asRat "ellsub") gp
                val q = genToEllPoint "ellsub" (asRat "ellsub") gq
            in ellPointToGen ratToGen (Ell.subCtx RingCtx.ratFieldCtx (w, p, q)) end
    end

  fun ellneg (c : PG.ctx) (xs : args) : PG.gen =
    let val (ge, gp) = expect2 "ellneg" xs
    in
      case unwrapOpt ge of
          SOME (HEllQ e) =>
            ellPointToGen ratToGen (Ell.negCtx RingCtx.ratFieldCtx (Ell.modelQ e, genToEllPoint "ellneg" (asRat "ellneg") gp))
        | SOME (HEllNf (k, _, w)) =>
            ellPointToGen nfEltToCol (Ell.negCtx (Nf.fieldCtx k) (w, genToEllPoint "ellneg" (genToNfElt "ellneg" k) gp))
        | SOME (HEllFf (f, _, w)) =>
            ellPointToGen (fn u => PG.GFfElt (f, u)) (Ell.negCtx (FiniteField.fieldCtx f) (w, genToEllPoint "ellneg" (genToFfElt "ellneg" f) gp))
        | SOME (HEllC (_, w)) =>
            ellPointToGen cballToGen (Ell.negCtx (cFieldCtx (#bitPrec c)) (w, genToEllPoint "ellneg" (fn z => PG.toComplexBall (c, z)) gp))
        | SOME (HEllPadic (f, rp, _, w)) =>
            ellPointToGen (fn u => PG.GPadic (f, u)) (Ell.negCtx (#field (Padic.valuedFieldCtx (f, rp))) (w, genToEllPoint "ellneg" (genToPadicElt "ellneg" f rp) gp))
        | _ =>
            let val e = unwrapEllQ c "ellneg" ge
            in ellPointToGen ratToGen (Ell.negCtx RingCtx.ratFieldCtx (Ell.modelQ e, genToEllPoint "ellneg" (asRat "ellneg") gp)) end
    end

  fun ellmul (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, gn) = expect3 "ellmul" xs
      val n = asInt "ellmul" gn
    in
      case unwrapOpt ge of
          SOME (HEllQ e) =>
            ellPointToGen ratToGen (Ell.mulCtx RingCtx.ratFieldCtx (Ell.modelQ e, genToEllPoint "ellmul" (asRat "ellmul") gp, n))
        | SOME (HEllNf (k, _, w)) =>
            ellPointToGen nfEltToCol (Ell.mulCtx (Nf.fieldCtx k) (w, genToEllPoint "ellmul" (genToNfElt "ellmul" k) gp, n))
        | SOME (HEllFf (f, _, w)) =>
            ellPointToGen (fn u => PG.GFfElt (f, u)) (Ell.mulCtx (FiniteField.fieldCtx f) (w, genToEllPoint "ellmul" (genToFfElt "ellmul" f) gp, n))
        | SOME (HEllC (_, w)) =>
            ellPointToGen cballToGen (Ell.mulCtx (cFieldCtx (#bitPrec c)) (w, genToEllPoint "ellmul" (fn z => PG.toComplexBall (c, z)) gp, n))
        | SOME (HEllPadic (f, rp, _, w)) =>
            ellPointToGen (fn u => PG.GPadic (f, u)) (Ell.mulCtx (#field (Padic.valuedFieldCtx (f, rp))) (w, genToEllPoint "ellmul" (genToPadicElt "ellmul" f rp) gp, n))
        | _ =>
            let val e = unwrapEllQ c "ellmul" ge
            in ellPointToGen ratToGen (Ell.mulCtx RingCtx.ratFieldCtx (Ell.modelQ e, genToEllPoint "ellmul" (asRat "ellmul") gp, n)) end
    end

  fun ellpow (c : PG.ctx) (xs : args) : PG.gen = ellmul c xs

  fun elldivpol (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gn, vname) =
        case xs of
            [e, n] => (e, n, "x")
          | [e, n, gv] => (e, n, optVarName "x" gv)
          | _ => argErr ("elldivpol", "expected (E, n, [v])")
      val n = asSmallInt "elldivpol" gn
    in
      case unwrapOpt ge of
          SOME (HEllQ e) =>
            ratPolyToGen (vname, RatPoly.fromCoeffs (Ell.divPolCtx RingCtx.ratFieldCtx (Ell.modelQ e, n)))
        | SOME (HEllNf (k, _, w)) =>
            nfEltPolyToGen (vname, k, Ell.divPolCtx (Nf.fieldCtx k) (w, n))
        | SOME (HEllFf (f, _, w)) =>
            PG.GPol (vname, Vector.map (fn u => PG.GFfElt (f, u)) (Ell.divPolCtx (FiniteField.fieldCtx f) (w, n)))
        | _ =>
            let val e = unwrapEllQ c "elldivpol" ge
            in ratPolyToGen (vname, RatPoly.fromCoeffs (Ell.divPolCtx RingCtx.ratFieldCtx (Ell.modelQ e, n))) end
    end

  fun ellxn (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gn, vname) =
        case xs of
            [e, n] => (e, n, "x")
          | [e, n, gv] => (e, n, optVarName "x" gv)
          | _ => argErr ("ellxn", "expected (E, n, [v])")
      val n = asSmallInt "ellxn" gn
      val e = unwrapEllQ c "ellxn" ge
      val (numP, denP) = Ell.xnCtx RingCtx.ratFieldCtx (Ell.modelQ e, n)
    in
      PG.GVec (Vector.fromList [ratPolyToGen (vname, RatPoly.fromCoeffs numP),
                                 ratPolyToGen (vname, RatPoly.fromCoeffs denP)])
    end

  fun ellisdivisible (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, gn) =
        case xs of
            [e, p, n] => (e, p, n)
          | [e, p, n, _] => (e, p, n)
          | _ => argErr ("ellisdivisible", "expected (E, P, n)")
      val e = unwrapEllQ c "ellisdivisible" ge
      val pt = genToEllPoint "ellisdivisible" (asRat "ellisdivisible") gp
    in
      case Ell.isDivisible (e, pt, asSmallInt "ellisdivisible" gn) of
          SOME q => ellPointToGen ratToGen q
        | NONE => PG.GInt zeroI
    end

  fun ellnonsingularmultiple (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, gpr) = expect3 "ellnonsingularmultiple" xs
      val e = unwrapEllQ c "ellnonsingularmultiple" ge
      val pt = genToEllPoint "ellnonsingularmultiple" (asRat "ellnonsingularmultiple") gp
    in
      PG.GInt (IntInf.fromInt (Ell.nonSingularMultiple (e, pt, asInt "ellnonsingularmultiple" gpr)))
    end

  fun elltors (c : PG.ctx) (xs : args) : PG.gen =
    let
      val ge = case xs of [e] => e | [e, _] => e | _ => argErr ("elltors", "expected (E, [flag])")
    in
      case unwrapOpt ge of
          SOME (HEllNf (_, e, _)) =>
            let val {group = grp, gens} = Ell.torsNf e
            in abGroupToGen (grp, List.map (ellPointToGen nfEltToCol) gens) end
        | _ =>
            let val e = unwrapEllQ c "elltors" ge
                val {group = grp, gens} = Ell.torsQ e
            in abGroupToGen (grp, List.map (ellPointToGen ratToGen) gens) end
    end

  fun ellorder (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp) =
        case xs of
            [e, p] => (e, p)
          | [e, p, _] => (e, p)
          | _ => argErr ("ellorder", "expected (E, P, [ord])")
    in
      case unwrapOpt ge of
          SOME (HEllFf (f, e, w)) =>
            let
              val pt = genToEllPoint "ellorder" (genToFfElt "ellorder" f) gp
            in
              case pt of
                  Ell.Inf => PG.GInt oneI
                | _ =>
                    let
                      val {group = grp, ...} = Ell.groupFf (SOME (MathTables.seaHook (#dataCfg c)), e)
                      val fCtx = FiniteField.fieldCtx f
                      val cyc = List.rev (AbelianGroup.invariants grp)
                      val ordBound =
                        case cyc of
                            [] => AbelianGroup.order grp
                          | d0 :: _ => d0
                      val {factors, ...} = FactorInt.factorInt ordBound
                      fun reduceFactor (ord, (p, _)) =
                        let
                          fun step o0 =
                            if o0 mod p <> zeroI then o0
                            else
                              let val oNext = o0 div p
                              in
                                case Ell.mulCtx fCtx (w, pt, oNext) of
                                    Ell.Inf => step oNext
                                  | Ell.Affine _ => o0
                              end
                        in
                          step ord
                        end
                    in
                      PG.GInt (List.foldl (fn (pe, acc) => reduceFactor (acc, pe)) ordBound factors)
                    end
            end
        | _ =>
            let val e = unwrapEllQ c "ellorder" ge
                val pt = genToEllPoint "ellorder" (asRat "ellorder") gp
            in
              case Ell.orderQ (e, pt) of
                  SOME m => PG.GInt (IntInf.fromInt m)
                | NONE => PG.GInt zeroI
            end
    end

  fun elllog (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, gbase, ordOpt) =
        case xs of
            [e, p, b] => (e, p, b, NONE)
          | [e, p, b, go] => (e, p, b, SOME (asInt "elllog" go))
          | _ => argErr ("elllog", "expected (E, P, A, [o])")
    in
      case unwrapOpt ge of
          SOME (HEllFf (f, e, _)) =>
            let
              val p = genToEllPoint "elllog" (genToFfElt "elllog" f) gp
              val base = genToEllPoint "elllog" (genToFfElt "elllog" f) gbase
            in
              case Ell.logFf (SOME (MathTables.seaHook (#dataCfg c)), e, p, base, ordOpt) of
                  SOME k => PG.GInt k
                | NONE => PG.GVec (Vector.fromList [])
            end
        | _ => argErr ("elllog", "expected elliptic curve over finite field")
    end

  fun ellweilpairing (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, gq, gm) = expect4 "ellweilpairing" xs
      val m = asInt "ellweilpairing" gm
    in
      case unwrapOpt ge of
          SOME (HEllFf (f, _, w)) =>
            let
              val p = genToEllPoint "ellweilpairing" (genToFfElt "ellweilpairing" f) gp
              val q = genToEllPoint "ellweilpairing" (genToFfElt "ellweilpairing" f) gq
            in
              PG.GFfElt (f, Ell.weilPairingCtx (FiniteField.fieldCtx f) (w, p, q, m))
            end
        | SOME (HEllQ e) =>
            let
              val p = genToEllPoint "ellweilpairing" (asRat "ellweilpairing") gp
              val q = genToEllPoint "ellweilpairing" (asRat "ellweilpairing") gq
            in
              ratToGen (Ell.weilPairingCtx RingCtx.ratFieldCtx (Ell.modelQ e, p, q, m))
            end
        | SOME (HEllNf (k, _, w)) =>
            let
              val p = genToEllPoint "ellweilpairing" (genToNfElt "ellweilpairing" k) gp
              val q = genToEllPoint "ellweilpairing" (genToNfElt "ellweilpairing" k) gq
            in
              nfEltToCol (Ell.weilPairingCtx (Nf.fieldCtx k) (w, p, q, m))
            end
        | SOME (HEllC (_, w)) =>
            let
              val p = genToEllPoint "ellweilpairing" (fn z => PG.toComplexBall (c, z)) gp
              val q = genToEllPoint "ellweilpairing" (fn z => PG.toComplexBall (c, z)) gq
            in
              cballToGen (Ell.weilPairingCtx (cFieldCtx (#bitPrec c)) (w, p, q, m))
            end
        | _ => argErr ("ellweilpairing", "expected elliptic curve")
    end

  fun elltatepairing (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, gq, gm) = expect4 "elltatepairing" xs
      val m = asInt "elltatepairing" gm
    in
      case unwrapOpt ge of
          SOME (HEllFf (f, e, _)) =>
            let
              val p = genToEllPoint "elltatepairing" (genToFfElt "elltatepairing" f) gp
              val q = genToEllPoint "elltatepairing" (genToFfElt "elltatepairing" f) gq
            in
              PG.GFfElt (f, Ell.tatePairingFf (e, p, q, m))
            end
        | _ => argErr ("elltatepairing", "expected elliptic curve over finite field")
    end

  fun ellisogeny (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gker, onlyTarget) =
        case xs of
            [e, k] => (e, k, false)
          | [e, k, gf] => (e, k, asInt "ellisogeny" gf <> zeroI)
          | _ => argErr ("ellisogeny", "expected (E, ker, [only_image])")
      fun isoToVec (toG : 'a -> PG.gen) (target : 'a Ell.weierstrass) (wrapH : domain_handle) : PG.gen =
        let
          val wVec = PG.GVec (Vector.fromList [
            toG (#a1 target), toG (#a2 target), toG (#a3 target), toG (#a4 target), toG (#a6 target)
          ])
        in
          if onlyTarget then wVec
          else wrapVec ([wVec], wrapH)
        end
    in
      case unwrapOpt ge of
          SOME (HEllFf (f, _, w)) =>
            let
              val fctx = FiniteField.fieldCtx f
              val ker =
                case gker of
                    PG.GPol (_, cs) => Vector.map (genToFfElt "ellisogeny" f) cs
                  | _ =>
                      let val pt = genToEllPoint "ellisogeny" (genToFfElt "ellisogeny" f) gker
                      in
                        case pt of
                            Ell.Affine (x, _) => Vector.fromList [FiniteField.neg (f, x), FiniteField.one f]
                          | Ell.Inf => Vector.fromList [FiniteField.one f]
                      end
              val iso = Ell.isogenyCtx fctx (w, ker)
            in
              isoToVec (fn u => PG.GFfElt (f, u)) (#target iso) (HEllIsogenyFf (f, iso))
            end
        | _ =>
            let
              val e = unwrapEllQ c "ellisogeny" ge
              val ker =
                case gker of
                    PG.GPol _ => ratPolyFromGen "ellisogeny" gker
                  | _ =>
                      let val pt = genToEllPoint "ellisogeny" (asRat "ellisogeny") gker
                      in
                        case pt of
                            Ell.Affine (x, _) => RatPoly.fromCoeffs (Vector.fromList [Rational.~ x, Rational.one])
                          | Ell.Inf => RatPoly.one
                      end
              val iso = Ell.isogenyCtx RingCtx.ratFieldCtx (Ell.modelQ e, RatPoly.toCoeffs ker)
            in
              isoToVec ratToGen (#target iso) (HEllIsogenyQ iso)
            end
    end

  fun ellisogenyapply (_ : PG.ctx) (xs : args) : PG.gen =
    let val (giso, gpt) = expect2 "ellisogenyapply" xs
    in
      case unwrapOpt giso of
          SOME (HEllIsogenyQ iso) =>
            ellPointToGen ratToGen (Ell.isogenyApplyCtx RingCtx.ratFieldCtx
              (iso, genToEllPoint "ellisogenyapply" (asRat "ellisogenyapply") gpt))
        | SOME (HEllIsogenyFf (f, iso)) =>
            ellPointToGen (fn u => PG.GFfElt (f, u)) (Ell.isogenyApplyCtx (FiniteField.fieldCtx f)
              (iso, genToEllPoint "ellisogenyapply" (genToFfElt "ellisogenyapply" f) gpt))
        | _ => argErr ("ellisogenyapply", "expected isogeny from ellisogeny")
    end

  fun ellisomat (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, flag) =
        case xs of
            [e] => (e, 0)
          | [e, _] => (e, 0)
          | [e, _, gf] => (e, asSmallInt "ellisomat" gf)
          | _ => argErr ("ellisomat", "expected (E, [p], [flag])")
      val e = unwrapEllQ c "ellisomat" ge
      val {curves, degrees} = Ell.isomatQ e
    in
      if flag = 1 then PG.GVec (Vector.fromList (List.map wrapEllQ curves))
      else
        PG.GVec (Vector.fromList [
          PG.GVec (Vector.fromList (List.map wrapEllQ curves)),
          intMatToGen degrees
        ])
    end

  fun ellisotree (c : PG.ctx) (xs : args) : PG.gen =
    let
      val e = unwrapEllQ c "ellisotree" (expect1 "ellisotree" xs)
      val {curves, edges} = Ell.isotreeQ e
    in
      PG.GVec (Vector.fromList [
        PG.GVec (Vector.fromList (List.map wrapEllQ curves)),
        PG.GVec (Vector.fromList (List.map (fn (u, v, d) =>
          PG.GVec (Vector.fromList [
            PG.GInt (IntInf.fromInt (u + 1)),
            PG.GInt (IntInf.fromInt (v + 1)),
            PG.GInt (IntInf.fromInt d)
          ])) edges))
      ])
    end

  fun ellisisom (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (g1, g2) = expect2 "ellisisom" xs
      val e1 = unwrapEllQ c "ellisisom" g1
      val e2 = unwrapEllQ c "ellisisom" g2
    in
      case Ell.isIsomQ (e1, e2) of
          SOME ch => ellChangeToGen ratToGen ch
        | NONE => PG.GInt zeroI
    end

  fun elliscm (c : PG.ctx) (xs : args) : PG.gen =
    let val e = unwrapEllQ c "elliscm" (expect1 "elliscm" xs)
    in
      case Ell.isCmQ e of
          SOME d => PG.GInt d
        | NONE => PG.GInt zeroI
    end

  fun ellissupersingular (_ : PG.ctx) (xs : args) : PG.gen =
    let val ge = case xs of [e] => e | [e, _] => e | _ => argErr ("ellissupersingular", "expected (E, [p])")
    in
      case unwrapOpt ge of
          SOME (HEllFf (_, e, _)) => boolToGen (Ell.isSupersingularFf e)
        | _ => argErr ("ellissupersingular", "expected elliptic curve over finite field")
    end

  fun ellsupersingularj (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val gp = case xs of [p] => p | [p, _] => p | _ => argErr ("ellsupersingularj", "expected (p, [v])")
      val (f, j) = Ell.supersingularJ (asInt "ellsupersingularj" gp)
    in
      PG.GFfElt (f, j)
    end

  fun elllocalred (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp) = expect2 "elllocalred" xs
      val e = unwrapEllQ c "elllocalred" ge
      val {condExp, kodairaCode, change, tamagawa} = Ell.localRed (e, asInt "elllocalred" gp)
    in
      PG.GVec (Vector.fromList [
        PG.GInt (IntInf.fromInt condExp),
        PG.GStr kodairaCode,
        ellChangeToGen ratToGen change,
        PG.GInt (IntInf.fromInt tamagawa)
      ])
    end

  fun ellglobalred (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [ge] =>
          let
            val e = unwrapEllQ c "ellglobalred" ge
            val {conductor, change, tamagawaProd, ...} = Ell.globalRed e
          in
            PG.GVec (Vector.fromList [
              PG.GInt conductor,
              ellChangeToGen ratToGen change,
              PG.GInt tamagawaProd
            ])
          end
      | [ge, _] => ellglobalred c [ge]
      | _ => argErr ("ellglobalred", "expected (E, [flag])")

  fun ellminimalmodel (c : PG.ctx) (xs : args) : PG.gen =
    let
      val ge = case xs of [e] => e | [e, _] => e | _ => argErr ("ellminimalmodel", "expected (E)")
      val e = unwrapEllQ c "ellminimalmodel" ge
      val (minE, _) = Ell.minimalModel e
    in
      wrapEllQ minE
    end

  fun ellminimaldisc (c : PG.ctx) (xs : args) : PG.gen =
    PG.GInt (Ell.minimalDisc (unwrapEllQ c "ellminimaldisc" (expect1 "ellminimaldisc" xs)))

  fun ellintegralmodel (c : PG.ctx) (xs : args) : PG.gen =
    let
      val ge = case xs of [e] => e | [e, _] => e | _ => argErr ("ellintegralmodel", "expected (E)")
      val e = unwrapEllQ c "ellintegralmodel" ge
      val (intE, _) = Ell.integralModel e
    in
      wrapEllQ intE
    end

  fun ellminimaltwist (c : PG.ctx) (xs : args) : PG.gen =
    let
      val ge = case xs of [e] => e | [e, _] => e | _ => argErr ("ellminimaltwist", "expected (E, [flag])")
    in
      PG.GInt (Ell.minimalTwist (unwrapEllQ c "ellminimaltwist" ge))
    end

  fun elltamagawa (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, pOpt) =
        case xs of
            [e] => (e, NONE)
          | [e, gp] => (e, SOME (asInt "elltamagawa" gp))
          | _ => argErr ("elltamagawa", "expected (E, [p])")
    in
      PG.GInt (Ell.tamagawa (unwrapEllQ c "elltamagawa" ge, pOpt))
    end

  fun ellrootno (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, pOpt) =
        case xs of
            [e] => (e, NONE)
          | [e, gp] =>
              (case gp of
                   PG.GVec v =>
                     if Vector.length v = 0 then (e, NONE)
                     else argErr ("ellrootno", "expected prime p or 0")
                 | _ => (e, SOME (asInt "ellrootno" gp)))
          | _ => argErr ("ellrootno", "expected (E, [p])")
    in
      PG.GInt (IntInf.fromInt (Ell.rootNo (unwrapEllQ c "ellrootno" ge, pOpt)))
    end

  fun elltwist (c : PG.ctx) (xs : args) : PG.gen =
    let val (ge, gd) = expect2 "elltwist" xs
    in wrapEllQ (Ell.twist (unwrapEllQ c "elltwist" ge, asInt "elltwist" gd)) end

  fun ellap (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [ge] =>
          (case unwrapOpt ge of
               SOME (HEllFf (_, e, _)) => PG.GInt (Ell.traceFf (SOME (MathTables.seaHook (#dataCfg c)), e))
             | _ => argErr ("ellap", "expected (E, p) or finite-field curve E"))
      | [ge, gp] =>
          let val e = unwrapEllQ c "ellap" ge
          in PG.GInt (Ell.ap (e, asInt "ellap" gp)) end
      | _ => argErr ("ellap", "expected (E, [p])")

  fun ellak (c : PG.ctx) (xs : args) : PG.gen =
    let val (ge, gn) = expect2 "ellak" xs
    in PG.GInt (Ell.ak (unwrapEllQ c "ellak" ge, asInt "ellak" gn)) end

  fun ellan (c : PG.ctx) (xs : args) : PG.gen =
    let val (ge, gn) = expect2 "ellan" xs
    in PG.GVec (Vector.map PG.GInt (Ell.an (unwrapEllQ c "ellan" ge, asSmallInt "ellan" gn))) end

  fun ellcard (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [ge] =>
          (case unwrapOpt ge of
               SOME (HEllFf (_, e, _)) => PG.GInt (Ell.cardFf (SOME (MathTables.seaHook (#dataCfg c)), e))
             | _ => argErr ("ellcard", "expected finite-field elliptic curve or (E, p)"))
      | [ge, gp] =>
          let
            val e = unwrapEllQ c "ellcard" ge
            val (_, eFf, _) = qCurveToFf "ellcard" e (asInt "ellcard" gp)
          in
            PG.GInt (Ell.cardFf (SOME (MathTables.seaHook (#dataCfg c)), eFf))
          end
      | _ => argErr ("ellcard", "expected (E, [p])")

  fun ellsea (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [ge] => ellcard c [ge]
      | [ge, _] => ellcard c [ge]
      | _ => argErr ("ellsea", "expected (E, [tors])")

  fun elltrace (c : PG.ctx) (xs : args) : PG.gen = ellap c xs

  fun ellgroup (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, pOpt, flag) =
        case xs of
            [e] => (e, NONE, 0)
          | [e, g2] =>
              (case unwrapOpt e of
                   SOME (HEllFf _) => (e, NONE, asSmallInt "ellgroup" g2)
                 | _ => (e, SOME (asInt "ellgroup" g2), 0))
          | [e, gp, gf] =>
              (case unwrapOpt e of
                   SOME (HEllFf _) =>
                     if isEmptyOrZeroOpt gp then (e, NONE, asSmallInt "ellgroup" gf)
                     else (e, SOME (asInt "ellgroup" gp), asSmallInt "ellgroup" gf)
                 | _ => (e, SOME (asInt "ellgroup" gp), asSmallInt "ellgroup" gf))
          | _ => argErr ("ellgroup", "expected (E, [p], [flag])")
      val (f, eFf) =
        case (unwrapOpt ge, pOpt) of
            (SOME (HEllFf (f, e, _)), _) => (f, e)
          | (_, SOME p) =>
              let val (f, e, _) = qCurveToFf "ellgroup" (unwrapEllQ c "ellgroup" ge) p
              in (f, e) end
          | _ => argErr ("ellgroup", "expected finite-field curve or (E, p)")
      val {group = grp, gens} = Ell.groupFf (SOME (MathTables.seaHook (#dataCfg c)), eFf)
      val cycG = PG.GVec (Vector.fromList (List.map PG.GInt (List.rev (AbelianGroup.invariants grp))))
    in
      if flag = 0 then cycG
      else if flag = 1 then
        abGroupToGen (grp, List.map (ellPointToGen (fn u => PG.GFfElt (f, u))) gens)
      else argErr ("ellgroup", "flag must be 0 or 1")
    end

  fun ellcharpoly (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, pOpt, vname) =
        case xs of
            [e] => (e, NONE, "x")
          | [e, g2] =>
              (case unwrapOpt e of
                   SOME (HEllFf _) => (e, NONE, optVarName "x" g2)
                 | _ => (e, SOME (asInt "ellcharpoly" g2), "x"))
          | [e, gp, gv] => (e, SOME (asInt "ellcharpoly" gp), optVarName "x" gv)
          | _ => argErr ("ellcharpoly", "expected (E, [p], [v])")
      val eFf =
        case (unwrapOpt ge, pOpt) of
            (SOME (HEllFf (_, e, _)), _) => e
          | (_, SOME p) => #2 (qCurveToFf "ellcharpoly" (unwrapEllQ c "ellcharpoly" ge) p)
          | _ => argErr ("ellcharpoly", "expected finite-field curve or (E, p)")
    in
      intPolyToGen (vname, Ell.charPolyFf (SOME (MathTables.seaHook (#dataCfg c)), eFf))
    end

  fun ellmodulareqn (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gn, vx, vy) =
        case xs of
            [n] => (n, "x", "y")
          | [n, gx] => (n, optVarName "x" gx, "y")
          | [n, gx, gy] => (n, optVarName "x" gx, optVarName "y" gy)
          | _ => argErr ("ellmodulareqn", "expected (N, [x], [y])")
      val _ = vy
      val cols = Ell.modularEqn (SOME (MathTables.seaHook (#dataCfg c)), asSmallInt "ellmodulareqn" gn)
    in
      PG.GPol (vx, Vector.map (fn p => intPolyToGen (vy, p)) cols)
    end

  fun ellperiods (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, flag) =
        case xs of
            [e] => (e, 0)
          | [e, gf] => (e, asSmallInt "ellperiods" gf)
          | _ => argErr ("ellperiods", "expected (E, [flag])")
      val ec = unwrapEllC c "ellperiods" ge
      val {omega1, omega2, ...} = Ell.periods (#bitPrec c) ec
      val omVec = PG.GVec (Vector.fromList [cballToGen omega1, cballToGen omega2])
    in
      if flag = 1 then
        let val (e1, e2) = Ell.eta (#bitPrec c) ec
        in PG.GVec (Vector.fromList [omVec, PG.GVec (Vector.fromList [cballToGen e1, cballToGen e2])]) end
      else omVec
    end

  fun elleta (c : PG.ctx) (xs : args) : PG.gen =
    let
      val ec = unwrapEllC c "elleta" (expect1 "elleta" xs)
      val (e1, e2) = Ell.eta (#bitPrec c) ec
    in
      PG.GVec (Vector.fromList [cballToGen e1, cballToGen e2])
    end

  fun elleisnum (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gk, normFlag) =
        case xs of
            [e, k] => (e, k, false)
          | [e, k, gf] => (e, k, asInt "elleisnum" gf <> zeroI)
          | _ => argErr ("elleisnum", "expected (E, k, [flag])")
      val ec = unwrapEllC c "elleisnum" ge
    in
      cballToGen (Ell.eisNum (#bitPrec c) (ec, asSmallInt "elleisnum" gk, normFlag))
    end

  fun ellwp (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gz, flag) =
        case xs of
            [e, z] => (e, z, 0)
          | [e, z, gf] => (e, z, asSmallInt "ellwp" gf)
          | _ => argErr ("ellwp", "expected (E, z, [flag])")
      val ec = unwrapEllC c "ellwp" ge
      val (w, wp) = Ell.wp (#bitPrec c) (ec, PG.toComplexBall (c, gz))
    in
      if flag = 1 then PG.GVec (Vector.fromList [cballToGen w, cballToGen wp])
      else cballToGen w
    end

  fun ellzeta (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gz) = expect2 "ellzeta" xs
      val ec = unwrapEllC c "ellzeta" ge
    in
      cballToGen (Ell.zeta (#bitPrec c) (ec, PG.toComplexBall (c, gz)))
    end

  fun ellsigma (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gz, flag) =
        case xs of
            [e, z] => (e, z, 0)
          | [e, z, gf] => (e, z, asSmallInt "ellsigma" gf)
          | _ => argErr ("ellsigma", "expected (E, z, [flag])")
      val ec = unwrapEllC c "ellsigma" ge
      val prec = #bitPrec c
      val sigVal = Ell.sigma prec (ec, PG.toComplexBall (c, gz))
    in
      if flag = 0 then cballToGen sigVal
      else if flag = 1 then cballToGen (ComplexElem.ln prec sigVal)
      else argErr ("ellsigma", "flag must be 0 or 1")
    end

  fun ellj (c : PG.ctx) (xs : args) : PG.gen =
    cballToGen (Ell.ellJ (#bitPrec c) (PG.toComplexBall (c, expect1 "ellj" xs)))

  fun ellpointtoz (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gpt) = expect2 "ellpointtoz" xs
      val ec = unwrapEllC c "ellpointtoz" ge
      val pt = genToEllPoint "ellpointtoz" (fn z => PG.toComplexBall (c, z)) gpt
    in
      cballToGen (Ell.pointToZ (#bitPrec c) (ec, pt))
    end

  fun ellztopoint (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gz) = expect2 "ellztopoint" xs
      val ec = unwrapEllC c "ellztopoint" ge
    in
      ellPointToGen cballToGen (Ell.zToPoint (#bitPrec c) (ec, PG.toComplexBall (c, gz)))
    end

  fun elltaniyama (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, nTerms) =
        case xs of
            [e] => (e, #seriesPrec c)
          | [e, gn] => (e, asSmallInt "elltaniyama" gn)
          | _ => argErr ("elltaniyama", "expected (E, [n])")
      val e = unwrapEllQ c "elltaniyama" ge
      val (sx, sy) = Ell.taniyama (e, nTerms)
    in
      PG.GVec (Vector.fromList [serRatToGen ("x", sx), serRatToGen ("x", sy)])
    end

  fun ellformaldifferential (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, nTerms) =
        case xs of
            [e] => (e, #seriesPrec c)
          | [e, gn] => (e, asSmallInt "ellformaldifferential" gn)
          | _ => argErr ("ellformaldifferential", "expected (E, [n])")
    in
      serRatToGen ("t", Ell.formalDiff (unwrapEllQ c "ellformaldifferential" ge, nTerms))
    end

  fun ellformallog (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, nTerms) =
        case xs of
            [e] => (e, #seriesPrec c)
          | [e, gn] => (e, asSmallInt "ellformallog" gn)
          | _ => argErr ("ellformallog", "expected (E, [n])")
    in
      serRatToGen ("t", Ell.formalLog (unwrapEllQ c "ellformallog" ge, nTerms))
    end

  fun ellformalexp (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, nTerms) =
        case xs of
            [e] => (e, #seriesPrec c)
          | [e, gn] => (e, asSmallInt "ellformalexp" gn)
          | _ => argErr ("ellformalexp", "expected (E, [n])")
    in
      serRatToGen ("z", Ell.formalExp (unwrapEllQ c "ellformalexp" ge, nTerms))
    end

  fun ellformalw (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, nTerms) =
        case xs of
            [e] => (e, #seriesPrec c)
          | [e, gn] => (e, asSmallInt "ellformalw" gn)
          | _ => argErr ("ellformalw", "expected (E, [n])")
    in
      serRatToGen ("t", Ell.formalW (unwrapEllQ c "ellformalw" ge, nTerms))
    end

  fun ellformalpoint (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, nTerms) =
        case xs of
            [e] => (e, #seriesPrec c)
          | [e, gn] => (e, asSmallInt "ellformalpoint" gn)
          | _ => argErr ("ellformalpoint", "expected (E, [n])")
      val (sx, sy) = Ell.formalPoint (unwrapEllQ c "ellformalpoint" ge, nTerms)
    in
      PG.GVec (Vector.fromList [serRatToGen ("t", sx), serRatToGen ("t", sy)])
    end

  fun ellheight (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gpt) =
        case xs of
            [e, p] => (e, p)
          | [e, p, _] => (e, p)
          | _ => argErr ("ellheight", "expected (E, P, [flag])")
      val e = unwrapEllQ c "ellheight" ge
      val pt = genToEllPoint "ellheight" (asRat "ellheight") gpt
    in
      PG.GReal (Ell.height (#bitPrec c) (e, pt))
    end

  fun ellbil (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, gq) = expect3 "ellbil" xs
      val e = unwrapEllQ c "ellbil" ge
      val p = genToEllPoint "ellbil" (asRat "ellbil") gp
      val q = genToEllPoint "ellbil" (asRat "ellbil") gq
    in
      PG.GReal (Ell.bil (#bitPrec c) (e, p, q))
    end

  fun ellheightmatrix (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gpts) = expect2 "ellheightmatrix" xs
      val e = unwrapEllQ c "ellheightmatrix" ge
      val pts = List.map (genToEllPoint "ellheightmatrix" (asRat "ellheightmatrix")) (asVecList "ellheightmatrix" gpts)
    in
      realMatToGen (Ell.heightMatrix (#bitPrec c) (e, pts))
    end

  fun elllseries (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [ge] =>
          let
            val e = unwrapEllQ c "elllseries" ge
            val spec = Ell.lSeriesSpec e
            val box = {
              center = RealBall.one,
              halfWidth = RealBall.one,
              tMax = RealBall.fromInt 20,
              derivOrder = 0
            }
          in
            PG.GLData (LSeries.init (#bitPrec c) (spec, box))
          end
      | [ge, gs] =>
          let
            val prec = #bitPrec c
            val e = unwrapEllQ c "elllseries" ge
            val s = PG.toComplexBall (c, gs)
            val spec = Ell.lSeriesSpec e
            val box = {
              center = ComplexBall.re s,
              halfWidth = RealBall.one,
              tMax = RealBall.add prec (RealBall.abs (ComplexBall.im s), RealBall.fromInt 2),
              derivOrder = 0
            }
            val ld = LSeries.init prec (spec, box)
          in
            cballToGen (#value (LSeries.eval prec (ld, s, 0)))
          end
      | [ge, gs, _] => elllseries c [ge, gs]
      | _ => argErr ("elllseries", "expected (E) or (E, s, [A])")

  fun ellL1 (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, dOrd) =
        case xs of
            [e] => (e, 0)
          | [e, gr] => (e, asSmallInt "ellL1" gr)
          | _ => argErr ("ellL1", "expected (E, [r])")
      val e = unwrapEllQ c "ellL1" ge
    in
      PG.GReal (#value (Ell.l1 (#bitPrec c) (e, dOrd)))
    end

  fun ellanalyticrank (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, epsOpt) =
        case xs of
            [e] => (e, NONE)
          | [e, geps] => (e, SOME (PG.toRealBall (c, geps)))
          | _ => argErr ("ellanalyticrank", "expected (E, [eps])")
      val e = unwrapEllQ c "ellanalyticrank" ge
      val {value = {rank, leadingDeriv}, ...} = Ell.analyticRank (#bitPrec c) (e, epsOpt)
    in
      PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt rank), PG.GReal leadingDeriv])
    end

  fun ellbsd (c : PG.ctx) (xs : args) : PG.gen =
    PG.GReal (Ell.bsd (#bitPrec c) (unwrapEllQ c "ellbsd" (expect1 "ellbsd" xs)))

  fun ellmoddegree (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (deg, err) = Ell.modDegree (#bitPrec c) (unwrapEllQ c "ellmoddegree" (expect1 "ellmoddegree" xs))
    in
      PG.GVec (Vector.fromList [PG.GInt deg, PG.GReal err])
    end

  fun ellmaninconstant (c : PG.ctx) (xs : args) : PG.gen =
    PG.GInt (Ell.maninConstant (unwrapEllQ c "ellmaninconstant" (expect1 "ellmaninconstant" xs)))

  fun ellheegner (c : PG.ctx) (xs : args) : PG.gen =
    ellPointToGen ratToGen (Ell.heegner (#bitPrec c) (unwrapEllQ c "ellheegner" (expect1 "ellheegner" xs)))

  fun ellheegnertwist (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, bdOpt) =
        case xs of
            [e] => (e, NONE)
          | [e, gb] => (e, SOME (asInt "ellheegnertwist" gb))
          | _ => argErr ("ellheegnertwist", "expected (E, [D])")
    in
      PG.GInt (Ell.heegnerTwist (unwrapEllQ c "ellheegnertwist" ge, bdOpt))
    end

  fun ellrankinit (c : PG.ctx) (xs : args) : PG.gen =
    let
      val ge = case xs of [e] => e | [e, _] => e | _ => argErr ("ellrankinit", "expected (E, [effort])")
      val e = unwrapEllQ c "ellrankinit" ge
    in
      wrapVec ([wrapEllQ e], HEllRankCtx (Ell.rankInit e, e))
    end

  fun ellrank (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, eff, pts) =
        case xs of
            [e] => (e, 0, [])
          | [e, geff] => (e, asSmallInt "ellrank" geff, [])
          | [e, geff, gpts] => (e, asSmallInt "ellrank" geff,
                                List.map (genToEllPoint "ellrank" (asRat "ellrank")) (asVecList "ellrank" gpts))
          | _ => argErr ("ellrank", "expected (E, [effort], [known])")
      val rctx =
        case unwrapOpt ge of
            SOME (HEllRankCtx (rc, _)) => rc
          | _ => Ell.rankInit (unwrapEllQ c "ellrank" ge)
      val {lower, upper, sha2Rank, generators, ...} = Ell.rank (rctx, eff, pts)
    in
      PG.GVec (Vector.fromList [
        PG.GInt (IntInf.fromInt lower),
        PG.GInt (IntInf.fromInt upper),
        PG.GInt (IntInf.fromInt sha2Rank),
        PG.GVec (Vector.fromList (List.map (ellPointToGen ratToGen) generators))
      ])
    end

  fun ell2cover (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (g1, g2) = expect2 "ell2cover" xs
      val (gq, ge) =
        case (g1, g2) of
            (PG.GPol _, _) => (g1, g2)
          | (_, PG.GPol _) => (g2, g1)
          | _ => (g1, g2)
      val (_, ip) = genToIntPoly "ell2cover" gq
      val e = unwrapEllQ c "ell2cover" ge
    in
      case Ell.twoCover (e, ip) of
          SOME pt => PG.GVec (Vector.fromList [ellPointToGen ratToGen pt])
        | NONE => PG.GVec (Vector.fromList [])
    end

  fun ellgenerators (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, _) =
        case xs of
            [e] => (e, 0)
          | [e, gf] => (e, asSmallInt "ellgenerators" gf)
          | _ => argErr ("ellgenerators", "expected (E, [flag])")
      val e = unwrapEllQ c "ellgenerators" ge
      val (pts, _) = Ell.generators (SOME (MathTables.ellHook (#dataCfg c)), e)
    in
      PG.GVec (Vector.fromList (List.map (ellPointToGen ratToGen) pts))
    end

  fun ellsaturation (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gpts, maxP) =
        case xs of
            [e, pts] => (e, pts, 100)
          | [e, pts, gp] => (e, pts, asSmallInt "ellsaturation" gp)
          | _ => argErr ("ellsaturation", "expected (E, pts, [maxp])")
      val e = unwrapEllQ c "ellsaturation" ge
      val pts = List.map (genToEllPoint "ellsaturation" (asRat "ellsaturation")) (asVecList "ellsaturation" gpts)
      val (gens, idx) = Ell.saturation (e, pts, maxP)
    in
      PG.GVec (Vector.fromList [
        PG.GVec (Vector.fromList (List.map (ellPointToGen ratToGen) gens)),
        PG.GInt idx
      ])
    end

  fun ellratpoints (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gh) =
        case xs of
            [e, h] => (e, h)
          | [e, h, _] => (e, h)
          | _ => argErr ("ellratpoints", "expected (E, H, [flag])")
      val e = unwrapEllQ c "ellratpoints" ge
      val pts = Ell.ratPoints (e, asInt "ellratpoints" gh)
    in
      PG.GVec (Vector.fromList (List.map (ellPointToGen ratToGen) pts))
    end

  fun ellpadicfrobenius (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, gn) = expect3 "ellpadicfrobenius" xs
      val e = unwrapEllQ c "ellpadicfrobenius" ge
      val p = asInt "ellpadicfrobenius" gp
      val f = Padic.makeField p
      val m = Ell.padicFrobenius (e, p, asSmallInt "ellpadicfrobenius" gn)
    in
      PG.GMat (Vector.map (Vector.map (fn x => PG.GPadic (f, x))) m)
    end

  fun ellpadics2 (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, gn) = expect3 "ellpadics2" xs
      val e = unwrapEllQ c "ellpadics2" ge
      val p = asInt "ellpadics2" gp
      val f = Padic.makeField p
    in
      PG.GPadic (f, Ell.padicS2 (e, p, asSmallInt "ellpadics2" gn))
    end

  fun ellpadiclog (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, gn, gpt) = expect4 "ellpadiclog" xs
      val e = unwrapEllQ c "ellpadiclog" ge
      val p = asInt "ellpadiclog" gp
      val f = Padic.makeField p
      val pt = genToEllPoint "ellpadiclog" (asRat "ellpadiclog") gpt
    in
      PG.GPadic (f, Ell.padicLog (e, p, asSmallInt "ellpadiclog" gn, pt))
    end

  fun ellpadicheight (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, gn, gpt) = expect4 "ellpadicheight" xs
      val e = unwrapEllQ c "ellpadicheight" ge
      val p = asInt "ellpadicheight" gp
      val f = Padic.makeField p
      val pt = genToEllPoint "ellpadicheight" (asRat "ellpadicheight") gpt
    in
      PG.GPadic (f, Ell.padicHeight (e, p, asSmallInt "ellpadicheight" gn, pt))
    end

  fun ellpadicheightmatrix (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, gn, gpts) = expect4 "ellpadicheightmatrix" xs
      val e = unwrapEllQ c "ellpadicheightmatrix" ge
      val p = asInt "ellpadicheightmatrix" gp
      val f = Padic.makeField p
      val pts = List.map (genToEllPoint "ellpadicheightmatrix" (asRat "ellpadicheightmatrix")) (asVecList "ellpadicheightmatrix" gpts)
      val m = Ell.padicHeightMatrix (e, p, asSmallInt "ellpadicheightmatrix" gn, pts)
    in
      PG.GMat (Vector.map (Vector.map (fn x => PG.GPadic (f, x))) m)
    end

  fun ellpadicregulator (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, gn, gpts) = expect4 "ellpadicregulator" xs
      val e = unwrapEllQ c "ellpadicregulator" ge
      val p = asInt "ellpadicregulator" gp
      val f = Padic.makeField p
      val pts = List.map (genToEllPoint "ellpadicregulator" (asRat "ellpadicregulator")) (asVecList "ellpadicregulator" gpts)
    in
      PG.GPadic (f, Ell.padicRegulator (e, p, asSmallInt "ellpadicregulator" gn, pts))
    end

  fun parsePadicTwistDiscOpt (oper : string) (gd : PG.gen) : IntInf.int option =
    case gd of
        PG.GVec v =>
          if Vector.length v = 0 then NONE
          else argErr (oper, "expected integer twist discriminant D")
      | _ =>
          let val dv = asInt oper gd
          in if dv = oneI then NONE else SOME dv end

  fun ellpadicL (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, gn, s, r, dOpt) =
        case xs of
            [e, p, n] => (e, p, n, 0, 0, NONE)
          | [e, p, n, gs] => (e, p, n, asSmallInt "ellpadicL" gs, 0, NONE)
          | [e, p, n, gs, gr] => (e, p, n, asSmallInt "ellpadicL" gs, asSmallInt "ellpadicL" gr, NONE)
          | [e, p, n, gs, gr, gd] =>
              (e, p, n, asSmallInt "ellpadicL" gs, asSmallInt "ellpadicL" gr,
               parsePadicTwistDiscOpt "ellpadicL" gd)
          | _ => argErr ("ellpadicL", "expected (E, p, n, [s], [r], [D])")
      val e = unwrapEllQ c "ellpadicL" ge
      val p = asInt "ellpadicL" gp
      val nPrec = asSmallInt "ellpadicL" gn
      val f = Padic.makeField p
    in
      if s = 0 then
        PG.GPadic (f, ModSym.ellPadicL (e, p, nPrec, r, dOpt))
      else
        let
          val dTwist = case dOpt of NONE => oneI | SOME d => d
          val () =
            if r < 0 then
              MathError.raiseError (MathError.Domain, "Pari.ellpadicL", "derivative order r must be >= 0")
            else if not (Prime.isPrime p) then
              MathError.raiseError (MathError.NotPrime, "Pari.ellpadicL", "p must be prime")
            else if nPrec < 1 then
              MathError.raiseError (MathError.Precision, "Pari.ellpadicL", "precision n must be >= 1")
            else if dTwist = zeroI orelse IntInf.mod (dTwist, p) = zeroI then
              MathError.raiseError (MathError.Domain, "Pari.ellpadicL", "twist discriminant cannot be divisible by p")
            else if dTwist <> oneI andalso QuadField.disc (Rational.fromIntInf dTwist) <> dTwist then
              MathError.raiseError (MathError.Domain, "Pari.ellpadicL", "twist discriminant must be fundamental")
            else ()
          val (eMin, _) = Ell.minimalModel e
          val signBase = if IntInf.< (dTwist, zeroI) then ~1 else 1
          val signNeed = if s mod 2 = 0 then signBase else ~signBase
          val (m, phi) = ModSym.fromEll (eMin, signNeed)
          val ctx = ModSym.padicInit (m, p, nPrec, NONE)
          val pm = ModSym.padicMoments (ctx, phi, if dTwist = oneI then NONE else SOME dTwist)
        in
          PG.GPadic (f, ModSym.padicL (pm, SOME s, r))
        end
    end

  fun ellpadiclambdamu (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, dOpt, iPow) =
        case xs of
            [e, p] => (e, p, NONE, 0)
          | [e, p, d] => (e, p, parsePadicTwistDiscOpt "ellpadiclambdamu" d, 0)
          | [e, p, d, gi] => (e, p, parsePadicTwistDiscOpt "ellpadiclambdamu" d, asSmallInt "ellpadiclambdamu" gi)
          | _ => argErr ("ellpadiclambdamu", "expected (E, p, [D], [i])")
      val () =
        if iPow <> 0 then
          MathError.raiseError (MathError.Unsupported, "Pari.ellpadiclambdamu",
            "nonzero Teichmuller twist i is not supported")
        else ()
      val e = unwrapEllQ c "ellpadiclambdamu" ge
      val (lam, mu) = ModSym.ellPadicLambdaMu (e, asInt "ellpadiclambdamu" gp, dOpt)
    in
      PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt lam), PG.GInt (IntInf.fromInt mu)])
    end

  fun ellpadicbsd (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, gp, gn, dOpt) =
        case xs of
            [e, p, n] => (e, p, n, NONE)
          | [e, p, n, d] => (e, p, n, parsePadicTwistDiscOpt "ellpadicbsd" d)
          | _ => argErr ("ellpadicbsd", "expected (E, p, n, [D])")
      val e = unwrapEllQ c "ellpadicbsd" ge
      val p = asInt "ellpadicbsd" gp
      val f = Padic.makeField p
      val {rank, leadingTerm} = ModSym.ellPadicBsd (e, p, asSmallInt "ellpadicbsd" gn, dOpt)
    in
      PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt rank), PG.GPadic (f, leadingTerm)])
    end

  fun ellweilcurve (c : PG.ctx) (xs : args) : PG.gen =
    let
      val ge = case xs of [e] => e | [e, _] => e | _ => argErr ("ellweilcurve", "expected (E, [ms])")
      val e = unwrapEllQ c "ellweilcurve" ge
      val {strongWeil, classCurves, periods} = ModSym.ellWeilCurve e
      val ordered = strongWeil :: List.filter (fn cv => Ell.modelQ cv <> Ell.modelQ strongWeil) classCurves
    in
      PG.GVec (Vector.fromList [
        PG.GVec (Vector.fromList (List.map wrapEllQ ordered)),
        PG.GVec (Vector.fromList (List.map cballToGen periods))
      ])
    end

  fun ellconvertname (_ : PG.ctx) (xs : args) : PG.gen =
    case expect1 "ellconvertname" xs of
        PG.GStr s =>
          let val {conductor, isoClass, curveNum} = EllDb.convertName s
          in
            PG.GVec (Vector.fromList [
              PG.GInt (IntInf.fromInt conductor),
              PG.GInt (IntInf.fromInt isoClass),
              PG.GInt (IntInf.fromInt curveNum)
            ])
          end
      | PG.GVec v =>
          if Vector.length v = 3 then
            PG.GStr (EllDb.formatName {
              conductor = asSmallInt "ellconvertname" (Vector.sub (v, 0)),
              isoClass = asSmallInt "ellconvertname" (Vector.sub (v, 1)),
              curveNum = asSmallInt "ellconvertname" (Vector.sub (v, 2))
            })
          else argErr ("ellconvertname", "expected 3-element vector [N, class, num]")
      | _ => argErr ("ellconvertname", "expected Cremona name string or [N, class, num]")

  fun ellidentify (c : PG.ctx) (xs : args) : PG.gen =
    let
      val e = unwrapEllQ c "ellidentify" (expect1 "ellidentify" xs)
    in
      case EllDb.identify (SOME (MathTables.ellHook (#dataCfg c)), e) of
          NONE => PG.GVec (Vector.fromList [])
        | SOME (entry, ch) =>
            let
              val w = #model entry
              val entryVec = PG.GVec (Vector.fromList [
                PG.GStr (#name entry),
                PG.GVec (Vector.fromList [
                  ratToGen (#a1 w), ratToGen (#a2 w), ratToGen (#a3 w), ratToGen (#a4 w), ratToGen (#a6 w)
                ]),
                PG.GVec (Vector.fromList (List.map (ellPointToGen ratToGen) (#generators entry)))
              ])
            in
              PG.GVec (Vector.fromList [entryVec, ellChangeToGen ratToGen ch])
            end
    end

  fun ellsearch (c : PG.ctx) (xs : args) : PG.gen =
    let
      val entries =
        case expect1 "ellsearch" xs of
            PG.GStr pat => EllDb.searchByName (SOME (MathTables.ellHook (#dataCfg c)), pat)
          | PG.GInt n => EllDb.searchByConductor (SOME (MathTables.ellHook (#dataCfg c)), intInfToSmall "ellsearch" n)
          | _ => argErr ("ellsearch", "expected name string or integer conductor")
      fun entryToGen (entry : EllDb.entry) : PG.gen =
        let val w = #model entry
        in
          PG.GVec (Vector.fromList [
            PG.GStr (#name entry),
            PG.GVec (Vector.fromList [
              ratToGen (#a1 w), ratToGen (#a2 w), ratToGen (#a3 w), ratToGen (#a4 w), ratToGen (#a6 w)
            ]),
            PG.GVec (Vector.fromList (List.map (ellPointToGen ratToGen) (#generators entry)))
          ])
        end
    in
      PG.GVec (Vector.fromList (List.map entryToGen entries))
    end

  fun forell (c : PG.ctx) (xs : args) (body : PG.gen -> unit) : unit =
    let
      val (lo, hi, optOnly) =
        case xs of
            [ga, gb] => (asSmallInt "forell" ga, asSmallInt "forell" gb, false)
          | [ga, gb, gf] => (asSmallInt "forell" ga, asSmallInt "forell" gb, asInt "forell" gf <> zeroI)
          | _ => argErr ("forell", "expected (a, b, [flag])")
      val stream = EllDb.forEll (SOME (MathTables.ellHook (#dataCfg c)), lo, hi, optOnly)
      fun entryToGen (entry : EllDb.entry) : PG.gen =
        let val w = #model entry
        in
          PG.GVec (Vector.fromList [
            PG.GStr (#name entry),
            PG.GVec (Vector.fromList [
              ratToGen (#a1 w), ratToGen (#a2 w), ratToGen (#a3 w), ratToGen (#a4 w), ratToGen (#a6 w)
            ]),
            PG.GVec (Vector.fromList (List.map (ellPointToGen ratToGen) (#generators entry)))
          ])
        end
    in
      MathIter.app (fn entry => body (entryToGen entry)) stream
    end

  (* ---- Hyperelliptic and genus-2 curves (21 functions) ---- *)

  fun genToHyperellQ (oper : string) (g : PG.gen) : Rational.t Hyperell.curve =
    case g of
        PG.GVec v =>
          if Vector.length v = 2 then
            {p = RatPoly.toCoeffs (ratPolyFromGen oper (Vector.sub (v, 0))),
             q = RatPoly.toCoeffs (ratPolyFromGen oper (Vector.sub (v, 1)))}
          else argErr (oper, "expected [P(x), Q(x)]")
      | PG.GPol _ => {p = RatPoly.toCoeffs (ratPolyFromGen oper g), q = Vector.fromList []}
      | _ => argErr (oper, "expected hyperelliptic curve P or [P, Q]")

  fun hyperellQToGen (cur : Rational.t Hyperell.curve) : PG.gen =
    PG.GVec (Vector.fromList [
      ratPolyToGen ("x", RatPoly.fromCoeffs (#p cur)),
      ratPolyToGen ("x", RatPoly.fromCoeffs (#q cur))
    ])

  fun hyperellPointToGen (toG : 'a -> PG.gen) (pt : 'a Hyperell.point) : PG.gen =
    case pt of
        Hyperell.InfPlus => PG.GVec (Vector.fromList [PG.GInt oneI, PG.GInt zeroI, PG.GInt zeroI])
      | Hyperell.InfMinus => PG.GVec (Vector.fromList [PG.GInt oneI, PG.GInt oneI, PG.GInt zeroI])
      | Hyperell.Affine (x, y) => PG.GVec (Vector.fromList [toG x, toG y])

  fun genToHyperellPoint (oper : string) (fromG : PG.gen -> 'a) (g : PG.gen) : 'a Hyperell.point =
    let val v = asVec oper g
    in
      if Vector.length v = 2 then
        Hyperell.Affine (fromG (Vector.sub (v, 0)), fromG (Vector.sub (v, 1)))
      else if Vector.length v = 3 then
        if isZeroGen (Vector.sub (v, 2)) then
          if isZeroGen (Vector.sub (v, 1)) then Hyperell.InfPlus else Hyperell.InfMinus
        else argErr (oper, "projective point with Z <> 0")
      else if Vector.length v <= 1 then Hyperell.InfPlus
      else argErr (oper, "expected hyperelliptic point [x, y]")
    end

  fun hyperellChangeToGen (ch : Rational.t Hyperell.change) : PG.gen =
    PG.GVec (Vector.fromList [
      PG.GMat (Vector.fromList [
        Vector.fromList [ratToGen (#m00 ch), ratToGen (#m01 ch)],
        Vector.fromList [ratToGen (#m10 ch), ratToGen (#m11 ch)]
      ]),
      ratToGen (#e ch),
      ratPolyToGen ("x", RatPoly.fromCoeffs (#h ch))
    ])

  fun genToHyperellChange (oper : string) (g : PG.gen) : Rational.t Hyperell.change =
    let val v = asVec oper g
    in
      if Vector.length v = 3 then
        let
          val m = genToRatMat oper (Vector.sub (v, 0))
          val _ = if RatMat.rows m = 2 andalso RatMat.cols m = 2 then ()
                  else argErr (oper, "expected 2x2 GL_2 matrix in hyperelliptic change")
        in
          {m00 = RatMat.sub (m, 0, 0),
           m01 = RatMat.sub (m, 0, 1),
           m10 = RatMat.sub (m, 1, 0),
           m11 = RatMat.sub (m, 1, 1),
           e = asRat oper (Vector.sub (v, 1)),
           h = RatPoly.toCoeffs (ratPolyFromGen oper (Vector.sub (v, 2)))}
        end
      else if Vector.length v = 6 then
        {m00 = asRat oper (Vector.sub (v, 0)),
         m01 = asRat oper (Vector.sub (v, 1)),
         m10 = asRat oper (Vector.sub (v, 2)),
         m11 = asRat oper (Vector.sub (v, 3)),
         e = asRat oper (Vector.sub (v, 4)),
         h = RatPoly.toCoeffs (ratPolyFromGen oper (Vector.sub (v, 5)))}
      else argErr (oper, "expected hyperelliptic change [M, e, H]")
    end

  fun hyperelldisc (_ : PG.ctx) (xs : args) : PG.gen =
    ratToGen (Hyperell.discQ (genToHyperellQ "hyperelldisc" (expect1 "hyperelldisc" xs)))

  fun hyperellisoncurve (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gc, gpt) = expect2 "hyperellisoncurve" xs
      val cur = genToHyperellQ "hyperellisoncurve" gc
      val pt = genToHyperellPoint "hyperellisoncurve" (asRat "hyperellisoncurve") gpt
    in
      boolToGen (Hyperell.isOnCurveCtx RingCtx.ratFieldCtx (cur, pt))
    end

  fun hyperellordinate (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gc, gx) = expect2 "hyperellordinate" xs
      val cur = genToHyperellQ "hyperellordinate" gc
      val ys = Hyperell.ordinateQ (cur, asRat "hyperellordinate" gx)
    in
      PG.GVec (Vector.fromList (List.map ratToGen ys))
    end

  fun hyperellchangecurve (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gc, gch) = expect2 "hyperellchangecurve" xs
      val cur = genToHyperellQ "hyperellchangecurve" gc
      val ch = genToHyperellChange "hyperellchangecurve" gch
    in
      hyperellQToGen (Hyperell.changeCurveCtx RingCtx.ratFieldCtx (cur, ch))
    end

  fun hyperellchangepoint (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gpt, gch) = expect2 "hyperellchangepoint" xs
      val pt = genToHyperellPoint "hyperellchangepoint" (asRat "hyperellchangepoint") gpt
      val ch = genToHyperellChange "hyperellchangepoint" gch
    in
      hyperellPointToGen ratToGen (Hyperell.changePointCtx RingCtx.ratFieldCtx (pt, ch))
    end

  fun hyperellchangepointinv (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gpt, gch) = expect2 "hyperellchangepointinv" xs
      val pt = genToHyperellPoint "hyperellchangepointinv" (asRat "hyperellchangepointinv") gpt
      val ch = genToHyperellChange "hyperellchangepointinv" gch
    in
      hyperellPointToGen ratToGen (Hyperell.changePointInvCtx RingCtx.ratFieldCtx (pt, ch))
    end

  fun hyperellchangecompose (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (g1, g2) = expect2 "hyperellchangecompose" xs
      val c1 = genToHyperellChange "hyperellchangecompose" g1
      val c2 = genToHyperellChange "hyperellchangecompose" g2
    in
      hyperellChangeToGen (Hyperell.changeComposeCtx RingCtx.ratFieldCtx (c1, c2))
    end

  fun hyperellchangeinvert (_ : PG.ctx) (xs : args) : PG.gen =
    let val ch = genToHyperellChange "hyperellchangeinvert" (expect1 "hyperellchangeinvert" xs)
    in hyperellChangeToGen (Hyperell.changeInvertCtx RingCtx.ratFieldCtx ch) end

  fun genus2igusa (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val {j2, j4, j6, j8, j10} = Hyperell.genus2Igusa (genToHyperellQ "genus2igusa" (expect1 "genus2igusa" xs))
    in
      PG.GVec (Vector.fromList [ratToGen j2, ratToGen j4, ratToGen j6, ratToGen j8, ratToGen j10])
    end

  fun genus2red (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gc, pOpt) =
        case xs of
            [c] => (c, NONE)
          | [c, gp] => (c, if isEmptyOrZeroOpt gp then NONE else SOME (asInt "genus2red" gp))
          | _ => argErr ("genus2red", "expected (H, [p])")
      val cur = genToHyperellQ "genus2red" gc
      val {conductor, conductorFactor, minimalModel, localTypes} = Hyperell.genus2Red (cur, pOpt)
    in
      PG.GVec (Vector.fromList [
        PG.GInt conductor,
        factorToGen conductorFactor,
        hyperellQToGen minimalModel,
        PG.GVec (Vector.fromList (List.map (fn (p, s1, s2) =>
          PG.GVec (Vector.fromList [PG.GInt p, PG.GStr s1, PG.GStr s2])) localTypes))
      ])
    end

  fun hyperellred (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (cur, ch) = Hyperell.red (genToHyperellQ "hyperellred" (expect1 "hyperellred" xs))
    in
      PG.GVec (Vector.fromList [hyperellQToGen cur, hyperellChangeToGen ch])
    end

  fun hyperellminimalmodel (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (cur, ch) = Hyperell.minimalModel (genToHyperellQ "hyperellminimalmodel" (expect1 "hyperellminimalmodel" xs))
    in
      PG.GVec (Vector.fromList [hyperellQToGen cur, hyperellChangeToGen ch])
    end

  fun hyperellminimaldisc (_ : PG.ctx) (xs : args) : PG.gen =
    PG.GInt (Hyperell.minimalDisc (genToHyperellQ "hyperellminimaldisc" (expect1 "hyperellminimaldisc" xs)))

  fun hyperellextremalmodels (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gc, gp) = expect2 "hyperellextremalmodels" xs
      val ms = Hyperell.extremalModels (genToHyperellQ "hyperellextremalmodels" gc, asInt "hyperellextremalmodels" gp)
    in
      PG.GVec (Vector.fromList (List.map (fn (cur, ch) =>
        PG.GVec (Vector.fromList [hyperellQToGen cur, hyperellChangeToGen ch])) ms))
    end

  fun hyperellpadicfrobenius (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gc, gp, gn) = expect3 "hyperellpadicfrobenius" xs
      val cur = genToHyperellQ "hyperellpadicfrobenius" gc
      val p = asInt "hyperellpadicfrobenius" gp
      val f = Padic.makeField p
      val m = Hyperell.padicFrobenius (cur, p, asSmallInt "hyperellpadicfrobenius" gn)
    in
      PG.GMat (Vector.map (Vector.map (fn x => PG.GPadic (f, x))) m)
    end

  fun hyperellcharpoly (_ : PG.ctx) (xs : args) : PG.gen =
    let
      fun findPrimeIn (oper : string) (cs : PG.gen vector) (pInit : IntInf.int option) : IntInf.int option =
        let
          val n = Vector.length cs
          fun checkP (pFound, pOpt) =
            case pOpt of
                NONE => SOME pFound
              | SOME p0 =>
                  if pFound = p0 then SOME p0
                  else argErr (oper, "inconsistent prime moduli in curve coefficients")
          fun loop (i, pOpt) =
            if i >= n then pOpt
            else
              case Vector.sub (cs, i) of
                  PG.GIntMod (r, _) => loop (i + 1, checkP (Zn.modulus r, pOpt))
                | PG.GFfElt (ff, _) =>
                    if FiniteField.degree ff = 1 then loop (i + 1, checkP (FiniteField.prime ff, pOpt))
                    else argErr (oper, "extension field F_q not supported in hyperellcharpoly 1-arg")
                | _ => loop (i + 1, pOpt)
        in
          loop (0, pInit)
        end
      fun liftCoeff (oper : string) (g : PG.gen) : Rational.t =
        case g of
            PG.GInt k => Rational.fromIntInf k
          | PG.GFrac r => r
          | PG.GIntMod (_, z) => Rational.fromIntInf (Zn.lift z)
          | PG.GFfElt (ff, e) =>
              let val csE = FiniteField.toCoeffs (ff, e)
              in
                if Vector.length csE = 0 then Rational.zero
                else Rational.fromIntInf (Vector.sub (csE, 0))
              end
          | _ => argErr (oper, "expected finite-field or integer polynomial coefficient")
      fun polyCoeffsOf (g : PG.gen) : PG.gen vector =
        case g of
            PG.GPol (_, cs) => cs
          | _ => if isZeroGen g then Vector.fromList [] else Vector.fromList [g]
    in
      case xs of
          [gc] =>
            let
              val (p0, fPoly) =
                case gc of
                    PG.GPol (_, cs) =>
                      (case findPrimeIn "hyperellcharpoly" cs NONE of
                           NONE => argErr ("hyperellcharpoly", "1-arg requires finite-field curve coefficients")
                         | SOME p =>
                             let
                               val rcs = PolyCtx.normalize (#ring RingCtx.ratFieldCtx) (Vector.map (liftCoeff "hyperellcharpoly") cs)
                             in
                               (p, {p = rcs, q = Vector.fromList []})
                             end)
                  | PG.GVec v =>
                      if Vector.length v = 2 then
                        let
                          val pCs = polyCoeffsOf (Vector.sub (v, 0))
                          val qCs = polyCoeffsOf (Vector.sub (v, 1))
                          val pOpt1 = findPrimeIn "hyperellcharpoly" pCs NONE
                          val pOpt2 = findPrimeIn "hyperellcharpoly" qCs pOpt1
                          val p =
                            case pOpt2 of
                                SOME pr => pr
                              | NONE => argErr ("hyperellcharpoly", "1-arg requires finite-field coefficients")
                          val pRat = PolyCtx.normalize (#ring RingCtx.ratFieldCtx) (Vector.map (liftCoeff "hyperellcharpoly") pCs)
                          val qRat = PolyCtx.normalize (#ring RingCtx.ratFieldCtx) (Vector.map (liftCoeff "hyperellcharpoly") qCs)
                        in
                          (p, {p = pRat, q = qRat})
                        end
                      else argErr ("hyperellcharpoly", "expected P or [P, Q]")
                  | _ => argErr ("hyperellcharpoly", "expected (P, [p])")
              val () =
                if not (Prime.isPrime p0) then
                  MathError.raiseError (MathError.NotPrime, "Pari.hyperellcharpoly", "modulus must be prime")
                else ()
            in
              intPolyToGen ("x", Hyperell.charPoly (fPoly, p0))
            end
        | [gc, gp] =>
            let val cur = genToHyperellQ "hyperellcharpoly" gc
            in intPolyToGen ("x", Hyperell.charPoly (cur, asInt "hyperellcharpoly" gp)) end
        | _ => argErr ("hyperellcharpoly", "expected (H) or (H, p)")
    end

  fun genus2charpoly (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gc, gp) = expect2 "genus2charpoly" xs
      val cur = genToHyperellQ "genus2charpoly" gc
    in
      intPolyToGen ("x", Hyperell.genus2CharPoly (cur, asInt "genus2charpoly" gp))
    end

  fun hyperellperiods (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gc, prec) =
        case xs of
            [cur] => (cur, #bitPrec c)
          | [cur, gp] => (cur, checkPrec (c, "hyperellperiods", asSmallInt "hyperellperiods" gp))
          | _ => argErr ("hyperellperiods", "expected (H, [prec])")
      val curQ = genToHyperellQ "hyperellperiods" gc
      val curC : ComplexBall.t Hyperell.curve = {
        p = Vector.map (ComplexBall.fromRational prec) (#p curQ),
        q = Vector.map (ComplexBall.fromRational prec) (#q curQ)
      }
    in
      complexMatToGen (Hyperell.periods prec curC)
    end

  fun hyperellratpoints (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gc, gh) =
        case xs of
            [c, h] => (c, h)
          | [c, h, _] => (c, h)
          | _ => argErr ("hyperellratpoints", "expected (H, h, [flag])")
      val pts = Hyperell.ratPoints (genToHyperellQ "hyperellratpoints" gc, asInt "hyperellratpoints" gh)
    in
      PG.GVec (Vector.fromList (List.map (hyperellPointToGen ratToGen) pts))
    end

  fun hyperellauto (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val auts = Hyperell.auto (genToHyperellQ "hyperellauto" (expect1 "hyperellauto" xs))
    in
      PG.GVec (Vector.fromList (List.map hyperellChangeToGen auts))
    end

  fun hyperellisisom (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (g1, g2) = expect2 "hyperellisisom" xs
      val isos = Hyperell.isIsom (genToHyperellQ "hyperellisisom" g1, genToHyperellQ "hyperellisisom" g2)
    in
      PG.GVec (Vector.fromList (List.map hyperellChangeToGen isos))
    end

  (* ---- Modular forms (69 functions) + Modular symbols (31 functions) ---- *)

  fun mfKindFromInt (oper : string) (code : int) : ModForm.subspace_kind =
    case code of
        0 => ModForm.NewCuspidal
      | 1 => ModForm.Cuspidal
      | 2 => ModForm.OldCuspidal
      | 3 => ModForm.Eisenstein
      | 4 => ModForm.FullSpace
      | 5 => ModForm.DihedralWeight1
      | _ => argErr (oper, "invalid modular form space code (expected 0..5)")

  fun mfKindToInt (kind : ModForm.subspace_kind) : int =
    case kind of
        ModForm.NewCuspidal => 0
      | ModForm.Cuspidal => 1
      | ModForm.OldCuspidal => 2
      | ModForm.Eisenstein => 3
      | ModForm.FullSpace => 4
      | ModForm.DihedralWeight1 => 5

  fun trivNebentypus (n : int) : ZnStar.group * ZnStar.dchar =
    let
      val () = if n < 1 then argErr ("nebentypus", "level must be >= 1") else ()
      val g = ZnStar.init (IntInf.fromInt n)
    in
      (g, ZnStar.conreyChar (g, oneI))
    end

  fun quadDirichletChar (disc : IntInf.int) : ZnStar.group * ZnStar.dchar =
    let
      val f = IntInf.abs disc
      val g = ZnStar.init f
      val gens = ZnStar.gens g
      val cycs = AbelianGroup.invariants (ZnStar.abelianGroup g)
      val exps = ListPair.map (fn (gi, cy) =>
        if ArithFn.kronecker (disc, gi) < 0 then IntInf.quot (cy, twoI) else zeroI) (gens, cycs)
    in
      (g, ZnStar.charFromVec (g, exps))
    end

  fun parseDirichletChar (oper : string) (gchi : PG.gen) : ZnStar.group * ZnStar.dchar =
    case gchi of
        PG.GInt m =>
          if m = zeroI then argErr (oper, "Dirichlet character discriminant cannot be 0")
          else
            let val disc = QuadField.disc (Rational.fromIntInf m)
            in
              if disc = oneI then trivNebentypus 1
              else quadDirichletChar disc
            end
      | PG.GIntMod (r, e) =>
          let
            val g = ZnStar.init (Zn.modulus r)
            val chi = ZnStar.conreyChar (g, Zn.lift e)
          in
            ZnStar.charToPrimitive (g, chi)
          end
      | PG.GVec v =>
          if Vector.length v = 2 then
            (case Vector.sub (v, 0) of
                 PG.GZnStar grp =>
                   let
                     val chi =
                       case Vector.sub (v, 1) of
                           PG.GInt m => ZnStar.conreyChar (grp, m)
                         | gvec => ZnStar.charFromVec (grp, List.rev (List.map (asInt oper) (asVecList oper gvec)))
                   in
                     ZnStar.charToPrimitive (grp, chi)
                   end
               | _ => argErr (oper, "expected [znstar, chi] character"))
          else argErr (oper, "expected [znstar, chi] character")
      | _ => argErr (oper, "expected Dirichlet character")

  fun parseNebentypus (oper : string) (n : int) (gchi : PG.gen) : ZnStar.group * ZnStar.dchar =
    let
      val () = if n < 1 then argErr (oper, "level must be >= 1") else ()
      val nInf = IntInf.fromInt n
    in
      case gchi of
          PG.GInt m =>
            if m = zeroI then argErr (oper, "nebentypus discriminant cannot be 0")
            else if m = oneI then trivNebentypus n
            else
              let val disc = QuadField.disc (Rational.fromIntInf m)
              in
                if disc = oneI then trivNebentypus n
                else
                  let val f = IntInf.abs disc
                  in
                    if IntInf.rem (nInf, f) <> zeroI then
                      argErr (oper, "character conductor does not divide level")
                    else
                      let val (g0, chi0) = quadDirichletChar disc
                      in if f = nInf then (g0, chi0) else ZnStar.charInduce (g0, chi0, nInf) end
                  end
              end
        | PG.GIntMod (r, e) =>
            let
              val m = Zn.modulus r
              val g0 = ZnStar.init m
              val (gp, cp) = ZnStar.charToPrimitive (g0, ZnStar.conreyChar (g0, Zn.lift e))
              val f = ZnStar.modulus gp
            in
              if IntInf.rem (nInf, f) <> zeroI then
                argErr (oper, "character conductor does not divide level")
              else if f = nInf then (gp, cp)
              else ZnStar.charInduce (gp, cp, nInf)
            end
        | PG.GVec v =>
            if Vector.length v = 2 then
              (case Vector.sub (v, 0) of
                   PG.GZnStar grp =>
                     let
                       val chi =
                         case Vector.sub (v, 1) of
                             PG.GInt m => ZnStar.conreyChar (grp, m)
                           | gvec => ZnStar.charFromVec (grp, List.rev (List.map (asInt oper) (asVecList oper gvec)))
                       val (gp, cp) = ZnStar.charToPrimitive (grp, chi)
                       val f = ZnStar.modulus gp
                     in
                       if IntInf.rem (nInf, f) <> zeroI then
                         argErr (oper, "character conductor does not divide level")
                       else if f = nInf then (gp, cp)
                       else ZnStar.charInduce (gp, cp, nInf)
                     end
                 | _ => argErr (oper, "expected [znstar, chi] character"))
            else argErr (oper, "expected [znstar, chi] character")
        | _ => argErr (oper, "expected nebentypus character")
    end

  fun parseMfParams (oper : string) (g : PG.gen) : ModForm.params =
    let
      val v = asVec oper g
      val len = Vector.length v
    in
      if len = 2 then
        let val n = asSmallInt oper (Vector.sub (v, 0))
            val k = asRat oper (Vector.sub (v, 1))
        in {level = n, weight = k, nebentypus = trivNebentypus n} end
      else if len = 3 then
        let val n = asSmallInt oper (Vector.sub (v, 0))
            val k = asRat oper (Vector.sub (v, 1))
            val neb = parseNebentypus oper n (Vector.sub (v, 2))
        in {level = n, weight = k, nebentypus = neb} end
      else argErr (oper, "expected [N, k] or [N, k, chi]")
    end

  fun mfParamsToGen (p : ModForm.params) : PG.gen =
    let
      val (g, chi) = #nebentypus p
      val m = ZnStar.conreyExp (g, chi)
    in
      PG.GVec (Vector.fromList [
        PG.GInt (IntInf.fromInt (#level p)),
        ratToGen (#weight p),
        PG.GInt m
      ])
    end

  fun wrapMfSpace (sp : ModForm.space, p : ModForm.params, kind : ModForm.subspace_kind) : PG.gen =
    wrapVec ([mfParamsToGen p, PG.GInt (IntInf.fromInt (ModForm.dim (p, kind)))], HModFormSpace (sp, p, kind))

  fun wrapMfForm (f : ModForm.form) : PG.gen =
    let val (p, poly) = ModForm.params f
    in wrapVec ([mfParamsToGen p, intPolyToGen ("t", poly)], HModForm f) end

  fun unwrapMfSpace (oper : string) (g : PG.gen) : ModForm.space =
    case unwrapOpt g of
        SOME (HModFormSpace (sp, _, _)) => sp
      | _ =>
          let val p = parseMfParams oper g
          in ModForm.init (p, ModForm.FullSpace) end

  fun unwrapMfForm (oper : string) (g : PG.gen) : ModForm.form =
    case unwrapOpt g of
        SOME (HModForm f) => f
      | _ => argErr (oper, "expected modular form")

  fun unwrapMfSym (oper : string) (g : PG.gen) : ModForm.mf_symbol =
    case unwrapOpt g of
        SOME (HModFormSym (s, _, _)) => s
      | _ => argErr (oper, "expected modular form symbol (mfsymbol)")

  fun mfCoefToGen (f : ModForm.form, p : RatPoly.t) : PG.gen =
    if RatPoly.degree p <= 0 then ratToGen (RatPoly.coeff (p, 0))
    else
      let val (_, fieldPoly) = ModForm.params f
      in PG.GPolMod ("t", ratPolyToGen ("t", p), intPolyToGen ("t", fieldPoly)) end

  fun mfdim (_ : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [gp] =>
          (case unwrapOpt gp of
               SOME (HModFormSpace (_, p, kind)) => PG.GInt (IntInf.fromInt (ModForm.dim (p, kind)))
             | _ => PG.GInt (IntInf.fromInt (ModForm.dim (parseMfParams "mfdim" gp, ModForm.FullSpace))))
      | [gp, gs] =>
          let
            val kind = mfKindFromInt "mfdim" (asSmallInt "mfdim" gs)
            val p =
              case unwrapOpt gp of
                  SOME (HModFormSpace (_, prms, _)) => prms
                | _ => parseMfParams "mfdim" gp
          in
            PG.GInt (IntInf.fromInt (ModForm.dim (p, kind)))
          end
      | _ => argErr ("mfdim", "expected (NK, [space]) or (mf)")

  fun mfsturm (_ : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [gp] =>
          (case unwrapOpt gp of
               SOME (HModFormSpace (_, p, kind)) => PG.GInt (IntInf.fromInt (ModForm.sturm (p, kind)))
             | _ => PG.GInt (IntInf.fromInt (ModForm.sturm (parseMfParams "mfsturm" gp, ModForm.FullSpace))))
      | [gp, gs] =>
          let
            val kind = mfKindFromInt "mfsturm" (asSmallInt "mfsturm" gs)
            val p =
              case unwrapOpt gp of
                  SOME (HModFormSpace (_, prms, _)) => prms
                | _ => parseMfParams "mfsturm" gp
          in
            PG.GInt (IntInf.fromInt (ModForm.sturm (p, kind)))
          end
      | _ => argErr ("mfsturm", "expected (NK, [space]) or (mf)")

  fun mfinit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, kind) =
        case xs of
            [p] => (p, ModForm.FullSpace)
          | [p, gs] => (p, mfKindFromInt "mfinit" (asSmallInt "mfinit" gs))
          | _ => argErr ("mfinit", "expected (NK, [space])")
      val p = parseMfParams "mfinit" gp
    in
      wrapMfSpace (ModForm.init (p, kind), p, kind)
    end

  fun mfspace (_ : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [g] =>
          (case unwrapOpt g of
               SOME (HModFormSpace (_, _, kind)) => PG.GInt (IntInf.fromInt (mfKindToInt kind))
             | _ =>
                 let val p = parseMfParams "mfspace" g
                 in wrapMfSpace (ModForm.spaceOf (p, ModForm.FullSpace), p, ModForm.FullSpace) end)
      | [g1, g2] =>
          (case (unwrapOpt g1, unwrapOpt g2) of
               (SOME (HModFormSpace (sp, _, kind)), SOME (HModForm f)) =>
                 (case ModForm.toBasis (sp, f) of
                      SOME _ => PG.GInt (IntInf.fromInt (mfKindToInt kind))
                    | NONE => PG.GInt (IntInf.fromInt ~1))
             | _ =>
                 let
                   val kind = mfKindFromInt "mfspace" (asSmallInt "mfspace" g2)
                   val p = parseMfParams "mfspace" g1
                 in
                   wrapMfSpace (ModForm.spaceOf (p, kind), p, kind)
                 end)
      | _ => argErr ("mfspace", "expected (mf, [f]) or (NK, [space])")

  fun mfbasis (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val sp =
        case xs of
            [gs] => unwrapMfSpace "mfbasis" gs
          | [gp, gkind] => ModForm.init (parseMfParams "mfbasis" gp, mfKindFromInt "mfbasis" (asSmallInt "mfbasis" gkind))
          | _ => argErr ("mfbasis", "expected (mf, [space])")
    in
      PG.GVec (Vector.fromList (List.map wrapMfForm (ModForm.basis sp)))
    end

  fun mfeigenbasis (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val sp = unwrapMfSpace "mfeigenbasis" (expect1 "mfeigenbasis" xs)
    in
      PG.GVec (Vector.fromList (List.map wrapMfForm (ModForm.eigenBasis sp)))
    end

  fun mfsplit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gs, dimOpt) =
        case xs of
            [s] => (s, NONE)
          | [s, gd] => (s, SOME (asSmallInt "mfsplit" gd))
          | [s, gd, _] => (s, if isEmptyOrZeroOpt gd then NONE else SOME (asSmallInt "mfsplit" gd))
          | _ => argErr ("mfsplit", "expected (mf, [d], [flag])")
      val sp = unwrapMfSpace "mfsplit" gs
      val {forms, fields} = ModForm.split (sp, dimOpt)
    in
      PG.GVec (Vector.fromList [
        PG.GVec (Vector.fromList (List.map wrapMfForm forms)),
        PG.GVec (Vector.fromList (List.map (fn p => intPolyToGen ("t", p)) fields))
      ])
    end

  fun mftobasis (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gs, gf) = expect2 "mftobasis" xs
      val sp = unwrapMfSpace "mftobasis" gs
      val f = unwrapMfForm "mftobasis" gf
    in
      case ModForm.toBasis (sp, f) of
          SOME coords => PG.GCol (Vector.map ratToGen coords)
        | NONE => PG.GCol (Vector.fromList [])
    end

  fun mfparams (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val gx = expect1 "mfparams" xs
    in
      case unwrapOpt gx of
          SOME (HModForm f) =>
            let
              val (p, fieldPoly) = ModForm.params f
              val (g, chi) = #nebentypus p
            in
              PG.GVec (Vector.fromList [
                PG.GInt (IntInf.fromInt (#level p)),
                ratToGen (#weight p),
                PG.GInt (ZnStar.conreyExp (g, chi)),
                intPolyToGen ("t", fieldPoly)
              ])
            end
        | SOME (HModFormSpace (_, p, _)) =>
            let val (g, chi) = #nebentypus p
            in
              PG.GVec (Vector.fromList [
                PG.GInt (IntInf.fromInt (#level p)),
                ratToGen (#weight p),
                PG.GInt (ZnStar.conreyExp (g, chi)),
                PG.GPol ("t", Vector.fromList [PG.GInt zeroI, PG.GInt oneI])
              ])
            end
        | _ => argErr ("mfparams", "expected modular form or space")
    end

  fun mfdescribe (_ : PG.ctx) (xs : args) : PG.gen =
    PG.GStr (ModForm.describe (unwrapMfForm "mfdescribe" (expect1 "mfdescribe" xs)))

  fun mffields (_ : PG.ctx) (xs : args) : PG.gen =
    let val sp = unwrapMfSpace "mffields" (expect1 "mffields" xs)
    in PG.GVec (Vector.fromList (List.map (fn p => intPolyToGen ("t", p)) (ModForm.fields sp))) end

  fun mfembed (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gf, idxOpt) =
        case xs of
            [f] => (f, NONE)
          | [f, gi] => (f, SOME (asSmallInt "mfembed" gi))
          | _ => argErr ("mfembed", "expected (f, [v])")
      val f = unwrapMfForm "mfembed" gf
    in
      PG.GVec (Vector.map cballToGen (ModForm.embed (#bitPrec c) (f, idxOpt)))
    end

  fun mfDelta (_ : PG.ctx) (xs : args) : PG.gen =
    let val () = expect0 "mfDelta" xs
    in wrapMfForm (ModForm.delta ()) end

  fun mfEk (_ : PG.ctx) (xs : args) : PG.gen =
    wrapMfForm (ModForm.ek (asSmallInt "mfEk" (expect1 "mfEk" xs)))

  fun mfEH (_ : PG.ctx) (xs : args) : PG.gen =
    wrapMfForm (ModForm.eh (asRat "mfEH" (expect1 "mfEH" xs)))

  fun mfTheta (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val psiOpt =
        case xs of
            [] => NONE
          | [g] =>
              (case g of
                   PG.GVec v =>
                     if Vector.length v = 0 then NONE
                     else
                       let val (gp, cp) = parseDirichletChar "mfTheta" g
                       in if ZnStar.modulus gp = oneI then NONE else SOME (gp, cp) end
                 | PG.GInt m =>
                     if m = oneI then NONE
                     else
                       let val (gp, cp) = parseDirichletChar "mfTheta" g
                       in if ZnStar.modulus gp = oneI then NONE else SOME (gp, cp) end
                 | _ =>
                     let val (gp, cp) = parseDirichletChar "mfTheta" g
                     in if ZnStar.modulus gp = oneI then NONE else SOME (gp, cp) end)
          | _ => argErr ("mfTheta", "expected ([psi])")
    in
      wrapMfForm (ModForm.theta psiOpt)
    end

  fun mfeisenstein (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, g1Opt, g2Opt) =
        case xs of
            [k] => (k, NONE, NONE)
          | [k, c1] => (k, SOME c1, NONE)
          | [k, c1, c2] => (k, SOME c1, SOME c2)
          | _ => argErr ("mfeisenstein", "expected (k, [chi1], [chi2])")
      val k = asSmallInt "mfeisenstein" gk
      val chi1 = case g1Opt of SOME c1 => parseDirichletChar "mfeisenstein" c1 | NONE => trivNebentypus 1
      val chi2 = case g2Opt of SOME c2 => parseDirichletChar "mfeisenstein" c2 | NONE => trivNebentypus 1
    in
      wrapMfForm (ModForm.eisenstein (k, chi1, chi2))
    end

  fun mftraceform (_ : PG.ctx) (xs : args) : PG.gen =
    wrapMfForm (ModForm.traceForm (parseMfParams "mftraceform" (expect1 "mftraceform" xs)))

  fun mffromell (c : PG.ctx) (xs : args) : PG.gen =
    wrapMfForm (ModForm.fromEll (unwrapEllQ c "mffromell" (expect1 "mffromell" xs)))

  fun mffrometaquo (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val m =
        case xs of
            [gm] => genToIntMat "mffrometaquo" gm
          | [gm, _] => genToIntMat "mffrometaquo" gm
          | _ => argErr ("mffrometaquo", "expected (eta, [flag])")
      val nr = IntMat.rows m
      val nc = IntMat.cols m
      val pairs =
        if nc = 2 then
          List.tabulate (nr, fn i =>
            (intInfToSmall "mffrometaquo" (IntMat.sub (m, i, 0)),
             intInfToSmall "mffrometaquo" (IntMat.sub (m, i, 1))))
        else if nr = 2 then
          List.tabulate (nc, fn j =>
            (intInfToSmall "mffrometaquo" (IntMat.sub (m, 0, j)),
             intInfToSmall "mffrometaquo" (IntMat.sub (m, 1, j))))
        else argErr ("mffrometaquo", "expected 2-column or 2-row eta-quotient matrix")
    in
      wrapMfForm (ModForm.fromEtaQuo pairs)
    end

  fun mffromqf (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gq, hpOpt) =
        case xs of
            [q] => (q, NONE)
          | [q, gp] => (q, if isEmptyOrZeroOpt gp then NONE else SOME (#2 (genToIntPoly "mffromqf" gp)))
          | _ => argErr ("mffromqf", "expected (Q, [P])")
    in
      wrapMfForm (ModForm.fromQf (genToIntMat "mffromqf" gq, hpOpt))
    end

  fun mfcoef (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gf, gn) = expect2 "mfcoef" xs
      val f = unwrapMfForm "mfcoef" gf
    in
      mfCoefToGen (f, ModForm.coef (f, asSmallInt "mfcoef" gn))
    end

  fun mfcoefs (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gf, gn, stepOpt) =
        case xs of
            [f, n] => (f, n, NONE)
          | [f, n, gd] => (f, n, SOME (asSmallInt "mfcoefs" gd))
          | _ => argErr ("mfcoefs", "expected (f, n, [d])")
      val f = unwrapMfForm "mfcoefs" gf
      val cs = ModForm.coefs (f, asSmallInt "mfcoefs" gn, stepOpt)
    in
      PG.GVec (Vector.map (fn p => mfCoefToGen (f, p)) cs)
    end

  fun mfhecke (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gs, gf, gn) = expect3 "mfhecke" xs
      val sp = unwrapMfSpace "mfhecke" gs
      val f = unwrapMfForm "mfhecke" gf
    in
      wrapMfForm (ModForm.hecke (sp, f, asSmallInt "mfhecke" gn))
    end

  fun mfheckemat (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gs, gn) = expect2 "mfheckemat" xs
      val sp = unwrapMfSpace "mfheckemat" gs
    in
      ratMatToGen (ModForm.heckeMat (sp, asSmallInt "mfheckemat" gn))
    end

  fun mfatkininit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gs, gq) = expect2 "mfatkininit" xs
      val sp = unwrapMfSpace "mfatkininit" gs
      val ad = ModForm.atkinInit (sp, asSmallInt "mfatkininit" gq)
    in
      wrapVec ([gs, gq], HModFormAtkin (ad, sp))
    end

  fun mfatkin (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gad, gf) = expect2 "mfatkin" xs
      val ad =
        case unwrapOpt gad of
            SOME (HModFormAtkin (a, _)) => a
          | _ => argErr ("mfatkin", "expected handle from mfatkininit")
    in
      wrapMfForm (ModForm.atkin (ad, unwrapMfForm "mfatkin" gf))
    end

  fun mfatkineigenvalues (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gs, gq) = expect2 "mfatkineigenvalues" xs
      val sp = unwrapMfSpace "mfatkineigenvalues" gs
      val evs = ModForm.atkinEigenvalues (sp, asSmallInt "mfatkineigenvalues" gq)
      fun evToGen (z : ComplexBall.t) : PG.gen =
        if RealBall.containsZero (ComplexBall.im z) then
          let
            val re = ComplexBall.re z
            fun tryDen d =
              let val sc = RealBall.mul (#bitPrec c) (re, RealBall.fromInt d)
              in
                case RealBall.roundInt sc of
                    SOME n =>
                      if RealBall.contains (sc, RealBall.fromIntInf n) then
                        SOME (ratToGen (Rational.make (n, IntInf.fromInt d)))
                      else NONE
                  | NONE => NONE
              end
          in
            case tryDen 1 of
                SOME g => g
              | NONE =>
                  (case tryDen 2 of
                       SOME g => g
                     | NONE => cballToGen z)
          end
        else cballToGen z
    in
      PG.GVec (Vector.fromList (List.map (fn v => PG.GVec (Vector.map evToGen v)) evs))
    end

  fun mfcusps (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val lvl = asSmallInt "mfcusps" (expect1 "mfcusps" xs)
      fun mfCuspToGen NONE =
            if lvl = 1 then PG.GInt zeroI
            else ratToGen (Rational.make (oneI, IntInf.fromInt lvl))
        | mfCuspToGen (SOME q) = ratToGen q
    in
      PG.GVec (Vector.fromList (List.map mfCuspToGen (ModForm.cusps lvl)))
    end

  fun mfnumcusps (_ : PG.ctx) (xs : args) : PG.gen =
    PG.GInt (IntInf.fromInt (ModForm.numCusps (asSmallInt "mfnumcusps" (expect1 "mfnumcusps" xs))))

  fun mfcuspwidth (_ : PG.ctx) (xs : args) : PG.gen =
    let val (gl, gc) = expect2 "mfcuspwidth" xs
    in PG.GInt (IntInf.fromInt (ModForm.cuspWidth (asSmallInt "mfcuspwidth" gl, genToCusp "mfcuspwidth" gc))) end

  fun mfcuspisregular (_ : PG.ctx) (xs : args) : PG.gen =
    let val (gp, gc) = expect2 "mfcuspisregular" xs
    in boolToGen (ModForm.cuspIsRegular (parseMfParams "mfcuspisregular" gp, genToCusp "mfcuspisregular" gc)) end

  fun mfcuspval (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gs, gf, gc) = expect3 "mfcuspval" xs
      val sp = unwrapMfSpace "mfcuspval" gs
      val f = unwrapMfForm "mfcuspval" gf
    in
      ratToGen (ModForm.cuspVal (sp, f, genToCusp "mfcuspval" gc))
    end

  fun mfcosets (_ : PG.ctx) (xs : args) : PG.gen =
    let val lvl = asSmallInt "mfcosets" (expect1 "mfcosets" xs)
    in PG.GVec (Vector.map sl2ToGen (ModForm.cosets lvl)) end

  fun mftocoset (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gl, gm) =
        case xs of
            [n, m] => (n, m)
          | [n, m, _] => (n, m)
          | _ => argErr ("mftocoset", "expected (N, M, [Lcosets])")
      val (gam, idx) = ModForm.toCoset (asSmallInt "mftocoset" gl, genToSl2 "mftocoset" gm)
    in
      PG.GVec (Vector.fromList [sl2ToGen gam, PG.GInt (IntInf.fromInt (idx + 1))])
    end

  fun mfconductor (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gs, gf) = expect2 "mfconductor" xs
    in
      PG.GInt (IntInf.fromInt (ModForm.conductor (unwrapMfSpace "mfconductor" gs, unwrapMfForm "mfconductor" gf)))
    end

  fun mflinear (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gfs, gcs) = expect2 "mflinear" xs
      val fs = List.map (unwrapMfForm "mflinear") (asVecList "mflinear" gfs)
      val cs = List.map (asRat "mflinear") (asVecList "mflinear" gcs)
    in
      wrapMfForm (ModForm.linear (fs, cs))
    end

  fun mfmul (_ : PG.ctx) (xs : args) : PG.gen =
    let val (g1, g2) = expect2 "mfmul" xs
    in wrapMfForm (ModForm.mul (unwrapMfForm "mfmul" g1, unwrapMfForm "mfmul" g2)) end

  fun mfdiv (_ : PG.ctx) (xs : args) : PG.gen =
    let val (g1, g2) = expect2 "mfdiv" xs
    in wrapMfForm (ModForm.divF (unwrapMfForm "mfdiv" g1, unwrapMfForm "mfdiv" g2)) end

  fun mfpow (_ : PG.ctx) (xs : args) : PG.gen =
    let val (gf, gn) = expect2 "mfpow" xs
    in wrapMfForm (ModForm.pow (unwrapMfForm "mfpow" gf, asSmallInt "mfpow" gn)) end

  fun mfshift (_ : PG.ctx) (xs : args) : PG.gen =
    let val (gf, gm) = expect2 "mfshift" xs
    in wrapMfForm (ModForm.shift (unwrapMfForm "mfshift" gf, asSmallInt "mfshift" gm)) end

  fun mfbd (_ : PG.ctx) (xs : args) : PG.gen =
    let val (gf, gd) = expect2 "mfbd" xs
    in wrapMfForm (ModForm.bd (unwrapMfForm "mfbd" gf, asSmallInt "mfbd" gd)) end

  fun mfderiv (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gf, ord) =
        case xs of
            [f] => (f, 1)
          | [f, go] => (f, asSmallInt "mfderiv" go)
          | _ => argErr ("mfderiv", "expected (f, [m])")
    in
      wrapMfForm (ModForm.deriv (unwrapMfForm "mfderiv" gf, ord))
    end

  fun mfderivE2 (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gf, ord) =
        case xs of
            [f] => (f, 1)
          | [f, go] => (f, asSmallInt "mfderivE2" go)
          | _ => argErr ("mfderivE2", "expected (f, [m])")
    in
      wrapMfForm (ModForm.derivE2 (unwrapMfForm "mfderivE2" gf, ord))
    end

  fun mfbracket (_ : PG.ctx) (xs : args) : PG.gen =
    let val (g1, g2, gm) = expect3 "mfbracket" xs
    in wrapMfForm (ModForm.bracket (unwrapMfForm "mfbracket" g1, unwrapMfForm "mfbracket" g2, asSmallInt "mfbracket" gm)) end

  fun mftonew (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gs, gf) = expect2 "mftonew" xs
      val terms = ModForm.toNew (unwrapMfSpace "mftonew" gs, unwrapMfForm "mftonew" gf)
    in
      PG.GVec (Vector.fromList (List.map (fn (d, nf) =>
        PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt d), wrapMfForm nf])) terms))
    end

  fun mftwist (_ : PG.ctx) (xs : args) : PG.gen =
    let val (gf, gd) = expect2 "mftwist" xs
    in wrapMfForm (ModForm.twist (unwrapMfForm "mftwist" gf, asInt "mftwist" gd)) end

  fun mfeval (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gs, gf, gtau) = expect3 "mfeval" xs
      val sp = unwrapMfSpace "mfeval" gs
      val f = unwrapMfForm "mfeval" gf
    in
      cballToGen (ModForm.eval (#bitPrec c) (sp, f, PG.toComplexBall (c, gtau)))
    end

  fun mfslashexpansion (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gs, gf, gm, gn) = expect4 "mfslashexpansion" xs
      val sp = unwrapMfSpace "mfslashexpansion" gs
      val f = unwrapMfForm "mfslashexpansion" gf
      val m = genToSl2 "mfslashexpansion" gm
      val cs = ModForm.slashExpansion (sp, f, m, asSmallInt "mfslashexpansion" gn)
    in
      PG.GVec (Vector.map cballToGen cs)
    end

  fun mfsymbol (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gs, gf) = expect2 "mfsymbol" xs
      val sp = unwrapMfSpace "mfsymbol" gs
      val f = unwrapMfForm "mfsymbol" gf
    in
      wrapVec ([gs, gf], HModFormSym (ModForm.symbol (sp, f), sp, f))
    end

  fun mfsymboleval (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gsym, gc1, gc2Opt) =
        case xs of
            [sym, c1] => (sym, c1, NONE)
          | [sym, c1, c2] => (sym, c1, SOME c2)
          | _ => argErr ("mfsymboleval", "expected (sym, cusp1, [cusp2])")
      val sym = unwrapMfSym "mfsymboleval" gsym
      val c1 = genToCusp "mfsymboleval" gc1
      val c2 = case gc2Opt of SOME c2 => genToCusp "mfsymboleval" c2 | NONE => NONE
    in
      cballToGen (ModForm.symbolEval (#bitPrec c) (sym, c1, c2))
    end

  fun mfperiodpol (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (sym, parOpt) =
        case xs of
            [gsym] => (unwrapMfSym "mfperiodpol" gsym, NONE)
          | [g1, g2] =>
              (case unwrapOpt g2 of
                   SOME (HModForm f) =>
                     (ModForm.symbol (unwrapMfSpace "mfperiodpol" g1, f), NONE)
                 | _ =>
                     (unwrapMfSym "mfperiodpol" g1, SOME (asSmallInt "mfperiodpol" g2)))
          | [gs, gf, gp] =>
              let
                val sp = unwrapMfSpace "mfperiodpol" gs
                val f = unwrapMfForm "mfperiodpol" gf
              in
                (ModForm.symbol (sp, f), SOME (asSmallInt "mfperiodpol" gp))
              end
          | _ => argErr ("mfperiodpol", "expected (sym, [parity]) or (mf, F, [parity])")
      val p = ModForm.periodPol (#bitPrec c) (sym, parOpt)
    in
      PG.GPol ("x", Vector.map cballToGen p)
    end

  fun mfperiodpolbasis (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gw, parOpt) =
        case xs of
            [w] => (w, NONE)
          | [w, gp] => (w, SOME (asSmallInt "mfperiodpolbasis" gp))
          | _ => argErr ("mfperiodpolbasis", "expected (k, [flag])")
      val ps = ModForm.periodPolBasis (asSmallInt "mfperiodpolbasis" gw, parOpt)
    in
      PG.GVec (Vector.fromList (List.map (fn p => ratPolyToGen ("x", p)) ps))
    end

  fun mfpetersson (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (s1, s2) =
        case xs of
            [g1] =>
              let val s = unwrapMfSym "mfpetersson" g1
              in (s, s) end
          | [g1, g2] =>
              (unwrapMfSym "mfpetersson" g1, unwrapMfSym "mfpetersson" g2)
          | _ => argErr ("mfpetersson", "expected (fs, [gs])")
    in
      cballToGen (ModForm.petersson (#bitPrec c) (s1, s2))
    end

  fun mfmanin (c : PG.ctx) (xs : args) : PG.gen =
    let
      val sym = unwrapMfSym "mfmanin" (expect1 "mfmanin" xs)
      val (wPlus, wMinus) = ModForm.manin (#bitPrec c) sym
    in
      PG.GVec (Vector.fromList [cballToGen wPlus, cballToGen wMinus])
    end

  fun mftaylor (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gf, gtau0, gn) = expect3 "mftaylor" xs
      val f = unwrapMfForm "mftaylor" gf
      val cs = ModForm.taylor (#bitPrec c) (f, PG.toComplexBall (c, gtau0), asSmallInt "mftaylor" gn)
    in
      PG.GVec (Vector.map cballToGen cs)
    end

  fun mfshimura (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gs, gf, d) =
        case xs of
            [s, f] => (s, f, oneI)
          | [s, f, gd] => (s, f, asInt "mfshimura" gd)
          | _ => argErr ("mfshimura", "expected (mf, f, [D])")
      val sp = unwrapMfSpace "mfshimura" gs
      val f = unwrapMfForm "mfshimura" gf
      val (sp2, f2) = ModForm.shimura (sp, f, d)
      val (p2, _) = ModForm.params f2
    in
      PG.GVec (Vector.fromList [wrapMfSpace (sp2, p2, ModForm.NewCuspidal), wrapMfForm f2])
    end

  fun mfkohnenbasis (_ : PG.ctx) (xs : args) : PG.gen =
    let val sp = unwrapMfSpace "mfkohnenbasis" (expect1 "mfkohnenbasis" xs)
    in PG.GVec (Vector.fromList (List.map wrapMfForm (ModForm.kohnenBasis sp))) end

  fun mfkohneneigenbasis (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gs, gb) = expect2 "mfkohneneigenbasis" xs
      val sp = unwrapMfSpace "mfkohneneigenbasis" gs
      val bs = List.map (unwrapMfForm "mfkohneneigenbasis") (asVecList "mfkohneneigenbasis" gb)
    in
      PG.GVec (Vector.fromList (List.map wrapMfForm (ModForm.kohnenEigenBasis (sp, bs))))
    end

  fun mfkohnenbijection (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val gsp = expect1 "mfkohnenbijection" xs
      val (sp, p) =
        case unwrapOpt gsp of
            SOME (HModFormSpace (s, prms, _)) => (s, prms)
          | _ => argErr ("mfkohnenbijection", "expected modular form space")
      val mat = ModForm.kohnenBijection sp
      val kPlus = ModForm.kohnenBasis sp
      val n2 = #level p div 4
      val w2 = Rational.- (Rational.* (#weight p, Rational.fromInt 2), Rational.one)
      val p2 = {level = n2, weight = w2, nebentypus = trivNebentypus n2}
      val sp2 = ModForm.init (p2, ModForm.Cuspidal)
      val mf2Gen = wrapMfSpace (sp2, p2, ModForm.Cuspidal)
      val kGen = PG.GVec (Vector.fromList (List.map wrapMfForm kPlus))
      val shiGen =
        if List.null kPlus then PG.GVec (Vector.fromList [])
        else PG.GVec (Vector.fromList [PG.GVec (Vector.fromList [PG.GInt oneI, PG.GInt oneI])])
    in
      PG.GVec (Vector.fromList [mf2Gen, ratMatToGen mat, kGen, shiGen])
    end

  fun mfgaloistype (_ : PG.ctx) (xs : args) : PG.gen =
    let
      fun galoisCode (s : string) : PG.gen =
        case s of
            "A_4" => PG.GInt (IntInf.fromInt ~12)
          | "S_4" => PG.GInt (IntInf.fromInt ~24)
          | "A_5" => PG.GInt (IntInf.fromInt ~60)
          | _ =>
              if String.isPrefix "D_" s then
                (case IntInf.fromString (String.extract (s, 2, NONE)) of
                     SOME n => PG.GInt (twoI * n)
                   | NONE => argErr ("mfgaloistype", "unrecognized dihedral Galois type: " ^ s))
              else argErr ("mfgaloistype", "unrecognized Galois type: " ^ s)
    in
      case xs of
          [gnk] =>
            let
              val sp =
                case unwrapOpt gnk of
                    SOME (HModFormSpace (s, _, _)) => s
                  | _ =>
                      let val p = parseMfParams "mfgaloistype" gnk
                      in ModForm.init (p, ModForm.NewCuspidal) end
              val fs = ModForm.eigenBasis sp
            in
              PG.GVec (Vector.fromList (List.map (fn f => galoisCode (ModForm.galoisType (sp, f))) fs))
            end
        | [gs, gf] =>
            galoisCode (ModForm.galoisType (unwrapMfSpace "mfgaloistype" gs, unwrapMfForm "mfgaloistype" gf))
        | _ => argErr ("mfgaloistype", "expected (NK, [F])")
    end

  fun mfgaloisprojrep (_ : PG.ctx) (xs : args) : PG.gen =
    let val (gs, gf) = expect2 "mfgaloisprojrep" xs
    in intPolyToGen ("x", ModForm.galoisProjRep (unwrapMfSpace "mfgaloisprojrep" gs, unwrapMfForm "mfgaloisprojrep" gf)) end

  fun mfisCM (_ : PG.ctx) (xs : args) : PG.gen =
    case ModForm.isCm (unwrapMfForm "mfisCM" (expect1 "mfisCM" xs)) of
        SOME d => PG.GInt d
      | NONE => PG.GInt zeroI

  fun mfisequal (_ : PG.ctx) (xs : args) : PG.gen =
    let val (g1, g2) = expect2 "mfisequal" xs
    in boolToGen (ModForm.isEqual (unwrapMfForm "mfisequal" g1, unwrapMfForm "mfisequal" g2)) end

  fun mfisetaquo (_ : PG.ctx) (xs : args) : PG.gen =
    case ModForm.isEtaQuo (unwrapMfForm "mfisetaquo" (expect1 "mfisetaquo" xs)) of
        NONE => PG.GInt zeroI
      | SOME pairs =>
          PG.GMat (Vector.fromList (List.map (fn (d, r) =>
            Vector.fromList [PG.GInt (IntInf.fromInt d), PG.GInt (IntInf.fromInt r)]) pairs))

  fun mfsearch (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, maxDim) =
        case xs of
            [p] => (p, 100)
          | [p, gd] => (p, asSmallInt "mfsearch" gd)
          | _ => argErr ("mfsearch", "expected (NK, [maxdim])")
      val fs = ModForm.search (parseMfParams "mfsearch" gp, maxDim)
    in
      PG.GVec (Vector.fromList (List.map wrapMfForm fs))
    end

  fun mfeigensearch (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gp, gcons) = expect2 "mfeigensearch" xs
      val cons = List.map (fn item =>
        let
          val iv = asVec "mfeigensearch" item
          val _ = if Vector.length iv <> 2 then argErr ("mfeigensearch", "expected [p, ap] pair") else ()
        in
          (asSmallInt "mfeigensearch" (Vector.sub (iv, 0)),
           asInt "mfeigensearch" (Vector.sub (iv, 1)))
        end) (asVecList "mfeigensearch" gcons)
      val fs = ModForm.eigenSearch (parseMfParams "mfeigensearch" gp, cons)
    in
      PG.GVec (Vector.fromList (List.map wrapMfForm fs))
    end

  (* ---- Modular symbols (31 functions) ---- *)

  fun wrapMsSpace (m : ModSym.space) : PG.gen =
    wrapVec ([
      PG.GInt (IntInf.fromInt (ModSym.getLevel m)),
      PG.GInt (IntInf.fromInt (ModSym.getWeight m)),
      PG.GInt (IntInf.fromInt (ModSym.getSign m))
    ], HModSymSpace m)

  fun wrapMsSub (m : ModSym.space, sub : ModSym.subspace) : PG.gen =
    wrapVec ([wrapMsSpace m], HModSymSub (m, sub))

  fun wrapMsSym (m : ModSym.space, s : ModSym.sym) : PG.gen =
    wrapVec ([wrapMsSpace m], HModSym (m, s))

  fun unwrapMsSpace (oper : string) (g : PG.gen) : ModSym.space =
    case unwrapOpt g of
        SOME (HModSymSpace m) => m
      | SOME (HModSymSub (m, _)) => m
      | SOME (HModSym (m, _)) => m
      | _ => argErr (oper, "expected modular symbol space")

  fun unwrapMsSub (oper : string) (g : PG.gen) : ModSym.space * ModSym.subspace =
    case unwrapOpt g of
        SOME (HModSymSub x) => x
      | _ => argErr (oper, "expected modular symbol subspace")

  fun unwrapMsSym (oper : string) (g : PG.gen) : ModSym.space * ModSym.sym =
    case unwrapOpt g of
        SOME (HModSym x) => x
      | _ => argErr (oper, "expected modular symbol")

  fun msinit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gl, gw, sgn) =
        case xs of
            [n, k] => (n, k, 0)
          | [n, k, gs] => (n, k, asSmallInt "msinit" gs)
          | _ => argErr ("msinit", "expected (N, k, [sign])")
    in
      wrapMsSpace (ModSym.init {
        level = asSmallInt "msinit" gl,
        weight = asSmallInt "msinit" gw,
        sign = sgn
      })
    end

  fun msgetlevel (_ : PG.ctx) (xs : args) : PG.gen =
    PG.GInt (IntInf.fromInt (ModSym.getLevel (unwrapMsSpace "msgetlevel" (expect1 "msgetlevel" xs))))

  fun msgetweight (_ : PG.ctx) (xs : args) : PG.gen =
    PG.GInt (IntInf.fromInt (ModSym.getWeight (unwrapMsSpace "msgetweight" (expect1 "msgetweight" xs))))

  fun msgetsign (_ : PG.ctx) (xs : args) : PG.gen =
    PG.GInt (IntInf.fromInt (ModSym.getSign (unwrapMsSpace "msgetsign" (expect1 "msgetsign" xs))))

  fun msdim (_ : PG.ctx) (xs : args) : PG.gen =
    let val g = expect1 "msdim" xs
    in
      case unwrapOpt g of
          SOME (HModSymSub (m, sub)) => PG.GInt (IntInf.fromInt (IntMat.cols (ModSym.lattice (m, sub))))
        | _ => PG.GInt (IntInf.fromInt (ModSym.dim (unwrapMsSpace "msdim" g)))
    end

  fun mscuspidal (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gm, flag) =
        case xs of
            [m] => (m, 0)
          | [m, gf] => (m, asSmallInt "mscuspidal" gf)
          | _ => argErr ("mscuspidal", "expected (M, [flag])")
      val m = unwrapMsSpace "mscuspidal" gm
      val s = ModSym.cuspidal m
    in
      if flag = 1 then
        PG.GVec (Vector.fromList [wrapMsSub (m, s), wrapMsSub (m, ModSym.eisenstein m)])
      else wrapMsSub (m, s)
    end

  fun mseisenstein (_ : PG.ctx) (xs : args) : PG.gen =
    let val m = unwrapMsSpace "mseisenstein" (expect1 "mseisenstein" xs)
    in wrapMsSub (m, ModSym.eisenstein m) end

  fun msnew (_ : PG.ctx) (xs : args) : PG.gen =
    let val m = unwrapMsSpace "msnew" (expect1 "msnew" xs)
    in wrapMsSub (m, ModSym.newSpace m) end

  fun mscosets (_ : PG.ctx) (xs : args) : PG.gen =
    let val m = unwrapMsSpace "mscosets" (expect1 "mscosets" xs)
    in PG.GVec (Vector.map sl2ToGen (ModSym.cosets m)) end

  fun fareyPolyToGen (fp : ModSym.farey_poly) : PG.gen =
    PG.GVec (Vector.fromList [
      PG.GVec (Vector.map cuspToGen (#cusps fp)),
      PG.GVec (Vector.map (PG.GInt o IntInf.fromInt) (#pairing fp)),
      PG.GVec (Vector.map sl2ToGen (#gens fp))
    ])

  fun msfarey (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val lvl =
        case expect1 "msfarey" xs of
            PG.GInt n => intInfToSmall "msfarey" n
          | g => ModSym.getLevel (unwrapMsSpace "msfarey" g)
    in
      fareyPolyToGen (ModSym.farey lvl)
    end

  fun mspolygon (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val lvl =
        case expect1 "mspolygon" xs of
            PG.GInt n => intInfToSmall "mspolygon" n
          | g => ModSym.getLevel (unwrapMsSpace "mspolygon" g)
    in
      fareyPolyToGen (ModSym.polygon lvl)
    end

  fun mspathgens (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val m = unwrapMsSpace "mspathgens" (expect1 "mspathgens" xs)
      val (gs, rels) = ModSym.pathGens m
    in
      PG.GVec (Vector.fromList [PG.GVec (Vector.map sl2ToGen gs), intMatToGen rels])
    end

  fun mspathlog (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gm, gmat) = expect2 "mspathlog" xs
      val m = unwrapMsSpace "mspathlog" gm
      val w = ModSym.pathLog (m, genToSl2 "mspathlog" gmat)
    in
      PG.GCol (Vector.fromList (List.map (PG.GInt o IntInf.fromInt) w))
    end

  fun unpackSpaceAndOptSub (oper : string) (gm : PG.gen) (ghOpt : PG.gen option) : ModSym.space * ModSym.subspace option =
    case (unwrapOpt gm, ghOpt) of
        (SOME (HModSymSub (m, sub)), NONE) => (m, SOME sub)
      | (SOME (HModSymSpace m), NONE) => (m, NONE)
      | (SOME (HModSymSpace m), SOME gh) =>
          if isEmptyOrZeroOpt gh then (m, NONE)
          else (m, SOME (#2 (unwrapMsSub oper gh)))
      | _ => argErr (oper, "expected modular symbol space")

  fun mshecke (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gm, gp, ghOpt) =
        case xs of
            [m, p] => (m, p, NONE)
          | [m, p, h] => (m, p, SOME h)
          | _ => argErr ("mshecke", "expected (M, p, [H])")
      val (m, subOpt) = unpackSpaceAndOptSub "mshecke" gm ghOpt
    in
      ratMatToGen (ModSym.hecke (m, asSmallInt "mshecke" gp, subOpt))
    end

  fun msatkinlehner (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gm, gq, ghOpt) =
        case xs of
            [m, q] => (m, q, NONE)
          | [m, q, h] => (m, q, SOME h)
          | _ => argErr ("msatkinlehner", "expected (M, q, [H])")
      val (m, subOpt) = unpackSpaceAndOptSub "msatkinlehner" gm ghOpt
    in
      ratMatToGen (ModSym.atkinLehner (m, asSmallInt "msatkinlehner" gq, subOpt))
    end

  fun msstar (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gm, ghOpt) =
        case xs of
            [m] => (m, NONE)
          | [m, h] => (m, SOME h)
          | _ => argErr ("msstar", "expected (M, [H])")
      val (m, subOpt) = unpackSpaceAndOptSub "msstar" gm ghOpt
    in
      ratMatToGen (ModSym.star (m, subOpt))
    end

  fun mssplit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gm, ghOpt, dimOpt) =
        case xs of
            [m] => (m, NONE, NONE)
          | [m, h] => (m, SOME h, NONE)
          | [m, h, d] => (m, if isEmptyOrZeroOpt h then NONE else SOME h,
                          if isEmptyOrZeroOpt d then NONE else SOME (asSmallInt "mssplit" d))
          | _ => argErr ("mssplit", "expected (M, [H], [dim])")
      val (m, subOpt) = unpackSpaceAndOptSub "mssplit" gm ghOpt
      val subs = ModSym.split (m, subOpt, dimOpt)
    in
      PG.GVec (Vector.fromList (List.map (fn s => wrapMsSub (m, s)) subs))
    end

  fun mslattice (_ : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [gm] =>
          (case unwrapOpt gm of
               SOME (HModSymSub (m, sub)) => intMatToGen (ModSym.lattice (m, sub))
             | SOME (HModSymSpace m) => intMatToGen (IntMat.identity (ModSym.dim m))
             | _ => argErr ("mslattice", "expected modular symbol space or subspace"))
      | [gm, gh] =>
          let
            val m0 = unwrapMsSpace "mslattice" gm
            val (m, sub) = unwrapMsSub "mslattice" gh
            val () =
              if ModSym.getLevel m <> ModSym.getLevel m0
                 orelse ModSym.getWeight m <> ModSym.getWeight m0
                 orelse ModSym.getSign m <> ModSym.getSign m0 then
                argErr ("mslattice", "subspace does not belong to modular symbol space")
              else ()
          in
            intMatToGen (ModSym.lattice (m, sub))
          end
      | _ => argErr ("mslattice", "expected (M, [H])")

  fun msqexpansion (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gm, gh, bTerms) =
        case xs of
            [m, h] => (m, h, #seriesPrec c)
          | [m, h, gb] => (m, h, asSmallInt "msqexpansion" gb)
          | _ => argErr ("msqexpansion", "expected (M, projH, [B])")
      val m = unwrapMsSpace "msqexpansion" gm
      val sub =
        case unwrapOpt gh of
            SOME (HModSymSub (_, s)) => s
          | _ =>
              let
                fun matVecMul (mat : RatMat.t, v : Rational.t vector, transpose : bool) : Rational.t vector =
                  let
                    val nr = RatMat.rows mat
                    val nc = RatMat.cols mat
                  in
                    if not transpose then
                      Vector.tabulate (nr, fn i =>
                        let
                          fun sum j acc =
                            if j >= nc then acc
                            else sum (j + 1) (Rational.+ (acc, Rational.* (RatMat.sub (mat, i, j), Vector.sub (v, j))))
                        in
                          sum 0 Rational.zero
                        end)
                    else
                      Vector.tabulate (nc, fn j =>
                        let
                          fun sum i acc =
                            if i >= nr then acc
                            else sum (i + 1) (Rational.+ (acc, Rational.* (RatMat.sub (mat, i, j), Vector.sub (v, i))))
                        in
                          sum 0 Rational.zero
                        end)
                  end
                fun findEigConstraints (v : Rational.t vector, transpose : bool) =
                  let
                    val d = Vector.length v
                    fun firstNz i =
                      if i >= d then NONE
                      else if not (Rational.isZero (Vector.sub (v, i))) then SOME i
                      else firstNz (i + 1)
                  in
                    case firstNz 0 of
                        NONE => NONE
                      | SOME idx0 =>
                          let
                            val v0 = Vector.sub (v, idx0)
                            val primes = [2, 3, 5, 7, 11]
                            fun checkPrimes [] acc = SOME (List.rev acc)
                              | checkPrimes (p :: rest) acc =
                                  let
                                    val tp = ModSym.hecke (m, p, NONE)
                                    val w = matVecMul (tp, v, transpose)
                                    val lam = Rational./ (Vector.sub (w, idx0), v0)
                                    fun eqAll i =
                                      if i >= d then true
                                      else Rational.compare (Vector.sub (w, i), Rational.* (lam, Vector.sub (v, i))) = EQUAL
                                           andalso eqAll (i + 1)
                                  in
                                    if eqAll 0 then
                                      let
                                        val c0 = IntInf.~ (Rational.num lam)
                                        val c1 = Rational.den lam
                                        val ip = IntPoly.fromCoeffs (Vector.fromList [c0, c1])
                                      in
                                        checkPrimes rest ((p, ip) :: acc)
                                      end
                                    else NONE
                                  end
                          in
                            checkPrimes primes []
                          end
                  end
                val vec = Vector.map (asRat "msqexpansion") (asVec "msqexpansion" gh)
              in
                if Vector.length vec <> ModSym.dim m then
                  argErr ("msqexpansion", "eigenvector dimension mismatch")
                else
                  case findEigConstraints (vec, false) of
                      SOME cs => ModSym.fromHecke (m, cs)
                    | NONE =>
                        (case findEigConstraints (vec, true) of
                             SOME cs => ModSym.fromHecke (m, cs)
                           | NONE => argErr ("msqexpansion", "vector is not a Hecke eigenvector"))
              end
      val coeffs = ModSym.qExpansion (m, sub, bTerms)
      val cGens = Vector.map (fn p =>
        if RatPoly.degree p <= 0 then ratToGen (RatPoly.coeff (p, 0))
        else ratPolyToGen ("t", p)) coeffs
    in
      PG.GVec cGens
    end

  fun mspetersson (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gm, g1, g2) = expect3 "mspetersson" xs
      val m = unwrapMsSpace "mspetersson" gm
      val (_, s1) = unwrapMsSym "mspetersson" g1
      val (_, s2) = unwrapMsSym "mspetersson" g2
    in
      ratToGen (ModSym.petersson (m, s1, s2))
    end

  fun msfromell (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (ge, sgn) =
        case xs of
            [e] => (e, 0)
          | [e, gs] => (e, asSmallInt "msfromell" gs)
          | _ => argErr ("msfromell", "expected (E, [sign])")
      val e = unwrapEllQ c "msfromell" ge
      val (m, sym) = ModSym.fromEll (e, sgn)
    in
      PG.GVec (Vector.fromList [wrapMsSpace m, wrapMsSym (m, sym)])
    end

  fun msfromhecke (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gm, gcons) =
        case xs of
            [m, cons] => (m, cons)
          | [m, cons, _] => (m, cons)
          | _ => argErr ("msfromhecke", "expected (M, v, [H])")
      val m = unwrapMsSpace "msfromhecke" gm
      val cons = List.map (fn item =>
        let
          val iv = asVec "msfromhecke" item
          val _ = if Vector.length iv <> 2 then argErr ("msfromhecke", "expected [p, P] pair") else ()
        in
          (asSmallInt "msfromhecke" (Vector.sub (iv, 0)),
           #2 (genToIntPoly "msfromhecke" (Vector.sub (iv, 1))))
        end) (asVecList "msfromhecke" gcons)
    in
      wrapMsSub (m, ModSym.fromHecke (m, cons))
    end

  fun msfromcusp (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gm, gc) = expect2 "msfromcusp" xs
      val m = unwrapMsSpace "msfromcusp" gm
    in
      wrapMsSym (m, ModSym.fromCusp (m, genToCusp "msfromcusp" gc))
    end

  fun mseval (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gm, gs, pathOpt) =
        case xs of
            [m, s] => (m, s, NONE)
          | [m, s, gp] =>
              if isEmptyOrZeroOpt gp then (m, s, NONE)
              else
                let val pv = asVec "mseval" gp
                in
                  if Vector.length pv = 2 then
                    (m, s, SOME (genToCusp "mseval" (Vector.sub (pv, 0)),
                                 genToCusp "mseval" (Vector.sub (pv, 1))))
                  else argErr ("mseval", "expected path [a, b]")
                end
          | _ => argErr ("mseval", "expected (M, s, [path])")
      val m = unwrapMsSpace "mseval" gm
      val (_, sym) = unwrapMsSym "mseval" gs
      val p = ModSym.eval (m, sym, pathOpt)
    in
      if RatPoly.degree p <= 0 then ratToGen (RatPoly.coeff (p, 0))
      else ratPolyToGen ("x", p)
    end

  fun msissymbol (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gm, gs) = expect2 "msissymbol" xs
      val m = unwrapMsSpace "msissymbol" gm
      val (_, sym) = unwrapMsSym "msissymbol" gs
    in
      boolToGen (ModSym.isSymbol (m, sym))
    end

  fun mspadicinit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gm, gp, gn, slopeOpt) =
        case xs of
            [m, p, n] => (m, p, n, NONE)
          | [m, p, n, gs] => (m, p, n, SOME (asSmallInt "mspadicinit" gs))
          | _ => argErr ("mspadicinit", "expected (M, p, n, [flag])")
      val m = unwrapMsSpace "mspadicinit" gm
      val p = asInt "mspadicinit" gp
      val rp = asSmallInt "mspadicinit" gn
      val pctx = ModSym.padicInit (m, p, rp, slopeOpt)
    in
      wrapVec ([gm, PG.GInt p, PG.GInt (IntInf.fromInt rp)], HModSymPadicCtx (pctx, p, rp))
    end

  fun unwrapMsPadicCtx (oper : string) (g : PG.gen) : ModSym.padic_ctx * IntInf.int * int =
    case unwrapOpt g of
        SOME (HModSymPadicCtx x) => x
      | _ => argErr (oper, "expected mspadicinit handle")

  fun mstooms (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gmp, gs) = expect2 "mstooms" xs
      val (pctx, p, rp) = unwrapMsPadicCtx "mstooms" gmp
      val (_, sym) = unwrapMsSym "mstooms" gs
      val oms = ModSym.toOms (pctx, sym)
    in
      wrapVec ([PG.GInt p, PG.GInt (IntInf.fromInt rp)], HModSymOms (pctx, sym, oms))
    end

  fun msomseval (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gmp, gphi, gpath) = expect3 "msomseval" xs
      val (pctx, p, _) = unwrapMsPadicCtx "msomseval" gmp
      val oms =
        case unwrapOpt gphi of
            SOME (HModSymOms (_, _, o0)) => o0
          | _ => argErr ("msomseval", "expected overconvergent modular symbol")
      val pv = asVec "msomseval" gpath
      val _ = if Vector.length pv <> 2 then argErr ("msomseval", "expected [a, b] path") else ()
      val path = (genToCusp "msomseval" (Vector.sub (pv, 0)),
                  genToCusp "msomseval" (Vector.sub (pv, 1)))
      val f = Padic.makeField p
    in
      PG.GVec (Vector.map (fn x => PG.GPadic (f, x)) (ModSym.omsEval (pctx, oms, path)))
    end

  fun mspadicmoments (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gmp, gs, dOpt) =
        case xs of
            [mp, s] => (mp, s, NONE)
          | [mp, s, gd] => (mp, s, parsePadicTwistDiscOpt "mspadicmoments" gd)
          | _ => argErr ("mspadicmoments", "expected (Mp, x, [D])")
      val (pctx, p, rp) = unwrapMsPadicCtx "mspadicmoments" gmp
      val sym =
        case unwrapOpt gs of
            SOME (HModSymOms (_, s, _)) => s
          | _ => #2 (unwrapMsSym "mspadicmoments" gs)
      val mom = ModSym.padicMoments (pctx, sym, dOpt)
    in
      wrapVec ([PG.GInt p, PG.GInt (IntInf.fromInt rp)], HModSymPadicMom (mom, p, rp))
    end

  fun unwrapMsPadicMom (oper : string) (g : PG.gen) : ModSym.padic_moments * IntInf.int * int =
    case unwrapOpt g of
        SOME (HModSymPadicMom x) => x
      | _ => argErr (oper, "expected mspadicmoments handle")

  fun mspadicseries (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gmom, iOrd) =
        case xs of
            [mom] => (mom, 0)
          | [mom, gi] => (mom, asSmallInt "mspadicseries" gi)
          | _ => argErr ("mspadicseries", "expected (mu, [i])")
      val (mom, p, rp) = unwrapMsPadicMom "mspadicseries" gmom
      val f = Padic.makeField p
    in
      serPadicToGen ("T", f, rp, ModSym.padicSeries (mom, iOrd))
    end

  fun mspadicL (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gmom, charOpt, iOrd) =
        case xs of
            [mom] => (mom, NONE, 0)
          | [mom, gs] => (mom, SOME (asSmallInt "mspadicL" gs), 0)
          | [mom, gs, gi] => (mom, if isEmptyOrZeroOpt gs then NONE else SOME (asSmallInt "mspadicL" gs), asSmallInt "mspadicL" gi)
          | _ => argErr ("mspadicL", "expected (mu, [s], [i])")
      val (mom, p, _) = unwrapMsPadicMom "mspadicL" gmom
      val f = Padic.makeField p
    in
      PG.GPadic (f, ModSym.padicL (mom, charOpt, iOrd))
    end

  (* ---- Hypergeometric motives (12 functions: Hgm) ---- *)

  fun wrapHgm (h : Hgm.t) : PG.gen =
    let
      val (cA, cB) = Hgm.cyclo h
      val {degree, weight, ...} = Hgm.params h
    in
      wrapVec ([
        PG.GVec (Vector.fromList (List.map (PG.GInt o IntInf.fromInt) cA)),
        PG.GVec (Vector.fromList (List.map (PG.GInt o IntInf.fromInt) cB)),
        PG.GInt (IntInf.fromInt degree),
        PG.GInt (IntInf.fromInt weight)
      ], HHgm h)
    end

  fun unwrapHgm (oper : string) (g : PG.gen) : Hgm.t =
    case unwrapOpt g of
        SOME (HHgm h) => h
      | _ =>
          let
            val v = asVec oper g
          in
            if Vector.length v = 2 then
              Hgm.init (List.map (asSmallInt oper) (asVecList oper (Vector.sub (v, 0))),
                        List.map (asSmallInt oper) (asVecList oper (Vector.sub (v, 1))))
            else argErr (oper, "expected hypergeometric motive from hgminit")
          end

  fun hgminit (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (cA, cB) =
        case xs of
            [gab] =>
              let val v = asVec "hgminit" gab
              in
                if Vector.length v = 2 then
                  (List.map (asSmallInt "hgminit") (asVecList "hgminit" (Vector.sub (v, 0))),
                   List.map (asSmallInt "hgminit") (asVecList "hgminit" (Vector.sub (v, 1))))
                else argErr ("hgminit", "expected [A, B]")
              end
          | [ga, gb] =>
              (List.map (asSmallInt "hgminit") (asVecList "hgminit" ga),
               List.map (asSmallInt "hgminit") (asVecList "hgminit" gb))
          | _ => argErr ("hgminit", "expected ([A, B]) or (A, B)")
    in
      wrapHgm (Hgm.init (cA, cB))
    end

  fun hgmalpha (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val h = unwrapHgm "hgmalpha" (expect1 "hgmalpha" xs)
      val (a, b) = Hgm.alpha h
    in
      PG.GVec (Vector.fromList [PG.GVec (Vector.map ratToGen a), PG.GVec (Vector.map ratToGen b)])
    end

  fun hgmgamma (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val h = unwrapHgm "hgmgamma" (expect1 "hgmgamma" xs)
      val gs = Hgm.gamma h
    in
      PG.GVec (Vector.fromList (List.map (fn (v, e) =>
        PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt v), PG.GInt (IntInf.fromInt e)])) gs))
    end

  fun hgmcyclo (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val h = unwrapHgm "hgmcyclo" (expect1 "hgmcyclo" xs)
      val (a, b) = Hgm.cyclo h
    in
      PG.GVec (Vector.fromList [
        PG.GVec (Vector.fromList (List.map (PG.GInt o IntInf.fromInt) a)),
        PG.GVec (Vector.fromList (List.map (PG.GInt o IntInf.fromInt) b))
      ])
    end

  fun hgmparams (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val h = unwrapHgm "hgmparams" (expect1 "hgmparams" xs)
      val {degree, weight, hodge, mConst} = Hgm.params h
    in
      PG.GVec (Vector.fromList [
        PG.GInt (IntInf.fromInt degree),
        PG.GInt (IntInf.fromInt weight),
        PG.GVec (Vector.map (PG.GInt o IntInf.fromInt) hodge),
        ratToGen mConst
      ])
    end

  fun hgmissymmetrical (_ : PG.ctx) (xs : args) : PG.gen =
    boolToGen (Hgm.isSymmetrical (unwrapHgm "hgmissymmetrical" (expect1 "hgmissymmetrical" xs)))

  fun hgmtwist (_ : PG.ctx) (xs : args) : PG.gen =
    let val (gh, gd) = expect2 "hgmtwist" xs
    in wrapHgm (Hgm.twist (unwrapHgm "hgmtwist" gh, asInt "hgmtwist" gd)) end

  fun hgmbydegree (_ : PG.ctx) (xs : args) : PG.gen =
    let
      fun checkDeg (deg : int) : unit =
        if deg < 0 then argErr ("hgmbydegree", "degree must be >= 0")
        else if deg > 32 then
          MathError.raiseError (MathError.Budget, "Pari.hgmbydegree", "degree exceeds enumeration budget (32)")
        else ()
    in
      case xs of
          [gd] =>
            let
              val deg = asSmallInt "hgmbydegree" gd
              val () = checkDeg deg
            in
              if deg = 0 then PG.GVec (Vector.fromList [])
              else
                PG.GVec (Vector.tabulate (deg, fn w =>
                  PG.GVec (Vector.fromList (List.map wrapHgm (Hgm.byDegree (deg, SOME w))))))
            end
        | [gd, gw] =>
            let
              val deg = asSmallInt "hgmbydegree" gd
              val () = checkDeg deg
              val hs = Hgm.byDegree (deg, SOME (asSmallInt "hgmbydegree" gw))
            in
              PG.GVec (Vector.fromList (List.map wrapHgm hs))
            end
        | _ => argErr ("hgmbydegree", "expected (deg, [w])")
    end

  fun hgmcoef (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gh, gt, gp) = expect3 "hgmcoef" xs
      val h = unwrapHgm "hgmcoef" gh
    in
      PG.GInt (Hgm.coef (h, asRat "hgmcoef" gt, asInt "hgmcoef" gp))
    end

  fun hgmcoefs (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gh, gt, gn) = expect3 "hgmcoefs" xs
      val h = unwrapHgm "hgmcoefs" gh
    in
      PG.GVec (Vector.map PG.GInt (Hgm.coefs (h, asRat "hgmcoefs" gt, asSmallInt "hgmcoefs" gn)))
    end

  fun hgmeulerfactor (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gh, gt, gp) = expect3 "hgmeulerfactor" xs
      val h = unwrapHgm "hgmeulerfactor" gh
    in
      intPolyToGen ("x", Hgm.eulerFactor (h, asRat "hgmeulerfactor" gt, asInt "hgmeulerfactor" gp))
    end

  (* ---- L functions (29 total: 12 new + 17 extended over PariPart1) ---- *)

  fun wrapLFun (l : LFun.t) : PG.gen =
    let
      val p = LFun.params l
      val gsh = PG.GVec (Vector.fromList (List.map cballToGen (#gammaShifts p)))
      val condGen =
        case RealBall.roundInt (#conductor p) of
            SOME n => PG.GInt n
          | NONE => PG.GReal (#conductor p)
      val rootGen =
        case #rootNumber p of
            SOME z => cballToGen z
          | NONE => PG.GInt zeroI
    in
      wrapVec ([PG.GInt zeroI, condGen, gsh, PG.GInt (IntInf.fromInt (#weight p)), rootGen], HLFun l)
    end

  fun lowerLSpec (c : PG.ctx) (oper : string) (g : PG.gen) : LSeries.spec =
    case g of
        PG.GLData l => LSeries.specOf l
      | PG.GInt d =>
          if d = zeroI then argErr (oper, "Dirichlet character discriminant cannot be 0")
          else
            let
              val disc = QuadField.disc (Rational.fromIntInf d)
            in
              if disc = oneI then LFun.toSpec (LFun.riemannZeta ())
              else
                let
                  val absD = IntInf.abs disc
                  val isOdd = if disc < zeroI then 1 else 0
                  fun dirAn _ n =
                    Vector.tabulate (n, fn i =>
                      ComplexBall.fromInt (ArithFn.kronecker (disc, IntInf.fromInt (i + 1))))
                in
                  {an = dirAn,
                   dualAn = NONE,
                   gammaShifts = [ComplexBall.fromInt isOdd],
                   weight = 1,
                   conductor = RealBall.fromIntInf absD,
                   rootNumber = SOME ComplexBall.one,
                   poles = []}
                end
            end
      | PG.GVec v =>
          if Vector.length v = 2 then
            (case Vector.sub (v, 0) of
                 PG.GZnStar grp =>
                   let
                     val gchi = Vector.sub (v, 1)
                     val chi =
                       case gchi of
                           PG.GInt m => ZnStar.conreyChar (grp, m)
                         | _ => ZnStar.charFromVec (grp, List.rev (List.map (asInt oper) (asVecList oper gchi)))
                     val (g0, chi0) = ZnStar.charToPrimitive (grp, chi)
                     val cond = ZnStar.modulus g0
                     val oddBit = if ZnStar.charIsOdd (g0, chi0) then 1 else 0
                     fun chiAn pr n =
                       Vector.tabulate (n, fn i => ZnStar.charEval pr (g0, chi0, IntInf.fromInt (i + 1)))
                   in
                     {an = chiAn,
                      dualAn = NONE,
                      gammaShifts = [ComplexBall.fromInt oddBit],
                      weight = 1,
                      conductor = RealBall.fromIntInf cond,
                      rootNumber = NONE,
                      poles = []}
                   end
               | _ => argErr (oper, "expected L-function"))
          else if Vector.length v >= 4 then
            let
              val anClosure = asClosure oper (Vector.sub (v, 0))
              val (vOff, dualOpt) =
                if Vector.length v >= 6 then
                  let
                    val dGen = Vector.sub (v, 1)
                    val dOpt =
                      case dGen of
                          PG.GInt k =>
                            if k = zeroI orelse k = oneI then NONE
                            else argErr (oper, "expected 0, 1, or dual closure in L-function vector")
                        | PG.GClosure df =>
                            SOME (fn pr => fn n =>
                              let val c2 = PG.withBitPrec (c, pr)
                                  val res = df (c2, [PG.GInt (IntInf.fromInt n)])
                              in Vector.map (fn x => PG.toComplexBall (c2, x)) (asVec oper res) end)
                        | _ => argErr (oper, "expected 0, 1, or dual closure in L-function vector")
                  in
                    (1, dOpt)
                  end
                else (0, NONE)
              val vIdx = 1 + vOff
              val gammaVec = List.map (fn x => PG.toComplexBall (c, x)) (asVecList oper (Vector.sub (v, vIdx)))
              val wt = asSmallInt oper (Vector.sub (v, vIdx + 1))
              val cond = PG.toRealBall (c, Vector.sub (v, vIdx + 2))
              val epsOpt =
                if Vector.length v > vIdx + 3 andalso not (isZeroGen (Vector.sub (v, vIdx + 3))) then
                  SOME (PG.toComplexBall (c, Vector.sub (v, vIdx + 3)))
                else NONE
              val poles : LSeries.polar_part list =
                if vOff = 1 andalso Vector.length v >= 7 then
                  let val gPoles = Vector.sub (v, 6)
                  in
                    if isEmptyOrZeroOpt gPoles then []
                    else
                      case gPoles of
                          PG.GVec pv =>
                            Vector.foldr (fn (entry, acc) =>
                              let val ev = asVec oper entry
                              in
                                if Vector.length ev = 2 then
                                  let
                                    val pole = PG.toComplexBall (c, Vector.sub (ev, 0))
                                    val rGen = Vector.sub (ev, 1)
                                    val pp =
                                      if isVecLike rGen then
                                        List.map (fn x => PG.toComplexBall (c, x)) (asVecList oper rGen)
                                      else [PG.toComplexBall (c, rGen)]
                                  in
                                    {pole = pole, principalPart = pp} :: acc
                                  end
                                else argErr (oper, "expected [pole, residue] entry in poles vector")
                              end) [] pv
                        | _ => [{pole = ComplexBall.fromInt wt, principalPart = [PG.toComplexBall (c, gPoles)]}]
                  end
                else []
              fun anFn pr n =
                let
                  val c2 = PG.withBitPrec (c, pr)
                  val res = anClosure (c2, [PG.GInt (IntInf.fromInt n)])
                in
                  Vector.map (fn x => PG.toComplexBall (c2, x)) (asVec oper res)
                end
            in
              {an = anFn,
               dualAn = dualOpt,
               gammaShifts = gammaVec,
               weight = wt,
               conductor = cond,
               rootNumber = epsOpt,
               poles = poles}
            end
          else argErr (oper, "expected L-function")
      | _ => argErr (oper, "expected L-function")

  fun genToLFun (c : PG.ctx) (oper : string) (g : PG.gen) : LFun.t =
    case unwrapOpt g of
        SOME (HLFun l) => l
      | SOME (HEllQ e) => LFun.fromEll e
      | SOME (HNf k) => LFun.fromNf k
      | SOME (HBnf b) => LFun.fromNf (Bnf.nf b)
      | SOME (HModForm f) =>
          let val (p, _) = ModForm.params f
          in LFun.fromMf (ModForm.spaceOf (p, ModForm.NewCuspidal), f) end
      | _ =>
          (case g of
               PG.GLData ld => LFun.create (LSeries.specOf ld)
             | PG.GInt d =>
                 if d = oneI then LFun.riemannZeta ()
                 else LFun.create (lowerLSpec c oper g)
             | PG.GVec v =>
                 if Vector.length v = 2 then
                   (case (unwrapOpt (Vector.sub (v, 0)), unwrapOpt (Vector.sub (v, 1))) of
                        (SOME (HModFormSpace (sp, _, _)), SOME (HModForm f)) => LFun.fromMf (sp, f)
                      | (SOME (HBnr (r, _)), _) =>
                          let val chi = List.map (asInt oper) (asVecList oper (Vector.sub (v, 1)))
                          in LFun.fromHecke (r, chi) end
                      | (SOME (HGChar (gc, _, _)), SOME (HGCharChi (_, chi))) => LFun.fromGChar (gc, chi)
                      | _ => LFun.create (lowerLSpec c oper g))
                 else LFun.create (lowerLSpec c oper g)
             | _ => argErr (oper, "expected L-function"))

  fun lfunDefaultBox (prec : int) (weight : int) : LSeries.domain_box = {
    center = RealBall.fromRational prec (Rational.make (IntInf.fromInt weight, twoI)),
    halfWidth = RealBall.one,
    tMax = RealBall.fromInt 20,
    derivOrder = 0
  }

  fun lfunParseBox (c : PG.ctx) (oper : string) (weight : int) (g : PG.gen) (dOrd : int) : LSeries.domain_box =
    let val p = #bitPrec c
    in
      case g of
          PG.GVec v =>
            if Vector.length v = 3 then
              {center = PG.toRealBall (c, Vector.sub (v, 0)),
               halfWidth = PG.toRealBall (c, Vector.sub (v, 1)),
               tMax = PG.toRealBall (c, Vector.sub (v, 2)),
               derivOrder = dOrd}
            else if Vector.length v = 2 then
              {center = PG.toRealBall (c, Vector.sub (v, 0)),
               halfWidth = RealBall.zero,
               tMax = PG.toRealBall (c, Vector.sub (v, 1)),
               derivOrder = dOrd}
            else if Vector.length v = 1 then
              {center = RealBall.fromRational p (Rational.make (IntInf.fromInt weight, twoI)),
               halfWidth = RealBall.zero,
               tMax = PG.toRealBall (c, Vector.sub (v, 0)),
               derivOrder = dOrd}
            else argErr (oper, "expected [center, halfWidth, tMax], [center, tMax], or [tMax]")
        | _ =>
            {center = RealBall.fromRational p (Rational.make (IntInf.fromInt weight, twoI)),
             halfWidth = RealBall.zero,
             tMax = PG.toRealBall (c, g),
             derivOrder = dOrd}
    end

  fun lfunToLDataForPoint (c : PG.ctx) (oper : string) (g : PG.gen) (s : ComplexBall.t) (dOrd : int) : PG.gen =
    case g of
        PG.GLData _ => g
      | _ =>
          let
            val spec = LFun.toSpec (genToLFun c oper g)
            val p = #bitPrec c
            val tNeed = RealBall.add p (RealBall.abs (ComplexBall.im s), RealBall.fromInt 2)
            val box : LSeries.domain_box = {
              center = ComplexBall.re s,
              halfWidth = RealBall.one,
              tMax = tNeed,
              derivOrder = dOrd
            }
          in
            PG.GLData (LSeries.init p (spec, box))
          end

  fun lfunToLDataGen (c : PG.ctx) (oper : string) (g : PG.gen) : PG.gen =
    case g of
        PG.GLData _ => g
      | _ =>
          let
            val spec = LFun.toSpec (genToLFun c oper g)
            val box = lfunDefaultBox (#bitPrec c) (#weight spec)
          in
            PG.GLData (LSeries.init (#bitPrec c) (spec, box))
          end

  fun lfunhgm (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val (gh, gt) = expect2 "lfunhgm" xs
      val h = unwrapHgm "lfunhgm" gh
    in
      wrapLFun (Hgm.toLFun (h, asRat "lfunhgm" gt))
    end

  fun lfunmf (_ : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [g] =>
          (case unwrapOpt g of
               SOME (HModFormSpace (sp, _, _)) =>
                 PG.GVec (Vector.fromList (List.map (fn f => wrapLFun (LFun.fromMf (sp, f))) (ModForm.eigenBasis sp)))
             | SOME (HModForm f) =>
                 let val (p, _) = ModForm.params f
                 in wrapLFun (LFun.fromMf (ModForm.spaceOf (p, ModForm.NewCuspidal), f)) end
             | _ => argErr ("lfunmf", "expected modular form space or modular form"))
      | [gs, gf] =>
          wrapLFun (LFun.fromMf (unwrapMfSpace "lfunmf" gs, unwrapMfForm "lfunmf" gf))
      | _ => argErr ("lfunmf", "expected ([mf], [F])")

  fun lfunetaquo (_ : PG.ctx) (xs : args) : PG.gen =
    let
      val m = genToIntMat "lfunetaquo" (expect1 "lfunetaquo" xs)
      val nr = IntMat.rows m
      val nc = IntMat.cols m
      val pairs =
        if nc = 2 then
          List.tabulate (nr, fn i =>
            (intInfToSmall "lfunetaquo" (IntMat.sub (m, i, 0)),
             intInfToSmall "lfunetaquo" (IntMat.sub (m, i, 1))))
        else if nr = 2 then
          List.tabulate (nc, fn j =>
            (intInfToSmall "lfunetaquo" (IntMat.sub (m, 0, j)),
             intInfToSmall "lfunetaquo" (IntMat.sub (m, 1, j))))
        else argErr ("lfunetaquo", "expected 2-col or 2-row eta-quotient matrix")
    in
      wrapLFun (LFun.fromEtaQuo pairs)
    end

  fun lfungenus2 (_ : PG.ctx) (xs : args) : PG.gen =
    wrapLFun (LFun.fromGenus2 (genToHyperellQ "lfungenus2" (expect1 "lfungenus2" xs)))

  fun lfunqf (_ : PG.ctx) (xs : args) : PG.gen =
    wrapLFun (LFun.fromQf (genToIntMat "lfunqf" (expect1 "lfunqf" xs)))

  fun lfunartin (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gk, ggal, grho, ord) =
        case xs of
            [k, gal, rho] => (k, gal, rho, 1)
          | [k, gal, rho, gn] => (k, gal, rho, asSmallInt "lfunartin" gn)
          | _ => argErr ("lfunartin", "expected (nf, gal, rho, [n])")
      val () = if ord < 1 then argErr ("lfunartin", "cyclotomic order n must be >= 1") else ()
      val k = unwrapNf "lfunartin" gk
      val (gal, _) = unwrapGalois "lfunartin" ggal
      val elems = asVecList "lfunartin" grho
      val prec = #bitPrec c
      val zeta =
        if ord <= 1 then ComplexBall.one
        else
          let val ang = RealBall.divide prec (RealBall.fromInt 2, RealBall.fromInt ord)
          in ComplexElem.expPiI prec (ComplexBall.fromRealBall ang) end
      fun evalCharGen (g : PG.gen) : ComplexBall.t =
        case g of
            PG.GPol (_, cs) =>
              let
                val n = Vector.length cs
                fun horner i acc =
                  if i < 0 then acc
                  else
                    let val ci = PG.toComplexBall (c, Vector.sub (cs, i))
                    in horner (i - 1) (ComplexBall.add prec (ComplexBall.mul prec (acc, zeta), ci)) end
              in
                horner (n - 1) ComplexBall.zero
              end
          | _ => PG.toComplexBall (c, g)
      fun evalComplexMat (g : PG.gen) : BallLinAlg.complex_mat =
        case g of
            PG.GMat rows =>
              let
                val (nr, nc) = checkRectMat "lfunartin" rows
                val () = MathBudget.checkMatrixDim (#budget c, "Pari.lfunartin", nr, nc)
              in
                BallLinAlg.complexFromRows (Vector.map (Vector.map evalCharGen) rows)
              end
          | _ => argErr ("lfunartin", "expected matrix in representation")
      val mats =
        case elems of
            PG.GMat _ :: _ => List.map evalComplexMat elems
          | _ =>
              let
                val ct = Galois.charTable prec gal
                val classes = #conjClasses ct
                val nClasses = List.length classes
                val _ =
                  if List.length elems = nClasses then ()
                  else argErr ("lfunartin", "character vector length must match number of conjugacy classes")
                val classVals = Vector.fromList (List.map evalCharGen elems)
                fun isIdPerm (p : Perm.t) : bool =
                  let
                    val imgs = Perm.toImages p
                    val m = Vector.length imgs
                    fun ok i = i >= m orelse (Vector.sub (imgs, i) = i + 1 andalso ok (i + 1))
                  in
                    ok 0
                  end
                fun classOf (g : Perm.t) : int =
                  let
                    fun go _ [] = 0
                      | go i (cls :: rest) =
                          if List.exists (fn x => x = g) cls then i else go (i + 1) rest
                  in
                    go 0 classes
                  end
                val idIdx =
                  let
                    fun go _ [] = 0
                      | go i (cls :: rest) =
                          if List.exists isIdPerm cls then i else go (i + 1) rest
                  in
                    go 0 classes
                  end
                val dim =
                  case RealBall.roundInt (ComplexBall.re (Vector.sub (classVals, idIdx))) of
                      SOME d =>
                        let val di = intInfToSmall "lfunartin" d
                        in
                          if di < 1 then argErr ("lfunartin", "character dimension at identity must be >= 1")
                          else (MathBudget.checkMatrixDim (#budget c, "Pari.lfunartin", di, di); di)
                        end
                    | NONE => argErr ("lfunartin", "character dimension at identity must be a positive integer")
                fun diagMat (tr : ComplexBall.t) : BallLinAlg.complex_mat =
                  BallLinAlg.complexFromLists (List.tabulate (dim, fn i =>
                    List.tabulate (dim, fn j => if i = 0 andalso j = 0 then tr else ComplexBall.zero)))
              in
                List.map (fn g => diagMat (Vector.sub (classVals, classOf g))) (Galois.group gal)
              end
    in
      wrapLFun (LFun.fromArtin (k, gal, mats, ord))
    end

  fun lfunan (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gl, gn) = expect2 "lfunan" xs
      val l = genToLFun c "lfunan" gl
    in
      PG.GVec (Vector.map cballToGen (LFun.an (#bitPrec c) (l, asSmallInt "lfunan" gn)))
    end

  fun lfunparams (c : PG.ctx) (xs : args) : PG.gen =
    let
      val l = genToLFun c "lfunparams" (expect1 "lfunparams" xs)
      val {conductor, weight, gammaShifts, rootNumber} = LFun.params l
      val rnGen = case rootNumber of SOME r => cballToGen r | NONE => PG.GInt zeroI
    in
      PG.GVec (Vector.fromList [
        PG.GReal conductor,
        PG.GInt (IntInf.fromInt weight),
        PG.GVec (Vector.fromList (List.map cballToGen gammaShifts)),
        rnGen
      ])
    end

  fun lfunconductor (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gl, setOpt) =
        case xs of
            [l] => (l, NONE)
          | [l, gs] =>
              if isEmptyOrZeroOpt gs then (l, NONE)
              else
                (case gs of
                     PG.GInt b => (l, SOME (oneI, b))
                   | PG.GVec v =>
                       if Vector.length v = 2 then
                         (l, SOME (asInt "lfunconductor" (Vector.sub (v, 0)),
                                   asInt "lfunconductor" (Vector.sub (v, 1))))
                       else argErr ("lfunconductor", "expected bound B or interval [a, b]")
                   | _ => argErr ("lfunconductor", "expected bound B or interval [a, b]"))
          | _ => argErr ("lfunconductor", "expected (L, [set])")
      val l = genToLFun c "lfunconductor" gl
    in
      case LFun.conductor (#bitPrec c) (l, setOpt) of
          SOME n => PG.GInt n
        | NONE => PG.GVec (Vector.fromList [])
    end

  fun lfunlarge (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gl, gs) = expect2 "lfunlarge" xs
      val l = genToLFun c "lfunlarge" gl
      val {value, ...} = LFun.large (#bitPrec c) (l, PG.toComplexBall (c, gs))
    in
      cballToGen value
    end

  fun lfunmfspec (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gl, gs) =
        case xs of
            [l, s] => (l, s)
          | [l, s, _] => (l, s)
          | _ => argErr ("lfunmfspec", "expected (L, model, [bitprec])")
      val l = genToLFun c "lfunmfspec" gl
      val sp = unwrapMfSpace "lfunmfspec" gs
      val (ev, od) = LFun.mfSpec (#bitPrec c) (l, sp)
    in
      PG.GVec (Vector.fromList [PG.GVec (Vector.map cballToGen ev), PG.GVec (Vector.map cballToGen od)])
    end

  fun mffromlfun (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gl, sp) =
        case xs of
            [l] =>
              let
                val lfun = genToLFun c "mffromlfun" l
                val {conductor, weight, ...} = LFun.params lfun
                val nv =
                  case RealBall.roundInt conductor of
                      SOME v => v
                    | NONE => BigFloat.roundInt (RealBall.mid conductor)
                val n = intInfToSmall "mffromlfun" nv
                val () = if n < 1 then argErr ("mffromlfun", "L-function conductor must be >= 1") else ()
                val p = {level = n, weight = Rational.fromInt weight, nebentypus = trivNebentypus n}
              in
                (lfun, ModForm.init (p, ModForm.NewCuspidal))
              end
          | [l, gs] => (genToLFun c "mffromlfun" l, unwrapMfSpace "mffromlfun" gs)
          | _ => argErr ("mffromlfun", "expected (L, [NK])")
    in
      case LFun.mfFromLfun (gl, sp) of
          SOME f => wrapMfForm f
        | NONE => PG.GInt zeroI
    end

  fun lfunsympow (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gl, gm) = expect2 "lfunsympow" xs
    in
      wrapLFun (LFun.symPow (genToLFun c "lfunsympow" gl, asSmallInt "lfunsympow" gm))
    end

  fun lfuntwist (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gl, gchi) = expect2 "lfuntwist" xs
      val l = genToLFun c "lfuntwist" gl
      val (grp, chi) = parseDirichletChar "lfuntwist" gchi
    in
      wrapLFun (LFun.twist (l, grp, chi))
    end

  fun lfuneuler (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gl, gp) = expect2 "lfuneuler" xs
      val p = asInt "lfuneuler" gp
      val () =
        if not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, "Pari.lfuneuler", "p must be prime")
        else ()
      val prec = #bitPrec c
    in
      case unwrapOpt gl of
          SOME (HEllQ e) =>
            let
              val ap = Ell.ap (e, p)
              val {conductor, ...} = Ell.globalRed e
              val bad = IntInf.rem (conductor, p) = zeroI
              val coeffs =
                if bad then [oneI, IntInf.~ ap]
                else [oneI, IntInf.~ ap, p]
            in
              intPolyToGen ("x", IntPoly.fromCoeffs (Vector.fromList coeffs))
            end
        | _ =>
            let
              val l = genToLFun c "lfuneuler" gl
              val spec = LFun.toSpec l
              val d = Int.max (1, List.length (#gammaShifts spec))
              val maxCap = IntInf.fromInt 65536
              fun powInfCapped (b : IntInf.int, k : int, acc : IntInf.int) : IntInf.int =
                if k <= 0 then acc
                else
                  let val next = acc * b in
                    if IntInf.> (next, maxCap) then
                      MathError.raiseError (MathError.Budget, "Pari.lfuneuler",
                        "p^degree exceeds Euler factor coefficient budget (65536)")
                    else powInfCapped (b, k - 1, next)
                  end
              val maxNInf = powInfCapped (p, d, oneI)
              val maxN = intInfToSmall "lfuneuler" maxNInf
              val pInt = intInfToSmall "lfuneuler" p
              fun powInt (b, k, acc) = if k <= 0 then acc else powInt (b, k - 1, acc * b)
              val anVec = (#an spec) prec maxN
              val () =
                if Vector.length anVec < maxN then
                  argErr ("lfuneuler", "L-function returned too few Dirichlet coefficients")
                else ()
              (* 1 / L_p(T) = 1 + sum_{k=1}^d a_{p^k} T^k mod T^{d+1} *)
              val sCoeffs = Vector.tabulate (d + 1, fn k =>
                if k = 0 then ComplexBall.one
                else
                  let val idx = powInt (pInt, k, 1) - 1
                  in Vector.sub (anVec, idx) end)
              val fctx = cFieldCtx prec
              val serInv = PowerSeries.inv fctx (PowerSeries.fromCoeffs (#ring fctx) {valuation = 0, coeffs = sCoeffs})
              val lpPoly = PowerSeries.truncate (#ring fctx) serInv
            in
              PG.GPol ("x", Vector.map cballToGen lpPoly)
            end
    end

  fun lfuncreate (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [g] => wrapLFun (genToLFun c "lfuncreate" g)
      | [g, _] => wrapLFun (genToLFun c "lfuncreate" g)
      | _ => argErr ("lfuncreate", "expected (L, [flag])")

  fun lfuninit (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gl, gdom, dOrd) =
        case xs of
            [l, dom] => (l, dom, 0)
          | [l, dom, gd] => (l, dom, asSmallInt "lfuninit" gd)
          | _ => argErr ("lfuninit", "expected (L, dom, [der])")
      val spec = LFun.toSpec (genToLFun c "lfuninit" gl)
      val box = lfunParseBox c "lfuninit" (#weight spec) gdom dOrd
    in
      PG.GLData (LSeries.init (#bitPrec c) (spec, box))
    end

  fun lfuncost (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gl, gdom, dOrd) =
        case xs of
            [l] => (l, PG.GInt zeroI, 0)
          | [l, dom] => (l, dom, 0)
          | [l, dom, gd] => (l, dom, asSmallInt "lfuncost" gd)
          | _ => argErr ("lfuncost", "expected (L, [dom], [der])")
      val spec = LFun.toSpec (genToLFun c "lfuncost" gl)
      val box =
        case gdom of
            PG.GInt _ => lfunDefaultBox (#bitPrec c) (#weight spec)
          | _ => lfunParseBox c "lfuncost" (#weight spec) gdom dOrd
      val {terms, workBits} = LSeries.cost (#bitPrec c) (spec, box)
    in
      PG.GVec (Vector.fromList [PG.GInt (IntInf.fromInt terms), PG.GInt (IntInf.fromInt workBits)])
    end

  fun lfun (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [gl, gs] =>
          PP.lfun c [lfunToLDataForPoint c "lfun" gl (PG.toComplexBall (c, gs)) 0, gs]
      | [gl, gs, gd] =>
          PP.lfun c [lfunToLDataForPoint c "lfun" gl (PG.toComplexBall (c, gs)) (asSmallInt "lfun" gd), gs, gd]
      | _ => PP.lfun c xs

  fun lfunlambda (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [gl, gs] =>
          PP.lfunlambda c [lfunToLDataForPoint c "lfunlambda" gl (PG.toComplexBall (c, gs)) 0, gs]
      | [gl, gs, gd] =>
          PP.lfunlambda c [lfunToLDataForPoint c "lfunlambda" gl (PG.toComplexBall (c, gs)) (asSmallInt "lfunlambda" gd), gs, gd]
      | _ => PP.lfunlambda c xs

  fun lfunhardy (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [gl, gt] =>
          let val t = PG.toRealBall (c, gt)
          in PP.lfunhardy c [lfunToLDataForPoint c "lfunhardy" gl (ComplexBall.rect (RealBall.zero, t)) 0, gt] end
      | _ => PP.lfunhardy c xs

  fun lfunorderzero (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        gl :: rest => PP.lfunorderzero c (lfunToLDataGen c "lfunorderzero" gl :: rest)
      | [] => PP.lfunorderzero c xs

  fun lfunzeros (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        gl :: gh :: rest =>
          let
            val ld =
              case gl of
                  PG.GLData _ => gl
                | _ =>
                    let
                      val spec = LFun.toSpec (genToLFun c "lfunzeros" gl)
                      val tMax =
                        case gh of
                            PG.GVec v =>
                              if Vector.length v = 2 then
                                RealBall.max (#bitPrec c)
                                  (RealBall.abs (PG.toRealBall (c, Vector.sub (v, 0))),
                                   RealBall.abs (PG.toRealBall (c, Vector.sub (v, 1))))
                              else argErr ("lfunzeros", "expected height h or interval [a, b]")
                          | _ => PG.toRealBall (c, gh)
                      val box : LSeries.domain_box = {
                        center = RealBall.fromRational (#bitPrec c) (Rational.make (IntInf.fromInt (#weight spec), twoI)),
                        halfWidth = RealBall.one,
                        tMax = RealBall.add (#bitPrec c) (RealBall.abs tMax, RealBall.one),
                        derivOrder = 0
                      }
                    in
                      PG.GLData (LSeries.init (#bitPrec c) (spec, box))
                    end
          in
            PP.lfunzeros c (ld :: gh :: rest)
          end
      | _ => PP.lfunzeros c xs

  fun lfuncheckfeq (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        gl :: rest => PP.lfuncheckfeq c (lfunToLDataGen c "lfuncheckfeq" gl :: rest)
      | [] => PP.lfuncheckfeq c xs

  fun lfunrootres (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        gl :: rest => PP.lfunrootres c (lfunToLDataGen c "lfunrootres" gl :: rest)
      | [] => PP.lfunrootres c xs

  fun lfunthetacost (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gl, tMin, dOrd) =
        case xs of
            [l] => (l, RealBall.one, 0)
          | [l, gt] => (l, PG.toRealBall (c, gt), 0)
          | [l, gt, gd] => (l, PG.toRealBall (c, gt), asSmallInt "lfunthetacost" gd)
          | _ => argErr ("lfunthetacost", "expected (L, [t0], [m])")
      val spec = LFun.toSpec (genToLFun c "lfunthetacost" gl)
    in
      PG.GInt (IntInf.fromInt (LSeries.thetaCost (#bitPrec c) (spec, tMin, dOrd)))
    end

  fun lfunthetainit (c : PG.ctx) (xs : args) : PG.gen =
    let
      val (gl, tMin, dOrd) =
        case xs of
            [l] => (l, RealBall.one, 0)
          | [l, gt] => (l, PG.toRealBall (c, gt), 0)
          | [l, gt, gd] => (l, PG.toRealBall (c, gt), asSmallInt "lfunthetainit" gd)
          | _ => argErr ("lfunthetainit", "expected (L, [t0], [m])")
      val spec = LFun.toSpec (genToLFun c "lfunthetainit" gl)
    in
      PG.GLTheta (LSeries.thetaInit (#bitPrec c) (spec, tMin, dOrd))
    end

  fun lfuntheta (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        PG.GLTheta _ :: _ => PP.lfuntheta c xs
      | gl :: gt :: rest =>
          let
            val dOrd = case rest of [gd] => asSmallInt "lfuntheta" gd | _ => 0
            val spec = LFun.toSpec (genToLFun c "lfuntheta" gl)
            val th = LSeries.thetaInit (#bitPrec c) (spec, RealBall.one, dOrd)
          in
            PP.lfuntheta c (PG.GLTheta th :: gt :: rest)
          end
      | _ => PP.lfuntheta c xs

  fun lfunmul (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [a, b] => wrapLFun (LFun.mul (genToLFun c "lfunmul" a, genToLFun c "lfunmul" b))
      | [a, b, _] => wrapLFun (LFun.mul (genToLFun c "lfunmul" a, genToLFun c "lfunmul" b))
      | _ => PP.lfunmul c xs

  fun lfundiv (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [a, b] => wrapLFun (LFun.divL (genToLFun c "lfundiv" a, genToLFun c "lfundiv" b))
      | [a, b, _] => wrapLFun (LFun.divL (genToLFun c "lfundiv" a, genToLFun c "lfundiv" b))
      | _ => PP.lfundiv c xs

  fun lfundual (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [a] => wrapLFun (LFun.dual (genToLFun c "lfundual" a))
      | [a, _] => wrapLFun (LFun.dual (genToLFun c "lfundual" a))
      | _ => PP.lfundual c xs

  fun lfunshift (c : PG.ctx) (xs : args) : PG.gen =
    case xs of
        [a, d] => wrapLFun (LFun.shift (genToLFun c "lfunshift" a, asRat "lfunshift" d))
      | [a, d, _] => wrapLFun (LFun.shift (genToLFun c "lfunshift" a, asRat "lfunshift" d))
      | _ => PP.lfunshift c xs

  (* ---- Direct delegations of the remaining 493 lower-domain PariPart1 functions ---- *)

  val bernfrac = PP.bernfrac
  val bernpol = PP.bernpol
  val bernreal = PP.bernreal
  val bernvec = PP.bernvec
  val binomial = PP.binomial
  val eulerfrac = PP.eulerfrac
  val eulerianpol = PP.eulerianpol
  val eulerpol = PP.eulerpol
  val eulerreal = PP.eulerreal
  val eulervec = PP.eulervec
  val fibonacci = PP.fibonacci
  val hammingweight = PP.hammingweight
  val harmonic = PP.harmonic
  val numbpart = PP.numbpart
  val numtoperm = PP.numtoperm
  val partitions = PP.partitions
  val permcycles = PP.permcycles
  val permorder = PP.permorder
  val permsign = PP.permsign
  val permtonum = PP.permtonum
  val stirling = PP.stirling

  val Col = PP.Col
  val Colrev = PP.Colrev
  val List = PP.List
  val Map = PP.Map
  val Mat = PP.Mat
  val Mod = PP.Mod
  val Pol = PP.Pol
  val Polrev = PP.Polrev
  val Qfb = PP.Qfb
  val Ser = PP.Ser
  val Set = PP.Set
  val Str = PP.Str
  val Vec = PP.Vec
  val Vecrev = PP.Vecrev
  val Vecsmall = PP.Vecsmall
  val binary = PP.binary
  val bitand = PP.bitand
  val bitclear = PP.bitclear
  val bitflip = PP.bitflip
  val bitneg = PP.bitneg
  val bitnegimply = PP.bitnegimply
  val bitor = PP.bitor
  val bitprecision = PP.bitprecision
  val bitset = PP.bitset
  val bittest = PP.bittest
  val bitxor = PP.bitxor
  val ceil = PP.ceil
  val centerlift = PP.centerlift
  val characteristic = PP.characteristic
  val component = PP.component
  val conj = PP.conj
  val denominator = PP.denominator
  val digits = PP.digits
  val exponent = PP.exponent
  val floor = PP.floor
  val frac = PP.frac
  val fromdigits = PP.fromdigits
  val imag = PP.imag
  val length = PP.length
  val lift = PP.lift
  val liftall = PP.liftall
  val liftint = PP.liftint
  val liftpol = PP.liftpol
  val norm = PP.norm
  val numerator = PP.numerator
  val oo = PP.oo
  val padicprec = PP.padicprec
  val precision = PP.precision
  val random = PP.random
  val real = PP.real
  val round = PP.round
  val serchop = PP.serchop
  val serprec = PP.serprec
  val simplify = PP.simplify
  val sizebyte = PP.sizebyte
  val sizedigit = PP.sizedigit
  val truncate = PP.truncate
  val valuation = PP.valuation
  val varhigher = PP.varhigher
  val variable = PP.variable
  val variables = PP.variables
  val varlower = PP.varlower

  val algdep = PP.algdep
  val charpoly = PP.charpoly
  val concat = PP.concat
  val dirpowers = PP.dirpowers
  val forqfvec = PP.forqfvec
  val lindep = PP.lindep
  val matadjoint = PP.matadjoint
  val matcompanion = PP.matcompanion
  val matconcat = PP.matconcat
  val matdet = PP.matdet
  val matdetint = PP.matdetint
  val matdetmod = PP.matdetmod
  val matdiagonal = PP.matdiagonal
  val mateigen = PP.mateigen
  val matfrobenius = PP.matfrobenius
  val mathess = PP.mathess
  val mathilbert = PP.mathilbert
  val mathnf = PP.mathnf
  val mathnfmod = PP.mathnfmod
  val mathnfmodid = PP.mathnfmodid
  val mathouseholder = PP.mathouseholder
  val matid = PP.matid
  val matimage = PP.matimage
  val matimagecompl = PP.matimagecompl
  val matimagemod = PP.matimagemod
  val matindexrank = PP.matindexrank
  val matintersect = PP.matintersect
  val matinverseimage = PP.matinverseimage
  val matinvmod = PP.matinvmod
  val matisdiagonal = PP.matisdiagonal
  val matker = PP.matker
  val matkerint = PP.matkerint
  val matkermod = PP.matkermod
  val matmodhnf = PP.matmodhnf
  val matmuldiagonal = PP.matmuldiagonal
  val matmultodiagonal = PP.matmultodiagonal
  val matpascal = PP.matpascal
  val matpermanent = PP.matpermanent
  val matqr = PP.matqr
  val matrank = PP.matrank
  val matreduce = PP.matreduce
  val matrix = PP.matrix
  val matrixqz = PP.matrixqz
  val matsize = PP.matsize
  val matsnf = PP.matsnf
  val matsolve = PP.matsolve
  val matsolvemod = PP.matsolvemod
  val matsupplement = PP.matsupplement
  val mattranspose = PP.mattranspose
  val minpoly = PP.minpoly
  val norml2 = PP.norml2
  val normlp = PP.normlp
  val powers = PP.powers
  val qfauto = PP.qfauto
  val qfautoexport = PP.qfautoexport
  val qfbil = PP.qfbil
  val qfcholesky = PP.qfcholesky
  val qfcvp = PP.qfcvp
  val qfeval = PP.qfeval
  val qfgaussred = PP.qfgaussred
  val qfisom = PP.qfisom
  val qfisominit = PP.qfisominit
  val qfjacobi = PP.qfjacobi
  val qflll = PP.qflll
  val qflllgram = PP.qflllgram
  val qfminim = PP.qfminim
  val qfminimize = PP.qfminimize
  val qfnorm = PP.qfnorm
  val qforbits = PP.qforbits
  val qfparam = PP.qfparam
  val qfperfection = PP.qfperfection
  val qfrep = PP.qfrep
  val qfsign = PP.qfsign
  val qfsolve = PP.qfsolve
  val setbinop = PP.setbinop
  val setdelta = PP.setdelta
  val setintersect = PP.setintersect
  val setisset = PP.setisset
  val setminus = PP.setminus
  val setsearch = PP.setsearch
  val setunion = PP.setunion
  val snfrank = PP.snfrank
  val trace = PP.trace
  val vecextract = PP.vecextract
  val vecprod = PP.vecprod
  val vecsearch = PP.vecsearch
  val vecsort = PP.vecsort
  val vecsum = PP.vecsum
  val vector = PP.vector
  val vectorsmall = PP.vectorsmall
  val vectorv = PP.vectorv

  val newtonpoly = PP.newtonpoly
  val subgrouplist = PP.subgrouplist

  val addprimes = PP.addprimes
  val bigomega = PP.bigomega
  val core = PP.core
  val coredisc = PP.coredisc
  val dirdiv = PP.dirdiv
  val direuler = PP.direuler
  val dirmul = PP.dirmul
  val dirpowerssum = PP.dirpowerssum
  val divisors = PP.divisors
  val divisorslenstra = PP.divisorslenstra
  val eulerphi = PP.eulerphi
  val factor = PP.factor
  val factorback = PP.factorback
  val factorcantor = PP.factorcantor
  val factorff = PP.factorff
  val factorial = PP.factorial
  val factorint = PP.factorint
  val factormod = PP.factormod
  val factormodDDF = PP.factormodDDF
  val factormodSQF = PP.factormodSQF
  val factormodcyclo = PP.factormodcyclo
  val ffcompomap = PP.ffcompomap
  val ffembed = PP.ffembed
  val ffextend = PP.ffextend
  val fffrobenius = PP.fffrobenius
  val ffgen = PP.ffgen
  val ffinit = PP.ffinit
  val ffinvmap = PP.ffinvmap
  val fflog = PP.fflog
  val ffmap = PP.ffmap
  val ffmaprel = PP.ffmaprel
  val ffnbirred = PP.ffnbirred
  val fforder = PP.fforder
  val ffprimroot = PP.ffprimroot
  val hilbert = PP.hilbert
  val isfundamental = PP.isfundamental
  val ispolygonal = PP.ispolygonal
  val ispower = PP.ispower
  val ispowerful = PP.ispowerful
  val isprime = PP.isprime
  val isprimepower = PP.isprimepower
  val ispseudoprime = PP.ispseudoprime
  val ispseudoprimepower = PP.ispseudoprimepower
  val issquare = PP.issquare
  val issquarefree = PP.issquarefree
  val istotient = PP.istotient
  val logint = PP.logint
  val moebius = PP.moebius
  val nextprime = PP.nextprime
  val numdiv = PP.numdiv
  val omega = PP.omega
  val precprime = PP.precprime
  val prime = PP.prime
  val primecert = PP.primecert
  val primecertexport = PP.primecertexport
  val primecertisvalid = PP.primecertisvalid
  val primeisregular = PP.primeisregular
  val primepi = PP.primepi
  val primes = PP.primes
  val ramanujantau = PP.ramanujantau
  val randomprime = PP.randomprime
  val removeprimes = PP.removeprimes
  val sigma = PP.sigma
  val sqrtint = PP.sqrtint
  val sqrtnint = PP.sqrtnint
  val sumdedekind = PP.sumdedekind
  val sumdigits = PP.sumdigits

  val bestappr = PP.bestappr
  val bestapprPade = PP.bestapprPade
  val bezout = PP.bezout
  val chinese = PP.chinese
  val cmp = PP.cmp
  val content = PP.content
  val contfrac = PP.contfrac
  val contfracpnqn = PP.contfracpnqn
  val divrem = PP.divrem
  val gcd = PP.gcd
  val gcdext = PP.gcdext
  val halfgcd = PP.halfgcd
  val lcm = PP.lcm
  val lex = PP.lex
  val max = PP.max
  val min = PP.min
  val shift = PP.shift
  val shiftmul = PP.shiftmul
  val sign = PP.sign
  val vecmax = PP.vecmax
  val vecmin = PP.vecmin

  val O = PP.O
  val bezoutres = PP.bezoutres
  val deriv = PP.deriv
  val derivn = PP.derivn
  val diffop = PP.diffop
  val eval = PP.eval
  val factorpadic = PP.factorpadic
  val fft = PP.fft
  val fftinv = PP.fftinv
  val intformal = PP.intformal
  val padicappr = PP.padicappr
  val padicfields = PP.padicfields
  val polchebyshev = PP.polchebyshev
  val polclass = PP.polclass
  val polcoef = PP.polcoef
  val polcoeff = PP.polcoeff
  val polcyclo = PP.polcyclo
  val polcyclofactors = PP.polcyclofactors
  val poldegree = PP.poldegree
  val poldisc = PP.poldisc
  val poldiscfactors = PP.poldiscfactors
  val poldiscreduced = PP.poldiscreduced
  val polfromroots = PP.polfromroots
  val polgraeffe = PP.polgraeffe
  val polhensellift = PP.polhensellift
  val polhermite = PP.polhermite
  val polinterpolate = PP.polinterpolate
  val polisclass = PP.polisclass
  val poliscyclo = PP.poliscyclo
  val poliscycloprod = PP.poliscycloprod
  val polisirreducible = PP.polisirreducible
  val pollaguerre = PP.pollaguerre
  val pollead = PP.pollead
  val pollegendre = PP.pollegendre
  val polmodular = PP.polmodular
  val polrecip = PP.polrecip
  val polresultant = PP.polresultant
  val polresultantext = PP.polresultantext
  val polroots = PP.polroots
  val polrootsbound = PP.polrootsbound
  val polrootsff = PP.polrootsff
  val polrootsmod = PP.polrootsmod
  val polrootspadic = PP.polrootspadic
  val polrootsreal = PP.polrootsreal
  val polsturm = PP.polsturm
  val polsubcyclo = PP.polsubcyclo
  val polsubcyclofast = PP.polsubcyclofast
  val polsylvestermatrix = PP.polsylvestermatrix
  val polsym = PP.polsym
  val poltchebi = PP.poltchebi
  val polteichmuller = PP.polteichmuller
  val poltomonic = PP.poltomonic
  val polzagier = PP.polzagier
  val seralgdep = PP.seralgdep
  val serconvol = PP.serconvol
  val serdiffdep = PP.serdiffdep
  val serlaplace = PP.serlaplace
  val serreverse = PP.serreverse
  val subst = PP.subst
  val substpol = PP.substpol
  val substvec = PP.substvec
  val sumformal = PP.sumformal
  val taylor = PP.taylor

  val forcomposite = PP.forcomposite
  val fordiv = PP.fordiv
  val fordivfactored = PP.fordivfactored
  val forfactored = PP.forfactored
  val forpart = PP.forpart
  val forperm = PP.forperm
  val forprime = PP.forprime
  val forprimestep = PP.forprimestep
  val forsquarefree = PP.forsquarefree
  val forsubgroup = PP.forsubgroup
  val forsubset = PP.forsubset
  val forvec = PP.forvec

  val qfbclassno = PP.qfbclassno
  val qfbcomp = PP.qfbcomp
  val qfbcompraw = PP.qfbcompraw
  val qfbcornacchia = PP.qfbcornacchia
  val qfbhclassno = PP.qfbhclassno
  val qfbnucomp = PP.qfbnucomp
  val qfbnupow = PP.qfbnupow
  val qfbpow = PP.qfbpow
  val qfbpowraw = PP.qfbpowraw
  val qfbprimeform = PP.qfbprimeform
  val qfbred = PP.qfbred
  val qfbredsl2 = PP.qfbredsl2
  val qfbsolve = PP.qfbsolve

  val asympnum = PP.asympnum
  val asympnumraw = PP.asympnumraw
  val contfraceval = PP.contfraceval
  val contfracinit = PP.contfracinit
  val derivnum = PP.derivnum
  val intcirc = PP.intcirc
  val intfuncinit = PP.intfuncinit
  val intnum = PP.intnum
  val intnumgauss = PP.intnumgauss
  val intnumgaussinit = PP.intnumgaussinit
  val intnuminit = PP.intnuminit
  val intnumosc = PP.intnumosc
  val intnumromb = PP.intnumromb
  val laurentseries = PP.laurentseries
  val limitnum = PP.limitnum
  val prod = PP.prod
  val prodeuler = PP.prodeuler
  val prodeulerrat = PP.prodeulerrat
  val prodinf = PP.prodinf
  val prodnumrat = PP.prodnumrat
  val solve = PP.solve
  val solvestep = PP.solvestep
  val sum = PP.sum
  val sumalt = PP.sumalt
  val sumdiv = PP.sumdiv
  val sumdivmult = PP.sumdivmult
  val sumeulerrat = PP.sumeulerrat
  val suminf = PP.suminf
  val sumnum = PP.sumnum
  val sumnumap = PP.sumnumap
  val sumnumapinit = PP.sumnumapinit
  val sumnuminit = PP.sumnuminit
  val sumnumlagrange = PP.sumnumlagrange
  val sumnumlagrangeinit = PP.sumnumlagrangeinit
  val sumnummonien = PP.sumnummonien
  val sumnummonieninit = PP.sumnummonieninit
  val sumnumrat = PP.sumnumrat
  val sumnumsidi = PP.sumnumsidi
  val sumpos = PP.sumpos

  val Catalan = PP.Catalan
  val Euler = PP.Euler
  val I = PP.I
  val Pi = PP.Pi
  val abs = PP.abs
  val acos = PP.acos
  val acosh = PP.acosh
  val agm = PP.agm
  val airy = PP.airy
  val arg = PP.arg
  val asin = PP.asin
  val asinh = PP.asinh
  val atan = PP.atan
  val atanh = PP.atanh
  val besselh1 = PP.besselh1
  val besselh2 = PP.besselh2
  val besseli = PP.besseli
  val besselj = PP.besselj
  val besseljh = PP.besseljh
  val besseljzero = PP.besseljzero
  val besselk = PP.besselk
  val besseln = PP.besseln
  val bessely = PP.bessely
  val besselyzero = PP.besselyzero
  val cos = PP.cos
  val cosh = PP.cosh
  val cotan = PP.cotan
  val cotanh = PP.cotanh
  val dilog = PP.dilog
  val eint1 = PP.eint1
  val ellE = PP.ellE
  val ellK = PP.ellK
  val elljacobi = PP.elljacobi
  val erfc = PP.erfc
  val eta = PP.eta
  val exp = PP.exp
  val expm1 = PP.expm1
  val gamma = PP.gamma
  val gammah = PP.gammah
  val gammamellininv = PP.gammamellininv
  val gammamellininvasymp = PP.gammamellininvasymp
  val gammamellininvinit = PP.gammamellininvinit
  val hypergeom = PP.hypergeom
  val hyperu = PP.hyperu
  val incgam = PP.incgam
  val incgamc = PP.incgamc
  val lambertw = PP.lambertw
  val lerchphi = PP.lerchphi
  val lerchzeta = PP.lerchzeta
  val lngamma = PP.lngamma
  val log = PP.log
  val log1p = PP.log1p
  val polylog = PP.polylog
  val polylogmult = PP.polylogmult
  val psi = PP.psi
  val rootsof1 = PP.rootsof1
  val sin = PP.sin
  val sinc = PP.sinc
  val sinh = PP.sinh
  val sqr = PP.sqr
  val sqrt = PP.sqrt
  val sqrtn = PP.sqrtn
  val tan = PP.tan
  val tanh = PP.tanh
  val teichmuller = PP.teichmuller
  val theta = PP.theta
  val thetanull = PP.thetanull
  val thetanullk = PP.thetanullk
  val weber = PP.weber
  val zeta = PP.zeta
  val zetahurwitz = PP.zetahurwitz
  val zetamult = PP.zetamult
  val zetamultall = PP.zetamultall
  val zetamultconvert = PP.zetamultconvert
  val zetamultdual = PP.zetamultdual

  val charconj = PP.charconj
  val chardiv = PP.chardiv
  val chareval = PP.chareval
  val chargalois = PP.chargalois
  val charker = PP.charker
  val charmul = PP.charmul
  val charorder = PP.charorder
  val charpow = PP.charpow
  val kronecker = PP.kronecker
  val znchar = PP.znchar
  val zncharconductor = PP.zncharconductor
  val znchardecompose = PP.znchardecompose
  val znchargauss = PP.znchargauss
  val zncharinduce = PP.zncharinduce
  val zncharisodd = PP.zncharisodd
  val znchartokronecker = PP.znchartokronecker
  val znchartoprimitive = PP.znchartoprimitive
  val znconreychar = PP.znconreychar
  val znconreyconductor = PP.znconreyconductor
  val znconreyexp = PP.znconreyexp
  val znconreylog = PP.znconreylog
  val zncoppersmith = PP.zncoppersmith
  val znlog = PP.znlog
  val znorder = PP.znorder
  val znprimroot = PP.znprimroot
  val znstar = PP.znstar
  val znsubgroupgenerators = PP.znsubgroupgenerators
end
