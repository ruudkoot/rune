(* The AArch64 encoder and printer (a64_sig.sml). An instruction is one
   word of 32 bits: its class's bits, its operation's and its fields, made
   as a Word32, whose fields are ints that every host's int holds. The
   encodings are the Arm Architecture Reference Manual's (C4 and C6 to
   C7); the forms test checks them against GNU as and LLVM.

   Implements: A64 *)
structure A64 :> A64 =
struct
  datatype size = W | X
  datatype fsize = S | D
  type reg = int
  type vreg = int
  val sp = 31 val zr = 31 val fp = 29 val lr = 30
  datatype cond = EQ | NE | HS | LO | MI | PL | VS | VC | HI | LS | GE | LT | GT | LE | AL
  datatype shift = LSL | LSR | ASR | ROR
  datatype extend = UXTB | UXTH | UXTW | UXTX | SXTB | SXTH | SXTW | SXTX
  type label = int
  datatype modifier = Plain | AtGot | AtTprelHi | AtTprelLo
  datatype value = Int of int
                 | Sym of {sym : string, add : int, md : modifier}
                 | Lab of {label : label, add : int}
  datatype operand = Imm of int | ImmHi of int | Low of value | Mask of int
                   | Reg of reg | Shifted of reg * shift * int | Extended of reg * extend * int
  datatype arith = ADD | ADDS | SUB | SUBS
  datatype logic = AND | ORR | EOR | ANDS | BIC | ORN | EON | BICS
  datatype wide = MOVZ | MOVN | MOVK
  datatype field = SBFM | BFM | UBFM
  datatype two = UDIV | SDIV | LSLV | LSRV | ASRV | RORV
  datatype one = RBIT | REV16 | REV32 | REV | CLZ | CLS
  datatype mul = MADD | MSUB
  datatype high = SMULH | UMULH
  datatype select = CSEL | CSINC | CSINV | CSNEG
  datatype ccmp = CCMP | CCMN
  datatype access = LDRB | LDRH | LDRW | LDRX | LDRSBX | LDRSHX | LDRSW | STRB | STRH | STRW | STRX
                  | LDRS | LDRD | LDRQ | STRS | STRD | STRQ
  datatype pair = LDPW | LDPX | LDPD | LDPQ | STPW | STPX | STPD | STPQ
  datatype address = Off of reg * int | At of reg * value | Index of reg * reg * extend * bool
                   | Pre of reg * int | Post of reg * int
  datatype fp2 = FMUL | FDIV | FADD | FSUB | FMAX | FMIN | FMAXNM | FMINNM | FNMUL
  datatype fp1 = FMOV | FABS | FNEG | FSQRT | FRINTN | FRINTP | FRINTM | FRINTZ | FRINTA | FRINTX | FRINTI
  datatype fp3 = FMADD | FMSUB | FNMADD | FNMSUB
  datatype fcvt = FCVTNS | FCVTNU | FCVTPS | FCVTPU | FCVTMS | FCVTMU | FCVTZS | FCVTZU
  datatype icvt = SCVTF | UCVTF

  datatype instr =
      Arith of arith * size * reg * reg * operand
    | Logic of logic * size * reg * reg * operand
    | Wide of wide * size * reg * int * int
    | Field of field * size * reg * reg * int * int
    | Extr of size * reg * reg * reg * int
    | Two of two * size * reg * reg * reg
    | One of one * size * reg * reg
    | Mul of mul * size * reg * reg * reg * reg
    | High of high * reg * reg * reg
    | Select of select * size * reg * reg * reg * cond
    | CondCompare of ccmp * size * reg * operand * int * cond
    | Mem of access * reg * address
    | Pair of pair * reg * reg * address
    | Literal of access * reg * value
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
    | Fp3 of fp3 * fsize * vreg * vreg * vreg * vreg
    | Fcmp of fsize * vreg * vreg
    | FcmpZero of fsize * vreg
    | Fcsel of fsize * vreg * vreg * vreg * cond
    | FmovImm of fsize * vreg * int
    | FmovToV of fsize * vreg * reg
    | FmovToG of fsize * reg * vreg
    | FcvtFp of fsize * fsize * vreg * vreg
    | Fcvt of fcvt * size * fsize * reg * vreg
    | Icvt of icvt * size * fsize * vreg * reg

  datatype fixkind = CALL26 | JUMP26 | CONDBR19 | TSTBR14 | LD_PREL_LO19 | ADR_PREL_LO21 | ADR_PREL_PG_HI21
                   | ADD_ABS_LO12_NC | LDST8_ABS_LO12_NC | LDST16_ABS_LO12_NC | LDST32_ABS_LO12_NC | LDST64_ABS_LO12_NC
                   | LDST128_ABS_LO12_NC | ADR_GOT_PAGE | LD64_GOT_LO12_NC | TLSLE_ADD_TPREL_HI12
                   | TLSLE_ADD_TPREL_LO12_NC | ABS64 | ABS32 | PREL64 | PREL32
  datatype referent = ToSymbol of string | ToLabel of label
  type fixup = {offset : int, kind : fixkind, referent : referent, addend : int}

  exception Encode of string
  fun bad s = raise Encode s

  type w = Word32.word
  val orb = Word32.orb
  val << = Word32.<<
  infix 5 orb <<

  fun condCode c =
    case c of
      EQ => 0 | NE => 1 | HS => 2 | LO => 3 | MI => 4 | PL => 5 | VS => 6 | VC => 7 | HI => 8 | LS => 9 | GE => 10
    | LT => 11 | GT => 12 | LE => 13 | AL => 14
  fun negate c =
    case c of
      EQ => NE | NE => EQ | HS => LO | LO => HS | MI => PL | PL => MI | VS => VC | VC => VS | HI => LS | LS => HI
    | GE => LT | LT => GE | GT => LE | LE => GT | AL => bad "the opposite of always"

  (* the kinds by their names and numbers *)
  fun fixkindName k =
    case k of
      CALL26 => "R_AARCH64_CALL26" | JUMP26 => "R_AARCH64_JUMP26" | CONDBR19 => "R_AARCH64_CONDBR19"
    | TSTBR14 => "R_AARCH64_TSTBR14" | LD_PREL_LO19 => "R_AARCH64_LD_PREL_LO19"
    | ADR_PREL_LO21 => "R_AARCH64_ADR_PREL_LO21" | ADR_PREL_PG_HI21 => "R_AARCH64_ADR_PREL_PG_HI21"
    | ADD_ABS_LO12_NC => "R_AARCH64_ADD_ABS_LO12_NC" | LDST8_ABS_LO12_NC => "R_AARCH64_LDST8_ABS_LO12_NC"
    | LDST16_ABS_LO12_NC => "R_AARCH64_LDST16_ABS_LO12_NC" | LDST32_ABS_LO12_NC => "R_AARCH64_LDST32_ABS_LO12_NC"
    | LDST64_ABS_LO12_NC => "R_AARCH64_LDST64_ABS_LO12_NC" | LDST128_ABS_LO12_NC => "R_AARCH64_LDST128_ABS_LO12_NC"
    | ADR_GOT_PAGE => "R_AARCH64_ADR_GOT_PAGE" | LD64_GOT_LO12_NC => "R_AARCH64_LD64_GOT_LO12_NC"
    | TLSLE_ADD_TPREL_HI12 => "R_AARCH64_TLSLE_ADD_TPREL_HI12"
    | TLSLE_ADD_TPREL_LO12_NC => "R_AARCH64_TLSLE_ADD_TPREL_LO12_NC"
    | ABS64 => "R_AARCH64_ABS64" | ABS32 => "R_AARCH64_ABS32" | PREL64 => "R_AARCH64_PREL64" | PREL32 => "R_AARCH64_PREL32"
  fun fixkindCode k =
    case k of
      CALL26 => 283 | JUMP26 => 282 | CONDBR19 => 280 | TSTBR14 => 279 | LD_PREL_LO19 => 273
    | ADR_PREL_LO21 => 274 | ADR_PREL_PG_HI21 => 275 | ADD_ABS_LO12_NC => 277 | LDST8_ABS_LO12_NC => 278
    | LDST16_ABS_LO12_NC => 284 | LDST32_ABS_LO12_NC => 285 | LDST64_ABS_LO12_NC => 286
    | LDST128_ABS_LO12_NC => 299 | ADR_GOT_PAGE => 311 | LD64_GOT_LO12_NC => 312
    | TLSLE_ADD_TPREL_HI12 => 549 | TLSLE_ADD_TPREL_LO12_NC => 551
    | ABS64 => 257 | ABS32 => 258 | PREL64 => 260 | PREL32 => 261
  fun fixkindOfCode n =
    case n of
      283 => SOME CALL26 | 282 => SOME JUMP26 | 280 => SOME CONDBR19 | 279 => SOME TSTBR14
    | 273 => SOME LD_PREL_LO19 | 274 => SOME ADR_PREL_LO21 | 275 => SOME ADR_PREL_PG_HI21
    | 277 => SOME ADD_ABS_LO12_NC | 278 => SOME LDST8_ABS_LO12_NC | 284 => SOME LDST16_ABS_LO12_NC
    | 285 => SOME LDST32_ABS_LO12_NC | 286 => SOME LDST64_ABS_LO12_NC | 299 => SOME LDST128_ABS_LO12_NC
    | 311 => SOME ADR_GOT_PAGE | 312 => SOME LD64_GOT_LO12_NC | 549 => SOME TLSLE_ADD_TPREL_HI12
    | 551 => SOME TLSLE_ADD_TPREL_LO12_NC | 257 => SOME ABS64 | 258 => SOME ABS32
    | 260 => SOME PREL64 | 261 => SOME PREL32 | _ => NONE

  (* ---- fields ---- *)
  (* a register, and one at a place of the word *)
  fun rd r : w = if r >= 0 andalso r < 32 then Word32.fromInt r else bad ("register " ^ Int.toString r)
  fun rn r = rd r << 0w5
  fun ra r = rd r << 0w10
  fun rm r = rd r << 0w16
  (* a number from 0 to below lim, at a place *)
  fun num (what, n, lim, at) : w =
    if n >= 0 andalso n < lim then Word32.fromInt n << at else bad (what ^ " " ^ Int.toString n ^ " out of range")
  fun sf X = 0wx80000000 : Word32.word
    | sf W = 0w0
  fun ty D = 0wx00400000 : w
    | ty S = 0w0
  fun cond c = Word32.fromInt (condCode c) << 0w12

  (* the low `bits` bits of a number that is negative or not *)
  fun low (n, bits : word) : w = Word32.andb (Word32.fromInt n, (0w1 << bits) - 0w1)
  (* the distances in words: imm26, imm19 and imm14, and adr's in bytes *)
  fun words (what, d, half) =
    if d mod 4 <> 0 then bad (what ^ " of " ^ Int.toString d ^ " bytes, not of whole instructions")
    else let val k = d div 4 in if k >= ~half andalso k < half then k else bad (what ^ " of " ^ Int.toString d ^ " bytes does not reach") end
  fun imm26 d = low (words ("a branch", d, 0x2000000), 0w26)
  fun imm19 d = low (words ("a conditional branch", d, 0x40000), 0w19) << 0w5
  fun imm14 d = low (words ("a branch on a bit", d, 0x2000), 0w14) << 0w5
  fun imm21 d = (low (d, 0w2) << 0w29) orb (low (d div 4, 0w19) << 0w5)
  fun adr21 d = if d >= ~0x100000 andalso d < 0x100000 then imm21 d else bad ("an address " ^ Int.toString d ^ " bytes away does not reach")

  (* ---- the logical immediates: a run of ones, rotated, in an element of
     2 to 64 bits that is repeated ---- *)
  val ones64 = Word64.notb 0w0
  fun ones n = if n >= 64 then ones64 else Word64.- (Word64.<< (0w1, Word.fromInt n), 0w1)
  (* the zeros below the lowest one of v, which is not 0 *)
  fun below v =
    let fun go (_, n, 0) = n
          | go (v, n, k) = if Word64.andb (v, ones k) = 0w0 then go (Word64.>> (v, Word.fromInt k), n + k, k div 2) else go (v, n, k div 2)
    in go (v, 0, 32) end
  (* where the ones of v (not 0, nor all of them) begin and how many, if they are one run *)
  fun run v =
    let
      val from = below v
      val v = Word64.>> (v, Word.fromInt from)
      val n = if v = ones64 then 64 else below (Word64.notb v)
    in if v = ones n then SOME (from, n) else NONE end
  fun bitmask (size, v : Word64.word) : int option =
    if size = W andalso Word64.>> (v, 0w32) <> 0w0 then NONE
    else
      let
        val v = case size of X => v | W => Word64.orb (v, Word64.<< (v, 0w32))
        (* the smallest element v repeats *)
        fun element e =
          if e = 1 then 1
          else
            let val h = e div 2
            in if Word64.andb (Word64.xorb (v, Word64.>> (v, Word.fromInt h)), ones h) = 0w0 then element h else e end
        fun form (e, from, n) =
          let
            val r = if from = 0 then 0 else e - from
            val high = case e of 64 => 0x1000 | 32 => 0 | 16 => 0x20 | 8 => 0x30 | 4 => 0x38 | _ => 0x3C
          in SOME (high + r * 64 + n - 1) end
      in
        if v = 0w0 orelse v = ones64 then NONE
        else
          let val e = element (case size of X => 64 | W => 32)
          in
            case run (Word64.andb (v, ones e)) of
              SOME (from, n) => form (e, from, n)
            | NONE =>
                (* the ones run round the element's end where its zeros are one run within it *)
                (case run (Word64.andb (Word64.notb v, ones e)) of
                   SOME (from, n) => form (e, from + n, e - n)
                 | NONE => NONE)
          end
      end
  fun decodeMask (size, k) =
    let
      val lim = case size of X => 0x2000 | W => 0x1000
      val () = if k >= 0 andalso k < lim then () else bad ("a mask " ^ Int.toString k ^ " out of range")
      val imms = k mod 64 and r = k div 64 mod 64
      val e = if k >= 0x1000 then 64 else if imms < 0x20 then 32 else if imms < 0x30 then 16 else if imms < 0x38 then 8
              else if imms < 0x3C then 4 else if imms < 0x3E then 2 else bad ("an invalid mask " ^ Int.toString k)
      val s = imms mod e
      val () = if s = e - 1 then bad ("an invalid mask " ^ Int.toString k) else ()
    in (e, r mod e, s + 1) end
  fun ofBitmask (size, k) : Word64.word =
    let
      val (e, r, n) = decodeMask (size, k)
      val v = ones n
      val v = if r = 0 then v
              else Word64.andb (Word64.orb (Word64.>> (v, Word.fromInt r), Word64.<< (v, Word.fromInt (e - r))), ones e)
      fun fill (v, e) = if e >= 64 then v else fill (Word64.orb (v, Word64.<< (v, Word.fromInt e)), 2 * e)
      val v = fill (v, e)
    in case size of X => v | W => Word64.andb (v, ones 32) end

  (* ---- a number of 64 bits in a register ---- *)
  val minInt64 = IntInf.~ (IntInf.pow (IntInf.fromInt 2, 63))
  val maxUInt64 = IntInf.pow (IntInf.fromInt 2, 64)
  val minSmall = IntInf.fromInt (~65536)
  val maxSmall = IntInf.fromInt 65536
  fun load (d, n : IntInf.int) : instr list =
    let
      val _ = rd d
      val () = if IntInf.< (n, minInt64) orelse IntInf.>= (n, maxUInt64)
               then bad ("a 64-bit constant " ^ IntInf.toString n ^ " out of range") else ()
      fun small k = if k >= 0 then Wide (MOVZ, X, d, k, 0) else Wide (MOVN, X, d, ~ k - 1, 0)
      val w = Word64.fromLargeInt n
      fun half i = Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt (16 * i)), 0wxFFFF))
      fun large () =
        let
          val halves = [(0, half 0), (1, half 1), (2, half 2), (3, half 3)]
          fun count k = List.length (List.filter (fn (_, h) => h = k) halves)
          val ones = count 65535 > count 0
          val filling = if ones then 65535 else 0
          fun moves () =
            case List.filter (fn (_, h) => h <> filling) halves of
              (i, h) :: rest => Wide (if ones then MOVN else MOVZ, X, d, if ones then 65535 - h else h, 16 * i)
                                :: List.map (fn (i, h) => Wide (MOVK, X, d, h, 16 * i)) rest
            | [] => [small (if ones then ~1 else 0)]
        in
          if count filling >= 3 orelse d = zr then moves ()
          else case bitmask (X, w) of SOME k => [Logic (ORR, X, d, zr, Mask k)] | NONE => moves ()
        end
      (* of 32 bits, as most are: two moves, but where one of the halves is
         0 or the ones are one run *)
      fun of32 () =
        if half 0 <> 0 andalso (d = zr orelse Word64.andb (Word64.+ (w, Word64.andb (w, Word64.~ w)), w) <> 0w0)
        then [Wide (MOVZ, X, d, half 0, 0), Wide (MOVK, X, d, half 1, 16)]
        else large ()
    in
      if IntInf.>= (n, minSmall) andalso IntInf.< (n, maxSmall) then [small (IntInf.toInt n)]
      else if Word64.>> (w, 0w32) = 0w0 then of32 () else large ()
    end

  (* ---- the instructions ---- *)
  (* the word with a field left to a fixup, of a symbol or a label *)
  fun left (w, kind, v) : w * fixup option =
    case v of
      Sym {sym, add, ...} => (w, SOME {offset = 0, kind = kind, referent = ToSymbol sym, addend = add})
    | Lab {label, add} => (w, SOME {offset = 0, kind = kind, referent = ToLabel label, addend = add})
    | Int _ => bad "a number where a symbol is to be"
  fun away (w, kind, place, v) =
    case v of
      Int d => (w orb place d, NONE)
    | Sym {md = Plain, ...} => left (w, kind, v)
    | Sym _ => bad "a symbol modifier where none applies"
    | Lab _ => left (w, kind, v)

  fun shiftCode s : w = case s of LSL => 0w0 | LSR => 0wx00400000 | ASR => 0wx00800000 | ROR => 0wx00C00000
  fun extendCode x : w =
    case x of UXTB => 0w0 | UXTH => 0wx2000 | UXTW => 0wx4000 | UXTX => 0wx6000 | SXTB => 0wx8000 | SXTH => 0wxA000
            | SXTW => 0wxC000 | SXTX => 0wxE000
  fun amount (size, n) = num ("a shift by", n, case size of X => 64 | W => 32, 0w10)

  fun arith (a, size, d, n, s) =
    let
      val w = sf size orb (case a of ADD => 0w0 | ADDS => 0wx20000000 | SUB => 0wx40000000 | SUBS => 0wx60000000) orb rn n orb rd d
      fun register m = w orb 0wx0B000000 orb rm m
      fun immediate k = w orb 0wx11000000 orb num ("an immediate", k, 4096, 0w10)
    in
      case s of
        Imm k => (immediate k, NONE)
      | ImmHi k => (immediate k orb 0wx00400000, NONE)
      | Reg m => (register m, NONE)
      | Shifted (m, ROR, _) => bad "an arithmetic operand rotated"
      | Shifted (m, h, k) => (register m orb shiftCode h orb amount (size, k), NONE)
      | Extended (m, x, k) => (register m orb 0wx00200000 orb extendCode x orb num ("an extended operand's shift", k, 5, 0w10), NONE)
      | Low (v as Sym {md, ...}) =>
          (case (a, md) of
             (ADD, Plain) => left (immediate 0, ADD_ABS_LO12_NC, v)
           | (ADD, AtTprelHi) => left (immediate 0 orb 0wx00400000, TLSLE_ADD_TPREL_HI12, v)
           | (ADD, AtTprelLo) => left (immediate 0, TLSLE_ADD_TPREL_LO12_NC, v)
           | _ => bad "the low bits of a symbol in other than an addition")
      | Low _ => bad "the low bits of other than a symbol"
      | Mask _ => bad "an arithmetic operand's mask"
    end

  fun logic (l, size, d, n, s) =
    let
      val (code : w, not') = case l of AND => (0w0, false) | ORR => (0wx20000000, false) | EOR => (0wx40000000, false)
                                     | ANDS => (0wx60000000, false) | BIC => (0w0, true) | ORN => (0wx20000000, true)
                                     | EON => (0wx40000000, true) | BICS => (0wx60000000, true)
      val w = sf size orb code orb rn n orb rd d
      fun register m = w orb 0wx0A000000 orb (if not' then 0wx00200000 else 0w0) orb rm m
    in
      case s of
        Reg m => (register m, NONE)
      | Shifted (m, h, k) => (register m orb shiftCode h orb amount (size, k), NONE)
      | Mask k =>
          if not' then bad "a mask complemented"
          else (ignore (decodeMask (size, k)); (w orb 0wx12000000 orb (Word32.fromInt k << 0w10), NONE))
      | _ => bad "a logical operand of another form"
    end

  (* an access: its bits, and the logarithm of its width *)
  fun accessCode a : Word32.word * int =
    case a of
      LDRB => (0wx00400000, 0) | LDRH => (0wx40400000, 1) | LDRW => (0wx80400000, 2) | LDRX => (0wxC0400000, 3)
    | LDRSBX => (0wx00800000, 0) | LDRSHX => (0wx40800000, 1) | LDRSW => (0wx80800000, 2)
    | STRB => (0w0, 0) | STRH => (0wx40000000, 1) | STRW => (0wx80000000, 2) | STRX => (0wxC0000000, 3)
    | LDRS => (0wx84400000, 2) | LDRD => (0wxC4400000, 3) | LDRQ => (0wx04C00000, 4)
    | STRS => (0wx84000000, 2) | STRD => (0wxC4000000, 3) | STRQ => (0wx04800000, 4)
  val widths = Vector.fromList [1, 2, 4, 8, 16]
  fun unscaled k = if k >= ~256 andalso k < 256 then low (k, 0w9) << 0w12 else bad ("an offset of " ^ Int.toString k ^ " out of range")
  fun mem (a, t, at) =
    let
      val (code, lg) = accessCode a
      val w = code orb rd t
      fun off (b, k) =
        let val width = Vector.sub (widths, lg)
        in
          if k >= 0 andalso k mod width = 0 andalso k div width < 4096
          then w orb 0wx39000000 orb (Word32.fromInt (k div width) << 0w10) orb rn b
          else w orb 0wx38000000 orb unscaled k orb rn b
        end
    in
      case at of
        Off (b, k) => (off (b, k), NONE)
      | At (b, v as Sym {md = AtGot, ...}) =>
          if a = LDRX then left (off (b, 0), LD64_GOT_LO12_NC, v) else bad "a slot of the offset table read in part"
      | At (b, v as Sym {md = Plain, ...}) =>
          left (off (b, 0), case lg of 0 => LDST8_ABS_LO12_NC | 1 => LDST16_ABS_LO12_NC | 2 => LDST32_ABS_LO12_NC
                                     | 3 => LDST64_ABS_LO12_NC | _ => LDST128_ABS_LO12_NC, v)
      | At _ => bad "the low bits of other than a symbol"
      | Index (b, m, x, scaled) =>
          (case x of
             UXTW => () | UXTX => () | SXTW => () | SXTX => () | _ => bad "an index extended from a byte or a halfword";
           (w orb 0wx38200800 orb rm m orb extendCode x orb (if scaled then 0wx1000 else 0w0) orb rn b, NONE))
      | Pre (b, k) => (w orb 0wx38000C00 orb unscaled k orb rn b, NONE)
      | Post (b, k) => (w orb 0wx38000400 orb unscaled k orb rn b, NONE)
    end

  fun pair (p, t, t2, at) =
    let
      val (code : Word32.word, width) = case p of LDPW => (0wx00400000, 4) | LDPX => (0wx80400000, 8) | LDPD => (0wx44400000, 8)
                                      | LDPQ => (0wx84400000, 16) | STPW => (0w0, 4) | STPX => (0wx80000000, 8)
                                      | STPD => (0wx44000000, 8) | STPQ => (0wx84000000, 16)
      fun w (mode : w, b, k) =
        if k mod width = 0 andalso k div width >= ~64 andalso k div width < 64
        then 0wx28000000 orb code orb mode orb (low (k div width, 0w7) << 0w15) orb ra t2 orb rn b orb rd t
        else bad ("a pair's offset of " ^ Int.toString k ^ " out of range")
    in
      case at of
        Off (b, k) => (w (0wx01000000, b, k), NONE)
      | Pre (b, k) => (w (0wx01800000, b, k), NONE)
      | Post (b, k) => (w (0wx00800000, b, k), NONE)
      | _ => bad "a pair at an address of another form"
    end

  fun regs (d, n, m) = rm m orb rn n orb rd d

  fun encode i : w * fixup option =
    case i of
      Arith x => arith x
    | Logic x => logic x
    | Mem x => mem x
    | Pair x => pair x
    | Wide (h, size, d, k, by) =>
        (if by mod 16 <> 0 orelse by < 0 orelse by > (case size of X => 48 | W => 16) then bad ("a move's shift by " ^ Int.toString by) else ();
         (sf size orb (case h of MOVN => 0wx12800000 | MOVZ => 0wx52800000 | MOVK => 0wx72800000)
          orb (Word32.fromInt (by div 16) << 0w21) orb num ("a move of", k, 65536, 0w5) orb rd d, NONE))
    | Field (f, size, d, n, r, s) =>
        let val lim = case size of X => 64 | W => 32
        in (sf size orb (case size of X => 0wx00400000 | W => 0w0)
            orb (case f of SBFM => 0wx13000000 | BFM => 0wx33000000 | UBFM => 0wx53000000)
            orb num ("a bit", r, lim, 0w16) orb num ("a bit", s, lim, 0w10) orb rn n orb rd d, NONE) end
    | Extr (size, d, n, m, k) =>
        (sf size orb (case size of X => 0wx00400000 | W => 0w0) orb 0wx13800000 orb amount (size, k) orb regs (d, n, m), NONE)
    | Two (t, size, d, n, m) =>
        (sf size orb 0wx1AC00000 orb (case t of UDIV => 0wx0800 | SDIV => 0wx0C00 | LSLV => 0wx2000 | LSRV => 0wx2400
                                              | ASRV => 0wx2800 | RORV => 0wx2C00) orb regs (d, n, m), NONE)
    | One (t, size, d, n) =>
        (sf size orb 0wx5AC00000 orb (case t of RBIT => 0w0 | REV16 => 0wx0400
                                              | REV32 => (case size of X => 0wx0800 | W => bad "rev32 of a word")
                                              | REV => (case size of X => 0wx0C00 | W => 0wx0800)
                                              | CLZ => 0wx1000 | CLS => 0wx1400) orb rn n orb rd d, NONE)
    | Mul (t, size, d, n, m, a) =>
        (sf size orb (case t of MADD => 0wx1B000000 | MSUB => 0wx1B008000) orb ra a orb regs (d, n, m), NONE)
    | High (t, d, n, m) => ((case t of SMULH => 0wx9B407C00 | UMULH => 0wx9BC07C00) orb regs (d, n, m), NONE)
    | Select (t, size, d, n, m, c) =>
        (sf size orb (case t of CSEL => 0wx1A800000 | CSINC => 0wx1A800400 | CSINV => 0wx5A800000 | CSNEG => 0wx5A800400)
         orb cond c orb regs (d, n, m), NONE)
    | CondCompare (t, size, n, s, flags, c) =>
        (sf size orb (case t of CCMN => 0wx3A400000 | CCMP => 0wx7A400000) orb cond c orb rn n orb num ("flags", flags, 16, 0w0)
         orb (case s of Reg m => rm m | Imm k => 0wx0800 orb num ("an immediate", k, 32, 0w16) | _ => bad "a comparison's operand of another form"),
         NONE)
    | Literal (a, t, v) =>
        away ((case a of LDRW => 0wx18000000 | LDRX => 0wx58000000 | LDRSW => 0wx98000000 | LDRS => 0wx1C000000
                       | LDRD => 0wx5C000000 | LDRQ => 0wx9C000000 | _ => bad "a literal loaded in part") orb rd t,
              LD_PREL_LO19, imm19, v)
    | Adr (d, v) => away (0wx10000000 orb rd d, ADR_PREL_LO21, adr21, v)
    | Adrp (d, v) =>
        (case v of
           Sym {md = AtGot, ...} => left (0wx90000000 orb rd d, ADR_GOT_PAGE, v)
         | Sym {md = Plain, ...} => left (0wx90000000 orb rd d, ADR_PREL_PG_HI21, v)
         | Sym _ => bad "the page of an offset into the thread's block"
         | Lab _ => left (0wx90000000 orb rd d, ADR_PREL_PG_HI21, v)
         | Int k => if k mod 4096 = 0 andalso k div 4096 >= ~0x100000 andalso k div 4096 < 0x100000
                    then (0wx90000000 orb rd d orb imm21 (k div 4096), NONE)
                    else bad ("a page " ^ Int.toString k ^ " bytes away"))
    | B v => away (0wx14000000, JUMP26, imm26, v)
    | Bl v => away (0wx94000000, CALL26, imm26, v)
    | Bcond (c, v) => away (0wx54000000 orb Word32.fromInt (condCode c), CONDBR19, imm19, v)
    | Cbz (size, t, v) => away (sf size orb 0wx34000000 orb rd t, CONDBR19, imm19, v)
    | Cbnz (size, t, v) => away (sf size orb 0wx35000000 orb rd t, CONDBR19, imm19, v)
    | Tbz (t, k, v) => away (0wx36000000 orb bit k orb rd t, TSTBR14, imm14, v)
    | Tbnz (t, k, v) => away (0wx37000000 orb bit k orb rd t, TSTBR14, imm14, v)
    | Br n => (0wxD61F0000 orb rn n, NONE)
    | Blr n => (0wxD63F0000 orb rn n, NONE)
    | Ret n => (0wxD65F0000 orb rn n, NONE)
    | Nop => (0wxD503201F, NONE)
    | Brk k => (0wxD4200000 orb num ("a trap's number", k, 65536, 0w5), NONE)
    | Hint k => (0wxD503201F orb num ("a hint", k, 128, 0w5), NONE)
    | Fp1 (t, z, d, n) =>
        (0wx1E204000 orb ty z orb (case t of FMOV => 0w0 | FABS => 0wx8000 | FNEG => 0wx10000 | FSQRT => 0wx18000 | FRINTN => 0wx40000
                                           | FRINTP => 0wx48000 | FRINTM => 0wx50000 | FRINTZ => 0wx58000 | FRINTA => 0wx60000
                                           | FRINTX => 0wx70000 | FRINTI => 0wx78000) orb rn n orb rd d, NONE)
    | Fp2 (t, z, d, n, m) =>
        (0wx1E200800 orb ty z orb (case t of FMUL => 0w0 | FDIV => 0wx1000 | FADD => 0wx2000 | FSUB => 0wx3000 | FMAX => 0wx4000
                                           | FMIN => 0wx5000 | FMAXNM => 0wx6000 | FMINNM => 0wx7000 | FNMUL => 0wx8000)
         orb regs (d, n, m), NONE)
    | Fp3 (t, z, d, n, m, a) =>
        (ty z orb (case t of FMADD => 0wx1F000000 | FMSUB => 0wx1F008000 | FNMADD => 0wx1F200000 | FNMSUB => 0wx1F208000)
         orb ra a orb regs (d, n, m), NONE)
    | Fcmp (z, n, m) => (0wx1E202000 orb ty z orb rm m orb rn n, NONE)
    | FcmpZero (z, n) => (0wx1E202008 orb ty z orb rn n, NONE)
    | Fcsel (z, d, n, m, c) => (0wx1E200C00 orb ty z orb cond c orb regs (d, n, m), NONE)
    | FmovImm (z, d, k) => (0wx1E201000 orb ty z orb num ("a real's immediate", k, 256, 0w13) orb rd d, NONE)
    | FmovToV (z, d, n) => ((case z of D => 0wx9E670000 | S => 0wx1E270000) orb rn n orb rd d, NONE)
    | FmovToG (z, d, n) => ((case z of D => 0wx9E660000 | S => 0wx1E260000) orb rn n orb rd d, NONE)
    | FcvtFp (to, from, d, n) =>
        (case (to, from) of
           (D, S) => (0wx1E22C000 orb rn n orb rd d, NONE)
         | (S, D) => (0wx1E624000 orb rn n orb rd d, NONE)
         | _ => bad "a conversion between reals of one precision")
    | Fcvt (t, size, z, d, n) =>
        (sf size orb 0wx1E200000 orb ty z orb (case t of FCVTNS => 0w0 | FCVTNU => 0wx10000 | FCVTPS => 0wx80000 | FCVTPU => 0wx90000
                                                       | FCVTMS => 0wx100000 | FCVTMU => 0wx110000 | FCVTZS => 0wx180000
                                                       | FCVTZU => 0wx190000) orb rn n orb rd d, NONE)
    | Icvt (t, size, z, d, n) =>
        (sf size orb (case t of SCVTF => 0wx1E220000 | UCVTF => 0wx1E230000) orb ty z orb rn n orb rd d, NONE)
  (* a bit's number in a branch on it: the highest of its bits is the word's *)
  and bit k = if k >= 32 then 0wx80000000 orb num ("a bit", k - 32, 32, 0w19) else num ("a bit", k, 32, 0w19)

  (* ---- the relocations ---- *)
  fun refused (kind, why) = bad (fixkindName kind ^ ": " ^ why)
  (* the word with a field of its replaced *)
  fun field (w : w, mask : w, bits) = Word32.andb (w, Word32.notb mask) orb bits
  (* by a distance, by one in pages, and by an address's low 12 bits, which a load or a store counts in its width *)
  fun byDistance (kind, w, d) =
    (case kind of
       CALL26 => field (w, 0wx03FFFFFF, imm26 d)
     | JUMP26 => field (w, 0wx03FFFFFF, imm26 d)
     | TSTBR14 => field (w, 0wx0007FFE0, imm14 d)
     | ADR_PREL_LO21 => field (w, 0wx60FFFFE0, adr21 d)
     | _ => field (w, 0wx00FFFFE0, imm19 d))
    handle Encode why => refused (kind, why)
  fun byPages (kind, w, d) =
    if d >= ~0x100000 andalso d < 0x100000 then field (w, 0wx60FFFFE0, imm21 d)
    else refused (kind, Int.toString d ^ " pages away, which does not reach")
  fun byLow (kind, w, k) =
    let val width = case kind of LDST16_ABS_LO12_NC => 2 | LDST32_ABS_LO12_NC => 4 | LDST64_ABS_LO12_NC => 8 | LD64_GOT_LO12_NC => 8
                               | LDST128_ABS_LO12_NC => 16 | _ => 1
    in
      if k mod width <> 0 then refused (kind, "an address that is not a multiple of " ^ Int.toString width)
      else field (w, 0wx003FFC00, Word32.fromInt (k div width) << 0w10)
    end
  datatype way = ByDistance | ByPages | ByLow | ByHigh | Word | Relative | Datum
  fun way kind =
    case kind of
      CALL26 => ByDistance | JUMP26 => ByDistance | CONDBR19 => ByDistance | TSTBR14 => ByDistance | LD_PREL_LO19 => ByDistance
    | ADR_PREL_LO21 => ByDistance | ADR_PREL_PG_HI21 => ByPages | ADR_GOT_PAGE => ByPages | TLSLE_ADD_TPREL_HI12 => ByHigh
    | ABS32 => Word | PREL32 => Relative | ABS64 => Datum | PREL64 => Datum | _ => ByLow

  val page = IntInf.fromInt 4096
  val limit = IntInf.pow (IntInf.fromInt 2, 29)
  val below32 = IntInf.~ (IntInf.pow (IntInf.fromInt 2, 31))
  val above32 = IntInf.pow (IntInf.fromInt 2, 32)
  fun relocate (kind, w, place, value) =
    let
      (* a distance, which an int holds where a branch may reach it *)
      fun small (unit, d) =
        if IntInf.>= (d, IntInf.~ limit) andalso IntInf.< (d, limit) then IntInf.toInt d
        else refused (kind, IntInf.toString d ^ " " ^ unit ^ " away, which does not reach")
      fun word v =
        if IntInf.>= (v, below32) andalso IntInf.< (v, above32) then Word32.fromLargeInt v
        else refused (kind, "a number past 32 bits")
    in
      case way kind of
        ByDistance => byDistance (kind, w, small ("bytes", IntInf.- (value, place)))
      | ByPages => byPages (kind, w, small ("pages", IntInf.- (IntInf.div (value, page), IntInf.div (place, page))))
      | ByLow => byLow (kind, w, IntInf.toInt (IntInf.mod (value, page)))
      | ByHigh =>
          let val k = IntInf.div (value, page)
          in if IntInf.>= (k, IntInf.fromInt 0) andalso IntInf.< (k, page) then field (w, 0wx003FFC00, Word32.fromInt (IntInf.toInt k) << 0w10)
             else refused (kind, IntInf.toString value ^ " bytes into the thread's block, which does not reach") end
      | Word => word value
      | Relative => word (IntInf.- (value, place))
      | Datum => refused (kind, "a datum of 64 bits")
    end
  fun fill (kind, w, place, value) =
    case way kind of
      ByDistance =>
        (byDistance (kind, w, value - place)
         handle Overflow => relocate (kind, w, IntInf.fromInt place, IntInf.fromInt value))
    | ByPages => byPages (kind, w, value div 4096 - place div 4096)
    | ByLow => byLow (kind, w, value mod 4096)
    | _ => relocate (kind, w, IntInf.fromInt place, IntInf.fromInt value)

  (* ---- the text ---- *)
  fun dec n = if n < 0 then "-" ^ String.extract (Int.toString n, 1, NONE) else Int.toString n
  fun hash n = "#" ^ dec n
  (* a general register: 31 is the stack pointer's (atSp) or zero's name *)
  fun gr atSp (size, r) =
    if r = 31 then (case (size, atSp) of (X, true) => "sp" | (W, true) => "wsp" | (X, false) => "xzr" | (W, false) => "wzr")
    else (case size of X => "x" | W => "w") ^ Int.toString r
  val z = gr false
  val s' = gr true
  fun v (S, r) = "s" ^ Int.toString r
    | v (D, r) = "d" ^ Int.toString r
  fun line (name, operands) = name ^ " " ^ String.concatWith ", " operands
  fun sized (n, add) = if add = 0 then n else n ^ (if add > 0 then "+" else "") ^ dec add
  fun value x =
    case x of
      Int k => ".+" ^ dec k
    | Lab {label, add} => sized (".L" ^ Int.toString label, add)
    | Sym {sym, add, md} => (case md of Plain => "" | AtGot => ":got:" | AtTprelHi => ":tprel_hi12:" | AtTprelLo => ":tprel_lo12_nc:") ^ sized (sym, add)
  fun lowBits x =
    case x of
      Sym {sym, add, md = Plain} => ":lo12:" ^ sized (sym, add)
    | Sym {sym, add, md = AtGot} => ":got_lo12:" ^ sized (sym, add)
    | _ => value x
  fun condName c =
    case c of EQ => "eq" | NE => "ne" | HS => "hs" | LO => "lo" | MI => "mi" | PL => "pl" | VS => "vs" | VC => "vc" | HI => "hi"
            | LS => "ls" | GE => "ge" | LT => "lt" | GT => "gt" | LE => "le" | AL => "al"
  fun shiftName h = case h of LSL => "lsl" | LSR => "lsr" | ASR => "asr" | ROR => "ror"
  fun extendName x = case x of UXTB => "uxtb" | UXTH => "uxth" | UXTW => "uxtw" | UXTX => "uxtx" | SXTB => "sxtb" | SXTH => "sxth"
                             | SXTW => "sxtw" | SXTX => "sxtx"
  fun extended (m, x) = z (case x of UXTX => X | SXTX => X | _ => W, m)
  fun operand (size, s) =
    case s of
      Imm k => [hash k]
    | ImmHi k => [hash k, "lsl #12"]
    | Low x => [lowBits x]
    | Mask k => ["#0x" ^ Word64.toString (ofBitmask (size, k))]
    | Reg m => [z (size, m)]
    | Shifted (m, h, k) => [z (size, m), shiftName h ^ " " ^ hash k]
    | Extended (m, x, k) => [case size of W => z (W, m) | X => extended (m, x), extendName x ^ " " ^ hash k]
  fun address at =
    case at of
      Off (b, k) => ["[" ^ s' (X, b) ^ (if k = 0 then "" else ", " ^ hash k) ^ "]"]
    | At (b, x) => ["[" ^ s' (X, b) ^ ", " ^ lowBits x ^ "]"]
    | Pre (b, k) => ["[" ^ s' (X, b) ^ ", " ^ hash k ^ "]!"]
    | Post (b, k) => ["[" ^ s' (X, b) ^ "]", hash k]
    | Index _ => bad "an index with no width"
  fun index (b, m, x, scaled, lg) =
    ["[" ^ s' (X, b) ^ ", " ^ extended (m, x)
     ^ (case (x, scaled) of
          (UXTX, false) => ""
        | (UXTX, true) => ", lsl " ^ hash lg
        | (_, false) => ", " ^ extendName x
        | (_, true) => ", " ^ extendName x ^ " " ^ hash lg) ^ "]"]
  (* an access's name and its register's *)
  fun accessText (a, t) =
    let fun q r = "q" ^ Int.toString r
    in
      case a of
        LDRB => ("ldrb", z (W, t)) | LDRH => ("ldrh", z (W, t)) | LDRW => ("ldr", z (W, t)) | LDRX => ("ldr", z (X, t))
      | LDRSBX => ("ldrsb", z (X, t)) | LDRSHX => ("ldrsh", z (X, t)) | LDRSW => ("ldrsw", z (X, t))
      | STRB => ("strb", z (W, t)) | STRH => ("strh", z (W, t)) | STRW => ("str", z (W, t)) | STRX => ("str", z (X, t))
      | LDRS => ("ldr", v (S, t)) | LDRD => ("ldr", v (D, t)) | LDRQ => ("ldr", q t)
      | STRS => ("str", v (S, t)) | STRD => ("str", v (D, t)) | STRQ => ("str", q t)
    end
  (* a real's immediate: a sign, a power of two from -3 to 4 and four bits after its one *)
  fun realImm k =
    if k < 0 orelse k >= 256 then bad ("a real's immediate " ^ Int.toString k ^ " out of range")
    else
      let
        val negative = k >= 128 and e = k div 16 mod 8 and f = k mod 16
        val e = if e >= 4 then e - 7 else e + 1
        fun two 0 = 1 | two n = 2 * two (n - 1)
        val n = (16 + f) * two (e + 3)   (* in 128ths *)
      in
        "#" ^ (if negative then "-" else "") ^ Int.toString (n div 128) ^ "."
        ^ StringCvt.padLeft #"0" 7 (Int.toString (n mod 128 * 78125))
      end

  fun toString i =
    case i of
      Arith (a, size, d, n, s) =>
        let
          val (name, sets) = case a of ADD => ("add", false) | ADDS => ("adds", true) | SUB => ("sub", false) | SUBS => ("subs", true)
          (* 31 is the stack pointer's in the forms of an immediate and an extended register *)
          val stack = case s of Reg _ => false | Shifted _ => false | _ => true
        in line (name, gr (stack andalso not sets) (size, d) :: gr stack (size, n) :: operand (size, s)) end
    | Logic (l, size, d, n, s) =>
        let
          val name = case l of AND => "and" | ORR => "orr" | EOR => "eor" | ANDS => "ands" | BIC => "bic" | ORN => "orn" | EON => "eon" | BICS => "bics"
          val stack = case s of Mask _ => l <> ANDS | _ => false
        in line (name, gr stack (size, d) :: z (size, n) :: operand (size, s)) end
    | Wide (h, size, d, k, by) =>
        line (case h of MOVZ => "movz" | MOVN => "movn" | MOVK => "movk", [z (size, d), hash k, "lsl " ^ hash by])
    | Field (f, size, d, n, r, s) =>
        line (case f of SBFM => "sbfm" | BFM => "bfm" | UBFM => "ubfm", [z (size, d), z (size, n), hash r, hash s])
    | Extr (size, d, n, m, k) => line ("extr", [z (size, d), z (size, n), z (size, m), hash k])
    | Two (t, size, d, n, m) =>
        line (case t of UDIV => "udiv" | SDIV => "sdiv" | LSLV => "lslv" | LSRV => "lsrv" | ASRV => "asrv" | RORV => "rorv",
              [z (size, d), z (size, n), z (size, m)])
    | One (t, size, d, n) =>
        line (case t of RBIT => "rbit" | REV16 => "rev16" | REV32 => "rev32" | REV => "rev" | CLZ => "clz" | CLS => "cls",
              [z (size, d), z (size, n)])
    | Mul (t, size, d, n, m, a) => line (case t of MADD => "madd" | MSUB => "msub", [z (size, d), z (size, n), z (size, m), z (size, a)])
    | High (t, d, n, m) => line (case t of SMULH => "smulh" | UMULH => "umulh", [z (X, d), z (X, n), z (X, m)])
    | Select (t, size, d, n, m, c) =>
        line (case t of CSEL => "csel" | CSINC => "csinc" | CSINV => "csinv" | CSNEG => "csneg",
              [z (size, d), z (size, n), z (size, m), condName c])
    | CondCompare (t, size, n, s, flags, c) =>
        line (case t of CCMP => "ccmp" | CCMN => "ccmn", z (size, n) :: operand (size, s) @ [hash flags, condName c])
    | Mem (a, t, at) =>
        let val (name, r) = accessText (a, t)
        in line (name, r :: (case at of Index (b, m, x, scaled) => index (b, m, x, scaled, #2 (accessCode a)) | _ => address at)) end
    | Pair (p, t, t2, at) =>
        let
          fun q r = "q" ^ Int.toString r
          val (name, r) = case p of LDPW => ("ldp", fn r => z (W, r)) | LDPX => ("ldp", fn r => z (X, r)) | LDPD => ("ldp", fn r => v (D, r))
                                  | LDPQ => ("ldp", q) | STPW => ("stp", fn r => z (W, r)) | STPX => ("stp", fn r => z (X, r))
                                  | STPD => ("stp", fn r => v (D, r)) | STPQ => ("stp", q)
        in line (name, r t :: r t2 :: address at) end
    | Literal (a, t, x) => let val (name, r) = accessText (a, t) in line (name, [r, value x]) end
    | Adr (d, x) => line ("adr", [z (X, d), value x])
    | Adrp (d, x) => line ("adrp", [z (X, d), value x])
    | B x => line ("b", [value x])
    | Bl x => line ("bl", [value x])
    | Bcond (c, x) => line ("b." ^ condName c, [value x])
    | Cbz (size, t, x) => line ("cbz", [z (size, t), value x])
    | Cbnz (size, t, x) => line ("cbnz", [z (size, t), value x])
    | Tbz (t, k, x) => line ("tbz", [z (if k >= 32 then X else W, t), hash k, value x])
    | Tbnz (t, k, x) => line ("tbnz", [z (if k >= 32 then X else W, t), hash k, value x])
    | Br n => line ("br", [z (X, n)])
    | Blr n => line ("blr", [z (X, n)])
    | Ret n => line ("ret", [z (X, n)])
    | Nop => "nop"
    | Brk k => line ("brk", [hash k])
    | Hint k => line ("hint", [hash k])
    | Fp1 (t, p, d, n) =>
        line (case t of FMOV => "fmov" | FABS => "fabs" | FNEG => "fneg" | FSQRT => "fsqrt" | FRINTN => "frintn" | FRINTP => "frintp"
                      | FRINTM => "frintm" | FRINTZ => "frintz" | FRINTA => "frinta" | FRINTX => "frintx" | FRINTI => "frinti",
              [v (p, d), v (p, n)])
    | Fp2 (t, p, d, n, m) =>
        line (case t of FMUL => "fmul" | FDIV => "fdiv" | FADD => "fadd" | FSUB => "fsub" | FMAX => "fmax" | FMIN => "fmin"
                      | FMAXNM => "fmaxnm" | FMINNM => "fminnm" | FNMUL => "fnmul", [v (p, d), v (p, n), v (p, m)])
    | Fp3 (t, p, d, n, m, a) =>
        line (case t of FMADD => "fmadd" | FMSUB => "fmsub" | FNMADD => "fnmadd" | FNMSUB => "fnmsub", [v (p, d), v (p, n), v (p, m), v (p, a)])
    | Fcmp (p, n, m) => line ("fcmp", [v (p, n), v (p, m)])
    | FcmpZero (p, n) => line ("fcmp", [v (p, n), "#0.0"])
    | Fcsel (p, d, n, m, c) => line ("fcsel", [v (p, d), v (p, n), v (p, m), condName c])
    | FmovImm (p, d, k) => line ("fmov", [v (p, d), realImm k])
    | FmovToV (p, d, n) => line ("fmov", [v (p, d), z (case p of D => X | S => W, n)])
    | FmovToG (p, d, n) => line ("fmov", [z (case p of D => X | S => W, d), v (p, n)])
    | FcvtFp (to, from, d, n) => line ("fcvt", [v (to, d), v (from, n)])
    | Fcvt (t, size, p, d, n) =>
        line (case t of FCVTNS => "fcvtns" | FCVTNU => "fcvtnu" | FCVTPS => "fcvtps" | FCVTPU => "fcvtpu" | FCVTMS => "fcvtms"
                      | FCVTMU => "fcvtmu" | FCVTZS => "fcvtzs" | FCVTZU => "fcvtzu", [z (size, d), v (p, n)])
    | Icvt (t, size, p, d, n) => line (case t of SCVTF => "scvtf" | UCVTF => "ucvtf", [v (p, d), z (size, n)])
end
