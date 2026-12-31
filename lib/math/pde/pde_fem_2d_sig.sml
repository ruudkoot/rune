(* 2D triangular P1 (linear) and P2 (quadratic) Lagrange finite-element method
   over Geom2dFemMesh.fem_mesh using exact Dunavant quadrature (up to degree 6),
   Dirichlet/Neumann/Robin boundary assembly matching Geom2dFemMesh.femSparsityPattern,
   and steady elliptic plus transient parabolic (Crank-Nicolson / BDF2) solvers.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `D03`/`D06` (`d06cb`); FEniCS / scikit-fem P1/P2
   triangular Lagrange FEM. *)
signature PDE_FEM_2D =
sig
  (* ---- Element order, diffusion tensor, boundary, and DOF map types ---- *)

  (* Lagrange triangular finite-element order shared with Geom2dFemMesh.fem_element_order. *)
  datatype order = datatype Geom2dFemMesh.fem_element_order

  (* 2x2 diffusion tensor `[[kxx, kxy], [kyx, kyy]]` in `-div(K grad u)`. *)
  type diffusion_tensor = {
    kxx : real,
    kxy : real,
    kyx : real,
    kyy : real
  }

  (* Boundary condition applied to boundary edges and DOFs matching a boundary marker. *)
  datatype fem_bc =
      FemDirichlet of Geom2d.point -> real
      (* Essential Dirichlet condition `u(p) = g(p)`. *)
    | FemNeumann of Geom2d.point -> real
      (* Natural Neumann flux condition `n . (K grad u) = g(p)`. *)
    | FemRobin of Geom2d.point -> {alpha : real, beta : real}
      (* Robin boundary condition `n . (K grad u) + alpha(p) * u = beta(p)`. *)

  (* Linear solver backend for assembled sparse FEM systems. *)
  datatype fem_solver =
      FemDirect   (* Direct sparse Cholesky/LU factorization (SparseDirect.solve). *)
    | FemAmgCg    (* AMG-preconditioned Conjugate Gradient for symmetric positive-definite systems. *)
    | FemAmgGmres (* AMG-preconditioned restarted GMRES for general non-symmetric systems. *)

  (* Implicit time-stepping scheme for transient parabolic 2D FEM. *)
  datatype parabolic_scheme =
      CrankNicolson (* Second-order A-stable trapezoidal rule `(M + dt/2 K) u^{n+1} = (M - dt/2 K) u^n + ...`. *)
    | Bdf2          (* Second-order L-stable BDF2 with implicit Euler startup step. *)

  (* Degree-of-freedom numbering, node coordinates, element connectivity, and CSR pattern (`d06cb`). *)
  type dof_map = {
    order : order,
    numDofs : int,
    dofCoords : Geom2d.point vector,
    dofMarkers : int vector,
    elemDofs : int vector vector,
    sparsity : Geom2dFemMesh.sparsity_pattern
  }

  (* Steady 2D elliptic FEM problem `-div(K grad u) + b . grad u + c u = f`. *)
  type elliptic_problem = {
    diffusion : Geom2d.point -> diffusion_tensor,
    convection : (Geom2d.point -> Geom2d.vec) option,
    reaction : (Geom2d.point -> real) option,
    source : Geom2d.point -> real,
    bcForMarker : int -> fem_bc option
  }

  (* Transient 2D parabolic FEM problem `rho u_t - div(K grad u) + b . grad u + c u = f(p, t)`. *)
  type parabolic_problem = {
    capacity : (Geom2d.point -> real) option,
    diffusion : Geom2d.point -> diffusion_tensor,
    convection : (Geom2d.point -> Geom2d.vec) option,
    reaction : (Geom2d.point -> real) option,
    source : Geom2d.point * real -> real,
    bcForMarker : int * real -> fem_bc option,
    u0 : Geom2d.point -> real,
    t0 : real,
    t1 : real
  }

  (* Configuration options for steady 2D FEM elliptic solves. *)
  type elliptic_options = {
    order : order,
    quadDegree : int,
    solver : fem_solver,
    tol : real,
    maxIter : int,
    limits : PdeLimits.t option
  }

  (* Configuration options for transient 2D FEM parabolic solves. *)
  type parabolic_options = {
    order : order,
    quadDegree : int,
    scheme : parabolic_scheme,
    numSteps : int,
    solver : fem_solver,
    tol : real,
    maxIter : int,
    limits : PdeLimits.t option
  }

  (* Assembled CSR stiffness matrix, mass matrix, load vector, and DOF map. *)
  type assembly = {
    dofMap : dof_map,
    stiffness : SparseMat.f64,
    mass : SparseMat.f64,
    load : Tensor.f64,
    dirichletDofs : (int * real) vector
  }

  (* Immutable 2D FEM solution with nodal values, residual, and point evaluator. *)
  type solution = {
    order : order,
    mesh : Geom2dFemMesh.fem_mesh,
    dofMap : dof_map,
    values : RealVector.vector,
    residualNorm : real,
    iterations : int,
    converged : bool,
    evalAt : Geom2d.point -> real option
  }

  (* ---- Defaults and helpers ---- *)

  (* `isotropic k` builds the isotropic 2x2 diffusion tensor `k * I`. *)
  val isotropic : real -> diffusion_tensor

  (* Default steady 2D FEM options (`P1`, `quadDegree = 6`, `FemDirect`, `tol = 1e-10`, `maxIter = 500`). *)
  val defaultEllipticOptions : elliptic_options

  (* Default transient 2D FEM options (`P1`, `quadDegree = 6`, `CrankNicolson`, `numSteps = 40`, `FemDirect`). *)
  val defaultParabolicOptions : parabolic_options

  (* ---- DOF mapping, assembly, solvers, and error norms ---- *)

  (* `buildDofMap order mesh` constructs the `P1` or `P2` DOF map matching Geom2dFemMesh.femSparsityPattern.

     Assigns vertex DOFs `0 .. nv-1` and, for `P2`, unique undirected edge-midpoint DOFs
     `nv .. nv+ne-1` in ascending lexicographic order of `(min(u, v), max(u, v))`.

     Raises: `PdeError.Error` on invalid mesh indices or exceeded `PdeLimits.default`.

     Equivalents: NAG Mark 31.1 `d06cb`. *)
  val buildDofMap : order -> Geom2dFemMesh.fem_mesh -> dof_map

  (* `assembleElliptic opts mesh prob` assembles the CSR stiffness/mass matrices and load vector of `prob`.

     Integrates element contributions using exact Dunavant triangle quadrature up to
     degree 6, applies Neumann/Robin boundary integrals, and preserves the exact CSR
     sparsity pattern of Geom2dFemMesh.femSparsityPattern.

     Raises: `PdeError.Error` on invalid mesh, quadrature degree, non-finite callbacks, or exceeded limits. *)
  val assembleElliptic : elliptic_options -> Geom2dFemMesh.fem_mesh -> elliptic_problem -> assembly

  (* `solveElliptic opts mesh prob` assembles and solves steady 2D elliptic FEM problem `prob` on `mesh`.

     Raises: `PdeError.Error` on invalid mesh, options, singular matrix, non-finite values, or limits. *)
  val solveElliptic : elliptic_options -> Geom2dFemMesh.fem_mesh -> elliptic_problem -> solution

  (* `solveParabolic opts mesh prob` integrates transient parabolic 2D FEM problem `prob` on `mesh`.

     Raises: `PdeError.Error` on invalid time span, mesh, options, singularity, or limits. *)
  val solveParabolic : parabolic_options -> Geom2dFemMesh.fem_mesh -> parabolic_problem -> solution

  (* `l2Error sol uExact` computes the exact Dunavant-integrated L2 error `||u_h - uExact||_{L2(Omega)}`.

     Raises: `PdeError.Error` on non-finite `uExact` evaluation. *)
  val l2Error : solution -> (Geom2d.point -> real) -> real

  (* `h1Error sol uExact gradExact` computes the H1 seminorm and full H1 error of `sol`.

     Returns `{l2, h1Semi, h1}` integrated with degree-6 Dunavant quadrature over all elements.

     Raises: `PdeError.Error` on non-finite callback evaluation. *)
  val h1Error : solution -> (Geom2d.point -> real) -> (Geom2d.point -> Geom2d.vec) -> {
    l2 : real,
    h1Semi : real,
    h1 : real
  }
end
