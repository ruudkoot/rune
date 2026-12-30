(* Built-in catalog of standard logic and universal algebra signatures (with
   rich mixfix syntax and Unicode aliases), canonical axiom suites, and classic
   finite benchmark algebras (docs/plans/lib/logic.md, M13). *)

(* Implements: THEORIES *)
structure Theories :> THEORIES =
struct
  (* ---- Unicode Operator Aliases (Pure 7-Bit ASCII Source via Utf8.encode) ---- *)

  val uNot : string = Utf8.encode 0x00AC
  val uAnd : string = Utf8.encode 0x2227
  val uOr : string = Utf8.encode 0x2228
  val uXor : string = Utf8.encode 0x2295
  val uImpl : string = Utf8.encode 0x2192
  val uIff : string = Utf8.encode 0x2194
  val uTop : string = Utf8.encode 0x22A4
  val uBot : string = Utf8.encode 0x22A5
  val uForall : string = Utf8.encode 0x2200
  val uExists : string = Utf8.encode 0x2203
  val uBox : string = Utf8.encode 0x25A1
  val uDiamond : string = Utf8.encode 0x25C7
  val uLambda : string = Utf8.encode 0x03BB
  val uTimes : string = Utf8.encode 0x22C5
  val uMinus : string = Utf8.encode 0x2212
  val uEquiv : string = Utf8.encode 0x2261
  val uApp : string = Utf8.encode 0x2218
  val uInvPost : string = Utf8.encode 0x207B ^ Utf8.encode 0x00B9

  (* ---- Small Signature & Term Construction Helpers ---- *)

  fun nullaryUnicodeSpec (tok : string, uTok : string) : Signature.syntax_spec =
    Signature.withUnicode
      ({parts = [Signature.Token tok],
        precedence = 1000,
        assoc = Signature.AssocNone,
        unicodeTokens = NONE},
       [uTok])

  fun addSym
        (s : Signature.t,
         name : string,
         argSorts : Signature.sort_id list,
         resultSort : Signature.sort_id,
         props : Signature.theory_prop list,
         syntax : Signature.syntax_spec option) : Signature.t * Signature.symbol_id =
    Signature.addSymbol
      (s, {name = name, argSorts = argSorts, resultSort = resultSort, props = props, syntax = syntax})

  fun mkUnary (sym : Signature.symbol_id, a : Term.t) : Term.t =
    Term.App (sym, [a])

  fun mkBin (sym : Signature.symbol_id, a : Term.t, b : Term.t) : Term.t =
    Term.App (sym, [a, b])

  fun mkVarT (name : string, sort : Signature.sort_id) : Term.t =
    Term.Var (Term.mkVar (name, sort))

  (* ---- 1. Propositional Logics ---- *)

  val propMinimal : {
        sign : Signature.t,
        encoding : Sat.prop_encoding
      } =
    let
      val (s0, oSort) = Signature.addSort (Signature.empty, "o")
      val (s1, notSym) =
        addSym
          (s0, "not", [oSort], oSort, [],
           SOME (Signature.withUnicode (Signature.prefixSpec ("~", 70), [uNot])))
      val (s2, andSym) =
        addSym
          (s1, "and", [oSort, oSort], oSort, [],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("/\\", 50, Signature.AssocLeft), [uAnd])))
      val (s3, orSym) =
        addSym
          (s2, "or", [oSort, oSort], oSort, [],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("\\/", 40, Signature.AssocLeft), [uOr])))
    in
      {
        sign = s3,
        encoding = {
          sign = s3,
          propSort = oSort,
          topSym = NONE,
          botSym = NONE,
          notSym = notSym,
          andSym = andSym,
          orSym = orSym,
          xorSym = NONE,
          implSym = NONE,
          iffSym = NONE
        }
      }
    end

  val propFull : {
        sign : Signature.t,
        encoding : Sat.prop_encoding
      } =
    let
      val (s0, oSort) = Signature.addSort (Signature.empty, "o")
      val (s1, topSym) =
        addSym (s0, "top", [], oSort, [], SOME (nullaryUnicodeSpec ("top", uTop)))
      val (s2, botSym) =
        addSym (s1, "bot", [], oSort, [], SOME (nullaryUnicodeSpec ("bot", uBot)))
      val (s3, notSym) =
        addSym
          (s2, "not", [oSort], oSort, [],
           SOME (Signature.withUnicode (Signature.prefixSpec ("~", 70), [uNot])))
      val (s4, andSym) =
        addSym
          (s3, "and", [oSort, oSort], oSort, [],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("/\\", 50, Signature.AssocLeft), [uAnd])))
      val (s5, xorSym) =
        addSym
          (s4, "xor", [oSort, oSort], oSort, [],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("(+)", 45, Signature.AssocLeft), [uXor])))
      val (s6, orSym) =
        addSym
          (s5, "or", [oSort, oSort], oSort, [],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("\\/", 40, Signature.AssocLeft), [uOr])))
      val (s7, implSym) =
        addSym
          (s6, "implies", [oSort, oSort], oSort, [],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("->", 30, Signature.AssocRight), [uImpl])))
      val (s8, iffSym) =
        addSym
          (s7, "iff", [oSort, oSort], oSort, [],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("<->", 20, Signature.AssocNone), [uIff])))
      val (s9, _) =
        addSym
          (s8, "ite", [oSort, oSort, oSort], oSort, [],
           SOME {
             parts = [
               Signature.Token "if", Signature.Hole,
               Signature.Token "then", Signature.Hole,
               Signature.Token "else", Signature.Hole
             ],
             precedence = 10,
             assoc = Signature.AssocNone,
             unicodeTokens = NONE
           })
    in
      {
        sign = s9,
        encoding = {
          sign = s9,
          propSort = oSort,
          topSym = SOME topSym,
          botSym = SOME botSym,
          notSym = notSym,
          andSym = andSym,
          orSym = orSym,
          xorSym = SOME xorSym,
          implSym = SOME implSym,
          iffSym = SOME iffSym
        }
      }
    end

  (* ---- 2. First-Order Logic (With and Without Built-In Equality) ---- *)

  fun buildFolBase () =
    let
      val (fo0, iSort) = Signature.addSort (Signature.empty, "i")
      val (fo1, oSort) = Signature.addSort (fo0, "o")
      val hs0 = HoTerm.fromFoSig fo1
      val tyI = HoTerm.Base iSort
      val tyO = HoTerm.Base oSort
      val tyOO = HoTerm.Arrow (tyO, tyO)
      val tyOOO = HoTerm.mkArrow ([tyO, tyO], tyO)
      val tyQuantI = HoTerm.Arrow (HoTerm.Arrow (tyI, tyO), tyO)

      val (hs1, topSym) = HoTerm.addConst (hs0, {
        name = "top", ty = tyO,
        syntax = SOME (nullaryUnicodeSpec ("top", uTop)),
        binder = NONE
      })
      val (hs2, botSym) = HoTerm.addConst (hs1, {
        name = "bot", ty = tyO,
        syntax = SOME (nullaryUnicodeSpec ("bot", uBot)),
        binder = NONE
      })
      val (hs3, notSym) = HoTerm.addConst (hs2, {
        name = "not", ty = tyOO,
        syntax = SOME (Signature.withUnicode (Signature.prefixSpec ("~", 70), [uNot])),
        binder = NONE
      })
      val (hs4, andSym) = HoTerm.addConst (hs3, {
        name = "and", ty = tyOOO,
        syntax = SOME (Signature.withUnicode
                         (Signature.infixSpec ("/\\", 50, Signature.AssocLeft), [uAnd])),
        binder = NONE
      })
      val (hs5, orSym) = HoTerm.addConst (hs4, {
        name = "or", ty = tyOOO,
        syntax = SOME (Signature.withUnicode
                         (Signature.infixSpec ("\\/", 40, Signature.AssocLeft), [uOr])),
        binder = NONE
      })
      val (hs6, implSym) = HoTerm.addConst (hs5, {
        name = "implies", ty = tyOOO,
        syntax = SOME (Signature.withUnicode
                         (Signature.infixSpec ("->", 30, Signature.AssocRight), [uImpl])),
        binder = NONE
      })
      val (hs7, iffSym) = HoTerm.addConst (hs6, {
        name = "iff", ty = tyOOO,
        syntax = SOME (Signature.withUnicode
                         (Signature.infixSpec ("<->", 20, Signature.AssocNone), [uIff])),
        binder = NONE
      })
      val (hs8, forallSym) = HoTerm.addConst (hs7, {
        name = "forall", ty = tyQuantI,
        syntax = NONE,
        binder = SOME {
          keyword = "forall",
          unicodeKeyword = SOME uForall,
          separator = ".",
          precedence = 10
        }
      })
      val (hs9, existsSym) = HoTerm.addConst (hs8, {
        name = "exists", ty = tyQuantI,
        syntax = NONE,
        binder = SOME {
          keyword = "exists",
          unicodeKeyword = SOME uExists,
          separator = ".",
          precedence = 10
        }
      })
    in
      {
        hoSig = hs9,
        indSort = iSort,
        propSort = oSort,
        topSym = topSym,
        botSym = botSym,
        notSym = notSym,
        andSym = andSym,
        orSym = orSym,
        implSym = implSym,
        iffSym = iffSym,
        forallSym = forallSym,
        existsSym = existsSym
      }
    end

  val folNoEq : {
        hoSig : HoTerm.ho_sig,
        encoding : Fol.ho_fol_encoding
      } =
    let
      val b = buildFolBase ()
    in
      {
        hoSig = #hoSig b,
        encoding = {
          hoSig = #hoSig b,
          propSort = #propSort b,
          topSym = #topSym b,
          botSym = #botSym b,
          notSym = #notSym b,
          andSym = #andSym b,
          orSym = #orSym b,
          implSym = #implSym b,
          iffSym = #iffSym b,
          forallSyms = [(#indSort b, #forallSym b)],
          existsSyms = [(#indSort b, #existsSym b)],
          eqSyms = []
        }
      }
    end

  val folEq : {
        hoSig : HoTerm.ho_sig,
        encoding : Fol.ho_fol_encoding
      } =
    let
      val b = buildFolBase ()
      val tyI = HoTerm.Base (#indSort b)
      val tyO = HoTerm.Base (#propSort b)
      val (hsEq, eqSym) = HoTerm.addConst (#hoSig b, {
        name = "eq",
        ty = HoTerm.mkArrow ([tyI, tyI], tyO),
        syntax = SOME (Signature.infixSpec ("=", 75, Signature.AssocNone)),
        binder = NONE
      })
    in
      {
        hoSig = hsEq,
        encoding = {
          hoSig = hsEq,
          propSort = #propSort b,
          topSym = #topSym b,
          botSym = #botSym b,
          notSym = #notSym b,
          andSym = #andSym b,
          orSym = #orSym b,
          implSym = #implSym b,
          iffSym = #iffSym b,
          forallSyms = [(#indSort b, #forallSym b)],
          existsSyms = [(#indSort b, #existsSym b)],
          eqSyms = [(#indSort b, eqSym)]
        }
      }
    end

  (* ---- 3. Modal Logics (Mono-Modal and Multi-Modal) ---- *)

  fun buildModalPropBase () =
    let
      val (s0, oSort) = Signature.addSort (Signature.empty, "o")
      val (s1, topSym) =
        addSym (s0, "top", [], oSort, [], SOME (nullaryUnicodeSpec ("top", uTop)))
      val (s2, botSym) =
        addSym (s1, "bot", [], oSort, [], SOME (nullaryUnicodeSpec ("bot", uBot)))
      val (s3, notSym) =
        addSym
          (s2, "not", [oSort], oSort, [],
           SOME (Signature.withUnicode (Signature.prefixSpec ("~", 70), [uNot])))
      val (s4, andSym) =
        addSym
          (s3, "and", [oSort, oSort], oSort, [],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("/\\", 50, Signature.AssocLeft), [uAnd])))
      val (s5, orSym) =
        addSym
          (s4, "or", [oSort, oSort], oSort, [],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("\\/", 40, Signature.AssocLeft), [uOr])))
      val (s6, implSym) =
        addSym
          (s5, "implies", [oSort, oSort], oSort, [],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("->", 30, Signature.AssocRight), [uImpl])))
      val (s7, iffSym) =
        addSym
          (s6, "iff", [oSort, oSort], oSort, [],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("<->", 20, Signature.AssocNone), [uIff])))
    in
      {
        sign = s7,
        propSort = oSort,
        topSym = topSym,
        botSym = botSym,
        notSym = notSym,
        andSym = andSym,
        orSym = orSym,
        implSym = implSym,
        iffSym = iffSym
      }
    end

  val modalMono : {
        sign : Signature.t,
        encoding : Modal.modal_encoding
      } =
    let
      val b = buildModalPropBase ()
      val oSort = #propSort b
      val (s1, boxSym) =
        addSym
          (#sign b, "box", [oSort], oSort, [],
           SOME (Signature.withUnicode (Signature.prefixSpec ("[]", 70), [uBox])))
      val (s2, diamondSym) =
        addSym
          (s1, "diamond", [oSort], oSort, [],
           SOME (Signature.withUnicode (Signature.prefixSpec ("<>", 70), [uDiamond])))
    in
      {
        sign = s2,
        encoding = {
          sign = s2,
          propSort = oSort,
          topSym = SOME (#topSym b),
          botSym = SOME (#botSym b),
          notSym = #notSym b,
          andSym = #andSym b,
          orSym = #orSym b,
          implSym = SOME (#implSym b),
          iffSym = SOME (#iffSym b),
          boxSyms = [("", boxSym)],
          diamondSyms = [("", diamondSym)]
        }
      }
    end

  fun hasWhitespace (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then false
        else if Char.isSpace (String.sub (s, i)) then true
        else loop (i + 1)
    in
      loop 0
    end

  fun modalMulti (agents : string list) : {
        sign : Signature.t,
        encoding : Modal.modal_encoding
      } =
    if List.null agents then
      raise Signature.LogicError "Theories.modalMulti: agent list must be non-empty"
    else
      let
        fun checkAgents ([], _ : StringSet.set) = ()
          | checkAgents (a :: rest, seen) =
              if a = "" then
                raise Signature.LogicError "Theories.modalMulti: agent name must be non-empty"
              else if hasWhitespace a then
                raise Signature.LogicError
                  ("Theories.modalMulti: agent name \"" ^ a ^ "\" must not contain whitespace")
              else if StringSet.member (seen, a) then
                raise Signature.LogicError
                  ("Theories.modalMulti: duplicate agent \"" ^ a ^ "\"")
              else
                checkAgents (rest, StringSet.add (seen, a))

        val () = checkAgents (agents, StringSet.empty)
        val b = buildModalPropBase ()
        val oSort = #propSort b

        fun addAgent (a : string, (s, revBoxes, revDias)) =
          let
            val (s1, bSym) =
              addSym
                (s, "box_" ^ a, [oSort], oSort, [],
                 SOME (Signature.withUnicode
                         (Signature.prefixSpec ("[" ^ a ^ "]", 70), [uBox ^ "_" ^ a])))
            val (s2, dSym) =
              addSym
                (s1, "diamond_" ^ a, [oSort], oSort, [],
                 SOME (Signature.withUnicode
                         (Signature.prefixSpec ("<" ^ a ^ ">", 70), [uDiamond ^ "_" ^ a])))
          in
            (s2, (a, bSym) :: revBoxes, (a, dSym) :: revDias)
          end

        val (sFinal, revBoxes, revDias) = List.foldl addAgent (#sign b, [], []) agents
      in
        {
          sign = sFinal,
          encoding = {
            sign = sFinal,
            propSort = oSort,
            topSym = SOME (#topSym b),
            botSym = SOME (#botSym b),
            notSym = #notSym b,
            andSym = #andSym b,
            orSym = #orSym b,
            implSym = SOME (#implSym b),
            iffSym = SOME (#iffSym b),
            boxSyms = List.rev revBoxes,
            diamondSyms = List.rev revDias
          }
        }
      end

  (* ---- 4. Higher-Order Logic & Lambda Calculi ---- *)

  val hol : {
        hoSig : HoTerm.ho_sig,
        propSort : Signature.sort_id,
        indSort : Signature.sort_id
      } =
    let
      val (fo0, iSort) = Signature.addSort (Signature.empty, "i")
      val (fo1, oSort) = Signature.addSort (fo0, "o")
      val hs0 = HoTerm.fromFoSig fo1
      val tyI = HoTerm.Base iSort
      val tyO = HoTerm.Base oSort
      val tyOO = HoTerm.Arrow (tyO, tyO)
      val tyOOO = HoTerm.mkArrow ([tyO, tyO], tyO)
      val tyQuantI = HoTerm.Arrow (HoTerm.Arrow (tyI, tyO), tyO)
      val tyQuantO = HoTerm.Arrow (HoTerm.Arrow (tyO, tyO), tyO)

      val (hs1, _) = HoTerm.addConst (hs0, {
        name = "top", ty = tyO,
        syntax = SOME (nullaryUnicodeSpec ("top", uTop)),
        binder = NONE
      })
      val (hs2, _) = HoTerm.addConst (hs1, {
        name = "bot", ty = tyO,
        syntax = SOME (nullaryUnicodeSpec ("bot", uBot)),
        binder = NONE
      })
      val (hs3, _) = HoTerm.addConst (hs2, {
        name = "not", ty = tyOO,
        syntax = SOME (Signature.withUnicode (Signature.prefixSpec ("~", 70), [uNot])),
        binder = NONE
      })
      val (hs4, _) = HoTerm.addConst (hs3, {
        name = "and", ty = tyOOO,
        syntax = SOME (Signature.withUnicode
                         (Signature.infixSpec ("/\\", 50, Signature.AssocLeft), [uAnd])),
        binder = NONE
      })
      val (hs5, _) = HoTerm.addConst (hs4, {
        name = "or", ty = tyOOO,
        syntax = SOME (Signature.withUnicode
                         (Signature.infixSpec ("\\/", 40, Signature.AssocLeft), [uOr])),
        binder = NONE
      })
      val (hs6, _) = HoTerm.addConst (hs5, {
        name = "implies", ty = tyOOO,
        syntax = SOME (Signature.withUnicode
                         (Signature.infixSpec ("->", 30, Signature.AssocRight), [uImpl])),
        binder = NONE
      })
      val (hs7, _) = HoTerm.addConst (hs6, {
        name = "iff", ty = tyOOO,
        syntax = SOME (Signature.withUnicode
                         (Signature.infixSpec ("<->", 20, Signature.AssocNone), [uIff])),
        binder = NONE
      })
      val (hs8, _) = HoTerm.addConst (hs7, {
        name = "eq_i", ty = HoTerm.mkArrow ([tyI, tyI], tyO),
        syntax = SOME (Signature.infixSpec ("=", 75, Signature.AssocNone)),
        binder = NONE
      })
      val (hs9, _) = HoTerm.addConst (hs8, {
        name = "eq_o", ty = tyOOO,
        syntax = SOME (Signature.withUnicode
                         (Signature.infixSpec ("==", 75, Signature.AssocNone), [uEquiv])),
        binder = NONE
      })
      val (hs10, _) = HoTerm.addConst (hs9, {
        name = "forall_i", ty = tyQuantI,
        syntax = NONE,
        binder = SOME {
          keyword = "forall",
          unicodeKeyword = SOME uForall,
          separator = ".",
          precedence = 10
        }
      })
      val (hs11, _) = HoTerm.addConst (hs10, {
        name = "exists_i", ty = tyQuantI,
        syntax = NONE,
        binder = SOME {
          keyword = "exists",
          unicodeKeyword = SOME uExists,
          separator = ".",
          precedence = 10
        }
      })
      val (hs12, _) = HoTerm.addConst (hs11, {
        name = "forall_o", ty = tyQuantO,
        syntax = NONE,
        binder = SOME {
          keyword = "forall_o",
          unicodeKeyword = SOME (uForall ^ "_o"),
          separator = ".",
          precedence = 10
        }
      })
      val (hs13, _) = HoTerm.addConst (hs12, {
        name = "exists_o", ty = tyQuantO,
        syntax = NONE,
        binder = SOME {
          keyword = "exists_o",
          unicodeKeyword = SOME (uExists ^ "_o"),
          separator = ".",
          precedence = 10
        }
      })
    in
      {hoSig = hs13, propSort = oSort, indSort = iSort}
    end

  val untypedLambda : {
        hoSig : HoTerm.ho_sig,
        univSort : Signature.sort_id
      } =
    let
      val (fo0, uSort) = Signature.addSort (Signature.empty, "u")
      val hs0 = HoTerm.fromFoSig fo0
      val tyU = HoTerm.Base uSort
      val (hs1, _) = HoTerm.addConst (hs0, {
        name = "app",
        ty = HoTerm.mkArrow ([tyU, tyU], tyU),
        syntax = SOME (Signature.withUnicode
                         (Signature.infixSpec ("@", 60, Signature.AssocLeft), [uApp])),
        binder = NONE
      })
      val (hs2, _) = HoTerm.addConst (hs1, {
        name = "lam",
        ty = HoTerm.Arrow (HoTerm.Arrow (tyU, tyU), tyU),
        syntax = NONE,
        binder = SOME {
          keyword = "lam",
          unicodeKeyword = SOME (uLambda ^ "_u"),
          separator = ".",
          precedence = 10
        }
      })
    in
      {hoSig = hs2, univSort = uSort}
    end

  val simplyTypedLambda : {
        hoSig : HoTerm.ho_sig,
        sortA : Signature.sort_id,
        sortB : Signature.sort_id,
        sortC : Signature.sort_id
      } =
    let
      val (fo0, sortA) = Signature.addSort (Signature.empty, "a")
      val (fo1, sortB) = Signature.addSort (fo0, "b")
      val (fo2, sortC) = Signature.addSort (fo1, "c")
    in
      {
        hoSig = HoTerm.fromFoSig fo2,
        sortA = sortA,
        sortB = sortB,
        sortC = sortC
      }
    end

  val skiCombinators : {
        sign : Signature.t,
        axioms : (string * Term.equation) list
      } =
    let
      val (s0, uSort) = Signature.addSort (Signature.empty, "u")
      val (s1, sSym) = addSym (s0, "S", [], uSort, [], NONE)
      val (s2, kSym) = addSym (s1, "K", [], uSort, [], NONE)
      val (s3, iSym) = addSym (s2, "I", [], uSort, [], NONE)
      val (s4, appSym) =
        addSym
          (s3, "app", [uSort, uSort], uSort, [],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("@", 60, Signature.AssocLeft), [uApp])))
      val x = mkVarT ("x", uSort)
      val y = mkVarT ("y", uSort)
      val z = mkVarT ("z", uSort)
      val cS = Term.mkConst sSym
      val cK = Term.mkConst kSym
      val cI = Term.mkConst iSym
      fun ap (a, b) = mkBin (appSym, a, b)
    in
      {
        sign = s4,
        axioms = [
          ("I", (ap (cI, x), x)),
          ("K", (ap (ap (cK, x), y), x)),
          ("S", (ap (ap (ap (cS, x), y), z), ap (ap (x, z), ap (y, z))))
        ]
      }
    end

  (* ---- 5. Algebraic Equational Theories ---- *)

  val semigroup : {
        sign : Signature.t,
        axioms : (string * Term.equation) list
      } =
    let
      val (s0, gSort) = Signature.addSort (Signature.empty, "g")
      val (s1, mulSym) =
        addSym
          (s0, "*", [gSort, gSort], gSort, [Signature.Associative],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("*", 60, Signature.AssocLeft), [uTimes])))
      val x = mkVarT ("x", gSort)
      val y = mkVarT ("y", gSort)
      val z = mkVarT ("z", gSort)
      fun mul (a, b) = mkBin (mulSym, a, b)
    in
      {
        sign = s1,
        axioms = [
          ("assoc", (mul (mul (x, y), z), mul (x, mul (y, z))))
        ]
      }
    end

  val monoid : {
        sign : Signature.t,
        axioms : (string * Term.equation) list
      } =
    let
      val (s0, gSort) = Signature.addSort (Signature.empty, "g")
      val (s1, oneSym) = addSym (s0, "1", [], gSort, [], NONE)
      val (s2, mulSym) =
        addSym
          (s1, "*", [gSort, gSort], gSort,
           [Signature.Associative, Signature.Identity oneSym],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("*", 60, Signature.AssocLeft), [uTimes])))
      val x = mkVarT ("x", gSort)
      val y = mkVarT ("y", gSort)
      val z = mkVarT ("z", gSort)
      val c1 = Term.mkConst oneSym
      fun mul (a, b) = mkBin (mulSym, a, b)
    in
      {
        sign = s2,
        axioms = [
          ("assoc", (mul (mul (x, y), z), mul (x, mul (y, z)))),
          ("left_id", (mul (c1, x), x)),
          ("right_id", (mul (x, c1), x))
        ]
      }
    end

  val group : {
        sign : Signature.t,
        axioms : (string * Term.equation) list
      } =
    let
      val (s0, gSort) = Signature.addSort (Signature.empty, "g")
      val (s1, oneSym) = addSym (s0, "1", [], gSort, [], NONE)
      val (s2, invSym) =
        addSym
          (s1, "inv", [gSort], gSort, [],
           SOME (Signature.withUnicode (Signature.postfixSpec ("'", 70), [uInvPost])))
      (* Intentionally free of Associative theory_prop so classic Knuth-Bendix
         and Huet completion derive the canonical 10-rule group TRS directly. *)
      val (s3, mulSym) =
        addSym
          (s2, "*", [gSort, gSort], gSort, [],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("*", 60, Signature.AssocLeft), [uTimes])))
      val x = mkVarT ("x", gSort)
      val y = mkVarT ("y", gSort)
      val z = mkVarT ("z", gSort)
      val c1 = Term.mkConst oneSym
      fun mul (a, b) = mkBin (mulSym, a, b)
      fun inv a = mkUnary (invSym, a)
    in
      {
        sign = s3,
        axioms = [
          ("assoc", (mul (mul (x, y), z), mul (x, mul (y, z)))),
          ("left_id", (mul (c1, x), x)),
          ("left_inv", (mul (inv x, x), c1))
        ]
      }
    end

  val abelianGroup : {
        sign : Signature.t,
        axioms : (string * Term.equation) list
      } =
    let
      val (s0, gSort) = Signature.addSort (Signature.empty, "g")
      val (s1, zeroSym) = addSym (s0, "0", [], gSort, [], NONE)
      val (s2, negSym) =
        addSym
          (s1, "-", [gSort], gSort, [],
           SOME (Signature.withUnicode (Signature.prefixSpec ("-", 70), [uMinus])))
      val (s3, addSym0) =
        addSym
          (s2, "+", [gSort, gSort], gSort,
           [Signature.Associative, Signature.Commutative, Signature.Identity zeroSym],
           SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft)))
      val x = mkVarT ("x", gSort)
      val y = mkVarT ("y", gSort)
      val z = mkVarT ("z", gSort)
      val c0 = Term.mkConst zeroSym
      fun add (a, b) = mkBin (addSym0, a, b)
      fun neg a = mkUnary (negSym, a)
    in
      {
        sign = s3,
        axioms = [
          ("assoc", (add (add (x, y), z), add (x, add (y, z)))),
          ("comm", (add (x, y), add (y, x))),
          ("left_id", (add (c0, x), x)),
          ("left_inv", (add (neg x, x), c0))
        ]
      }
    end

  fun buildRingBase (commMul : bool) =
    let
      val (s0, rSort) = Signature.addSort (Signature.empty, "r")
      val (s1, zeroSym) = addSym (s0, "0", [], rSort, [], NONE)
      val (s2, oneSym) = addSym (s1, "1", [], rSort, [], NONE)
      val (s3, negSym) =
        addSym
          (s2, "-", [rSort], rSort, [],
           SOME (Signature.withUnicode (Signature.prefixSpec ("-", 70), [uMinus])))
      val (s4, addSym0) =
        addSym
          (s3, "+", [rSort, rSort], rSort,
           [Signature.Associative, Signature.Commutative, Signature.Identity zeroSym],
           SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft)))
      val mulProps =
        if commMul then
          [Signature.Associative, Signature.Commutative, Signature.Identity oneSym]
        else
          [Signature.Associative, Signature.Identity oneSym]
      val (s5, mulSym) =
        addSym
          (s4, "*", [rSort, rSort], rSort, mulProps,
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("*", 60, Signature.AssocLeft), [uTimes])))
      val x = mkVarT ("x", rSort)
      val y = mkVarT ("y", rSort)
      val z = mkVarT ("z", rSort)
      val c0 = Term.mkConst zeroSym
      val c1 = Term.mkConst oneSym
      fun add (a, b) = mkBin (addSym0, a, b)
      fun mul (a, b) = mkBin (mulSym, a, b)
      fun neg a = mkUnary (negSym, a)
      val baseAxioms = [
        ("add_assoc", (add (add (x, y), z), add (x, add (y, z)))),
        ("add_comm", (add (x, y), add (y, x))),
        ("add_id", (add (c0, x), x)),
        ("add_inv", (add (neg x, x), c0)),
        ("mul_assoc", (mul (mul (x, y), z), mul (x, mul (y, z)))),
        ("mul_left_id", (mul (c1, x), x)),
        ("mul_right_id", (mul (x, c1), x)),
        ("left_distrib", (mul (x, add (y, z)), add (mul (x, y), mul (x, z)))),
        ("right_distrib", (mul (add (x, y), z), add (mul (x, z), mul (y, z))))
      ]
      val axioms =
        if commMul then baseAxioms @ [("mul_comm", (mul (x, y), mul (y, x)))]
        else baseAxioms
    in
      {sign = s5, axioms = axioms}
    end

  val ring : {
        sign : Signature.t,
        axioms : (string * Term.equation) list
      } = buildRingBase false

  val commutativeRing : {
        sign : Signature.t,
        axioms : (string * Term.equation) list
      } = buildRingBase true

  val booleanRing : {
        sign : Signature.t,
        xorSym : Signature.symbol_id,
        andSym : Signature.symbol_id,
        zeroSym : Signature.symbol_id,
        oneSym : Signature.symbol_id,
        axioms : (string * Term.equation) list
      } =
    let
      val (s0, bSort) = Signature.addSort (Signature.empty, "b")
      val (s1, zeroSym) = addSym (s0, "0", [], bSort, [], NONE)
      val (s2, oneSym) = addSym (s1, "1", [], bSort, [], NONE)
      val (s3, xorSym) =
        addSym
          (s2, "+", [bSort, bSort], bSort,
           [Signature.Associative, Signature.Commutative, Signature.Identity zeroSym],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("+", 50, Signature.AssocLeft), [uXor])))
      val (s4, andSym) =
        addSym
          (s3, "*", [bSort, bSort], bSort,
           [Signature.Associative, Signature.Commutative,
            Signature.Identity oneSym, Signature.Idempotent],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("*", 60, Signature.AssocLeft), [uTimes])))
      val x = mkVarT ("x", bSort)
      val y = mkVarT ("y", bSort)
      val z = mkVarT ("z", bSort)
      val c0 = Term.mkConst zeroSym
      val c1 = Term.mkConst oneSym
      fun bxor (a, b) = mkBin (xorSym, a, b)
      fun band (a, b) = mkBin (andSym, a, b)
    in
      {
        sign = s4,
        xorSym = xorSym,
        andSym = andSym,
        zeroSym = zeroSym,
        oneSym = oneSym,
        axioms = [
          ("xor_assoc", (bxor (bxor (x, y), z), bxor (x, bxor (y, z)))),
          ("xor_comm", (bxor (x, y), bxor (y, x))),
          ("xor_id", (bxor (c0, x), x)),
          ("xor_nilpotent", (bxor (x, x), c0)),
          ("and_assoc", (band (band (x, y), z), band (x, band (y, z)))),
          ("and_comm", (band (x, y), band (y, x))),
          ("and_id", (band (c1, x), x)),
          ("and_idem", (band (x, x), x)),
          ("distrib", (band (x, bxor (y, z)), bxor (band (x, y), band (x, z))))
        ]
      }
    end

  fun buildBoundedLatticeBase (sortName : string) =
    let
      val (s0, lSort) = Signature.addSort (Signature.empty, sortName)
      val (s1, zeroSym) =
        addSym (s0, "0", [], lSort, [], SOME (nullaryUnicodeSpec ("0", uBot)))
      val (s2, oneSym) =
        addSym (s1, "1", [], lSort, [], SOME (nullaryUnicodeSpec ("1", uTop)))
      val (s3, meetSym) =
        addSym
          (s2, "/\\", [lSort, lSort], lSort,
           [Signature.Associative, Signature.Commutative,
            Signature.Idempotent, Signature.Identity oneSym],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("/\\", 50, Signature.AssocLeft), [uAnd])))
      val (s4, joinSym) =
        addSym
          (s3, "\\/", [lSort, lSort], lSort,
           [Signature.Associative, Signature.Commutative,
            Signature.Idempotent, Signature.Identity zeroSym],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("\\/", 40, Signature.AssocLeft), [uOr])))
      val x = mkVarT ("x", lSort)
      val y = mkVarT ("y", lSort)
      val z = mkVarT ("z", lSort)
      val c0 = Term.mkConst zeroSym
      val c1 = Term.mkConst oneSym
      fun meet (a, b) = mkBin (meetSym, a, b)
      fun join (a, b) = mkBin (joinSym, a, b)
      val axioms = [
        ("meet_assoc", (meet (meet (x, y), z), meet (x, meet (y, z)))),
        ("meet_comm", (meet (x, y), meet (y, x))),
        ("meet_idem", (meet (x, x), x)),
        ("join_assoc", (join (join (x, y), z), join (x, join (y, z)))),
        ("join_comm", (join (x, y), join (y, x))),
        ("join_idem", (join (x, x), x)),
        ("absorb_meet_join", (meet (x, join (x, y)), x)),
        ("absorb_join_meet", (join (x, meet (x, y)), x)),
        ("top_bound", (meet (x, c1), x)),
        ("bot_bound", (join (x, c0), x))
      ]
    in
      {
        sign = s4,
        sort = lSort,
        zeroSym = zeroSym,
        oneSym = oneSym,
        meetSym = meetSym,
        joinSym = joinSym,
        axioms = axioms
      }
    end

  val lattice : {
        sign : Signature.t,
        axioms : (string * Term.equation) list
      } =
    let
      val b = buildBoundedLatticeBase "l"
    in
      {sign = #sign b, axioms = #axioms b}
    end

  val heytingAlgebra : {
        sign : Signature.t,
        axioms : (string * Term.equation) list
      } =
    let
      val b = buildBoundedLatticeBase "h"
      val hSort = #sort b
      val (sFinal, implSym) =
        addSym
          (#sign b, "->", [hSort, hSort], hSort, [],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("->", 30, Signature.AssocRight), [uImpl])))
      val x = mkVarT ("x", hSort)
      val y = mkVarT ("y", hSort)
      val z = mkVarT ("z", hSort)
      val c1 = Term.mkConst (#oneSym b)
      fun meet (a, c) = mkBin (#meetSym b, a, c)
      fun imp (a, c) = mkBin (implSym, a, c)
      val heytingAxioms = [
        ("heyting_refl", (imp (x, x), c1)),
        ("heyting_mp", (meet (x, imp (x, y)), meet (x, y))),
        ("heyting_weak", (meet (y, imp (x, y)), y)),
        ("heyting_dist", (imp (x, meet (y, z)), meet (imp (x, y), imp (x, z))))
      ]
    in
      {sign = sFinal, axioms = #axioms b @ heytingAxioms}
    end

  val booleanAlgebra : {
        sign : Signature.t,
        axioms : (string * Term.equation) list
      } =
    let
      val (s0, bSort) = Signature.addSort (Signature.empty, "b")
      val (s1, zeroSym) =
        addSym (s0, "0", [], bSort, [], SOME (nullaryUnicodeSpec ("0", uBot)))
      val (s2, oneSym) =
        addSym (s1, "1", [], bSort, [], SOME (nullaryUnicodeSpec ("1", uTop)))
      val (s3, notSym) =
        addSym
          (s2, "~", [bSort], bSort, [],
           SOME (Signature.withUnicode (Signature.prefixSpec ("~", 70), [uNot])))
      val (s4, meetSym) =
        addSym
          (s3, "/\\", [bSort, bSort], bSort,
           [Signature.Associative, Signature.Commutative,
            Signature.Idempotent, Signature.Identity oneSym],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("/\\", 50, Signature.AssocLeft), [uAnd])))
      val (s5, joinSym) =
        addSym
          (s4, "\\/", [bSort, bSort], bSort,
           [Signature.Associative, Signature.Commutative,
            Signature.Idempotent, Signature.Identity zeroSym],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("\\/", 40, Signature.AssocLeft), [uOr])))
      val x = mkVarT ("x", bSort)
      val y = mkVarT ("y", bSort)
      val z = mkVarT ("z", bSort)
      val c0 = Term.mkConst zeroSym
      val c1 = Term.mkConst oneSym
      fun meet (a, b) = mkBin (meetSym, a, b)
      fun join (a, b) = mkBin (joinSym, a, b)
      fun comp a = mkUnary (notSym, a)
    in
      {
        sign = s5,
        axioms = [
          ("meet_comm", (meet (x, y), meet (y, x))),
          ("join_comm", (join (x, y), join (y, x))),
          ("meet_assoc", (meet (meet (x, y), z), meet (x, meet (y, z)))),
          ("join_assoc", (join (join (x, y), z), join (x, join (y, z)))),
          ("meet_id", (meet (x, c1), x)),
          ("join_id", (join (x, c0), x)),
          ("distrib_meet", (meet (x, join (y, z)), join (meet (x, y), meet (x, z)))),
          ("distrib_join", (join (x, meet (y, z)), meet (join (x, y), join (x, z)))),
          ("comp_meet", (meet (x, comp x), c0)),
          ("comp_join", (join (x, comp x), c1))
        ]
      }
    end

  (* ---- 6. Non-Equational Theory: Fields (FOL With Equality, D9) ---- *)

  val field : {
        sign : Signature.t,
        folAxioms : (string * Fol.formula) list
      } =
    let
      val (s0, kSort) = Signature.addSort (Signature.empty, "k")
      val (s1, zeroSym) = addSym (s0, "0", [], kSort, [], NONE)
      val (s2, oneSym) = addSym (s1, "1", [], kSort, [], NONE)
      val (s3, negSym) =
        addSym
          (s2, "-", [kSort], kSort, [],
           SOME (Signature.withUnicode (Signature.prefixSpec ("-", 70), [uMinus])))
      val (s4, invSym) =
        addSym
          (s3, "inv", [kSort], kSort, [],
           SOME (Signature.withUnicode (Signature.postfixSpec ("'", 70), [uInvPost])))
      val (s5, addSym0) =
        addSym
          (s4, "+", [kSort, kSort], kSort,
           [Signature.Associative, Signature.Commutative, Signature.Identity zeroSym],
           SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft)))
      val (s6, mulSym) =
        addSym
          (s5, "*", [kSort, kSort], kSort,
           [Signature.Associative, Signature.Commutative, Signature.Identity oneSym],
           SOME (Signature.withUnicode
                   (Signature.infixSpec ("*", 60, Signature.AssocLeft), [uTimes])))

      val vx = Term.mkVar ("x", kSort)
      val vy = Term.mkVar ("y", kSort)
      val vz = Term.mkVar ("z", kSort)
      val x = Term.Var vx
      val y = Term.Var vy
      val z = Term.Var vz
      val c0 = Term.mkConst zeroSym
      val c1 = Term.mkConst oneSym
      fun add (a, b) = mkBin (addSym0, a, b)
      fun mul (a, b) = mkBin (mulSym, a, b)
      fun neg a = mkUnary (negSym, a)
      fun inv a = mkUnary (invSym, a)
      fun eqF (a, b) = Fol.FAtom (Fol.Eq (a, b))
      fun fa1 (v, f) = Fol.FForall (v, f)
      fun fa2 (u, v, f) = Fol.FForall (u, Fol.FForall (v, f))
      fun fa3 (u, v, w, f) = Fol.FForall (u, Fol.FForall (v, Fol.FForall (w, f)))
    in
      {
        sign = s6,
        folAxioms = [
          ("add_assoc", fa3 (vx, vy, vz, eqF (add (add (x, y), z), add (x, add (y, z))))),
          ("add_comm", fa2 (vx, vy, eqF (add (x, y), add (y, x)))),
          ("add_id", fa1 (vx, eqF (add (c0, x), x))),
          ("add_inv", fa1 (vx, eqF (add (neg x, x), c0))),
          ("mul_assoc", fa3 (vx, vy, vz, eqF (mul (mul (x, y), z), mul (x, mul (y, z))))),
          ("mul_comm", fa2 (vx, vy, eqF (mul (x, y), mul (y, x)))),
          ("mul_id", fa1 (vx, eqF (mul (c1, x), x))),
          ("distrib", fa3 (vx, vy, vz, eqF (mul (x, add (y, z)), add (mul (x, y), mul (x, z))))),
          ("nontrivial", Fol.FNot (eqF (c0, c1))),
          ("mul_inv", fa1 (vx, Fol.FImpl (Fol.FNot (eqF (x, c0)), eqF (mul (x, inv x), c1))))
        ]
      }
    end

  (* ---- 7. Classic Finite Benchmark Algebras ---- *)

  val kleinFourGroup : UniversalAlgebra.finite_algebra =
    let
      val s = #sign group
      val gSort = Signature.requireSort (s, "g")
      val oneSym = Signature.requireSymbol (s, "1")
      val invSym = Signature.requireSymbol (s, "inv")
      val mulSym = Signature.requireSymbol (s, "*")
    in
      UniversalAlgebra.makeFiniteAlgebra {
        name = "KleinFourGroup(V4)",
        sign = s,
        carriers = [(gSort, Vector.fromList ["e", "a", "b", "c"])],
        operations = [
          (oneSym, fn [] => 0
                    | _ => raise Signature.LogicError "Theories.kleinFourGroup: bad 1 arity"),
          (invSym, fn [x] => x
                    | _ => raise Signature.LogicError "Theories.kleinFourGroup: bad inv arity"),
          (mulSym, fn [x, y] => Word.toInt (Word.xorb (Word.fromInt x, Word.fromInt y))
                    | _ => raise Signature.LogicError "Theories.kleinFourGroup: bad * arity")
        ]
      }
    end

  val symmetricGroupS3 : UniversalAlgebra.finite_algebra =
    let
      val s = #sign group
      val gSort = Signature.requireSort (s, "g")
      val oneSym = Signature.requireSymbol (s, "1")
      val invSym = Signature.requireSymbol (s, "inv")
      val mulSym = Signature.requireSymbol (s, "*")

      (* Permutations of {0, 1, 2}:
         0=id:(0,1,2), 1=r1:(1,2,0), 2=r2:(2,0,1),
         3=s0:(0,2,1), 4=s1:(2,1,0), 5=s2:(1,0,2) *)
      val perms : (int * int * int) vector =
        Vector.fromList [(0, 1, 2), (1, 2, 0), (2, 0, 1), (0, 2, 1), (2, 1, 0), (1, 0, 2)]

      fun applyPerm ((a, b, c) : int * int * int, i : int) : int =
        if i = 0 then a else if i = 1 then b else c

      fun findPerm (t : int * int * int) : int =
        let
          fun loop i =
            if i >= 6 then
              raise Signature.LogicError "Theories.symmetricGroupS3: internal permutation lookup"
            else if Vector.sub (perms, i) = t then i
            else loop (i + 1)
        in
          loop 0
        end

      fun composeS3 (p : int, q : int) : int =
        let
          val pp = Vector.sub (perms, p)
          val pq = Vector.sub (perms, q)
        in
          findPerm
            (applyPerm (pp, applyPerm (pq, 0)),
             applyPerm (pp, applyPerm (pq, 1)),
             applyPerm (pp, applyPerm (pq, 2)))
        end

      val invTable : int vector = Vector.fromList [0, 2, 1, 3, 4, 5]
    in
      UniversalAlgebra.makeFiniteAlgebra {
        name = "SymmetricGroup(S3)",
        sign = s,
        carriers = [(gSort, Vector.fromList ["id", "r1", "r2", "s0", "s1", "s2"])],
        operations = [
          (oneSym, fn [] => 0
                    | _ => raise Signature.LogicError "Theories.symmetricGroupS3: bad 1 arity"),
          (invSym, fn [x] => Vector.sub (invTable, x)
                    | _ => raise Signature.LogicError "Theories.symmetricGroupS3: bad inv arity"),
          (mulSym, fn [x, y] => composeS3 (x, y)
                    | _ => raise Signature.LogicError "Theories.symmetricGroupS3: bad * arity")
        ]
      }
    end

  val boolAlg2 : UniversalAlgebra.finite_algebra =
    let
      val s = #sign booleanAlgebra
      val bSort = Signature.requireSort (s, "b")
      val zeroSym = Signature.requireSymbol (s, "0")
      val oneSym = Signature.requireSymbol (s, "1")
      val notSym = Signature.requireSymbol (s, "~")
      val meetSym = Signature.requireSymbol (s, "/\\")
      val joinSym = Signature.requireSymbol (s, "\\/")
    in
      UniversalAlgebra.makeFiniteAlgebra {
        name = "BooleanAlgebra(B2)",
        sign = s,
        carriers = [(bSort, Vector.fromList ["0", "1"])],
        operations = [
          (zeroSym, fn [] => 0
                     | _ => raise Signature.LogicError "Theories.boolAlg2: bad 0 arity"),
          (oneSym, fn [] => 1
                    | _ => raise Signature.LogicError "Theories.boolAlg2: bad 1 arity"),
          (notSym, fn [x] => 1 - x
                    | _ => raise Signature.LogicError "Theories.boolAlg2: bad ~ arity"),
          (meetSym, fn [x, y] => if x = 1 andalso y = 1 then 1 else 0
                     | _ => raise Signature.LogicError "Theories.boolAlg2: bad /\\ arity"),
          (joinSym, fn [x, y] => if x = 1 orelse y = 1 then 1 else 0
                     | _ => raise Signature.LogicError "Theories.boolAlg2: bad \\/ arity")
        ]
      }
    end

  val heytingChain3 : UniversalAlgebra.finite_algebra =
    let
      val s = #sign heytingAlgebra
      val hSort = Signature.requireSort (s, "h")
      val zeroSym = Signature.requireSymbol (s, "0")
      val oneSym = Signature.requireSymbol (s, "1")
      val meetSym = Signature.requireSymbol (s, "/\\")
      val joinSym = Signature.requireSymbol (s, "\\/")
      val implSym = Signature.requireSymbol (s, "->")
    in
      UniversalAlgebra.makeFiniteAlgebra {
        name = "HeytingChain(H3)",
        sign = s,
        carriers = [(hSort, Vector.fromList ["0", "m", "1"])],
        operations = [
          (zeroSym, fn [] => 0
                     | _ => raise Signature.LogicError "Theories.heytingChain3: bad 0 arity"),
          (oneSym, fn [] => 2
                    | _ => raise Signature.LogicError "Theories.heytingChain3: bad 1 arity"),
          (meetSym, fn [x, y] => Int.min (x, y)
                     | _ => raise Signature.LogicError "Theories.heytingChain3: bad /\\ arity"),
          (joinSym, fn [x, y] => Int.max (x, y)
                     | _ => raise Signature.LogicError "Theories.heytingChain3: bad \\/ arity"),
          (implSym, fn [x, y] => if x <= y then 2 else y
                     | _ => raise Signature.LogicError "Theories.heytingChain3: bad -> arity")
        ]
      }
    end

  val maxZModN : int = 65536

  fun zModN (n : int) : UniversalAlgebra.finite_algebra =
    if n < 2 then
      raise Signature.LogicError
        ("Theories.zModN: modulus must be >= 2, got " ^ Int.toString n)
    else if n > maxZModN then
      raise Signature.LogicError
        ("Theories.zModN: modulus exceeds maximum limit (" ^ Int.toString maxZModN ^ ")")
    else
      let
        val s = #sign ring
        val rSort = Signature.requireSort (s, "r")
        val zeroSym = Signature.requireSymbol (s, "0")
        val oneSym = Signature.requireSymbol (s, "1")
        val negSym = Signature.requireSymbol (s, "-")
        val addSym0 = Signature.requireSymbol (s, "+")
        val mulSym = Signature.requireSymbol (s, "*")
        val nBig = IntInf.fromInt n
      in
        UniversalAlgebra.makeFiniteAlgebra {
          name = "Z/" ^ Int.toString n ^ "Z",
          sign = s,
          carriers = [(rSort, Vector.tabulate (n, fn i => Int.toString i))],
          operations = [
            (zeroSym, fn [] => 0
                       | _ => raise Signature.LogicError "Theories.zModN: bad 0 arity"),
            (oneSym, fn [] => 1
                      | _ => raise Signature.LogicError "Theories.zModN: bad 1 arity"),
            (negSym, fn [x] => (n - (x mod n)) mod n
                      | _ => raise Signature.LogicError "Theories.zModN: bad - arity"),
            (addSym0, fn [x, y] =>
                IntInf.toInt
                  (IntInf.mod (IntInf.+ (IntInf.fromInt x, IntInf.fromInt y), nBig))
                       | _ => raise Signature.LogicError "Theories.zModN: bad + arity"),
            (mulSym, fn [x, y] =>
                IntInf.toInt
                  (IntInf.mod (IntInf.* (IntInf.fromInt x, IntInf.fromInt y), nBig))
                       | _ => raise Signature.LogicError "Theories.zModN: bad * arity")
          ]
        }
      end
end
