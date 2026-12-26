(* What a kernel has worked out and may forget: its tables, under one bound,
   and the identities by which their keys name values.

   A kernel remembers what it did for each pair of values, or for a term in an
   environment, or it does the same work without end. It cannot remember all
   of it. So its tables belong to one memory, and are emptied together:

   * **within a declaration**, when they hold `most` entries. What is lost is
     work, never an answer: the values that are alive keep their identities,
     and new ones get others.
   * **after a declaration**, when they hold more than `kept`. No value lives
     any longer, so the identities begin at 0 again. With `kept = 0` that is
     after each, which finds an answer that a declaration should not have had
     from the one before it.

   A table that is not in the memory would go on answering for identities
   that mean another value by then. Everything a kernel keeps by an identity
   is therefore in a table of the memory, or is emptied by `onEmpty`.

   A term's number, too, means another term once a release has let the store
   give it again. A table that has "these two are equal" under such numbers
   would then say it of two terms that nobody compared. So where keys are made
   of terms' numbers, `empty` goes with every release.

   **Keys.** A key holds one identity, or two. It has to hold all that the
   answer depends on. An identity is below 2^31, so that two fit into an
   `int` of 63 bits: `fresh` and `id` see to it, and `pair` need not. A check
   that would pass that is out of resources, as is any check where an `int` is
   narrower.

   ```
   val sums = KernelMemory.table (m, NONE)
   fun sum (v, w) =
     let val k = KernelMemory.pair (identity v, identity w)
     in case KernelMemory.find (sums, k) of
          NONE => let val r = SOME (work (v, w)) in KernelMemory.add (sums, k, r); valOf r end
        | SOME r => r
     end
   ```

   Area: Compiler and languages

   See also: `MEMO_TABLE`, `CHECK_LIMITS` *)
signature KERNEL_MEMORY =
sig
  (* The tables of a check and the identities in their keys. *)
  type memory

  (* `most`: how many entries the tables hold at most. `kept`: how many may
     stay from one declaration to the next. `identities`: how many may be given
     before they begin again, 2^31 at most. The least that a bound can be
     costs work and no answer, but for `identities`, so a test takes small
     ones. *)
  type bounds = {most : int, kept : int, identities : int}

  (* Bounds for a check of any size: 6,000,000 entries, which take some 200 MB
     beside the values they hold, 400,000 kept, and 2^31 identities. *)
  val standard : bounds

  (* `new b` is a memory without tables.

     Raises: `Domain` if `most` or `identities` is below 1, `kept` negative or
     `identities` above 2^31; `Verdict.Stop` with `OutOfResources` where an
     `int` has less than 63 bits. *)
  val new : bounds -> memory

  (* ---- Identities ---- *)

  (* What tells one thing from another in a key: a value, a term, a level.
     Which kind it is of, the table knows. *)
  eqtype id

  (* `fresh m` is an identity that no value has had since the identities last
     began again. It polls the limits (`CheckLimits.poll`) now and then.

     Raises: `Verdict.Stop` with `OutOfResources` when the bound's
     `identities` have been given. *)
  val fresh : memory -> id

  (* `id n` is the number `n`, of a term or of whatever is numbered already,
     as an identity.

     Raises: `Verdict.Stop` with `OutOfResources` if `n` is negative or not
     below 2^31. *)
  val id : int -> id

  (* `number i` is the identity as a number. *)
  val number : id -> int

  (* ---- Keys ---- *)

  (* What a table is asked for. *)
  type key

  (* `one i` is the key of one identity. *)
  val one : id -> key

  (* `pair (i, j)` is the key of two. It is that of no other two. *)
  val pair : id * id -> key

  (* ---- Tables ---- *)

  (* A table of values of type `'a`. *)
  type 'a table

  (* `table (m, none)` is a table of `m` that says `none` of what it does not
     have. *)
  val table : memory * 'a -> 'a table

  (* `find (t, k)` is what `t` has for `k`, or its `none`. It allocates
     nothing. *)
  val find : 'a table * key -> 'a

  (* `add (t, k, v)` has `t` say `v` of `k`. The tables may have to be emptied
     for it, the entries of an enclosing piece of work among them, so nothing
     may count on an entry that was added before. *)
  val add : 'a table * key * 'a -> unit

  (* `onEmpty (m, f)` has `f ()` run each time the tables have been emptied: it
     empties what the kernel keeps by identities elsewhere. *)
  val onEmpty : memory * (unit -> unit) -> unit

  (* ---- Declarations ---- *)

  (* `declared m` says that a declaration is done and that no value of it will
     be used again. It empties the tables if they hold more than `kept`, and
     polls the limits. *)
  val declared : memory -> unit

  (* `empty m` empties the tables whatever they hold, between declarations as
     `declared` does. It is due with every `TermStore.release` where a key has a
     term's number. *)
  val empty : memory -> unit

  (* What the memory did: the entries it holds, how often it was emptied within
     a declaration and after one, and the identities given in all. *)
  type counts = {entries : int, within : int, after : int, identities : int}

  (* `counts m` is what `m` did until now. *)
  val counts : memory -> counts
end
