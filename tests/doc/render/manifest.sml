(* A manifest of the figures site (tests/doc/figures.lib) with the row of
   str-FiguresDoc given the content hash and the size of another SVG, so that
   `runedoc --check` reaches the safety verifier with it: the runner's
   doc/figures-lifecycle (tests/runner/tools.sml) compiles it and runs it as
   `manifest SVG MANIFEST-IN MANIFEST-OUT`. Its hash is the one runedoc gives an
   artifact, on a word of any width. *)
local
  val width = Word.wordSize
  fun w63 (h, m, l) = Word.orb (Word.orb (Word.<< (Word.fromInt h, 0w42), Word.<< (Word.fromInt m, 0w21)), Word.fromInt l)
  fun l63 (h, m, l) = Word64.orb (Word64.orb (Word64.<< (Word64.fromInt h, 0w42), Word64.<< (Word64.fromInt m, 0w21)), Word64.fromInt l)
  val p1 = w63 (0x78dde, 0xd8c2f, 0xbca87)
  val p2 = w63 (0x10acab, 0x11e93e, 0x14eb4f)
  val p3 = w63 (0x59599, 0x1d8cf1, 0x1779f9)
  val p4 = w63 (0x17af2, 0x13be15, 0x12ae63)
  val m63 = w63 (0x1fffff, 0x1fffff, 0x1fffff)
  val l1 = l63 (0x78dde, 0xd8c2f, 0xbca87)
  val l2 = l63 (0x10acab, 0x11e93e, 0x14eb4f)
  val l3 = l63 (0x59599, 0x1d8cf1, 0x1779f9)
  val l4 = l63 (0x17af2, 0x13be15, 0x12ae63)
  val lm = l63 (0x1fffff, 0x1fffff, 0x1fffff)
  fun hexOf nibble = CharVector.tabulate (16, fn i => String.sub ("0123456789abcdef", nibble (60 - 4 * i)))
  fun hexWord w = hexOf (fn s => Word.toInt (Word.andb (Word.>> (w, Word.fromInt s), 0wxF)))
  fun hexLong w = hexOf (fn s => Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt s), 0wxF)))
  fun steps63 s =
    let
      val len = String.size s
      fun byte i = Word.fromInt (Char.ord (String.sub (s, i)))
      fun step (a, b, x) =
        let val a = a + x * p2 and b = b + x * p4
        in (Word.orb (Word.<< (a, 0w31), Word.>> (a, 0w32)) * p1, Word.orb (Word.<< (b, 0w27), Word.>> (b, 0w36)) * p3) end
      fun go (i, a, b) =
        if i + 7 > len then (i, a, b)
        else
          let val x = (((((byte (i + 6) * 0w256 + byte (i + 5)) * 0w256 + byte (i + 4)) * 0w256 + byte (i + 3)) * 0w256 + byte (i + 2)) * 0w256 + byte (i + 1)) * 0w256 + byte i
              val (a, b) = step (a, b, x)
          in go (i + 7, a, b) end
      fun tl (i, m, acc) = if m < i then acc else tl (i, m - 1, acc * 0w256 + byte m)
      val (i, a, b) = go (0, p1, p3)
      val (a, b) = if i < len then step (a, b, tl (i, len - 1, 0w0)) else (a, b)
      val (a, b) = step (a, b, Word.fromInt len)
      fun ending h = let val h = Word.xorb (h, Word.>> (h, 0w33)) * p2 val h = Word.xorb (h, Word.>> (h, 0w29)) * p3 in Word.xorb (h, Word.>> (h, 0w32)) end
    in hexWord (ending a) ^ hexWord (ending b) end
  fun stepsWide s =
    let
      val len = String.size s
      fun byte i = Word.fromInt (Char.ord (String.sub (s, i)))
      fun step (a, b, x) =
        let val a = Word.andb (a + x * p2, m63) and b = Word.andb (b + x * p4, m63)
        in (Word.orb (Word.<< (a, 0w31), Word.>> (a, 0w32)) * p1, Word.orb (Word.<< (b, 0w27), Word.>> (b, 0w36)) * p3) end
      fun go (i, a, b) =
        if i + 7 > len then (i, a, b)
        else
          let val x = (((((byte (i + 6) * 0w256 + byte (i + 5)) * 0w256 + byte (i + 4)) * 0w256 + byte (i + 3)) * 0w256 + byte (i + 2)) * 0w256 + byte (i + 1)) * 0w256 + byte i
              val (a, b) = step (a, b, x)
          in go (i + 7, a, b) end
      fun tl (i, m, acc) = if m < i then acc else tl (i, m - 1, acc * 0w256 + byte m)
      val (i, a, b) = go (0, p1, p3)
      val (a, b) = if i < len then step (a, b, tl (i, len - 1, 0w0)) else (a, b)
      val (a, b) = step (a, b, Word.fromInt len)
      fun ending h =
        let val h = Word.andb (h, m63) val h = Word.andb (Word.xorb (h, Word.>> (h, 0w33)) * p2, m63)
            val h = Word.andb (Word.xorb (h, Word.>> (h, 0w29)) * p3, m63) in Word.xorb (h, Word.>> (h, 0w32)) end
    in hexWord (ending a) ^ hexWord (ending b) end
  fun stepsNarrow s =
    let
      val len = String.size s
      fun stepLong (a, b, x) =
        let val a = Word64.andb (Word64.+ (a, Word64.* (x, l2)), lm) and b = Word64.andb (Word64.+ (b, Word64.* (x, l4)), lm)
        in (Word64.* (Word64.orb (Word64.<< (a, 0w31), Word64.>> (a, 0w32)), l1), Word64.* (Word64.orb (Word64.<< (b, 0w27), Word64.>> (b, 0w36)), l3)) end
      fun go (i, a, b, p, k) =
        if i = len then (a, b, p, k)
        else
          let val p = Word64.orb (p, Word64.<< (Word64.fromInt (Char.ord (String.sub (s, i))), Word.fromInt (8 * k)))
          in if k = 6 then let val (a, b) = stepLong (a, b, p) in go (i + 1, a, b, 0w0, 0) end else go (i + 1, a, b, p, k + 1) end
      val (a, b, p, k) = go (0, l1, l3, 0w0, 0)
      val (a, b) = if k > 0 then stepLong (a, b, p) else (a, b)
      val (a, b) = stepLong (a, b, Word64.fromInt len)
      fun ending h =
        let val h = Word64.andb (h, lm) val h = Word64.andb (Word64.* (Word64.xorb (h, Word64.>> (h, 0w33)), l2), lm)
            val h = Word64.andb (Word64.* (Word64.xorb (h, Word64.>> (h, 0w29)), l3), lm) in Word64.xorb (h, Word64.>> (h, 0w32)) end
    in hexLong (ending a) ^ hexLong (ending b) end
in
  fun hashBytes s = if width = 63 then steps63 s else if width > 63 then stepsWide s else stepsNarrow s
end

val () =
  case CommandLine.arguments () of
    [svgFile, manifestIn, manifestOut] =>
      let
        val ins = TextIO.openIn svgFile
        val svg = TextIO.inputAll ins before TextIO.closeIn ins
        val ch = hashBytes svg
        val nb = Int.toString (String.size svg)
        val insM = TextIO.openIn manifestIn
        val text = TextIO.inputAll insM before TextIO.closeIn insM
        val lines = String.fields (fn c => c = #"\n") text
        fun rewrite l =
          case String.fields (fn c => c = #"\t") l of
            [id, kind, page, anchor, sh, path, _, _] =>
              if id = "str-FiguresDoc" then
                String.concatWith "\t" [id, kind, page, anchor, sh, path, ch, nb]
              else l
          | _ => l
        val outs = TextIO.openOut manifestOut
      in
        TextIO.output (outs, String.concatWith "\n" (List.map rewrite lines));
        TextIO.closeOut outs
      end
  | _ => OS.Process.exit OS.Process.failure
