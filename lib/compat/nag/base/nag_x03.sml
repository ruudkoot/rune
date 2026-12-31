(* NAG Mark 31.1 Chapter X03 extended-precision inner products compatibility
   facade.

   Implements: NAG_X03 *)
structure NagX03 :> NAG_X03 =
struct
  val x03aa = DotAcc.dot2
  val nag_real_inner_prod = DotAcc.dot2
  val x03aaAdd = DotAcc.dotAdd2
  val nag_real_inner_prod_add = DotAcc.dotAdd2
  val x03aaExact = DotAcc.dotExact
  val nag_real_inner_prod_exact = DotAcc.dotExact
  val x03aaK = DotAcc.dotK
  val nag_real_sum_exact = DotAcc.sumExact

  val x03ab = DotAcc.complexDot2
  val nag_complex_inner_prod = DotAcc.complexDot2
  val x03abConj = DotAcc.complexDotConj2
  val nag_complex_inner_prod_conj = DotAcc.complexDotConj2
  val x03abExact = DotAcc.complexDotExact
  val nag_complex_inner_prod_exact = DotAcc.complexDotExact
end
