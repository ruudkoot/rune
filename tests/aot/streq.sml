(* string and polymorphic equality in line: lengths, bytes, immediates, pointers *)
val words = ["", "a", "b", "ab", "ba", "abc", "abd", "abc", "hello world", "hello worle", String.implode (List.tabulate (300, fn i => Char.chr (97 + i mod 26)))]
val ws = List.map (fn s => s ^ "") words
fun show b = if b then "1" else "0"
val () = List.app (fn a => (List.app (fn b => print (show (a = b))) ws; print "\n")) words
datatype t = A | B of int | C of t * t
val ts = [A, B 1, B 2, C (A, B 1), C (A, B 1), C (B 1, A), A]
val () = List.app (fn a => (List.app (fn b => print (show (a = b))) ts; print "\n")) ts
val ls = [[1, 2], [1, 2], [2, 1], [], [1]]
val () = List.app (fn a => (List.app (fn b => print (show (a = b))) ls; print "\n")) ls
