(* A buffer of x86-64 code with labels: instructions, data and alignment go
   in; out comes the code with its jumps relaxed to the shortest form that
   reaches, its label references resolved, and the fixups left for a linker
   (docs/plans/performance/ir-and-optimization.md, M12, D32 B). The fixups
   are kept to the end, the code buffer variant M12 chose.

   Area: Compiler and languages

   See also: `X64`, `BYTE_BUF` *)
signature X64_BUFFER =
sig
  (* A buffer of code being built. *)
  type t

  (* How an alignment fills its gap: with NOP instructions (GNU as's
     patterns, longest first), or with zero bytes. *)
  datatype fill = Nops | Zeros

  (* A fixup that `finish` leaves, at its final offset in the code. `branch`
     tells that it is the target of a `call`, `jmp` or `jcc`. *)
  type fixup = {offset : int, kind : X64.fixkind, referent : X64.referent, addend : IntInf.int, branch : bool}

  (* What `finish` makes: the code, the fixups it left, the labels' offsets and its counts.

     The fixups it did not resolve are by offset; a label never bound has
     the offset `NONE`; `align` is the largest alignment asked for; `short`
     and `long` count the branches it made short and long, and `passes` the
     passes it took to decide. *)
  type result = {code : Word8Vector.vector, fixups : fixup list, labelOffset : X64.label -> int option,
                 align : int, short : int, long : int, passes : int}

  (* `new ()` is an empty buffer. *)
  val new : unit -> t

  (* `clear b` empties `b` for other code, which is made in the arrays it
     has. What `finish` gave before keeps its value. *)
  val clear : t -> unit

  (* `newLabel b` is a label of `b`, not yet bound to a place. *)
  val newLabel : t -> X64.label

  (* `bind (b, l)` puts `l` at the end of `b`, where the next instruction or
     datum goes. Raises `X64.Encode` if `l` is bound already. *)
  val bind : t * X64.label -> unit

  (* `here b` is a new label bound at the end of `b`. *)
  val here : t -> X64.label

  (* `external (b, l)` makes the references to `l` stay fixups and the jumps to it long.

     A linker may move what `l` names: a weak symbol. `l` may still be
     bound, and its offset is still known. *)
  val external : t * X64.label -> unit

  (* `emit (b, i)` appends the instruction `i`.

     A `Lab` operand is resolved by `finish`; a `jmp` or `jcc` to one stays
     the long form here, which `jump` would shorten. Raises `X64.Encode` if `i`
     cannot be encoded or names a label not of `b`.

     Example: `let val b = X64Buffer.new () in X64Buffer.emit (b, X64.Ret); #code (X64Buffer.finish (b, fn _ => true)) = Word8Vector.fromList [0wxC3] end` *)
  val emit : t * X64.instr -> unit

  (* `jump (b, c, v)` appends a `jmp` (`c = NONE`) or `jcc` to `v`, as short as reaches when `v` is a label.

     To a label (`Lab`) it is the shortest form that reaches, as GNU as
     decides: each starts short and only grows. To anything else it is the
     near form.

     Example: `let val b = X64Buffer.new () val l = X64Buffer.newLabel b in X64Buffer.bind (b, l); X64Buffer.jump (b, NONE, X64.Lab {label = l, add = IntInf.fromInt 0}); #code (X64Buffer.finish (b, fn _ => true)) = Word8Vector.fromList [0wxEB, 0wxFE] end` *)
  val jump : t * X64.cond option * X64.value -> unit

  (* ---- The commonest instructions, from numbers ---- *)

  (* What `emit` appends of these, made of no `X64.instr`: an opcode is its
     byte, or its two (`0x0FB6`); a width `w` is 8 for 64 bits and 0 for 32,
     or for fewer where the opcode says so, its register then none of those
     whose low byte needs a prefix (4 to 7). Each raises `X64.Encode` for a
     register that is not 0 to 15, a number that its field does not hold or
     a label not of `b`. *)

  (* `rr (b, opc, r, m)` appends the 64-bit instruction `opc` between the registers `r` and `m`, the ModRM's.

     Example: `let val b = X64Buffer.new () in X64Buffer.rr (b, 0x89, X64.rax, X64.r9); #code (X64Buffer.finish (b, fn _ => true)) = Word8Vector.fromList [0wx49, 0wx89, 0wxC1] end` *)
  val rr : t * int * int * int -> unit

  (* `rm (b, w, opc, r, base, k)` appends `opc` between `r`, a register or the opcode's extension, and the memory at `base + k`. *)
  val rm : t * int * int * int * int * int -> unit

  (* `mi8 (b, w, opc, ext, base, k, n)` appends `opc` of the memory at `base + k` and the number `n` in a byte. *)
  val mi8 : t * int * int * int * int * int * int -> unit
  (* `mi32 (b, w, opc, ext, base, k, n)` appends `opc` of the memory at `base + k` and the number `n` in 32 bits. *)
  val mi32 : t * int * int * int * int * int * int -> unit

  (* `ri (b, n, r, k)` appends the `n`th of the arithmetic operations (`add` 0, `or` 1, `and` 4, `sub` 5, `xor` 6, `cmp` 7) of 64 bits, of the register `r` and the number `k`. *)
  val ri : t * int * int * int -> unit

  (* `shift (b, n, r, k)` appends the `n`th of the shifts (`ror` 1, `shl` 4, `shr` 5, `sar` 7) of 64 bits, of the register `r` by `k`. *)
  val shift : t * int * int * int -> unit

  (* `movi (b, r, n)` appends the move of the 32 bits `n` into `r`, whose upper half becomes 0. *)
  val movi : t * int * int -> unit

  (* `rip (b, w, opc, r, to)` appends `opc` between `r`, a register or the opcode's extension, and the memory at `to`, by its distance. *)
  val rip : t * int * int * int * X64.referent -> unit

  (* `near (b, opc, s)` appends the call (`0xE8`) or the jump (`0xE9`) to the symbol `s`. *)
  val near : t * int * string -> unit

  (* `branch (b, c, l)` is `jump` to the label `l`, on the condition of the code `c` (`X64.condCode`) or, where that is ~1, always. *)
  val branch : t * int * X64.label -> unit

  (* ---- Data and alignment ---- *)

  (* `bytes (b, v)` appends the bytes of `v` as data. *)
  val bytes : t * Word8Vector.vector -> unit

  (* `zeros (b, n)` appends `n` zero bytes as data. *)
  val zeros : t * int -> unit

  (* `data (b, n, v)` appends `v` in `n` bytes (1, 2, 4 or 8), little-endian.

     A symbol or label leaves an absolute fixup (`ABS8` to `ABS64`). Raises
     `X64.Encode` if `n` is invalid, an integer datum is out of range, a symbol
     carries a relocation modifier, or a label is not of `b`. *)
  val data : t * int * X64.value -> unit

  (* `align (b, n, f)` pads `b` to a multiple of `n` bytes, a power of two, filling the gap by `f`.

     Like GNU as, a NOP fill right after data starts with a one-byte NOP.
     Raises `X64.Encode` unless `n` is a power of two. *)
  val align : t * int * fill -> unit

  (* `finish (b, resolve)` lays the code out and returns it with the fixups it did not resolve.

     It resolves the PC-relative fixups (`PC32`, `PLT32`, `PC8`) to labels
     bound in `b`, not external, for which `resolve` holds. A jump to a label
     that is unbound or external is long, its fixup `PLT32` with `branch`
     set. Raises `X64.Encode` if a resolved jump or PC-relative label reference
     does not reach. *)
  val finish : t * (fixup -> bool) -> result
end
