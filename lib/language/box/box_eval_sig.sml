(* The evaluator of Box, which says what a program means: by value and from left
   to right, as `BOX` says. It is made to be believed, and not to be fast: a
   value knows the constructor that made it and the type of a number, so a cast to
   a type that the value does not have stops the program and says where. It keeps
   no program on its own stack, so a recursion is as deep as the memory allows.

   A program is taken as BoxLint takes it. One that the lint refuses may stop
   anywhere, with a reason of this module's own.

   **What a cast looks at.** The value's head, and what is inside it as far as
   it is computed, up to 100 values. So a cast of a long list costs no more than one
   of a short one, and an element far down that is wrong stops where it is used.
   Of a function no more is known than that it is one, before it is called: one that
   gives something else than the cast says stops where that is used, as at a match.
   `Box` passes every cast, since there is nothing to compute with in it: a match or
   a number that it comes to stops. A value of an abstract type without a view is
   what an extern made of it, and passes too.

   Area: Compiler and languages *)
signature BOX_EVAL =
sig
  (* ---- Values ---- *)

  (* A function of the program or an extern, with the arguments it has so far. *)
  type function
  (* A value that is computed when it is asked for. *)
  type suspension

  (* A value. *)
  datatype value =
      (* a constructor's cell: its name, its number and its type's name *)
      Cell of {con : string, index : int, data : string, fields : value vector}
      (* a number of a type with a view as one *)
    | Number of {ty : string, value : IntInf.int}
    | Real of {ty : string, value : real}
    | Text of {ty : string, value : string}
      (* an array, and what it gives outside its bounds if it keeps that *)
    | Vector of {ty : string, elements : value vector, default : value option}
    | Box
    | Function of function
      (* a value that had types to be given yet, which change nothing *)
    | Instance of int * value
      (* a value of a coinductive type, not computed or computed since *)
    | Late of suspension
      (* a value of `TLazy` *)
    | Lazy of suspension
      (* what an extern keeps for itself, as a reference or a file: a value of the
         abstract type `ty` *)
    | Opaque of {ty : string, value : exn}

  (* `show v` is `v` as text: a constructor before its fields, in brackets where it has
     some; a number in decimal; an array in square brackets; `<function>` and
     `<later>` for what has no text. *)
  val show : value -> string

  (* ---- Externs ---- *)

  (* What an extern answers. *)
  datatype answer =
      Return of value
      (* the value of a function given values, handed on *)
    | Call of value * value list * (value -> answer)
      (* the program stops *)
    | Refuse of string

  (* An extern: how many values it takes, and what it does with them. The types it
     is given are not handed on. *)
  type external = {arity : int, run : value list -> answer}

  (* ---- Running ---- *)

  (* A program that is being evaluated: its constants keep what they computed. *)
  type machine

  (* `machine {program, externs, steps, depth}` is `program`, of which nothing is
     computed yet.

     `externs m {symbol, ty}` is the extern of the name `symbol` declared with the
     type `ty`, for the machine `m` that is made here; a program that comes to one
     that is `NONE` stops and names it. `steps` bounds the calls that are made, and
     `depth` the terms that wait for the value of another.

     One that has stopped is of no further use: what it was computing then counts as
     being computed. *)
  val machine :
    {program : Box.program, externs : machine -> {symbol : string, ty : Box.ty} -> external option,
     steps : int option, depth : int option} -> machine
  (* `types m` is the declarations of the program. *)
  val types : machine -> BoxTypes.env
  (* `construct m (con, vs)` is the value of the constructor `con` with the fields
     `vs`: a number, where its type is held so.

     Raises: `Fail` where the program has no such constructor. *)
  val construct : machine -> string * value list -> value

  (* How a run ends. The place of a stop is the declaration, and in it the function
     whose body it is; the trace is the places that wait, the nearest first, 100 at
     the most. *)
  datatype outcome =
      Value of value
    | Stop of {reason : string, place : string, trace : string list}

  (* `evaluate m e` is the value of `e`, a term without free variables. *)
  val evaluate : machine -> Box.exp -> outcome
  (* `run m` is the value of the program's own term.

     Raises: `Fail` where it has none. *)
  val run : machine -> outcome
  (* `force m v` is `v` with what is late or lazy at its head computed, and so on
     inside it for the next `n` values, from left to right: the start of a stream. *)
  val force : machine -> int -> value -> outcome
end
