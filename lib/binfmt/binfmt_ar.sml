(* Unix GNU/SysV, BSD/macOS, and Windows COFF static archive (.a / .lib)
   reader and writer with automatic symbol-index generation
   (docs/plans/lib/binfmt.md, M6).

   Implements: BINFMT_AR *)
structure BinfmtAr :> BINFMT_AR =
struct
  structure E = BinfmtError

  datatype variant = GnuSysV | BsdMacOs | CoffLib

  type member = {
    name : string,
    mtime : IntInf.int,
    uid : int,
    gid : int,
    mode : int,
    data : Word8Vector.vector
  }

  type symbol_entry = {symbolName : string, memberIndex : int}

  type archive = {
    variant : variant,
    symbols : symbol_entry list,
    members : member list
  }

  val magic = "!<arch>\n"

  fun isArchive (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 8
    andalso Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME 8))) = magic

  fun subVec (v, s, len) =
    if len <= 0 orelse s < 0 orelse s >= Word8Vector.length v then Word8Vector.fromList []
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME (Int.min (len, Word8Vector.length v - s))))

  fun strField (v, off, len) = Ascii.trim (Byte.bytesToString (subVec (v, off, len)))
  fun decField (v, off, len) = Option.getOpt (Int.fromString (strField (v, off, len)), 0)
  fun decInfField (v, off, len) = Option.getOpt (IntInf.fromString (strField (v, off, len)), IntInf.fromInt 0)

  fun octField (v, off, len) =
    let
      val s = strField (v, off, len)
      fun lp (i, acc) =
        if i >= String.size s then acc
        else
          let val c = Char.ord (String.sub (s, i)) - 48
          in if c >= 0 andalso c <= 7 then lp (i + 1, acc * 8 + c) else acc end
    in lp (0, 0) end

  fun readCString (v, off) =
    let val n = Word8Vector.length v
        fun find i = if i >= n orelse Word8Vector.sub (v, i) = 0w0 then i else find (i + 1)
    in if off < 0 orelse off >= n then "" else Byte.bytesToString (subVec (v, off, find off - off)) end

  fun parseGnuSymtab (is64 : bool, data : Word8Vector.vector) : (string * IntInf.int) list =
    let
      val n = Word8Vector.length data
      val wSz = if is64 then 8 else 4
    in
      if n < wSz then []
      else
        let
          val cnt = Int.min (2000000, if is64 then IntInf.toInt (IntInf.min (Binary.getU64BE (data, 0), IntInf.fromInt 2000000)) else Option.getOpt (Binary.u32ToInt (Binary.getU32BE (data, 0)), 0))
          val strStart = wSz + cnt * wSz
        in
          if strStart > n then []
          else
            let
              fun lp (i, sOff, acc) =
                if i >= cnt orelse sOff >= n then List.rev acc
                else
                  let
                    val mOff = if is64 then Binary.getU64BE (data, wSz + i * 8) else Word32.toLargeInt (Binary.getU32BE (data, wSz + i * 4))
                    val nm = readCString (data, sOff)
                  in lp (i + 1, sOff + String.size nm + 1, (nm, mOff) :: acc) end
            in lp (0, strStart, []) end
        end
    end

  fun parseBsdSymtab (data : Word8Vector.vector) : (string * IntInf.int) list =
    let val n = Word8Vector.length data
    in
      if n < 8 then []
      else
        let
          val ranBytes = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (data, 0)), 0)
          val cnt = Int.min (2000000, ranBytes div 8)
          val strOff = 4 + ranBytes + 4
        in
          if strOff > n then []
          else
            List.tabulate (cnt, fn i =>
              let
                val sIdx = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (data, 4 + i * 8)), 0)
                val mOff = Word32.toLargeInt (Binary.getU32LE (data, 8 + i * 8))
              in (readCString (data, strOff + sIdx), mOff) end)
        end
    end

  fun parse (lim : BinfmtLimits.limits) (v : Word8Vector.vector) : archive =
    let
      val n = Word8Vector.length v
      val () =
        if n > #maxFileBytes lim then E.fail (E.LimitExceeded, "AR-SIZE", "archive exceeds maxFileBytes")
        else if not (isArchive v) then E.failAt (E.InvalidMagic, "AR-MAG", SOME 0, "expected !<arch>\\n header")
        else ()

      val rawMembersRev = ref ([] : (int * string * IntInf.int * int * int * int * Word8Vector.vector) list)
      fun walk (off, cnt) =
        if off >= n then ()
        else if cnt >= #maxArchiveMembers lim then E.fail (E.LimitExceeded, "AR-CNT", "archive member count exceeded")
        else if off + 60 > n then
          if #mode lim = BinfmtLimits.Strict then E.failAt (E.TruncatedData, "AR-HDR", SOME off, "truncated ar member header")
          else ()
        else
          let
            val endMagic = Byte.bytesToString (subVec (v, off + 58, 2))
            val () = if endMagic <> "`\n" then E.failAt (E.InvalidArchive, "AR-END", SOME (off + 58), "bad ar member trailer") else ()
            val rawName = strField (v, off, 16)
            val mtime = decInfField (v, off + 16, 12)
            val uid = decField (v, off + 28, 6)
            val gid = decField (v, off + 34, 6)
            val mode = octField (v, off + 40, 8)
            val sz = decField (v, off + 48, 10)
            val bodyOff = off + 60
            val () = if sz < 0 orelse bodyOff + sz > n then E.failAt (E.TruncatedData, "AR-BODY", SOME off, "truncated ar member payload") else ()
            val pad = if sz mod 2 = 1 andalso bodyOff + sz < n then 1 else 0
            val (effName, effData) =
              if String.isPrefix "#1/" rawName then
                let
                  val nl = Option.getOpt (Int.fromString (String.extract (rawName, 3, NONE)), 0)
                  val nm =
                    let val raw = subVec (v, bodyOff, Int.min (nl, sz))
                        fun strip0 i = if i > 0 andalso Word8Vector.sub (raw, i - 1) = 0w0 then strip0 (i - 1) else i
                    in Byte.bytesToString (subVec (raw, 0, strip0 (Word8Vector.length raw))) end
                in (nm, subVec (v, bodyOff + nl, Int.max (0, sz - nl))) end
              else (rawName, subVec (v, bodyOff, sz))
          in
            rawMembersRev := (off, effName, mtime, uid, gid, mode, effData) :: !rawMembersRev;
            walk (bodyOff + sz + pad, cnt + 1)
          end

      val () = walk (8, 0)
      val allRaw = List.rev (!rawMembersRev)

      (* Locate GNU long filename table // and symbol table / / /SYM64/ / __.SYMDEF *)
      val longNames =
        case List.find (fn (_, nm, _, _, _, _, _) => nm = "//") allRaw of
          SOME (_, _, _, _, _, _, d) => d
        | NONE => Word8Vector.fromList []

      fun resolveLongName off =
        let
          val ln = Word8Vector.length longNames
          fun stop i =
            if i >= ln then i
            else
              let val b = Word8.toInt (Word8Vector.sub (longNames, i))
              in if b = 0 orelse b = 10 orelse b = 47 then i else stop (i + 1) end
        in if off < 0 orelse off >= ln then "" else Byte.bytesToString (subVec (longNames, off, stop off - off)) end

      val varRef = ref GnuSysV
      val rawSymsRef = ref ([] : (string * IntInf.int) list)
      val slashCount = ref 0
      val membersWithOffsRev = ref ([] : (IntInf.int * member) list)

      val () = List.app (fn (off, nm, mt, u, g, md, dat) =>
        if nm = "/" then
          (slashCount := !slashCount + 1;
           if !slashCount = 1 then rawSymsRef := parseGnuSymtab (false, dat)
           else varRef := CoffLib)
        else if nm = "/SYM64/" then
          rawSymsRef := parseGnuSymtab (true, dat)
        else if nm = "//" then ()
        else if nm = "__.SYMDEF" orelse nm = "__.SYMDEF SORTED" then
          (varRef := BsdMacOs; rawSymsRef := parseBsdSymtab dat)
        else
          let
            val cleanNm =
              if String.isPrefix "/" nm then
                case Int.fromString (String.extract (nm, 1, NONE)) of SOME so => resolveLongName so | NONE => nm
              else if String.isSuffix "/" nm andalso String.size nm > 1 then
                String.substring (nm, 0, String.size nm - 1)
              else nm
          in
            membersWithOffsRev := (IntInf.fromInt off, {name = cleanNm, mtime = mt, uid = u, gid = g, mode = md, data = dat}) :: !membersWithOffsRev
          end) allRaw

      val mwo = List.rev (!membersWithOffsRev)
      val members = List.map #2 mwo
      fun indexOfOff targetOff =
        let fun lp (_, []) = NONE | lp (i, (mo, _) :: rest) = if mo = targetOff then SOME i else lp (i + 1, rest)
        in lp (0, mwo) end
      val symbols =
        List.mapPartial (fn (sn, mo) =>
          case indexOfOff mo of SOME idx => SOME {symbolName = sn, memberIndex = idx} | NONE => NONE) (!rawSymsRef)
    in {variant = !varRef, symbols = symbols, members = members} end

  fun findMember (name, ar : archive) = List.find (fn m => #name m = name) (#members ar)

  fun findDefiningMember (symName, ar : archive) : member option =
    case List.find (fn s => #symbolName s = symName) (#symbols ar) of
      NONE => NONE
    | SOME {memberIndex, ...} =>
        if memberIndex >= 0 andalso memberIndex < length (#members ar) then SOME (List.nth (#members ar, memberIndex))
        else NONE

  (* ---- Exported Symbol Extractor for Archive Symbol Index Building ---- *)

  fun exportedSymbolsOf (data : Word8Vector.vector) : string list =
    if BinfmtElf.isElf data then
      (let val e = BinfmtElf.parse BinfmtLimits.defaults data
       in List.mapPartial (fn s =>
            if (#bind s = BinfmtElf.StbGlobal orelse #bind s = BinfmtElf.StbWeak)
               andalso #shndx s <> 0 andalso #name s <> "" then SOME (#name s) else NONE) (#symbols e) end
       handle _ => [])
    else if BinfmtPe.isCoff data orelse BinfmtPe.isPe data then
      (let val p = BinfmtPe.parse BinfmtLimits.defaults data
       in List.mapPartial (fn s =>
            if #storageClass s = 2 andalso #sectionNumber s > 0 andalso #name s <> "" then SOME (#name s) else NONE) (#symbols p) end
       handle _ => [])
    else if BinfmtMacho.isMachO data then
      (let val m = BinfmtMacho.parse BinfmtLimits.defaults data
       in List.mapPartial (fn s => if #isExternal s andalso #isDefined s andalso #name s <> "" then SOME (#name s) else NONE) (#symbols m) end
       handle _ => [])
    else []

  fun padRight (s : string, width : int) : string =
    if String.size s >= width then String.substring (s, 0, width)
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun pushArMember (buf : ByteBuf.t, nameField : string, data : Word8Vector.vector) : unit =
    let val sz = Word8Vector.length data
    in
      ByteBuf.pushString (buf, padRight (nameField, 16));
      ByteBuf.pushString (buf, padRight ("0", 12));
      ByteBuf.pushString (buf, padRight ("0", 6));
      ByteBuf.pushString (buf, padRight ("0", 6));
      ByteBuf.pushString (buf, padRight ("100644", 8));
      ByteBuf.pushString (buf, padRight (Int.toString sz, 10));
      ByteBuf.pushString (buf, "`\n");
      ByteBuf.pushBytes (buf, data);
      if sz mod 2 = 1 then ByteBuf.pushString (buf, "\n") else ()
    end

  fun encode {variant : variant, members : (string * Word8Vector.vector) list} : Word8Vector.vector =
    let
      val longBuf = ByteBuf.new 64
      val memberFields =
        List.map (fn (nm, dat) =>
          case variant of
            BsdMacOs =>
              if String.size nm <= 16 andalso not (String.isSubstring " " nm) then (nm, dat)
              else
                let val nb = Byte.stringToBytes nm
                in ("#1/" ^ Int.toString (Word8Vector.length nb), Word8Vector.concat [nb, dat]) end
          | _ =>
              if String.size nm <= 15 then (nm ^ "/", dat)
              else
                let val off = ByteBuf.length longBuf
                    val () = ByteBuf.pushString (longBuf, nm ^ "/\n")
                in ("/" ^ Int.toString off, dat) end) members

      val longVec = ByteBuf.toVector longBuf
      val hasLong = Word8Vector.length longVec > 0
      val symPairs =
        List.concat (List.tabulate (length members, fn i =>
          List.map (fn s => (s, i)) (exportedSymbolsOf (#2 (List.nth (members, i))))))

      (* Precompute exact byte size of symbol-table member + long-name member to get exact offsets *)
      val symStrLen = List.foldl (fn ((s, _), a) => a + String.size s + 1) 0 symPairs
      val symPayloadLen =
        if null symPairs then 0
        else
          case variant of
            BsdMacOs => 4 + length symPairs * 8 + 4 + ((symStrLen + 3) div 4) * 4
          | _ => 4 + length symPairs * 4 + symStrLen
      val symMemberTotal =
        if symPayloadLen = 0 then 0
        else
          let val hdrNameExtra = case variant of BsdMacOs => 0 | _ => 0
          in 60 + hdrNameExtra + symPayloadLen + (if symPayloadLen mod 2 = 1 then 1 else 0) end
      val longMemberTotal =
        if not hasLong then 0
        else 60 + Word8Vector.length longVec + (if Word8Vector.length longVec mod 2 = 1 then 1 else 0)

      (* Compute each regular member's exact file offset *)
      fun calcOffs ([], _, acc) = List.rev acc
        | calcOffs ((_, dat) :: rest, cur, acc) =
            let val sz = Word8Vector.length dat
                val step = 60 + sz + (if sz mod 2 = 1 then 1 else 0)
            in calcOffs (rest, cur + step, cur :: acc) end
      val memberOffs = Vector.fromList (calcOffs (memberFields, 8 + symMemberTotal + longMemberTotal, []))

      val out = ByteBuf.new 1024
      val () = ByteBuf.pushString (out, magic)

      val () =
        if null symPairs then ()
        else
          case variant of
            BsdMacOs =>
              let
                val sb = ByteBuf.new symPayloadLen
                val () = ByteBuf.pushU32LE (sb, Word32.fromInt (length symPairs * 8))
                val curStr = ref 0
                val () = List.app (fn (s, mIdx) => (
                  ByteBuf.pushU32LE (sb, Word32.fromInt (!curStr));
                  ByteBuf.pushU32LE (sb, Word32.fromInt (Vector.sub (memberOffs, mIdx)));
                  curStr := !curStr + String.size s + 1
                )) symPairs
                val paddedStrLen = ((!curStr + 3) div 4) * 4
                val () = ByteBuf.pushU32LE (sb, Word32.fromInt paddedStrLen)
                val () = List.app (fn (s, _) => (ByteBuf.pushString (sb, s); ByteBuf.pushByte (sb, 0w0))) symPairs
                val () = ByteBuf.pushZeros (sb, paddedStrLen - !curStr)
              in pushArMember (out, "__.SYMDEF", ByteBuf.toVector sb) end
          | _ =>
              let
                val sb = ByteBuf.new symPayloadLen
                val () = ByteBuf.pushU32BE (sb, Word32.fromInt (length symPairs))
                val () = List.app (fn (_, mIdx) => ByteBuf.pushU32BE (sb, Word32.fromInt (Vector.sub (memberOffs, mIdx)))) symPairs
                val () = List.app (fn (s, _) => (ByteBuf.pushString (sb, s); ByteBuf.pushByte (sb, 0w0))) symPairs
              in pushArMember (out, "/", ByteBuf.toVector sb) end

      val () = if hasLong then pushArMember (out, "//", longVec) else ()
      val () = List.app (fn (nf, dat) => pushArMember (out, nf, dat)) memberFields
    in ByteBuf.toVector out end
end
