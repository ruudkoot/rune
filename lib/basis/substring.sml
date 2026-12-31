(* Substring: pieces of strings, taken apart and searched without a copy: a
   string, a start index and a length.

   Implements: SUBSTRING where type string = string where type char =
   Char.char *)
structure Substring :> SUBSTRING where type string = string where type char = Char.char =
struct
  type char = char
  type string = string
  (* CharVectorSlice.slice is this type; CharVectorSlice is built on Substring
     and not the other way round, so that TextIO, which needs substrings, does
     not pull in the functors of the monomorphic sequences. *)
  datatype substring = SS of string * int * int

  local
    val charAt = _prim "string_sub" : string * int -> char
  in
    fun base (SS t) = t
    fun string (SS (s, i, n)) = substring (s, i, n)
    fun size (SS (_, _, n)) = n
    fun isEmpty (SS (_, _, n)) = n = 0

    (* The checks are written so that they cannot overflow: n > size s - i,
       not i + n > size s. *)
    fun extract (s, i, NONE) =
        let val len = String.size s
        in if i < 0 orelse i > len then raise Subscript else SS (s, i, len - i) end
      | extract (s, i, SOME n) =
        let val len = String.size s
        in if i < 0 orelse n < 0 orelse i > len orelse n > len - i then raise Subscript else SS (s, i, n) end
    fun substring (s, i, n) = extract (s, i, SOME n)
    fun full s = SS (s, 0, String.size s)

    fun getc (SS (s, i, n)) = if n = 0 then NONE else SOME (charAt (s, i), SS (s, i + 1, n - 1))
    fun first (SS (s, i, n)) = if n = 0 then NONE else SOME (charAt (s, i))

    (* "This exception is raised when triml k is evaluated." *)
    fun triml k =
      if k < 0 then raise Subscript
      else fn SS (s, i, n) => if k >= n then SS (s, i + n, 0) else SS (s, i + k, n - k)
    fun trimr k =
      if k < 0 then raise Subscript
      else fn SS (s, i, n) => if k >= n then SS (s, i, 0) else SS (s, i, n - k)

    fun slice (SS (s, i, n), j, NONE) =
        if j < 0 orelse j > n then raise Subscript else SS (s, i + j, n - j)
      | slice (SS (s, i, n), j, SOME m) =
        if j < 0 orelse m < 0 orelse j > n orelse m > n - j then raise Subscript else SS (s, i + j, m)

    fun sub (SS (s, i, n), j) = if j < 0 orelse j >= n then raise Subscript else charAt (s, i + j)

    fun concat l = String.concat (List.map string l)
    fun concatWith sep l = String.concatWith sep (List.map string l)

    fun foldl f init (SS (s, i, n)) =
      let fun go (k, acc) = if k >= n then acc else go (k + 1, f (charAt (s, i + k), acc))
      in go (0, init) end
    fun foldr f init (SS (s, i, n)) =
      let fun go (k, acc) = if k < 0 then acc else go (k - 1, f (charAt (s, i + k), acc))
      in go (n - 1, init) end
    fun app f ss = foldl (fn (c, ()) => f c) () ss
    fun explode ss = foldr (op ::) [] ss

    (* The characters are looked at where they lie: a copy of what may be a
       large part of a string would cost more than what is asked. *)
    fun isPrefix p (SS (s, i, n)) = String.size p <= n andalso String.matches (p, s) i
    fun isSuffix p (SS (s, i, n)) = String.size p <= n andalso String.matches (p, s) (i + n - String.size p)
    fun isSubstring p (SS (s, i, n)) = String.search (p, s, i, i + n - String.size p) >= 0
    fun collate cmp (SS (s, i, n), SS (t, j, m)) =
      let
        fun go k =
          if k >= n then (if k >= m then EQUAL else LESS)
          else if k >= m then GREATER
          else case cmp (charAt (s, i + k), charAt (t, j + k)) of EQUAL => go (k + 1) | other => other
      in go 0 end
    (* by pieces, each as long as all before it, which C compares, up to the
       first that differ *)
    fun compare (SS (s, i, n), SS (t, j, m)) =
      let
        fun go k =
          let val l = Int.min (Int.min (n - k, m - k), Int.max (k, 256))
          in
            if l = 0 then Int.compare (n, m)
            else
              case Char.compare (charAt (s, i + k), charAt (t, j + k)) of
                EQUAL =>
                  (case String.compare (String.substring (s, i + k, l), String.substring (t, j + k, l)) of
                     EQUAL => go (k + l)
                   | other => other)
              | other => other
          end
      in go 0 end

    fun splitl p (SS (s, i, n)) =
      let fun go k = if k < n andalso p (charAt (s, i + k)) then go (k + 1) else k
          val k = go 0
      in (SS (s, i, k), SS (s, i + k, n - k)) end
    fun splitr p (SS (s, i, n)) =
      let fun go k = if k > 0 andalso p (charAt (s, i + k - 1)) then go (k - 1) else k
          val k = go n
      in (SS (s, i, k), SS (s, i + k, n - k)) end
    fun splitAt (SS (s, i, n), k) =
      if k < 0 orelse k > n then raise Subscript else (SS (s, i, k), SS (s, i + k, n - k))
    fun dropl p ss = #2 (splitl p ss)
    fun dropr p ss = #1 (splitr p ss)
    fun takel p ss = #1 (splitl p ss)
    fun taker p ss = #2 (splitr p ss)

    (* (pref, suff): suff is the longest suffix of ss that starts with t, or
       the empty substring at the end of ss when t does not occur. *)
    fun position t (SS (s, i, n)) =
      let
        val k = case String.search (t, s, i, i + n - String.size t) of ~1 => n | at => at - i
      in (SS (s, i, k), SS (s, i + k, n - k)) end

    (* "raises Span if s <> s' or i'+n' < i" *)
    fun span (SS (s, i, _), SS (s', i', n')) =
      if s <> s' orelse i' + n' < i then raise Span else SS (s, i, i' + n' - i)

    (* f is applied from left to right *)
    fun translate f ss = String.concat (List.rev (foldl (fn (c, acc) => f c :: acc) [] ss))

    (* fields: every delimiter ends a field; tokens: the nonempty fields *)
    fun fields p (SS (s, i, n)) =
      let
        fun go (start, k, acc) =
          if k >= n then List.rev (SS (s, i + start, k - start) :: acc)
          else if p (charAt (s, i + k)) then go (k + 1, k + 1, SS (s, i + start, k - start) :: acc)
          else go (start, k + 1, acc)
      in go (0, 0, []) end
    fun tokens p (SS (s, i, n)) =
      let
        fun add (start, k, acc) = if k > start then SS (s, i + start, k - start) :: acc else acc
        fun go (start, k, acc) =
          if k >= n then List.rev (add (start, k, acc))
          else if p (charAt (s, i + k)) then go (k + 1, k + 1, add (start, k, acc))
          else go (start, k + 1, acc)
      in go (0, 0, []) end
  end
end

(* the top-level environment has the type *)
type substring = Substring.substring
