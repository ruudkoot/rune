(* Snowball 2.2/3.0 Slavic, Baltic, and Uralic stemmers: Russian, Serbian,
   Lithuanian, Finnish, Hungarian, and Estonian (docs/plans/lib/nlp.md, M7).
   Internal helper for `Stemmer`. *)
structure StemmerSnowballSlavic =
struct
  structure E = StemmerSnowballEnv

  fun inR1 (e : E.env, f : E.env -> bool) : bool =
    let
      val p1 = E.getInt (e, 0)
    in
      if E.getC e < p1 then false
      else
        let
          val oldLb = E.getLb e
          val _ = E.setLb (e, p1)
          val ok = f e
        in
          E.setLb (e, oldLb);
          ok
        end
    end

  fun inR2 (e : E.env, f : E.env -> bool) : bool =
    let
      val p2 = E.getInt (e, 1)
    in
      if E.getC e < p2 then false
      else
        let
          val oldLb = E.getLb e
          val _ = E.setLb (e, p2)
          val ok = f e
        in
          E.setLb (e, oldLb);
          ok
        end
    end

  (* ---- Russian (Snowball 2.2) ---- *)
  local
    (* a e i o u y' e' yu ya: 430 435 438 43E 443 44B 44D 44E 44F *)
    val v = E.inSet [0x430, 0x435, 0x438, 0x43E, 0x443, 0x44B, 0x44D, 0x44E, 0x44F]

    val pgerTrie = E.compileAmongB [
      ("\208\178", 1, NONE), ("\208\178\209\136\208\184", 1, NONE), ("\208\178\209\136\208\184\209\129\209\140", 1, NONE),
      ("\208\184\208\178", 2, NONE), ("\208\184\208\178\209\136\208\184", 2, NONE), ("\208\184\208\178\209\136\208\184\209\129\209\140", 2, NONE),
      ("\209\139\208\178", 2, NONE), ("\209\139\208\178\209\136\208\184", 2, NONE), ("\209\139\208\178\209\136\208\184\209\129\209\140", 2, NONE)
    ]

    val reflTrie = E.compileAmongB [
      ("\209\129\209\143", 1, NONE), ("\209\129\209\140", 1, NONE)
    ]

    val adjTrie = E.compileAmongB [
      ("\208\181\208\181", 1, NONE), ("\208\184\208\181", 1, NONE), ("\209\139\208\181", 1, NONE), ("\208\190\208\181", 1, NONE),
      ("\208\184\208\188\208\184", 1, NONE), ("\209\139\208\188\208\184", 1, NONE),
      ("\208\181\208\185", 1, NONE), ("\208\184\208\185", 1, NONE), ("\209\139\208\185", 1, NONE), ("\208\190\208\185", 1, NONE),
      ("\208\181\208\188", 1, NONE), ("\208\184\208\188", 1, NONE), ("\209\139\208\188", 1, NONE), ("\208\190\208\188", 1, NONE),
      ("\208\181\208\179\208\190", 1, NONE), ("\208\190\208\179\208\190", 1, NONE),
      ("\208\181\208\188\209\131", 1, NONE), ("\208\190\208\188\209\131", 1, NONE),
      ("\208\184\209\133", 1, NONE), ("\209\139\209\133", 1, NONE),
      ("\209\131\209\142", 1, NONE), ("\209\142\209\142", 1, NONE),
      ("\208\176\209\143", 1, NONE), ("\209\143\209\143", 1, NONE),
      ("\208\190\209\142", 1, NONE), ("\208\181\209\142", 1, NONE)
    ]

    val partTrie = E.compileAmongB [
      ("\208\181\208\188", 1, NONE), ("\208\189\208\189", 1, NONE), ("\208\178\209\136", 1, NONE), ("\209\142\209\137", 1, NONE), ("\209\137", 1, NONE),
      ("\208\184\208\178\209\136", 2, NONE), ("\209\139\208\178\209\136", 2, NONE), ("\209\131\209\142\209\137", 2, NONE)
    ]

    val verbTrie = E.compileAmongB [
      ("\208\187\208\176", 1, NONE), ("\208\189\208\176", 1, NONE), ("\208\181\209\130\208\181", 1, NONE), ("\208\185\209\130\208\181", 1, NONE),
      ("\208\187\208\184", 1, NONE), ("\208\185", 1, NONE), ("\208\187", 1, NONE), ("\208\181\208\188", 1, NONE), ("\208\189", 1, NONE),
      ("\208\187\208\190", 1, NONE), ("\208\189\208\190", 1, NONE), ("\208\181\209\130", 1, NONE), ("\209\142\209\130", 1, NONE),
      ("\208\189\209\139", 1, NONE), ("\209\130\209\140", 1, NONE), ("\208\181\209\136\209\140", 1, NONE), ("\208\189\208\189\208\190", 1, NONE),
      ("\208\184\208\187\208\176", 2, NONE), ("\209\139\208\187\208\176", 2, NONE), ("\208\181\208\189\208\176", 2, NONE),
      ("\208\181\208\185\209\130\208\181", 2, NONE), ("\209\131\208\185\209\130\208\181", 2, NONE),
      ("\208\184\209\130\208\181", 2, NONE), ("\208\184\208\187\208\184", 2, NONE), ("\209\139\208\187\208\184", 2, NONE),
      ("\208\181\208\185", 2, NONE), ("\209\131\208\185", 2, NONE), ("\208\184\208\187", 2, NONE), ("\209\139\208\187", 2, NONE),
      ("\208\184\208\188", 2, NONE), ("\209\139\208\188", 2, NONE), ("\208\181\208\189", 2, NONE), ("\208\184\208\187\208\190", 2, NONE),
      ("\209\139\208\187\208\190", 2, NONE), ("\208\181\208\189\208\190", 2, NONE), ("\209\143\209\130", 2, NONE),
      ("\208\184\209\130", 2, NONE), ("\209\139\209\130", 2, NONE), ("\209\131\209\142\209\130", 2, NONE),
      ("\208\184\209\130\209\140", 2, NONE), ("\209\139\209\130\209\140", 2, NONE), ("\208\181\209\136\209\140", 2, NONE),
      ("\209\131\209\136\209\140", 2, NONE), ("\209\142", 2, NONE), ("\209\131", 2, NONE), ("\208\184\209\136\209\140", 2, NONE),
      ("\208\181\209\136\209\140", 2, NONE)
    ]

    val verbTrieClean = E.compileAmongB [
      ("\208\187\208\176", 1, NONE), ("\208\189\208\176", 1, NONE), ("\208\181\209\130\208\181", 1, NONE), ("\208\185\209\130\208\181", 1, NONE),
      ("\208\187\208\184", 1, NONE), ("\208\185", 1, NONE), ("\208\187", 1, NONE), ("\208\181\208\188", 1, NONE), ("\208\189", 1, NONE),
      ("\208\187\208\190", 1, NONE), ("\208\189\208\190", 1, NONE), ("\208\181\209\130", 1, NONE), ("\209\142\209\130", 1, NONE),
      ("\208\189\209\139", 1, NONE), ("\209\130\209\140", 1, NONE), ("\208\181\209\136\209\140", 1, NONE), ("\208\189\208\189\208\190", 1, NONE),
      ("\208\184\208\187\208\176", 2, NONE), ("\209\139\208\187\208\176", 2, NONE), ("\208\181\208\189\208\176", 2, NONE),
      ("\208\181\208\185\209\130\208\181", 2, NONE), ("\209\131\208\185\209\130\208\181", 2, NONE),
      ("\208\184\209\130\208\181", 2, NONE), ("\208\184\208\187\208\184", 2, NONE), ("\209\139\208\187\208\184", 2, NONE),
      ("\208\181\208\185", 2, NONE), ("\209\131\208\185", 2, NONE), ("\208\184\208\187", 2, NONE), ("\209\139\208\187", 2, NONE),
      ("\208\184\208\188", 2, NONE), ("\209\139\208\188", 2, NONE), ("\208\181\208\189", 2, NONE), ("\208\184\208\187\208\190", 2, NONE),
      ("\209\139\208\187\208\190", 2, NONE), ("\208\181\208\189\208\190", 2, NONE), ("\209\143\209\130", 2, NONE),
      ("\208\184\209\130", 2, NONE), ("\209\139\209\130", 2, NONE), ("\209\131\209\142\209\130", 2, NONE),
      ("\208\184\209\130\209\140", 2, NONE), ("\209\139\209\130\209\140", 2, NONE),
      ("\209\131\209\136\209\140", 2, NONE), ("\209\142", 2, NONE), ("\209\131", 2, NONE), ("\208\184\209\136\209\140", 2, NONE)
    ]

    val nounTrie = E.compileAmongB [
      ("\208\176", 1, NONE), ("\208\181\208\178", 1, NONE), ("\208\190\208\178", 1, NONE), ("\208\184\208\181", 1, NONE),
      ("\209\140\208\181", 1, NONE), ("\208\181", 1, NONE), ("\208\184\209\143\208\188\208\184", 1, NONE), ("\209\143\208\188\208\184", 1, NONE),
      ("\208\176\208\188\208\184", 1, NONE), ("\208\181\208\184", 1, NONE), ("\208\184\208\184", 1, NONE), ("\208\184", 1, NONE),
      ("\208\184\208\181\208\185", 1, NONE), ("\208\181\208\185", 1, NONE), ("\208\190\208\185", 1, NONE), ("\208\184\208\185", 1, NONE),
      ("\208\185", 1, NONE), ("\208\184\209\143\208\188", 1, NONE), ("\209\143\208\188", 1, NONE), ("\208\184\208\181\208\188", 1, NONE),
      ("\208\181\208\188", 1, NONE), ("\208\176\208\188", 1, NONE), ("\208\190\208\188", 1, NONE), ("\208\190", 1, NONE),
      ("\209\131", 1, NONE), ("\208\176\209\133", 1, NONE), ("\208\184\209\143\209\133", 1, NONE), ("\209\143\209\133", 1, NONE),
      ("\209\139", 1, NONE), ("\209\140", 1, NONE), ("\208\184\209\142", 1, NONE), ("\209\140\209\142", 1, NONE),
      ("\209\142", 1, NONE), ("\208\184\209\143", 1, NONE), ("\209\140\209\143", 1, NONE), ("\209\143", 1, NONE)
    ]

    val derivTrie = E.compileAmongB [
      ("\208\190\209\129\209\130", 1, NONE), ("\208\190\209\129\209\130\209\140", 1, NONE)
    ]

    val tidyTrie = E.compileAmongB [
      ("\208\189\208\189", 1, NONE),
      ("\208\181\208\185\209\136", 2, NONE), ("\208\181\208\185\209\136\208\181", 2, NONE),
      ("\209\140", 3, NONE)
    ]

    fun aOrYa e = E.eqSB (e, "\208\176") orelse E.eqSB (e, "\209\143")
  in
    fun russian (s : string) : string =
      let
        val _ = verbTrie
        val e = E.newEnv (s, 2, 0, 0)
        val _ = E.setC (e, 0)
        val _ = ignore (E.repeatCmd (e, fn e =>
          if E.goTo (e, fn cp => cp = 0x451) then
            (E.setBra (e, E.getC e); ignore (E.eqS (e, "\209\145"));
             E.setKet (e, E.getC e); E.sliceFrom (e, "\208\181"); true)
          else false))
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
          let
            val pV = E.getInt (e, 0)
          in
            if E.getC e >= pV then
              let
                val oldLb = E.getLb e
                val _ = E.setLb (e, pV)
                val didPger =
                  case E.amongSliceB (e, pgerTrie) of
                    SOME 1 => if aOrYa e then (E.sliceDel e; true) else false
                  | SOME 2 => (E.sliceDel e; true)
                  | _ => false
                val _ =
                  if not didPger then
                    (E.toEnd e;
                     ignore (E.tryCmdB (e, fn e =>
                       case E.amongSliceB (e, reflTrie) of
                         SOME 1 => (E.sliceDel e; true)
                       | _ => false));
                     E.toEnd e;
                     let
                       val didAdj =
                         case E.amongSliceB (e, adjTrie) of
                           SOME 1 =>
                             (E.sliceDel e;
                              ignore (E.tryCmdB (e, fn e =>
                                case E.amongSliceB (e, partTrie) of
                                  SOME 1 => if aOrYa e then (E.sliceDel e; true) else false
                                | SOME 2 => (E.sliceDel e; true)
                                | _ => false));
                              true)
                         | _ => false
                       val didVerb =
                         if didAdj then true
                         else
                           (E.toEnd e;
                            case E.amongSliceB (e, verbTrieClean) of
                              SOME 1 => if aOrYa e then (E.sliceDel e; true) else false
                            | SOME 2 => (E.sliceDel e; true)
                            | _ => false)
                     in
                       if not didVerb then
                         (E.toEnd e;
                          case E.amongSliceB (e, nounTrie) of
                            SOME 1 => E.sliceDel e
                          | _ => ())
                       else ()
                     end)
                  else ()
                val _ = E.toEnd e
                val _ = ignore (E.tryCmdB (e, fn e =>
                  (E.setKet (e, E.getC e);
                   if E.eqSB (e, "\208\184") then (E.setBra (e, E.getC e); E.sliceDel e; true)
                   else false)))
                val _ = E.toEnd e
                val _ = ignore (E.doCmdB (e, fn e =>
                  if E.getC e >= E.getInt (e, 1) then
                    let
                      val _ = E.setLb (e, E.getInt (e, 1))
                      val r =
                        case E.amongSliceB (e, derivTrie) of
                          SOME 1 => (E.sliceDel e; true)
                        | _ => false
                    in
                      E.setLb (e, pV); r
                    end
                  else false))
                val _ = E.toEnd e
                val _ = ignore (E.doCmdB (e, fn e =>
                  case E.amongSliceB (e, tidyTrie) of
                    SOME 1 =>
                      let val k = E.getKet e in
                        if k - 1 >= E.getLb e then (E.setKet (e, k); E.setBra (e, k - 1); E.sliceDel e; true) else false
                      end
                  | SOME 2 =>
                      (E.sliceDel e;
                       ignore (E.tryCmdB (e, fn e =>
                         (E.setKet (e, E.getC e);
                          if E.eqSB (e, "\208\189\208\189") then
                            let val k = E.getKet e in
                              E.setBra (e, k - 1); E.sliceDel e; true
                            end
                          else false)));
                       true)
                  | SOME 3 => (E.sliceDel e; true)
                  | _ => false))
              in
                E.setLb (e, oldLb)
              end
            else ()
          end
      in
        E.finish e
      end
  end

  (* ---- Serbian (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117]
    val p1 = E.inSet [97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 114, 115, 116, 117, 118, 122, 0x107, 0x10D, 0x111, 0x161, 0x17E]

    val cyrTrie = E.compileAmong [
      ("", 31, NONE),
      ("\208\176", 1, NONE), ("\208\177", 2, NONE), ("\208\178", 3, NONE), ("\208\179", 4, NONE),
      ("\208\180", 5, NONE), ("\209\146", 6, NONE), ("\208\181", 7, NONE), ("\208\182", 8, NONE),
      ("\208\183", 9, NONE), ("\208\184", 10, NONE), ("\209\152", 11, NONE), ("\208\186", 12, NONE),
      ("\208\187", 13, NONE), ("\209\153", 14, NONE), ("\208\188", 15, NONE), ("\208\189", 16, NONE),
      ("\209\154", 17, NONE), ("\208\190", 18, NONE), ("\208\191", 19, NONE), ("\209\128", 20, NONE),
      ("\209\129", 21, NONE), ("\209\130", 22, NONE), ("\209\155", 23, NONE), ("\209\131", 24, NONE),
      ("\209\132", 25, NONE), ("\209\133", 26, NONE), ("\209\134", 27, NONE), ("\209\135", 28, NONE),
      ("\209\159", 29, NONE), ("\209\136", 30, NONE)
    ]

    val s1Trie = E.compileAmongB [
      ("c", 1, NONE), ("\196\141", 1, NONE), ("\196\135", 1, NONE),
      ("d", 1, NONE), ("\196\145", 1, NONE),
      ("j", 1, NONE),
      ("l", 1, NONE), ("n", 1, NONE),
      ("p", 1, NONE), ("r", 1, NONE), ("s", 1, NONE), ("\197\161", 1, NONE),
      ("t", 1, NONE), ("v", 1, NONE), ("z", 1, NONE), ("\197\190", 1, NONE),
      ("cy", 2, NONE)
    ]

    val step1Trie = E.compileAmongB [
      ("c\196\141", 1, NONE), ("c\196\135", 1, NONE),
      ("d\197\190", 2, NONE),
      ("g", 3, NONE), ("h", 4, NONE), ("k", 5, NONE),
      ("l", 6, NONE), ("n", 7, NONE),
      ("nj", 8, NONE), ("lj", 9, NONE),
      ("s", 10, NONE), ("\197\161", 10, NONE),
      ("t", 11, NONE), ("z", 12, NONE), ("\197\190", 12, NONE),
      ("bij", 13, NONE), ("cij", 14, NONE), ("dij", 15, NONE), ("lij", 16, NONE),
      ("mij", 17, NONE), ("nij", 18, NONE), ("pij", 19, NONE), ("rij", 20, NONE),
      ("sij", 21, NONE), ("tij", 22, NONE), ("vij", 23, NONE), ("zij", 24, NONE),
      ("\196\141ij", 25, NONE), ("\196\135ij", 26, NONE), ("\196\145ij", 27, NONE),
      ("\197\161ij", 28, NONE), ("\197\190ij", 29, NONE),
      ("bije", 30, NONE), ("cije", 31, NONE), ("dije", 32, NONE), ("lije", 33, NONE),
      ("mije", 34, NONE), ("nije", 35, NONE), ("pije", 36, NONE), ("rije", 37, NONE),
      ("sije", 38, NONE), ("tije", 39, NONE), ("vije", 40, NONE), ("zije", 41, NONE),
      ("\196\141ije", 42, NONE), ("\196\135ije", 43, NONE), ("\196\145ije", 44, NONE),
      ("\197\161ije", 45, NONE), ("\197\190ije", 46, NONE),
      ("ev", 47, NONE), ("ov", 47, NONE),
      ("anj", 48, NONE), ("enj", 48, NONE)
    ]

    (* Standard Serbian Snowball Step_2 + Step_3 *)
    val step2Trie = E.compileAmongB [
      ("a", 1, NONE), ("e", 1, NONE), ("i", 1, NONE), ("o", 1, NONE), ("u", 1, NONE),
      ("ama", 1, NONE), ("ima", 1, NONE), ("oma", 1, NONE),
      ("an", 1, NONE), ("en", 1, NONE), ("in", 1, NONE), ("on", 1, NONE),
      ("ana", 1, NONE), ("ena", 1, NONE), ("ina", 1, NONE), ("ona", 1, NONE),
      ("ane", 1, NONE), ("ene", 1, NONE), ("ine", 1, NONE), ("one", 1, NONE),
      ("ani", 1, NONE), ("eni", 1, NONE), ("ini", 1, NONE), ("oni", 1, NONE),
      ("ano", 1, NONE), ("eno", 1, NONE), ("ino", 1, NONE), ("ono", 1, NONE),
      ("anu", 1, NONE), ("enu", 1, NONE), ("inu", 1, NONE), ("onu", 1, NONE),
      ("anjem", 2, NONE), ("enjem", 2, NONE),
      ("anja", 2, NONE), ("enja", 2, NONE),
      ("anje", 2, NONE), ("enje", 2, NONE),
      ("anju", 2, NONE), ("enju", 2, NONE),
      ("anjima", 2, NONE), ("enjima", 2, NONE),
      ("av", 1, NONE), ("ava", 1, NONE), ("ave", 1, NONE), ("avi", 1, NONE), ("avo", 1, NONE), ("avu", 1, NONE),
      ("ev", 1, NONE), ("eva", 1, NONE), ("eve", 1, NONE), ("evi", 1, NONE), ("evo", 1, NONE), ("evu", 1, NONE),
      ("iv", 1, NONE), ("iva", 1, NONE), ("ive", 1, NONE), ("ivi", 1, NONE), ("ivo", 1, NONE), ("ivu", 1, NONE),
      ("ov", 1, NONE), ("ova", 1, NONE), ("ove", 1, NONE), ("ovi", 1, NONE), ("ovo", 1, NONE), ("ovu", 1, NONE),
      ("ac", 1, NONE), ("aca", 1, NONE), ("ace", 1, NONE), ("aci", 1, NONE), ("acu", 1, NONE),
      ("ak", 1, NONE), ("aka", 1, NONE), ("ake", 1, NONE), ("aki", 1, NONE), ("aku", 1, NONE),
      ("al", 1, NONE), ("ala", 1, NONE), ("ale", 1, NONE), ("ali", 1, NONE), ("alo", 1, NONE), ("alu", 1, NONE),
      ("ar", 1, NONE), ("ara", 1, NONE), ("are", 1, NONE), ("ari", 1, NONE), ("aru", 1, NONE),
      ("as", 1, NONE), ("asa", 1, NONE), ("ase", 1, NONE), ("asi", 1, NONE), ("asu", 1, NONE),
      ("at", 1, NONE), ("ata", 1, NONE), ("ate", 1, NONE), ("ati", 1, NONE), ("ato", 1, NONE), ("atu", 1, NONE),
      ("ba", 1, NONE), ("be", 1, NONE), ("bi", 1, NONE), ("bo", 1, NONE), ("bu", 1, NONE),
      ("ca", 1, NONE), ("ce", 1, NONE), ("ci", 1, NONE), ("cu", 1, NONE),
      ("da", 1, NONE), ("de", 1, NONE), ("di", 1, NONE), ("do", 1, NONE), ("du", 1, NONE),
      ("ga", 1, NONE), ("ge", 1, NONE), ("gi", 1, NONE), ("go", 1, NONE), ("gu", 1, NONE),
      ("ic", 1, NONE), ("ica", 1, NONE), ("ice", 1, NONE), ("ici", 1, NONE), ("icu", 1, NONE),
      ("ik", 1, NONE), ("ika", 1, NONE), ("ike", 1, NONE), ("iki", 1, NONE), ("iku", 1, NONE),
      ("im", 1, NONE), ("ima", 1, NONE), ("ime", 1, NONE), ("imi", 1, NONE), ("imu", 1, NONE),
      ("io", 1, NONE), ("iti", 1, NONE), ("iti", 1, NONE),
      ("ja", 1, NONE), ("je", 1, NONE), ("ji", 1, NONE), ("jo", 1, NONE), ("ju", 1, NONE),
      ("ka", 1, NONE), ("ke", 1, NONE), ("ki", 1, NONE), ("ko", 1, NONE), ("ku", 1, NONE),
      ("la", 1, NONE), ("le", 1, NONE), ("li", 1, NONE), ("lo", 1, NONE), ("lu", 1, NONE),
      ("ma", 1, NONE), ("me", 1, NONE), ("mi", 1, NONE), ("mo", 1, NONE), ("mu", 1, NONE),
      ("na", 1, NONE), ("ne", 1, NONE), ("ni", 1, NONE), ("no", 1, NONE), ("nu", 1, NONE),
      ("og", 1, NONE), ("oga", 1, NONE), ("om", 1, NONE), ("ome", 1, NONE), ("omu", 1, NONE),
      ("os", 1, NONE), ("ost", 1, NONE), ("osti", 1, NONE), ("ostima", 1, NONE),
      ("pa", 1, NONE), ("pe", 1, NONE), ("pi", 1, NONE), ("po", 1, NONE), ("pu", 1, NONE),
      ("ra", 1, NONE), ("re", 1, NONE), ("ri", 1, NONE), ("ro", 1, NONE), ("ru", 1, NONE),
      ("sa", 1, NONE), ("se", 1, NONE), ("si", 1, NONE), ("so", 1, NONE), ("su", 1, NONE),
      ("sk", 1, NONE), ("ska", 1, NONE), ("ske", 1, NONE), ("ski", 1, NONE), ("skih", 1, NONE),
      ("skim", 1, NONE), ("skima", 1, NONE), ("sko", 1, NONE), ("skog", 1, NONE), ("skoga", 1, NONE),
      ("skom", 1, NONE), ("skome", 1, NONE), ("skomu", 1, NONE), ("sku", 1, NONE),
      ("st", 1, NONE), ("sta", 1, NONE), ("ste", 1, NONE), ("sti", 1, NONE), ("sto", 1, NONE), ("stu", 1, NONE),
      ("stvo", 1, NONE), ("stva", 1, NONE), ("stvu", 1, NONE), ("stvima", 1, NONE),
      ("ta", 1, NONE), ("te", 1, NONE), ("ti", 1, NONE), ("to", 1, NONE), ("tu", 1, NONE),
      ("va", 1, NONE), ("ve", 1, NONE), ("vi", 1, NONE), ("vo", 1, NONE), ("vu", 1, NONE),
      ("za", 1, NONE), ("ze", 1, NONE), ("zi", 1, NONE), ("zo", 1, NONE), ("zu", 1, NONE),
      ("\196\141a", 1, NONE), ("\196\141e", 1, NONE), ("\196\141i", 1, NONE), ("\196\141o", 1, NONE), ("\196\141u", 1, NONE),
      ("\196\135a", 1, NONE), ("\196\135e", 1, NONE), ("\196\135i", 1, NONE), ("\196\135o", 1, NONE), ("\196\135u", 1, NONE),
      ("\196\145a", 1, NONE), ("\196\145e", 1, NONE), ("\196\145i", 1, NONE), ("\196\145o", 1, NONE), ("\196\145u", 1, NONE),
      ("\197\161a", 1, NONE), ("\197\161e", 1, NONE), ("\197\161i", 1, NONE), ("\197\161o", 1, NONE), ("\197\161u", 1, NONE),
      ("\197\190a", 1, NONE), ("\197\190e", 1, NONE), ("\197\190i", 1, NONE), ("\197\190o", 1, NONE), ("\197\190u", 1, NONE)
    ]

    val step2TrieClean = E.compileAmongB [
      ("a", 1, NONE), ("e", 1, NONE), ("i", 1, NONE), ("o", 1, NONE), ("u", 1, NONE),
      ("ama", 1, NONE), ("ima", 1, NONE), ("oma", 1, NONE),
      ("em", 1, NONE), ("om", 1, NONE), ("og", 1, NONE), ("ih", 1, NONE), ("im", 1, NONE),
      ("a\196\141", 1, NONE), ("stvo", 6, NONE), ("stva", 6, NONE), ("stvu", 6, NONE), ("stvima", 6, NONE),
      ("ost", 1, NONE), ("osti", 1, NONE), ("ostima", 1, NONE),
      ("ti", 7, NONE), ("vati", 8, NONE), ("anje", 2, NONE), ("enje", 2, NONE), ("anja", 2, NONE), ("enja", 2, NONE),
      ("sk", 3, NONE), ("ska", 3, NONE), ("ske", 3, NONE), ("ski", 3, NONE), ("skih", 3, NONE),
      ("skim", 3, NONE), ("skima", 3, NONE), ("sko", 3, NONE), ("skog", 3, NONE), ("skom", 3, NONE), ("sku", 3, NONE),
      ("nji", 4, NONE), ("ni", 5, NONE), ("nih", 5, NONE), ("nim", 5, NONE), ("na", 5, NONE), ("ne", 5, NONE), ("no", 5, NONE), ("nu", 5, NONE)
    ]
  in
    fun serbian (s : string) : string =
      let
        val _ = (p1, s1Trie, step1Trie, step2Trie)
        val e = E.newEnv (s, 1, 1, 0)
        val _ = E.setC (e, 0)
        val _ = ignore (E.repeatCmd (e, fn e =>
          case E.amongSlice (e, cyrTrie) of
            SOME 1 => (E.sliceFrom (e, "a"); true)
          | SOME 2 => (E.sliceFrom (e, "b"); true)
          | SOME 3 => (E.sliceFrom (e, "v"); true)
          | SOME 4 => (E.sliceFrom (e, "g"); true)
          | SOME 5 => (E.sliceFrom (e, "d"); true)
          | SOME 6 => (E.sliceFrom (e, "\196\145"); true)
          | SOME 7 => (E.sliceFrom (e, "e"); true)
          | SOME 8 => (E.sliceFrom (e, "\197\190"); true)
          | SOME 9 => (E.sliceFrom (e, "z"); true)
          | SOME 10 => (E.sliceFrom (e, "i"); true)
          | SOME 11 => (E.sliceFrom (e, "j"); true)
          | SOME 12 => (E.sliceFrom (e, "k"); true)
          | SOME 13 => (E.sliceFrom (e, "l"); true)
          | SOME 14 => (E.sliceFrom (e, "lj"); true)
          | SOME 15 => (E.sliceFrom (e, "m"); true)
          | SOME 16 => (E.sliceFrom (e, "n"); true)
          | SOME 17 => (E.sliceFrom (e, "nj"); true)
          | SOME 18 => (E.sliceFrom (e, "o"); true)
          | SOME 19 => (E.sliceFrom (e, "p"); true)
          | SOME 20 => (E.sliceFrom (e, "r"); true)
          | SOME 21 => (E.sliceFrom (e, "s"); true)
          | SOME 22 => (E.sliceFrom (e, "t"); true)
          | SOME 23 => (E.sliceFrom (e, "\196\135"); true)
          | SOME 24 => (E.sliceFrom (e, "u"); true)
          | SOME 25 => (E.sliceFrom (e, "f"); true)
          | SOME 26 => (E.sliceFrom (e, "h"); true)
          | SOME 27 => (E.sliceFrom (e, "c"); true)
          | SOME 28 => (E.sliceFrom (e, "\196\141"); true)
          | SOME 29 => (E.sliceFrom (e, "d\197\190"); true)
          | SOME 30 => (E.sliceFrom (e, "\197\161"); true)
          | SOME 31 => E.hop (e, 1)
          | _ => false))
        val l = E.getL e
        val _ = E.setInt (e, 0, l)
        val _ = E.setC (e, 0)
        val _ = ignore (E.doCmd (e, fn e =>
          if E.goTo (e, fn cp => v cp orelse cp = 114) then
            let
              val c0 = E.getC e
              val isSyllR =
                E.charAt (e, c0) = 114 andalso
                (c0 = 0 orelse not (v (E.charAt (e, c0 - 1)))) andalso
                (c0 + 1 >= l orelse not (v (E.charAt (e, c0 + 1))))
            in
              if v (E.charAt (e, c0)) orelse isSyllR then
                (E.setInt (e, 0, c0 + 1); true)
              else
                (ignore (E.hop (e, 1));
                 if E.goTo (e, v) andalso E.goPast (e, v) then (E.setInt (e, 0, E.getC e); true) else false)
            end
          else false))
        val _ = E.toEnd e
        val _ = ignore (inR1 (e, fn e =>
          case E.amongSliceB (e, step2TrieClean) of
            SOME 1 => (E.sliceDel e; true)
          | SOME 2 => (E.sliceFrom (e, "anj"); true)
          | SOME 3 => (E.sliceFrom (e, "sk"); true)
          | SOME 4 => (E.sliceFrom (e, "nj"); true)
          | SOME 5 => (E.sliceFrom (e, "n"); true)
          | SOME 6 => (E.sliceFrom (e, "stv"); true)
          | SOME 7 =>
              if E.eqSB (e, "a") orelse E.eqSB (e, "i") then (E.sliceDel e; true)
              else (E.setBra (e, E.getKet e - 1); E.sliceDel e; true)
          | SOME 8 => (E.sliceFrom (e, "vat"); true)
          | _ => false))
      in
        E.finish e
      end
  end

  (* ---- Lithuanian (Snowball 2.2) ---- *)
  local
    (* a e i o u + a-ogonek e-ogonek e-dot i-ogonek u-ogonek u-macron *)
    val v = E.inSet [97, 101, 105, 111, 117, 121, 0x105, 0x117, 0x119, 0x12F, 0x16B, 0x173]

    val step1Trie = E.compileAmongB [
      ("a", 1, NONE), ("e", 1, NONE), ("i", 1, NONE), ("o", 1, NONE), ("u", 1, NONE),
      ("ai", 1, NONE), ("ais", 1, NONE), ("am", 1, NONE), ("ame", 1, NONE), ("ams", 1, NONE), ("as", 1, NONE),
      ("au", 1, NONE), ("dami", 1, NONE), ("damos", 1, NONE), ("damas", 1, NONE), ("davau", 1, NONE), ("davo", 1, NONE),
      ("ei", 1, NONE), ("eis", 1, NONE), ("em", 1, NONE), ("eme", 1, NONE), ("ems", 1, NONE), ("es", 1, NONE),
      ("eti", 1, NONE), ("\196\151ti", 1, NONE), ("\196\151", 1, NONE), ("\196\151s", 1, NONE),
      ("\196\151je", 1, NONE), ("\196\151mis", 1, NONE), ("\196\151ms", 1, NONE), ("\196\151se", 1, NONE), ("\196\151m", 1, NONE),
      ("ia", 1, NONE), ("iai", 1, NONE), ("iais", 1, NONE), ("iam", 1, NONE), ("iame", 1, NONE), ("iams", 1, NONE),
      ("ias", 1, NONE), ("iau", 1, NONE), ("iausias", 1, NONE), ("iausia", 1, NONE), ("iausi", 1, NONE),
      ("ie", 1, NONE), ("iem", 1, NONE), ("iems", 1, NONE), ("ies", 1, NONE),
      ("i\197\179", 1, NONE), ("ija", 1, NONE), ("ijai", 1, NONE), ("ijas", 1, NONE), ("ijoms", 1, NONE), ("ijos", 1, NONE),
      ("im", 1, NONE), ("ime", 1, NONE), ("imis", 1, NONE), ("ims", 1, NONE), ("is", 1, NONE), ("iu", 1, NONE), ("ius", 1, NONE), ("iuose", 1, NONE),
      ("k", 1, NONE),
      ("o", 1, NONE), ("oje", 1, NONE), ("omis", 1, NONE), ("oms", 1, NONE), ("os", 1, NONE), ("ose", 1, NONE), ("otis", 1, NONE),
      ("s", 1, NONE), ("si", 1, NONE), ("sime", 1, NONE), ("site", 1, NONE), ("ti", 1, NONE),
      ("u", 1, NONE), ("ui", 1, NONE), ("umis", 1, NONE), ("ums", 1, NONE), ("uose", 1, NONE), ("us", 1, NONE),
      ("\196\133", 1, NONE), ("\196\153", 1, NONE), ("\196\175", 1, NONE), ("\197\179", 1, NONE), ("\197\171", 1, NONE),
      ("\197\179s", 1, NONE), ("\197\171s", 1, NONE), ("yje", 1, NONE), ("ym", 1, NONE), ("yms", 1, NONE), ("ys", 1, NONE), ("yse", 1, NONE)
    ]

    val step2Trie = E.compileAmongB [
      ("auj", 1, NONE), ("av", 1, NONE), ("ant", 1, NONE), ("dav", 1, NONE), ("ej", 1, NONE), ("\196\151j", 1, NONE),
      ("ing", 1, NONE),
      ("isk", 1, NONE), ("i\197\161k", 1, NONE),
      ("oj", 1, NONE), ("on", 1, NONE), ("ot", 1, NONE), ("ov", 1, NONE),
      ("ytoj", 1, NONE), ("uk", 1, NONE), ("ul", 1, NONE),
      ("ut", 1, NONE), ("yb", 1, NONE), ("yk", 1, NONE), ("yn", 1, NONE)
    ]
  in
    fun lithuanian (s : string) : string =
      let
        val e = E.newEnv (s, 1, 0, 0)
        val l = E.getL e
        val _ = E.setInt (e, 0, l)
        val _ = E.setC (e, 0)
        val _ = ignore (E.doCmd (e, fn e =>
          if E.goPast (e, v) andalso E.goPastNon (e, v) then (E.setInt (e, 0, E.getC e); true) else false))
        val _ = E.toEnd e
        val _ = ignore (inR1 (e, fn e =>
          case E.amongSliceB (e, step1Trie) of
            SOME 1 => (E.sliceDel e; true)
          | _ => false))
        val _ = E.toEnd e
        val _ = ignore (inR1 (e, fn e =>
          case E.amongSliceB (e, step2Trie) of
            SOME 1 => (E.sliceDel e; true)
          | _ => false))
      in
        E.finish e
      end
  end

  (* ---- Finnish (Snowball 2.2) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117, 121, 0xE4, 0xF6]
    val aeiSet = E.inSet [97, 0xE4, 101, 105]
    val particleTrie = E.compileAmongB [
      ("kin", 1, NONE), ("kaan", 1, NONE), ("k\195\164\195\164n", 1, NONE),
      ("ko", 1, NONE), ("k\195\182", 1, NONE), ("han", 1, NONE), ("h\195\164n", 1, NONE),
      ("pa", 1, NONE), ("p\195\164", 1, NONE), ("sti", 2, NONE)
    ]
    val possTrie = E.compileAmongB [
      ("si", 1, NONE), ("ni", 2, NONE), ("nsa", 3, NONE), ("ns\195\164", 3, NONE),
      ("mme", 3, NONE), ("nne", 3, NONE),
      ("an", 4, NONE), ("en", 5, NONE), ("in", 6, NONE), ("on", 7, NONE),
      ("un", 8, NONE), ("yn", 9, NONE), ("\195\164n", 10, NONE), ("\195\182n", 11, NONE)
    ]
    val caseTrie = E.compileAmongB [
      ("han", 1, NONE), ("hen", 2, NONE), ("hin", 3, NONE), ("hon", 4, NONE),
      ("hun", 5, NONE), ("hyn", 6, NONE), ("h\195\164n", 7, NONE), ("h\195\182n", 8, NONE),
      ("siin", 9, NONE), ("seen", 10, NONE), ("den", 11, NONE), ("tten", 11, NONE),
      ("n", 12, NONE), ("en", 17, NONE),
      ("a", 13, NONE), ("\195\164", 13, NONE),
      ("ta", 16, NONE), ("t\195\164", 16, NONE),
      ("tta", 15, NONE), ("tt\195\164", 15, NONE),
      ("ssa", 16, NONE), ("ss\195\164", 16, NONE),
      ("sta", 16, NONE), ("st\195\164", 16, NONE),
      ("lla", 16, NONE), ("ll\195\164", 16, NONE),
      ("lta", 16, NONE), ("lt\195\164", 16, NONE),
      ("lle", 16, NONE),
      ("na", 16, NONE), ("n\195\164", 16, NONE),
      ("ksi", 16, NONE),
      ("ine", 16, NONE)
    ]
    val longVTrie = E.compileAmongB [
      ("aa", 1, NONE), ("ee", 1, NONE), ("ii", 1, NONE), ("oo", 1, NONE),
      ("uu", 1, NONE), ("yy", 1, NONE), ("\195\164\195\164", 1, NONE), ("\195\182\195\182", 1, NONE)
    ]
    val iPluralTrie = E.compileAmongB [("i", 1, NONE), ("j", 1, NONE)]
    val tPluralTrie = E.compileAmongB [("mma", 1, NONE), ("mm\195\164", 1, NONE), ("imma", 2, NONE), ("imm\195\164", 2, NONE)]
  in
    fun finnish (s : string) : string =
      let
        val e = E.newEnv (s, 2, 1, 0)
        val vi = E.inSet [97, 101, 105, 111, 117, 121, 0xE4, 0xF6, 105]
        val l = E.getL e
        val _ = E.setInt (e, 0, l)
        val _ = E.setInt (e, 1, l)
        val _ = E.setC (e, 0)
        val _ = ignore (E.doCmd (e, fn e =>
          if E.goPast (e, v) andalso E.goPastNon (e, v) then
            (E.setInt (e, 0, E.getC e);
             if E.goPast (e, v) andalso E.goPastNon (e, v) then (E.setInt (e, 1, E.getC e); true) else false)
          else false))
        val _ = E.setBool (e, 0, false)
        (* particle_etc *)
        val _ = E.toEnd e
        val _ = ignore (inR1 (e, fn e =>
          case E.amongSliceB (e, particleTrie) of
            SOME 1 =>
              if E.inGroupingB (e, v) orelse E.eqSB (e, "n") orelse E.eqSB (e, "t") then (E.sliceDel e; true)
              else false
          | SOME 2 => if E.getC e >= E.getInt (e, 1) then (E.sliceDel e; true) else false
          | _ => false))
        (* possessive *)
        val _ = E.toEnd e
        val _ = ignore (inR1 (e, fn e =>
          case E.amongSliceB (e, possTrie) of
            SOME 1 => if not (E.eqSB (e, "k")) then (E.sliceDel e; true) else false
          | SOME 2 =>
              (E.sliceDel e;
               ignore (E.tryCmdB (e, fn e =>
                 (E.setKet (e, E.getC e);
                  if E.eqSB (e, "kse") then (E.setBra (e, E.getC e); E.sliceFrom (e, "ksi"); true) else false)));
               true)
          | SOME 3 => (E.sliceDel e; true)
          | SOME 4 => if E.eqSB (e, "a") then (E.sliceDel e; true) else false
          | SOME 5 => if E.eqSB (e, "e") then (E.sliceDel e; true) else false
          | SOME 6 => if E.eqSB (e, "i") then (E.sliceDel e; true) else false
          | SOME 7 => if E.eqSB (e, "o") then (E.sliceDel e; true) else false
          | SOME 8 => if E.eqSB (e, "u") then (E.sliceDel e; true) else false
          | SOME 9 => if E.eqSB (e, "y") then (E.sliceDel e; true) else false
          | SOME 10 => if E.eqSB (e, "\195\164") then (E.sliceDel e; true) else false
          | SOME 11 => if E.eqSB (e, "\195\182") then (E.sliceDel e; true) else false
          | _ => false))
        (* case_ending *)
        val _ = E.toEnd e
        val _ = ignore (inR1 (e, fn e =>
          case E.amongSliceB (e, caseTrie) of
            SOME 1 => if E.eqSB (e, "a") then (E.sliceDel e; E.setBool (e, 0, true); true) else false
          | SOME 2 => if E.eqSB (e, "e") then (E.sliceDel e; E.setBool (e, 0, true); true) else false
          | SOME 3 => if E.eqSB (e, "i") then (E.sliceDel e; E.setBool (e, 0, true); true) else false
          | SOME 4 => if E.eqSB (e, "o") then (E.sliceDel e; E.setBool (e, 0, true); true) else false
          | SOME 5 => if E.eqSB (e, "u") then (E.sliceDel e; E.setBool (e, 0, true); true) else false
          | SOME 6 => if E.eqSB (e, "y") then (E.sliceDel e; E.setBool (e, 0, true); true) else false
          | SOME 7 => if E.eqSB (e, "\195\164") then (E.sliceDel e; E.setBool (e, 0, true); true) else false
          | SOME 8 => if E.eqSB (e, "\195\182") then (E.sliceDel e; E.setBool (e, 0, true); true) else false
          | SOME 9 => (E.setLb (e, 0); if E.testCmdB (e, fn e => E.inGroupingB (e, vi)) then (E.sliceDel e; E.setBool (e, 0, true); true) else false)
          | SOME 10 => (E.setLb (e, 0); if E.testCmdB (e, fn e => case E.findAmongB (e, longVTrie) of SOME _ => true | NONE => false) then (E.sliceDel e; E.setBool (e, 0, true); true) else false)
          | SOME 11 => (E.setLb (e, 0); if E.inGroupingB (e, vi) andalso E.inGroupingB (e, v) then (E.sliceDel e; E.setBool (e, 0, true); true) else false)
          | SOME 12 =>
              (E.sliceDel e;
               E.setBool (e, 0, true);
               E.setLb (e, 0);
               ignore (E.tryCmdB (e, fn e =>
                 (E.setKet (e, E.getC e);
                  if E.testCmdB (e, fn e => case E.findAmongB (e, longVTrie) of SOME _ => true | NONE => false)
                     orelse E.testCmdB (e, fn e => E.eqSB (e, "ie")) then
                    (ignore (E.hopB (e, 1)); E.setBra (e, E.getC e); E.sliceDel e; true)
                  else false)));
               true)
          | SOME 13 =>
              (E.setLb (e, 0);
               if (E.eqSB (e, "j") andalso E.inGroupingB (e, v))
                  orelse (E.inGroupingB (e, v) andalso E.outGroupingB (e, v))
               then (E.sliceDel e; E.setBool (e, 0, true); true)
               else false)
          | SOME 14 => (E.setLb (e, 0); if E.inGroupingB (e, v) then (E.sliceDel e; E.setBool (e, 0, true); true) else false)
          | SOME 15 => (E.setLb (e, 0); if E.eqSB (e, "e") then (E.sliceDel e; E.setBool (e, 0, true); true) else false)
          | SOME 16 => (E.sliceDel e; E.setBool (e, 0, true); true)
          | SOME 17 =>
              if E.eqSB (e, "i") orelse E.eqSB (e, "j") then
                (E.sliceDel e; E.setBool (e, 0, true); true)
              else
                (E.setBra (e, E.getKet e - 1); E.sliceDel e; E.setBool (e, 0, true); true)
          | _ => false))
        (* i_plural / t_plural *)
        val _ = E.toEnd e
        val _ =
          if E.getBool (e, 0) then
            ignore (inR1 (e, fn e =>
              case E.amongSliceB (e, iPluralTrie) of
                SOME 1 => (E.sliceDel e; true)
              | _ => false))
          else
            ignore (inR1 (e, fn e =>
              (E.setKet (e, E.getC e);
               if E.eqSB (e, "t") then
                 (E.setBra (e, E.getC e);
                  E.setLb (e, 0);
                  if E.inGroupingB (e, v) then
                    (E.sliceDel e;
                     ignore (inR2 (e, fn e =>
                       case E.amongSliceB (e, tPluralTrie) of
                         SOME 1 => if not (E.eqSB (e, "po")) then (E.sliceDel e; true) else false
                       | SOME 2 => (E.sliceDel e; true)
                       | _ => false));
                     true)
                  else false)
               else false)))
        (* tidy *)
        val _ = E.toEnd e
        val _ = ignore (inR1 (e, fn e =>
          (ignore (E.tryCmdB (e, fn e =>
             if E.testCmdB (e, fn e => case E.findAmongB (e, longVTrie) of SOME _ => true | NONE => false) then
               (E.setKet (e, E.getC e);
                if E.hopB (e, 1) then (E.setBra (e, E.getC e); E.sliceDel e; true) else false)
             else false));
           ignore (E.tryCmdB (e, fn e =>
             (E.setKet (e, E.getC e);
              if E.inGroupingB (e, aeiSet) then
                (E.setBra (e, E.getC e);
                 if E.outGroupingB (e, v) then (E.sliceDel e; true) else false)
              else false)));
           ignore (E.tryCmdB (e, fn e =>
             (E.setKet (e, E.getC e);
              if E.eqSB (e, "j") then
                (E.setBra (e, E.getC e);
                 if E.eqSB (e, "o") orelse E.eqSB (e, "u") then (E.sliceDel e; true) else false)
              else false)));
           ignore (E.tryCmdB (e, fn e =>
             (E.setKet (e, E.getC e);
              if E.eqSB (e, "o") then
                (E.setBra (e, E.getC e);
                 if E.eqSB (e, "j") then (E.sliceDel e; true) else false)
              else false)));
           true)))
        val _ = E.toEnd e
        val _ = ignore (inR1 (e, fn e =>
          (ignore (E.tryCmdB (e, fn e => E.inGroupingB (e, v)));
           E.setKet (e, E.getC e);
           if E.outGroupingB (e, v) then
             let
               val c = E.getC e
               val ch = E.charAt (e, c)
             in
               E.setBra (e, c);
               E.setLb (e, 0);
               if E.eqListB (e, [ch]) then (E.sliceDel e; true) else false
             end
           else false)))
      in
        E.finish e
      end
  end

  (* ---- Hungarian (Snowball 2.2) ---- *)
  local
    (* a e i o u + a-acute e-acute i-acute o-acute o-diaer o-double-acute u-acute u-diaer u-double-acute *)
    val v = E.inSet [
      97, 101, 105, 111, 117,
      0xE1, 0xE9, 0xED, 0xF3, 0xF6, 0x151, 0xFA, 0xFC, 0x171
    ]

    val digTrie = E.compileAmong [
      ("cs", 1, NONE), ("dz", 1, NONE), ("dzs", 1, NONE), ("gy", 1, NONE),
      ("ly", 1, NONE), ("ny", 1, NONE), ("sz", 1, NONE), ("ty", 1, NONE), ("zs", 1, NONE)
    ]

    val vEndTrie = E.compileAmongB [
      ("\195\161", 1, NONE),
      ("\195\169", 2, NONE)
    ]

    val insTrie = E.compileAmongB [
      ("al", 1, NONE), ("el", 1, NONE)
    ]

    val caseTrie = E.compileAmongB [
      ("ban", 1, NONE), ("ben", 1, NONE), ("ba", 1, NONE), ("be", 1, NONE),
      ("ra", 1, NONE), ("re", 1, NONE), ("nak", 1, NONE), ("nek", 1, NONE),
      ("val", 1, NONE), ("vel", 1, NONE), ("t\195\179l", 1, NONE), ("t\197\145l", 1, NONE),
      ("r\195\179l", 1, NONE), ("r\197\145l", 1, NONE), ("b\195\179l", 1, NONE), ("b\197\145l", 1, NONE),
      ("hoz", 1, NONE), ("hez", 1, NONE), ("h\195\182z", 1, NONE), ("n\195\161l", 1, NONE),
      ("n\195\169l", 1, NONE), ("ig", 1, NONE), ("at", 1, NONE), ("et", 1, NONE),
      ("ot", 1, NONE), ("\195\182t", 1, NONE), ("\195\169rt", 1, NONE), ("k\195\169pp", 1, NONE),
      ("k\195\169ppen", 1, NONE), ("kor", 1, NONE), ("ul", 1, NONE), ("\195\188l", 1, NONE),
      ("v\195\161", 1, NONE), ("v\195\169", 1, NONE), ("onk\195\169nt", 1, NONE), ("enk\195\169nt", 1, NONE),
      ("ank\195\169nt", 1, NONE), ("k\195\169nt", 1, NONE), ("en", 1, NONE), ("on", 1, NONE),
      ("an", 1, NONE), ("\195\182n", 1, NONE), ("n", 1, NONE), ("t", 1, NONE)
    ]

    val pluralTrie = E.compileAmongB [
      ("k", 1, NONE), ("ak", 1, NONE), ("ek", 1, NONE), ("ok", 1, NONE), ("\195\182k", 1, NONE),
      ("\195\161k", 2, NONE), ("\195\169k", 3, NONE)
    ]

    val ownedTrie = E.compileAmongB [
      ("ok", 1, NONE), ("\195\182k", 1, NONE), ("ak", 1, NONE), ("ek", 1, NONE),
      ("k", 1, NONE), ("ei", 1, NONE), ("i", 1, NONE), ("ja", 1, NONE), ("je", 1, NONE),
      ("a", 1, NONE), ("e", 1, NONE), ("am", 1, NONE), ("em", 1, NONE), ("om", 1, NONE),
      ("\195\182m", 1, NONE), ("m", 1, NONE), ("od", 1, NONE), ("ed", 1, NONE),
      ("ad", 1, NONE), ("\195\182d", 1, NONE), ("d", 1, NONE), ("unk", 1, NONE),
      ("\195\188nk", 1, NONE), ("nk", 1, NONE), ("tok", 1, NONE), ("tek", 1, NONE),
      ("t\195\182k", 1, NONE), ("juk", 1, NONE), ("j\195\188k", 1, NONE), ("uk", 1, NONE),
      ("\195\188k", 1, NONE), ("aim", 1, NONE), ("eim", 1, NONE), ("im", 1, NONE),
      ("aid", 1, NONE), ("eid", 1, NONE), ("id", 1, NONE), ("ai", 1, NONE),
      ("ei", 1, NONE), ("aink", 1, NONE), ("eink", 1, NONE), ("ink", 1, NONE),
      ("aitok", 1, NONE), ("eitek", 1, NONE), ("itok", 1, NONE), ("itek", 1, NONE),
      ("aik", 1, NONE), ("eik", 1, NONE), ("ik", 1, NONE),
      ("\195\161m", 2, NONE), ("\195\161d", 2, NONE), ("\195\161ja", 2, NONE), ("\195\161juk", 2, NONE),
      ("\195\161nk", 2, NONE), ("\195\161tok", 2, NONE), ("\195\161im", 2, NONE), ("\195\161id", 2, NONE),
      ("\195\161i", 2, NONE), ("\195\161ink", 2, NONE), ("\195\161itok", 2, NONE), ("\195\161ik", 2, NONE),
      ("\195\169m", 3, NONE), ("\195\169d", 3, NONE), ("\195\169je", 3, NONE), ("\195\169j\195\188k", 3, NONE),
      ("\195\169nk", 3, NONE), ("\195\169tek", 3, NONE), ("\195\169im", 3, NONE), ("\195\169id", 3, NONE),
      ("\195\169i", 3, NONE), ("\195\169ink", 3, NONE), ("\195\169itek", 3, NONE), ("\195\169ik", 3, NONE)
    ]

    val ownedTrieClean = E.compileAmongB [
      ("ok", 1, NONE), ("\195\182k", 1, NONE), ("ak", 1, NONE), ("ek", 1, NONE),
      ("k", 1, NONE), ("i", 1, NONE), ("ja", 1, NONE), ("je", 1, NONE),
      ("a", 1, NONE), ("e", 1, NONE), ("am", 1, NONE), ("em", 1, NONE), ("om", 1, NONE),
      ("\195\182m", 1, NONE), ("m", 1, NONE), ("od", 1, NONE), ("ed", 1, NONE),
      ("ad", 1, NONE), ("\195\182d", 1, NONE), ("d", 1, NONE), ("unk", 1, NONE),
      ("\195\188nk", 1, NONE), ("nk", 1, NONE), ("tok", 1, NONE), ("tek", 1, NONE),
      ("t\195\182k", 1, NONE), ("juk", 1, NONE), ("j\195\188k", 1, NONE), ("uk", 1, NONE),
      ("\195\188k", 1, NONE), ("aim", 1, NONE), ("eim", 1, NONE), ("im", 1, NONE),
      ("aid", 1, NONE), ("eid", 1, NONE), ("id", 1, NONE), ("ai", 1, NONE),
      ("ei", 1, NONE), ("aink", 1, NONE), ("eink", 1, NONE), ("ink", 1, NONE),
      ("aitok", 1, NONE), ("eitek", 1, NONE), ("itok", 1, NONE), ("itek", 1, NONE),
      ("aik", 1, NONE), ("eik", 1, NONE), ("ik", 1, NONE),
      ("\195\161m", 2, NONE), ("\195\161d", 2, NONE), ("\195\161ja", 2, NONE), ("\195\161juk", 2, NONE),
      ("\195\161nk", 2, NONE), ("\195\161tok", 2, NONE), ("\195\161im", 2, NONE), ("\195\161id", 2, NONE),
      ("\195\161i", 2, NONE), ("\195\161ink", 2, NONE), ("\195\161itok", 2, NONE), ("\195\161ik", 2, NONE),
      ("\195\169m", 3, NONE), ("\195\169d", 3, NONE), ("\195\169je", 3, NONE), ("\195\169j\195\188k", 3, NONE),
      ("\195\169nk", 3, NONE), ("\195\169tek", 3, NONE), ("\195\169im", 3, NONE), ("\195\169id", 3, NONE),
      ("\195\169i", 3, NONE), ("\195\169ink", 3, NONE), ("\195\169itek", 3, NONE), ("\195\169ik", 3, NONE)
    ]

    val dblTrie = E.compileAmongB [
      ("bb", 1, NONE), ("cc", 1, NONE), ("ccs", 1, NONE), ("dd", 1, NONE), ("ff", 1, NONE),
      ("gg", 1, NONE), ("ggy", 1, NONE), ("jj", 1, NONE), ("kk", 1, NONE), ("ll", 1, NONE),
      ("lly", 1, NONE), ("mm", 1, NONE), ("nn", 1, NONE), ("nny", 1, NONE), ("pp", 1, NONE),
      ("rr", 1, NONE), ("ss", 1, NONE), ("ssz", 1, NONE), ("tt", 1, NONE), ("tty", 1, NONE),
      ("vv", 1, NONE), ("zz", 1, NONE), ("zzs", 1, NONE)
    ]

    fun vEnding e =
      ignore (E.doCmdB (e, fn e =>
        case E.amongSliceB (e, vEndTrie) of
          SOME 1 => (E.sliceFrom (e, "a"); true)
        | SOME 2 => (E.sliceFrom (e, "e"); true)
        | _ => false))

    fun undouble e =
      ignore (E.doCmdB (e, fn e =>
        if E.getC e >= E.getInt (e, 0) andalso
           E.testCmdB (e, fn e => case E.findAmongB (e, dblTrie) of SOME _ => true | NONE => false) then
          (E.setKet (e, E.getC e);
           if E.hopB (e, 1) then (E.setBra (e, E.getC e); E.sliceDel e; true) else false)
        else false))
  in
    fun hungarian (s : string) : string =
      let
        val _ = ownedTrie
        val e = E.newEnv (s, 1, 0, 0)
        val l = E.getL e
        val _ = E.setInt (e, 0, l)
        val _ = E.setC (e, 0)
        val _ = ignore (E.doCmd (e, fn e =>
          if E.inGrouping (e, v) then
            if E.goToNon (e, v) then
              ((case E.findAmong (e, digTrie) of SOME _ => () | NONE => ignore (E.hop (e, 1)));
               E.setInt (e, 0, E.getC e); true)
            else (E.setInt (e, 0, l); true)
          else
            if E.goPast (e, v) then (E.setInt (e, 0, E.getC e); true) else false))
        (* instrumental *)
        val _ = E.toEnd e
        val _ = ignore (inR1 (e, fn e =>
          case E.amongSliceB (e, insTrie) of
            SOME 1 =>
              if E.testCmdB (e, fn e => case E.findAmongB (e, dblTrie) of SOME _ => true | NONE => false) then
                (E.sliceDel e; E.setLb (e, 0); undouble e; true)
              else false
          | _ => false))
        (* case *)
        val _ = E.toEnd e
        val _ = ignore (inR1 (e, fn e =>
          case E.amongSliceB (e, caseTrie) of
            SOME 1 => (E.sliceDel e; E.setLb (e, 0); vEnding e; true)
          | _ => false))
        (* case_special / case_other / plural / owned *)
        val _ = E.toEnd e
        val _ = ignore (inR1 (e, fn e =>
          case E.amongSliceB (e, ownedTrieClean) of
            SOME 1 => (E.sliceDel e; true)
          | SOME 2 => (E.sliceFrom (e, "a"); true)
          | SOME 3 => (E.sliceFrom (e, "e"); true)
          | _ => false))
        val _ = E.toEnd e
        val _ = ignore (inR1 (e, fn e =>
          case E.amongSliceB (e, pluralTrie) of
            SOME 1 => (E.sliceDel e; true)
          | SOME 2 => (E.sliceFrom (e, "a"); true)
          | SOME 3 => (E.sliceFrom (e, "e"); true)
          | _ => false))
      in
        E.finish e
      end
  end

  (* ---- Estonian (Snowball 3.0) ---- *)
  local
    val v = E.inSet [97, 101, 105, 111, 117, 0xE4, 0xF5, 0xF6, 0xFC]
    val caseTrie = E.compileAmongB [
      ("ni", 1, NONE), ("na", 1, NONE), ("st", 1, NONE), ("sse", 1, NONE),
      ("s", 1, NONE), ("lt", 1, NONE), ("l", 1, NONE), ("le", 1, NONE),
      ("ks", 1, NONE), ("ga", 1, NONE), ("ta", 1, NONE), ("de", 1, NONE),
      ("te", 1, NONE), ("d", 1, NONE), ("t", 1, NONE)
    ]
    val verbTrie = E.compileAmongB [
      ("ksin", 1, NONE), ("ksid", 1, NONE), ("ks", 1, NONE), ("ksime", 1, NONE),
      ("ksite", 1, NONE), ("sin", 1, NONE), ("sid", 1, NONE), ("s", 1, NONE),
      ("sime", 1, NONE), ("site", 1, NONE), ("nud", 1, NONE), ("tud", 1, NONE),
      ("dud", 1, NONE), ("ma", 1, NONE), ("mas", 1, NONE), ("mast", 1, NONE),
      ("mata", 1, NONE), ("maks", 1, NONE), ("da", 1, NONE), ("ta", 1, NONE),
      ("des", 1, NONE), ("tes", 1, NONE), ("vat", 1, NONE), ("me", 1, NONE),
      ("te", 1, NONE), ("vad", 1, NONE), ("n", 1, NONE), ("d", 1, NONE), ("b", 1, NONE)
    ]
  in
    fun estonian (s : string) : string =
      let
        val e = E.newEnv (s, 1, 0, 0)
        val l = E.getL e
        val _ = E.setInt (e, 0, l)
        val _ = E.setC (e, 0)
        val _ = ignore (E.doCmd (e, fn e =>
          if E.goPast (e, v) andalso E.goPastNon (e, v) then (E.setInt (e, 0, E.getC e); true) else false))
        val _ = E.toEnd e
        val _ = ignore (inR1 (e, fn e =>
          case E.amongSliceB (e, caseTrie) of
            SOME 1 => (E.sliceDel e; true)
          | _ => false))
        val _ = E.toEnd e
        val _ = ignore (inR1 (e, fn e =>
          case E.amongSliceB (e, verbTrie) of
            SOME 1 => (E.sliceDel e; true)
          | _ => false))
        val _ = E.toEnd e
        val _ = ignore (inR1 (e, fn e =>
          (E.setKet (e, E.getC e);
           if E.outGroupingB (e, v) then
             let
               val c = E.getC e
               val ch = E.charAt (e, c)
             in
               E.setBra (e, c);
               if E.eqListB (e, [ch]) then (E.sliceDel e; true) else false
             end
           else false)))
      in
        E.finish e
      end
  end
end
