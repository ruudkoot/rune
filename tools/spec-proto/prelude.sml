(* prelude.sml -- the part of the Basis Library the Core programs of
   tests/lang reach (M3: the dec, exp, ty, pat, lex and mod rows), as SML
   source elaborated and evaluated through the rules at start-up, over
   `_prim "NAME" : ty` (Rune's primitive form; basis.sml gives each NAME an
   APPLY case).  It follows lib/basis (pervasive.sml, int.sml, bool.sml,
   list.sml, string.sml, char.sml, real.sml, word.sml, option.sml,
   listpair.sml, general.sml), cut down to what the programs use and to what
   the Core can express (no signatures, no functors, no overloading of
   literals beyond the book's). *)
structure Prelude =
struct
  val text = "\
\(* ---- the top-level environment (pervasive.sml) ---- *)\n\
\fun not true = false | not false = true\n\
\fun ignore _ = ()\n\
\fun (f o g) x = f (g x)\n\
\fun a before b = a\n\
\fun ! (ref x) = x\n\
\fun (a : ''a) <> b = not (a = b)\n\
\fun getOpt (SOME v, _) = v | getOpt (NONE, d) = d\n\
\fun isSome (SOME _) = true | isSome NONE = false\n\
\fun valOf (SOME v) = v | valOf NONE = raise Option\n\
\val print = _prim \"print\" : string -> unit\n\
\fun null [] = true | null _ = false\n\
\fun hd (x :: _) = x | hd [] = raise Empty\n\
\fun tl (_ :: xs) = xs | tl [] = raise Empty\n\
\fun length l = let fun go ([], n) = n | go (_ :: xs, n) = go (xs, n + 1) in go (l, 0) end\n\
\fun rev l = let fun go ([], acc) = acc | go (x :: xs, acc) = go (xs, x :: acc) in go (l, []) end\n\
\fun [] @ ys = ys | (x :: xs) @ ys = x :: (xs @ ys)\n\
\fun app f [] = () | app f (x :: xs) = (f x; app f xs)\n\
\fun map f [] = [] | map f (x :: xs) = f x :: map f xs\n\
\fun foldl f init [] = init | foldl f init (x :: xs) = foldl f (f (x, init)) xs\n\
\fun foldr f init [] = init | foldr f init (x :: xs) = f (x, foldr f init xs)\n\
\val size = _prim \"string_size\" : string -> int\n\
\val op ^ = _prim \"string_concat\" : string * string -> string\n\
\val str = _prim \"string_from_char\" : char -> string\n\
\val concat = _prim \"string_concat_list\" : string list -> string\n\
\val implode = _prim \"string_implode\" : char list -> string\n\
\val explode = _prim \"string_explode\" : string -> char list\n\
\val substring = _prim \"string_extract\" : string * int * int -> string\n\
\val ord = _prim \"char_ord\" : char -> int\n\
\val chr = _prim \"int_to_char\" : int -> char\n\
\val real = _prim \"int_to_real\" : int -> real\n\
\val floor = _prim \"real_floor\" : real -> int\n\
\val ceil = _prim \"real_ceil\" : real -> int\n\
\val round = _prim \"real_round\" : real -> int\n\
\val trunc = _prim \"real_trunc\" : real -> int\n\
\val exnName = _prim \"exn_name\" : exn -> string\n\
\fun exnMessage (Fail s) = \"Fail: \" ^ s | exnMessage e = exnName e\n\
\(* ---- General ---- *)\n\
\structure General = struct\n\
\  exception Bind = Bind exception Match = Match exception Chr = Chr exception Div = Div exception Domain = Domain\n\
\  exception Fail = Fail exception Overflow = Overflow exception Size = Size exception Span = Span exception Subscript = Subscript\n\
\  val ! = ! val op := = op := val op o = op o val op before = op before val ignore = ignore val exnName = exnName val exnMessage = exnMessage\n\
\end\n\
\(* ---- Bool ---- *)\n\
\structure Bool = struct\n\
\  val not = not\n\
\  fun toString true = \"true\" | toString false = \"false\"\n\
\  fun fromString s = if s = \"true\" then SOME true else if s = \"false\" then SOME false else NONE\n\
\end\n\
\(* ---- Int ---- *)\n\
\structure Int = struct\n\
\  type int = int\n\
\  val precision = SOME 63\n\
\  val maxInt = SOME 4611686018427387903\n\
\  val minInt = SOME ~4611686018427387904\n\
\  fun toInt (x : int) = x fun fromInt (x : int) = x\n\
\  val op + = _prim \"int_add\" : int * int -> int\n\
\  val op - = _prim \"int_sub\" : int * int -> int\n\
\  val op * = _prim \"int_mul\" : int * int -> int\n\
\  val op div = _prim \"int_div\" : int * int -> int\n\
\  val op mod = _prim \"int_mod\" : int * int -> int\n\
\  val quot = _prim \"int_quot\" : int * int -> int\n\
\  val rem = _prim \"int_rem\" : int * int -> int\n\
\  val ~ = _prim \"int_neg\" : int -> int\n\
\  val abs = _prim \"int_abs\" : int -> int\n\
\  val op < = _prim \"int_lt\" : int * int -> bool\n\
\  val op <= = _prim \"int_le\" : int * int -> bool\n\
\  val op > = _prim \"int_gt\" : int * int -> bool\n\
\  val op >= = _prim \"int_ge\" : int * int -> bool\n\
\  fun min (a : int, b) = if a < b then a else b\n\
\  fun max (a : int, b) = if a > b then a else b\n\
\  fun sign (a : int) = if a < 0 then ~1 else if a > 0 then 1 else 0\n\
\  fun sameSign (a, b) = sign a = sign b\n\
\  val compare = _prim \"int_order\" : int * int -> order\n\
\  val toString = _prim \"int_to_string\" : int -> string\n\
\  val fromString = _prim \"int_from_string\" : string -> int option\n\
\end\n\
\(* ---- List (after the top-level functions it shares) ---- *)\n\
\structure List = struct\n\
\  datatype list = datatype list\n\
\  exception Empty = Empty\n\
\  val null = null val hd = hd val tl = tl val length = length val rev = rev val op @ = op @\n\
\  val app = app val map = map val foldl = foldl val foldr = foldr\n\
\  fun last [x] = x | last (_ :: xs) = last xs | last [] = raise Empty\n\
\  fun getItem [] = NONE | getItem (x :: xs) = SOME (x, xs)\n\
\  fun nth (l, n) = let fun go (x :: _, 0) = x | go (_ :: xs, n) = go (xs, n - 1) | go ([], _) = raise Subscript\n\
\                   in if n < 0 then raise Subscript else go (l, n) end\n\
\  fun take (l, n) = let fun go (_, 0, acc) = rev acc | go (x :: xs, n, acc) = go (xs, n - 1, x :: acc) | go ([], _, _) = raise Subscript\n\
\                    in if n < 0 then raise Subscript else go (l, n, []) end\n\
\  fun drop (l, n) = let fun go (l, 0) = l | go (_ :: xs, n) = go (xs, n - 1) | go ([], _) = raise Subscript\n\
\                    in if n < 0 then raise Subscript else go (l, n) end\n\
\  fun revAppend ([], ys) = ys | revAppend (x :: xs, ys) = revAppend (xs, x :: ys)\n\
\  fun concat [] = [] | concat (l :: ls) = l @ concat ls\n\
\  fun mapPartial f [] = [] | mapPartial f (x :: xs) = (case f x of SOME y => y :: mapPartial f xs | NONE => mapPartial f xs)\n\
\  fun find p [] = NONE | find p (x :: xs) = if p x then SOME x else find p xs\n\
\  fun filter p [] = [] | filter p (x :: xs) = if p x then x :: filter p xs else filter p xs\n\
\  fun partition p l = let fun go ([], yes, no) = (rev yes, rev no) | go (x :: xs, yes, no) = if p x then go (xs, x :: yes, no) else go (xs, yes, x :: no) in go (l, [], []) end\n\
\  fun exists p [] = false | exists p (x :: xs) = p x orelse exists p xs\n\
\  fun all p [] = true | all p (x :: xs) = p x andalso all p xs\n\
\  fun tabulate (n, f) = let fun go i = if i >= n then [] else f i :: go (i + 1) in if n < 0 then raise Size else go 0 end\n\
\  fun collate cmp ([], []) = EQUAL | collate cmp ([], _) = LESS | collate cmp (_, []) = GREATER\n\
\    | collate cmp (x :: xs, y :: ys) = (case cmp (x, y) of EQUAL => collate cmp (xs, ys) | ord => ord)\n\
\end\n\
\(* ---- Real ---- *)\n\
\structure Real = struct\n\
\  type real = real\n\
\  val op + = _prim \"real_add\" : real * real -> real\n\
\  val op - = _prim \"real_sub\" : real * real -> real\n\
\  val op * = _prim \"real_mul\" : real * real -> real\n\
\  val op / = _prim \"real_div\" : real * real -> real\n\
\  val ~ = _prim \"real_neg\" : real -> real\n\
\  val abs = _prim \"real_abs\" : real -> real\n\
\  val op < = _prim \"real_lt\" : real * real -> bool\n\
\  val op <= = _prim \"real_le\" : real * real -> bool\n\
\  val op > = _prim \"real_gt\" : real * real -> bool\n\
\  val op >= = _prim \"real_ge\" : real * real -> bool\n\
\  val op == = _prim \"real_eq\" : real * real -> bool\n\
\  fun != (a, b) = not (a == b)\n\
\  fun min (a : real, b) = if a < b then a else b\n\
\  fun max (a : real, b) = if a > b then a else b\n\
\  fun sign (r : real) = if r < 0.0 then ~1 else if r > 0.0 then 1 else 0\n\
\  fun compare (a : real, b) = if a < b then LESS else if a > b then GREATER else EQUAL\n\
\  val fromInt = real\n\
\  val floor = floor val ceil = ceil val round = round val trunc = trunc\n\
\  val toString = _prim \"real_to_string\" : real -> string\n\
\  val fromString = _prim \"real_from_string\" : string -> real option\n\
\  val sqrt = _prim \"real_sqrt\" : real -> real\n\
\end\n\
\(* ---- Word ---- *)\n\
\structure Word = struct\n\
\  type word = word\n\
\  val wordSize = 63\n\
\  val toInt = _prim \"word_to_int\" : word -> int\n\
\  val toIntX = _prim \"word_to_int_x\" : word -> int\n\
\  val fromInt = _prim \"word_from_int\" : int -> word\n\
\  val op + = _prim \"word_add\" : word * word -> word\n\
\  val op - = _prim \"word_sub\" : word * word -> word\n\
\  val op * = _prim \"word_mul\" : word * word -> word\n\
\  val op div = _prim \"word_div\" : word * word -> word\n\
\  val op mod = _prim \"word_mod\" : word * word -> word\n\
\  val op < = _prim \"word_lt\" : word * word -> bool\n\
\  val op <= = _prim \"word_le\" : word * word -> bool\n\
\  val op > = _prim \"word_gt\" : word * word -> bool\n\
\  val op >= = _prim \"word_ge\" : word * word -> bool\n\
\  val andb = _prim \"word_andb\" : word * word -> word\n\
\  val orb = _prim \"word_orb\" : word * word -> word\n\
\  val xorb = _prim \"word_xorb\" : word * word -> word\n\
\  val notb = _prim \"word_notb\" : word -> word\n\
\  val op << = _prim \"word_lsl\" : word * word -> word\n\
\  val op >> = _prim \"word_lsr\" : word * word -> word\n\
\  val ~ = _prim \"word_neg\" : word -> word\n\
\  fun min (a : word, b) = if a < b then a else b\n\
\  fun max (a : word, b) = if a > b then a else b\n\
\  val compare = _prim \"word_order\" : word * word -> order\n\
\  val toString = _prim \"word_to_string\" : word -> string\n\
\end\n\
\(* ---- Char ---- *)\n\
\structure Char = struct\n\
\  type char = char\n\
\  val ord = ord val chr = chr\n\
\  val minChar = #\"\\000\" val maxChar = #\"\\255\" val maxOrd = 255\n\
\  val op < = _prim \"char_lt\" : char * char -> bool\n\
\  val op <= = _prim \"char_le\" : char * char -> bool\n\
\  val op > = _prim \"char_gt\" : char * char -> bool\n\
\  val op >= = _prim \"char_ge\" : char * char -> bool\n\
\  val compare = _prim \"char_order\" : char * char -> order\n\
\  fun succ c = if c = maxChar then raise Chr else chr (ord c + 1)\n\
\  fun pred c = if c = minChar then raise Chr else chr (ord c - 1)\n\
\  fun isUpper c = c >= #\"A\" andalso c <= #\"Z\"\n\
\  fun isLower c = c >= #\"a\" andalso c <= #\"z\"\n\
\  fun isDigit c = c >= #\"0\" andalso c <= #\"9\"\n\
\  fun isAlpha c = isUpper c orelse isLower c\n\
\  fun isAlphaNum c = isAlpha c orelse isDigit c\n\
\  fun isHexDigit c = isDigit c orelse (c >= #\"a\" andalso c <= #\"f\") orelse (c >= #\"A\" andalso c <= #\"F\")\n\
\  fun isSpace c = c = #\" \" orelse c = #\"\\t\" orelse c = #\"\\n\" orelse c = #\"\\r\" orelse c = #\"\\f\" orelse c = #\"\\v\"\n\
\  fun isGraph c = c >= #\"!\" andalso c <= #\"~\"\n\
\  fun isPrint c = c >= #\" \" andalso c <= #\"~\"\n\
\  fun isPunct c = isGraph c andalso not (isAlphaNum c)\n\
\  fun isCntrl c = c < #\" \" orelse c = #\"\\127\"\n\
\  fun isAscii c = c < #\"\\128\"\n\
\  fun toUpper c = if isLower c then chr (ord c - 32) else c\n\
\  fun toLower c = if isUpper c then chr (ord c + 32) else c\n\
\  fun contains s c = let val n = size s val sub = _prim \"string_sub\" : string * int -> char\n\
\                         fun go i = Int.< (i, n) andalso (sub (s, i) = c orelse go (i + 1)) in go 0 end\n\
\  fun notContains s c = not (contains s c)\n\
\  fun toString c =\n\
\    let val n = ord c\n\
\        fun digits k = str (chr (48 + k div 100)) ^ str (chr (48 + (k div 10) mod 10)) ^ str (chr (48 + k mod 10))\n\
\    in if c = #\"\\\\\" then \"\\\\\\\\\" else if c = #\"\\\"\" then \"\\\\\\\"\"\n\
\       else if c = #\"\\n\" then \"\\\\n\" else if c = #\"\\t\" then \"\\\\t\" else if c = #\"\\r\" then \"\\\\r\"\n\
\       else if c = #\"\\a\" then \"\\\\a\" else if c = #\"\\b\" then \"\\\\b\" else if c = #\"\\v\" then \"\\\\v\" else if c = #\"\\f\" then \"\\\\f\"\n\
\       else if Int.< (n, 32) then \"\\\\^\" ^ str (chr (n + 64))\n\
\       else if Int.>= (n, 127) then \"\\\\\" ^ digits n\n\
\       else str c end\n\
\end\n\
\(* ---- String ---- *)\n\
\structure String = struct\n\
\  type string = string\n\
\  val maxSize = 1073741823\n\
\  val size = size\n\
\  val sub = _prim \"string_sub\" : string * int -> char\n\
\  val op ^ = op ^ val str = str val implode = implode val explode = explode val concat = concat val substring = substring\n\
\  fun extract (s, i, NONE) = substring (s, i, size s - i) | extract (s, i, SOME n) = substring (s, i, n)\n\
\  fun concatWith sep [] = \"\" | concatWith sep [s] = s | concatWith sep (s :: rest) = s ^ sep ^ concatWith sep rest\n\
\  fun map f s = implode (List.map f (explode s))\n\
\  fun translate f s = concat (List.map f (explode s))\n\
\  fun isPrefix p s = let val np = size p in np <= size s andalso substring (s, 0, np) = p end\n\
\  fun isSuffix p s = let val np = size p val ns = size s in np <= ns andalso substring (s, ns - np, np) = p end\n\
\  fun isSubstring p s = let val np = size p val ns = size s fun go i = i + np <= ns andalso (substring (s, i, np) = p orelse go (i + 1)) in go 0 end\n\
\  fun fields isDelim s =\n\
\    let val n = size s\n\
\        fun go (i, start, acc) = if i = n then rev (substring (s, start, n - start) :: acc)\n\
\                                 else if isDelim (sub (s, i)) then go (i + 1, i + 1, substring (s, start, i - start) :: acc) else go (i + 1, start, acc)\n\
\    in go (0, 0, []) end\n\
\  fun tokens isDelim s = List.filter (fn t => size t > 0) (fields isDelim s)\n\
\  val compare = _prim \"string_order\" : string * string -> order\n\
\  val op < = _prim \"string_lt\" : string * string -> bool\n\
\  val op <= = _prim \"string_le\" : string * string -> bool\n\
\  val op > = _prim \"string_gt\" : string * string -> bool\n\
\  val op >= = _prim \"string_ge\" : string * string -> bool\n\
\  fun toString s = translate Char.toString s\n\
\end\n\
\(* ---- Option ---- *)\n\
\structure Option = struct\n\
\  datatype option = datatype option\n\
\  exception Option = Option\n\
\  val getOpt = getOpt val isSome = isSome val valOf = valOf\n\
\  fun filter p x = if p x then SOME x else NONE\n\
\  fun join (SOME x) = x | join NONE = NONE\n\
\  fun app f (SOME x) = f x | app f NONE = ()\n\
\  fun map f (SOME x) = SOME (f x) | map f NONE = NONE\n\
\  fun mapPartial f (SOME x) = f x | mapPartial f NONE = NONE\n\
\  fun compose (f, g) x = case g x of NONE => NONE | SOME y => SOME (f y)\n\
\  fun composePartial (f, g) x = case g x of NONE => NONE | SOME y => f y\n\
\end\n\
\(* ---- ListPair ---- *)\n\
\structure ListPair = struct\n\
\  exception UnequalLengths\n\
\  fun zip (x :: xs, y :: ys) = (x, y) :: zip (xs, ys) | zip _ = []\n\
\  fun unzip [] = ([], []) | unzip ((x, y) :: rest) = let val (xs, ys) = unzip rest in (x :: xs, y :: ys) end\n\
\  fun app f (x :: xs, y :: ys) = (f (x, y); app f (xs, ys)) | app f _ = ()\n\
\  fun map f (x :: xs, y :: ys) = f (x, y) :: map f (xs, ys) | map f _ = []\n\
\  fun foldl f init (x :: xs, y :: ys) = foldl f (f (x, y, init)) (xs, ys) | foldl f init _ = init\n\
\  fun foldr f init (x :: xs, y :: ys) = f (x, y, foldr f init (xs, ys)) | foldr f init _ = init\n\
\  fun exists p (x :: xs, y :: ys) = p (x, y) orelse exists p (xs, ys) | exists p _ = false\n\
\  fun all p (x :: xs, y :: ys) = p (x, y) andalso all p (xs, ys) | all p _ = true\n\
\end\n"
end
