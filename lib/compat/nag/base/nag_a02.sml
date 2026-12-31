(* NAG Mark 31.1 Chapter A02 complex arithmetic compatibility facade.

   Implements: NAG_A02 *)
structure NagA02 :> NAG_A02 =
struct
  type complex = Complex.t

  val a02aa = Complex.sqrt
  val a02ab = Complex.abs
  val a02ac = Complex.divide

  val nag_complex_sqrt = Complex.sqrt
  val nag_complex_abs = Complex.abs
  val nag_complex_divide = Complex.divide
  val nag_complex_expm1 = Complex.expm1
  val nag_complex_log1p = Complex.log1p
  val nag_complex_hypot = Complex.hypot
end
