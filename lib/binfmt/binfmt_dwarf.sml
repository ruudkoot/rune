(* DWARF v2-v5 .debug_line, .debug_info/.debug_abbrev, and .eh_frame CFI
   decoder, evaluator, and encoder (docs/plans/lib/binfmt.md, M7).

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
    | CfaRestore of int | CfaNop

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

  fun encodeLineProgramV4 {order = ord, addressSize, directories, files, rows, endAddress} : Word8Vector.vector =
    let
      val hdr = ByteBuf.new 128
      val () = (
        ByteBuf.pushIntByte (hdr, 1);   (* minimum_instruction_length *)
        ByteBuf.pushIntByte (hdr, 1);   (* maximum_operations_per_instruction *)
        ByteBuf.pushIntByte (hdr, 1);   (* default_is_stmt *)
        ByteBuf.pushIntByte (hdr, 251); (* line_base = -5 *)
        ByteBuf.pushIntByte (hdr, 14);  (* line_range = 14 *)
        ByteBuf.pushIntByte (hdr, 13);  (* opcode_base = 13 *)
        List.app (fn l => ByteBuf.pushIntByte (hdr, l)) [0, 1, 1, 1, 1, 0, 0, 0, 1, 0, 0, 1];
        List.app (fn d => (ByteBuf.pushString (hdr, d); ByteBuf.pushByte (hdr, 0w0))) directories;
        ByteBuf.pushByte (hdr, 0w0);
        List.app (fn (fnm, di) => (
          ByteBuf.pushString (hdr, fnm); ByteBuf.pushByte (hdr, 0w0);
          Leb128.pushUnsigned (hdr, IntInf.fromInt di);
          Leb128.pushUnsigned (hdr, IntInf.fromInt 0);
          Leb128.pushUnsigned (hdr, IntInf.fromInt 0)
        )) files;
        ByteBuf.pushByte (hdr, 0w0)
      )
      val hdrVec = ByteBuf.toVector hdr
      val prog = ByteBuf.new 128
      val curAddr = ref (IntInf.fromInt 0)
      val curFile = ref 1
      val curLine = ref 1
      val curCol = ref 0
      val curStmt = ref true
      val setInitial = ref false

      fun pushSetAddr a =
        (ByteBuf.pushByte (prog, 0w0);
         Leb128.pushUnsigned (prog, IntInf.fromInt (1 + addressSize));
         ByteBuf.pushByte (prog, 0w2);
         if addressSize = 8 then ByteBuf.pushU64 ord (prog, a) else ByteBuf.pushU32 ord (prog, Word32.fromLargeInt a))

      val () = List.app (fn {address, fileIndex, line, column, isStmt} => (
        if not (!setInitial) then (pushSetAddr address; curAddr := address; setInitial := true)
        else if IntInf.> (address, !curAddr) then (ByteBuf.pushByte (prog, 0w2); Leb128.pushUnsigned (prog, IntInf.- (address, !curAddr)); curAddr := address)
        else if address <> !curAddr then (pushSetAddr address; curAddr := address)
        else ();
        if fileIndex <> !curFile then (ByteBuf.pushByte (prog, 0w4); Leb128.pushUnsigned (prog, IntInf.fromInt fileIndex); curFile := fileIndex) else ();
        if line <> !curLine then (ByteBuf.pushByte (prog, 0w3); Leb128.pushSigned (prog, IntInf.fromInt (line - !curLine)); curLine := line) else ();
        if column <> !curCol then (ByteBuf.pushByte (prog, 0w5); Leb128.pushUnsigned (prog, IntInf.fromInt column); curCol := column) else ();
        if isStmt <> !curStmt then (ByteBuf.pushByte (prog, 0w6); curStmt := isStmt) else ();
        ByteBuf.pushByte (prog, 0w1) (* DW_LNS_copy *)
      )) rows
      val () = (
        if IntInf.> (endAddress, !curAddr) then (ByteBuf.pushByte (prog, 0w2); Leb128.pushUnsigned (prog, IntInf.- (endAddress, !curAddr))) else ();
        ByteBuf.pushByte (prog, 0w0); ByteBuf.pushByte (prog, 0w1); ByteBuf.pushByte (prog, 0w1) (* DW_LNE_end_sequence *)
      )
      val progVec = ByteBuf.toVector prog
      val unitLen = 2 + 4 + Word8Vector.length hdrVec + Word8Vector.length progVec
      val out = ByteBuf.new (4 + unitLen)
      val () = (
        ByteBuf.pushU32 ord (out, Word32.fromInt unitLen);
        ByteBuf.pushU16 ord (out, 4);
        ByteBuf.pushU32 ord (out, Word32.fromInt (Word8Vector.length hdrVec));
        ByteBuf.pushBytes (out, hdrVec);
        ByteBuf.pushBytes (out, progVec)
      )
    in ByteBuf.toVector out end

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

  fun encodeCompileUnitV4 {order = ord, addressSize, cu : compile_unit} : {debugInfo : Word8Vector.vector, debugAbbrev : Word8Vector.vector} =
    let
      val ab = ByteBuf.new 64
      fun u b n = Leb128.pushUnsigned (b, IntInf.fromInt n)
      val hasSubs = not (null (#subprograms cu))
      val () = (
        (* Abbrev 1: DW_TAG_compile_unit *)
        u ab 1; u ab 0x11; ByteBuf.pushIntByte (ab, if hasSubs then 1 else 0);
        u ab 0x25; u ab 0x08; (* producer string *)
        u ab 0x03; u ab 0x08; (* name string *)
        u ab 0x1B; u ab 0x08; (* comp_dir string *)
        u ab 0x11; u ab 0x01; (* low_pc addr *)
        u ab 0x12; u ab 0x06; (* high_pc data4 offset *)
        (case #stmtListOffset cu of SOME _ => (u ab 0x10; u ab 0x17) | NONE => ());
        u ab 0; u ab 0;
        (* Abbrev 2: DW_TAG_subprogram *)
        if hasSubs then (
          u ab 2; u ab 0x2E; ByteBuf.pushByte (ab, 0w0);
          u ab 0x03; u ab 0x08; (* name *)
          u ab 0x11; u ab 0x01; (* low_pc *)
          u ab 0x12; u ab 0x06; (* high_pc data4 *)
          u ab 0; u ab 0
        ) else ();
        u ab 0
      )
      val body = ByteBuf.new 128
      fun pushAddr a = if addressSize = 8 then ByteBuf.pushU64 ord (body, a) else ByteBuf.pushU32 ord (body, Word32.fromLargeInt a)
      fun pushStr s = (ByteBuf.pushString (body, s); ByteBuf.pushByte (body, 0w0))
      val () = (
        ByteBuf.pushU16 ord (body, 4);
        ByteBuf.pushU32 ord (body, 0w0); (* abbrev_offset *)
        ByteBuf.pushIntByte (body, addressSize);
        u body 1;
        pushStr (#producer cu);
        pushStr (#name cu);
        pushStr (#compDir cu);
        pushAddr (#lowPc cu);
        ByteBuf.pushU32 ord (body, Word32.fromLargeInt (IntInf.- (#highPc cu, #lowPc cu)));
        (case #stmtListOffset cu of SOME sl => ByteBuf.pushU32 ord (body, Word32.fromLargeInt sl) | NONE => ());
        List.app (fn sp => (
          u body 2;
          pushStr (#name sp);
          pushAddr (#lowPc sp);
          ByteBuf.pushU32 ord (body, Word32.fromLargeInt (IntInf.- (#highPc sp, #lowPc sp)))
        )) (#subprograms cu);
        if hasSubs then ByteBuf.pushByte (body, 0w0) else ()
      )
      val bVec = ByteBuf.toVector body
      val info = ByteBuf.new (4 + Word8Vector.length bVec)
      val () = (ByteBuf.pushU32 ord (info, Word32.fromInt (Word8Vector.length bVec)); ByteBuf.pushBytes (info, bVec))
    in {debugInfo = ByteBuf.toVector info, debugAbbrev = ByteBuf.toVector ab} end

  (* ---- .eh_frame CFI Decoder, Evaluator & x86-64 Encoder ---- *)

  fun decodeCfiOps (v : Word8Vector.vector, start : int, stop : int, codeAl : int, dataAl : int) : cfi_op list =
    let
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
              | 0x08 => let val (r, p1) = rdUleb (v, p + 1) in lp (p1, CfaSameValue (IntInf.toInt r) :: acc) end
              | 0x0C =>
                  let val (r, p1) = rdUleb (v, p + 1) val (o1, p2) = rdUleb (v, p1)
                  in lp (p2, CfaDefCfa (IntInf.toInt r, IntInf.toInt o1) :: acc) end
              | 0x0D => let val (r, p1) = rdUleb (v, p + 1) in lp (p1, CfaDefCfaRegister (IntInf.toInt r) :: acc) end
              | 0x0E => let val (o1, p1) = rdUleb (v, p + 1) in lp (p1, CfaDefCfaOffset (IntInf.toInt o1) :: acc) end
              | _ => List.rev acc
          end
    in lp (start, []) end

  fun decodeEhFrame {order = ord, addressSize, sectionVaddr} (v : Word8Vector.vector) : {cies : cie list, fdes : fde list} =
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
                val cieId = Option.getOpt (Binary.u32ToInt (Binary.getU32 ord (v, off + 4)), 0)
                val () =
                  if cieId = 0 then (* CIE *)
                    let
                      val ver = Binary.getU8 (v, off + 8)
                      val (aug, p1) = readCStr (v, off + 9)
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
                      val cieOff = (off + 4) - cieId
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
        | CfaNop => (pc, reg, off, saved)
      val (pc0, reg0, off0, sav0) =
        List.foldl (fn (op1, (p, r, o1, s)) => applyOp (op1, p, r, o1, s)) (#pcBegin fde, 7, 8, []) (#initialOps cie)
      fun runFde ([], p, r, o1, s) = {pc = p, cfaReg = r, cfaOffset = o1, savedRegs = s}
        | runFde (op1 :: rest, p, r, o1, s) =
            let val (p', r', o1', s') = applyOp (op1, p, r, o1, s)
            in if IntInf.> (p', targetPc) then {pc = p, cfaReg = r, cfaOffset = o1, savedRegs = s}
               else runFde (rest, p', r', o1', s') end
    in runFde (#ops fde, pc0, reg0, off0, sav0) end

  fun pushCfiOp (b : ByteBuf.t, dataAl : int, op1 : cfi_op) : unit =
    case op1 of
      CfaAdvanceLoc d =>
        if d >= 0 andalso d < 64 then ByteBuf.pushIntByte (b, 0x40 + d)
        else (ByteBuf.pushByte (b, 0wx02); ByteBuf.pushIntByte (b, d mod 256))
    | CfaDefCfa (r, o1) => (ByteBuf.pushByte (b, 0wx0C); Leb128.pushUnsigned (b, IntInf.fromInt r); Leb128.pushUnsigned (b, IntInf.fromInt o1))
    | CfaDefCfaRegister r => (ByteBuf.pushByte (b, 0wx0D); Leb128.pushUnsigned (b, IntInf.fromInt r))
    | CfaDefCfaOffset o1 => (ByteBuf.pushByte (b, 0wx0E); Leb128.pushUnsigned (b, IntInf.fromInt o1))
    | CfaOffset (r, o1) =>
        let val fact = Int.abs (o1 div dataAl)
        in ByteBuf.pushIntByte (b, 0x80 + (r mod 64)); Leb128.pushUnsigned (b, IntInf.fromInt fact) end
    | CfaSameValue r => (ByteBuf.pushByte (b, 0wx08); Leb128.pushUnsigned (b, IntInf.fromInt r))
    | CfaRestore r => ByteBuf.pushIntByte (b, 0xC0 + (r mod 64))
    | CfaNop => ByteBuf.pushByte (b, 0wx00)

  fun encodeEhFrameX64 {sectionVaddr, fdes} : Word8Vector.vector =
    let
      val out = ByteBuf.new 256
      (* CIE at offset 0: version 1, aug "zR", codeAl=1, dataAl=-8, retReg=16 (RIP), fdeEnc=0x1B (pcrel sdata4) *)
      val cieBody = ByteBuf.new 32
      val () = (
        ByteBuf.pushU32LE (cieBody, 0w0); (* CIE_id = 0 *)
        ByteBuf.pushByte (cieBody, 0w1);  (* version *)
        ByteBuf.pushString (cieBody, "zR\000");
        Leb128.pushUnsigned (cieBody, IntInf.fromInt 1);
        Leb128.pushSigned (cieBody, IntInf.fromInt ~8);
        Leb128.pushUnsigned (cieBody, IntInf.fromInt 16);
        Leb128.pushUnsigned (cieBody, IntInf.fromInt 1);
        ByteBuf.pushByte (cieBody, 0wx1B); (* DW_EH_PE_pcrel | DW_EH_PE_sdata4 *)
        pushCfiOp (cieBody, ~8, CfaDefCfa (7, 8));
        pushCfiOp (cieBody, ~8, CfaOffset (16, ~8));
        ByteBuf.padAlign (cieBody, 8)
      )
      val cieVec = ByteBuf.toVector cieBody
      val () = (ByteBuf.pushU32LE (out, Word32.fromInt (Word8Vector.length cieVec)); ByteBuf.pushBytes (out, cieVec))

      val () = List.app (fn {pcBegin, pcRange, ops} =>
        let
          val fdeStart = ByteBuf.length out
          val fdeBody = ByteBuf.new 32
          val ciePtr = fdeStart + 4
          val pcFieldAddr = IntInf.+ (sectionVaddr, IntInf.fromInt (fdeStart + 8))
          val relPc = IntInf.- (pcBegin, pcFieldAddr)
          val () = (
            ByteBuf.pushU32LE (fdeBody, Word32.fromInt ciePtr);
            ByteBuf.pushU32LE (fdeBody, Word32.fromLargeInt (IntInf.mod (relPc, IntInf.pow (IntInf.fromInt 2, 32))));
            ByteBuf.pushU32LE (fdeBody, Word32.fromLargeInt pcRange);
            ByteBuf.pushByte (fdeBody, 0w0); (* aug len 0 *)
            List.app (fn op1 => pushCfiOp (fdeBody, ~8, op1)) ops;
            ByteBuf.padAlign (fdeBody, 8)
          )
          val fVec = ByteBuf.toVector fdeBody
        in ByteBuf.pushU32LE (out, Word32.fromInt (Word8Vector.length fVec)); ByteBuf.pushBytes (out, fVec) end) fdes
      val () = ByteBuf.pushU32LE (out, 0w0) (* zero terminator *)
    in ByteBuf.toVector out end
end
