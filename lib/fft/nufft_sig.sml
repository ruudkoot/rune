(* 1-D, 2-D, and 3-D Non-Uniform Fast Fourier Transforms (Types 1, 2, and 3)
   using the FINUFFT Exponential-of-Semicircle (`ES`) spreading kernel and
   Gauss-Legendre Fourier deconvolution over unboxed `C128` and `F64` tensors.

   Type 1 (NU -> U): `f[k] = sum_j c[j] * exp(+-i * k . x[j])` for
   `k_r in [-floor(N_r / 2), ceil(N_r / 2) - 1]`.

   Type 2 (U -> NU): `c[j] = sum_k f[k] * exp(+-i * k . x[j])`.

   Type 3 (NU -> NU): `f[m] = sum_j c[j] * exp(+-i * s[m] . x[j])`.

   Equivalents: `FINUFFT` (`finufft1d1`..`3`, `finufft2d1`..`3`,
   `finufft3d1`..`3`), `NFFT3`, `pynufft`, and `FINUFFT.jl`.

   Area: Numerical computing and statistics *)
signature NUFFT =
sig
  (* Complex exponential sign convention shared across Types 1, 2, and 3. *)
  datatype sign =
      NegI (* Negative exponential `exp(-i * k . x)` (FINUFFT `isign = -1`). *)
    | PosI (* Positive exponential `exp(+i * k . x)` (FINUFFT `isign = +1`). *)

  (* Configuration record controlling target accuracy, exponential sign, grid upsampling, and resource caps. *)
  type config = {
    tol : real,
    sign : sign,
    upsampFac : real,
    limits : FftError.limits
  }

  (* Default configuration (`tol = 1.0e~9`, `sign = PosI`, `upsampFac = 2.0`, `limits = FftError.defaultLimits`).

     Example: `#sign defaultConfig = PosI andalso Real.== (#upsampFac defaultConfig, 2.0)` *)
  val defaultConfig : config

  (* `configWithTol tol` constructs a configuration with target relative tolerance `tol`, `PosI` sign, and `upsampFac = 2.0`.

     Raises: `FftError.FftError` (`FftError.InvalidArgument` or `FftError.LimitExceeded`) if `tol` is non-finite or outside `[1e~15, 1e~1]`.

     Example: `Real.== (#tol (configWithTol 1.0e~6), 1.0e~6)` *)
  val configWithTol : real -> config

  (* Opaque reusable plan for 1-D Type 1 and Type 2 NUFFT transforms over fixed non-uniform points `x` and mode count `n`. *)
  type plan1d

  (* Opaque reusable plan for 2-D Type 1 and Type 2 NUFFT transforms over fixed non-uniform points `(x, y)` and grid `(nx, ny)`. *)
  type plan2d

  (* Opaque reusable plan for 3-D Type 1 and Type 2 NUFFT transforms over fixed non-uniform points `(x, y, z)` and grid `(nx, ny, nz)`. *)
  type plan3d

  (* ---- Reusable Plans (Type 1 & Type 2, Single and Batched) ---- *)

  (* `makePlan1d cfg {x, n}` precomputes oversampled FFT plans, deconvolution weights, and kernel weights for 1-D grid size `n`.

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidLength`, `FftError.InvalidShape`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val makePlan1d : config -> {x : Tensor.f64, n : int} -> plan1d

  (* `makePlan2d cfg {x, y, nx, ny}` precomputes oversampled FFT plans, deconvolution weights, and kernel weights for 2-D grid `(nx, ny)`.

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidLength`, `FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val makePlan2d : config -> {x : Tensor.f64, y : Tensor.f64, nx : int, ny : int} -> plan2d

  (* `makePlan3d cfg {x, y, z, nx, ny, nz}` precomputes oversampled FFT plans, deconvolution weights, and kernel weights for 3-D grid `(nx, ny, nz)`.

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidLength`, `FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val makePlan3d : config -> {x : Tensor.f64, y : Tensor.f64, z : Tensor.f64, nx : int, ny : int, nz : int} -> plan3d

  (* `execPlan1d1 plan c` executes 1-D Type 1 NUFFT for strengths `c` of shape `[M]` or `[..., M]`, returning shape `[n]` or `[..., n]`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val execPlan1d1 : plan1d -> Tensor.c128 -> Tensor.c128

  (* `execPlan1d2 plan f` executes 1-D Type 2 NUFFT for uniform modes `f` of shape `[n]` or `[..., n]`, returning shape `[M]` or `[..., M]`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val execPlan1d2 : plan1d -> Tensor.c128 -> Tensor.c128

  (* `execPlan2d1 plan c` executes 2-D Type 1 NUFFT for strengths `c` of shape `[M]` or `[..., M]`, returning shape `[nx, ny]` or `[..., nx, ny]`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val execPlan2d1 : plan2d -> Tensor.c128 -> Tensor.c128

  (* `execPlan2d2 plan f` executes 2-D Type 2 NUFFT for uniform modes `f` of shape `[nx, ny]` or `[..., nx, ny]`, returning shape `[M]` or `[..., M]`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val execPlan2d2 : plan2d -> Tensor.c128 -> Tensor.c128

  (* `execPlan3d1 plan c` executes 3-D Type 1 NUFFT for strengths `c` of shape `[M]` or `[..., M]`, returning shape `[nx, ny, nz]` or `[..., nx, ny, nz]`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val execPlan3d1 : plan3d -> Tensor.c128 -> Tensor.c128

  (* `execPlan3d2 plan f` executes 3-D Type 2 NUFFT for uniform modes `f` of shape `[nx, ny, nz]` or `[..., nx, ny, nz]`, returning shape `[M]` or `[..., M]`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val execPlan3d2 : plan3d -> Tensor.c128 -> Tensor.c128

  (* ---- Direct 1-D Transforms ---- *)

  (* `nufft1d1 cfg {x, c, n}` computes the 1-D Type 1 NUFFT of strengths `c` at points `x` onto `n` uniform modes.

     Equivalents: `finufft.nufft1d1`

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidLength`, `FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val nufft1d1 : config -> {x : Tensor.f64, c : Tensor.c128, n : int} -> Tensor.c128

  (* `nufft1d2 cfg {x, f}` evaluates the 1-D Type 2 NUFFT of uniform modes `f` at non-uniform points `x`.

     Equivalents: `finufft.nufft1d2`

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidLength`, `FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val nufft1d2 : config -> {x : Tensor.f64, f : Tensor.c128} -> Tensor.c128

  (* `nufft1d3 cfg {x, c, s}` computes the 1-D Type 3 NUFFT from non-uniform sources `x` with strengths `c` to targets `s`.

     Equivalents: `finufft.nufft1d3`

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val nufft1d3 : config -> {x : Tensor.f64, c : Tensor.c128, s : Tensor.f64} -> Tensor.c128

  (* ---- Direct 2-D Transforms ---- *)

  (* `nufft2d1 cfg {x, y, c, nx, ny}` computes the 2-D Type 1 NUFFT of strengths `c` at points `(x, y)` onto `(nx, ny)` uniform modes.

     Equivalents: `finufft.nufft2d1`

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidLength`, `FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val nufft2d1 : config -> {x : Tensor.f64, y : Tensor.f64, c : Tensor.c128, nx : int, ny : int} -> Tensor.c128

  (* `nufft2d2 cfg {x, y, f}` evaluates the 2-D Type 2 NUFFT of uniform modes `f` at non-uniform points `(x, y)`.

     Equivalents: `finufft.nufft2d2`

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidLength`, `FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val nufft2d2 : config -> {x : Tensor.f64, y : Tensor.f64, f : Tensor.c128} -> Tensor.c128

  (* `nufft2d3 cfg {x, y, c, s, t}` computes the 2-D Type 3 NUFFT from non-uniform `(x, y)` with strengths `c` to targets `(s, t)`.

     Equivalents: `finufft.nufft2d3`

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val nufft2d3 : config -> {x : Tensor.f64, y : Tensor.f64, c : Tensor.c128, s : Tensor.f64, t : Tensor.f64} -> Tensor.c128

  (* ---- Direct 3-D Transforms ---- *)

  (* `nufft3d1 cfg {x, y, z, c, nx, ny, nz}` computes the 3-D Type 1 NUFFT of strengths `c` at points `(x, y, z)` onto `(nx, ny, nz)` modes.

     Equivalents: `finufft.nufft3d1`

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidLength`, `FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val nufft3d1 : config -> {x : Tensor.f64, y : Tensor.f64, z : Tensor.f64, c : Tensor.c128, nx : int, ny : int, nz : int} -> Tensor.c128

  (* `nufft3d2 cfg {x, y, z, f}` evaluates the 3-D Type 2 NUFFT of uniform modes `f` at non-uniform points `(x, y, z)`.

     Equivalents: `finufft.nufft3d2`

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidLength`, `FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val nufft3d2 : config -> {x : Tensor.f64, y : Tensor.f64, z : Tensor.f64, f : Tensor.c128} -> Tensor.c128

  (* `nufft3d3 cfg {x, y, z, c, s, t, u}` computes the 3-D Type 3 NUFFT from non-uniform `(x, y, z)` with strengths `c` to targets `(s, t, u)`.

     Equivalents: `finufft.nufft3d3`

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val nufft3d3 : config -> {x : Tensor.f64, y : Tensor.f64, z : Tensor.f64, c : Tensor.c128, s : Tensor.f64, t : Tensor.f64, u : Tensor.f64} -> Tensor.c128
end
