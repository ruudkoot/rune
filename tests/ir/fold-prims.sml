(* dump: --allow-prim --passes=simplify --dump-after=simplify *)
(* The simplifier folds primitives of constants (ir-and-optimization M1):
   of words, andb, orb, xorb, notb, negation, the shifts -- by the word's
   bits or more, 0 -- and the conversions from and to an int, where
   word_to_int of a word no int holds is left to raise Overflow; of ints,
   negation and abs, of the least int left to raise Overflow; of chars, ord,
   chr, of 256 left to raise Chr, and the comparisons. A global bound to
   such a constant is that constant where it is used after: mask, made of
   a shift and a subtraction, then masks n. *)
val words =
  ((_prim "word_andb" : word * word -> word) (0wx0ff0, 0wx3c3c),
   (_prim "word_orb" : word * word -> word) (0wx0ff0, 0wx3c3c),
   (_prim "word_xorb" : word * word -> word) (0wx0ff0, 0wx3c3c),
   (_prim "word_notb" : word -> word) 0w0,
   (_prim "word_neg" : word -> word) 0w1)
val shifts =
  ((_prim "word_lsl" : word * word -> word) (0w3, 0w4),
   (_prim "word_lsr" : word * word -> word) (0w100, 0w3),
   (_prim "word_lsl" : word * word -> word) (0w1, 0w64),
   (_prim "word_lsr" : word * word -> word) (0w255, 0w70))
val conversions =
  ((_prim "word_from_int" : int -> word) ~1,
   (_prim "word_to_int" : word -> int) 0w42,
   (_prim "word_to_int_x" : word -> int) 0w9223372036854775807,
   (_prim "word_to_int" : word -> int) 0w9223372036854775807)
val ints =
  ((_prim "int_neg" : int -> int) 5,
   (_prim "int_abs" : int -> int) ~7,
   (_prim "int_abs" : int -> int) ~4611686018427387904)
val chars =
  ((_prim "char_ord" : char -> int) #"A",
   (_prim "int_to_char" : int -> char) 97,
   (_prim "int_to_char" : int -> char) 256,
   (_prim "char_lt" : char * char -> bool) (#"a", #"b"),
   (_prim "char_le" : char * char -> bool) (#"b", #"a"),
   (_prim "char_gt" : char * char -> bool) (#"b", #"a"),
   (_prim "char_ge" : char * char -> bool) (#"a", #"a"))
val mask = (_prim "word_sub" : word * word -> word) ((_prim "word_lsl" : word * word -> word) (0w1, 0w16), 0w1)
fun low (n : word) = (_prim "word_andb" : word * word -> word) (n, mask)
