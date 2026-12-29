(* The AArch64 (A64) instruction set as SML constructors, its machine code
   and its text (docs/plans/performance/ir-and-optimization.md, M21).

   Area: Compiler and languages

   See also: `A64_BUFFER`, `X64` *)
signature A64 =
sig
  (* The width of an integer operation: 32 or 64 bits. *)
  datatype size = W | X

  (* The precision of a floating-point operation: single or double. *)
  datatype fsize = S | D

  (* A general register by its number, `0` to `30`; `31` is the stack pointer or zero, by the place in the instruction. *)
  type reg = int

  (* A SIMD and floating-point register by its number, `0` to `31`. *)
  type vreg = int

  (* `sp`, the stack pointer, where an instruction has one: register 31. *)
  val sp : reg
  (* `xzr`, zero when read and nothing when written, where an instruction has it: register 31. *)
  val zr : reg
  (* `x29`, the frame pointer. *)
  val fp : reg
  (* `x30`, the link register. *)
  val lr : reg

  (* The conditions, in the order of their encodings (`0` to `14`). *)
  datatype cond = EQ | NE | HS | LO | MI | PL | VS | VC | HI | LS | GE | LT | GT | LE | AL

  (* How a register operand is shifted. *)
  datatype shift = LSL | LSR | ASR | ROR

  (* How a register operand is extended, from its low 8, 16, 32 or 64 bits. *)
  datatype extend = UXTB | UXTH | UXTW | UXTX | SXTB | SXTH | SXTW | SXTX

  (* A label of a code buffer, by the number `A64Buffer.newLabel` gives it. *)
  type label = int

  (* What of a symbol an instruction names: its address, its slot in the offset table, or the high or the low 12 bits of its offset in the thread's block. *)
  datatype modifier = Plain | AtGot | AtTprelHi | AtTprelLo

  (* A distance or an offset: a number of bytes, or a symbol or a label plus a number, which are left to a fixup. *)
  datatype value = Int of int
                 | Sym of {sym : string, add : int, md : modifier}
                 | Lab of {label : label, add : int}

  (* The second operand of an arithmetic or logical instruction.

     `Imm` is 0 to 4095 and `ImmHi` the same shifted left by 12; `Low` is
     the low 12 bits of a symbol's address (an `ADD`'s alone); `Mask` is a
     logical immediate in the form `bitmask` gives; `Reg` is a register,
     `Shifted` one shifted by a number, `Extended` one extended and shifted
     left by 0 to 4 (arithmetic alone, which may then name `sp`). *)
  datatype operand = Imm of int | ImmHi of int | Low of value | Mask of int
                   | Reg of reg | Shifted of reg * shift * int | Extended of reg * extend * int

  (* The additions and subtractions; those with an `S` set the flags. *)
  datatype arith = ADD | ADDS | SUB | SUBS
  (* The logical operations; the last four take the complement of their second operand, a register; `ANDS` and `BICS` set the flags. *)
  datatype logic = AND | ORR | EOR | ANDS | BIC | ORN | EON | BICS
  (* The moves of 16 bits: into zeros, complemented, or into what the register has. *)
  datatype wide = MOVZ | MOVN | MOVK
  (* The bitfield moves, signed, into what the register has, or unsigned. *)
  datatype field = SBFM | BFM | UBFM
  (* The operations of two registers. *)
  datatype two = UDIV | SDIV | LSLV | LSRV | ASRV | RORV
  (* The operations of one register. *)
  datatype one = RBIT | REV16 | REV32 | REV | CLZ | CLS
  (* The multiplications into an addition or a subtraction. *)
  datatype mul = MADD | MSUB
  (* The high 64 bits of a product, signed or unsigned. *)
  datatype high = SMULH | UMULH
  (* The conditional selections: the second register as it is, plus one, complemented, or negated. *)
  datatype select = CSEL | CSINC | CSINV | CSNEG
  (* The conditional comparisons, with a second operand and with its negation. *)
  datatype ccmp = CCMP | CCMN

  (* What a load or a store moves: 1, 2, 4 or 8 bytes of a general register, or 4, 8 or 16 of a vector one.

     A load of less than 8 bytes into a general register extends it with
     zeros, or with its sign where the name has an `S` before the width. *)
  datatype access = LDRB | LDRH | LDRW | LDRX | LDRSBX | LDRSHX | LDRSW | STRB | STRH | STRW | STRX
                  | LDRS | LDRD | LDRQ | STRS | STRD | STRQ
  (* What a load or a store of a pair moves. *)
  datatype pair = LDPW | LDPX | LDPD | LDPQ | STPW | STPX | STPD | STPQ

  (* A memory operand.

     `Off` is a base and an offset: a multiple of the width up to 4095
     times it, or -256 to 255; `At` a base and the low 12 bits of a
     symbol's address; `Index` a base and a register extended (`UXTX`
     where it is whole), shifted by the width where the flag holds; `Pre`
     and `Post` a base moved on by the offset before or after. *)
  datatype address = Off of reg * int | At of reg * value | Index of reg * reg * extend * bool
                   | Pre of reg * int | Post of reg * int

  (* The floating-point operations of two registers. *)
  datatype fp2 = FMUL | FDIV | FADD | FSUB | FMAX | FMIN | FMAXNM | FMINNM | FNMUL
  (* The floating-point operations of one register: a move, a sign, a root, and the roundings to an integral value. *)
  datatype fp1 = FMOV | FABS | FNEG | FSQRT | FRINTN | FRINTP | FRINTM | FRINTZ | FRINTA | FRINTX | FRINTI
  (* The fused multiplications into an addition. *)
  datatype fp3 = FMADD | FMSUB | FNMADD | FNMSUB
  (* The conversions to an integer: to nearest, up, down or to zero, signed or unsigned. *)
  datatype fcvt = FCVTNS | FCVTNU | FCVTPS | FCVTPU | FCVTMS | FCVTMU | FCVTZS | FCVTZU
  (* The conversions from an integer, signed or unsigned. *)
  datatype icvt = SCVTF | UCVTF

  (* An instruction, its operands in the order of its text: destination first. *)
  datatype instr =
      Arith of arith * size * reg * reg * operand
    | Logic of logic * size * reg * reg * operand
    | Wide of wide * size * reg * int * int                  (* the 16 bits, and the shift: 0, 16, 32 or 48 *)
    | Field of field * size * reg * reg * int * int          (* immr, imms *)
    | Extr of size * reg * reg * reg * int
    | Two of two * size * reg * reg * reg
    | One of one * size * reg * reg
    | Mul of mul * size * reg * reg * reg * reg              (* rd, rn, rm, ra *)
    | High of high * reg * reg * reg
    | Select of select * size * reg * reg * reg * cond
    | CondCompare of ccmp * size * reg * operand * int * cond       (* a register, or 0 to 31; the flags otherwise, NZCV *)
    | Mem of access * reg * address
    | Pair of pair * reg * reg * address
    | Literal of access * reg * value                        (* LDRW, LDRX, LDRSW, LDRS, LDRD or LDRQ *)
    | Adr of reg * value
    | Adrp of reg * value
    | B of value
    | Bl of value
    | Bcond of cond * value
    | Cbz of size * reg * value
    | Cbnz of size * reg * value
    | Tbz of reg * int * value
    | Tbnz of reg * int * value
    | Br of reg
    | Blr of reg
    | Ret of reg
    | Nop
    | Brk of int
    | Hint of int
    | Fp1 of fp1 * fsize * vreg * vreg
    | Fp2 of fp2 * fsize * vreg * vreg * vreg
    | Fp3 of fp3 * fsize * vreg * vreg * vreg * vreg         (* rd, rn, rm, ra *)
    | Fcmp of fsize * vreg * vreg
    | FcmpZero of fsize * vreg
    | Fcsel of fsize * vreg * vreg * vreg * cond
    | FmovImm of fsize * vreg * int                          (* the immediate's eight bits *)
    | FmovToV of fsize * vreg * reg                          (* the bits of a w or an x *)
    | FmovToG of fsize * reg * vreg
    | FcvtFp of fsize * fsize * vreg * vreg                  (* to, from *)
    | Fcvt of fcvt * size * fsize * reg * vreg
    | Icvt of icvt * size * fsize * vreg * reg

  (* The relocations an instruction or a datum asks for, as ELF's AArch64 types (`R_AARCH64_CALL26` ...). *)
  datatype fixkind = CALL26 | JUMP26 | CONDBR19 | TSTBR14 | LD_PREL_LO19 | ADR_PREL_LO21 | ADR_PREL_PG_HI21
                   | ADD_ABS_LO12_NC | LDST8_ABS_LO12_NC | LDST16_ABS_LO12_NC | LDST32_ABS_LO12_NC | LDST64_ABS_LO12_NC
                   | LDST128_ABS_LO12_NC | ADR_GOT_PAGE | LD64_GOT_LO12_NC | TLSLE_ADD_TPREL_HI12
                   | TLSLE_ADD_TPREL_LO12_NC | ABS64 | ABS32 | PREL64 | PREL32

  (* What a fixup names: a symbol, or a label of a code buffer. *)
  datatype referent = ToSymbol of string | ToLabel of label

  (* A field, of the instruction or datum `offset` bytes into the buffer, that is to hold a part of `referent + addend` or of its distance from there. *)
  type fixup = {offset : int, kind : fixkind, referent : referent, addend : int}

  (* Raised for an instruction the machine has no form of, or an operand out of its range. *)
  exception Encode of string

  (* `encode i` returns the machine code of `i`, and what its field that names a symbol or a label is to hold, that field zero.

     A load or a store at an offset takes the scaled form where the offset
     is a multiple of the width, else the unscaled one, as GNU `as` does.
     The offset of the fixup is `0`.

     Example: `#1 (A64.encode (A64.Ret 30)) = 0wxD65F03C0` *)
  val encode : instr -> Word32.word * fixup option

  (* `load (d, n)` is the instructions that put the 64 bits of `n`, which is below 2^64 and not below ~2^63, into `d`.

     One where the machine has one: a move of 16 of its bits into zeros or
     ones, or a logical immediate; else a move for each 16 bits that are
     not the filling. Raises `Encode` if `d` is not a register or `n` is out
     of range.

     Example: `List.map A64.toString (A64.load (3, IntInf.fromInt ~2)) = ["movn x3, #1, lsl #0"]` *)
  val load : reg * IntInf.int -> instr list

  (* `bitmask (size, w)` is the operand of a logical instruction that means `w`, for `Mask`, or `NONE` where the machine has no immediate for it.

     Of `W` the high 32 bits are to be 0. 0 and all ones have none.

     Example: `A64.bitmask (A64.X, 0w1) = SOME 0x1000` *)
  val bitmask : size * LargeWord.word -> int option

  (* `ofBitmask (size, k)` is the number that `Mask k` means, which `bitmask` gave `k` for; raises `Encode` if `k` is not a valid logical immediate encoding for `size`. *)
  val ofBitmask : size * int -> LargeWord.word

  (* `relocate (kind, w, place, value)` is the 32 bits `w`, which lie at the address `place`, with the field that `kind` names filled for `value`.

     `value` is an address with its addend added; for `ADR_GOT_PAGE` and
     `LD64_GOT_LO12_NC` it is the slot's address, and for the two `TLSLE`
     kinds the offset from the thread's pointer. Raises `Encode` where it does
     not reach, or is not a multiple of what the field counts in, and for the
     kinds of 64 bits, `ABS64` and `PREL64`, which are the caller's. *)
  val relocate : fixkind * Word32.word * IntInf.int * IntInf.int -> Word32.word

  (* `fill (kind, w, place, value)` is `relocate` of a place and an address that are offsets in one array, and so ints. *)
  val fill : fixkind * Word32.word * int * int -> Word32.word

  (* `toString i` returns the text of `i`, as GNU `as` and LLVM read it; a label is written `.L` and its number.

     Example: `A64.toString (A64.Arith (A64.ADD, A64.X, 0, 1, A64.Imm 8)) = "add x0, x1, #8"` *)
  val toString : instr -> string

  (* `condCode c` returns the encoding of `c`, `0` to `14`. *)
  val condCode : cond -> int
  (* `negate c` is the condition that holds where `c` does not; raises `Encode` for `AL`. *)
  val negate : cond -> cond
  (* `fixkindName k` returns the ELF name of `k`, `"R_AARCH64_CALL26"` for `CALL26`. *)
  val fixkindName : fixkind -> string
  (* `fixkindCode k` returns the ELF AArch64 relocation number of `k`, `283` for `CALL26`. *)
  val fixkindCode : fixkind -> int
  (* `fixkindOfCode n` returns the kind with the ELF relocation number `n`, if it is one of these. *)
  val fixkindOfCode : int -> fixkind option
end
