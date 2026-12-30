(* PDF COS object store, PDFDocEncoding / UTF-8 / UTF-16BE text string codecs,
   and internal store metadata accessors for PdfXref, Pdf, and PdfEdit. *)

(* Unexported internal module opaquely sealing `store` while exposing rich
   internal store operations to `PdfXref` and higher layers of `lib/pdf`. *)
structure PdfCosInternal :>
sig
  type store

  type orig_info = {
    origStartXref : int,
    origSize : int,
    wasXrefStream : bool,
    headerOffset : int
  }

  val emptyStore : store
  val lookup : store * PdfLex.obj_ref -> PdfLex.obj option
  val lookupByNum : store * int -> (PdfLex.obj_ref * PdfLex.obj) option
  val resolve : store * PdfLex.obj -> PdfLex.obj
  val resolveMax : int -> store * PdfLex.obj -> PdfLex.obj
  val alloc : store * PdfLex.obj -> store * PdfLex.obj_ref
  val update : store * PdfLex.obj_ref * PdfLex.obj -> store
  val remove : store * PdfLex.obj_ref -> store
  val objectRefs : store -> PdfLex.obj_ref list

  val nextObjNum : store -> int
  val objectCount : store -> int
  val setOrigInfo : store * orig_info option -> store
  val getOrigInfo : store -> orig_info option
  val dirtyRefs : store -> PdfLex.obj_ref list
  val removedObjNums : store -> int list
  val removedRefs : store -> PdfLex.obj_ref list
  val markClean : store -> store
  val insertWithRef : store * PdfLex.obj_ref * PdfLex.obj -> store
  val fromEntriesWithMeta : {
    entries : (PdfLex.obj_ref * PdfLex.obj) list,
    nextNum : int,
    origInfo : orig_info option
  } -> store
  val iterEntries : (PdfLex.obj_ref * PdfLex.obj -> unit) -> store -> unit
  val foldEntries : (PdfLex.obj_ref * PdfLex.obj * 'a -> 'a) -> 'a -> store -> 'a
  val toEntries : store -> (PdfLex.obj_ref * PdfLex.obj) list
  val filterEntries : (PdfLex.obj_ref * PdfLex.obj -> bool) -> store -> store

  val pdfDocDecode : Word8Vector.vector -> string
  val encodeUtf8TextString : string -> Word8Vector.vector
  val encodeUtf16BeTextString : string -> Word8Vector.vector
  val decodeTextString : Word8Vector.vector -> string
end =
struct
  type orig_info = {
    origStartXref : int,
    origSize : int,
    wasXrefStream : bool,
    headerOffset : int
  }

  (* ---- Store representation ---- *)

  type store = {
    entries : (int * PdfLex.obj) IntMap.map,
    nextNum : int,
    dirty : IntSet.set,
    removed : int IntMap.map,
    origInfo : orig_info option
  }

  val emptyStore : store = {
    entries = IntMap.empty,
    nextNum = 1,
    dirty = IntSet.empty,
    removed = IntMap.empty,
    origInfo = NONE
  }

  fun lookup ({entries, ...} : store, {objNum, gen} : PdfLex.obj_ref) : PdfLex.obj option =
    case IntMap.find (entries, objNum) of
      SOME (g, ob) => if g = gen then SOME ob else NONE
    | NONE => NONE

  fun lookupByNum ({entries, ...} : store, objNum : int) : (PdfLex.obj_ref * PdfLex.obj) option =
    case IntMap.find (entries, objNum) of
      SOME (g, ob) => SOME ({objNum = objNum, gen = g}, ob)
    | NONE => NONE

  fun resolveMax (limit : int) (st : store, ob : PdfLex.obj) : PdfLex.obj =
    if limit < 0 then
      PdfLex.fail PdfLex.CyclicReference NONE "maximum reference resolution depth exceeded"
    else
      let
        fun go (visited : IntSet.set, depth : int, cur : PdfLex.obj) : PdfLex.obj =
          case cur of
            PdfLex.Ref r =>
              if IntSet.member (visited, #objNum r) then
                PdfLex.fail PdfLex.CyclicReference NONE
                  ("cyclic indirect reference " ^ PdfLex.formatInt (#objNum r)
                   ^ " " ^ PdfLex.formatInt (#gen r) ^ " R")
              else if depth >= limit then
                PdfLex.fail PdfLex.CyclicReference NONE
                  "indirect reference resolution depth limit exceeded"
              else
                (case lookup (st, r) of
                   NONE => PdfLex.Null
                 | SOME target => go (IntSet.add (visited, #objNum r), depth + 1, target))
          | other => other
      in
        go (IntSet.empty, 0, ob)
      end

  fun resolve (st : store, ob : PdfLex.obj) : PdfLex.obj =
    resolveMax 64 (st, ob)

  fun alloc ({entries, nextNum, dirty, removed, origInfo} : store, ob : PdfLex.obj)
      : store * PdfLex.obj_ref =
    if nextNum <= 0 orelse nextNum > PdfLex.maxSafeObjNum then
      PdfLex.fail PdfLex.LimitExceeded NONE "PDF object number space exhausted"
    else
      let
        val r : PdfLex.obj_ref = {objNum = nextNum, gen = 0}
        val st' : store = {
          entries = IntMap.insert (entries, nextNum, (0, ob)),
          nextNum = nextNum + 1,
          dirty = IntSet.add (dirty, nextNum),
          removed = IntMap.remove (removed, nextNum),
          origInfo = origInfo
        }
      in
        (st', r)
      end

  fun update ({entries, nextNum, dirty, removed, origInfo} : store,
              {objNum, gen} : PdfLex.obj_ref, ob : PdfLex.obj) : store =
    if objNum <= 0 orelse gen < 0 orelse objNum > PdfLex.maxSafeObjNum then
      PdfLex.fail PdfLex.SyntaxError NONE "invalid PDF object reference (objNum <= 0, gen < 0, or overflow)"
    else
      {
        entries = IntMap.insert (entries, objNum, (gen, ob)),
        nextNum = Int.max (nextNum, objNum + 1),
        dirty = IntSet.add (dirty, objNum),
        removed = IntMap.remove (removed, objNum),
        origInfo = origInfo
      }

  fun remove (st as {entries, nextNum, dirty, removed, origInfo} : store,
              {objNum, gen} : PdfLex.obj_ref) : store =
    case IntMap.find (entries, objNum) of
      SOME (g, _) =>
        if g = gen then
          {
            entries = IntMap.remove (entries, objNum),
            nextNum = nextNum,
            dirty = IntSet.remove (dirty, objNum),
            removed = IntMap.insert (removed, objNum, g),
            origInfo = origInfo
          }
        else st
    | NONE => st

  fun objectRefs ({entries, ...} : store) : PdfLex.obj_ref list =
    IntMap.foldri (fn (num, (g, _), acc) => {objNum = num, gen = g} :: acc) [] entries

  fun nextObjNum ({nextNum, ...} : store) : int = nextNum

  fun objectCount ({entries, ...} : store) : int = IntMap.size entries

  fun setOrigInfo ({entries, nextNum, dirty, removed, ...} : store, info : orig_info option) : store =
    {entries = entries, nextNum = nextNum, dirty = dirty, removed = removed, origInfo = info}

  fun getOrigInfo ({origInfo, ...} : store) : orig_info option = origInfo

  fun dirtyRefs ({entries, dirty, ...} : store) : PdfLex.obj_ref list =
    IntSet.foldr (fn (num, acc) =>
      case IntMap.find (entries, num) of
        SOME (g, _) => {objNum = num, gen = g} :: acc
      | NONE => acc) [] dirty

  fun removedObjNums ({removed, ...} : store) : int list =
    IntMap.keys removed

  fun removedRefs ({removed, ...} : store) : PdfLex.obj_ref list =
    IntMap.foldri (fn (num, g, acc) => {objNum = num, gen = g} :: acc) [] removed

  fun markClean ({entries, nextNum, origInfo, ...} : store) : store =
    {entries = entries, nextNum = nextNum, dirty = IntSet.empty, removed = IntMap.empty, origInfo = origInfo}

  fun insertWithRef ({entries, nextNum, dirty, removed, origInfo} : store,
                     {objNum, gen} : PdfLex.obj_ref, ob : PdfLex.obj) : store =
    if objNum <= 0 orelse gen < 0 orelse objNum > PdfLex.maxSafeObjNum then
      PdfLex.fail PdfLex.SyntaxError NONE "invalid PDF object reference (objNum <= 0, gen < 0, or overflow)"
    else
      {
        entries = IntMap.insert (entries, objNum, (gen, ob)),
        nextNum = Int.max (nextNum, objNum + 1),
        dirty = dirty,
        removed = IntMap.remove (removed, objNum),
        origInfo = origInfo
      }

  fun fromEntriesWithMeta {entries = listEntries, nextNum, origInfo} : store =
    let
      val safeInit = Int.min (PdfLex.maxSafeObjNum, Int.max (1, nextNum))
      val (tree, maxN) =
        List.foldl (fn (({objNum, gen}, ob), (t, m)) =>
          if objNum <= 0 orelse gen < 0 orelse objNum > PdfLex.maxSafeObjNum then
            PdfLex.fail PdfLex.SyntaxError NONE "invalid PDF object reference in store"
          else
            (IntMap.insert (t, objNum, (gen, ob)), Int.max (m, objNum + 1)))
          (IntMap.empty, safeInit) listEntries
    in
      {
        entries = tree,
        nextNum = maxN,
        dirty = IntSet.empty,
        removed = IntMap.empty,
        origInfo = origInfo
      }
    end

  fun iterEntries (f : PdfLex.obj_ref * PdfLex.obj -> unit) ({entries, ...} : store) : unit =
    IntMap.appi (fn (num, (g, ob)) => f ({objNum = num, gen = g}, ob)) entries

  fun foldEntries (f : PdfLex.obj_ref * PdfLex.obj * 'a -> 'a) (init : 'a) ({entries, ...} : store) : 'a =
    IntMap.foldli (fn (num, (g, ob), acc) => f ({objNum = num, gen = g}, ob, acc)) init entries

  fun toEntries ({entries, ...} : store) : (PdfLex.obj_ref * PdfLex.obj) list =
    IntMap.foldri (fn (num, (g, ob), acc) => ({objNum = num, gen = g}, ob) :: acc) [] entries

  fun filterEntries (pred : PdfLex.obj_ref * PdfLex.obj -> bool)
      ({entries, nextNum, dirty, removed, origInfo} : store) : store =
    let
      val (entries', removed') =
        IntMap.foldli (fn (num, (g, ob), (t, rem)) =>
          if pred ({objNum = num, gen = g}, ob) then
            (IntMap.insert (t, num, (g, ob)), rem)
          else
            (t, IntMap.insert (rem, num, g)))
          (IntMap.empty, removed) entries
      val dirty' = IntSet.filter (fn num => IntMap.member (entries', num)) dirty
    in
      {
        entries = entries',
        nextNum = nextNum,
        dirty = dirty',
        removed = removed',
        origInfo = origInfo
      }
    end

  (* ---- Full 256-entry PDFDocEncoding table (ISO 32000-2 Annex D.2 Table D.2) ---- *)

  val pdfDocTable : int Vector.vector =
    Vector.tabulate (256, fn b =>
      if b < 0x18 then b
      else if b <= 0x1F then
        (case b of
           0x18 => 0x02D8 (* BREVE *)
         | 0x19 => 0x02C7 (* CARON *)
         | 0x1A => 0x02C6 (* MODIFIER LETTER CIRCUMFLEX ACCENT *)
         | 0x1B => 0x02D9 (* DOT ABOVE *)
         | 0x1C => 0x02DD (* DOUBLE ACUTE ACCENT *)
         | 0x1D => 0x02DB (* OGONEK *)
         | 0x1E => 0x02DA (* RING ABOVE *)
         | _    => 0x02DC (* SMALL TILDE *))
      else if b <= 0x7E then b
      else if b = 0x7F then 0xFFFD
      else if b <= 0x9F then
        (case b of
           0x80 => 0x2022 (* BULLET *)
         | 0x81 => 0x2020 (* DAGGER *)
         | 0x82 => 0x2021 (* DOUBLE DAGGER *)
         | 0x83 => 0x2026 (* HORIZONTAL ELLIPSIS *)
         | 0x84 => 0x2014 (* EM DASH *)
         | 0x85 => 0x2013 (* EN DASH *)
         | 0x86 => 0x0192 (* LATIN SMALL LETTER F WITH HOOK *)
         | 0x87 => 0x2044 (* FRACTION SLASH *)
         | 0x88 => 0x2039 (* SINGLE LEFT-POINTING ANGLE QUOTATION MARK *)
         | 0x89 => 0x203A (* SINGLE RIGHT-POINTING ANGLE QUOTATION MARK *)
         | 0x8A => 0x2212 (* MINUS SIGN *)
         | 0x8B => 0x2030 (* PER MILLE SIGN *)
         | 0x8C => 0x201E (* DOUBLE LOW-9 QUOTATION MARK *)
         | 0x8D => 0x201C (* LEFT DOUBLE QUOTATION MARK *)
         | 0x8E => 0x201D (* RIGHT DOUBLE QUOTATION MARK *)
         | 0x8F => 0x2018 (* LEFT SINGLE QUOTATION MARK *)
         | 0x90 => 0x2019 (* RIGHT SINGLE QUOTATION MARK *)
         | 0x91 => 0x201A (* SINGLE LOW-9 QUOTATION MARK *)
         | 0x92 => 0x2122 (* TRADE MARK SIGN *)
         | 0x93 => 0xFB01 (* LATIN SMALL LIGATURE FI *)
         | 0x94 => 0xFB02 (* LATIN SMALL LIGATURE FL *)
         | 0x95 => 0x0141 (* LATIN CAPITAL LETTER L WITH STROKE *)
         | 0x96 => 0x0152 (* LATIN CAPITAL LIGATURE OE *)
         | 0x97 => 0x0160 (* LATIN CAPITAL LETTER S WITH CARON *)
         | 0x98 => 0x0178 (* LATIN CAPITAL LETTER Y WITH DIAERESIS *)
         | 0x99 => 0x017D (* LATIN CAPITAL LETTER Z WITH CARON *)
         | 0x9A => 0x0131 (* LATIN SMALL LETTER DOTLESS I *)
         | 0x9B => 0x0142 (* LATIN SMALL LETTER L WITH STROKE *)
         | 0x9C => 0x0153 (* LATIN SMALL LIGATURE OE *)
         | 0x9D => 0x0161 (* LATIN SMALL LETTER S WITH CARON *)
         | 0x9E => 0x017E (* LATIN SMALL LETTER Z WITH CARON *)
         | _    => 0xFFFD (* 0x9F undefined *))
      else if b = 0xA0 then 0x20AC (* EURO SIGN *)
      else if b = 0xAD then 0xFFFD (* 0xAD undefined *)
      else b)

  fun pdfDocDecode (v : Word8Vector.vector) : string =
    let
      val n = Word8Vector.length v
      val b = PdfLex.mkBuf n
      fun loop i =
        if i >= n then ()
        else
          let
            val code = Word8.toInt (Word8Vector.sub (v, i))
            val cp = Vector.sub (pdfDocTable, code)
          in
            if cp < 0x80 then PdfLex.bufPushIntByte (b, cp)
            else PdfLex.bufPushString (b, Utf8.encode cp);
            loop (i + 1)
          end
    in
      loop 0;
      Byte.bytesToString (PdfLex.bufToVector b)
    end

  fun encodeUtf8TextString (s : string) : Word8Vector.vector =
    if not (Utf8.isValid s) then
      PdfLex.fail PdfLex.SyntaxError NONE "invalid UTF-8 string for PDF text string"
    else
      Word8Vector.concat [
        Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF],
        Byte.stringToBytes s
      ]

  fun encodeUtf16BeTextString (s : string) : Word8Vector.vector =
    Encoding.encodeString (Encoding.Utf16, s)
    handle Encoding.EncodingError {offset, message, ...} =>
      PdfLex.fail PdfLex.SyntaxError (SOME offset) ("UTF-16BE text encoding failed: " ^ message)

  fun decodeTextString (v : Word8Vector.vector) : string =
    let
      val n = Word8Vector.length v
      fun sliceFrom k =
        Word8VectorSlice.vector (Word8VectorSlice.slice (v, k, NONE))
    in
      if n >= 3
         andalso Word8Vector.sub (v, 0) = 0wxEF
         andalso Word8Vector.sub (v, 1) = 0wxBB
         andalso Word8Vector.sub (v, 2) = 0wxBF
      then
        (Encoding.decodeBytes (Encoding.Utf8, sliceFrom 3)
         handle Encoding.EncodingError {offset, message, ...} =>
           PdfLex.fail PdfLex.SyntaxError (SOME (offset + 3))
             ("UTF-8 PDF text string decode failed: " ^ message))
      else if n >= 2
              andalso Word8Vector.sub (v, 0) = 0wxFE
              andalso Word8Vector.sub (v, 1) = 0wxFF
      then
        (Encoding.decodeBytes (Encoding.Utf16BE, sliceFrom 2)
         handle Encoding.EncodingError {offset, message, ...} =>
           PdfLex.fail PdfLex.SyntaxError (SOME (offset + 2))
             ("UTF-16BE PDF text string decode failed: " ^ message))
      else if n >= 2
              andalso Word8Vector.sub (v, 0) = 0wxFF
              andalso Word8Vector.sub (v, 1) = 0wxFE
      then
        (Encoding.decodeBytes (Encoding.Utf16LE, sliceFrom 2)
         handle Encoding.EncodingError {offset, message, ...} =>
           PdfLex.fail PdfLex.SyntaxError (SOME (offset + 2))
             ("UTF-16LE PDF text string decode failed: " ^ message))
      else
        pdfDocDecode v
    end
end

(* Implements: PDF_COS *)
structure PdfCos : PDF_COS =
struct
  type obj_ref = PdfLex.obj_ref
  datatype obj = datatype PdfLex.obj
  type store = PdfCosInternal.store
  datatype error_code = datatype PdfLex.error_code
  exception PdfError = PdfLex.PdfError

  val emptyStore = PdfCosInternal.emptyStore
  val lookup = PdfCosInternal.lookup
  val resolve = PdfCosInternal.resolve
  val resolveMax = PdfCosInternal.resolveMax
  val alloc = PdfCosInternal.alloc
  val update = PdfCosInternal.update
  val remove = PdfCosInternal.remove
  val objectRefs = PdfCosInternal.objectRefs

  val dictGet = PdfLex.dictGet
  val dictSet = PdfLex.dictSet
  val dictRemove = PdfLex.dictRemove

  fun asInt (Int n) = SOME n
    | asInt _ = NONE

  fun asReal (Real r) = SOME r
    | asReal (Int n) = SOME (Real.fromInt n)
    | asReal _ = NONE

  fun asName (Name s) = SOME s
    | asName _ = NONE

  fun asStr (Str v) = SOME v
    | asStr _ = NONE

  fun asArray (Array a) = SOME a
    | asArray _ = NONE

  fun asDict (Dict d) = SOME d
    | asDict _ = NONE

  val formatReal = PdfLex.formatReal
  val encodeUtf8TextString = PdfCosInternal.encodeUtf8TextString
  val encodeUtf16BeTextString = PdfCosInternal.encodeUtf16BeTextString
  val decodeTextString = PdfCosInternal.decodeTextString
  val parseSingleObject = PdfLex.parseSingleObject
  val serializeObject = PdfLex.serializeObject
end
