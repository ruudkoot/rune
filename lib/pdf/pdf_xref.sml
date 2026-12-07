(* Internal PDF 1.0-2.0 file structure parser and writer:
   %PDF-x.y header, classic ASCII xref + trailer, PDF 1.5/2.0 /Type /XRef
   streams (including /Predictor), /Type /ObjStm compressed object streams,
   /Prev revision chains with cycle detection, indirect stream /Length
   resolution, full rewrites, and exact-prefix incremental updates. *)
structure PdfXref =
struct
  type parse_limits = {
    maxObjects : int,
    maxStreamBytes : int,
    maxFilterDepth : int,
    maxRefDepth : int
  }

  type parse_result = {
    versionMajor : int,
    versionMinor : int,
    store : PdfCos.store,
    trailer : (string * PdfCos.obj) list,
    startXref : int,
    wasXrefStream : bool
  }

  type write_full_options = {
    versionMajor : int,
    versionMinor : int,
    useXrefStream : bool,
    useObjectStreams : bool,
    compressStreams : bool,
    deterministicId : bool,
    trailerRoot : PdfCos.obj_ref,
    trailerInfo : PdfCos.obj_ref option,
    store : PdfCos.store
  }

  type write_incremental_options = {
    original : Word8Vector.vector,
    origStartXref : int,
    origSize : int,
    useXrefStream : bool,
    store : PdfCos.store,
    modifiedRefs : PdfCos.obj_ref list,
    trailerRoot : PdfCos.obj_ref,
    trailerInfo : PdfCos.obj_ref option
  }

  (* ---- Local O(log n) int-keyed AVL map ---- *)

  datatype 'a imap =
      E
    | N of int * int * 'a * 'a imap * 'a imap

  fun ih E = 0
    | ih (N (h, _, _, _, _)) = h

  fun mkN (k, v, l, r) = N (1 + Int.max (ih l, ih r), k, v, l, r)

  fun bf E = 0
    | bf (N (_, _, _, l, r)) = ih l - ih r

  fun rotR (N (_, k, v, N (_, lk, lv, ll, lr), r)) = mkN (lk, lv, ll, mkN (k, v, lr, r))
    | rotR t = t

  fun rotL (N (_, k, v, l, N (_, rk, rv, rl, rr))) = mkN (rk, rv, mkN (k, v, l, rl), rr)
    | rotL t = t

  fun rebal (k, v, l, r) =
    let
      val n = mkN (k, v, l, r)
      val b = bf n
    in
      if b > 1 then
        if bf l < 0 then rotR (mkN (k, v, rotL l, r)) else rotR n
      else if b < ~1 then
        if bf r > 0 then rotL (mkN (k, v, l, rotR r)) else rotL n
      else n
    end

  fun imapFind (E, _ : int) = NONE
    | imapFind (N (_, k, v, l, r), key) =
        if key < k then imapFind (l, key)
        else if key > k then imapFind (r, key)
        else SOME v

  fun imapInsert (E, key, value) = N (1, key, value, E, E)
    | imapInsert (N (_, k, v, l, r), key, value) =
        if key < k then rebal (k, v, imapInsert (l, key, value), r)
        else if key > k then rebal (k, v, l, imapInsert (r, key, value))
        else mkN (k, value, l, r)

  fun imapFoldr _ acc E = acc
    | imapFoldr f acc (N (_, k, v, l, r)) =
        imapFoldr f (f (k, v, imapFoldr f acc r)) l

  fun imapApp _ E = ()
    | imapApp f (N (_, k, v, l, r)) = (
        imapApp f l;
        f (k, v);
        imapApp f r
      )

  (* ---- XRef entry representation ---- *)

  datatype xref_entry =
      XrefFree of {nextFree : int, gen : int}
    | XrefInUse of {offset : int, gen : int}
    | XrefCompressed of {objStmNum : int, index : int}

  (* ---- Byte helpers ---- *)

  fun byteAt (v : Word8Vector.vector, i : int) : int =
    Word8.toInt (Word8Vector.sub (v, i))

  fun matchBytesAt (v : Word8Vector.vector, off : int, s : string) : bool =
    let
      val n = Word8Vector.length v
      val m = String.size s
      fun loop i =
        if i >= m then true
        else if byteAt (v, off + i) = Char.ord (String.sub (s, i)) then loop (i + 1)
        else false
    in
      off >= 0 andalso off + m <= n andalso loop 0
    end

  fun findHeader (v : Word8Vector.vector) : int * int * int =
    let
      val n = Word8Vector.length v
      val scanEnd = Int.min (1024, n - 8)
      fun loop i =
        if i > scanEnd then
          PdfLex.fail PdfCos.InvalidHeader (SOME 0) "missing %PDF-x.y header in first 1024 bytes"
        else if matchBytesAt (v, i, "%PDF-") then
          let
            val majC = byteAt (v, i + 5)
            val dotC = byteAt (v, i + 6)
            val minC = byteAt (v, i + 7)
          in
            if (majC = 0x31 orelse majC = 0x32)
               andalso dotC = 0x2E
               andalso minC >= 0x30 andalso minC <= 0x39
            then (i, majC - 0x30, minC - 0x30)
            else
              PdfLex.fail PdfCos.InvalidHeader (SOME i) "malformed %PDF-x.y version number"
          end
        else loop (i + 1)
    in
      if n < 8 then
        PdfLex.fail PdfCos.InvalidHeader (SOME 0) "file too short for %PDF-x.y header"
      else loop 0
    end

  fun findStartXref (v : Word8Vector.vector) : int =
    let
      val n = Word8Vector.length v
      val kw = "startxref"
      val kwLen = String.size kw
      fun loop i =
        if i < 0 then
          PdfLex.fail PdfCos.InvalidXref NONE "missing startxref keyword near end of file"
        else if matchBytesAt (v, i, kw)
                andalso (i = 0 orelse not (PdfLex.isRegularByte (byteAt (v, i - 1))))
                andalso (i + kwLen < n andalso not (PdfLex.isRegularByte (byteAt (v, i + kwLen))))
        then
          let
            val p1 = PdfLex.skipWsAndComments (v, i + kwLen)
          in
            if p1 >= n orelse not (PdfLex.isRegularByte (byteAt (v, p1))) then
              PdfLex.fail PdfCos.InvalidXref (SOME p1) "missing byte offset after startxref"
            else
              let val (tok, _) = PdfLex.readRegularToken (v, p1)
              in
                case PdfLex.parseNonNegIntToken tok of
                  SOME off =>
                    if off >= 0 andalso off < n then off
                    else PdfLex.fail PdfCos.InvalidXref (SOME p1)
                           ("startxref offset out of range: " ^ tok)
                | NONE =>
                    PdfLex.fail PdfCos.InvalidXref (SOME p1)
                      ("invalid startxref offset: " ^ tok)
              end
          end
        else loop (i - 1)
    in
      loop (n - kwLen)
    end

  (* Big-endian unsigned integer reader safe on 31-bit and 63-bit Int *)
  val maxIntDiv256 : int =
    case Int.maxInt of
      SOME m => m div 256
    | NONE => 2147483647 div 256

  val maxIntMod256 : int =
    case Int.maxInt of
      SOME m => m mod 256
    | NONE => 2147483647 mod 256

  fun readBEUint (v : Word8Vector.vector, off : int, width : int, defaultVal : int) : int =
    if width = 0 then defaultVal
    else
      let
        fun loop (i, acc) =
          if i >= width then acc
          else
            let val b = byteAt (v, off + i)
            in
              if acc > maxIntDiv256 orelse (acc = maxIntDiv256 andalso b > maxIntMod256) then
                PdfLex.fail PdfCos.InvalidXref (SOME (off + i))
                  "cross-reference stream integer field overflows int"
              else
                loop (i + 1, acc * 256 + b)
            end
      in
        loop (0, 0)
      end

  fun checkNotEncrypted (dict : (string * PdfCos.obj) list, off : int) : unit =
    case PdfCos.dictGet (dict, "Encrypt") of
      NONE => ()
    | SOME PdfCos.Null => ()
    | SOME _ =>
        PdfLex.fail PdfCos.EncryptedDocument (SOME off)
          "encrypted PDF documents (/Encrypt) are not supported"

  fun getIntField (dict : (string * PdfCos.obj) list, key : string) : int option =
    case PdfCos.dictGet (dict, key) of
      SOME (PdfCos.Int k) => SOME k
    | _ => NONE

  fun getIntArrayField (dict : (string * PdfCos.obj) list, key : string) : int list option =
    case PdfCos.dictGet (dict, key) of
      SOME (PdfCos.Array arr) =>
        let
          fun collect (i, acc) =
            if i < 0 then SOME acc
            else
              case Vector.sub (arr, i) of
                PdfCos.Int k => collect (i - 1, k :: acc)
              | _ => NONE
        in
          collect (Vector.length arr - 1, [])
        end
    | _ => NONE

  (* ---- File parser ---- *)

  fun parseFile (limits : parse_limits) (rawBytes : Word8Vector.vector) : parse_result =
    let
      val {maxObjects, maxStreamBytes, maxFilterDepth, maxRefDepth} = limits
      val () =
        if maxObjects < 0 orelse maxStreamBytes < 0
           orelse maxFilterDepth < 0 orelse maxRefDepth < 0
        then
          PdfLex.fail PdfCos.LimitExceeded NONE "negative PDF parse limit"
        else ()

      val (hdrOff, verMaj, verMin) = findHeader rawBytes
      val v =
        if hdrOff = 0 then rawBytes
        else Word8VectorSlice.vector (Word8VectorSlice.slice (rawBytes, hdrOff, NONE))
      val totalLen = Word8Vector.length v
      val startXrefOff = findStartXref v

      val xrefMapRef : xref_entry imap ref = ref E
      val inUseCountRef : int ref = ref 0
      val maxObjNumRef : int ref = ref 0
      val maxSizeRef : int ref = ref 0
      val visitedOffsetsRef : int list ref = ref []
      val sectionCountRef : int ref = ref 0
      val xrefObjNumsRef : unit imap ref = ref E

      fun recordEntry (objNum : int, entry : xref_entry, off : int) : unit =
        case imapFind (!xrefMapRef, objNum) of
          SOME _ => () (* Newer revision wins *)
        | NONE =>
            let
              val () =
                case entry of
                  XrefFree _ => ()
                | _ => (
                    inUseCountRef := !inUseCountRef + 1;
                    if !inUseCountRef > maxObjects then
                      PdfLex.fail PdfCos.LimitExceeded (SOME off)
                        ("object count exceeds maxObjects limit (" ^ PdfLex.formatInt maxObjects ^ ")")
                    else ()
                  )
            in
              if objNum > !maxObjNumRef then maxObjNumRef := objNum else ();
              xrefMapRef := imapInsert (!xrefMapRef, objNum, entry)
            end

      fun parseClassicXrefAt (off : int, pAfterXref : int) : (string * PdfCos.obj) list =
        let
          fun skipWsOnly p =
            if p < totalLen andalso PdfLex.isWhitespaceByte (byteAt (v, p)) then skipWsOnly (p + 1)
            else p

          fun readSubsections p0 =
            let val p = PdfLex.skipWsAndComments (v, p0)
            in
              case PdfLex.matchKeywordAt (v, p, "trailer") of
                SOME pAfterTr => pAfterTr
              | NONE =>
                  let
                    val () =
                      if p >= totalLen orelse not (PdfLex.isRegularByte (byteAt (v, p))) then
                        PdfLex.fail PdfCos.InvalidXref (SOME p)
                          "expected subsection header or 'trailer' in classic xref"
                      else ()
                    val (tFirst, p1) = PdfLex.readRegularToken (v, p)
                    val first =
                      case PdfLex.parseNonNegIntToken tFirst of
                        SOME k => k
                      | NONE =>
                          PdfLex.fail PdfCos.InvalidXref (SOME p)
                            ("invalid xref subsection start: " ^ tFirst)
                    val p2 = PdfLex.skipWsAndComments (v, p1)
                    val () =
                      if p2 >= totalLen orelse not (PdfLex.isRegularByte (byteAt (v, p2))) then
                        PdfLex.fail PdfCos.InvalidXref (SOME p2) "missing xref subsection count"
                      else ()
                    val (tCount, p3) = PdfLex.readRegularToken (v, p2)
                    val count =
                      case PdfLex.parseNonNegIntToken tCount of
                        SOME k => k
                      | NONE =>
                          PdfLex.fail PdfCos.InvalidXref (SOME p2)
                            ("invalid xref subsection count: " ^ tCount)
                    val () =
                      if count > (totalLen - p3) div 16 + 1 then
                        PdfLex.fail PdfCos.TruncatedData (SOME p3)
                          "xref subsection count exceeds remaining file size"
                      else ()
                    fun readEntries (idx, curP) =
                      if idx >= count then curP
                      else
                        let
                          val e0 = skipWsOnly curP
                          val () =
                            if e0 >= totalLen orelse not (PdfLex.isRegularByte (byteAt (v, e0))) then
                              PdfLex.fail PdfCos.TruncatedData (SOME e0) "truncated classic xref entry"
                            else ()
                          val (tF1, e1) = PdfLex.readRegularToken (v, e0)
                          val f1 =
                            case PdfLex.parseNonNegIntToken tF1 of
                              SOME k => k
                            | NONE =>
                                PdfLex.fail PdfCos.InvalidXref (SOME e0)
                                  ("invalid xref offset field: " ^ tF1)
                          val e2 = skipWsOnly e1
                          val () =
                            if e2 >= totalLen orelse not (PdfLex.isRegularByte (byteAt (v, e2))) then
                              PdfLex.fail PdfCos.TruncatedData (SOME e2) "truncated classic xref generation"
                            else ()
                          val (tF2, e3) = PdfLex.readRegularToken (v, e2)
                          val f2 =
                            case PdfLex.parseNonNegIntToken tF2 of
                              SOME k => k
                            | NONE =>
                                PdfLex.fail PdfCos.InvalidXref (SOME e2)
                                  ("invalid xref generation field: " ^ tF2)
                          val e4 = skipWsOnly e3
                          val () =
                            if e4 >= totalLen then
                              PdfLex.fail PdfCos.TruncatedData (SOME e4) "truncated classic xref flag"
                            else ()
                          val (tFlag, e5) = PdfLex.readRegularToken (v, e4)
                          val objNum = first + idx
                        in
                          if tFlag = "n" then
                            recordEntry (objNum, XrefInUse {offset = f1, gen = f2}, e0)
                          else if tFlag = "f" then
                            recordEntry (objNum, XrefFree {nextFree = f1, gen = f2}, e0)
                          else
                            PdfLex.fail PdfCos.InvalidXref (SOME e4)
                              ("invalid xref entry flag: " ^ tFlag);
                          readEntries (idx + 1, e5)
                        end
                    val pNext = readEntries (0, p3)
                  in
                    readSubsections pNext
                  end
            end

          val pTrailer = readSubsections pAfterXref
          val (trObj, _) =
            PdfLex.parseObjectWith {allowRefs = true, allowStream = false, resolveLength = fn _ => NONE}
                                   (v, pTrailer)
          val trDict =
            case trObj of
              PdfCos.Dict d => d
            | _ => PdfLex.fail PdfCos.InvalidXref (SOME pTrailer) "trailer is not a dictionary"
          val () = checkNotEncrypted (trDict, off)
          val () =
            case getIntField (trDict, "Size") of
              SOME sz => if sz > !maxSizeRef then maxSizeRef := sz else ()
            | NONE => ()
        in
          trDict
        end

      and parseXrefStreamAt (off : int) : (string * PdfCos.obj) list =
        let
          val (xrefRef, ob, _) =
            (PdfLex.parseIndirectDefAt (v, off, fn _ => NONE)
             handle PdfCos.PdfError {code = PdfCos.SyntaxError, offset, message} =>
               PdfLex.fail PdfCos.InvalidXref offset ("invalid /XRef stream: " ^ message))
          val () = xrefObjNumsRef := imapInsert (!xrefObjNumsRef, #objNum xrefRef, ())
          val (dict, rawData) =
            case ob of
              PdfCos.Stream {dict = d, rawData = r} => (d, r)
            | _ => PdfLex.fail PdfCos.InvalidXref (SOME off) "cross-reference object is not a stream"
          val () =
            case PdfCos.dictGet (dict, "Type") of
              SOME (PdfCos.Name "XRef") => ()
            | _ => PdfLex.fail PdfCos.InvalidXref (SOME off) "cross-reference stream missing /Type /XRef"
          val () = checkNotEncrypted (dict, off)
          val sizeVal =
            case getIntField (dict, "Size") of
              SOME sz =>
                if sz < 0 then PdfLex.fail PdfCos.InvalidXref (SOME off) "negative /Size in /XRef"
                else (if sz > !maxSizeRef then maxSizeRef := sz else (); sz)
            | NONE => PdfLex.fail PdfCos.InvalidXref (SOME off) "missing /Size in /XRef stream"
          val (w1, w2, w3) =
            case getIntArrayField (dict, "W") of
              SOME [a, b, c] =>
                if a < 0 orelse b < 0 orelse c < 0
                   orelse a > 8 orelse b > 8 orelse c > 8
                   orelse a + b + c = 0
                then PdfLex.fail PdfCos.InvalidXref (SOME off) "invalid /W array in /XRef stream"
                else (a, b, c)
            | _ => PdfLex.fail PdfCos.InvalidXref (SOME off) "missing or malformed /W in /XRef stream"
          val indexPairs : (int * int) list =
            case PdfCos.dictGet (dict, "Index") of
              NONE => [(0, sizeVal)]
            | SOME _ =>
                (case getIntArrayField (dict, "Index") of
                   SOME nums =>
                     let
                       fun pairUp [] acc = List.rev acc
                         | pairUp [_] _ =
                             PdfLex.fail PdfCos.InvalidXref (SOME off)
                               "odd number of entries in /XRef /Index"
                         | pairUp (first :: cnt :: rest) acc =
                             if first < 0 orelse cnt < 0 then
                               PdfLex.fail PdfCos.InvalidXref (SOME off)
                                 "negative entry in /XRef /Index"
                             else
                               pairUp rest ((first, cnt) :: acc)
                     in
                       pairUp nums []
                     end
                 | NONE =>
                     PdfLex.fail PdfCos.InvalidXref (SOME off) "malformed /Index in /XRef stream")
          val filterLim : PdfFilter.limits = {
            maxOutputBytes = maxStreamBytes,
            maxChainDepth = maxFilterDepth
          }
          val decoded = PdfFilter.decodeStream filterLim (PdfCos.emptyStore, dict, rawData)
          val decLen = Word8Vector.length decoded
          val entryWidth = w1 + w2 + w3

          fun decodeSections ([], _) = ()
            | decodeSections ((first, count) :: rest, curPos) =
                let
                  val () =
                    if count > (decLen - curPos) div entryWidth then
                      PdfLex.fail PdfCos.InvalidXref (SOME off)
                        "/XRef stream truncated for /Index entry count"
                    else ()
                  fun loop (i, pos) =
                    if i >= count then pos
                    else
                      let
                        (* ISO 32000-2 Table 18: default field 1 when w1 = 0 is 1 (in-use) *)
                        val f1 = readBEUint (decoded, pos, w1, 1)
                        val f2 = readBEUint (decoded, pos + w1, w2, 0)
                        val f3 = readBEUint (decoded, pos + w1 + w2, w3, 0)
                        val objNum = first + i
                      in
                        (case f1 of
                           0 => recordEntry (objNum, XrefFree {nextFree = f2, gen = f3}, off)
                         | 1 => recordEntry (objNum, XrefInUse {offset = f2, gen = f3}, off)
                         | 2 => recordEntry (objNum, XrefCompressed {objStmNum = f2, index = f3}, off)
                         | _ => ()); (* ISO 32000-2 section 7.5.8.3: unknown types ignored *)
                        loop (i + 1, pos + entryWidth)
                      end
                  val nextPos = loop (0, curPos)
                in
                  decodeSections (rest, nextPos)
                end
          val () = decodeSections (indexPairs, 0)
        in
          dict
        end

      and parseSectionAt (off : int) : (string * PdfCos.obj) list * bool =
        let
          val () =
            if off < 0 orelse off >= totalLen then
              PdfLex.fail PdfCos.InvalidXref (SOME off) "cross-reference offset out of bounds"
            else ()
          val () =
            if List.exists (fn o' => o' = off) (!visitedOffsetsRef) then
              PdfLex.fail PdfCos.InvalidXref (SOME off)
                ("cyclic /Prev cross-reference chain at offset " ^ PdfLex.formatInt off)
            else ()
          val () = (
            visitedOffsetsRef := off :: !visitedOffsetsRef;
            sectionCountRef := !sectionCountRef + 1;
            if !sectionCountRef > maxObjects + 1024 then
              PdfLex.fail PdfCos.LimitExceeded (SOME off) "too many cross-reference sections"
            else ()
          )
          val p = PdfLex.skipWsAndComments (v, off)
          val (trDict, isStream) =
            case PdfLex.matchKeywordAt (v, p, "xref") of
              SOME pAfterXref => (parseClassicXrefAt (off, pAfterXref), false)
            | NONE => (parseXrefStreamAt off, true)
          (* Hybrid-reference PDF 1.5 files: classic trailer may also reference /XRefStm *)
          val () =
            case getIntField (trDict, "XRefStm") of
              SOME stmOff => ignore (parseSectionAt stmOff)
            | NONE => ()
          (* Follow /Prev chain to earlier revisions *)
          val () =
            case getIntField (trDict, "Prev") of
              SOME prevOff => ignore (parseSectionAt prevOff)
            | NONE => ()
        in
          (trDict, isStream)
        end

      val (topTrailer, wasXrefStream) = parseSectionAt startXrefOff

      (* ---- On-demand memoized object & /ObjStm loader ---- *)

      val loadedMapRef : (PdfCos.obj_ref * PdfCos.obj) imap ref = ref E
      val objStmCacheRef : (int * PdfCos.obj) vector imap ref = ref E
      val objStmNumsRef : unit imap ref = ref E

      fun loadIndirect (visited : int list, objNum : int) : (PdfCos.obj_ref * PdfCos.obj) option =
        case imapFind (!loadedMapRef, objNum) of
          SOME found => SOME found
        | NONE =>
            if List.exists (fn k => k = objNum) visited then
              PdfLex.fail PdfCos.CyclicReference NONE
                ("cyclic object loading involving object " ^ PdfLex.formatInt objNum)
            else if List.length visited > maxRefDepth then
              PdfLex.fail PdfCos.CyclicReference NONE
                "indirect object loading depth exceeded maxRefDepth"
            else
              case imapFind (!xrefMapRef, objNum) of
                NONE => NONE
              | SOME (XrefFree _) => NONE
              | SOME (XrefInUse {offset, gen}) =>
                  let
                    val () =
                      if offset < 0 orelse offset >= totalLen then
                        PdfLex.fail PdfCos.InvalidXref (SOME offset)
                          ("object " ^ PdfLex.formatInt objNum ^ " offset out of bounds")
                      else ()
                    fun resolveLen (PdfCos.Ref r) =
                          (case loadIndirect (objNum :: visited, #objNum r) of
                             SOME (_, PdfCos.Int k) => SOME k
                           | _ => NONE)
                      | resolveLen _ = NONE
                    val (parsedRef, ob, _) = PdfLex.parseIndirectDefAt (v, offset, resolveLen)
                    val () =
                      if #objNum parsedRef <> objNum orelse #gen parsedRef <> gen then
                        PdfLex.fail PdfCos.InvalidXref (SOME offset)
                          ("object header mismatch at offset " ^ PdfLex.formatInt offset)
                      else ()
                    val entry = (parsedRef, ob)
                  in
                    loadedMapRef := imapInsert (!loadedMapRef, objNum, entry);
                    SOME entry
                  end
              | SOME (XrefCompressed {objStmNum, index}) =>
                  let
                    val vec = getObjStm (objNum :: visited, objStmNum)
                    val () =
                      if index < 0 orelse index >= Vector.length vec then
                        PdfLex.fail PdfCos.InvalidObjectStream NONE
                          ("object stream index out of bounds for object " ^ PdfLex.formatInt objNum)
                      else ()
                    val (foundNum, ob) = Vector.sub (vec, index)
                    val () =
                      if foundNum <> objNum then
                        PdfLex.fail PdfCos.InvalidObjectStream NONE
                          ("object stream slot mismatch: expected " ^ PdfLex.formatInt objNum
                           ^ ", found " ^ PdfLex.formatInt foundNum)
                      else ()
                    val entry = ({objNum = objNum, gen = 0}, ob)
                  in
                    loadedMapRef := imapInsert (!loadedMapRef, objNum, entry);
                    SOME entry
                  end

      and resolveForFilterDict (visited : int list, d : (string * PdfCos.obj) list) : PdfCos.store =
        let
          fun addIfRef (ob, st) =
            case ob of
              PdfCos.Ref r =>
                (case loadIndirect (visited, #objNum r) of
                   SOME (r', v') => PdfCosInternal.insertWithRef (st, r', v')
                 | NONE => st)
            | PdfCos.Array arr => Vector.foldl addIfRef st arr
            | _ => st
          val st0 = PdfCos.emptyStore
          val st1 =
            case PdfCos.dictGet (d, "Filter") of
              SOME f => addIfRef (f, st0)
            | NONE => st0
          val st2 =
            case PdfCos.dictGet (d, "DecodeParms") of
              SOME dp => addIfRef (dp, st1)
            | NONE => st1
        in
          st2
        end

      and getObjStm (visited : int list, stmNum : int) : (int * PdfCos.obj) vector =
        case imapFind (!objStmCacheRef, stmNum) of
          SOME vec => vec
        | NONE =>
            let
              val () =
                case imapFind (!xrefMapRef, stmNum) of
                  SOME (XrefInUse _) => ()
                | _ =>
                    PdfLex.fail PdfCos.InvalidObjectStream NONE
                      ("object stream " ^ PdfLex.formatInt stmNum ^ " is not an uncompressed object")
              val (dict, rawData) =
                case loadIndirect (visited, stmNum) of
                  SOME (_, PdfCos.Stream {dict = d, rawData = r}) => (d, r)
                | _ =>
                    PdfLex.fail PdfCos.InvalidObjectStream NONE
                      ("object " ^ PdfLex.formatInt stmNum ^ " is not an /ObjStm stream")
              val () =
                case PdfCos.dictGet (dict, "Type") of
                  SOME (PdfCos.Name "ObjStm") => ()
                | _ =>
                    PdfLex.fail PdfCos.InvalidObjectStream NONE
                      ("object stream " ^ PdfLex.formatInt stmNum ^ " missing /Type /ObjStm")
              val () = objStmNumsRef := imapInsert (!objStmNumsRef, stmNum, ())
              val nObjs =
                case getIntField (dict, "N") of
                  SOME k =>
                    if k < 0 then
                      PdfLex.fail PdfCos.InvalidObjectStream NONE "negative /N in /ObjStm"
                    else if k > maxObjects then
                      PdfLex.fail PdfCos.LimitExceeded NONE "/ObjStm /N exceeds maxObjects"
                    else k
                | NONE => PdfLex.fail PdfCos.InvalidObjectStream NONE "missing /N in /ObjStm"
              val firstOff =
                case getIntField (dict, "First") of
                  SOME k =>
                    if k < 0 then
                      PdfLex.fail PdfCos.InvalidObjectStream NONE "negative /First in /ObjStm"
                    else k
                | NONE => PdfLex.fail PdfCos.InvalidObjectStream NONE "missing /First in /ObjStm"
              val tempStore = resolveForFilterDict (visited, dict)
              val filterLim : PdfFilter.limits = {
                maxOutputBytes = maxStreamBytes,
                maxChainDepth = maxFilterDepth
              }
              val stmBytes = PdfFilter.decodeStream filterLim (tempStore, dict, rawData)
              val stmLen = Word8Vector.length stmBytes
              val () =
                if firstOff > stmLen then
                  PdfLex.fail PdfCos.InvalidObjectStream NONE "/ObjStm /First exceeds stream length"
                else ()

              fun parseHeaderPairs (i, p, acc) =
                if i >= nObjs then List.rev acc
                else
                  let
                    val p0 = PdfLex.skipWsAndComments (stmBytes, p)
                    val () =
                      if p0 >= firstOff orelse not (PdfLex.isRegularByte (byteAt (stmBytes, p0))) then
                        PdfLex.fail PdfCos.InvalidObjectStream (SOME p0)
                          "truncated object number in /ObjStm header"
                      else ()
                    val (tNum, p1) = PdfLex.readRegularToken (stmBytes, p0)
                    val num =
                      case PdfLex.parseNonNegIntToken tNum of
                        SOME k => k
                      | NONE =>
                          PdfLex.fail PdfCos.InvalidObjectStream (SOME p0)
                            ("invalid object number in /ObjStm header: " ^ tNum)
                    val p2 = PdfLex.skipWsAndComments (stmBytes, p1)
                    val () =
                      if p2 >= firstOff orelse not (PdfLex.isRegularByte (byteAt (stmBytes, p2))) then
                        PdfLex.fail PdfCos.InvalidObjectStream (SOME p2)
                          "truncated offset in /ObjStm header"
                      else ()
                    val (tRel, p3) = PdfLex.readRegularToken (stmBytes, p2)
                    val rel =
                      case PdfLex.parseNonNegIntToken tRel of
                        SOME k => k
                      | NONE =>
                          PdfLex.fail PdfCos.InvalidObjectStream (SOME p2)
                            ("invalid relative offset in /ObjStm header: " ^ tRel)
                  in
                    parseHeaderPairs (i + 1, p3, (num, rel) :: acc)
                  end

              val pairs = parseHeaderPairs (0, 0, [])
              val vec =
                Vector.fromList (List.map (fn (num, rel) =>
                  let
                    val absOff = firstOff + rel
                    val () =
                      if absOff < firstOff orelse absOff >= stmLen then
                        PdfLex.fail PdfCos.InvalidObjectStream (SOME absOff)
                          "object offset out of bounds in /ObjStm"
                      else ()
                    val (ob, _) =
                      (PdfLex.parseObjectWith
                         {allowRefs = true, allowStream = false, resolveLength = fn _ => NONE}
                         (stmBytes, absOff)
                       handle PdfCos.PdfError {code = PdfCos.LimitExceeded, offset, message} =>
                         PdfLex.fail PdfCos.LimitExceeded offset message
                            | PdfCos.PdfError {offset, message, ...} =>
                         PdfLex.fail PdfCos.InvalidObjectStream offset
                           ("malformed object inside /ObjStm: " ^ message))
                  in
                    (num, ob)
                  end) pairs)
              val () = objStmCacheRef := imapInsert (!objStmCacheRef, stmNum, vec)
            in
              vec
            end

      (* Load all non-free entries from the merged xref table *)
      val () =
        imapApp (fn (objNum, entry) =>
          case entry of
            XrefFree _ => ()
          | _ =>
              case imapFind (!xrefObjNumsRef, objNum) of
                SOME () => ()
              | NONE => ignore (loadIndirect ([], objNum))) (!xrefMapRef)

      (* Exclude /XRef and /ObjStm container objects from the logical document store *)
      fun isContainerStream (PdfCos.Stream {dict, ...}) =
            (case PdfCos.dictGet (dict, "Type") of
               SOME (PdfCos.Name "ObjStm") => true
             | SOME (PdfCos.Name "XRef") => true
             | _ => false)
        | isContainerStream _ = false

      val cleanEntries =
        imapFoldr (fn (objNum, entry as (_, ob), acc) =>
          if isContainerStream ob then acc
          else
            case imapFind (!xrefObjNumsRef, objNum) of
              SOME () => acc
            | NONE =>
                (case imapFind (!objStmNumsRef, objNum) of
                   SOME () => acc
                 | NONE => entry :: acc)) [] (!loadedMapRef)

      val origSize = Int.max (Int.max (!maxSizeRef, !maxObjNumRef + 1), 1)
      val store =
        PdfCosInternal.fromEntriesWithMeta {
          entries = cleanEntries,
          nextNum = origSize,
          origInfo = SOME {
            origStartXref = startXrefOff,
            origSize = origSize,
            wasXrefStream = wasXrefStream
          }
        }
    in
      {
        versionMajor = verMaj,
        versionMinor = verMin,
        store = store,
        trailer = topTrailer,
        startXref = startXrefOff,
        wasXrefStream = wasXrefStream
      }
    end

  (* ---- Shared serialization helpers ---- *)

  fun padDigits (width : int, n : int) : string =
    let
      val s = PdfLex.formatInt n
      val pad = width - String.size s
    in
      if pad <= 0 then s
      else CharVector.tabulate (pad, fn _ => #"0") ^ s
    end

  fun pushBEUint (b : PdfLex.buf, width : int, value : int) : unit =
    let
      fun bytes (0, _, acc) = acc
        | bytes (k, v, acc) = bytes (k - 1, v div 256, (v mod 256) :: acc)
      val bs = bytes (width, value, [])
    in
      List.app (fn x => PdfLex.bufPushIntByte (b, x)) bs
    end

  fun minByteWidth (maxVal : int) : int =
    if maxVal < 256 then 1
    else if maxVal < 65536 then 2
    else if maxVal < 16777216 then 3
    else 4

  (* Group sorted (objNum, entry) pairs into contiguous runs (firstNum, entriesList) *)
  fun groupContiguous (items : (int * xref_entry) list) : (int * xref_entry list) list =
    case items of
      [] => []
    | (n0, e0) :: rest =>
        let
          fun go ([], runStart, _, runAcc, outAcc) =
                List.rev ((runStart, List.rev runAcc) :: outAcc)
            | go ((n, e) :: xs, runStart, prevN, runAcc, outAcc) =
                if n = prevN + 1 then
                  go (xs, runStart, n, e :: runAcc, outAcc)
                else
                  go (xs, n, n, [e], (runStart, List.rev runAcc) :: outAcc)
        in
          go (rest, n0, n0, [e0], [])
        end

  fun writeTrailerDict (b : PdfLex.buf,
                        entries : (string * PdfCos.obj) list,
                        idBytesOpt : Word8Vector.vector option) : unit =
    let
      fun loop [] = ()
        | loop ((k, v) :: rest) = (
            PdfLex.bufPushIntByte (b, 0x20);
            PdfLex.encodeNameToBuf (b, k);
            PdfLex.bufPushIntByte (b, 0x20);
            PdfLex.serializeObjToBuf (b, v);
            loop rest
          )
    in
      PdfLex.bufPushString (b, "<<");
      loop entries;
      (case idBytesOpt of
         NONE => ()
       | SOME idB => (
           PdfLex.bufPushString (b, " /ID [");
           PdfLex.encodeHexStringToBuf (b, idB);
           PdfLex.bufPushIntByte (b, 0x20);
           PdfLex.encodeHexStringToBuf (b, idB);
           PdfLex.bufPushIntByte (b, 0x5D)
         ));
      PdfLex.bufPushString (b, " >>")
    end

  fun writeIndirectObj (b : PdfLex.buf, r : PdfCos.obj_ref, ob : PdfCos.obj) : int =
    let
      val off = PdfLex.bufLength b
    in
      PdfLex.bufPushString (b, PdfLex.formatInt (#objNum r));
      PdfLex.bufPushIntByte (b, 0x20);
      PdfLex.bufPushString (b, PdfLex.formatInt (#gen r));
      PdfLex.bufPushString (b, " obj\n");
      PdfLex.serializeObjToBuf (b, ob);
      PdfLex.bufPushString (b, "\nendobj\n");
      off
    end

  fun maybeCompressStream (compressStreams : bool, ob : PdfCos.obj) : PdfCos.obj =
    if not compressStreams then ob
    else
      case ob of
        PdfCos.Stream {dict, rawData} =>
          (case PdfCos.dictGet (dict, "Type") of
             SOME (PdfCos.Name "Metadata") => ob
           | _ =>
               (case PdfCos.dictGet (dict, "Filter") of
                  SOME _ => ob
                | NONE =>
                    if Word8Vector.length rawData = 0 then ob
                    else
                      let
                        val compressed =
                          PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} rawData
                        val dict1 = PdfCos.dictSet (dict, "Filter", PdfCos.Name "FlateDecode")
                        val dict2 = PdfCos.dictSet (dict1, "Length", PdfCos.Int (Word8Vector.length compressed))
                      in
                        PdfCos.Stream {dict = dict2, rawData = compressed}
                      end))
      | _ => ob

  fun emitClassicXref (b : PdfLex.buf,
                       sortedEntries : (int * xref_entry) list,
                       sizeVal : int,
                       trailerRoot : PdfCos.obj_ref,
                       trailerInfo : PdfCos.obj_ref option,
                       prevOpt : int option,
                       idBytesOpt : Word8Vector.vector option) : unit =
    let
      val startXref = PdfLex.bufLength b
      val runs = groupContiguous sortedEntries
      val () = PdfLex.bufPushString (b, "xref\n")
      fun emitRun (firstNum, es) = (
        PdfLex.bufPushString (b, PdfLex.formatInt firstNum ^ " " ^ PdfLex.formatInt (List.length es) ^ "\n");
        List.app (fn e =>
          case e of
            XrefFree {nextFree, gen} =>
              PdfLex.bufPushString (b, padDigits (10, nextFree) ^ " " ^ padDigits (5, gen) ^ " f \n")
          | XrefInUse {offset, gen} =>
              PdfLex.bufPushString (b, padDigits (10, offset) ^ " " ^ padDigits (5, gen) ^ " n \n")
          | XrefCompressed _ =>
              PdfLex.fail PdfCos.InvalidXref NONE "classic xref cannot encode compressed object entries") es
      )
      val () = List.app emitRun runs
      val baseTr = [
        ("Size", PdfCos.Int sizeVal),
        ("Root", PdfCos.Ref trailerRoot)
      ]
      val tr1 =
        case trailerInfo of
          SOME r => baseTr @ [("Info", PdfCos.Ref r)]
        | NONE => baseTr
      val tr2 =
        case prevOpt of
          SOME p => tr1 @ [("Prev", PdfCos.Int p)]
        | NONE => tr1
    in
      PdfLex.bufPushString (b, "trailer\n");
      writeTrailerDict (b, tr2, idBytesOpt);
      PdfLex.bufPushString (b, "\nstartxref\n" ^ PdfLex.formatInt startXref ^ "\n%%EOF\n")
    end

  fun emitXrefStream (b : PdfLex.buf,
                      xrefObjNum : int,
                      sortedEntries : (int * xref_entry) list,
                      compressXref : bool,
                      trailerRoot : PdfCos.obj_ref,
                      trailerInfo : PdfCos.obj_ref option,
                      prevOpt : int option,
                      idBytesOpt : Word8Vector.vector option) : unit =
    let
      val startXref = PdfLex.bufLength b
      val allEntries =
        let
          fun insertSorted ([], x) = [x]
            | insertSorted ((k, v) :: rest, x as (xk, _)) =
                if xk < k then x :: (k, v) :: rest
                else if xk = k then x :: rest
                else (k, v) :: insertSorted (rest, x)
        in
          insertSorted (sortedEntries, (xrefObjNum, XrefInUse {offset = startXref, gen = 0}))
        end
      val sizeVal = xrefObjNum + 1
      val runs = groupContiguous allEntries

      (* Determine minimal big-endian widths w1 = 1, w2, w3 *)
      val (maxF2, maxF3) =
        List.foldl (fn ((_, e), (m2, m3)) =>
          case e of
            XrefFree {nextFree, gen} => (Int.max (m2, nextFree), Int.max (m3, gen))
          | XrefInUse {offset, gen} => (Int.max (m2, offset), Int.max (m3, gen))
          | XrefCompressed {objStmNum, index} => (Int.max (m2, objStmNum), Int.max (m3, index)))
          (0, 0) allEntries
      val w1 = 1
      val w2 = minByteWidth maxF2
      val w3 = minByteWidth maxF3
      val rowWidth = w1 + w2 + w3

      val rawBuf = PdfLex.mkBuf (List.length allEntries * rowWidth + 16)
      val () =
        List.app (fn (_, es) =>
          List.app (fn e =>
            case e of
              XrefFree {nextFree, gen} => (
                pushBEUint (rawBuf, w1, 0);
                pushBEUint (rawBuf, w2, nextFree);
                pushBEUint (rawBuf, w3, gen)
              )
            | XrefInUse {offset, gen} => (
                pushBEUint (rawBuf, w1, 1);
                pushBEUint (rawBuf, w2, offset);
                pushBEUint (rawBuf, w3, gen)
              )
            | XrefCompressed {objStmNum, index} => (
                pushBEUint (rawBuf, w1, 2);
                pushBEUint (rawBuf, w2, objStmNum);
                pushBEUint (rawBuf, w3, index)
              )) es) runs
      val rawXref = PdfLex.bufToVector rawBuf

      val (streamBytes, filterFields) =
        if compressXref then
          let
            val predParams : Predictor.params = {
              kind = Predictor.PngUp,
              columns = rowWidth,
              colors = 1,
              bitsPerComponent = 8
            }
            val enc = PdfFilter.flateEncode {level = Deflate.Default, predictor = SOME predParams} rawXref
            val dp = PdfCos.Dict [
              ("Predictor", PdfCos.Int 12),
              ("Columns", PdfCos.Int rowWidth)
            ]
          in
            (enc, [("Filter", PdfCos.Name "FlateDecode"), ("DecodeParms", dp)])
          end
        else
          (rawXref, [])

      val indexObjs =
        List.concat (List.map (fn (first, es) => [PdfCos.Int first, PdfCos.Int (List.length es)]) runs)
      val baseDict = [
        ("Type", PdfCos.Name "XRef"),
        ("Size", PdfCos.Int sizeVal),
        ("W", PdfCos.Array (Vector.fromList [PdfCos.Int w1, PdfCos.Int w2, PdfCos.Int w3])),
        ("Index", PdfCos.Array (Vector.fromList indexObjs)),
        ("Root", PdfCos.Ref trailerRoot)
      ]
      val d1 =
        case trailerInfo of
          SOME r => baseDict @ [("Info", PdfCos.Ref r)]
        | NONE => baseDict
      val d2 =
        case prevOpt of
          SOME p => d1 @ [("Prev", PdfCos.Int p)]
        | NONE => d1
      val d3 = d2 @ filterFields @ [("Length", PdfCos.Int (Word8Vector.length streamBytes))]
    in
      PdfLex.bufPushString (b, PdfLex.formatInt xrefObjNum ^ " 0 obj\n");
      writeTrailerDict (b, d3, idBytesOpt);
      PdfLex.bufPushString (b, "\nstream\n");
      PdfLex.bufPushVec (b, streamBytes);
      PdfLex.bufPushString (b, "\nendstream\nendobj\n");
      PdfLex.bufPushString (b, "startxref\n" ^ PdfLex.formatInt startXref ^ "\n%%EOF\n")
    end

  fun computeDeterministicId (bodyVec : Word8Vector.vector) : Word8Vector.vector =
    let
      val digestStr = Sha256.digest (Byte.bytesToString bodyVec)
    in
      Byte.stringToBytes (String.substring (digestStr, 0, 16))
    end

  (* ---- Full writer ---- *)

  fun writeFull (opts : write_full_options) : Word8Vector.vector =
    let
      val {
        versionMajor, versionMinor, useXrefStream, useObjectStreams,
        compressStreams, deterministicId, trailerRoot, trailerInfo, store
      } = opts
      val b = PdfLex.mkBuf 4096
      (* PDF header + binary marker comment per ISO 32000-2 section 7.5.2 *)
      val () = (
        PdfLex.bufPushString (b, "%PDF-" ^ PdfLex.formatInt versionMajor ^ "."
                                 ^ PdfLex.formatInt versionMinor ^ "\n%");
        PdfLex.bufPushIntByte (b, 0xE2);
        PdfLex.bufPushIntByte (b, 0xE3);
        PdfLex.bufPushIntByte (b, 0xE4);
        PdfLex.bufPushIntByte (b, 0xE5);
        PdfLex.bufPushIntByte (b, 0x0A)
      )

      val entries = PdfCosInternal.toEntries store
      val maxEntryNum =
        List.foldl (fn (({objNum, ...}, _), m) => Int.max (m, objNum)) 0 entries

      val xrefMapRef : xref_entry imap ref =
        ref (imapInsert (E, 0, XrefFree {nextFree = 0, gen = 65535}))
      val nextAuxNumRef : int ref = ref (maxEntryNum + 1)

      fun isStreamObj (PdfCos.Stream _) = true
        | isStreamObj _ = false

      val () =
        if useXrefStream andalso useObjectStreams then
          let
            val (directList, compList) =
              List.partition (fn (r, ob) => #gen r <> 0 orelse isStreamObj ob) entries
            val () =
              List.app (fn (r, ob) =>
                let
                  val ob' = maybeCompressStream (compressStreams, ob)
                  val off = writeIndirectObj (b, r, ob')
                in
                  xrefMapRef := imapInsert (!xrefMapRef, #objNum r,
                                            XrefInUse {offset = off, gen = #gen r})
                end) directList

            fun splitChunks ([], _) = []
              | splitChunks (xs, chunkSize) =
                  let
                    fun takeN (0, ys, acc) = (List.rev acc, ys)
                      | takeN (_, [], acc) = (List.rev acc, [])
                      | takeN (k, y :: ys, acc) = takeN (k - 1, ys, y :: acc)
                    val (chunk, rest) = takeN (chunkSize, xs, [])
                  in
                    chunk :: splitChunks (rest, chunkSize)
                  end

            fun emitObjStmChunk chunk =
              let
                val stmNum = !nextAuxNumRef
                val () = nextAuxNumRef := stmNum + 1
                val serialized =
                  List.map (fn (r, ob) => (#objNum r, PdfCos.serializeObject ob)) chunk
                val hdrBuf = PdfLex.mkBuf (List.length chunk * 12)
                val bodyBuf = PdfLex.mkBuf 256
                fun buildAll ([], _) = ()
                  | buildAll ((num, vec) :: rest, idx) =
                      let val relOff = PdfLex.bufLength bodyBuf
                      in
                        if idx > 0 then PdfLex.bufPushIntByte (hdrBuf, 0x20) else ();
                        PdfLex.bufPushString (hdrBuf, PdfLex.formatInt num ^ " " ^ PdfLex.formatInt relOff);
                        PdfLex.bufPushVec (bodyBuf, vec);
                        PdfLex.bufPushIntByte (bodyBuf, 0x0A);
                        xrefMapRef := imapInsert (!xrefMapRef, num,
                                                  XrefCompressed {objStmNum = stmNum, index = idx});
                        buildAll (rest, idx + 1)
                      end
                val () = buildAll (serialized, 0)
                val () = PdfLex.bufPushIntByte (hdrBuf, 0x0A)
                val firstOff = PdfLex.bufLength hdrBuf
                val combined = Word8Vector.concat [PdfLex.bufToVector hdrBuf, PdfLex.bufToVector bodyBuf]
                val (payload, filterEntry) =
                  if compressStreams then
                    (PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} combined,
                     [("Filter", PdfCos.Name "FlateDecode")])
                  else
                    (combined, [])
                val stmDict = [
                  ("Type", PdfCos.Name "ObjStm"),
                  ("N", PdfCos.Int (List.length chunk)),
                  ("First", PdfCos.Int firstOff)
                ] @ filterEntry @ [("Length", PdfCos.Int (Word8Vector.length payload))]
                val stmOff =
                  writeIndirectObj (b, {objNum = stmNum, gen = 0},
                                    PdfCos.Stream {dict = stmDict, rawData = payload})
              in
                xrefMapRef := imapInsert (!xrefMapRef, stmNum, XrefInUse {offset = stmOff, gen = 0})
              end
          in
            List.app emitObjStmChunk (splitChunks (compList, 100))
          end
        else
          List.app (fn (r, ob) =>
            let
              val ob' = maybeCompressStream (compressStreams, ob)
              val off = writeIndirectObj (b, r, ob')
            in
              xrefMapRef := imapInsert (!xrefMapRef, #objNum r,
                                        XrefInUse {offset = off, gen = #gen r})
            end) entries

      val idBytesOpt =
        if deterministicId then SOME (computeDeterministicId (PdfLex.bufToVector b))
        else NONE

      val sortedEntries =
        imapFoldr (fn (num, e, acc) => (num, e) :: acc) [] (!xrefMapRef)
    in
      if useXrefStream then
        let val xrefObjNum = !nextAuxNumRef
        in
          emitXrefStream (b, xrefObjNum, sortedEntries, compressStreams,
                          trailerRoot, trailerInfo, NONE, idBytesOpt)
        end
      else
        emitClassicXref (b, sortedEntries, !nextAuxNumRef,
                         trailerRoot, trailerInfo, NONE, idBytesOpt);
      PdfLex.bufToVector b
    end

  (* ---- Byte-preserving incremental update writer ---- *)

  fun writeIncremental (opts : write_incremental_options) : Word8Vector.vector =
    let
      val {
        original, origStartXref, origSize, useXrefStream,
        store, modifiedRefs, trailerRoot, trailerInfo
      } = opts
      val origLen = Word8Vector.length original
      val b = PdfLex.mkBuf (origLen + 1024)
      (* Preserve original bytes 100% verbatim as exact prefix *)
      val () = PdfLex.bufPushVec (b, original)
      val () =
        if origLen = 0 orelse byteAt (original, origLen - 1) <> 0x0A then
          PdfLex.bufPushIntByte (b, 0x0A)
        else ()

      (* Deduplicate & sort modifiedRefs by ascending objNum via AVL map *)
      val refMap =
        List.foldl (fn (r, m) => imapInsert (m, #objNum r, r)) E modifiedRefs
      val sortedRefs = imapFoldr (fn (_, r, acc) => r :: acc) [] refMap

      val deltaMapRef : xref_entry imap ref = ref E
      val maxNumRef : int ref = ref (Int.max (origSize - 1, 0))

      val () =
        List.app (fn r =>
          let
            val n = #objNum r
            val () = if n > !maxNumRef then maxNumRef := n else ()
          in
            case PdfCos.lookup (store, r) of
              SOME ob =>
                let val off = writeIndirectObj (b, r, ob)
                in
                  deltaMapRef := imapInsert (!deltaMapRef, n,
                                             XrefInUse {offset = off, gen = #gen r})
                end
            | NONE =>
                deltaMapRef := imapInsert (!deltaMapRef, n,
                                           XrefFree {nextFree = 0, gen = #gen r + 1})
          end) sortedRefs

      val newSize = Int.max (origSize, !maxNumRef + 1)
      val sortedDelta =
        imapFoldr (fn (num, e, acc) => (num, e) :: acc) [] (!deltaMapRef)
    in
      if useXrefStream then
        let val xrefObjNum = newSize
        in
          emitXrefStream (b, xrefObjNum, sortedDelta, true,
                          trailerRoot, trailerInfo, SOME origStartXref, NONE)
        end
      else
        emitClassicXref (b, sortedDelta, newSize,
                         trailerRoot, trailerInfo, SOME origStartXref, NONE);
      PdfLex.bufToVector b
    end
end
