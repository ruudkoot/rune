(* Reals that tier 2 keeps in machine registers, live across a call of an
   unknown closure of two parameters given three arguments (the general
   path, SLOW_APPLY), made at every depth of a recursion, so that some of
   the calls are made where the value stack ends. *)
fun g1 a b = if a > b then (fn k => k + a) else (fn k => k - b)
fun g2 a b = if a < b then (fn k => k * 2) else (fn k => k + b + a)
fun down (g : int -> int -> int -> int, n, a : real, b : real) =
  if n = 0 then a
  else
    let
      val c = a * b + a
      val d = c * b - a
      val e = c * d + b
      val f = e * c - d
      val h = f * e + c
      val i = h * f - e
      val r = g n 1 2
      val s = c * d - e * f + h * i - c * e + d * f - h * c + i * d - e * h + f * i - c * f + d * h - e * i
      val t = c * h - d * i + e * c - f * d + h * e - i * f + c * i - d * e + f * h
      val u = if s > t then a else b
    in
      down (g, n - 1, b, u) + (if r mod 2 = 0 then 1.0 else 2.0)
    end
val gs = [g1, g2]
val () =
  List.app
    (fn n => List.app (fn g => print (Real.toString (down (g, n, 0.5, 0.25)) ^ "\n")) gs)
    [10, 100, 1000, 30000]
