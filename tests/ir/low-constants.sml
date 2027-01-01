(* dump: --allow-prim --passes= --dump-after=lower *)
(* A constant of 64 bits says in a dump of Low which it is, since neither is
   what an int's or a word's is, a box or 64 bits in a register: int64 5,
   word64 0w5. An int, a word and a char are written as they are. *)
type int64 = _prim "int64"
type word64 = _prim "word64"
fun f (x : int64, w : word64, n, v : word, c) =
  (if x = 5 then 1 else 2, if w = 0w5 then 3 else 4, if n = 5 then 5 else 6, if v = 0w5 then 7 else 8,
   if c = #"5" then 9 else 10)
