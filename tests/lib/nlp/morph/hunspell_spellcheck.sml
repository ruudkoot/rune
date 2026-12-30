(* libraries: test/unit collections unicode encoding io compress nlp nlp/morph *)
(* Unit tests for NlpSimilarity, Hunspell, and Spellcheck (M9). *)
structure NlpHunspellSpellcheckTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure Sim = NlpSimilarity
  structure H = Hunspell
  structure Sp = Spellcheck
  structure E = NlpError
  structure L = NlpLimits
  structure D = NlpDoc
  structure S = NlpSpan

  fun isErr cat (E.Error {category = c, ...}) = c = cat
    | isErr _ _ = false

  fun approxEq (a : real, b : real, eps : real) : bool =
    Real.abs (a - b) <= eps

  fun testSimilarity () =
    let
      val alignKitten = Sim.editAlignment ("kitten", "sitting")
      val alignOpsCount =
        List.foldl (fn (opItem, acc) =>
          case opItem of
            Sim.Match _ => acc
          | _ => acc + 1) 0 alignKitten
    in
      check ("levenshtein basic and empty",
        Sim.levenshtein ("", "") = 0
        andalso Sim.levenshtein ("abc", "") = 3
        andalso Sim.levenshtein ("", "xyz") = 3
        andalso Sim.levenshtein ("kitten", "sitting") = 3);
      check ("levenshtein unicode scalars",
        Sim.levenshtein ("caf\195\169", "cafe") = 1
        andalso Sim.levenshtein ("a\240\159\152\128b", "a\240\159\152\129b") = 1);
      check ("osa vs damerauLevenshtein on ca/abc",
        Sim.osa ("ab", "ba") = 1
        andalso Sim.osa ("ca", "abc") = 3
        andalso Sim.damerauLevenshtein ("ca", "abc") = 2
        andalso Sim.damerauLevenshtein ("acb", "abc") = 1);
      check ("editAlignment transpose and cost",
        Sim.editAlignment ("ab", "ba") = [Sim.Transpose ("a", "b")]
        andalso alignOpsCount = Sim.osa ("kitten", "sitting"));
      check ("hamming",
        Sim.hamming ("karolin", "kathrin") = SOME 3
        andalso Sim.hamming ("1011", "1011") = SOME 0
        andalso Sim.hamming ("a", "ab") = NONE);
      check ("jaro and jaroWinkler",
        approxEq (Sim.jaro ("", ""), 1.0, 1e~9)
        andalso approxEq (Sim.jaro ("abc", ""), 0.0, 1e~9)
        andalso approxEq (Sim.jaro ("martha", "marhta"), 0.944444444, 1e~5)
        andalso Sim.jaroWinkler ("martha", "marhta") > Sim.jaro ("martha", "marhta")
        andalso approxEq (Sim.jaroWinkler ("martha", "marhta"), 0.961111111, 1e~5));
      raises ("jaroWinklerWith rejects invalid prefixScale", isErr E.Format, fn () =>
        Sim.jaroWinklerWith {prefixScale = 0.5, boostThreshold = 0.7} ("a", "b"));
      check ("lcsLength",
        Sim.lcsLength ("ABCDGH", "AEDFHR") = 3
        andalso Sim.lcsLength ("AGGTAB", "GXTXAYB") = 4
        andalso Sim.lcsLength ("", "abc") = 0);
      check ("ngramCosine Jaccard Dice",
        approxEq (Sim.ngramCosine 2 ("abc", "abc"), 1.0, 1e~9)
        andalso approxEq (Sim.ngramJaccard 2 ("abc", "abc"), 1.0, 1e~9)
        andalso approxEq (Sim.ngramDice 2 ("abc", "abc"), 1.0, 1e~9)
        andalso approxEq (Sim.ngramCosine 2 ("abc", "xyz"), 0.0, 1e~9)
        andalso Sim.ngramCosine 2 ("night", "nacht") > 0.2
        andalso Sim.ngramJaccard 2 ("night", "nacht") > 0.14
        andalso Sim.ngramDice 2 ("night", "nacht") > 0.24);
      raises ("ngramCosine rejects n < 1", isErr E.Format, fn () => Sim.ngramCosine 0 ("a", "b"));
      check ("soundex",
        Sim.soundex "Robert" = "R163"
        andalso Sim.soundex "Rupert" = "R163"
        andalso Sim.soundex "Rubin" = "R150"
        andalso Sim.soundex "Ashcraft" = "A261"
        andalso Sim.soundex "Ashcroft" = "A261"
        andalso Sim.soundex "Tymczak" = "T522"
        andalso Sim.soundex "Pfister" = "P236"
        andalso Sim.soundex "" = "");
      check ("nysiis",
        Sim.nysiis "Watkins" = "WATCAN"
        andalso Sim.nysiis "MacDonald" = "MCDANALD"
        andalso Sim.nysiis "Knight" = "NAGT"
        andalso Sim.nysiis "" = "");
      check ("metaphone",
        Sim.metaphone "knight" = "NT"
        andalso Sim.metaphone "school" = "SKL"
        andalso Sim.metaphone "phone" = "FN"
        andalso Sim.metaphone "dumb" = "TM");
      check ("doubleMetaphone",
        Sim.doubleMetaphone "Smith" = ("SM0", "XMT")
        andalso Sim.doubleMetaphone "Schmidt" = ("XMT", "SMT")
        andalso Sim.doubleMetaphone "Catherine" = ("K0RN", "KTRN")
        andalso Sim.doubleMetaphone "Michael" = ("MKL", "MXL")
        andalso Sim.doubleMetaphone "" = ("", ""))
    end

  fun testHunspellFlagModes () =
    let
      (* 1. Default ASCII 1-byte flags + cross-product + continuation *)
      val affAscii = String.concat [
        "SET UTF-8\n",
        "PFX U Y 1\nPFX U 0 un .\n",
        "SFX P Y 1\nSFX P y iness [^aeiou]y\n",
        "SFX N Y 1\nSFX N 0 ness/S .\n",
        "SFX S Y 1\nSFX S 0 es .\n"
      ]
      val dicAscii = "2\nhappy/UP\ngood/N\n"
      val dAscii = H.loadStrings {limits = L.strict, aff = affAscii, dic = dicAscii}

      (* 2. FLAG long (2-char flags) *)
      val affLong = String.concat [
        "SET UTF-8\n",
        "FLAG long\n",
        "PFX AA Y 1\nPFX AA 0 re .\n",
        "SFX BB Y 1\nSFX BB 0 ing .\n"
      ]
      val dicLong = "1\nplay/AABB\n"
      val dLong = H.loadStrings {limits = L.strict, aff = affLong, dic = dicLong}

      (* 3. FLAG num (comma-separated integers) + COMPOUNDRULE *)
      val affNum = String.concat [
        "SET UTF-8\n",
        "FLAG num\n",
        "COMPOUNDMIN 1\n",
        "ONLYINCOMPOUND 99\n",
        "COMPOUNDRULE 1\n",
        "COMPOUNDRULE (10)*(20)\n",
        "SFX 30 Y 1\nSFX 30 0 s .\n"
      ]
      val dicNum = "3\n1/10\nth/20,99\ncat/30\n"
      val dNum = H.loadStrings {limits = L.strict, aff = affNum, dic = dicNum}

      (* 4. FLAG UTF-8 *)
      val affUtf8 = String.concat [
        "SET UTF-8\n",
        "FLAG UTF-8\n",
        "SFX \195\169 Y 1\nSFX \195\169 0 s .\n",
        "PFX \206\177 Y 1\nPFX \206\177 0 pre .\n"
      ]
      val dicUtf8 = "1\ntest/\195\169\206\177\n"
      val dUtf8 = H.loadStrings {limits = L.strict, aff = affUtf8, dic = dicUtf8}
    in
      check ("ASCII flags + cross-product + continuation",
        H.check dAscii "unhappiness"
        andalso H.check dAscii "goodness"
        andalso H.check dAscii "goodnesses"
        andalso not (H.check dAscii "goodes"));
      check ("FLAG long",
        H.check dLong "play"
        andalso H.check dLong "replay"
        andalso H.check dLong "playing"
        andalso H.check dLong "replaying");
      check ("FLAG num + COMPOUNDRULE + ONLYINCOMPOUND",
        H.check dNum "cats"
        andalso H.check dNum "1th"
        andalso H.check dNum "11th"
        andalso not (H.check dNum "th"));
      check ("FLAG UTF-8",
        H.check dUtf8 "tests"
        andalso H.check dUtf8 "pretest"
        andalso H.check dUtf8 "pretests")
    end

  fun testHunspellFeatures () =
    let
      (* CIRCUMFIX, NEEDAFFIX, FORBIDDENWORD, KEEPCASE, ONLYINCOMPOUND, NOSUGGEST *)
      val affMorph = String.concat [
        "SET UTF-8\n",
        "CIRCUMFIX X\n",
        "NEEDAFFIX N\n",
        "FORBIDDENWORD F\n",
        "KEEPCASE K\n",
        "ONLYINCOMPOUND C\n",
        "NOSUGGEST !\n",
        "ICONV 1\nICONV \226\128\153 '\n",
        "OCONV 1\nOCONV ' \226\128\153\n",
        "IGNORE \214\184\n",
        "PFX G Y 1\nPFX G 0 ge/X .\n",
        "SFX T Y 1\nSFX T 0 t/X .\n",
        "SFX S Y 1\nSFX S 0 s .\n",
        "TRY etaoinsrhdlucmfwypvbgkjqxz'\n",
        "KEY qwertyuiop|asdfghjkl|zxcvbnm\n",
        "REP 2\nREP ph f\nREP ^teh$ the\n",
        "MAP 1\nMAP a\195\160\195\161\n",
        "PHONE 2\nPHONE PH F\nPHONE F F\n"
      ]
      val dicMorph = String.concat [
        "9\n",
        "mach/GTN\n",
        "iPhone/K\n",
        "badword/F\n",
        "secret/!\n",
        "secrete\n",
        "don't\n",
        "cat/S\n",
        "phone\n",
        "the\n"
      ]
      val d = H.loadStrings {limits = L.strict, aff = affMorph, dic = dicMorph}
      val sugsBad = H.suggest d {maxSuggestions = 10} "secretee"
      val sugsNoSug = H.suggest d {maxSuggestions = 10} "secrett"
      val sugsRep = H.suggest d {maxSuggestions = 5} "fone"
      val sugsTeh = H.suggest d {maxSuggestions = 5} "teh"
      val sugsOconv = H.suggest d {maxSuggestions = 5} "dont"
      val dAdded = H.addWordWithAffix (H.addWord (d, "rune"), "bat", "cat")
    in
      check ("CIRCUMFIX + NEEDAFFIX",
        H.check d "gemacht"
        andalso not (H.check d "mach")
        andalso not (H.check d "gemach")
        andalso not (H.check d "macht"));
      check ("FORBIDDENWORD and KEEPCASE",
        not (H.check d "badword")
        andalso H.check d "iPhone"
        andalso not (H.check d "IPHONE")
        andalso not (H.check d "Iphone"));
      check ("ICONV and IGNORE",
        H.check d "don\226\128\153t"
        andalso H.check d "ca\214\184t"
        andalso H.check d "ca\214\184ts");
      check ("NOSUGGEST excluded from suggest",
        not (List.exists (fn s => s = "secret") sugsNoSug)
        andalso List.exists (fn s => s = "secrete") sugsBad);
      check ("REP and OCONV suggestions",
        List.exists (fn s => s = "phone") sugsRep
        andalso List.exists (fn s => s = "the") sugsTeh
        andalso List.exists (fn s => s = "don\226\128\153t") sugsOconv);
      check ("addWord and addWordWithAffix",
        H.check dAdded "rune"
        andalso H.check dAdded "Rune"
        andalso H.check dAdded "bats");
      raises ("addWordWithAffix unknown example raises Vocab", isErr E.Vocab, fn () =>
        H.addWordWithAffix (d, "foo", "nonexistent_word"))
    end

  fun testHunspellCompoundsAndMorph () =
    let
      val affComp = String.concat [
        "SET UTF-8\n",
        "COMPOUNDFLAG C\n",
        "COMPOUNDBEGIN B\n",
        "COMPOUNDMIDDLE M\n",
        "COMPOUNDEND E\n",
        "COMPOUNDMIN 3\n",
        "COMPOUNDWORDMAX 4\n",
        "CHECKCOMPOUNDDUP\n",
        "CHECKCOMPOUNDCASE\n",
        "CHECKCOMPOUNDTRIPLE\n",
        "SFX S Y 1\nSFX S 0 s .\n"
      ]
      val dicComp = String.concat [
        "7\n",
        "book/C\n",
        "worm/C\n",
        "fall/C\n",
        "line/C\n",
        "start/B\n",
        "mid/M\n",
        "end/E\n"
      ]
      val dc = H.loadStrings {limits = L.strict, aff = affComp, dic = dicComp}

      val affGen = String.concat [
        "SET UTF-8\n",
        "PFX U Y 1\nPFX U 0 un .\n",
        "SFX D Y 2\nSFX D 0 d e\nSFX D 0 ed [^e]\n",
        "SFX G Y 2\nSFX G e ing e\nSFX G 0 ing [^e]\n"
      ]
      val dicGen = "3\nwalk/DG\ntalk/DG\nlove/DG\n"
      val dg = H.loadStrings {limits = L.strict, aff = affGen, dic = dicGen}
      val an = H.analyze dg "talking"
    in
      check ("flag compounds + BME + CHECKCOMPOUNDDUP/CASE/TRIPLE",
        H.check dc "bookworm"
        andalso H.check dc "startmidend"
        andalso not (H.check dc "bookbook")
        andalso not (H.check dc "bookWorm")
        andalso not (H.check dc "fallline")
        andalso not (H.check dc "midstart"));
      check ("BREAK hyphen splitting",
        H.check dc "book-worm"
        andalso not (H.check dc "book-unknown"));
      check ("stem, analyze, generate",
        H.stem dg "talking" = ["talk"]
        andalso length an = 1
        andalso #stem (hd an) = "talk"
        andalso #suffixes (hd an) = ["ing"]
        andalso H.generate dg ("walk", "talked") = ["walked"]
        andalso H.generate dg ("love", "walking") = ["loving"])
    end

  fun testHunspellCompoundAffixAndBreakRegressions () =
    let
      (* Regression 1: inner affixes in compounds require COMPOUNDPERMITFLAG *)
      val affNoPermit = String.concat [
        "SET UTF-8\n",
        "COMPOUNDFLAG C\n",
        "COMPOUNDMIN 2\n",
        "PFX P Y 1\nPFX P 0 un .\n",
        "SFX S Y 1\nSFX S 0 s .\n"
      ]
      val dicNoPermit = "2\ncat/CPS\ndog/CPS\n"
      val dNoPermit = H.loadStrings {limits = L.strict, aff = affNoPermit, dic = dicNoPermit}

      val affPermit = String.concat [
        "SET UTF-8\n",
        "COMPOUNDFLAG C\n",
        "COMPOUNDPERMITFLAG Q\n",
        "COMPOUNDFORBIDFLAG F\n",
        "COMPOUNDMIN 2\n",
        "PFX P Y 1\nPFX P 0 un/Q .\n",
        "PFX R Y 1\nPFX R 0 re/F .\n",
        "SFX S Y 1\nSFX S 0 s/Q .\n",
        "SFX T Y 1\nSFX T 0 ing/F .\n",
        "SFX Z Y 1\nSFX Z 0 ed .\n"
      ]
      val dicPermit = "2\ncat/CPRSTZ\ndog/CPRSTZ\n"
      val dPermit = H.loadStrings {limits = L.strict, aff = affPermit, dic = dicPermit}

      val affBmeForbid = String.concat [
        "SET UTF-8\n",
        "COMPOUNDBEGIN B\n",
        "COMPOUNDEND E\n",
        "COMPOUNDPERMITFLAG Q\n",
        "COMPOUNDFORBIDFLAG F\n",
        "COMPOUNDMIN 2\n",
        "SFX S Y 1\nSFX S 0 s/Q .\n",
        "SFX T Y 1\nSFX T 0 ing/F .\n"
      ]
      val dicBmeForbid = "2\ncat/BS\ndog/ET\n"
      val dBmeForbid = H.loadStrings {limits = L.strict, aff = affBmeForbid, dic = dicBmeForbid}

      val affRuleForbid = String.concat [
        "SET UTF-8\n",
        "COMPOUNDMIN 2\n",
        "COMPOUNDFORBIDFLAG F\n",
        "COMPOUNDRULE 1\n",
        "COMPOUNDRULE AB\n",
        "PFX P Y 1\nPFX P 0 un/F .\n",
        "SFX S Y 1\nSFX S 0 s/F .\n"
      ]
      val dicRuleForbid = "2\ncat/AP\ndog/BS\n"
      val dRuleForbid = H.loadStrings {limits = L.strict, aff = affRuleForbid, dic = dicRuleForbid}

      (* Regression 2: BREAK must not drop empty segments on repeated break tokens *)
      val affBreak = "SET UTF-8\nBREAK 2\nBREAK -\nBREAK --\n"
      val dicBreak = "2\ncat\ndog\n"
      val dBreak = H.loadStrings {limits = L.strict, aff = affBreak, dic = dicBreak}

      val affBreakAnchored = "SET UTF-8\nBREAK 3\nBREAK -\nBREAK ^-\nBREAK -$\n"
      val dBreakAnchored = H.loadStrings {limits = L.strict, aff = affBreakAnchored, dic = dicBreak}
    in
      check ("compound inner affixes forbidden without COMPOUNDPERMITFLAG",
        H.check dNoPermit "catdog"
        andalso H.check dNoPermit "catdogs"
        andalso H.check dNoPermit "uncatdog"
        andalso H.check dNoPermit "uncatdogs"
        andalso not (H.check dNoPermit "catsdog")
        andalso not (H.check dNoPermit "catsdogs")
        andalso not (H.check dNoPermit "catundog")
        andalso not (H.check dNoPermit "uncatundog"));
      check ("compound inner affixes permitted with COMPOUNDPERMITFLAG and blocked by COMPOUNDFORBIDFLAG",
        H.check dPermit "catsdog"
        andalso H.check dPermit "catsdogs"
        andalso H.check dPermit "catundog"
        andalso H.check dPermit "catdoged"
        andalso not (H.check dPermit "recatdog")
        andalso not (H.check dPermit "catdoging")
        andalso not (H.check dPermit "catsdoging")
        andalso H.check dBmeForbid "catdog"
        andalso H.check dBmeForbid "catsdog"
        andalso not (H.check dBmeForbid "catdoging")
        andalso H.check dRuleForbid "catdog"
        andalso not (H.check dRuleForbid "uncatdog")
        andalso not (H.check dRuleForbid "catdogs")
        andalso not (H.check (H.loadStrings {
          limits = L.strict,
          aff = "SET UTF-8\nCOMPOUNDFLAG C\nCOMPOUNDPERMITFLAG Q\nCOMPOUNDMIN 2\nSFX Z Y 1\nSFX Z 0 ed .\n",
          dic = "2\ncat/CZ\ndog/CZ\n"
        }) "cateddog"));
      check ("BREAK without anchors rejects repeated/leading/trailing breaks",
        H.check dBreak "cat-dog"
        andalso H.check dBreak "cat--dog"
        andalso not (H.check dBreak "cat---dog")
        andalso not (H.check dBreak "cat----dog")
        andalso not (H.check dBreak "-cat")
        andalso not (H.check dBreak "--cat")
        andalso not (H.check dBreak "cat-")
        andalso not (H.check dBreak "-")
        andalso not (H.check dBreak "--"));
      check ("BREAK with ^- and -$ anchors allows leading/trailing and repeated breaks",
        H.check dBreakAnchored "cat-dog"
        andalso H.check dBreakAnchored "cat--dog"
        andalso H.check dBreakAnchored "cat---dog"
        andalso H.check dBreakAnchored "-cat"
        andalso H.check dBreakAnchored "--cat"
        andalso H.check dBreakAnchored "cat-"
        andalso H.check dBreakAnchored "-cat-dog-")
    end

  fun testHunspellCharsetsGzipAndBombs () =
    let
      val tmpDir = "/tmp/rune_m9_hunspell_test"
      val () = FileIo.mkdirs tmpDir
      val isoAffPath = tmpDir ^ "/iso.aff"
      val isoDicPath = tmpDir ^ "/iso.dic"
      val gzAffPath = tmpDir ^ "/gz.aff.gz"
      val gzDicPath = tmpDir ^ "/gz.dic.gz"
      val bombGzPath = tmpDir ^ "/bomb.dic.gz"
      val isoAffBytes = Encoding.encodeString (Encoding.Iso8859_1, "SET ISO8859-1\nSFX S Y 1\nSFX S 0 s .\n")
      val isoDicBytes = Encoding.encodeString (Encoding.Iso8859_1, "1\ncaf\195\169/S\n")
      val gzAffBytes = Gzip.compress Deflate.Default isoAffBytes
      val gzDicBytes = Gzip.compress Deflate.Default isoDicBytes
      (* 2 MiB zeros gzipped compresses tiny but exceeds strict maxDecompressedBytes (1 MiB) *)
      val hugeZeros = Word8Vector.tabulate (2 * 1024 * 1024, fn _ => 0w65)
      val bombGzBytes = Gzip.compress Deflate.Default hugeZeros
      val () = (
        FileIo.writeBytes (isoAffPath, isoAffBytes);
        FileIo.writeBytes (isoDicPath, isoDicBytes);
        FileIo.writeBytes (gzAffPath, gzAffBytes);
        FileIo.writeBytes (gzDicPath, gzDicBytes);
        FileIo.writeBytes (bombGzPath, bombGzBytes)
      )
      val dIso = H.loadFiles {limits = L.strict, affPath = isoAffPath, dicPath = isoDicPath}
      val dGz = H.loadFiles {limits = L.strict, affPath = gzAffPath, dicPath = gzDicPath}
      val () = (
        check ("ISO8859-1 loadFiles + check",
          H.check dIso "caf\195\169" andalso H.check dIso "caf\195\169s");
        check ("gzipped .aff.gz/.dic.gz loadFiles + check",
          H.check dGz "caf\195\169" andalso H.check dGz "caf\195\169s");
        raises ("rejects PFX count bomb", isErr E.LimitExceeded, fn () =>
          H.loadStrings {limits = L.strict, aff = "PFX A Y 999999999\n", dic = "0\n"});
        raises ("rejects .dic vocab bomb", isErr E.LimitExceeded, fn () =>
          H.loadStrings {limits = L.strict, aff = "", dic = "999999999\n"});
        raises ("rejects gzip decompression bomb", isErr E.LimitExceeded, fn () =>
          H.loadFiles {limits = L.strict, affPath = gzAffPath, dicPath = bombGzPath});
        FileIo.removeTree tmpDir
      )
    in
      ()
    end

  fun testHunspellLiveEnUs () =
    let
      val affPath = "/usr/share/hunspell/en_US.aff"
      val dicPath = "/usr/share/hunspell/en_US.dic"
      val exists =
        (ignore (FileIo.readPrefixBytes (4, affPath));
         ignore (FileIo.readPrefixBytes (4, dicPath));
         true)
        handle _ => false
    in
      if not exists then ()
      else
        let
          val d = H.loadFiles {limits = L.defaults, affPath = affPath, dicPath = dicPath}
          val sugsRecieve = H.suggest d {maxSuggestions = 8} "recieve"
          val sugsTeh = H.suggest d {maxSuggestions = 8} "teh"
          val sugsSpel = H.suggest d {maxSuggestions = 8} "spel"
        in
          check ("en_US check valid words, affixes, BREAK, ICONV, COMPOUNDRULE",
            H.check d "hello"
            andalso H.check d "unhappiness"
            andalso H.check d "recreating"
            andalso H.check d "mother-in-law"
            andalso H.check d "don\226\128\153t"
            andalso H.check d "21st"
            andalso H.check d "11th"
            andalso H.check d "100th"
            andalso not (H.check d "21th")
            andalso not (H.check d "recieve"));
          check ("en_US stem and analyze",
            List.exists (fn s => s = "happy") (H.stem d "unhappiness")
            andalso List.exists (fn s => s = "create") (H.stem d "recreating")
            andalso length (H.analyze d "recreating") >= 1);
          check ("en_US suggestions",
            List.exists (fn s => s = "receive") sugsRecieve
            andalso List.exists (fn s => s = "the") sugsTeh
            andalso List.exists (fn s => s = "spell") sugsSpel)
        end
    end

  fun testSpellcheck () =
    let
      val freq = [
        ("hello", 500),
        ("world", 400),
        ("there", 300),
        ("their", 100),
        ("spellchecking", 80),
        ("caf\195\169", 50)
      ]
      val ss = Sp.buildSymSpell {maxEditDistance = 2, prefixLength = 7} freq
      val hitsTher = Sp.lookupSymSpell ss {maxEditDistance = 1, maxSuggestions = 5} "ther"
      val hitsCafe = Sp.lookupSymSpell ss {maxEditDistance = 1, maxSuggestions = 3} "cafe"
      val hitsLong = Sp.lookupSymSpell ss {maxEditDistance = 2, maxSuggestions = 3} "spelcheking"

      val bkLev = Sp.buildBkTree Sp.Levenshtein ["book", "books", "cake", "boo", "cape"]
      val bkDam = Sp.buildBkTree Sp.DamerauLevenshtein ["ca", "abc", "xyz"]
      val bkOsa = Sp.buildBkTree Sp.Osa ["ca", "ac", "abc"]

      val chk = Sp.addUserWords ["Rune", "SML"]
        (Sp.fromFrequencyList {maxEditDistance = 2, prefixLength = 7} freq)
      val diagsRaw = Sp.checkDoc chk {maxSuggestions = 3} (D.empty "Hello wrld, welcome to Rune!")
      val tokDoc = D.fromTokens {
        text = "Hello wrld",
        tokens = Vector.fromList [
          {id = 1, form = "Hello", span = S.byteSpan (0, 5), lemma = NONE, upos = SOME "INTJ",
           xpos = NONE, feats = [], head = NONE, deprel = NONE, spaceAfter = true},
          {id = 2, form = "wrld", span = S.byteSpan (6, 10), lemma = NONE, upos = SOME "NOUN",
           xpos = NONE, feats = [], head = NONE, deprel = NONE, spaceAfter = false}
        ],
        sentences = Vector.fromList [{startToken = 0, endToken = 2, span = S.byteSpan (0, 10)}]
      }
      val diagsTok = Sp.checkDoc chk {maxSuggestions = 3} tokDoc
    in
      check ("SymSpell lookup ranks by distance then frequency",
        length hitsTher >= 1
        andalso #term (hd hitsTher) = "there"
        andalso #distance (hd hitsTher) = 1
        andalso length hitsCafe = 1
        andalso #term (hd hitsCafe) = "caf\195\169"
        andalso length hitsLong >= 1
        andalso #term (hd hitsLong) = "spellchecking");
      raises ("SymSpell rejects maxEditDistance > built", isErr E.Format, fn () =>
        Sp.lookupSymSpell ss {maxEditDistance = 3, maxSuggestions = 2} "abc");
      check ("BK-tree Levenshtein, DamerauLevenshtein, and OSA",
        List.exists (fn h => #term h = "book") (Sp.lookupBkTree bkLev {maxDistance = 1, maxSuggestions = 5} "boook")
        andalso List.exists (fn h => #term h = "books") (Sp.lookupBkTree bkLev {maxDistance = 2, maxSuggestions = 5} "boook")
        andalso List.exists (fn h => #term h = "ca") (Sp.lookupBkTree bkDam {maxDistance = 2, maxSuggestions = 5} "abc")
        andalso List.exists (fn h => #term h = "ca") (Sp.lookupBkTree bkOsa {maxDistance = 3, maxSuggestions = 5} "abc"));
      check ("Unified checker + addUserWords + checkDoc",
        Sp.check chk "Hello"
        andalso Sp.check chk "Rune"
        andalso Sp.check chk "RUNE"
        andalso Sp.check chk "SML"
        andalso not (Sp.check chk "wrld")
        andalso Sp.suggest chk {maxSuggestions = 2} "wrld" = ["world"]
        andalso length diagsRaw = 3
        andalso #token (hd diagsRaw) = "wrld"
        andalso #span (hd diagsRaw) = {startByte = 6, endByte = 10}
        andalso List.exists (fn s => s = "world") (#suggestions (hd diagsRaw))
        andalso length diagsTok = 1
        andalso #token (hd diagsTok) = "wrld")
    end

  fun repeatStr (s : string, k : int) : string =
    String.concat (List.tabulate (k, fn _ => s))

  fun testAuditRegressions () =
    let
      (* 1. FORBIDDENWORD overrides affixed & compound derivations *)
      val dForb = H.loadStrings {
        limits = L.strict,
        aff = "SET UTF-8\nFORBIDDENWORD F\nSFX S Y 1\nSFX S 0 s .\nCOMPOUNDFLAG C\nCOMPOUNDMIN 2\n",
        dic = "5\ncat/S\ncats/F\nbook/C\nworm/C\nbookworm/F\n"
      }

      (* 2. AF / AM alias tables + 4-token SFX + ICONV longest-match + multi-word REP *)
      val dAlias = H.loadStrings {
        limits = L.strict,
        aff = String.concat [
          "SET UTF-8 # inline comment\n",
          "AF 2\nAF S\nAF P\n",
          "AM 1\nAM po:noun\n",
          "ICONV 2\nICONV q x\nICONV qq y\n",
          "SFX S Y 1\nSFX S 0 s\n",
          "PFX P Y 1\nPFX P 0 un .\n",
          "REP 1\nREP alot a_lot\n"
        ],
        dic = "6\ncat/1 1\ndo/2\ny\na\nlot\nNew York po:propn\n"
      }
      val anCat = H.analyze dAlias "cats"
      val sugsAlot = H.suggest dAlias {maxSuggestions = 5} "alot"

      (* 3. Prefix+suffix continuation respects crossProduct (N vs Y) *)
      val dContNoCross = H.loadStrings {
        limits = L.strict,
        aff = "SET UTF-8\nPFX P N 1\nPFX P 0 un/S .\nSFX S N 1\nSFX S 0 ed .\n",
        dic = "1\nwalk/P\n"
      }
      val dContCross = H.loadStrings {
        limits = L.strict,
        aff = "SET UTF-8\nPFX P Y 1\nPFX P 0 un/S .\nSFX S Y 1\nSFX S 0 ed .\n",
        dic = "1\nwalk/P\n"
      }

      (* 4. .dic without count line starting with digit word *)
      val dNoCount = H.loadStrings {
        limits = L.strict,
        aff = "SET UTF-8\nFLAG num\nSFX 10 Y 1\nSFX 10 0 th .\n",
        dic = "1/10\n2/10\n"
      }

      (* 5. CHECKCOMPOUNDDUP alternative split with different prev part *)
      val dDupMemo = H.loadStrings {
        limits = L.strict,
        aff = "SET UTF-8\nCOMPOUNDFLAG C\nCOMPOUNDMIN 1\nCOMPOUNDWORDMAX 4\nCHECKCOMPOUNDDUP\n",
        dic = "4\nx/C\nxy/C\na/C\nya/C\n"
      }

      (* 6. COMPOUNDRULE rejects unpermitted inner affixes *)
      val dRuleInner = H.loadStrings {
        limits = L.strict,
        aff = "SET UTF-8\nCOMPOUNDMIN 2\nCOMPOUNDRULE 1\nCOMPOUNDRULE AB\nSFX S Y 1\nSFX S 0 s .\n",
        dic = "2\ncat/AS\ndog/B\n"
      }

      (* 7. Long-word suggest DoS boundedness *)
      val longWord = repeatStr ("a", 500)
      val longSugs = H.suggest dAlias {maxSuggestions = 5} longWord

      (* 8. Spellcheck long query + OSA BK-tree triangle inequality + merged ranking *)
      val ss = Sp.buildSymSpell {maxEditDistance = 2, prefixLength = 7} [("hello", 100), ("Wxxd", 50), ("world", 400)]
      val longQueryHits = Sp.lookupSymSpell ss {maxEditDistance = 2, maxSuggestions = 5} ("hello" ^ repeatStr ("x", 5000))
      val zeroMiss = Sp.lookupSymSpell ss {maxEditDistance = 0, maxSuggestions = 5} "helo"
      val bkOsaMulti = Sp.buildBkTree Sp.Osa ["ca1ca2ca", "abc1abc2abc"]
      val osaHits = Sp.lookupBkTree bkOsaMulti {maxDistance = 3, maxSuggestions = 5} "ac1ac2ac"
      val chkRank = Sp.addUserWords ["Wrl"]
        (Sp.fromFrequencyList {maxEditDistance = 2, prefixLength = 7} [("Wxxd", 50), ("world", 400)])
      val rankSugs = Sp.suggest chkRank {maxSuggestions = 2} "Wrld"
    in
      check ("FORBIDDENWORD blocks affixed and compound matches",
        H.check dForb "cat"
        andalso not (H.check dForb "cats")
        andalso not (H.check dForb "Cats")
        andalso not (H.check dForb "CATS")
        andalso not (H.check dForb "bookworm")
        andalso not (H.check dForb "Bookworm"));
      check ("AF/AM aliases, 4-token SFX, ICONV longest-match, multi-word dic & REP",
        H.check dAlias "cats"
        andalso H.check dAlias "undo"
        andalso H.check dAlias "qq"
        andalso not (H.check dAlias "q")
        andalso H.check dAlias "New York"
        andalso List.exists (fn a => List.exists (fn (k, v) => k = "po" andalso v = "noun") (#fields a)) anCat
        andalso List.exists (fn s => s = "a lot") sugsAlot);
      check ("prefix+suffix continuation requires cross-product",
        H.check dContNoCross "unwalk"
        andalso not (H.check dContNoCross "unwalked")
        andalso H.check dContCross "unwalked");
      check ("dic without count line keeps digit-prefixed entry",
        H.check dNoCount "1th" andalso H.check dNoCount "2th");
      check ("CHECKCOMPOUNDDUP does not poison alternative split via prev-agnostic memo",
        H.check dDupMemo "xyaya");
      check ("COMPOUNDRULE rejects unpermitted inner suffix",
        H.check dRuleInner "catdog"
        andalso not (H.check dRuleInner "catsdog"));
      check ("long-word suggest completes cleanly",
        List.length longSugs <= 5);
      raises ("overflow PFX count raises LimitExceeded", isErr E.LimitExceeded, fn () =>
        H.loadStrings {limits = L.strict, aff = "PFX A Y 9999999999999999999999999999\n", dic = "0\n"});
      raises ("overflow dic count raises LimitExceeded", isErr E.LimitExceeded, fn () =>
        H.loadStrings {limits = L.strict, aff = "", dic = "9999999999999999999999999999\n"});
      raises ("AF count bomb raises LimitExceeded", isErr E.LimitExceeded, fn () =>
        H.loadStrings {limits = L.strict, aff = "AF 999999999\n", dic = "0\n"});
      raises ("AM count bomb raises LimitExceeded", isErr E.LimitExceeded, fn () =>
        H.loadStrings {limits = L.strict, aff = "AM 999999999\n", dic = "0\n"});
      raises ("FLAG num overflow raises Affix", isErr E.Affix, fn () =>
        H.loadStrings {limits = L.strict, aff = "FLAG num\nSFX 1 Y 1\nSFX 1 0 s .\n", dic = "1\ncat/9999999999999999999999999\n"});
      check ("SymSpell long query returns empty without LimitExceeded",
        null longQueryHits andalso null zeroMiss);
      raises ("SymSpell delete explosion bomb raises LimitExceeded", isErr E.LimitExceeded, fn () =>
        Sp.buildSymSpell {maxEditDistance = 12, prefixLength = 24} [("abcdefghijklmnopqrstuvwx", 1)]);
      check ("BK-tree OSA finds multi-transposition match without false negative",
        List.exists (fn h => #term h = "abc1abc2abc" andalso #distance h = 3) osaHits);
      check ("Spellcheck.suggest merges lowerHits and userHits by distance",
        rankSugs = ["world", "Wrl"])
    end

  val tests =
    Test.describe "nlp/hunspell_spellcheck"
      [Test.it "similarity" testSimilarity,
       Test.it "hunspell-flags" testHunspellFlagModes,
       Test.it "hunspell-features" testHunspellFeatures,
       Test.it "hunspell-compounds" testHunspellCompoundsAndMorph,
       Test.it "hunspell-compound-affix-and-break" testHunspellCompoundAffixAndBreakRegressions,
       Test.it "hunspell-charsets-gzip-bombs" testHunspellCharsetsGzipAndBombs,
       Test.it "hunspell-en-US" testHunspellLiveEnUs,
       Test.it "spellcheck" testSpellcheck,
       Test.it "audit-regressions" testAuditRegressions]
end

structure NlpHunspellSpellcheckMain =
  Main (struct val name = "nlp/hunspell_spellcheck" val tests = NlpHunspellSpellcheckTests.tests end)
val () = NlpHunspellSpellcheckMain.main ()
