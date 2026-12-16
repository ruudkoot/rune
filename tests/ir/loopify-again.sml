(* dump: --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* The functions called once counted again after specialisation (mid-
   proposals M5): walk passes its function on as it is, a static
   parameter, so rule A leaves it to specialisation, which copies it for
   known's function, beside the function's own code. Counted again, the
   copy is called once, from known, and is a loop; the function's code is
   called once, from the copy: it is put in the copy, and the copy, so, in
   known as a loop (j2), what follows the call a join point (j1). walk, the
   copy and the function's code, which nothing calls now, go. *)
fun walk (f : int -> int, i, acc) = if i = 0 then acc else walk (f, i - 1, acc + f i)
fun known n =
  let val a = n * 5 val b = n - 2 val c = a + b val d = c * a - b
      val m = walk (fn x => let val y = x * a + b val z = y * y - c val w = z * x + y - d
                            in w * w - z * y + x * d - a * c + b end, a, b)
  in m * a - b + n * n - c * a + d * m - a * b + c * d end
val r = (known 3, known 4)
