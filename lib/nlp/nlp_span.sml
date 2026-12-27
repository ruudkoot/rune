(* Lossless 0-based UTF-8 byte spans and O(log n) checkpointed offset mapping
   (docs/plans/lib/nlp.md, M3).

   Implements: NLP_SPAN *)
structure NlpSpan :> NLP_SPAN =
struct
  type byte_span = {
    startByte : int,
    endByte : int
  }

  type char_span = {
    startChar : int,
    endChar : int
  }

  type checkpoint = {
    byteOff : int,
    charOff : int,
    utf16Off : int,
    line : int,
    col : int
  }

  type offset_map = {
    text : string,
    byteLen : int,
    charLen : int,
    utf16Len : int,
    checkpoints : checkpoint vector
  }

  val checkpointStride = 64

  fun byteSpan (lo : int, hi : int) : byte_span =
    if lo < 0 orelse hi < lo then
      NlpError.fail (
        NlpError.Format,
        "invalid byte_span [" ^ Int.toString lo ^ ", " ^ Int.toString hi ^ ")"
      )
    else
      {startByte = lo, endByte = hi}

  fun charSpan (lo : int, hi : int) : char_span =
    if lo < 0 orelse hi < lo then
      NlpError.fail (
        NlpError.Format,
        "invalid char_span [" ^ Int.toString lo ^ ", " ^ Int.toString hi ^ ")"
      )
    else
      {startChar = lo, endChar = hi}

  fun buildOffsetMap (s : string) : offset_map =
    let
      val n = String.size s
      val cp0 : checkpoint = {
        byteOff = 0,
        charOff = 0,
        utf16Off = 0,
        line = 1,
        col = 1
      }
      fun scan (i, charOff, utf16Off, line, col, since, acc) =
        if i >= n then
          {
            text = s,
            byteLen = n,
            charLen = charOff,
            utf16Len = utf16Off,
            checkpoints = Vector.fromList (List.rev acc)
          }
        else
          let
            val (since', acc') =
              if since >= checkpointStride then
                (0, {byteOff = i, charOff = charOff, utf16Off = utf16Off,
                     line = line, col = col} :: acc)
              else
                (since, acc)
            val (code, w) = Utf8.next (s, i)
            val u16 = if code >= 0x10000 then 2 else 1
            val (line', col') =
              if code = 10 then (line + 1, 1)
              else if code = 13 then
                if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then
                  (line, col + 1)
                else
                  (line + 1, 1)
              else (line, col + 1)
          in
            scan (i + w, charOff + 1, utf16Off + u16, line', col', since' + 1, acc')
          end
    in
      scan (0, 0, 0, 1, 1, 0, [cp0])
    end

  fun byteLength (om : offset_map) : int = #byteLen om
  fun charLength (om : offset_map) : int = #charLen om
  fun utf16Length (om : offset_map) : int = #utf16Len om

  fun slice (s : string, sp : byte_span) : string =
    let
      val lo = #startByte sp
      val hi = #endByte sp
      val n = String.size s
    in
      if lo < 0 orelse hi < lo orelse hi > n then raise Subscript
      else String.substring (s, lo, hi - lo)
    end

  (* Finds the greatest checkpoint index i such that pred (checkpoints[i]) is true. *)
  fun findCheckpoint (pred : checkpoint -> bool) (cps : checkpoint vector) : checkpoint =
    let
      val count = Vector.length cps
      val idx = BinarySearch.partitionPoint (fn i => pred (Vector.sub (cps, i))) (0, count)
      val best = if idx <= 0 then 0 else idx - 1
    in
      Vector.sub (cps, best)
    end

  fun byteToChar (om : offset_map, byteOff : int) : int =
    if byteOff < 0 orelse byteOff > #byteLen om then raise Subscript
    else
      let
        val cp = findCheckpoint (fn c => #byteOff c <= byteOff) (#checkpoints om)
        val s = #text om
        fun go (i, c) =
          if i >= byteOff then c
          else
            let
              val (_, w) = Utf8.next (s, i)
            in
              if i + w > byteOff then c else go (i + w, c + 1)
            end
      in
        go (#byteOff cp, #charOff cp)
      end

  fun charToByte (om : offset_map, charOff : int) : int =
    if charOff < 0 orelse charOff > #charLen om then raise Subscript
    else
      let
        val cp = findCheckpoint (fn c => #charOff c <= charOff) (#checkpoints om)
        val s = #text om
        fun go (i, rem) =
          if rem <= 0 then i
          else
            let
              val (_, w) = Utf8.next (s, i)
            in
              go (i + w, rem - 1)
            end
      in
        go (#byteOff cp, charOff - #charOff cp)
      end

  fun byteToUtf16 (om : offset_map, byteOff : int) : int =
    if byteOff < 0 orelse byteOff > #byteLen om then raise Subscript
    else
      let
        val cp = findCheckpoint (fn c => #byteOff c <= byteOff) (#checkpoints om)
        val s = #text om
        fun go (i, u) =
          if i >= byteOff then u
          else
            let
              val (code, w) = Utf8.next (s, i)
              val step = if code >= 0x10000 then 2 else 1
            in
              if i + w > byteOff then u else go (i + w, u + step)
            end
      in
        go (#byteOff cp, #utf16Off cp)
      end

  fun utf16ToByte (om : offset_map, utf16Off : int) : int =
    if utf16Off < 0 orelse utf16Off > #utf16Len om then raise Subscript
    else
      let
        val cp = findCheckpoint (fn c => #utf16Off c <= utf16Off) (#checkpoints om)
        val s = #text om
        fun go (i, u) =
          if u >= utf16Off then i
          else
            let
              val (code, w) = Utf8.next (s, i)
              val step = if code >= 0x10000 then 2 else 1
            in
              if u + step > utf16Off then i else go (i + w, u + step)
            end
      in
        go (#byteOff cp, #utf16Off cp)
      end

  fun byteToLineCol (om : offset_map, byteOff : int) : {line : int, col : int} =
    if byteOff < 0 orelse byteOff > #byteLen om then raise Subscript
    else
      let
        val cp = findCheckpoint (fn c => #byteOff c <= byteOff) (#checkpoints om)
        val s = #text om
        val n = #byteLen om
        fun go (i, line, col) =
          if i >= byteOff then {line = line, col = col}
          else
            let
              val (code, w) = Utf8.next (s, i)
            in
              if i + w > byteOff then {line = line, col = col}
              else if code = 10 then go (i + w, line + 1, 1)
              else if code = 13 then
                if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then
                  go (i + w, line, col + 1)
                else
                  go (i + w, line + 1, 1)
              else go (i + w, line, col + 1)
            end
      in
        go (#byteOff cp, #line cp, #col cp)
      end

  fun byteToSourcePos (om : offset_map, byteOff : int) : SourcePos.pos =
    let
      val {line, col} = byteToLineCol (om, byteOff)
    in
      {
        byteOffset = IntInf.fromInt byteOff,
        bitOffset = 0,
        line = line,
        column = col
      }
    end

  fun byteToSourceSpan (om : offset_map, source : string option, sp : byte_span) : SourcePos.span =
    let
      val lo = #startByte sp
      val hi = #endByte sp
    in
      if lo < 0 orelse hi < lo orelse hi > #byteLen om then raise Subscript
      else
        {
          source = source,
          startPos = byteToSourcePos (om, lo),
          endPos = byteToSourcePos (om, hi)
        }
    end

  fun byteSpanToCharSpan (om : offset_map, sp : byte_span) : char_span =
    let
      val lo = #startByte sp
      val hi = #endByte sp
    in
      if lo < 0 orelse hi < lo orelse hi > #byteLen om then raise Subscript
      else {startChar = byteToChar (om, lo), endChar = byteToChar (om, hi)}
    end

  fun charSpanToByteSpan (om : offset_map, sp : char_span) : byte_span =
    let
      val lo = #startChar sp
      val hi = #endChar sp
    in
      if lo < 0 orelse hi < lo orelse hi > #charLen om then raise Subscript
      else {startByte = charToByte (om, lo), endByte = charToByte (om, hi)}
    end
end
