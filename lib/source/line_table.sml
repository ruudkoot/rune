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
              if i < n - 1 andalso String.sub (src, i + 1) = #"\n" then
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
            val mid = hi - (hi - lo) div 2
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
            if next > toIdx then k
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

  fun hexByte (code : int) : string =
    "\\x" ^ String.implode [hexDigit (code div 16), hexDigit (code mod 16)] ^ ";"

  fun isC1Second (b : int) : bool = b >= 128 andalso b <= 159

  fun hasControl (s : string) : bool =
    let
      val n = String.size s
      fun go i =
        if i >= n then false
        else
          let
            val code = Char.ord (String.sub (s, i))
          in
            if code < 32 orelse code = 127 then true
            else if code = 194 andalso i < n - 1 andalso isC1Second (Char.ord (String.sub (s, i + 1))) then true
            else go (i + 1)
          end
    in
      go 0
    end

  fun escapeFileName (name : string) : string =
    if not (hasControl name) then name
    else
      let
        val n = String.size name
        fun flush (segStart, i, acc) =
          if i > segStart then String.substring (name, segStart, i - segStart) :: acc
          else acc
        fun go (i, segStart, acc) =
          if i >= n then
            String.concat (List.rev (flush (segStart, n, acc)))
          else
            let
              val code = Char.ord (String.sub (name, i))
            in
              if code < 32 orelse code = 127 then
                go (i + 1, i + 1, hexByte code :: flush (segStart, i, acc))
              else if code = 194 andalso i < n - 1 andalso isC1Second (Char.ord (String.sub (name, i + 1))) then
                let
                  val c1 = Char.ord (String.sub (name, i + 1))
                in
                  go (i + 2, i + 2, hexByte c1 :: flush (segStart, i, acc))
                end
              else
                go (i + 1, segStart, acc)
            end
      in
        go (0, 0, [])
      end
end
