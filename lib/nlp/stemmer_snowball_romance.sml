(* Snowball 2.2 Romance stemmers: Catalan, French, Italian, Portuguese,
   Romanian, and Spanish (docs/plans/lib/nlp.md, M7).
   Internal helper for `Stemmer`. *)
structure StemmerSnowballRomance =
struct
  structure E = StemmerSnowballEnv

  fun markStandardRegions (e : E.env, v : int -> bool) : unit =
    let
      val l = E.getL e
    in
      E.setInt (e, 0, l);
      E.setInt (e, 1, l);
      E.setInt (e, 2, l);
      ignore (E.doCmd (e, fn e =>
        (E.setC (e, 0);
         if not (E.outGrouping (e, v)) then
           if E.inGrouping (e, v) then
             if not (E.outGrouping (e, v)) then
               if E.goTo (e, v) andalso E.inGrouping (e, v) then (E.setInt (e, 2, E.getC e); true)
               else false
             else (E.goTo (e, fn _ => true); E.setInt (e, 2, E.getC e); true)
           else false
         else false)));
      E.setC (e, 0);
      ignore (E.doCmd (e, fn e =>
        if E.goPast (e, v) andalso E.goPastNon (e, v) then
          (E.setInt (e, 0, E.getC e);
           if E.goPast (e, v) andalso E.goPastNon (e, v) then
             (E.setInt (e, 1, E.getC e); true)
           else false)
        else false))
    end

  fun markRomanceRV (e : E.env, v : int -> bool) : unit =
    let
      val l = E.getL e
    in
      E.setInt (e, 2, l);
      E.setC (e, 0);
      ignore (E.doCmd (e, fn e =>
        if E.hop (e, 1) then
          (E.setC (e, 0);
           if E.outGrouping (e, v) then
             (* consonant at pos 0 *)
             if E.inGrouping (e, v) then
               (* C V ... -> skip past next non-v *)
               if E.goPastNon (e, v) then (E.setInt (e, 2, E.getC e); true) else false
             else if E.outGrouping (e, v) then
               (* C C ... -> skip to next v and past it *)
               if E.goPast (e, v) then (E.setInt (e, 2, E.getC e); true) else false
             else false
           else
             (* vowel at pos 0 *)
             if E.inGrouping (e, v) then
               (* V V ... -> skip past next non-v *)
               if E.goPastNon (e, v) then (E.setInt (e, 2, E.getC e); true) else false
             else if E.outGrouping (e, v) then
               (* V C ... -> after 3rd char *)
               (ignore (E.hop (e, 1)); E.setInt (e, 2, E.getC e); true)
             else false)
        else false))
    end

  fun markR1R2 (e : E.env, v : int -> bool) : unit =
    let
      val l = E.getL e
    in
      E.setInt (e, 0, l);
      E.setInt (e, 1, l);
      E.setC (e, 0);
      ignore (E.doCmd (e, fn e =>
        if E.goPast (e, v) andalso E.goPastNon (e, v) then
          (E.setInt (e, 0, E.getC e);
           if E.goPast (e, v) andalso E.goPastNon (e, v) then
             (E.setInt (e, 1, E.getC e); true)
           else false)
        else false))
    end

  (* ---- Catalan (Snowball 2.2) ---- *)
  local
    (* a e i o u + a-grave a-acute e-grave e-acute i-acute i-diaer o-grave o-acute u-acute u-diaer *)
    val v = E.inSet [
      97, 101, 105, 111, 117,
      0xE0, 0xE1, 0xE8, 0xE9, 0xED, 0xEF, 0xF2, 0xF3, 0xFA, 0xFC
    ]

    val cleanTrie = E.compileAmong [
      ("", 7, NONE),
      ("\195\160", 1, NONE), ("\195\161", 1, NONE),
      ("\195\168", 2, NONE), ("\195\169", 2, NONE),
      ("\195\173", 3, NONE), ("\195\175", 3, NONE),
      ("\195\178", 4, NONE), ("\195\179", 4, NONE),
      ("\195\186", 5, NONE), ("\195\188", 5, NONE),
      ("\194\183", 6, NONE)
    ]

    val attachedTrie = E.compileAmongB [
      ("ell", 1, NONE), ("ells", 1, NONE), ("els", 1, NONE),
      ("ens", 1, NONE),
      ("ho", 1, NONE), ("la", 1, NONE), ("les", 1, NONE),
      ("li", 1, NONE), ("lo", 1, NONE), ("los", 1, NONE),
      ("me", 1, NONE), ("ne", 1, NONE), ("nos", 1, NONE),
      ("se", 1, NONE), ("us", 1, NONE), ("vos", 1, NONE),
      ("-la", 1, NONE), ("-les", 1, NONE), ("-li", 1, NONE),
      ("-lo", 1, NONE), ("-los", 1, NONE), ("-m", 1, NONE), ("-me", 1, NONE),
      ("-ne", 1, NONE), ("-nos", 1, NONE), ("-se", 1, NONE), ("-te", 1, NONE),
      ("-vos", 1, NONE),
      ("'ho", 1, NONE), ("'l", 1, NONE), ("'ls", 1, NONE), ("'m", 1, NONE),
      ("'n", 1, NONE), ("'ns", 1, NONE), ("'s", 1, NONE), ("'t", 1, NONE),
      ("l'hi", 1, NONE), ("li'l", 1, NONE), ("li'n", 1, NONE),
      ("m'hi", 1, NONE), ("m'ho", 1, NONE), ("n'hi", 1, NONE),
      ("s'hi", 1, NONE), ("s'ho", 1, NONE), ("t'hi", 1, NONE), ("t'ho", 1, NONE)
    ]

    val stdTrie = E.compileAmongB [
      (* 1: R1 delete *)
      ("abilitat", 1, NONE), ("abilitats", 1, NONE), ("ablement", 1, NONE),
      ("aci\195\179", 1, NONE), ("acions", 1, NONE), ("ada", 1, NONE), ("ades", 1, NONE),
      ("ador", 1, NONE), ("adora", 1, NONE), ("adores", 1, NONE), ("adors", 1, NONE),
      ("aire", 1, NONE), ("aires", 1, NONE), ("al", 1, NONE), ("als", 1, NONE),
      ("ament", 1, NONE), ("aments", 1, NONE), ("anci\195\179", 1, NONE), ("ancions", 1, NONE),
      ("\195\168ncia", 1, NONE), ("\195\168ncies", 1, NONE),
      ("ant", 1, NONE), ("ants", 1, NONE), ("ar", 1, NONE), ("ars", 1, NONE),
      ("at", 1, NONE), ("atge", 1, NONE), ("atges", 1, NONE), ("ats", 1, NONE),
      ("ava", 1, NONE), ("avam", 1, NONE), ("aven", 1, NONE), ("aves", 1, NONE),
      ("avem", 1, NONE), ("aveu", 1, NONE),
      ("\195\160vem", 1, NONE), ("\195\160veu", 1, NONE),
      ("ble", 1, NONE), ("bles", 1, NONE),
      ("d\195\173s", 1, NONE), ("dissa", 1, NONE), ("disses", 1, NONE), ("dissos", 1, NONE),
      ("dor", 1, NONE), ("dora", 1, NONE), ("dores", 1, NONE), ("dors", 1, NONE),
      ("dur", 1, NONE), ("dura", 1, NONE), ("dures", 1, NONE), ("durs", 1, NONE),
      ("ejar", 1, NONE), ("ejant", 1, NONE), ("ejat", 1, NONE), ("eja", 1, NONE),
      ("ejaven", 1, NONE), ("ejo", 1, NONE), ("en", 1, NONE), ("enc", 1, NONE),
      ("enca", 1, NONE), ("encs", 1, NONE), ("enques", 1, NONE), ("ent", 1, NONE),
      ("ents", 1, NONE), ("er", 1, NONE), ("era", 1, NONE), ("eres", 1, NONE),
      ("ers", 1, NONE), ("eria", 1, NONE), ("eries", 1, NONE),
      ("es", 1, NONE), ("esa", 1, NONE), ("eses", 1, NONE),
      ("e\195\175a", 1, NONE), ("e\195\175es", 1, NONE),
      ("i", 1, NONE), ("ia", 1, NONE), ("i\195\160", 1, NONE), ("ian", 1, NONE),
      ("iable", 1, NONE), ("iables", 1, NONE), ("ial", 1, NONE), ("ials", 1, NONE),
      ("iant", 1, NONE), ("iar", 1, NONE), ("iars", 1, NONE), ("iat", 1, NONE),
      ("iats", 1, NONE), ("iava", 1, NONE), ("iaven", 1, NONE), ("iaves", 1, NONE),
      ("ibilitat", 1, NONE), ("ibilitats", 1, NONE), ("ible", 1, NONE), ("ibles", 1, NONE),
      ("ica", 1, NONE), ("icament", 1, NONE), ("ics", 6, NONE), ("ida", 1, NONE),
      ("ides", 1, NONE), ("idor", 1, NONE), ("idora", 1, NONE), ("idores", 1, NONE),
      ("idors", 1, NONE), ("ient", 1, NONE), ("ients", 1, NONE),
      ("ier", 1, NONE), ("iera", 1, NONE), ("ieres", 1, NONE), ("iers", 1, NONE),
      ("ies", 1, NONE), ("ificar", 1, NONE), ("ificaci\195\179", 1, NONE),
      ("ificacions", 1, NONE), ("ificam", 1, NONE), ("ificant", 1, NONE), ("ificat", 1, NONE),
      ("ificava", 1, NONE), ("ificaven", 1, NONE), ("ificaves", 1, NONE),
      ("ificador", 1, NONE), ("ificadora", 1, NONE), ("ificadores", 1, NONE), ("ificadors", 1, NONE),
      ("iment", 1, NONE), ("iments", 1, NONE), ("int", 1, NONE), ("ior", 1, NONE),
      ("iors", 1, NONE), ("iques", 1, NONE), ("ir", 1, NONE), ("ira", 1, NONE),
      ("ir\195\160", 1, NONE), ("iran", 1, NONE), ("iras", 1, NONE), ("ir\195\160s", 1, NONE),
      ("ire", 1, NONE), ("irem", 1, NONE), ("iren", 1, NONE), ("ires", 1, NONE),
      ("ireu", 1, NONE), ("iria", 1, NONE), ("irien", 1, NONE), ("iries", 1, NONE),
      ("ir\195\173a", 1, NONE), ("ir\195\173em", 1, NONE), ("ir\195\173eu", 1, NONE),
      ("is", 1, NONE), ("isme", 1, NONE), ("ismes", 1, NONE), ("issa", 1, NONE),
      ("isses", 1, NONE), ("issim", 1, NONE), ("iss\195\173ssim", 1, NONE),
      ("issos", 1, NONE), ("ista", 1, NONE), ("istes", 1, NONE),
      ("it", 1, NONE), ("itat", 1, NONE), ("itats", 1, NONE), ("its", 1, NONE),
      ("itzaci\195\179", 1, NONE), ("itzacions", 1, NONE), ("itzar", 1, NONE),
      ("itzant", 1, NONE), ("itzat", 1, NONE), ("itzava", 1, NONE), ("itzaven", 1, NONE),
      ("itzaves", 1, NONE), ("iu", 1, NONE), ("ius", 1, NONE),
      ("iva", 1, NONE), ("ivament", 1, NONE), ("ives", 1, NONE), ("ivitat", 1, NONE),
      ("ivitats", 1, NONE), ("ivus", 1, NONE),
      ("ment", 1, NONE), ("ments", 1, NONE),
      ("nci\195\179", 1, NONE), ("ncions", 1, NONE),
      ("nt", 1, NONE), ("nts", 1, NONE),
      ("or", 1, NONE), ("ora", 1, NONE), ("ores", 1, NONE), ("ors", 1, NONE),
      ("os", 1, NONE), ("osa", 1, NONE), ("osament", 1, NONE), ("oses", 1, NONE), ("osos", 1, NONE),
      ("ssions", 1, NONE), ("ssi\195\179", 1, NONE),
      ("t", 1, NONE), ("ts", 1, NONE),
      ("uda", 1, NONE), ("udes", 1, NONE), ("ura", 1, NONE), ("ures", 1, NONE),
      ("ut", 1, NONE), ("uts", 1, NONE),
      ("a", 1, NONE), ("o", 1, NONE), ("u", 1, NONE),
      (* 2: R2 -> 'log' *)
      ("logia", 2, NONE), ("logies", 2, NONE),
      (* 3: R2 -> 'ic' *)
      ("ic", 3, NONE),
      (* 4: R1 -> 'qu' *)
      ("qu", 4, NONE)
    ]

    val verbTrie = E.compileAmongB [
      ("a", 1, NONE), ("e", 1, NONE), ("i", 1, NONE), ("o", 1, NONE), ("u", 1, NONE),
      ("ar", 1, NONE), ("er", 1, NONE), ("ir", 1, NONE),
      ("ant", 1, NONE), ("ent", 1, NONE), ("int", 1, NONE),
      ("at", 1, NONE), ("et", 1, NONE), ("it", 1, NONE), ("ut", 1, NONE),
      ("ava", 1, NONE), ("aven", 1, NONE), ("aves", 1, NONE),
      ("ia", 1, NONE), ("ien", 1, NONE), ("ies", 1, NONE),
      ("re", 1, NONE), ("res", 1, NONE),
      ("s", 1, NONE)
    ]

    val resTrie = E.compileAmongB [
      ("a", 1, NONE), ("e", 1, NONE), ("i", 1, NONE), ("o", 1, NONE),
      ("is", 1, NONE), ("os", 1, NONE), ("es", 1, NONE), ("as", 1, NONE), ("us", 1, NONE),
      ("re", 1, NONE),
      ("ir", 2, NONE), ("ar", 2, NONE), ("er", 2, NONE)
    ]

    fun r1 e = E.getInt (e, 0) <= E.getC e
    fun r2 e = E.getInt (e, 1) <= E.getC e
  in
    fun catalan (s : string) : string =
      let
        val e = E.newEnv (s, 2, 0, 0)
        val _ = markR1R2 (e, v)
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          case E.amongSliceB (e, attachedTrie) of
            SOME 1 => if r1 e then (E.sliceDel e; true) else false
          | _ => false))
        val _ = E.toEnd e
        val didStd =
          case E.amongSliceB (e, stdTrie) of
            SOME 1 => if r1 e then (E.sliceDel e; true) else false
          | SOME 2 => if r2 e then (E.sliceFrom (e, "log"); true) else false
          | SOME 3 => if r2 e then (E.sliceFrom (e, "ic"); true) else false
          | SOME 4 => if r1 e then (E.sliceFrom (e, "qu"); true) else false
          | SOME 5 => if r1 e then (E.sliceFrom (e, "c"); true) else false
          | SOME 6 => if r1 e then (E.sliceFrom (e, "ic"); true) else false
          | _ => false
        val _ =
          if not didStd then
            (E.toEnd e;
             ignore (E.doCmdB (e, fn e =>
               case E.amongSliceB (e, verbTrie) of
                 SOME 1 => if r1 e then (E.sliceDel e; true) else false
               | _ => false)))
          else ()
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          case E.amongSliceB (e, resTrie) of
            SOME 1 => if r1 e then (E.sliceDel e; true) else false
          | SOME 2 => if r1 e then (E.sliceDel e; true) else false
          | _ => false))
      in
        E.setC (e, 0);
        ignore (E.repeatCmd (e, fn e =>
          case E.amongSlice (e, cleanTrie) of
            SOME 1 => (E.sliceFrom (e, "a"); true)
          | SOME 2 => (E.sliceFrom (e, "e"); true)
          | SOME 3 => (E.sliceFrom (e, "i"); true)
          | SOME 4 => (E.sliceFrom (e, "o"); true)
          | SOME 5 => (E.sliceFrom (e, "u"); true)
          | SOME 6 => (E.sliceFrom (e, "."); true)
          | SOME 7 => E.hop (e, 1)
          | _ => false));
        E.finish e
      end
  end

  (* ---- Spanish (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117, 0xE1, 0xE9, 0xED, 0xF3, 0xFA, 0xFC]

    val postTrie = E.compileAmong [
      ("", 6, NONE),
      ("\195\161", 1, NONE), ("\195\169", 2, NONE), ("\195\173", 3, NONE),
      ("\195\179", 4, NONE), ("\195\186", 5, NONE)
    ]

    val pronTrie = E.compileAmongB [
      ("me", 1, NONE), ("se", 1, NONE), ("sela", 1, NONE), ("selo", 1, NONE),
      ("selas", 1, NONE), ("selos", 1, NONE), ("la", 1, NONE), ("le", 1, NONE),
      ("lo", 1, NONE), ("las", 1, NONE), ("les", 1, NONE), ("los", 1, NONE),
      ("nos", 1, NONE)
    ]

    val pronPrevTrie = E.compileAmongB [
      ("i\195\169ndo", 1, NONE), ("\195\161ndo", 2, NONE), ("\195\161r", 3, NONE),
      ("\195\169r", 4, NONE), ("\195\173r", 5, NONE),
      ("iendo", 6, NONE), ("ando", 6, NONE), ("ar", 6, NONE), ("er", 6, NONE), ("ir", 6, NONE),
      ("yendo", 7, NONE)
    ]

    val stdTrie = E.compileAmongB [
      ("anza", 1, NONE), ("anzas", 1, NONE), ("ico", 1, NONE), ("ica", 1, NONE),
      ("icos", 1, NONE), ("icas", 1, NONE), ("ismo", 1, NONE), ("ismos", 1, NONE),
      ("able", 1, NONE), ("ables", 1, NONE), ("ible", 1, NONE), ("ibles", 1, NONE),
      ("ista", 1, NONE), ("istas", 1, NONE), ("oso", 1, NONE), ("osa", 1, NONE),
      ("osos", 1, NONE), ("osas", 1, NONE), ("amiento", 1, NONE), ("amientos", 1, NONE),
      ("imiento", 1, NONE), ("imientos", 1, NONE),
      ("adora", 2, NONE), ("ador", 2, NONE), ("aci\195\179n", 2, NONE),
      ("adoras", 2, NONE), ("adores", 2, NONE), ("aciones", 2, NONE),
      ("ante", 2, NONE), ("antes", 2, NONE), ("ancia", 2, NONE), ("ancias", 2, NONE),
      ("log\195\173a", 3, NONE), ("log\195\173as", 3, NONE),
      ("uci\195\179n", 4, NONE), ("uciones", 4, NONE),
      ("encia", 5, NONE), ("encias", 5, NONE),
      ("amente", 6, NONE),
      ("mente", 7, NONE),
      ("idad", 8, NONE), ("idades", 8, NONE),
      ("iva", 9, NONE), ("ivo", 9, NONE), ("ivas", 9, NONE), ("ivos", 9, NONE)
    ]

    val yVerbTrie = E.compileAmongB [
      ("ya", 1, NONE), ("ye", 1, NONE), ("yan", 1, NONE), ("yen", 1, NONE),
      ("yeron", 1, NONE), ("yendo", 1, NONE), ("yo", 1, NONE), ("y\195\179", 1, NONE),
      ("yas", 1, NONE), ("yes", 1, NONE), ("yais", 1, NONE), ("yamos", 1, NONE)
    ]

    val verbTrie = E.compileAmongB [
      ("ar\195\173an", 2, NONE), ("ar\195\173as", 2, NONE), ("ar\195\161n", 2, NONE), ("ar\195\161s", 2, NONE),
      ("ar\195\173ais", 2, NONE), ("ar\195\173a", 2, NONE), ("ar\195\169is", 2, NONE), ("ar\195\173amos", 2, NONE),
      ("aremos", 2, NONE), ("ar\195\161", 2, NONE), ("ar\195\169", 2, NONE),
      ("er\195\173an", 2, NONE), ("er\195\173as", 2, NONE), ("er\195\161n", 2, NONE), ("er\195\161s", 2, NONE),
      ("er\195\173ais", 2, NONE), ("er\195\173a", 2, NONE), ("er\195\169is", 2, NONE), ("er\195\173amos", 2, NONE),
      ("eremos", 2, NONE), ("er\195\161", 2, NONE), ("er\195\169", 2, NONE),
      ("ir\195\173an", 2, NONE), ("ir\195\173as", 2, NONE), ("ir\195\161n", 2, NONE), ("ir\195\161s", 2, NONE),
      ("ir\195\173ais", 2, NONE), ("ir\195\173a", 2, NONE), ("ir\195\169is", 2, NONE), ("ir\195\173amos", 2, NONE),
      ("iremos", 2, NONE), ("ir\195\161", 2, NONE), ("ir\195\169", 2, NONE),
      ("aba", 2, NONE), ("ada", 2, NONE), ("ida", 2, NONE), ("ara", 2, NONE), ("iera", 2, NONE),
      ("\195\173a", 2, NONE), ("aba", 2, NONE), ("ase", 2, NONE), ("iese", 2, NONE), ("aste", 2, NONE),
      ("iste", 2, NONE), ("aban", 2, NONE), ("aran", 2, NONE), ("ieran", 2, NONE), ("\195\173an", 2, NONE),
      ("asen", 2, NONE), ("iesen", 2, NONE), ("aron", 2, NONE), ("ieron", 2, NONE), ("abas", 2, NONE),
      ("adas", 2, NONE), ("idas", 2, NONE), ("aras", 2, NONE), ("ieras", 2, NONE), ("\195\173as", 2, NONE),
      ("ases", 2, NONE), ("ieses", 2, NONE), ("\195\161is", 2, NONE), ("abais", 2, NONE), ("\195\173ais", 2, NONE),
      ("arais", 2, NONE), ("ierais", 2, NONE), ("aseis", 2, NONE), ("ieseis", 2, NONE), ("asteis", 2, NONE),
      ("isteis", 2, NONE), ("ados", 2, NONE), ("idos", 2, NONE), ("amos", 2, NONE), ("\195\161bamos", 2, NONE),
      ("\195\173amos", 2, NONE), ("imos", 2, NONE), ("\195\161ramos", 2, NONE), ("i\195\169ramos", 2, NONE),
      ("\195\161semos", 2, NONE), ("i\195\169semos", 2, NONE),
      ("an", 2, NONE), ("en", 2, NONE), ("as", 2, NONE), ("es", 2, NONE), ("is", 2, NONE),
      ("ado", 2, NONE), ("ido", 2, NONE), ("ando", 2, NONE), ("iendo", 2, NONE),
      ("ar", 2, NONE), ("er", 2, NONE), ("ir", 2, NONE), ("ad", 2, NONE), ("ed", 2, NONE), ("id", 2, NONE),
      ("ase", 2, NONE), ("iese", 2, NONE), ("aste", 2, NONE), ("iste", 2, NONE),
      ("\195\161", 2, NONE), ("\195\169", 2, NONE), ("\195\173", 2, NONE), ("\195\179", 2, NONE),
      ("i\195\179", 2, NONE), ("a", 2, NONE), ("e", 2, NONE), ("o", 2, NONE), ("\195\161s", 2, NONE), ("\195\169s", 2, NONE),
      ("en", 1, NONE), ("es", 1, NONE), ("\195\169is", 1, NONE), ("emos", 1, NONE)
    ]

    val verbTrieClean = E.compileAmongB [
      ("ar\195\173an", 2, NONE), ("ar\195\173as", 2, NONE), ("ar\195\161n", 2, NONE), ("ar\195\161s", 2, NONE),
      ("ar\195\173ais", 2, NONE), ("ar\195\173a", 2, NONE), ("ar\195\169is", 2, NONE), ("ar\195\173amos", 2, NONE),
      ("aremos", 2, NONE), ("ar\195\161", 2, NONE), ("ar\195\169", 2, NONE),
      ("er\195\173an", 2, NONE), ("er\195\173as", 2, NONE), ("er\195\161n", 2, NONE), ("er\195\161s", 2, NONE),
      ("er\195\173ais", 2, NONE), ("er\195\173a", 2, NONE), ("er\195\169is", 2, NONE), ("er\195\173amos", 2, NONE),
      ("eremos", 2, NONE), ("er\195\161", 2, NONE), ("er\195\169", 2, NONE),
      ("ir\195\173an", 2, NONE), ("ir\195\173as", 2, NONE), ("ir\195\161n", 2, NONE), ("ir\195\161s", 2, NONE),
      ("ir\195\173ais", 2, NONE), ("ir\195\173a", 2, NONE), ("ir\195\169is", 2, NONE), ("ir\195\173amos", 2, NONE),
      ("iremos", 2, NONE), ("ir\195\161", 2, NONE), ("ir\195\169", 2, NONE),
      ("aba", 2, NONE), ("ada", 2, NONE), ("ida", 2, NONE), ("ara", 2, NONE), ("iera", 2, NONE),
      ("\195\173a", 2, NONE), ("ase", 2, NONE), ("iese", 2, NONE), ("aste", 2, NONE),
      ("iste", 2, NONE), ("aban", 2, NONE), ("aran", 2, NONE), ("ieran", 2, NONE), ("\195\173an", 2, NONE),
      ("asen", 2, NONE), ("iesen", 2, NONE), ("aron", 2, NONE), ("ieron", 2, NONE), ("abas", 2, NONE),
      ("adas", 2, NONE), ("idas", 2, NONE), ("aras", 2, NONE), ("ieras", 2, NONE), ("\195\173as", 2, NONE),
      ("ases", 2, NONE), ("ieses", 2, NONE), ("\195\161is", 2, NONE), ("abais", 2, NONE), ("\195\173ais", 2, NONE),
      ("arais", 2, NONE), ("ierais", 2, NONE), ("aseis", 2, NONE), ("ieseis", 2, NONE), ("asteis", 2, NONE),
      ("isteis", 2, NONE), ("ados", 2, NONE), ("idos", 2, NONE), ("amos", 2, NONE), ("\195\161bamos", 2, NONE),
      ("\195\173amos", 2, NONE), ("imos", 2, NONE), ("\195\161ramos", 2, NONE), ("i\195\169ramos", 2, NONE),
      ("\195\161semos", 2, NONE), ("i\195\169semos", 2, NONE),
      ("an", 2, NONE), ("as", 2, NONE), ("is", 2, NONE),
      ("ado", 2, NONE), ("ido", 2, NONE), ("ando", 2, NONE), ("iendo", 2, NONE),
      ("ar", 2, NONE), ("er", 2, NONE), ("ir", 2, NONE), ("ad", 2, NONE), ("ed", 2, NONE), ("id", 2, NONE),
      ("\195\161", 2, NONE), ("\195\169", 2, NONE), ("\195\173", 2, NONE), ("\195\179", 2, NONE),
      ("i\195\179", 2, NONE), ("a", 2, NONE), ("e", 2, NONE), ("o", 2, NONE), ("\195\161s", 2, NONE), ("\195\169s", 2, NONE),
      ("en", 1, NONE), ("es", 1, NONE), ("\195\169is", 1, NONE), ("emos", 1, NONE)
    ]

    val resTrie = E.compileAmongB [
      ("os", 1, NONE), ("a", 1, NONE), ("o", 1, NONE), ("\195\161", 1, NONE), ("\195\173", 1, NONE), ("\195\179", 1, NONE),
      ("e", 2, NONE), ("\195\169", 2, NONE)
    ]

    fun r1 e = E.getInt (e, 0) <= E.getC e
    fun r2 e = E.getInt (e, 1) <= E.getC e
    fun rv e = E.getInt (e, 2) <= E.getC e
  in
    fun spanish (s : string) : string =
      let
        val e = E.newEnv (s, 3, 0, 0)
        val _ = verbTrie
        val _ = markR1R2 (e, v)
        val _ = markRomanceRV (e, v)
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          case E.findAmongB (e, pronTrie) of
            NONE => false
          | SOME _ =>
              let
                val oldLb = E.getLb e
                val _ = E.setLb (e, E.getInt (e, 2))
                val cDel = E.getC e
                val res =
                  if E.getC e < E.getLb e then false
                  else
                    case E.amongSliceB (e, pronPrevTrie) of
                      SOME 1 => (E.sliceFrom (e, "iendo"); true)
                    | SOME 2 => (E.sliceFrom (e, "ando"); true)
                    | SOME 3 => (E.sliceFrom (e, "ar"); true)
                    | SOME 4 => (E.sliceFrom (e, "er"); true)
                    | SOME 5 => (E.sliceFrom (e, "ir"); true)
                    | SOME 6 => true
                    | SOME 7 => E.eqSB (e, "u")
                    | _ => false
              in
                E.setLb (e, oldLb);
                if res then
                  (E.setBra (e, cDel); E.setKet (e, E.getL e); E.sliceDel e; true)
                else false
              end))
        (* Wait: attached_pronoun in Spanish replaces accent on preceding verb AND deletes pronoun! *)
        val _ = E.toEnd e
        val didStd =
          case E.amongSliceB (e, stdTrie) of
            SOME 1 => if r2 e then (E.sliceDel e; true) else false
          | SOME 2 =>
              if r2 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "ic") then (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | SOME 3 => if r2 e then (E.sliceFrom (e, "log"); true) else false
          | SOME 4 => if r2 e then (E.sliceFrom (e, "u"); true) else false
          | SOME 5 => if r2 e then (E.sliceFrom (e, "ente"); true) else false
          | SOME 6 =>
              if r1 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "iv") then
                      (E.setBra (e, E.getC e);
                       if r2 e then
                         (E.sliceDel e;
                          E.setKet (e, E.getC e);
                          if E.eqSB (e, "at") then
                            (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                          else true)
                       else false)
                    else if (E.setC (e, E.getKet e); E.eqSB (e, "os") orelse E.eqSB (e, "ic") orelse E.eqSB (e, "ad")) then
                      (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | SOME 7 =>
              if r2 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "ante") orelse E.eqSB (e, "able") orelse E.eqSB (e, "ible") then
                      (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | SOME 8 =>
              if r2 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "abil") orelse E.eqSB (e, "ic") orelse E.eqSB (e, "iv") then
                      (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | SOME 9 =>
              if r2 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "at") then
                      (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | _ => false
        val _ =
          if not didStd then
            let
              val _ = E.toEnd e
              val didY =
                let
                  val oldLb = E.getLb e
                  val _ = E.setLb (e, E.getInt (e, 2))
                  val r =
                    if E.getC e < E.getLb e then false
                    else
                      case E.amongSliceB (e, yVerbTrie) of
                        SOME 1 => if E.eqSB (e, "u") then (E.sliceDel e; true) else false
                      | _ => false
                in
                  E.setLb (e, oldLb);
                  r
                end
            in
              if not didY then
                (E.toEnd e;
                 let
                   val oldLb = E.getLb e
                   val _ = E.setLb (e, E.getInt (e, 2))
                 in
                   if E.getC e >= E.getLb e then
                     (case E.amongSliceB (e, verbTrieClean) of
                        SOME 1 =>
                          (E.sliceDel e;
                           ignore (E.tryCmdB (e, fn e =>
                             (E.setKet (e, E.getC e);
                              if E.eqSB (e, "u") andalso E.testCmdB (e, fn e => E.eqSB (e, "g")) then
                                (E.setBra (e, E.getC e); E.sliceDel e; true)
                              else false))))
                      | SOME 2 => E.sliceDel e
                      | _ => ())
                   else ();
                   E.setLb (e, oldLb)
                 end)
              else ()
            end
          else ()
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          let
            val oldLb = E.getLb e
            val _ = E.setLb (e, E.getInt (e, 2))
            val r =
              if E.getC e < E.getLb e then false
              else
                case E.amongSliceB (e, resTrie) of
                  SOME 1 => (E.sliceDel e; true)
                | SOME 2 =>
                    (E.sliceDel e;
                     ignore (E.tryCmdB (e, fn e =>
                       (E.setKet (e, E.getC e);
                        if E.eqSB (e, "u") andalso E.testCmdB (e, fn e => E.eqSB (e, "g")) then
                          (E.setBra (e, E.getC e); E.sliceDel e; true)
                        else false)));
                     true)
                | _ => false
          in
            E.setLb (e, oldLb);
            r
          end))
      in
        E.setC (e, 0);
        ignore (E.repeatCmd (e, fn e =>
          case E.amongSlice (e, postTrie) of
            SOME 1 => (E.sliceFrom (e, "a"); true)
          | SOME 2 => (E.sliceFrom (e, "e"); true)
          | SOME 3 => (E.sliceFrom (e, "i"); true)
          | SOME 4 => (E.sliceFrom (e, "o"); true)
          | SOME 5 => (E.sliceFrom (e, "u"); true)
          | SOME 6 => E.hop (e, 1)
          | _ => false));
        E.finish e
      end
  end

  (* ---- Portuguese (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117, 0xE1, 0xE9, 0xED, 0xF3, 0xFA, 0xE2, 0xEA, 0xF4]

    val preTrie = E.compileAmong [
      ("", 3, NONE),
      ("\195\163", 1, NONE),
      ("\195\181", 2, NONE)
    ]

    val postTrie = E.compileAmong [
      ("", 3, NONE),
      ("a~", 1, NONE),
      ("o~", 2, NONE)
    ]

    val stdTrie = E.compileAmongB [
      ("eza", 1, NONE), ("ezas", 1, NONE), ("ico", 1, NONE), ("ica", 1, NONE),
      ("icos", 1, NONE), ("icas", 1, NONE), ("ismo", 1, NONE), ("ismos", 1, NONE),
      ("avel", 1, NONE), ("ivel", 1, NONE), ("\195\161vel", 1, NONE), ("\195\173vel", 1, NONE),
      ("ista", 1, NONE), ("istas", 1, NONE), ("oso", 1, NONE), ("osa", 1, NONE),
      ("osos", 1, NONE), ("osas", 1, NONE), ("amento", 1, NONE), ("amentos", 1, NONE),
      ("imento", 1, NONE), ("imentos", 1, NONE),
      ("adora", 2, NONE), ("ador", 2, NONE), ("a\195\167a~o", 2, NONE),
      ("adoras", 2, NONE), ("adores", 2, NONE), ("a\195\167o~es", 2, NONE),
      ("ante", 2, NONE), ("antes", 2, NONE), ("\195\162ncia", 2, NONE),
      ("log\195\173a", 3, NONE), ("log\195\173as", 3, NONE),
      ("logia", 3, NONE), ("logias", 3, NONE),
      ("u\195\167a~o", 4, NONE), ("u\195\167o~es", 4, NONE),
      ("\195\170ncia", 5, NONE), ("\195\170ncias", 5, NONE),
      ("amente", 6, NONE),
      ("mente", 7, NONE),
      ("idade", 8, NONE), ("idades", 8, NONE),
      ("iva", 9, NONE), ("ivo", 9, NONE), ("ivas", 9, NONE), ("ivos", 9, NONE),
      ("ira", 10, NONE), ("iras", 10, NONE)
    ]

    val verbTrie = E.compileAmongB [
      ("ada", 1, NONE), ("ida", 1, NONE), ("ia", 1, NONE), ("aria", 1, NONE), ("eria", 1, NONE), ("iria", 1, NONE),
      ("ara", 1, NONE), ("era", 1, NONE), ("ira", 1, NONE), ("ava", 1, NONE), ("asse", 1, NONE), ("esse", 1, NONE),
      ("isse", 1, NONE), ("aste", 1, NONE), ("este", 1, NONE), ("iste", 1, NONE), ("ei", 1, NONE), ("arei", 1, NONE),
      ("erei", 1, NONE), ("irei", 1, NONE), ("am", 1, NONE), ("iam", 1, NONE), ("ariam", 1, NONE), ("eriam", 1, NONE),
      ("iriam", 1, NONE), ("aram", 1, NONE), ("eram", 1, NONE), ("iram", 1, NONE), ("avam", 1, NONE), ("em", 1, NONE),
      ("arem", 1, NONE), ("erem", 1, NONE), ("irem", 1, NONE), ("assem", 1, NONE), ("essem", 1, NONE), ("issem", 1, NONE),
      ("ado", 1, NONE), ("ido", 1, NONE), ("ando", 1, NONE), ("endo", 1, NONE), ("indo", 1, NONE), ("ao", 1, NONE),
      ("ar", 1, NONE), ("er", 1, NONE), ("ir", 1, NONE), ("as", 1, NONE), ("adas", 1, NONE), ("idas", 1, NONE),
      ("ias", 1, NONE), ("arias", 1, NONE), ("erias", 1, NONE), ("irias", 1, NONE), ("aras", 1, NONE), ("eras", 1, NONE),
      ("iras", 1, NONE), ("avas", 1, NONE), ("es", 1, NONE), ("ares", 1, NONE), ("eres", 1, NONE), ("ires", 1, NONE),
      ("asses", 1, NONE), ("esses", 1, NONE), ("isses", 1, NONE), ("astes", 1, NONE), ("estes", 1, NONE), ("istes", 1, NONE),
      ("is", 1, NONE), ("ais", 1, NONE), ("eis", 1, NONE), ("eis", 1, NONE), ("ar\195\173eis", 1, NONE), ("er\195\173eis", 1, NONE),
      ("ir\195\173eis", 1, NONE), ("\195\161reis", 1, NONE), ("\195\169reis", 1, NONE), ("\195\173reis", 1, NONE),
      ("\195\161sseis", 1, NONE), ("\195\169sseis", 1, NONE), ("\195\173sseis", 1, NONE),
      ("\195\161veis", 1, NONE), ("\195\173eis", 1, NONE), ("ar\195\163o", 1, NONE), ("er\195\163o", 1, NONE), ("ir\195\163o", 1, NONE),
      ("ados", 1, NONE), ("idos", 1, NONE), ("amos", 1, NONE), ("aremos", 1, NONE), ("eremos", 1, NONE), ("iremos", 1, NONE),
      ("\195\161vamos", 1, NONE), ("iamos", 1, NONE), ("ar\195\173amos", 1, NONE), ("er\195\173amos", 1, NONE),
      ("ir\195\173amos", 1, NONE), ("\195\161ramos", 1, NONE), ("\195\169ramos", 1, NONE), ("\195\173ramos", 1, NONE),
      ("\195\161ssemos", 1, NONE), ("\195\169ssemos", 1, NONE), ("\195\173ssemos", 1, NONE),
      ("emos", 1, NONE), ("imos", 1, NONE), ("armos", 1, NONE), ("ermos", 1, NONE), ("irmos", 1, NONE),
      ("eu", 1, NONE), ("iu", 1, NONE), ("ou", 1, NONE), ("ira", 1, NONE),
      ("a", 1, NONE), ("e", 1, NONE), ("o", 1, NONE), ("i", 1, NONE),
      ("\195\161", 1, NONE), ("\195\169", 1, NONE), ("\195\173", 1, NONE), ("\195\179", 1, NONE), ("\195\170", 1, NONE),
      ("ara~o", 1, NONE), ("era~o", 1, NONE), ("ira~o", 1, NONE)
    ]

    val verbTrieNoDup = E.compileAmongB [
      ("ada", 1, NONE), ("ida", 1, NONE), ("ia", 1, NONE), ("aria", 1, NONE), ("eria", 1, NONE), ("iria", 1, NONE),
      ("ara", 1, NONE), ("era", 1, NONE), ("ira", 1, NONE), ("ava", 1, NONE), ("asse", 1, NONE), ("esse", 1, NONE),
      ("isse", 1, NONE), ("aste", 1, NONE), ("este", 1, NONE), ("iste", 1, NONE), ("ei", 1, NONE), ("arei", 1, NONE),
      ("erei", 1, NONE), ("irei", 1, NONE), ("am", 1, NONE), ("iam", 1, NONE), ("ariam", 1, NONE), ("eriam", 1, NONE),
      ("iriam", 1, NONE), ("aram", 1, NONE), ("eram", 1, NONE), ("iram", 1, NONE), ("avam", 1, NONE), ("em", 1, NONE),
      ("arem", 1, NONE), ("erem", 1, NONE), ("irem", 1, NONE), ("assem", 1, NONE), ("essem", 1, NONE), ("issem", 1, NONE),
      ("ado", 1, NONE), ("ido", 1, NONE), ("ando", 1, NONE), ("endo", 1, NONE), ("indo", 1, NONE), ("ao", 1, NONE),
      ("ar", 1, NONE), ("er", 1, NONE), ("ir", 1, NONE), ("as", 1, NONE), ("adas", 1, NONE), ("idas", 1, NONE),
      ("ias", 1, NONE), ("arias", 1, NONE), ("erias", 1, NONE), ("irias", 1, NONE), ("aras", 1, NONE), ("eras", 1, NONE),
      ("iras", 1, NONE), ("avas", 1, NONE), ("es", 1, NONE), ("ares", 1, NONE), ("eres", 1, NONE), ("ires", 1, NONE),
      ("asses", 1, NONE), ("esses", 1, NONE), ("isses", 1, NONE), ("astes", 1, NONE), ("estes", 1, NONE), ("istes", 1, NONE),
      ("is", 1, NONE), ("ais", 1, NONE), ("eis", 1, NONE), ("ar\195\173eis", 1, NONE), ("er\195\173eis", 1, NONE),
      ("ir\195\173eis", 1, NONE), ("\195\161reis", 1, NONE), ("\195\169reis", 1, NONE), ("\195\173reis", 1, NONE),
      ("\195\161sseis", 1, NONE), ("\195\169sseis", 1, NONE), ("\195\173sseis", 1, NONE),
      ("\195\161veis", 1, NONE), ("\195\173eis", 1, NONE),
      ("ados", 1, NONE), ("idos", 1, NONE), ("amos", 1, NONE), ("aremos", 1, NONE), ("eremos", 1, NONE), ("iremos", 1, NONE),
      ("\195\161vamos", 1, NONE), ("iamos", 1, NONE), ("ar\195\173amos", 1, NONE), ("er\195\173amos", 1, NONE),
      ("ir\195\173amos", 1, NONE), ("\195\161ramos", 1, NONE), ("\195\169ramos", 1, NONE), ("\195\173ramos", 1, NONE),
      ("\195\161ssemos", 1, NONE), ("\195\169ssemos", 1, NONE), ("\195\173ssemos", 1, NONE),
      ("emos", 1, NONE), ("imos", 1, NONE), ("armos", 1, NONE), ("ermos", 1, NONE), ("irmos", 1, NONE),
      ("eu", 1, NONE), ("iu", 1, NONE), ("ou", 1, NONE),
      ("a", 1, NONE), ("e", 1, NONE), ("o", 1, NONE), ("i", 1, NONE),
      ("\195\161", 1, NONE), ("\195\169", 1, NONE), ("\195\173", 1, NONE), ("\195\179", 1, NONE), ("\195\170", 1, NONE),
      ("ara~o", 1, NONE), ("era~o", 1, NONE), ("ira~o", 1, NONE)
    ]

    val resTrie = E.compileAmongB [
      ("os", 1, NONE), ("a", 1, NONE), ("i", 1, NONE), ("o", 1, NONE),
      ("\195\161", 1, NONE), ("\195\173", 1, NONE), ("\195\179", 1, NONE)
    ]

    val resFormTrie = E.compileAmongB [
      ("e", 1, NONE), ("\195\169", 1, NONE), ("\195\170", 1, NONE),
      ("\195\167", 2, NONE),
      ("u", 3, NONE), ("i", 4, NONE)
    ]

    fun r1 e = E.getInt (e, 0) <= E.getC e
    fun r2 e = E.getInt (e, 1) <= E.getC e
  in
    fun portuguese (s : string) : string =
      let
        val _ = verbTrie
        val e = E.newEnv (s, 3, 0, 0)
        val _ = E.setC (e, 0)
        val _ = ignore (E.repeatCmd (e, fn e =>
          case E.amongSlice (e, preTrie) of
            SOME 1 => (E.sliceFrom (e, "a~"); true)
          | SOME 2 => (E.sliceFrom (e, "o~"); true)
          | SOME 3 => E.hop (e, 1)
          | _ => false))
        val _ = markR1R2 (e, v)
        val _ = markRomanceRV (e, v)
        val _ = E.toEnd e
        val didStd =
          case E.amongSliceB (e, stdTrie) of
            SOME 1 => if r2 e then (E.sliceDel e; true) else false
          | SOME 2 =>
              if r2 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "ic") then (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | SOME 3 => if r2 e then (E.sliceFrom (e, "log"); true) else false
          | SOME 4 => if r2 e then (E.sliceFrom (e, "u"); true) else false
          | SOME 5 => if r2 e then (E.sliceFrom (e, "ente"); true) else false
          | SOME 6 =>
              if r1 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "iv") then
                      (E.setBra (e, E.getC e);
                       if r2 e then
                         (E.sliceDel e;
                          E.setKet (e, E.getC e);
                          if E.eqSB (e, "at") then (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                          else true)
                       else false)
                    else if (E.setC (e, E.getKet e); E.eqSB (e, "os") orelse E.eqSB (e, "ic") orelse E.eqSB (e, "ad")) then
                      (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | SOME 7 =>
              if r2 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "ante") orelse E.eqSB (e, "avel") orelse E.eqSB (e, "\195\173vel") then
                      (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | SOME 8 =>
              if r2 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "abil") orelse E.eqSB (e, "ic") orelse E.eqSB (e, "iv") then
                      (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | SOME 9 =>
              if r2 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "at") then (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | SOME 10 => if E.getInt (e, 2) <= E.getC e andalso E.eqSB (e, "e") then (E.sliceDel e; true) else false
          | _ => false
        val didVerb =
          if not didStd then
            (E.toEnd e;
             let
               val oldLb = E.getLb e
               val _ = E.setLb (e, E.getInt (e, 2))
               val r =
                 if E.getC e < E.getLb e then false
                 else
                   case E.amongSliceB (e, verbTrieNoDup) of
                     SOME 1 => (E.sliceDel e; true)
                   | _ => false
             in
               E.setLb (e, oldLb);
               r
             end)
          else false
        val _ =
          if didStd orelse didVerb then
            (E.toEnd e;
             ignore (E.doCmdB (e, fn e =>
               (E.setKet (e, E.getC e);
                if E.eqSB (e, "i") then
                  (E.setBra (e, E.getC e);
                   if E.getInt (e, 2) <= E.getC e andalso E.eqSB (e, "c") then (E.sliceDel e; true) else false)
                else false))))
          else
            (E.toEnd e;
             ignore (E.doCmdB (e, fn e =>
               let
                 val oldLb = E.getLb e
                 val _ = E.setLb (e, E.getInt (e, 2))
                 val r =
                   if E.getC e < E.getLb e then false
                   else
                     case E.amongSliceB (e, resTrie) of
                       SOME 1 => (E.sliceDel e; true)
                     | _ => false
               in
                 E.setLb (e, oldLb);
                 r
               end)))
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          let
            val oldLb = E.getLb e
            val _ = E.setLb (e, E.getInt (e, 2))
            val r =
              if E.getC e < E.getLb e then false
              else
                case E.amongSliceB (e, resFormTrie) of
                  SOME 1 =>
                    (E.setLb (e, 0);
                     if E.eqSB (e, "gu") orelse E.eqSB (e, "ci") then
                       (ignore (E.hop (e, 1));
                        E.setBra (e, E.getC e);
                        E.sliceDel e;
                        true)
                     else false)
                | SOME 2 => (E.sliceFrom (e, "c"); true)
                | SOME 3 => (E.setLb (e, 0); if E.eqSB (e, "g") then (E.sliceDel e; true) else false)
                | SOME 4 => (E.setLb (e, 0); if E.eqSB (e, "c") then (E.sliceDel e; true) else false)
                | _ => false
          in
            E.setLb (e, oldLb);
            r
          end))
      in
        E.setC (e, 0);
        ignore (E.repeatCmd (e, fn e =>
          case E.amongSlice (e, postTrie) of
            SOME 1 => (E.sliceFrom (e, "\195\163"); true)
          | SOME 2 => (E.sliceFrom (e, "\195\181"); true)
          | SOME 3 => E.hop (e, 1)
          | _ => false));
        E.finish e
      end
  end

  (* ---- Italian (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117, 0xE0, 0xE8, 0xEC, 0xF2, 0xF9]

    val preTrie = E.compileAmong [
      ("", 7, NONE),
      ("\195\161", 1, NONE), ("\195\169", 2, NONE), ("\195\173", 3, NONE),
      ("\195\179", 4, NONE), ("\195\186", 5, NONE), ("qu", 6, NONE)
    ]

    val postTrie = E.compileAmong [
      ("", 3, NONE),
      ("I", 1, NONE), ("U", 2, NONE)
    ]

    val pronTrie = E.compileAmongB [
      ("ci", 1, NONE), ("gli", 1, NONE), ("la", 1, NONE), ("le", 1, NONE),
      ("li", 1, NONE), ("lo", 1, NONE), ("mi", 1, NONE), ("ne", 1, NONE),
      ("si", 1, NONE), ("ti", 1, NONE), ("vi", 1, NONE),
      ("sene", 1, NONE), ("gliela", 1, NONE), ("gliele", 1, NONE), ("glieli", 1, NONE),
      ("glielo", 1, NONE), ("gliene", 1, NONE), ("mela", 1, NONE), ("mele", 1, NONE),
      ("meli", 1, NONE), ("melo", 1, NONE), ("mene", 1, NONE), ("tela", 1, NONE),
      ("tele", 1, NONE), ("teli", 1, NONE), ("telo", 1, NONE), ("tene", 1, NONE),
      ("cela", 1, NONE), ("cele", 1, NONE), ("celi", 1, NONE), ("celo", 1, NONE),
      ("cene", 1, NONE), ("vela", 1, NONE), ("vele", 1, NONE), ("veli", 1, NONE),
      ("velo", 1, NONE), ("vene", 1, NONE)
    ]

    val pronPrevTrie = E.compileAmongB [
      ("ando", 1, NONE), ("endo", 1, NONE),
      ("ar", 2, NONE), ("er", 2, NONE), ("ir", 2, NONE)
    ]

    val stdTrie = E.compileAmongB [
      ("anza", 1, NONE), ("anze", 1, NONE), ("ico", 1, NONE), ("ici", 1, NONE),
      ("ica", 1, NONE), ("ice", 1, NONE), ("iche", 1, NONE), ("ichi", 1, NONE),
      ("ismo", 1, NONE), ("ismi", 1, NONE), ("abile", 1, NONE), ("abili", 1, NONE),
      ("ibile", 1, NONE), ("ibili", 1, NONE), ("ista", 1, NONE), ("iste", 1, NONE),
      ("isti", 1, NONE), ("ist\195\160", 1, NONE), ("ist\195\168", 1, NONE), ("ist\195\172", 1, NONE),
      ("oso", 1, NONE), ("osa", 1, NONE), ("osi", 1, NONE), ("ose", 1, NONE),
      ("mente", 1, NONE), ("amento", 1, NONE), ("amenti", 1, NONE), ("imento", 1, NONE), ("imenti", 1, NONE),
      ("atrice", 2, NONE), ("atrici", 2, NONE), ("azione", 2, NONE), ("azioni", 2, NONE),
      ("atore", 2, NONE), ("atori", 2, NONE),
      ("logia", 3, NONE), ("logie", 3, NONE),
      ("uzione", 4, NONE), ("uzioni", 4, NONE), ("usione", 4, NONE), ("usioni", 4, NONE),
      ("enza", 5, NONE), ("enze", 5, NONE),
      ("amento", 6, NONE), ("amenti", 6, NONE), ("imento", 6, NONE), ("imenti", 6, NONE),
      ("amente", 7, NONE),
      ("it\195\160", 8, NONE),
      ("ivo", 9, NONE), ("iva", 9, NONE), ("ivi", 9, NONE), ("ive", 9, NONE)
    ]

    val stdTrieClean = E.compileAmongB [
      ("anza", 1, NONE), ("anze", 1, NONE), ("ico", 1, NONE), ("ici", 1, NONE),
      ("ica", 1, NONE), ("ice", 1, NONE), ("iche", 1, NONE), ("ichi", 1, NONE),
      ("ismo", 1, NONE), ("ismi", 1, NONE), ("abile", 1, NONE), ("abili", 1, NONE),
      ("ibile", 1, NONE), ("ibili", 1, NONE), ("ista", 1, NONE), ("iste", 1, NONE),
      ("isti", 1, NONE), ("ist\195\160", 1, NONE), ("ist\195\168", 1, NONE), ("ist\195\172", 1, NONE),
      ("oso", 1, NONE), ("osa", 1, NONE), ("osi", 1, NONE), ("ose", 1, NONE),
      ("mente", 1, NONE),
      ("atrice", 2, NONE), ("atrici", 2, NONE), ("azione", 2, NONE), ("azioni", 2, NONE),
      ("atore", 2, NONE), ("atori", 2, NONE),
      ("logia", 3, NONE), ("logie", 3, NONE),
      ("uzione", 4, NONE), ("uzioni", 4, NONE), ("usione", 4, NONE), ("usioni", 4, NONE),
      ("enza", 5, NONE), ("enze", 5, NONE),
      ("amento", 6, NONE), ("amenti", 6, NONE), ("imento", 6, NONE), ("imenti", 6, NONE),
      ("amente", 7, NONE),
      ("it\195\160", 8, NONE),
      ("ivo", 9, NONE), ("iva", 9, NONE), ("ivi", 9, NONE), ("ive", 9, NONE)
    ]

    val verbTrie = E.compileAmongB [
      ("ammo", 1, NONE), ("ando", 1, NONE), ("ano", 1, NONE), ("are", 1, NONE), ("arono", 1, NONE),
      ("asse", 1, NONE), ("assero", 1, NONE), ("assi", 1, NONE), ("assimo", 1, NONE), ("ata", 1, NONE),
      ("ate", 1, NONE), ("ati", 1, NONE), ("ato", 1, NONE), ("ava", 1, NONE), ("avamo", 1, NONE),
      ("avano", 1, NONE), ("avate", 1, NONE), ("avi", 1, NONE), ("avo", 1, NONE), ("emmo", 1, NONE),
      ("enda", 1, NONE), ("ende", 1, NONE), ("endi", 1, NONE), ("endo", 1, NONE), ("er\195\160", 1, NONE),
      ("erai", 1, NONE), ("eranno", 1, NONE), ("ere", 1, NONE), ("erebbe", 1, NONE), ("erebbero", 1, NONE),
      ("erei", 1, NONE), ("eremmo", 1, NONE), ("eremo", 1, NONE), ("ereste", 1, NONE), ("eresti", 1, NONE),
      ("erete", 1, NONE), ("er\195\178", 1, NONE), ("erono", 1, NONE), ("essero", 1, NONE), ("ete", 1, NONE),
      ("eva", 1, NONE), ("evamo", 1, NONE), ("evano", 1, NONE), ("evate", 1, NONE), ("evi", 1, NONE),
      ("evo", 1, NONE), ("Yamo", 1, NONE), ("iamo", 1, NONE), ("immo", 1, NONE), ("ir\195\160", 1, NONE),
      ("irai", 1, NONE), ("iranno", 1, NONE), ("ire", 1, NONE), ("irebbe", 1, NONE), ("irebbero", 1, NONE),
      ("irei", 1, NONE), ("iremmo", 1, NONE), ("iremo", 1, NONE), ("ireste", 1, NONE), ("iresti", 1, NONE),
      ("irete", 1, NONE), ("ir\195\178", 1, NONE), ("irono", 1, NONE), ("isca", 1, NONE), ("iscano", 1, NONE),
      ("isce", 1, NONE), ("isci", 1, NONE), ("isco", 1, NONE), ("iscono", 1, NONE), ("issero", 1, NONE),
      ("ita", 1, NONE), ("ite", 1, NONE), ("iti", 1, NONE), ("ito", 1, NONE), ("iva", 1, NONE),
      ("ivamo", 1, NONE), ("ivano", 1, NONE), ("ivate", 1, NONE), ("ivi", 1, NONE), ("ivo", 1, NONE),
      ("ono", 1, NONE), ("uta", 1, NONE), ("ute", 1, NONE), ("uti", 1, NONE), ("uto", 1, NONE),
      ("ar", 1, NONE), ("ir", 1, NONE)
    ]

    val vowelSet = E.inSet [97, 101, 105, 111, 0xE0, 0xE8, 0xEC, 0xF2]
    fun r1 e = E.getInt (e, 0) <= E.getC e
    fun r2 e = E.getInt (e, 1) <= E.getC e
    fun rv e = E.getInt (e, 2) <= E.getC e
  in
    fun italian (s : string) : string =
      let
        val _ = stdTrie
        val e = E.newEnv (s, 3, 0, 0)
        val _ = E.setC (e, 0)
        val _ = ignore (E.repeatCmd (e, fn e =>
          case E.amongSlice (e, preTrie) of
            SOME 1 => (E.sliceFrom (e, "\195\160"); true)
          | SOME 2 => (E.sliceFrom (e, "\195\168"); true)
          | SOME 3 => (E.sliceFrom (e, "\195\172"); true)
          | SOME 4 => (E.sliceFrom (e, "\195\178"); true)
          | SOME 5 => (E.sliceFrom (e, "\195\185"); true)
          | SOME 6 => (E.sliceFrom (e, "qU"); true)
          | SOME 7 => E.hop (e, 1)
          | _ => false))
        val _ = E.setC (e, 0)
        val _ = ignore (E.repeatCmd (e, fn e =>
          if E.goTo (e, v) then
            (ignore (E.hop (e, 1));
             E.tryCmd (e, fn e =>
               (E.setBra (e, E.getC e);
                if E.eqS (e, "u") andalso (E.setKet (e, E.getC e); E.inGrouping (e, v)) then
                  (E.sliceFrom (e, "U"); true)
                else if (E.setC (e, E.getBra e); E.eqS (e, "i")) andalso
                        (E.setKet (e, E.getC e); E.inGrouping (e, v)) then
                  (E.sliceFrom (e, "I"); true)
                else false));
             true)
          else false))
        val _ = markR1R2 (e, v)
        val _ = markRomanceRV (e, v)
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          case E.findAmongB (e, pronTrie) of
            NONE => false
          | SOME _ =>
              let
                val oldLb = E.getLb e
                val _ = E.setLb (e, E.getInt (e, 2))
                val cDel = E.getC e
                val matchKind =
                  if cDel < E.getLb e then 0
                  else
                    case E.amongSliceB (e, pronPrevTrie) of
                      SOME 1 => 1
                    | SOME 2 => 2
                    | _ => 0
              in
                E.setLb (e, oldLb);
                if matchKind > 0 then
                  (E.setBra (e, cDel); E.setKet (e, E.getL e);
                   if matchKind = 1 then E.sliceDel e else E.sliceFrom (e, "e");
                   true)
                else false
              end))
        val _ = E.toEnd e
        val didStd =
          case E.amongSliceB (e, stdTrieClean) of
            SOME 1 => if r2 e then (E.sliceDel e; true) else false
          | SOME 2 =>
              if r2 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "ic") then (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | SOME 3 => if r2 e then (E.sliceFrom (e, "log"); true) else false
          | SOME 4 => if r2 e then (E.sliceFrom (e, "u"); true) else false
          | SOME 5 => if r2 e then (E.sliceFrom (e, "ente"); true) else false
          | SOME 6 => if r1 e then (E.sliceDel e; true) else false
          | SOME 7 =>
              if r1 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "iv") then
                      (E.setBra (e, E.getC e);
                       if r2 e then
                         (E.sliceDel e;
                          E.setKet (e, E.getC e);
                          if E.eqSB (e, "at") then (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                          else true)
                       else false)
                    else if (E.setC (e, E.getKet e); E.eqSB (e, "os") orelse E.eqSB (e, "ic") orelse E.eqSB (e, "abil")) then
                      (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | SOME 8 =>
              if r2 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "abil") orelse E.eqSB (e, "ic") orelse E.eqSB (e, "iv") then
                      (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                    else false)));
                 true)
              else false
          | SOME 9 =>
              if r2 e then
                (E.sliceDel e;
                 ignore (E.tryCmdB (e, fn e =>
                   (E.setKet (e, E.getC e);
                    if E.eqSB (e, "at") then
                      (E.setBra (e, E.getC e);
                       if r2 e then
                         (E.sliceDel e;
                          E.setKet (e, E.getC e);
                          if E.eqSB (e, "ic") then (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                          else true)
                       else false)
                    else false)));
                 true)
              else false
          | _ => false
        val _ =
          if not didStd then
            (E.toEnd e;
             let
               val oldLb = E.getLb e
               val _ = E.setLb (e, E.getInt (e, 2))
             in
               if E.getC e >= E.getLb e then
                 (case E.amongSliceB (e, verbTrie) of
                    SOME 1 => E.sliceDel e
                  | _ => ())
               else ();
               E.setLb (e, oldLb)
             end)
          else ()
        (* vowel_suffix *)
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          (E.setKet (e, E.getC e);
           if E.inGroupingB (e, vowelSet) then
             (E.setBra (e, E.getC e);
              if rv e then
                (E.sliceDel e;
                 E.setKet (e, E.getC e);
                 if E.eqSB (e, "i") then
                   (E.setBra (e, E.getC e); if rv e then E.sliceDel e else ())
                 else ();
                 true)
              else false)
           else false)))
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          (E.setKet (e, E.getC e);
           if E.eqSB (e, "h") then
             (E.setBra (e, E.getC e);
              if rv e andalso (E.eqSB (e, "c") orelse E.eqSB (e, "g")) then
                (E.sliceDel e; true)
              else false)
           else false)))
      in
        E.setC (e, 0);
        ignore (E.repeatCmd (e, fn e =>
          case E.amongSlice (e, postTrie) of
            SOME 1 => (E.sliceFrom (e, "i"); true)
          | SOME 2 => (E.sliceFrom (e, "u"); true)
          | SOME 3 => E.hop (e, 1)
          | _ => false));
        E.finish e
      end
  end

  (* ---- French (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117, 121, 0xE2, 0xE0, 0xEB, 0xE9, 0xEA, 0xE8, 0xEF, 0xEE, 0xF4, 0xFB, 0xF9]
    val keepE = E.inSet [97, 105, 111, 117, 0xEB, 0xEF]

    val preTrie = E.compileAmong [
      ("", 5, NONE),
      ("qu", 4, NONE),
      ("\195\171", 1, NONE),
      ("\195\175", 2, NONE)
    ]

    val postTrie = E.compileAmong [
      ("", 7, NONE),
      ("I", 1, NONE), ("U", 2, NONE), ("Y", 3, NONE),
      ("He", 4, NONE), ("Hi", 5, NONE), ("H", 6, NONE)
    ]

    val stdTrie = E.compileAmongB [
      ("ance", 1, NONE), ("iqUe", 1, NONE), ("isme", 1, NONE), ("able", 1, NONE),
      ("iste", 1, NONE), ("eux", 1, NONE),
      ("ances", 1, NONE), ("iqUes", 1, NONE), ("ismes", 1, NONE), ("ables", 1, NONE),
      ("istes", 1, NONE),
      ("atrice", 2, NONE), ("ateur", 2, NONE), ("ation", 2, NONE),
      ("atrices", 2, NONE), ("ateurs", 2, NONE), ("ations", 2, NONE),
      ("logie", 3, NONE), ("logies", 3, NONE),
      ("usion", 4, NONE), ("ution", 4, NONE), ("usions", 4, NONE), ("utions", 4, NONE),
      ("ence", 5, NONE), ("ences", 5, NONE),
      ("ement", 6, NONE), ("ements", 6, NONE),
      ("it\195\169", 7, NONE), ("it\195\169s", 7, NONE),
      ("if", 8, NONE), ("ive", 8, NONE), ("ifs", 8, NONE), ("ives", 8, NONE),
      ("eaux", 9, NONE),
      ("aux", 10, NONE),
      ("euse", 11, NONE), ("euses", 11, NONE),
      ("issement", 12, NONE), ("issements", 12, NONE),
      ("amment", 13, NONE),
      ("emment", 14, NONE),
      ("ment", 15, NONE), ("ments", 15, NONE)
    ]

    val iVerbTrie = E.compileAmongB [
      ("\195\174mes", 1, NONE), ("\195\174t", 1, NONE), ("\195\174tes", 1, NONE),
      ("i", 1, NONE), ("ie", 1, NONE), ("ies", 1, NONE), ("ir", 1, NONE), ("ira", 1, NONE),
      ("irai", 1, NONE), ("iraIent", 1, NONE), ("irais", 1, NONE), ("irait", 1, NONE),
      ("iras", 1, NONE), ("irent", 1, NONE), ("irez", 1, NONE), ("iriez", 1, NONE),
      ("irions", 1, NONE), ("irons", 1, NONE), ("iront", 1, NONE), ("is", 1, NONE),
      ("issaIent", 1, NONE), ("issais", 1, NONE), ("issait", 1, NONE), ("issant", 1, NONE),
      ("issante", 1, NONE), ("issantes", 1, NONE), ("issants", 1, NONE), ("isse", 1, NONE),
      ("issent", 1, NONE), ("isses", 1, NONE), ("issez", 1, NONE), ("issiez", 1, NONE),
      ("issions", 1, NONE), ("issons", 1, NONE), ("it", 1, NONE)
    ]

    val verbTrie = E.compileAmongB [
      ("ions", 1, NONE),
      ("\195\169", 2, NONE), ("\195\169e", 2, NONE), ("\195\169es", 2, NONE), ("\195\169s", 2, NONE),
      ("\195\169rent", 2, NONE), ("er", 2, NONE), ("era", 2, NONE), ("erai", 2, NONE),
      ("eraIent", 2, NONE), ("erais", 2, NONE), ("erait", 2, NONE), ("eras", 2, NONE),
      ("erez", 2, NONE), ("eriez", 2, NONE), ("erions", 2, NONE), ("erons", 2, NONE),
      ("eront", 2, NONE), ("ez", 2, NONE), ("iez", 2, NONE),
      ("\195\162mes", 3, NONE), ("\195\162t", 3, NONE), ("\195\162tes", 3, NONE),
      ("a", 3, NONE), ("ai", 3, NONE), ("aIent", 3, NONE), ("ais", 3, NONE), ("ait", 3, NONE),
      ("ant", 3, NONE), ("ante", 3, NONE), ("antes", 3, NONE), ("ants", 3, NONE), ("as", 3, NONE),
      ("asse", 3, NONE), ("assent", 3, NONE), ("asses", 3, NONE), ("assiez", 3, NONE), ("assions", 3, NONE)
    ]

    val resTrie = E.compileAmongB [
      ("i\195\168re", 2, NONE), ("I\195\168re", 2, NONE),
      ("ier", 2, NONE), ("Ier", 2, NONE),
      ("ion", 3, NONE),
      ("e", 4, NONE),
      ("\195\171", 5, NONE)
    ]

    val unDoubleTrie = E.compileAmongB [
      ("enn", 1, NONE), ("onn", 1, NONE), ("ett", 1, NONE), ("ell", 1, NONE), ("eill", 1, NONE)
    ]

    val specialRvTrie = E.compileAmong [
      ("par", 1, NONE), ("col", 1, NONE), ("tap", 1, NONE)
    ]

    fun r1 e = E.getInt (e, 0) <= E.getC e
    fun r2 e = E.getInt (e, 1) <= E.getC e
    fun rv e = E.getInt (e, 2) <= E.getC e
  in
    fun french (s : string) : string =
      let
        val _ = preTrie
        val e = E.newEnv (s, 3, 0, 0)
        val _ = E.setC (e, 0)
        val _ = ignore (E.repeatCmd (e, fn e =>
          let
            fun step () =
              if E.inGrouping (e, v) then
                (E.setBra (e, E.getC e);
                 if E.eqS (e, "u") andalso (E.setKet (e, E.getC e); E.inGrouping (e, v)) then
                   (E.sliceFrom (e, "U"); true)
                 else if (E.setC (e, E.getBra e); E.eqS (e, "i")) andalso
                         (E.setKet (e, E.getC e); E.inGrouping (e, v)) then
                   (E.sliceFrom (e, "I"); true)
                 else if (E.setC (e, E.getBra e); E.eqS (e, "y")) then
                   (E.setKet (e, E.getC e); E.sliceFrom (e, "Y"); true)
                 else false)
              else false
            val c0 = E.getC e
          in
            if c0 >= E.getL e then false
            else if step () then true
            else
              (E.setC (e, c0);
               E.setBra (e, c0);
               if E.eqS (e, "\195\171") then (E.setKet (e, E.getC e); E.sliceFrom (e, "He"); true)
               else if (E.setC (e, c0); E.eqS (e, "\195\175")) then (E.setKet (e, E.getC e); E.sliceFrom (e, "Hi"); true)
               else if (E.setC (e, c0); E.eqS (e, "qu")) then
                 (E.setBra (e, c0 + 1); E.setKet (e, c0 + 2); E.sliceFrom (e, "U"); E.setC (e, c0 + 2); true)
               else if (E.setC (e, c0); E.eqS (e, "y") andalso (E.setKet (e, E.getC e); E.inGrouping (e, v))) then
                 (E.sliceFrom (e, "Y"); true)
               else (E.setC (e, c0); E.hop (e, 1)))
          end))
        (* Mark regions for French *)
        val l = E.getL e
        val _ = E.setInt (e, 0, l)
        val _ = E.setInt (e, 1, l)
        val _ = E.setInt (e, 2, l)
        val _ = E.setC (e, 0)
        val _ = ignore (E.doCmd (e, fn e =>
          if (E.inGrouping (e, v) andalso E.inGrouping (e, v) andalso E.hop (e, 1))
             orelse (E.setC (e, 0); case E.findAmong (e, specialRvTrie) of SOME _ => true | NONE => false)
             orelse (E.setC (e, 0); E.hop (e, 1) andalso E.goPast (e, v))
          then (E.setInt (e, 2, E.getC e); true)
          else false))
        val _ = E.setC (e, 0)
        val _ = ignore (E.doCmd (e, fn e =>
          if E.goPast (e, v) andalso E.goPastNon (e, v) then
            (E.setInt (e, 0, E.getC e);
             if E.goPast (e, v) andalso E.goPastNon (e, v) then (E.setInt (e, 1, E.getC e); true) else false)
          else false))
        val _ = E.toEnd e
        val oldL = E.getL e
        val didStd =
          let
            val res =
              case E.amongSliceB (e, stdTrie) of
                SOME 1 => if r2 e then (E.sliceDel e; true) else false
              | SOME 2 =>
                  if r2 e then
                    (E.sliceDel e;
                     ignore (E.tryCmdB (e, fn e =>
                       (E.setKet (e, E.getC e);
                        if E.eqSB (e, "ic") then
                          (E.setBra (e, E.getC e);
                           if r2 e then E.sliceDel e else E.sliceFrom (e, "iqU");
                           true)
                        else false)));
                     true)
                  else false
              | SOME 3 => if r2 e then (E.sliceFrom (e, "log"); true) else false
              | SOME 4 => if r2 e then (E.sliceFrom (e, "u"); true) else false
              | SOME 5 => if r2 e then (E.sliceFrom (e, "ent"); true) else false
              | SOME 6 =>
                  if rv e then
                    (E.sliceDel e;
                     ignore (E.tryCmdB (e, fn e =>
                       (E.setKet (e, E.getC e);
                        if E.eqSB (e, "iv") then
                          (E.setBra (e, E.getC e);
                           if r2 e then
                             (E.sliceDel e;
                              E.setKet (e, E.getC e);
                              if E.eqSB (e, "at") then (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                              else true)
                           else false)
                        else if (E.setC (e, E.getKet e); E.eqSB (e, "eus")) then
                          (E.setBra (e, E.getC e);
                           if r2 e then (E.sliceDel e; true)
                           else if r1 e then (E.sliceFrom (e, "eux"); true)
                           else false)
                        else if (E.setC (e, E.getKet e); E.eqSB (e, "abl") orelse E.eqSB (e, "iqU")) then
                          (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                        else if (E.setC (e, E.getKet e); E.eqSB (e, "i\195\168r") orelse E.eqSB (e, "I\195\168r")) then
                          (E.setBra (e, E.getC e); if rv e then (E.sliceFrom (e, "i"); true) else false)
                        else false)));
                     true)
                  else false
              | SOME 7 =>
                  if r2 e then
                    (E.sliceDel e;
                     ignore (E.tryCmdB (e, fn e =>
                       (E.setKet (e, E.getC e);
                        if E.eqSB (e, "abil") then
                          (E.setBra (e, E.getC e);
                           if r2 e then E.sliceDel e else E.sliceFrom (e, "abl");
                           true)
                        else if (E.setC (e, E.getKet e); E.eqSB (e, "ic")) then
                          (E.setBra (e, E.getC e);
                           if r2 e then E.sliceDel e else E.sliceFrom (e, "iqU");
                           true)
                        else if (E.setC (e, E.getKet e); E.eqSB (e, "iv")) then
                          (E.setBra (e, E.getC e); if r2 e then (E.sliceDel e; true) else false)
                        else false)));
                     true)
                  else false
              | SOME 8 =>
                  if r2 e then
                    (E.sliceDel e;
                     ignore (E.tryCmdB (e, fn e =>
                       (E.setKet (e, E.getC e);
                        if E.eqSB (e, "at") then
                          (E.setBra (e, E.getC e);
                           if r2 e then
                             (E.sliceDel e;
                              E.setKet (e, E.getC e);
                              if E.eqSB (e, "ic") then
                                (E.setBra (e, E.getC e); if r2 e then E.sliceDel e else E.sliceFrom (e, "iqU"); true)
                              else true)
                           else false)
                        else false)));
                     true)
                  else false
              | SOME 9 => (E.sliceFrom (e, "eau"); true)
              | SOME 10 => if r1 e then (E.sliceFrom (e, "al"); true) else false
              | SOME 11 =>
                  if r2 e then (E.sliceDel e; true)
                  else if r1 e then (E.sliceFrom (e, "eux"); true)
                  else false
              | SOME 12 => if r1 e andalso E.outGroupingB (e, v) then (E.sliceDel e; true) else false
              | SOME 13 => if rv e then (E.sliceFrom (e, "ant"); true) else false
              | SOME 14 => if rv e then (E.sliceFrom (e, "ent"); true) else false
              | SOME 15 =>
                  let
                    val oldLb = E.getLb e
                    val _ = E.setLb (e, E.getInt (e, 2))
                    val ok = if E.getC e >= E.getLb e andalso E.inGroupingB (e, v) then (E.sliceDel e; true) else false
                  in
                    E.setLb (e, oldLb); ok
                  end
              | _ => false
          in
            res
          end
        (* Wait: in French, if stdTrie replaced amment/emment, do i_verb / verb! Else if stdTrie didn't change, do i_verb / verb! *)
        val replacedAmEm =
          case didStd of
            false => true
          | true => E.getL e = oldL (* if amment->ant or emment->ent? Wait: amment->ant changed length! *)
        val _ = replacedAmEm
        val didVerb =
          if not didStd then
            (E.toEnd e;
             let
               val oldLb = E.getLb e
               val _ = E.setLb (e, E.getInt (e, 2))
               val didI =
                 if E.getC e < E.getLb e then false
                 else
                   case E.amongSliceB (e, iVerbTrie) of
                     SOME 1 =>
                       if E.testCmdB (e, fn e => not (E.eqSB (e, "H"))) andalso E.outGroupingB (e, v) then
                         (E.sliceDel e; true)
                       else false
                   | _ => false
               val didV =
                 if didI then true
                 else
                   (E.toEnd e;
                    if E.getC e < E.getLb e then false
                    else
                      case E.amongSliceB (e, verbTrie) of
                        SOME 1 => if r2 e then (E.sliceDel e; true) else false
                      | SOME 2 => (E.sliceDel e; true)
                      | SOME 3 =>
                          (E.sliceDel e;
                           ignore (E.tryCmdB (e, fn e =>
                             (E.setKet (e, E.getC e);
                              if E.eqSB (e, "e") then (E.setBra (e, E.getC e); E.sliceDel e; true) else false)));
                           true)
                      | _ => false)
             in
               E.setLb (e, oldLb);
               didV
             end)
          else false
        val _ =
          if didStd orelse didVerb then
            (E.toEnd e;
             ignore (E.doCmdB (e, fn e =>
               (E.setKet (e, E.getC e);
                if E.eqSB (e, "Y") then (E.setBra (e, E.getC e); E.sliceFrom (e, "i"); true)
                else if (E.setC (e, E.getKet e); E.eqSB (e, "\195\167")) then
                  (E.setBra (e, E.getC e); E.sliceFrom (e, "c"); true)
                else false))))
          else
            (E.toEnd e;
             ignore (E.doCmdB (e, fn e =>
               (ignore (E.tryCmdB (e, fn e =>
                  (E.setKet (e, E.getC e);
                   if E.eqSB (e, "s") then
                     (E.setBra (e, E.getC e);
                      if E.testCmdB (e, fn e => E.eqSB (e, "Hi") orelse E.outGroupingB (e, keepE)) then
                        (E.sliceDel e; true)
                      else false)
                   else false)));
                let
                  val oldLb = E.getLb e
                  val _ = E.setLb (e, E.getInt (e, 2))
                  val _ =
                    if E.getC e >= E.getLb e then
                      (case E.amongSliceB (e, resTrie) of
                         SOME 1 => E.sliceDel e
                       | SOME 2 => E.sliceFrom (e, "i")
                       | SOME 3 => if r2 e andalso (E.eqSB (e, "s") orelse E.eqSB (e, "t")) then E.sliceDel e else ()
                       | SOME 4 => E.sliceDel e
                       | SOME 5 => E.sliceFrom (e, "i")
                       | _ => ())
                    else ()
                in
                  E.setLb (e, oldLb);
                  true
                end))))
        (* un_double *)
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          if E.testCmdB (e, fn e => case E.findAmongB (e, unDoubleTrie) of SOME _ => true | NONE => false) then
            (E.setKet (e, E.getC e);
             if E.hopB (e, 1) then (E.setBra (e, E.getC e); E.sliceDel e; true) else false)
          else false))
        (* un_accent *)
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          let
            fun skipCons 0 = true
              | skipCons n = E.outGroupingB (e, v) andalso skipCons (n - 1)
          in
            ignore (E.repeatCmd (e, fn e => E.outGroupingB (e, v)));
            if E.atLimitB e then false
            else
              (E.setKet (e, E.getC e);
               if E.eqSB (e, "\195\169") orelse E.eqSB (e, "\195\168") then
                 (E.setBra (e, E.getC e); E.sliceFrom (e, "e"); true)
               else false)
          end))
      in
        E.setC (e, 0);
        ignore (E.repeatCmd (e, fn e =>
          case E.amongSlice (e, postTrie) of
            SOME 1 => (E.sliceFrom (e, "i"); true)
          | SOME 2 => (E.sliceFrom (e, "u"); true)
          | SOME 3 => (E.sliceFrom (e, "y"); true)
          | SOME 4 => (E.sliceFrom (e, "\195\171"); true)
          | SOME 5 => (E.sliceFrom (e, "\195\175"); true)
          | SOME 6 => (E.sliceDel e; true)
          | SOME 7 => E.hop (e, 1)
          | _ => false));
        E.finish e
      end
  end

  (* ---- Romanian (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117, 0xE2, 0xEE, 0x103]

    val postTrie = E.compileAmong [
      ("", 3, NONE),
      ("I", 1, NONE), ("U", 2, NONE)
    ]

    val step0Trie = E.compileAmongB [
      ("ea", 1, NONE), ("ele", 1, NONE), ("elor", 1, NONE),
      ("ua", 2, NONE), ("aua", 2, NONE),
      ("iua", 3, NONE),
      ("a\197\163ie", 4, NONE), ("a\198\163ie", 4, NONE), ("a\194\163ie", 4, NONE),
      ("a\195\163ie", 4, NONE), ("a\197\163ia", 4, NONE),
      ("ului", 5, NONE), ("ul", 5, NONE),
      ("ile", 6, NONE), ("ilor", 6, NONE),
      ("iile", 7, NONE), ("iilor", 7, NONE), ("iilor", 7, NONE)
    ]

    val step0TrieClean = E.compileAmongB [
      ("ea", 1, NONE), ("ele", 1, NONE), ("elor", 1, NONE),
      ("ua", 2, NONE), ("aua", 2, NONE),
      ("iua", 3, NONE),
      ("a\197\163ie", 4, NONE), ("a\197\163ia", 4, NONE),
      ("ului", 5, NONE), ("ul", 5, NONE),
      ("ile", 6, NONE), ("ilor", 6, NONE),
      ("iile", 7, NONE), ("iilor", 7, NONE),
      ("ii", 7, NONE),
      ("iei", 7, NONE), ("a", 1, NONE),
      ("atei", 10, NONE),
      ("uri", 1, NONE), ("urile", 1, NONE), ("urilor", 1, NONE)
    ]

    val comboTrie = E.compileAmongB [
      ("abilitate", 1, NONE), ("abilitati", 1, NONE), ("abilit\196\131\197\163i", 1, NONE),
      ("ibilitate", 2, NONE),
      ("ivitate", 3, NONE), ("ivitati", 3, NONE), ("ivit\196\131\197\163i", 3, NONE),
      ("icitate", 4, NONE), ("icitati", 4, NONE), ("icit\196\131\197\163i", 4, NONE),
      ("icator", 4, NONE), ("icatori", 4, NONE),
      ("ativ", 5, NONE), ("ativa", 5, NONE), ("ative", 5, NONE), ("ativi", 5, NONE), ("ativ\196\131", 5, NONE),
      ("ator", 5, NONE), ("atori", 5, NONE), ("atura", 5, NONE), ("aturi", 5, NONE), ("atur\196\131", 5, NONE),
      ("itiv", 6, NONE), ("itiva", 6, NONE), ("itive", 6, NONE), ("itivi", 6, NONE), ("itiv\196\131", 6, NONE),
      ("itor", 6, NONE), ("itori", 6, NONE), ("itura", 6, NONE), ("ituri", 6, NONE), ("itur\196\131", 6, NONE)
    ]

    val stdTrie = E.compileAmongB [
      ("abil", 1, NONE), ("abila", 1, NONE), ("abile", 1, NONE), ("abili", 1, NONE), ("abil\196\131", 1, NONE),
      ("ibil", 1, NONE), ("ibila", 1, NONE), ("ibile", 1, NONE), ("ibili", 1, NONE), ("ibil\196\131", 1, NONE),
      ("oasa", 1, NONE), ("oas\196\131", 1, NONE), ("oase", 1, NONE), ("os", 1, NONE), ("osi", 1, NONE), ("o\197\159i", 1, NONE),
      ("ant", 1, NONE), ("anta", 1, NONE), ("ante", 1, NONE), ("anti", 1, NONE), ("ant\196\131", 1, NONE),
      ("ator", 1, NONE), ("atori", 1, NONE), ("itate", 1, NONE), ("itati", 1, NONE), ("it\196\131\197\163i", 1, NONE),
      ("iv", 1, NONE), ("iva", 1, NONE), ("ive", 1, NONE), ("ivi", 1, NONE), ("iv\196\131", 1, NONE),
      ("ic", 1, NONE), ("ica", 1, NONE), ("ice", 1, NONE), ("ici", 1, NONE), ("ic\196\131", 1, NONE),
      ("iune", 2, NONE), ("iuni", 2, NONE),
      ("ism", 3, NONE), ("isme", 3, NONE),
      ("ist", 3, NONE), ("ista", 3, NONE), ("iste", 3, NONE), ("isti", 3, NONE), ("ist\196\131", 3, NONE), ("i\197\159ti", 3, NONE)
    ]

    val verbTrie = E.compileAmongB [
      ("are", 1, NONE), ("ere", 1, NONE), ("ire", 1, NONE), ("\195\162re", 1, NONE),
      ("ind", 1, NONE), ("\195\162nd", 1, NONE),
      ("indu", 1, NONE), ("\195\162ndu", 1, NONE),
      ("eze", 1, NONE), ("easc\196\131", 1, NONE),
      ("ez", 1, NONE), ("ezi", 1, NONE), ("eaz\196\131", 1, NONE), ("esc", 1, NONE), ("e\197\159ti", 1, NONE),
      ("e\197\159te", 1, NONE), ("\196\131sc", 1, NONE), ("\196\131\197\159ti", 1, NONE),
      ("\196\131\197\159te", 1, NONE),
      ("am", 1, NONE), ("eam", 1, NONE), ("iam", 1, NONE), ("em", 1, NONE), ("im", 1, NONE), ("\195\162m", 1, NONE),
      ("asem", 1, NONE), ("isem", 1, NONE), ("\195\162sem", 1, NONE), ("usem", 1, NONE),
      ("ai", 1, NONE), ("eai", 1, NONE), ("iai", 1, NONE), ("ei", 1, NONE), ("ii", 1, NONE), ("\195\162i", 1, NONE),
      ("a\197\163i", 1, NONE), ("ea\197\163i", 1, NONE),
      ("ia\197\163i", 1, NONE), ("e\197\163i", 1, NONE),
      ("i\197\163i", 1, NONE), ("\195\162\197\163i", 1, NONE),
      ("ar\196\131\197\163i", 1, NONE), ("ser\196\131\197\163i", 1, NONE),
      ("aser\196\131\197\163i", 1, NONE), ("iser\196\131\197\163i", 1, NONE),
      ("\195\162ser\196\131\197\163i", 1, NONE),
      ("user\196\131\197\163i", 1, NONE),
      ("au", 1, NONE), ("eau", 1, NONE), ("iau", 1, NONE), ("u", 1, NONE),
      ("ar\196\131", 1, NONE), ("ser\196\131", 1, NONE), ("aser\196\131", 1, NONE), ("iser\196\131", 1, NONE),
      ("\195\162ser\196\131", 1, NONE), ("user\196\131", 1, NONE),
      ("a\197\159i", 1, NONE), ("i\197\159i", 1, NONE),
      ("\195\162\197\159i", 1, NONE), ("u\197\159i", 1, NONE),
      ("se", 1, NONE), ("ase", 1, NONE), ("ise", 1, NONE), ("\195\162se", 1, NONE), ("use", 1, NONE),
      ("sesi", 1, NONE), ("asesi", 1, NONE), ("isesi", 1, NONE), ("\195\162sesi", 1, NONE), ("usesi", 1, NONE),
      ("sesem", 1, NONE), ("asesem", 1, NONE), ("isesem", 1, NONE), ("\195\162sesem", 1, NONE), ("usesem", 1, NONE),
      ("seser\196\131", 1, NONE), ("aseser\196\131", 1, NONE), ("iseser\196\131", 1, NONE), ("\195\162seser\196\131", 1, NONE), ("useser\196\131", 1, NONE),
      ("a", 2, NONE), ("e", 2, NONE), ("i", 2, NONE), ("\196\131", 2, NONE), ("\195\162", 2, NONE), ("\195\174", 2, NONE),
      ("ui", 2, NONE), ("u\197\163i", 2, NONE), ("ut", 2, NONE), ("ut\196\131", 2, NONE), ("ute", 2, NONE), ("uti", 2, NONE)
    ]

    val vowelTrie = E.compileAmongB [
      ("a", 1, NONE), ("e", 1, NONE), ("i", 1, NONE), ("ie", 1, NONE), ("\196\131", 1, NONE)
    ]

    fun r1 e = E.getInt (e, 0) <= E.getC e
    fun r2 e = E.getInt (e, 1) <= E.getC e
    fun rv e = E.getInt (e, 2) <= E.getC e
  in
    fun romanian (s : string) : string =
      let
        val _ = step0Trie
        val e = E.newEnv (s, 3, 1, 0)
        val _ = E.setC (e, 0)
        val _ = ignore (E.repeatCmd (e, fn e =>
          if E.goTo (e, v) then
            (ignore (E.hop (e, 1));
             E.tryCmd (e, fn e =>
               (E.setBra (e, E.getC e);
                if E.eqS (e, "u") andalso (E.setKet (e, E.getC e); E.inGrouping (e, v)) then
                  (E.sliceFrom (e, "U"); true)
                else if (E.setC (e, E.getBra e); E.eqS (e, "i")) andalso
                        (E.setKet (e, E.getC e); E.inGrouping (e, v)) then
                  (E.sliceFrom (e, "I"); true)
                else false));
             true)
          else false))
        val _ = markR1R2 (e, v)
        val _ = markRomanceRV (e, v)
        val _ = E.setBool (e, 0, false)
        (* step_0 *)
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          case E.amongSliceB (e, step0TrieClean) of
            SOME 1 => if r1 e then (E.sliceDel e; true) else false
          | SOME 2 => if r1 e then (E.sliceFrom (e, "a"); true) else false
          | SOME 3 => if r1 e then (E.sliceFrom (e, "i"); true) else false
          | SOME 4 => if r1 e then (E.sliceFrom (e, "a\197\163i"); true) else false
          | SOME 5 => if r1 e then (E.sliceDel e; true) else false
          | SOME 6 => if r1 e andalso not (E.eqSB (e, "ab")) then (E.sliceDel e; true) else false
          | SOME 7 => if r1 e then (E.sliceFrom (e, "i"); true) else false
          | SOME 8 => if r1 e then (E.sliceDel e; true) else false
          | SOME 9 => if r1 e then (E.sliceDel e; true) else false
          | SOME 10 => if r1 e then (E.sliceFrom (e, "ate"); true) else false
          | SOME 11 => if r1 e then (E.sliceDel e; true) else false
          | _ => false))
        (* standard_suffix *)
        val _ = E.toEnd e
        fun comboStep () =
          E.testCmdB (e, fn e =>
            case E.amongSliceB (e, comboTrie) of
              SOME 1 => if r1 e then (E.sliceFrom (e, "abil"); E.setBool (e, 0, true); true) else false
            | SOME 2 => if r1 e then (E.sliceFrom (e, "ibil"); E.setBool (e, 0, true); true) else false
            | SOME 3 => if r1 e then (E.sliceFrom (e, "iv"); E.setBool (e, 0, true); true) else false
            | SOME 4 => if r1 e then (E.sliceFrom (e, "ic"); E.setBool (e, 0, true); true) else false
            | SOME 5 => if r1 e then (E.sliceFrom (e, "at"); E.setBool (e, 0, true); true) else false
            | SOME 6 => if r1 e then (E.sliceFrom (e, "it"); E.setBool (e, 0, true); true) else false
            | _ => false)
        val _ = ignore (E.doCmdB (e, fn e =>
          (E.setBool (e, 0, false);
           ignore (E.repeatCmd (e, fn e => comboStep ()));
           true)))
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          case E.amongSliceB (e, stdTrie) of
            SOME 1 => if r2 e then (E.sliceDel e; E.setBool (e, 0, true); true) else false
          | SOME 2 =>
              if r2 e andalso (E.eqSB (e, "\197\163") orelse E.eqSB (e, "\200\155")) then
                (E.sliceFrom (e, "\197\163"); E.setBool (e, 0, true); true)
              else false
          | SOME 3 => if r2 e then (E.sliceFrom (e, "ist"); E.setBool (e, 0, true); true) else false
          | _ => false))
        (* verb_suffix *)
        val _ =
          if not (E.getBool (e, 0)) then
            (E.toEnd e;
             let
               val oldLb = E.getLb e
               val _ = E.setLb (e, E.getInt (e, 2))
             in
               if E.getC e >= E.getLb e then
                 (case E.amongSliceB (e, verbTrie) of
                    SOME 1 =>
                      if E.outGroupingB (e, v) orelse E.eqSB (e, "u") then E.sliceDel e else ()
                  | SOME 2 => E.sliceDel e
                  | _ => ())
               else ();
               E.setLb (e, oldLb)
             end)
          else ()
        (* vowel_suffix *)
        val _ = E.toEnd e
        val _ = ignore (E.doCmdB (e, fn e =>
          let
            val oldLb = E.getLb e
            val _ = E.setLb (e, E.getInt (e, 2))
            val r =
              if E.getC e < E.getLb e then false
              else
                case E.amongSliceB (e, vowelTrie) of
                  SOME 1 => (E.sliceDel e; true)
                | _ => false
          in
            E.setLb (e, oldLb); r
          end))
      in
        E.setC (e, 0);
        ignore (E.repeatCmd (e, fn e =>
          case E.amongSlice (e, postTrie) of
            SOME 1 => (E.sliceFrom (e, "i"); true)
          | SOME 2 => (E.sliceFrom (e, "u"); true)
          | SOME 3 => E.hop (e, 1)
          | _ => false));
        E.finish e
      end
  end
end
