(* Fill-reducing matrix orderings (AMD, COLAMD, RCM, multilevel Nested
   Dissection), Dulmage-Mendelsohn BTF decomposition, MC64/Ruiz equilibration,
   and Davis symbolic elimination-tree analysis (`etree`, `postorder`,
   `colCounts`, `rowCounts`, `reach`, `symbolicCholesky`, `symbolicQr`).

   External equivalents: SuiteSparse `AMD`, `COLAMD`, `CSparse` (`cs_amd`,
   `cs_dmperm`, `cs_etree`, `cs_post`, `cs_counts`, `cs_reach`), `METIS`,
   HSL `MC64`, SciPy scipy.sparse.csgraph (`reverse_cuthill_mckee`,
   `maximum_bipartite_matching`), R `Matrix::amd`, `Matrix::colamd`, `Matrix::dmperm`.

   Area: Mathematics, time, and finance *)
signature SPARSE_ORDER =
sig
  (* Fill-reducing permutation ordering strategy. *)
  datatype ordering =
      Natural                  (* Identity permutation `0 .. n - 1`. *)
    | Rcm                      (* Reverse Cuthill-McKee bandwidth and profile reduction. *)
    | Amd                      (* Amestoy-Davis-Duff Approximate Minimum Degree on `A + A^T`. *)
    | Colamd                   (* Davis-Gilbert-Larimore-Ng column ordering on `A`. *)
    | NestedDissection         (* Multilevel HEM and Fiduccia-Mattheyses Nested Dissection. *)
    | UserPerm of int vector   (* Caller-supplied permutation vector. *)

  (* ---- Fill-Reducing Orderings ---- *)

  (* `amdOrder a` computes an Approximate Minimum Degree fill-reducing permutation of `A + A^T`.

     Uses the Amestoy-Davis-Duff quotient graph with dense variable isolation,
     supervariable detection, mass elimination, aggressive element absorption,
     and assembly-tree postordering.

     Raises: `SparseError.SparseError` (`NotSquare`) if `a` is not square. *)
  val amdOrder : 'a SparseMat.t -> int vector

  (* `colamdOrder a` computes a column minimum degree ordering for `A^T A` without forming `A^T A`.

     Operates on the bipartite row-column incidence hypergraph of `a`, isolating
     dense rows and columns and merging indistinguishable supercolumns. *)
  val colamdOrder : 'a SparseMat.t -> int vector

  (* `rcmOrder a` computes a Reverse Cuthill-McKee permutation of `A + A^T`.

     Uses a George-Liu pseudo-peripheral starting vertex and ascending-degree
     BFS per connected component, reversing each component's traversal order.

     Raises: `SparseError.SparseError` (`NotSquare`) if `a` is not square. *)
  val rcmOrder : 'a SparseMat.t -> int vector

  (* `ndOrder a` computes a multilevel Nested Dissection vertex-separator ordering of `A + A^T`.

     Coarsens via Heavy-Edge Matching, computes a bipartite Koenig vertex
     separator, refines via Fiduccia-Mattheyses passes, and orders leaves with AMD.

     Raises: `SparseError.SparseError` (`NotSquare`) if `a` is not square. *)
  val ndOrder : 'a SparseMat.t -> int vector

  (* `computeOrder ord a` computes or validates the column permutation specified by `ord`.

     Raises: `SparseError.SparseError` (`NotSquare`, `DimensionMismatch`, `IndexOutOfBounds`, or `InvalidOption`). *)
  val computeOrder : ordering -> 'a SparseMat.t -> int vector

  (* ---- Dulmage-Mendelsohn & Equilibration ---- *)

  (* `dmperm a` computes the Dulmage-Mendelsohn block-triangular form of `a`.

     Uses Hopcroft-Karp maximum bipartite matching, alternating-path BFS into
     coarse blocks `C_1`, `C_2`, `C_3`, and Tarjan SCC on `C_2`. *)
  val dmperm : 'a SparseMat.t -> {
    rowPerm : int vector,
    colPerm : int vector,
    rowBlocks : int vector,
    colBlocks : int vector,
    coarseRow : int vector,
    coarseCol : int vector,
    structuralRank : int
  }

  (* `equilibrateRuiz opts a` computes iterative l-inf row and column scaling `D_r * A * D_c`.

     Preserves symmetry (`rowScale = colScale`) when `symmetric = true`.

     Raises: `SparseError.SparseError` (`InvalidOption`, `NotSquare`, `InvalidDtype`, or `NonFiniteInput`). *)
  val equilibrateRuiz : {maxSweeps : int, tol : real, symmetric : bool} -> 'a SparseMat.t -> {
    rowScale : Tensor.f64,
    colScale : Tensor.f64,
    scaled : 'a SparseMat.t
  }

  (* `equilibrateMc64 a` computes MC64-style max-product bipartite matching and dual scaling.

     Finds a maximum-cardinality matching maximizing the product of matched
     magnitudes and dual potentials scaling matched entries to unit modulus.

     Raises: `SparseError.SparseError` (`InvalidDtype` or `NonFiniteInput`). *)
  val equilibrateMc64 : 'a SparseMat.t -> {
    rowScale : Tensor.f64,
    colScale : Tensor.f64,
    colPerm : int vector,
    matched : int,
    scaled : 'a SparseMat.t
  }

  (* ---- Elimination Trees, Counts, Reach & Symbolic Analysis ---- *)

  (* `etree {ata} a` computes the elimination tree parent vector (`~1` for roots).

     When `ata = false`, analyzes the upper triangle of square `a`; when
     `ata = true`, computes the column elimination tree of `A^T A`.

     Raises: `SparseError.SparseError` (`NotSquare`) if `ata = false` and `a` is not square. *)
  val etree : {ata : bool} -> 'a SparseMat.t -> int vector

  (* `ataEtree a` computes the column elimination tree of `A^T A` without forming `A^T A`. *)
  val ataEtree : 'a SparseMat.t -> int vector

  (* `postorder parent` computes a postorder permutation of elimination forest `parent`.

     Raises: `SparseError.SparseError` (`IndexOutOfBounds` or `InvalidOption`) if `parent` is out of range or cyclic. *)
  val postorder : int vector -> int vector

  (* `colCounts {ata} (a, parent, post)` computes Gilbert-Ng-Peyton factor column nonzero counts.

     Raises: `SparseError.SparseError` (`NotSquare`, `DimensionMismatch`, `IndexOutOfBounds`, or `InvalidOption`). *)
  val colCounts : {ata : bool} -> 'a SparseMat.t * int vector * int vector -> int vector

  (* `rowCounts (a, parent, post)` computes Cholesky factor row nonzero counts for square `a`.

     Raises: `SparseError.SparseError` (`NotSquare`, `DimensionMismatch`, `IndexOutOfBounds`, or `InvalidOption`). *)
  val rowCounts : 'a SparseMat.t * int vector * int vector -> int vector

  (* `reach {lower, rhsCols, pinv}` computes the topological reach of `rhsCols` in `lower`.

     Returns reachable row indices ordered so dependencies precede dependents
     for sparse forward substitution.

     Raises: `SparseError.SparseError` (`DimensionMismatch` or `IndexOutOfBounds`). *)
  val reach : {lower : 'a SparseMat.t, rhsCols : int vector, pinv : int vector option} -> int vector

  (* `symbolicCholesky ord a` performs symbolic Cholesky analysis of `A + A^T` under `ord`.

     Raises: `SparseError.SparseError` (`NotSquare`, `FillLimitExceeded`, or invalid ordering errors). *)
  val symbolicCholesky : ordering -> 'a SparseMat.t -> {
    perm : int vector,
    invPerm : int vector,
    parent : int vector,
    post : int vector,
    colCounts : int vector,
    nnzL : int
  }

  (* `symbolicQr ord a` performs symbolic Householder QR analysis of `A` under column ordering `ord`.

     Raises: `SparseError.SparseError` (`FillLimitExceeded` or invalid ordering errors). *)
  val symbolicQr : ordering -> 'a SparseMat.t -> {
    colPerm : int vector,
    parent : int vector,
    post : int vector,
    colCounts : int vector,
    leftmost : int vector,
    nnzR : int,
    nnzV : int
  }

  (* ---- Structural Metrics & Permutation Utilities ---- *)

  (* `bandwidth a` returns `{lower, upper, maxBw}` diagonal bandwidths of `a`. *)
  val bandwidth : 'a SparseMat.t -> {lower : int, upper : int, maxBw : int}

  (* `profile a` returns the symmetric envelope profile sum of `A + A^T` as `IntInf.int`. *)
  val profile : 'a SparseMat.t -> IntInf.int

  (* `invertPerm perm` returns the inverse permutation of `perm`.

     Raises: `SparseError.SparseError` (`IndexOutOfBounds` or `InvalidOption`) if `perm` is not a valid permutation. *)
  val invertPerm : int vector -> int vector

  (* `isValidPerm (n, perm)` returns `true` iff `perm` is a bijection on `0 .. n - 1`. *)
  val isValidPerm : int * int vector -> bool
end
