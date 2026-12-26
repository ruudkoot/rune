(* Snowball 2.2 Germanic and Porter1 stemmers: English (Porter2), Porter1,
   Danish, Dutch, German, Norwegian, Swedish, and Yiddish (docs/plans/lib/nlp.md, M7).
   Internal helper for `Stemmer`. *)
structure StemmerSnowballGermanic =
struct
  structure E = StemmerSnowballEnv

  fun isAsciiVowel c =
    c = 97 orelse c = 101 orelse c = 105 orelse c = 111 orelse c = 117 orelse c = 121

  (* ---- English (Porter2, Snowball 2.2) ---- *)
  local
    val v = isAsciiVowel
    fun vWxy c = v c orelse c = 119 orelse c = 120 orelse c = 89
    fun validLi c =
      c = 99 orelse c = 100 orelse c = 101 orelse c = 103 orelse c = 104 orelse
      c = 107 orelse c = 109 orelse c = 110 orelse c = 114 orelse c = 116

    val specialR1 = E.compileAmong [
      ("gener", 1, NONE),
      ("commun", 1, NONE),
      ("arsen", 1, NONE)
    ]

    val exc1 = E.compileAmong [
      ("skis", 1, NONE),
      ("skies", 2, NONE),
      ("dying", 3, NONE),
      ("lying", 4, NONE),
      ("tying", 5, NONE),
      ("idly", 6, NONE),
      ("gently", 7, NONE),
      ("ugly", 8, NONE),
      ("early", 9, NONE),
      ("only", 10, NONE),
      ("singly", 11, NONE),
      ("sky", 12, NONE),
      ("news", 12, NONE),
      ("howe", 12, NONE),
      ("atlas", 12, NONE),
      ("cosmos", 12, NONE),
      ("bias", 12, NONE),
      ("andes", 12, NONE)
    ]

    val exc2 = E.compileAmongB [
      ("inning", 1, NONE),
      ("outing", 1, NONE),
      ("canning", 1, NONE),
      ("herring", 1, NONE),
      ("earring", 1, NONE),
      ("proceed", 1, NONE),
      ("exceed", 1, NONE),
      ("succeed", 1, NONE)
    ]

    val step0Trie = E.compileAmongB [
      ("'", 1, NONE),
      ("'s", 1, NONE),
      ("'s'", 1, NONE)
    ]

    val step1aTrie = E.compileAmongB [
      ("sses", 1, NONE),
      ("ied", 2, NONE),
      ("ies", 2, NONE),
      ("us", 3, NONE),
      ("ss", 3, NONE),
      ("s", 4, NONE)
    ]

    val step1bSubTrie = E.compileAmongB [
      ("at", 1, NONE),
      ("bl", 1, NONE),
      ("iz", 1, NONE),
      ("bb", 2, NONE),
      ("dd", 2, NONE),
      ("ff", 2, NONE),
      ("gg", 2, NONE),
      ("mm", 2, NONE),
      ("nn", 2, NONE),
      ("pp", 2, NONE),
      ("rr", 2, NONE),
      ("tt", 2, NONE)
    ]

    val step1bTrie = E.compileAmongB [
      ("eedly", 1, NONE),
      ("eed", 1, NONE),
      ("ed", 2, NONE),
      ("edly", 2, NONE),
      ("ing", 2, NONE),
      ("ingly", 2, NONE)
    ]

    val step2Trie = E.compileAmongB [
      ("tional", 1, NONE),
      ("enci", 2, NONE),
      ("anci", 3, NONE),
      ("abli", 4, NONE),
      ("entli", 5, NONE),
      ("izer", 6, NONE),
      ("ization", 6, NONE),
      ("ational", 7, NONE),
      ("ation", 7, NONE),
      ("ator", 7, NONE),
      ("alism", 8, NONE),
      ("aliti", 8, NONE),
      ("alli", 8, NONE),
      ("fulness", 9, NONE),
      ("ousli", 10, NONE),
      ("ousness", 10, NONE),
      ("iveness", 11, NONE),
      ("iviti", 11, NONE),
      ("biliti", 12, NONE),
      ("bli", 12, NONE),
      ("ogi", 13, NONE),
      ("fulli", 14, NONE),
      ("lessli", 15, NONE),
      ("li", 16, NONE)
    ]

    val step3Trie = E.compileAmongB [
      ("ational", 1, NONE),
      ("tional", 2, NONE),
      ("alize", 3, NONE),
      ("icate", 4, NONE),
      ("iciti", 4, NONE),
      ("ical", 4, NONE),
      ("ful", 5, NONE),
      ("ness", 5, NONE),
      ("ative", 6, NONE)
    ]

    val step4Trie = E.compileAmongB [
      ("al", 1, NONE),
      ("ance", 1, NONE),
      ("ence", 1, NONE),
      ("er", 1, NONE),
      ("ic", 1, NONE),
      ("able", 1, NONE),
      ("ible", 1, NONE),
      ("ant", 1, NONE),
      ("ement", 1, NONE),
      ("ment", 1, NONE),
      ("ent", 1, NONE),
      ("ism", 1, NONE),
      ("ate", 1, NONE),
      ("iti", 1, NONE),
      ("ous", 1, NONE),
      ("ive", 1, NONE),
      ("ize", 1, NONE),
      ("ion", 2, NONE)
    ]

    val step5Trie = E.compileAmongB [
      ("e", 1, NONE),
      ("l", 2, NONE)
    ]

    fun r1 e = E.getInt (e, 0) <= E.getC e
    fun r2 e = E.getInt (e, 1) <= E.getC e

    fun shortv e =
      E.testCmd (e, fn e => E.outGroupingB (e, vWxy) andalso E.inGroupingB (e, v) andalso E.outGroupingB (e, v))
      orelse E.testCmd (e, fn e => E.outGroupingB (e, v) andalso E.inGroupingB (e, v) andalso E.atLimitB e)

    fun shortWord e = shortv e andalso E.getC e = E.getInt (e, 0)

    fun prelude e =
      (E.setBool (e, 0, false);
       ignore (E.doCmd (e, fn e => E.tryCmd (e, fn e =>
         if (E.setBra (e, E.getC e); E.eqS (e, "'")) then
           (E.setKet (e, E.getC e); E.sliceDel e; true)
         else false)));
       ignore (E.doCmd (e, fn e => E.tryCmd (e, fn e =>
         if (E.setBra (e, E.getC e); E.eqS (e, "y")) then
           (E.setKet (e, E.getC e); E.sliceFrom (e, "Y"); E.setBool (e, 0, true); true)
         else false)));
       E.doCmd (e, fn e =>
         let
           fun loopY i =
             if i + 1 >= E.getL e then true
             else if v (E.charAt (e, i)) andalso E.charAt (e, i + 1) = 121 then
               (E.setBra (e, i + 1); E.setKet (e, i + 2); E.sliceFrom (e, "Y");
                E.setBool (e, 0, true); loopY (i + 1))
             else loopY (i + 1)
         in
           loopY 0
         end))

    fun markRegions e =
      let
        val l = E.getL e
      in
        E.setInt (e, 0, l);
        E.setInt (e, 1, l);
        ignore (E.doCmd (e, fn e =>
          let
            val ok1 =
              (case E.findAmong (e, specialR1) of
                 SOME _ => true
               | NONE =>
                   (E.setC (e, 0);
                    E.goPast (e, v) andalso E.goPastNon (e, v)))
          in
            if not ok1 then false
            else
              (E.setInt (e, 0, E.getC e);
               if E.goPast (e, v) andalso E.goPastNon (e, v) then
                 (E.setInt (e, 1, E.getC e); true)
               else false)
          end))
      end

    fun step0 e =
      E.doCmdB (e, fn e =>
        case E.amongSliceB (e, step0Trie) of
          SOME _ => (E.sliceDel e; true)
        | NONE => false)

    fun step1a e =
      case E.amongSliceB (e, step1aTrie) of
        NONE => ()
      | SOME 1 => E.sliceFrom (e, "ss")
      | SOME 2 =>
          if E.hopB (e, 2) then E.sliceFrom (e, "i")
          else E.sliceFrom (e, "ie")
      | SOME 3 => ()
      | SOME 4 =>
          if E.hopB (e, 1) andalso E.goPastB (e, v) then E.sliceDel e
          else ()
      | SOME _ => ()

    fun step1b e =
      case E.amongSliceB (e, step1bTrie) of
        NONE => ()
      | SOME 1 => if r1 e then E.sliceFrom (e, "ee") else ()
      | SOME 2 =>
          if E.testCmdB (e, fn e => E.goPastB (e, v)) then
            (E.sliceDel e;
             if not (E.testCmdB (e, fn e =>
               case E.amongSliceB (e, step1bSubTrie) of
                 SOME 1 =>
                   let val k = E.getKet e in E.insertS (e, k, k, "e"); true end
               | SOME 2 =>
                   let val k = E.getKet e in
                     if k - 1 >= E.getLb e then (E.setKet (e, k); E.setBra (e, k - 1); E.sliceDel e; true)
                     else false
                   end
               | _ => false)) then
               if shortWord e then
                 let val c = E.getC e in E.insertS (e, c, c, "e") end
               else ()
             else ())
          else ()
      | SOME _ => ()

    fun step1c e =
      (E.setKet (e, E.getC e);
       if E.eqSB (e, "y") orelse E.eqSB (e, "Y") then
         (E.setBra (e, E.getC e);
          if E.outGroupingB (e, v) andalso not (E.atLimitB e) then E.sliceFrom (e, "i")
          else ())
       else ())

    fun step2 e =
      case E.amongSliceB (e, step2Trie) of
        NONE => ()
      | SOME k =>
          if not (r1 e) then ()
          else
            (case k of
               1 => E.sliceFrom (e, "tion")
             | 2 => E.sliceFrom (e, "ence")
             | 3 => E.sliceFrom (e, "ance")
             | 4 => E.sliceFrom (e, "able")
             | 5 => E.sliceFrom (e, "ent")
             | 6 => E.sliceFrom (e, "ize")
             | 7 => E.sliceFrom (e, "ate")
             | 8 => E.sliceFrom (e, "al")
             | 9 => E.sliceFrom (e, "ful")
             | 10 => E.sliceFrom (e, "ous")
             | 11 => E.sliceFrom (e, "ive")
             | 12 => E.sliceFrom (e, "ble")
             | 13 => if E.eqSB (e, "l") then E.sliceFrom (e, "og") else ()
             | 14 => E.sliceFrom (e, "ful")
             | 15 => E.sliceFrom (e, "less")
             | 16 => if E.inGroupingB (e, validLi) then E.sliceDel e else ()
             | _ => ())

    fun step3 e =
      case E.amongSliceB (e, step3Trie) of
        NONE => ()
      | SOME k =>
          if not (r1 e) then ()
          else
            (case k of
               1 => E.sliceFrom (e, "ate")
             | 2 => E.sliceFrom (e, "tion")
             | 3 => E.sliceFrom (e, "al")
             | 4 => E.sliceFrom (e, "ic")
             | 5 => E.sliceDel e
             | 6 => if r2 e then E.sliceDel e else ()
             | _ => ())

    fun step4 e =
      case E.amongSliceB (e, step4Trie) of
        NONE => ()
      | SOME 1 => if r2 e then E.sliceDel e else ()
      | SOME 2 => if r2 e andalso (E.eqSB (e, "s") orelse E.eqSB (e, "t")) then E.sliceDel e else ()
      | SOME _ => ()

    fun step5 e =
      case E.amongSliceB (e, step5Trie) of
        NONE => ()
      | SOME 1 =>
          if r2 e orelse (r1 e andalso not (shortv e)) then E.sliceDel e else ()
      | SOME 2 =>
          if r2 e andalso E.eqSB (e, "l") then E.sliceDel e else ()
      | SOME _ => ()

    fun postlude e =
      if not (E.getBool (e, 0)) then ()
      else
        (E.setC (e, 0);
         ignore (E.repeatCmd (e, fn e =>
           if E.goTo (e, fn c => c = 89) then
             (E.setBra (e, E.getC e);
              if E.eqS (e, "Y") then (E.setKet (e, E.getC e); E.sliceFrom (e, "y"); true)
              else false)
           else false)))
  in
    fun english (s : string) : string =
      let
        val e = E.newEnv (s, 2, 1, 0)
        fun exc1Match () =
          case E.amongSlice (e, exc1) of
            NONE => false
          | SOME k =>
              if not (E.atLimit e) then false
              else
                (case k of
                   1 => E.sliceFrom (e, "ski")
                 | 2 => E.sliceFrom (e, "sky")
                 | 3 => E.sliceFrom (e, "die")
                 | 4 => E.sliceFrom (e, "lie")
                 | 5 => E.sliceFrom (e, "tie")
                 | 6 => E.sliceFrom (e, "idl")
                 | 7 => E.sliceFrom (e, "gentl")
                 | 8 => E.sliceFrom (e, "ugli")
                 | 9 => E.sliceFrom (e, "earli")
                 | 10 => E.sliceFrom (e, "onli")
                 | 11 => E.sliceFrom (e, "singl")
                 | _ => ();
                 true)
      in
        if E.getL e <= 2 then s
        else if exc1Match () then E.finish e
        else
          (E.setC (e, 0);
           ignore (prelude e);
           markRegions e;
           E.toEnd e;
           ignore (step0 e);
           step1a e;
           if (case E.amongSliceB (e, exc2) of SOME _ => E.atLimitB e | NONE => false) then
             ()
           else
             (E.toEnd e; step1b e;
              E.toEnd e; step1c e;
              E.toEnd e; step2 e;
              E.toEnd e; step3 e;
              E.toEnd e; step4 e;
              E.toEnd e; step5 e);
           postlude e;
           E.finish e)
      end
  end

  (* ---- Porter1 (Snowball porter.sbl, Snowball 2.2) ---- *)
  local
    val v = isAsciiVowel
    fun vWxy c = v c orelse c = 119 orelse c = 120 orelse c = 89

    val step1aTrie = E.compileAmongB [
      ("sses", 1, NONE),
      ("ies", 2, NONE),
      ("ss", 3, NONE),
      ("s", 4, NONE)
    ]

    val step1bSubTrie = E.compileAmongB [
      ("at", 1, NONE),
      ("bl", 1, NONE),
      ("iz", 1, NONE),
      ("bb", 2, NONE),
      ("dd", 2, NONE),
      ("ff", 2, NONE),
      ("gg", 2, NONE),
      ("mm", 2, NONE),
      ("nn", 2, NONE),
      ("pp", 2, NONE),
      ("rr", 2, NONE),
      ("tt", 2, NONE)
    ]

    val step1bTrie = E.compileAmongB [
      ("eed", 1, NONE),
      ("ed", 2, NONE),
      ("ing", 2, NONE)
    ]

    val step2Trie = E.compileAmongB [
      ("ational", 1, NONE),
      ("tional", 2, NONE),
      ("enci", 3, NONE),
      ("anci", 4, NONE),
      ("izer", 5, NONE),
      ("abli", 6, NONE),
      ("alli", 7, NONE),
      ("entli", 8, NONE),
      ("eli", 9, NONE),
      ("ousli", 10, NONE),
      ("ization", 5, NONE),
      ("ation", 1, NONE),
      ("ator", 1, NONE),
      ("alism", 7, NONE),
      ("iveness", 11, NONE),
      ("fulness", 12, NONE),
      ("ousness", 10, NONE),
      ("aliti", 7, NONE),
      ("iviti", 11, NONE),
      ("biliti", 13, NONE)
    ]

    val step3Trie = E.compileAmongB [
      ("icate", 1, NONE),
      ("ative", 2, NONE),
      ("alize", 3, NONE),
      ("iciti", 1, NONE),
      ("ical", 1, NONE),
      ("ful", 2, NONE),
      ("ness", 2, NONE)
    ]

    val step4Trie = E.compileAmongB [
      ("al", 1, NONE),
      ("ance", 1, NONE),
      ("ence", 1, NONE),
      ("er", 1, NONE),
      ("ic", 1, NONE),
      ("able", 1, NONE),
      ("ible", 1, NONE),
      ("ant", 1, NONE),
      ("ement", 1, NONE),
      ("ment", 1, NONE),
      ("ent", 1, NONE),
      ("ism", 1, NONE),
      ("ate", 1, NONE),
      ("iti", 1, NONE),
      ("ous", 1, NONE),
      ("ive", 1, NONE),
      ("ize", 1, NONE),
      ("ou", 1, NONE),
      ("ion", 2, NONE)
    ]

    fun r1 e = E.getInt (e, 0) <= E.getC e
    fun r2 e = E.getInt (e, 1) <= E.getC e

    fun shortv e =
      E.testCmd (e, fn e => E.outGroupingB (e, vWxy) andalso E.inGroupingB (e, v) andalso E.outGroupingB (e, v))
  in
    fun porter (s : string) : string =
      let
        val e = E.newEnv (s, 2, 1, 0)
        val l = E.getL e
      in
        E.setBool (e, 0, false);
        ignore (E.doCmd (e, fn e => E.tryCmd (e, fn e =>
          if (E.setBra (e, E.getC e); E.eqS (e, "y")) then
            (E.setKet (e, E.getC e); E.sliceFrom (e, "Y"); E.setBool (e, 0, true); true)
          else false)));
        ignore (E.doCmd (e, fn e => E.repeatCmd (e, fn e =>
          if E.goTo (e, v) andalso E.inGrouping (e, v) andalso
             (E.setBra (e, E.getC e); E.eqS (e, "y")) then
            (E.setKet (e, E.getC e); E.sliceFrom (e, "Y"); E.setBool (e, 0, true); true)
          else false)));
        E.setInt (e, 0, l);
        E.setInt (e, 1, l);
        ignore (E.doCmd (e, fn e =>
          if E.goPast (e, v) andalso E.goPastNon (e, v) then
            (E.setInt (e, 0, E.getC e);
             if E.goPast (e, v) andalso E.goPastNon (e, v) then
               (E.setInt (e, 1, E.getC e); true)
             else false)
          else false));
        E.toEnd e;
        (case E.amongSliceB (e, step1aTrie) of
           SOME 1 => E.sliceFrom (e, "ss")
         | SOME 2 => E.sliceFrom (e, "i")
         | SOME 3 => ()
         | SOME 4 => E.sliceDel e
         | _ => ());
        E.toEnd e;
        (case E.amongSliceB (e, step1bTrie) of
           SOME 1 => if r1 e then E.sliceFrom (e, "ee") else ()
         | SOME 2 =>
             if E.testCmdB (e, fn e => E.goPastB (e, v)) then
               (E.sliceDel e;
                if not (E.testCmdB (e, fn e =>
                  case E.amongSliceB (e, step1bSubTrie) of
                    SOME 1 =>
                      let val k = E.getKet e in E.insertS (e, k, k, "e"); true end
                  | SOME 2 =>
                      let val k = E.getKet e in
                        if k - 1 >= E.getLb e then (E.setKet (e, k); E.setBra (e, k - 1); E.sliceDel e; true)
                        else false
                      end
                  | _ => false)) then
                  if E.getC e = E.getInt (e, 0) andalso shortv e then
                    let val c = E.getC e in E.insertS (e, c, c, "e") end
                  else ()
                else ())
             else ()
         | _ => ());
        E.toEnd e;
        (E.setKet (e, E.getC e);
         if (E.eqSB (e, "y") orelse E.eqSB (e, "Y")) andalso
            (E.setBra (e, E.getC e); E.goPastB (e, v)) then
           E.sliceFrom (e, "i")
         else ());
        E.toEnd e;
        (case E.amongSliceB (e, step2Trie) of
           SOME k =>
             if r1 e then
               (case k of
                  1 => E.sliceFrom (e, "ate")
                | 2 => E.sliceFrom (e, "tion")
                | 3 => E.sliceFrom (e, "ence")
                | 4 => E.sliceFrom (e, "ance")
                | 5 => E.sliceFrom (e, "ize")
                | 6 => E.sliceFrom (e, "able")
                | 7 => E.sliceFrom (e, "al")
                | 8 => E.sliceFrom (e, "ent")
                | 9 => E.sliceFrom (e, "e")
                | 10 => E.sliceFrom (e, "ous")
                | 11 => E.sliceFrom (e, "ive")
                | 12 => E.sliceFrom (e, "ful")
                | 13 => E.sliceFrom (e, "ble")
                | _ => ())
             else ()
         | NONE => ());
        E.toEnd e;
        (case E.amongSliceB (e, step3Trie) of
           SOME k =>
             if r1 e then
               (case k of
                  1 => E.sliceFrom (e, "ic")
                | 2 => E.sliceDel e
                | 3 => E.sliceFrom (e, "al")
                | _ => ())
             else ()
         | NONE => ());
        E.toEnd e;
        (case E.amongSliceB (e, step4Trie) of
           SOME 1 => if r2 e then E.sliceDel e else ()
         | SOME 2 => if r2 e andalso (E.eqSB (e, "s") orelse E.eqSB (e, "t")) then E.sliceDel e else ()
         | _ => ());
        E.toEnd e;
        (E.setKet (e, E.getC e);
         if E.eqSB (e, "e") then
           (E.setBra (e, E.getC e);
            if r2 e orelse (r1 e andalso not (shortv e)) then E.sliceDel e else ())
         else ());
        E.toEnd e;
        (E.setKet (e, E.getC e);
         if E.eqSB (e, "l") then
           (E.setBra (e, E.getC e);
            if r2 e andalso E.eqSB (e, "l") then E.sliceDel e else ())
         else ());
        if E.getBool (e, 0) then
          (E.setC (e, 0);
           ignore (E.repeatCmd (e, fn e =>
             if E.goTo (e, fn c => c = 89) then
               (E.setBra (e, E.getC e);
                if E.eqS (e, "Y") then (E.setKet (e, E.getC e); E.sliceFrom (e, "y"); true) else false)
             else false)))
        else ();
        E.finish e
      end
  end

  (* ---- Shared Nordic region marker ---- *)
  fun markNordicP1 (e : E.env, v : int -> bool) : unit =
    let
      val l = E.getL e
    in
      E.setInt (e, 0, l);
      ignore (E.doCmd (e, fn e =>
        if E.hop (e, 3) then
          (E.setInt (e, 1, E.getC e);
           E.setC (e, 0);
           if E.goTo (e, v) andalso E.goPastNon (e, v) then
             (E.setInt (e, 0, if E.getC e < E.getInt (e, 1) then E.getInt (e, 1) else E.getC e); true)
           else false)
        else false))
    end

  fun inR1 (e : E.env, f : E.env -> bool) : unit =
    ignore (E.doCmdB (e, fn e =>
      let
        val p1 = E.getInt (e, 0)
      in
        if E.getC e < p1 then false
        else
          let
            val oldLb = E.getLb e
            val _ = E.setLb (e, p1)
            val res = f e
          in
            E.setLb (e, oldLb);
            res
          end
      end))

  (* ---- Danish (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117, 121, 0xE6, 0xF8, 0xE5]
    val sEnding = E.inSet [97, 98, 99, 100, 102, 103, 104, 106, 107, 108, 109, 110, 111, 112, 114, 116, 118, 121, 122, 0xE5]

    val mainSuffixTrie = E.compileAmongB [
      ("hed", 1, NONE), ("ethed", 1, NONE), ("ered", 1, NONE), ("e", 1, NONE),
      ("erede", 1, NONE), ("ende", 1, NONE), ("erende", 1, NONE), ("ene", 1, NONE),
      ("erne", 1, NONE), ("ere", 1, NONE), ("en", 1, NONE), ("heden", 1, NONE),
      ("eren", 1, NONE), ("er", 1, NONE), ("heder", 1, NONE), ("erer", 1, NONE),
      ("heds", 1, NONE), ("es", 1, NONE), ("endes", 1, NONE), ("erendes", 1, NONE),
      ("enes", 1, NONE), ("ernes", 1, NONE), ("eres", 1, NONE), ("ens", 1, NONE),
      ("hedens", 1, NONE), ("erens", 1, NONE), ("ers", 1, NONE), ("ets", 1, NONE),
      ("erets", 1, NONE), ("et", 1, NONE), ("eret", 1, NONE),
      ("s", 2, NONE)
    ]

    val pairTrie = E.compileAmongB [
      ("gd", 1, NONE), ("dt", 1, NONE), ("gt", 1, NONE), ("kt", 1, NONE)
    ]

    val otherSuffixTrie = E.compileAmongB [
      ("ig", 1, NONE), ("lig", 1, NONE), ("elig", 1, NONE), ("els", 1, NONE),
      ("l\195\184st", 2, NONE)
    ]

    fun consonantPair e =
      inR1 (e, fn e =>
        (E.setKet (e, E.getC e);
         case E.findAmongB (e, pairTrie) of
           NONE => false
         | SOME _ =>
             (E.setC (e, E.getKet e);
              if E.hopB (e, 1) then (E.setBra (e, E.getC e); E.sliceDel e; true)
              else false)))
  in
    fun danish (s : string) : string =
      let
        val e = E.newEnv (s, 2, 0, 1)
      in
        markNordicP1 (e, v);
        E.toEnd e;
        inR1 (e, fn e =>
          case E.amongSliceB (e, mainSuffixTrie) of
            SOME 1 => (E.sliceDel e; true)
          | SOME 2 => if E.inGroupingB (e, sEnding) then (E.sliceDel e; true) else false
          | _ => false);
        E.toEnd e;
        consonantPair e;
        E.toEnd e;
        ignore (E.doCmd (e, fn e =>
          (E.setKet (e, E.getC e);
           if E.eqSB (e, "st") then
             (E.setBra (e, E.getC e);
              if E.eqSB (e, "ig") then (E.sliceDel e; true) else false)
           else false)));
        E.toEnd e;
        inR1 (e, fn e =>
          case E.amongSliceB (e, otherSuffixTrie) of
            SOME 1 => (E.sliceDel e; E.setLb (e, 0); consonantPair e; true)
          | SOME 2 => (E.sliceFrom (e, "l\195\184s"); true)
          | _ => false);
        E.toEnd e;
        inR1 (e, fn e =>
          (E.setKet (e, E.getC e);
           if E.outGroupingB (e, v) then
             let
               val c = E.getC e
               val ch = E.charAt (e, c)
             in
               E.setBra (e, c);
               E.setLb (e, 0);
               if E.eqListB (e, [ch]) then (E.sliceDel e; true) else false
             end
           else false));
        E.finish e
      end
  end

  (* ---- Norwegian (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117, 121, 0xE6, 0xF8, 0xE5]
    val sEnding = E.inSet [98, 99, 100, 102, 103, 104, 106, 108, 109, 110, 111, 112, 114, 116, 118, 121, 122]

    val mainSuffixTrie = E.compileAmongB [
      ("a", 1, NONE), ("e", 1, NONE), ("ede", 1, NONE), ("ande", 1, NONE),
      ("ende", 1, NONE), ("ane", 1, NONE), ("ene", 1, NONE), ("hetene", 1, NONE),
      ("erte", 1, NONE), ("en", 1, NONE), ("heten", 1, NONE), ("ar", 1, NONE),
      ("er", 1, NONE), ("heter", 1, NONE), ("as", 1, NONE), ("es", 1, NONE),
      ("edes", 1, NONE), ("endes", 1, NONE), ("enes", 1, NONE), ("hetenes", 1, NONE),
      ("ens", 1, NONE), ("hetens", 1, NONE), ("ers", 1, NONE), ("ets", 1, NONE),
      ("et", 1, NONE), ("het", 1, NONE), ("ast", 1, NONE),
      ("s", 2, NONE),
      ("ert", 3, NONE), ("et", 1, NONE)
    ]

    val mainSuffixTrieNoDup = E.compileAmongB [
      ("a", 1, NONE), ("e", 1, NONE), ("ede", 1, NONE), ("ande", 1, NONE),
      ("ende", 1, NONE), ("ane", 1, NONE), ("ene", 1, NONE), ("hetene", 1, NONE),
      ("erte", 1, NONE), ("en", 1, NONE), ("heten", 1, NONE), ("ar", 1, NONE),
      ("er", 1, NONE), ("heter", 1, NONE), ("as", 1, NONE), ("es", 1, NONE),
      ("edes", 1, NONE), ("endes", 1, NONE), ("enes", 1, NONE), ("hetenes", 1, NONE),
      ("ens", 1, NONE), ("hetens", 1, NONE), ("ers", 1, NONE), ("ets", 1, NONE),
      ("et", 1, NONE), ("het", 1, NONE), ("ast", 1, NONE),
      ("s", 2, NONE),
      ("ert", 3, NONE)
    ]

    val pairTrie = E.compileAmongB [
      ("dt", 1, NONE), ("vt", 1, NONE)
    ]

    val otherSuffixTrie = E.compileAmongB [
      ("leg", 1, NONE), ("eleg", 1, NONE), ("ig", 1, NONE), ("eig", 1, NONE),
      ("lig", 1, NONE), ("elig", 1, NONE), ("els", 1, NONE), ("lov", 1, NONE),
      ("elov", 1, NONE), ("slov", 1, NONE), ("hetslov", 1, NONE)
    ]
  in
    fun norwegian (s : string) : string =
      let
        val e = E.newEnv (s, 2, 0, 0)
        val _ = mainSuffixTrie
      in
        markNordicP1 (e, v);
        E.toEnd e;
        inR1 (e, fn e =>
          case E.amongSliceB (e, mainSuffixTrieNoDup) of
            SOME 1 => (E.sliceDel e; true)
          | SOME 2 =>
              if E.inGroupingB (e, sEnding) orelse (E.eqSB (e, "k") andalso E.outGroupingB (e, v)) then
                (E.sliceDel e; true)
              else false
          | SOME 3 => (E.sliceFrom (e, "er"); true)
          | _ => false);
        E.toEnd e;
        inR1 (e, fn e =>
          (E.setKet (e, E.getC e);
           case E.findAmongB (e, pairTrie) of
             NONE => false
           | SOME _ =>
               (E.setC (e, E.getKet e);
                if E.hopB (e, 1) then (E.setBra (e, E.getC e); E.sliceDel e; true)
                else false)));
        E.toEnd e;
        inR1 (e, fn e =>
          case E.amongSliceB (e, otherSuffixTrie) of
            SOME 1 => (E.sliceDel e; true)
          | _ => false);
        E.finish e
      end
  end

  (* ---- Swedish (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117, 121, 0xE4, 0xE5, 0xF6]
    val sEnding = E.inSet [98, 99, 100, 102, 103, 104, 106, 107, 108, 109, 110, 111, 112, 114, 116, 118, 121]

    val mainSuffixTrie = E.compileAmongB [
      ("a", 1, NONE), ("arna", 1, NONE), ("erna", 1, NONE), ("heterna", 1, NONE),
      ("orna", 1, NONE), ("ad", 1, NONE), ("e", 1, NONE), ("ade", 1, NONE),
      ("ande", 1, NONE), ("arne", 1, NONE), ("are", 1, NONE), ("aste", 1, NONE),
      ("en", 1, NONE), ("anden", 1, NONE), ("aren", 1, NONE), ("heten", 1, NONE),
      ("ern", 1, NONE), ("ar", 1, NONE), ("er", 1, NONE), ("heter", 1, NONE),
      ("or", 1, NONE), ("s", 2, NONE), ("as", 1, NONE), ("arnas", 1, NONE),
      ("ernas", 1, NONE), ("ornas", 1, NONE), ("es", 1, NONE), ("ades", 1, NONE),
      ("andes", 1, NONE), ("ens", 1, NONE), ("arens", 1, NONE), ("hetens", 1, NONE),
      ("erns", 1, NONE), ("at", 1, NONE), ("andet", 1, NONE), ("het", 1, NONE),
      ("ast", 1, NONE)
    ]

    val pairTrie = E.compileAmongB [
      ("dd", 1, NONE), ("gd", 1, NONE), ("nn", 1, NONE), ("dt", 1, NONE),
      ("gt", 1, NONE), ("kt", 1, NONE), ("tt", 1, NONE)
    ]

    val otherSuffixTrie = E.compileAmongB [
      ("ig", 1, NONE), ("lig", 1, NONE), ("els", 1, NONE),
      ("l\195\182st", 2, NONE), ("fullt", 3, NONE)
    ]
  in
    fun swedish (s : string) : string =
      let
        val e = E.newEnv (s, 2, 0, 0)
      in
        markNordicP1 (e, v);
        E.toEnd e;
        inR1 (e, fn e =>
          case E.amongSliceB (e, mainSuffixTrie) of
            SOME 1 => (E.sliceDel e; true)
          | SOME 2 => if E.inGroupingB (e, sEnding) then (E.sliceDel e; true) else false
          | _ => false);
        E.toEnd e;
        inR1 (e, fn e =>
          if E.testCmd (e, fn e =>
            case E.findAmongB (e, pairTrie) of SOME _ => true | NONE => false) then
            (E.setKet (e, E.getC e);
             if E.hopB (e, 1) then (E.setBra (e, E.getC e); E.sliceDel e; true)
             else false)
          else false);
        E.toEnd e;
        inR1 (e, fn e =>
          case E.amongSliceB (e, otherSuffixTrie) of
            SOME 1 => (E.sliceDel e; true)
          | SOME 2 => (E.sliceFrom (e, "l\195\182s"); true)
          | SOME 3 => (E.sliceFrom (e, "full"); true)
          | _ => false);
        E.finish e
      end
  end

  (* ---- Dutch (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117, 121, 0xE8]
    val vI = E.inSet [97, 101, 105, 111, 117, 121, 0xE8, 73]
    val vJ = E.inSet [97, 101, 105, 111, 117, 121, 0xE8, 106]

    val preludeTrie = E.compileAmong [
      ("", 6, NONE),
      ("\195\161", 1, NONE), ("\195\164", 1, NONE),
      ("\195\169", 2, NONE), ("\195\171", 2, NONE),
      ("\195\173", 3, NONE), ("\195\175", 3, NONE),
      ("\195\179", 4, NONE), ("\195\182", 4, NONE),
      ("\195\186", 5, NONE), ("\195\188", 5, NONE)
    ]

    val postludeTrie = E.compileAmong [
      ("", 3, NONE),
      ("I", 2, NONE),
      ("Y", 1, NONE)
    ]

    val undoubleTrie = E.compileAmongB [
      ("dd", 1, NONE), ("kk", 1, NONE), ("tt", 1, NONE)
    ]

    val suffixTrie = E.compileAmongB [
      ("heden", 1, NONE),
      ("en", 2, NONE), ("ene", 2, NONE),
      ("s", 3, NONE), ("se", 3, NONE)
    ]

    val derivTrie = E.compileAmongB [
      ("end", 1, NONE), ("ing", 1, NONE),
      ("ig", 2, NONE),
      ("lijk", 3, NONE),
      ("baar", 4, NONE),
      ("bar", 5, NONE)
    ]

    fun r1 e = E.getInt (e, 0) <= E.getC e
    fun r2 e = E.getInt (e, 1) <= E.getC e

    fun undouble e =
      if E.testCmdB (e, fn e =>
        case E.amongSliceB (e, undoubleTrie) of SOME _ => true | NONE => false) then
        let val k = E.getC e in
          if k - 1 >= E.getLb e then (E.setKet (e, k); E.setBra (e, k - 1); E.sliceDel e) else ()
        end
      else ()

    fun eEnding e =
      (E.setBool (e, 0, false);
       E.setKet (e, E.getC e);
       if E.eqSB (e, "e") then
         (E.setBra (e, E.getC e);
          if r1 e andalso E.testCmdB (e, fn e => E.outGroupingB (e, v)) then
            (E.sliceDel e; E.setBool (e, 0, true); undouble e)
          else ())
       else ())

    fun enEnding e =
      if E.testCmdB (e, fn e => E.outGroupingB (e, v)) andalso
         E.testCmdB (e, fn e => not (E.eqSB (e, "gem"))) then
        (E.sliceDel e; undouble e)
      else ()
  in
    fun dutch (s : string) : string =
      let
        val e = E.newEnv (s, 2, 1, 0)
        val l = E.getL e
      in
        E.setC (e, 0);
        ignore (E.repeatCmd (e, fn e =>
          case E.amongSlice (e, preludeTrie) of
            SOME 1 => (E.sliceFrom (e, "a"); true)
          | SOME 2 => (E.sliceFrom (e, "e"); true)
          | SOME 3 => (E.sliceFrom (e, "i"); true)
          | SOME 4 => (E.sliceFrom (e, "o"); true)
          | SOME 5 => (E.sliceFrom (e, "u"); true)
          | SOME 6 => E.hop (e, 1)
          | _ => false));
        E.setC (e, 0);
        ignore (E.doCmd (e, fn e => E.tryCmd (e, fn e =>
          (E.setBra (e, E.getC e);
           if E.eqS (e, "y") then (E.setKet (e, E.getC e); E.sliceFrom (e, "Y"); true)
           else false))));
        E.setC (e, 0);
        ignore (E.doCmd (e, fn e => E.repeatCmd (e, fn e =>
          if E.goTo (e, v) then
            (ignore (E.hop (e, 1));
             E.tryCmd (e, fn e =>
               (E.setBra (e, E.getC e);
                if E.eqS (e, "i") andalso
                   (E.setKet (e, E.getC e); E.inGrouping (e, v)) then
                  (E.sliceFrom (e, "I"); true)
                else if (E.setC (e, E.getBra e); E.eqS (e, "y")) then
                  (E.setKet (e, E.getC e); E.sliceFrom (e, "Y"); true)
                else false));
             true)
          else false)));
        E.setInt (e, 0, l);
        E.setInt (e, 1, l);
        ignore (E.doCmd (e, fn e =>
          if E.goPast (e, v) andalso E.goPastNon (e, v) then
            (let val p1 = E.getC e in E.setInt (e, 0, if p1 < 3 then 3 else p1) end;
             if E.goPast (e, v) andalso E.goPastNon (e, v) then
               (E.setInt (e, 1, E.getC e); true)
             else false)
          else false));
        E.toEnd e;
        ignore (E.doCmd (e, fn e =>
          (E.setBool (e, 0, false);
           (case E.amongSliceB (e, suffixTrie) of
              SOME 1 => if r1 e then E.sliceFrom (e, "heid") else ()
            | SOME 2 => if r1 e then enEnding e else ()
            | SOME 3 => if r1 e andalso E.outGroupingB (e, vJ) then E.sliceDel e else ()
            | _ => ());
           E.toEnd e;
           eEnding e;
           E.toEnd e;
           (E.setKet (e, E.getC e);
            if E.eqSB (e, "heid") then
              (E.setBra (e, E.getC e);
               if r2 e andalso not (E.eqSB (e, "c")) then
                 (E.sliceDel e;
                  E.setKet (e, E.getC e);
                  if E.eqSB (e, "en") then
                    (E.setBra (e, E.getC e); if r1 e then enEnding e else ())
                  else ())
               else ())
            else ());
           E.toEnd e;
           (case E.amongSliceB (e, derivTrie) of
              SOME 1 =>
                if r2 e then
                  (E.sliceDel e;
                   if E.testCmd (e, fn e =>
                     (E.setKet (e, E.getC e);
                      if E.eqSB (e, "ig") then
                        (E.setBra (e, E.getC e);
                         r2 e andalso not (E.eqSB (e, "e")))
                      else false)) then
                     (E.setKet (e, E.getC e); ignore (E.eqSB (e, "ig")); E.setBra (e, E.getC e); E.sliceDel e)
                   else undouble e)
                else ()
            | SOME 2 => if r2 e andalso not (E.eqSB (e, "e")) then E.sliceDel e else ()
            | SOME 3 => if r2 e then (E.sliceDel e; eEnding e) else ()
            | SOME 4 => if r2 e then E.sliceDel e else ()
            | SOME 5 => if r2 e andalso E.getBool (e, 0) then E.sliceDel e else ()
            | _ => ());
           E.toEnd e;
           ignore (E.doCmd (e, fn e =>
             if E.outGroupingB (e, vI) then
               let
                 val _ = E.setKet (e, E.getC e)
               in
                 if E.eqSB (e, "aa") orelse E.eqSB (e, "ee") orelse E.eqSB (e, "oo") orelse E.eqSB (e, "uu") then
                   (ignore (E.hop (e, 1));
                    E.setBra (e, E.getC e);
                    ignore (E.hopB (e, 1));
                    if E.outGroupingB (e, v) then (E.sliceDel e; true) else false)
                 else false
               end
             else false));
           true)));
        E.setC (e, 0);
        ignore (E.repeatCmd (e, fn e =>
          case E.amongSlice (e, postludeTrie) of
            SOME 1 => (E.sliceFrom (e, "y"); true)
          | SOME 2 => (E.sliceFrom (e, "i"); true)
          | SOME 3 => E.hop (e, 1)
          | _ => false));
        E.finish e
      end
  end

  (* ---- German (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117, 121, 0xE4, 0xF6, 0xFC]
    val sEnding = E.inSet [98, 100, 102, 103, 104, 107, 108, 109, 110, 114, 116]
    val stEnding = E.inSet [98, 100, 102, 103, 104, 107, 108, 109, 110, 116]

    val postludeTrie = E.compileAmong [
      ("", 6, NONE),
      ("Y", 1, NONE),
      ("U", 2, NONE),
      ("\195\164", 3, NONE),
      ("\195\182", 4, NONE),
      ("\195\188", 5, NONE)
    ]

    val step1Trie = E.compileAmongB [
      ("em", 1, NONE), ("ern", 1, NONE), ("er", 1, NONE),
      ("e", 2, NONE), ("en", 2, NONE), ("es", 2, NONE),
      ("s", 3, NONE)
    ]

    val step2Trie = E.compileAmongB [
      ("en", 1, NONE), ("er", 1, NONE), ("est", 1, NONE),
      ("st", 2, NONE)
    ]

    val step3Trie = E.compileAmongB [
      ("end", 1, NONE), ("ung", 1, NONE),
      ("ig", 2, NONE), ("ik", 2, NONE), ("isch", 2, NONE),
      ("lich", 3, NONE), ("heit", 3, NONE),
      ("keit", 4, NONE)
    ]

    fun r1 e = E.getInt (e, 0) <= E.getC e
    fun r2 e = E.getInt (e, 1) <= E.getC e
  in
    fun german (s : string) : string =
      let
        val e = E.newEnv (s, 3, 0, 0)
      in
        E.setC (e, 0);
        ignore (E.repeatCmd (e, fn e =>
          (E.setBra (e, E.getC e);
           if E.eqS (e, "\195\159") then (E.setKet (e, E.getC e); E.sliceFrom (e, "ss"); true)
           else E.hop (e, 1))));
        E.setC (e, 0);
        ignore (E.repeatCmd (e, fn e =>
          if E.goTo (e, v) then
            (ignore (E.hop (e, 1));
             E.tryCmd (e, fn e =>
               (E.setBra (e, E.getC e);
                if E.eqS (e, "u") andalso (E.setKet (e, E.getC e); E.inGrouping (e, v)) then
                  (E.sliceFrom (e, "U"); true)
                else if (E.setC (e, E.getBra e); E.eqS (e, "y")) andalso
                        (E.setKet (e, E.getC e); E.inGrouping (e, v)) then
                  (E.sliceFrom (e, "Y"); true)
                else false));
             true)
          else false));
        let
          val l = E.getL e
        in
          E.setC (e, 0);
          E.setInt (e, 0, l);
          E.setInt (e, 1, l);
          ignore (E.doCmd (e, fn e =>
            if E.hop (e, 3) then
              (E.setInt (e, 2, E.getC e);
               E.setC (e, 0);
               if E.goPast (e, v) andalso E.goPastNon (e, v) then
                 (E.setInt (e, 0, if E.getC e < E.getInt (e, 2) then E.getInt (e, 2) else E.getC e);
                  if E.goPast (e, v) andalso E.goPastNon (e, v) then
                    (E.setInt (e, 1, E.getC e); true)
                  else false)
               else false)
            else false))
        end;
        E.toEnd e;
        ignore (E.doCmdB (e, fn e =>
          case E.amongSliceB (e, step1Trie) of
            SOME 1 => if r1 e then (E.sliceDel e; true) else false
          | SOME 2 =>
              if r1 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "s") then
                      (E.setBra (e, E.getC e);
                       if E.testCmdB (e, fn e => E.eqSB (e, "nis")) then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | SOME 3 => if r1 e andalso E.inGroupingB (e, sEnding) then (E.sliceDel e; true) else false
          | _ => false));
        E.toEnd e;
        ignore (E.doCmdB (e, fn e =>
          case E.amongSliceB (e, step2Trie) of
            SOME 1 => if r1 e then (E.sliceDel e; true) else false
          | SOME 2 =>
              if r1 e andalso E.inGroupingB (e, stEnding) andalso E.hopB (e, 3) then
                (E.sliceDel e; true)
              else false
          | _ => false));
        E.toEnd e;
        ignore (E.doCmdB (e, fn e =>
          case E.amongSliceB (e, step3Trie) of
            SOME 1 =>
              if r2 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "ig") then
                      (E.setBra (e, E.getC e);
                       if r2 e andalso not (E.eqSB (e, "e")) then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | SOME 2 => if r2 e andalso not (E.eqSB (e, "e")) then (E.sliceDel e; true) else false
          | SOME 3 =>
              if r2 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "er") orelse E.eqSB (e, "en") then
                      (E.setBra (e, E.getC e);
                       if r1 e then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | SOME 4 =>
              if r2 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "lich") orelse E.eqSB (e, "ig") then
                      (E.setBra (e, E.getC e);
                       if r2 e then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | _ => false));
        E.setC (e, 0);
        ignore (E.repeatCmd (e, fn e =>
          case E.amongSlice (e, postludeTrie) of
            SOME 1 => (E.sliceFrom (e, "y"); true)
          | SOME 2 => (E.sliceFrom (e, "u"); true)
          | SOME 3 => (E.sliceFrom (e, "a"); true)
          | SOME 4 => (E.sliceFrom (e, "o"); true)
          | SOME 5 => (E.sliceFrom (e, "u"); true)
          | SOME 6 => E.hop (e, 1)
          | _ => false));
        E.finish e
      end
  end

  (* ---- Yiddish (Snowball 2.2) ---- *)
  local
    fun isNiqqud cp = cp >= 0x591 andalso cp <= 0x5C7

    val ligTrie = E.compileAmong [
      ("", 10, NONE),
      ("\215\153\215\153\214\180", 9, NONE), (* yod + yod + hiriq -> yod yod *)
      ("\215\149\215\149", 1, NONE), (* vav-vav -> f0 *)
      ("\215\149\215\153", 2, NONE), (* vav-yod -> f1 *)
      ("\215\153\215\153", 3, NONE), (* yod-yod -> f2 *)
      ("\215\154", 4, NONE), (* kaf sofit *)
      ("\215\157", 5, NONE), (* mem sofit *)
      ("\215\159", 6, NONE), (* nun sofit *)
      ("\215\163", 7, NONE), (* pe sofit *)
      ("\215\165", 8, NONE)  (* tsadi sofit *)
    ]

    val prefTrie = E.compileAmong [
      ("\215\166\215\149\215\146\215\162", 1, NONE), (* tsuge -> tsu *)
      ("\215\146\215\162", 2, NONE) (* ge -> del *)
    ]

    val excTrie = E.compileAmongB [
      ("\215\146\215\144\215\160\215\146\215\162\215\160", 1, NONE), (* gangen -> gey *)
      ("\215\146\215\178\215\160", 1, NONE), (* geyn -> gey *)
      ("\215\169\215\152\215\178\215\160", 2, NONE) (* shteyn -> shtey *)
    ]

    val isYidVow = E.inSet [0x5D0, 0x5E2, 0x5D9, 0x5D5, 0x5F0, 0x5F1, 0x5F2]

    val sufTrie = E.compileAmongB [
      ("\215\149\215\170", 2, NONE), (* wt -> h *)
      ("\215\160", 1, NONE), ("\215\162\215\160", 7, NONE),
      ("\215\161", 1, NONE), ("\215\162\215\161", 1, NONE),
      ("\215\162\215\168", 3, NONE), ("\215\162", 4, NONE),
      ("\215\152", 1, NONE),
      ("\215\161\215\152\215\162", 5, NONE),
      ("\215\161\215\152", 1, NONE),
      ("\215\152\215\160", 1, NONE), (* tn *)
      ("\215\162\215\152\215\160", 6, NONE), (* etn *)
      ("\215\162\215\152", 6, NONE), (* et *)
      ("\215\148\215\178\215\152", 1, NONE), (* heyt *)
      ("\215\167\215\178\215\152", 1, NONE), (* keyt *)
      ("\215\149\215\160\215\146", 1, NONE), (* ung *)
      ("\215\156", 1, NONE), ("\215\156\215\162", 1, NONE),
      ("\215\156\215\162\215\155", 1, NONE), (* lekh *)
      ("\215\153\215\146", 1, NONE), ("\215\153\215\167", 1, NONE),
      ("\215\153\215\169", 1, NONE), ("\215\153\215\169\215\162", 1, NONE),
      ("\215\147\215\153\215\167", 1, NONE), (* dik *)
      ("\215\153\215\161\215\152", 1, NONE), (* ist *)
      ("\215\162\215\160\215\161", 1, NONE), (* ens *)
      ("\215\162\215\168\215\161", 1, NONE), (* ers *)
      ("\215\153\215\158", 1, NONE) (* im *)
    ]
  in
    fun yiddish (s : string) : string =
      let
        val e = E.newEnv (s, 0, 0, 0)
        fun stripNiqqud i =
          if i >= E.getL e then ()
          else if isNiqqud (E.charAt (e, i)) then
            (E.setBra (e, i); E.setKet (e, i + 1); E.sliceDel e; stripNiqqud i)
          else stripNiqqud (i + 1)
      in
        E.setC (e, 0);
        ignore (E.repeatCmd (e, fn e =>
          case E.amongSlice (e, ligTrie) of
            SOME 1 => (E.sliceFrom (e, "\215\176"); true)
          | SOME 2 => (E.sliceFrom (e, "\215\177"); true)
          | SOME 3 => (E.sliceFrom (e, "\215\178"); true)
          | SOME 4 => (E.sliceFrom (e, "\215\155"); true)
          | SOME 5 => (E.sliceFrom (e, "\215\158"); true)
          | SOME 6 => (E.sliceFrom (e, "\215\160"); true)
          | SOME 7 => (E.sliceFrom (e, "\215\164"); true)
          | SOME 8 => (E.sliceFrom (e, "\215\166"); true)
          | SOME 9 => (E.sliceFrom (e, "\215\153\215\153"); true)
          | SOME 10 => E.hop (e, 1)
          | _ => false));
        stripNiqqud 0;
        if E.getL e > 3 then
          (E.setC (e, 0);
           ignore (E.doCmd (e, fn e =>
             case E.amongSlice (e, prefTrie) of
               SOME 1 => (E.sliceFrom (e, "\215\166\215\149"); true)
             | SOME 2 => if E.getL e - E.getC e >= 3 then (E.sliceDel e; true) else false
             | _ => false)))
        else ();
        E.toEnd e;
        let
          val didExc =
            case E.amongSliceB (e, excTrie) of
              SOME 1 => (E.sliceFrom (e, "\215\146\215\178"); true)
            | SOME 2 => (E.sliceFrom (e, "\215\169\215\152\215\178"); true)
            | _ => false
        in
          if not didExc andalso E.getL e > 3 then
            (E.toEnd e;
             ignore (E.doCmdB (e, fn e =>
               case E.amongSliceB (e, sufTrie) of
                 SOME 1 => if E.getC e >= 2 then (E.sliceDel e; true) else false
               | SOME 2 => if E.getC e >= 2 then (E.sliceFrom (e, "\215\148"); true) else false
               | SOME 3 =>
                   if E.getC e >= 3 andalso not (E.testCmdB (e, fn e => E.eqSB (e, "\215\162\215\160"))) then
                     (E.sliceDel e; true)
                   else false
               | SOME 4 =>
                   if E.getC e >= 2 andalso not (E.testCmdB (e, fn e => E.eqSB (e, "\215\145\215\162\215\161\215\152"))) then
                     (E.sliceDel e; true)
                   else false
               | SOME 5 => if E.getC e >= 3 then (E.sliceDel e; true) else false
               | SOME 6 => if E.getC e >= 3 then (E.sliceDel e; true) else false
               | SOME 7 => if E.getC e >= 2 andalso E.outGroupingB (e, isYidVow) then (E.sliceDel e; true) else false
               | _ => false)))
          else ()
        end;
        E.finish e
      end
  end
end
