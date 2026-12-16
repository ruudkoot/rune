(* dump: --passes=shake,workers,simplify,inline,equality --dump-after=simplify *)
(* The optional pass equality (performance M5, D7 C; from -O2): `=` of a
   datatype at a type with no type variable is a call of the function made
   for that type -- identity first in a wrapper, put where it is called,
   then the worker: the tags, then each field by its own type, the
   function of the datatype itself for the list's tail. The worker for
   t list, which calls itself in tail position and which t's worker, the
   one place that still reaches it once the wrappers are put where they
   are called, calls once, is put there as a loop (mid-proposals M5: the
   functions called once counted again after the definitions). *)
datatype t = A | B of int | C of string * t list
fun same (x : t, y) = x = y
val r = (same (B 1, B 1), same (C ("a", [A]), C ("a", [B 2])))
