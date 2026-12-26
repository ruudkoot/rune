(* A table of things of Rocq's that are known by a number: levels, constants,
   instances and the like (`ROCQ_NAMES` has one for each kind).

   What a thing is made of is its *view*, in which other things of these tables
   are items again. Two items of one table are equal exactly when their views
   are, so that the kernel compares numbers.

   Area: Compiler and languages *)
signature ROCQ_TABLE =
sig
  (* The tables that this one is of. *)
  type tables

  (* A thing, known by its number. *)
  eqtype item

  (* What it is made of. *)
  type view

  (* `item (t, v)` is the item made of `v`, a new one if there is none yet. *)
  val item : tables * view -> item

  (* `view (t, x)` is what `x` is made of. *)
  val view : tables * item -> view

  (* `number x` is its number, from 0 in the order they were made: what a
     store of terms holds. *)
  val number : item -> int

  (* `nth (t, i)` is the item of number `i`.

     Raises: `Subscript` if the table has none. *)
  val nth : tables * int -> item

  (* `size t` is how many items there are. *)
  val size : tables -> int
end
