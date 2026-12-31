(* NAG Mark 31.1 Chapter `A02` complex arithmetic compatibility facade.

   Shallow delegation over `Complex` exposing canonical NAG `A02` short names
   and descriptive long-name aliases.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `A02` (`a02aa`, `a02ab`, `a02ac`), `S01`
   (`s01ba`, `s01ea`). *)
signature NAG_A02 =
sig
  (* Complex number in rectangular Cartesian form (`Complex.t`). *)
  type complex = Complex.t

  (* ---- Canonical short names ---- *)

  (* `a02aa z` computes the principal complex square root of `z` with non-negative real part.

     Equivalents: NAG `a02aa` (`nag_complex_sqrt`); `Complex.sqrt`. *)
  val a02aa : complex -> complex

  (* `a02ab z` computes the overflow-safe complex modulus `sqrt(re^2 + im^2)`.

     Equivalents: NAG `a02ab` (`nag_complex_abs`); `Complex.abs`. *)
  val a02ab : complex -> real

  (* `a02ac (z, w)` computes the overflow-safe complex quotient `z / w` via scaled Smith division.

     Equivalents: NAG `a02ac` (`nag_complex_divide`); `Complex.divide`. *)
  val a02ac : complex * complex -> complex

  (* ---- Descriptive long-name aliases ---- *)

  (* `nag_complex_sqrt z` computes the principal complex square root of `z` (`a02aa`).

     Equivalents: NAG `a02aa` (`nag_complex_sqrt`); `Complex.sqrt`. *)
  val nag_complex_sqrt : complex -> complex

  (* `nag_complex_abs z` computes the overflow-safe complex modulus of `z` (`a02ab`).

     Equivalents: NAG `a02ab` (`nag_complex_abs`); `Complex.abs`. *)
  val nag_complex_abs : complex -> real

  (* `nag_complex_divide (z, w)` computes the overflow-safe complex quotient `z / w` (`a02ac`).

     Equivalents: NAG `a02ac` (`nag_complex_divide`); `Complex.divide`. *)
  val nag_complex_divide : complex * complex -> complex

  (* `nag_complex_expm1 z` computes `exp(z) - 1` accurately for small `|z|` without cancellation.

     Equivalents: `Complex.expm1`. *)
  val nag_complex_expm1 : complex -> complex

  (* `nag_complex_log1p z` computes the principal branch of `ln(1 + z)` accurately for small `|z|`.

     Equivalents: NAG `s01ba` (complex extension); `Complex.log1p`. *)
  val nag_complex_log1p : complex -> complex

  (* `nag_complex_hypot (z, w)` computes the overflow-safe Euclidean norm `sqrt(|z|^2 + |w|^2)`.

     Equivalents: `Complex.hypot`. *)
  val nag_complex_hypot : complex * complex -> real
end
