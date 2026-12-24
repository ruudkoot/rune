(* dump: --target=stack --passes=shake,workers,simplify,results --dump-after=lower *)
(* The program of results-nest.sml on the stack target, where the values
   go through globals: `next` sets SOME's two globals to the pair's fields
   (setglobal) and returns the tag; the call in `sum` reads them at once
   (slot). The datatype's globals are as many as the widest that any
   function of it fills, here the pair's two, set to () before anything
   runs, so that the stack target makes and allocates what the register
   target does. *)
datatype 'a option = NONE | SOME of 'a
fun next (i : int, n : int) =
  if i >= n then NONE
  else if i mod 3 = 0 then next (i + 1, n)
  else SOME (i * i, i + 1)
fun sum (i : int, n : int, acc : int) =
  case next (i, n) of
    NONE => acc
  | SOME (x, j) => sum (j, n, acc + x)
val r = sum (0, 10, 0)
