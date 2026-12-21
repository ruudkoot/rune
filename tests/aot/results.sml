(* Results past the first (D29 B): at -O2 the functions below return their
   tuples' fields and their constructors' fields through the return area,
   which native code gives in registers between its own functions (rdx,
   rcx, r8, r9) and in the area past four. A function of each width, a
   datatype whose constructors fill fewer places than a call reads, a
   return that passes on a call's places (with a handler popped between),
   tail calls between functions of the same width, reals among the
   fields, and a deep recursion that allocates, so that collections and
   the stack's return barrier come between a return and its reads. *)
(* each recursive, so that no inliner takes it in *)
fun two (a, b) = if a < 0 then two (~a, b) else (a + b, a - b)
fun three n = if n < 0 then three (~n) else (n, n * 2, Int.toString n)
fun five n = if n < 0 then five (~n) else (n, n + 1, n + 2, [n], "five " ^ Int.toString n)
fun seven n = if n < 0 then seven (~n) else (n, n + 1, n + 2, n + 3, n + 4, n + 5, Int.toString (n + 6))
fun polar (x : real, y : real) = if x < 0.0 then polar (~x, y) else (Math.sqrt (x * x + y * y), Math.atan2 (y, x), x < y)

datatype shape = Dot | Seg of int * int | Box of int * int * int * int * int * string
fun shapeOf n =
  if n < 0 then shapeOf (~n) else
  case n mod 3 of
    0 => Dot
  | 1 => Seg (n, n * n)
  | _ => Box (n, n + 1, n + 2, n + 3, n + 4, "box " ^ Int.toString n)
fun areas (k, acc) =
  if k = 300 then acc
  else
    areas (k + 1, acc + (case shapeOf k of
                           Dot => 0
                         | Seg (a, b) => b - a
                         | Box (a, b, c, d, e, t) => a + b + c + d + e + size t))

(* tail calls between functions of five fields *)
fun evenFive (n, acc) = if n = 0 then (acc, 0, 1, 2, "even") else oddFive (n - 1, acc + 1)
and oddFive (n, acc) = if n = 0 then (acc, 1, 2, 3, "odd") else evenFive (n - 1, acc + 2)

(* a call's places passed on, a handler popped after it *)
fun guarded n = if n < 0 then guarded (~n) else (seven (100 div n)) handle Div => (0, 0, 0, 0, 0, 0, "div")

(* deep: each level allocates, and returns through the frames below *)
fun deep n =
  if n = 0 then (0, 1, [2], "deep", 4.5)
  else
    let val (a, b, c, s, r) = deep (n - 1)
    in (a + 1, b + a, n :: List.take (c, Int.min (length c, 3)), if n mod 1000 = 0 then s ^ "!" else s, r + 1.0) end

fun show (a, b) = Int.toString a ^ " " ^ Int.toString b
val () =
  let
    val (s, d) = two (7, 3)
    val (x, y, z) = three 21
    val (p, q, r, l, t) = five 40
    val (u1, u2, u3, u4, u5, u6, u7) = seven 50
    val (m, ang, lt) = polar (3.0, 4.0)
    val total = areas (0, 0)
    val (e1, e2, e3, e4, e5) = evenFive (1001, 0)
    val (g1, _, _, _, _, _, g7) = guarded 5
    val (h1, _, _, _, _, _, h7) = guarded 0
    val (d1, d2, d3, d4, d5) = deep 200000
  in
    print (show (s, d) ^ "\n");
    print (show (x, y) ^ " " ^ z ^ "\n");
    print (show (p, q) ^ " " ^ Int.toString r ^ " " ^ Int.toString (hd l) ^ " " ^ t ^ "\n");
    print (String.concatWith " " (List.map Int.toString [u1, u2, u3, u4, u5, u6]) ^ " " ^ u7 ^ "\n");
    print (Real.toString m ^ " " ^ Real.fmt (StringCvt.FIX (SOME 4)) ang ^ " " ^ Bool.toString lt ^ "\n");
    print (Int.toString total ^ "\n");
    print (show (e1, e2) ^ " " ^ Int.toString e3 ^ " " ^ Int.toString e4 ^ " " ^ e5 ^ "\n");
    print (show (g1, h1) ^ " " ^ g7 ^ " " ^ h7 ^ "\n");
    print (show (d1, d2) ^ " " ^ String.concatWith "," (List.map Int.toString d3) ^ " " ^ Int.toString (size d4)
           ^ " " ^ Real.toString d5 ^ "\n")
  end
