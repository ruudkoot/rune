(* The x86-64 encoder and printer (x64_sig.sml), from E14's prototype. Each
   instruction becomes its legacy prefix, REX, opcode, ModRM, SIB,
   displacement and immediate, in the forms GNU as chooses (the forms test
   checks it byte for byte on 45,868 forms): the shortest immediate and
   displacement, the accumulator forms, 89 for a move between registers, d1
   for a shift by one. Numbers are IntInf.int, so that 32- and 64-bit fields
   need no more than a 31-bit int; a number the host's int holds is written
   through an int. An instruction is written straight into an array, one
   Word8Array.update a byte, and its fixups go on a list the caller keeps.

   Implements: X64 *)
structure X64 :> X64 =
struct
  datatype size = B | W | L | Q
  type reg = int
  val rax = 0 val rcx = 1 val rdx = 2 val rbx = 3 val rsp = 4 val rbp = 5 val rsi = 6 val rdi = 7
  val r8 = 8 val r9 = 9 val r10 = 10 val r11 = 11 val r12 = 12 val r13 = 13 val r14 = 14 val r15 = 15

  datatype cond = Ov | NoOv | Below | AboveEq | Equal | NotEqual | BelowEq | Above
                | Sign | NoSign | Parity | NoParity | Less | GreaterEq | LessEq | Greater

  datatype modifier = Plain | AtPlt | AtGotPcRel | AtTpOff | AtGotTpOff
  type label = int
  datatype value = Int of IntInf.int
                 | Sym of {sym : string, add : IntInf.int, md : modifier}
                 | Lab of {label : label, add : IntInf.int}
  datatype mem = Base of {base : reg option, index : (reg * int) option, disp : value}
               | Rip of value
  datatype operand = R of reg | X of int | I of value | M of mem

  datatype alu = ADD | OR | ADC | SBB | AND | SUB | XOR | CMP
  datatype shift = ROL | ROR | RCL | RCR | SHL | SHR | SAR
  datatype unop = NOT | NEG | MUL | IMUL | DIV | IDIV
  datatype bitop = BT | BTS | BTR | BTC
  datatype count = One | CL | Count of int
  datatype sse = ADDSD | SUBSD | MULSD | DIVSD | SQRTSD | MINSD | MAXSD
               | ADDSS | SUBSS | MULSS | DIVSS | SQRTSS
               | UCOMISD | COMISD | UCOMISS | COMISS
               | ANDPD | ANDNPD | ORPD | XORPD | ANDPS | XORPS | PXOR
               | CVTSS2SD | CVTSD2SS | MOVAPD | MOVAPS | UNPCKLPD
  datatype target = Near of value | Short of value | Ind of operand

  datatype instr =
      Alu of alu * size * operand * operand
    | Mov of size * operand * operand
    | MovAbs of IntInf.int * reg
    | Movzx of size * size * operand * reg
    | Movsx of size * size * operand * reg
    | Lea of size * mem * reg
    | Test of size * operand * operand
    | Inc of size * operand
    | Dec of size * operand
    | Un of unop * size * operand
    | Imul2 of size * operand * reg
    | Imul3 of size * value * operand * reg
    | Shift of shift * size * count * operand
    | Bit of bitop * size * operand * operand
    | Xchg of size * operand * operand
    | Cmpxchg of size * reg * mem
    | Push of operand
    | Pop of operand
    | Call of target
    | Jmp of target
    | Jcc of cond * target
    | Setcc of cond * operand
    | Cmov of cond * size * operand * reg
    | Ret | Ud2 | Nop | Hlt | Int3 | Leave
    | Cqo | Cdq | Cltq | Cwtl
    | Sse of sse * operand * int
    | MovSd of operand * operand
    | MovSs of operand * operand
    | MovQ of operand * operand
    | MovD of operand * operand
    | Cvtsi2sd of size * operand * int
    | Cvtsi2ss of size * operand * int
    | Cvttsd2si of size * operand * reg
    | Cvtsd2si of size * operand * reg
    | Roundsd of int * operand * int

  datatype fixkind = PC32 | PLT32 | GOTPCREL | GOTPCRELX | REX_GOTPCRELX
                   | ABS8 | ABS16 | ABS32 | ABS32S | ABS64 | TPOFF32 | GOTTPOFF | PC8
  datatype referent = ToSymbol of string | ToLabel of label
  type fixup = {offset : int, kind : fixkind, referent : referent, addend : IntInf.int}

  exception Encode of string
  fun bad s = raise Encode s

  (* ---- numbers ---- *)
  val zero = IntInf.fromInt 0
  fun pow2 k = IntInf.pow (IntInf.fromInt 2, k)
  val two8 = IntInf.fromInt 256
  val two15 = pow2 15
  val two16 = IntInf.fromInt 65536
  val two31 = pow2 31
  val two32 = pow2 32
  val two63 = pow2 63
  val two64 = pow2 64
  val minS8 = IntInf.fromInt ~128
  val maxS8 = IntInf.fromInt 127
  val minS16 = IntInf.~ two15
  val minS32 = IntInf.~ two31
  val maxS32 = IntInf.- (two31, IntInf.fromInt 1)
  val minS64 = IntInf.~ two63

  fun fitsS8 n = IntInf.>= (n, minS8) andalso IntInf.<= (n, maxS8)
  fun fitsS32 n = IntInf.>= (n, minS32) andalso IntInf.<= (n, maxS32)
  fun fitsU8 n = IntInf.>= (n, zero) andalso IntInf.< (n, two8)
  fun fits64 n = IntInf.>= (n, minS64) andalso IntInf.< (n, two64)
  fun fitsImm (size, n) =
    case size of
      B => IntInf.>= (n, minS8) andalso IntInf.< (n, two8)
    | W => IntInf.>= (n, minS16) andalso IntInf.< (n, two16)
    | L => IntInf.>= (n, minS32) andalso IntInf.< (n, two32)
    | Q => fitsS32 n
  fun checkS8 (what, n) = if fitsS8 n then () else bad (what ^ " out of signed 8-bit range")
  fun checkU8 (what, n) = if fitsU8 n then () else bad (what ^ " out of unsigned 8-bit range")
  fun checkU8Int (what, n) = if n >= 0 andalso n <= 255 then () else bad (what ^ " out of unsigned 8-bit range")
  fun checkS32 (what, n) = if fitsS32 n then () else bad (what ^ " out of signed 32-bit range")
  fun check64 (what, n) = if fits64 n then () else bad (what ^ " out of 64-bit range")
  fun checkImm (size, n) = if fitsImm (size, n) then () else bad "immediate out of range"
  fun checkReg r = if r >= 0 andalso r <= 15 then () else bad "register out of range"
  fun isZero n = n = zero
  fun imm n = Int (IntInf.fromInt n)

  fun condCode c =
    case c of
      Ov => 0 | NoOv => 1 | Below => 2 | AboveEq => 3 | Equal => 4 | NotEqual => 5 | BelowEq => 6 | Above => 7
    | Sign => 8 | NoSign => 9 | Parity => 10 | NoParity => 11 | Less => 12 | GreaterEq => 13 | LessEq => 14
    | Greater => 15
  val conds = Vector.fromList [Ov, NoOv, Below, AboveEq, Equal, NotEqual, BelowEq, Above,
                               Sign, NoSign, Parity, NoParity, Less, GreaterEq, LessEq, Greater]
  fun condOfCode n = Vector.sub (conds, n)
  val condNames = Vector.fromList ["o", "no", "b", "ae", "e", "ne", "be", "a",
                                   "s", "ns", "p", "np", "l", "ge", "le", "g"]
  fun condName c = Vector.sub (condNames, condCode c)

  fun fixkindName k =
    case k of
      PC32 => "R_X86_64_PC32" | PLT32 => "R_X86_64_PLT32" | GOTPCREL => "R_X86_64_GOTPCREL"
    | GOTPCRELX => "R_X86_64_GOTPCRELX" | REX_GOTPCRELX => "R_X86_64_REX_GOTPCRELX"
    | ABS8 => "R_X86_64_8" | ABS16 => "R_X86_64_16" | ABS32 => "R_X86_64_32" | ABS32S => "R_X86_64_32S"
    | ABS64 => "R_X86_64_64" | TPOFF32 => "R_X86_64_TPOFF32" | GOTTPOFF => "R_X86_64_GOTTPOFF"
    | PC8 => "R_X86_64_PC8"
  fun fixkindCode k =
    case k of
      PC32 => 2 | PLT32 => 4 | GOTPCREL => 9 | GOTPCRELX => 41 | REX_GOTPCRELX => 42
    | ABS8 => 14 | ABS16 => 12 | ABS32 => 10 | ABS32S => 11 | ABS64 => 1 | TPOFF32 => 23 | GOTTPOFF => 22
    | PC8 => 15
  fun fixkindSize k =
    case k of ABS8 => 1 | PC8 => 1 | ABS16 => 2 | ABS64 => 8 | _ => 4
  fun pcRelative k =
    case k of
      PC32 => true | PLT32 => true | GOTPCREL => true | GOTPCRELX => true | REX_GOTPCRELX => true
    | GOTTPOFF => true | PC8 => true | _ => false

  (* ---- bytes ---- *)
  (* The encoder writes an instruction into an array from a position and
     returns where it ends; the caller leaves room for maxLength bytes. *)
  val maxLength = 15

  (* the low eight bits of n *)
  fun put (a, p, n : int) = (Word8Array.update (a, p, Word8.fromInt n); p + 1)

  (* the low `count` bytes (1, 2, 4 or 8) of an int, little-endian (div
     floors, so a negative number gives its two's complement) *)
  fun putInt4 (a, p, n : int) =
    (put (a, p, n); put (a, p + 1, n div 0x100); put (a, p + 2, n div 0x10000); put (a, p + 3, n div 0x1000000))
  fun putInt (a, p, n : int, count : int) =
    if count = 4 then putInt4 (a, p, n)
    else if count = 1 then put (a, p, n)
    else if count = 2 then (put (a, p, n); put (a, p + 1, n div 0x100))
    else putInt (a, putInt4 (a, p, n), n div 0x1000000 div 0x100, count - 4)

  (* of an IntInf.int, sixteen bits at a time *)
  fun putBig (a, p, v : IntInf.int, count : int) =
    if count <= 0 then p
    else
      let val r = IntInf.toInt (IntInf.mod (v, two16))
      in
        if count = 1 then put (a, p, r)
        else (put (a, p, r); put (a, p + 1, r div 256); putBig (a, p + 2, IntInf.div (v, two16), count - 2))
      end

  (* of an IntInf.int: through an int when the host's int holds it *)
  fun putNum (a, p, v, count) = putInt (a, p, IntInf.toInt v, count) handle Overflow => putBig (a, p, v, count)
  fun putNum4 (a, p, v) = putInt4 (a, p, IntInf.toInt v) handle Overflow => putBig (a, p, v, 4)

  fun zeros (a, p, count) =
    if count = 4 then (put (a, p, 0); put (a, p + 1, 0); put (a, p + 2, 0); put (a, p + 3, 0))
    else if count <= 0 then p
    else zeros (a, put (a, p, 0), count - 1)

  (* an opcode of one to three bytes, kept in an int: 0F 3A 0B is 0x0F3A0B *)
  fun opcode (a, p, opc : int) =
    if opc < 0x100 then put (a, p, opc)
    else if opc < 0x10000 then (put (a, p, opc div 0x100); put (a, p + 1, opc))
    else (put (a, p, opc div 0x10000); put (a, p + 1, opc div 0x100); put (a, p + 2, opc))

  (* A field of `bytes` bytes holding v, with `tl` bytes after it in the
     instruction: a number, or zeros and a fixup put in front of !fx. A
     PC-relative field holds S + A - P, so its addend counts back from the
     end of the instruction to the field. *)
  fun checkVal (v, bytes, kind) =
    case v of
      Int n =>
        if bytes = 1 then checkS8 ("displacement", n)
        else if bytes = 4 then checkS32 ("displacement", n)
        else ()
    | Sym {md, ...} =>
        (case md of
           Plain => ()
         | AtPlt =>
             if bytes = 4 andalso (kind = PC32 orelse kind = PLT32) then ()
             else bad "@PLT requires a 32-bit PC-relative field"
         | AtTpOff =>
             if bytes = 4 andalso not (pcRelative kind) then ()
             else bad "@tpoff requires a 32-bit non-PC-relative field"
         | AtGotTpOff =>
             if bytes = 4 andalso kind = PC32 then ()
             else bad "@gottpoff requires a RIP-relative field"
         | AtGotPcRel =>
             (case kind of
                GOTPCREL => ()
              | GOTPCRELX => ()
              | REX_GOTPCRELX => ()
              | _ => bad "@GOTPCREL requires a RIP-relative field"))
    | Lab _ => ()

  fun fixup (a, p, fx, kind, referent, add, bytes, tl) =
    (fx := {offset = p, kind = kind, referent = referent,
            addend = if pcRelative kind then IntInf.- (add, IntInf.fromInt (bytes + tl)) else add} :: !fx;
     zeros (a, p, bytes))
  fun field (a, p, fx, v, bytes, kind, tl) =
    (checkVal (v, bytes, kind);
     case v of
       Int n => putNum (a, p, n, bytes)
     | Sym {sym, add, md} =>
         let
           val kind = case md of
                        Plain => kind
                      | AtPlt => PLT32
                      | AtTpOff => TPOFF32
                      | AtGotTpOff => GOTTPOFF
                      | AtGotPcRel => kind
         in fixup (a, p, fx, kind, ToSymbol sym, add, bytes, tl) end
     | Lab {label, add} => fixup (a, p, fx, kind, ToLabel label, add, bytes, tl))

  fun immKind (size, bytes) =
    case bytes of 1 => ABS8 | 2 => ABS16 | _ => (case size of Q => ABS32S | _ => ABS32)
  fun izBytes size = case size of B => 1 | W => 2 | _ => 4
  fun checkImmVal (size, v) =
    case v of
      Int k => checkImm (size, k)
    | Sym _ => let val z = izBytes size in checkVal (v, z, immKind (size, z)) end
    | Lab _ => ()
  (* an immediate: the instruction's last field *)
  fun immField (a, p, fx, size, v, bytes) =
    case v of
      Int n => if bytes = 4 then putNum4 (a, p, n) else putNum (a, p, n, bytes)
    | _ => field (a, p, fx, v, bytes, immKind (size, bytes), 0)

  (* An immediate as the operation sees it: GNU as takes $65535 for a 16-bit
     operand as -1, and so encodes it in one byte. *)
  fun signExt (k, m, h) =
    let val r = IntInf.mod (k, m) in if IntInf.>= (r, h) then IntInf.- (r, m) else r end
  fun normal (size, k) =
    case size of
      B => signExt (k, two8, IntInf.fromInt 128)
    | W => signExt (k, two16, two15)
    | L => signExt (k, two32, two31)
    | Q => k

  (* ---- ModRM, SIB, displacement ---- *)
  fun scaleBits s = case s of 1 => 0 | 2 => 1 | 4 => 2 | 8 => 3 | _ => bad "scale"

  (* A byte register 4..7 (spl bpl sil dil) needs a REX, or it is ah ch dh bh. *)
  fun lowByte (isByte, r) = isByte andalso r >= 4 andalso r <= 7

  (* the prefix (0 for none) and the REX (0x40 + rex), which a byte
     register 4..7 needs even when rex is 0 *)
  fun prefixes (a, p, pfx, rex, needRex) =
    let val p = if pfx = 0 then p else put (a, p, pfx)
    in if rex = 0 then (if needRex then put (a, p, 0x40) else p) else put (a, p, 0x40 + rex) end

  (* ModRM (rf the reg field shifted, a register or an opcode's extension),
     SIB and displacement of a memory operand, `tl` bytes of immediate after
     it; gotx: the instruction is one a linker may relax through the GOT,
     rexed: it has a REX *)
  fun memTail (a, p, fx, rf, m, gotx, rexed, tl) =
    case m of
      Base {base = SOME base, index, disp} =>
        let
          val b = base mod 8
          (* the displacement's mode: none, disp8 or disp32 *)
          val md =
            case disp of
              Int n => if isZero n then (if b = 5 then 64 else 0) else if fitsS8 n then 64 else 128
            | _ => 128
          val p =
            case index of
              NONE =>
                if b = 4 then put (a, put (a, p, md + rf + 4), 0x24) else put (a, p, md + rf + b)
            | SOME (i, s) =>
                if i = 4 then bad "%rsp as an index"
                else put (a, put (a, p, md + rf + 4), scaleBits s * 64 + (i mod 8) * 8 + b)
        in
          if md = 0 then p
          else if md = 64 then (case disp of Int n => put (a, p, IntInf.toInt n) | _ => p)
          else field (a, p, fx, disp, 4, ABS32S, tl)
        end
    | Rip v =>
        let
          val kind = case v of
                       Sym {md = AtGotPcRel, ...} =>
                         if gotx then (if rexed then REX_GOTPCRELX else GOTPCRELX) else GOTPCREL
                     | _ => PC32
        in field (a, put (a, p, rf + 5), fx, v, 4, kind, tl) end
    | Base {base = NONE, index = NONE, disp} => field (a, put (a, put (a, p, rf + 4), 0x25), fx, disp, 4, ABS32S, tl)
    | Base {base = NONE, index = SOME (i, s), disp} =>
        if i = 4 then bad "%rsp as an index"
        else field (a, put (a, put (a, p, rf + 4), scaleBits s * 64 + (i mod 8) * 8 + 5), fx, disp, 4, ABS32S, tl)

  (* [prefix] [REX] opcode ModRM [SIB] [disp]: pfx 0 for none, w 8 for REX.W
     (else 0), reg the ModRM.reg field, rb that it is a byte register. A
     register r/m (xb: a byte register): *)
  fun emitReg (a, p, pfx, w, opc, reg, rb, x, xb) =
    let
      val () = (checkReg reg; checkReg x)
      val rex = w + (reg div 8) * 4 + x div 8
      val p = if pfx = 0 then p else put (a, p, pfx)
      val p = if rex = 0 then (if lowByte (rb, reg) orelse lowByte (xb, x) then put (a, p, 0x40) else p)
              else put (a, p, 0x40 + rex)
      val p = if opc < 0x100 then put (a, p, opc) else opcode (a, p, opc)
    in put (a, p, 0xC0 + (reg mod 8) * 8 + x mod 8) end

  (* a memory r/m, `tl` bytes of immediate after it; a base and a number
     for displacement, the commonest, in line *)
  fun emitMem (a, p, fx, pfx, w, opc, reg, rb, m, gotx, tl) =
    case m of
      Base {base = SOME base, index = NONE, disp = Int n} =>
        let
          val () = (checkReg reg; checkReg base)
          val rex = w + (reg div 8) * 4 + base div 8
          val p = if pfx = 0 then p else put (a, p, pfx)
          val p = if rex = 0 then (if lowByte (rb, reg) then put (a, p, 0x40) else p) else put (a, p, 0x40 + rex)
          val p = if opc < 0x100 then put (a, p, opc) else opcode (a, p, opc)
          val rf = (reg mod 8) * 8
          val b = base mod 8
        in
          if b = 4 then
            if isZero n then put (a, put (a, p, rf + 4), 0x24)
            else if fitsS8 n then put (a, put (a, put (a, p, 0x44 + rf), 0x24), IntInf.toInt n)
            else (checkS32 ("displacement", n); putNum4 (a, put (a, put (a, p, 0x84 + rf), 0x24), n))
          else if isZero n andalso b <> 5 then put (a, p, rf + b)
          else if fitsS8 n then put (a, put (a, p, 0x40 + rf + b), IntInf.toInt n)
          else (checkS32 ("displacement", n); putNum4 (a, put (a, p, 0x80 + rf + b), n))
        end
    | Base {base = SOME base, index = SOME (i, s), disp = Int n} =>
        let
          val () = (checkReg reg; checkReg base; checkReg i; if i = 4 then bad "%rsp as an index" else ())
          val b = base mod 8
          val sib = scaleBits s * 64 + (i mod 8) * 8 + b
          val rex = w + (reg div 8) * 4 + (i div 8) * 2 + base div 8
          val p = if pfx = 0 then p else put (a, p, pfx)
          val p = if rex = 0 then (if lowByte (rb, reg) then put (a, p, 0x40) else p) else put (a, p, 0x40 + rex)
          val p = if opc < 0x100 then put (a, p, opc) else opcode (a, p, opc)
          val rf = (reg mod 8) * 8
        in
          if isZero n andalso b <> 5 then put (a, put (a, p, rf + 4), sib)
          else if fitsS8 n then put (a, put (a, put (a, p, 0x44 + rf), sib), IntInf.toInt n)
          else (checkS32 ("displacement", n); putNum4 (a, put (a, put (a, p, 0x84 + rf), sib), n))
        end
    | _ =>
        let
          val () = checkReg reg
          val rex = w + (reg div 8) * 4
                    + (case m of
                         Base {base, index, ...} =>
                           (case index of
                              SOME (i, s) =>
                                (checkReg i;
                                 if i = 4 then bad "%rsp as an index" else ();
                                 ignore (scaleBits s);
                                 (i div 8) * 2)
                            | NONE => 0)
                           + (case base of SOME x => (checkReg x; x div 8) | NONE => 0)
                       | Rip _ => 0)
          val needRex = lowByte (rb, reg)
          val p = prefixes (a, p, pfx, rex, needRex)
        in memTail (a, opcode (a, p, opc), fx, (reg mod 8) * 8, m, gotx, rex > 0 orelse needRex, tl) end

  (* a general-purpose register or memory r/m *)
  fun emitGPRM (a, p, fx, pfx, w, opc, reg, rb, rm, xb, gotx, tl) =
    case rm of
      R x => emitReg (a, p, pfx, w, opc, reg, rb, x, xb)
    | M m => emitMem (a, p, fx, pfx, w, opc, reg, rb, m, gotx, tl)
    | X _ => bad "an xmm register where a general register or memory is wanted"
    | I _ => bad "an immediate where a register or memory is wanted"

  (* an xmm register or memory r/m *)
  fun emitXmmRM (a, p, fx, pfx, w, opc, reg, rm, tl) =
    case rm of
      X x => emitReg (a, p, pfx, w, opc, reg, false, x, false)
    | M m => emitMem (a, p, fx, pfx, w, opc, reg, false, m, false, tl)
    | R _ => bad "a general register where an xmm register or memory is wanted"
    | I _ => bad "an immediate where a register or memory is wanted"

  (* An opcode with the register in its low three bits (push, pop, mov imm). *)
  fun emitO (a, p, pfx, w, opc, reg, isByte) =
    (checkReg reg;
     put (a, prefixes (a, p, pfx, w + reg div 8, lowByte (isByte, reg)), opc + reg mod 8))

  fun sizePfx size = case size of W => 0x66 | _ => 0
  fun wOf size = case size of Q => 8 | _ => 0
  fun isB size = case size of B => true | _ => false
  fun isL size = case size of L => true | _ => false
  fun isAcc opd = case opd of R 0 => true | _ => false

  (* A general form: opcode with the size's prefix and REX.W; reg and rm
     (regIsReg: reg is a register, not an opcode's extension). GOT relaxation
     (gotx) applies only to 32- and 64-bit operations. *)
  fun gen (a, p, fx, size, opc, reg, regIsReg, rm, gotx, tl) =
    case size of
      Q => emitGPRM (a, p, fx, 0, 8, opc, reg, false, rm, false, gotx, tl)
    | L => emitGPRM (a, p, fx, 0, 0, opc, reg, false, rm, false, gotx, tl)
    | B => emitGPRM (a, p, fx, 0, 0, opc, reg, regIsReg, rm, true, false, tl)
    | W => emitGPRM (a, p, fx, 0x66, 0, opc, reg, false, rm, false, false, tl)

  (* an accumulator form: prefix, REX.W, the opcode alone *)
  fun acc (a, p, size, opc) =
    put (a, (case size of W => put (a, p, 0x66) | Q => put (a, p, 0x48) | _ => p), opc)

  fun aluIndex al = case al of ADD => 0 | OR => 1 | ADC => 2 | SBB => 3 | AND => 4 | SUB => 5 | XOR => 6 | CMP => 7
  fun shiftIndex s = case s of ROL => 0 | ROR => 1 | RCL => 2 | RCR => 3 | SHL => 4 | SHR => 5 | SAR => 7
  fun unIndex u = case u of NOT => 2 | NEG => 3 | MUL => 4 | IMUL => 5 | DIV => 6 | IDIV => 7

  (* the prefix and the byte after 0F *)
  fun sseOp s =
    case s of
      ADDSD => (0xF2, 0x58) | SUBSD => (0xF2, 0x5C) | MULSD => (0xF2, 0x59) | DIVSD => (0xF2, 0x5E)
    | SQRTSD => (0xF2, 0x51) | MINSD => (0xF2, 0x5D) | MAXSD => (0xF2, 0x5F)
    | ADDSS => (0xF3, 0x58) | SUBSS => (0xF3, 0x5C) | MULSS => (0xF3, 0x59) | DIVSS => (0xF3, 0x5E)
    | SQRTSS => (0xF3, 0x51)
    | UCOMISD => (0x66, 0x2E) | COMISD => (0x66, 0x2F) | UCOMISS => (0, 0x2E) | COMISS => (0, 0x2F)
    | ANDPD => (0x66, 0x54) | ANDNPD => (0x66, 0x55) | ORPD => (0x66, 0x56) | XORPD => (0x66, 0x57)
    | ANDPS => (0, 0x54) | XORPS => (0, 0x57) | PXOR => (0x66, 0xEF)
    | CVTSS2SD => (0xF3, 0x5A) | CVTSD2SS => (0xF2, 0x5A) | MOVAPD => (0x66, 0x28) | MOVAPS => (0, 0x28)
    | UNPCKLPD => (0x66, 0x14)

  (* an SSE form with an xmm or memory r/m: prefix, REX, 0F and the rest of the opcode *)
  fun sseXmmRM (a, p, fx, pfx, w, opc, reg, rm, tl) =
    emitXmmRM (a, p, fx, pfx, w, (if opc >= 0x100 then 0x0F0000 else 0x0F00) + opc, reg, rm, tl)

  (* an SSE form with a general register or memory r/m *)
  fun sseGPRM (a, p, fx, pfx, w, opc, reg, rm, tl) =
    emitGPRM (a, p, fx, pfx, w, (if opc >= 0x100 then 0x0F0000 else 0x0F00) + opc, reg, false, rm, false, false, tl)

  fun encodeInto (a, p, fx, ins) : int =
    case ins of
      Alu (al, size, I v, dst) =>
        let
          val () = checkImmVal (size, v)
          val n = aluIndex al
          val short = case v of
                        Int k => (case size of Q => fitsS8 k | B => false | _ => fitsS8 (normal (size, k)))
                      | _ => false
        in
          if short then (case v of Int k => putNum (a, gen (a, p, fx, size, 0x83, n, false, dst, false, 1), k, 1)
                                 | _ => p)
          else
            let val z = izBytes size
            in
              if isAcc dst then immField (a, acc (a, p, size, n * 8 + (if isB size then 4 else 5)), fx, size, v, z)
              else immField (a, gen (a, p, fx, size, if isB size then 0x80 else 0x81, n, false, dst, false, z), fx, size, v, z)
            end
        end
    | Alu (al, size, R s, dst) => gen (a, p, fx, size, aluIndex al * 8 + (if isB size then 0 else 1), s, true, dst, false, 0)
    | Alu (al, size, src as M _, R d) =>
        gen (a, p, fx, size, aluIndex al * 8 + (if isB size then 2 else 3), d, true, src, true, 0)
    | Alu _ => bad "alu operands"

    | Mov (size, R s, dst) => gen (a, p, fx, size, if isB size then 0x88 else 0x89, s, true, dst, false, 0)
    | Mov (size, src as M _, R d) => gen (a, p, fx, size, if isB size then 0x8A else 0x8B, d, true, src, true, 0)
    | Mov (size, I v, dst as R d) =>
        (case size of
           Q =>
             (case v of
                Int k =>
                  if fitsS32 k then immField (a, gen (a, p, fx, Q, 0xC7, 0, false, dst, false, 4), fx, Q, v, 4)
                  else (check64 ("immediate", k); putNum (a, emitO (a, p, 0, 8, 0xB8, d, false), k, 8))
              | _ =>
                  (checkImmVal (Q, v);
                   immField (a, gen (a, p, fx, Q, 0xC7, 0, false, dst, false, 4), fx, Q, v, 4)))
         | _ =>
             (checkImmVal (size, v);
              immField (a, emitO (a, p, sizePfx size, 0, if isB size then 0xB0 else 0xB8, d, isB size), fx, size, v,
                        izBytes size)))
    | Mov (size, I v, dst as M _) =>
        let
          val () = checkImmVal (size, v)
          val z = izBytes size
        in immField (a, gen (a, p, fx, size, if isB size then 0xC6 else 0xC7, 0, false, dst, false, z), fx, size, v, z) end
    | Mov _ => bad "mov operands"

    | MovAbs (k, d) => (check64 ("immediate", k); putBig (a, emitO (a, p, 0, 8, 0xB8, d, false), IntInf.mod (k, two64), 8))

    | Movzx (from, to, src, d) =>
        let
          val opc =
            case (from, to) of
              (B, W) => 0x0FB6 | (B, L) => 0x0FB6 | (B, Q) => 0x0FB6
            | (W, L) => 0x0FB7 | (W, Q) => 0x0FB7
            | _ => bad "movzx sizes"
        in emitGPRM (a, p, fx, sizePfx to, wOf to, opc, d, false, src, isB from, false, 0) end
    | Movsx (from, to, src, d) =>
        (case (from, to) of
           (B, W) => emitGPRM (a, p, fx, 0x66, 0, 0x0FBE, d, false, src, true, false, 0)
         | (B, L) => emitGPRM (a, p, fx, 0, 0, 0x0FBE, d, false, src, true, false, 0)
         | (B, Q) => emitGPRM (a, p, fx, 0, 8, 0x0FBE, d, false, src, true, false, 0)
         | (W, L) => emitGPRM (a, p, fx, 0, 0, 0x0FBF, d, false, src, false, false, 0)
         | (W, Q) => emitGPRM (a, p, fx, 0, 8, 0x0FBF, d, false, src, false, false, 0)
         | (L, Q) => emitGPRM (a, p, fx, 0, 8, 0x63, d, false, src, false, false, 0)
         | _ => bad "movsx sizes")
    | Lea (B, _, _) => bad "lea byte"
    | Lea (size, m, d) => emitMem (a, p, fx, sizePfx size, wOf size, 0x8D, d, false, m, false, 0)

    | Test (size, I v, dst) =>
        let
          val () = checkImmVal (size, v)
          val z = izBytes size
        in
          if isAcc dst then immField (a, acc (a, p, size, if isB size then 0xA8 else 0xA9), fx, size, v, z)
          else immField (a, gen (a, p, fx, size, if isB size then 0xF6 else 0xF7, 0, false, dst, false, z), fx, size, v, z)
        end
    | Test (size, R s, dst) => gen (a, p, fx, size, if isB size then 0x84 else 0x85, s, true, dst, true, 0)
    | Test (size, src as M _, R d) => gen (a, p, fx, size, if isB size then 0x84 else 0x85, d, true, src, true, 0)
    | Test _ => bad "test operands"

    | Inc (size, dst) => gen (a, p, fx, size, if isB size then 0xFE else 0xFF, 0, false, dst, false, 0)
    | Dec (size, dst) => gen (a, p, fx, size, if isB size then 0xFE else 0xFF, 1, false, dst, false, 0)
    | Un (u, size, dst) => gen (a, p, fx, size, if isB size then 0xF6 else 0xF7, unIndex u, false, dst, false, 0)
    | Imul2 (B, _, _) => bad "imul byte"
    | Imul2 (size, src, d) => gen (a, p, fx, size, 0x0FAF, d, false, src, false, 0)
    | Imul3 (B, _, _, _) => bad "imul byte"
    | Imul3 (size, v, src, d) =>
        let
          val () = checkImmVal (size, v)
          val short = case v of Int k => fitsS8 (normal (size, k)) | _ => false
          val z = if short then 1 else izBytes size
        in immField (a, gen (a, p, fx, size, if short then 0x6B else 0x69, d, false, src, false, z), fx, size, v, z) end
    | Shift (s, size, c, dst) =>
        let val n = shiftIndex s
        in
          case c of
            One => gen (a, p, fx, size, if isB size then 0xD0 else 0xD1, n, false, dst, false, 0)
          | Count 1 => gen (a, p, fx, size, if isB size then 0xD0 else 0xD1, n, false, dst, false, 0)
          | CL => gen (a, p, fx, size, if isB size then 0xD2 else 0xD3, n, false, dst, false, 0)
          | Count k =>
              (checkU8Int ("shift count", k);
               put (a, gen (a, p, fx, size, if isB size then 0xC0 else 0xC1, n, false, dst, false, 1), k))
        end
    | Bit (_, B, _, _) => bad "bit op byte"
    | Bit (bo, size, R s, dst) =>
        let val opc = case bo of BT => 0x0FA3 | BTS => 0x0FAB | BTR => 0x0FB3 | BTC => 0x0FBB
        in gen (a, p, fx, size, opc, s, false, dst, false, 0) end
    | Bit (bo, size, I (Int k), dst) =>
        let
          val () = checkU8 ("bit index", k)
          val ext = case bo of BT => 4 | BTS => 5 | BTR => 6 | BTC => 7
        in putNum (a, gen (a, p, fx, size, 0x0FBA, ext, false, dst, false, 1), k, 1) end
    | Bit _ => bad "bit operands"
    | Xchg (Q, R 0, R 0) => put (a, p, 0x90)
    | Xchg (size, R s, dst as R d) =>
        if not (isB size) andalso (s = 0 orelse d = 0) andalso not (isL size andalso s = 0 andalso d = 0) then
          emitO (a, p, sizePfx size, wOf size, 0x90, if s = 0 then d else s, false)
        else gen (a, p, fx, size, if isB size then 0x86 else 0x87, s, true, dst, false, 0)
    | Xchg (size, R s, dst as M _) => gen (a, p, fx, size, if isB size then 0x86 else 0x87, s, true, dst, false, 0)
    | Xchg (size, src as M _, R d) => gen (a, p, fx, size, if isB size then 0x86 else 0x87, d, true, src, false, 0)
    | Xchg _ => bad "xchg operands"
    (* (the size's prefix before the lock's, as GNU as puts them) *)
    | Cmpxchg (W, s, d) => gen (a, put (a, put (a, p, 0x66), 0xF0), fx, L, 0x0FB1, s, true, M d, false, 0)
    | Cmpxchg (size, s, d) =>
        gen (a, put (a, p, 0xF0), fx, size, if isB size then 0x0FB0 else 0x0FB1, s, true, M d, false, 0)

    | Push (R r) => emitO (a, p, 0, 0, 0x50, r, false)
    | Push (I v) =>
        (checkImmVal (Q, v);
         case v of
           Int k => if fitsS8 k then putNum (a, put (a, p, 0x6A), k, 1) else immField (a, put (a, p, 0x68), fx, Q, v, 4)
         | _ => immField (a, put (a, p, 0x68), fx, Q, v, 4))
    | Push (M m) => emitMem (a, p, fx, 0, 0, 0xFF, 6, false, m, false, 0)
    | Push _ => bad "push operand"
    | Pop (R r) => emitO (a, p, 0, 0, 0x58, r, false)
    | Pop (M m) => emitMem (a, p, fx, 0, 0, 0x8F, 0, false, m, false, 0)
    | Pop _ => bad "pop operand"

    | Call (Near v) => field (a, put (a, p, 0xE8), fx, v, 4, PLT32, 0)
    | Call (Short _) => bad "call has no short form"
    | Call (Ind opd) => emitGPRM (a, p, fx, 0, 0, 0xFF, 2, false, opd, false, true, 0)
    | Jmp (Near v) => field (a, put (a, p, 0xE9), fx, v, 4, PLT32, 0)
    | Jmp (Short v) => field (a, put (a, p, 0xEB), fx, v, 1, PC8, 0)
    | Jmp (Ind opd) => emitGPRM (a, p, fx, 0, 0, 0xFF, 4, false, opd, false, true, 0)
    | Jcc (c, Near v) => field (a, put (a, put (a, p, 0x0F), 0x80 + condCode c), fx, v, 4, PLT32, 0)
    | Jcc (c, Short v) => field (a, put (a, p, 0x70 + condCode c), fx, v, 1, PC8, 0)
    | Jcc (_, Ind _) => bad "jcc is not indirect"
    | Setcc (c, dst) => emitGPRM (a, p, fx, 0, 0, 0x0F90 + condCode c, 0, false, dst, true, false, 0)
    | Cmov (_, B, _, _) => bad "cmov byte"
    | Cmov (c, size, src, d) => gen (a, p, fx, size, 0x0F40 + condCode c, d, false, src, false, 0)
    | Ret => put (a, p, 0xC3)
    | Ud2 => put (a, put (a, p, 0x0F), 0x0B)
    | Nop => put (a, p, 0x90)
    | Hlt => put (a, p, 0xF4)
    | Int3 => put (a, p, 0xCC)
    | Leave => put (a, p, 0xC9)
    | Cqo => put (a, put (a, p, 0x48), 0x99)
    | Cdq => put (a, p, 0x99)
    | Cltq => put (a, put (a, p, 0x48), 0x98)
    | Cwtl => put (a, p, 0x98)

    | Sse (s, src, d) => let val (pfx, opc) = sseOp s in sseXmmRM (a, p, fx, pfx, 0, opc, d, src, 0) end
    | MovSd (X s, dst as M _) => sseXmmRM (a, p, fx, 0xF2, 0, 0x11, s, dst, 0)
    | MovSd (src, X d) => sseXmmRM (a, p, fx, 0xF2, 0, 0x10, d, src, 0)
    | MovSd _ => bad "movsd operands"
    | MovSs (X s, dst as M _) => sseXmmRM (a, p, fx, 0xF3, 0, 0x11, s, dst, 0)
    | MovSs (src, X d) => sseXmmRM (a, p, fx, 0xF3, 0, 0x10, d, src, 0)
    | MovSs _ => bad "movss operands"
    | MovQ (src as R _, X x) => sseGPRM (a, p, fx, 0x66, 8, 0x6E, x, src, 0)
    | MovQ (X x, dst as R _) => sseGPRM (a, p, fx, 0x66, 8, 0x7E, x, dst, 0)
    | MovQ (X s, dst as M _) => sseXmmRM (a, p, fx, 0x66, 0, 0xD6, s, dst, 0)
    | MovQ (src, X d) => sseXmmRM (a, p, fx, 0xF3, 0, 0x7E, d, src, 0)
    | MovQ _ => bad "movq operands"
    | MovD (X x, dst) => sseGPRM (a, p, fx, 0x66, 0, 0x7E, x, dst, 0)
    | MovD (src, X x) => sseGPRM (a, p, fx, 0x66, 0, 0x6E, x, src, 0)
    | MovD _ => bad "movd operands"
    | Cvtsi2sd (size, src, d) =>
        (case size of L => () | Q => () | _ => bad "cvtsi2sd size";
         sseGPRM (a, p, fx, 0xF2, wOf size, 0x2A, d, src, 0))
    | Cvtsi2ss (size, src, d) =>
        (case size of L => () | Q => () | _ => bad "cvtsi2ss size";
         sseGPRM (a, p, fx, 0xF3, wOf size, 0x2A, d, src, 0))
    | Cvttsd2si (size, src, d) =>
        (case size of L => () | Q => () | _ => bad "cvttsd2si size";
         sseXmmRM (a, p, fx, 0xF2, wOf size, 0x2C, d, src, 0))
    | Cvtsd2si (size, src, d) =>
        (case size of L => () | Q => () | _ => bad "cvtsd2si size";
         sseXmmRM (a, p, fx, 0xF2, wOf size, 0x2D, d, src, 0))
    | Roundsd (mode, src, d) =>
        (checkU8Int ("rounding mode", mode);
         put (a, sseXmmRM (a, p, fx, 0x66, 0, 0x3A0B, d, src, 1), mode))

  fun encode (b, ins) =
    let
      val a = Word8Array.array (maxLength, 0w0)
      val fx = ref []
      val e = encodeInto (a, 0, fx, ins)
      val base = ByteBuf.length b
    in
      ByteBuf.pushArraySlice (b, Word8ArraySlice.slice (a, 0, SOME e));
      List.foldl (fn ({offset, kind, referent, addend}, fs) =>
                    {offset = offset + base, kind = kind, referent = referent, addend = addend} :: fs) [] (!fx)
    end

  (* ---- AT&T text ---- *)
  val names64 = Vector.fromList ["rax", "rcx", "rdx", "rbx", "rsp", "rbp", "rsi", "rdi",
                                 "r8", "r9", "r10", "r11", "r12", "r13", "r14", "r15"]
  val names32 = Vector.fromList ["eax", "ecx", "edx", "ebx", "esp", "ebp", "esi", "edi",
                                 "r8d", "r9d", "r10d", "r11d", "r12d", "r13d", "r14d", "r15d"]
  val names16 = Vector.fromList ["ax", "cx", "dx", "bx", "sp", "bp", "si", "di",
                                 "r8w", "r9w", "r10w", "r11w", "r12w", "r13w", "r14w", "r15w"]
  val names8 = Vector.fromList ["al", "cl", "dl", "bl", "spl", "bpl", "sil", "dil",
                                "r8b", "r9b", "r10b", "r11b", "r12b", "r13b", "r14b", "r15b"]
  fun regName (size, r) =
    "%" ^ Vector.sub (case size of B => names8 | W => names16 | L => names32 | Q => names64, r)

  fun suffix size = case size of B => "b" | W => "w" | L => "l" | Q => "q"
  fun num n = if IntInf.< (n, zero) then "-" ^ IntInf.toString (IntInf.~ n) else IntInf.toString n
  fun intText n = num (IntInf.fromInt n)
  fun addText add =
    if IntInf.> (add, zero) then "+" ^ IntInf.toString add
    else if IntInf.< (add, zero) then "-" ^ IntInf.toString (IntInf.~ add)
    else ""

  fun plainSym s =
    CharVector.all (fn c => Char.isAlphaNum c orelse c = #"_" orelse c = #"." orelse c = #"$") s
    andalso s <> "" andalso not (Char.isDigit (String.sub (s, 0))) andalso String.sub (s, 0) <> #"$"
  fun escapeChar c =
    case c of
      #"\\" => "\\\\"
    | #"\"" => "\\\""
    | #"\n" => "\\n"
    | #"\r" => "\\r"
    | #"\t" => "\\t"
    | _ =>
        let val k = Char.ord c
        in
          if k >= 32 andalso k < 127 then String.str c
          else
            "\\" ^ Int.toString (k div 64) ^ Int.toString ((k div 8) mod 8) ^ Int.toString (k mod 8)
        end
  fun symText s = if plainSym s then s else "\"" ^ String.translate escapeChar s ^ "\""

  fun valueText v =
    case v of
      Int n => num n
    | Sym {sym, add, md} =>
        symText sym ^ addText add
        ^ (case md of Plain => "" | AtPlt => "@PLT" | AtGotPcRel => "@GOTPCREL" | AtTpOff => "@tpoff"
                    | AtGotTpOff => "@gottpoff")
    | Lab {label, add} => ".L" ^ intText label ^ addText add

  fun memText m =
    case m of
      Rip v => valueText v ^ "(%rip)"
    | Base {base, index, disp} =>
        let
          val d = case (disp, base, index) of
                    (Int n, SOME _, _) => if isZero n then "" else num n
                  | (Int n, NONE, SOME _) => if isZero n then "0" else num n
                  | _ => valueText disp
        in
          case (base, index) of
            (NONE, NONE) => d
          | (SOME r, NONE) => d ^ "(" ^ regName (Q, r) ^ ")"
          | (bo, SOME (i, s)) =>
              d ^ "(" ^ (case bo of SOME r => regName (Q, r) | NONE => "") ^ "," ^ regName (Q, i) ^ ","
              ^ intText s ^ ")"
        end

  fun opText size opd =
    case opd of
      R r => regName (size, r)
    | X x => "%xmm" ^ intText x
    | I v => "$" ^ valueText v
    | M m => memText m

  fun aluName a =
    case a of ADD => "add" | OR => "or" | ADC => "adc" | SBB => "sbb" | AND => "and" | SUB => "sub"
            | XOR => "xor" | CMP => "cmp"
  fun shiftName s =
    case s of ROL => "rol" | ROR => "ror" | RCL => "rcl" | RCR => "rcr" | SHL => "shl" | SHR => "shr" | SAR => "sar"
  fun unName u = case u of NOT => "not" | NEG => "neg" | MUL => "mul" | IMUL => "imul" | DIV => "div" | IDIV => "idiv"
  fun bitName b = case b of BT => "bt" | BTS => "bts" | BTR => "btr" | BTC => "btc"
  fun sseName s =
    case s of
      ADDSD => "addsd" | SUBSD => "subsd" | MULSD => "mulsd" | DIVSD => "divsd" | SQRTSD => "sqrtsd"
    | MINSD => "minsd" | MAXSD => "maxsd" | ADDSS => "addss" | SUBSS => "subss" | MULSS => "mulss"
    | DIVSS => "divss" | SQRTSS => "sqrtss" | UCOMISD => "ucomisd" | COMISD => "comisd" | UCOMISS => "ucomiss"
    | COMISS => "comiss" | ANDPD => "andpd" | ANDNPD => "andnpd" | ORPD => "orpd" | XORPD => "xorpd"
    | ANDPS => "andps" | XORPS => "xorps" | PXOR => "pxor" | CVTSS2SD => "cvtss2sd" | CVTSD2SS => "cvtsd2ss"
    | MOVAPD => "movapd" | MOVAPS => "movaps" | UNPCKLPD => "unpcklpd"

  fun two (m, a, b) = m ^ " " ^ a ^ ", " ^ b
  fun xmm x = "%xmm" ^ intText x

  fun targetText (t, len) =
    case t of
      Near (Int k) => ".+" ^ num (IntInf.+ (k, IntInf.fromInt len))
    | Short (Int k) => ".+" ^ num (IntInf.+ (k, IntInf.fromInt 2))
    | Near v => valueText v
    | Short v => valueText v
    | Ind opd => "*" ^ opText Q opd

  fun toString ins =
    case ins of
      Alu (a, s, x, y) => two (aluName a ^ suffix s, opText s x, opText s y)
    | Mov (s, x, y) => two ("mov" ^ suffix s, opText s x, opText s y)
    | MovAbs (k, r) => two ("movabsq", "$" ^ num k, regName (Q, r))
    | Movzx (f, t, x, r) => two ("movz" ^ suffix f ^ suffix t, opText f x, regName (t, r))
    | Movsx (f, t, x, r) => two ("movs" ^ suffix f ^ suffix t, opText f x, regName (t, r))
    | Lea (s, m, r) => two ("lea" ^ suffix s, memText m, regName (s, r))
    | Test (s, x, y) => two ("test" ^ suffix s, opText s x, opText s y)
    | Inc (s, x) => "inc" ^ suffix s ^ " " ^ opText s x
    | Dec (s, x) => "dec" ^ suffix s ^ " " ^ opText s x
    | Un (u, s, x) => unName u ^ suffix s ^ " " ^ opText s x
    | Imul2 (s, x, r) => two ("imul" ^ suffix s, opText s x, regName (s, r))
    | Imul3 (s, v, x, r) => "imul" ^ suffix s ^ " $" ^ valueText v ^ ", " ^ opText s x ^ ", " ^ regName (s, r)
    | Shift (h, s, c, x) =>
        (case c of
           One => shiftName h ^ suffix s ^ " " ^ opText s x
         | CL => two (shiftName h ^ suffix s, "%cl", opText s x)
         | Count k => two (shiftName h ^ suffix s, "$" ^ intText k, opText s x))
    | Bit (bo, s, x, y) => two (bitName bo ^ suffix s, opText s x, opText s y)
    | Xchg (s, x, y) => two ("xchg" ^ suffix s, opText s x, opText s y)
    | Cmpxchg (s, r, x) => two ("lock cmpxchg" ^ suffix s, regName (s, r), opText s (M x))
    | Push x => "pushq " ^ opText Q x
    | Pop x => "popq " ^ opText Q x
    | Call t => "call " ^ targetText (t, 5)
    | Jmp t => "jmp " ^ targetText (t, 5)
    | Jcc (c, t) => "j" ^ condName c ^ " " ^ targetText (t, 6)
    | Setcc (c, x) => "set" ^ condName c ^ " " ^ opText B x
    | Cmov (c, s, x, r) => two ("cmov" ^ condName c ^ suffix s, opText s x, regName (s, r))
    | Ret => "ret" | Ud2 => "ud2" | Nop => "nop" | Hlt => "hlt" | Int3 => "int3" | Leave => "leave"
    | Cqo => "cqto" | Cdq => "cltd" | Cltq => "cltq" | Cwtl => "cwtl"
    | Sse (s, x, d) => two (sseName s, opText Q x, xmm d)
    | MovSd (x, y) => two ("movsd", opText Q x, opText Q y)
    | MovSs (x, y) => two ("movss", opText Q x, opText Q y)
    | MovQ (x, y) => two ("movq", opText Q x, opText Q y)
    | MovD (x, y) => two ("movd", opText L x, opText L y)
    | Cvtsi2sd (s, x, d) => two ("cvtsi2sd" ^ suffix s, opText s x, xmm d)
    | Cvtsi2ss (s, x, d) => two ("cvtsi2ss" ^ suffix s, opText s x, xmm d)
    | Cvttsd2si (s, x, r) => two ("cvttsd2si", opText Q x, regName (s, r))
    | Cvtsd2si (s, x, r) => two ("cvtsd2si", opText Q x, regName (s, r))
    | Roundsd (k, x, d) => "roundsd $" ^ intText k ^ ", " ^ opText Q x ^ ", " ^ xmm d
end
