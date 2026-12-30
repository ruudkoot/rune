(* Two-point nonlinear boundary-value problem (BVP) solvers: Lobatto IIIA
   collocation (`bvp4c`/6th-order), deferred-correction finite differences,
   and single/multiple shooting.

   Supports unknown scalar parameters `p`, sparse almost-block-diagonal LU
   solves via `SparseLu`, continuous residual estimation, and adaptive mesh
   refinement.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `D02` (`d02ga`, `d02gb`, `d02ha`, `d02tk`,
   `d02tv`, `d02tz`); SciPy `scipy.integrate.solve_bvp`; MATLAB `bvp4c`/`bvp5c`. *)
signature BVP =
sig
  (* ---- Order, status, options, and solution types ---- *)

  (* Collocation accuracy order for `collocate`. *)
  datatype collocation_order =
      Order4 (* 3-point Lobatto IIIA cubic Hermite collocation (4th-order `bvp4c`). *)
    | Order6 (* 4-point Lobatto IIIA quintic collocation (6th-order superconvergent). *)

  (* Termination status of a BVP solve. *)
  datatype status =
      Converged           (* Solution satisfied both boundary conditions and residual tolerances. *)
    | MaxMeshNodesReached (* Adaptive mesh refinement hit `maxMeshNodes` before meeting tolerance. *)
    | MaxIterReached      (* Nonlinear Newton or shooting iteration reached its iteration budget. *)
    | SingularSystem      (* Collocation, finite-difference, or shooting Jacobian became singular. *)

  (* Optional analytic Jacobian callbacks for `y' = rhs (x, y, p)` and `bc (ya, yb, p) = 0`. *)
  type jacobians = {
    dfdy : (real * RealVector.vector * RealVector.vector -> Tensor.f64) option,
    dfdp : (real * RealVector.vector * RealVector.vector -> Tensor.f64) option,
    dbcdya : (RealVector.vector * RealVector.vector * RealVector.vector -> Tensor.f64) option,
    dbcdyb : (RealVector.vector * RealVector.vector * RealVector.vector -> Tensor.f64) option,
    dbcdp : (RealVector.vector * RealVector.vector * RealVector.vector -> Tensor.f64) option
  }

  (* All-`NONE` Jacobian callbacks triggering automatic finite differences. *)
  val noJacobians : jacobians

  (* Configuration options for Lobatto IIIA collocation (`collocate`). *)
  type collocate_options = {
    order : collocation_order,
    tol : real,
    bcTol : real,
    maxMeshNodes : int,
    maxMeshIter : int,
    maxNewtonIter : int,
    limits : DiffEqLimits.t option
  }

  (* Configuration options for deferred-correction finite differences (`deferredCorr`). *)
  type fd_options = {
    tol : real,
    maxMeshNodes : int,
    maxCorrections : int,
    maxNewtonIter : int,
    limits : DiffEqLimits.t option
  }

  (* Configuration options for single and multiple shooting (`shooting`). *)
  type shooting_options = {
    tol : real,
    ivpMethod : Ivp.method,
    ivpRtol : real,
    ivpAtol : real,
    maxNewtonIter : int,
    limits : DiffEqLimits.t option
  }

  (* Immutable BVP solution carrying mesh nodes, nodal states, parameters, and C1 interpolant. *)
  type solution = {
    status : status,
    method : string,
    xs : RealVector.vector,
    ys : RealVector.vector vector,
    params : RealVector.vector,
    eval : real -> RealVector.vector,
    evalDeriv : real -> RealVector.vector,
    maxResidual : real,
    rmsResidual : real,
    meshIterations : int,
    newtonIterations : int
  }

  (* Default collocation options (`Order4`, `tol = 1e-6`, `bcTol = 1e-8`, `maxMeshNodes = 1000`). *)
  val defaultCollocateOptions : collocate_options

  (* Default deferred-correction FD options (`tol = 1e-6`, `maxMeshNodes = 1000`, `maxCorrections = 3`). *)
  val defaultFdOptions : fd_options

  (* Default shooting options (`tol = 1e-8`, `ivpMethod = Ivp.DOP853`, `ivpRtol = 1e-10`, `ivpAtol = 1e-12`). *)
  val defaultShootingOptions : shooting_options

  (* `statusName s` returns the canonical human-readable name of BVP status `s`. *)
  val statusName : status -> string

  (* `collocate opts prob` solves `y' = rhs (x, y, p)`, `bc (y(a), y(b), p) = 0` via Lobatto IIIA collocation.

     Uses sparse ABD LU (`SparseLu`), damped Newton, continuous residual error
     estimation, and adaptive mesh insertion/redistribution.

     Raises: `DiffEqError.Error` on invalid mesh, dimension mismatch,
     non-finite values, or exceeded `DiffEqLimits.t` bounds. *)
  val collocate : collocate_options -> {
    rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
    bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
    xs : RealVector.vector,
    yInit : RealVector.vector vector,
    pInit : RealVector.vector,
    jacobians : jacobians
  } -> solution

  (* `deferredCorr opts prob` solves a two-point BVP via trapezoidal FD with iterated deferred correction.

     Equidistributes mesh nodes from deferred-correction truncation estimates
     and solves linear or nonlinear systems with optional unknown parameters.

     Raises: `DiffEqError.Error` on invalid mesh, dimension mismatch,
     non-finite values, or exceeded resource limits. *)
  val deferredCorr : fd_options -> {
    rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
    bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
    xs : RealVector.vector,
    yInit : RealVector.vector vector,
    pInit : RealVector.vector,
    jacobians : jacobians
  } -> solution

  (* `shooting opts prob` solves a two-point BVP via single or parallel multiple shooting over `Ivp`.

     Integrates each shooting subinterval `[xs[k], xs[k+1]]` independently and
     solves the condensed cyclic block-bidiagonal boundary system via damped
     Gauss-Newton.

     Raises: `DiffEqError.Error` on invalid shooting nodes, dimension mismatch,
     non-finite values, or exceeded resource limits. *)
  val shooting : shooting_options -> {
    rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
    bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
    xs : RealVector.vector,
    yInit : RealVector.vector vector,
    pInit : RealVector.vector
  } -> solution
end
