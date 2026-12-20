(* Precomputed line-start offset index for O(log lines) source location lookup.

   Implements: LINE_TABLE *)
structure LineTable :> LINE_TABLE =
struct
  type t = {
    src : string,
    len : int,
    starts : int vector
  }

  fun build (src : string) : t =
    let
      val n = String.size src
      fun scan (i : int, acc : int list) : int vector =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let
            val c = String.sub (src, i)
          in
            if c = #"\n" then
              scan (i + 1, (i + 1) :: acc)
            else if c = #"\r" then
              if i + 1 < n andalso String.sub (src, i + 1) = #"\n" then
                scan (i + 2, (i + 2) :: acc)
              else
                scan (i + 1, (i + 1) :: acc)
            else
              scan (i + 1, acc)
          end
    in
      {src = src, len = n, starts = scan (0, [0])}
    end

  fun lineCount (tbl : t) : int = Vector.length (#starts tbl)

  fun clampOffset (tbl : t, byteOffset : int) : int =
    if byteOffset <= 0 then 0
    else if byteOffset >= #len tbl then #len tbl
    else byteOffset

  fun findLine (tbl : t, byteOffset : int) : int * int * int =
    let
      val off = clampOffset (tbl, byteOffset)
      val starts = #starts tbl
      fun search (lo : int, hi : int) : int =
        if lo >= hi then lo
        else
          let
            val mid = lo + (hi - lo + 1) div 2
          in
            if Vector.sub (starts, mid) <= off then search (mid, hi)
            else search (lo, mid - 1)
          end
      val idx = search (0, Vector.length starts - 1)
    in
      (idx + 1, Vector.sub (starts, idx), off)
    end

  fun lineCol (tbl : t, byteOffset : int) : int * int =
    let
      val (line, lineStart, off) = findLine (tbl, byteOffset)
    in
      (line, (off - lineStart) + 1)
    end

  fun countUtf8Scalars (src : string, fromIdx : int, toIdx : int) : int =
    let
      fun go (i : int, k : int) : int =
        if i >= toIdx then k
        else if Char.ord (String.sub (src, i)) < 128 then
          go (i + 1, k + 1)
        else
          let
            val (_, w) = Utf8.next (src, i)
            val next = i + w
          in
            if next >= toIdx then k + 1
            else go (next, k + 1)
          end
    in
      go (fromIdx, 0)
    end

  fun utf8Col (tbl : t, byteOffset : int) : int * int =
    let
      val (line, lineStart, off) = findLine (tbl, byteOffset)
      val col = 1 + countUtf8Scalars (#src tbl, lineStart, off)
    in
      (line, col)
    end

  fun posAt (tbl : t, byteOffset : int) : SourcePos.pos =
    let
      val (line, lineStart, off) = findLine (tbl, byteOffset)
      val col = 1 + countUtf8Scalars (#src tbl, lineStart, off)
    in
      {byteOffset = IntInf.fromInt off, bitOffset = 0, line = line, column = col}
    end

  fun spanOf (tbl : t, source : string option, startByte : int, endByte : int) : SourcePos.span =
    let
      val sOff = clampOffset (tbl, startByte)
      val eOff = Int.max (sOff, clampOffset (tbl, endByte))
    in
      {source = source, startPos = posAt (tbl, sOff), endPos = posAt (tbl, eOff)}
    end

  fun hexDigit (n : int) : char =
    if n < 10 then Char.chr (48 + n) else Char.chr (87 + n)

  fun escapeFileName (name : string) : string =
    String.translate
      (fn c =>
        let
          val code = Char.ord c
        in
          if code < 32 orelse code = 127 then
            "\\x" ^ String.implode [hexDigit (code div 16), hexDigit (code mod 16)] ^ ";"
          else
            String.str c
        end)
      name
end
