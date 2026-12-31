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
  val zeroInf = IntInf.fromInt 0
  val maxInt31 = 0x3FFFFFFF

  fun isArchive (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 8
    andalso Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME 8))) = magic

  fun addFits (a : int, b : int, limit : int) : bool =
    a >= 0 andalso b >= 0 andalso a <= limit andalso b <= limit - a

  fun mulAddFits (base : int, count : int, stride : int, limit : int) : bool =
    base >= 0 andalso base <= limit andalso count >= 0 andalso stride >= 0
    andalso (stride = 0 orelse count <= (limit - base) div stride)

  fun subVec (v, s, len) =
    if len <= 0 orelse s < 0 orelse s >= Word8Vector.length v then Word8Vector.fromList []
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME (Int.min (len, Word8Vector.length v - s))))

  fun strField (v, off, len) = Ascii.trim (Byte.bytesToString (subVec (v, off, len)))

  fun parseNonNegDecInf (s0 : string) : IntInf.int option =
    let
      val s = Ascii.trim s0
      val len = String.size s
      val ten = IntInf.fromInt 10
      fun lp (i, acc) =
        if i >= len then SOME acc
        else
          let val d = Char.ord (String.sub (s, i)) - 48
          in
            if d < 0 orelse d > 9 then NONE
            else lp (i + 1, IntInf.+ (IntInf.* (acc, ten), IntInf.fromInt d))
          end
    in if len = 0 then NONE else lp (0, zeroInf) end

  fun parseNonNegInt (s0 : string, limit : int) : int option =
    case parseNonNegDecInf s0 of
      NONE => NONE
    | SOME x =>
        if IntInf.> (x, IntInf.fromInt limit) then NONE
        else SOME (IntInf.toInt x)

  fun decField (v, off, len) = Option.getOpt (parseNonNegInt (strField (v, off, len), maxInt31), 0)
  fun decInfField (v, off, len) = Option.getOpt (parseNonNegDecInf (strField (v, off, len)), zeroInf)

  fun octField (v, off, len) =
    let
      val s = strField (v, off, len)
      fun lp (i, acc) =
        if i >= String.size s then acc
        else
          let val c = Char.ord (String.sub (s, i)) - 48
          in if c >= 0 andalso c <= 7 andalso acc <= 0x0FFFFFFF then lp (i + 1, acc * 8 + c) else acc end
    in lp (0, 0) end

  fun readCStringBounded (v : Word8Vector.vector, off : int, limit : int) : string =
    let val hi = Int.min (limit, Word8Vector.length v)
        fun find i = if i >= hi orelse Word8Vector.sub (v, i) = 0w0 then i else find (i + 1)
    in if off < 0 orelse off >= hi then "" else Byte.bytesToString (subVec (v, off, find off - off)) end

  fun readCString (v, off) = readCStringBounded (v, off, Word8Vector.length v)

  fun parseGnuSymtab (lim : BinfmtLimits.limits, is64 : bool, data : Word8Vector.vector) : (string * IntInf.int) list =
    let
      val n = Word8Vector.length data
      val wSz = if is64 then 8 else 4
    in
      if n < wSz then []
      else
        let
          val cntInf = if is64 then Binary.getU64BE (data, 0) else Word32.toLargeInt (Binary.getU32BE (data, 0))
          val maxSyms = #maxSymbols lim
          val cnt =
            if IntInf.> (cntInf, IntInf.fromInt maxSyms) then
              if #mode lim = BinfmtLimits.Strict then E.fail (E.LimitExceeded, "AR-SYMS", "archive symbol count exceeds maxSymbols")
              else maxSyms
            else IntInf.toInt cntInf
        in
          if not (mulAddFits (wSz, cnt, wSz, n)) then
            if #mode lim = BinfmtLimits.Strict then E.fail (E.TruncatedData, "AR-SYMTBL", "truncated archive symbol table")
            else []
          else
            let
              val strStart = wSz + cnt * wSz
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

  fun parseBsdSymtab (lim : BinfmtLimits.limits, data : Word8Vector.vector) : (string * IntInf.int) list =
    let val n = Word8Vector.length data
    in
      if n < 8 then []
      else
        case Binary.u32ToInt (Binary.getU32LE (data, 0)) of
          NONE =>
            if #mode lim = BinfmtLimits.Strict then E.fail (E.TruncatedData, "AR-SYMTBL", "truncated BSD archive symbol table")
            else []
        | SOME ranBytes =>
            if not (addFits (4, ranBytes, n - 4)) then
              if #mode lim = BinfmtLimits.Strict then E.fail (E.TruncatedData, "AR-SYMTBL", "truncated BSD archive symbol table")
              else []
            else
              let
                val rawCnt = ranBytes div 8
                val maxSyms = #maxSymbols lim
                val cnt =
                  if rawCnt > maxSyms then
                    if #mode lim = BinfmtLimits.Strict then E.fail (E.LimitExceeded, "AR-SYMS", "BSD archive symbol count exceeds maxSymbols")
                    else maxSyms
                  else rawCnt
                val strOff = 4 + ranBytes + 4
                val strEnd =
                  case Binary.u32ToInt (Binary.getU32LE (data, 4 + ranBytes)) of
                    SOME ss => if addFits (strOff, ss, n) then strOff + ss else n
                  | NONE => n
              in
                List.tabulate (cnt, fn i =>
                  let
                    val nm =
                      case Binary.u32ToInt (Binary.getU32LE (data, 4 + i * 8)) of
                        SOME sIdx =>
                          if sIdx < strEnd - strOff then readCStringBounded (data, strOff + sIdx, strEnd)
                          else ""
                      | NONE => ""
                    val mOff = Word32.toLargeInt (Binary.getU32LE (data, 8 + i * 8))
                  in (nm, mOff) end)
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
        else if not (addFits (off, 60, n)) then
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
            val bodyOff = off + 60
            val sz =
              case parseNonNegDecInf (strField (v, off + 48, 10)) of
                NONE => E.failAt (E.InvalidArchive, "AR-SZ", SOME (off + 48), "invalid ar member size")
              | SOME szInf =>
                  if IntInf.> (szInf, IntInf.fromInt (n - bodyOff)) then
                    E.failAt (E.TruncatedData, "AR-BODY", SOME off, "truncated ar member payload")
                  else IntInf.toInt szInf
            val pad = if sz mod 2 = 1 andalso bodyOff + sz < n then 1 else 0
            val (effName, effData) =
              if String.isPrefix "#1/" rawName then
                let
                  val nl =
                    case parseNonNegInt (String.extract (rawName, 3, NONE), sz) of
                      SOME k => k
                    | NONE => E.failAt (E.InvalidArchive, "AR-BSDNAME", SOME off, "invalid BSD #1/ extended name length")
                  val nm =
                    let val raw = subVec (v, bodyOff, nl)
                        fun strip0 i = if i > 0 andalso Word8Vector.sub (raw, i - 1) = 0w0 then strip0 (i - 1) else i
                    in Byte.bytesToString (subVec (raw, 0, strip0 (Word8Vector.length raw))) end
                in (nm, subVec (v, bodyOff + nl, sz - nl)) end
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
          (* a COFF name ends at a zero byte, a GNU one at "/\n", and either
             may have a slash in it *)
          fun stop i = if i >= ln orelse Word8Vector.sub (longNames, i) = 0w0 orelse Word8Vector.sub (longNames, i) = 0w10 then i else stop (i + 1)
          fun name hi =
            if hi > off andalso hi < ln andalso Word8Vector.sub (longNames, hi) = 0w10 andalso Word8Vector.sub (longNames, hi - 1) = 0w47 then hi - 1
            else hi
        in if off < 0 orelse off >= ln then "" else Byte.bytesToString (subVec (longNames, off, name (stop off) - off)) end

      val varRef = ref GnuSysV
      val rawSymsRef = ref ([] : (string * IntInf.int) list)
      val slashCount = ref 0
      val membersWithOffsRev = ref ([] : (IntInf.int * member) list)

      val () = List.app (fn (off, nm, mt, u, g, md, dat) =>
        if nm = "/" then
          (slashCount := !slashCount + 1;
           if !slashCount = 1 then rawSymsRef := parseGnuSymtab (lim, false, dat)
           else varRef := CoffLib)
        else if nm = "/SYM64/" then
          rawSymsRef := parseGnuSymtab (lim, true, dat)
        else if nm = "//" then ()
        else if nm = "__.SYMDEF" orelse nm = "__.SYMDEF SORTED" then
          (varRef := BsdMacOs; rawSymsRef := parseBsdSymtab (lim, dat))
        else
          let
            val cleanNm =
              if String.isPrefix "/" nm then
                case parseNonNegInt (String.extract (nm, 1, NONE), Word8Vector.length longNames) of
                  SOME so => resolveLongName so
                | NONE => nm
              else if String.isSuffix "/" nm andalso String.size nm > 1 then
                String.substring (nm, 0, String.size nm - 1)
              else nm
          in
            membersWithOffsRev := (IntInf.fromInt off, {name = cleanNm, mtime = mt, uid = u, gid = g, mode = md, data = dat}) :: !membersWithOffsRev
          end) allRaw

      val mwo = List.rev (!membersWithOffsRev)
      val mwoVec = Vector.fromList mwo
      val nMembers = Vector.length mwoVec
      val members = List.map #2 mwo
      (* Binary search on strictly ascending member file offsets: O(log M) *)
      fun indexOfOff targetOff =
        let
          fun bsearch (lo, hi) =
            if lo > hi then NONE
            else
              let
                val mid = lo + (hi - lo) div 2
                val mo = #1 (Vector.sub (mwoVec, mid))
              in
                if mo = targetOff then SOME mid
                else if IntInf.< (mo, targetOff) then bsearch (mid + 1, hi)
                else bsearch (lo, mid - 1)
              end
        in bsearch (0, nMembers - 1) end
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
            if #storageClass s = 2
               andalso (#sectionNumber s > 0 orelse (#sectionNumber s = 0 andalso #value s <> 0w0))
               andalso #name s <> "" then SOME (#name s) else NONE) (#symbols p) end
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
              if String.size nm <= 16 andalso not (String.isSubstring " " nm) andalso not (String.isPrefix "#1/" nm) then (nm, dat)
              else
                let val nb = Byte.stringToBytes nm
                in ("#1/" ^ Int.toString (Word8Vector.length nb), Word8Vector.concat [nb, dat]) end
          | _ =>
              if String.size nm <= 15 then (nm ^ "/", dat)
              else
                let val off = ByteBuf.length longBuf
                    val () = ByteBuf.pushString (longBuf, nm ^ (if variant = CoffLib then "\000" else "/\n"))
                in ("/" ^ Int.toString off, dat) end) members

      val longVec = ByteBuf.toVector longBuf
      val hasLong = Word8Vector.length longVec > 0
      val (_, symPairsRev) =
        List.foldl (fn ((_, dat), (i, acc)) =>
          (i + 1, List.foldl (fn (s, a) => (s, i) :: a) acc (exportedSymbolsOf dat))) (0, []) members
      val symPairs = List.rev symPairsRev

      (* Precompute the exact size of the symbol table's members and of the
         long names', to get exact offsets. A COFF library has two of the
         first, though it has no symbols: they are what it is known by. *)
      val nSyms = length symPairs
      val nMembers = length members
      val () =
        if variant = CoffLib andalso nMembers > 65535 then
          E.fail (E.LimitExceeded, "AR-CNT", "a COFF library has at most 65535 members")
        else ()
      val symStrLen = List.foldl (fn ((s, _), a) => a + String.size s + 1) 0 symPairs
      val symPayloads =
        case variant of
          BsdMacOs => if null symPairs then [] else [4 + nSyms * 8 + 4 + ((symStrLen + 3) div 4) * 4]
        | GnuSysV => if null symPairs then [] else [4 + nSyms * 4 + symStrLen]
        | CoffLib => [4 + nSyms * 4 + symStrLen, 4 + nMembers * 4 + 4 + nSyms * 2 + symStrLen]
      fun memberTotal len = 60 + len + len mod 2
      val symMemberTotal = List.foldl (fn (len, a) => a + memberTotal len) 0 symPayloads
      val longMemberTotal = if hasLong then memberTotal (Word8Vector.length longVec) else 0

      (* Compute each regular member's exact file offset *)
      fun calcOffs ([], _, acc) = List.rev acc
        | calcOffs ((_, dat) :: rest, cur, acc) =
            let val sz = Word8Vector.length dat
                val step = 60 + sz + (if sz mod 2 = 1 then 1 else 0)
            in calcOffs (rest, cur + step, cur :: acc) end
      val memberOffs = Vector.fromList (calcOffs (memberFields, 8 + symMemberTotal + longMemberTotal, []))

      val out = ByteBuf.new 1024
      val () = ByteBuf.pushString (out, magic)

      fun offsetOf mIdx = Word32.fromInt (Vector.sub (memberOffs, mIdx))
      fun pushNames (sb, pairs) = List.app (fn (s, _) => (ByteBuf.pushString (sb, s); ByteBuf.pushByte (sb, 0w0))) pairs
      fun ranlib len =
        let
          val sb = ByteBuf.new len
          val () = ByteBuf.pushU32LE (sb, Word32.fromInt (nSyms * 8))
          val curStr = ref 0
          val () = List.app (fn (s, mIdx) => (
            ByteBuf.pushU32LE (sb, Word32.fromInt (!curStr));
            ByteBuf.pushU32LE (sb, offsetOf mIdx);
            curStr := !curStr + String.size s + 1
          )) symPairs
          val paddedStrLen = ((!curStr + 3) div 4) * 4
          val () = ByteBuf.pushU32LE (sb, Word32.fromInt paddedStrLen)
          val () = pushNames (sb, symPairs)
          val () = ByteBuf.pushZeros (sb, paddedStrLen - !curStr)
        in pushArMember (out, "__.SYMDEF", ByteBuf.toVector sb) end
      (* GNU's, and the first of a COFF library's: each symbol's member, big-endian *)
      fun firstLinker len =
        let
          val sb = ByteBuf.new len
          val () = ByteBuf.pushU32BE (sb, Word32.fromInt nSyms)
          val () = List.app (fn (_, mIdx) => ByteBuf.pushU32BE (sb, offsetOf mIdx)) symPairs
          val () = pushNames (sb, symPairs)
        in pushArMember (out, "/", ByteBuf.toVector sb) end
      (* a COFF library's second: the members, and each symbol's by its
         number from 1, in the order of the names, little-endian *)
      fun secondLinker len =
        let
          val sb = ByteBuf.new len
          val sorted = ListSort.sort (fn ((s, _), (s', _)) => String.compare (s, s')) symPairs
          val () = ByteBuf.pushU32LE (sb, Word32.fromInt nMembers)
          val () = Vector.app (fn off => ByteBuf.pushU32LE (sb, Word32.fromInt off)) memberOffs
          val () = ByteBuf.pushU32LE (sb, Word32.fromInt nSyms)
          val () = List.app (fn (_, mIdx) => ByteBuf.pushU16LE (sb, mIdx + 1)) sorted
          val () = pushNames (sb, sorted)
        in pushArMember (out, "/", ByteBuf.toVector sb) end
      val () = ListPair.app (fn (write, len) => write len)
                            (case variant of BsdMacOs => [ranlib] | _ => [firstLinker, secondLinker], symPayloads)

      val () = if hasLong then pushArMember (out, "//", longVec) else ()
      val () = List.app (fn (nf, dat) => pushArMember (out, nf, dat)) memberFields
    in ByteBuf.toVector out end
end
