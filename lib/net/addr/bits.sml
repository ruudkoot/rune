(* NetAddrBits: the 128 bits of an address of either version as four
   32-bit words, the most significant first, an IPv4 address's 32 in the
   last; the masks, the arithmetic and the order that prefixes, tries and
   sets are made of; and a stable sort, which the Basis Library has not.
   The library's own: it exports none of it. *)
structure NetAddrBits =
struct
  type bits = Word32.word * Word32.word * Word32.word * Word32.word

  val zero : bits = (0w0, 0w0, 0w0, 0w0)
  val one : bits = (0w0, 0w0, 0w0, 0w1)

  fun word ((a, b, c, d) : bits, i) =
    case i of 0 => a | 1 => b | 2 => c | _ => d

  fun tabulate f : bits = (f 0, f 1, f 2, f 3)

  fun map2 f ((a, b, c, d) : bits, (e, g, h, k) : bits) : bits =
    (f (a, e), f (b, g), f (c, h), f (d, k))

  val andb = map2 Word32.andb
  val orb = map2 Word32.orb
  val xorb = map2 Word32.xorb

  fun notb ((a, b, c, d) : bits) : bits =
    (Word32.notb a, Word32.notb b, Word32.notb c, Word32.notb d)

  fun compare ((a, b, c, d) : bits, (e, g, h, k) : bits) =
    case Word32.compare (a, e) of
      EQUAL =>
        (case Word32.compare (b, g) of
           EQUAL => (case Word32.compare (c, h) of EQUAL => Word32.compare (d, k) | r => r)
         | r => r)
    | r => r

  (* the bits [lo, hi) of a word, counted from its top *)
  fun ones (lo, hi) : Word32.word =
    let
      val lo = Int.max (lo, 0)
      val hi = Int.min (hi, 32)
    in
      if hi <= lo then 0w0
      else
        Word32.andb (if hi = 32 then 0wxFFFFFFFF else Word32.<< (0wxFFFFFFFF, Word.fromInt (32 - hi)),
                     if lo = 0 then 0wxFFFFFFFF else Word32.>> (0wxFFFFFFFF, Word.fromInt lo))
    end

  (* the bits [from, from + n) of the 128, counted from the top *)
  fun span (from, n) = tabulate (fn i => ones (from - 32 * i, from + n - 32 * i))

  (* the first `len` bits of a value `width` bits wide (32 or 128) *)
  fun mask (width, len) = span (128 - width, len)

  (* the bits of a value `width` bits wide that follow its first `len` *)
  fun hostMask (width, len) = span (128 - width + len, width - len)

  (* whether the bit `i` places below the top of a value `width` bits
     wide is set *)
  fun bit (x, width, i) =
    let val g = 128 - width + i
    in Word32.andb (Word32.>> (word (x, g div 32), Word.fromInt (31 - g mod 32)), 0w1) = 0w1 end

  (* the bit `i` places below the top of a value `width` bits wide *)
  fun single (width, i) = span (128 - width + i, 1)

  fun clz (w : Word32.word) =
    if w = 0w0 then 32
    else
      let
        fun step ((w, n), s) =
          if Word32.>> (w, Word.fromInt (32 - s)) = 0w0 then (Word32.<< (w, Word.fromInt s), n + s) else (w, n)
      in #2 (List.foldl (fn (s, acc) => step (acc, s)) (w, 0) [16, 8, 4, 2, 1]) end

  fun ctz (w : Word32.word) =
    if w = 0w0 then 32 else 31 - clz (Word32.andb (w, 0w0 - w))

  (* how many of the first bits of two values `width` bits wide agree *)
  fun common (x, y, width) =
    let
      val d = xorb (x, y)
      val start = 128 - width
      fun go i =
        if i = 4 then 128
        else case word (d, i) of 0w0 => go (i + 1) | w => 32 * i + clz w
    in Int.min (go (start div 32), 128) - start end

  (* the zero bits at the bottom of a value `width` bits wide *)
  fun trailing (x, width) =
    let
      val first = (128 - width) div 32
      fun go i =
        if i < first then width
        else case word (x, i) of 0w0 => go (i - 1) | w => 32 * (3 - i) + ctz w
    in Int.min (go 3, width) end

  (* the place of the highest bit set, from the bottom; ~1 for zero *)
  fun log2 x =
    let
      fun go i =
        if i = 4 then ~1
        else case word (x, i) of 0w0 => go (i + 1) | w => 32 * (3 - i) + 31 - clz w
    in go 0 end

  (* the sum, and whether it carried out of the 128 bits *)
  fun add ((a, b, c, d) : bits, (e, g, h, k) : bits) =
    let
      fun addc (x : Word32.word, y, cin) : Word32.word * Word32.word =
        let
          val s = x + y
          val s' = s + cin
        in (s', (if s < x then 0w1 else 0w0) + (if s' < s then 0w1 else 0w0)) end
      val (d', c0) = addc (d, k, 0w0)
      val (c', c1) = addc (c, h, c0)
      val (b', c2) = addc (b, g, c1)
      val (a', c3) = addc (a, e, c2)
    in ((a', b', c', d'), c3 <> 0w0) end

  (* the difference modulo 2^128 *)
  fun sub (x, y) = #1 (add (#1 (add (x, notb y)), one))

  fun pow2 k = span (127 - k, 1)

  fun fromWord32 w : bits = (0w0, 0w0, 0w0, w)

  val w16 = IntInf.fromInt 65536

  fun wordToInf (w : Word32.word) =
    IntInf.+ (IntInf.* (IntInf.fromInt (Word32.toInt (Word32.>> (w, 0w16))), w16),
              IntInf.fromInt (Word32.toInt (Word32.andb (w, 0wxFFFF))))

  (* the word of a number below 2^32 *)
  fun infToWord (n : IntInf.int) : Word32.word =
    Word32.orb (Word32.<< (Word32.fromInt (IntInf.toInt (IntInf.div (n, w16))), 0w16),
                Word32.fromInt (IntInf.toInt (IntInf.mod (n, w16))))

  fun toInf ((a, b, c, d) : bits) =
    List.foldl (fn (w, acc) => IntInf.+ (IntInf.* (acc, IntInf.* (w16, w16)), wordToInf w))
               (IntInf.fromInt 0) [a, b, c, d]

  (* A stable merge sort. *)
  fun sort cmp l =
    let
      fun merge (xs, ys, acc) =
        case (xs, ys) of
          ([], _) => List.revAppend (acc, ys)
        | (_, []) => List.revAppend (acc, xs)
        | (x :: xs', y :: ys') =>
            if cmp (y, x) = LESS then merge (xs, ys', y :: acc) else merge (xs', ys, x :: acc)
      fun go (l, n) =
        if n <= 1 then l
        else
          let val h = n div 2
          in merge (go (List.take (l, h), h), go (List.drop (l, h), n - h), []) end
    in go (l, List.length l) end
end
