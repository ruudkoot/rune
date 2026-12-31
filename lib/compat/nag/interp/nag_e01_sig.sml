(* NAG Mark 31.1 Chapter `E01` interpolation compatibility facade covering
   1D Hermite, cubic, and monotone PCHIP splines, 2D bicubic grid splines,
   2D/3D/nD Renka modified Shepard, Clough-Tocher C1 scattered interpolation,
   and nD Radial Basis Functions.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `E01` (`e01ae`, `e01ba`, `e01be`, `e01bf`,
   `e01bg`, `e01bh`, `e01da`, `e01sa`, `e01sb`, `e01sg`, `e01sh`, `e01tg`,
   `e01th`, `e01zg`, `e01zh`, `e01zm`); `Interp1d`, `InterpGrid`,
   `InterpScattered`, `Spline`. *)
signature NAG_E01 =
sig
  (* ---- 1D Interpolation ---- *)

  (* `e01ae {nodes}` constructs an osculatory Newton-Hermite interpolant matching values and derivatives.

     Equivalents: NAG `e01ae` (`nag_1d_hermite_interp`); `Interp1d.hermite`. *)
  val e01ae : {nodes : {x : real, derivs : RealVector.vector} vector} -> Interp1d.t

  (* `nag_1d_hermite_interp args` constructs an osculatory Newton-Hermite interpolant (`e01ae`). *)
  val nag_1d_hermite_interp : {nodes : {x : real, derivs : RealVector.vector} vector} -> Interp1d.t

  (* `e01ba (xs, ys)` constructs a 1D not-a-knot cubic spline interpolant over strictly increasing `xs`.

     Equivalents: NAG `e01ba` (`nag_1d_spline_interpolant`); `Spline.fit`. *)
  val e01ba : RealVector.vector * RealVector.vector -> Spline.t

  (* `nag_1d_spline_interpolant (xs, ys)` constructs a 1D cubic spline interpolant (`e01ba`). *)
  val nag_1d_spline_interpolant : RealVector.vector * RealVector.vector -> Spline.t

  (* `e01be (xs, ys)` constructs a monotonicity-preserving PCHIP piecewise cubic Hermite interpolant.

     Equivalents: NAG `e01be` (`nag_1d_monotonic_interpolant`); `Spline.fit`. *)
  val e01be : RealVector.vector * RealVector.vector -> Spline.t

  (* `nag_1d_monotonic_interpolant (xs, ys)` constructs a monotone PCHIP interpolant (`e01be`). *)
  val nag_1d_monotonic_interpolant : RealVector.vector * RealVector.vector -> Spline.t

  (* `e01bf (s, xs)` evaluates 1D cubic/monotone spline `s` at every point in `xs`.

     Equivalents: NAG `e01bf` (`nag_1d_monotonic_eval`); `Spline.eval`. *)
  val e01bf : Spline.t * RealVector.vector -> RealVector.vector

  (* `nag_1d_monotonic_eval (s, xs)` evaluates 1D spline `s` across `xs` (`e01bf`). *)
  val nag_1d_monotonic_eval : Spline.t * RealVector.vector -> RealVector.vector

  (* `e01bg (s, xs)` evaluates values and first derivatives of 1D spline `s` across `xs`.

     Equivalents: NAG `e01bg` (`nag_1d_monotonic_deriv`); `Spline.eval`, `Spline.deriv`. *)
  val e01bg : Spline.t * RealVector.vector -> {values : RealVector.vector, derivs : RealVector.vector}

  (* `nag_1d_monotonic_deriv (s, xs)` evaluates values and derivatives of `s` (`e01bg`). *)
  val nag_1d_monotonic_deriv : Spline.t * RealVector.vector -> {values : RealVector.vector, derivs : RealVector.vector}

  (* `e01bh (s, a, b)` computes the exact definite integral of 1D spline `s` from `a` to `b`.

     Equivalents: NAG `e01bh` (`nag_1d_monotonic_intg`); `Spline.integrate`. *)
  val e01bh : Spline.t * real * real -> real

  (* `nag_1d_monotonic_intg (s, a, b)` computes the definite integral of `s` (`e01bh`). *)
  val nag_1d_monotonic_intg : Spline.t * real * real -> real

  (* ---- 2D Gridded Interpolation ---- *)

  (* `e01da {xs, ys, zs}` constructs a 2D C2 bicubic spline interpolant on rectangular grid `xs x ys`.

     Equivalents: NAG `e01da` (`nag_2d_spline_interpolant`); `InterpGrid.bicubic`. *)
  val e01da : {xs : RealVector.vector, ys : RealVector.vector, zs : Tensor.f64} -> InterpGrid.t

  (* `nag_2d_spline_interpolant args` constructs a 2D bicubic spline on a rectangular grid (`e01da`). *)
  val nag_2d_spline_interpolant : {xs : RealVector.vector, ys : RealVector.vector, zs : Tensor.f64} -> InterpGrid.t

  (* ---- 2D, 3D, and nD Scattered Interpolation ---- *)

  (* `e01sa {xs, ys, fs}` constructs a 2D C1 triangulation-based Clough-Tocher interpolant on scattered data.

     Equivalents: NAG `e01sa` (`nag_2d_scat_interpolant`); `InterpScattered.cloughTocher2d`. *)
  val e01sa : {xs : RealVector.vector, ys : RealVector.vector, fs : RealVector.vector} -> InterpScattered.t

  (* `nag_2d_scat_interpolant args` constructs a 2D C1 scattered interpolant (`e01sa`). *)
  val nag_2d_scat_interpolant : {xs : RealVector.vector, ys : RealVector.vector, fs : RealVector.vector} -> InterpScattered.t

  (* `e01sb (s, x, y)` evaluates 2D scattered interpolant `s` at `(x, y)`.

     Equivalents: NAG `e01sb` (`nag_2d_scat_eval`); `InterpScattered.eval`. *)
  val e01sb : InterpScattered.t * real * real -> real

  (* `nag_2d_scat_eval (s, x, y)` evaluates 2D scattered interpolant `s` at `(x, y)` (`e01sb`). *)
  val nag_2d_scat_eval : InterpScattered.t * real * real -> real

  (* `e01sg {xs, ys, fs, nq, nw}` constructs a 2D Renka modified quadratic Shepard interpolant.

     Equivalents: NAG `e01sg` (`nag_2d_shep_interp`); `InterpScattered.shepard`. *)
  val e01sg : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    fs : RealVector.vector,
    nq : int option,
    nw : int option
  } -> InterpScattered.t

  (* `nag_2d_shep_interp args` constructs a 2D Renka modified Shepard interpolant (`e01sg`). *)
  val nag_2d_shep_interp : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    fs : RealVector.vector,
    nq : int option,
    nw : int option
  } -> InterpScattered.t

  (* `e01sh (s, x, y)` evaluates 2D Shepard interpolant `s` and its partial derivatives `(qx, qy)` at `(x, y)`.

     Equivalents: NAG `e01sh` (`nag_2d_shep_eval`); `InterpScattered.eval`, `InterpScattered.grad`. *)
  val e01sh : InterpScattered.t * real * real -> {value : real, qx : real, qy : real}

  (* `nag_2d_shep_eval (s, x, y)` evaluates 2D Shepard value and gradient (`e01sh`). *)
  val nag_2d_shep_eval : InterpScattered.t * real * real -> {value : real, qx : real, qy : real}

  (* `e01tg {xs, ys, zs, fs, nq, nw}` constructs a 3D Renka modified quadratic Shepard interpolant.

     Equivalents: NAG `e01tg` (`nag_3d_shep_interp`); `InterpScattered.shepard`. *)
  val e01tg : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    zs : RealVector.vector,
    fs : RealVector.vector,
    nq : int option,
    nw : int option
  } -> InterpScattered.t

  (* `nag_3d_shep_interp args` constructs a 3D Renka modified Shepard interpolant (`e01tg`). *)
  val nag_3d_shep_interp : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    zs : RealVector.vector,
    fs : RealVector.vector,
    nq : int option,
    nw : int option
  } -> InterpScattered.t

  (* `e01th (s, x, y, z)` evaluates 3D Shepard interpolant `s` and its partial derivatives `(qx, qy, qz)` at `(x, y, z)`.

     Equivalents: NAG `e01th` (`nag_3d_shep_eval`); `InterpScattered.eval`, `InterpScattered.grad`. *)
  val e01th : InterpScattered.t * real * real * real -> {value : real, qx : real, qy : real, qz : real}

  (* `nag_3d_shep_eval (s, x, y, z)` evaluates 3D Shepard value and gradient (`e01th`). *)
  val nag_3d_shep_eval : InterpScattered.t * real * real * real -> {value : real, qx : real, qy : real, qz : real}

  (* `e01zg {points, values, nq, nw}` constructs an n-dimensional Renka modified quadratic Shepard interpolant.

     Equivalents: NAG `e01zg` (`nag_nd_shep_interp`); `InterpScattered.shepard`. *)
  val e01zg : {
    points : Tensor.f64,
    values : RealVector.vector,
    nq : int option,
    nw : int option
  } -> InterpScattered.t

  (* `nag_nd_shep_interp args` constructs an nD Renka modified Shepard interpolant (`e01zg`). *)
  val nag_nd_shep_interp : {
    points : Tensor.f64,
    values : RealVector.vector,
    nq : int option,
    nw : int option
  } -> InterpScattered.t

  (* `e01zh (s, point)` evaluates nD Shepard interpolant `s` and its analytical gradient at `point`.

     Equivalents: NAG `e01zh` (`nag_nd_shep_eval`); `InterpScattered.eval`, `InterpScattered.grad`. *)
  val e01zh : InterpScattered.t * RealVector.vector -> {value : real, grad : RealVector.vector}

  (* `nag_nd_shep_eval (s, point)` evaluates nD Shepard value and gradient (`e01zh`). *)
  val nag_nd_shep_eval : InterpScattered.t * RealVector.vector -> {value : real, grad : RealVector.vector}

  (* `e01zm {points, values, kernel, polyDegree, smoothing}` constructs an nD Radial Basis Function interpolant.

     Equivalents: NAG `e01zm` (`nag_nd_rbf_interp`); `InterpScattered.rbf`. *)
  val e01zm : {
    points : Tensor.f64,
    values : RealVector.vector,
    kernel : InterpScattered.rbf_kernel,
    polyDegree : int option,
    smoothing : real
  } -> InterpScattered.t

  (* `nag_nd_rbf_interp args` constructs an nD RBF interpolant (`e01zm`). *)
  val nag_nd_rbf_interp : {
    points : Tensor.f64,
    values : RealVector.vector,
    kernel : InterpScattered.rbf_kernel,
    polyDegree : int option,
    smoothing : real
  } -> InterpScattered.t
end
