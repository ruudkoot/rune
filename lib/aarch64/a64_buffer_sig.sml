(* A buffer of AArch64 code with labels: instructions and data go in; out
   comes the code with its label references resolved, each branch that does
   not reach its label made one that does, and the fixups left for a linker
   (docs/plans/performance/ir-and-optimization.md, M21).

   Area: Compiler and languages

   See also: `A64`, `X64_BUFFER` *)
signature A64_BUFFER =
sig
  (* A buffer of code being built. *)
  type t

  (* What `finish` makes: the code, the fixups it left by offset, the labels' offsets and its counts.

     A label never bound has the offset `NONE`. `grown` counts the
     instructions made longer to reach their labels, and `passes` the
     passes it took to find them, 0 where every one reaches as it is. *)
  type result = {code : Word8Vector.vector, fixups : A64.fixup list, labelOffset : A64.label -> int option,
                 grown : int, passes : int}

  (* `new ()` is an empty buffer. *)
  val new : unit -> t

  (* `clear b` empties `b` for other code, which is made in the arrays it
     has. What `finish` gave before keeps its value. *)
  val clear : t -> unit

  (* `newLabel b` is a label of `b`, not yet bound to a place. *)
  val newLabel : t -> A64.label

  (* `bind (b, l)` puts `l` at the end of `b`, where the next instruction or
     datum goes. Raises `A64.Encode` if `l` is bound already. *)
  val bind : t * A64.label -> unit

  (* `here b` is a new label bound at the end of `b`. *)
  val here : t -> A64.label

  (* `emit (b, i)` appends the instruction `i`.

     A label it names is resolved by `finish` when the relocation is purely
     relative to the buffer (`b`, `bl`, conditional branches, literal loads,
     and `adr`); page-relative `adrp` references to labels are left as fixups
     for a linker. Where a label is out of its reach, `finish` puts another
     form in its place: for a conditional branch (1 MB either way; 32 KB for
     one on a bit) the opposite one over a `b` (or `b` directly for
     `A64.Bcond` with `A64.AL`), and for an `adr` (1 MB) the distance made in
     `x16` and added (or shifted additions for `x16`, and `nop` for `xzr`),
     so a function's code that names a label by an `adr` keeps nothing in
     `x16` there. A `b` or a `bl` reaches 128 MB.

     Example: `let val b = A64Buffer.new () val l = A64Buffer.here b in A64Buffer.emit (b, A64.B (A64.Lab {label = l, add = 0})); #code (A64Buffer.finish b) = Word8Vector.fromList [0wx00, 0wx00, 0wx00, 0wx14] end` *)
  val emit : t * A64.instr -> unit

  (* `last b` is the word of the instruction that ends `b`, where what is put after it may take its place.

     `NONE` where a label is bound at the end or the instruction names a
     symbol or a label, and after data. *)
  val last : t -> Word32.word option

  (* `drop b` takes away the instruction that `last b` gave; raises `A64.Encode` where that is `NONE`. *)
  val drop : t -> unit

  (* `bytes (b, v)` appends the bytes of `v` as data, and zeros to a multiple of four bytes. *)
  val bytes : t * Word8Vector.vector -> unit

  (* `data (b, k, r, add)` appends a datum of the kind `k`, `ABS64`, `ABS32`, `PREL64` or `PREL32`, that holds `r + add` or its distance from there.

     One of 32 bits relative to a label is resolved by `finish`. *)
  val data : t * A64.fixkind * A64.referent * int -> unit

  (* `finish b` lays the code out and returns it with the fixups it did not resolve: those to symbols and to labels never bound. *)
  val finish : t -> result
end
