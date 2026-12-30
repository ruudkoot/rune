(* NAG Mark 31.1 Chapter D05 integral-equation compatibility facade delegating
   to `lib/math/diffeq/IntEq`.

   Implements: NAG_D05 *)
structure NagD05 :> NAG_D05 =
struct
  fun d05aa {kernel, g, lambda, a, b, nodes, tol} =
    IntEq.fredholm2 {
      method = IntEq.ElGendiChebyshev,
      nodes = nodes,
      tol = tol,
      refine = true,
      limits = NONE
    } {kernel = kernel, g = g, lambda = lambda, a = a, b = b}
  fun nag_inteq_fredholm2_smooth prob = d05aa prob

  fun d05ab {kLower, kUpper, g, lambda, a, b, nodes, tol} =
    IntEq.fredholm2Split {
      method = IntEq.ElGendiChebyshev,
      nodes = nodes,
      tol = tol,
      refine = true,
      limits = NONE
    } {kLower = kLower, kUpper = kUpper, g = g, lambda = lambda, a = a, b = b}
  fun nag_inteq_fredholm2_split prob = d05ab prob

  fun d05ba {alpha, kernel, g, a, b, order, steps} =
    IntEq.abel2 {
      order = order,
      steps = steps,
      newtonTol = 1.0e~12,
      limits = NONE
    } {alpha = alpha, kernel = fn (x, t, y) => kernel (x, t) * y, g = g, a = a, b = b}
  fun nag_inteq_abel_weak_lin prob = d05ba prob

  fun d05bd {alpha, kernel, g, a, b, order, steps} =
    IntEq.abel1 {
      order = order,
      steps = steps,
      newtonTol = 1.0e~12,
      limits = NONE
    } {alpha = alpha, kernel = kernel, g = g, a = a, b = b}
  fun nag_inteq_abel_weak_first prob = d05bd prob

  fun d05be {alpha, kernel, g, a, b, order, steps} =
    IntEq.abel2 {
      order = order,
      steps = steps,
      newtonTol = 1.0e~12,
      limits = NONE
    } {alpha = alpha, kernel = kernel, g = g, a = a, b = b}
  fun nag_inteq_abel_weak_nonlin prob = d05be prob
end
