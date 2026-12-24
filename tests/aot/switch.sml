(* A switch's jumps in native code (select.sml, switchCode): a few cases by
   comparisons in halves, more through a table in the code. Of constructor
   tags (enumerations; constructors that carry something or nothing), ints
   from below 0, from a little above it and from far above, words and chars:
   each function's values at every case, at the holes between them, which go
   to the wildcard, just outside either end, and as far away as their type
   goes, some of which agree with a case in their low 32 bits. The last runs
   a switch in a loop that allocates, over a small heap that is checked at
   every collection (the .vmargs). Interrupts are interrupt.sml's; ten
   thousand cases are the runner's own (native/switches). *)
fun sum (l : int list) : int = case l of [] => 0 | x :: r => x + sum r
fun show (what : string, l : int list) = print (what ^ ":" ^ String.concat (List.map (fn n => " " ^ Int.toString n) l) ^ "\n")
fun digest (what : string, l : int list) =
  print (what ^ ": " ^ Int.toString (List.foldl (fn (x, a) => (a * 31 + x) mod 1000003) 0 l) ^ " of " ^ Int.toString (List.length l) ^ "\n")

datatype three = A0 | A1 | A2
datatype enum = E0 | E1 | E2 | E3 | E4 | E5 | E6 | E7 | E8 | E9 | E10 | E11 | E12 | E13 | E14 | E15 | E16 | E17 | E18 | E19 | E20 | E21 | E22 | E23
val threes = [A0, A1, A2]
val enums = [E0, E1, E2, E3, E4, E5, E6, E7, E8, E9, E10, E11, E12, E13, E14, E15, E16, E17, E18, E19, E20, E21, E22, E23]
(* two to twenty of the tags, in no order, and the wildcard for the rest *)
fun t2 (x : three) : int =
  case x of
    A1 => 106 | A0 => 109 | _ => ~1
fun t2' (x : three) : int =
  case x of
    A2 => 116 | A0 => 117 | _ => ~1
fun e0 (x : enum) : int =
  case x of
    E1 => 126 | E0 => 128 | _ => ~2
fun e1 (x : enum) : int =
  case x of
    E2 => 137 | E0 => 141 | E1 => 142 | _ => ~3
fun e2 (x : enum) : int =
  case x of
    E3 => 149 | E2 => 151 | E1 => 155 | _ => ~4
fun e3 (x : enum) : int =
  case x of
    E17 => 156 | E9 => 158 | E2 => 162 | _ => ~5
fun e4 (x : enum) : int =
  case x of
    E3 => 163 | E1 => 167 | E2 => 168 | E0 => 177 | _ => ~6
fun e5 (x : enum) : int =
  case x of
    E4 => 180 | E6 => 189 | E7 => 191 | E5 => 196 | _ => ~7
fun e6 (x : enum) : int =
  case x of
    E3 => 202 | E2 => 204 | E0 => 213 | E1 => 215 | E4 => 216 | _ => ~8
fun e7 (x : enum) : int =
  case x of
    E1 => 222 | E5 => 230 | E7 => 238 | E3 => 244 | E9 => 249 | _ => ~9
fun e8 (x : enum) : int =
  case x of
    E2 => 258 | E3 => 266 | E0 => 272 | E4 => 280 | E5 => 285 | E1 => 287 | _ => ~10
fun e9 (x : enum) : int =
  case x of
    E2 => 295 | E6 => 302 | E5 => 303 | E1 => 305 | E3 => 314 | E4 => 320 | E0 => 326 | _ => ~11
fun e10 (x : enum) : int =
  case x of
    E9 => 328 | E10 => 330 | E15 => 335 | E12 => 343 | E13 => 345 | E11 => 346 | E14 => 351 | _ => ~12
fun e11 (x : enum) : int =
  case x of
    E5 => 357 | E1 => 360 | E0 => 362 | E7 => 370 | E3 => 371 | E6 => 375 | E2 => 380 | E8 => 383 | _ => ~13
fun e12 (x : enum) : int =
  case x of
    E20 => 386 | E17 => 393 | E14 => 402 | E16 => 407 | E22 => 414 | E13 => 420 | E12 => 427 | E19 => 431
  | E21 => 434 | E18 => 436 | E15 => 439 | E23 => 442 | _ => ~14
fun e13 (x : enum) : int =
  case x of
    E4 => 449 | E14 => 456 | E12 => 463 | E15 => 465 | E16 => 473 | E21 => 480 | E2 => 481 | E11 => 485
  | E19 => 487 | E10 => 491 | E8 => 499 | E3 => 502 | E20 => 504 | E17 => 510 | E5 => 511 | E6 => 513
  | E18 => 514 | E1 => 517 | E22 => 526 | E9 => 528 | _ => ~15
val () = show ("t2", List.map t2 threes @ List.map t2' threes)
val () = List.app (fn (what, f) => show (what, List.map f enums))
  [("e0", e0), ("e1", e1), ("e2", e2), ("e3", e3), ("e4", e4), ("e5", e5),
   ("e6", e6), ("e7", e7), ("e8", e8), ("e9", e9), ("e10", e10), ("e11", e11),
   ("e12", e12), ("e13", e13)]
(* tags read from a box or from the value itself *)
datatype term = Zero | Var of int | One | Neg of term | Add of term * term | Two | Sub of term * term | Mul of term * term
  | If of term * term * term | Let of int * term * term | Many of term list | Three | Lit of int
fun eval (env : int list, t : term) : int =
  case t of
    Let (n, a, b) => eval (eval (env, a) + n :: env, b)
  | Var n => List.nth (env, n)
  | Zero => 0
  | Neg a => ~ (eval (env, a))
  | Two => 2
  | Add (a, b) => eval (env, a) + eval (env, b)
  | Many l => List.foldl (fn (a, n) => n + eval (env, a)) 0 l
  | If (a, b, c) => if eval (env, a) > 0 then eval (env, b) else eval (env, c)
  | Lit n => n
  | _ => 1000
fun depth (t : term) : int =
  case t of
    Neg a => 1 + depth a | Add (a, b) => 1 + Int.max (depth a, depth b) | Let (_, a, b) => 1 + Int.max (depth a, depth b)
  | If (a, b, c) => 1 + Int.max (depth a, Int.max (depth b, depth c)) | _ => 0
fun small (t : term) : int = case t of Zero => 0 | One => 1 | Lit n => n | _ => ~1
val terms = [Zero, Var 1, One, Neg Two, Add (Two, Lit 5), Two, Sub (One, Two), Mul (One, Two), If (Lit 1, Two, Zero),
             If (Zero, Two, Lit 9), Let (3, Lit 4, Add (Var 0, Var 1)), Many [One, Two, Lit 7, Neg (Lit 2)], Three, Lit 12]
val () = show ("eval", List.map (fn t => eval ([11, 22, 33], t)) terms)
val () = show ("depth", List.map depth terms)
val () = show ("small", List.map small terms)

(* from below 0, holes at 0 and by it; from 3; from a thousand *)
fun below (x : int) : int =
  case x of
    ~8 => 537 | 22 => 543 | ~1 => 546 | ~13 => 552 | 16 => 556 | 3 => 565 | ~14 => 574 | 20 => 583 | ~9 => 589
  | 4 => 593 | 17 => 597 | 8 => 601 | 2 => 608 | ~20 => 612 | ~2 => 616 | ~15 => 625 | 15 => 633 | ~12 => 639
  | ~10 => 640 | 11 => 641 | 21 => 646 | ~18 => 654 | 18 => 659 | 19 => 663 | 9 => 669 | ~5 => 677 | 14 => 683
  | 10 => 689 | 13 => 691 | ~17 => 695 | ~4 => 697 | 23 => 701 | 5 => 709 | ~3 => 713 | ~11 => 719 | 7 => 723
  | ~6 => 731 | ~16 => 732 | ~19 => 740 | 6 => 746 | _ => ~1
fun little (x : int) : int =
  case x of
    7 => 748 | 15 => 757 | 19 => 760 | 10 => 767 | 12 => 771 | 23 => 775 | 5 => 776 | 24 => 781 | 33 => 785
  | 38 => 790 | 28 => 799 | 34 => 803 | 41 => 809 | 13 => 814 | 26 => 823 | 3 => 830 | 8 => 833 | 25 => 834
  | 36 => 840 | 40 => 848 | 29 => 857 | 18 => 864 | 39 => 873 | 30 => 876 | 6 => 885 | 14 => 888 | 27 => 897
  | 32 => 906 | 17 => 907 | 42 => 915 | 35 => 918 | 37 => 919 | 16 => 922 | 31 => 925 | 11 => 928 | 9 => 936
  | _ => ~1
fun far (x : int) : int =
  case x of
    1000019 => 945 | 1000016 => 949 | 1000033 => 957 | 1000023 => 960 | 1000012 => 967 | 1000030 => 969
  | 1000011 => 976 | 1000032 => 984 | 1000005 => 990 | 1000022 => 992 | 1000013 => 996 | 1000014 => 1003
  | 1000024 => 1005 | 1000010 => 1009 | 1000006 => 1014 | 1000020 => 1016 | 1000003 => 1019 | 1000000 => 1025
  | 1000028 => 1028 | 1000015 => 1033 | 1000017 => 1036 | 1000029 => 1044 | 1000027 => 1048 | 1000009 => 1050
  | 1000007 => 1057 | 1000035 => 1065 | 1000002 => 1068 | 1000018 => 1072 | 1000034 => 1075 | 1000025 => 1082
  | 1000026 => 1091 | 1000031 => 1098 | 1000021 => 1104 | 1000004 => 1111 | 1000008 => 1115 | _ => ~1
val big = valOf Int.maxInt
val far32 = 4294967296
fun around (a : int, b : int) : int list =
  List.tabulate (b - a + 7, fn i => a - 3 + i)
val outside : int list = [big, ~big, ~big - 1, big - 1, 1073741823, ~1073741824, 2147483647, ~2147483648, far32, ~far32, 2 * far32, big div 2 + 1]
fun ints (f : int -> int, a, b) : int list =
  List.map f (around (a, b) @ outside @ List.map (fn n => n + far32) (around (a, b)) @ List.map (fn n => n - far32) (around (a, b))
              @ List.map (fn n => n + big div 2 + 1) (around (a, b)))
val () = show ("below", List.map below (around (~20, 23)))
val () = digest ("below", ints (below, ~20, 23))
val () = show ("little", List.map little (around (3, 42)))
val () = digest ("little", ints (little, 3, 42))
val () = show ("far", List.map far (around (1000000, 1000035)))
val () = digest ("far", ints (far, 1000000, 1000035))

(* words, the same bits at the top of the type *)
fun words (x : word) : int =
  case x of
    0w17 => 1124 | 0w35 => 1133 | 0w34 => 1141 | 0w10 => 1147 | 0w20 => 1149 | 0w33 => 1154 | 0w8 => 1155
  | 0w27 => 1158 | 0w30 => 1165 | 0w26 => 1167 | 0w13 => 1172 | 0w4 => 1173 | 0w15 => 1175 | 0w1 => 1180
  | 0w28 => 1182 | 0w9 => 1186 | 0w3 => 1188 | 0w2 => 1193 | 0w23 => 1195 | 0w11 => 1203 | 0w21 => 1204
  | 0w18 => 1210 | 0w31 => 1219 | 0w14 => 1226 | 0w32 => 1231 | 0w36 => 1234 | 0w29 => 1235 | 0w16 => 1244
  | 0w19 => 1248 | 0w12 => 1250 | 0w0 => 1253 | 0w25 => 1258 | 0w7 => 1259 | 0w22 => 1262 | 0w24 => 1266
  | _ => ~1
fun words10 (x : word) : int =
  case x of
    0wx25 => 1269 | 0wx2B => 1276 | 0wx28 => 1282 | 0wx21 => 1283 | 0wx17 => 1286 | 0wxD => 1287 | 0wxF => 1289
  | 0wx29 => 1294 | 0wx2A => 1301 | 0wx1D => 1304 | 0wx23 => 1305 | 0wx15 => 1307 | 0wx26 => 1314
  | 0wx12 => 1323 | 0wxE => 1328 | 0wx1A => 1332 | 0wx11 => 1337 | 0wx1C => 1338 | 0wx27 => 1346
  | 0wx1F => 1349 | 0wx22 => 1352 | 0wxC => 1357 | 0wx24 => 1365 | 0wxA => 1366 | 0wx16 => 1371
  | 0wx13 => 1377 | 0wx10 => 1383 | 0wx20 => 1392 | 0wx1B => 1398 | 0wx19 => 1402 | 0wx14 => 1403
  | 0wx18 => 1408 | 0wx2C => 1412 | 0wx1E => 1418 | _ => ~1
val top = Word.notb 0w0
fun wordsOf (f : word -> int) : int list =
  List.map f (List.tabulate (60, Word.fromInt) @ List.tabulate (60, fn i => top - Word.fromInt i)
              @ List.tabulate (60, fn i => Word.fromInt i + Word.fromInt far32) @ List.tabulate (60, fn i => Word.fromInt i + (top div 0w2 + 0w1)))
val () = show ("words", List.map words (List.tabulate (40, Word.fromInt)))
val () = digest ("words", wordsOf words)
val () = show ("words10", List.map words10 (List.tabulate (48, Word.fromInt)))
val () = digest ("words10", wordsOf words10)

fun chars (x : char) : int =
  case x of
    #"Z" => 1427 | #"4" => 1428 | #"I" => 1429 | #"'" => 1438 | #"O" => 1442 | #"*" => 1450 | #")" => 1455
  | #"Y" => 1456 | #"H" => 1464 | #"$" => 1466 | #"P" => 1475 | #"c" => 1484 | #"B" => 1486 | #"," => 1495
  | #"a" => 1497 | #"W" => 1505 | #"]" => 1510 | #"@" => 1512 | #"[" => 1517 | #"A" => 1521 | #"/" => 1525
  | #"?" => 1529 | #"T" => 1537 | #"8" => 1545 | #"M" => 1552 | #"^" => 1554 | #"X" => 1562 | #"K" => 1567
  | #"9" => 1568 | #"G" => 1572 | #"%" => 1574 | #"D" => 1577 | #"6" => 1583 | #"`" => 1588 | #"R" => 1593
  | #"F" => 1596 | #"S" => 1597 | #"0" => 1605 | #"L" => 1606 | #"5" => 1614 | #"\034" => 1619 | #"Q" => 1621
  | #"#" => 1625 | #"J" => 1633 | #">" => 1638 | #"+" => 1647 | #"U" => 1652 | #"2" => 1660 | #"_" => 1668
  | #"b" => 1676 | #"V" => 1678 | #"\092" => 1687 | #"1" => 1691 | #"." => 1696 | #"N" => 1698 | #"E" => 1706
  | #"3" => 1707 | #"C" => 1712 | #"&" => 1720 | #"=" => 1722 | #"7" => 1731 | #"!" => 1739 | #"-" => 1744
  | _ => ~1
fun all (x : char) : int =
  case x of
    #"\149" => 1750 | #"h" => 1755 | #"[" => 1760 | #"\013" => 1765 | #"S" => 1770 | #"P" => 1777 | #";" => 1781
  | #"\224" => 1786 | #"m" => 1794 | #"K" => 1803 | #"U" => 1810 | #"\147" => 1812 | #"\232" => 1815
  | #"\219" => 1818 | #"\221" => 1820 | #"\003" => 1824 | #"\005" => 1833 | #"\248" => 1841 | #"3" => 1850
  | #"`" => 1854 | #"\139" => 1862 | #"\155" => 1868 | #"\200" => 1876 | #"\208" => 1883 | #"\240" => 1886
  | #"s" => 1895 | #"\216" => 1899 | #"\027" => 1903 | #"\253" => 1905 | #"#" => 1908 | #"\021" => 1914
  | #"(" => 1923 | #"\245" => 1925 | #"\187" => 1931 | #"p" => 1935 | #"\016" => 1941 | #"\181" => 1946
  | #"\243" => 1950 | #"-" => 1951 | #"H" => 1958 | #"\211" => 1965 | #"\184" => 1972 | #"c" => 1981
  | #"@" => 1985 | #"\144" => 1992 | #"\011" => 1997 | #"=" => 2003 | #"\227" => 2004 | #"\235" => 2012
  | #"}" => 2017 | #"\157" => 2023 | #"x" => 2026 | #"\032" => 2035 | #"\189" => 2044 | #"C" => 2048
  | #"\163" => 2050 | #"\160" => 2055 | #"\171" => 2059 | #"\195" => 2066 | #"\192" => 2073 | #"8" => 2081
  | #"\176" => 2088 | #"\019" => 2093 | #"k" => 2094 | #"\128" => 2097 | #"u" => 2098 | #"\141" => 2105
  | #"\237" => 2113 | #"e" => 2121 | #"\136" => 2122 | #"\152" => 2124 | #"\203" => 2131 | #"\000" => 2140
  | #"5" => 2148 | #"\008" => 2156 | #"\133" => 2160 | #"\165" => 2162 | #"\168" => 2166 | #"M" => 2169
  | #"\229" => 2172 | #"%" => 2181 | #"]" => 2183 | #"\173" => 2191 | #"\213" => 2193 | #"\205" => 2202
  | #"+" => 2203 | #"{" => 2204 | #"X" => 2207 | #"\179" => 2211 | #"0" => 2212 | #"\029" => 2217
  | #"\197" => 2220 | #"\024" => 2225 | #"\251" => 2234 | #"E" => 2241 | #"\131" => 2243 | _ => ~1
val everyChar = List.tabulate (256, Char.chr)
val () = digest ("chars", List.map chars everyChar)
val () = digest ("all", List.map all everyChar)

(* a machine's loop: the instructions a switch, the stack and the output
   lists made on every pass *)
datatype instruction = Push of int | Plus | Minus | Times | Swap | Dup | Drop | Load of int | Store of int | Jump of int
  | Zero' of int | Print | Nop | Stop
fun update (l : int list, k : int, n : int) : int list =
  case l of [] => [] | x :: r => if k = 0 then n :: r else x :: update (r, k - 1, n)
fun go (code : instruction vector, pc : int, stack : int list, store : int list, out : int list) : int list =
  case (Vector.sub (code, pc), stack) of
    (Push n, s) => go (code, pc + 1, n :: s, store, out)
  | (Plus, a :: b :: s) => go (code, pc + 1, b + a :: s, store, out)
  | (Minus, a :: b :: s) => go (code, pc + 1, b - a :: s, store, out)
  | (Times, a :: b :: s) => go (code, pc + 1, (b * a) mod 10007 :: s, store, out)
  | (Swap, a :: b :: s) => go (code, pc + 1, b :: a :: s, store, out)
  | (Dup, a :: s) => go (code, pc + 1, a :: a :: s, store, out)
  | (Drop, _ :: s) => go (code, pc + 1, s, store, out)
  | (Load k, s) => go (code, pc + 1, List.nth (store, k) :: s, store, out)
  | (Store k, a :: s) => go (code, pc + 1, s, update (store, k, a), out)
  | (Jump to, s) => go (code, to, s, store, out)
  | (Zero' to, a :: s) => go (code, if a = 0 then to else pc + 1, s, store, out)
  | (Print, a :: s) => go (code, pc + 1, s, store, a :: out)
  | (Nop, s) => go (code, pc + 1, s, store, out)
  | (Stop, _) => List.rev out
  | _ => [~1]
(* the product, modulo 10007, and the sum of 1 to n, for n in the store *)
val program = Vector.fromList
  [Push 1, Store 1, Push 0, Store 2,
   Load 0, Zero' 20,
   Load 0, Load 1, Times, Store 1, Load 0, Load 2, Swap, Plus, Store 2, Nop, Load 0, Push 1, Minus, Jump 25,
   Load 1, Print, Load 2, Print, Stop,
   Dup, Drop, Store 0, Jump 4]
val () = show ("machine", go (program, 0, [], [300, 0, 0], []) @ go (program, 0, [], [7, 0, 0], [5]) @ go (Vector.fromList [Plus], 0, [1], [], []))
