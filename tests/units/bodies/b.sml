(* the second unit: through it the third reaches the first's *)
structure Ints = Ordered (type t = int val less = op <)
structure Table =
struct
  open Seq
  fun lookup (k, l) = #2 (first (fn (k', _) => k' = k) l)
  fun sum f = fold (fn (x, n) => f x + n) 0
end
structure Other = Seq
fun compose f g = Seq.twice (fn x => f (g x))
