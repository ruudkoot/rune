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

  fun subVec (v, s, len) =
    if len <= 0 orelse s < 0 orelse s >= Word8Vector.length v then Word8Vector.fromList []
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME (Int.min (len, Word8Vector.length v - s))))

  fun readCStr (v, off) =
    let val n = Word8Vector.length v
        fun find i = if i >= n orelse Word8Vector.sub (v, i) = 0w0 then i else find (i + 1)
        val e = find off
    in if off >= n then ("", n) else (Byte.bytesToString (subVec (v, off, e - off)), Int.min (n, e + 1)) end

  fun hasLebEnd (v, off, maxB) =
    let
      val n = Word8Vector.length v
      fun lp i =
        if i >= maxB orelse off + i >= n then false
        else if Word8.andb (Word8Vector.sub (v, off + i), 0wx80) = 0w0 then true
        else lp (i + 1)
    in off >= 0 andalso lp 0 end

  fun rdUleb (v, off) =
    if not (hasLebEnd (v, off, 10)) then E.failAt (E.InvalidDwarf, "DWARF-ULEB", SOME off, "malformed ULEB128")
    else
      case Leb128.decodeUnsigned (v, off) of
        SOME x => x
      | NONE => E.failAt (E.InvalidDwarf, "DWARF-ULEB", SOME off, "malformed ULEB128")

  fun rdSleb (v, off) =
    if not (hasLebEnd (v, off, 10)) then E.failAt (E.InvalidDwarf, "DWARF-SLEB", SOME off, "malformed SLEB128")
    else
      case Leb128.decodeSigned (v, off) of
        SOME x => x
      | NONE => E.failAt (E.InvalidDwarf, "DWARF-SLEB", SOME off, "malformed SLEB128")

  fun rdAddr (ord, addrSz, v, off) =
    if addrSz = 8 then Binary.getU64 ord (v, off)
    else Word32.toLargeInt (Binary.getU32 ord (v, off))

  (* ---- .debug_line Decoder (DWARF v2-v5) ---- *)

  fun decodeLineProgram {order = ord, addressSize = defaultAddrSz} (v : Word8Vector.vector) : line_program list =
    let
      val n = Word8Vector.length v
      fun lpUnits (off, acc) =
        if off + 4 > n then List.rev acc
        else
          let
            val uLenW = Binary.getU32 ord (v, off)
            val uLen = Option.getOpt (Binary.u32ToInt uLenW, 0)
            val unitEnd = Int.min (n, off + 4 + uLen)
          in
            if uLen < 10 orelse off + 4 + 10 > n then List.rev acc
            else
              let
                val ver = Binary.getU16 ord (v, off + 4)
                val (addrSz, hdrLenOff) =
                  if ver >= 5 then (Binary.getU8 (v, off + 6), off + 8)
                  else (defaultAddrSz, off + 6)
                val hdrLen = Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, hdrLenOff)), 0)
                val progStart = Int.min (unitEnd, hdrLenOff + 4 + hdrLen)
                val p0 = hdrLenOff + 4
                val minInst = Int.max (1, Binary.getU8 (v, p0))
                val (defStmt, lineBase, lineRange, opBase, opLensOff) =
                  if ver >= 4 then
                    (Binary.getU8 (v, p0 + 2) <> 0, Binary.getI8 (v, p0 + 3), Int.max (1, Binary.getU8 (v, p0 + 4)), Binary.getU8 (v, p0 + 5), p0 + 6)
                  else
                    (Binary.getU8 (v, p0 + 1) <> 0, Binary.getI8 (v, p0 + 2), Int.max (1, Binary.getU8 (v, p0 + 3)), Binary.getU8 (v, p0 + 4), p0 + 5)
                val opLens = Vector.tabulate (Int.max (0, opBase - 1), fn i => if opLensOff + i < progStart then Binary.getU8 (v, opLensOff + i) else 0)
                val tblStart = opLensOff + Int.max (0, opBase - 1)

                val (dirs, files) =
                  if ver >= 5 then
                    let
                      fun readV5Table pos =
                        if pos >= progStart then ([], pos)
                        else
                          let
                            val fCnt = Binary.getU8 (v, pos)
                            fun rdFmts (i, p, fAcc) =
                              if i >= fCnt orelse p >= progStart then (List.rev fAcc, p)
                              else
                                let val (ct, p1) = rdUleb (v, p) val (fm, p2) = rdUleb (v, p1)
                                in rdFmts (i + 1, p2, (IntInf.toInt ct, IntInf.toInt fm) :: fAcc) end
                            val (fmts, pAfterF) = rdFmts (0, pos + 1, [])
                            val (eCntInf, pEntries) = rdUleb (v, pAfterF)
                            val eCnt = Int.min (4096, IntInf.toInt eCntInf)
                            fun skipOrStr (fm, p) =
                              case fm of
                                8 => let val (s, p') = readCStr (v, p) in (SOME s, p') end
                              | 11 => (NONE, p + 1) | 5 => (NONE, p + 2) | 6 => (NONE, p + 4) | 7 => (NONE, p + 8)
                              | 15 => let val (_, p') = rdUleb (v, p) in (NONE, p') end
                              | 14 => (NONE, p + 4) | 31 => (NONE, p + 4) | 30 => (NONE, p + 16)
                              | _ => (NONE, p + 4)
                            fun rdEntries (i, p, eAcc) =
                              if i >= eCnt orelse p >= progStart then (List.rev eAcc, p)
                              else
                                let
                                  fun rdCols ([], q, nm) = (nm, q)
                                    | rdCols ((ct, fm) :: rest, q, nm) =
                                        let val (sOpt, q') = skipOrStr (fm, q)
                                            val nm' = if ct = 1 then Option.getOpt (sOpt, nm) else nm
                                        in rdCols (rest, q', nm') end
                                  val (nm, p') = rdCols (fmts, p, "")
                                in rdEntries (i + 1, p', nm :: eAcc) end
                          in rdEntries (0, pEntries, []) end
                      val (ds, pAfterD) = readV5Table tblStart
                      val (fs, _) = readV5Table pAfterD
                    in (ds, fs) end
                  else
                    let
                      fun rdDirs (p, dAcc) =
                        if p >= progStart orelse Word8Vector.sub (v, p) = 0w0 then (List.rev dAcc, Int.min (progStart, p + 1))
                        else let val (s, p') = readCStr (v, p) in rdDirs (p', s :: dAcc) end
                      val (ds, fStart) = rdDirs (tblStart, [])
                      fun rdFiles (p, fAcc) =
                        if p >= progStart orelse Word8Vector.sub (v, p) = 0w0 then List.rev fAcc
                        else
                          let
                            val (s, p1) = readCStr (v, p)
                            val (dirIdx, p2) = rdUleb (v, p1)
                            val (_, p3) = rdUleb (v, p2)
                            val (_, p4) = rdUleb (v, p3)
                            val di = IntInf.toInt dirIdx
                            val full = if di > 0 andalso di <= length ds then List.nth (ds, di - 1) ^ "/" ^ s else s
                          in rdFiles (p4, full :: fAcc) end
                    in (ds, rdFiles (fStart, [])) end

                val fileVec = Vector.fromList files
                fun fileAt idx =
                  let val i0 = if ver >= 5 then idx else idx - 1
                  in if i0 >= 0 andalso i0 < Vector.length fileVec then Vector.sub (fileVec, i0) else "" end

                val rowsRev = ref ([] : line_row list)
                fun run (p, addr, fileIdx, line, col, isStmt) =
                  if p >= unitEnd then ()
                  else
                    let val opB = Binary.getU8 (v, p)
                    in
                      if opB = 0 then (* Extended opcode *)
                        let
                          val (lenInf, p1) = rdUleb (v, p + 1)
                          val extLen = IntInf.toInt lenInf
                          val nextP = Int.min (unitEnd, p1 + extLen)
                        in
                          if p1 >= unitEnd then ()
                          else
                            case Binary.getU8 (v, p1) of
                              1 => (* DW_LNE_end_sequence *)
                                (rowsRev := {address = addr, file = fileAt fileIdx, line = line, column = col, isStmt = isStmt, endSequence = true} :: !rowsRev;
                                 run (nextP, IntInf.fromInt 0, 1, 1, 0, defStmt))
                            | 2 => (* DW_LNE_set_address *)
                                let val a = rdAddr (ord, addrSz, v, p1 + 1)
                                in run (nextP, a, fileIdx, line, col, isStmt) end
                            | _ => run (nextP, addr, fileIdx, line, col, isStmt)
                        end
                      else if opB >= opBase then (* Special opcode *)
                        let
                          val adj = opB - opBase
                          val addr' = IntInf.+ (addr, IntInf.fromInt ((adj div lineRange) * minInst))
                          val line' = line + lineBase + (adj mod lineRange)
                          val () = rowsRev := {address = addr', file = fileAt fileIdx, line = line', column = col, isStmt = isStmt, endSequence = false} :: !rowsRev
                        in run (p + 1, addr', fileIdx, line', col, isStmt) end
                      else (* Standard opcode *)
                        case opB of
                          1 => (rowsRev := {address = addr, file = fileAt fileIdx, line = line, column = col, isStmt = isStmt, endSequence = false} :: !rowsRev; run (p + 1, addr, fileIdx, line, col, isStmt))
                        | 2 => let val (d, p1) = rdUleb (v, p + 1) in run (p1, IntInf.+ (addr, IntInf.* (d, IntInf.fromInt minInst)), fileIdx, line, col, isStmt) end
                        | 3 => let val (d, p1) = rdSleb (v, p + 1) in run (p1, addr, fileIdx, line + IntInf.toInt d, col, isStmt) end
                        | 4 => let val (f, p1) = rdUleb (v, p + 1) in run (p1, addr, IntInf.toInt f, line, col, isStmt) end
                        | 5 => let val (c, p1) = rdUleb (v, p + 1) in run (p1, addr, fileIdx, line, IntInf.toInt c, isStmt) end
                        | 6 => run (p + 1, addr, fileIdx, line, col, not isStmt)
                        | 7 => run (p + 1, addr, fileIdx, line, col, isStmt)
                        | 8 =>
                            let val inc = ((255 - opBase) div lineRange) * minInst
                            in run (p + 1, IntInf.+ (addr, IntInf.fromInt inc), fileIdx, line, col, isStmt) end
                        | 9 =>
                            let val inc = Binary.getU16 ord (v, p + 1)
                            in run (p + 3, IntInf.+ (addr, IntInf.fromInt inc), fileIdx, line, col, isStmt) end
                        | _ =>
                            let
                              val nArgs = if opB - 1 < Vector.length opLens then Vector.sub (opLens, opB - 1) else 0
                              fun skipA (0, q) = q | skipA (k, q) = let val (_, q') = rdUleb (v, q) in skipA (k - 1, q') end
                            in run (skipA (nArgs, p + 1), addr, fileIdx, line, col, isStmt) end
                    end
                val () = run (progStart, IntInf.fromInt 0, 1, 1, 0, defStmt)
              in lpUnits (unitEnd, {version = ver, directories = dirs, files = files, rows = List.rev (!rowsRev)} :: acc) end
          end
    in lpUnits (0, []) end

  fun lookupAddress (progs : line_program list, pc : IntInf.int) : line_row option =
    let
      val allRows = List.concat (List.map #rows progs)
      fun lp ([], best) = best
        | lp (r :: rs, best) =
            if #endSequence r then lp (rs, best)
            else if IntInf.<= (#address r, pc) then
              case best of
                NONE => lp (rs, SOME r)
              | SOME b => if IntInf.>= (#address r, #address b) then lp (rs, SOME r) else lp (rs, best)
            else lp (rs, best)
    in lp (allRows, NONE) end

  (* ---- DWARF v4 .debug_line Encoder ---- *)

  (* LEB128 of an int, which a line table is mostly made of (Leb128 takes an IntInf.int) *)
  fun uleb (b, n) =
    if n < 128 then ByteBuf.pushIntByte (b, n) else (ByteBuf.pushIntByte (b, n mod 128 + 128); uleb (b, n div 128))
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
      val prog = ByteBuf.new 128
      val zero = IntInf.fromInt 0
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
      val prog = ByteBuf.new 4096
      val from = case rows of {at, ...} :: _ => at | [] => 0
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
              case begins of b :: _ => if b = a then (ByteBuf.pushByte (prog, 0w10); pushRow (prog, 0, 0)) else () | [] => ();
              go (rest, begins, a, file, line, column)
            end
      val last = go (rows, begins, from, 1, 1, 0)
      val () = if size < last then E.fail (E.InvalidDwarf, "DWARF-ROWS", "a line table's row past the code") else ()
      val () = if size > last then (ByteBuf.pushByte (prog, 0w2); uleb (prog, size - last)) else ()
      val () = pushEndSequence prog
      val (bytes, start) = lineUnitV4 (ord, directories, files, prog)
    in {bytes = bytes, places = [(start + addressAt, InCode from)]} end

  (* ---- .debug_info & .debug_abbrev Decoder & v4 Encoder ---- *)

  fun parseAbbrevTable (v : Word8Vector.vector, start : int) : (int * int * bool * (int * int) list) list =
    let
      val n = Word8Vector.length v
      fun lp (p, acc) =
        if p >= n then List.rev acc
        else
          let val (codeInf, p1) = rdUleb (v, p) val code = IntInf.toInt codeInf
          in
            if code = 0 then List.rev acc
            else
              let
                val (tagInf, p2) = rdUleb (v, p1)
                val hasCh = Binary.getU8 (v, p2) <> 0
                fun rdAttrs (q, aAcc) =
                  if q >= n then (List.rev aAcc, q)
                  else
                    let val (at, q1) = rdUleb (v, q) val (fm, q2) = rdUleb (v, q1)
                    in if at = IntInf.fromInt 0 andalso fm = IntInf.fromInt 0 then (List.rev aAcc, q2)
                       else rdAttrs (q2, (IntInf.toInt at, IntInf.toInt fm) :: aAcc) end
                val (attrs, pNext) = rdAttrs (p2 + 1, [])
              in lp (pNext, (code, IntInf.toInt tagInf, hasCh, attrs) :: acc) end
          end
    in lp (start, []) end

  fun decodeCompileUnits {order = ord, debugInfo, debugAbbrev, debugStr} : compile_unit list =
    let
      val n = Word8Vector.length debugInfo
      fun readForm (fm, addrSz, p) : (string option * IntInf.int option * int) =
        case fm of
          1  => (NONE, SOME (rdAddr (ord, addrSz, debugInfo, p)), p + addrSz)
        | 5  => (NONE, SOME (IntInf.fromInt (Binary.getU16 ord (debugInfo, p))), p + 2)
        | 6  => (NONE, SOME (Word32.toLargeInt (Binary.getU32 ord (debugInfo, p))), p + 4)
        | 7  => (NONE, SOME (Binary.getU64 ord (debugInfo, p)), p + 8)
        | 8  => let val (s, p') = readCStr (debugInfo, p) in (SOME s, NONE, p') end
        | 11 => (NONE, SOME (IntInf.fromInt (Binary.getU8 (debugInfo, p))), p + 1)
        | 12 => (NONE, SOME (IntInf.fromInt (Binary.getU8 (debugInfo, p))), p + 1)
        | 13 => let val (s, p') = rdSleb (debugInfo, p) in (NONE, SOME s, p') end
        | 14 => let val so = Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (debugInfo, p)), 0)
                in (SOME (#1 (readCStr (debugStr, so))), NONE, p + 4) end
        | 15 => let val (u, p') = rdUleb (debugInfo, p) in (NONE, SOME u, p') end
        | 17 => (NONE, NONE, p + 1) | 18 => (NONE, NONE, p + 2) | 19 => (NONE, NONE, p + 4) | 20 => (NONE, NONE, p + 8)
        | 23 => (NONE, SOME (Word32.toLargeInt (Binary.getU32 ord (debugInfo, p))), p + 4)
        | 24 => let val (l, p1) = rdUleb (debugInfo, p) in (NONE, NONE, p1 + IntInf.toInt l) end
        | 25 => (NONE, SOME (IntInf.fromInt 1), p) (* DW_FORM_flag_present *)
        | 31 => (NONE, NONE, p + 4) | 37 => let val (_, p') = rdUleb (debugInfo, p) in (NONE, NONE, p') end
        | 3 => let val l = Binary.getU16 ord (debugInfo, p) in (NONE, NONE, p + 2 + l) end
        | 4 => let val l = Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (debugInfo, p)), 0) in (NONE, NONE, p + 4 + l) end
        | 9 => let val (l, p1) = rdUleb (debugInfo, p) in (NONE, NONE, p1 + IntInf.toInt l) end
        | 10 => let val l = Binary.getU8 (debugInfo, p) in (NONE, NONE, p + 1 + l) end
        | _ => (NONE, NONE, n) (* bail cleanly on exotic form *)

      fun lpUnits (off, acc) =
        if off + 11 > n then List.rev acc
        else
          let
            val uLen = Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (debugInfo, off)), 0)
            val uEnd = Int.min (n, off + 4 + uLen)
            val ver = Binary.getU16 ord (debugInfo, off + 4)
            val (abbrOff, addrSz, dieStart) =
              if ver >= 5 then
                (Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (debugInfo, off + 8)), 0),
                 Binary.getU8 (debugInfo, off + 7), off + 12)
              else
                (Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (debugInfo, off + 6)), 0),
                 Binary.getU8 (debugInfo, off + 10), off + 11)
            val abbrs = parseAbbrevTable (debugAbbrev, abbrOff)
            val prodRef = ref "" val nameRef = ref "" val dirRef = ref ""
            val loRef = ref (IntInf.fromInt 0) val hiRef = ref (IntInf.fromInt 0)
            val stmtRef = ref (NONE : IntInf.int option)
            val subsRev = ref ([] : subprogram_die list)

            fun walkDies p =
              if p >= uEnd then ()
              else
                let val (codeInf, p1) = rdUleb (debugInfo, p) val code = IntInf.toInt codeInf
                in
                  if code = 0 then walkDies p1
                  else
                    case List.find (fn (c, _, _, _) => c = code) abbrs of
                      NONE => ()
                    | SOME (_, tag, _, attrs) =>
                        let
                          val sNm = ref "" val sLo = ref (IntInf.fromInt 0) val sHi = ref (IntInf.fromInt 0) val sHiIsOff = ref false
                          fun evalAttrs ([], q) = q
                            | evalAttrs ((at, fm) :: rest, q) =
                                if q >= uEnd then uEnd
                                else
                                  let val (sOpt, iOpt, q') = readForm (fm, addrSz, q)
                                      val () =
                                        if tag = 0x11 then (* DW_TAG_compile_unit *)
                                          (case (at, sOpt, iOpt) of
                                             (0x25, SOME s, _) => prodRef := s
                                           | (0x03, SOME s, _) => nameRef := s
                                           | (0x1B, SOME s, _) => dirRef := s
                                           | (0x11, _, SOME x) => loRef := x
                                           | (0x12, _, SOME x) => hiRef := (if fm = 1 then x else IntInf.+ (!loRef, x))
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
                            if tag = 0x2E andalso !sNm <> "" then
                              let val hi = if !sHiIsOff then IntInf.+ (!sLo, !sHi) else !sHi
                              in subsRev := {name = !sNm, lowPc = !sLo, highPc = hi} :: !subsRev end
                            else ()
                        in walkDies pNext end
                end
            val () = walkDies dieStart
            val cu : compile_unit = {
              version = ver, producer = !prodRef, name = !nameRef, compDir = !dirRef,
              lowPc = !loRef, highPc = !hiRef, stmtListOffset = !stmtRef,
              subprograms = List.rev (!subsRev)
            }
          in lpUnits (uEnd, cu :: acc) end
    in lpUnits (0, []) end

  (* a compilation unit of version 4 with its functions, each address by
     push, whose own word it is, and the line program's offset by lines *)
  fun unitV4 {ord, addressSize, producer, name, compDir, low, size, lines, subs, push} :
        {debugInfo : ByteBuf.t, debugAbbrev : Word8Vector.vector} =
    let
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

  fun decodeCfiOps (v : Word8Vector.vector, start : int, stop : int, codeAl : int, dataAl : int) : cfi_op list =
    let
      (* an expression: its length and its bytes *)
      fun block p = let val (n, p1) = rdUleb (v, p) val n = IntInf.toInt n in (subVec (v, p1, n), p1 + n) end
      fun lp (p, acc) =
        if p >= stop then List.rev acc
        else
          let val opB = Binary.getU8 (v, p)
              val hi = opB div 64 val lo = opB mod 64
          in
            if hi = 1 then lp (p + 1, CfaAdvanceLoc (lo * codeAl) :: acc)
            else if hi = 2 then
              let val (f, p1) = rdUleb (v, p + 1)
              in lp (p1, CfaOffset (lo, IntInf.toInt f * dataAl) :: acc) end
            else if hi = 3 then lp (p + 1, CfaRestore lo :: acc)
            else
              case opB of
                0x00 => lp (p + 1, CfaNop :: acc)
              | 0x02 => lp (p + 2, CfaAdvanceLoc (Binary.getU8 (v, p + 1) * codeAl) :: acc)
              | 0x03 => lp (p + 3, CfaAdvanceLoc (Binary.getU16LE (v, p + 1) * codeAl) :: acc)
              | 0x04 => lp (p + 5, CfaAdvanceLoc (Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, p + 1)), 0) * codeAl) :: acc)
              | 0x07 => let val (r, p1) = rdUleb (v, p + 1) in lp (p1, CfaUndefined (IntInf.toInt r) :: acc) end
              | 0x08 => let val (r, p1) = rdUleb (v, p + 1) in lp (p1, CfaSameValue (IntInf.toInt r) :: acc) end
              | 0x0C =>
                  let val (r, p1) = rdUleb (v, p + 1) val (o1, p2) = rdUleb (v, p1)
                  in lp (p2, CfaDefCfa (IntInf.toInt r, IntInf.toInt o1) :: acc) end
              | 0x0D => let val (r, p1) = rdUleb (v, p + 1) in lp (p1, CfaDefCfaRegister (IntInf.toInt r) :: acc) end
              | 0x0E => let val (o1, p1) = rdUleb (v, p + 1) in lp (p1, CfaDefCfaOffset (IntInf.toInt o1) :: acc) end
              | 0x0F => let val (e, p1) = block (p + 1) in lp (p1, CfaDefCfaExpression e :: acc) end
              | 0x10 => let val (r, p1) = rdUleb (v, p + 1) val (e, p2) = block p1 in lp (p2, CfaExpression (IntInf.toInt r, e) :: acc) end
              | 0x16 => let val (r, p1) = rdUleb (v, p + 1) val (e, p2) = block p1 in lp (p2, CfaValExpression (IntInf.toInt r, e) :: acc) end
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

      fun readEncodedPtr (enc, p) : IntInf.int * int =
        let
          val fmt = enc mod 16
          val rel = enc div 16
          val (rawVal, pNext) =
            case fmt of
              0x0 => (rdAddr (ord, addressSize, v, p), p + addressSize)
            | 0x3 => (Word32.toLargeInt (Binary.getU32 ord (v, p)), p + 4)
            | 0xB => (Int32.toLarge (Binary.getI32 ord (v, p)), p + 4)
            | 0xC => (case ord of Binary.LittleEndian => Binary.getI64LE (v, p) | Binary.BigEndian => Binary.getI64BE (v, p), p + 8)
            | _ => (Int32.toLarge (Binary.getI32 ord (v, p)), p + 4)
          val resolved =
            if rel = 1 then IntInf.+ (IntInf.+ (sectionVaddr, IntInf.fromInt p), rawVal)
            else rawVal
        in (resolved, pNext) end

      fun lp off =
        if off + 4 > n then ()
        else
          let val len = Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, off)), 0)
          in
            if len = 0 orelse off + 4 + len > n then ()
            else
              let
                val recEnd = off + 4 + len
                val id = Binary.getU32 ord (v, off + 4)
                val () =
                  if id = (if debugFrame then 0wxFFFFFFFF else 0w0) then (* CIE *)
                    let
                      val ver = Binary.getU8 (v, off + 8)
                      val (aug, p1) = readCStr (v, off + 9)
                      val p1 = if debugFrame andalso ver >= 4 then p1 + 2 else p1
                      val (ca, p2) = rdUleb (v, p1)
                      val (da, p3) = rdSleb (v, p2)
                      val (ra, p4) = if ver >= 3 then rdUleb (v, p3) else (IntInf.fromInt (Binary.getU8 (v, p3)), p3 + 1)
                      val (fdeEnc, opsStart) =
                        if String.isPrefix "z" aug then
                          let
                            val (al, p5) = rdUleb (v, p4)
                            val augEnd = Int.min (recEnd, p5 + IntInf.toInt al)
                            val enc = if String.isSubstring "R" aug andalso p5 < augEnd then Binary.getU8 (v, augEnd - 1) else 0
                          in (enc, augEnd) end
                        else (0, p4)
                      val ops = decodeCfiOps (v, opsStart, recEnd, IntInf.toInt ca, IntInf.toInt da)
                    in
                      ciesRev := {offset = off, version = ver, augmentation = aug, codeAlign = IntInf.toInt ca, dataAlign = IntInf.toInt da, retAddrReg = IntInf.toInt ra, fdeEncoding = fdeEnc, initialOps = ops} :: !ciesRev
                    end
                  else (* FDE *)
                    let
                      val given = Option.getOpt (Binary.u32ToInt id, 0)
                      val cieOff = if debugFrame then given else (off + 4) - given
                      val cieOpt = List.find (fn c => #offset c = cieOff) (!ciesRev)
                      val (enc, ca, da, hasZ) =
                        case cieOpt of
                          SOME c => (#fdeEncoding c, #codeAlign c, #dataAlign c, String.isPrefix "z" (#augmentation c))
                        | NONE => (0x1B, 1, ~8, true)
                      val (pcB, p1) = readEncodedPtr (enc, off + 8)
                      val (pcR, p2) = readEncodedPtr (enc mod 16, p1)
                      val opsStart =
                        if hasZ andalso p2 < recEnd then
                          let val (al, p3) = rdUleb (v, p2) in Int.min (recEnd, p3 + IntInf.toInt al) end
                        else p2
                      val ops = decodeCfiOps (v, opsStart, recEnd, ca, da)
                    in fdesRev := {offset = off, cieOffset = cieOff, pcBegin = pcB, pcRange = pcR, ops = ops} :: !fdesRev end
              in lp recEnd end
          end
      val () = lp 0
    in {cies = List.rev (!ciesRev), fdes = List.rev (!fdesRev)} end
  fun decodeEhFrame section = decodeFrames (false, section)
  fun decodeDebugFrame {order, addressSize} = decodeFrames (true, {order = order, addressSize = addressSize, sectionVaddr = 0})

  fun evaluateUnwind (cie : cie, fde : fde, targetPc : IntInf.int) : unwind_row =
    let
      fun applyOp (op1, pc, reg, off, saved) =
        case op1 of
          CfaAdvanceLoc d => (IntInf.+ (pc, IntInf.fromInt d), reg, off, saved)
        | CfaDefCfa (r, o1) => (pc, r, o1, saved)
        | CfaDefCfaRegister r => (pc, r, off, saved)
        | CfaDefCfaOffset o1 => (pc, reg, o1, saved)
        | CfaOffset (r, o1) => (pc, reg, off, (r, o1) :: List.filter (fn (k, _) => k <> r) saved)
        | CfaSameValue r => (pc, reg, off, List.filter (fn (k, _) => k <> r) saved)
        | CfaRestore r => (pc, reg, off, List.filter (fn (k, _) => k <> r) saved)
        | CfaUndefined r => (pc, reg, off, List.filter (fn (k, _) => k <> r) saved)
        | CfaExpression (r, _) => (pc, reg, off, List.filter (fn (k, _) => k <> r) saved)
        | CfaValExpression (r, _) => (pc, reg, off, List.filter (fn (k, _) => k <> r) saved)
        | CfaDefCfaExpression _ => (pc, ~1, 0, saved)
        | CfaNop => (pc, reg, off, saved)
      val (pc0, reg0, off0, sav0) =
        List.foldl (fn (op1, (p, r, o1, s)) => applyOp (op1, p, r, o1, s)) (#pcBegin fde, 7, 8, []) (#initialOps cie)
      fun runFde ([], p, r, o1, s) = {pc = p, cfaReg = r, cfaOffset = o1, savedRegs = s}
        | runFde (op1 :: rest, p, r, o1, s) =
            let val (p', r', o1', s') = applyOp (op1, p, r, o1, s)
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
            (if r < 32 then code (0x70 + r) else (code 0x92; uleb (b, r)); sleb (b, k))
        | one (OpPlusConst k) =
            if k < 0 then E.fail (E.InvalidDwarf, "DWARF-EXPRESSION", "DW_OP_plus_uconst of a negative number")
            else if k = 0 then () else (code 0x23; uleb (b, k))
        | one OpDeref = code 0x06
        | one (OpDerefSize k) = (code 0x94; code k)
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
    | CfaDefCfa (r, o1) => (ByteBuf.pushByte (b, 0wx0C); Leb128.pushUnsigned (b, IntInf.fromInt r); Leb128.pushUnsigned (b, IntInf.fromInt o1))
    | CfaDefCfaRegister r => (ByteBuf.pushByte (b, 0wx0D); Leb128.pushUnsigned (b, IntInf.fromInt r))
    | CfaDefCfaOffset o1 => (ByteBuf.pushByte (b, 0wx0E); Leb128.pushUnsigned (b, IntInf.fromInt o1))
    | CfaOffset (r, o1) =>
        let val fact = Int.abs (o1 div dataAl)
        in ByteBuf.pushIntByte (b, 0x80 + (r mod 64)); Leb128.pushUnsigned (b, IntInf.fromInt fact) end
    | CfaSameValue r => (ByteBuf.pushByte (b, 0wx08); Leb128.pushUnsigned (b, IntInf.fromInt r))
    | CfaRestore r => ByteBuf.pushIntByte (b, 0xC0 + (r mod 64))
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
        Word32.fromLargeInt (IntInf.mod (IntInf.- (pcBegin, IntInf.+ (sectionVaddr, IntInf.fromInt at)), IntInf.pow (IntInf.fromInt 2, 32)))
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
