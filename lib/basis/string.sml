(* String: strings of 8-bit characters, the type of the top-level `string`
   and of its literals.

   Implements: STRING where type string = string where type char = Char.char *)
structure String =
struct
  type string = string
  type char = char

  (* the heap's longest string, read at load as Int.precision is, which
     the primitives check (runtime/prims.c, MAX_STRING): 70,368,744,177,656
     on a 64-bit VM, 2,147,418,104 on a 32-bit one (runtime/gc/gc.h, LONGEST),
     the host's own under tests/basis's xc1 (the lifting-limits roadmap's
     D5 B) *)
  val maxSize = (_prim "rt_max_length" : int -> int) 1
  val size = size
  val sub = _prim "string_sub" : string * int -> char
  val op ^ = op ^
  val str = str
  val implode = implode
  val explode = explode
  val concat = concat
  val extractN = _prim "string_extract" : string * int * int -> string

  fun extract (s, i, NONE) = extractN (s, i, Int.- (size s, i))
    | extract (s, i, SOME n) = extractN (s, i, n)

  val substring = substring

  fun concatWith sep [] = ""
    | concatWith sep (s :: rest) = concat (s :: List.foldr (fn (x, acc) => sep :: x :: acc) [] rest)

  fun map f s = implode (List.map f (explode s))

  fun translate f s = concat (List.map f (explode s))

  fun isPrefix p s =
    let val np = size p
    in Int.<= (np, size s) andalso extractN (s, 0, np) = p end

  fun isSuffix p s =
    let val np = size p and ns = size s
    in Int.<= (np, ns) andalso extractN (s, Int.- (ns, np), np) = p end

  (* A string is made only at a place whose first character is right: one made
     at every place cost seven times the search. *)
  fun isSubstring p s =
    let
      val np = size p
      val last = Int.- (size s, np)
    in
      np = 0
      orelse
        let
          val first = sub (p, 0)
          fun go i =
            Int.<= (i, last)
            andalso ((sub (s, i) = first andalso extractN (s, i, np) = p) orelse go (Int.+ (i, 1)))
        in go 0 end
    end

  (* fields: every delimiter separates; tokens: runs of delimiters collapse and empties vanish *)
  fun fields isDelim s =
    let
      val n = size s
      fun go (i, start, acc) =
        if Int.>= (i, n) then List.rev (extractN (s, start, Int.- (i, start)) :: acc)
        else if isDelim (sub (s, i)) then go (Int.+ (i, 1), Int.+ (i, 1), extractN (s, start, Int.- (i, start)) :: acc)
        else go (Int.+ (i, 1), start, acc)
    in go (0, 0, []) end

  fun tokens isDelim s = List.filter (fn t => Int.> (size t, 0)) (fields isDelim s)

  val compare = _prim "string_order" : string * string -> order

  fun collate cmp (a, b) = List.collate cmp (explode a, explode b)

  val op < = _prim "string_lt" : string * string -> bool
  val op <= = _prim "string_le" : string * string -> bool
  val op > = _prim "string_gt" : string * string -> bool
  val op >= = _prim "string_ge" : string * string -> bool

  fun toString s = translate Char.toString s

  (* formatting sequences are skipped around every character *)
  fun scan getc src = RuneEscape.scanString (RuneEscape.scanSml, true) getc src
  fun fromString s = StringCvt.scanString scan s
  fun toCString s = translate Char.toCString s
  fun fromCString s = StringCvt.scanString (RuneEscape.scanString (RuneEscape.cChar, false)) s
end
