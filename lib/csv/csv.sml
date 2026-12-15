(* Strict RFC 4180 CSV and TSV parser, serializer, streaming row fold,
   zero-copy byte-slice column scanner, and automatic column-type inference.

   Implements: CSV *)
structure Csv :> CSV =
struct
  datatype inferred_type =
      TInt
    | TInt64
    | TReal
    | TBool
    | TDate
    | TString

  type inferred_col = {
    name : string,
    colType : inferred_type,
    nullable : bool
  }

  type options = {
    delim : char,
    quote : char,
    hasHeader : bool,
    trimWhitespace : bool,
    missingTokens : string list,
    maxRows : int,
    maxFields : int,
    maxCellBytes : int
  }

  type table = {
    headers : string vector,
    rows : string vector vector
  }

  exception CsvError of string

  val defaultOptions : options = {
    delim = #",",
    quote = #"\"",
    hasHeader = true,
    trimWhitespace = false,
    missingTokens = ["", "NA", "N/A", "null", "NULL", "NaN"],
    maxRows = 5000000,
    maxFields = 4096,
    maxCellBytes = 1048576
  }

  val tsvOptions : options = {
    delim = #"\t",
    quote = #"\"",
    hasHeader = true,
    trimWhitespace = false,
    missingTokens = ["", "NA", "N/A", "null", "NULL", "NaN"],
    maxRows = 5000000,
    maxFields = 4096,
    maxCellBytes = 1048576
  }

  fun validateOptions (opts : options) : unit =
    let
      val delim = #delim opts
      val quote = #quote opts
    in
      if delim = quote then
        raise CsvError "CSV delimiter and quote character must be distinct"
      else if delim = #"\n" orelse delim = #"\r" then
        raise CsvError "CSV delimiter cannot be CR or LF"
      else if quote = #"\n" orelse quote = #"\r" then
        raise CsvError "CSV quote character cannot be CR or LF"
      else if #maxRows opts < 0 then
        raise CsvError "CSV maxRows must be non-negative"
      else if #maxFields opts < 1 then
        raise CsvError "CSV maxFields must be at least 1"
      else if #maxCellBytes opts < 0 then
        raise CsvError "CSV maxCellBytes must be non-negative"
      else
        ()
    end

  fun isSpaceNotDelim (delim : char, c : char) : bool =
    c <> delim andalso (c = #" " orelse c = #"\t")

  fun unescapeQuoted (text : string, contentStart : int, contentEnd : int, outBytes : int, quote : char) : string =
    if outBytes = 0 then
      ""
    else
      let
        val arr = CharArray.array (outBytes, #"\000")
        fun go (src, dst) =
          if src >= contentEnd then
            ()
          else
            let
              val c = String.sub (text, src)
            in
              CharArray.update (arr, dst, c);
              if c = quote then
                go (src + 2, dst + 1)
              else
                go (src + 1, dst + 1)
            end
      in
        go (contentStart, 0);
        CharArray.vector arr
      end

  fun scanSlicesCore
        (opts : options,
         onHeader : Substring.substring vector -> unit,
         stopAfter : int,
         f : int * Substring.substring vector * 'a -> 'a,
         init : 'a,
         text : string) : 'a =
    let
      val () = validateOptions opts
      val delim = #delim opts
      val quote = #quote opts
      val trim = #trimWhitespace opts
      val maxRows = #maxRows opts
      val maxFields = #maxFields opts
      val maxCellBytes = #maxCellBytes opts
      val n = String.size text
      val emptySub = Substring.full ""

      val rowArrRef = ref (Array.array (16, emptySub))
      val firstRowDoneRef = ref false

      fun putField (col : int, sl : Substring.substring) : unit =
        let
          val arr = !rowArrRef
          val cap = Array.length arr
        in
          if col < cap then
            Array.update (arr, col, sl)
          else
            let
              val newCap = Int.min (maxFields, Int.max (col + 1, cap * 2))
              val newArr = Array.array (newCap, emptySub)
            in
              Array.copy {src = arr, dst = newArr, di = 0};
              Array.update (newArr, col, sl);
              rowArrRef := newArr
            end
        end

      fun snapshotRow (ncols : int) : Substring.substring vector =
        let
          val arr = !rowArrRef
          val cap = Array.length arr
        in
          if not (!firstRowDoneRef) then
            let
              val vec = Vector.tabulate (ncols, fn i => Array.sub (arr, i))
            in
              firstRowDoneRef := true;
              if ncols <> cap andalso ncols > 0 then
                rowArrRef := Array.array (ncols, emptySub)
              else
                ();
              vec
            end
          else if ncols = cap then
            Array.vector arr
          else
            Vector.tabulate (ncols, fn i => Array.sub (arr, i))
        end

      fun skipLeadingWS p =
        if p < n andalso isSpaceNotDelim (delim, String.sub (text, p)) then
          skipLeadingWS (p + 1)
        else
          p

      fun trimTrailingWS (p0, p) =
        if p > p0 andalso isSpaceNotDelim (delim, String.sub (text, p - 1)) then
          trimTrailingWS (p0, p - 1)
        else
          p

      fun skipBlankLines p =
        if p >= n then
          p
        else
          let
            val c = String.sub (text, p)
          in
            if c = #"\n" then
              skipBlankLines (p + 1)
            else if c = #"\r" andalso p + 1 < n andalso String.sub (text, p + 1) = #"\n" then
              skipBlankLines (p + 2)
            else
              p
          end

      fun scanQuoted (p : int, contentStart : int, outBytes : int, hasEscaped : bool)
          : Substring.substring * bool * int =
        if p >= n then
          raise CsvError "unclosed quoted field"
        else
          let
            val c = String.sub (text, p)
          in
            if c = quote then
              if p + 1 < n andalso String.sub (text, p + 1) = quote then
                if outBytes >= maxCellBytes then
                  raise CsvError "CSV cell exceeds maxCellBytes"
                else
                  scanQuoted (p + 2, contentStart, outBytes + 1, true)
              else
                let
                  val contentEnd = p
                  val afterQuote = if trim then skipLeadingWS (p + 1) else p + 1
                  val (hasMore, nextPos) =
                    if afterQuote >= n then
                      (false, n)
                    else
                      let
                        val nc = String.sub (text, afterQuote)
                      in
                        if nc = delim then
                          (true, afterQuote + 1)
                        else if nc = #"\n" then
                          (false, afterQuote + 1)
                        else if nc = #"\r" andalso afterQuote + 1 < n andalso String.sub (text, afterQuote + 1) = #"\n" then
                          (false, afterQuote + 2)
                        else
                          raise CsvError "unexpected character after closing quote"
                      end
                  val slice =
                    if hasEscaped then
                      Substring.full (unescapeQuoted (text, contentStart, contentEnd, outBytes, quote))
                    else
                      Substring.substring (text, contentStart, contentEnd - contentStart)
                in
                  (slice, hasMore, nextPos)
                end
            else if outBytes >= maxCellBytes then
              raise CsvError "CSV cell exceeds maxCellBytes"
            else
              scanQuoted (p + 1, contentStart, outBytes + 1, hasEscaped)
          end

      fun scanUnquoted (p0 : int, p : int) : Substring.substring * bool * int =
        if p >= n then
          let
            val endPos = if trim then trimTrailingWS (p0, p) else p
            val len = endPos - p0
          in
            if len > maxCellBytes then
              raise CsvError "CSV cell exceeds maxCellBytes"
            else
              (Substring.substring (text, p0, len), false, n)
          end
        else
          let
            val c = String.sub (text, p)
          in
            if c = delim then
              let
                val endPos = if trim then trimTrailingWS (p0, p) else p
                val len = endPos - p0
              in
                if len > maxCellBytes then
                  raise CsvError "CSV cell exceeds maxCellBytes"
                else
                  (Substring.substring (text, p0, len), true, p + 1)
              end
            else if c = #"\n" then
              let
                val endPos = if trim then trimTrailingWS (p0, p) else p
                val len = endPos - p0
              in
                if len > maxCellBytes then
                  raise CsvError "CSV cell exceeds maxCellBytes"
                else
                  (Substring.substring (text, p0, len), false, p + 1)
              end
            else if c = #"\r" andalso p + 1 < n andalso String.sub (text, p + 1) = #"\n" then
              let
                val endPos = if trim then trimTrailingWS (p0, p) else p
                val len = endPos - p0
              in
                if len > maxCellBytes then
                  raise CsvError "CSV cell exceeds maxCellBytes"
                else
                  (Substring.substring (text, p0, len), false, p + 2)
              end
            else if c = quote then
              raise CsvError "unexpected quote character in unquoted field"
            else
              scanUnquoted (p0, p + 1)
          end

      fun scanRecord (pos : int, col : int) : int * int =
        if col >= maxFields then
          raise CsvError "CSV row exceeds maxFields"
        else
          let
            val p0 = if trim then skipLeadingWS pos else pos
            val (sl, hasMore, nextPos) =
              if p0 < n andalso String.sub (text, p0) = quote then
                scanQuoted (p0 + 1, p0 + 1, 0, false)
              else
                scanUnquoted (p0, p0)
          in
            putField (col, sl);
            if hasMore then
              scanRecord (nextPos, col + 1)
            else
              (col + 1, nextPos)
          end

      fun loopRows (pos : int, rowIdx : int, sawHeader : bool, acc : 'a) : 'a =
        let
          val p = skipBlankLines pos
        in
          if p >= n then
            acc
          else if sawHeader andalso stopAfter >= 0 andalso rowIdx >= stopAfter then
            acc
          else
            let
              val (ncols, nextPos) = scanRecord (p, 0)
              val rowVec = snapshotRow ncols
            in
              if not sawHeader then
                (onHeader rowVec;
                 loopRows (nextPos, 0, true, acc))
              else if rowIdx >= maxRows then
                raise CsvError "CSV exceeds maxRows"
              else
                let
                  val acc' = f (rowIdx, rowVec, acc)
                in
                  loopRows (nextPos, rowIdx + 1, true, acc')
                end
            end
        end
    in
      loopRows (0, 0, not (#hasHeader opts), init)
    end

  fun scanSlices opts f init text =
    scanSlicesCore (opts, fn _ => (), ~1, f, init, text)

  fun foldString opts f init text =
    let
      val headersRef = ref (Vector.fromList [])
      fun onHeader hdrs = headersRef := Vector.map Substring.string hdrs
      fun onRow (rowIdx, slices, acc) =
        f (!headersRef, rowIdx, Vector.map Substring.string slices, acc)
    in
      scanSlicesCore (opts, onHeader, ~1, onRow, init, text)
    end

  fun parseString opts text =
    let
      val headersRef = ref (Vector.fromList [])
      val rowsArr = DynArray.new (16, Vector.fromList [])
      fun onHeader hdrs = headersRef := Vector.map Substring.string hdrs
      fun onRow (_, slices, ()) =
        DynArray.push (rowsArr, Vector.map Substring.string slices)
      val () = scanSlicesCore (opts, onHeader, ~1, onRow, (), text)
    in
      {headers = !headersRef, rows = DynArray.toVector rowsArr}
    end

  datatype stream_state =
      LineStart
    | LineStartCR
    | FieldStart
    | InUnquoted
    | UnquotedCR
    | InQuoted
    | QuoteMaybeEnd
    | AfterQuoteWS
    | AfterQuoteCR

  fun foldFileCore
        (opts : options,
         onHeader : string vector -> unit,
         f : string vector * int * string vector * 'a -> 'a,
         init : 'a,
         path : string) : 'a =
    let
      val () = validateOptions opts
      val delim = #delim opts
      val quote = #quote opts
      val trim = #trimWhitespace opts
      val maxRows = #maxRows opts
      val maxFields = #maxFields opts
      val maxCellBytes = #maxCellBytes opts
      val rawUnquotedCap =
        if trim then
          let
            val dbl =
              if maxCellBytes > (valOf Int.maxInt - 1024) div 2 then
                valOf Int.maxInt
              else
                maxCellBytes * 2 + 1024
          in
            Int.max (dbl, 65536)
          end
        else
          maxCellBytes

      val strm = TextIO.openIn path
      val cellBuf = CharBuf.new 128
      val lastNonSpaceLen = ref 0
      val rowArr = DynArray.new (16, "")
      val headersRef = ref (Vector.fromList [])
      val sawHeaderRef = ref (not (#hasHeader opts))
      val rowIdxRef = ref 0
      val accRef = ref init

      fun pushQuotedChar c =
        if CharBuf.length cellBuf >= maxCellBytes then
          raise CsvError "CSV cell exceeds maxCellBytes"
        else
          CharBuf.pushChar (cellBuf, c)

      fun pushUnquotedChar c =
        let
          val curLen = CharBuf.length cellBuf
        in
          if curLen >= rawUnquotedCap then
            raise CsvError "CSV cell exceeds maxCellBytes"
          else
            (CharBuf.pushChar (cellBuf, c);
             if not trim orelse not (isSpaceNotDelim (delim, c)) then
               lastNonSpaceLen := curLen + 1
             else
               ())
        end

      fun pushCell s =
        if DynArray.length rowArr >= maxFields then
          raise CsvError "CSV row exceeds maxFields"
        else
          DynArray.push (rowArr, s)

      fun emitEmptyCell () = pushCell ""

      fun finalizeQuotedCell () =
        let
          val s = CharBuf.contents cellBuf
        in
          CharBuf.clear cellBuf;
          lastNonSpaceLen := 0;
          pushCell s
        end

      fun finalizeUnquotedCell () =
        let
          val rawLen = CharBuf.length cellBuf
          val keepLen = if trim then !lastNonSpaceLen else rawLen
        in
          if keepLen > maxCellBytes then
            raise CsvError "CSV cell exceeds maxCellBytes"
          else
            let
              val s =
                if keepLen = 0 then
                  ""
                else if keepLen = rawLen then
                  CharBuf.contents cellBuf
                else
                  String.substring (CharBuf.contents cellBuf, 0, keepLen)
            in
              CharBuf.clear cellBuf;
              lastNonSpaceLen := 0;
              pushCell s
            end
        end

      fun finishRecord () =
        let
          val rowVec = DynArray.toVector rowArr
        in
          DynArray.clear rowArr;
          if not (!sawHeaderRef) then
            (sawHeaderRef := true;
             headersRef := rowVec;
             onHeader rowVec)
          else
            let
              val r = !rowIdxRef
            in
              if r >= maxRows then
                raise CsvError "CSV exceeds maxRows"
              else
                (rowIdxRef := r + 1;
                 accRef := f (!headersRef, r, rowVec, !accRef))
            end
        end

      fun stepChar (st : stream_state, c : char) : stream_state =
        case st of
          LineStart =>
            if c = #"\n" then LineStart
            else if c = #"\r" then LineStartCR
            else stepChar (FieldStart, c)
        | LineStartCR =>
            if c = #"\n" then LineStart
            else (pushUnquotedChar #"\r"; stepChar (InUnquoted, c))
        | FieldStart =>
            if trim andalso isSpaceNotDelim (delim, c) then
              FieldStart
            else if c = quote then
              InQuoted
            else if c = delim then
              (emitEmptyCell (); FieldStart)
            else if c = #"\n" then
              (emitEmptyCell (); finishRecord (); LineStart)
            else if c = #"\r" then
              UnquotedCR
            else
              (pushUnquotedChar c; InUnquoted)
        | InUnquoted =>
            if c = quote then
              raise CsvError "unexpected quote character in unquoted field"
            else if c = delim then
              (finalizeUnquotedCell (); FieldStart)
            else if c = #"\n" then
              (finalizeUnquotedCell (); finishRecord (); LineStart)
            else if c = #"\r" then
              UnquotedCR
            else
              (pushUnquotedChar c; InUnquoted)
        | UnquotedCR =>
            if c = #"\n" then
              (finalizeUnquotedCell (); finishRecord (); LineStart)
            else
              (pushUnquotedChar #"\r"; stepChar (InUnquoted, c))
        | InQuoted =>
            if c = quote then
              QuoteMaybeEnd
            else
              (pushQuotedChar c; InQuoted)
        | QuoteMaybeEnd =>
            if c = quote then
              (pushQuotedChar quote; InQuoted)
            else if c = delim then
              (finalizeQuotedCell (); FieldStart)
            else if c = #"\n" then
              (finalizeQuotedCell (); finishRecord (); LineStart)
            else if c = #"\r" then
              AfterQuoteCR
            else if trim andalso isSpaceNotDelim (delim, c) then
              AfterQuoteWS
            else
              raise CsvError "unexpected character after closing quote"
        | AfterQuoteWS =>
            if c = delim then
              (finalizeQuotedCell (); FieldStart)
            else if c = #"\n" then
              (finalizeQuotedCell (); finishRecord (); LineStart)
            else if c = #"\r" then
              AfterQuoteCR
            else if isSpaceNotDelim (delim, c) then
              AfterQuoteWS
            else
              raise CsvError "unexpected character after closing quote"
        | AfterQuoteCR =>
            if c = #"\n" then
              (finalizeQuotedCell (); finishRecord (); LineStart)
            else
              raise CsvError "unexpected character after closing quote"

      fun finishEof (st : stream_state) : unit =
        case st of
          LineStart => ()
        | LineStartCR =>
            (pushUnquotedChar #"\r"; finalizeUnquotedCell (); finishRecord ())
        | FieldStart =>
            (emitEmptyCell (); finishRecord ())
        | InUnquoted =>
            (finalizeUnquotedCell (); finishRecord ())
        | UnquotedCR =>
            (pushUnquotedChar #"\r"; finalizeUnquotedCell (); finishRecord ())
        | InQuoted =>
            raise CsvError "unclosed quoted field"
        | QuoteMaybeEnd =>
            (finalizeQuotedCell (); finishRecord ())
        | AfterQuoteWS =>
            (finalizeQuotedCell (); finishRecord ())
        | AfterQuoteCR =>
            raise CsvError "unexpected character after closing quote"

      fun readLoop (st : stream_state) : unit =
        let
          val chunk = TextIO.inputN (strm, 65536)
          val clen = String.size chunk
        in
          if clen = 0 then
            finishEof st
          else
            let
              fun scanChunk (i, curState) =
                if i >= clen then
                  curState
                else
                  scanChunk (i + 1, stepChar (curState, String.sub (chunk, i)))
              val nextState = scanChunk (0, st)
            in
              readLoop nextState
            end
        end
    in
      (readLoop LineStart;
       TextIO.closeIn strm;
       !accRef)
      handle e => (TextIO.closeIn strm; raise e)
    end

  fun foldFile opts f init path =
    foldFileCore (opts, fn _ => (), f, init, path)

  fun parseFile opts path =
    let
      val headersRef = ref (Vector.fromList [])
      val rowsArr = DynArray.new (16, Vector.fromList [])
      fun onHeader hdrs = headersRef := hdrs
      fun onRow (_, _, row, ()) = DynArray.push (rowsArr, row)
      val () = foldFileCore (opts, onHeader, onRow, (), path)
    in
      {headers = !headersRef, rows = DynArray.toVector rowsArr}
    end

  fun isMissing (opts : options) (s : string) : bool =
    List.exists (fn tok => tok = s) (#missingTokens opts)

  fun sliceEqualsString (s : string, off : int, len : int, tok : string) : bool =
    if len <> String.size tok then
      false
    else
      let
        fun go i =
          if i >= len then true
          else if String.sub (s, off + i) = String.sub (tok, i) then go (i + 1)
          else false
      in
        go 0
      end

  fun isMissingSlice (opts : options) (ss : Substring.substring) : bool =
    let
      val (s, off, len) = Substring.base ss
    in
      List.exists (fn tok => sliceEqualsString (s, off, len, tok)) (#missingTokens opts)
    end

  fun isDigit c = c >= #"0" andalso c <= #"9"
  fun digitVal c = Char.ord c - 48

  fun isBoolSlice (s : string, off : int, len : int) : bool =
    if len = 4 then
      let
        val c0 = Char.toLower (String.sub (s, off))
        val c1 = Char.toLower (String.sub (s, off + 1))
        val c2 = Char.toLower (String.sub (s, off + 2))
        val c3 = Char.toLower (String.sub (s, off + 3))
      in
        c0 = #"t" andalso c1 = #"r" andalso c2 = #"u" andalso c3 = #"e"
      end
    else if len = 5 then
      let
        val c0 = Char.toLower (String.sub (s, off))
        val c1 = Char.toLower (String.sub (s, off + 1))
        val c2 = Char.toLower (String.sub (s, off + 2))
        val c3 = Char.toLower (String.sub (s, off + 3))
        val c4 = Char.toLower (String.sub (s, off + 4))
      in
        c0 = #"f" andalso c1 = #"a" andalso c2 = #"l" andalso c3 = #"s" andalso c4 = #"e"
      end
    else
      false

  fun parseDecIntSlice (s : string, off : int, len : int) : int option =
    let
      fun go (i, acc) =
        if i >= off + len then
          SOME acc
        else
          let
            val d = digitVal (String.sub (s, i))
          in
            go (i + 1, acc * 10 - d)
          end
    in
      (go (off, 0)) handle Overflow => NONE
    end

  fun isLeapYear (y : int) : bool =
    y mod 4 = 0 andalso (y mod 100 <> 0 orelse y mod 400 = 0)

  fun daysInMonth (y : int, m : int) : int =
    case m of
      1 => 31
    | 2 => if isLeapYear y then 29 else 28
    | 3 => 31
    | 4 => 30
    | 5 => 31
    | 6 => 30
    | 7 => 31
    | 8 => 31
    | 9 => 30
    | 10 => 31
    | 11 => 30
    | 12 => 31
    | _ => 0

  fun isDateSlice (s : string, off : int, len : int) : bool =
    if len <> 10 then
      false
    else if String.sub (s, off + 4) <> #"-" orelse String.sub (s, off + 7) <> #"-" then
      false
    else if not (isDigit (String.sub (s, off))
                 andalso isDigit (String.sub (s, off + 1))
                 andalso isDigit (String.sub (s, off + 2))
                 andalso isDigit (String.sub (s, off + 3))
                 andalso isDigit (String.sub (s, off + 5))
                 andalso isDigit (String.sub (s, off + 6))
                 andalso isDigit (String.sub (s, off + 8))
                 andalso isDigit (String.sub (s, off + 9))) then
      false
    else
      let
        val y =
          digitVal (String.sub (s, off)) * 1000
          + digitVal (String.sub (s, off + 1)) * 100
          + digitVal (String.sub (s, off + 2)) * 10
          + digitVal (String.sub (s, off + 3))
        val m = digitVal (String.sub (s, off + 5)) * 10 + digitVal (String.sub (s, off + 6))
        val d = digitVal (String.sub (s, off + 8)) * 10 + digitVal (String.sub (s, off + 9))
      in
        m >= 1 andalso m <= 12 andalso d >= 1 andalso d <= daysInMonth (y, m)
      end

  fun fitsInt (s : string, start : int, finish : int, neg : bool) : bool =
    let
      fun go (i, acc) =
        if i >= finish then
          if neg then true else (ignore (~acc); true)
        else
          go (i + 1, acc * 10 - digitVal (String.sub (s, i)))
    in
      go (start, 0) handle Overflow => false
    end

  fun fitsInt64 (s : string, start : int, finish : int, neg : bool) : bool =
    let
      val ten = Int64.fromInt 10
      fun go (i, acc : Int64.int) =
        if i >= finish then
          if neg then true else (ignore (Int64.~ acc); true)
        else
          go (i + 1, Int64.- (Int64.* (acc, ten), Int64.fromInt (digitVal (String.sub (s, i)))))
    in
      go (start, Int64.fromInt 0) handle Overflow => false
    end

  fun classifyNumericSlice (s : string, off : int, len : int) : inferred_type =
    if len = 0 then
      TString
    else
      let
        val finish = off + len
        val c0 = String.sub (s, off)
        val (neg, start) =
          if c0 = #"-" then (true, off + 1)
          else if c0 = #"+" then (false, off + 1)
          else (false, off)
      in
        if start >= finish then
          TString
        else
          let
            fun scanDigits (i, cnt) =
              if i < finish andalso isDigit (String.sub (s, i)) then
                scanDigits (i + 1, cnt + 1)
              else
                (i, cnt)
            val (i1, intDigits) = scanDigits (start, 0)
          in
            if i1 = finish then
              (* Pure integer digits with optional sign. *)
              if intDigits = 0 then TString
              else if fitsInt (s, start, finish, neg) then TInt
              else if fitsInt64 (s, start, finish, neg) then TInt64
              else TReal
            else
              let
                val (i2, fracDigits) =
                  if i1 < finish andalso String.sub (s, i1) = #"." then
                    scanDigits (i1 + 1, 0)
                  else
                    (i1, 0)
              in
                if intDigits = 0 andalso fracDigits = 0 then
                  TString
                else if i2 = finish then
                  TReal
                else
                  let
                    val ec = String.sub (s, i2)
                  in
                    if ec <> #"e" andalso ec <> #"E" then
                      TString
                    else
                      let
                        val eStart = i2 + 1
                      in
                        if eStart >= finish then
                          TString
                        else
                          let
                            val ec1 = String.sub (s, eStart)
                            val eDigitsStart =
                              if ec1 = #"+" orelse ec1 = #"-" then eStart + 1
                              else eStart
                            val (i3, expDigits) = scanDigits (eDigitsStart, 0)
                          in
                            if i3 = finish andalso expDigits > 0 then TReal else TString
                          end
                      end
                  end
              end
          end
      end

  fun classifySlice (ss : Substring.substring) : inferred_type =
    let
      val (s, off, len) = Substring.base ss
    in
      if len = 0 then
        TString
      else if isBoolSlice (s, off, len) then
        TBool
      else if isDateSlice (s, off, len) then
        TDate
      else
        classifyNumericSlice (s, off, len)
    end

  fun widenType (t1 : inferred_type, t2 : inferred_type) : inferred_type =
    case (t1, t2) of
      (TInt, TInt) => TInt
    | (TInt, TInt64) => TInt64
    | (TInt64, TInt) => TInt64
    | (TInt64, TInt64) => TInt64
    | (TInt, TReal) => TReal
    | (TReal, TInt) => TReal
    | (TInt64, TReal) => TReal
    | (TReal, TInt64) => TReal
    | (TReal, TReal) => TReal
    | (TBool, TBool) => TBool
    | (TDate, TDate) => TDate
    | _ => TString

  fun inferSchema {options : options, sampleRows : int} (text : string) : inferred_col list =
    if sampleRows < 0 then
      raise CsvError "CSV sampleRows must be non-negative"
    else
      let
        type col_acc = {name : string, ty : inferred_type option ref, nullable : bool ref}
        fun mkCol name initNullable : col_acc =
          {name = name, ty = ref NONE, nullable = ref initNullable}
        val colsArr = DynArray.new (16, mkCol "" false)
        val sawAnyRow = ref false

        fun ensureCols (n : int, hadPriorRows : bool) : unit =
          let
            val cur = DynArray.length colsArr
            fun add i =
              if i >= n then ()
              else (DynArray.push (colsArr, mkCol ("col_" ^ Int.toString i) hadPriorRows); add (i + 1))
          in
            if n > cur then add cur else ()
          end

        fun onHeader (hdrSlices : Substring.substring vector) : unit =
          let
            val n = Vector.length hdrSlices
            fun add i =
              if i >= n then ()
              else (DynArray.push (colsArr, mkCol (Substring.string (Vector.sub (hdrSlices, i))) false);
                    add (i + 1))
          in
            add 0
          end

        fun onRow (rowIdx : int, slices : Substring.substring vector, ()) : unit =
          let
            val ncols = Vector.length slices
            val hadPrior = !sawAnyRow orelse #hasHeader options
            val () = sawAnyRow := true
            val () = ensureCols (ncols, hadPrior)
            val totalCols = DynArray.length colsArr
            fun updatePresent i =
              if i >= ncols then ()
              else
                let
                  val {ty, nullable, ...} = DynArray.sub (colsArr, i)
                  val cell = Vector.sub (slices, i)
                in
                  if isMissingSlice options cell then
                    nullable := true
                  else
                    let
                      val ct = classifySlice cell
                    in
                      case !ty of
                        NONE => ty := SOME ct
                      | SOME prev => ty := SOME (widenType (prev, ct))
                    end;
                  updatePresent (i + 1)
                end
            fun markMissingTail i =
              if i >= totalCols then ()
              else
                let
                  val {nullable, ...} = DynArray.sub (colsArr, i)
                in
                  nullable := true;
                  markMissingTail (i + 1)
                end
          in
            ignore rowIdx;
            updatePresent 0;
            markMissingTail ncols
          end

        val () = scanSlicesCore (options, onHeader, sampleRows, onRow, (), text)
      in
        List.map
          (fn {name, ty, nullable} =>
             {name = name,
              colType = case !ty of SOME t => t | NONE => TString,
              nullable = !nullable})
          (DynArray.toList colsArr)
      end

  fun needsQuoting (opts : options, isSingleCol : bool, s : string) : bool =
    let
      val delim = #delim opts
      val quote = #quote opts
      val trim = #trimWhitespace opts
      val n = String.size s
    in
      if n = 0 then
        isSingleCol
      else if trim andalso (isSpaceNotDelim (delim, String.sub (s, 0))
                            orelse isSpaceNotDelim (delim, String.sub (s, n - 1))) then
        true
      else
        let
          fun scan i =
            if i >= n then false
            else
              let
                val c = String.sub (s, i)
              in
                if c = delim orelse c = quote orelse c = #"\r" orelse c = #"\n" then
                  true
                else
                  scan (i + 1)
              end
        in
          scan 0
        end
    end

  fun writeCell (buf : CharBuf.t, opts : options, isSingleCol : bool, s : string) : unit =
    if needsQuoting (opts, isSingleCol, s) then
      let
        val quote = #quote opts
        val n = String.size s
        fun writeBody i =
          if i >= n then ()
          else
            let
              val c = String.sub (s, i)
            in
              CharBuf.pushChar (buf, c);
              if c = quote then CharBuf.pushChar (buf, quote) else ();
              writeBody (i + 1)
            end
      in
        CharBuf.pushChar (buf, quote);
        writeBody 0;
        CharBuf.pushChar (buf, quote)
      end
    else
      CharBuf.pushString (buf, s)

  fun writeRow (buf : CharBuf.t, opts : options, row : string vector) : unit =
    let
      val delim = #delim opts
      val n = Vector.length row
      val isSingleCol = n = 1
      fun go i =
        if i >= n then ()
        else
          (if i > 0 then CharBuf.pushChar (buf, delim) else ();
           writeCell (buf, opts, isSingleCol, Vector.sub (row, i));
           go (i + 1))
    in
      go 0;
      CharBuf.pushString (buf, "\r\n")
    end

  fun toString (opts : options) ({headers, rows} : table) : string =
    let
      val () = validateOptions opts
      val buf = CharBuf.new 256
      val () =
        if #hasHeader opts andalso Vector.length headers > 0 then
          writeRow (buf, opts, headers)
        else
          ()
      val nrows = Vector.length rows
      fun go i =
        if i >= nrows then ()
        else (writeRow (buf, opts, Vector.sub (rows, i)); go (i + 1))
    in
      go 0;
      CharBuf.contents buf
    end

  fun toFile (opts : options) (path : string) ({headers, rows} : table) : unit =
    let
      val () = validateOptions opts
      val strm = TextIO.openOut path
      val buf = CharBuf.new 4096
      fun flushIfLarge () =
        if CharBuf.length buf >= 65536 then
          (TextIO.output (strm, CharBuf.contents buf);
           CharBuf.clear buf)
        else
          ()
      val nrows = Vector.length rows
      fun go i =
        if i >= nrows then ()
        else (writeRow (buf, opts, Vector.sub (rows, i)); flushIfLarge (); go (i + 1))
    in
      (if #hasHeader opts andalso Vector.length headers > 0 then
         writeRow (buf, opts, headers)
       else
         ();
       go 0;
       if CharBuf.length buf > 0 then
         TextIO.output (strm, CharBuf.contents buf)
       else
         ();
       TextIO.closeOut strm)
      handle e => (TextIO.closeOut strm; raise e)
    end
end
