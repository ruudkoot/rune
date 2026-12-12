(* libraries: test/unit random unicode *)
(* Idna: randomized property-based laws for Punycode bijection, UTS #46
   idempotence & round-trip invariance, ASCII fast-path equivalence, and
   canonical domain equivalence. *)
structure IdnaPropsSuite =
struct
  val check = Expect.that

  val ldhChars = "abcdefghijklmnopqrstuvwxyz0123456789-"
  val unicodePool = Vector.fromList [
    0x0061, 0x0062, 0x0063, 0x0065, 0x0069, 0x006F, 0x0075, 0x0030, 0x0039, 0x002D,
    0x00E4, 0x00E9, 0x00F6, 0x00FC, 0x00DF, 0x00F1,
    0x03B1, 0x03B2, 0x03C2, 0x03C3, 0x03CC,
    0x0430, 0x0431, 0x0432, 0x0435,
    0x3042, 0x3044, 0x30A2, 0x4E2D, 0x65E5, 0x672C,
    0xAC00, 0xD55C, 0x1F600
  ]

  fun drawScalarLabel (g, maxLen) =
    let
      val (n, g) = Random.int (1, maxLen) g
      val poolLen = Vector.length unicodePool
      fun go (0, g, acc) = (List.rev acc, g)
        | go (k, g, acc) =
            let val (idx, g) = Random.int (0, poolLen - 1) g
            in go (k - 1, g, Vector.sub (unicodePool, idx) :: acc) end
    in
      go (n, g, [])
    end

  fun drawAsciiLdhLabel g =
    let
      val (n, g) = Random.int (1, 16) g
      val m = String.size ldhChars
      fun drawChar (g, allowHyphen) =
        let
          val hi = if allowHyphen then m - 1 else m - 2
          val (idx, g) = Random.int (0, hi) g
        in
          (String.sub (ldhChars, idx), g)
        end
      fun go (i, g, acc) =
        if i >= n then (String.implode (List.rev acc), g)
        else
          let
            val allowH = i > 0 andalso i < n - 1 andalso i <> 2 andalso i <> 3
            val (c, g) = drawChar (g, allowH)
          in
            go (i + 1, g, c :: acc)
          end
    in
      go (0, g, [])
    end

  fun upperExtended s =
    let
      val n = String.size s
      fun findLastDash i =
        if i < 0 then ~1
        else if String.sub (s, i) = #"-" then i
        else findLastDash (i - 1)
      val d = findLastDash (n - 1)
    in
      if d < 0 then Ascii.toUpper s
      else String.substring (s, 0, d + 1) ^ Ascii.toUpper (String.extract (s, d + 1, NONE))
    end

  fun punycodeBijection () =
    let
      fun go (0, _) = true
        | go (k, g) =
            let
              val (cps, g) = drawScalarLabel (g, 24)
              val utf8 = Utf8.implode cps
              val enc = Punycode.encode utf8
              val dec = Punycode.decode enc
              val decUpperExt = Punycode.decode (upperExtended enc)
            in
              dec = utf8
              andalso decUpperExt = utf8
              andalso Punycode.decodeCodes enc = cps
              andalso go (k - 1, g)
            end
    in
      check ("500 random Unicode strings satisfy Punycode decode(encode(s)) = s",
             go (500, Random.fromSeed 0w3492001))
    end

  fun uts46IdempotenceAndRoundTrip () =
    let
      fun go (0, _) = true
        | go (k, g) =
            let
              val (l1, g) = drawScalarLabel (g, 10)
              val (l2, g) = drawAsciiLdhLabel g
              val raw = Utf8.implode l1 ^ "." ^ l2
              val rA = Idna.toAsciiResult Idna.default raw
            in
              if null (#errors rA) then
                let
                  val a = #ascii rA
                  val u = Idna.toUnicode a
                  val a2 = Idna.toAscii u
                  val u2 = Idna.toUnicode u
                  val a3 = Idna.toAscii a
                in
                  a = a2 andalso a = a3 andalso u = u2
                  andalso Idna.equalDomain (raw, a)
                  andalso Idna.equalDomain (a, u)
                  andalso go (k - 1, g)
                end
              else
                go (k - 1, g)
            end
    in
      check ("400 random Unicode domains satisfy ToASCII/ToUnicode idempotence & round-trip",
             go (400, Random.fromSeed 0w461800))
    end

  fun asciiFastPathEquivalence () =
    let
      fun go (0, _) = true
        | go (k, g) =
            let
              val (l1, g) = drawAsciiLdhLabel g
              val (l2, g) = drawAsciiLdhLabel g
              val dom = l1 ^ "." ^ l2
              val upper = Ascii.toUpper dom
              val fastA = Idna.toAscii dom
              val slowA = Idna.toAscii upper
              val fastU = Idna.toUnicode dom
              val slowU = Idna.toUnicode upper
            in
              fastA = dom andalso fastA = slowA
              andalso fastU = dom andalso fastU = slowU
              andalso Idna.equalDomain (dom, upper)
              andalso go (k - 1, g)
            end
    in
      check ("400 random ASCII LDH domains match between fast path and uppercase full path",
             go (400, Random.fromSeed 0w103500))
    end

  val tests =
    Test.describe "idna/props"
      [Test.it "punycode-bijection" punycodeBijection,
       Test.it "uts46-idempotence-roundtrip" uts46IdempotenceAndRoundTrip,
       Test.it "ascii-fast-path-equivalence" asciiFastPathEquivalence]
end

structure IdnaPropsMain = Main (struct val name = "idna/props" val tests = IdnaPropsSuite.tests end)
val () = IdnaPropsMain.main ()
