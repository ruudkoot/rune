(* Growable mutable CharArray-backed string builder with optional capacity cap.

   Implements: CHAR_BUF *)
structure CharBuf :> CHAR_BUF =
struct
  type t = {data : CharArray.array ref, len : int ref, maxLen : int}

  exception CapacityExceeded

  fun make (initial : int, limit : int) : t =
    let
      val cap = Int.min (limit, Int.max (0, initial))
    in
      {data = ref (CharArray.array (cap, #"\000")), len = ref 0, maxLen = limit}
    end

  fun new (initialCap : int) : t = make (initialCap, CharArray.maxLen)

  fun newBounded {initial : int, maxLen : int} : t =
    if maxLen < 0 orelse initial < 0 then
      raise Domain
    else
      make (initial, Int.min (maxLen, CharArray.maxLen))

  fun length ({len, ...} : t) : int = !len

  fun isEmpty ({len, ...} : t) : bool = !len = 0

  fun sub ({data, len, ...} : t, i : int) : char =
    if i < 0 orelse i >= !len then raise Subscript
    else CharArray.sub (!data, i)

  fun ensure ({data, len, maxLen} : t, minCap : int) : unit =
    if minCap <= 0 then
      ()
    else if minCap > maxLen then
      raise CapacityExceeded
    else
      let
        val arr = !data
        val cur = CharArray.length arr
      in
        if minCap <= cur then
          ()
        else
          let
            val n = !len
            val doubled =
              if cur = 0 then 16
              else if cur <= maxLen div 2 then cur * 2
              else maxLen
            val newCap = Int.min (maxLen, Int.max (minCap, doubled))
            val newArr = CharArray.array (newCap, #"\000")
          in
            CharArraySlice.copy
              {src = CharArraySlice.slice (arr, 0, SOME n), dst = newArr, di = 0};
            data := newArr
          end
      end

  fun reserve (b as {len, maxLen, ...} : t, extra : int) : unit =
    if extra <= 0 then
      ()
    else
      let
        val n = !len
      in
        if extra > maxLen - n then
          raise CapacityExceeded
        else
          ensure (b, n + extra)
      end

  fun pushChar (b as {data, len, ...} : t, c : char) : unit =
    let
      val n = !len
      val arr = !data
    in
      if n < CharArray.length arr then
        (CharArray.update (arr, n, c); len := n + 1)
      else
        (reserve (b, 1); CharArray.update (!data, n, c); len := n + 1)
    end

  fun pushString (b as {data, len, ...} : t, s : string) : unit =
    let
      val slen = String.size s
    in
      if slen = 0 then
        ()
      else
        (reserve (b, slen);
         CharArray.copyVec {src = s, dst = !data, di = !len};
         len := !len + slen)
    end

  fun pushSubstring (b as {data, len, ...} : t, ss : Substring.substring) : unit =
    let
      val (s, i, slen) = Substring.base ss
    in
      if slen = 0 then
        ()
      else
        (reserve (b, slen);
         CharArraySlice.copyVec
           {src = CharVectorSlice.slice (s, i, SOME slen), dst = !data, di = !len};
         len := !len + slen)
    end

  fun truncate ({len, ...} : t, n : int) : unit =
    if n <= 0 then len := 0
    else if n < !len then len := n
    else ()

  fun clear ({len, ...} : t) : unit = len := 0

  fun toString ({data, len, ...} : t) : string =
    CharArraySlice.vector (CharArraySlice.slice (!data, 0, SOME (!len)))
end
