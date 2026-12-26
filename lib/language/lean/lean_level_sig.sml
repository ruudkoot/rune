(* The universe levels of Lean and the lists of them, each made once and known
   by a number.

   A term holds a number for its sort and one for the levels a constant is at
   (`TERM_STORE`); this is the table that says what they stand for. It is
   syntax: `succ (max u v)` and `max (succ u) (succ v)` are two levels here,
   and whether they are always equal is for the kernel to say.

   Example: `let val t = LeanLevel.new () val one = LeanLevel.succ (t, LeanLevel.zero) in LeanLevel.view (t, one) = LeanLevel.Succ LeanLevel.zero end`

   Area: Compiler and languages *)
signature LEAN_LEVEL =
sig
  (* A table of levels and of lists of them, which grows as they are made. *)
  type levels

  (* A level of a table. Two of one table are equal exactly when they are
     written the same. *)
  eqtype level

  (* What a level is made of: zero, the next one, the larger of two, the larger
     of two that is zero where the second is, and a parameter by its name. *)
  datatype view =
      Zero
    | Succ of level
    | Max of level * level
    | IMax of level * level
    | Param of Names.name

  (* `new ()` is a table with the level zero and the empty list alone. *)
  val new : unit -> levels

  (* ---- Levels ---- *)

  (* The level zero, of propositions, in every table: number 0. *)
  val zero : level

  (* `succ (t, l)` is the level after `l`. *)
  val succ : levels * level -> level

  (* `max (t, a, b)` is the larger of the two. *)
  val max : levels * level * level -> level

  (* `imax (t, a, b)` is zero where `b` is, and the larger of the two elsewhere. *)
  val imax : levels * level * level -> level

  (* `param (t, n)` is the parameter of name `n`. *)
  val param : levels * Names.name -> level

  (* `view (t, l)` is what `l` is made of. *)
  val view : levels * level -> view

  (* `number l` is the level's number, from 0 in the order they were made. A
     store of terms holds it as a sort's. *)
  val number : level -> int

  (* `nth (t, i)` is the level of number `i`.

     Raises: `Subscript` if the table has none. *)
  val nth : levels * int -> level

  (* `size t` is how many levels the table has. *)
  val size : levels -> int

  (* ---- Lists of levels ---- *)

  (* A list of levels, those that the parameters of a constant stand for. *)
  eqtype instance

  (* The empty list, in every table: number 0. *)
  val none : instance

  (* `instance (t, v)` is the list of the levels in `v`. *)
  val instance : levels * level vector -> instance

  (* `levelsOf (t, i)` is the levels in the list. *)
  val levelsOf : levels * instance -> level vector

  (* `instanceNumber i` is the list's number, from 0. A store of terms holds it
     as a constant's universes. *)
  val instanceNumber : instance -> int

  (* `nthInstance (t, i)` is the list of number `i`.

     Raises: `Subscript` if the table has none. *)
  val nthInstance : levels * int -> instance
end
