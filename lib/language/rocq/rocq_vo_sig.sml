(* The compiled libraries of Rocq, `.vo` files.

   Such a file has a header with the number of a version, and *segments*, each
   a value of OCaml's `Marshal` with its digest: what the library declares, the
   proofs of its opaque constants, a summary, and code for Rocq's virtual
   machine. `read` checks all of it and makes the declarations:

   ```
   val tables = RocqVo.tables {shared = true}
   val file = RocqVo.read (tables, {name = "Nat.vo", text = text})
   val {body, levels, ...} = RocqVo.library file
   ```

   A proof is made when it is asked for, so that a kernel can check it and let
   it go before the next:

   ```
   let val m = TermStore.mark terms
   in
     check (RocqVo.proof (file, i));
     TermStore.release (terms, m);
     RocqVo.forget file
   end
   ```

   **What is checked.** The version is the one that `Pins` names. The segments
   fill the file, and their digests are those of their bytes. Each value is of
   the type that this version's checker expects in its place, tag by tag. The
   numbers that count from 0 or 1 are not below. Whether a declaration makes
   sense is for the kernel: a variable that no binder binds is read.

   **What is not kept.** Two parts of the library segment and one of the summary
   are for Rocq's tactics and notations; their type is not known here, nor to
   Rocq's checker, and they are read over (`counts` has how many objects). What
   is there for the virtual machine is checked and dropped.

   **Verdicts.** Every fault raises `Verdict.Stop` with the name of the file in
   the reason.

   * *Rejected*: the file is not what Rocq writes.
   * *Declined*: another version wrote it, or it has something that is not done
     here: rewrite rules and their symbols, a segment or a primitive operation
     that is not known.
   * *Out of resources*: the store is full, values are 200000 deep in one
     another, or the file shares so much that its declarations are many times
     its size.

   Area: Compiler and languages *)
signature ROCQ_VO =
sig
  (* ---- The header ---- *)

  (* `recognise start` is whether a file that starts so is a `.vo`: its first
     four bytes are `Coq!`.

     Example: `recognise "Coq!\000\001\096\189" andalso not (recognise "{}")` *)
  val recognise : string -> bool

  (* `version start` is the number that says which version of Rocq wrote the
     file, from its first eight bytes, or `NONE` where they are not those of a
     `.vo` or it does not fit an `int`.

     Example: `version "Coq!\000\001\096\189" = SOME 90301` *)
  val version : string -> int option

  (* `release v` is the version of Rocq whose number is `v`, in words.

     Example: `release 90301 = "9.3.1"` *)
  val release : int -> string

  (* ---- Reading ---- *)

  (* Where files are read into. *)
  type tables = {terms : TermStore.store, names : RocqNames.tables}

  (* `tables {shared}` is empty tables, their store one that shares or not
     (`TERM_STORE`, `new`). *)
  val tables : {shared : bool} -> tables

  (* `summary (tables, {name, text})` is what the file says of itself: the library
     that it is, and those that it requires, each with its digest. It is enough to
     know in which order files are to be read. No more than the version and this
     segment are checked.

     Raises: `Verdict.Stop`. *)
  val summary :
    tables * {name : string, text : string} -> {name : Names.name, requires : (Names.name * string) list}

  (* A file that was read. *)
  type file

  (* `read (tables, {name, text})` reads the file of this text. The name is for
     messages.

     Raises: `Verdict.Stop`. *)
  val read : tables * {name : string, text : string} -> file

  (* `library f` is what the file declares. *)
  val library : file -> RocqDecl.library

  (* `requires f` is the libraries that the file's own text asked for, each with
     its digest. `#requires (library f)` is those of them that no other of them
     requires in its turn, which is enough to have all that the file needs. *)
  val requires : file -> (Names.name * string) list

  (* `digest f` is the digest of the library segment, 16 bytes: what a library
     that requires this one has beside its name. *)
  val digest : file -> string

  (* ---- Proofs ---- *)

  (* `proofs f` is how many proofs the file has. *)
  val proofs : file -> int

  (* `proof (f, i)` is the proof of number `i`, as it was written, before the
     changes that a constant's `RocqDecl.proof` asks for; with the levels that
     it has beside those of the library, if it is of a polymorphic constant. It
     is `NONE` where the file has a place without a proof.

     What proofs share is made once.

     Raises: `Subscript` if there is no such number, and `Verdict.Stop`. *)
  val proof : file * int -> {proof : TermStore.term, levels : RocqDecl.levels option} option

  (* `forget f` is to be called after the terms of the proofs that were asked for
     have been released from the store: a term that was made is made again when
     it is next needed. *)
  val forget : file -> unit

  (* ---- What there was ---- *)

  (* * `terms`: how many terms were made of the file, the proofs that were asked
       for among them, by their constructors in Rocq: `Rel`, `Var`, `Sort` and
       so on. One that the file shares counts once.
     * `objects`: how many objects the values in the file have, and `skipped`
       how many of them were read over. *)
  val counts : file -> {terms : (string * int) list, objects : int, skipped : int}
end
