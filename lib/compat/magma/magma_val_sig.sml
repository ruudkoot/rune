(* Unified dynamic Magma V2.30 value model (`MagmaVal.t`), immutable execution
   context (`MagmaVal.ctx`), and canonical Magma ASCII literal parser and
   formatter.

   Every `MagmaVal.t` value is a thin concrete wrapper around Rune's strongly
   typed Layer 1 `lib/math/*` handles across all nine Magma domain facades.
   Zero hidden mutable globals exist; execution budgets, precision, random
   seeds, verification mode, and external table configuration travel explicitly
   in `ctx`.

   Area: Mathematics

   Equivalents: Magma V2.30 `Type`, `Sprint`, `eval`, `SetSeed`, `SetMemoryLimit`. *)
signature MAGMA_VAL =
sig
  (* ---- Execution context ---- *)

  (* Immutable execution context carrying explicit resource budget, bit precision, PRNG state, verification mode, and table configuration. *)
  type ctx = {
    budget : MathBudget.t,           (* Explicit mathematical resource budget. *)
    prec : int,                      (* Working precision in bits for ball arithmetic and L-series. *)
    rng : Random.gen,                (* Immutable deterministic pseudo-random generator state. *)
    randMode : MathError.rand_mode,  (* Verification mode (`LasVegas` or `MonteCarlo`). *)
    tables : MathData.config         (* Configuration for optional external mathematical data packages. *)
  }

  (* ---- Dynamic tagged value ADT ---- *)

  (* Concrete monomorphic tagged dynamic value covering all nine Magma compatibility domains and composite containers. *)
  datatype t =
      MInt of IntInf.int                                 (* Exact arbitrary-precision integer (`RngIntElt`). *)
    | MRat of Rational.t                                 (* Exact rational number (`FldRatElt`). *)
    | MReal of RealBall.t                                (* Certified real midpoint-radius ball (`FldReElt`). *)
    | MComplex of ComplexBall.t                          (* Certified complex rectangular ball (`FldComElt`). *)
    | MBool of bool                                      (* Boolean truth value (`BoolElt`). *)
    | MString of string                                  (* Immutable ASCII string (`MonStgElt`). *)
    | MFinField of FiniteField.field * FiniteField.elt   (* Finite-field element paired with its parent field (`FldFinElt`). *)
    | MGaloisRing of GaloisRing.ring * GaloisRing.elt    (* Galois-ring element paired with its parent ring (`RngGalElt`). *)
    | MIntPoly of IntPoly.t                              (* Dense univariate integer polynomial (`RngUPolElt`). *)
    | MRatPoly of Rational.t PolyCtx.poly                (* Dense univariate rational polynomial (`RngUPolElt`). *)
    | MMPolyQ of Rational.t MPoly.mpoly                  (* Sparse multivariate rational polynomial (`RngMPolElt`). *)
    | MIntMat of IntMat.t                                (* Dense exact integer matrix (`AlgMatElt`). *)
    | MRatMat of RatMat.t                                (* Dense exact rational matrix (`AlgMatElt`). *)
    | MSMatQ of Rational.t SparseExactCore.csr           (* Sparse exact rational CSR matrix (`MtrxSprs`). *)
    | MLat of LatticeExt.t                               (* Positive-definite rational lattice (`Lat`). *)
    | MPerm of Perm.t                                    (* Finite right-action permutation (`GrpPermElt`). *)
    | MPermGrp of PermGroup.t                            (* Finite permutation group (`GrpPerm`). *)
    | MMatGrp of FiniteField.elt MatGroupFF.t            (* Finite-field matrix group (`GrpMat`). *)
    | MPcGrp of PcGroup.t                                (* Finite soluble PC group (`GrpPC`). *)
    | MFpGrp of FpGroup.t                                (* Finitely presented group (`GrpFP`). *)
    | MAbelGrp of AbelianGroup.t                         (* Finitely generated abelian group (`GrpAb`). *)
    | MAlgQ of Rational.t StructConstAlg.t               (* Structure-constant algebra over `Q` (`AlgCon`). *)
    | MCharTable of Perm.t CharTable.t                   (* Ordinary finite-group character table (`AlgChtr`). *)
    | MRootDatum of RootDatum.t                          (* Split or twisted root datum (`RootDtm`). *)
    | MCoxeterGrp of CoxeterGroup.t                      (* Coxeter group (`GrpCox`). *)
    | MLieAlgQ of Rational.t LieAlg.t                    (* Finite-dimensional Lie algebra over `Q` (`AlgLie`). *)
    | MIdealQ of Rational.t PolyIdeal.ideal              (* Polynomial ideal over `Q` (`RngMPol`). *)
    | MNumField of Nf.t                                  (* Algebraic number field (`FldNum`). *)
    | MNumFieldElt of Nf.t * Nf.elt                      (* Number-field element paired with its parent field (`FldNumElt`). *)
    | MFunFieldQ of Rational.t AlgFunField.field         (* Algebraic function field over `Q(x)` (`FldFunG`). *)
    | MDivisorQ of Rational.t Divisor.divisor            (* Function-field divisor over `Q(x)` (`DivFunElt`). *)
    | MPolytope of Polytope.t                            (* Convex rational polytope (`TorPol`). *)
    | MSchemeQ of Rational.t Scheme.scheme               (* Algebraic scheme over `Q` (`Sch`). *)
    | MEllCurveQ of Ell.curve_q                          (* Elliptic curve over `Q` (`CrvEll`). *)
    | MHypCurveQ of Rational.t Hyperell.curve            (* Hyperelliptic curve over `Q` (`CrvHyp`). *)
    | MModForm of ModForm.space                          (* Space of classical modular forms (`ModFrm`). *)
    | MModFormElt of ModForm.space * ModForm.form        (* Classical modular form paired with its ambient space (`ModFrmElt`). *)
    | MBrandtMod of BrandtMod.t                          (* Brandt module of quaternion ideal classes (`ModBrdt`). *)
    | MLFun of LFun.t                                    (* Motivic L-function (`LSer`). *)
    | MCode of LinCode.t                                 (* Linear code over a finite field (`CodeLinFld`). *)
    | MGraph of AlgGraph.t                               (* Simple undirected or directed algebraic graph (`GrphUnd` or `GrphDir`). *)
    | MTableau of Tableau.t                              (* Straight or skew Young tableau (`Tbl`). *)
    | MList of t list                                    (* Ordered Magma sequence (`SeqEnum`). *)
    | MTuple of t list                                   (* Cartesian Magma tuple (`Tup`). *)
    | MSet of t list                                     (* Enumerated Magma set (`SetEnum`). *)
    | MMap of (t -> t)                                   (* First-class dynamic Magma map (`Map`). *)

  (* ---- Context constructors and updaters ---- *)

  (* Default workstation execution context (`MathBudget.default`, `prec = 128`, `LasVegas`). *)
  val defaultCtx : ctx

  (* Tight execution context proven safe inside a 16 MiB fixed-heap VM (`MathBudget.strict16MiB`, `prec = 64`). *)
  val strict16MiBCtx : ctx

  (* `withBudget (c, b)` returns `c` with its mathematical resource budget replaced by `b`. *)
  val withBudget : ctx * MathBudget.t -> ctx

  (* `withPrec (c, p)` returns `c` with its working bit precision replaced by `p`.

     Raises: `MathError.Error` with `Domain` if `p < 1`. *)
  val withPrec : ctx * int -> ctx

  (* `withSeed (c, s)` returns `c` with its PRNG deterministically reseeded from `s`. *)
  val withSeed : ctx * Word64.word -> ctx

  (* `withRandMode (c, m)` returns `c` with its randomized verification mode replaced by `m`. *)
  val withRandMode : ctx * MathError.rand_mode -> ctx

  (* `withTables (c, cfg)` returns `c` with its external mathematical data configuration replaced by `cfg`. *)
  val withTables : ctx * MathData.config -> ctx

  (* ---- Type inspection, equality, formatting, and literal parsing ---- *)

  (* `typeName v` returns the canonical Magma V2.30 category name of `v` (such as `"RngIntElt"`, `"GrpPerm"`, or `"SeqEnum"`).

     Equivalents: Magma V2.30 `Type`. *)
  val typeName : t -> string

  (* `equal (a, b)` tests exact structural or mathematical equality of two dynamic values `a` and `b`.

     Equivalents: Magma V2.30 `eq`. *)
  val equal : t * t -> bool

  (* `format v` renders `v` in canonical Magma V2.30 ASCII notation (`[ a, b ]`, `<a, b>`, `{ a, b }`, `true`/`false`, exact scalars, and domain summaries).

     Equivalents: Magma V2.30 `Sprint`. *)
  val format : t -> string

  (* `parseLiteral text` parses a canonical Magma V2.30 ASCII literal into `t`.

     Accepts signed arbitrary-precision integers, exact rationals `a/b`,
     booleans `true`/`false`, double-quoted strings with standard escapes,
     sequences `[ ... ]`, tuples `< ... >`, and sets `{ ... }`.

     Raises: `MathError.Error` with `Domain` on malformed input, trailing tokens, excessive nesting, or zero rational denominator. *)
  val parseLiteral : string -> t
end
