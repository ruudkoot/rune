(* = of types that name the one before twice, whose values share as their
   types do: forty datatypes, whose functions of = end by their shape, but
   after 2^40 calls, and so have a budget of steps past which the runtime's
   walk takes the comparison (docs/ir.md, equality), which compares a pair
   of shared values once; and a tuple of two of a tuple of two, and so on,
   whose fields as a tree are 2^12, compared by the walk as well.
   rt.equality_shared-dag-budget has one type and values of any depth *)
datatype d0 = D0 of int * int
datatype d1 = D1 of d0 * d0 datatype d2 = D2 of d1 * d1
datatype d3 = D3 of d2 * d2 datatype d4 = D4 of d3 * d3
datatype d5 = D5 of d4 * d4 datatype d6 = D6 of d5 * d5
datatype d7 = D7 of d6 * d6 datatype d8 = D8 of d7 * d7
datatype d9 = D9 of d8 * d8 datatype d10 = D10 of d9 * d9
datatype d11 = D11 of d10 * d10 datatype d12 = D12 of d11 * d11
datatype d13 = D13 of d12 * d12 datatype d14 = D14 of d13 * d13
datatype d15 = D15 of d14 * d14 datatype d16 = D16 of d15 * d15
datatype d17 = D17 of d16 * d16 datatype d18 = D18 of d17 * d17
datatype d19 = D19 of d18 * d18 datatype d20 = D20 of d19 * d19
datatype d21 = D21 of d20 * d20 datatype d22 = D22 of d21 * d21
datatype d23 = D23 of d22 * d22 datatype d24 = D24 of d23 * d23
datatype d25 = D25 of d24 * d24 datatype d26 = D26 of d25 * d25
datatype d27 = D27 of d26 * d26 datatype d28 = D28 of d27 * d27
datatype d29 = D29 of d28 * d28 datatype d30 = D30 of d29 * d29
datatype d31 = D31 of d30 * d30 datatype d32 = D32 of d31 * d31
datatype d33 = D33 of d32 * d32 datatype d34 = D34 of d33 * d33
datatype d35 = D35 of d34 * d34 datatype d36 = D36 of d35 * d35
datatype d37 = D37 of d36 * d36 datatype d38 = D38 of d37 * d37
datatype d39 = D39 of d38 * d38 datatype d40 = D40 of d39 * d39
fun make (x : int, y : int) : d40 =
  let
    val a = D0 (x, y)
    val a = D1 (a, a) val a = D2 (a, a) val a = D3 (a, a) val a = D4 (a, a) val a = D5 (a, a)
    val a = D6 (a, a) val a = D7 (a, a) val a = D8 (a, a) val a = D9 (a, a) val a = D10 (a, a)
    val a = D11 (a, a) val a = D12 (a, a) val a = D13 (a, a) val a = D14 (a, a) val a = D15 (a, a)
    val a = D16 (a, a) val a = D17 (a, a) val a = D18 (a, a) val a = D19 (a, a) val a = D20 (a, a)
    val a = D21 (a, a) val a = D22 (a, a) val a = D23 (a, a) val a = D24 (a, a) val a = D25 (a, a)
    val a = D26 (a, a) val a = D27 (a, a) val a = D28 (a, a) val a = D29 (a, a) val a = D30 (a, a)
    val a = D31 (a, a) val a = D32 (a, a) val a = D33 (a, a) val a = D34 (a, a) val a = D35 (a, a)
    val a = D36 (a, a) val a = D37 (a, a) val a = D38 (a, a) val a = D39 (a, a)
  in D40 (a, a) end
val one = make (1, 2)
fun say b = print (Bool.toString b ^ "\n")
val () = say (one = make (1, 2))
val () = say (one = make (1, 3))
fun tuples (x : int) =
  let
    val t = (x, x)
    val t = (t, t) val t = (t, t) val t = (t, t) val t = (t, t) val t = (t, t)
    val t = (t, t) val t = (t, t) val t = (t, t) val t = (t, t) val t = (t, t) val t = (t, t)
  in t end
val () = say (tuples 1 = tuples 1)
val () = say (tuples 1 = tuples 2)
