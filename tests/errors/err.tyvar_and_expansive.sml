(* Rule 15's side condition: mk's right-hand side is expansive, so that its
   type variable, which is f's too, cannot be generalised *)
val 'a f = fn (x : 'a) => x and mk : 'a -> exn = let exception E of 'a in E end
val _ = (f 1, f true)
