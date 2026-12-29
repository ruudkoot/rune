(* ISO/IEC 29500-2 section 9.2 OPC Part URI normalization and Annex C pieces
   (docs/plans/lib/ooxml.md, M2).

   Implements: OPC_URI *)
structure OpcUri :> OPC_URI =
struct
  type part_name = string

  type piece_info = {
    part : part_name,
    index : int,
    isLast : bool
  }

  exception InvalidPartName of string

  fun hexVal c =
    let val o' = Char.ord c
    in
      if o' >= Char.ord #"0" andalso o' <= Char.ord #"9" then SOME (o' - Char.ord #"0")
      else if o' >= Char.ord #"a" andalso o' <= Char.ord #"f" then SOME (10 + o' - Char.ord #"a")
      else if o' >= Char.ord #"A" andalso o' <= Char.ord #"F" then SOME (10 + o' - Char.ord #"A")
      else NONE
    end

  fun upperHex n =
    let
      val digits = "0123456789ABCDEF"
    in
      String.implode [#"%", String.sub (digits, n div 16), String.sub (digits, n mod 16)]
    end

  fun isSubDelim c =
    c = #"!" orelse c = #"$" orelse c = #"&" orelse c = #"'" orelse c = #"("
    orelse c = #")" orelse c = #"*" orelse c = #"+" orelse c = #"," orelse c = #";"
    orelse c = #"="

  (* RFC 3986 pchar without '%' plus '[' ']' allowed for OPC [Content_Types].xml
     and Annex C [N].piece names. *)
  fun isAllowedSegChar c =
    Uri.isUnreserved c orelse isSubDelim c orelse c = #":" orelse c = #"@"
    orelse c = #"[" orelse c = #"]"

  fun normalizeSegment (seg : string) : string =
    let
      val n = String.size seg
      val () =
        if n = 0 then raise InvalidPartName "empty segment in OPC part name"
        else if seg = "." orelse seg = ".." then
          raise InvalidPartName ("dot segment '" ^ seg ^ "' is forbidden in OPC part name")
        else if String.sub (seg, n - 1) = #"." then
          raise InvalidPartName ("segment '" ^ seg ^ "' may not end with '.'")
        else ()
      val outRev = ref ([] : string list)
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (seg, i)
          in
            if c = #"\\" orelse c = #"?" orelse c = #"#" then
              raise InvalidPartName ("illegal character '" ^ String.str c ^ "' in OPC part name")
            else if c = #"%" then
              if i + 2 >= n then raise InvalidPartName "truncated percent-escape in OPC part name"
              else
                (case (hexVal (String.sub (seg, i + 1)), hexVal (String.sub (seg, i + 2))) of
                   (SOME hi, SOME lo) =>
                     let
                       val b = hi * 16 + lo
                       val ch = Char.chr b
                     in
                       if b = 0x2F orelse b = 0x5C then
                         raise InvalidPartName "percent-encoded slash is forbidden in OPC part name"
                       else if b < 0x20 orelse b = 0x7F then
                         raise InvalidPartName "percent-encoded control character is forbidden in OPC part name"
                       else if Uri.isUnreserved ch then
                         (outRev := String.str ch :: !outRev; loop (i + 3))
                       else
                         (outRev := upperHex b :: !outRev; loop (i + 3))
                     end
                 | _ => raise InvalidPartName "invalid hex digits in percent-escape")
            else
              let val ord = Char.ord c
              in
                if ord < 0x20 orelse ord = 0x7F then
                  raise InvalidPartName "control character is forbidden in OPC part name"
                else if ord >= 0x80 then
                  (outRev := upperHex ord :: !outRev; loop (i + 1))
                else if isAllowedSegChar c then
                  (outRev := String.str c :: !outRev; loop (i + 1))
                else
                  (outRev := upperHex ord :: !outRev; loop (i + 1))
              end
          end
      val () = loop 0
      val norm = String.concat (List.rev (!outRev))
      val nlen = String.size norm
    in
      if nlen = 0 orelse norm = "." orelse norm = ".." orelse String.sub (norm, nlen - 1) = #"." then
        raise InvalidPartName ("normalized segment '" ^ norm ^ "' is invalid")
      else norm
    end

  fun parse (raw : string) : part_name =
    let
      val n = String.size raw
      val () =
        if n = 0 then raise InvalidPartName "empty OPC part name"
        else if String.sub (raw, n - 1) = #"/" then
          raise InvalidPartName ("OPC part name '" ^ raw ^ "' may not end with '/'")
        else ()
      val stripped =
        if String.sub (raw, 0) = #"/" then String.extract (raw, 1, NONE) else raw
      val () =
        if String.size stripped = 0 then raise InvalidPartName "OPC part name cannot be '/'"
        else ()
      val segs = String.fields (fn c => c = #"/") stripped
      val normSegs = List.map normalizeSegment segs
    in
      "/" ^ String.concatWith "/" normSegs
    end

  fun fromZipEntry (s : string) : part_name =
    if String.size s > 0 andalso String.sub (s, 0) = #"/" then
      raise InvalidPartName ("ZIP entry name '" ^ s ^ "' must not begin with '/'")
    else parse s

  fun toString (p : part_name) = p

  fun toZipEntry (p : part_name) =
    if String.size p > 0 andalso String.sub (p, 0) = #"/" then String.extract (p, 1, NONE) else p

  fun canonicalKey (p : part_name) = Ascii.toLower p

  fun equal (a, b) = canonicalKey a = canonicalKey b

  fun compare (a, b) = String.compare (canonicalKey a, canonicalKey b)

  fun lastSlashIdx (s : string) : int =
    let
      fun go i = if i < 0 then 0 else if String.sub (s, i) = #"/" then i else go (i - 1)
    in go (String.size s - 1) end

  fun directory (p : part_name) : string =
    let val idx = lastSlashIdx p
    in String.substring (p, 0, idx + 1) end

  fun fileName (p : part_name) : string =
    let val idx = lastSlashIdx p
    in String.extract (p, idx + 1, NONE) end

  fun extension (p : part_name) : string option =
    let
      val fname = fileName p
      val n = String.size fname
      fun findDot i =
        if i < 0 then NONE
        else if String.sub (fname, i) = #"." then
          if i + 1 < n then SOME (Ascii.toLower (String.extract (fname, i + 1, NONE)))
          else NONE
        else findDot (i - 1)
    in findDot (n - 1) end

  val packageRelsPart : part_name = "/_rels/.rels"
  val contentTypesPart : part_name = "/[Content_Types].xml"

  fun relsPartFor (p : part_name) : part_name =
    parse (directory p ^ "_rels/" ^ fileName p ^ ".rels")

  fun isRelsPart (p : part_name) : bool =
    let
      val k = canonicalKey p
    in
      if k = "/_rels/.rels" then true
      else
        let
          val dir = directory k
          val fname = fileName k
        in
          String.isSuffix "/_rels/" dir
          andalso String.isSuffix ".rels" fname
          andalso fname <> ".rels"
        end
    end

  fun preNormalizeTargetSeg (seg : string) : string =
    let
      val n = String.size seg
      val outRev = ref ([] : string list)
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (seg, i)
          in
            if c = #"\\" orelse c = #"?" orelse c = #"#" then
              raise InvalidPartName ("illegal character '" ^ String.str c ^ "' in OPC relationship target")
            else if c = #"%" then
              if i + 2 >= n then raise InvalidPartName "truncated percent-escape in OPC relationship target"
              else
                (case (hexVal (String.sub (seg, i + 1)), hexVal (String.sub (seg, i + 2))) of
                   (SOME hi, SOME lo) =>
                     let
                       val b = hi * 16 + lo
                       val ch = Char.chr b
                     in
                       if b = 0x2F orelse b = 0x5C then
                         raise InvalidPartName "percent-encoded slash is forbidden in OPC relationship target"
                       else if b < 0x20 orelse b = 0x7F then
                         raise InvalidPartName "percent-encoded control character is forbidden in OPC relationship target"
                       else if Uri.isUnreserved ch then
                         (outRev := String.str ch :: !outRev; loop (i + 3))
                       else
                         (outRev := upperHex b :: !outRev; loop (i + 3))
                     end
                 | _ => raise InvalidPartName "invalid hex digits in percent-escape")
            else
              let val ord = Char.ord c
              in
                if ord < 0x20 orelse ord = 0x7F then
                  raise InvalidPartName "control character is forbidden in OPC relationship target"
                else (outRev := String.str c :: !outRev; loop (i + 1))
              end
          end
      val () = loop 0
    in
      String.concat (List.rev (!outRev))
    end

  fun resolveTarget {sourcePart : part_name option, target : string} : part_name =
    let
      val () = if String.size target = 0 then raise InvalidPartName "empty relationship target" else ()
      val cleanTarget =
        let
          val n = String.size target
          fun stripHash i =
            if i >= n then target
            else
              let val c = String.sub (target, i)
              in if c = #"#" orelse c = #"?" then String.substring (target, 0, i) else stripHash (i + 1) end
        in
          stripHash 0
        end
      val cn = String.size cleanTarget
      val () =
        if cn = 0 then
          raise InvalidPartName ("relationship target '" ^ target ^ "' has empty path")
        else if CharVector.exists (fn c => c = #"\\") cleanTarget then
          raise InvalidPartName ("backslash is forbidden in OPC relationship target '" ^ target ^ "'")
        else if String.isSubstring "//" cleanTarget then
          raise InvalidPartName ("empty segment ('//') is forbidden in OPC relationship target '" ^ target ^ "'")
        else if String.sub (cleanTarget, cn - 1) = #"/" then
          raise InvalidPartName ("OPC relationship target '" ^ target ^ "' may not end with '/'")
        else ()
      val isRootRel = String.sub (cleanTarget, 0) = #"/"
      val () =
        if not isRootRel then
          let
            fun hasColonInFirstSeg i =
              if i >= cn then false
              else
                let val c = String.sub (cleanTarget, i)
                in
                  if c = #"/" then false
                  else if c = #":" then true
                  else hasColonInFirstSeg (i + 1)
                end
          in
            if hasColonInFirstSeg 0 then
              raise InvalidPartName ("internal relationship target '" ^ target ^ "' may not contain a URI scheme")
            else ()
          end
        else ()
      val baseDir =
        case sourcePart of
          NONE => "/"
        | SOME p => directory p
      val combined =
        if isRootRel then cleanTarget
        else baseDir ^ cleanTarget
      val rawSegs = String.fields (fn c => c = #"/") (String.extract (combined, 1, NONE))
      val normRawSegs = List.map preNormalizeTargetSeg rawSegs
      fun resolveSegs ([], acc) = List.rev acc
        | resolveSegs ("" :: _, _) =
            raise InvalidPartName ("empty segment in relationship target '" ^ target ^ "'")
        | resolveSegs ("." :: rest, acc) = resolveSegs (rest, acc)
        | resolveSegs (".." :: _, []) =
            raise InvalidPartName ("relationship target '" ^ target ^ "' escapes package root")
        | resolveSegs (".." :: rest, _ :: acc) = resolveSegs (rest, acc)
        | resolveSegs (seg :: rest, acc) = resolveSegs (rest, seg :: acc)
      val finalSegs = resolveSegs (normRawSegs, [])
    in
      case finalSegs of
        [] => raise InvalidPartName ("relationship target '" ^ target ^ "' resolves to package root")
      | _ => parse ("/" ^ String.concatWith "/" finalSegs)
    end

  fun relativeTarget {sourcePart : part_name option, targetPart : part_name} : string =
    let
      val srcDir =
        case sourcePart of
          NONE => []
        | SOME p =>
            let val d = directory p
            in
              if d = "/" then []
              else String.fields (fn c => c = #"/") (String.substring (d, 1, String.size d - 2))
            end
      val dstSegs = String.fields (fn c => c = #"/") (toZipEntry targetPart)
      val dstDir = List.take (dstSegs, length dstSegs - 1)
      val dstFile = List.last dstSegs
      fun dropCommon (x :: xs, y :: ys) =
            if Ascii.toLower x = Ascii.toLower y then dropCommon (xs, ys)
            else (x :: xs, y :: ys)
        | dropCommon pair = pair
      val (remSrc, remDst) = dropCommon (srcDir, dstDir)
      val ups = List.tabulate (length remSrc, fn _ => "..")
    in
      String.concatWith "/" (ups @ remDst @ [dstFile])
    end

  val maxPieceIndex = 10000000

  fun parseAllDigits (s : string) : int option =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then SOME acc
        else
          let val c = String.sub (s, i)
          in
            if c >= #"0" andalso c <= #"9" then
              let val d = Char.ord c - Char.ord #"0"
              in
                if acc > (maxPieceIndex - d) div 10 then NONE
                else go (i + 1, acc * 10 + d)
              end
            else NONE
          end
    in
      if n = 0 orelse (n > 1 andalso String.sub (s, 0) = #"0") then NONE
      else go (0, 0)
    end

  fun parsePiece (zipEntry : string) : piece_info option =
    if String.size zipEntry = 0
       orelse String.sub (zipEntry, 0) = #"/"
       orelse CharVector.exists (fn c => c = #"\\") zipEntry
    then NONE
    else
      let
        val segs = String.fields (fn c => c = #"/") zipEntry
      in
        if length segs < 2 then NONE
        else
          let
            val lastSeg = List.last segs
            val lowLast = Ascii.toLower lastSeg
            val dirSegs = List.take (segs, length segs - 1)
            fun extractIdx suffix isLast =
              if String.size lowLast >= String.size suffix + 2
                 andalso String.sub (lowLast, 0) = #"["
                 andalso String.isSuffix suffix lowLast
              then
                let
                  val numStr = String.substring (lowLast, 1, String.size lowLast - 1 - String.size suffix)
                in
                  case parseAllDigits numStr of
                    SOME idx =>
                      (let val p = fromZipEntry (String.concatWith "/" dirSegs)
                       in SOME {part = p, index = idx, isLast = isLast} end
                       handle InvalidPartName _ => NONE)
                  | NONE => NONE
                end
              else NONE
          in
            case extractIdx "].last.piece" true of
              SOME info => SOME info
            | NONE => extractIdx "].piece" false
          end
      end

  fun formatPiece ({part, index, isLast} : piece_info) : string =
    toZipEntry part ^ "/[" ^ Int.toString index ^ (if isLast then "].last.piece" else "].piece")

  fun checkPrefixShadowing (parts : part_name list) : (part_name * part_name) list =
    let
      val byKey =
        List.foldl
          (fn (p, m) =>
            let val k = canonicalKey p
            in
              case StringMap.find (m, k) of
                SOME _ => m
              | NONE => StringMap.insert (m, k, p)
            end)
          StringMap.empty parts
      fun properPrefixes (k : string) : string list =
        let
          val n = String.size k
          fun scan (i, acc) =
            if i >= n then List.rev acc
            else if String.sub (k, i) = #"/" andalso i > 0 then
              scan (i + 1, String.substring (k, 0, i) :: acc)
            else scan (i + 1, acc)
        in scan (1, []) end
      val pairsRev =
        List.foldl
          (fn (p2, acc) =>
            let val k2 = canonicalKey p2
            in
              List.foldl
                (fn (pref, a) =>
                  case StringMap.find (byKey, pref) of
                    SOME p1 => (p1, p2) :: a
                  | NONE => a)
                acc (properPrefixes k2)
            end)
          [] parts
    in
      List.rev pairsRev
    end
end
