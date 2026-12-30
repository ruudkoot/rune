(* Embedded desingularization of plane curve singularities, dual resolution
   graphs, intersection matrices, and Eisenbud-Neumann splice diagrams.

   Combines iterated point blowups with `NewtonPoly` Puiseux branch expansions
   to compute minimal normal-crossings dual resolution graphs, self-intersections,
   multiplicities, Milnor and delta invariants, and splice diagrams.

   Area: Mathematics

   Equivalents: Magma V2.30 H125 `ResolutionGraph`, `SpliceDiagram`,
   `CartanMatrix`, `Selfintersections`, `Multiplicities`, `CanonicalClass`,
   `IsMinimal`, `MakeMinimal`, `EdgeDeterminant`, `Linking`, `IsRegular`. *)
signature RES_GRAPH =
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

  (* Algebraic curve handle matching `ALG_CURVE.curve` (refined via `where type`). *)
  type 'a curve

  (* Vertex of a dual resolution graph representing an exceptional rational curve `E_i`. *)
  type res_vertex = {
    id : int,                (* 0-based vertex index. *)
    selfIntersection : int,  (* Self-intersection number `E_i^2 <= ~1`. *)
    multiplicity : int,      (* Total-transform multiplicity `m_i >= 1` along `E_i`. *)
    canonicalMult : int,     (* Discrepancy / canonical divisor multiplicity `k_i`. *)
    strictBranches : int,    (* Number of strict-transform curve branches meeting `E_i` transversely. *)
    blowupLevel : int        (* Blowup generation at which `E_i` was introduced. *)
  }

  (* Weighted edge connecting two intersecting exceptional divisors in a resolution graph. *)
  type res_edge = {
    src : int,     (* 0-based source vertex id. *)
    dst : int,     (* 0-based destination vertex id. *)
    weight : int   (* Intersection number `E_src . E_dst >= 1`. *)
  }

  (* Immutable dual resolution graph of a plane curve singularity. *)
  type res_graph

  (* Vertex of an Eisenbud-Neumann splice diagram (node, leaf, or arrowhead branch). *)
  type splice_vertex = {
    id : int,              (* 0-based splice vertex index. *)
    isNode : bool,         (* `true` iff vertex has valency `>= 3`. *)
    isArrowhead : bool,    (* `true` iff vertex represents a strict-transform branch arrowhead. *)
    multiplicity : int     (* Branch multiplicity (`1` for reduced branches). *)
  }

  (* Edge of an Eisenbud-Neumann splice diagram carrying near and far edge weights. *)
  type splice_edge = {
    src : int,         (* 0-based source splice vertex id. *)
    dst : int,         (* 0-based destination splice vertex id. *)
    nearWeight : int,  (* Weight adjacent to `src` (`det` of complementary subtree). *)
    farWeight : int    (* Weight adjacent to `dst`. *)
  }

  (* Immutable Eisenbud-Neumann splice diagram of a plane curve singularity. *)
  type splice_diagram

  (* Local Puiseux branch summary extracted via `NewtonPoly` around the origin. *)
  type 'k puiseux_summary = {
    branches : 'k NewtonPoly.puiseux_branch list,  (* Distinct Galois-orbit Puiseux branches at the singularity. *)
    deltaInvariant : int,                          (* Local delta-invariant `delta_P`. *)
    milnorNumber : int,                            (* Local Milnor number `mu_P = 2*delta_P - r + 1`. *)
    branchIntersectionMat : IntMat.t               (* Pairwise intersection matrix among local branches. *)
  }

  (* ---- Construction and embedded desingularization ---- *)

  (* `fromCurveAtPoint bdg (ac, c, pt)` resolves the singularity of plane curve `c` at `pt` over `ac`.

     Raises: `MathError.Error` with `Domain` if `c` is not a plane curve or `pt` does not lie on `c`.

     Equivalents: Magma V2.30 H125 `ResolutionGraph(C, P)`. *)
  val fromCurveAtPoint :
      budget -> 'a AlgClosure.closure * 'a curve * 'a vector
      -> ('a AlgClosure.closure * res_graph, 'a GroebnerCtx.poly list) MathError.decision

  (* `fromBivariateAtOrigin bdg (ac, args)` resolves bivariate singularity `poly(x, y) = 0` at `(0, 0)`.

     Raises: `MathError.Error` with `Domain` if `xVar`/`yVar` are invalid or `poly(0, 0) <> 0`.

     Equivalents: Magma V2.30 H125 `ResolutionGraph(f)`. *)
  val fromBivariateAtOrigin :
      budget -> 'a AlgClosure.closure * {poly : 'a MPoly.mpoly, xVar : int, yVar : int}
      -> ('a AlgClosure.closure * res_graph, 'a GroebnerCtx.poly list) MathError.decision

  (* `fromNewtonPolygon bdg np` builds the toric resolution graph determined by Newton polygon `np`.

     Equivalents: Magma V2.30 H125 `ResolutionGraph(N)`. *)
  val fromNewtonPolygon : budget -> NewtonPoly.polygon -> res_graph

  (* `fromGraphData {vertices, edges}` validates and constructs a dual resolution graph directly.

     Raises: `MathError.Error` with `Domain` on out-of-range vertex ids, duplicate edges, or non-negative self-intersections. *)
  val fromGraphData : {vertices : res_vertex list, edges : res_edge list} -> res_graph

  (* `puiseuxAnalysis bdg (ac, args)` computes Puiseux branches, delta-invariant, Milnor number, and branch intersections.

     Raises: `MathError.Error` with `Domain` or `Unsupported` in positive characteristic or invalid variables. *)
  val puiseuxAnalysis :
      budget -> 'a AlgClosure.closure * {poly : 'a MPoly.mpoly, xVar : int, yVar : int, precTerms : int}
      -> ('a AlgClosure.closure * 'a puiseux_summary, 'a GroebnerCtx.poly list) MathError.decision

  (* ---- Resolution graph inspection and manipulation ---- *)

  (* `vertices g` returns all exceptional-divisor vertices of `g` ordered by `id`.

     Equivalents: Magma V2.30 H125 `Vertices`. *)
  val vertices : res_graph -> res_vertex list

  (* `edges g` returns all intersection edges of `g`.

     Equivalents: Magma V2.30 H125 `Edges`. *)
  val edges : res_graph -> res_edge list

  (* `numVertices g` returns the number of exceptional components in `g`. *)
  val numVertices : res_graph -> int

  (* `selfIntersections g` returns the vector of self-intersection numbers `[E_0^2, ..., E_{n-1}^2]`.

     Equivalents: Magma V2.30 H125 `Selfintersections`. *)
  val selfIntersections : res_graph -> int vector

  (* `multiplicities g` returns the total-transform multiplicity vector `[m_0, ..., m_{n-1}]`.

     Equivalents: Magma V2.30 H125 `Multiplicities`. *)
  val multiplicities : res_graph -> int vector

  (* `canonicalMultiplicities g` returns the canonical divisor coefficient vector `[k_0, ..., k_{n-1}]`.

     Equivalents: Magma V2.30 H125 `CanonicalClass`. *)
  val canonicalMultiplicities : res_graph -> int vector

  (* `intersectionMatrix g` returns the symmetric negative-definite intersection matrix `(E_i . E_j)`.

     Equivalents: Magma V2.30 H125 `CartanMatrix`, `IntersectionMatrix`. *)
  val intersectionMatrix : res_graph -> IntMat.t

  (* `cartanDeterminant g` returns `det (-intersectionMatrix g)` (`1` for smooth blowup trees). *)
  val cartanDeterminant : res_graph -> IntInf.int

  (* `deltaInvariant g` computes the local delta-invariant implied by resolution graph `g`. *)
  val deltaInvariant : res_graph -> int

  (* `milnorNumber g` computes the local Milnor number `2 * deltaInvariant g - numBranches g + 1`. *)
  val milnorNumber : res_graph -> int

  (* `numBranches g` returns the total count of strict-transform curve branches attached to `g`. *)
  val numBranches : res_graph -> int

  (* `isMinimal g` returns `true` iff no `(-1)`-vertex of `g` can be contracted while keeping normal crossings.

     Equivalents: Magma V2.30 H125 `IsMinimal`. *)
  val isMinimal : res_graph -> bool

  (* `makeMinimal g` contracts all superfluous `(-1)`-vertices of `g` preserving normal crossings.

     Equivalents: Magma V2.30 H125 `MakeMinimal`. *)
  val makeMinimal : res_graph -> res_graph

  (* `isNormalCrossings g` returns `true` iff `g` is a valid simple normal-crossings tree. *)
  val isNormalCrossings : res_graph -> bool

  (* `blowupVertex (g, vId)` performs a combinatorial blowup at a free point on exceptional curve `vId`.

     Raises: `MathError.Error` with `Domain` if `vId` is out of range.

     Equivalents: Magma V2.30 H125 `Blowup`. *)
  val blowupVertex : res_graph * int -> res_graph

  (* `blowupEdge (g, srcId, dstId)` performs a combinatorial blowup at the intersection point of `srcId` and `dstId`.

     Raises: `MathError.Error` with `Domain` if `(srcId, dstId)` is not an edge of `g`.

     Equivalents: Magma V2.30 H125 `Blowup`. *)
  val blowupEdge : res_graph * int * int -> res_graph

  (* `connectGraphs (g1, g2, v1, v2)` joins two resolution graphs by an edge between `v1` in `g1` and `v2` in `g2`.

     Raises: `MathError.Error` with `Domain` if `v1` or `v2` is out of range.

     Equivalents: Magma V2.30 H125 `Connect`. *)
  val connectGraphs : res_graph * res_graph * int * int -> res_graph

  (* `equal (g1, g2)` tests structural equality of resolution graphs `g1` and `g2`. *)
  val equal : res_graph * res_graph -> bool

  (* `toString g` formats resolution graph `g` as a readable ASCII summary. *)
  val toString : res_graph -> string

  (* ---- Eisenbud-Neumann splice diagrams ---- *)

  (* `spliceDiagram g` converts dual resolution graph `g` into its Eisenbud-Neumann splice diagram.

     Raises: `MathError.Error` with `Domain` if `g` is not a negative-definite tree.

     Equivalents: Magma V2.30 H125 `SpliceDiagram`. *)
  val spliceDiagram : res_graph -> splice_diagram

  (* `spliceFromBivariate bdg (ac, args)` computes the Eisenbud-Neumann splice diagram of `poly(x, y) = 0` at `(0, 0)`.

     Equivalents: Magma V2.30 H125 `SpliceDiagram(f)`. *)
  val spliceFromBivariate :
      budget -> 'a AlgClosure.closure * {poly : 'a MPoly.mpoly, xVar : int, yVar : int}
      -> ('a AlgClosure.closure * splice_diagram, 'a GroebnerCtx.poly list) MathError.decision

  (* `spliceVertices s` returns all vertices of splice diagram `s`.

     Equivalents: Magma V2.30 H125 `Vertices`. *)
  val spliceVertices : splice_diagram -> splice_vertex list

  (* `spliceEdges s` returns all weighted edges of splice diagram `s`.

     Equivalents: Magma V2.30 H125 `Edges`. *)
  val spliceEdges : splice_diagram -> splice_edge list

  (* `edgeDeterminant (s, u, v)` computes the Eisenbud-Neumann edge determinant along edge `(u, v)`.

     Raises: `MathError.Error` with `Domain` if `(u, v)` is not an edge of `s`.

     Equivalents: Magma V2.30 H125 `EdgeDeterminant`. *)
  val edgeDeterminant : splice_diagram * int * int -> IntInf.int

  (* `linkingNumber (s, v1, v2)` computes the linking number between two vertices or arrowheads in `s`.

     Raises: `MathError.Error` with `Domain` if `v1` or `v2` is out of range.

     Equivalents: Magma V2.30 H125 `Linking`. *)
  val linkingNumber : splice_diagram * int * int -> IntInf.int

  (* `isRegularSplice s` returns `true` iff every internal edge of `s` has positive edge determinant.

     Equivalents: Magma V2.30 H125 `IsRegular`. *)
  val isRegularSplice : splice_diagram -> bool

  (* `spliceToString s` formats splice diagram `s` as a readable ASCII summary. *)
  val spliceToString : splice_diagram -> string
end
