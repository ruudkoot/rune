(* Integral equation solvers: linear nonsingular Fredholm 2nd-kind (smooth and
   split kernels), linear and nonlinear Volterra 1st- and 2nd-kind, and
   weakly-singular Abel 1st- and 2nd-kind via Lubich fractional BDF.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `D05` (`d05aa`, `d05ab`, `d05ba`, `d05bd`,
   `d05be`); El-Gendi (1969); Brunner (2004); Lubich (1985, 1986, 1987). *)
signature INT_EQ =
sig
  (* ---- Method selectors and result types ---- *)

  (* Quadrature discretization method for linear Fredholm 2nd-kind equations. *)
  datatype fredholm_method =
      ElGendiChebyshev     (* Clenshaw-Curtis / Chebyshev expansion discretization with Clenshaw evaluation. *)
    | NystromGaussLegendre (* Gauss-Legendre Nystrom discretization with natural kernel interpolation. *)

  (* Discretization method for Volterra 2nd-kind integral equations. *)
  datatype volterra_method =
      VolterraGregory of int     (* Order-p (`2 <= p <= 5`) Gregory endpoint-corrected block quadrature. *)
    | VolterraCollocation of int (* m-stage (`1 <= m <= 5`) Brunner Gauss/Radau piecewise collocation. *)

  (* Immutable solution record returned by all 1D integral equation solvers. *)
  type solution = {
    method : string,
    xs : RealVector.vector,
    ys : RealVector.vector,
    eval : real -> real,
    maxResidual : real,
    nodes : int,
    converged : bool
  }

  (* Configuration options for Fredholm 2nd-kind solvers (`fredholm2`, `fredholm2Split`). *)
  type fredholm_options = {
    method : fredholm_method,
    nodes : int,
    tol : real,
    refine : bool,
    limits : DiffEqLimits.t option
  }

  (* Configuration options for Volterra 1st- and 2nd-kind solvers (`volterra1`, `volterra2`). *)
  type volterra_options = {
    method : volterra_method,
    steps : int,
    newtonTol : real,
    limits : DiffEqLimits.t option
  }

  (* Configuration options for weakly-singular Abel solvers (`abel1`, `abel2`). *)
  type abel_options = {
    order : int,
    steps : int,
    newtonTol : real,
    limits : DiffEqLimits.t option
  }

  (* Default Fredholm options (`ElGendiChebyshev`, `nodes = 33`, `tol = 1e-10`, `refine = true`). *)
  val defaultFredholmOptions : fredholm_options

  (* Default Volterra options (`VolterraCollocation 2`, `steps = 64`, `newtonTol = 1e-12`). *)
  val defaultVolterraOptions : volterra_options

  (* Default Abel options (`order = 4`, `steps = 64`, `newtonTol = 1e-12`). *)
  val defaultAbelOptions : abel_options

  (* `fredholm2 opts prob` solves `y(x) - lambda * integral_a^b k(x, t) y(t) dt = g(x)` on `[a, b]`.

     Uses El-Gendi Chebyshev or Nystrom Gauss-Legendre with optional Atkinson
     iterative refinement and residual verification.

     Raises: `DiffEqError.Error` on invalid interval, singular Fredholm
     operator, non-finite inputs, or exceeded `DiffEqLimits.t` bounds. *)
  val fredholm2 : fredholm_options -> {
    kernel : real * real -> real,
    g : real -> real,
    lambda : real,
    a : real,
    b : real
  } -> solution

  (* `fredholm2Split opts prob` solves Fredholm 2nd-kind with split kernel `kLower` (`t <= x`) and `kUpper` (`t > x`).

     Uses El-Gendi forward and backward Chebyshev integration matrices to
     preserve spectral accuracy across Green-function derivative jumps along
     the diagonal `t = x`.

     Raises: `DiffEqError.Error` on invalid interval, singular operator,
     non-finite inputs, or exceeded resource limits. *)
  val fredholm2Split : fredholm_options -> {
    kLower : real * real -> real,
    kUpper : real * real -> real,
    g : real -> real,
    lambda : real,
    a : real,
    b : real
  } -> solution

  (* `volterra2 opts prob` solves nonlinear Volterra 2nd-kind `y(x) = g(x) + integral_a^x k(x, t, y(t)) dt` on `[a, b]`.

     Supports Gregory endpoint-corrected quadrature and Brunner collocation
     with Newton iteration for nonlinear kernels.

     Raises: `DiffEqError.Error` on invalid interval, invalid order/stages,
     Newton failure, non-finite values, or exceeded limits. *)
  val volterra2 : volterra_options -> {
    kernel : real * real * real -> real,
    g : real -> real,
    a : real,
    b : real
  } -> solution

  (* `volterra1 opts prob` solves linear Volterra 1st-kind `integral_a^x k(x, t) y(t) dt = g(x)` on `[a, b]`.

     Uses A-stable Brunner Radau collocation requiring `k(x, x) <> 0` and
     `g(a) = 0`.

     Raises: `DiffEqError.Error` if `k(x, x) = 0`, `|g(a)|` is inconsistent,
     or options/limits are invalid. *)
  val volterra1 : volterra_options -> {
    kernel : real * real -> real,
    g : real -> real,
    a : real,
    b : real
  } -> solution

  (* `abel2 opts prob` solves weakly-singular Abel 2nd-kind `y(x) = g(x) + integral_a^x (x - t)^(-alpha) k(x, t, y(t)) dt`.

     Uses Lubich fractional linear multistep BDF convolution quadrature of
     order `2 <= order <= 6` with exact starting weights and Newton solves for
     nonlinear kernels (`0 < alpha < 1`).

     Raises: `DiffEqError.Error` if `alpha` is outside `(0, 1)`, `order` is
     outside `[2, 6]`, Newton fails, or limits are exceeded. *)
  val abel2 : abel_options -> {
    alpha : real,
    kernel : real * real * real -> real,
    g : real -> real,
    a : real,
    b : real
  } -> solution

  (* `abel1 opts prob` solves weakly-singular Abel 1st-kind `integral_a^x (x - t)^(-alpha) k(x, t) y(t) dt = g(x)`.

     Uses zero-stable Lubich fractional BDF convolution quadrature (`2 <= order
     <= 6`) with open-at-origin starting weights (`0 < alpha < 1`, `k(x, x) <> 0`).

     Raises: `DiffEqError.Error` if `alpha` is outside `(0, 1)`, `k(x, x) = 0`,
     `order` is outside `[2, 6]`, or limits are exceeded. *)
  val abel1 : abel_options -> {
    alpha : real,
    kernel : real * real -> real,
    g : real -> real,
    a : real,
    b : real
  } -> solution
end
