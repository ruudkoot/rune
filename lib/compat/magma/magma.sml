(* Unified cross-domain Magma V2.30 polymorphic intrinsic dispatcher (`Magma`),
   dispatching strictly to all nine typed domain facades under
   `lib/compat/magma/*` with zero mathematical algorithms implemented here.

   Implements: MAGMA *)
structure Magma :> MAGMA =
struct
  local
    structure V = MagmaVal

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  fun raiseDomain (oper : string, msg : string) : 'a =
    MathError.raiseError (MathError.Domain, oper, msg)

  fun raiseDivByZero (oper : string, msg : string) : 'a =
    MathError.raiseError (MathError.DivByZero, oper, msg)

  fun raiseBudget (oper : string, msg : string) : 'a =
    MathError.raiseError (MathError.Budget, oper, msg)

  fun unsupported (oper : string, v : V.t) : 'a =
    raiseDomain (oper, oper ^ " not supported for " ^ V.typeName v)

  fun unsupportedPair (oper : string, a : V.t, b : V.t) : 'a =
    raiseDomain (oper, oper ^ " not supported for (" ^ V.typeName a ^ ", " ^ V.typeName b ^ ")")

  (* ---- Domain budget projections from immutable MagmaVal.ctx ---- *)

  fun isStrict (ctx : V.ctx) : bool =
    #maxBits (#budget ctx) <= #maxBits MathBudget.strict16MiB

  fun groupBudget (ctx : V.ctx) : GroupBudget.t =
    GroupBudget.withMath
      (if isStrict ctx then GroupBudget.strict16MiB else GroupBudget.default, #budget ctx)

  fun lieBudget (ctx : V.ctx) : LieBudget.t =
    LieBudget.withMath
      (if isStrict ctx then LieBudget.strict16MiB else LieBudget.default, #budget ctx)

  fun schemeBudget (ctx : V.ctx) : SchemeBudget.t =
    SchemeBudget.fromMathBudget (#budget ctx)

  fun codeBudget (ctx : V.ctx) : CodeBudget.t =
    CodeBudget.withMath
      (if isStrict ctx then CodeBudget.strict16MiB else CodeBudget.default, #budget ctx)

  fun sparseBudget (ctx : V.ctx) : SparseExactCore.budget =
    CommAlgBudget.toSparseBudget (CommAlgBudget.fromMathBudget (#budget ctx))

  (* ---- Shallow value conversion adapters ---- *)

  fun toIntExact (oper : string, n : IntInf.int) : int =
    IntInf.toInt n
    handle Overflow => raiseDomain (oper, "integer argument overflows machine int")

  fun toPositiveInt (oper : string, n : IntInf.int) : int =
    if IntInf.< (n, oneI) then
      raiseDomain (oper, "expected positive integer")
    else
      toIntExact (oper, n)

  fun intVecToVal (v : int vector) : V.t =
    V.MList (Vector.foldr (fn (x, acc) => V.MInt (IntInf.fromInt x) :: acc) [] v)

  fun intInfVecToVal (v : IntInf.int vector) : V.t =
    V.MList (Vector.foldr (fn (x, acc) => V.MInt x :: acc) [] v)

  fun ratVecToVal (v : Rational.t vector) : V.t =
    V.MList (Vector.foldr (fn (x, acc) => V.MRat x :: acc) [] v)

  fun valToRat (oper : string, v : V.t) : Rational.t =
    case v of
      V.MRat q => q
    | V.MInt n => Rational.fromIntInf n
    | _ => raiseDomain (oper, "expected integer or rational, got " ^ V.typeName v)

  fun valToIntInf (oper : string, v : V.t) : IntInf.int =
    case v of
      V.MInt n => n
    | _ => raiseDomain (oper, "expected integer, got " ^ V.typeName v)

  fun valToRatVec (oper : string, xs : V.t list) : Rational.t vector =
    Vector.fromList (List.map (fn x => valToRat (oper, x)) xs)

  fun valToIntInfVec (oper : string, xs : V.t list) : IntInf.int vector =
    Vector.fromList (List.map (fn x => valToIntInf (oper, x)) xs)

  fun valToIntVec (oper : string, xs : V.t list) : int vector =
    Vector.fromList (List.map (fn x => toIntExact (oper, valToIntInf (oper, x))) xs)

  fun valToRatVecList (oper : string, xs : V.t list) : Rational.t vector list =
    List.map (fn item =>
      case item of
        V.MList cs => valToRatVec (oper, cs)
      | _ => raiseDomain (oper, "expected coordinate sequence, got " ^ V.typeName item)) xs

  fun valToMPolys (oper : string, xs : V.t list) : Rational.t MPoly.mpoly list =
    List.map (fn item =>
      case item of
        V.MMPolyQ p => p
      | _ => raiseDomain (oper, "expected multivariate rational polynomial, got " ^ V.typeName item)) xs

  fun valToPerms (oper : string, xs : V.t list) : Perm.t list =
    List.map (fn item =>
      case item of
        V.MPerm p => p
      | _ => raiseDomain (oper, "expected permutation, got " ^ V.typeName item)) xs

  fun valToCodeword (oper : string, f : FiniteField.field, xs : V.t list) : LinCode.codeword =
    Vector.fromList (List.map (fn item =>
      case item of
        V.MFinField (f2, e) =>
          if FiniteField.prime f = FiniteField.prime f2
             andalso FiniteField.degree f = FiniteField.degree f2
             andalso FiniteField.modulusPoly f = FiniteField.modulusPoly f2
          then e
          else raiseDomain (oper, "finite field mismatch in codeword entry")
      | V.MInt n => FiniteField.ofInt (f, n)
      | _ => raiseDomain (oper, "expected finite-field element or integer in codeword")) xs)

  fun codewordToVal (f : FiniteField.field, cw : LinCode.codeword) : V.t =
    V.MList (Vector.foldr (fn (e, acc) => V.MFinField (f, e) :: acc) [] cw)

  fun codeMatrixToVal (f : FiniteField.field, m : FiniteField.elt MatCtx.mat) : V.t =
    V.MList (Vector.foldr (fn (row, acc) => codewordToVal (f, row) :: acc) [] m)

  fun toMagmaIdeal (id : Rational.t PolyIdeal.ideal) : Rational.t MagmaIdeal.ideal =
    MagmaIdeal.Ideal (MagmaRing.Rationals (), PolyIdeal.ringOf id, PolyIdeal.gens id)

  fun dedupVals (xs : V.t list) : V.t list =
    let
      fun loop ([], acc) = List.rev acc
        | loop (x :: xr, acc) =
            if List.exists (fn y => V.equal (x, y)) acc then loop (xr, acc)
            else loop (xr, x :: acc)
    in
      loop (xs, [])
    end

  fun ellPointToVal (pt : Rational.t Ell.point) : V.t =
    case pt of
      Ell.Inf => V.MString "Infinity"
    | Ell.Affine (x, y) => V.MTuple [V.MRat x, V.MRat y]

  fun nfMulMatrix (k : Nf.t, a : Nf.elt) : RatMat.t =
    let
      val d = MagmaFldNum.Degree k
      val rows =
        Vector.tabulate (d, fn i =>
          let
            val ei = Nf.fromCoords (Vector.tabulate (d, fn j =>
              if i = j then Rational.one else Rational.zero))
          in
            Nf.toCoords (MagmaFldNum.Mul (k, a, ei))
          end)
    in
      MagmaMat.RatMatrix rows
    end

  fun sortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun insert (x, []) = [x]
        | insert (x, y :: ys) =
            if cmp (x, y) = GREATER then y :: insert (x, ys)
            else x :: y :: ys
    in
      List.foldl insert [] xs
    end
  in
  (* ---- 1. Order ---- *)

  fun Order (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MPermGrp g => V.MInt (MagmaGrpPerm.Order g)
    | V.MMatGrp g => V.MInt (MagmaGrpMatFF.LMGOrder g)
    | V.MPcGrp g => V.MInt (MagmaGrpPC.Order g)
    | V.MFpGrp g =>
        (case MagmaGrpFP.Order (groupBudget ctx) g of
           MathError.Decided n => V.MInt n
         | MathError.Undetermined {reason, ...} => raiseBudget ("Magma.Order", reason))
    | V.MAbelGrp g => V.MInt (MagmaGrpAb.Order g)
    | V.MCoxeterGrp w => V.MInt (MagmaGrpCox.Order w)
    | V.MPerm p => V.MInt (Perm.order p)
    | V.MFinField (f, x) => V.MInt (MagmaRing.ElementOrder (f, x))
    | V.MGaloisRing (r, _) => V.MInt (MagmaRngGal.Order r)
    | V.MCode c => V.MInt (MagmaCodeFld.Cardinality c)
    | V.MGraph g => V.MInt (IntInf.fromInt (MagmaGraph.Order g))
    | V.MTableau tab => V.MInt (IntInf.fromInt (MagmaTableau.TableauSize tab))
    | V.MCharTable tbl =>
        let
          val ord =
            List.foldl (fn ((deg, count), acc) =>
              let
                val d = IntInf.fromInt deg
                val c = IntInf.fromInt count
              in
                IntInf.+ (acc, IntInf.* (c, IntInf.* (d, d)))
              end) zeroI (MagmaChtr.CharacterDegrees tbl)
        in
          V.MInt ord
        end
    | V.MList xs => V.MInt (IntInf.fromInt (List.length xs))
    | V.MSet xs => V.MInt (IntInf.fromInt (List.length (dedupVals xs)))
    | _ => unsupported ("Magma.Order", v)

  (* ---- 2. Dimension ---- *)

  fun Dimension (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MAlgQ a => V.MInt (IntInf.fromInt (MagmaAlgCon.Dimension a))
    | V.MLieAlgQ l => V.MInt (IntInf.fromInt (MagmaAlgLie.Dimension l))
    | V.MIdealQ id =>
        (case MagmaIdeal.Dimension (#budget ctx, toMagmaIdeal id) of
           MathError.Decided d => V.MInt (IntInf.fromInt d)
         | MathError.Undetermined {reason, ...} => raiseBudget ("Magma.Dimension", reason))
    | V.MSchemeQ x =>
        (case MagmaScheme.Dimension (schemeBudget ctx, x) of
           MathError.Decided d => V.MInt (IntInf.fromInt d)
         | MathError.Undetermined {reason, ...} => raiseBudget ("Magma.Dimension", reason))
    | V.MModForm sp => V.MInt (IntInf.fromInt (List.length (MagmaModFrm.Basis sp)))
    | V.MBrandtMod bm => V.MInt (IntInf.fromInt (MagmaModBrdt.Dimension bm))
    | V.MCode c => V.MInt (IntInf.fromInt (MagmaCodeFld.Dimension c))
    | V.MPolytope p => V.MInt (IntInf.fromInt (MagmaPolyhedra.Dimension p))
    | V.MLat l => V.MInt (IntInf.fromInt (MagmaLat.Rank l))
    | V.MRootDatum rd => V.MInt (IntInf.fromInt (MagmaRootDtm.Dimension rd))
    | V.MDivisorQ d => V.MInt (IntInf.fromInt (MagmaFldFunG.Dimension d))
    | V.MNumField k => V.MInt (IntInf.fromInt (MagmaFldNum.Degree k))
    | V.MFunFieldQ ff => V.MInt (IntInf.fromInt (MagmaFldFunG.Degree ff))
    | _ => unsupported ("Magma.Dimension", v)

  (* ---- 3. Rank ---- *)

  fun Rank (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MIntMat m => V.MInt (IntInf.fromInt (MagmaMat.IntRank m))
    | V.MRatMat m => V.MInt (IntInf.fromInt (MagmaMat.RatRank m))
    | V.MSMatQ m =>
        V.MInt (IntInf.fromInt (MagmaSMat.Rank (sparseBudget ctx) (MagmaRing.Rationals ()) m))
    | V.MLat l => V.MInt (IntInf.fromInt (MagmaLat.Rank l))
    | V.MRootDatum rd => V.MInt (IntInf.fromInt (MagmaRootDtm.Rank rd))
    | V.MCoxeterGrp w => V.MInt (IntInf.fromInt (MagmaGrpCox.Rank w))
    | V.MAbelGrp g => V.MInt (IntInf.fromInt (MagmaGrpAb.TorsionFreeRank g))
    | V.MCode c => V.MInt (IntInf.fromInt (MagmaCodeFld.Dimension c))
    | V.MEllCurveQ e =>
        V.MInt (IntInf.fromInt
          (MagmaLseries.AnalyticRank (MagmaLseries.LSeriesEllipticCurve e, #prec ctx)))
    | V.MLFun lf => V.MInt (IntInf.fromInt (MagmaLseries.AnalyticRank (lf, #prec ctx)))
    | _ => unsupported ("Magma.Rank", v)

  (* ---- 4. Basis ---- *)

  fun Basis (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MIdealQ id =>
        (case MagmaIdeal.Basis (#budget ctx, toMagmaIdeal id) of
           MathError.Decided gb => V.MList (List.map V.MMPolyQ gb)
         | MathError.Undetermined {reason, ...} => raiseBudget ("Magma.Basis", reason))
    | V.MLat l => V.MRatMat (MagmaLat.BasisMatrix l)
    | V.MCode c => codeMatrixToVal (MagmaCodeFld.BaseField c, MagmaCodeFld.GeneratorMatrix c)
    | V.MModForm sp =>
        V.MList (List.map (fn f => V.MModFormElt (sp, f)) (MagmaModFrm.Basis sp))
    | V.MBrandtMod bm => V.MRatMat (MagmaMat.RatIdentityMatrix (MagmaModBrdt.Dimension bm))
    | V.MNumField k =>
        V.MList (Vector.foldr (fn (p, acc) => V.MRatPoly (RatPoly.toCoeffs p) :: acc)
          [] (MagmaFldNum.IntegralBasis k))
    | V.MIntMat m => V.MIntMat (#h (MagmaMat.IntHermiteForm m))
    | V.MRatMat m => V.MRatMat (RatMat.image m)
    | V.MSMatQ m => V.MSMatQ (MagmaSMat.RowSpace (sparseBudget ctx) (MagmaRing.Rationals ()) m)
    | V.MAlgQ a =>
        V.MList (List.tabulate (MagmaAlgCon.Dimension a, fn i =>
          ratVecToVal (StructConstAlg.basisElt (a, i))))
    | V.MLieAlgQ l =>
        V.MList (Vector.foldr (fn (vec, acc) => ratVecToVal vec :: acc) [] (LieAlg.basis l))
    | _ => unsupported ("Magma.Basis", v)

  (* ---- 5. Generators ---- *)

  fun Generators (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MPermGrp g => V.MList (List.map V.MPerm (MagmaGrpPerm.Generators g))
    | V.MPcGrp g =>
        V.MList (List.map (fn e => intVecToVal (MagmaGrpPC.ElementToSequence e))
          (MagmaGrpPC.PCGenerators g))
    | V.MFpGrp g =>
        V.MList (List.map (fn w => intVecToVal (MagmaGrpFree.ElementToSequence w))
          (FpGroup.generators g))
    | V.MAbelGrp g =>
        V.MList (List.map (fn e => intInfVecToVal (AbelianGroup.toCoords e))
          (MagmaGrpAb.Generators g))
    | V.MCoxeterGrp w =>
        V.MList (List.map (fn e => intVecToVal (MagmaGrpCox.ReducedWord (w, e)))
          (MagmaGrpCox.Generators w))
    | V.MMatGrp g =>
        let
          val ffCtx = MatGroupFF.fieldCtx g
          val toStr = #toString (#ring (#field ffCtx))
          fun matToVal m =
            V.MList (Vector.foldr (fn (row, acc) =>
              V.MList (Vector.foldr (fn (x, a) => V.MString (toStr x) :: a) [] row) :: acc) [] m)
        in
          V.MList (List.map matToVal (MatGroupFF.generators g))
        end
    | V.MIdealQ id => V.MList (List.map V.MMPolyQ (PolyIdeal.gens id))
    | V.MSchemeQ x => V.MList (List.map V.MMPolyQ (MagmaScheme.DefiningEquations x))
    | V.MLat l => V.MRatMat (MagmaLat.BasisMatrix l)
    | V.MCode c => codeMatrixToVal (MagmaCodeFld.BaseField c, MagmaCodeFld.GeneratorMatrix c)
    | V.MNumField k => V.MList [V.MNumFieldElt (k, MagmaFldNum.Generator k)]
    | V.MPolytope p => V.MList (List.map ratVecToVal (MagmaPolyhedra.Vertices p))
    | _ => unsupported ("Magma.Generators", v)

  (* ---- 6. Kernel ---- *)

  fun Kernel (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MIntMat m => V.MIntMat (MagmaMat.IntKernel m)
    | V.MRatMat m => V.MRatMat (MagmaMat.RatKernel m)
    | V.MSMatQ m => V.MSMatQ (MagmaSMat.Nullspace (sparseBudget ctx) (MagmaRing.Rationals ()) m)
    | V.MCode c => V.MCode (MagmaCodeFld.Dual c)
    | V.MTuple [V.MCharTable tbl, V.MInt idx] =>
        let
          val irreds = MagmaChtr.Irreducibles tbl
          val k = toIntExact ("Magma.Kernel", idx)
        in
          if k < 0 orelse k >= Vector.length irreds then
            raiseDomain ("Magma.Kernel", "character index out of bounds")
          else
            V.MList (List.map (fn i => V.MInt (IntInf.fromInt i))
              (MagmaChtr.Kernel (tbl, Vector.sub (irreds, k))))
        end
    | _ => unsupported ("Magma.Kernel", v)

  (* ---- 7. Image ---- *)

  fun Image (ctx : V.ctx, f : V.t, x : V.t) : V.t =
    case (f, x) of
      (V.MMap func, V.MList xs) => V.MList (List.map func xs)
    | (V.MMap func, V.MSet xs) => V.MSet (dedupVals (List.map func xs))
    | (V.MMap func, arg) => func arg
    | (V.MIntMat m, V.MIntMat vMat) => V.MIntMat (IntMat.mul (vMat, m))
    | (V.MIntMat m, V.MList vec) =>
        let
          val rowMat = MagmaMat.IntMatrix (Vector.fromList [valToIntInfVec ("Magma.Image", vec)])
          val prod = IntMat.mul (rowMat, m)
        in
          intInfVecToVal (Vector.sub (IntMat.toRows prod, 0))
        end
    | (V.MRatMat m, V.MRatMat vMat) => V.MRatMat (RatMat.mul (vMat, m))
    | (V.MRatMat m, V.MList vec) =>
        let
          val rowMat = MagmaMat.RatMatrix (Vector.fromList [valToRatVec ("Magma.Image", vec)])
          val prod = RatMat.mul (rowMat, m)
        in
          ratVecToVal (Vector.sub (RatMat.toRows prod, 0))
        end
    | (V.MSMatQ m, V.MSMatQ vMat) =>
        V.MSMatQ (MagmaSMat.Mul (#ring (MagmaRing.Rationals ())) (vMat, m))
    | (V.MPerm p, V.MInt pt) =>
        V.MInt (IntInf.fromInt (Perm.apply (p, toIntExact ("Magma.Image", pt))))
    | (V.MPerm p, V.MList pts) =>
        V.MList (List.map (fn vPt =>
          V.MInt (IntInf.fromInt
            (Perm.apply (p, toIntExact ("Magma.Image", valToIntInf ("Magma.Image", vPt)))))) pts)
    | (V.MPermGrp g, V.MInt pt) =>
        V.MList (List.map (fn i => V.MInt (IntInf.fromInt i))
          (MagmaGrpPerm.Orbit (g, toIntExact ("Magma.Image", pt))))
    | (V.MPermGrp g, V.MList orb) =>
        let
          val pts = List.map (fn vPt => toIntExact ("Magma.Image", valToIntInf ("Magma.Image", vPt))) orb
          val (_, imgGrp, _) = MagmaGrpPerm.OrbitAction (groupBudget ctx) (g, pts)
        in
          V.MPermGrp imgGrp
        end
    | (V.MCode c, V.MList msg) =>
        let
          val fld = MagmaCodeFld.BaseField c
          val cw = MagmaCodeFld.Encode (c, valToCodeword ("Magma.Image", fld, msg))
        in
          codewordToVal (fld, cw)
        end
    | _ => unsupportedPair ("Magma.Image", f, x)

  (* ---- 8. Quotient ---- *)

  fun Quotient (ctx : V.ctx, a : V.t, b : V.t) : V.t =
    case (a, b) of
      (V.MPermGrp g, V.MPermGrp n) =>
        let val (q, _) = MagmaGrpPerm.Quotient (groupBudget ctx) (g, n) in
          V.MPermGrp q
        end
    | (V.MPcGrp g, V.MPcGrp n) => V.MPcGrp (#quot (PcGroup.quotient (g, n)))
    | (V.MIdealQ i1, V.MIdealQ i2) =>
        (case MagmaIdeal.ColonIdeal (#budget ctx, toMagmaIdeal i1, toMagmaIdeal i2) of
           MathError.Undetermined {reason, ...} => raiseBudget ("Magma.Quotient", reason)
         | MathError.Decided qMagma =>
             (case MagmaIdeal.Basis (#budget ctx, qMagma) of
                MathError.Decided gb =>
                  V.MIdealQ (PolyIdeal.fromGens RingCtx.ratFieldCtx (PolyIdeal.ringOf i1, gb))
              | MathError.Undetermined {reason, ...} => raiseBudget ("Magma.Quotient", reason)))
    | (V.MLieAlgQ l, V.MList vecGens) =>
        let
          val gens = valToRatVecList ("Magma.Quotient", vecGens)
          val id = MagmaAlgLie.Ideal (lieBudget ctx) (l, gens)
          val (q, _) = MagmaAlgLie.Quotient (l, id)
        in
          V.MLieAlgQ q
        end
    | (V.MInt x, V.MInt y) => V.MInt (MagmaRing.ExactQuotient (x, y))
    | (V.MRat x, V.MRat y) =>
        if Rational.isZero y then raiseDivByZero ("Magma.Quotient", "division by zero")
        else V.MRat (Rational./ (x, y))
    | (V.MIntPoly p, V.MIntPoly q) =>
        (case IntPoly.exactDiv (p, q) of
           SOME r => V.MIntPoly r
         | NONE => raiseDomain ("Magma.Quotient", "inexact integer polynomial division"))
    | (V.MRatPoly p, V.MRatPoly q) =>
        V.MRatPoly (RatPoly.toCoeffs (#1 (RatPoly.divRem (RatPoly.fromCoeffs p, RatPoly.fromCoeffs q))))
    | (V.MModFormElt (sp, f1), V.MModFormElt (_, f2)) =>
        V.MModFormElt (sp, MagmaModFrm.Quotient (f1, f2))
    | (V.MLFun l1, V.MLFun l2) => V.MLFun (MagmaLseries.Quotient (l1, l2))
    | _ => unsupportedPair ("Magma.Quotient", a, b)

  (* ---- 9. Substructure ---- *)

  fun Substructure (ctx : V.ctx, parent : V.t, gensVal : V.t) : V.t =
    case (parent, gensVal) of
      (V.MPermGrp g, V.MList gs) =>
        let
          val perms = valToPerms ("Magma.Substructure", gs)
          val () =
            if List.all (fn p => MagmaGrpPerm.IsMember (p, g)) perms then ()
            else raiseDomain ("Magma.Substructure", "generator does not lie in parent permutation group")
        in
          V.MPermGrp (MagmaGrpPerm.PermutationGroup (groupBudget ctx) (MagmaGrpPerm.Degree g, perms))
        end
    | (V.MPcGrp g, V.MList gs) =>
        let
          val elts =
            List.map (fn item =>
              case item of
                V.MList cs => PcGroup.fromExponents (g, valToIntVec ("Magma.Substructure", cs))
              | _ => raiseDomain ("Magma.Substructure", "expected PC exponent sequence")) gs
        in
          V.MPcGrp (PcGroup.subgroup (g, elts))
        end
    | (V.MLat l, V.MIntMat coords) => V.MLat (MagmaLat.Sublattice (l, coords))
    | (V.MCode c, V.MList gs) =>
        let
          val fld = MagmaCodeFld.BaseField c
          val cws =
            List.map (fn item =>
              case item of
                V.MList cs => valToCodeword ("Magma.Substructure", fld, cs)
              | _ => raiseDomain ("Magma.Substructure", "expected codeword sequence")) gs
        in
          V.MCode (MagmaCodeFld.Subcode (c, cws))
        end
    | (V.MLieAlgQ l, V.MList vecGens) =>
        let
          val (sub, _) =
            MagmaAlgLie.Subalgebra (lieBudget ctx) (l, valToRatVecList ("Magma.Substructure", vecGens))
        in
          V.MLieAlgQ sub
        end
    | (V.MSchemeQ x, V.MList extraPolys) =>
        V.MSchemeQ (MagmaScheme.Scheme
          (MagmaScheme.AmbientSpace x,
           MagmaScheme.DefiningEquations x @ valToMPolys ("Magma.Substructure", extraPolys)))
    | (V.MIdealQ id, V.MList extraPolys) =>
        V.MIdealQ (PolyIdeal.fromGens RingCtx.ratFieldCtx
          (PolyIdeal.ringOf id, PolyIdeal.gens id @ valToMPolys ("Magma.Substructure", extraPolys)))
    | _ => unsupportedPair ("Magma.Substructure", parent, gensVal)

  (* ---- 10. Ideal ---- *)

  fun Ideal (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MIdealQ id => V.MIdealQ id
    | V.MSchemeQ x => V.MIdealQ (Scheme.definingIdeal x)
    | V.MMPolyQ p =>
        let
          val r : GroebnerCtx.ring = {spec = MPoly.spec p, order = GroebnerCtx.GrevLex}
          val _ = MagmaIdeal.Ideal (MagmaRing.Rationals (), r, [p])
        in
          V.MIdealQ (PolyIdeal.fromGens RingCtx.ratFieldCtx (r, [p]))
        end
    | V.MList ps =>
        (case valToMPolys ("Magma.Ideal", ps) of
           [] => raiseDomain ("Magma.Ideal", "non-empty polynomial generator list required")
         | p0 :: rest =>
             let
               val allPs = p0 :: rest
               val r : GroebnerCtx.ring = {spec = MPoly.spec p0, order = GroebnerCtx.GrevLex}
               val _ = MagmaIdeal.Ideal (MagmaRing.Rationals (), r, allPs)
             in
               V.MIdealQ (PolyIdeal.fromGens RingCtx.ratFieldCtx (r, allPs))
             end)
    | _ => unsupported ("Magma.Ideal", v)

  (* ---- 11. Factorization ---- *)

  fun Factorization (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MInt n =>
        let
          val {factors, ...} = MagmaRing.Factorization n
        in
          V.MList (List.map (fn (p, e) => V.MTuple [V.MInt p, V.MInt (IntInf.fromInt e)]) factors)
        end
    | V.MIntPoly p =>
        let
          val (_, fs) = PolyFactor.factorIntPoly p
        in
          V.MList (List.map (fn (f, e) => V.MTuple [V.MIntPoly f, V.MInt (IntInf.fromInt e)]) fs)
        end
    | V.MRatPoly p =>
        let
          val (fs, _) = MagmaRngPol.FactorizationQ (RatPoly.fromCoeffs p)
        in
          V.MList (List.map (fn (f, e) =>
            V.MTuple [V.MRatPoly (RatPoly.toCoeffs f), V.MInt (IntInf.fromInt e)]) fs)
        end
    | V.MMPolyQ p =>
        let
          val (fs, _) = MagmaRngMPol.FactorizationQ p
        in
          V.MList (List.map (fn (f, e) => V.MTuple [V.MMPolyQ f, V.MInt (IntInf.fromInt e)]) fs)
        end
    | _ => unsupported ("Magma.Factorization", v)

  (* ---- 12. Roots ---- *)

  fun Roots (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MIntPoly p =>
        let
          val (_, fs) = PolyFactor.factorIntPoly p
          val raw =
            List.mapPartial (fn (f, e) =>
              if IntPoly.degree f = 1 andalso IntPoly.lead f = oneI then
                SOME (IntInf.~ (IntPoly.coeff (f, 0)), e)
              else NONE) fs
          val sorted = sortBy (fn ((r1, _), (r2, _)) => IntInf.compare (r1, r2)) raw
        in
          V.MList (List.map (fn (r, e) => V.MTuple [V.MInt r, V.MInt (IntInf.fromInt e)]) sorted)
        end
    | V.MRatPoly p =>
        let
          val (fs, _) = MagmaRngPol.FactorizationQ (RatPoly.fromCoeffs p)
          val raw =
            List.mapPartial (fn (f, e) =>
              if RatPoly.degree f = 1 then
                SOME (Rational.~ (RatPoly.coeff (f, 0)), e)
              else NONE) fs
          val sorted = sortBy (fn ((r1, _), (r2, _)) => Rational.compare (r1, r2)) raw
        in
          V.MList (List.map (fn (r, e) => V.MTuple [V.MRat r, V.MInt (IntInf.fromInt e)]) sorted)
        end
    | V.MNumField k =>
        V.MList (Vector.foldr (fn (z, acc) => V.MComplex z :: acc) [] (Nf.roots k))
    | V.MRootDatum rd => V.MIntMat (MagmaRootDtm.SimpleRoots rd)
    | _ => unsupported ("Magma.Roots", v)

  (* ---- 13. MinimalPolynomial ---- *)

  fun MinimalPolynomial (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MIntMat m => V.MIntPoly (MagmaMat.IntMinimalPolynomial m)
    | V.MRatMat m => V.MRatPoly (RatPoly.toCoeffs (MagmaMat.RatMinimalPolynomial m))
    | V.MFinField (f, x) => V.MIntPoly (IntPoly.fromCoeffs (MagmaRing.MinimalPolynomialFF (f, x)))
    | V.MNumField k => V.MIntPoly (MagmaFldNum.DefiningPolynomial k)
    | V.MNumFieldElt (k, a) =>
        V.MRatPoly (RatPoly.toCoeffs (MagmaMat.RatMinimalPolynomial (nfMulMatrix (k, a))))
    | V.MTuple [V.MAlgQ a, V.MList vec] =>
        V.MRatPoly (MagmaAlgCon.MinimalPolynomial (a, valToRatVec ("Magma.MinimalPolynomial", vec)))
    | _ => unsupported ("Magma.MinimalPolynomial", v)

  (* ---- 14. CharacteristicPolynomial ---- *)

  fun CharacteristicPolynomial (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MIntMat m => V.MIntPoly (MagmaMat.IntCharacteristicPolynomial m)
    | V.MRatMat m => V.MRatPoly (RatPoly.toCoeffs (MagmaMat.RatCharacteristicPolynomial m))
    | V.MGraph g => V.MIntPoly (MagmaGraph.CharacteristicPolynomial g)
    | V.MFinField (f, x) => V.MIntPoly (IntPoly.fromCoeffs (FiniteField.charPoly (f, x)))
    | V.MNumFieldElt (k, a) =>
        V.MRatPoly (RatPoly.toCoeffs (MagmaMat.RatCharacteristicPolynomial (nfMulMatrix (k, a))))
    | V.MTuple [V.MAlgQ a, V.MList vec] =>
        V.MRatPoly (MagmaAlgCon.CharacteristicPolynomial
          (a, valToRatVec ("Magma.CharacteristicPolynomial", vec)))
    | _ => unsupported ("Magma.CharacteristicPolynomial", v)

  (* ---- 15. Discriminant ---- *)

  fun Discriminant (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MIntPoly p => V.MInt (IntPoly.disc p)
    | V.MRatPoly p =>
        V.MRat (MagmaRngPol.Discriminant (MagmaRngPol.PolynomialRing (MagmaRing.Rationals ()), p))
    | V.MNumField k => V.MInt (MagmaFldNum.Discriminant k)
    | V.MLat l => V.MRat (MagmaLat.Determinant l)
    | V.MEllCurveQ e =>
        let
          val invs = MagmaCrvEll.Invariants (MagmaRing.Rationals ()) (MagmaCrvEllQNF.WeierstrassModel e)
        in
          V.MRat (#disc invs)
        end
    | V.MHypCurveQ c => V.MRat (MagmaCrvHyp.Discriminant c)
    | V.MBrandtMod bm => V.MInt (MagmaModBrdt.Discriminant bm)
    | _ => unsupported ("Magma.Discriminant", v)

  (* ---- 16. Norm ---- *)

  fun Norm (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MInt n => V.MInt (IntInf.abs n)
    | V.MRat q => V.MRat (Rational.abs q)
    | V.MReal r => V.MReal (RealBall.abs r)
    | V.MComplex z => V.MReal (ComplexBall.absSq (#prec ctx) z)
    | V.MFinField (f, x) => V.MInt (MagmaRing.NormFF (f, x))
    | V.MGaloisRing (r, x) => V.MInt (MagmaRngGal.Norm (r, x))
    | V.MNumFieldElt (k, a) => V.MRat (MagmaFldNum.Norm (k, a))
    | _ => unsupported ("Magma.Norm", v)

  (* ---- 17. Trace ---- *)

  fun Trace (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MInt n => V.MInt n
    | V.MRat q => V.MRat q
    | V.MComplex z => V.MReal (RealBall.mul2Exp (ComplexBall.re z, oneI))
    | V.MIntMat m => V.MInt (MagmaMat.IntTrace m)
    | V.MRatMat m => V.MRat (MagmaMat.Trace (#ring (MagmaRing.Rationals ())) (RatMat.toRows m))
    | V.MFinField (f, x) => V.MInt (MagmaRing.TraceFF (f, x))
    | V.MGaloisRing (r, x) => V.MInt (MagmaRngGal.Trace (r, x))
    | V.MNumFieldElt (k, a) => V.MRat (MagmaFldNum.Trace (k, a))
    | _ => unsupported ("Magma.Trace", v)

  (* ---- 18. AutomorphismGroup ---- *)

  fun AutomorphismGroup (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MPermGrp g =>
        let
          val bdg = groupBudget ctx
          val aut = MagmaGrpAuto.AutomorphismGroupPerm bdg g
          val (_, permAut) = MagmaGrpAuto.PermutationRepresentation bdg aut
        in
          V.MPermGrp permAut
        end
    | V.MPcGrp g =>
        let
          val bdg = groupBudget ctx
          val aut = MagmaGrpAuto.AutomorphismGroupPC bdg g
          val (_, permAut) = MagmaGrpAuto.PermutationRepresentation bdg aut
        in
          V.MPermGrp permAut
        end
    | V.MAbelGrp g =>
        let
          val bdg = groupBudget ctx
          val aut = MagmaGrpAuto.AutomorphismGroupAb bdg g
          val (_, permAut) = MagmaGrpAuto.PermutationRepresentation bdg aut
        in
          V.MPermGrp permAut
        end
    | V.MLat l =>
        let
          val ag = MagmaLat.AutomorphismGroup l
        in
          V.MTuple [V.MInt (#order ag), V.MList (List.map V.MIntMat (#generators ag))]
        end
    | V.MCode c =>
        let
          val ag = MagmaCodeFld.PermutationGroup (codeBudget ctx) c
          val permAut =
            MagmaGrpPerm.PermutationGroup (groupBudget ctx)
              (MagmaCodeFld.Length c, #generators ag)
        in
          V.MPermGrp permAut
        end
    | V.MGraph g =>
        let
          val ag = MagmaGraph.AutomorphismGroup g
          val permAut =
            MagmaGrpPerm.PermutationGroup (groupBudget ctx)
              (MagmaGraph.Order g, #generators ag)
        in
          V.MPermGrp permAut
        end
    | _ => unsupported ("Magma.AutomorphismGroup", v)

  (* ---- 19. IsIsomorphic ---- *)

  fun IsIsomorphic (ctx : V.ctx, a : V.t, b : V.t) : V.t =
    case (a, b) of
      (V.MPermGrp g1, V.MPermGrp g2) =>
        V.MBool (#1 (MagmaGrpPerm.IsIsomorphic (groupBudget ctx) (g1, g2)))
    | (V.MPcGrp g1, V.MPcGrp g2) =>
        V.MBool (#1 (MagmaGrpPC.IsIsomorphic (groupBudget ctx) (g1, g2)))
    | (V.MAbelGrp g1, V.MAbelGrp g2) =>
        V.MBool (#1 (MagmaGrpAb.IsIsomorphic (g1, g2)))
    | (V.MLat l1, V.MLat l2) =>
        V.MBool (#1 (MagmaLat.IsIsometric (l1, l2)))
    | (V.MGraph g1, V.MGraph g2) =>
        V.MBool (#1 (MagmaGraph.IsIsomorphic (g1, g2)))
    | (V.MNumField k1, V.MNumField k2) =>
        V.MBool (#1 (MagmaFldNum.IsIsomorphic (k1, k2)))
    | (V.MRootDatum r1, V.MRootDatum r2) =>
        V.MBool (#1 (MagmaRootDtm.IsIsomorphic (r1, r2)))
    | (V.MEllCurveQ e1, V.MEllCurveQ e2) =>
        V.MBool (#1 (MagmaCrvEllQNF.IsIsomorphic (e1, e2)))
    | (V.MHypCurveQ c1, V.MHypCurveQ c2) =>
        V.MBool (#1 (MagmaCrvHyp.IsIsomorphic (c1, c2)))
    | (V.MCode c1, V.MCode c2) =>
        V.MBool (MagmaCodeFld.IsEquivalent (codeBudget ctx) (c1, c2))
    | _ => unsupportedPair ("Magma.IsIsomorphic", a, b)

  (* ---- 20. Evaluate ---- *)

  fun Evaluate (ctx : V.ctx, f : V.t, x : V.t) : V.t =
    case (f, x) of
      (V.MIntPoly p, V.MInt v) => V.MInt (IntPoly.eval (p, v))
    | (V.MIntPoly p, V.MRat q) => V.MRat (RatPoly.eval (RatPoly.fromIntPoly p, q))
    | (V.MRatPoly p, V.MInt v) =>
        V.MRat (RatPoly.eval (RatPoly.fromCoeffs p, Rational.fromIntInf v))
    | (V.MRatPoly p, V.MRat q) => V.MRat (RatPoly.eval (RatPoly.fromCoeffs p, q))
    | (V.MMPolyQ p, V.MList coords) =>
        let
          val ring = MagmaRngMPol.PolynomialRing (MagmaRing.Rationals (), #vars (MPoly.spec p))
        in
          V.MRat (MagmaRngMPol.Evaluate (ring, p, valToRatVec ("Magma.Evaluate", coords)))
        end
    | (V.MLFun lf, V.MComplex s) =>
        V.MComplex (List.hd (MagmaLseries.LTaylor (lf, s, 0, #prec ctx)))
    | (V.MLFun lf, V.MReal r) =>
        V.MComplex (List.hd (MagmaLseries.LTaylor (lf, ComplexBall.fromRealBall r, 0, #prec ctx)))
    | (V.MLFun lf, V.MRat q) =>
        V.MComplex (List.hd (MagmaLseries.LTaylor
          (lf, ComplexBall.fromRational (#prec ctx) q, 0, #prec ctx)))
    | (V.MLFun lf, V.MInt n) =>
        V.MComplex (List.hd (MagmaLseries.LTaylor
          (lf, ComplexBall.fromIntInf n, 0, #prec ctx)))
    | (V.MModFormElt (sp, form), V.MComplex tau) =>
        V.MComplex (MagmaModFrm.Evaluate (#prec ctx) (sp, form, tau))
    | (V.MMap func, arg) => func arg
    | _ => unsupportedPair ("Magma.Evaluate", f, x)

  (* ---- 21. Points ---- *)

  fun Points (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MPolytope p => V.MList (List.map intInfVecToVal (MagmaPolyhedra.Points p))
    | V.MSchemeQ x =>
        (case MagmaScheme.PointSearch (schemeBudget ctx, IntInf.fromInt 10, x) of
           MathError.Decided pts => V.MList (List.map ratVecToVal pts)
         | MathError.Undetermined {reason, ...} => raiseBudget ("Magma.Points", reason))
    | V.MTuple [V.MSchemeQ x, V.MInt bound] =>
        (case MagmaScheme.PointSearch (schemeBudget ctx, bound, x) of
           MathError.Decided pts => V.MList (List.map ratVecToVal pts)
         | MathError.Undetermined {reason, ...} => raiseBudget ("Magma.Points", reason))
    | V.MEllCurveQ e =>
        V.MList (List.map ellPointToVal (MagmaCrvEllQNF.RationalPoints (e, IntInf.fromInt 10)))
    | V.MTuple [V.MEllCurveQ e, V.MInt bound] =>
        V.MList (List.map ellPointToVal (MagmaCrvEllQNF.RationalPoints (e, bound)))
    | _ => unsupported ("Magma.Points", v)

  (* ---- 22. Divisor ---- *)

  fun Divisor (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MFunFieldQ ff => V.MDivisorQ (MagmaFldFunG.CanonicalDivisor ff)
    | V.MDivisorQ d => V.MDivisorQ d
    | V.MInt n => intInfVecToVal (MagmaRing.Divisors n)
    | _ => unsupported ("Magma.Divisor", v)

  (* ---- 23. LSeries ---- *)

  fun LSeries (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MEllCurveQ e => V.MLFun (MagmaLseries.LSeriesEllipticCurve e)
    | V.MHypCurveQ c => V.MLFun (MagmaLseries.LSeriesGenus2 c)
    | V.MModFormElt (sp, form) => V.MLFun (MagmaLseries.LSeriesModularForm (sp, form))
    | V.MModForm sp =>
        (case MagmaModFrm.Newforms sp of
           form :: _ => V.MLFun (MagmaLseries.LSeriesModularForm (sp, form))
         | [] =>
             (case MagmaModFrm.Basis sp of
                form :: _ => V.MLFun (MagmaLseries.LSeriesModularForm (sp, form))
              | [] => raiseDomain ("Magma.LSeries", "empty modular form space")))
    | V.MNumField k => V.MLFun (MagmaLseries.LSeriesNumberField k)
    | V.MLat l => V.MLFun (MagmaLseries.LSeriesQuadraticForm (MagmaLat.IntGramMatrix l))
    | V.MLFun lf => V.MLFun lf
    | _ => unsupported ("Magma.LSeries", v)

  (* ---- 24. HeckeOperator ---- *)

  fun HeckeOperator (ctx : V.ctx, v : V.t, n : IntInf.int) : V.t =
    let
      val k = toPositiveInt ("Magma.HeckeOperator", n)
    in
      case v of
        V.MModForm sp => V.MRatMat (MagmaModFrm.HeckeMatrix (sp, k))
      | V.MModFormElt (sp, form) => V.MModFormElt (sp, MagmaModFrm.HeckeOperator (sp, form, k))
      | V.MBrandtMod bm => V.MRatMat (MagmaModBrdt.HeckeOperator (bm, k))
      | _ => unsupported ("Magma.HeckeOperator", v)
    end

  (* ---- 25. WeightDistribution ---- *)

  fun WeightDistribution (ctx : V.ctx, v : V.t) : V.t =
    case v of
      V.MCode c =>
        V.MList (List.map (fn (w, count) =>
          V.MTuple [V.MInt (IntInf.fromInt w), V.MInt count])
          (MagmaCodeFld.WeightDistribution (codeBudget ctx) c))
    | _ => unsupported ("Magma.WeightDistribution", v)
  end
end
