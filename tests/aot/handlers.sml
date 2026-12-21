(* handlers nested past the handler array's first capacity (64), so that native code pushes some through the helper
   with registers kept across it (n in deepH, x in f): the exception found where the catch reads it -- passed on by
   a thousand handlers of Div, raised at each even depth of f in the frame and caught by its own handler, and
   re-raised by every handler of g whose pattern does not match *)
exception Failure of string
exception E of int
fun deepH n = if n = 0 then raise E 7 else (1 + deepH (n - 1)) handle Div => 0
fun f (n, acc) =
  if n = 0 then acc
  else
    let val x = n * 3
    in ((x + 1) + (let val r = f (n - 1, acc + x) in if n mod 2 = 0 then raise E r else r end))
       handle E k => k + n
    end
fun g (n, s) = (if n = 0 then raise Failure s else 1 + g (n - 1, s)) handle Failure "find" => 1000000 + n
fun h n = g (n, "find") + (g (n, "other") handle Failure t => size t)
val () = print ((Int.toString (deepH 1000)) handle E k => "E " ^ Int.toString k)
val () = print "\n"
val () = print (Int.toString (f (1000, 0)) ^ "\n")
val () = print (Int.toString (h 500) ^ "\n")
