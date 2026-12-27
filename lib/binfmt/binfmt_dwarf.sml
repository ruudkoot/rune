(* DWARF v2-v5 .debug_line, .debug_info/.debug_abbrev, and .eh_frame CFI
   decoder, evaluator, and encoder (docs/plans/lib/binfmt.md, M7), the last
   of v4, for addresses known or left to a linker (docs/plans/performance/
   ir-and-optimization.md, M17).

   Implements: BINFMT_DWARF *)
structure BinfmtDwarf :> BINFMT_DWARF =
struct
  structure E = BinfmtError

  type line_row = {address : IntInf.int, file : string, line : int, column : int, isStmt : bool, endSequence : bool}
  type line_program = {version : int, directories : string list, files : string list, rows : line_row list}

  type subprogram_die = {name : string, lowPc : IntInf.int, highPc : IntInf.int}
  type compile_unit = {
    version : int, producer : string, name : string, compDir : string,
    lowPc : IntInf.int, highPc : IntInf.int, stmtListOffset : IntInf.int option,
    subprograms : subprogram_die list
  }

  datatype cfi_op =
      CfaAdvanceLoc of int | CfaDefCfa of int * int | CfaDefCfaRegister of int
    | CfaDefCfaOffset of int | CfaOffset of int * int | CfaSameValue of int
    | CfaRestore of int | CfaNop | CfaUndefined of int
    | CfaDefCfaExpression of Word8Vector.vector | CfaExpression of int * Word8Vector.vector
    | CfaValExpression of int * Word8Vector.vector

  datatype dw_op =
      OpConst of int | OpRegister of int * int | OpPlusConst of int | OpDeref | OpDerefSize of int | OpDup | OpDrop | OpSwap
    | OpAnd | OpMinus | OpMul | OpNeg | OpPlus | OpShl | OpShr | OpShra | OpEq | OpNe | OpChoose of dw_op list * dw_op list

  type cie = {offset : int, version : int, augmentation : string, codeAlign : int, dataAlign : int, retAddrReg : int, fdeEncoding : int, initialOps : cfi_op list}
  type fde = {offset : int, cieOffset : int, pcBegin : IntInf.int, pcRange : IntInf.int, ops : cfi_op list}
  type unwind_row = {pc : IntInf.int, cfaReg : int, cfaOffset : int, savedRegs : (int * int) list}

  val zeroInf = IntInf.fromInt 0
  val maxInt31 = 0x3FFFFFFF
  val minInt31 = ~0x3FFFFFFF
  val maxInt31Inf = IntInf.fromInt maxInt31
  val minInt31Inf = IntInf.fromInt minInt31
  val minI32 = Option.valOf (IntInf.fromString "~2147483648")
  val maxI32 = Option.valOf (IntInf.fromString "2147483647")
  val pow32 = IntInf.pow (IntInf.fromInt 2, 32)
  val noBytes = Word8Vector.fromList []

  fun addFits (a : int, b : int, limit : int) : bool =
    a >= 0 andalso b >= 0 andalso a <= limit andalso b <= limit - a

  fun clampInt (x : IntInf.int) : int =
    if IntInf.> (x, maxInt31Inf) then maxInt31
    else if IntInf.< (x, minInt31Inf) then minInt31
    else IntInf.toInt x

  fun clampNonNeg (x : IntInf.int, hi : int) : int =
    if IntInf.< (x, zeroInf) then 0
    else if IntInf.> (x, IntInf.fromInt hi) then hi
    else IntInf.toInt x

  fun mulIntClamped (a : IntInf.int, b : int) : int =
    clampInt (IntInf.* (a, IntInf.fromInt b))

  fun subVec (v, s, len) =
    if len <= 0 orelse s < 0 orelse s >= Word8Vector.length v then noBytes
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME (Int.min (len, Word8Vector.length v - s))))

  fun readCStrBounded (v, off, limit) =
    let val hi = Int.min (limit, Word8Vector.length v)
        fun find i = if i >= hi orelse Word8Vector.sub (v, i) = 0w0 then i else find (i + 1)
    in
      if off < 0 orelse off >= hi then ("", hi)
      else
        let val e = find off
        in (Byte.bytesToString (subVec (v, off, e - off)), Int.min (hi, e + 1)) end
    end

  fun rdUlebBounded (v, off, limit) =
    let val hi = Int.min (limit, Word8Vector.length v)
    in
      if off < 0 orelse off >= hi then E.failAt (E.InvalidDwarf, "DWARF-ULEB", SOME off, "malformed ULEB128")
      else
        case Leb128.decodeUnsignedBounded {maxBytes = 10, allowNonMinimal = true} (v, off) of
          SOME (x, nxt) =>
            if nxt <= hi then (x, nxt)
            else E.failAt (E.InvalidDwarf, "DWARF-ULEB", SOME off, "truncated ULEB128")
        | NONE => E.failAt (E.InvalidDwarf, "DWARF-ULEB", SOME off, "malformed ULEB128")
    end

  fun rdSlebBounded (v, off, limit) =
    let val hi = Int.min (limit, Word8Vector.length v)
    in
      if off < 0 orelse off >= hi then E.failAt (E.InvalidDwarf, "DWARF-SLEB", SOME off, "malformed SLEB128")
      else
        case Leb128.decodeSignedBounded {maxBytes = 10, allowNonMinimal = true} (v, off) of
          SOME (x, nxt) =>
            if nxt <= hi then (x, nxt)
            else E.failAt (E.InvalidDwarf, "DWARF-SLEB", SOME off, "truncated SLEB128")
        | NONE => E.failAt (E.InvalidDwarf, "DWARF-SLEB", SOME off, "malformed SLEB128")
    end

  fun rdAddrBounded (ord, addrSz, v, off, limit) =
    if (addrSz <> 4 andalso addrSz <> 8) orelse not (addFits (off, addrSz, Int.min (limit, Word8Vector.length v))) then
      E.failAt (E.InvalidDwarf, "DWARF-ADDR", SOME off, "invalid or truncated DWARF address")
    else if addrSz = 8 then Binary.getU64 ord (v, off)
    else Word32.toLargeInt (Binary.getU32 ord (v, off))

  (* ---- .debug_line Decoder (DWARF v2-v5) ---- *)

  fun decodeLineProgram {order = ord, addressSize = defaultAddrSz} (v : Word8Vector.vector) : line_program list =
    let
      val n = Word8Vector.length v
      fun lpUnits (off, acc) =
        if not (addFits (off, 4, n)) then List.rev acc
        else
          case Binary.u32ToInt (Binary.getU32 ord (v, off)) of
            NONE => List.rev acc
          | SOME uLen =>
              if uLen < 10 then List.rev acc
              else
                let
                  val unitEnd = if addFits (off + 4, uLen, n) then off + 4 + uLen else n
                in
                  if not (addFits (off, 6, unitEnd)) then List.rev acc
                  else
                    let
                      val ver = Binary.getU16 ord (v, off + 4)
                      val minHdrBytes = if ver >= 5 then 18 else if ver = 4 then 16 else 15
                    in
                      if ver < 2 orelse not (addFits (off, minHdrBytes, unitEnd)) then List.rev acc
                      else
                        let
                          val (addrSz, hdrLenOff) =
                            if ver >= 5 then (Binary.getU8 (v, off + 6), off + 8)
                            else (defaultAddrSz, off + 6)
                        in
                          if addrSz <> 4 andalso addrSz <> 8 then List.rev acc
                          else
                            let
                              val p0 = hdrLenOff + 4
                              val progStart =
                                case Binary.u32ToInt (Binary.getU32 ord (v, hdrLenOff)) of
                                  SOME hl => if addFits (p0, hl, unitEnd) then p0 + hl else unitEnd
                                | NONE => unitEnd
                              val minInst = Int.max (1, Binary.getU8 (v, p0))
                              val (defStmt, lineBase, lineRange, opBase, opLensOff) =
                                if ver >= 4 then
                                  (Binary.getU8 (v, p0 + 2) <> 0, Binary.getI8 (v, p0 + 3), Int.max (1, Binary.getU8 (v, p0 + 4)), Binary.getU8 (v, p0 + 5), p0 + 6)
                                else
                                  (Binary.getU8 (v, p0 + 1) <> 0, Binary.getI8 (v, p0 + 2), Int.max (1, Binary.getU8 (v, p0 + 3)), Binary.getU8 (v, p0 + 4), p0 + 5)
                              val nStdOps = Int.max (0, opBase - 1)
                              val opLens = Vector.tabulate (nStdOps, fn i => if addFits (opLensOff, i + 1, progStart) then Binary.getU8 (v, opLensOff + i) else 0)
                              val tblStart = if addFits (opLensOff, nStdOps, progStart) then opLensOff + nStdOps else progStart

                              val (dirs, files) =
                                if ver >= 5 then
                                  let
                                    fun skipOrRead (fm, p) : (string option * int option * int) =
                                      if p >= progStart then (NONE, NONE, progStart)
                                      else
                                        case fm of
                                          8 => let val (s, p') = readCStrBounded (v, p, progStart) in (SOME s, NONE, p') end
                                        | 11 => if addFits (p, 1, progStart) then (NONE, SOME (Binary.getU8 (v, p)), p + 1) else (NONE, NONE, progStart)
                                        | 5 => if addFits (p, 2, progStart) then (NONE, SOME (Binary.getU16 ord (v, p)), p + 2) else (NONE, NONE, progStart)
                                        | 6 => if addFits (p, 4, progStart) then (NONE, Binary.u32ToInt (Binary.getU32 ord (v, p)), p + 4) else (NONE, NONE, progStart)
                                        | 7 => if addFits (p, 8, progStart) then (NONE, SOME (clampInt (Binary.getU64 ord (v, p))), p + 8) else (NONE, NONE, progStart)
                                        | 15 => let val (u, p') = rdUlebBounded (v, p, progStart) in (NONE, SOME (clampInt u), p') end
                                        | 14 => (NONE, NONE, if addFits (p, 4, progStart) then p + 4 else progStart)
                                        | 31 => (NONE, NONE, if addFits (p, 4, progStart) then p + 4 else progStart)
                                        | 30 => (NONE, NONE, if addFits (p, 16, progStart) then p + 16 else progStart)
                                        | _ => (NONE, NONE, progStart)
                                    fun readV5Table (pos, dsVecOpt : string vector option) =
                                      if pos >= progStart then ([], progStart)
                                      else
                                        let
                                          val fCnt = Binary.getU8 (v, pos)
                                          fun rdFmts (i, p, fAcc) =
                                            if i >= fCnt orelse p >= progStart then (List.rev fAcc, p)
                                            else
                                              let val (ct, p1) = rdUlebBounded (v, p, progStart)
                                              in
                                                if p1 >= progStart then (List.rev fAcc, progStart)
                                                else
                                                  let val (fm, p2) = rdUlebBounded (v, p1, progStart)
                                                  in rdFmts (i + 1, p2, (clampInt ct, clampInt fm) :: fAcc) end
                                              end
                                          val (fmts, pAfterF) = rdFmts (0, pos + 1, [])
                                        in
                                          if pAfterF >= progStart then ([], progStart)
                                          else
                                            let
                                              val (eCntInf, pEntries) = rdUlebBounded (v, pAfterF, progStart)
                                              val eCnt = clampNonNeg (eCntInf, 4096)
                                              fun rdEntries (i, p, eAcc) =
                                                if i >= eCnt orelse p >= progStart then (List.rev eAcc, p)
                                                else
                                                  let
                                                    fun rdCols ([], q, nm, diOpt) = (nm, diOpt, q)
                                                      | rdCols ((ct, fm) :: rest, q, nm, diOpt) =
                                                          if q >= progStart then (nm, diOpt, progStart)
                                                          else
                                                            let
                                                              val (sOpt, iOpt, q') = skipOrRead (fm, q)
                                                              val nm' = if ct = 1 then Option.getOpt (sOpt, nm) else nm
                                                              val di' = if ct = 2 then iOpt else diOpt
                                                            in rdCols (rest, q', nm', di') end
                                                    val (nm, diOpt, p') = rdCols (fmts, p, "", NONE)
                                                    val full =
                                                      case (dsVecOpt, diOpt) of
                                                        (SOME dv, SOME di) =>
                                                          if di >= 0 andalso di < Vector.length dv andalso nm <> "" andalso not (String.isPrefix "/" nm) then
                                                            let val d = Vector.sub (dv, di)
                                                            in if d = "" then nm else d ^ "/" ^ nm end
                                                          else nm
                                                      | _ => nm
                                                  in
                                                    if p' <= p then (List.rev (full :: eAcc), progStart)
                                                    else rdEntries (i + 1, p', full :: eAcc)
                                                  end
                                            in rdEntries (0, pEntries, []) end
                                        end
                                    val (ds, pAfterD) = readV5Table (tblStart, NONE)
                                    val (fs, _) = readV5Table (pAfterD, SOME (Vector.fromList ds))
                                  in (ds, fs) end
                                else
                                  let
                                    fun rdDirs (p, dAcc) =
                                      if p >= progStart orelse Word8Vector.sub (v, p) = 0w0 then (List.rev dAcc, Int.min (progStart, p + 1))
                                      else let val (s, p') = readCStrBounded (v, p, progStart) in rdDirs (p', s :: dAcc) end
                                    val (ds, fStart) = rdDirs (tblStart, [])
                                    val dsVec = Vector.fromList ds
                                    val nDirs = Vector.length dsVec
                                    fun rdFiles (p, fAcc) =
                                      if p >= progStart orelse Word8Vector.sub (v, p) = 0w0 then List.rev fAcc
                                      else
                                        let
                                          val (s, p1) = readCStrBounded (v, p, progStart)
                                        in
                                          if p1 >= progStart then List.rev (s :: fAcc)
                                          else
                                            let val (dirIdx, p2) = rdUlebBounded (v, p1, progStart)
                                            in
                                              if p2 >= progStart then List.rev (s :: fAcc)
                                              else
                                                let val (_, p3) = rdUlebBounded (v, p2, progStart)
                                                in
                                                  if p3 >= progStart then List.rev (s :: fAcc)
                                                  else
                                                    let
                                                      val (_, p4) = rdUlebBounded (v, p3, progStart)
                                                      val di = clampNonNeg (dirIdx, nDirs + 1)
                                                      val full = if di > 0 andalso di <= nDirs then Vector.sub (dsVec, di - 1) ^ "/" ^ s else s
                                                    in rdFiles (p4, full :: fAcc) end
                                                end
                                            end
                                        end
                                  in (ds, rdFiles (fStart, [])) end

                              val fileVec = Vector.fromList files
                              fun fileAt idx =
                                let val i0 = if ver >= 5 then idx else idx - 1
                                in if i0 >= 0 andalso i0 < Vector.length fileVec then Vector.sub (fileVec, i0) else "" end

                              val rowsRev = ref ([] : line_row list)
                              fun run (p, addr : IntInf.int, fileIdx : int, line : IntInf.int, col : int, isStmt : bool) =
                                if p >= unitEnd then ()
                                else
                                  let val opB = Binary.getU8 (v, p)
                                  in
                                    if opB = 0 then (* Extended opcode *)
                                      if p + 1 >= unitEnd then ()
                                      else
                                        let
                                          val (lenInf, p1) = rdUlebBounded (v, p + 1, unitEnd)
                                          val nextP =
                                            if IntInf.> (lenInf, IntInf.fromInt (unitEnd - p1)) then unitEnd
                                            else p1 + IntInf.toInt lenInf
                                        in
                                          if p1 >= nextP then run (nextP, addr, fileIdx, line, col, isStmt)
                                          else
                                            case Binary.getU8 (v, p1) of
                                              1 => (* DW_LNE_end_sequence *)
                                                (rowsRev := {address = addr, file = fileAt fileIdx, line = clampInt line, column = col, isStmt = isStmt, endSequence = true} :: !rowsRev;
                                                 run (nextP, zeroInf, 1, IntInf.fromInt 1, 0, defStmt))
                                            | 2 => (* DW_LNE_set_address *)
                                                if addFits (p1 + 1, addrSz, nextP) then
                                                  let val a = rdAddrBounded (ord, addrSz, v, p1 + 1, nextP)
                                                  in run (nextP, a, fileIdx, line, col, isStmt) end
                                                else run (nextP, addr, fileIdx, line, col, isStmt)
                                            | _ => run (nextP, addr, fileIdx, line, col, isStmt)
                                        end
                                    else if opB >= opBase then (* Special opcode *)
                                      let
                                        val adj = opB - opBase
                                        val addr' = IntInf.+ (addr, IntInf.fromInt ((adj div lineRange) * minInst))
                                        val line' = IntInf.+ (line, IntInf.fromInt (lineBase + (adj mod lineRange)))
                                        val () = rowsRev := {address = addr', file = fileAt fileIdx, line = clampInt line', column = col, isStmt = isStmt, endSequence = false} :: !rowsRev
                                      in run (p + 1, addr', fileIdx, line', col, isStmt) end
                                    else (* Standard opcode *)
                                      case opB of
                                        1 => (rowsRev := {address = addr, file = fileAt fileIdx, line = clampInt line, column = col, isStmt = isStmt, endSequence = false} :: !rowsRev; run (p + 1, addr, fileIdx, line, col, isStmt))
                                      | 2 =>
                                          if p + 1 >= unitEnd then ()
                                          else let val (d, p1) = rdUlebBounded (v, p + 1, unitEnd) in run (p1, IntInf.+ (addr, IntInf.* (d, IntInf.fromInt minInst)), fileIdx, line, col, isStmt) end
                                      | 3 =>
                                          if p + 1 >= unitEnd then ()
                                          else let val (d, p1) = rdSlebBounded (v, p + 1, unitEnd) in run (p1, addr, fileIdx, IntInf.+ (line, d), col, isStmt) end
                                      | 4 =>
                                          if p + 1 >= unitEnd then ()
                                          else let val (f, p1) = rdUlebBounded (v, p + 1, unitEnd) in run (p1, addr, clampInt f, line, col, isStmt) end
                                      | 5 =>
                                          if p + 1 >= unitEnd then ()
                                          else let val (c, p1) = rdUlebBounded (v, p + 1, unitEnd) in run (p1, addr, fileIdx, line, clampInt c, isStmt) end
                                      | 6 => run (p + 1, addr, fileIdx, line, col, not isStmt)
                                      | 7 => run (p + 1, addr, fileIdx, line, col, isStmt)
                                      | 8 =>
                                          let val inc = ((255 - opBase) div lineRange) * minInst
                                          in run (p + 1, IntInf.+ (addr, IntInf.fromInt inc), fileIdx, line, col, isStmt) end
                                      | 9 =>
                                          if not (addFits (p, 3, unitEnd)) then ()
                                          else
                                            let val inc = Binary.getU16 ord (v, p + 1)
                                            in run (p + 3, IntInf.+ (addr, IntInf.fromInt inc), fileIdx, line, col, isStmt) end
                                      | _ =>
                                          let
                                            val nArgs = if opB - 1 < Vector.length opLens then Vector.sub (opLens, opB - 1) else 0
                                            fun skipA (0, q) = q
                                              | skipA (k, q) =
                                                  if q >= unitEnd then unitEnd
                                                  else let val (_, q') = rdUlebBounded (v, q, unitEnd) in skipA (k - 1, q') end
                                          in run (skipA (nArgs, p + 1), addr, fileIdx, line, col, isStmt) end
                                  end
                              val () = run (progStart, zeroInf, 1, IntInf.fromInt 1, 0, defStmt)
                            in lpUnits (unitEnd, {version = ver, directories = dirs, files = files, rows = List.rev (!rowsRev)} :: acc) end
                        end
                    end
                end
    in lpUnits (0, []) end

  fun lookupAddress (progs : line_program list, pc : IntInf.int) : line_row option =
    let
      fun pickBetter (cand : line_row, best : line_row option) : line_row option =
        case best of
          NONE => SOME cand
        | SOME b => if IntInf.>= (#address cand, #address b) then SOME cand else best
      fun scanRows ([], prev, best) =
            (case prev of
               SOME pr => if IntInf.<= (#address pr, pc) then pickBetter (pr, best) else best
             | NONE => best)
        | scanRows (r :: rs, prev, best) =
            if #endSequence r then
              let
                val best' =
                  case prev of
                    SOME pr =>
                      if IntInf.<= (#address pr, pc) andalso IntInf.< (pc, #address r) then pickBetter (pr, best)
                      else best
                  | NONE => best
              in scanRows (rs, NONE, best') end
            else
              let
                val best' =
                  case prev of
                    SOME pr =>
                      if IntInf.<= (#address pr, pc) andalso IntInf.< (pc, #address r) then pickBetter (pr, best)
                      else best
                  | NONE => best
              in scanRows (rs, SOME r, best') end
    in List.foldl (fn (p : line_program, best) => scanRows (#rows p, NONE, best)) NONE progs end

  (* ---- DWARF v4 .debug_line Encoder ---- *)

  (* LEB128 of an int, which a line table is mostly made of (Leb128 takes an IntInf.int) *)
  fun uleb (b, n) =
    if n < 0 then E.fail (E.InvalidDwarf, "DWARF-ULEB", "negative ULEB128 value")
    else if n < 128 then ByteBuf.pushIntByte (b, n)
    else (ByteBuf.pushIntByte (b, n mod 128 + 128); uleb (b, n div 128))
  fun sleb (b, n) =
    let val low = n mod 128 val rest = n div 128
    in
      if (rest = 0 andalso low < 64) orelse (rest = ~1 andalso low >= 64) then ByteBuf.pushIntByte (b, low)
      else (ByteBuf.pushIntByte (b, low + 128); sleb (b, rest))
    end

  (* the special opcodes GNU as uses: a line's advance from -5 to 8, and what is left for the address's *)
  val lineBase = ~5
  val lineRange = 14
  val opcodeBase = 13
  val constAdvance = (255 - opcodeBase) div lineRange   (* DW_LNS_const_add_pc's *)

  (* one row: the address advanced by da >= 0 and the line by dl, in one byte where a special opcode says both *)
  fun pushRow (prog, da, dl) =
    let
      val near = dl >= lineBase andalso dl < lineBase + lineRange
      val () = if near then () else (ByteBuf.pushByte (prog, 0w3); sleb (prog, dl))
      val base = opcodeBase - lineBase + (if near then dl else 0)
      fun fits a = a <= constAdvance andalso base + lineRange * a <= 255
      fun special a = ByteBuf.pushIntByte (prog, base + lineRange * a)
    in
      if fits da then special da
      else if da >= constAdvance andalso fits (da - constAdvance) then (ByteBuf.pushByte (prog, 0w8); special (da - constAdvance))
      else (ByteBuf.pushByte (prog, 0w2); uleb (prog, da); special 0)
    end
  fun pushFile (prog, f) = (ByteBuf.pushByte (prog, 0w4); uleb (prog, f))
  fun pushColumn (prog, c) = (ByteBuf.pushByte (prog, 0w5); uleb (prog, c))
  (* DW_LNE_set_address, its address by push *)
  fun pushSetAddress (prog, addressSize, push) =
    (ByteBuf.pushByte (prog, 0w0); uleb (prog, 1 + addressSize); ByteBuf.pushByte (prog, 0w2); push prog)
  fun pushEndSequence prog = (ByteBuf.pushByte (prog, 0w0); ByteBuf.pushByte (prog, 0w1); ByteBuf.pushByte (prog, 0w1))

  (* the unit of a line number program, and where in it the program begins *)
  fun lineUnitV4 (ord, directories, files : (string * int) list, prog) : Word8Vector.vector * int =
    let
      val hdr = ByteBuf.new 128
      fun str s = (ByteBuf.pushString (hdr, s); ByteBuf.pushByte (hdr, 0w0))
      val () = (
        ByteBuf.pushIntByte (hdr, 1);   (* minimum_instruction_length *)
        ByteBuf.pushIntByte (hdr, 1);   (* maximum_operations_per_instruction *)
        ByteBuf.pushIntByte (hdr, 1);   (* default_is_stmt *)
        ByteBuf.pushIntByte (hdr, lineBase + 256);
        ByteBuf.pushIntByte (hdr, lineRange);
        ByteBuf.pushIntByte (hdr, opcodeBase);
        List.app (fn l => ByteBuf.pushIntByte (hdr, l)) [0, 1, 1, 1, 1, 0, 0, 0, 1, 0, 0, 1];
        List.app str directories;
        ByteBuf.pushByte (hdr, 0w0);
        List.app (fn (fnm, di) => (str fnm; uleb (hdr, di); uleb (hdr, 0); uleb (hdr, 0))) files;
        ByteBuf.pushByte (hdr, 0w0)
      )
      val nhdr = ByteBuf.length hdr
      val unitLen = 2 + 4 + nhdr + ByteBuf.length prog
      val out = ByteBuf.new (4 + unitLen)
    in
      ByteBuf.pushU32 ord (out, Word32.fromInt unitLen);
      ByteBuf.pushU16 ord (out, 4);
      ByteBuf.pushU32 ord (out, Word32.fromInt nhdr);
      ByteBuf.pushBytes (out, ByteBuf.toVector hdr);
      ByteBuf.pushBytes (out, ByteBuf.toVector prog);
      (ByteBuf.toVector out, 10 + nhdr)
    end

  fun encodeLineProgramV4 {order = ord, addressSize, directories, files, rows, endAddress} : Word8Vector.vector =
    let
      val () =
        if addressSize <> 4 andalso addressSize <> 8 then
          E.fail (E.InvalidDwarf, "DWARF-ADDR", "addressSize must be 4 or 8")
        else ()
      val prog = ByteBuf.new 128
      val zero = zeroInf
      val curAddr = ref (NONE : IntInf.int option)
      val curFile = ref 1
      val curLine = ref 1
      val curCol = ref 0
      val curStmt = ref true
      fun setAddress a =
        pushSetAddress (prog, addressSize, fn b => if addressSize = 8 then ByteBuf.pushU64 ord (b, a)
                                                   else ByteBuf.pushU32 ord (b, Word32.fromLargeInt a))
      (* how far a is from the row before, set anew at first, where it lies before that or far past it *)
      fun advanceTo a =
        let
          val near = case !curAddr of
                       SOME c => let val d = IntInf.- (a, c)
                                 in if IntInf.>= (d, zero) andalso IntInf.< (d, IntInf.fromInt 1048576)
                                    then SOME (IntInf.toInt d) else NONE end
                     | NONE => NONE
        in curAddr := SOME a; case near of SOME d => d | NONE => (setAddress a; 0) end
    in
      List.app (fn {address, fileIndex, line, column, isStmt} =>
                  let val da = advanceTo address
                  in
                    if fileIndex <> !curFile then (pushFile (prog, fileIndex); curFile := fileIndex) else ();
                    if column <> !curCol then (pushColumn (prog, column); curCol := column) else ();
                    if isStmt <> !curStmt then (ByteBuf.pushByte (prog, 0w6); curStmt := isStmt) else ();
                    pushRow (prog, da, line - !curLine);
                    curLine := line
                  end) rows;
      (case advanceTo endAddress of 0 => () | d => (ByteBuf.pushByte (prog, 0w2); uleb (prog, d)));
      pushEndSequence prog;
      #1 (lineUnitV4 (ord, directories, files, prog))
    end

  (* ---- Sections of a relocatable object: the places left to a linker ---- *)

  datatype place = InCode of int | InLines | InAbbrevs | InFrames of int
  type object_section = {bytes : Word8Vector.vector, places : (int * place) list}

  fun objectLines {order = ord, addressSize, directories, files,
                   rows : {at : int, file : int, line : int, column : int} list, begins, size} : object_section =
    let
      val () =
        if addressSize <> 4 andalso addressSize <> 8 then
          E.fail (E.InvalidDwarf, "DWARF-ADDR", "addressSize must be 4 or 8")
        else ()
      val prog = ByteBuf.new 4096
      val from = case rows of {at, ...} :: _ => at | [] => 0
      val () = if from < 0 orelse size < 0 then E.fail (E.InvalidDwarf, "DWARF-ROWS", "negative offset or size") else ()
      val () = pushSetAddress (prog, addressSize, fn b => ByteBuf.pushZeros (b, addressSize))
      val addressAt = ByteBuf.length prog - addressSize
      fun after (a, begins) = case begins of b :: later => if b < a then after (a, later) else begins | [] => []
      fun go ([], _, at, _, _, _) = at
        | go ({at = a, file, line, column} :: rest, begins, at, f, l, c) =
            let val begins = after (a, begins)
            in
              if a < at then E.fail (E.InvalidDwarf, "DWARF-ROWS", "the rows of a line table not by address") else ();
              if file <> f then pushFile (prog, file) else ();
              if column <> c then pushColumn (prog, column) else ();
              pushRow (prog, a - at, line - l);
              (* DW_LNS_set_prologue_end, on the second, since lldb keeps the last row of an address *)
              let
                val begins' =
                  case begins of
                    b :: more => if b = a then (ByteBuf.pushByte (prog, 0w10); pushRow (prog, 0, 0); more) else begins
                  | [] => []
              in go (rest, begins', a, file, line, column) end
            end
      val last = go (rows, begins, from, 1, 1, 0)
      val () = if size < last then E.fail (E.InvalidDwarf, "DWARF-ROWS", "a line table's row past the code") else ()
      val () = if size > last then (ByteBuf.pushByte (prog, 0w2); uleb (prog, size - last)) else ()
      val () = pushEndSequence prog
      val (bytes, start) = lineUnitV4 (ord, directories, files, prog)
    in {bytes = bytes, places = [(start + addressAt, InCode from)]} end

  (* ---- .debug_info & .debug_abbrev Decoder & v4 Encoder ---- *)

  type abbrev_entry = int * int * bool * (int * int * IntInf.int option) list

  fun parseAbbrevTable (v : Word8Vector.vector, start : int) : abbrev_entry list =
    let
      val n = Word8Vector.length v
      fun lp (p, acc) =
        if p < 0 orelse p >= n then List.rev acc
        else
          let val (codeInf, p1) = rdUlebBounded (v, p, n)
              val code = clampInt codeInf
          in
            if code = 0 orelse p1 >= n then List.rev acc
            else
              let
                val (tagInf, p2) = rdUlebBounded (v, p1, n)
              in
                if p2 >= n then List.rev acc
                else
                  let
                    val hasCh = Binary.getU8 (v, p2) <> 0
                    fun rdAttrs (q, aAcc) =
                      if q >= n then (List.rev aAcc, q)
                      else
                        let val (atInf, q1) = rdUlebBounded (v, q, n)
                        in
                          if q1 >= n then (List.rev aAcc, n)
                          else
                            let val (fmInf, q2) = rdUlebBounded (v, q1, n)
                            in
                              if atInf = zeroInf andalso fmInf = zeroInf then (List.rev aAcc, q2)
                              else
                                let val fm = clampInt fmInf
                                in
                                  if fm = 33 then (* DW_FORM_implicit_const *)
                                    if q2 >= n then (List.rev aAcc, n)
                                    else
                                      let val (cVal, q3) = rdSlebBounded (v, q2, n)
                                      in rdAttrs (q3, (clampInt atInf, fm, SOME cVal) :: aAcc) end
                                  else rdAttrs (q2, (clampInt atInf, fm, NONE) :: aAcc)
                                end
                            end
                        end
                    val (attrs, pNext) = rdAttrs (p2 + 1, [])
                  in lp (pNext, (code, clampInt tagInf, hasCh, attrs) :: acc) end
              end
          end
    in lp (start, []) end

  fun makeAbbrevLookup (abbrs : abbrev_entry list) : int -> abbrev_entry option =
    let
      val maxCode = List.foldl (fn ((c, _, _, _), m) => if c > m then c else m) 0 abbrs
    in
      if maxCode > 0 andalso maxCode <= 4096 then
        let
          val tbl = Array.array (maxCode + 1, NONE : abbrev_entry option)
          val () = List.app (fn e as (c, _, _, _) => if c >= 0 andalso c <= maxCode then Array.update (tbl, c, SOME e) else ()) abbrs
        in fn c => if c >= 0 andalso c <= maxCode then Array.sub (tbl, c) else NONE end
      else fn c => List.find (fn (k, _, _, _) => k = c) abbrs
    end

  fun decodeCompileUnits {order = ord, debugInfo, debugAbbrev, debugStr} : compile_unit list =
    let
      val n = Word8Vector.length debugInfo
      val strLen = Word8Vector.length debugStr
      fun readForm (fm, implOpt, addrSz, p, uEnd, depth) : (string option * IntInf.int option * int) =
        if depth > 8 orelse p > uEnd then (NONE, NONE, uEnd)
        else if fm = 25 then (NONE, SOME (IntInf.fromInt 1), p) (* DW_FORM_flag_present *)
        else if fm = 33 then (NONE, implOpt, p) (* DW_FORM_implicit_const *)
        else if p >= uEnd then (NONE, NONE, uEnd)
        else
          case fm of
            1  => if addFits (p, addrSz, uEnd) then (NONE, SOME (rdAddrBounded (ord, addrSz, debugInfo, p, uEnd)), p + addrSz) else (NONE, NONE, uEnd)
          | 2  =>
              let val (l, p1) = rdUlebBounded (debugInfo, p, uEnd)
                  val nxt = if IntInf.> (l, IntInf.fromInt (uEnd - p1)) then uEnd else p1 + IntInf.toInt l
              in (NONE, NONE, nxt) end
          | 3  =>
              if not (addFits (p, 2, uEnd)) then (NONE, NONE, uEnd)
              else let val l = Binary.getU16 ord (debugInfo, p) in (NONE, NONE, if addFits (p + 2, l, uEnd) then p + 2 + l else uEnd) end
          | 4  =>
              if not (addFits (p, 4, uEnd)) then (NONE, NONE, uEnd)
              else
                (case Binary.u32ToInt (Binary.getU32 ord (debugInfo, p)) of
                   SOME l => (NONE, NONE, if addFits (p + 4, l, uEnd) then p + 4 + l else uEnd)
                 | NONE => (NONE, NONE, uEnd))
          | 5  => if addFits (p, 2, uEnd) then (NONE, SOME (IntInf.fromInt (Binary.getU16 ord (debugInfo, p))), p + 2) else (NONE, NONE, uEnd)
          | 6  => if addFits (p, 4, uEnd) then (NONE, SOME (Word32.toLargeInt (Binary.getU32 ord (debugInfo, p))), p + 4) else (NONE, NONE, uEnd)
          | 7  => if addFits (p, 8, uEnd) then (NONE, SOME (Binary.getU64 ord (debugInfo, p)), p + 8) else (NONE, NONE, uEnd)
          | 8  => let val (s, p') = readCStrBounded (debugInfo, p, uEnd) in (SOME s, NONE, p') end
          | 9  =>
              let val (l, p1) = rdUlebBounded (debugInfo, p, uEnd)
                  val nxt = if IntInf.> (l, IntInf.fromInt (uEnd - p1)) then uEnd else p1 + IntInf.toInt l
              in (NONE, NONE, nxt) end
          | 10 =>
              if not (addFits (p, 1, uEnd)) then (NONE, NONE, uEnd)
              else let val l = Binary.getU8 (debugInfo, p) in (NONE, NONE, if addFits (p + 1, l, uEnd) then p + 1 + l else uEnd) end
          | 11 => if addFits (p, 1, uEnd) then (NONE, SOME (IntInf.fromInt (Binary.getU8 (debugInfo, p))), p + 1) else (NONE, NONE, uEnd)
          | 12 => if addFits (p, 1, uEnd) then (NONE, SOME (IntInf.fromInt (Binary.getU8 (debugInfo, p))), p + 1) else (NONE, NONE, uEnd)
          | 13 => let val (s, p') = rdSlebBounded (debugInfo, p, uEnd) in (NONE, SOME s, p') end
          | 14 =>
              if not (addFits (p, 4, uEnd)) then (NONE, NONE, uEnd)
              else
                let val s =
                      case Binary.u32ToInt (Binary.getU32 ord (debugInfo, p)) of
                        SOME so => #1 (readCStrBounded (debugStr, so, strLen))
                      | NONE => ""
                in (SOME s, NONE, p + 4) end
          | 15 => let val (u, p') = rdUlebBounded (debugInfo, p, uEnd) in (NONE, SOME u, p') end
          | 16 => (NONE, NONE, if addFits (p, 4, uEnd) then p + 4 else uEnd) (* DW_FORM_ref_addr (DWARF32) *)
          | 17 => (NONE, NONE, if addFits (p, 1, uEnd) then p + 1 else uEnd)
          | 18 => (NONE, NONE, if addFits (p, 2, uEnd) then p + 2 else uEnd)
          | 19 => (NONE, NONE, if addFits (p, 4, uEnd) then p + 4 else uEnd)
          | 20 => (NONE, NONE, if addFits (p, 8, uEnd) then p + 8 else uEnd)
          | 21 => let val (_, p') = rdUlebBounded (debugInfo, p, uEnd) in (NONE, NONE, p') end
          | 22 =>
              let val (indFm, p1) = rdUlebBounded (debugInfo, p, uEnd)
              in readForm (clampInt indFm, NONE, addrSz, p1, uEnd, depth + 1) end
          | 23 => if addFits (p, 4, uEnd) then (NONE, SOME (Word32.toLargeInt (Binary.getU32 ord (debugInfo, p))), p + 4) else (NONE, NONE, uEnd)
          | 24 =>
              let val (l, p1) = rdUlebBounded (debugInfo, p, uEnd)
                  val nxt = if IntInf.> (l, IntInf.fromInt (uEnd - p1)) then uEnd else p1 + IntInf.toInt l
              in (NONE, NONE, nxt) end
          | 30 => (NONE, NONE, if addFits (p, 16, uEnd) then p + 16 else uEnd) (* DW_FORM_data16 *)
          | 31 => (NONE, NONE, if addFits (p, 4, uEnd) then p + 4 else uEnd) (* DW_FORM_line_strp *)
          | 32 => (NONE, NONE, if addFits (p, 4, uEnd) then p + 4 else uEnd) (* DW_FORM_ref_sup4 *)
          | 37 => let val (_, p') = rdUlebBounded (debugInfo, p, uEnd) in (NONE, NONE, p') end
          | _ => (NONE, NONE, uEnd) (* bail cleanly on exotic form *)

      fun lpUnits (off, acc) =
        if not (addFits (off, 11, n)) then List.rev acc
        else
          case Binary.u32ToInt (Binary.getU32 ord (debugInfo, off)) of
            NONE => List.rev acc
          | SOME uLen =>
              let
                val ver = Binary.getU16 ord (debugInfo, off + 4)
                val minLen = if ver >= 5 then 8 else 7
                val hdrBytes = if ver >= 5 then 12 else 11
              in
                if uLen < minLen orelse not (addFits (off, hdrBytes, n)) then List.rev acc
                else
                  let
                    val uEnd = if addFits (off + 4, uLen, n) then off + 4 + uLen else n
                    val (abbrOffOpt, addrSz, dieStart) =
                      if ver >= 5 then
                        let
                          val uType = Binary.getU8 (debugInfo, off + 6)
                          val extra =
                            if uType = 4 orelse uType = 5 then 8
                            else if uType = 2 orelse uType = 6 then 12
                            else 0
                          val ds = if addFits (off + 12, extra, uEnd) then off + 12 + extra else uEnd
                        in
                          (Binary.u32ToInt (Binary.getU32 ord (debugInfo, off + 8)),
                           Binary.getU8 (debugInfo, off + 7),
                           ds)
                        end
                      else
                        (Binary.u32ToInt (Binary.getU32 ord (debugInfo, off + 6)),
                         Binary.getU8 (debugInfo, off + 10),
                         off + 11)
                  in
                    if (addrSz <> 4 andalso addrSz <> 8) orelse dieStart > uEnd then lpUnits (uEnd, acc)
                    else
                      let
                        val abbrs =
                          case abbrOffOpt of
                            SOME ao => parseAbbrevTable (debugAbbrev, ao)
                          | NONE => []
                        val findAbbr = makeAbbrevLookup abbrs
                        val prodRef = ref "" val nameRef = ref "" val dirRef = ref ""
                        val loRef = ref zeroInf val hiRef = ref zeroInf val cuHiIsOff = ref false
                        val stmtRef = ref (NONE : IntInf.int option)
                        val subsRev = ref ([] : subprogram_die list)

                        fun walkDies p =
                          if p >= uEnd then ()
                          else
                            let val (codeInf, p1) = rdUlebBounded (debugInfo, p, uEnd)
                                val code = clampInt codeInf
                            in
                              if code = 0 then walkDies p1
                              else
                                case findAbbr code of
                                  NONE => ()
                                | SOME (_, tag, _, attrs) =>
                                    let
                                      val sNm = ref "" val sLo = ref zeroInf val sHi = ref zeroInf val sHiIsOff = ref false
                                      val cLo = ref zeroInf val cHi = ref zeroInf val cHiIsOff = ref false
                                      val hasCuLo = ref false val hasCuHi = ref false
                                      fun evalAttrs ([], q) = q
                                        | evalAttrs ((at, fm, implOpt) :: rest, q) =
                                            if q > uEnd orelse (q = uEnd andalso fm <> 25 andalso fm <> 33) then uEnd
                                            else
                                              let val (sOpt, iOpt, q') = readForm (fm, implOpt, addrSz, q, uEnd, 0)
                                                  val () =
                                                    if tag = 0x11 then (* DW_TAG_compile_unit *)
                                                      (case (at, sOpt, iOpt) of
                                                         (0x25, SOME s, _) => prodRef := s
                                                       | (0x03, SOME s, _) => nameRef := s
                                                       | (0x1B, SOME s, _) => dirRef := s
                                                       | (0x11, _, SOME x) => (cLo := x; hasCuLo := true)
                                                       | (0x12, _, SOME x) => (cHi := x; cHiIsOff := (fm <> 1); hasCuHi := true)
                                                       | (0x10, _, SOME x) => stmtRef := SOME x
                                                       | _ => ())
                                                    else if tag = 0x2E then (* DW_TAG_subprogram *)
                                                      (case (at, sOpt, iOpt) of
                                                         (0x03, SOME s, _) => sNm := s
                                                       | (0x11, _, SOME x) => sLo := x
                                                       | (0x12, _, SOME x) => (sHi := x; sHiIsOff := (fm <> 1))
                                                       | _ => ())
                                                    else ()
                                              in evalAttrs (rest, q') end
                                      val pNext = evalAttrs (attrs, p1)
                                      val () =
                                        if tag = 0x11 then (
                                          if !hasCuLo then loRef := !cLo else ();
                                          if !hasCuHi then (hiRef := !cHi; cuHiIsOff := !cHiIsOff) else ()
                                        ) else if tag = 0x2E andalso !sNm <> "" then
                                          let val hi = if !sHiIsOff then IntInf.+ (!sLo, !sHi) else !sHi
                                          in subsRev := {name = !sNm, lowPc = !sLo, highPc = hi} :: !subsRev end
                                        else ()
                                    in walkDies pNext end
                            end
                        val () = walkDies dieStart
                        val finalHi = if !cuHiIsOff then IntInf.+ (!loRef, !hiRef) else !hiRef
                        val cu : compile_unit = {
                          version = ver, producer = !prodRef, name = !nameRef, compDir = !dirRef,
                          lowPc = !loRef, highPc = finalHi, stmtListOffset = !stmtRef,
                          subprograms = List.rev (!subsRev)
                        }
                      in lpUnits (uEnd, cu :: acc) end
                  end
              end
    in lpUnits (0, []) end

  (* a compilation unit of version 4 with its functions, each address by
     push, whose own word it is, and the line program's offset by lines *)
  fun unitV4 {ord, addressSize, producer, name, compDir, low, size, lines, subs, push} :
        {debugInfo : ByteBuf.t, debugAbbrev : Word8Vector.vector} =
    let
      val () =
        if addressSize <> 4 andalso addressSize <> 8 then
          E.fail (E.InvalidDwarf, "DWARF-ADDR", "addressSize must be 4 or 8")
        else ()
      val ab = ByteBuf.new 64
      val hasSubs = not (null subs)
      fun abbrev (code, tag, children, attrs) =
        (uleb (ab, code); uleb (ab, tag); ByteBuf.pushIntByte (ab, if children then 1 else 0);
         List.app (fn (at, form) => (uleb (ab, at); uleb (ab, form))) attrs; uleb (ab, 0); uleb (ab, 0))
      val () = abbrev (1, 0x11, hasSubs,   (* DW_TAG_compile_unit: producer, name, comp_dir as strings, low_pc an address, *)
                       [(0x25, 0x08), (0x03, 0x08), (0x1B, 0x08), (0x11, 0x01), (0x12, 0x06)]   (* high_pc its size *)
                       @ (if isSome lines then [(0x10, 0x17)] else []))
      val () = if hasSubs then abbrev (2, 0x2E, false, [(0x03, 0x08), (0x11, 0x01), (0x12, 0x06)]) (* DW_TAG_subprogram *)
               else ()
      val () = uleb (ab, 0)
      val out = ByteBuf.new (128 + 32 * length subs)
      fun str s = (ByteBuf.pushString (out, s); ByteBuf.pushByte (out, 0w0))
    in
      ByteBuf.pushU32 ord (out, 0w0);   (* unit_length, below *)
      ByteBuf.pushU16 ord (out, 4);
      ByteBuf.pushU32 ord (out, 0w0);   (* the abbreviations' offset *)
      ByteBuf.pushIntByte (out, addressSize);
      uleb (out, 1); str producer; str name; str compDir; push (out, low); ByteBuf.pushU32 ord (out, size);
      (case lines of SOME f => f out | NONE => ());
      List.app (fn (nm, start, n) => (uleb (out, 2); str nm; push (out, start); ByteBuf.pushU32 ord (out, n))) subs;
      if hasSubs then ByteBuf.pushByte (out, 0w0) else ();
      let val len = ByteBuf.new 4
      in
        ByteBuf.pushU32 ord (len, Word32.fromInt (ByteBuf.length out - 4));
        Word8Vector.appi (fn (i, w) => ByteBuf.update (out, i, w)) (ByteBuf.toVector len)
      end;
      {debugInfo = out, debugAbbrev = ByteBuf.toVector ab}
    end

  fun encodeCompileUnitV4 {order = ord, addressSize, cu : compile_unit} : {debugInfo : Word8Vector.vector, debugAbbrev : Word8Vector.vector} =
    let
      fun sizeOf (lo, hi) = Word32.fromLargeInt (IntInf.- (hi, lo))
      val {debugInfo, debugAbbrev} =
        unitV4 {ord = ord, addressSize = addressSize, producer = #producer cu, name = #name cu, compDir = #compDir cu,
                low = #lowPc cu, size = sizeOf (#lowPc cu, #highPc cu),
                lines = Option.map (fn sl => fn b => ByteBuf.pushU32 ord (b, Word32.fromLargeInt sl)) (#stmtListOffset cu),
                subs = List.map (fn {name, lowPc, highPc} => (name, lowPc, sizeOf (lowPc, highPc))) (#subprograms cu),
                push = fn (b, a) => if addressSize = 8 then ByteBuf.pushU64 ord (b, a) else ByteBuf.pushU32 ord (b, Word32.fromLargeInt a)}
    in {debugInfo = ByteBuf.toVector debugInfo, debugAbbrev = debugAbbrev} end

  fun objectUnit {order = ord, addressSize, producer, name, compDir, size,
                  functions : {name : string, start : int, size : int} list} =
    let
      val places = ref [(6, InAbbrevs)]
      fun leave (b, n, p) = (places := (ByteBuf.length b, p) :: !places; ByteBuf.pushZeros (b, n))
      val {debugInfo, debugAbbrev} =
        unitV4 {ord = ord, addressSize = addressSize, producer = producer, name = name, compDir = compDir, low = 0,
                size = Word32.fromInt size, lines = SOME (fn b => leave (b, 4, InLines)),
                subs = List.map (fn {name, start, size} => (name, start, Word32.fromInt size)) functions,
                push = fn (b, a) => leave (b, addressSize, InCode a)}
    in
      {debugInfo = {bytes = ByteBuf.toVector debugInfo, places = List.rev (!places)} : object_section, debugAbbrev = debugAbbrev}
    end

  (* ---- .eh_frame CFI Decoder, Evaluator & x86-64 Encoder ---- *)

  fun decodeCfiOps (ord : Binary.order, addrSz : int, v : Word8Vector.vector, start : int, stop : int, codeAl : int, dataAl : int) : cfi_op list =
    let
      (* an expression: its length and its bytes *)
      fun block p =
        if p >= stop then (noBytes, stop)
        else
          let
            val (nInf, p1) = rdUlebBounded (v, p, stop)
            val len = clampNonNeg (nInf, stop - p1)
          in (subVec (v, p1, len), p1 + len) end
      fun lp (p, acc) =
        if p >= stop then List.rev acc
        else
          let val opB = Binary.getU8 (v, p)
              val hi = opB div 64 val lo = opB mod 64
          in
            if hi = 1 then lp (p + 1, CfaAdvanceLoc (mulIntClamped (IntInf.fromInt lo, codeAl)) :: acc)
            else if hi = 2 then
              if p + 1 >= stop then List.rev acc
              else
                let val (f, p1) = rdUlebBounded (v, p + 1, stop)
                in lp (p1, CfaOffset (lo, mulIntClamped (f, dataAl)) :: acc) end
            else if hi = 3 then lp (p + 1, CfaRestore lo :: acc)
            else
              case opB of
                0x00 => lp (p + 1, CfaNop :: acc)
              | 0x01 => (* DW_CFA_set_loc *)
                  if addFits (p + 1, addrSz, stop) then lp (p + 1 + addrSz, acc) else List.rev acc
              | 0x02 =>
                  if addFits (p, 2, stop) then lp (p + 2, CfaAdvanceLoc (mulIntClamped (IntInf.fromInt (Binary.getU8 (v, p + 1)), codeAl)) :: acc)
                  else List.rev acc
              | 0x03 =>
                  if addFits (p, 3, stop) then lp (p + 3, CfaAdvanceLoc (mulIntClamped (IntInf.fromInt (Binary.getU16 ord (v, p + 1)), codeAl)) :: acc)
                  else List.rev acc
              | 0x04 =>
                  if addFits (p, 5, stop) then
                    lp (p + 5, CfaAdvanceLoc (mulIntClamped (Word32.toLargeInt (Binary.getU32 ord (v, p + 1)), codeAl)) :: acc)
                  else List.rev acc
              | 0x05 => (* DW_CFA_offset_extended *)
                  if p + 1 >= stop then List.rev acc
                  else
                    let val (r, p1) = rdUlebBounded (v, p + 1, stop)
                    in if p1 >= stop then List.rev acc
                       else let val (f, p2) = rdUlebBounded (v, p1, stop)
                            in lp (p2, CfaOffset (clampInt r, mulIntClamped (f, dataAl)) :: acc) end
                    end
              | 0x06 => (* DW_CFA_restore_extended *)
                  if p + 1 >= stop then List.rev acc
                  else let val (r, p1) = rdUlebBounded (v, p + 1, stop) in lp (p1, CfaRestore (clampInt r) :: acc) end
              | 0x07 =>
                  if p + 1 >= stop then List.rev acc
                  else let val (r, p1) = rdUlebBounded (v, p + 1, stop) in lp (p1, CfaUndefined (clampInt r) :: acc) end
              | 0x08 =>
                  if p + 1 >= stop then List.rev acc
                  else let val (r, p1) = rdUlebBounded (v, p + 1, stop) in lp (p1, CfaSameValue (clampInt r) :: acc) end
              | 0x09 => (* DW_CFA_register *)
                  if p + 1 >= stop then List.rev acc
                  else
                    let val (_, p1) = rdUlebBounded (v, p + 1, stop)
                    in if p1 >= stop then List.rev acc
                       else let val (_, p2) = rdUlebBounded (v, p1, stop) in lp (p2, acc) end
                    end
              | 0x0A => lp (p + 1, acc) (* DW_CFA_remember_state *)
              | 0x0B => lp (p + 1, acc) (* DW_CFA_restore_state *)
              | 0x0C =>
                  if p + 1 >= stop then List.rev acc
                  else
                    let val (r, p1) = rdUlebBounded (v, p + 1, stop)
                    in if p1 >= stop then List.rev acc
                       else let val (o1, p2) = rdUlebBounded (v, p1, stop)
                            in lp (p2, CfaDefCfa (clampInt r, clampInt o1) :: acc) end
                    end
              | 0x0D =>
                  if p + 1 >= stop then List.rev acc
                  else let val (r, p1) = rdUlebBounded (v, p + 1, stop) in lp (p1, CfaDefCfaRegister (clampInt r) :: acc) end
              | 0x0E =>
                  if p + 1 >= stop then List.rev acc
                  else let val (o1, p1) = rdUlebBounded (v, p + 1, stop) in lp (p1, CfaDefCfaOffset (clampInt o1) :: acc) end
              | 0x0F =>
                  if p + 1 >= stop then List.rev acc
                  else let val (e, p1) = block (p + 1) in lp (p1, CfaDefCfaExpression e :: acc) end
              | 0x10 =>
                  if p + 1 >= stop then List.rev acc
                  else
                    let val (r, p1) = rdUlebBounded (v, p + 1, stop)
                        val (e, p2) = block p1
                    in lp (p2, CfaExpression (clampInt r, e) :: acc) end
              | 0x11 => (* DW_CFA_offset_extended_sf *)
                  if p + 1 >= stop then List.rev acc
                  else
                    let val (r, p1) = rdUlebBounded (v, p + 1, stop)
                    in if p1 >= stop then List.rev acc
                       else let val (sf, p2) = rdSlebBounded (v, p1, stop)
                            in lp (p2, CfaOffset (clampInt r, mulIntClamped (sf, dataAl)) :: acc) end
                    end
              | 0x12 => (* DW_CFA_def_cfa_sf *)
                  if p + 1 >= stop then List.rev acc
                  else
                    let val (r, p1) = rdUlebBounded (v, p + 1, stop)
                    in if p1 >= stop then List.rev acc
                       else let val (sf, p2) = rdSlebBounded (v, p1, stop)
                            in lp (p2, CfaDefCfa (clampInt r, mulIntClamped (sf, dataAl)) :: acc) end
                    end
              | 0x13 => (* DW_CFA_def_cfa_offset_sf *)
                  if p + 1 >= stop then List.rev acc
                  else let val (sf, p1) = rdSlebBounded (v, p + 1, stop) in lp (p1, CfaDefCfaOffset (mulIntClamped (sf, dataAl)) :: acc) end
              | 0x14 => (* DW_CFA_val_offset *)
                  if p + 1 >= stop then List.rev acc
                  else
                    let val (_, p1) = rdUlebBounded (v, p + 1, stop)
                    in if p1 >= stop then List.rev acc
                       else let val (_, p2) = rdUlebBounded (v, p1, stop) in lp (p2, acc) end
                    end
              | 0x15 => (* DW_CFA_val_offset_sf *)
                  if p + 1 >= stop then List.rev acc
                  else
                    let val (_, p1) = rdUlebBounded (v, p + 1, stop)
                    in if p1 >= stop then List.rev acc
                       else let val (_, p2) = rdSlebBounded (v, p1, stop) in lp (p2, acc) end
                    end
              | 0x16 =>
                  if p + 1 >= stop then List.rev acc
                  else
                    let val (r, p1) = rdUlebBounded (v, p + 1, stop)
                        val (e, p2) = block p1
                    in lp (p2, CfaValExpression (clampInt r, e) :: acc) end
              | _ => List.rev acc
          end
    in lp (start, []) end

  (* the records of .eh_frame, whose CIEs' id is 0 and whose FDEs say how
     far before them theirs is, or of .debug_frame, where the id is
     0xFFFFFFFF, an FDE says where its CIE is and from version 4 on a CIE has
     the sizes of an address and of a segment's number *)
  fun decodeFrames (debugFrame, {order = ord, addressSize, sectionVaddr}) (v : Word8Vector.vector) : {cies : cie list, fdes : fde list} =
    let
      val n = Word8Vector.length v
      val ciesRev = ref ([] : cie list)
      val fdesRev = ref ([] : fde list)

      fun readEncodedPtr (enc, aSz, p, limit) : (IntInf.int * int) option =
        if enc = 0xFF then SOME (zeroInf, p) (* DW_EH_PE_omit *)
        else
          let
            val fmt = enc mod 16
            val rel = (enc div 16) mod 8
            val rawOpt =
              case fmt of
                0x0 => if (aSz = 4 orelse aSz = 8) andalso addFits (p, aSz, limit)
                       then SOME (rdAddrBounded (ord, aSz, v, p, limit), p + aSz) else NONE
              | 0x1 => if p < limit then SOME (rdUlebBounded (v, p, limit)) else NONE
              | 0x2 => if addFits (p, 2, limit) then SOME (IntInf.fromInt (Binary.getU16 ord (v, p)), p + 2) else NONE
              | 0x3 => if addFits (p, 4, limit) then SOME (Word32.toLargeInt (Binary.getU32 ord (v, p)), p + 4) else NONE
              | 0x4 => if addFits (p, 8, limit) then SOME (Binary.getU64 ord (v, p), p + 8) else NONE
              | 0x9 => if p < limit then SOME (rdSlebBounded (v, p, limit)) else NONE
              | 0xA => if addFits (p, 2, limit) then SOME (IntInf.fromInt (Binary.getI16 ord (v, p)), p + 2) else NONE
              | 0xB => if addFits (p, 4, limit) then SOME (Int32.toLarge (Binary.getI32 ord (v, p)), p + 4) else NONE
              | 0xC => if addFits (p, 8, limit) then SOME (Binary.getI64 ord (v, p), p + 8) else NONE
              | _ => if addFits (p, 4, limit) then SOME (Int32.toLarge (Binary.getI32 ord (v, p)), p + 4) else NONE
          in
            Option.map (fn (rawVal, pNext) =>
              let val resolved =
                    if rel = 1 then IntInf.+ (IntInf.+ (sectionVaddr, IntInf.fromInt p), rawVal)
                    else rawVal
              in (resolved, pNext) end) rawOpt
          end

      fun lp off =
        if not (addFits (off, 4, n)) then ()
        else
          case Binary.u32ToInt (Binary.getU32 ord (v, off)) of
            NONE => ()
          | SOME len =>
              if len < 4 orelse not (addFits (off + 4, len, n)) then ()
              else
                let
                  val recEnd = off + 4 + len
                  val id = Binary.getU32 ord (v, off + 4)
                  val () =
                    if id = (if debugFrame then 0wxFFFFFFFF else 0w0) then (* CIE *)
                      if not (addFits (off, 9, recEnd)) then ()
                      else
                        let
                          val ver = Binary.getU8 (v, off + 8)
                          val (aug, p1a) = readCStrBounded (v, off + 9, recEnd)
                          val (cieAddrSz, p1) =
                            if debugFrame andalso ver >= 4 andalso addFits (p1a, 2, recEnd) then
                              let val a = Binary.getU8 (v, p1a)
                              in (if a = 4 orelse a = 8 then a else addressSize, p1a + 2) end
                            else (addressSize, p1a)
                        in
                          if p1 >= recEnd then ()
                          else
                            let val (caInf, p2) = rdUlebBounded (v, p1, recEnd)
                            in
                              if p2 >= recEnd then ()
                              else
                                let val (daInf, p3) = rdSlebBounded (v, p2, recEnd)
                                in
                                  if p3 >= recEnd then ()
                                  else
                                    let
                                      val (raInf, p4) = if ver >= 3 then rdUlebBounded (v, p3, recEnd) else (IntInf.fromInt (Binary.getU8 (v, p3)), p3 + 1)
                                      val (fdeEnc, opsStart) =
                                        if String.isPrefix "z" aug andalso p4 < recEnd then
                                          let
                                            val (alInf, p5) = rdUlebBounded (v, p4, recEnd)
                                            val augEnd =
                                              if IntInf.> (alInf, IntInf.fromInt (recEnd - p5)) then recEnd
                                              else p5 + IntInf.toInt alInf
                                            val encRef = ref 0
                                            fun walkAug (idx, q) =
                                              if idx >= String.size aug orelse q >= augEnd then ()
                                              else
                                                case String.sub (aug, idx) of
                                                  #"R" => (encRef := Binary.getU8 (v, q); walkAug (idx + 1, q + 1))
                                                | #"L" => walkAug (idx + 1, q + 1)
                                                | #"P" =>
                                                    let val pEnc = Binary.getU8 (v, q)
                                                    in
                                                      case readEncodedPtr (pEnc, cieAddrSz, q + 1, augEnd) of
                                                        SOME (_, q') => walkAug (idx + 1, q')
                                                      | NONE => ()
                                                    end
                                                | #"S" => walkAug (idx + 1, q)
                                                | #"B" => walkAug (idx + 1, q)
                                                | #"G" => walkAug (idx + 1, q)
                                                | _ => ()
                                            val () = walkAug (1, p5)
                                          in (!encRef, augEnd) end
                                        else (0, p4)
                                      val ca = clampInt caInf
                                      val da = clampInt daInf
                                      val ra = clampInt raInf
                                      val ops = decodeCfiOps (ord, cieAddrSz, v, opsStart, recEnd, ca, da)
                                    in
                                      ciesRev := {offset = off, version = ver, augmentation = aug, codeAlign = ca, dataAlign = da, retAddrReg = ra, fdeEncoding = fdeEnc, initialOps = ops} :: !ciesRev
                                    end
                                end
                            end
                        end
                    else (* FDE *)
                      if not (addFits (off, 8, recEnd)) then ()
                      else
                        let
                          val cieOff =
                            case Binary.u32ToInt id of
                              SOME given => if debugFrame then given else (off + 4) - given
                            | NONE => ~1
                          val cieOpt = List.find (fn c => #offset c = cieOff) (!ciesRev)
                          val (enc, ca, da, hasZ) =
                            case cieOpt of
                              SOME c => (#fdeEncoding c, #codeAlign c, #dataAlign c, String.isPrefix "z" (#augmentation c))
                            | NONE => (0x1B, 1, ~8, true)
                        in
                          case readEncodedPtr (enc, addressSize, off + 8, recEnd) of
                            NONE => ()
                          | SOME (pcB, p1) =>
                              (case readEncodedPtr (enc mod 16, addressSize, p1, recEnd) of
                                 NONE => ()
                               | SOME (pcR, p2) =>
                                   let
                                     val opsStart =
                                       if hasZ andalso p2 < recEnd then
                                         let val (alInf, p3) = rdUlebBounded (v, p2, recEnd)
                                         in if IntInf.> (alInf, IntInf.fromInt (recEnd - p3)) then recEnd else p3 + IntInf.toInt alInf end
                                       else p2
                                     val ops = decodeCfiOps (ord, addressSize, v, opsStart, recEnd, ca, da)
                                   in fdesRev := {offset = off, cieOffset = cieOff, pcBegin = pcB, pcRange = pcR, ops = ops} :: !fdesRev end)
                        end
                in lp recEnd end
      val () = lp 0
    in {cies = List.rev (!ciesRev), fdes = List.rev (!fdesRev)} end
  fun decodeEhFrame section = decodeFrames (false, section)
  fun decodeDebugFrame {order, addressSize} = decodeFrames (true, {order = order, addressSize = addressSize, sectionVaddr = zeroInf})

  fun evaluateUnwind (cie : cie, fde : fde, targetPc : IntInf.int) : unwind_row =
    let
      fun setSaved (r, o1, saved) = (r, o1) :: List.filter (fn (k, _) => k <> r) saved
      fun removeSaved (r, saved) = List.filter (fn (k, _) => k <> r) saved
      fun applyOp (initSaved, op1, pc, reg, off, saved) =
        case op1 of
          CfaAdvanceLoc d => (IntInf.+ (pc, IntInf.fromInt d), reg, off, saved)
        | CfaDefCfa (r, o1) => (pc, r, o1, saved)
        | CfaDefCfaRegister r => (pc, r, off, saved)
        | CfaDefCfaOffset o1 => (pc, reg, o1, saved)
        | CfaOffset (r, o1) => (pc, reg, off, setSaved (r, o1, saved))
        | CfaSameValue r => (pc, reg, off, removeSaved (r, saved))
        | CfaRestore r =>
            (case List.find (fn (k, _) => k = r) initSaved of
               SOME (_, origOff) => (pc, reg, off, setSaved (r, origOff, saved))
             | NONE => (pc, reg, off, removeSaved (r, saved)))
        | CfaUndefined r => (pc, reg, off, removeSaved (r, saved))
        | CfaExpression (r, _) => (pc, reg, off, removeSaved (r, saved))
        | CfaValExpression (r, _) => (pc, reg, off, removeSaved (r, saved))
        | CfaDefCfaExpression _ => (pc, ~1, 0, saved)
        | CfaNop => (pc, reg, off, saved)
      val (pc0, reg0, off0, sav0) =
        List.foldl (fn (op1, (p, r, o1, s)) => applyOp ([], op1, p, r, o1, s)) (#pcBegin fde, 7, 8, []) (#initialOps cie)
      fun runFde ([], p, r, o1, s) = {pc = p, cfaReg = r, cfaOffset = o1, savedRegs = s}
        | runFde (op1 :: rest, p, r, o1, s) =
            let val (p', r', o1', s') = applyOp (sav0, op1, p, r, o1, s)
            in if IntInf.> (p', targetPc) then {pc = p, cfaReg = r, cfaOffset = o1, savedRegs = s}
               else runFde (rest, p', r', o1', s') end
    in runFde (#ops fde, pc0, reg0, off0, sav0) end

  (* an expression's bytes: a number in the shortest form, a choice as a
     jump to its first operations, past the second and a jump over the first;
     and where that is to the end, an operation there that does nothing,
     since old lldbs (9) refuse a jump that is past the last *)
  fun operations (ops : dw_op list) : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
      fun code k = ByteBuf.pushIntByte (b, k)
      fun size (what, k) = if k < 32768 then ByteBuf.pushU16LE (b, k)
                           else E.fail (E.InvalidDwarf, "DWARF-EXPRESSION", what ^ " too long for its jump")
      fun one (OpConst k) =
            if k >= 0 andalso k < 32 then code (0x30 + k)
            else if k >= 0 andalso k < 256 then (code 0x08; code k)
            else (code 0x11; sleb (b, k))
        | one (OpRegister (r, k)) =
            if r < 0 then E.fail (E.InvalidDwarf, "DWARF-EXPRESSION", "negative register number")
            else (if r < 32 then code (0x70 + r) else (code 0x92; uleb (b, r)); sleb (b, k))
        | one (OpPlusConst k) =
            if k < 0 then E.fail (E.InvalidDwarf, "DWARF-EXPRESSION", "DW_OP_plus_uconst of a negative number")
            else if k = 0 then () else (code 0x23; uleb (b, k))
        | one OpDeref = code 0x06
        | one (OpDerefSize k) =
            if k < 1 orelse k > 255 then E.fail (E.InvalidDwarf, "DWARF-EXPRESSION", "invalid DW_OP_deref_size")
            else (code 0x94; code k)
        | one OpDup = code 0x12
        | one OpDrop = code 0x13
        | one OpSwap = code 0x16
        | one OpAnd = code 0x1A
        | one OpMinus = code 0x1C
        | one OpMul = code 0x1E
        | one OpNeg = code 0x1F
        | one OpPlus = code 0x22
        | one OpShl = code 0x24
        | one OpShr = code 0x25
        | one OpShra = code 0x26
        | one OpEq = code 0x29
        | one OpNe = code 0x2E
        | one (OpChoose (yes, no)) =
            let val y = operations yes val n = operations no
            in
              code 0x28; size ("a choice", Word8Vector.length n + 3); ByteBuf.pushBytes (b, n);
              code 0x2F; size ("a choice", Word8Vector.length y); ByteBuf.pushBytes (b, y)
            end
    in List.app one ops; ByteBuf.toVector b end
  fun expression ops =
    case List.rev ops of
      OpChoose _ :: _ => Word8Vector.concat [operations ops, Word8Vector.fromList [0wx96]]   (* DW_OP_nop *)
    | _ => operations ops

  fun pushBlock (b, e) = (uleb (b, Word8Vector.length e); ByteBuf.pushBytes (b, e))
  fun pushCfiOp (b : ByteBuf.t, dataAl : int, op1 : cfi_op) : unit =
    case op1 of
      CfaAdvanceLoc d =>
        if d < 0 then E.fail (E.InvalidDwarf, "DWARF-CFI", "an advance of the location backwards")
        else if d < 64 then ByteBuf.pushIntByte (b, 0x40 + d)
        else if d < 256 then (ByteBuf.pushByte (b, 0wx02); ByteBuf.pushIntByte (b, d))
        else if d < 65536 then (ByteBuf.pushByte (b, 0wx03); ByteBuf.pushU16LE (b, d))
        else (ByteBuf.pushByte (b, 0wx04); ByteBuf.pushU32LE (b, Word32.fromInt d))
    | CfaDefCfa (r, o1) =>
        if r < 0 then E.fail (E.InvalidDwarf, "DWARF-CFI", "negative CFA register")
        else if o1 >= 0 then (ByteBuf.pushByte (b, 0wx0C); uleb (b, r); uleb (b, o1))
        else if dataAl <> 0 andalso o1 mod dataAl = 0 then (ByteBuf.pushByte (b, 0wx12); uleb (b, r); sleb (b, Int.quot (o1, dataAl)))
        else E.fail (E.InvalidDwarf, "DWARF-CFI", "negative CFA offset not aligned to data alignment")
    | CfaDefCfaRegister r => (ByteBuf.pushByte (b, 0wx0D); uleb (b, r))
    | CfaDefCfaOffset o1 =>
        if o1 >= 0 then (ByteBuf.pushByte (b, 0wx0E); uleb (b, o1))
        else if dataAl <> 0 andalso o1 mod dataAl = 0 then (ByteBuf.pushByte (b, 0wx13); sleb (b, Int.quot (o1, dataAl)))
        else E.fail (E.InvalidDwarf, "DWARF-CFI", "negative CFA offset not aligned to data alignment")
    | CfaOffset (r, o1) =>
        if r < 0 then E.fail (E.InvalidDwarf, "DWARF-CFI", "negative CFI register")
        else if dataAl = 0 orelse o1 mod dataAl <> 0 then E.fail (E.InvalidDwarf, "DWARF-CFI", "CFI offset not a multiple of data alignment")
        else
          let val fact = Int.quot (o1, dataAl)
          in
            if fact >= 0 then
              if r < 64 then (ByteBuf.pushIntByte (b, 0x80 + r); uleb (b, fact))
              else (ByteBuf.pushByte (b, 0wx05); uleb (b, r); uleb (b, fact))
            else (ByteBuf.pushByte (b, 0wx11); uleb (b, r); sleb (b, fact))
          end
    | CfaSameValue r => (ByteBuf.pushByte (b, 0wx08); uleb (b, r))
    | CfaRestore r =>
        if r < 0 then E.fail (E.InvalidDwarf, "DWARF-CFI", "negative CFI register")
        else if r < 64 then ByteBuf.pushIntByte (b, 0xC0 + r)
        else (ByteBuf.pushByte (b, 0wx06); uleb (b, r))
    | CfaUndefined r => (ByteBuf.pushByte (b, 0wx07); uleb (b, r))
    | CfaDefCfaExpression e => (ByteBuf.pushByte (b, 0wx0F); pushBlock (b, e))
    | CfaExpression (r, e) => (ByteBuf.pushByte (b, 0wx10); uleb (b, r); pushBlock (b, e))
    | CfaValExpression (r, e) => (ByteBuf.pushByte (b, 0wx16); uleb (b, r); pushBlock (b, e))
    | CfaNop => ByteBuf.pushByte (b, 0wx00)

  (* a record of a section of frames, filled up to a multiple of 8 bytes,
     so that what a linker puts after them is no gap, which would read as
     .eh_frame's end; where it begins *)
  fun frameRecord (out, body) =
    let val () = while (4 + ByteBuf.length body) mod 8 <> 0 do pushCfiOp (body, ~8, CfaNop)
        val at = ByteBuf.length out
    in ByteBuf.pushU32LE (out, Word32.fromInt (ByteBuf.length body)); ByteBuf.pushBytes (out, ByteBuf.toVector body); at end

  (* .eh_frame's records: a CIE for each of rules, of version 1,
     "zR", code and data alignment 1 and -8, the return address in the
     column ra and its FDEs' addresses 32 bits from where they stand
     (DW_EH_PE_pcrel | DW_EH_PE_sdata4), its rules those given; then the
     FDEs, each of the CIE of its number, its first address what start says
     of the field's place. *)
  fun ehFrame (ra, rules : cfi_op list list, fdes : (int * (int -> Word32.word) * Word32.word * cfi_op list) list) : ByteBuf.t =
    let
      val out = ByteBuf.new 256
      fun record body = frameRecord (out, body)
      fun cie ops =
        let val b = ByteBuf.new 32
        in
          ByteBuf.pushU32LE (b, 0w0); ByteBuf.pushByte (b, 0w1); ByteBuf.pushString (b, "zR\000");
          uleb (b, 1); sleb (b, ~8); uleb (b, ra); uleb (b, 1); ByteBuf.pushByte (b, 0wx1B);
          List.app (fn op1 => pushCfiOp (b, ~8, op1)) ops;
          record b
        end
      val cies = Vector.fromList (List.map cie rules)
      fun fde (rule, start, size, ops) =
        let val b = ByteBuf.new 32 val at = ByteBuf.length out
        in
          ByteBuf.pushU32LE (b, Word32.fromInt (at + 4 - Vector.sub (cies, rule)));
          ByteBuf.pushU32LE (b, start (at + 8)); ByteBuf.pushU32LE (b, size); ByteBuf.pushByte (b, 0w0);
          List.app (fn op1 => pushCfiOp (b, ~8, op1)) ops;
          ignore (record b)
        end
    in List.app fde fdes; out end

  fun encodeEhFrameX64 {sectionVaddr, fdes} : Word8Vector.vector =
    let
      fun from pcBegin at =
        let val delta = IntInf.- (pcBegin, IntInf.+ (sectionVaddr, IntInf.fromInt at))
        in
          if IntInf.< (delta, minI32) orelse IntInf.> (delta, maxI32) then
            E.fail (E.RelocationOverflow, "DWARF-EH-PCREL", "FDE PC-relative offset exceeds signed 32-bit range")
          else Word32.fromLargeInt (IntInf.mod (delta, pow32))
        end
      val out = ehFrame (16, [[CfaDefCfa (7, 8), CfaOffset (16, ~8)]],
                         List.map (fn {pcBegin, pcRange, ops} => (0, from pcBegin, Word32.fromLargeInt pcRange, ops)) fdes)
    in ByteBuf.pushU32LE (out, 0w0); ByteBuf.toVector out end

  (* what rules and functions say, refused where a function's rule is none *)
  fun checkFrames (rules : cfi_op list list, functions : {rule : int, start : int, size : int, ops : cfi_op list} list) =
    if List.exists (fn {rule, ...} => rule < 0 orelse rule >= length rules) functions
    then E.fail (E.InvalidDwarf, "DWARF-CFI", "an FDE of no CIE") else ()

  fun objectFrames {returnAddress, rules, functions : {rule : int, start : int, size : int, ops : cfi_op list} list} : object_section =
    let
      val places = ref ([] : (int * place) list)
      val () = checkFrames (rules, functions)
      val out = ehFrame (returnAddress, rules,
                         List.map (fn {rule, start, size, ops} =>
                                     (rule, fn at => (places := (at, InCode start) :: !places; 0w0), Word32.fromInt size, ops)) functions)
    in {bytes = ByteBuf.toVector out, places = List.rev (!places)} end

  (* .debug_frame's records (DWARF 4, 6.4.1): the CIEs, whose id is
     0xFFFFFFFF, of version 4, with no augmentation, addresses of 8 bytes and
     no segments; an FDE names its CIE by the offset in the section, and its
     first address and its size are addresses *)
  fun objectDebugFrames {returnAddress, rules, functions : {rule : int, start : int, size : int, ops : cfi_op list} list} : object_section =
    let
      val places = ref ([] : (int * place) list)
      val () = checkFrames (rules, functions)
      val out = ByteBuf.new 256
      fun cie ops =
        let val b = ByteBuf.new 32
        in
          ByteBuf.pushU32LE (b, 0wxFFFFFFFF); ByteBuf.pushByte (b, 0w4); ByteBuf.pushByte (b, 0w0);
          ByteBuf.pushByte (b, 0w8); ByteBuf.pushByte (b, 0w0);
          uleb (b, 1); sleb (b, ~8); uleb (b, returnAddress);
          List.app (fn op1 => pushCfiOp (b, ~8, op1)) ops;
          frameRecord (out, b)
        end
      val cies = Vector.fromList (List.map cie rules)
      fun fde {rule, start, size, ops} =
        let val b = ByteBuf.new 32 val at = ByteBuf.length out
        in
          places := (at + 8, InCode start) :: (at + 4, InFrames (Vector.sub (cies, rule))) :: !places;
          ByteBuf.pushZeros (b, 12); ByteBuf.pushU64LE (b, IntInf.fromInt size);
          List.app (fn op1 => pushCfiOp (b, ~8, op1)) ops;
          ignore (frameRecord (out, b))
        end
    in List.app fde functions; {bytes = ByteBuf.toVector out, places = List.rev (!places)} end
end
