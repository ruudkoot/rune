(* Explicit resource budgets for polyhedral double description, lattice
   enumeration, Hilbert bases, and MILP branch-and-bound. *)

(* PolytopeBudget: resource ceilings for `lib/math/polytope`.

   Implements: POLYTOPE_BUDGET *)
structure PolytopeBudget :> POLYTOPE_BUDGET =
struct
  type t = {
    math : MathBudget.t,
    maxVertices : int,
    maxFacets : int,
    maxLatticePoints : int,
    maxHilbertBasis : int,
    maxBranchNodes : int
  }

  val default : t = {
    math = MathBudget.default,
    maxVertices = 4096,
    maxFacets = 4096,
    maxLatticePoints = 50000,
    maxHilbertBasis = 4096,
    maxBranchNodes = 100000
  }

  val strict16MiB : t = {
    math = MathBudget.strict16MiB,
    maxVertices = 512,
    maxFacets = 512,
    maxLatticePoints = 4096,
    maxHilbertBasis = 512,
    maxBranchNodes = 5000
  }

  fun validate (b : t, oper : string) : unit =
    if #maxVertices b < 0 orelse #maxFacets b < 0
       orelse #maxLatticePoints b < 0 orelse #maxHilbertBasis b < 0
       orelse #maxBranchNodes b < 0 then
      MathError.raiseError (MathError.Domain, oper, "polytope budget fields must be non-negative")
    else ()

  fun checkVertices (b : t, oper : string, n : int) : unit =
    if n > #maxVertices b then
      MathError.raiseError
        (MathError.Budget, oper,
         "vertex/ray count " ^ Int.toString n ^ " exceeds maxVertices " ^ Int.toString (#maxVertices b))
    else ()

  fun checkFacets (b : t, oper : string, n : int) : unit =
    if n > #maxFacets b then
      MathError.raiseError
        (MathError.Budget, oper,
         "facet count " ^ Int.toString n ^ " exceeds maxFacets " ^ Int.toString (#maxFacets b))
    else ()

  fun checkLatticePoints (b : t, oper : string, n : int) : unit =
    if n > #maxLatticePoints b then
      MathError.raiseError
        (MathError.Budget, oper,
         "lattice point count " ^ Int.toString n ^ " exceeds maxLatticePoints " ^ Int.toString (#maxLatticePoints b))
    else ()

  fun checkHilbertBasis (b : t, oper : string, n : int) : unit =
    if n > #maxHilbertBasis b then
      MathError.raiseError
        (MathError.Budget, oper,
         "Hilbert basis size " ^ Int.toString n ^ " exceeds maxHilbertBasis " ^ Int.toString (#maxHilbertBasis b))
    else ()

  fun checkBranchNodes (b : t, oper : string, n : int) : unit =
    if n > #maxBranchNodes b then
      MathError.raiseError
        (MathError.Budget, oper,
         "branch-and-bound nodes " ^ Int.toString n ^ " exceeds maxBranchNodes " ^ Int.toString (#maxBranchNodes b))
    else ()
end
