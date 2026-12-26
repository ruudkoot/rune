(* The x86-64 instruction set as SML constructors, its machine code and its
   AT&T text (docs/plans/performance/ir-and-optimization.md, M12).

   Area: Compiler and languages

   See also: `X64_BUFFER`, `BYTE_BUF` *)
signature X64 =
sig
  (* The width of an integer operation: 8, 16, 32 or 64 bits. *)
  datatype size = B | W | L | Q

  (* A general register by its number, `0` (`%rax`) to `15` (`%r15`). *)
  type reg = int

  (* `%rax`, register 0. *)
  val rax : reg
  (* `%rcx`, register 1. *)
  val rcx : reg
  (* `%rdx`, register 2. *)
  val rdx : reg
  (* `%rbx`, register 3. *)
  val rbx : reg
  (* `%rsp`, register 4. *)
  val rsp : reg
  (* `%rbp`, register 5. *)
  val rbp : reg
  (* `%rsi`, register 6. *)
  val rsi : reg
  (* `%rdi`, register 7. *)
  val rdi : reg
  (* `%r8`, register 8. *)
  val r8 : reg
  (* `%r9`, register 9. *)
  val r9 : reg
  (* `%r10`, register 10. *)
  val r10 : reg
  (* `%r11`, register 11. *)
  val r11 : reg
  (* `%r12`, register 12. *)
  val r12 : reg
  (* `%r13`, register 13. *)
  val r13 : reg
  (* `%r14`, register 14. *)
  val r14 : reg
  (* `%r15`, register 15. *)
  val r15 : reg

  (* The sixteen conditions, in the order of their encodings (`0` to `15`). *)
  datatype cond = Ov | NoOv | Below | AboveEq | Equal | NotEqual | BelowEq | Above
                | Sign | NoSign | Parity | NoParity | Less | GreaterEq | LessEq | Greater

  (* How a symbol is reached: as itself, through the PLT, through the GOT, or as an offset into the thread's block (local-exec, or initial-exec through the GOT). *)
  datatype modifier = Plain | AtPlt | AtGotPcRel | AtTpOff | AtGotTpOff

  (* A label of a code buffer, by the number `X64Buffer.newLabel` gives it. *)
  type label = int

  (* A displacement or an immediate: a number, a symbol plus a number, or a label plus a number; the last two are left to a fixup. *)
  datatype value = Int of IntInf.int
                 | Sym of {sym : string, add : IntInf.int, md : modifier}
                 | Lab of {label : label, add : IntInf.int}

  (* A memory operand: base + index * scale + displacement, or relative to the next instruction (`%rip`). *)
  datatype mem = Base of {base : reg option, index : (reg * int) option, disp : value}
               | Rip of value

  (* An operand: a general register (its width the instruction's), an xmm register, an immediate, or memory. *)
  datatype operand = R of reg
                   | X of int
                   | I of value
                   | M of mem

  (* The eight arithmetic and logic operations of the `00`-`3F` opcodes. *)
  datatype alu = ADD | OR | ADC | SBB | AND | SUB | XOR | CMP
  (* The shifts and rotations of group 2. *)
  datatype shift = ROL | ROR | RCL | RCR | SHL | SHR | SAR
  (* The one-operand operations of group 3. *)
  datatype unop = NOT | NEG | MUL | IMUL | DIV | IDIV
  (* The bit tests. *)
  datatype bitop = BT | BTS | BTR | BTC
  (* A shift's count: one, `%cl`, or an immediate. *)
  datatype count = One | CL | Count of int

  (* SSE2 operations of the form op xmm/mem, xmm (SD scalar double, SS scalar single, PD/PS packed). *)
  datatype sse = ADDSD | SUBSD | MULSD | DIVSD | SQRTSD | MINSD | MAXSD
               | ADDSS | SUBSS | MULSS | DIVSS | SQRTSS
               | UCOMISD | COMISD | UCOMISS | COMISS
               | ANDPD | ANDNPD | ORPD | XORPD | ANDPS | XORPS | PXOR
               | CVTSS2SD | CVTSD2SS | MOVAPD | MOVAPS | UNPCKLPD

  (* The target of a call or a jump: `rel32`, `rel8`, or through a register or memory. *)
  datatype target = Near of value | Short of value | Ind of operand

  (* An instruction, its operands in AT&T order: source first, destination last. *)
  datatype instr =
      Alu of alu * size * operand * operand
    | Mov of size * operand * operand
    | MovAbs of IntInf.int * reg                 (* movabs $imm64, %r64 *)
    | Movzx of size * size * operand * reg       (* from, to *)
    | Movsx of size * size * operand * reg       (* from, to; L to Q is movslq *)
    | Lea of size * mem * reg
    | Test of size * operand * operand
    | Inc of size * operand
    | Dec of size * operand
    | Un of unop * size * operand
    | Imul2 of size * operand * reg
    | Imul3 of size * value * operand * reg
    | Shift of shift * size * count * operand
    | Bit of bitop * size * operand * operand    (* bit (register or immediate), base *)
    | Xchg of size * operand * operand
    | Cmpxchg of size * reg * mem                (* locked: the register stored where memory is %rax's *)
    | Push of operand
    | Pop of operand
    | Call of target
    | Jmp of target
    | Jcc of cond * target
    | Setcc of cond * operand
    | Cmov of cond * size * operand * reg
    | Ret | Ud2 | Nop | Hlt | Int3 | Leave
    | Cqo | Cdq | Cltq | Cwtl
    | Sse of sse * operand * int                 (* source, destination xmm *)
    | MovSd of operand * operand                 (* xmm or mem, xmm or mem *)
    | MovSs of operand * operand
    | MovQ of operand * operand                  (* between xmm and r64, xmm and xmm or mem *)
    | MovD of operand * operand                  (* between xmm and r32 *)
    | Cvtsi2sd of size * operand * int
    | Cvtsi2ss of size * operand * int
    | Cvttsd2si of size * operand * reg
    | Cvtsd2si of size * operand * reg
    | Roundsd of int * operand * int

  (* The relocations an instruction asks for, as ELF's x86-64 types (`R_X86_64_PC32` ...). *)
  datatype fixkind = PC32 | PLT32 | GOTPCREL | GOTPCRELX | REX_GOTPCRELX
                   | ABS8 | ABS16 | ABS32 | ABS32S | ABS64 | TPOFF32 | GOTTPOFF | PC8

  (* What a fixup names: a symbol, or a label of a code buffer. *)
  datatype referent = ToSymbol of string | ToLabel of label

  (* A field `offset` bytes into the buffer that holds `referent + addend`, minus the field's own address for the PC-relative kinds, as ELF's RELA wants. *)
  type fixup = {offset : int, kind : fixkind, referent : referent, addend : IntInf.int}

  (* Raised for an instruction the encoder has no form of, or an operand out of its range. *)
  exception Encode of string

  (* `encode (buf, i)` appends the machine code of `i` to `buf` and returns the fields that name symbols or labels.

     It chooses the forms GNU `as` chooses: the shortest immediate and
     displacement, the accumulator forms, `89` for a move between registers,
     `d1` for a shift by one. A `Jmp` or `Jcc` to a value is encoded as given
     (`Near` five or six bytes, `Short` two); `X64Buffer.emit` relaxes jumps
     to labels. *)
  val encode : ByteBuf.t * instr -> fixup list

  (* The most bytes one instruction takes: 15. *)
  val maxLength : int

  (* `encodeInto (a, p, fixups, i)` writes the machine code of `i` into `a` from `p` and returns where it ends.

     The fields that name symbols or labels go in front of `!fixups`, the
     last first, with their offsets in `a`. The forms are `encode`'s. The caller leaves room for `maxLength` bytes;
     the bytes of a field left for a fixup are written as zeros. It is how
     `X64Buffer` encodes, without a copy. *)
  val encodeInto : Word8Array.array * int * fixup list ref * instr -> int

  (* `toString i` returns the AT&T text of `i`, as GNU `as` reads it; a label is written `.L` and its number.

     Example: `X64.toString (X64.Ret) = "ret"` *)
  val toString : instr -> string

  (* `imm n` is the value `Int (IntInf.fromInt n)`. *)
  val imm : int -> value

  (* `regName (size, r)` returns the AT&T name of register `r` at `size`, `"%eax"` for `(L, 0)`. *)
  val regName : size * reg -> string
  (* `condName c` returns the mnemonic suffix of `c`, `"ne"` for `NotEqual`. *)
  val condName : cond -> string
  (* `condCode c` returns the encoding of `c`, `0` to `15`. *)
  val condCode : cond -> int
  (* `condOfCode n` returns the condition encoded `n`, `0` to `15`; raises `Subscript` otherwise. *)
  val condOfCode : int -> cond
  (* `fitsS8 n` holds when `n` is in [-128, 127]. *)
  val fitsS8 : IntInf.int -> bool
  (* `fitsS32 n` holds when `n` is in [-2^31, 2^31 - 1]. *)
  val fitsS32 : IntInf.int -> bool
  (* `fixkindName k` returns the ELF name of `k`, `"R_X86_64_PLT32"` for `PLT32`. *)
  val fixkindName : fixkind -> string
  (* `fixkindCode k` returns the ELF x86-64 relocation number of `k`, `4` for `PLT32`. *)
  val fixkindCode : fixkind -> int
  (* `fixkindSize k` returns the width of `k`'s field in bytes: 1, 2, 4 or 8. *)
  val fixkindSize : fixkind -> int
  (* `pcRelative k` holds for the kinds relative to the field's address (`PC32`, `PLT32`, the GOT ones, `PC8`). *)
  val pcRelative : fixkind -> bool
end
