(* Explicit resource budgets for polyhedral double description, lattice-point
   enumeration, Hilbert-basis computation, and mixed-integer linear programming.

   Area: Mathematics

   Equivalents: Magma V2.30 H156 `Polytope`, H173 `LPProcess` resource bounds. *)
signature POLYTOPE_BUDGET =
sig
  (* ---- Types ---- *)

  (* Explicit ceilings enforced by cone, polytope, polyhedron, and LP algorithms. *)
  type t = {
    math : MathBudget.t,     (* Underlying general mathematical budget. *)
    maxVertices : int,       (* Maximum vertices or extreme rays allowed during double description. *)
    maxFacets : int,         (* Maximum facets or minimal inequalities allowed during double description. *)
    maxLatticePoints : int,  (* Maximum lattice points enumerated by point or dilation queries. *)
    maxHilbertBasis : int,   (* Maximum Hilbert-basis elements or parallelepiped generators allowed. *)
    maxBranchNodes : int     (* Maximum branch-and-bound nodes explored by integer LP solvers. *)
  }

  (* ---- Standard presets ---- *)

  (* Default workstation budget for interactive convex geometry and MILP. *)
  val default : t

  (* Tight budget proven safe inside a 16 MiB fixed-heap VM. *)
  val strict16MiB : t

  (* ---- Validation and guard helpers ---- *)

  (* `validate (b, oper)` checks that every limit field of `b` is non-negative.

     Raises: `MathError.Error` with `Domain` if any budget field is negative. *)
  val validate : t * string -> unit

  (* `checkVertices (b, oper, n)` checks that vertex or ray count `n` is within `#maxVertices b`.

     Raises: `MathError.Error` with `Budget` if `n > #maxVertices b`. *)
  val checkVertices : t * string * int -> unit

  (* `checkFacets (b, oper, n)` checks that facet count `n` is within `#maxFacets b`.

     Raises: `MathError.Error` with `Budget` if `n > #maxFacets b`. *)
  val checkFacets : t * string * int -> unit

  (* `checkLatticePoints (b, oper, n)` checks that lattice-point count `n` is within `#maxLatticePoints b`.

     Raises: `MathError.Error` with `Budget` if `n > #maxLatticePoints b`. *)
  val checkLatticePoints : t * string * int -> unit

  (* `checkHilbertBasis (b, oper, n)` checks that Hilbert-basis size `n` is within `#maxHilbertBasis b`.

     Raises: `MathError.Error` with `Budget` if `n > #maxHilbertBasis b`. *)
  val checkHilbertBasis : t * string * int -> unit

  (* `checkBranchNodes (b, oper, n)` checks that branch-and-bound node count `n` is within `#maxBranchNodes b`.

     Raises: `MathError.Error` with `Budget` if `n > #maxBranchNodes b`. *)
  val checkBranchNodes : t * string * int -> unit
end
