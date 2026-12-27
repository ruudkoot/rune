(* Hierarchical names, each made once and known by a number.

   A name is anonymous, or a name with one more part after it, a string or a
   number: `Nat.add`, `_private.Init.Prelude.0.foo`. Lean's names are these,
   and Rocq's paths of modules and libraries are written with them. A term
   holds a name's number, as `TERM_STORE` says.

   A name takes 20 to 32 bytes, and each part that names end in takes its text
   and 20 to 40 bytes once, however many end in it.

   Example: `let val t = Names.new () val s = Names.str (t, Names.str (t, Names.anonymous, "Nat"), "add") in Names.toString (t, s) end = "Nat.add"`

   Area: Compiler and languages *)
signature NAMES =
sig
  (* A table of names, which grows as they are made. *)
  type names

  (* A name of a table. Two of one table are equal exactly when their parts are. *)
  eqtype name

  (* What a name is made of. *)
  datatype view =
      Anonymous
    | Str of name * string
    | Num of name * IntInf.int

  (* `new ()` is a table that has the anonymous name alone. *)
  val new : unit -> names

  (* The name without parts, in every table: number 0. *)
  val anonymous : name

  (* `str (t, n, s)` is `n` with the part `s` after it.

     Raises: `Size` if the table has 2^29 - 1 names. *)
  val str : names * name * string -> name

  (* `num (t, n, i)` is `n` with the number `i` after it. It differs from the
     name whose part is the string of its digits.

     Raises: `Domain` if `i` is negative, and `Size` if the table has 2^29 - 1
     names. *)
  val num : names * name * IntInf.int -> name

  (* `view (t, n)` is the last part of `n` and the name before it. *)
  val view : names * name -> view

  (* `size t` is how many names the table has. *)
  val size : names -> int

  (* `number n` is the name's number, from 0 in the order they were made. *)
  val number : name -> int

  (* `nth (t, i)` is the name of number `i`.

     Raises: `Subscript` if the table has none. *)
  val nth : names * int -> name

  (* `toString (t, n)` is the name to be read by people, its parts separated
     by dots.

     A part that would be read as something else, because it is empty, begins
     with a digit or has a character other than a letter, a digit, `_` or `'`
     among those of ASCII, stands between double angle quotes (U+00AB and
     U+00BB), as Lean writes it. The anonymous name is `[anonymous]`. *)
  val toString : names * name -> string
end
