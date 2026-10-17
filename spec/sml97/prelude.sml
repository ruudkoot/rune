(* prelude.sml -- the part of the Basis Library the Core programs of
   tests/lang reach (the dec, exp, ty, pat, lex and mod rows), as SML
   source that runespec elaborates and evaluates through the rules at
   start-up, over `_prim "NAME" : ty` (Rune's primitive form; src/spec/basis.sml
   gives each NAME an APPLY case).  It follows lib/basis (pervasive.sml,
   int.sml, bool.sml, list.sml, string.sml, char.sml, real.sml, word.sml,
   option.sml, listpair.sml, general.sml), cut down to what the programs use
   and to what the Core can express (no signatures, no functors, no
   overloading of literals beyond the book's).  runespec reads it from the
   directory of the first spec file, or from --prelude FILE; M7 grows it
   into the Basis Library proper. *)
(* ---- the top-level environment (pervasive.sml) ---- *)
(* the Basis Library's fixity directives beyond Appendix C's (core.rs, `fixity`): in scope for the program, Section 2.6 *)
infix 6 ^
infixr 5 @
infix 4 <>
infix 3 o
infix 0 before
fun not true = false | not false = true
fun ignore _ = ()
fun (f o g) x = f (g x)
fun a before b = a
fun ! (ref x) = x
fun (a : ''a) <> b = not (a = b)
fun getOpt (SOME v, _) = v | getOpt (NONE, d) = d
fun isSome (SOME _) = true | isSome NONE = false
fun valOf (SOME v) = v | valOf NONE = raise Option
val print = _prim "print" : string -> unit
fun null [] = true | null _ = false
fun hd (x :: _) = x | hd [] = raise Empty
fun tl (_ :: xs) = xs | tl [] = raise Empty
fun length l = let fun go ([], n) = n | go (_ :: xs, n) = go (xs, n + 1) in go (l, 0) end
fun rev l = let fun go ([], acc) = acc | go (x :: xs, acc) = go (xs, x :: acc) in go (l, []) end
fun [] @ ys = ys | (x :: xs) @ ys = x :: (xs @ ys)
fun app f [] = () | app f (x :: xs) = (f x; app f xs)
fun map f [] = [] | map f (x :: xs) = f x :: map f xs
fun foldl f init [] = init | foldl f init (x :: xs) = foldl f (f (x, init)) xs
fun foldr f init [] = init | foldr f init (x :: xs) = f (x, foldr f init xs)
val size = _prim "string_size" : string -> int
val op ^ = _prim "string_concat" : string * string -> string
val str = _prim "string_from_char" : char -> string
val concat = _prim "string_concat_list" : string list -> string
val implode = _prim "string_implode" : char list -> string
val explode = _prim "string_explode" : string -> char list
val substring = _prim "string_extract" : string * int * int -> string
val ord = _prim "char_ord" : char -> int
val chr = _prim "int_to_char" : int -> char
val real = _prim "int_to_real" : int -> real
val floor = _prim "real_floor" : real -> int
val ceil = _prim "real_ceil" : real -> int
val round = _prim "real_round" : real -> int
val trunc = _prim "real_trunc" : real -> int
val exnName = _prim "exn_name" : exn -> string
fun exnMessage (Fail s) = "Fail: " ^ s | exnMessage e = exnName e
(* ---- General ---- *)
structure General = struct
  exception Bind = Bind exception Match = Match exception Chr = Chr exception Div = Div exception Domain = Domain
  exception Fail = Fail exception Overflow = Overflow exception Size = Size exception Span = Span exception Subscript = Subscript
  val ! = ! val op := = op := val op o = op o val op before = op before val ignore = ignore val exnName = exnName val exnMessage = exnMessage
end
(* ---- Bool ---- *)
structure Bool = struct
  val not = not
  fun toString true = "true" | toString false = "false"
  fun fromString s = if s = "true" then SOME true else if s = "false" then SOME false else NONE
end
(* ---- Int ---- *)
structure Int = struct
  type int = int
  val precision = SOME 63
  val maxInt = SOME 4611686018427387903
  val minInt = SOME ~4611686018427387904
  fun toInt (x : int) = x fun fromInt (x : int) = x
  val op + = _prim "int_add" : int * int -> int
  val op - = _prim "int_sub" : int * int -> int
  val op * = _prim "int_mul" : int * int -> int
  val op div = _prim "int_div" : int * int -> int
  val op mod = _prim "int_mod" : int * int -> int
  val quot = _prim "int_quot" : int * int -> int
  val rem = _prim "int_rem" : int * int -> int
  val ~ = _prim "int_neg" : int -> int
  val abs = _prim "int_abs" : int -> int
  val op < = _prim "int_lt" : int * int -> bool
  val op <= = _prim "int_le" : int * int -> bool
  val op > = _prim "int_gt" : int * int -> bool
  val op >= = _prim "int_ge" : int * int -> bool
  fun min (a : int, b) = if a < b then a else b
  fun max (a : int, b) = if a > b then a else b
  fun sign (a : int) = if a < 0 then ~1 else if a > 0 then 1 else 0
  fun sameSign (a, b) = sign a = sign b
  val compare = _prim "int_order" : int * int -> order
  val toString = _prim "int_to_string" : int -> string
  val fromString = _prim "int_from_string" : string -> int option
end
(* ---- List (after the top-level functions it shares) ---- *)
structure List = struct
  datatype list = datatype list
  exception Empty = Empty
  val null = null val hd = hd val tl = tl val length = length val rev = rev val op @ = op @
  val app = app val map = map val foldl = foldl val foldr = foldr
  fun last [x] = x | last (_ :: xs) = last xs | last [] = raise Empty
  fun getItem [] = NONE | getItem (x :: xs) = SOME (x, xs)
  fun nth (l, n) = let fun go (x :: _, 0) = x | go (_ :: xs, n) = go (xs, n - 1) | go ([], _) = raise Subscript
                   in if n < 0 then raise Subscript else go (l, n) end
  fun take (l, n) = let fun go (_, 0, acc) = rev acc | go (x :: xs, n, acc) = go (xs, n - 1, x :: acc) | go ([], _, _) = raise Subscript
                    in if n < 0 then raise Subscript else go (l, n, []) end
  fun drop (l, n) = let fun go (l, 0) = l | go (_ :: xs, n) = go (xs, n - 1) | go ([], _) = raise Subscript
                    in if n < 0 then raise Subscript else go (l, n) end
  fun revAppend ([], ys) = ys | revAppend (x :: xs, ys) = revAppend (xs, x :: ys)
  fun concat [] = [] | concat (l :: ls) = l @ concat ls
  fun mapPartial f [] = [] | mapPartial f (x :: xs) = (case f x of SOME y => y :: mapPartial f xs | NONE => mapPartial f xs)
  fun find p [] = NONE | find p (x :: xs) = if p x then SOME x else find p xs
  fun filter p [] = [] | filter p (x :: xs) = if p x then x :: filter p xs else filter p xs
  fun partition p l = let fun go ([], yes, no) = (rev yes, rev no) | go (x :: xs, yes, no) = if p x then go (xs, x :: yes, no) else go (xs, yes, x :: no) in go (l, [], []) end
  fun exists p [] = false | exists p (x :: xs) = p x orelse exists p xs
  fun all p [] = true | all p (x :: xs) = p x andalso all p xs
  fun tabulate (n, f) = let fun go i = if i >= n then [] else f i :: go (i + 1) in if n < 0 then raise Size else go 0 end
  fun collate cmp ([], []) = EQUAL | collate cmp ([], _) = LESS | collate cmp (_, []) = GREATER
    | collate cmp (x :: xs, y :: ys) = (case cmp (x, y) of EQUAL => collate cmp (xs, ys) | ord => ord)
end
(* ---- Real ---- *)
structure Real = struct
  type real = real
  val op + = _prim "real_add" : real * real -> real
  val op - = _prim "real_sub" : real * real -> real
  val op * = _prim "real_mul" : real * real -> real
  val op / = _prim "real_div" : real * real -> real
  val ~ = _prim "real_neg" : real -> real
  val abs = _prim "real_abs" : real -> real
  val op < = _prim "real_lt" : real * real -> bool
  val op <= = _prim "real_le" : real * real -> bool
  val op > = _prim "real_gt" : real * real -> bool
  val op >= = _prim "real_ge" : real * real -> bool
  val op == = _prim "real_eq" : real * real -> bool
  fun != (a, b) = not (a == b)
  fun min (a : real, b) = if a < b then a else b
  fun max (a : real, b) = if a > b then a else b
  fun sign (r : real) = if r < 0.0 then ~1 else if r > 0.0 then 1 else 0
  fun compare (a : real, b) = if a < b then LESS else if a > b then GREATER else EQUAL
  val fromInt = real
  val floor = floor val ceil = ceil val round = round val trunc = trunc
  val toString = _prim "real_to_string" : real -> string
  val fromString = _prim "real_from_string" : string -> real option
  val sqrt = _prim "real_sqrt" : real -> real
end
(* ---- Word ---- *)
structure Word = struct
  type word = word
  val wordSize = 63
  val toInt = _prim "word_to_int" : word -> int
  val toIntX = _prim "word_to_int_x" : word -> int
  val fromInt = _prim "word_from_int" : int -> word
  val op + = _prim "word_add" : word * word -> word
  val op - = _prim "word_sub" : word * word -> word
  val op * = _prim "word_mul" : word * word -> word
  val op div = _prim "word_div" : word * word -> word
  val op mod = _prim "word_mod" : word * word -> word
  val op < = _prim "word_lt" : word * word -> bool
  val op <= = _prim "word_le" : word * word -> bool
  val op > = _prim "word_gt" : word * word -> bool
  val op >= = _prim "word_ge" : word * word -> bool
  val andb = _prim "word_andb" : word * word -> word
  val orb = _prim "word_orb" : word * word -> word
  val xorb = _prim "word_xorb" : word * word -> word
  val notb = _prim "word_notb" : word -> word
  val op << = _prim "word_lsl" : word * word -> word
  val op >> = _prim "word_lsr" : word * word -> word
  val ~ = _prim "word_neg" : word -> word
  fun min (a : word, b) = if a < b then a else b
  fun max (a : word, b) = if a > b then a else b
  val compare = _prim "word_order" : word * word -> order
  val toString = _prim "word_to_string" : word -> string
end
(* ---- Char ---- *)
structure Char = struct
  type char = char
  val ord = ord val chr = chr
  val minChar = #"\000" val maxChar = #"\255" val maxOrd = 255
  val op < = _prim "char_lt" : char * char -> bool
  val op <= = _prim "char_le" : char * char -> bool
  val op > = _prim "char_gt" : char * char -> bool
  val op >= = _prim "char_ge" : char * char -> bool
  val compare = _prim "char_order" : char * char -> order
  fun succ c = if c = maxChar then raise Chr else chr (ord c + 1)
  fun pred c = if c = minChar then raise Chr else chr (ord c - 1)
  fun isUpper c = c >= #"A" andalso c <= #"Z"
  fun isLower c = c >= #"a" andalso c <= #"z"
  fun isDigit c = c >= #"0" andalso c <= #"9"
  fun isAlpha c = isUpper c orelse isLower c
  fun isAlphaNum c = isAlpha c orelse isDigit c
  fun isHexDigit c = isDigit c orelse (c >= #"a" andalso c <= #"f") orelse (c >= #"A" andalso c <= #"F")
  fun isSpace c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\f" orelse c = #"\v"
  fun isGraph c = c >= #"!" andalso c <= #"~"
  fun isPrint c = c >= #" " andalso c <= #"~"
  fun isPunct c = isGraph c andalso not (isAlphaNum c)
  fun isCntrl c = c < #" " orelse c = #"\127"
  fun isAscii c = c < #"\128"
  fun toUpper c = if isLower c then chr (ord c - 32) else c
  fun toLower c = if isUpper c then chr (ord c + 32) else c
  fun contains s c = let val n = size s val sub = _prim "string_sub" : string * int -> char
                         fun go i = Int.< (i, n) andalso (sub (s, i) = c orelse go (i + 1)) in go 0 end
  fun notContains s c = not (contains s c)
  fun toString c =
    let val n = ord c
        fun digits k = str (chr (48 + k div 100)) ^ str (chr (48 + (k div 10) mod 10)) ^ str (chr (48 + k mod 10))
    in if c = #"\\" then "\\\\" else if c = #"\"" then "\\\""
       else if c = #"\n" then "\\n" else if c = #"\t" then "\\t" else if c = #"\r" then "\\r"
       else if c = #"\a" then "\\a" else if c = #"\b" then "\\b" else if c = #"\v" then "\\v" else if c = #"\f" then "\\f"
       else if Int.< (n, 32) then "\\^" ^ str (chr (n + 64))
       else if Int.>= (n, 127) then "\\" ^ digits n
       else str c end
end
(* ---- String ---- *)
structure String = struct
  type string = string
  val maxSize = 1073741823
  val size = size
  val sub = _prim "string_sub" : string * int -> char
  val op ^ = op ^ val str = str val implode = implode val explode = explode val concat = concat val substring = substring
  fun extract (s, i, NONE) = substring (s, i, size s - i) | extract (s, i, SOME n) = substring (s, i, n)
  fun concatWith sep [] = "" | concatWith sep [s] = s | concatWith sep (s :: rest) = s ^ sep ^ concatWith sep rest
  fun map f s = implode (List.map f (explode s))
  fun translate f s = concat (List.map f (explode s))
  fun isPrefix p s = let val np = size p in np <= size s andalso substring (s, 0, np) = p end
  fun isSuffix p s = let val np = size p val ns = size s in np <= ns andalso substring (s, ns - np, np) = p end
  fun isSubstring p s = let val np = size p val ns = size s fun go i = i + np <= ns andalso (substring (s, i, np) = p orelse go (i + 1)) in go 0 end
  fun fields isDelim s =
    let val n = size s
        fun go (i, start, acc) = if i = n then rev (substring (s, start, n - start) :: acc)
                                 else if isDelim (sub (s, i)) then go (i + 1, i + 1, substring (s, start, i - start) :: acc) else go (i + 1, start, acc)
    in go (0, 0, []) end
  fun tokens isDelim s = List.filter (fn t => size t > 0) (fields isDelim s)
  val compare = _prim "string_order" : string * string -> order
  val op < = _prim "string_lt" : string * string -> bool
  val op <= = _prim "string_le" : string * string -> bool
  val op > = _prim "string_gt" : string * string -> bool
  val op >= = _prim "string_ge" : string * string -> bool
  fun toString s = translate Char.toString s
end
(* ---- Option ---- *)
structure Option = struct
  datatype option = datatype option
  exception Option = Option
  val getOpt = getOpt val isSome = isSome val valOf = valOf
  fun filter p x = if p x then SOME x else NONE
  fun join (SOME x) = x | join NONE = NONE
  fun app f (SOME x) = f x | app f NONE = ()
  fun map f (SOME x) = SOME (f x) | map f NONE = NONE
  fun mapPartial f (SOME x) = f x | mapPartial f NONE = NONE
  fun compose (f, g) x = case g x of NONE => NONE | SOME y => SOME (f y)
  fun composePartial (f, g) x = case g x of NONE => NONE | SOME y => f y
end
(* ---- ListPair ---- *)
structure ListPair = struct
  exception UnequalLengths
  fun zip (x :: xs, y :: ys) = (x, y) :: zip (xs, ys) | zip _ = []
  fun unzip [] = ([], []) | unzip ((x, y) :: rest) = let val (xs, ys) = unzip rest in (x :: xs, y :: ys) end
  fun app f (x :: xs, y :: ys) = (f (x, y); app f (xs, ys)) | app f _ = ()
  fun map f (x :: xs, y :: ys) = f (x, y) :: map f (xs, ys) | map f _ = []
  fun foldl f init (x :: xs, y :: ys) = foldl f (f (x, y, init)) (xs, ys) | foldl f init _ = init
  fun foldr f init (x :: xs, y :: ys) = f (x, y, foldr f init (xs, ys)) | foldr f init _ = init
  fun exists p (x :: xs, y :: ys) = p (x, y) orelse exists p (xs, ys) | exists p _ = false
  fun all p (x :: xs, y :: ys) = p (x, y) andalso all p (xs, ys) | all p _ = true
end
