(* The store of terms made for speed and for files of a hundred million terms:
   a word a node.

   What a node is, `TERM_STORE` says. This adds how much a store holds and how
   that can be less.

   **Bounds.** A term's number is below 2^29 - 1, 536,870,911, and so is each
   number of the theory; Mathlib has some 108 million terms. Past either a
   maker raises `Full`, and every maker does where a word has less than 63
   bits.

   **What it takes.** A term takes 9 bytes, 8 for its node and 1 for its range.
   Those that do not fit a word take more in side tables:

   - 8 bytes for a projection, for a cast, and for a function or a product
     whose binder has a number above 3;
   - 16 bytes for a `let`;
   - for an application to several arguments, a match, a block of functions, an
     array, a string and a number of 58 bits or more, what its record or its
     vector takes and 8 bytes.

   A store that shares takes 12 to 24 bytes more for each term, for the table
   in which it finds an equal one.

   **Marks.** Making a mark costs the same whatever the store holds. To release
   to one costs nothing for each term of a store that does not share, and about
   what making the term did in one that does. What the terms took stays with
   the store, for those that come after. Beside the terms and what is kept
   under their numbers, a `node` that was fetched may not outlive the release
   either, since it says where in the side tables the rest of it is. The numbers
   are given again, so what was remembered under them has to go too
   (`KernelMemory.empty`).

   Area: Compiler and languages *)
signature PACKED_STORE =
sig
  include TERM_STORE

  (* The most terms a store holds. *)
  val most : int

  (* `bounded {shared, most = n}` is an empty store that holds at most `n`
     terms, or `most` if that is less: a maker raises `Full` for one more.

     Raises: `Domain` if `n` is negative. *)
  val bounded : {shared : bool, most : int} -> store
end
