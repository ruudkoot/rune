(* dump: --passes=shake,lift,workers,simplify,inline,specialise,fspec,once --dump-after=simplify *)
(* What once leaves a function, for fspec's copies (Simplify.leftToCopies;
   ir-and-optimization R62), MLton's tensor's shape. over gives its
   function on to inner, which nothing else calls, and is polymorphic, as
   plus and times are, which give it add and mul: a function is copied for
   what it is given only at types with no variable. With inner put in it,
   over, small once simplified, would be neither copied nor put in plus and
   times, and add and mul would be called through a closure. inner stays a
   function, over is put in plus and in times, and inner, whose types are
   closed, is copied for add and for mul, each put in its copy. large is
   polymorphic too, but too big to be put anywhere, without into as with
   it: into is put in it, in a round more. mono is not polymorphic, and is
   copied with inside in it: inside is put there. *)
fun inner f (a : int, b : int, c : int) =
  let
    val p = f (a, b) + c * 3
    val q = f (p, c) + a * 5
    val r = f (q, p) + b * 7
  in
    (p * q - r) mod 1000 + (p * r - q) mod 77
  end
fun over f ((x, tag), (y, other)) =
  case ((x, tag), (y, other)) of ((a, t), (b, _)) => (inner f (a, b, 9), t)
fun into f (a : int, b : int) =
  let
    val p = f (a, b) + b * 9
    val q = f (p, b) + a * 2
  in
    (p * q) mod 1000 + (p + q) mod 77
  end
fun large f ((x, tag), y) =
  let
    val u = x * 11 + y * 13
    val v = u * u - x * y
    val w = v * 3 + u * 5
    val z = w * w - v * u
  in
    (into f (z - w, u + v) * z - v, tag)
  end
fun inside f (a : int, b : int) =
  let
    val p = f (a, b) + b * 3
    val q = f (p, b) + a * 5
  in
    (p * q) mod 1000 + (p - q) mod 77
  end
fun mono f (x, y) = inside f (x * 11, y * 13) + x
fun add (x : int, y) = x + y
fun mul (x : int, y) = x * y mod 1000003
fun plus (x, y) = over add (x, y)
fun times (x, y) = over mul (x, y)
val (r, _) = plus ((1, "a"), (2, #"b"))
val (s, _) = times ((3, "c"), (4, #"d"))
val (w, _) = large add ((5, "e"), 6)
val t = mono add (5, 6) + mono mul (7, 8)
