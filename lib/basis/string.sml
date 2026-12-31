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

  (* (i is tested before it is taken from the size: the least int cannot be) *)
  fun extract (s, i, NONE) = if Int.< (i, 0) then raise Subscript else extractN (s, i, Int.- (size s, i))
    | extract (s, i, SOME n) = extractN (s, i, n)

  val substring = substring

  (* A string may be longer than the stack is deep (rt.stack), which a list of
     its characters made by recursion would be as deep on as it is long: what
     follows keeps what it makes in an array of bytes, or in a list made from
     its end. *)
  fun concatWith sep [] = ""
    | concatWith sep (s :: rest) = concat (List.rev (List.foldl (fn (x, acc) => x :: sep :: acc) [s] rest))

  (* a short string by a list, as fast as there is (as CharVector.tabulate) *)
  fun map f s =
    let val n = size s
    in
      if Int.<= (n, 1024) then implode (List.map f (explode s))
      else
        let
          val b = RuneBytes.new (n, 0)
          fun go i =
            if Int.>= (i, n) then RuneBytes.extract (b, 0, n) else (RuneBytes.update (b, i, f (sub (s, i))); go (Int.+ (i, 1)))
        in go 0 end
    end

  fun translate f s =
    let
      val n = size s
      fun go (i, acc) = if Int.>= (i, n) then concat (List.rev acc) else go (Int.+ (i, 1), f (sub (s, i)) :: acc)
    in go (0, []) end

  fun isPrefix p s =
    let val np = size p
    in Int.<= (np, size s) andalso extractN (s, 0, np) = p end

  fun isSuffix p s =
    let val np = size p and ns = size s
    in Int.<= (np, ns) andalso extractN (s, Int.- (ns, np), np) = p end

  (* matches (p, s) i: whether p is what s has from i on, which is as long at
     least. A difference near the start is found where the two lie; what is
     alike for longer is compared by C, in pieces, each as long as all before
     it, since a copy of the whole could be far more than has to be looked at.
     The place is an argument of its own, so that a search makes no tuple for
     each that it looks at, at -O0 either. *)
  fun matches (p, s) =
    let val n = size p
    in
      fn i =>
        let
          fun go k =
            Int.>= (k, n)
            orelse
            (sub (s, Int.+ (i, k)) = sub (p, k)
             andalso
             (if Int.< (k, 8) then go (Int.+ (k, 1))
              else
                let val m = Int.min (Int.- (n, k), Int.max (k, 256))
                in extractN (s, Int.+ (i, k), m) = extractN (p, k, m) andalso go (Int.+ (k, m)) end))
        in go 0 end
    end
  (* the first such place from i to last, or ~1 *)
  fun search (p, s, i, last) =
    if Int.> (i, last) then ~1
    else if size p = 0 then i
    else
      let
        val first = sub (p, 0)
        val here = matches (p, s)
        fun go i =
          if Int.> (i, last) then ~1
          else if sub (s, i) = first andalso here i then i
          else go (Int.+ (i, 1))
      in go i end
  fun isSubstring p s = Int.>= (search (p, s, 0, Int.- (size s, size p)), 0)

  (* fields: every delimiter separates; tokens: runs of delimiters collapse and empties vanish *)
  fun fields isDelim s =
    let
      val n = size s
      fun go (i, start, acc) =
        if Int.>= (i, n) then List.rev (extractN (s, start, Int.- (i, start)) :: acc)
        else if isDelim (sub (s, i)) then go (Int.+ (i, 1), Int.+ (i, 1), extractN (s, start, Int.- (i, start)) :: acc)
        else go (Int.+ (i, 1), start, acc)
    in go (0, 0, []) end

  fun tokens isDelim s =
    let
      val n = size s
      fun add (start, i, acc) = if Int.> (i, start) then extractN (s, start, Int.- (i, start)) :: acc else acc
      fun go (i, start, acc) =
        if Int.>= (i, n) then List.rev (add (start, i, acc))
        else if isDelim (sub (s, i)) then go (Int.+ (i, 1), Int.+ (i, 1), add (start, i, acc))
        else go (Int.+ (i, 1), start, acc)
    in go (0, 0, []) end

  val compare = _prim "string_order" : string * string -> order

  fun collate cmp (a, b) =
    let
      val n = size a and m = size b
      fun go i =
        if Int.>= (i, n) then (if Int.>= (i, m) then EQUAL else LESS)
        else if Int.>= (i, m) then GREATER
        else case cmp (sub (a, i), sub (b, i)) of EQUAL => go (Int.+ (i, 1)) | other => other
    in go 0 end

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
