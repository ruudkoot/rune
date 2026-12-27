(* Externs for the evaluator: arithmetic, strings, arrays, floating-point numbers,
   printing and the program's arguments. A program names one by the symbol of an
   `Extern`; an eraser that has names of its own for them maps those to these, or
   gives the evaluator a table of its own (`BoxEval.machine`).

   **What an extern is made for, its declared type says.** Numbers are of any type
   that a view holds as one, so `number.add` is an addition of natural numbers, of
   integers or of words by the type that it is declared with. The result is brought
   into the range of its type: a natural number that would be below 0 is 0, a
   positive one that would be below 1 is 1, and a number of so many bits wraps. A
   comparison gives a value of the type that it is declared with, which has the
   view `Truth`; a list is of any type with a constructor without fields and one of
   an element and a list; and what has nothing to give gives `Box`, or the one
   constructor without fields of its type.

   | Symbols | Take | Give |
   |---|---|---|
   | `number.add` `sub` `mul` `pow` | two numbers | a number |
   | `number.div` `mod` | two numbers | the quotient towards minus infinity, and its remainder |
   | `number.quot` `rem` | two numbers | the quotient towards 0, and its remainder |
   | `number.ediv` `emod` | two numbers | the quotient whose remainder is from 0, and that |
   | `number.gcd` `and` `or` `xor` `shl` `shr` | two numbers | a number |
   | `number.neg` `not` `log2` `convert` | a number | a number; `convert` is the same one in another type |
   | `number.eq` `lt` `le` | two numbers | a truth value |
   | `number.text` | a number | its decimal digits |
   | `text.append` | two strings | a string |
   | `text.size` | a string | how many bytes it has |
   | `text.byte` | a string and a number | the byte of that number, 0 outside |
   | `text.slice` | a string, where, and how many | the bytes that there are |
   | `text.eq` `lt` | two strings | a truth value |
   | `text.chars` `ofChars` | a string; a list of numbers | its characters by number; the string of them |
   | `array.make` | a number and a value | an array of so many |
   | `array.size` | an array | a number |
   | `array.get` | an array and a number | the element, or what the array gives outside its bounds |
   | `array.set` | an array, a number and a value | another array, or the same outside its bounds |
   | `array.push` `pop` | an array, and a value | another array |
   | `array.list` `ofList` | an array; a list | a list; an array |
   | `real.add` `sub` `mul` `div` | two real numbers | a real number |
   | `real.neg` `sqrt` `ofNumber` | one | a real number |
   | `real.floor` | a real number | a number |
   | `real.eq` `lt` `le` | two real numbers | a truth value |
   | `io.print` | a string | nothing |
   | `io.args` | nothing | the list of the arguments |

   A division by 0 gives 0 and leaves what was divided, as it does in Lean and in
   Rocq. An array's element outside its bounds stops the program, unless the array
   was made with a value for that.

   Area: Compiler and languages *)
signature BOX_PRIMS =
sig
  (* What a program sees of the outside: where it prints, and its arguments. *)
  type world = {print : string -> unit, args : string list}

  (* `externs w` is the table above, for `BoxEval.machine`. *)
  val externs : world -> BoxEval.machine -> {symbol : string, ty : Box.ty} -> BoxEval.external option
  (* `symbols` is the symbols of the table. *)
  val symbols : string list

  (* ---- For another table ---- *)

  (* `result m n t` is the type that a function of the type `t` gives when it has `n`
     values, and the types before and between them. *)
  val result : BoxEval.machine -> int -> Box.ty -> Box.ty
  (* `number m t n` is `n` in the range of the type `t`, as above.

     Raises: `Fail` where no view holds `t` as a number. *)
  val number : BoxEval.machine -> Box.ty -> IntInf.int -> BoxEval.value
  (* `truth m t b` is the constructor of `t` that means `b`.

     Raises: `Fail` where `t` has not the view `Truth`. *)
  val truth : BoxEval.machine -> Box.ty -> bool -> BoxEval.value
  (* `list m t vs` is the list of `vs` of the type `t`.

     Raises: `Fail` where `t` is no type of lists. *)
  val list : BoxEval.machine -> Box.ty -> BoxEval.value list -> BoxEval.value
  (* `ofList v` is the elements of the list `v`, a value without late parts.

     Raises: `Fail` where `v` is none. *)
  val ofList : BoxEval.value -> BoxEval.value list
  (* `nothing m t` is `Box`, or the constructor of `t` where it has one, without
     fields.

     Raises: `Fail` where `t` is another type. *)
  val nothing : BoxEval.machine -> Box.ty -> BoxEval.value
end
