(* NAG Mark 31.1 Chapter `X01` mathematical constants compatibility facade.

   Shallow delegation over `FloatConst` exposing canonical NAG `X01` short
   names and descriptive long-name aliases.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `X01` (`x01aa`, `x01ab`); `FloatConst`. *)
signature NAG_X01 =
sig
  (* ---- Canonical short names ---- *)

  (* Ratio of a circle's circumference to its diameter (`FloatConst.pi`).

     Equivalents: NAG `x01aa` (`nag_pi`); `FloatConst.pi`. *)
  val x01aa : real

  (* Euler-Mascheroni constant `gamma` (`FloatConst.eulerGamma`).

     Equivalents: NAG `x01ab` (`nag_euler`); `FloatConst.eulerGamma`. *)
  val x01ab : real

  (* ---- Descriptive long-name aliases ---- *)

  (* Ratio of a circle's circumference to its diameter (`x01aa`).

     Equivalents: NAG `x01aa` (`nag_pi`); `FloatConst.pi`. *)
  val nag_pi : real

  (* Euler-Mascheroni constant `gamma` (`x01ab`).

     Equivalents: NAG `x01ab` (`nag_euler`); `FloatConst.eulerGamma`. *)
  val nag_euler : real
end
