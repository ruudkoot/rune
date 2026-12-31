(* A case of an int that a function returned within a datatype's value, whose
   constants are many and of both signs: the constructor's argument, a part of
   its tuple, that part captured by a function, and under another name. *)
datatype r = None | One of int | Pair of int * string | Text of string

fun one n = if n < ~100 then one (n + 1) else if n = 99 then None else if n = 98 then Text "t" else One n
fun pair n = if n < ~100 then pair (n + 1) else if n = 99 then None else if n = 98 then One 0 else Pair (n, "p")

fun ofOne n =
  case one n of
    None => "none"
  | Pair _ => "pair"
  | Text s => s
  | One ~16 => "a"
  | One ~15 => "b"
  | One ~14 => "c"
  | One ~13 => "d"
  | One ~12 => "e"
  | One ~11 => "f"
  | One ~10 => "g"
  | One ~9 => "h"
  | One ~8 => "i"
  | One ~7 => "j"
  | One ~6 => "k"
  | One ~5 => "l"
  | One ~4 => "m"
  | One ~3 => "n"
  | One ~2 => "o"
  | One ~1 => "p"
  | One 0 => "q"
  | One 1 => "r"
  | One 2 => "s"
  | One 3 => "t"
  | One 4 => "u"
  | One 5 => "v"
  | One 6 => "w"
  | One 7 => "x"
  | One 8 => "y"
  | One 9 => "z"
  | One 10 => "A"
  | One 11 => "B"
  | One 12 => "C"
  | One 13 => "D"
  | One 14 => "E"
  | One 15 => "F"
  | One 16 => "G"
  | One _ => "other"

fun ofPart n =
  case pair n of
    Pair (k, _) =>
      (case k of
         ~16 => 52
       | ~15 => 55
       | ~14 => 58
       | ~13 => 61
       | ~12 => 64
       | ~11 => 67
       | ~10 => 70
       | ~9 => 73
       | ~8 => 76
       | ~7 => 79
       | ~6 => 82
       | ~5 => 85
       | ~4 => 88
       | ~3 => 91
       | ~2 => 94
       | ~1 => 97
       | 0 => 100
       | 1 => 103
       | 2 => 106
       | 3 => 109
       | 4 => 112
       | 5 => 115
       | 6 => 118
       | 7 => 121
       | 8 => 124
       | 9 => 127
       | 10 => 130
       | 11 => 133
       | 12 => 136
       | 13 => 139
       | 14 => 142
       | 15 => 145
       | 16 => 148
       | _ => ~1)
  | _ => ~2

fun ofCaptured n =
  case pair n of
    Pair (k, _) =>
      let
        val j = k
        fun f x =
          x +
           (case j of
              ~16 => 18
            | ~15 => 20
            | ~14 => 22
            | ~13 => 24
            | ~12 => 26
            | ~11 => 28
            | ~10 => 30
            | ~9 => 32
            | ~8 => 34
            | ~7 => 36
            | ~6 => 38
            | ~5 => 40
            | ~4 => 42
            | ~3 => 44
            | ~2 => 46
            | ~1 => 48
            | 0 => 50
            | 1 => 52
            | 2 => 54
            | 3 => 56
            | 4 => 58
            | 5 => 60
            | 6 => 62
            | 7 => 64
            | 8 => 66
            | 9 => 68
            | 10 => 70
            | 11 => 72
            | 12 => 74
            | 13 => 76
            | 14 => 78
            | 15 => 80
            | 16 => 82
            | _ => ~1)
      in List.foldl op + 0 (List.map f [0, 100]) end
  | _ => ~2

val ns = [~200, ~17, ~16, ~5, ~1, 0, 1, 15, 16, 17, 98, 99]
val () = print (String.concatWith " " (List.map ofOne ns) ^ "\n")
val () = print (String.concatWith " " (List.map (Int.toString o ofPart) ns) ^ "\n")
val () = print (String.concatWith " " (List.map (Int.toString o ofCaptured) ns) ^ "\n")
