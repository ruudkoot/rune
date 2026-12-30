(* Typed Magma V2.30 resolution graph and splice diagram facade (`H125`:
   `GrphRes`, `GrphSpl`), wrapping `RES_GRAPH`.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H125 (`GrphRes`, `GrphSpl`). *)
signature MAGMA_GRPH_RES =
sig
  (* ---- Types ---- *)

  (* Algebraic geometry resource budget matching `SCHEME_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAmbientDim : int,
    maxDegree : int,
    maxBasisSize : int,
    maxBlowupSteps : int,
    maxTwistRange : int,
    maxPoints : int,
    maxPrecisionBits : int,
    maxQuadratureNodes : int,
    maxFanCones : int
  }

  (* Dual resolution graph handle (`RES_GRAPH.res_graph`, refined via `where type`). *)
  type grph_res

  (* Eisenbud-Neumann splice diagram handle (`RES_GRAPH.splice_diagram`, refined via `where type`). *)
  type grph_spl

  (* ---- Resolution graphs ---- *)

  (* `ResolutionGraph (bdg, ac, args)` resolves bivariate plane singularity `poly(x, y) = 0` at the origin.

     Equivalents: Magma V2.30 H125 `ResolutionGraph`. *)
  val ResolutionGraph :
      budget * 'a AlgClosure.closure * {poly : 'a MPoly.mpoly, xVar : int, yVar : int}
      -> ('a AlgClosure.closure * grph_res, 'a GroebnerCtx.poly list) MathError.decision

  (* `ResolutionGraphFromNewtonPolygon (bdg, np)` builds the resolution graph of Newton polygon `np`.

     Equivalents: Magma V2.30 H125 `ResolutionGraph(N)`. *)
  val ResolutionGraphFromNewtonPolygon : budget * NewtonPoly.polygon -> grph_res

  (* `Selfintersections g` returns `[E_0^2, ..., E_{n-1}^2]` for resolution graph `g`.

     Equivalents: Magma V2.30 H125 `Selfintersections`. *)
  val Selfintersections : grph_res -> int vector

  (* `Multiplicities g` returns the total-transform multiplicities of `g`.

     Equivalents: Magma V2.30 H125 `Multiplicities`. *)
  val Multiplicities : grph_res -> int vector

  (* `CanonicalClass g` returns the canonical divisor multiplicities of `g`.

     Equivalents: Magma V2.30 H125 `CanonicalClass`. *)
  val CanonicalClass : grph_res -> int vector

  (* `CartanMatrix g` returns the intersection matrix `(E_i . E_j)` of `g`.

     Equivalents: Magma V2.30 H125 `CartanMatrix`. *)
  val CartanMatrix : grph_res -> IntMat.t

  (* `DeltaInvariant g` returns the local delta-invariant of `g`. *)
  val DeltaInvariant : grph_res -> int

  (* `MilnorNumber g` returns the local Milnor number of `g`. *)
  val MilnorNumber : grph_res -> int

  (* `IsMinimal g` returns `true` iff `g` is minimal normal crossings.

     Equivalents: Magma V2.30 H125 `IsMinimal`. *)
  val IsMinimal : grph_res -> bool

  (* `MakeMinimal g` contracts all superfluous `(-1)`-vertices of `g`.

     Equivalents: Magma V2.30 H125 `MakeMinimal`. *)
  val MakeMinimal : grph_res -> grph_res

  (* `BlowupVertex (g, v)` blows up a free point on exceptional curve `v`.

     Equivalents: Magma V2.30 H125 `Blowup`. *)
  val BlowupVertex : grph_res * int -> grph_res

  (* `BlowupEdge (g, u, v)` blows up the intersection of exceptional curves `u` and `v`.

     Equivalents: Magma V2.30 H125 `Blowup`. *)
  val BlowupEdge : grph_res * int * int -> grph_res

  (* ---- Splice diagrams ---- *)

  (* `SpliceDiagram g` converts resolution graph `g` into its Eisenbud-Neumann splice diagram.

     Equivalents: Magma V2.30 H125 `SpliceDiagram`. *)
  val SpliceDiagram : grph_res -> grph_spl

  (* `EdgeDeterminant (s, u, v)` computes the edge determinant along edge `(u, v)` of `s`.

     Equivalents: Magma V2.30 H125 `EdgeDeterminant`. *)
  val EdgeDeterminant : grph_spl * int * int -> IntInf.int

  (* `Linking (s, u, v)` computes the linking number between vertices `u` and `v` in `s`.

     Equivalents: Magma V2.30 H125 `Linking`. *)
  val Linking : grph_spl * int * int -> IntInf.int

  (* `IsRegular s` returns `true` iff every internal edge determinant of `s` is positive.

     Equivalents: Magma V2.30 H125 `IsRegular`. *)
  val IsRegular : grph_spl -> bool
end
