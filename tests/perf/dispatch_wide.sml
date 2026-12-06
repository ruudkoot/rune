(* A match on 64 WideString constants and a wildcard, run on values a
   fixed LCG picks (big-adts F1, defect 8). A constant of a type whose
   literals go through a function (_overload ... via) is made by a global,
   once, set at the program's start: 64 here, where the match compiler made
   one each time it asked whether a constant is written as one, some
   2 * 64^2, all set at the start (5.3 million instructions to start at 64,
   0.04 million now). The column is still split one constant at a time:
   two such constants that differ may be one value. The argument is the
   number of calls, 1,000 where not one is given (a loader passes its unit
   files). *)
val pick = fn (s : WideString.string) => case s of
    "w0" => 0
  | "\u03bb1" => 1
  | "w2" => 2
  | "\u03bb3" => 3
  | "w4" => 4
  | "\u03bb5" => 5
  | "w6" => 6
  | "\u03bb7" => 7
  | "w8" => 8
  | "\u03bb9" => 9
  | "w10" => 10
  | "\u03bb11" => 11
  | "w12" => 12
  | "\u03bb13" => 13
  | "w14" => 14
  | "\u03bb15" => 15
  | "w16" => 16
  | "\u03bb17" => 17
  | "w18" => 18
  | "\u03bb19" => 19
  | "w20" => 20
  | "\u03bb21" => 21
  | "w22" => 22
  | "\u03bb23" => 23
  | "w24" => 24
  | "\u03bb25" => 25
  | "w26" => 26
  | "\u03bb27" => 27
  | "w28" => 28
  | "\u03bb29" => 29
  | "w30" => 30
  | "\u03bb31" => 31
  | "w32" => 32
  | "\u03bb33" => 33
  | "w34" => 34
  | "\u03bb35" => 35
  | "w36" => 36
  | "\u03bb37" => 37
  | "w38" => 38
  | "\u03bb39" => 39
  | "w40" => 40
  | "\u03bb41" => 41
  | "w42" => 42
  | "\u03bb43" => 43
  | "w44" => 44
  | "\u03bb45" => 45
  | "w46" => 46
  | "\u03bb47" => 47
  | "w48" => 48
  | "\u03bb49" => 49
  | "w50" => 50
  | "\u03bb51" => 51
  | "w52" => 52
  | "\u03bb53" => 53
  | "w54" => 54
  | "\u03bb55" => 55
  | "w56" => 56
  | "\u03bb57" => 57
  | "w58" => 58
  | "\u03bb59" => 59
  | "w60" => 60
  | "\u03bb61" => 61
  | "w62" => 62
  | "\u03bb63" => 63
  | _ => ~1
fun wide (s : string) : WideString.string = WideString.implode (List.map (WideChar.chr o Char.ord) (String.explode s))
val all = Vector.tabulate (65, fn i => WideString.^ (if i mod 2 = 0 then "w" else "\u03bb", wide (Int.toString i)))
fun f i = pick (Vector.sub (all, i))
val n = 65
fun lcg x = (x * 1103515245 + 12345) mod 2147483648
fun loop (i, x, acc) = if i = 0 then acc
  else let val x = lcg x in loop (i - 1, x, acc + f ((x div 65536) mod n)) end
val k = case CommandLine.arguments () of [a] => valOf (Int.fromString a) | _ => 1000
val _ = print (Int.toString (loop (k, 42, 0)) ^ "\n")
