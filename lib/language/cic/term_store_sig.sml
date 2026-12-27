(* A store of terms: each term is a number, each node is made once and never
   changed, and a node is asked for its kind and its parts.

   Both kernels, both readers and both erasers use it, and only its
   implementation knows how a node is kept. A reader makes the nodes of a
   file in the file's order. A kernel fetches a node once, with `node`, and
   then asks it for its kind and its parts:

   ```
   let val n = node (s, t)
   in case kind n of
        TermKind.App => apply (function (s, n), argument (s, n))
      | TermKind.Var => lookUp (index (s, n))
      | ...
   end
   ```

   None of `node`, `kind` and the parts allocates. A large node (a match, a
   block of fixpoints, a primitive array) gives a record that the store holds
   already.

   **What the store does not know.** It holds syntax. The names, the levels,
   the sorts and the instances of a theory are the theory's own, since Lean's
   and Rocq's differ, and the store holds a number for each: the theory keeps
   a table from the number to what it stands for, for which `Names` and
   `InternTableFn` serve. Such a number is not negative. Zero is for the
   commonest, an empty instance or a binder of which nothing is recorded, and
   a store may keep small ones in less space.

   **Binders.** A bound variable is its distance to its binder, the innermost
   being 0. Where a node binds several variables at once, the first of its
   binders is the outermost.

   **Validity.** A term comes from a maker or from `nth`, which checks, so a
   node's children are always in the store. `release` alone ends that, for
   the terms made since its mark. A term of one store means nothing in another.

   Area: Compiler and languages *)
signature TERM_STORE =
sig
  (* ---- Types ---- *)

  (* A store, which grows as terms are made. *)
  type store

  (* A term: the number of its node. Two terms of one number are the same; in
     a store that shares, two equal ones have one number. *)
  eqtype term

  (* What a store holds of a term, fetched by `node` so that it can be asked
     several questions. *)
  type node

  (* A term under binders of its own, the first the outermost. *)
  type scope = {binders : int vector, body : term}

  (* A match.

     * `family`: the theory's number for the inductive type, and for what the
       file repeats of it in the match.
     * `instance`: that type's universes; `params`: its parameters.
     * `motive`: the type of the result, under the type's indices and the
       value matched on; `relevance`: the relevance the file gives it.
     * `indices`: those of a match on a type of definitionally equal proofs,
       which Rocq needs to reduce it.
     * `subject`: the value matched on.
     * `branches`: one for each constructor, under its arguments. *)
  type cases =
    {family : int, instance : int, relevance : int, params : term vector, motive : scope,
     indices : term vector option, subject : term, branches : scope vector}

  (* Functions defined together: their binders, their types and their bodies.
     Each body is under all of the binders, each type under none. *)
  type block = {binders : int vector, types : term vector, bodies : term vector}

  (* The function `index` of a recursive block. `decreasing` gives for each
     function the argument that gets smaller, counted from 0. *)
  type fixpoint = {decreasing : int vector, index : int, block : block}

  (* The function `index` of a corecursive block. *)
  type cofixpoint = {index : int, block : block}

  (* A primitive array: its universes, its elements, the value outside its
     bounds and the type of its elements. *)
  type elements = {instance : int, elements : term vector, default : term, ty : term}

  (* Raised by a maker when the store cannot hold another node, or not a
     number of that size. It says nothing about the term: a checker answers
     *out of resources*. *)
  exception Full

  (* Raised by a store that checks when a node is asked for a part, named here,
     that its kind has not. It is a fault of the program, never of a file.
     `PlainStore` raises it always; a store made for speed may answer anything. *)
  exception NoPart of string * TermKind.kind

  (* ---- Stores ---- *)

  (* `new {shared}` is an empty store.

     With `shared`, a maker looks for an equal node first and gives its number
     where there is one: the same kind, the same numbers of the theory, those
     of the binders among them, and the same children. Without it, each call of
     a maker takes the next number, so that a reader whose file numbers its
     terms can hold its numbers to the store's. *)
  val new : {shared : bool} -> store

  (* `size s` is how many terms the store has. The next new one has this number. *)
  val size : store -> int

  (* `number t` is the term's number, from 0. *)
  val number : term -> int

  (* `nth (s, i)` is the term of number `i`.

     Raises: `Subscript` if the store has none. *)
  val nth : store * int -> term

  (* ---- Making terms ----

     Every maker raises `Full` when the store can hold no more, and `Domain`
     when one of the theory's numbers is negative. *)

  (* `var (s, i)` is the variable whose binder is the `i`-th outwards, the
     innermost being 0. *)
  val var : store * int -> term

  (* `named (s, x)` is the variable of name `x`. *)
  val named : store * int -> term

  (* `sort (s, u)` is the universe `u`. *)
  val sort : store * int -> term

  (* `const (s, c, us)` is the constant `c` at the universes `us`. *)
  val const : store * int * int -> term

  (* `ind (s, i, us)` is the inductive type `i` at the universes `us`. *)
  val ind : store * int * int -> term

  (* `con (s, c, us)` is the constructor `c` at the universes `us`. *)
  val con : store * int * int -> term

  (* `app (s, f, a)` is `f` applied to `a`. *)
  val app : store * term * term -> term

  (* `apps (s, f, v)` is `f` applied to the arguments `v`, the first first.

     With one argument it is what `app` makes, so that the kind `Apps` says
     that there are two or more. An `f` that is itself an application stays so.

     Raises: `Domain` if there is no argument. *)
  val apps : store * term * term vector -> term

  (* `lam (s, x, ty, body)` is the function of an argument of type `ty`. The
     number `x` is what the theory records of the binder. *)
  val lam : store * int * term * term -> term

  (* `pi (s, x, ty, body)` is the type of such a function. *)
  val pi : store * int * term * term -> term

  (* `letIn (s, x, ty, value, body)` is `body` with a variable of type `ty`
     that stands for `value`. *)
  val letIn : store * int * term * term * term -> term

  (* `proj (s, p, i, t)` is the field `i` of `t`, where `p` is the theory's
     number for the structure, or for the projection with what the file says
     of it. *)
  val proj : store * int * int * term -> term

  (* `cast (s, how, t, ty)` is `t`, given the type `ty`, which the theory's
     `how` says how to check. *)
  val cast : store * int * term * term -> term

  (* `cases (s, c)` is a match. *)
  val cases : store * cases -> term

  (* `fix (s, f)` is a function of a recursive block.

     Raises: `Domain` if the vectors of the block differ in length, or
     `index` is none of its functions. *)
  val fix : store * fixpoint -> term

  (* `cofix (s, f)` is a function of a corecursive block.

     Raises: `Domain` as `fix` does. *)
  val cofix : store * cofixpoint -> term

  (* `array (s, a)` is a primitive array. *)
  val array : store * elements -> term

  (* `nat (s, n)` is the natural number `n`.

     Raises: `Domain` if `n` is negative. *)
  val nat : store * IntInf.int -> term

  (* `int (s, n)` is the 63-bit integer `n`, without a sign.

     Raises: `Domain` if the highest bit of `n` is set. *)
  val int : store * Word64.word -> term

  (* `float (s, bits)` is the double of these bits. They are kept as they are,
     so that the two zeros differ and a NaN equals itself. *)
  val float : store * Word64.word -> term

  (* `str (s, text)` is a string, as the bytes the file gave. *)
  val str : store * string -> term

  (* `bytes (s, text)` is a byte array. *)
  val bytes : store * string -> term

  (* `copy (s, t)` is a term with the node of `t`. In a store that does not
     share, it takes the next number, for a file that numbers one term twice. *)
  val copy : store * term -> term

  (* ---- Asking a node ----

     The kinds that have a part stand in its comment. *)

  (* `node (s, t)` is what the store holds of `t`. *)
  val node : store * term -> node

  (* `kind n` is the node's kind. *)
  val kind : node -> TermKind.kind

  (* `index (s, n)` is the distance to the binder. `Var`. *)
  val index : store * node -> int

  (* `universe (s, n)` is the sort's number. `Sort`. *)
  val universe : store * node -> int

  (* `name (s, n)` is the number of what the node names. `Named`, `Const`,
     `Ind`, `Con`, `Proj`. *)
  val name : store * node -> int

  (* `instance (s, n)` is the number of its universes. `Const`, `Ind`, `Con`. *)
  val instance : store * node -> int

  (* `function (s, n)` is what is applied: of `App` the term before the one
     argument, which may be an application again. `App`, `Apps`. *)
  val function : store * node -> term

  (* `argument (s, n)` is the one argument. `App`. *)
  val argument : store * node -> term

  (* `arguments (s, n)` is the arguments, two or more. `Apps`. *)
  val arguments : store * node -> term vector

  (* `binder (s, n)` is what the theory recorded of the binder. `Lam`, `Pi`,
     `Let`. *)
  val binder : store * node -> int

  (* `ty (s, n)` is the type of the variable bound, or the one a cast gives.
     `Lam`, `Pi`, `Let`, `Cast`. *)
  val ty : store * node -> term

  (* `value (s, n)` is what the variable stands for. `Let`. *)
  val value : store * node -> term

  (* `body (s, n)` is the term under the binder. `Lam`, `Pi`, `Let`. *)
  val body : store * node -> term

  (* `field (s, n)` is the number of the field. `Proj`. *)
  val field : store * node -> int

  (* `subject (s, n)` is the term projected from, or cast. `Proj`, `Cast`. *)
  val subject : store * node -> term

  (* `how (s, n)` is how the cast is to be checked. `Cast`. *)
  val how : store * node -> int

  (* `match (s, n)` is the parts of a match. `Case`. *)
  val match : store * node -> cases

  (* `fixpoint (s, n)` is the function and its block. `Fix`. *)
  val fixpoint : store * node -> fixpoint

  (* `cofixpoint (s, n)` is the function and its block. `CoFix`. *)
  val cofixpoint : store * node -> cofixpoint

  (* `elements (s, n)` is the parts of a primitive array. `Array`. *)
  val elements : store * node -> elements

  (* `natural (s, n)` is the number. `Nat`. *)
  val natural : store * node -> IntInf.int

  (* `word (s, n)` is the integer, or the bits of the double. `Int`, `Float`. *)
  val word : store * node -> Word64.word

  (* `text (s, n)` is the bytes. `Str`, `Bytes`. *)
  val text : store * node -> string

  (* ---- Terms as syntax ---- *)

  (* `range (s, t)` is how many binders outside `t` its variables reach: 0 if
     `t` is closed, and at most `k` if every free variable is below `k`.

     Lifting or substituting a variable that is not below it leaves `t` as it
     is. It costs no more than a part does. *)
  val range : store * term -> int

  (* `subterms f (s, n)` applies `f (k, t)` to each child `t` of the node, in
     the order of the parts, where `k` is how many binders of the node the
     child is under. *)
  val subterms : (int * term -> unit) -> store * node -> unit

  (* ---- Letting terms go ---- *)

  (* A moment in the life of a store. *)
  type mark

  (* `mark s` is now. *)
  val mark : store -> mark

  (* `release (s, m)` lets go of every term made since `m`. Their numbers are
     given out again.

     None of those terms may be used after it, nor what is kept under their
     numbers, a table of a kernel's among it. A later mark than `m` is void.

     Raises: `Domain` if the store is already back before `m`. *)
  val release : store * mark -> unit
end
