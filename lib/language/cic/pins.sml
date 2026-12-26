(* The pins.

   Implements: PINS *)
structure Pins : PINS =
struct
  val lean = "4.38.0-rc1"

  val leanExport = ["3.1.0", "3.2.0"]

  val rocq = "9.3.1"

  val rocqVo = 90301

  val lines =
    ["Lean " ^ lean ^ ", export formats " ^ String.concatWith " and " leanExport,
     "Rocq " ^ rocq ^ ", .vo files of version " ^ Int.toString rocqVo]
end
