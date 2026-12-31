structure RuneWord64Base = struct type word = word end

(* Word64: the 64-bit words, and LargeWord, the widest ones, which is the same
   structure.

   The type is the VM's own 64-bit word and not `Word.word`, whose width the
   VM decides (63 bits: a word of the VM with a bit taken for its tag). A
   number here is kept in such a word where it fits and in a small object
   where it needs the 64th bit. This is the type for hashes, checksums,
   random number generators and whatever else is written for 64 bits.

   Implements: WORD

   Status: optional *)
structure Word64 :>
sig
  eqtype word
  val wordSize : Int.int
  val toLarge : word -> word
  val toLargeX : word -> word
  val toLargeWord : word -> word
  val toLargeWordX : word -> word
  val fromLarge : word -> word
  val fromLargeWord : word -> word
  val toLargeInt : word -> LargeInt.int
  val toLargeIntX : word -> LargeInt.int
  val fromLargeInt : LargeInt.int -> word
  val toInt : word -> Int.int
  val toIntX : word -> Int.int
  val fromInt : Int.int -> word
  val orb : word * word -> word
  val xorb : word * word -> word
  val andb : word * word -> word
  val notb : word -> word
  val << : word * RuneWord64Base.word -> word
  val >> : word * RuneWord64Base.word -> word
  val ~>> : word * RuneWord64Base.word -> word
  val + : word * word -> word
  val - : word * word -> word
  val * : word * word -> word
  val div : word * word -> word
  val mod : word * word -> word
  val compare : word * word -> order
  val < : word * word -> bool
  val <= : word * word -> bool
  val > : word * word -> bool
  val >= : word * word -> bool
  val ~ : word -> word
  val min : word * word -> word
  val max : word * word -> word
  val fmt : StringCvt.radix -> word -> string
  val toString : word -> string
  val scan : StringCvt.radix -> (char, 'a) StringCvt.reader -> (word, 'a) StringCvt.reader
  val fromString : string -> word option
end =
struct
  type word = _prim "word64"
  val wordSize = 64

  val toInt = _prim "word64_to_int" : word -> int
  val toIntX = _prim "word64_to_int_x" : word -> int
  val fromInt = _prim "word64_from_int" : int -> word
  val toLarge = fn (w : word) => w
  val toLargeX = toLarge
  val fromLarge = fn (w : word) => w

  val op + = _prim "word64_add" : word * word -> word
  val op - = _prim "word64_sub" : word * word -> word
  val op * = _prim "word64_mul" : word * word -> word
  val op div = _prim "word64_div" : word * word -> word
  val op mod = _prim "word64_mod" : word * word -> word
  val op < = _prim "word64_lt" : word * word -> bool
  val op <= = _prim "word64_le" : word * word -> bool
  val op > = _prim "word64_gt" : word * word -> bool
  val op >= = _prim "word64_ge" : word * word -> bool
  val andb = _prim "word64_andb" : word * word -> word
  val orb = _prim "word64_orb" : word * word -> word
  val xorb = _prim "word64_xorb" : word * word -> word
  val notb = _prim "word64_notb" : word -> word
  val op << = _prim "word64_lsl" : word * RuneWord64Base.word -> word
  val op >> = _prim "word64_lsr" : word * RuneWord64Base.word -> word
  val ~>> = _prim "word64_asr" : word * RuneWord64Base.word -> word
  val ~ = _prim "word64_neg" : word -> word

  (* one that every int holds at once, and any other through its pieces of 24
     bits *)
  local
    val two24 = IntInf.fromInt 16777216
    val two64 = IntInf.<< (IntInf.fromInt 1, 0w64)
    val two63 = IntInf.<< (IntInf.fromInt 1, 0w63)
  in
    fun toLargeInt (w : word) =
      let fun after (n, d) = IntInf.+ (IntInf.* (n, two24), IntInf.fromInt (toInt (andb (d, 0wxFFFFFF))))
      in
        if w < 0wx20000000 then IntInf.fromInt (toInt w)
        else after (after (IntInf.fromInt (toInt (>> (w, 0w48))), >> (w, 0w24)), w)
      end
    fun toLargeIntX w = let val i = toLargeInt w in if IntInf.>= (i, two63) then IntInf.- (i, two64) else i end
    fun fromLargeInt x =
      fromInt (IntInf.toInt x)
      handle Overflow =>
        let val (q, low) = IntInf.divMod (IntInf.mod (x, two64), two24) val (high, middle) = IntInf.divMod (q, two24)
        in orb (<< (fromInt (IntInf.toInt high), 0w48), orb (<< (fromInt (IntInf.toInt middle), 0w24), fromInt (IntInf.toInt low))) end
  end

  fun min (a : word, b) = if a < b then a else b
  fun max (a : word, b) = if a > b then a else b
  val compare = _prim "word64_order" : word * word -> order

  val toString = _prim "word64_to_string" : word -> string

  fun base StringCvt.BIN = 0w2
    | base StringCvt.OCT = 0w8
    | base StringCvt.DEC = 0w10
    | base StringCvt.HEX = (0w16 : word)

  fun fmt radix (w : word) =
    let
      val r = base radix
      fun digit d = let val d = toInt d in chr (if Int.< (d, 10) then Int.+ (48, d) else Int.+ (55, d)) end
      fun go (w, acc) =
        let val acc = digit (w mod r) :: acc
            val w = w div r
        in if w = 0w0 then acc else go (w, acc) end
    in implode (go (w, [])) end

  (* As Word.scan: (0w)?digits, in radix HEX (0wx | 0wX | 0x | 0X)?digits; a
     prefix counts only when a digit follows it. Overflow if the number does
     not fit. *)
  fun scan radix (getc : (char, 'a) StringCvt.reader) src =
    let
      val r = base radix
      fun digitValue c =
        case Int.digitValue (toInt r, c) of SOME d => SOME (fromInt d) | NONE => NONE
      fun isDigitNext src =
        case getc src of SOME (c, _) => (case digitValue c of SOME _ => true | NONE => false) | NONE => false
      val src = StringCvt.skipWS getc src
      (* the stream after the characters cs, if they are next and a digit follows them *)
      fun prefix ([], rest) = if isDigitNext rest then SOME rest else NONE
        | prefix (c :: cs, rest) =
          (case getc rest of
             SOME (c', rest') => if List.exists (fn x => x = c') c then prefix (cs, rest') else NONE
           | NONE => NONE)
      val prefixes =
        if r = 0w16 then [[[#"0"], [#"w"], [#"x", #"X"]], [[#"0"], [#"x", #"X"]]]
        else [[[#"0"], [#"w"]]]
      fun strip [] = src
        | strip (p :: ps) = (case prefix (p, src) of SOME rest => rest | NONE => strip ps)
      val src = strip prefixes
      val limit = notb 0w0 div r
      fun digits (src, acc : word) =
        case getc src of
          SOME (c, rest) =>
            (case digitValue c of
               SOME d =>
                 if acc > limit then raise Overflow
                 else
                   let val shifted = acc * r
                       val sum = shifted + d
                   in if sum < shifted then raise Overflow else digits (rest, sum) end
             | NONE => (acc, src))
        | NONE => (acc, src)
    in
      if isDigitNext src then SOME (digits (src, 0w0)) else NONE
    end

  fun fromString s = StringCvt.scanString (scan StringCvt.HEX) s

  (* LargeWord is this structure *)
  val toLargeWord = toLarge
  val toLargeWordX = toLargeX
  val fromLargeWord = fromLarge
end

(* LargeWord: the widest words, which are `Word64`.

   Implements: WORD *)
structure LargeWord = Word64

_overload word Word64 64
