(* Snowball 2.2/3.0 stemmers for Arabic, Armenian, Basque, Esperanto, Greek, Hindi,
   Indonesian, Irish, Nepali, Tamil, and Turkish (docs/plans/lib/nlp.md, M7).
   Internal helper for `Stemmer`. *)
structure StemmerSnowballWorld =
struct
  structure E = StemmerSnowballEnv

  (* ---- Indonesian (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117]

    val partTrie = E.compileAmongB [
      ("kah", 1, NONE), ("lah", 1, NONE), ("pun", 1, NONE)
    ]

    val possTrie = E.compileAmongB [
      ("ku", 1, NONE), ("mu", 1, NONE), ("nya", 1, NONE)
    ]

    val sufTrie = E.compileAmongB [
      ("i", 1, NONE), ("kan", 1, NONE), ("an", 1, NONE)
    ]

    val pref1Trie = E.compileAmong [
      ("di", 1, NONE), ("ke", 1, NONE), ("se", 1, NONE),
      ("meng", 1, NONE), ("meny", 2, NONE), ("men", 3, NONE), ("mem", 4, NONE), ("me", 1, NONE),
      ("peng", 1, NONE), ("peny", 2, NONE), ("pen", 3, NONE), ("pem", 4, NONE),
      ("ter", 1, NONE)
    ]

    val pref2Trie = E.compileAmong [
      ("ber", 1, NONE), ("bel", 1, NONE), ("be", 1, NONE),
      ("per", 2, NONE), ("pel", 2, NONE), ("pe", 2, NONE)
    ]

    fun kerV e =
      E.inGrouping (e, v) andalso E.eqS (e, "r") andalso E.eqS (e, "er")

    fun decMeasure e = E.setInt (e, 0, E.getInt (e, 0) - 1)
  in
    fun indonesian (s : string) : string =
      let
        val _ = kerV
        val e = E.newEnv (s, 2, 0, 0)
        val l = E.getL e
        val _ = E.setC (e, 0)
        val _ = ignore (E.repeatCmd (e, fn e =>
          if E.goPast (e, v) then (E.setInt (e, 0, E.getInt (e, 0) + 1); true) else false))
        val _ = E.setInt (e, 1, 0)
        val _ =
          if E.getInt (e, 0) > 2 then
            (E.toEnd e;
             ignore (E.doCmdB (e, fn e =>
               case E.amongSliceB (e, partTrie) of
                 SOME 1 => (E.sliceDel e; decMeasure e; true)
               | _ => false));
             if E.getInt (e, 0) > 2 then
               (E.toEnd e;
                ignore (E.doCmdB (e, fn e =>
                  case E.amongSliceB (e, possTrie) of
                    SOME 1 => (E.sliceDel e; decMeasure e; true)
                  | _ => false)))
             else ())
          else ()
        fun removeFirstPrefix () =
          (E.setC (e, 0);
           E.setBra (e, 0);
           case E.findAmong (e, pref1Trie) of
             NONE => false
           | SOME 1 =>
               (E.setKet (e, E.getC e);
                E.sliceDel e;
                decMeasure e;
                true)
           | SOME 2 =>
               (E.setKet (e, E.getC e);
                if E.testCmd (e, fn e => E.inGrouping (e, v)) then
                  (E.sliceFrom (e, "s"); decMeasure e; true)
                else false)
           | SOME 3 =>
               (E.setKet (e, E.getC e);
                E.sliceDel e; decMeasure e; true)
           | SOME 4 =>
               (E.setKet (e, E.getC e);
                if E.testCmd (e, fn e => E.inGrouping (e, v)) then
                  (E.sliceFrom (e, "p"); decMeasure e; true)
                else (E.sliceDel e; decMeasure e; true))
           | _ => false)
        fun removeSecondPrefix () =
          (E.setC (e, 0);
           E.setBra (e, 0);
           case E.findAmong (e, pref2Trie) of
             NONE => false
           | SOME _ =>
               (E.setKet (e, E.getC e);
                E.sliceDel e; decMeasure e; true))
        fun removeSuffix () =
          (E.toEnd e;
           case E.amongSliceB (e, sufTrie) of
             SOME 1 =>
               if not (E.eqSB (e, "s") andalso E.testCmdB (e, fn e => E.eqSB (e, "i"))) then
                 (E.sliceDel e; decMeasure e; true)
               else false
           | _ => false)
      in
        if E.getInt (e, 0) > 2 then
          let
            val _ = E.setInt (e, 1, 0)
            val didP1 = E.getInt (e, 0) > 2 andalso removeFirstPrefix ()
          in
            if didP1 then
              (if E.getInt (e, 0) > 2 then
                 (ignore (removeSuffix ());
                  if E.getInt (e, 0) > 2 then ignore (removeSecondPrefix ()) else ())
               else ())
            else
              (if E.getInt (e, 0) > 2 then ignore (removeSecondPrefix ()) else ();
               if E.getInt (e, 0) > 2 then ignore (removeSuffix ()) else ())
          end
        else ();
        if l = E.getL e then s else E.finish e
      end
  end

  (* ---- Irish (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117, 0xE1, 0xE9, 0xED, 0xF3, 0xFA, 0xC1, 0xC9, 0xCD, 0xD3, 0xDA]

    val initTrie = E.compileAmong [
      ("b'", 1, NONE), ("d'", 1, NONE), ("d'fh", 2, NONE), ("f'", 1, NONE),
      ("m'", 1, NONE), ("s'", 1, NONE), ("t'", 1, NONE),
      ("bhf", 3, NONE), ("bp", 4, NONE), ("dt", 5, NONE), ("gc", 6, NONE),
      ("mb", 7, NONE), ("nd", 8, NONE), ("ng", 9, NONE),
      ("bh", 7, NONE), ("ch", 6, NONE), ("dh", 8, NONE), ("fh", 3, NONE),
      ("gh", 9, NONE), ("mh", 10, NONE), ("ph", 4, NONE), ("sh", 11, NONE),
      ("th", 5, NONE), ("ts", 11, NONE)
    ]

    val nounTrie = E.compileAmongB [
      ("a", 1, NONE), ("e", 1, NONE), ("i", 1, NONE), ("o", 1, NONE), ("u", 1, NONE),
      ("\195\161", 1, NONE), ("\195\169", 1, NONE), ("\195\173", 1, NONE), ("\195\179", 1, NONE), ("\195\186", 1, NONE),
      ("ach", 1, NONE), ("eacht", 2, NONE), ("acht", 2, NONE),
      ("arc", 1, NONE), ("eanna", 1, NONE), ("anna", 1, NONE),
      ("a\195\173", 1, NONE), ("e\195\173", 1, NONE), ("\195\173", 1, NONE),
      ("aire", 1, NONE), ("a\195\173ocht", 1, NONE), ("\195\173ocht", 1, NONE),
      ("a\195\173ochta", 1, NONE), ("eacht", 2, NONE), ("eachtanna", 2, NONE),
      ("achtanna", 2, NONE), ("arcanna", 2, NONE)
    ]

    val nounTrieClean = E.compileAmongB [
      ("ach", 1, NONE), ("each", 1, NONE), ("acha", 2, NONE), ("eacha", 2, NONE),
      ("a\195\173ocht", 1, NONE),
      ("aire", 1, NONE), ("aigh", 1, NONE), ("igh", 1, NONE),
      ("anna", 2, NONE), ("eanna", 2, NONE),
      ("eacht", 2, NONE), ("acht", 2, NONE), ("arc", 2, NONE),
      ("a\195\173ocht", 2, NONE), ("\195\173ocht", 2, NONE),
      ("a\195\173ochta", 2, NONE), ("eachtanna", 2, NONE), ("achtanna", 2, NONE)
    ]

    val derivTrie = E.compileAmongB [
      ("aimh", 1, NONE), ("amh", 1, NONE), ("eamh", 1, NONE),
      ("ail", 1, NONE), ("\195\161il", 1, NONE), ("eail", 1, NONE), ("e\195\161il", 1, NONE),
      ("acht", 1, NONE), ("eacht", 1, NONE),
      ("ach", 1, NONE), ("each", 1, NONE),
      ("a\195\173ocht", 1, NONE), ("\195\173ocht", 1, NONE),
      ("eacht\195\186il", 1, NONE), ("acht\195\186il", 1, NONE), ("\195\186il", 1, NONE),
      ("eamh\195\186il", 1, NONE), ("amh\195\186il", 1, NONE)
    ]

    val verbTrie = E.compileAmongB [
      ("aim", 1, NONE), ("im", 1, NONE), ("aimid", 1, NONE), ("imid", 1, NONE),
      ("a\195\173onn", 1, NONE), ("\195\173onn", 1, NONE),
      ("a\195\173tear", 1, NONE), ("\195\173tear", 1, NONE), ("tear", 1, NONE), ("tar", 1, NONE),
      ("aidh", 1, NONE), ("idh", 1, NONE), ("aigh", 1, NONE), ("igh", 1, NONE),
      ("faidh", 1, NONE), ("fidh", 1, NONE), ("faimid", 1, NONE), ("fimid", 1, NONE),
      ("fa\195\173", 1, NONE), ("f\195\173", 1, NONE), ("fear", 1, NONE), ("far", 1, NONE),
      ("adh", 2, NONE), ("eadh", 2, NONE),
      ("a\195\173", 3, NONE), ("amar", 2, NONE), ("eamar", 2, NONE),
      ("a\195\173odh", 2, NONE), ("\195\173odh", 2, NONE), ("a\195\173dis", 2, NONE), ("\195\173dis", 2, NONE),
      ("ainn", 2, NONE), ("inn", 2, NONE), ("t\195\161", 2, NONE), ("te\195\161", 2, NONE)
    ]

    fun r1 e = E.getInt (e, 0) <= E.getC e
    fun r2 e = E.getInt (e, 1) <= E.getC e
    fun rv e = E.getInt (e, 2) <= E.getC e
  in
    fun irish (s : string) : string =
      let
        val _ = nounTrie
        val e = E.newEnv (s, 3, 0, 0)
        val _ = E.setC (e, 0)
        val _ = ignore (E.doCmd (e, fn e =>
          case E.amongSlice (e, initTrie) of
            SOME 1 => (E.sliceDel e; true)
          | SOME 2 => (E.sliceFrom (e, "f"); true)
          | SOME 3 => (E.sliceFrom (e, "f"); true)
          | SOME 4 => (E.sliceFrom (e, "p"); true)
          | SOME 5 => (E.sliceFrom (e, "t"); true)
          | SOME 6 => (E.sliceFrom (e, "c"); true)
          | SOME 7 => (E.sliceFrom (e, "b"); true)
          | SOME 8 => (E.sliceFrom (e, "d"); true)
          | SOME 9 => (E.sliceFrom (e, "g"); true)
          | SOME 10 => (E.sliceFrom (e, "m"); true)
          | SOME 11 => (E.sliceFrom (e, "s"); true)
          | _ => false))
        val l = E.getL e
        val _ = E.setInt (e, 0, l)
        val _ = E.setInt (e, 1, l)
        val _ = E.setInt (e, 2, l)
        val _ = E.setC (e, 0)
        val _ = ignore (E.doCmd (e, fn e =>
          if E.goPast (e, v) then
            (E.setInt (e, 2, E.getC e);
             if E.goPastNon (e, v) then
               (E.setInt (e, 0, E.getC e);
                if E.goPast (e, v) andalso E.goPastNon (e, v) then (E.setInt (e, 1, E.getC e); true) else false)
             else false)
          else false))
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          case E.amongSliceB (e, nounTrieClean) of
            SOME 1 => if r1 e then (E.sliceDel e; true) else false
          | SOME 2 => if r2 e then (E.sliceDel e; true) else false
          | _ => false))
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          case E.amongSliceB (e, derivTrie) of
            SOME 1 => if r2 e then (E.sliceDel e; true) else false
          | _ => false))
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          case E.amongSliceB (e, verbTrie) of
            SOME 1 => if rv e then (E.sliceDel e; true) else false
          | SOME 2 => if r1 e then (E.sliceDel e; true) else false
          | SOME 3 => if r2 e then (E.sliceDel e; true) else false
          | _ => false))
      in
        E.finish e
      end
  end

  (* ---- Basque (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117]

    val aditzLagTrie = E.compileAmongB [
      ("du", 1, NONE), ("ditu", 1, NONE), ("zaio", 1, NONE), ("zaizkio", 1, NONE),
      ("die", 1, NONE), ("dute", 1, NONE), ("dituzte", 1, NONE), ("zait", 1, NONE),
      ("zaizu", 1, NONE), ("da", 1, NONE), ("dira", 1, NONE), ("zen", 1, NONE), ("ziren", 1, NONE)
    ]

    val izenOndoTrie = E.compileAmongB [
      ("garri", 1, NONE), ("kor", 1, NONE), ("tsu", 1, NONE), ("ti", 1, NONE),
      ("bera", 1, NONE), ("gabe", 1, NONE), ("kide", 1, NONE), ("gile", 1, NONE),
      ("lari", 1, NONE), ("tari", 1, NONE), ("tzaile", 1, NONE),
      ("era", 1, NONE), ("kera", 1, NONE), ("pen", 1, NONE), ("men", 1, NONE),
      ("tasun", 1, NONE), ("keria", 1, NONE), ("eria", 1, NONE),
      ("keta", 1, NONE), ("eta", 1, NONE), ("tze", 1, NONE),
      ("te", 1, NONE), ("tu", 1, NONE), ("du", 1, NONE),
      ("na", 1, NONE), ("una", 1, NONE), ("ki", 1, NONE), ("ar", 1, NONE),
      ("kiko", 1, NONE), ("rekiko", 1, NONE),
      ("garren", 1, NONE), ("ago", 1, NONE), ("egi", 1, NONE)
    ]

    val izenArruntaTrie = E.compileAmongB [
      ("ak", 1, NONE)
    ]

    val izenArruntaClean = E.compileAmongB [
      ("ak", 1, NONE), ("ek", 1, NONE),
      ("ok", 1, NONE), ("oa", 1, NONE), ("kia", 1, NONE),
      ("tasuna", 1, NONE), ("osuna", 1, NONE), ("tatea", 1, NONE), ("kuntza", 1, NONE),
      ("tate", 1, NONE), ("kuntz", 1, NONE), ("tz", 1, NONE), ("le", 1, NONE),
      ("en", 1, NONE), ("ena", 1, NONE), ("ren", 2, NONE),
      ("ari", 1, NONE), ("oi", 1, NONE),
      ("rekin", 1, NONE), ("okin", 1, NONE), ("kin", 1, NONE),
      ("arentzat", 1, NONE), ("entzat", 1, NONE), ("rentzat", 1, NONE), ("ontzat", 1, NONE), ("tzat", 1, NONE),
      ("agatik", 1, NONE), ("engatik", 1, NONE), ("gatik", 1, NONE),
      ("az", 1, NONE), ("ez", 1, NONE), ("z", 1, NONE), ("oz", 1, NONE),
      ("ean", 1, NONE), ("an", 1, NONE), ("etan", 1, NONE),
      ("ra", 1, NONE), ("etara", 1, NONE), ("tar", 1, NONE), ("tara", 1, NONE),
      ("ik", 1, NONE), ("etatik", 1, NONE), ("tatik", 1, NONE),
      ("eko", 1, NONE), ("tiko", 1, NONE), ("ko", 1, NONE), ("go", 1, NONE), ("etako", 1, NONE), ("tako", 1, NONE),
      ("raino", 1, NONE), ("etaraino", 1, NONE), ("taraino", 1, NONE),
      ("rantz", 1, NONE), ("etarantz", 1, NONE), ("tarantz", 1, NONE),
      ("engan", 1, NONE), ("gan", 1, NONE), ("engana", 1, NONE), ("gana", 1, NONE),
      ("engandik", 1, NONE), ("gandik", 1, NONE),
      ("ka", 1, NONE), ("tzen", 1, NONE), ("ten", 1, NONE), ("ta", 1, NONE)
    ]

    val verbTrie = E.compileAmongB [
      ("tzea", 1, NONE), ("tzeko", 1, NONE), ("tzera", 1, NONE), ("tzetik", 1, NONE), ("tzean", 1, NONE),
      ("tea", 1, NONE), ("teko", 1, NONE), ("tera", 1, NONE), ("tetik", 1, NONE), ("tean", 1, NONE),
      ("tu", 1, NONE), ("du", 1, NONE), ("tzen", 1, NONE), ("ten", 1, NONE)
    ]

    fun r1 e = E.getInt (e, 0) <= E.getC e
    fun r2 e = E.getInt (e, 1) <= E.getC e
    fun rv e = E.getInt (e, 2) <= E.getC e
  in
    fun basque (s : string) : string =
      let
        val _ = izenArruntaTrie
        val e = E.newEnv (s, 3, 0, 0)
        val l = E.getL e
        val _ = E.setInt (e, 0, l)
        val _ = E.setInt (e, 1, l)
        val _ = E.setInt (e, 2, l)
        val _ = E.setC (e, 0)
        val _ = ignore (E.doCmd (e, fn e =>
          if E.inGrouping (e, v) then
            if E.outGrouping (e, v) then (E.goPast (e, v) andalso (E.setInt (e, 2, E.getC e); true))
            else if E.inGrouping (e, v) then (E.goPastNon (e, v) andalso (E.setInt (e, 2, E.getC e); true))
            else false
          else
            if E.outGrouping (e, v) then
              if E.inGrouping (e, v) then (E.hop (e, 1); E.setInt (e, 2, E.getC e); true)
              else if E.outGrouping (e, v) then (E.goPast (e, v) andalso (E.setInt (e, 2, E.getC e); true))
              else false
            else false))
        val _ = E.setC (e, 0)
        val _ = ignore (E.doCmd (e, fn e =>
          if E.goPast (e, v) andalso E.goPastNon (e, v) then
            (E.setInt (e, 0, E.getC e);
             if E.goPast (e, v) andalso E.goPastNon (e, v) then (E.setInt (e, 1, E.getC e); true) else false)
          else false))
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          case E.amongSliceB (e, aditzLagTrie) of
            SOME 1 => if rv e then (E.sliceDel e; true) else false
          | _ => false))
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          case E.amongSliceB (e, izenArruntaClean) of
            SOME 1 => if rv e then (E.sliceDel e; true) else false
          | SOME 2 => if r2 e then (E.sliceDel e; true) else false
          | _ => false))
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          case E.amongSliceB (e, izenOndoTrie) of
            SOME 1 => if rv e then (E.sliceDel e; true) else false
          | _ => false))
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          case E.amongSliceB (e, verbTrie) of
            SOME 1 => if r1 e orelse r2 e then (E.sliceDel e; true) else false
          | _ => false))
      in
        E.finish e
      end
  end

  (* ---- Armenian (Snowball 2.2) ---- *)
  local
    (* Armenian vowels: 0561 0565 0567 0568 056B 0578 0582 0585 *)
    val v = E.inSet [0x561, 0x565, 0x567, 0x568, 0x56B, 0x578, 0x582, 0x585]

    val adjTrie = E.compileAmongB [
      ("\213\171\213\165\213\182", 1, NONE), ("\213\172\213\165\213\182", 1, NONE),
      ("\213\161\213\175\213\161\213\182", 1, NONE), ("\213\175\213\161\213\182", 1, NONE),
      ("\213\165\213\161\213\175\213\161\213\182", 1, NONE), ("\213\161\213\171\213\171\213\182", 1, NONE),
      ("\213\163\213\175\213\182", 1, NONE), ("\213\161\213\163\213\175\213\182", 1, NONE),
      ("\213\161\213\184\213\171\213\182", 1, NONE), ("\213\161\213\163\213\165\213\182", 1, NONE),
      ("\213\174\213\171\213\182", 1, NONE), ("\213\161\213\171\213\178", 1, NONE),
      ("\213\161\213\163\213\178", 1, NONE), ("\213\161\213\163\213\178\213\168", 1, NONE),
      ("\213\161\213\182", 2, NONE), ("\213\182", 2, NONE)
    ]

    val verbTrie = E.compileAmongB [
      ("\213\161\213\172", 1, NONE), ("\213\165\213\172", 1, NONE), ("\213\161\213\178\213\161\213\172", 1, NONE),
      ("\213\161\213\174\213\161\213\172", 1, NONE), ("\213\175\213\182", 1, NONE), ("\213\161\213\164\213\165\213\172", 1, NONE),
      ("\213\161\213\161\213\165\213\172", 1, NONE), ("\213\165\213\173", 1, NONE), ("\213\161\213\173", 1, NONE),
      ("\213\175\213\173", 1, NONE), ("\213\161\213\172\213\171", 1, NONE), ("\213\165\213\172\213\171", 1, NONE),
      ("\213\178\213\161\213\172", 1, NONE), ("\213\178\213\165\213\172", 1, NONE), ("\213\178\213\161\213\182\213\172", 1, NONE),
      ("\213\178\213\165\213\182\213\172", 1, NONE), ("\213\161\213\164\213\161\213\172", 1, NONE), ("\213\165\213\164\213\161\213\172", 1, NONE),
      ("\213\178\213\161\213\171\213\165\213\172", 1, NONE), ("\213\178\213\165\213\171\213\165\213\172", 1, NONE),
      ("\213\161\213\184\213\165\213\172", 1, NONE), ("\213\165\213\184\213\165\213\172", 1, NONE),
      ("\213\171\213\165\213\172", 1, NONE), ("\213\161\213\171\213\165\213\172", 1, NONE),
      ("\214\129\213\171", 1, NONE),
      ("\213\184\214\130\213\180", 1, NONE), ("\213\161\214\132", 1, NONE)
    ]

    val nounTrie = E.compileAmongB [
      ("\213\161\213\182\213\171", 1, NONE), ("\213\161\213\182\213\165\213\182", 1, NONE),
      ("\213\161\213\182\213\161\213\178", 1, NONE), ("\213\161\213\182\213\161\213\171", 1, NONE),
      ("\213\175\213\171", 1, NONE), ("\213\175\213\165\213\182", 1, NONE),
      ("\213\175\213\161\213\178", 1, NONE), ("\213\175\213\161\213\171", 1, NONE),
      ("\213\165\213\178", 1, NONE), ("\213\165\213\165\213\178", 1, NONE), ("\213\165\213\161\213\178", 1, NONE),
      ("\213\178\213\165\213\182", 1, NONE), ("\213\178\213\161\213\178", 1, NONE),
      ("\213\171\213\161\213\178", 1, NONE), ("\213\171\213\165\213\182", 1, NONE),
      ("\213\161\213\171\213\165\213\182", 1, NONE), ("\213\161\213\171\213\161\213\178", 1, NONE),
      ("\213\178\213\171", 1, NONE), ("\213\178\213\165\213\182\213\178", 1, NONE),
      ("\213\171\213\184", 1, NONE), ("\213\178\213\171\213\184", 1, NONE),
      ("\213\178\213\165\213\182\213\171\213\184", 1, NONE),
      ("\213\178\213\178", 1, NONE), ("\213\171\213\178", 1, NONE),
      ("\213\171\213\175", 1, NONE),
      ("\213\161\213\182\214\129", 1, NONE),
      ("\213\161\213\182\214\132", 1, NONE),
      ("\213\161\213\191\213\161\213\182\214\132", 1, NONE),
      ("\213\161\213\182\213\161\213\182", 1, NONE),
      ("\213\184\214\130\213\182", 1, NONE), ("\213\184\214\130\213\182\214\132", 1, NONE),
      ("\213\161\214\128\213\161\213\182", 1, NONE),
      ("\213\182\213\165\214\128", 1, NONE),
      ("\213\165\214\128", 2, NONE), ("\213\165\214\128\213\168", 2, NONE),
      ("\213\171\214\129", 2, NONE), ("\213\184\214\130", 1, NONE), ("\213\184\213\190", 1, NONE),
      ("\213\161", 1, NONE)
    ]

    val endTrie = E.compileAmongB [
      ("\213\161\213\164\213\171", 1, NONE), ("\213\165\213\164\213\171", 1, NONE),
      ("\213\161\213\178\213\182", 1, NONE), ("\213\165\213\178\213\182", 1, NONE),
      ("\213\178\213\165\213\182", 1, NONE), ("\213\165\213\171", 1, NONE),
      ("\213\161\213\171", 1, NONE), ("\213\171\213\165", 1, NONE),
      ("\213\171", 2, NONE),
      ("\214\132", 1, NONE)
    ]

    fun pV e = E.getInt (e, 0) <= E.getC e
    fun p2 e = E.getInt (e, 1) <= E.getC e
  in
    fun armenian (s : string) : string =
      let
        val e = E.newEnv (s, 2, 0, 0)
        val l = E.getL e
        val _ = E.setInt (e, 0, l)
        val _ = E.setInt (e, 1, l)
        val _ = E.setC (e, 0)
        val _ = ignore (E.doCmd (e, fn e =>
          if E.goPast (e, v) then
            (E.setInt (e, 0, E.getC e);
             if E.goPastNon (e, v) andalso E.goPast (e, v) andalso E.goPastNon (e, v) then
               (E.setInt (e, 1, E.getC e); true)
             else false)
          else false))
        val _ = E.toEnd e
        val _ =
          if E.getC e >= E.getInt (e, 0) then
            let
              val oldLb = E.getLb e
              val _ = E.setLb (e, E.getInt (e, 0))
            in
              (case E.amongSliceB (e, nounTrie) of
                 SOME 1 => E.sliceDel e
               | SOME 2 => if p2 e then E.sliceDel e else ()
               | _ => ());
              E.toEnd e;
              (case E.amongSliceB (e, verbTrie) of SOME 1 => E.sliceDel e | _ => ());
              E.toEnd e;
              (case E.amongSliceB (e, endTrie) of
                 SOME 1 => E.sliceDel e
               | SOME 2 => if p2 e then E.sliceDel e else ()
               | _ => ());
              E.toEnd e;
              (case E.amongSliceB (e, adjTrie) of
                 SOME 1 => E.sliceDel e
               | SOME 2 => if p2 e then E.sliceDel e else ()
               | _ => ());
              ignore pV;
              E.setLb (e, oldLb)
            end
          else ()
      in
        E.finish e
      end
  end

  (* ---- Hindi (Snowball 2.2) ---- *)
  local
    (* Devanagari vowel/matra deletion suffixes *)
    val sufTrie = E.compileAmongB [
      ("\224\164\190", 1, NONE), ("\224\164\191", 1, NONE), ("\224\165\128", 1, NONE), ("\224\164\136", 1, NONE),
      ("\224\165\129", 1, NONE), ("\224\165\130", 1, NONE), ("\224\165\135", 1, NONE),
      ("\224\165\136", 1, NONE), ("\224\165\139", 1, NONE), ("\224\165\140", 1, NONE),
      ("\224\164\130", 1, NONE), ("\224\164\129", 1, NONE),
      ("\224\164\190\224\164\130", 1, NONE), ("\224\165\135\224\164\130", 1, NONE),
      ("\224\165\139\224\164\130", 1, NONE), ("\224\165\128\224\164\130", 1, NONE),
      ("\224\164\191\224\164\175\224\164\190\224\164\130", 1, NONE),
      ("\224\164\191\224\164\175\224\165\139\224\164\130", 1, NONE),
      ("\224\164\164\224\164\190", 2, NONE), ("\224\164\164\224\165\128", 2, NONE),
      ("\224\164\164\224\165\135", 2, NONE), ("\224\164\168\224\164\190", 2, NONE),
      ("\224\164\168\224\165\128", 2, NONE), ("\224\164\168\224\165\135", 2, NONE),
      ("\224\164\175\224\164\190\224\164\130", 1, NONE), ("\224\164\175\224\165\139\224\164\130", 1, NONE),
      ("\224\164\175\224\164\190\224\164\129", 1, NONE),
      ("\224\164\175\224\165\135", 1, NONE), ("\224\164\175\224\164\190", 1, NONE)
    ]
  in
    fun hindi (s : string) : string =
      let
        val e = E.newEnv (s, 0, 0, 0)
      in
        E.toEnd e;
        if E.getL e > 2 then
          (ignore (E.repeatCmd (e, fn e =>
             case E.amongSliceB (e, sufTrie) of
               SOME 1 => if E.getC e >= 1 then (E.sliceDel e; true) else false
             | SOME 2 =>
                 if E.getC e >= 1 then
                   if E.eqSB (e, "\224\165\141") then
                     (E.setBra (e, E.getKet e - 1); E.sliceDel e; true)
                   else (E.sliceDel e; true)
                 else false
             | _ => false)))
        else ();
        E.finish e
      end
  end

  (* ---- Nepali (Snowball 2.2) ---- *)
  local
    val cat1Trie = E.compileAmongB [
      ("\224\164\174\224\164\190", 1, NONE),
      ("\224\164\178\224\164\190\224\164\136", 1, NONE),
      ("\224\164\149\224\165\139", 1, NONE),
      ("\224\164\149\224\164\190", 1, NONE),
      ("\224\164\149\224\165\128", 1, NONE),
      ("\224\164\178\224\165\135", 1, NONE),
      ("\224\164\172\224\164\190\224\164\159", 1, NONE),
      ("\224\164\166\224\165\135\224\164\150\224\164\191", 1, NONE),
      ("\224\164\184\224\164\130\224\164\151", 1, NONE),
      ("\224\164\185\224\164\176\224\165\130", 1, NONE)
    ]

    val cat2Trie = E.compileAmongB [
      ("\224\164\130", 1, NONE), ("\224\164\129", 1, NONE)
    ]

    val cat3Trie = E.compileAmongB [
      ("\224\164\165\224\165\128", 1, NONE),
      ("\224\164\165\224\165\135", 1, NONE),
      ("\224\164\175\224\165\139", 1, NONE),
      ("\224\164\168\224\165\135\224\164\149\224\165\139", 1, NONE),
      ("\224\164\168\224\165\135\224\164\149\224\164\190", 1, NONE),
      ("\224\164\166\224\165\136", 1, NONE), ("\224\164\143\224\164\149\224\165\139", 1, NONE),
      ("\224\165\135\224\164\149\224\165\139", 1, NONE),
      ("\224\165\135\224\164\149\224\164\190", 1, NONE),
      ("\224\165\135\224\164\149\224\165\128", 1, NONE),
      ("\224\165\135", 1, NONE),
      ("\224\164\155\224\165\129", 1, NONE), ("\224\164\155", 1, NONE),
      ("\224\164\155\224\164\168\224\165\141", 1, NONE)
    ]
  in
    fun nepali (s : string) : string =
      let
        val e = E.newEnv (s, 0, 0, 0)
      in
        E.toEnd e;
        if E.getL e > 2 then
          (ignore (E.doCmdB (e, fn e =>
             case E.amongSliceB (e, cat2Trie) of
               SOME 1 => if E.getC e >= 2 then (E.sliceDel e; true) else false
             | _ => false));
           E.toEnd e;
           ignore (E.doCmdB (e, fn e =>
             case E.amongSliceB (e, cat1Trie) of
               SOME 1 => if E.getC e >= 2 andalso not (E.eqSB (e, "\224\165\135")) then (E.sliceDel e; true) else false
             | _ => false));
           E.toEnd e;
           ignore (E.doCmdB (e, fn e =>
             case E.amongSliceB (e, cat3Trie) of
               SOME 1 => if E.getC e >= 1 then (E.sliceDel e; true) else false
             | _ => false));
           E.toEnd e;
           ignore (E.doCmdB (e, fn e =>
             case E.amongSliceB (e, cat1Trie) of
               SOME 1 => if E.getC e >= 2 then (E.sliceDel e; true) else false
             | _ => false)))
        else ();
        E.finish e
      end
  end

  (* ---- Esperanto (Snowball 3.0) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117]
    val endTrie = E.compileAmongB [
      ("on", 1, NONE), ("oj", 1, NONE), ("ojn", 1, NONE),
      ("an", 1, NONE), ("aj", 1, NONE), ("ajn", 1, NONE),
      ("en", 1, NONE), ("o", 1, NONE), ("a", 1, NONE), ("e", 1, NONE),
      ("as", 1, NONE), ("is", 1, NONE), ("os", 1, NONE), ("us", 1, NONE),
      ("u", 1, NONE), ("i", 1, NONE)
    ]
    val partTrie = E.compileAmongB [
      ("ant", 1, NONE), ("int", 1, NONE), ("ont", 1, NONE),
      ("at", 1, NONE), ("it", 1, NONE), ("ot", 1, NONE)
    ]
  in
    fun esperanto (s : string) : string =
      let
        val e = E.newEnv (s, 1, 0, 0)
        val l = E.getL e
      in
        E.setInt (e, 0, l);
        E.setC (e, 0);
        ignore (E.doCmd (e, fn e =>
          if E.goPast (e, v) then (E.setInt (e, 0, E.getC e); true) else false));
        E.toEnd e;
        if E.getC e >= E.getInt (e, 0) andalso E.getL e > 2 then
          (case E.amongSliceB (e, endTrie) of
             SOME 1 => if E.getC e >= 2 then E.sliceDel e else ()
           | _ => ();
           E.toEnd e;
           if E.getC e >= E.getInt (e, 0) then
             (case E.amongSliceB (e, partTrie) of
                SOME 1 => if E.getC e >= 2 then E.sliceDel e else ()
              | _ => ())
           else ())
        else ();
        E.finish e
      end
  end

  (* ---- Greek (Snowball 2.2) ---- *)
  local
    (* Greek vowels: alpha(3B1), epsilon(3B5), eta(3B7), iota(3B9), omicron(3BF), upsilon(3C5), omega(3C9) *)
    val v = E.inSet [0x3B1, 0x3B5, 0x3B7, 0x3B9, 0x3BF, 0x3C5, 0x3C9]
    (* v2: alpha(3B1), epsilon(3B5), eta(3B7), omicron(3BF), omega(3C9) *)
    val v2 = E.inSet [0x3B1, 0x3B5, 0x3B7, 0x3BF, 0x3C9]

    fun normGreekCp cp =
      if cp >= 0x391 andalso cp <= 0x3A1 then cp + 32
      else if cp >= 0x3A3 andalso cp <= 0x3A9 then cp + 32
      else if cp = 0x3C2 then 0x3C3 (* final sigma -> sigma *)
      else if cp = 0x386 orelse cp = 0x3AC then 0x3B1
      else if cp = 0x388 orelse cp = 0x3AD then 0x3B5
      else if cp = 0x389 orelse cp = 0x3AE then 0x3B7
      else if cp = 0x38A orelse cp = 0x3AA orelse cp = 0x3AF orelse cp = 0x3CA orelse cp = 0x390 then 0x3B9
      else if cp = 0x38C orelse cp = 0x3CC then 0x3BF
      else if cp = 0x38E orelse cp = 0x3AB orelse cp = 0x3CD orelse cp = 0x3CB orelse cp = 0x3B0 then 0x3C5
      else if cp = 0x38F orelse cp = 0x3CE then 0x3C9
      else cp

    (* Snowball Greek Step 1 (-izw/-isw/-ism-...) *)
    val step1Trie = E.compileAmongB [
      (* -iz* *)
      ("\206\185\206\182\207\137", 1, NONE), ("\206\185\206\182\206\181\206\185\207\131", 1, NONE),
      ("\206\185\206\182\206\181\206\185", 1, NONE), ("\206\185\206\182\206\191\207\133\206\188\206\181", 1, NONE),
      ("\206\185\206\182\206\181\207\132\206\181", 1, NONE), ("\206\185\206\182\206\191\207\133\206\189", 1, NONE),
      ("\206\185\206\182\206\177", 1, NONE), ("\206\185\206\182\206\181\207\131", 1, NONE),
      ("\206\185\206\182\206\181", 1, NONE), ("\206\185\206\182\206\177\206\188\206\181", 1, NONE),
      ("\206\185\206\182\206\177\207\132\206\181", 1, NONE), ("\206\185\206\182\206\177\206\189", 1, NONE),
      ("\206\185\206\182\206\191\206\188\206\177\206\185", 1, NONE), ("\206\185\206\182\206\181\207\131\206\177\206\185", 1, NONE),
      ("\206\185\206\182\206\181\207\132\206\177\206\185", 1, NONE),
      ("\206\185\206\182\206\191\206\188\206\177\207\131\207\132\206\181", 1, NONE),
      ("\206\185\206\182\206\181\207\131\207\132\206\181", 1, NONE),
      ("\206\185\206\182\206\191\206\189\207\132\206\177\206\185", 1, NONE),
      ("\206\185\206\182\206\191\206\189\207\132\206\177\207\131", 1, NONE),
      (* -is* *)
      ("\206\185\207\131\207\137", 1, NONE), ("\206\185\207\131\206\181\206\185\207\131", 1, NONE),
      ("\206\185\207\131\206\181\206\185", 1, NONE), ("\206\185\207\131\206\191\207\133\206\188\206\181", 1, NONE),
      ("\206\185\207\131\206\181\207\132\206\181", 1, NONE), ("\206\185\207\131\206\191\207\133\206\189", 1, NONE),
      ("\206\185\207\131\206\177", 1, NONE), ("\206\185\207\131\206\181\207\131", 1, NONE),
      ("\206\185\207\131\206\181", 1, NONE), ("\206\185\207\131\206\177\206\188\206\181", 1, NONE),
      ("\206\185\207\131\206\177\207\132\206\181", 1, NONE), ("\206\185\207\131\206\177\206\189", 1, NONE),
      ("\206\185\207\131\206\188\206\191\207\131", 1, NONE), ("\206\185\207\131\206\188\206\191", 1, NONE),
      ("\206\185\207\131\206\188\206\191\207\133", 1, NONE), ("\206\185\207\131\206\188\206\191\206\185", 1, NONE),
      ("\206\185\207\131\206\188\207\137\206\189", 1, NONE), ("\206\185\207\131\206\188\206\191\207\133\207\131", 1, NONE)
    ]

    val step1ExcTrie = E.compileAmongB [
      (* Stems keeping -iz/-is: -anak, -ar, -at, -ax, -axw, -ep, -et, -ik, -il, -in, -ip, -it, -ix, -ok, -ol, -on, -or, -ot, -ox, -ul, -un, -ur, -ut, -ux *)
      ("\206\177\206\183", 1, NONE), ("\206\177\207\129", 1, NONE), ("\206\177\207\132", 1, NONE),
      ("\206\177\206\190", 1, NONE), ("\206\181\207\128", 1, NONE), ("\206\181\207\132", 1, NONE),
      ("\206\185\206\186", 1, NONE), ("\206\185\206\187", 1, NONE), ("\206\185\206\189", 1, NONE),
      ("\206\185\207\128", 1, NONE), ("\206\185\207\132", 1, NONE), ("\206\185\206\190", 1, NONE),
      ("\206\191\206\186", 1, NONE), ("\206\191\206\187", 1, NONE), ("\206\191\206\189", 1, NONE),
      ("\206\191\207\129", 1, NONE), ("\206\191\207\132", 1, NONE), ("\206\191\206\190", 1, NONE),
      ("\207\133\206\187", 1, NONE), ("\207\133\206\189", 1, NONE), ("\207\133\207\129", 1, NONE),
      ("\207\133\207\132", 1, NONE), ("\207\133\206\190", 1, NONE)
    ]

    (* Step 2a: -ades/-adwn *)
    val step2aTrie = E.compileAmongB [
      ("\206\177\206\180\206\181\207\131", 1, NONE), ("\206\177\206\180\207\137\206\189", 1, NONE)
    ]
    val step2aExcTrie = E.compileAmongB [
      ("\206\191\206\186", 1, NONE), ("\206\188\206\177\206\188", 1, NONE),
      ("\206\188\206\177\206\189", 1, NONE), ("\206\188\207\128\206\177\206\188\207\128", 1, NONE),
      ("\207\128\206\177\207\132\206\181\207\129", 1, NONE),
      ("\206\179\206\185\206\177\206\179\206\185", 1, NONE),
      ("\206\189\207\132\206\177\206\189\207\132", 1, NONE),
      ("\206\186\207\133\207\129", 1, NONE),
      ("\206\184\206\181\206\185", 1, NONE),
      ("\207\128\206\181\206\184\206\181\207\129", 1, NONE)
    ]

    (* Step 2b: -edes/-edwn *)
    val step2bTrie = E.compileAmongB [
      ("\206\181\206\180\206\181\207\131", 1, NONE), ("\206\181\206\180\207\137\206\189", 1, NONE)
    ]
    val step2bExcTrie = E.compileAmongB [
      ("\206\191\207\128", 1, NONE), ("\206\185\207\128", 1, NONE),
      ("\206\181\206\188\207\128", 1, NONE), ("\207\133\207\128", 1, NONE),
      ("\206\179\206\183\207\128", 1, NONE), ("\206\180\206\177\207\128", 1, NONE),
      ("\206\186\207\129\206\177\206\185\207\128", 1, NONE), ("\206\187\206\185\207\128", 1, NONE),
      ("\206\186\206\177\207\134", 1, NONE)
    ]

    (* Step 2c: -oudes/-oudwn *)
    val step2cTrie = E.compileAmongB [
      ("\206\191\207\133\206\180\206\181\207\131", 1, NONE), ("\206\191\207\133\206\180\207\137\206\189", 1, NONE)
    ]
    val step2cExcTrie = E.compileAmongB [
      ("\206\177\207\129\206\186", 1, NONE), ("\206\186\206\177\206\187\206\185\206\177\206\186", 1, NONE),
      ("\207\128\206\181\207\132\206\177\206\187", 1, NONE), ("\206\187\207\133\207\135", 1, NONE),
      ("\207\128\206\187\206\181\206\190", 1, NONE), ("\207\131\206\186", 1, NONE),
      ("\207\131", 1, NONE), ("\207\134\206\187", 1, NONE), ("\207\134\207\129", 1, NONE),
      ("\206\178\206\181\206\187", 1, NONE), ("\206\187\206\191\207\133\206\187", 1, NONE),
      ("\207\135\206\189", 1, NONE), ("\207\131\207\128", 1, NONE),
      ("\207\132\207\129\206\177\206\185", 1, NONE), ("\206\177\206\187\206\177\206\179", 1, NONE),
      ("\206\177\206\187\206\181\207\128", 1, NONE)
    ]

    (* Step 2d: -ewn/-eas/-ea/-ees/-ews *)
    val step2dTrie = E.compileAmongB [
      ("\206\181\207\137\206\189", 1, NONE), ("\206\181\206\177\207\131", 1, NONE),
      ("\206\181\206\177", 1, NONE), ("\206\181\206\181\207\131", 1, NONE),
      ("\206\181\207\137\207\131", 1, NONE)
    ]
    val step2dExcTrie = E.compileAmongB [
      ("\206\184", 1, NONE), ("\206\180", 1, NONE), ("\206\181\206\187", 1, NONE),
      ("\206\179\206\177\206\187", 1, NONE), ("\206\189", 1, NONE), ("\207\128", 1, NONE),
      ("\206\185\206\180", 1, NONE), ("\207\128\206\177\207\129", 1, NONE)
    ]

    (* Step 3: -ia/-iou/-iwn *)
    val step3Trie = E.compileAmongB [
      ("\206\185\206\177", 1, NONE), ("\206\185\206\191\207\133", 1, NONE), ("\206\185\207\137\206\189", 1, NONE)
    ]

    (* Step 4: -ika/-iko/-ikou/-ikwn *)
    val step4Trie = E.compileAmongB [
      ("\206\185\206\186\206\177", 1, NONE), ("\206\185\206\186\206\191", 1, NONE),
      ("\206\185\206\186\206\191\207\133", 1, NONE), ("\206\185\206\186\207\137\206\189", 1, NONE)
    ]
    val step4ExcTrie = E.compileAmongB [
      ("\206\177\206\187\207\134", 1, NONE), ("\206\177\206\188\206\181\207\129", 1, NONE),
      ("\206\177\206\189", 1, NONE), ("\206\177\206\189\206\184", 1, NONE), ("\206\177\207\128", 1, NONE),
      ("\206\177\207\129", 1, NONE), ("\206\177\207\129\206\178", 1, NONE),
      ("\206\178\206\177\207\129", 1, NONE), ("\206\178", 1, NONE), ("\206\178\206\191\207\133\207\129", 1, NONE),
      ("\206\179\206\177\206\178", 1, NONE), ("\206\179\206\177\206\187", 1, NONE), ("\206\179\206\181\207\129", 1, NONE),
      ("\206\180", 1, NONE), ("\206\180\206\185\206\186", 1, NONE), ("\206\180\207\133\207\132", 1, NONE),
      ("\206\181\206\187\206\187", 1, NONE), ("\206\182", 1, NONE), ("\206\183\206\184", 1, NONE),
      ("\206\186\206\177\206\186", 1, NONE), ("\206\186\206\177\206\187", 1, NONE), ("\206\186\206\177\206\188", 1, NONE),
      ("\206\186\206\177\206\189", 1, NONE), ("\206\186\206\177\207\129", 1, NONE), ("\206\186\206\177\207\132", 1, NONE),
      ("\206\186\206\181\207\134", 1, NONE), ("\206\186\206\187", 1, NONE), ("\206\186\206\191\206\188", 1, NONE),
      ("\206\186\207\129\206\183\207\132", 1, NONE), ("\206\186\207\137\206\188", 1, NONE),
      ("\206\187", 1, NONE), ("\206\187\206\177\206\184", 1, NONE),
      ("\206\188", 1, NONE), ("\206\188\206\177\206\179", 1, NONE), ("\206\188\206\177\206\186", 1, NONE),
      ("\206\188\206\177\206\189", 1, NONE), ("\206\188\206\177\207\133\207\129", 1, NONE),
      ("\206\188\206\181\206\187", 1, NONE), ("\206\188\206\181\207\129", 1, NONE), ("\206\188\206\183\207\132", 1, NONE),
      ("\206\188\206\185\206\188", 1, NONE), ("\206\188\207\133\207\131\207\132", 1, NONE),
      ("\206\189", 1, NONE), ("\206\189\207\133\206\186", 1, NONE), ("\206\190", 1, NONE),
      ("\206\191\206\188", 1, NONE), ("\206\191\207\128", 1, NONE), ("\206\191\207\131", 1, NONE),
      ("\207\128", 1, NONE), ("\207\128\206\177\206\187", 1, NONE), ("\207\128\206\177\206\189", 1, NONE),
      ("\207\128\206\177\207\128", 1, NONE), ("\207\128\206\177\207\129", 1, NONE), ("\207\128\206\177\207\132", 1, NONE),
      ("\207\128\206\181\206\182", 1, NONE), ("\207\128\206\181\207\129", 1, NONE), ("\207\128\206\181\207\132", 1, NONE),
      ("\207\128\206\183\206\180", 1, NONE), ("\207\128\206\185\206\186", 1, NONE), ("\207\128\206\191\206\180", 1, NONE),
      ("\207\128\206\191\206\187", 1, NONE), ("\207\128\206\191\206\189\207\132", 1, NONE), ("\207\128\207\129", 1, NONE),
      ("\207\128\207\137\206\187", 1, NONE), ("\207\129", 1, NONE), ("\207\129\207\133\207\132", 1, NONE),
      ("\207\131", 1, NONE), ("\207\131\206\177\207\129\206\186", 1, NONE), ("\207\131\206\181\206\187", 1, NONE),
      ("\207\131\206\185\206\180", 1, NONE), ("\207\131\206\186", 1, NONE), ("\207\131\207\128", 1, NONE),
      ("\207\131\207\132", 1, NONE), ("\207\131\207\133\207\129", 1, NONE), ("\207\131\207\134", 1, NONE),
      ("\207\131\207\135", 1, NONE), ("\207\132", 1, NONE), ("\207\132\206\177\206\190", 1, NONE),
      ("\207\132\206\181\207\135\206\189", 1, NONE), ("\207\132\206\183\206\187", 1, NONE),
      ("\207\132\206\188", 1, NONE), ("\207\132\206\191\207\128", 1, NONE),
      ("\207\132\206\191\207\133\207\129\206\186", 1, NONE), ("\207\132\207\129", 1, NONE),
      ("\207\132\207\133\207\128", 1, NONE), ("\207\134", 1, NONE), ("\207\134\206\185\206\187", 1, NONE),
      ("\207\134\206\187", 1, NONE), ("\207\134\207\129", 1, NONE), ("\207\134\207\132", 1, NONE),
      ("\207\135", 1, NONE), ("\207\135\206\177\206\188", 1, NONE), ("\207\135\206\177\207\129", 1, NONE),
      ("\207\134\207\133\207\131", 1, NONE), ("\206\180\206\185\206\186", 1, NONE)
    ]

    (* Step 5a *)
    val step5aLongTrie = E.compileAmongB [
      ("\206\177\206\179\206\177\206\188\206\181", 1, NONE),
      ("\206\183\207\131\206\177\206\188\206\181", 1, NONE),
      ("\206\191\207\133\207\131\206\177\206\188\206\181", 1, NONE),
      ("\206\183\206\186\206\177\206\188\206\181", 1, NONE),
      ("\206\183\206\184\206\177\206\188\206\181", 1, NONE),
      ("\206\177\206\179\206\177\207\132\206\181", 1, NONE),
      ("\206\183\207\131\206\177\207\132\206\181", 1, NONE),
      ("\206\191\207\133\207\131\206\177\207\132\206\181", 1, NONE),
      ("\206\183\206\186\206\177\207\132\206\181", 1, NONE),
      ("\206\183\206\184\206\177\207\132\206\181", 1, NONE),
      ("\206\177\206\179\206\177\206\189", 1, NONE),
      ("\206\183\207\131\206\177\206\189", 1, NONE),
      ("\206\191\207\133\207\131\206\177\206\189", 1, NONE),
      ("\206\183\206\186\206\177\206\189", 1, NONE),
      ("\206\183\206\184\206\177\206\189", 1, NONE),
      ("\206\183\207\131\206\177", 1, NONE), ("\206\183\207\131\206\181", 1, NONE), ("\206\183\207\131\206\181\207\131", 1, NONE),
      ("\206\183\207\131\207\137", 1, NONE), ("\206\183\207\131\206\181\206\185\207\131", 1, NONE), ("\206\183\207\131\206\181\206\185", 1, NONE),
      ("\206\183\207\131\206\191\207\133\206\188\206\181", 1, NONE), ("\206\183\207\131\206\181\207\132\206\181", 1, NONE), ("\206\183\207\131\206\191\207\133\206\189", 1, NONE),
      ("\206\183\206\186\206\177", 1, NONE), ("\206\183\206\186\206\181", 1, NONE), ("\206\183\206\186\206\181\207\131", 1, NONE),
      ("\206\177\206\188\206\181", 2, NONE), ("\206\177\206\189", 2, NONE)
    ]

    val step5aExcTrie = E.compileAmongB [
      ("\206\177\206\178\206\177\207\131\207\132", 1, NONE),
      ("\207\128\206\191\206\187\207\133\207\132", 1, NONE),
      ("\206\177\206\177\206\180", 1, NONE),
      ("\206\177\206\188\206\183\207\135", 1, NONE),
      ("\206\177\206\189\206\177\206\186\206\177\207\132", 1, NONE),
      ("\206\177\206\189\206\177\207\131\207\132", 1, NONE),
      ("\206\177\207\128\206\191\207\131\207\132", 1, NONE),
      ("\206\181\207\128\206\177\206\189\206\177\207\131\207\132", 1, NONE),
      ("\207\131\207\133\206\189\206\180", 1, NONE),
      ("\206\177\207\133\207\132", 1, NONE),
      ("\206\180\206\185\206\177\207\131\207\132", 1, NONE),
      ("\206\184\206\185", 1, NONE),
      ("\207\132\207\129\206\177\206\189\207\131", 1, NONE)
    ]

    (* Step 5b: -omai/-esai/-etai/-omaste/-este/-ontai/-ontousan/-ontan/-oumaste/-osaste/-osastan/-omastan ... *)
    val step5bTrie = E.compileAmongB [
      ("\206\177\206\188\206\177\206\185", 1, NONE), ("\206\177\207\131\206\177\206\185", 1, NONE),
      ("\206\177\207\132\206\177\206\185", 1, NONE),
      ("\206\185\206\191\206\188\206\177\207\131\207\132\206\177\206\189", 1, NONE),
      ("\206\185\206\191\206\188\206\177\207\131\207\132\206\181", 1, NONE),
      ("\206\185\206\191\207\131\206\177\207\131\207\132\206\177\206\189", 1, NONE),
      ("\206\185\206\191\207\131\206\177\207\131\207\132\206\181", 1, NONE),
      ("\206\185\206\191\206\189\207\132\206\191\207\133\207\131\206\177\206\189", 1, NONE),
      ("\206\185\206\191\207\133\206\189\207\132\206\177\206\189", 1, NONE),
      ("\206\191\207\133\206\188\206\177\206\185", 1, NONE),
      ("\206\191\207\133\207\131\206\177\206\185", 1, NONE),
      ("\206\191\207\133\207\132\206\177\206\185", 1, NONE),
      ("\206\191\206\188\206\177\207\131\207\132\206\177\206\189", 1, NONE),
      ("\206\191\206\188\206\177\207\131\207\132\206\181", 1, NONE),
      ("\206\191\207\131\206\177\207\131\207\132\206\177\206\189", 1, NONE),
      ("\206\191\207\131\206\177\207\131\207\132\206\181", 1, NONE),
      ("\206\191\206\189\207\132\206\191\207\133\207\131\206\177\206\189", 1, NONE),
      ("\206\191\206\189\207\132\206\177\206\189", 1, NONE),
      ("\206\191\206\188\206\177\206\185", 1, NONE),
      ("\206\181\207\131\206\177\206\185", 1, NONE),
      ("\206\181\207\132\206\177\206\185", 1, NONE),
      ("\206\185\206\181\207\131\206\177\206\185", 1, NONE),
      ("\206\185\206\181\207\132\206\177\206\185", 1, NONE),
      ("\206\185\206\181\207\131\207\132\206\181", 1, NONE),
      ("\206\185\206\191\207\133\206\189\207\132\206\177\206\185", 1, NONE),
      ("\206\191\207\133\206\189\207\132\206\177\206\185", 1, NONE),
      ("\206\191\206\189\207\132\206\177\206\185", 1, NONE),
      ("\206\181\207\131\207\132\206\181", 2, NONE)
    ]

    val step5bEsteExcTrie = E.compileAmongB [
      ("\207\131\207\132\207\129", 1, NONE), ("\206\180\206\185\206\177\207\135\207\129", 1, NONE),
      ("\207\135\207\129", 1, NONE), ("\206\187\206\185\206\184", 1, NONE),
      ("\206\177\207\129\206\177\206\185\206\191", 1, NONE),
      ("\206\177\207\131\206\178", 1, NONE),
      ("\206\182\206\177\207\131\207\128", 1, NONE),
      ("\206\183\206\188", 1, NONE),
      ("\207\134", 1, NONE), ("\207\128", 1, NONE), ("\206\177\207\128", 1, NONE),
      ("\207\131\207\133\206\188", 1, NONE),
      ("\206\181\207\133\207\129", 1, NONE),
      ("\207\132", 1, NONE),
      ("\206\177\206\189\206\181\207\131", 1, NONE),
      ("\206\177\206\189\206\177\207\128", 1, NONE)
    ]

    (* Step 5c: participles -ontas/-onta/-ontes/-ontos/-ontwn/-ousa/-ousas/-ouses/-ouswn/-wn/-on *)
    val step5cTrie = E.compileAmongB [
      ("\206\191\206\189\207\132\206\177\207\131", 1, NONE),
      ("\206\191\207\133\207\131\206\177", 1, NONE),
      ("\207\137\206\189", 3, NONE)
    ]

    (* Step 5d: comparatives -oteros/-uteros/-wteros *)
    val step5dTrie = E.compileAmongB [
      ("\206\191\207\132\206\181\207\129\206\191\207\131", 1, NONE),
      ("\206\191\207\132\206\181\207\129\206\183", 1, NONE),
      ("\206\191\207\132\206\181\207\129\206\191", 1, NONE),
      ("\206\191\207\132\206\181\207\129\206\191\206\185", 1, NONE),
      ("\206\191\207\132\206\181\207\129\206\181\207\131", 1, NONE),
      ("\206\191\207\132\206\181\207\129\207\137\206\189", 1, NONE),
      ("\206\191\207\132\206\181\207\129\206\177", 1, NONE),
      ("\206\191\207\132\206\181\207\129\206\191\207\133", 1, NONE),
      ("\206\191\207\132\206\181\207\129\206\183\207\131", 1, NONE),
      ("\207\133\207\132\206\181\207\129\206\191\207\131", 1, NONE),
      ("\207\133\207\132\206\181\207\129\206\183", 1, NONE),
      ("\207\133\207\132\206\181\207\129\206\191", 1, NONE),
      ("\207\133\207\132\206\181\207\129\206\191\206\185", 1, NONE),
      ("\207\133\207\132\206\181\207\129\206\181\207\131", 1, NONE),
      ("\207\133\207\132\206\181\207\129\207\137\206\189", 1, NONE),
      ("\207\133\207\132\206\181\207\129\206\177", 1, NONE),
      ("\207\133\207\132\206\181\207\129\206\191\207\133", 1, NONE),
      ("\207\133\207\132\206\181\207\129\206\183\207\131", 1, NONE),
      ("\207\137\207\132\206\181\207\129\206\191\207\131", 1, NONE),
      ("\207\137\207\132\206\181\207\129\206\183", 1, NONE),
      ("\207\137\207\132\206\181\207\129\206\191", 1, NONE),
      ("\207\137\207\132\206\181\207\129\206\191\206\185", 1, NONE),
      ("\207\137\207\132\206\181\207\129\206\181\207\131", 1, NONE),
      ("\207\137\207\132\206\181\207\129\207\137\206\189", 1, NONE),
      ("\207\137\207\132\206\181\207\129\206\177", 1, NONE),
      ("\207\137\207\132\206\181\207\129\206\191\207\133", 1, NONE),
      ("\207\137\207\132\206\181\207\129\206\183\207\131", 1, NONE)
    ]

    (* Step 5f: superlatives -utatos / -otatos / -wtatos *)
    val step5fTrie = E.compileAmongB [
      ("\207\133\207\132\206\177\207\132\206\191\207\131", 1, NONE),
      ("\207\133\207\132\206\177\207\132\206\183", 1, NONE),
      ("\207\133\207\132\206\177\207\132\206\191", 1, NONE),
      ("\207\133\207\132\206\177\207\132\206\191\206\185", 1, NONE),
      ("\207\133\207\132\206\177\207\132\206\181\207\131", 1, NONE),
      ("\207\133\207\132\206\177\207\132\207\137\206\189", 1, NONE),
      ("\207\133\207\132\206\177\207\132\206\177", 1, NONE),
      ("\207\133\207\132\206\177\207\132\206\191\207\133", 1, NONE),
      ("\206\191\207\132\206\177\207\132\206\191\207\131", 1, NONE),
      ("\206\191\207\132\206\177\207\132\206\183", 1, NONE),
      ("\206\191\207\132\206\177\207\132\206\191", 1, NONE),
      ("\206\191\207\132\206\177\207\132\206\191\206\185", 1, NONE),
      ("\206\191\207\132\206\177\207\132\206\181\207\131", 1, NONE),
      ("\206\191\207\132\206\177\207\132\207\137\206\189", 1, NONE),
      ("\206\191\207\132\206\177\207\132\206\177", 1, NONE),
      ("\206\191\207\132\206\177\207\132\206\191\207\133", 1, NONE),
      ("\207\137\207\132\206\177\207\132\206\191\207\131", 1, NONE),
      ("\207\137\207\132\206\177\207\132\206\183", 1, NONE),
      ("\207\137\207\132\206\177\207\132\206\191", 1, NONE),
      ("\207\137\207\132\206\177\207\132\206\191\206\185", 1, NONE),
      ("\207\137\207\132\206\177\207\132\206\181\207\131", 1, NONE),
      ("\207\137\207\132\206\177\207\132\207\137\206\189", 1, NONE),
      ("\207\137\207\132\206\177\207\132\206\177", 1, NONE),
      ("\207\137\207\132\206\177\207\132\206\191\207\133", 1, NONE)
    ]

    (* Step 5h: -wnas/-wnes/-wnwn/-wna *)
    val step5hTrie = E.compileAmongB [
      ("\207\137\206\189\206\177\207\131", 1, NONE),
      ("\207\137\206\189\206\181\207\131", 1, NONE),
      ("\207\137\206\189\207\137\206\189", 1, NONE),
      ("\207\137\206\189\206\177", 1, NONE)
    ]

    (* Step 5k: -idia/-idiwn (diminutive on short stems) *)
    val step5kTrie = E.compileAmongB [
      ("\206\185\206\180\206\185\206\191", 1, NONE),
      ("\206\185\206\180\206\185\206\177", 1, NONE),
      ("\206\185\206\180\206\185\207\137\206\189", 1, NONE)
    ]

    (* Step 5l: -iskos/-isko/-iskou/-iskoi/-iskous/-iskwn *)
    val step5lTrie = E.compileAmongB [
      ("\206\185\207\131\206\186\206\191\207\131", 1, NONE),
      ("\206\185\207\131\206\186\206\191", 1, NONE),
      ("\206\185\207\131\206\186\206\191\207\133", 1, NONE),
      ("\206\185\207\131\206\186\206\191\206\185", 1, NONE),
      ("\206\185\207\131\206\186\206\191\207\133\207\131", 1, NONE),
      ("\206\185\207\131\206\186\207\137\206\189", 1, NONE)
    ]

    (* S1: General inflectional endings when test1 is still true *)
    val g1Trie = E.compileAmongB [
      ("\206\185\206\181", 1, NONE), ("\206\185\206\181\207\131", 3, NONE),
      ("\206\177", 1, NONE), ("\206\177\207\131", 1, NONE),
      ("\206\191\207\131", 1, NONE), ("\206\191\207\133", 1, NONE),
      ("\206\191\206\185", 1, NONE), ("\207\137\206\189", 1, NONE),
      ("\206\191\207\133\207\131", 1, NONE),
      ("\206\181", 1, NONE), ("\206\181\207\131", 1, NONE),
      ("\206\183", 1, NONE), ("\206\183\207\131", 1, NONE),
      ("\206\185", 1, NONE), ("\206\191", 1, NONE), ("\207\137", 1, NONE),
      ("\206\191\207\133\206\188\206\181", 1, NONE),
      ("\206\191\207\133\206\189", 1, NONE), ("\206\191\207\133\206\189\206\181", 1, NONE),
      ("\206\181\206\185\207\131", 1, NONE), ("\206\181\206\185", 1, NONE),
      ("\206\181\207\132\206\181", 1, NONE),
      ("\207\131", 2, NONE)
    ]

    fun hasVowelBefore (e, pos) =
      let
        fun lp i =
          if i >= pos then false
          else if v (E.charAt (e, i)) then true
          else lp (i + 1)
      in
        lp 0
      end
  in
    fun greek (s : string) : string =
      let
        val e = E.newEnv (s, 0, 1, 0)
        val l = E.getL e
        val _ =
          let
            fun normLoop i =
              if i >= l then ()
              else
                let
                  val cp = E.charAt (e, i)
                  val ncp = normGreekCp cp
                in
                  if ncp <> cp then
                    (E.setBra (e, i); E.setKet (e, i + 1); E.sliceFromList (e, [ncp]))
                  else ();
                  normLoop (i + 1)
                end
          in
            normLoop 0
          end
        fun checkLen () = E.getL e >= 3
        fun clrTest1 () = E.setBool (e, 0, false)
      in
        E.setBool (e, 0, true);
        if checkLen () then
          let
            val _ = E.toEnd e
            val _ =
              case E.amongSliceB (e, step1Trie) of
                SOME 1 =>
                  if E.getC e >= 2 then
                    (E.sliceDel e;
                     clrTest1 ();
                     if E.testCmdB (e, fn e =>
                       case E.findAmongB (e, step1ExcTrie) of SOME _ => true | NONE => false) then
                       (E.insertS (e, E.getC e, E.getC e, "\206\185"); ())
                     else ())
                  else ()
              | _ => ()
            val _ =
              if E.getBool (e, 0) then
                (E.toEnd e;
                 case E.amongSliceB (e, step2aTrie) of
                   SOME 1 =>
                     if E.getC e >= 2 andalso E.testCmdB (e, fn e =>
                       case E.findAmongB (e, step2aExcTrie) of SOME _ => true | NONE => false) then
                       E.sliceDel e
                     else ()
                 | _ => ())
              else ()
            val _ =
              if E.getBool (e, 0) then
                (E.toEnd e;
                 case E.amongSliceB (e, step2bTrie) of
                   SOME 1 =>
                     if E.getC e >= 2 andalso E.testCmdB (e, fn e =>
                       case E.findAmongB (e, step2bExcTrie) of SOME _ => true | NONE => false) then
                       (E.sliceDel e; clrTest1 ())
                     else ()
                 | _ => ())
              else ()
            val _ =
              if E.getBool (e, 0) then
                (E.toEnd e;
                 case E.amongSliceB (e, step2cTrie) of
                   SOME 1 =>
                     if E.getC e >= 2 andalso E.testCmdB (e, fn e =>
                       case E.findAmongB (e, step2cExcTrie) of SOME _ => true | NONE => false) then
                       (E.sliceDel e; clrTest1 ())
                     else ()
                 | _ => ())
              else ()
            val _ =
              if E.getBool (e, 0) then
                (E.toEnd e;
                 case E.amongSliceB (e, step2dTrie) of
                   SOME 1 =>
                     if E.getC e >= 2 andalso not (E.testCmdB (e, fn e =>
                       case E.findAmongB (e, step2dExcTrie) of SOME _ => true | NONE => false)) then
                       (E.sliceDel e; clrTest1 ())
                     else ()
                 | _ => ())
              else ()
            val _ =
              if E.getBool (e, 0) then
                (E.toEnd e;
                 case E.amongSliceB (e, step5kTrie) of
                   SOME 1 =>
                     if E.getC e = 2 then (E.sliceDel e; clrTest1 ()) else ()
                 | _ => ())
              else ()
            val _ =
              if E.getBool (e, 0) then
                (E.toEnd e;
                 case E.amongSliceB (e, step3Trie) of
                   SOME 1 =>
                     if E.getC e >= 2 andalso E.testCmdB (e, fn e => E.outGroupingB (e, v)) then
                       (E.sliceDel e; clrTest1 ())
                     else ()
                 | _ => ())
              else ()
            val _ =
              if E.getBool (e, 0) then
                (E.toEnd e;
                 case E.amongSliceB (e, step4Trie) of
                   SOME 1 =>
                     if E.getC e >= 2 then
                       (E.sliceDel e;
                        clrTest1 ();
                        if E.testCmdB (e, fn e =>
                          case E.findAmongB (e, step4ExcTrie) of
                            SOME _ => E.atLimitB e
                          | NONE => false) then
                          ignore (E.insertS (e, E.getC e, E.getC e, "\206\185\206\186"))
                        else ())
                     else ()
                 | _ => ())
              else ()
            val _ =
              if E.getBool (e, 0) then
                (E.toEnd e;
                 case E.amongSliceB (e, step5aLongTrie) of
                   SOME 1 =>
                     if E.getC e >= 2 then
                       (E.sliceDel e;
                        clrTest1 ();
                        if E.testCmdB (e, fn e =>
                          case E.findAmongB (e, step5aExcTrie) of SOME _ => true | NONE => false) then
                          ignore (E.insertS (e, E.getC e, E.getC e, "\206\177"))
                        else ())
                     else ()
                 | SOME 2 =>
                     if E.getC e >= 2 then (E.sliceDel e; clrTest1 ()) else ()
                 | _ => ())
              else ()
            val _ =
              if E.getBool (e, 0) then
                (E.toEnd e;
                 case E.amongSliceB (e, step5bTrie) of
                   SOME 1 =>
                     if E.getC e >= 2 then (E.sliceDel e; clrTest1 ()) else ()
                 | SOME 2 =>
                     if E.getC e >= 2 then
                       if E.testCmdB (e, fn e =>
                         case E.findAmongB (e, step5bEsteExcTrie) of SOME _ => true | NONE => false) then
                         ()
                       else (E.sliceDel e; clrTest1 ())
                     else ()
                 | _ => ())
              else ()
            val _ =
              if E.getBool (e, 0) then
                (E.toEnd e;
                 case E.amongSliceB (e, step5cTrie) of
                   SOME 1 =>
                     if E.getC e >= 2 andalso not (E.testCmdB (e, fn e => E.eqSB (e, "\206\183"))) then
                       (E.sliceDel e; clrTest1 ())
                     else ()
                 | SOME 2 =>
                     if E.getC e >= 2 then (E.sliceDel e; clrTest1 ()) else ()
                 | SOME 3 =>
                     if E.getC e >= 2 andalso
                        (E.testCmdB (e, fn e => E.eqSB (e, "\207\135") orelse E.eqSB (e, "\206\187") orelse
                          E.eqSB (e, "\207\129") orelse E.eqSB (e, "\207\131") orelse E.eqSB (e, "\207\132"))) then
                       (E.sliceDel e; clrTest1 ())
                     else ()
                 | _ => ())
              else ()
            val _ =
              if E.getBool (e, 0) then
                (E.toEnd e;
                 case E.amongSliceB (e, step5dTrie) of
                   SOME 1 => if E.getC e >= 2 then (E.sliceDel e; clrTest1 ()) else ()
                 | _ => ())
              else ()
            val _ =
              if E.getBool (e, 0) then
                (E.toEnd e;
                 case E.amongSliceB (e, step5fTrie) of
                   SOME 1 => if E.getC e >= 2 then (E.sliceDel e; clrTest1 ()) else ()
                 | _ => ())
              else ()
            val _ =
              if E.getBool (e, 0) then
                (E.toEnd e;
                 case E.amongSliceB (e, step5hTrie) of
                   SOME 1 =>
                     if E.getC e >= 2 andalso E.getC e < 4 then (E.sliceDel e; clrTest1 ())
                     else if E.getC e >= 4 andalso not (E.testCmdB (e, fn e => E.eqSB (e, "\207\135\206\181\206\185\206\188"))) then
                       (E.sliceDel e; clrTest1 ())
                     else ()
                 | _ => ())
              else ()
            val _ =
              if E.getBool (e, 0) then
                (E.toEnd e;
                 case E.amongSliceB (e, step5lTrie) of
                   SOME 1 => if E.getC e >= 2 then (E.sliceDel e; clrTest1 ()) else ()
                 | _ => ())
              else ()
            val _ = E.toEnd e
            val _ =
              if E.getBool (e, 0) andalso checkLen () then
                case E.amongSliceB (e, g1Trie) of
                  SOME 1 =>
                    if E.getC e >= 2 andalso hasVowelBefore (e, E.getC e) then E.sliceDel e else ()
                | SOME 2 =>
                    if E.getC e >= 3 andalso E.testCmdB (e, fn e => E.inGroupingB (e, v2)) then
                      E.sliceDel e
                    else ()
                | SOME 3 =>
                    if E.getC e >= 2 then E.sliceFrom (e, "\206\185") else ()
                | _ => ()
              else ()
          in
            ()
          end
        else ();
        E.finish e
      end
  end

  (* ---- Tamil (Snowball 2.2) ---- *)
  local
    (* Tamil: 0B80..0BFF *)
    val pluralTrie = E.compileAmongB [
      ("\224\174\149\224\174\179\224\175\141", 1, NONE), (* kal *)
      ("\224\174\153\224\175\141\224\174\149\224\174\179\224\175\141", 2, NONE), (* ngkal -> m *)
      ("\224\174\149\224\175\141\224\174\149\224\174\179\224\175\141", 1, NONE)  (* kkal *)
    ]

    val caseTrie = E.compileAmongB [
      ("\224\174\164\224\175\141\224\174\164\224\175\136", 2, NONE), (* tthai -> m *)
      ("\224\174\164\224\175\141\224\174\164\224\174\191\224\174\178\224\175\141", 2, NONE), (* tthil -> m *)
      ("\224\174\175\224\174\191\224\174\178\224\175\141", 1, NONE), (* yil *)
      ("\224\174\191\224\174\178\224\175\141", 1, NONE), (* il *)
      ("\224\174\191\224\174\178\224\174\191\224\174\176\224\175\129\224\174\168\224\175\141\224\174\164\224\175\129", 1, NONE), (* ilirunthu *)
      ("\224\174\191\224\174\169\224\175\141", 1, NONE), (* in *)
      ("\224\175\136", 1, NONE), (* ai *)
      ("\224\174\149\224\175\129", 1, NONE), (* ku *)
      ("\224\174\149\224\175\141\224\174\149\224\175\129", 1, NONE), (* kku *)
      ("\224\174\137\224\174\159\224\174\169\224\175\141", 1, NONE), (* utan *)
      ("\224\175\139\224\174\159\224\175\129", 1, NONE), (* otu *)
      ("\224\174\134\224\174\178\224\175\141", 1, NONE), (* al *)
      ("\224\174\190\224\174\178\224\175\141", 1, NONE)  (* aal *)
    ]

    val verbTrie = E.compileAmongB [
      ("\224\174\149\224\175\141\224\174\149\224\174\191\224\174\177\224\175\135\224\174\169\224\175\141", 1, NONE),
      ("\224\174\149\224\174\191\224\174\177\224\175\135\224\174\169\224\175\141", 1, NONE),
      ("\224\174\149\224\175\141\224\174\149\224\175\129\224\174\174\224\175\141", 1, NONE),
      ("\224\174\149\224\174\191\224\174\177\224\174\190\224\174\169\224\175\141", 1, NONE),
      ("\224\174\149\224\175\141\224\174\149\224\174\191\224\174\177\224\174\190\224\174\176\224\175\141", 1, NONE),
      ("\224\174\149\224\175\141\224\174\149\224\174\191\224\174\177\224\174\190\224\174\176\224\175\141\224\174\149\224\174\179\224\175\141", 1, NONE),
      ("\224\174\164\224\175\141\224\174\164\224\174\190\224\174\169\224\175\141", 1, NONE),
      ("\224\174\164\224\175\141\224\174\164\224\174\190\224\174\179\224\175\141", 1, NONE),
      ("\224\174\164\224\175\141\224\174\164\224\174\190\224\174\176\224\175\141", 1, NONE),
      ("\224\174\168\224\175\141\224\174\164\224\174\190\224\174\169\224\175\141", 1, NONE),
      ("\224\174\168\224\175\141\224\174\164\224\174\190\224\174\179\224\175\141", 1, NONE),
      ("\224\174\168\224\175\141\224\174\164\224\174\190\224\174\176\224\175\141", 1, NONE),
      ("\224\174\168\224\175\141\224\174\164\224\174\190\224\174\176\224\175\141\224\174\149\224\174\179\224\175\141", 1, NONE),
      ("\224\174\181\224\174\176\224\175\141", 2, NONE),
      ("\224\174\170\224\174\176\224\175\141", 2, NONE),
      ("\224\174\149\224\174\191\224\174\177\224\174\190\224\174\176\224\175\141", 1, NONE),
      ("\224\174\169\224\175\141\224\174\177\224\174\190\224\174\176\224\175\141\224\174\149\224\174\179\224\175\141", 3, NONE),
      ("\224\174\169\224\175\141\224\174\177\224\174\190\224\174\176\224\175\141", 3, NONE),
      ("\224\174\164\224\175\129", 1, NONE)
    ]

    val fixTrie = E.compileAmongB [
      ("\224\174\159\224\175\141\224\174\159\224\175\141", 1, NONE), (* t + virama + t + virama -> tu *)
      ("\224\174\159\224\175\141\224\174\159", 1, NONE), (* t + virama + t -> tu *)
      ("\224\174\149\224\175\141", 2, NONE) (* k + virama -> del *)
    ]
  in
    fun tamil (s : string) : string =
      let
        val e = E.newEnv (s, 0, 0, 0)
      in
        E.toEnd e;
        if E.getL e >= 4 then
          (ignore (E.doCmdB (e, fn e =>
             case E.amongSliceB (e, pluralTrie) of
               SOME 1 => if E.getC e >= 3 then (E.sliceDel e; true) else false
             | SOME 2 =>
                 if E.getC e >= 3 then (E.sliceFrom (e, "\224\174\174\224\175\141"); true)
                 else if E.getC e >= 2 then (E.sliceFrom (e, "\224\174\153\224\175\141"); true)
                 else false
             | _ => false));
           E.toEnd e;
           ignore (E.doCmdB (e, fn e =>
             case E.amongSliceB (e, caseTrie) of
               SOME 1 => if E.getC e >= 2 then (E.sliceDel e; true) else false
             | SOME 2 => if E.getC e >= 2 then (E.sliceFrom (e, "\224\174\174\224\175\141"); true) else false
             | _ => false));
           E.toEnd e;
           ignore (E.doCmdB (e, fn e =>
             case E.amongSliceB (e, verbTrie) of
               SOME 1 => if E.getC e >= 1 then (E.sliceDel e; true) else false
             | SOME 2 => if E.getC e >= 3 then (E.sliceDel e; true) else false
             | SOME 3 => if E.getC e >= 1 then (E.sliceFrom (e, "\224\174\178\224\175\141"); true) else false
             | _ => false));
           E.toEnd e;
           ignore (E.doCmdB (e, fn e =>
             case E.amongSliceB (e, fixTrie) of
               SOME 1 => if E.getC e >= 2 then (E.sliceFrom (e, "\224\174\159\224\175\129"); true) else false
             | SOME 2 => if E.getC e >= 3 then (E.sliceDel e; true) else false
             | _ => false)))
        else ();
        E.finish e
      end
  end

  (* ---- Turkish (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 0x131, 105, 111, 0xF6, 117, 0xFC]

    fun hasMinSyllables e =
      E.testCmd (e, fn e => (E.setC (e, 0); E.goPast (e, v) andalso E.goPast (e, v)))

    fun hasMinSyllablesUpTo (e, lim) =
      let
        fun lp (i, cnt) =
          if i >= lim then false
          else if v (E.charAt (e, i)) then
            if cnt >= 1 then true else lp (i + 1, 1)
          else lp (i + 1, cnt)
      in
        lp (0, 0)
      end

    val verbTrie = E.compileAmongB [
      ("um", 1, NONE), ("sun", 1, NONE), ("sunuz", 1, NONE),
      ("m\196\177\197\159", 1, NONE), ("mi\197\159", 1, NONE), ("mu\197\159", 1, NONE), ("m\195\188\197\159", 1, NONE),
      ("d\196\177", 1, NONE), ("di", 1, NONE), ("du", 1, NONE), ("d\195\188", 1, NONE),
      ("t\196\177", 1, NONE), ("ti", 1, NONE), ("tu", 1, NONE), ("t\195\188", 1, NONE)
    ]

    val kiTrie = E.compileAmongB [("ki", 1, NONE)]

    val caseTrie = E.compileAmongB [
      ("dan", 1, NONE), ("den", 1, NONE), ("tan", 1, NONE), ("ten", 1, NONE),
      ("da", 1, NONE), ("de", 1, NONE), ("ta", 1, NONE), ("te", 1, NONE),
      ("nda", 1, NONE), ("nde", 1, NONE), ("ndan", 1, NONE), ("nden", 1, NONE),
      ("la", 1, NONE), ("le", 1, NONE), ("yla", 1, NONE), ("yle", 1, NONE)
    ]

    val possTrie = E.compileAmongB [
      ("\196\177m\196\177z", 1, NONE), ("imiz", 1, NONE), ("umuz", 1, NONE), ("\195\188m\195\188z", 1, NONE),
      ("\196\177n\196\177z", 1, NONE), ("iniz", 1, NONE), ("unuz", 1, NONE), ("\195\188n\195\188z", 1, NONE),
      ("im", 1, NONE), ("\196\177m", 1, NONE), ("um", 1, NONE), ("\195\188m", 1, NONE),
      ("in", 1, NONE), ("\196\177n", 1, NONE), ("un", 1, NONE), ("\195\188n", 1, NONE),
      ("\196\177", 2, NONE), ("i", 2, NONE), ("u", 2, NONE), ("\195\188", 2, NONE)
    ]

    val pluralTrie = E.compileAmongB [
      ("lar", 1, NONE), ("ler", 1, NONE)
    ]

    val postTrie = E.compileAmongB [
      ("b", 1, NONE), ("c", 2, NONE), ("d", 3, NONE), ("\196\159", 4, NONE)
    ]
  in
    fun turkish (s : string) : string =
      let
        val e = E.newEnv (s, 0, 0, 0)
        fun tryStrip trie =
          (E.toEnd e;
           if hasMinSyllables e then
             case E.amongSliceB (e, trie) of
               SOME 1 => if E.getC e >= 2 then (E.sliceDel e; true) else false
             | SOME 2 =>
                 if E.getC e >= 2 andalso not (E.testCmdB (e, fn e => E.eqSB (e, "\195\167"))) andalso
                    E.testCmdB (e, fn e => E.outGroupingB (e, v) andalso E.inGroupingB (e, v)) andalso
                    hasMinSyllablesUpTo (e, E.getC e) then
                   (E.sliceDel e; true)
                 else false
             | _ => false
           else false)
      in
        if hasMinSyllables e then
          (ignore (tryStrip verbTrie);
           ignore (tryStrip verbTrie);
           if tryStrip kiTrie then ignore (tryStrip caseTrie) else ignore (tryStrip caseTrie);
           ignore (tryStrip possTrie);
           ignore (tryStrip pluralTrie);
           E.toEnd e;
           ignore (E.doCmdB (e, fn e =>
             case E.amongSliceB (e, postTrie) of
               SOME 1 => (E.sliceFrom (e, "p"); true)
             | SOME 2 => (E.sliceFrom (e, "\195\167"); true)
             | SOME 3 => (E.sliceFrom (e, "t"); true)
             | SOME 4 => (E.sliceFrom (e, "k"); true)
             | _ => false)))
        else ();
        E.finish e
      end
  end

  (* ---- Arabic (Snowball 2.2) ---- *)
  local
    fun isTashkeel cp =
      (cp >= 0x64B andalso cp <= 0x652) orelse cp = 0x670 orelse cp = 0x640

    fun normArabicCp cp =
      if cp = 0x623 orelse cp = 0x625 orelse cp = 0x622 then 0x627
      else cp

    val prefTrie = E.compileAmong [
      ("\216\167\217\132", 1, NONE), (* al *)
      ("\216\168\216\167\217\132", 1, NONE), (* bal *)
      ("\217\131\216\167\217\132", 1, NONE), (* kal *)
      ("\217\132\217\132", 1, NONE) (* ll *)
    ]

    val sufTrie = E.compileAmongB [
      ("\217\138\216\169", 1, NONE), (* y + teh marbuta *)
      ("\217\136\217\134", 1, NONE), (* wn *)
      ("\217\138\217\134", 1, NONE), (* yn *)
      ("\216\167\217\134", 1, NONE), (* an *)
      ("\217\135\216\167", 1, NONE), (* ha *)
      ("\217\135\217\133", 1, NONE), (* hm *)
      ("\217\135\217\134", 1, NONE), (* hn *)
      ("\217\131\217\133", 1, NONE), (* km *)
      ("\217\131\217\134", 1, NONE), (* kn *)
      ("\217\134\216\167", 1, NONE), (* na *)
      ("\216\170", 1, NONE), (* teh *)
      ("\216\169", 1, NONE), (* teh marbuta *)
      ("\217\135", 1, NONE)  (* heh *)
    ]
  in
    fun arabic (s : string) : string =
      let
        val e = E.newEnv (s, 0, 0, 0)
        fun normPass i =
          if i >= E.getL e then ()
          else
            let
              val cp = E.charAt (e, i)
            in
              if isTashkeel cp then
                (E.setBra (e, i); E.setKet (e, i + 1); E.sliceDel e; normPass i)
              else
                let val ncp = normArabicCp cp in
                  if ncp <> cp then
                    (E.setBra (e, i); E.setKet (e, i + 1); E.sliceFromList (e, [ncp]))
                  else ();
                  normPass (i + 1)
                end
            end
      in
        normPass 0;
        if E.getL e > 3 then
          let
            val _ = E.setC (e, 0)
            val isDefined =
              case E.amongSlice (e, prefTrie) of
                SOME 1 => if E.getL e - E.getC e >= 3 then (E.sliceDel e; true) else false
              | _ => false
          in
            E.toEnd e;
            if isDefined then
              ignore (E.doCmdB (e, fn e =>
                if E.eqSB (e, "\216\167\216\170") then
                  if E.getC e >= 3 then (E.setBra (e, E.getC e); E.setKet (e, E.getL e); E.sliceDel e; true) else false
                else false))
            else ();
            E.toEnd e;
            ignore (E.doCmdB (e, fn e =>
              case E.amongSliceB (e, sufTrie) of
                SOME 1 => if E.getC e >= 3 then (E.sliceDel e; true) else false
              | _ => false))
          end
        else ();
        E.finish e
      end
  end
end
